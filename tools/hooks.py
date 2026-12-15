"""Git guardrails: inspect staged content; validate exact revisions before pushes."""

from __future__ import annotations

import argparse
import ast
import hashlib
import json
import os
import platform
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile
from xml.parsers.expat import ExpatError

from workflow_support import (
    WorkflowError, git, read_json, repository, run_records, snapshot,
    state_directory, full_checks_for, successful_for,
)

TOOLS = Path(__file__).resolve().parent
STORE_PATTERN = re.compile(
    r"ModelContainer(?:\.init)?\(|ModelContainer *= *(?:try +)?\.init|ModelConfiguration|\.modelContainer\("
)
# Bedrock (AGENTS.md B1): every colour comes from Bedrock's tokens through `Brand.Colors`, and its
# raw ramps (`Palette`) only through `Brand.Tags` in Shared/BrandColors.swift.
COLOR_NAMES = r"(?:red|blue|green|orange|yellow|pink|purple|white|black|gray|grey|brown|cyan|indigo|mint|teal)"
COLOR_PATTERN = re.compile(
    r"\bColor\((?:red|hue|white|\.sRGB|\.displayP3|\"|#)"
    rf"|\b(?:Color|UIColor|NSColor)\.(?:{COLOR_NAMES}|system[A-Z]\w*)\b"
    rf"|\.(?:foregroundStyle|foregroundColor|tint|background|fill|stroke)\(\.{COLOR_NAMES}\b"
    r"|\bPalette\."
)
COLOR_HOME = "apple/Shared/BrandColors.swift"
BUTTON_TARGETS = {"Cauldron", "CauldronImports", "CauldronShare", "CauldronWidgets", "ShareSheet"}
KIT_RESOLVED = "apple/CauldronKit/Package.resolved"
APP_RESOLVED = "apple/Cauldron.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
COPY_ROOTS = ("apple/Cauldron/", "apple/CauldronImports/", "apple/CauldronShare/",
              "apple/CauldronWidgets/", "apple/ShareSheet/", "apple/Shared/")
# Failing-test lines in a run's log: Swift Testing, XCTest, then Python unittest.
FAILED_TESTS = (
    re.compile(r"^✘ Test (?!run with )(.+?)(?: with \d+ test cases?)? failed after ", re.MULTILINE),
    re.compile(r"^Test Case '(.+?)' failed \(", re.MULTILINE),
    re.compile(r"^(?:FAIL|ERROR): (.+)$", re.MULTILINE),
)
FAILED_TESTS_SHOWN = 20
CHECK_LABELS = {"package": "CauldronKit", "tooling": "tooling"}


def child_environment() -> dict[str, str]:
    # Git exports repository-local variables to hooks. Tooling tests create foreign repositories;
    # inherited GIT_DIR/INDEX_FILE must not redirect their commands into the developer's checkout.
    return {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}


def native_policy(path: str, text: str, policy: str = "all") -> list[str]:
    parts = Path(path).parts
    if path.endswith(".pbxproj") and policy in {"all", "project"}:
        # XcodeGen leaves TEMP_ IDs when it half-regenerates; Xcode Cloud then builds a different project.
        return [
            f"{path}:{number}: placeholder TEMP_ ID; restore the project and run `make project` again"
            for number, line in enumerate(text.splitlines(), 1) if "TEMP_" in line
        ]
    if len(parts) < 3 or parts[0] != "apple" or not path.endswith(".swift"):
        return []
    errors = []
    for number, line in enumerate(text.splitlines(), 1):
        if (
            policy in {"all", "store"}
            and parts[1] != "CauldronKit"
            and path != "apple/Cauldron/Data/CauldronStore.swift"
            and STORE_PATTERN.search(line.replace(".modelContainer(container)", ""))
        ):
            errors.append(f"{path}:{number}: open stores through CauldronStore.container(_:) only")
        if (
            policy in {"all", "colors"}
            and parts[1] in {*BUTTON_TARGETS, "Shared"}
            and path != COLOR_HOME
            and COLOR_PATTERN.search(line)
        ):
            errors.append(f"{path}:{number}: raw colour; read Bedrock tokens through Brand.Colors")
        if policy in {"all", "buttons"} and parts[1] in BUTTON_TARGETS and "borderedProminent" in line:
            errors.append(f"{path}:{number}: use .buttonStyle(.brandProminent)")
    return errors


