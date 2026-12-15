"""Hook checks use staged content and never rewrite a developer's checkout."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest import mock

TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
import hooks  # noqa: E402


class HookTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="cauldron-hooks-test-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.git("init", "-b", "main")
        self.git("config", "user.email", "test@example.invalid")
        self.git("config", "user.name", "Test")
        (self.root / "README").write_text("base\n")
        self.git("add", "README")
        self.git("commit", "-m", "base")
        self.base = self.git("rev-parse", "HEAD")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, stderr=subprocess.DEVNULL, text=True).strip()

    def command(self, *args, stdin="", environment=None):
        return subprocess.run(
            [sys.executable, "-B", str(TOOLS / "hooks.py"), *args],
            cwd=self.root, capture_output=True, text=True, input=stdin,
            env=environment or os.environ.copy(),
        )

    def test_staged_json_not_working_copy_is_checked_and_nothing_rewritten(self):
        path = self.root / "data.json"
        path.write_text("{broken")
        self.git("add", "data.json")
        path.write_text('{"fixed": true}\n')
        result = self.command("pre-commit")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.git("show", ":data.json"), "{broken")
        self.assertEqual(path.read_text(), '{"fixed": true}\n')

    def test_native_policy_catches_staged_banned_store_even_when_working_copy_fixed(self):
        path = self.root / "apple/Cauldron/Unsafe.swift"
        path.parent.mkdir(parents=True)
        path.write_text("let store = ModelContainer()\n")
        config = self.root / "apple/.swift-format"
        config.write_text("{}\n")
        self.git("add", "apple")
        path.write_text("let safe = 1\n")
        binary = self.root / ".git/fake-bin"
        binary.mkdir()
        swift = binary / "swift"
        swift.write_text("#!/bin/sh\nexit 0\n")
        swift.chmod(0o755)
        environment = {**os.environ, "PATH": str(binary) + os.pathsep + os.environ["PATH"]}
        result = self.command("pre-commit", environment=environment)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("CauldronStore", result.stderr)
        self.assertEqual(path.read_text(), "let safe = 1\n")

    def test_colors_policy_rejects_raw_colours_outside_the_brand_layer(self):
        for line in ("Text(x).foregroundStyle(.orange)", "let c = Color(red: 1, green: 0, blue: 0)",
                     "let c = Color.blue", "let c = Palette.teal100", "let c = UIColor.systemRed"):
            errors = hooks.native_policy("apple/Cauldron/View.swift", line + "\n", "colors")
            self.assertTrue(errors, line)
            self.assertIn("raw colour", errors[0])
        allowed = "let c = Brand.Colors.primary\nlet d = Color.clear\n"
        self.assertEqual(hooks.native_policy("apple/Cauldron/View.swift", allowed, "colors"), [])
        self.assertEqual(
            hooks.native_policy("apple/Shared/BrandColors.swift", "let c = Palette.teal100\n", "colors"), [])

    def test_project_policy_rejects_xcodegen_placeholder_ids_staged_and_in_lint(self):
        path = self.root / "apple/Cauldron.xcodeproj/project.pbxproj"
        path.parent.mkdir(parents=True)
        path.write_text("\t\tTEMP_1A2B /* App.swift */ = {isa = PBXBuildFile; };\n")
        self.git("add", "apple")
        staged = self.command("pre-commit")
        self.assertNotEqual(staged.returncode, 0)
        self.assertIn("project.pbxproj:1: placeholder TEMP_ ID", staged.stderr)
        linted = self.command("lint-native", "--policy", "project")
        self.assertNotEqual(linted.returncode, 0)
        self.assertIn("placeholder TEMP_ ID", linted.stderr)
        path.write_text("\t\t1A2B /* App.swift */ = {isa = PBXBuildFile; };\n")
        self.assertEqual(self.command("lint-native", "--policy", "project").returncode, 0)

    def test_project_policy_requires_the_app_to_pin_cauldronkits_packages_alike(self):
        def resolved(path, pins):
            target = self.root / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(json.dumps({"pins": [
                {"identity": name, "state": {"revision": revision, "version": version}}
                for name, revision, version in pins
            ], "version": 3}))
        resolved(hooks.KIT_RESOLVED, [("swiftsoup", "aaa", "2.14.2"), ("tear", "bbb", "0.3.1")])
        resolved(hooks.APP_RESOLVED, [("swiftsoup", "aaa", "2.14.2")])
        missing = self.command("lint-native", "--policy", "project")
        self.assertNotEqual(missing.returncode, 0)
        self.assertIn("no pin for tear", missing.stderr)
        resolved(hooks.APP_RESOLVED, [("swiftsoup", "aaa", "2.14.2"), ("tear", "ccc", "0.3.0")])
        moved = self.command("lint-native", "--policy", "project")
        self.assertNotEqual(moved.returncode, 0)
        self.assertIn("tear is pinned at 0.3.0, CauldronKit at 0.3.1", moved.stderr)
        resolved(hooks.APP_RESOLVED, [("bedrock", "ddd", None), ("swiftsoup", "aaa", "2.14.2"), ("tear", "bbb", "0.3.1")])
        self.assertEqual(self.command("lint-native", "--policy", "project").returncode, 0)

    def test_copy_lint_parses_visible_literals_not_comments_metadata_or_copy_expressions(self):
        result = subprocess.run(
            ["xcrun", "--find", "swiftc"], capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        source = self.root / "fixture.swift"
        source.write_text("\n".join([
            '// Text("not visible")',
            "Text(Copy.title)",
            'Label(Copy.title, systemImage: "fork.knife")',
            'Button("\\(Copy.action)") { }',
            'Text("bad")',
            'Text(verbatim: "also bad")',
            'Text("composed " + Copy.detail)',
            "// copylint:ignore -- debug specimen, not product copy",
            'Text("preview")',
            'Text("adjacent title")',
            'Text("copylint:ignore -- text is not a directive")',
            "// copylint:ignore --",
            'Text("reason required")',
            'Text.init("explicit visible")',
            'SwiftUI.Text.init(verbatim: "qualified visible")',
            'Button.init("Save", action: {})',
            'Label.init("Favorite", systemImage: "star")',
            'Text.init(Copy.title)',
            'Text(Image(systemName: "star"))',
            'Text(Image("asset-name"))',
            'Text(Image(decorative: "asset-name", bundle: nil))',
            'Text(condition ? Image(systemName: "star") : Image("other-asset"))',
            'Text(SwiftUI.Image(systemName: "star"))',
            'Text(image(named: "asset-name"))',
            'Text(condition ? "yes" : "no")',
            'Text("visible \\(Copy.title)")',
            'Text(verbatim: title { "Uncatalogued visible title" })',
            'Text(verbatim: value.map { "Raw \\($0)" } ?? Copy.title)',
            'Text(verbatim: title { Copy.title })',
            'Text(verbatim: title { Image(systemName: "star") })',
        ]) + "\n")
        from hooks import copy_lint
        with self.assertRaises(Exception) as failure:
            copy_lint([("apple/Cauldron/Fixture.swift", source.read_bytes())])
        diagnostics = str(failure.exception)
        for line in (5, 6, 7, 10, 11, 13, 14, 15, 16, 17, 24, 25, 26, 27, 28):
            self.assertIn(f":{line}:", diagnostics)
        for line in (9, 18, 19, 20, 21, 22, 23, 29, 30):
            self.assertNotIn(f":{line}:", diagnostics)
        self.assertIn("requires `// copylint:ignore -- reason`", diagnostics)

    def test_copy_lint_suppression_is_comment_trivia_and_belongs_to_one_call(self):
        from hooks import copy_lint
        source = self.root / "exceptions.swift"
        source.write_text("\n".join([
            "// copylint:ignore -- one preview only",
            'Text("first")',
            'Text("second")',
            'Text("copylint:ignore -- text, not a comment")',
            "// copylint:ignore --",
            'Text("empty reason")',
            'Text("trailing exception") // copylint:ignore -- one call only',
            'Text("after trailing exception")',
            "// copylint:ignore --missing separator",
            'Text("malformed directive")',
        ]) + "\n")
        with self.assertRaises(Exception) as failure:
            copy_lint([("apple/Cauldron/Exceptions.swift", source.read_bytes())])
        diagnostics = str(failure.exception)
        for line in (3, 4, 6, 8, 10):
            self.assertIn(f":{line}:", diagnostics)
        for line in (2, 7):
            self.assertNotIn(f":{line}:", diagnostics)
        self.assertIn("requires `// copylint:ignore -- reason`", diagnostics)

    def test_copy_lint_recompiles_when_injected_sdk_or_host_identity_changes(self):
        from hooks import copy_lint

        def identity(sdk_build, syntax_hash):
            return {
                "swiftc": {
                    "path": "/toolchain/usr/bin/swift-frontend", "invoked_path": "/toolchain/usr/bin/swiftc",
                    "sha256": "compiler",
                },
                "swiftc_version": "Swift version stable",
                "sdk_path": "/sdk/MacOSX.sdk",
                "sdk_version": "27.0",
                "sdk_build": sdk_build,
                "architecture": "arm64",
                "host_path": "/toolchain/usr/lib/swift/host",
                "host_inputs": [{"path": "libSwiftSyntax.dylib", "sha256": syntax_hash}],
            }

        identities = [identity("build-a", "syntax-a")] * 2
        identities.extend([identity("build-b", "syntax-a"), identity("build-b", "syntax-b")])
        commands = []

        def run(args, **_kwargs):
            commands.append(args)
            if "-o" in args:
                Path(args[args.index("-o") + 1]).write_bytes(b"cached checker")
            return SimpleNamespace(returncode=0, stdout="", stderr="")

        with (
            mock.patch("hooks.repository", return_value=self.root),
            mock.patch("hooks.toolchain_identity", side_effect=identities),
            mock.patch("hooks.subprocess.run", side_effect=run),
        ):
            for _ in identities:
                copy_lint([("apple/Cauldron/Fixture.swift", b"Text(Copy.title)\n")], b"checker")

        compiles = [args for args in commands if "-o" in args]
        self.assertEqual(len(compiles), 3)
        self.assertEqual(sum(args[0].endswith("/copy-lint") for args in commands), 4)

    def test_staged_copy_violation_cannot_be_hidden_by_worktree_fix_or_unstaged_ignore(self):
        app = self.root / "apple/Cauldron"
        app.mkdir(parents=True)
        (self.root / "apple/.swift-format").write_text("{}\n")
        path = app / "Visible.swift"
        path.write_text('Text("visible")\n')
        (self.root / "tools").mkdir()
        (self.root / "tools/copy_lint.swift").write_bytes((TOOLS / "copy_lint.swift").read_bytes())
        share = self.root / "apple/ShareSheet/Visible.swift"
        share.parent.mkdir(parents=True)
        share.write_text('Text("share visible")\n')
        self.git("add", "apple", "tools/copy_lint.swift")
        path.write_text('// copylint:ignore -- not user facing\nText("visible")\n')
        share.write_text("Text(Copy.share.title)\n")
        binary = self.root / ".git/fake-bin"
        binary.mkdir()
        swift = binary / "swift"
        swift.write_text("#!/bin/sh\nexit 0\n")
        swift.chmod(0o755)
        environment = {**os.environ, "PATH": str(binary) + os.pathsep + os.environ["PATH"]}
        result = self.command("pre-commit", environment=environment)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Visible.swift", result.stderr)
        self.assertIn("ShareSheet", result.stderr)

    def test_install_preserves_custom_hooks(self):
        self.git("config", "core.hooksPath", "custom-hooks")
        result = self.command("install")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.git("config", "core.hooksPath"), "custom-hooks")

    def test_install_refuses_executable_default_hook(self):
        hook = self.root / ".git/hooks/pre-commit"
        hook.write_text("#!/bin/sh\nexit 0\n")
        hook.chmod(0o755)
        result = self.command("install")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(hook.read_text(), "#!/bin/sh\nexit 0\n")

    def test_install_refuses_inherited_hooks_path(self):
        config = self.root / ".git/custom-global-config"
        config.write_text("[core]\n\thooksPath = inherited-hooks\n")
        environment = {**os.environ, "GIT_CONFIG_GLOBAL": str(config)}
        result = self.command("install", environment=environment)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("inherited-hooks", result.stderr)

    def test_installed_hook_rejects_bad_commit_without_touching_files(self):
        installed = self.command("install")
        self.assertEqual(installed.returncode, 0, installed.stderr)
        path = self.root / "data.json"
        path.write_text("{broken")
        self.git("add", path.name)
        committed = subprocess.run(["git", "commit", "-m", "bad staged JSON"], cwd=self.root,
                                   capture_output=True, text=True)
        self.assertNotEqual(committed.returncode, 0)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.base)
        self.assertEqual(path.read_text(), "{broken")

    def test_malformed_staged_entitlements_are_rejected(self):
        path = self.root / "Bad.entitlements"
        path.write_text("<plist><dict>")
        self.git("add", path.name)
        result = self.command("pre-commit")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Bad.entitlements", result.stderr)
        self.assertEqual(path.read_text(), "<plist><dict>")

    def test_tag_push_requires_preflight_and_never_pushes(self):
        self.git("tag", "-a", "v0.0.1", "-m", "release")
        tag = self.git("rev-parse", "v0.0.1")
        result = self.command("pre-push", stdin=f"refs/tags/v0.0.1 {tag} refs/tags/v0.0.1 {'0' * 40}\n")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("evidence", result.stderr)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.base)

    def test_destination_release_tag_requires_preflight_even_when_source_is_head(self):
        result = self.command("pre-push", stdin=f"HEAD {self.base} refs/tags/v0.0.1 {'0' * 40}\n")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("evidence", result.stderr)

    def install_checks(self, marker=None):
        # The hook runs the pushed revision's own checks.py, so the fixture carries a copy of it.
        tools = self.root / "tools"
        tools.mkdir(exist_ok=True)
        for name in ("checks.py", "workflow_support.py"):
            (tools / name).write_bytes((TOOLS / name).read_bytes())
        if marker:
            # Every record this copy writes carries the marker, proving which checks.py ran.
            checks = tools / "checks.py"
            original = "support.finish_run(path, record, status, **details)"
            source = checks.read_text()
            self.assertIn(original, source)
            checks.write_text(source.replace(
                original, f"support.finish_run(path, record, status, marker={marker!r}, **details)"))
        self.git("add", "tools")
        self.git("commit", "-m", "checks")
        return self.git("rev-parse", "HEAD")

    def record(self, output):
        paths = [line.removeprefix("record: ") for line in output.splitlines() if line.startswith("record: ")]
        self.assertEqual(len(paths), 1, output)
        return json.loads(Path(paths[0]).read_text())

    def test_tooling_push_tests_the_active_worktree_not_the_hook_owner(self):
        self.install_checks(marker="active worktree")
        path = self.root / "tools/tests/test_new_failure.py"
        path.parent.mkdir(parents=True)
        path.write_text("import unittest\nclass NewTests(unittest.TestCase):\n def test_new(self):\n  self.fail('new revision fails')\n")
        self.git("add", "tools")
        self.git("commit", "-m", "new tooling regression")
        head = self.git("rev-parse", "HEAD")
        owner = self.root / ".git/owning-checkout/tools"
        (owner / "tests").mkdir(parents=True)
        for name in ("hooks.py", "workflow_support.py", "checks.py"):
            (owner / name).write_bytes((TOOLS / name).read_bytes())
        (owner / "tests/test_owner.py").write_text("import unittest\nclass OldTests(unittest.TestCase):\n def test_old(self):\n  self.assertTrue(True)\n")
        result = subprocess.run(
            [sys.executable, "-B", str(owner / "hooks.py"), "pre-push"], cwd=self.root,
            input=f"refs/heads/main {head} refs/heads/main {self.base}\n", capture_output=True, text=True,
        )
        self.assertNotEqual(result.returncode, 0)
        output = result.stdout + result.stderr
        self.assertIn("checks: assertion-failed (focused/tooling)", result.stdout)
        self.assertIn("  test_new (test_new_failure.NewTests", result.stdout)
        self.assertNotIn("test_old", output)
        record = self.record(result.stdout)
        self.assertEqual(record["marker"], "active worktree")
        self.assertEqual(record["before"]["worktree"], str(self.root.resolve()))
        # The runner's own output stays in the run's log, not the push.
        self.assertIn("new revision fails", Path(record["log"]).read_text())
        self.assertNotIn("new revision fails", output)

    def test_passing_tooling_push_prints_the_summary_not_the_runner_output(self):
        base = self.install_checks()
        path = self.root / "tools/tests/test_new.py"
        path.parent.mkdir(parents=True)
        path.write_text("import unittest\nclass NewTests(unittest.TestCase):\n def test_new(self):\n  self.assertTrue(True)\n")
        self.git("add", "tools")
        self.git("commit", "-m", "tooling")
        head = self.git("rev-parse", "HEAD")
        result = self.command("pre-push", stdin=f"refs/heads/main {head} refs/heads/main {base}\n")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("running tooling tests…\nchecks: passed (focused/tooling), 1 tests", result.stdout)
        self.assertEqual(self.record(result.stdout)["status"], "passed")
        self.assertNotIn("Ran 1 test", result.stdout + result.stderr)

    def test_tooling_push_without_checks_py_is_blocked(self):
        path = self.root / "tools/tests/test_new.py"
        path.parent.mkdir(parents=True)
        path.write_text("import unittest\nclass NewTests(unittest.TestCase):\n def test_new(self):\n  self.assertTrue(True)\n")
        self.git("add", "tools")
        self.git("commit", "-m", "tooling without checks.py")
        head = self.git("rev-parse", "HEAD")
        result = self.command("pre-push", stdin=f"refs/heads/main {head} refs/heads/main {self.base}\n")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("tools/checks.py is missing", result.stderr)

    def test_a_pass_needs_a_record_the_hook_owner_accepts(self):
        # A stand-in checks.py that claims a pass and names whatever record the test planted.
        checks = self.root / "tools/checks.py"
        checks.parent.mkdir(parents=True)
        checks.write_text("import os\nprint(os.environ['FAKE_CHECKS_OUTPUT'])\n")
        self.git("add", "tools")
        self.git("commit", "-m", "stub checks")
        head = self.git("rev-parse", "HEAD")
        revision = {
            "head": head, "tree": self.git("rev-parse", "HEAD^{tree}"), "dirty": False,
            "worktree": str(self.root.resolve()),
        }
        valid = {
            "version": 1, "kind": "checks", "platform": "tooling", "scope": "focused", "status": "passed",
            "command": ["checks.py", "tooling"], "reproducible": True, "before": revision, "after": revision,
            "testCount": 1,
        }
        stale = {**revision, "head": self.base}
        for name, directory, changes, expected in (
            ("valid", "runs", {}, None),
            ("no record line", None, {}, "left no run record (exit 0)"),
            ("outside runs", "elsewhere", {}, "not a run record"),
            ("zero tests", "runs", {"testCount": 0}, "test count is 0"),
            ("wrong head", "runs", {"before": stale, "after": stale}, "not a clean, passing focused run"),
            ("wrong command", "runs", {"platform": "package", "command": ["checks.py", "package"]},
             "not checks.py tooling"),
        ):
            with self.subTest(name):
                output = "checks: passed (focused/tooling), 1 tests"
                if directory:
                    identifier = name.replace(" ", "-")
                    path = self.root / ".git/cauldron" / directory / identifier / "result.json"
                    path.parent.mkdir(parents=True)
                    path.write_text(json.dumps({**valid, "id": identifier, **changes}))
                    output += f"\nrecord: {path}"
                result = self.command(
                    "pre-push", stdin=f"refs/heads/main {head} refs/heads/main {self.base}\n",
                    environment={**os.environ, "FAKE_CHECKS_OUTPUT": output},
                )
                if expected is None:
                    self.assertEqual(result.returncode, 0, result.stderr)
                else:
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn(expected, result.stderr)
                    self.assertIn("push blocked", result.stderr)

    def fake_make(self, lint="true"):
        # A stand-in for apple/Makefile that leaves a mark for each target the hook ran.
        makefile = self.root / "apple/Makefile"
        makefile.parent.mkdir(parents=True, exist_ok=True)
        makefile.write_text(
            f"lint:\n\ttouch ../.git/ran-lint && {lint}\n"
            "test-kit:\n\ttouch ../.git/ran-test-kit\n"
            "ready:\n\ttouch ../.git/ran-ready\n"
        )
        self.git("add", "apple/Makefile")
        self.git("commit", "-m", "makefile")

    def ran(self, target):
        return (self.root / ".git" / f"ran-{target}").exists()

    def commit_native(self, path="apple/Cauldron/Feature.swift"):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text("let feature = 1\n")
        self.git("add", "apple")
        self.git("commit", "-m", "native")
        return self.git("rev-parse", "HEAD")

    def test_native_push_lints_without_the_full_suite_and_refuses_a_dirty_checkout(self):
        self.fake_make()
        head = self.commit_native()
        update = f"refs/heads/main {head} refs/heads/main {self.base}\n"
        result = self.command("pre-push", stdin=update)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.ran("lint"))
        self.assertFalse(self.ran("ready"))
        self.assertNotIn("checks:", result.stdout)
        (self.root / "README").write_text("uncommitted user work\n")
        result = self.command("pre-push", stdin=update)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual((self.root / "README").read_text(), "uncommitted user work\n")

    def test_native_push_fails_when_lint_fails(self):
        self.fake_make(lint="false")
        head = self.commit_native()
        result = self.command("pre-push", stdin=f"refs/heads/main {head} refs/heads/main {self.base}\n")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.ran("lint"))

    def test_moving_a_native_file_out_of_apple_still_lints(self):
        self.fake_make()
        before = self.commit_native()
        (self.root / "docs").mkdir(exist_ok=True)
        self.git("mv", "apple/Cauldron/Feature.swift", "docs/Feature.swift")
        self.git("commit", "-m", "move")
        head = self.git("rev-parse", "HEAD")
        result = self.command("pre-push", stdin=f"refs/heads/main {head} refs/heads/main {before}\n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.ran("lint"))

    def test_cauldronkit_push_blocks_unless_its_recorded_tests_pass(self):
        self.fake_make()
        base = self.install_checks()
        head = self.commit_native("apple/CauldronKit/Sources/CauldronKit/Feature.swift")
        binary = self.root / ".git/fake-bin"
        binary.mkdir()
        swift = binary / "swift"
        environment = {**os.environ, "PATH": str(binary) + os.pathsep + os.environ["PATH"]}
        failing = "\n".join([
            "✘ Test parsesServings() recorded an issue at ServingsTests.swift:9:5: Expectation failed: n == 2",
            "✘ Test parsesServings() failed after 0.001 seconds with 1 issue.",
            '✘ Test "Scales a recipe" with 3 test cases failed after 0.002 seconds with 1 issue.',
            "Test Case '-[KitTests.LegacyTests testRounds]' failed (0.001 seconds).",
            '✘ Suite "Servings" failed after 0.002 seconds with 3 issues.',
            "✘ Test run with 3 tests in 1 suite failed after 0.002 seconds with 3 issues.",
        ])
        for name, output, code, status, failures in (
            ("passing", "✔ Test run with 2 tests in 1 suite passed after 0.001 seconds.", 0, "passed", []),
            ("failing", failing, 1, "assertion-failed",
             ["parsesServings()", '"Scales a recipe"', "-[KitTests.LegacyTests testRounds]"]),
            ("zero tests", "Build complete!", 0, "zero-tests", []),
            ("runner failed", "swift-test: unable to launch", 1, "runner-failed", []),
        ):
            with self.subTest(name):
                swift.write_text(f"#!/bin/sh\ncat <<'EOF'\n{output}\nEOF\nexit {code}\n")
                swift.chmod(0o755)
                result = self.command(
                    "pre-push", stdin=f"refs/heads/main {head} refs/heads/main {base}\n", environment=environment)
                self.assertEqual(result.returncode == 0, status == "passed", result.stdout + result.stderr)
                self.assertTrue(self.ran("lint"))
                self.assertFalse(self.ran("test-kit"))
                self.assertIn(f"running CauldronKit tests…\nchecks: {status} (focused/package)", result.stdout)
                self.assertEqual(self.record(result.stdout)["status"], status)
                listed = [line.strip() for line in result.stdout.splitlines() if line.startswith("  ")]
                self.assertEqual(listed, failures)
                self.assertNotIn("Expectation failed", result.stdout + result.stderr)

    def test_new_branch_without_origin_main_cannot_hide_earlier_native_change(self):
        self.fake_make(lint="false")
        self.commit_native()
        (self.root / "README").write_text("later documentation\n")
        self.git("add", "README")
        self.git("commit", "-m", "documentation tip")
        head = self.git("rev-parse", "HEAD")
        result = self.command("pre-push", stdin=f"refs/heads/new {head} refs/heads/new {'0' * 40}\n")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.ran("lint"))
        self.assertEqual(self.git("rev-parse", "HEAD"), head)

    def commit_docs(self):
        (self.root / "README").write_text("later documentation\n")
        self.git("add", "README")
        self.git("commit", "-m", "documentation tip")
        return self.git("rev-parse", "HEAD")

    def push(self, update, *remote):
        (self.root / ".git/ran-lint").unlink(missing_ok=True)
        # Git passes the remote name and its URL; a URL alone is the push remote when no name exists.
        return self.command("pre-push", *remote, *(f"file:///{name}" for name in remote), stdin=update)

    def test_new_destination_ref_does_not_trust_unrelated_origin_main(self):
        self.fake_make(lint="false")
        native = self.commit_native()
        tip = self.commit_docs()
        self.git("remote", "add", "origin", "file:///origin")
        self.git("remote", "add", "fork", "file:///fork")
        self.git("update-ref", "refs/remotes/origin/main", native)
        self.git("update-ref", "refs/remotes/fork/main", self.base)
        update = f"HEAD {tip} refs/heads/new {'0' * 40}\n"
        result = self.push(update, "fork")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.ran("lint"))
        # The push remote's own main already holds the native change, so only README is new.
        result = self.push(update, "origin")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.ran("lint"))
        # An existing ref still compares to the object the remote advertised, not to its main.
        result = self.push(f"HEAD {tip} refs/heads/old {self.base}\n", "origin")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.ran("lint"))
        self.assertEqual(self.git("rev-parse", "HEAD"), tip)

    def test_new_destination_ref_falls_back_to_whole_history(self):
        self.fake_make(lint="false")
        self.commit_native()
        tip = self.commit_docs()
        self.git("remote", "add", "origin", "file:///origin")
        self.git("remote", "add", "fork", "file:///fork")
        self.git("update-ref", "refs/remotes/origin/main", tip)
        update = f"HEAD {tip} refs/heads/new {'0' * 40}\n"
        lone = self.git("commit-tree", f"{tip}^{{tree}}", "-m", "unrelated history")
        for name, remote, prepare in (
            ("no remote name", (), lambda: None),
            ("no tracking ref", ("fork",), lambda: None),
            ("no common ancestor", ("fork",), lambda: self.git("update-ref", "refs/remotes/fork/main", lone)),
        ):
            with self.subTest(name):
                prepare()
                result = self.push(update, *remote)
                self.assertNotEqual(result.returncode, 0)
                self.assertTrue(self.ran("lint"))

    def preflight(self, label, commit):
        # Stand-ins for the evidence tools/checks.py ready and tools/release.py preflight leave.
        state = self.root / ".git/cauldron"
        tree = self.git("rev-parse", f"{commit}^{{tree}}")
        revision = {"head": commit, "tree": tree, "dirty": False, "worktree": str(self.root.resolve())}
        run = state / "runs/full/result.json"
        run.parent.mkdir(parents=True, exist_ok=True)
        run.write_text(json.dumps({
            "version": 1, "kind": "checks", "status": "passed", "reproducible": True, "scope": "full",
            "before": revision, "after": revision, "lint": True, "tooling": True,
            "counts": {"package": 1, "macos": 1, "ios": 1},
        }))
        release = state / f"releases/{label}.json"
        release.parent.mkdir(parents=True, exist_ok=True)
        release.write_text(json.dumps({
            "version": 1, "status": "passed", "head": commit, "tree": tree,
            "label": label, "artifacts": ["checked"],
        }))

    def test_release_tag_trusts_preflight_but_not_a_dirty_checkout(self):
        self.fake_make(lint="false")
        self.commit_native("apple/CauldronKit/Sources/CauldronKit/Feature.swift")
        path = self.root / "tools/tests/test_new_failure.py"
        path.parent.mkdir(parents=True)
        path.write_text("import unittest\nclass NewTests(unittest.TestCase):\n def test_new(self):\n  self.fail('tooling ran')\n")
        self.git("add", "tools")
        self.git("commit", "-m", "tooling")
        head = self.git("rev-parse", "HEAD")
        self.preflight("v0.0.1", head)
        tag = f"HEAD {head} refs/tags/v0.0.1 {'0' * 40}\n"
        result = self.push(tag, "origin")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.ran("lint"))
        self.assertNotIn("checks:", result.stdout)
        # A branch in the same push is still checked for its own paths.
        result = self.push(tag + f"HEAD {head} refs/heads/new {'0' * 40}\n", "origin")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.ran("lint"))
        (self.root / "README").write_text("uncommitted user work\n")
        result = self.push(tag, "origin")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("clean checked-out revision", result.stderr)
        self.assertEqual((self.root / "README").read_text(), "uncommitted user work\n")

if __name__ == "__main__":
    unittest.main()
