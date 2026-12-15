from __future__ import annotations

import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import sys
import unittest


SOURCE = Path(__file__).resolve().parents[1]


class ReleaseCLITests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name) / "repo"
        self.root.mkdir()
        (self.root / "tools").mkdir()
        (self.root / "tools/workflow_support.py").write_bytes((SOURCE / "workflow_support.py").read_bytes())
        (self.root / "tools/release.py").write_bytes((SOURCE / "release.py").read_bytes())
        (self.root / "tools/tests").mkdir()
        (self.root / "apple/Cauldron.xcodeproj").mkdir(parents=True)
        (self.root / "apple/Cauldron").mkdir()
        (self.root / "apple/project.yml").write_text('MARKETING_VERSION: "1.2.3"\n')
        (self.root / "apple/Cauldron.xcodeproj/project.pbxproj").write_text(
            "MARKETING_VERSION = 1.2.3;\nMARKETING_VERSION = 1.2.3;\n"
        )
        self.model = self.root / "apple/Cauldron/Recipe.swift"
        self.model.write_text("@Model final class Recipe {}\n")
        self.git("init", "-q")
        self.git("config", "user.name", "Release Test")
        self.git("config", "user.email", "release@example.test")
        self.git("config", "maintenance.auto", "false")
        self.git("config", "gc.auto", "0")
        self.commit()
        self.git("tag", "v1.2.2")
        self.bin = Path(self.temp.name) / "bin"
        self.bin.mkdir()
        self._fake_tools()
        self.env = {**os.environ, "PATH": f"{self.bin}{os.pathsep}{os.environ['PATH']}"}
        self.debug_record = self.build_cli("Debug")
        self.release_record = self.build_cli("Release")
        self.debug = Path(self.debug_record["artifact"]["path"])
        self.release = Path(self.release_record["artifact"]["path"])

    def tearDown(self):
        self.temp.cleanup()

    @property
    def state(self):
        common = subprocess.run(["git", "rev-parse", "--git-common-dir"], cwd=self.root,
                                text=True, capture_output=True, check=True).stdout.strip()
        return (self.root / common / "cauldron").resolve()

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.root, text=True, capture_output=True, check=True)

    def commit(self):
        self.git("add", ".")
        self.git("commit", "-qm", "snapshot")

    def _fake_tools(self):
        codesign = self.bin / "codesign"
        codesign.write_text('''#!/bin/sh
if [ "$1" = "--verify" ]; then exit 0; fi
cat "$4/entitlements.plist"
''')
        codesign.chmod(0o755)
        xcodebuild = self.bin / "xcodebuild"
        xcodebuild.write_text('''#!/bin/sh
if [ "${FAKE_XCODEBUILD_FAIL:-}" = "1" ]; then echo "injected build failure"; exit 7; fi
derived=""
configuration=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -derivedDataPath) derived="$2"; shift 2 ;;
    -configuration) configuration="$2"; shift 2 ;;
    *) shift ;;
  esac
done
app="$derived/Build/Products/$configuration/Cauldron.app"
mkdir -p "$app/Contents"
env="Development"
if [ "$configuration" != "Debug" ]; then env="Production"; fi
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key>
	<string>computer.srcery.cauldron</string>
	<key>CFBundleShortVersionString</key>
	<string>1.2.3</string>
</dict>
</plist>
PLIST
cat > "$app/entitlements.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.developer.team-identifier</key>
	<string>5U2B7W5F39</string>
	<key>com.apple.developer.icloud-container-environment</key>
	<string>$env</string>
	<key>com.apple.developer.icloud-container-identifiers</key>
	<array>
		<string>iCloud.computer.srcery.cauldron</string>
	</array>
</dict>
</plist>
PLIST
''')
        xcodebuild.chmod(0o755)

    def run_cli(self, *args, check=True):
        return subprocess.run(["python3", "-B", "tools/release.py", *map(str, args)], cwd=self.root,
                              env=self.env, text=True, capture_output=True, check=check)

    def build_cli(self, configuration, *, check=True, fail=False):
        env = {**self.env, **({"FAKE_XCODEBUILD_FAIL": "1"} if fail else {})}
        result = subprocess.run(["python3", "-B", "tools/release.py", "build", "--configuration", configuration],
                                cwd=self.root, env=env, text=True, capture_output=True, check=check)
        return result if not check else json.loads(result.stdout)

    def add_full_check_record(self, *, counts=None, head=None):
        head = head or self.git("rev-parse", "HEAD").stdout.strip()
        snap = {"head": head, "tree": self.git("rev-parse", "HEAD^{tree}").stdout.strip(),
                "dirty": False, "worktree": str(self.root)}
        record = {"version": 1, "kind": "checks", "scope": "full", "status": "passed",
                  "reproducible": True, "before": snap, "after": dict(snap),
                  "counts": counts or {"package": 1, "macos": 1, "ios": 1},
                  "lint": True, "tooling": True, "startedAt": 1}
        path = self.state / "runs/test/result.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(record))

    def apps(self):
        return ["--debug-app", self.debug, "--release-app", self.release]

    def test_preflight_success_requires_exact_records_and_passes(self):
        self.add_full_check_record()
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["status"], "passed")
        self.assertTrue((self.state / "releases/v1.2.3.json").exists())

    def test_plan_is_read_only_advisory_and_dirty_edits_are_excluded(self):
        self.model.write_text('@Model final class Recipe { var committed = "yes" }\n')
        self.commit()
        before = {path.relative_to(self.root): path.read_bytes() for path in self.root.rglob("*") if path.is_file()}
        result = self.run_cli("plan", "v1.2.3")
        plan = json.loads(result.stdout)
        self.assertEqual(plan["status"], "advisory")
        self.assertEqual(plan["schemaSourcePaths"], ["apple/Cauldron/Recipe.swift"])
        self.assertEqual(plan["requiredEvidence"], ["initialized", "deployed or production-current"])
        after = {path.relative_to(self.root): path.read_bytes() for path in self.root.rglob("*") if path.is_file()}
        self.assertEqual(after, before)
        self.model.write_text("@Model final class Recipe { var changed = true }\n")
        self.git("add", str(self.model.relative_to(self.root)))
        self.model.write_text("@Model final class Recipe { var stagedAndChanged = true }\n")
        (self.root / "untracked-model.swift").write_text("@Model final class Extra {}\n")
        dirty = json.loads(self.run_cli("plan").stdout)
        self.assertEqual(dirty["workingTree"], "dirty")
        self.assertIn("committed HEAD only", dirty["scope"])
        self.assertEqual(dirty["schemaSourcePaths"], plan["schemaSourcePaths"])
        self.assertIn("staged, unstaged, and untracked", dirty["warning"])
        self.assertEqual(json.loads(self.run_cli("plan", "v9.9.9").stdout)["requestedVersionMatches"], False)

    def test_bump_changes_only_the_version_lines(self):
        project = self.root / "apple/project.yml"
        pbxproj = self.root / "apple/Cauldron.xcodeproj/project.pbxproj"
        project.write_text('settings:\n  MARKETING_VERSION: "1.2.3"\n  Info: $(MARKETING_VERSION)\n')
        pbxproj.write_text("\t\tB = 2;\n\t\t\t\tMARKETING_VERSION = 1.2.3;\n\t\tA = 1;\n\t\t\t\tMARKETING_VERSION = 1.2.3;\n")
        result = json.loads(self.run_cli("bump", "1.2.4").stdout)
        self.assertEqual((result["from"], result["to"]), ("1.2.3", "1.2.4"))
        self.assertEqual(project.read_text(), 'settings:\n  MARKETING_VERSION: "1.2.4"\n  Info: $(MARKETING_VERSION)\n')
        self.assertEqual(pbxproj.read_text(), "\t\tB = 2;\n\t\t\t\tMARKETING_VERSION = 1.2.4;\n\t\tA = 1;\n\t\t\t\tMARKETING_VERSION = 1.2.4;\n")
        self.assertEqual(self.run_cli("bump", "v1.2.4", check=False).returncode, 1)
        self.assertEqual(self.run_cli("bump", "1.2", check=False).returncode, 1)

    def test_plan_in_fresh_repository_does_not_create_evidence_or_touch_git_files(self):
        fresh = Path(self.temp.name) / "fresh"
        (fresh / "tools").mkdir(parents=True)
        (fresh / "tools/workflow_support.py").write_bytes((SOURCE / "workflow_support.py").read_bytes())
        (fresh / "tools/release.py").write_bytes((SOURCE / "release.py").read_bytes())
        (fresh / "apple/Cauldron.xcodeproj").mkdir(parents=True)
        (fresh / "apple/Cauldron").mkdir()
        (fresh / "apple/project.yml").write_text('MARKETING_VERSION: "1.2.3"\n')
        (fresh / "apple/Cauldron.xcodeproj/project.pbxproj").write_text("MARKETING_VERSION = 1.2.3;\n")
        (fresh / "apple/Cauldron/Recipe.swift").write_text("@Model final class Recipe {}\n")
        subprocess.run(["git", "init", "-q"], cwd=fresh, check=True)
        subprocess.run(["git", "config", "user.name", "Plan Test"], cwd=fresh, check=True)
        subprocess.run(["git", "config", "user.email", "plan@example.test"], cwd=fresh, check=True)
        subprocess.run(["git", "config", "maintenance.auto", "false"], cwd=fresh, check=True)
        subprocess.run(["git", "config", "gc.auto", "0"], cwd=fresh, check=True)
        subprocess.run(["git", "add", "."], cwd=fresh, check=True)
        subprocess.run(["git", "commit", "-qm", "fixture"], cwd=fresh, check=True)
        subprocess.run(["git", "tag", "v1.2.2"], cwd=fresh, check=True)
        git_files_before = {path.relative_to(fresh / ".git"): path.read_bytes()
                            for path in (fresh / ".git").rglob("*") if path.is_file()}
        result = subprocess.run(["python3", "-B", "tools/release.py", "plan"], cwd=fresh,
                                text=True, capture_output=True, check=True)
        self.assertEqual(json.loads(result.stdout)["status"], "advisory")
        self.assertFalse((fresh / ".git/cauldron").exists())
        git_files_after = {path.relative_to(fresh / ".git"): path.read_bytes()
                           for path in (fresh / ".git").rglob("*") if path.is_file()}
        self.assertEqual(git_files_after, git_files_before)

    def test_rejects_wrong_environment_and_artifact_mutation(self):
        self.add_full_check_record()
        entitlements = self.debug / "entitlements.plist"
        data = plistlib.loads(entitlements.read_bytes())
        data["com.apple.developer.icloud-container-environment"] = "Production"
        entitlements.write_bytes(plistlib.dumps(data))
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("entitlement", result.stderr)

    def test_rejects_missing_cloudkit_environment_entitlement(self):
        data = plistlib.loads((self.debug / "entitlements.plist").read_bytes())
        del data["com.apple.developer.icloud-container-environment"]
        (self.debug / "entitlements.plist").write_bytes(plistlib.dumps(data))
        self.add_full_check_record()
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("icloud-container-environment", result.stderr)

    def test_rejects_artifact_tampering_after_build(self):
        self.add_full_check_record()
        resources = self.debug / "Contents/Resources"
        resources.mkdir()
        (resources / "payload").write_text("mutated")
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertIn("build provenance", result.stderr)

    def test_rejects_check_record_from_another_head(self):
        self.add_full_check_record(head="0" * 40)
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertIn("full check evidence", result.stderr)

    def test_rejects_missing_full_tests_or_zero_counts(self):
        self.add_full_check_record(counts={"package": 0, "macos": 4, "ios": 2})
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertIn("full check evidence", result.stderr)

    def test_rejects_dirty_tree_and_existing_tag(self):
        self.add_full_check_record()
        (self.root / "untracked").write_text("dirty")
        self.assertIn("clean checkout", self.run_cli("preflight", "v1.2.3", *self.apps(), check=False).stderr)
        (self.root / "untracked").unlink()
        self.git("tag", "v1.2.3")
        self.assertIn("Tag already exists", self.run_cli("preflight", "v1.2.3", *self.apps(), check=False).stderr)

    def test_model_change_requires_current_human_init_then_deployment(self):
        self.model.write_text("@Model final class Recipe { var title: String = \"\" }\n")
        self.commit()
        self.debug_record = self.build_cli("Debug")
        self.release_record = self.build_cli("Release")
        self.debug = Path(self.debug_record["artifact"]["path"])
        self.release = Path(self.release_record["artifact"]["path"])
        self.add_full_check_record()
        self.assertIn("Missing or stale initialized", self.run_cli("preflight", "v1.2.3", *self.apps(), check=False).stderr)
        self.assertIn("requires matching initialization", self.run_cli(
            "record-schema", "v1.2.3", "--phase", "deployed", "--note", "approved", check=False
        ).stderr)
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initialized locally")
        self.assertIn("Missing or stale deployed", self.run_cli("preflight", "v1.2.3", *self.apps(), check=False).stderr)
        self.run_cli("record-schema", "v1.2.3", "--phase", "deployed", "--note", "Deployed manually")
        self.assertEqual(json.loads(self.run_cli("preflight", "v1.2.3", *self.apps()).stdout)["status"], "passed")

    def prepare_schema_change(self):
        self.model.write_text('@Model final class Recipe { var title: String = "" }\n')
        self.commit()
        self.debug_record = self.build_cli("Debug")
        self.release_record = self.build_cli("Release")
        self.debug = Path(self.debug_record["artifact"]["path"])
        self.release = Path(self.release_record["artifact"]["path"])
        self.add_full_check_record()

    def test_production_current_attestation_is_explicit_and_satisfies_preflight(self):
        self.prepare_schema_change()
        missing_init = self.run_cli("record-schema", "v1.2.3", "--phase", "production-current",
                                    "--note", "Console shows no pending production changes", check=False)
        self.assertNotEqual(missing_init.returncode, 0)
        self.assertIn("matching initialization", missing_init.stderr)
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initializer succeeded")
        self.run_cli("record-schema", "v1.2.3", "--phase", "production-current",
                     "--note", "Console shows nothing to deploy")
        result = json.loads(self.run_cli("preflight", "v1.2.3", *self.apps()).stdout)
        self.assertEqual(result["schema"]["status"], "initialized; production confirmed current")
        self.assertEqual(result["schema"]["productionEvidencePhase"], "production-current")
        self.assertEqual(len(result["schema"]["attestations"]), 2)

    def test_production_current_rejects_malformed_or_earlier_initialization_time(self):
        self.prepare_schema_change()
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initializer succeeded")
        schema_dir = self.state / "schemas"
        init_path = next(schema_dir.glob("initialized-*.json"))
        initialized = json.loads(init_path.read_text())
        initialized["createdAt"] = 200
        init_path.write_text(json.dumps(initialized))
        current = self.run_cli("record-schema", "v1.2.3", "--phase", "production-current",
                               "--note", "No pending changes")
        current_record = json.loads(current.stdout)
        current_path = next(schema_dir.glob("production-current-*.json"))
        current_record["createdAt"] = 100
        current_path.write_text(json.dumps(current_record))
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("production-current", result.stderr)

    def test_production_current_rejects_stale_identity_and_malformed_record(self):
        self.prepare_schema_change()
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initializer succeeded")
        self.run_cli("record-schema", "v1.2.3", "--phase", "production-current",
                     "--note", "Console shows nothing to deploy")
        current = next((self.state / "schemas").glob("production-current-*.json"))
        original = json.loads(current.read_text())
        for key, invalid in (("head", "0" * 40), ("release", "v9.9.9"),
                             ("fingerprint", "0" * 64), ("note", ""), ("id", "")):
            with self.subTest(field=key):
                record = dict(original)
                record[key] = invalid
                current.write_text(json.dumps(record))
                result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
                self.assertNotEqual(result.returncode, 0)

    def test_production_evidence_rejects_future_timestamps_and_boolean_version(self):
        self.prepare_schema_change()
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initializer succeeded")
        self.run_cli("record-schema", "v1.2.3", "--phase", "production-current",
                     "--note", "Console shows nothing to deploy")
        schemas = self.state / "schemas"
        init = next(schemas.glob("initialized-*.json"))
        production = next(schemas.glob("production-current-*.json"))
        original_init = json.loads(init.read_text())
        original_production = json.loads(production.read_text())
        for field, path, original in (("initialized", init, original_init),
                                      ("production-current", production, original_production)):
            with self.subTest(phase=field):
                record = dict(original)
                record["createdAt"] = 4102444800
                path.write_text(json.dumps(record))
                if field == "initialized":
                    current = dict(original_production)
                    current["createdAt"] = 4102444801
                    production.write_text(json.dumps(current))
                result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
                self.assertNotEqual(result.returncode, 0)
                init.write_text(json.dumps(original_init))
                production.write_text(json.dumps(original_production))
        malformed = dict(original_init)
        malformed["version"] = True
        init.write_text(json.dumps(malformed))
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertNotEqual(result.returncode, 0)

    def test_recording_production_requires_strict_initialized_record(self):
        self.prepare_schema_change()
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initializer succeeded")
        init = next((self.state / "schemas").glob("initialized-*.json"))
        original = json.loads(init.read_text())
        for field, invalid in (("version", 999), ("note", {"text": "initialized"}),
                               ("author", ["Release Test"]), ("createdAt", True),
                               ("createdAt", float("inf"))):
            with self.subTest(field=field, invalid=invalid):
                record = dict(original)
                record[field] = invalid
                init.write_text(json.dumps(record))
                result = self.run_cli("record-schema", "v1.2.3", "--phase", "production-current",
                                      "--note", "Console shows nothing to deploy", check=False)
                self.assertNotEqual(result.returncode, 0)

    def test_reinitialization_invalidates_older_production_confirmation(self):
        self.prepare_schema_change()
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initializer succeeded")
        self.run_cli("record-schema", "v1.2.3", "--phase", "production-current",
                     "--note", "Console shows nothing to deploy")
        schemas = self.state / "schemas"
        production_path = next(schemas.glob("production-current-*.json"))
        production = json.loads(production_path.read_text())
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initialized again")
        initialized = json.loads(next(schemas.glob("initialized-*.json")).read_text())
        self.assertGreater(initialized["createdAt"], production["createdAt"])
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("production-current", result.stderr)

    def test_production_current_rejects_stale_release_and_unknown_programmatic_phase(self):
        self.prepare_schema_change()
        invalid = self.run_cli("record-schema", "v1.2.3", "--phase", "production-current",
                               "--note", "No pending changes", check=False)
        self.assertNotEqual(invalid.returncode, 0)
        from importlib.util import module_from_spec, spec_from_file_location
        sys.path.insert(0, str(SOURCE))
        spec = spec_from_file_location("release_module", SOURCE / "release.py")
        release = module_from_spec(spec)
        spec.loader.exec_module(release)
        with self.assertRaises(release.support.WorkflowError):
            release.attest("unknown", "v1.2.3", "note")
        sys.path.remove(str(SOURCE))

    def test_rejects_provenance_from_another_revision(self):
        self.add_full_check_record()
        # Retain a valid artifact but replace its provenance head with another revision.
        path = next((self.state / "builds").glob("debug-*.json"))
        record = json.loads(path.read_text())
        record["head"] = "0" * 40
        path.write_text(json.dumps(record))
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertIn("build provenance", result.stderr)

    def test_build_failure_is_ledgered_with_log_and_consecutive_builds_are_isolated(self):
        manifest_count = len(list((self.state / "builds").glob("*.json")))
        failure = self.build_cli("Debug", check=False, fail=True)
        self.assertNotEqual(failure.returncode, 0)
        ledgers = [record for _, record in self.run_records()
                   if record.get("kind") == "release-build" and record.get("status") == "build-failed"]
        failed = ledgers[-1]
        self.assertEqual(failed["status"], "build-failed")
        self.assertTrue(Path(failed["log"]).is_file())
        self.assertEqual(len(list((self.state / "builds").glob("*.json"))), manifest_count)
        first = self.debug_record
        second = self.build_cli("Debug")
        self.assertNotEqual(first["artifact"]["path"], second["artifact"]["path"])
        self.assertNotEqual(first["runRecord"], second["runRecord"])
        # A manifest cannot borrow one build's path while retaining another build's ledger.
        manifest = Path(second["record"])
        data = json.loads(manifest.read_text())
        data["artifact"]["path"] = first["artifact"]["path"]
        manifest.write_text(json.dumps(data))
        Path(first["record"]).unlink()
        self.add_full_check_record()
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertIn("build provenance", result.stderr)

    def newer_build(self, configuration):
        # Build records are ordered by createdAt; keep the next one strictly newer.
        record = self.build_cli(configuration)
        manifest = Path(record["record"])
        data = json.loads(manifest.read_text())
        data["createdAt"] += 10
        manifest.write_text(json.dumps(data))
        return record

    def test_auto_selection_takes_newest_verified_builds_and_names_them(self):
        self.add_full_check_record()
        newest = self.newer_build("Debug")
        result = self.run_cli("preflight", "v1.2.3", check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        artifacts = {Path(item["path"]).parent.name: item for item in json.loads(result.stdout)["artifacts"]}
        self.assertEqual(artifacts["Debug"]["buildRecord"], newest["id"])
        self.assertEqual(artifacts["Release"]["buildRecord"], self.release_record["id"])
        self.assertIn(newest["record"], result.stderr)
        self.assertIn(self.release_record["record"], result.stderr)
        head = self.git("rev-parse", "HEAD").stdout.strip()
        self.assertIn(f"git tag v1.2.3 {head}", result.stderr)
        self.assertIn("git push origin v1.2.3", result.stderr)
        self.assertEqual(self.git("tag", "--list", "v1.2.3").stdout.strip(), "")

    def test_auto_selection_skips_modified_and_deleted_bundles_then_names_the_build(self):
        self.add_full_check_record()
        newest = self.newer_build("Debug")
        (Path(newest["artifact"]["path"]) / "Contents/payload").write_text("mutated")
        result = self.run_cli("preflight", "v1.2.3", check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        debug = next(item for item in json.loads(result.stdout)["artifacts"] if item["environment"] == "Development")
        self.assertEqual(debug["buildRecord"], self.debug_record["id"])
        self.assertIn(newest["record"], result.stderr)
        shutil.rmtree(self.debug)
        result = self.run_cli("preflight", "v1.2.3", check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("python3 -B tools/release.py build --configuration Debug", result.stderr)
        self.assertNotIn("git tag", result.stderr)

    def test_auto_selection_rejects_stale_and_mismatched_records(self):
        self.add_full_check_record()
        for field in ("head", "tree"):
            with self.subTest(field=field):
                manifest = Path(self.release_record["record"])
                original = manifest.read_text()
                record = json.loads(original)
                record[field] = "0" * 40
                manifest.write_text(json.dumps(record))
                result = self.run_cli("preflight", "v1.2.3", check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("python3 -B tools/release.py build --configuration Release", result.stderr)
                manifest.write_text(original)
        # A record pointing at another configuration's verified bundle is not a Release build.
        manifest = Path(self.release_record["record"])
        record = json.loads(manifest.read_text())
        record["artifact"] = self.debug_record["artifact"]
        manifest.write_text(json.dumps(record))
        result = self.run_cli("preflight", "v1.2.3", check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("--configuration Release", result.stderr)
        # Records from an earlier commit are stale once HEAD moves.
        (self.root / "notes.txt").write_text("later\n")
        self.commit()
        self.add_full_check_record()
        result = self.run_cli("preflight", "v1.2.3", check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("python3 -B tools/release.py build --configuration Debug", result.stderr)

    def test_explicit_paths_win_over_newer_builds_and_never_fall_back(self):
        self.add_full_check_record()
        self.newer_build("Debug")
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        debug = next(item for item in json.loads(result.stdout)["artifacts"] if item["environment"] == "Development")
        self.assertEqual(debug["buildRecord"], self.debug_record["id"])
        (self.debug / "Contents/payload").write_text("mutated")
        result = self.run_cli("preflight", "v1.2.3", *self.apps(), check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("build provenance", result.stderr)

    def test_plan_gate_stops_on_version_dirty_tree_and_missing_schema_evidence(self):
        self.assertEqual(self.run_cli("plan", "v1.2.3", "--gate", check=False).returncode, 0)
        mismatch = self.run_cli("plan", "v9.9.9", "--gate", check=False)
        self.assertNotEqual(mismatch.returncode, 0)
        self.assertIn("v9.9.9", mismatch.stderr)
        (self.root / "untracked").write_text("dirty")
        dirty = self.run_cli("plan", "v1.2.3", "--gate", check=False)
        self.assertNotEqual(dirty.returncode, 0)
        self.assertIn("clean", dirty.stderr)
        (self.root / "untracked").unlink()
        self.model.write_text('@Model final class Recipe { var title: String = "" }\n')
        self.commit()
        missing = self.run_cli("plan", "v1.2.3", "--gate", check=False)
        self.assertNotEqual(missing.returncode, 0)
        self.assertIn("--phase initialized", missing.stderr)
        self.assertIn("Deploy Schema Changes", missing.stderr)
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initializer succeeded")
        self.assertNotEqual(self.run_cli("plan", "v1.2.3", "--gate", check=False).returncode, 0)
        self.run_cli("record-schema", "v1.2.3", "--phase", "production-current", "--note", "Nothing to deploy")
        passed = self.run_cli("plan", "v1.2.3", "--gate", check=False)
        self.assertEqual(passed.returncode, 0, passed.stderr)
        self.assertEqual(self.run_cli("plan", "--gate", check=False).returncode, 2)

    def debug_choice(self, *paths):
        result = self.run_cli("preflight", "v1.2.3", *paths, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        artifact = next(item for item in json.loads(result.stdout)["artifacts"] if item["environment"] == "Development")
        return artifact["buildRecord"], result.stderr

    def test_auto_selection_needs_the_run_that_wrote_the_record(self):
        self.add_full_check_record()
        newest = self.newer_build("Debug")
        run = Path(newest["runRecord"])
        original = run.read_text()
        for case in ("missing", "failed", "other-build"):
            with self.subTest(case=case):
                record = json.loads(original)
                if case == "missing":
                    run.unlink()
                else:
                    if case == "failed":
                        record["status"] = "build-failed"
                    else:
                        record["buildRecord"] = self.debug_record["id"]
                    run.write_text(json.dumps(record))
                chosen, stderr = self.debug_choice()
                self.assertEqual(chosen, self.debug_record["id"])
                self.assertIn(f"skipped Debug build record {newest['record']}", stderr)
                run.write_text(original)

    def test_auto_selection_rejects_a_record_copied_under_a_new_id(self):
        self.add_full_check_record()
        source = json.loads(Path(self.debug_record["record"]).read_text())
        for renamed in (True, False):
            with self.subTest(id_renamed=renamed):
                copy = dict(source, createdAt=source["createdAt"] + 50)
                if renamed:
                    copy["id"] = "f" * 32
                copy_path = self.state / "builds" / f"debug-{'f' * 32}.json"
                copy_path.write_text(json.dumps(copy))
                chosen, stderr = self.debug_choice()
                self.assertEqual(chosen, self.debug_record["id"])
                self.assertIn(f"skipped Debug build record {copy_path}", stderr)
                copy_path.unlink()

    def test_malformed_records_are_skipped_in_both_modes(self):
        self.add_full_check_record()
        builds = self.state / "builds"
        (builds / "debug-garbage.json").write_text("{not json")
        (builds / "debug-list.json").write_text("[]")
        newest = self.newer_build("Debug")
        manifest = Path(newest["record"])
        run = Path(newest["runRecord"])
        manifest_text, run_text = manifest.read_text(), run.read_text()
        for case in ("runRecord-number", "runRecord-list", "run-artifact-string", "run-before-list", "run-not-json"):
            with self.subTest(case=case):
                record, run_record = json.loads(manifest_text), json.loads(run_text)
                if case.startswith("runRecord"):
                    record["runRecord"] = 123 if case == "runRecord-number" else ["x"]
                elif case == "run-artifact-string":
                    run_record["artifact"] = "bundle"
                elif case == "run-before-list":
                    run_record["before"] = []
                manifest.write_text(json.dumps(record))
                run.write_text("{not json" if case == "run-not-json" else json.dumps(run_record))
                chosen, stderr = self.debug_choice()
                self.assertEqual(chosen, self.debug_record["id"])
                self.assertIn(f"skipped Debug build record {manifest}", stderr)
                self.assertEqual(self.debug_choice(*self.apps())[0], self.debug_record["id"])
                explicit = self.run_cli("preflight", "v1.2.3", "--debug-app", newest["artifact"]["path"],
                                        "--release-app", self.release, check=False)
                self.assertEqual(explicit.returncode, 1, explicit.stderr)
                self.assertIn("build provenance", explicit.stderr)
                self.assertNotIn("Traceback", explicit.stderr)
                manifest.write_text(manifest_text)
                run.write_text(run_text)

    def git_and_state_files(self):
        git_dir = self.root / ".git"
        return {path.relative_to(git_dir): path.read_bytes() for path in git_dir.rglob("*") if path.is_file()}

    def test_plan_gate_writes_nothing_and_fails_on_tag_and_generated_version(self):
        before = self.git_and_state_files()
        self.assertEqual(self.run_cli("plan", "v1.2.3", "--gate", check=False).returncode, 0)
        self.assertEqual(self.run_cli("plan", "v9.9.9", "--gate", check=False).returncode, 1)
        self.assertEqual(self.git_and_state_files(), before)
        self.git("tag", "v1.2.3")
        tagged = self.run_cli("plan", "v1.2.3", "--gate", check=False)
        self.assertEqual(tagged.returncode, 1)
        self.assertIn("Tag already exists: v1.2.3", tagged.stderr)
        self.git("tag", "-d", "v1.2.3")
        (self.root / "apple/Cauldron.xcodeproj/project.pbxproj").write_text("MARKETING_VERSION = 1.2.4;\n")
        self.commit()
        mismatch = self.run_cli("plan", "v1.2.3", "--gate", check=False)
        self.assertEqual(mismatch.returncode, 1)
        self.assertIn("generated project versions differ", mismatch.stderr)

    def test_plan_gate_prints_only_the_schema_steps_still_needed(self):
        self.model.write_text('@Model final class Recipe { var title: String = "" }\n')
        self.commit()
        command = "python3 -B tools/release.py record-schema v1.2.3"
        missing = self.run_cli("plan", "v1.2.3", "--gate", check=False)
        self.assertIn(f"{command} --phase initialized", missing.stderr)
        self.assertIn(f"{command} --phase production-current", missing.stderr)
        self.run_cli("record-schema", "v1.2.3", "--phase", "initialized", "--note", "Initializer succeeded")
        production = self.run_cli("plan", "v1.2.3", "--gate", check=False)
        self.assertEqual(production.returncode, 1)
        self.assertNotIn("--phase initialized", production.stderr)
        self.assertNotIn("Missing or stale initialized", production.stderr)
        self.assertIn("Deploy Schema Changes", production.stderr)
        self.assertIn(f"{command} --phase deployed", production.stderr)
        self.assertIn(f"{command} --phase production-current", production.stderr)

    def make(self, *args, env=None):
        environment = {key: value for key, value in (env or self.env).items()
                       if key not in {"MAKEFLAGS", "MFLAGS", "MAKELEVEL"}}
        return subprocess.run(["make", "-C", "apple", *args], cwd=self.root, env=environment,
                              text=True, capture_output=True, check=False)

    def install_makefile(self):
        (self.root / "apple/Makefile").write_bytes((SOURCE.parent / "apple/Makefile").read_bytes())

    @unittest.skipUnless(shutil.which("make"), "make is not installed")
    def test_release_candidate_runs_each_step_in_order_and_stops_at_the_first_failure(self):
        self.install_makefile()
        log = Path(self.temp.name) / "steps.log"
        fake = (
            "import os, sys\n"
            "step = ' '.join([os.path.basename(__file__), *sys.argv[1:]])\n"
            "open(os.environ['CANDIDATE_LOG'], 'a').write(step + '\\n')\n"
            "sys.exit(1 if os.environ.get('CANDIDATE_FAIL') == step else 0)\n"
        )
        for name in ("release.py", "checks.py"):
            (self.root / "tools" / name).write_text(fake)
        steps = ["release.py plan v1.2.3 --gate", "checks.py ready",
                 "release.py build --configuration Debug", "release.py build --configuration Release",
                 "release.py preflight v1.2.3"]
        for index, failing in enumerate([None, *steps]):
            with self.subTest(failing=failing):
                log.write_text("")
                env = {**self.env, "CANDIDATE_LOG": str(log), "CANDIDATE_FAIL": failing or ""}
                result = self.make("release-candidate", "VERSION=v1.2.3", env=env)
                self.assertEqual(result.returncode == 0, failing is None, result.stdout + result.stderr)
                self.assertEqual(log.read_text().splitlines(), steps if failing is None else steps[:index])
        result = self.make("release-candidate")
        self.assertNotEqual(result.returncode, 0)

    @unittest.skipUnless(shutil.which("make"), "make is not installed")
    def test_release_candidate_end_to_end_prints_tag_commands_without_tagging(self):
        self.install_makefile()
        (self.root / "tools/checks.py").write_text(
            "import sys, time\n"
            "from pathlib import Path\n"
            "sys.path.insert(0, str(Path(__file__).parent))\n"
            "import workflow_support as support\n"
            "root = support.repository()\n"
            "snap = support.snapshot(root)\n"
            "support.write_json(support.state_directory(root) / 'runs/fake-ready/result.json', {\n"
            "    'version': 1, 'kind': 'checks', 'scope': 'full', 'status': 'passed', 'reproducible': True,\n"
            "    'before': snap, 'after': dict(snap), 'counts': {'package': 1, 'macos': 1, 'ios': 1},\n"
            "    'lint': True, 'tooling': True, 'startedAt': time.time()})\n"
        )
        self.commit()
        result = self.make("release-candidate", "VERSION=v1.2.3")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        head = self.git("rev-parse", "HEAD").stdout.strip()
        self.assertIn(f"git tag v1.2.3 {head}", result.stderr)
        self.assertIn("git push origin v1.2.3", result.stderr)
        self.assertEqual(self.git("tag", "--list", "v1.2.3").stdout.strip(), "")
        release = json.loads((self.state / "releases/v1.2.3.json").read_text())
        self.assertEqual(release["head"], head)

    def run_records(self):
        return [(path, json.loads(path.read_text())) for path in (self.state / "runs").glob("*/result.json")]


if __name__ == "__main__":
    unittest.main()