def package_pin_errors(root: Path) -> list[str]:
    # Xcode and Xcode Cloud build CauldronKit with the app's pins, `swift test` with CauldronKit's
    # own. A package pinned differently (or only in one) means the app builds what wasn't tested.
    kit, app = root / KIT_RESOLVED, root / APP_RESOLVED
    if not kit.is_file() or not app.is_file():
        return []

    def pins(path: Path) -> dict[str, dict]:
        return {pin["identity"]: pin.get("state", {}) for pin in json.loads(path.read_text()).get("pins", [])}

    app_pins = pins(app)
    errors = []
    for identity, state in sorted(pins(kit).items()):
        theirs = app_pins.get(identity)
        if theirs is None:
            errors.append(f"{APP_RESOLVED}: no pin for {identity}; run `xcodebuild -resolvePackageDependencies` and commit it")
        elif theirs.get("revision") != state.get("revision"):
            errors.append(
                f"{APP_RESOLVED}: {identity} is pinned at {theirs.get('version') or theirs.get('revision')}, "
                f"CauldronKit at {state.get('version') or state.get('revision')}; resolve both and commit them"
            )
    return errors


def lint_native(policy: str) -> None:
    root = repository()
    errors = []
    for path in [*(root / "apple").rglob("*.swift"), *(root / "apple").glob("*.xcodeproj/project.pbxproj")]:
        if any(part in {".build", ".swiftpm", "DerivedData"} for part in path.parts):
            continue
        errors.extend(native_policy(str(path.relative_to(root)), path.read_text(), policy))
    if policy in {"all", "project"}:
        errors.extend(package_pin_errors(root))
    if errors:
        raise WorkflowError("\n".join(errors))
    if policy in {"all", "copy"}:
        sources = []
        for directory in COPY_ROOTS:
            folder = root / directory
            if folder.exists():
                sources.extend((str(path.relative_to(root)), path.read_bytes()) for path in folder.rglob("*.swift"))
        copy_lint(sources)


def file_identity(path: Path) -> dict[str, str | int]:
    resolved = path.resolve(strict=True)
    stat = resolved.stat()
    digest = hashlib.sha256()
    with resolved.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return {
        "path": str(resolved),
        "size": stat.st_size,
        "mtime_ns": stat.st_mtime_ns,
        "sha256": digest.hexdigest(),
    }


def toolchain_identity() -> dict[str, object]:
    compiler_result = subprocess.run(["xcrun", "--find", "swiftc"], text=True, capture_output=True)
    if compiler_result.returncode:
        raise WorkflowError("Swift-aware copy lint requires Xcode's host Swift toolchain (xcrun --find swiftc failed).")
    compiler = Path(compiler_result.stdout.strip())
    compiler_realpath = compiler.resolve(strict=True)
    host = compiler.parent.parent / "lib/swift/host"
    sdk_path = Path(subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()).resolve(strict=True)
    architecture = "arm64" if platform.machine() == "arm64" else "x86_64"
    host_inputs = [
        host / "SwiftSyntax.swiftmodule" / f"{architecture}-apple-macos.swiftinterface",
        host / "SwiftParser.swiftmodule" / f"{architecture}-apple-macos.swiftinterface",
        host / "libSwiftSyntax.dylib",
        host / "libSwiftParser.dylib",
        host / "libSwiftDiagnostics.dylib",
    ]
    return {
        "swiftc": {
            **file_identity(compiler_realpath),
            "invoked_path": str(compiler),
        },
        "swiftc_version": subprocess.check_output([str(compiler), "--version"], text=True).splitlines()[0],
        "sdk_path": str(sdk_path),
        "sdk_version": subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-version"], text=True).strip(),
        "sdk_build": subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-build-version"], text=True).strip(),
        "architecture": architecture,
        "host_path": str(host.resolve(strict=True)),
        "host_inputs": [file_identity(path) for path in host_inputs],
    }


