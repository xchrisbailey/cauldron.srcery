#!/usr/bin/env python3
"""Fail-closed, local release evidence for Cauldron."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import math
import time
import uuid

import workflow_support as support

TEAM = "5U2B7W5F39"
CONTAINER = "iCloud.computer.srcery.cauldron"
BUNDLE_ID = "computer.srcery.cauldron"
VERSION_RE = re.compile(r"^v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$")
SCHEMA_PHASES = {"initialized", "deployed", "production-current"}
ENVIRONMENTS = {"Debug": "Development", "Release": "Production"}
# Mirrors step 2 of Release preparation in docs/agents/workflow.md; keep the two in step.
INITIALIZE_STEPS = (
    "Initialize Development with the guarded scratch-store command (docs/native/data-model.md), "
    "then run: python3 -B tools/release.py record-schema {version} --phase initialized --note '...'",
)
PRODUCTION_STEPS = (
    "Open CloudKit Console and inspect Development -> Schema -> Deploy Schema Changes.",
    "If it lists changes, deploy them and run: python3 -B tools/release.py record-schema {version} "
    "--phase deployed --note '...'. If nothing is pending, run: python3 -B tools/release.py record-schema "
    "{version} --phase production-current --note '...' describing that inspection. "
    "Never record deployed unless a deployment happened.",
)


def run(command: list[str], *, cwd: Path) -> subprocess.CompletedProcess:
    result = subprocess.run(command, cwd=cwd, text=True, capture_output=True, check=False)
    if result.returncode:
        raise support.WorkflowError(result.stderr.strip() or f"Command failed: {command[0]}")
    return result


def version_label(value: str) -> str:
    if not VERSION_RE.fullmatch(value):
        raise support.WorkflowError("Version must be vMAJOR.MINOR.PATCH")
    return value


def project_versions(root: Path) -> tuple[str, str]:
    project = (root / "apple/project.yml").read_text()
    matches = re.findall(r'^\s*MARKETING_VERSION:\s*["\']?([^\s"\']+)', project, re.M)
    if len(matches) != 1:
        raise support.WorkflowError("Expected exactly one MARKETING_VERSION in apple/project.yml")
    generated_text = (root / "apple/Cauldron.xcodeproj/project.pbxproj").read_text()
    generated = set(re.findall(r"\bMARKETING_VERSION\s*=\s*([^;\s]+)\s*;", generated_text))
    if len(generated) != 1:
        raise support.WorkflowError("Expected one consistent generated MARKETING_VERSION")
    return matches[0], generated.pop()


def bump(requested: str) -> dict:
    # Edits only the version lines; `make project` would also reorder unrelated project entries.
    version = version_label(requested if requested.startswith("v") else f"v{requested}")[1:]
    root = support.repository()
    current, generated = project_versions(root)
    if current != generated:
        raise support.WorkflowError(f"project.yml has {current} but the generated project has {generated}")
    if version == current:
        raise support.WorkflowError(f"Already at {version}")
    project = root / "apple/project.yml"
    project.write_text(re.sub(
        r'^(\s*MARKETING_VERSION:\s*)(["\']?)[^\s"\']+\2',
        lambda match: f"{match[1]}{match[2]}{version}{match[2]}", project.read_text(), count=1, flags=re.M,
    ))
    pbxproj = root / "apple/Cauldron.xcodeproj/project.pbxproj"
    pbxproj.write_text(re.sub(r"\b(MARKETING_VERSION\s*=\s*)[^;\s]+(\s*;)", rf"\g<1>{version}\g<2>", pbxproj.read_text()))
    if project_versions(root) != (version, version):
        raise support.WorkflowError("Version lines did not update consistently")
    return {"from": current, "to": version,
            "changed": ["apple/project.yml", "apple/Cauldron.xcodeproj/project.pbxproj"]}


def git_tags(root: Path) -> list[tuple[tuple[int, int, int], str]]:
    tags = support.git("tag", "--list", "v*", cwd=root).splitlines()
    result = []
    for tag in tags:
        match = VERSION_RE.fullmatch(tag)
        if match:
            result.append((tuple(map(int, match.groups())), tag))
    return sorted(result)


def source_map(root: Path, revision: str = "HEAD") -> dict[str, bytes]:
    listing = support.git("ls-tree", "-r", "--name-only", revision, cwd=root).splitlines()
    swift = {name for name in listing if name.endswith(".swift")}
    registry = {name for name in swift if "CauldronStore" in name or "ModelRegistry" in name}
    result = subprocess.run(
        ["git", "grep", "-l", "-I", "-e", "@Model", revision, "--", "*.swift"],
        cwd=root, text=True, capture_output=True, check=False,
    )
    if result.returncode not in (0, 1):
        raise support.WorkflowError(result.stderr.strip() or "git grep failed while scanning model sources")
    model_paths = ({line[len(revision) + 1:] if line.startswith(f"{revision}:") else line
                    for line in result.stdout.splitlines()} if result.returncode == 0 else set())
    selected = model_paths | registry
    if not selected <= swift:
        raise support.WorkflowError("git grep selected a Swift source outside the revision tree")
    return {name: support.git("show", f"{revision}:{name}", cwd=root).encode()
            for name in sorted(selected)}


def model_fingerprint(root: Path) -> str:
    digest = hashlib.sha256()
    for name, content in sorted(source_map(root).items()):
        digest.update(name.encode() + b"\0" + content + b"\0")
    return digest.hexdigest()


def schema_change(root: Path) -> tuple[bool, str | None, str]:
    current = source_map(root)
    tags = git_tags(root)
    ancestors = [tag for _, tag in tags if subprocess.run(
        ["git", "merge-base", "--is-ancestor", tag, "HEAD"], cwd=root,
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False,
    ).returncode == 0]
    previous = max(ancestors, key=lambda tag: next(v for v, t in tags if t == tag), default=None)
    fingerprint = model_fingerprint(root)
    if previous is None:
        return True, None, fingerprint
    before = source_map(root, previous)
    changed = current != before
    return changed, previous, fingerprint


def committed_text(root: Path, path: str) -> str:
    return support.git("show", f"HEAD:{path}", cwd=root)


def plan_snapshot(root: Path) -> dict:
    env = {**os.environ, "GIT_OPTIONAL_LOCKS": "0"}
    def git(*args: str) -> str:
        result = subprocess.run(["git", *args], cwd=root, env=env, text=True,
                                capture_output=True, check=False)
        if result.returncode:
            raise support.WorkflowError(result.stderr.strip() or f"git {' '.join(args)} failed")
        return result.stdout.strip()
    return {"head": git("rev-parse", "HEAD"), "tree": git("rev-parse", "HEAD^{tree}"),
            "dirty": bool(git("status", "--porcelain", "--untracked-files=all")),
            "worktree": str(root.resolve())}


def plan(requested_version: str | None = None) -> dict:
    """Describe release readiness from committed inputs without writing evidence."""
    root = support.repository()
    snap = plan_snapshot(root)
    try:
        project = committed_text(root, "apple/project.yml")
        generated = committed_text(root, "apple/Cauldron.xcodeproj/project.pbxproj")
        source_matches = re.findall(r'^\s*MARKETING_VERSION:\s*["\']?([^\s"\']+)', project, re.M)
        generated_matches = set(re.findall(r"\bMARKETING_VERSION\s*=\s*([^;\s]+)\s*;", generated))
        if len(source_matches) != 1 or len(generated_matches) != 1:
            raise support.WorkflowError("Committed project version settings are inconsistent or ambiguous")
        source_version, generated_version = source_matches[0], generated_matches.pop()
        version = f"v{source_version}"
        version_label(version)
        if requested_version:
            version_label(requested_version)
        tags = git_tags(root)
        previous = max((tag for _, tag in tags if subprocess.run(
            ["git", "merge-base", "--is-ancestor", tag, "HEAD"], cwd=root,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False,
        ).returncode == 0), key=lambda tag: next(v for v, t in tags if t == tag), default=None)
        current_sources = source_map(root)
        prior_sources = source_map(root, previous) if previous else {}
        changed_paths = sorted(name for name in set(current_sources) | set(prior_sources)
                               if current_sources.get(name) != prior_sources.get(name))
        schema_changed = previous is None or bool(changed_paths)
        result = {
            "version": 1, "status": "advisory", "head": snap["head"], "tree": snap["tree"],
            "workingTree": "dirty" if snap["dirty"] else "clean",
            "scope": "committed HEAD only; working edits are not included",
            "projectVersion": source_version, "generatedVersion": generated_version,
            "requestedVersion": requested_version,
            "requestedVersionMatches": requested_version in (None, version),
            "versionsMatch": source_version == generated_version,
            "previousRelease": previous, "schemaChangedSincePreviousRelease": schema_changed,
            "schemaSourcePaths": changed_paths,
            "requiredEvidence": ["initialized", "deployed or production-current"] if schema_changed else [],
            "builds": "not run", "signing": "not inspected", "initialization": "not run",
            "network": "not used", "writes": "none",
            "nextSteps": ["Finalize and commit the version and generated project settings before release verification.",
                          "Run release builds and full validation on the exact clean release revision."]
                         + (["Initialize Development, then inspect/deploy schema or confirm Production is current."]
                            if schema_changed else []),
        }
        if snap["dirty"]:
            result["warning"] = "Working changes (including staged, unstaged, and untracked files) are excluded; plan is for committed HEAD only."
        if not result["versionsMatch"]:
            result["warning"] = "Committed source and generated project versions differ."
        return result
    except (support.WorkflowError, OSError, ValueError) as error:
        raise support.WorkflowError(f"Cannot produce committed release plan: {error}") from error


def plan_gate(root: Path, value: dict) -> tuple[list[str], tuple[str, ...]]:
    """Problems that would stop a release candidate before any build, and the schema steps still needed."""
    version = value["requestedVersion"]
    problems = []
    if not value["versionsMatch"]:
        problems.append("Committed project.yml and generated project versions differ")
    if not value["requestedVersionMatches"]:
        problems.append(f"{version} does not match the committed project version v{value['projectVersion']}; "
                        f"run python3 -B tools/release.py bump {version[1:]} and commit it")
    if value["workingTree"] != "clean":
        problems.append("A release candidate needs a clean checkout; commit or remove working changes")
    if version in support.git("tag", "--list", version, cwd=root).splitlines():
        problems.append(f"Tag already exists: {version}")
    steps: tuple[str, ...] = ()
    if value["requiredEvidence"]:
        # Read without creating the evidence folder: the gate, like plan, writes nothing.
        initialized, production_phase, _ = schema_evidence(
            support.state_directory(root, create=False) / "schemas", version, value["head"], model_fingerprint(root))
        if initialized is None:
            problems.append("Missing or stale initialized schema attestation")
            steps = INITIALIZE_STEPS + PRODUCTION_STEPS
        elif production_phase is None:
            problems.append("Missing or stale deployed or production-current schema attestation")
            steps = PRODUCTION_STEPS
    return problems, steps


def artifact_digest(app: Path) -> str:
    if not app.is_dir() or app.is_symlink():
        raise support.WorkflowError(f"App bundle does not exist or is not a directory: {app}")
    digest = hashlib.sha256()
    for path in sorted(app.rglob("*")):
        relative = path.relative_to(app).as_posix()
        digest.update(relative.encode() + b"\0")
        if path.is_symlink():
            digest.update(b"link\0" + os.readlink(path).encode())
        elif path.is_file():
            digest.update(b"file\0")
            with path.open("rb") as stream:
                for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                    digest.update(chunk)
        elif path.is_dir():
            digest.update(b"dir\0")
    return digest.hexdigest()


def signed_entitlements(app: Path, root: Path) -> dict:
    result = run(["codesign", "-d", "--entitlements", ":-", str(app)], cwd=root)
    try:
        return plistlib.loads(result.stdout.encode())
    except (ValueError, plistlib.InvalidFileException) as error:
        raise support.WorkflowError(f"Could not parse signed entitlements for {app}: {error}") from error


def inspect_app(app: Path, environment: str, root: Path) -> dict:
    app = app.resolve()
    verify = run(["codesign", "--verify", "--deep", "--strict", str(app)], cwd=root)
    del verify
    entitlements = signed_entitlements(app, root)
    expected_entitlements = {
        "com.apple.developer.team-identifier": TEAM,
        "com.apple.developer.icloud-container-environment": environment,
    }
    for key, expected in expected_entitlements.items():
        if entitlements.get(key) != expected:
            raise support.WorkflowError(f"{app}: signed entitlement {key} must be {expected}")
    containers = entitlements.get("com.apple.developer.icloud-container-identifiers", [])
    if CONTAINER not in containers:
        raise support.WorkflowError(f"{app}: signed entitlements omit {CONTAINER}")
    plist_path = app / "Contents/Info.plist"
    try:
        with plist_path.open("rb") as stream:
            info = plistlib.load(stream)
    except (OSError, ValueError, plistlib.InvalidFileException) as error:
        raise support.WorkflowError(f"Cannot read app bundle Info.plist {plist_path}: {error}") from error
    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        raise support.WorkflowError(f"{app}: unexpected CFBundleIdentifier")
    return {
        "path": str(app), "environment": environment,
        "version": info.get("CFBundleShortVersionString"),
        "team": TEAM, "container": CONTAINER,
        "digest": artifact_digest(app),
    }


def build(configuration: str) -> dict:
    root = support.repository()
    if configuration not in {"Debug", "Release"}:
        raise support.WorkflowError("Configuration must be Debug or Release")
    before = support.snapshot(root)
    if before["dirty"]:
        raise support.WorkflowError("Build requires a clean checkout")
    state = support.state_directory(root)
    build_id = uuid.uuid4().hex
    derived = state / "builds" / build_id / "DerivedData"
    app = derived / "Build/Products" / configuration / "Cauldron.app"
    command = ["xcodebuild", "-project", "apple/Cauldron.xcodeproj", "-scheme", "Cauldron",
               "-configuration", configuration, "-destination", "platform=macOS",
               "-derivedDataPath", str(derived), "build"]
    run_path, run_record = support.new_run("release-build", command, "macos", "artifact")
    log_path = Path(run_record["log"])
    try:
        with log_path.open("w") as log:
            process = subprocess.Popen(command, cwd=root, stdout=log, stderr=subprocess.STDOUT, text=True)
            returncode = process.wait()
        if returncode:
            raise support.WorkflowError(f"xcodebuild failed with exit code {returncode}; log: {log_path}")
        after = support.snapshot(root)
        if before != after:
            raise support.WorkflowError(f"Checkout changed during build; refusing provenance; log: {log_path}")
        env = "Development" if configuration == "Debug" else "Production"
        evidence = inspect_app(app, env, root)
        record = {
            "version": 1, "id": build_id, "configuration": configuration,
            "head": before["head"], "tree": before["tree"], "artifact": evidence,
            "createdAt": time.time(), "runRecord": str(run_path),
        }
        record["signatureDigest"] = hashlib.sha256(
            (evidence["digest"] + json.dumps(signed_entitlements(app.resolve(), root), sort_keys=True)).encode()
        ).hexdigest()
        support.finish_run(run_path, run_record, "passed", configuration=configuration,
                           artifact=evidence, buildRecord=build_id)
        manifest = state / "builds" / f"{configuration.lower()}-{build_id}.json"
        support.write_json(manifest, record)
        record["record"] = str(manifest)
        return record
    except (OSError, support.WorkflowError) as error:
        details = {"error": str(error), "log": str(log_path)}
        if "returncode" in locals():
            details["returncode"] = returncode
        try:
            support.finish_run(run_path, run_record, "build-failed", **details)
        except support.WorkflowError:
            pass
        raise


def attest(phase: str, version: str, note: str) -> dict:
    if phase not in SCHEMA_PHASES:
        raise support.WorkflowError(f"Unknown schema attestation phase: {phase}")
    root = support.repository()
    version_label(version)
    note = note.strip()
    if not note:
        raise support.WorkflowError("Attestation note must not be empty")
    snapshot = support.snapshot(root)
    if snapshot["dirty"]:
        raise support.WorkflowError("Schema attestation requires a clean checkout")
    changed, _, fingerprint = schema_change(root)
    path = support.state_directory(root) / "schemas" / f"{phase}-{version}-{snapshot['head']}-{fingerprint}.json"
    if phase in {"deployed", "production-current"}:
        initialized = support.state_directory(root) / "schemas" / f"initialized-{version}-{snapshot['head']}-{fingerprint}.json"
        if not initialized.exists():
            raise support.WorkflowError(f"{phase} attestation requires matching initialization attestation")
        prior = support.read_json(initialized)
        if not valid_schema_record(prior, "initialized", version, snapshot["head"], fingerprint):
            raise support.WorkflowError(f"{phase} attestation requires valid matching initialization evidence")
        if time.time() < prior["createdAt"]:
            raise support.WorkflowError(f"{phase} attestation cannot predate initialization evidence")
    author = run(["git", "config", "user.name"], cwd=root).stdout.strip()
    if not author:
        raise support.WorkflowError("Schema attestation requires git user.name as the human author")
    record = {
        "version": 1, "id": hashlib.sha256(str(path).encode()).hexdigest(),
        "phase": phase, "release": version, "head": snapshot["head"],
        "fingerprint": fingerprint, "note": note, "author": author,
        "createdAt": time.time(), "schemaChanged": changed,
    }
    support.write_json(path, record)
    return record


def nonempty(value) -> bool:
    return isinstance(value, str) and bool(value.strip())


def valid_timestamp(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def valid_schema_record(record: dict, phase: str, version: str, head: str,
                        fingerprint: str) -> bool:
    return (type(record.get("version")) is int and record["version"] == 1
            and record.get("phase") == phase
            and record.get("head") == head and record.get("release") == version
            and record.get("fingerprint") == fingerprint
            and nonempty(record.get("note")) and nonempty(record.get("author"))
            and valid_timestamp(record.get("createdAt"))
            and record["createdAt"] <= time.time() and nonempty(record.get("id")))


def schema_evidence(directory: Path, version: str, head: str,
                    fingerprint: str) -> tuple[dict | None, str | None, dict | None]:
    """The valid initialized record, then the valid production phase and record; None where missing."""
    records = {}
    for phase in ("initialized", "deployed", "production-current"):
        path = directory / f"{phase}-{version}-{head}-{fingerprint}.json"
        if path.exists():
            records[phase] = support.read_json(path)
    initialized = records.get("initialized")
    if initialized is None or not valid_schema_record(initialized, "initialized", version, head, fingerprint):
        return None, None, None
    production_phase = next((phase for phase in ("deployed", "production-current")
                             if phase in records and valid_schema_record(
                                 records[phase], phase, version, head, fingerprint)
                             and records[phase]["createdAt"] >= initialized["createdAt"]), None)
    return initialized, production_phase, records.get(production_phase) if production_phase else None


def signature_digest(evidence: dict, root: Path) -> str:
    return hashlib.sha256(
        (evidence["digest"] + json.dumps(signed_entitlements(Path(evidence["path"]), root), sort_keys=True)).encode()
    ).hexdigest()


def proves_artifact(path: Path, record: dict, configuration: str, evidence: dict, signature: str,
                    snapshot: dict) -> bool:
    """Whether one build record, and the run that wrote it, account for this inspected bundle.

    A malformed or unreadable record or run record proves nothing and is passed over rather than
    raised, so an unrelated corrupt record can't block a release. Preflight still fails closed:
    without one complete, matching record and run, the bundle has no provenance.
    """
    if record.get("version") != 1 or record.get("configuration") != configuration:
        return False
    if (record.get("head") != snapshot["head"] or record.get("tree") != snapshot["tree"]
            or record.get("id") != path.stem.removeprefix(f"{configuration.lower()}-")):
        return False
    artifact = record.get("artifact")
    if (not isinstance(artifact, dict) or artifact.get("path") != evidence["path"]
            or artifact.get("digest") != evidence["digest"] or record.get("signatureDigest") != signature):
        return False
    run_path = record.get("runRecord")
    if not nonempty(run_path) or not Path(run_path).is_file():
        return False
    try:
        run_record = support.read_json(Path(run_path))
    except support.WorkflowError:
        return False
    run_artifact = run_record.get("artifact")
    if not all(isinstance(run_record.get(key), dict) for key in ("before", "after")):
        return False
    return (run_record.get("kind") == "release-build"
            and run_record.get("configuration") == configuration
            and run_record.get("buildRecord") == record.get("id")
            and support.successful_for(run_record, snapshot["head"], scope="artifact")
            and isinstance(run_artifact, dict)
            and run_artifact.get("path") == evidence["path"]
            and run_artifact.get("digest") == evidence["digest"])


def build_records(root: Path) -> list[tuple[Path, dict]]:
    """Every readable build record. An unreadable one is skipped in both modes (see proves_artifact)."""
    result = []
    for path in sorted((support.state_directory(root) / "builds").glob("*.json")):
        try:
            result.append((path, support.read_json(path)))
        except support.WorkflowError:
            continue
    return result


def explicit_artifact(evidence: dict, configuration: str, root: Path, snapshot: dict) -> dict:
    signature = signature_digest(evidence, root)
    matches = [record for path, record in build_records(root)
               if proves_artifact(path, record, configuration, evidence, signature, snapshot)]
    if not matches:
        raise support.WorkflowError(f"Missing exact-revision {configuration} build provenance for artifact")
    return {**evidence, "buildRecord": matches[-1]["id"], "revision": snapshot["head"]}


def selected_artifact(configuration: str, expected: str, root: Path, snapshot: dict) -> dict:
    """Pick the newest build record for this revision whose bundle passes the explicit-path checks."""
    candidates = [(path, record) for path, record in build_records(root)
                  if path.name.startswith(f"{configuration.lower()}-")
                  and record.get("configuration") == configuration
                  and record.get("head") == snapshot["head"] and record.get("tree") == snapshot["tree"]
                  and valid_timestamp(record.get("createdAt"))]
    candidates.sort(key=lambda item: item[1]["createdAt"], reverse=True)
    for path, record in candidates:
        app = record.get("artifact", {}).get("path") if isinstance(record.get("artifact"), dict) else None
        try:
            if not nonempty(app):
                raise support.WorkflowError("record names no app bundle")
            # The record only says where to look; the bundle on disk is inspected and re-hashed.
            evidence = inspect_app(Path(app), ENVIRONMENTS[configuration], root)
            if evidence["version"] != expected:
                raise support.WorkflowError("Signed app bundle version does not match requested version")
            if not proves_artifact(path, record, configuration, evidence, signature_digest(evidence, root), snapshot):
                raise support.WorkflowError("bundle no longer matches its build record")
        except support.WorkflowError as error:
            print(f"release: skipped {configuration} build record {path}: {error}", file=sys.stderr)
            continue
        print(f"release: chose {configuration} build record {path} for {evidence['path']}", file=sys.stderr)
        return {**evidence, "buildRecord": record["id"], "revision": snapshot["head"]}
    raise support.WorkflowError(
        f"No {configuration} build for HEAD {snapshot['head']} verifies ({len(candidates)} checked); "
        f"run python3 -B tools/release.py build --configuration {configuration}"
    )


def preflight(version: str, debug_path: Path | None = None, release_path: Path | None = None) -> dict:
    root = support.repository()
    version_label(version)
    snapshot = support.snapshot(root)
    if snapshot["dirty"]:
        raise support.WorkflowError("Preflight requires a clean checkout")
    source_version, generated_version = project_versions(root)
    expected = version[1:]
    if source_version != expected or generated_version != expected:
        raise support.WorkflowError("Requested version must match project.yml and generated project version")
    if version in support.git("tag", "--list", version, cwd=root).splitlines():
        raise support.WorkflowError(f"Tag already exists: {version}")
    records = []
    for path, record in support.run_records(root, skip_unreadable=True):
        if (all(isinstance(record.get(key, {}), dict) for key in ("before", "after"))
                and support.full_checks_for(record, snapshot["head"], snapshot["tree"])):
            records.append((path, record))
    if not records:
        raise support.WorkflowError("Missing current reproducible full check evidence")
    check_path, check = records[-1]
    # Inspect both explicit bundles before any provenance lookup, as before auto-selection existed.
    explicit = {configuration: inspect_app(path, ENVIRONMENTS[configuration], root)
                for configuration, path in (("Debug", debug_path), ("Release", release_path)) if path}
    if any(evidence["version"] != expected for evidence in explicit.values()):
        raise support.WorkflowError("Signed app bundle version does not match requested version")
    artifacts = [explicit_artifact(explicit[configuration], configuration, root, snapshot)
                 if configuration in explicit else selected_artifact(configuration, expected, root, snapshot)
                 for configuration in ("Debug", "Release")]
    changed, previous, fingerprint = schema_change(root)
    schema = {"changedSincePreviousRelease": changed, "previousRelease": previous,
              "fingerprint": fingerprint, "attestations": []}
    if changed:
        initialized, production_phase, production = schema_evidence(
            support.state_directory(root) / "schemas", version, snapshot["head"], fingerprint)
        if initialized is None:
            raise support.WorkflowError("Missing or stale initialized schema attestation")
        if production is None:
            raise support.WorkflowError("Missing or stale deployed or production-current schema attestation")
        schema["attestations"] = [initialized["id"], production["id"]]
        schema["productionEvidencePhase"] = production_phase
        schema["status"] = ("initialized and deployed attestations recorded" if production_phase == "deployed"
                            else "initialized; production confirmed current")
    else:
        schema["status"] = "unchanged; no deployment attestation required"
    schema["attestationsAreLocalRecordsNotRemoteVerification"] = True
    # Recheck the tree/head after all evidence reads and app inspection.
    if support.snapshot(root) != snapshot:
        raise support.WorkflowError("Checkout changed during preflight")
    output = {
        "version": 1, "status": "passed", "head": snapshot["head"], "tree": snapshot["tree"],
        "label": version, "artifacts": artifacts,
        "checkrecord": str(check_path), "schema": schema,
    }
    destination = support.state_directory(root) / "releases" / f"{version}.json"
    support.write_json(destination, output)
    print(f"release: preflight passed for {version} at {snapshot['head']}. It made no tag; "
          "with authorization, run:\n"
          f"  git tag {version} {snapshot['head']}\n  git push origin {version}", file=sys.stderr)
    return output


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    plan_parser = commands.add_parser("plan", help="show a read-only advisory for committed HEAD")
    plan_parser.add_argument("version", nargs="?")
    plan_parser.add_argument("--gate", action="store_true",
                             help="exit nonzero unless VERSION is ready to build as a release candidate")
    bump_parser = commands.add_parser("bump", help="set MARKETING_VERSION in project.yml and the generated project")
    bump_parser.add_argument("version")
    schema = commands.add_parser("record-schema")
    schema.add_argument("version")
    schema.add_argument("--phase", required=True, choices=tuple(sorted(SCHEMA_PHASES)))
    schema.add_argument("--note", required=True)
    build_parser = commands.add_parser("build")
    build_parser.add_argument("--configuration", required=True, choices=("Debug", "Release"))
    check = commands.add_parser("preflight")
    check.add_argument("version")
    check.add_argument("--debug-app", type=Path, help="default: newest verified Debug build of HEAD")
    check.add_argument("--release-app", type=Path, help="default: newest verified Release build of HEAD")
    args = parser.parse_args(argv)
    if args.command == "plan" and args.gate and not args.version:
        parser.error("plan --gate needs a VERSION")
    try:
        if args.command == "record-schema":
            value = attest(args.phase, args.version, args.note)
        elif args.command == "plan":
            value = plan(args.version)
            if args.gate:
                print(json.dumps(value, indent=2, sort_keys=True))
                problems, steps = plan_gate(support.repository(), value)
                for problem in problems:
                    print(f"release: {problem}", file=sys.stderr)
                if steps:
                    print("release: schema evidence is required for this release; still to do:", file=sys.stderr)
                    for number, step in enumerate(steps, 1):
                        print(f"  {number}. {step.format(version=args.version)}", file=sys.stderr)
                return 1 if problems else 0
        elif args.command == "bump":
            value = bump(args.version)
        elif args.command == "build":
            value = build(args.configuration)
        else:
            value = preflight(args.version, args.debug_app, args.release_app)
        print(json.dumps(value, indent=2, sort_keys=True))
        return 0
    except (support.WorkflowError, OSError) as error:
        print(f"release: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