def copy_lint(
    sources: list[tuple[str, bytes]], helper_bytes: bytes | None = None,
    identity: dict[str, object] | None = None,
) -> None:
    root = repository()
    if helper_bytes is None:
        helper_bytes = (TOOLS / "copy_lint.swift").read_bytes()
    identity = identity or toolchain_identity()
    identity_bytes = json.dumps(identity, sort_keys=True, separators=(",", ":")).encode()
    digest = hashlib.sha256(identity_bytes + b"\0" + helper_bytes).hexdigest()
    cache = state_directory(root) / "copy-lint" / digest
    executable = cache / "copy-lint"
    if not executable.is_file():
        cache.mkdir(parents=True, exist_ok=True)
        source = cache / "copy_lint.swift"
        source.write_bytes(helper_bytes)
        compiler = Path(identity["swiftc"]["invoked_path"])
        host = Path(str(identity["host_path"]))
        sdk = str(identity["sdk_path"])
        target = str(identity["architecture"])
        command = [str(compiler), "-sdk", sdk, "-target", f"{target}-apple-macosx15.0", "-I", str(host), "-L", str(host), "-lSwiftSyntax", "-lSwiftParser", str(source), "-o", str(executable)]
        result = subprocess.run(command, text=True, capture_output=True)
        if result.returncode:
            raise WorkflowError("Could not compile SwiftSyntax copy checker with the installed host toolchain; copy lint fails closed.\n" + result.stderr)
    with tempfile.TemporaryDirectory(prefix="cauldron-copy-lint-") as directory:
        args = [str(executable)]
        for path, content in sources:
            staged = Path(directory) / path
            staged.parent.mkdir(parents=True, exist_ok=True)
            staged.write_bytes(content)
            args.append(str(staged))
        result = subprocess.run(args, text=True, capture_output=True, env={**os.environ, "DYLD_LIBRARY_PATH": str(identity["host_path"])})
    if result.returncode:
        raise WorkflowError(result.stdout + result.stderr or "Swift-aware copy lint failed")


def pre_commit() -> None:
    root = repository()
    paths = subprocess.check_output(
        ["git", "diff", "--cached", "--name-only", "--diff-filter=ACMR", "-z"], cwd=root
    ).decode().split("\0")
    errors = []
    swift = []
    staged_sources = []
    helper_bytes = None
    with tempfile.TemporaryDirectory(prefix="cauldron-staged-") as directory:
        temporary = Path(directory)
        for path in filter(None, paths):
            if path.endswith(".pbxproj"):
                staged = subprocess.check_output(["git", "show", f":{path}"], cwd=root).decode()
                errors.extend(native_policy(path, staged))
                continue
            if not path.endswith((".swift", ".json", ".py", ".plist", ".entitlements")):
                continue
            content = subprocess.check_output(["git", "show", f":{path}"], cwd=root)
            try:
                if path.endswith((".plist", ".entitlements")):
                    plistlib.loads(content)
                    continue
                text = content.decode()
                if path.endswith(".json"):
                    json.loads(text)
                elif path.endswith(".py"):
                    ast.parse(text, filename=path)
                elif path.startswith("apple/"):
                    errors.extend(native_policy(path, text))
                    if path.endswith(".swift") and path.startswith(COPY_ROOTS):
                        staged_sources.append((path, content))
                    destination = temporary / path
                    destination.parent.mkdir(parents=True, exist_ok=True)
                    destination.write_text(text)
                    swift.append(str(destination))
            except (ValueError, SyntaxError, ExpatError, plistlib.InvalidFileException) as error:
                errors.append(f"{path}: {error}")
        if swift:
            configuration = subprocess.check_output(["git", "show", ":apple/.swift-format"], cwd=root)
            config_path = temporary / ".swift-format"
            config_path.write_bytes(configuration)
            result = subprocess.run(
                ["swift", "format", "lint", "--strict", "--configuration", str(config_path), *swift],
                cwd=root, text=True, capture_output=True,
            )
            if result.returncode:
                errors.append(result.stdout + result.stderr)
        if staged_sources:
            try:
                helper_bytes = subprocess.check_output(["git", "show", ":tools/copy_lint.swift"], cwd=root)
                copy_lint(staged_sources, helper_bytes)
            except (WorkflowError, subprocess.CalledProcessError) as error:
                errors.append(str(error))
    if errors:
        raise WorkflowError("Staged checks failed; nothing was rewritten:\n" + "\n".join(errors))
    print("Staged checks passed (Swift policies/format, JSON, property lists, Python syntax).")


def full_checks_exist(head: str) -> bool:
    tree = git("rev-parse", f"{head}^{{tree}}")
    return any(
        full_checks_for(record, head, tree)
        for _, record in run_records()
    )


def changed_paths(local: str, remote: str, remote_name: str | None = None) -> list[str]:
    # --no-renames lists both sides of a move, so a file moved out of apple/ still counts as native.
    if set(remote) != {"0"}:
        return git("diff", "--no-renames", "--name-only", remote, local).splitlines()
    # A new destination ref has no advertised comparison commit. Only the push remote's own
    # tracking ref stands in for what it already has; another remote's main proves nothing about
    # this one. Without that ref, or with no common ancestor (orphan or shallow history), inspect
    # the whole introduced history instead.
    if remote_name and remote_name in git("remote").splitlines():
        tracking = subprocess.run(
            ["git", "rev-parse", "--verify", "--quiet", f"refs/remotes/{remote_name}/main^{{commit}}"],
            text=True, capture_output=True,
        )
        if tracking.returncode == 0:
            base = subprocess.run(
                ["git", "merge-base", local, tracking.stdout.strip()], text=True, capture_output=True,
            )
            if base.returncode == 0:
                return git("diff", "--no-renames", "--name-only", base.stdout.strip(), local).splitlines()
            if base.returncode != 1:
                raise WorkflowError(base.stderr.strip() or "git merge-base failed")
    return git("log", "--no-renames", "--format=", "--name-only", local).splitlines()


def failed_tests(log: str) -> list[str]:
    names = []
    for pattern in FAILED_TESTS:
        names.extend(match.strip() for match in pattern.findall(log))
    return list(dict.fromkeys(names))


def record_mismatches(record: dict, command: str, current: dict) -> list[str]:
    # The pushed checks.py grades its own run, so the hook owner's code confirms the pass is a
    # real, positive run of the expected command at the exact clean revision being pushed.
    problems = []
    if record.get("kind") != "checks":
        problems.append(f"kind is {record.get('kind')!r}, not 'checks'")
    if record.get("platform") != command or record.get("command") != ["checks.py", command]:
        problems.append(f"it records {record.get('command')!r}, not checks.py {command}")
    count = record.get("testCount")
    if type(count) is not int or count <= 0:
        problems.append(f"test count is {count!r}")
    if not successful_for(record, current["head"], scope="focused") or record.get("before") != current:
        problems.append(f"it is not a clean, passing focused run of {current['head']} in {current['worktree']}")
    return problems


def recorded_check(root: Path, command: str, current: dict) -> None:
    # The pushed revision's own checks.py runs its tests and records them; the push shows only
    # its summary, and the full output stays in the run's log.
    script = root / "tools/checks.py"
    if not script.is_file():
        raise WorkflowError(f"{script} is missing, so the {command} tests cannot run; push blocked")
    print(f"running {CHECK_LABELS[command]} tests…", flush=True)
    result = subprocess.run(
        [sys.executable, "-B", str(script), command], cwd=root, env=child_environment(),
        text=True, capture_output=True,
    )
    print(result.stdout, end="", flush=True)
    print(result.stderr, end="", file=sys.stderr, flush=True)
    paths = [line.removeprefix("record: ") for line in result.stdout.splitlines() if line.startswith("record: ")]
    if not paths:
        raise WorkflowError(f"{command} checks left no run record (exit {result.returncode}); push blocked")
    path = Path(paths[-1]).resolve()
    runs = (state_directory(root) / "runs").resolve()
    record = read_json(path) if path.is_file() else {}
    if not path.is_relative_to(runs) or path.name != "result.json" or record.get("id") != path.parent.name:
        raise WorkflowError(f"{command} checks named {path}, which is not a run record under {runs}; push blocked")
    if result.returncode == 0 and record.get("status") == "passed":
        problems = record_mismatches(record, command, current)
        if not problems:
            return
        raise WorkflowError(
            f"{command} checks reported a pass, but {path} does not back it: {'; '.join(problems)}; push blocked"
        )
    log = Path(record["log"]) if record.get("log") else None
    names = failed_tests(log.read_text(errors="replace")) if log and log.is_file() else []
    if names:
        print("failing tests:")
        for name in names[:FAILED_TESTS_SHOWN]:
            print(f"  {name}")
        if len(names) > FAILED_TESTS_SHOWN:
            print(f"  … and {len(names) - FAILED_TESTS_SHOWN} more in the log")
    sys.stdout.flush()
    status = record.get("status") or f"exit {result.returncode}"
    raise WorkflowError(f"{command} checks {status}; push blocked")


def pre_push(lines: list[str], remote_name: str | None = None) -> None:
    root = repository()
    updates = []
    for line in lines:
        fields = line.split()
        if len(fields) != 4:
            raise WorkflowError("Malformed Git pre-push ref update")
        _, local_object, remote_ref, remote_object = fields
        if set(local_object) == {"0"}:
            continue
        commit = git("rev-parse", f"{local_object}^{{commit}}")
        # A release tag's preflight already required the full suite at this exact commit, so its
        # history is not re-checked; other refs in the same push still are.
        release = remote_ref.startswith("refs/tags/v")
        paths = [] if release else changed_paths(commit, remote_object, remote_name)
        updates.append((remote_ref, commit, paths))
    if not updates:
        return
    current = snapshot(root)
    needs_native = False
    needs_kit = False
    needs_tooling = False
    for ref, commit, paths in updates:
        native = any(path.startswith("apple/") for path in paths)
        needs_kit |= any(path.startswith("apple/CauldronKit/") for path in paths)
        tooling = any(path.startswith(("tools/", ".githooks/")) for path in paths)
        release = ref.startswith("refs/tags/v")
        if native or tooling or release:
            if commit != current["head"] or current["dirty"]:
                raise WorkflowError("Validate/push one clean checked-out revision at a time; user files were not changed.")
        if release:
            label = ref.removeprefix("refs/tags/")
            if not re.fullmatch(r"v\d+\.\d+\.\d+", label):
                raise WorkflowError(f"Unsupported release tag: {label}")
            record = read_json(state_directory(root) / "releases" / f"{label}.json")
            if not (
                record.get("version") == 1 and record.get("status") == "passed"
                and record.get("head") == commit and record.get("tree") == current["tree"]
                and record.get("label") == label and record.get("artifacts")
                and full_checks_exist(commit)
            ):
                raise WorkflowError(f"Missing or stale release preflight for {label}; run tools/release.py preflight first.")
        needs_native |= native
        needs_tooling |= tooling
    # CI's required checks are the gate for the full suite, so a native push only lints, plus
    # CauldronKit's tests when the package changed. Release tags still need full evidence above.
    if needs_native:
        subprocess.run(["make", "-C", "apple", "lint"], cwd=root, env=child_environment(), check=True)
    if needs_kit:
        recorded_check(root, "package", current)
    if needs_tooling:
        recorded_check(root, "tooling", current)
    if snapshot(root) != current:
        raise WorkflowError("Checkout changed during pre-push validation; validate the new revision")
    print("Pre-push validation passed; this hook did not push anything.")


def install() -> None:
    root = repository()
    desired = TOOLS.parent / ".githooks"
    existing = subprocess.run(
        ["git", "config", "--get", "core.hooksPath"], cwd=root,
        text=True, capture_output=True,
    ).stdout.strip()
    if existing:
        path = Path(existing).expanduser()
        if not path.is_absolute():
            path = root / path
        if path.resolve() != desired.resolve():
            raise WorkflowError(f"Existing hooks preserved: {existing}. Integrate them explicitly before installing.")
    else:
        default = Path(git("rev-parse", "--git-path", "hooks", cwd=root))
        if not default.is_absolute():
            default = root / default
        custom = sorted(path.name for path in default.glob("*")
                        if path.is_file() and not path.name.endswith(".sample") and os.access(path, os.X_OK))
        if custom:
            raise WorkflowError(f"Existing default hooks preserved: {', '.join(custom)}. Integrate them explicitly before installing.")
    for name in ("pre-commit", "pre-push"):
        if not os.access(desired / name, os.X_OK):
            raise WorkflowError(f"Missing executable hook: {desired / name}")
    git("config", "--local", "core.hooksPath", str(desired.resolve()), cwd=root)
    print(f"Installed repository-local hooks from {desired}; custom hook files were not overwritten.")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("install")
    sub.add_parser("pre-commit")
    push = sub.add_parser("pre-push")
    push.add_argument("remote", nargs="?")
    push.add_argument("url", nargs="?")
    lint = sub.add_parser("lint-native")
    lint.add_argument("--policy", choices=("all", "store", "buttons", "colors", "copy", "project"), default="all")
    args = parser.parse_args()
    try:
        if args.command == "install":
            install()
        elif args.command == "pre-commit":
            pre_commit()
        elif args.command == "pre-push":
            pre_push(sys.stdin.read().splitlines(), args.remote)
        else:
            lint_native(args.policy)
        return 0
    except (WorkflowError, OSError, subprocess.CalledProcessError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
