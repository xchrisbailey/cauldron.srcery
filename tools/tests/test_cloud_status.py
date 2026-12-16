from __future__ import annotations

import contextlib
import importlib.util
import io
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[1] / "cloud_status.py"
spec = importlib.util.spec_from_file_location("cloud_status", SOURCE)
cloud = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cloud)


class CloudStatusTests(unittest.TestCase):
    commit = "a" * 40

    def run_fixture(self, *, run_id="R1", is_pr=False, source=None, destination=None, progress="COMPLETE", completion="SUCCEEDED"):
        return {"id": run_id, "type": "ciBuildRuns", "attributes": {
               "isPullRequestBuild": is_pr,
               # As App Store Connect returns them: the built commit is sourceCommit for every build,
               # and destinationCommit is null except for a pull request's target branch.
               "sourceCommit": {"commitSha": source or self.commit, "message": "source"},
               "destinationCommit": {"commitSha": destination, "message": "destination"} if destination else None,
               "executionProgress": progress, "completionStatus": completion}}

    @staticmethod
    def prerelease(version="1.2.3", platform="IOS"):
        return {"data": {"id": "P1", "type": "preReleaseVersions",
                         "attributes": {"version": version, "platform": platform}}}

    def test_build_run_uses_source_commit_and_prerelease_version_and_platform(self):
        run = self.run_fixture()
        build = {"id": "B1", "type": "builds", "attributes": {
            "version": "42", "processingState": "VALID"}}
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=run), \
             patch.object(cloud, "pages", return_value=[build]), \
             patch.object(cloud, "get_json", return_value=self.prerelease()):
            result = cloud.status(self.commit, version="1.2.3", build_run_id="R1")
        self.assertEqual(result["verifiedCommit"], self.commit)
        self.assertEqual(result["commitField"], "attributes.sourceCommit.commitSha")
        self.assertEqual(result["commitType"], "branch-or-tag")
        self.assertEqual(result["versionStatus"], "matched")
        self.assertEqual(result["builds"][0]["platform"], "IOS")
        self.assertEqual(result["builds"][0]["marketingVersion"], "1.2.3")
        self.assertEqual(result["builds"][0]["buildNumber"], "42")

    def test_64_character_commit_sha_matches_api_metadata(self):
        sha = "d" * 64
        run = self.run_fixture(source=sha)
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=run), patch.object(cloud, "pages", return_value=[]):
            result = cloud.status(sha, build_run_id="R1")
        self.assertEqual(result["verifiedCommit"], sha)

    def test_sha_lengths_between_supported_exact_formats_are_rejected(self):
        for sha_length in (41, 63):
            with self.subTest(sha_length=sha_length), self.assertRaisesRegex(cloud.StatusError, "exact 40- or 64"):
                cloud.status("a" * sha_length, build_run_id="R1")

    def test_workflow_uses_pr_source_commit_object(self):
        run = self.run_fixture(is_pr=True, source=self.commit, destination="c" * 40)
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "pages", side_effect=[[run], []]):
            result = cloud.status(self.commit, workflow_id="WF")
        self.assertEqual(result["verifiedCommit"], self.commit)
        self.assertEqual(result["commitField"], "attributes.sourceCommit.commitSha")
        self.assertEqual(result["commitType"], "pull-request-source")

    def test_workflow_finds_a_tag_build_whose_destination_commit_is_null(self):
        # The v0.7.3 lookup failed on exactly this shape: tag builds with destinationCommit null.
        older = self.run_fixture(run_id="R0", source="e" * 40)
        tagged = self.run_fixture(run_id="R1")
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "pages", side_effect=[[older, tagged], []]):
            result = cloud.status(self.commit, workflow_id="WF")
        self.assertEqual(result["verifiedCommit"], self.commit)
        self.assertEqual(result["buildRun"]["id"], "R1")
        self.assertEqual(result["commitType"], "branch-or-tag")

    def test_requested_version_mismatch_is_reported(self):
        build = {"id": "B1", "attributes": {"version": "42"}}
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=self.run_fixture()), \
             patch.object(cloud, "pages", return_value=[build]), \
             patch.object(cloud, "get_json", return_value=self.prerelease(version="1.2.2")):
            result = cloud.status(self.commit, version="1.2.3", build_run_id="R1")
        self.assertEqual(result["versionStatus"], "mismatch")

    def test_missing_prerelease_relationship_is_unknown(self):
        build = {"id": "B1", "attributes": {"version": "42"}}
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=self.run_fixture()), \
             patch.object(cloud, "pages", return_value=[build]), \
             patch.object(cloud, "get_json", return_value={"data": None}):
            result = cloud.status(self.commit, version="1.2.3", build_run_id="R1")
        self.assertEqual(result["versionStatus"], "unknown")
        self.assertIsNone(result["builds"][0]["marketingVersion"])
        self.assertIsNone(result["builds"][0]["platform"])

    def test_multiple_builds_keep_each_marketing_version_build_number_and_platform(self):
        builds = [
            {"id": "B1", "attributes": {"version": "42", "processingState": "VALID"}},
            {"id": "B2", "attributes": {"version": "43", "processingState": "PROCESSING"}},
        ]
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=self.run_fixture()), \
             patch.object(cloud, "pages", return_value=builds), \
             patch.object(cloud, "get_json", side_effect=[self.prerelease("1.2.3", "IOS"),
                                                            self.prerelease("1.2.3", "MAC_OS")]):
            result = cloud.status(self.commit, version="1.2.3", build_run_id="R1")
        self.assertEqual(result["versionStatus"], "matched")
        self.assertEqual([(b["buildNumber"], b["marketingVersion"], b["platform"]) for b in result["builds"]],
                         [("42", "1.2.3", "IOS"), ("43", "1.2.3", "MAC_OS")])

    def test_mixed_marketing_versions_do_not_report_run_version_as_matched(self):
        builds = [
            {"id": "B1", "attributes": {"version": "42"}},
            {"id": "B2", "attributes": {"version": "43"}},
        ]
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=self.run_fixture()), \
             patch.object(cloud, "pages", return_value=builds), \
             patch.object(cloud, "get_json", side_effect=[self.prerelease("1.2.3", "IOS"),
                                                            self.prerelease("1.2.2", "MAC_OS")]):
            result = cloud.status(self.commit, version="1.2.3", build_run_id="R1")
        self.assertEqual(result["versionStatus"], "mismatch")

    def test_known_version_mismatch_takes_precedence_over_unknown_linked_build(self):
        builds = [
            {"id": "B1", "attributes": {"version": "42"}},
            {"id": "B2", "attributes": {"version": "43"}},
        ]
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=self.run_fixture()), \
             patch.object(cloud, "pages", return_value=builds), \
             patch.object(cloud, "get_json", side_effect=[self.prerelease("1.2.2", "IOS"), {"data": None}]):
            result = cloud.status(self.commit, version="1.2.3", build_run_id="R1")
        self.assertEqual(result["versionStatus"], "mismatch")

    def test_known_version_match_with_unknown_linked_build_stays_unknown(self):
        builds = [
            {"id": "B1", "attributes": {"version": "42"}},
            {"id": "B2", "attributes": {"version": "43"}},
        ]
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=self.run_fixture()), \
             patch.object(cloud, "pages", return_value=builds), \
             patch.object(cloud, "get_json", side_effect=[self.prerelease("1.2.3", "IOS"), {"data": None}]):
            result = cloud.status(self.commit, version="1.2.3", build_run_id="R1")
        self.assertEqual(result["versionStatus"], "unknown")

    def test_build_run_rejects_commit_mismatch_and_missing_documented_shape(self):
        with patch.object(cloud, "token", return_value="safe"), patch.object(cloud, "resource", return_value=self.run_fixture(source="d" * 40)):
            with self.assertRaisesRegex(cloud.StatusError, "different commit"):
                cloud.status(self.commit, build_run_id="R1")
        malformed = {"id": "R1", "attributes": {"sourceCommit": {"commitSha": self.commit}}}
        with patch.object(cloud, "token", return_value="safe"), patch.object(cloud, "resource", return_value=malformed):
            with self.assertRaisesRegex(cloud.StatusError, "isPullRequestBuild"):
                cloud.status(self.commit, build_run_id="R1")

    def test_missing_version_is_unknown(self):
        run = self.run_fixture()
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=run), patch.object(cloud, "pages", return_value=[]):
            result = cloud.status(self.commit, version="1.2.3", build_run_id="R1")
        self.assertEqual(result["versionStatus"], "unknown")

    def test_retry_progress_is_reported_without_success_translation(self):
        retry = self.run_fixture(progress="PENDING", completion=None)
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=retry), patch.object(cloud, "pages", return_value=[]):
            result = cloud.status(self.commit, build_run_id="R2")
        self.assertEqual(result["status"], "PENDING")
        self.assertIsNone(result["buildRun"]["completion"])

    def test_build_status_not_synthetic(self):
        run = self.run_fixture(progress="COMPLETE", completion="SUCCEEDED")
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "resource", return_value=run), patch.object(cloud, "pages", return_value=[]):
            result = cloud.status(self.commit, build_run_id="R1")
        self.assertEqual(result["status"], "SUCCEEDED")

    def test_pagination_collects_all_pages(self):
        first = {"data": [{"id": "B1"}], "links": {"next": f"{cloud.BASE}/ciBuildRuns?page=2"}}
        second = {"data": [{"id": "B2"}], "links": {}}
        with patch.object(cloud, "get_json", side_effect=[first, second]):
            result = cloud.pages(f"{cloud.BASE}/ciBuildRuns?page=1", "safe")
        self.assertEqual([item["id"] for item in result], ["B1", "B2"])

    def test_workflow_listing_never_selects_another_commit(self):
        wrong = self.run_fixture(source="b" * 40)
        with patch.object(cloud, "token", return_value="safe"), \
             patch.object(cloud, "pages", return_value=[wrong]):
            result = cloud.status(self.commit, workflow_id="WF", version="1.2.3")
        self.assertEqual(result["status"], "not-found")
        self.assertIsNone(result["verifiedCommit"])
        self.assertEqual(result["versionStatus"], "unknown")

    def test_credentials_and_transport_failures_are_sanitized(self):
        with patch.dict("os.environ", {}, clear=True):
            with self.assertRaisesRegex(cloud.StatusError, "Credentials missing"):
                cloud.token()
        for url in ("https://evil.example/path", "http://api.appstoreconnect.apple.com/v1/x"):
            with self.assertRaisesRegex(cloud.StatusError, "untrusted"):
                cloud.get_json(url, "never-print-this")

    def test_pagination_rejects_untrusted_next_url_and_is_bounded(self):
        first = {"data": [], "links": {"next": "https://evil.example/steal"}}
        with patch.object(cloud, "get_json", return_value=first):
            with self.assertRaisesRegex(cloud.StatusError, "untrusted pagination"):
                cloud.pages(f"{cloud.BASE}/ciBuildRuns?limit=200", "secret")
        retry = {"data": [], "links": {"next": f"{cloud.BASE}/ciBuildRuns?page=2"}}
        with patch.object(cloud, "get_json", return_value=retry):
            with self.assertRaisesRegex(cloud.StatusError, "pagination loop"):
                cloud.pages(f"{cloud.BASE}/ciBuildRuns?page=1", "secret")

    def test_auth_error_does_not_disclose_response_or_token(self):
        error = type("HTTPError", (Exception,), {"code": 401})()
        with patch.object(cloud.urllib.request, "build_opener") as opener:
            opener.return_value.open.side_effect = __import__("urllib.error").error.HTTPError(
                f"{cloud.BASE}/x", 401, "unauthorized secret", {}, None)
            with self.assertRaisesRegex(cloud.StatusError, "HTTP 401") as caught:
                cloud.get_json(f"{cloud.BASE}/x", "private-token")
        self.assertNotIn("private-token", str(caught.exception))


class KeychainStatusTests(unittest.TestCase):
    """Drive the --keychain wrapper through main() with stubbed security and git."""

    tag_sha = "e" * 40
    secrets = {"cauldron-asc-key-id": "KEYID-SENTINEL", "cauldron-asc-issuer-id": "ISSUER-SENTINEL"}

    def setUp(self):
        key_dir = tempfile.TemporaryDirectory()
        self.addCleanup(key_dir.cleanup)
        self.key_path = os.path.join(key_dir.name, "AuthKey_SENTINEL.p8")
        Path(self.key_path).write_text("not a real key")
        self.keychain = dict(self.secrets, **{"cauldron-asc-key-path": self.key_path})
        self.calls = []

    def fake_run(self, args, **kwargs):
        self.calls.append(list(args))
        if args[:4] == ["security", "find-generic-password", "-w", "-s"]:
            value = self.keychain.get(args[4])
            if value is None:
                return subprocess.CompletedProcess(args, 44, "", "The specified item could not be found in the keychain.\n")
            return subprocess.CompletedProcess(args, 0, value + "\n", "")
        if args[:2] == ["git", "rev-parse"]:
            if args[-1] == "refs/tags/v1.2.3^{commit}":
                return subprocess.CompletedProcess(args, 0, self.tag_sha + "\n", "")
            return subprocess.CompletedProcess(args, 1, "", "")
        raise AssertionError(f"unexpected child process: {args[0]}")

    def run_main(self, argv, *, workflow_constant=None, environ=None):
        seen = {}

        def token(env=None):
            seen["env"] = env
            return "safe"

        run = CloudStatusTests().run_fixture(source=self.tag_sha)
        stdout, stderr = io.StringIO(), io.StringIO()
        environ = {"ASC_TOKEN": "stale-token", "HOME": "/home/test"} if environ is None else environ
        with patch.dict("os.environ", environ, clear=True), \
             patch.object(cloud, "XCODE_CLOUD_WORKFLOW_ID", workflow_constant), \
             patch.object(cloud.subprocess, "run", side_effect=self.fake_run), \
             patch.object(cloud, "token", side_effect=token), \
             patch.object(cloud, "pages", side_effect=lambda url, bearer: seen.setdefault("urls", []).append(url) or
                          ([run] if "/ciWorkflows/" in url else [])), \
             patch.object(cloud, "resource", return_value=run), \
             contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            code = cloud.main(argv)
            environ_after = dict(os.environ)
        return code, stdout.getvalue(), stderr.getvalue(), seen, environ_after

    def assert_no_secret_leaked(self, *texts):
        values = [*self.secrets.values(), self.key_path, "AuthKey_SENTINEL"]
        for value in values:
            for text in texts:
                self.assertNotIn(value, text)
            for call in self.calls:
                self.assertFalse(any(value in arg for arg in call), call)

    def test_keychain_credentials_replace_stale_token_for_status_only(self):
        code, out, err, seen, environ_after = self.run_main(
            ["--keychain", "--tag", "v1.2.3"], workflow_constant="WF-CONST")
        self.assertEqual(code, 0, err)
        env = seen["env"]
        self.assertNotIn("ASC_TOKEN", env)
        self.assertEqual(env["ASC_KEY_ID"], "KEYID-SENTINEL")
        self.assertEqual(env["ASC_ISSUER_ID"], "ISSUER-SENTINEL")
        self.assertEqual(env["ASC_PRIVATE_KEY_FILE"], self.key_path)
        self.assertEqual(environ_after, {"ASC_TOKEN": "stale-token", "HOME": "/home/test"})
        reads = [call[4] for call in self.calls if call[0] == "security"]
        self.assertEqual(reads, ["cauldron-asc-key-id", "cauldron-asc-issuer-id", "cauldron-asc-key-path"])
        self.assert_no_secret_leaked(out, err)

    def test_token_ignores_stale_process_token_when_given_keychain_environment(self):
        env = {"ASC_KEY_ID": "K", "ASC_ISSUER_ID": "I", "ASC_PRIVATE_KEY_FILE": self.key_path}
        with patch.dict("os.environ", {"ASC_TOKEN": "stale-token"}, clear=True), \
             patch.object(cloud.subprocess, "run", side_effect=subprocess.CalledProcessError(1, "openssl")) as run:
            with self.assertRaisesRegex(cloud.StatusError, "Could not create"):
                cloud.token(env)
        self.assertEqual(run.call_args.args[0][-1], self.key_path)

    def test_tag_resolves_peeled_commit_and_implies_version(self):
        code, out, err, _, _ = self.run_main(["--keychain", "--tag", "v1.2.3"], workflow_constant="WF-CONST")
        self.assertEqual(code, 0, err)
        result = __import__("json").loads(out)
        self.assertEqual(result["requestedCommit"], self.tag_sha)
        self.assertEqual(result["verifiedCommit"], self.tag_sha)
        self.assertEqual(result["version"], "1.2.3")
        self.assertEqual(result["tag"], "v1.2.3")
        self.assertIn(["git", "rev-parse", "--verify", "--quiet", "refs/tags/v1.2.3^{commit}"], self.calls)

    def test_tag_rejects_unknown_tag_conflicting_version_and_malformed_tag(self):
        cases = [(["--tag", "v9.9.9"], "v9.9.9"), (["--tag", "v1.2.3", "--version", "1.2.4"], "--version"),
                 (["--tag", "release-1"], "vX.Y.Z")]
        for extra, message in cases:
            with self.subTest(extra=extra):
                code, _, err, seen, _ = self.run_main(["--keychain", *extra], workflow_constant="WF-CONST")
                self.assertEqual(code, 1)
                self.assertIn(message, err)
                self.assertNotIn("env", seen)

    def test_missing_entries_name_service_and_prompting_setup_command(self):
        del self.keychain["cauldron-asc-issuer-id"]
        del self.keychain["cauldron-asc-key-path"]
        code, _, err, seen, _ = self.run_main(["--keychain", "--tag", "v1.2.3"], workflow_constant="WF-CONST")
        self.assertEqual(code, 1)
        self.assertNotIn("env", seen)
        for service in ("cauldron-asc-issuer-id", "cauldron-asc-key-path"):
            self.assertIn(f'security add-generic-password -a "$USER" -s {service} -w\n', err + "\n")
        self.assertNotIn("cauldron-asc-key-id ", err)
        self.assert_no_secret_leaked(err)

    def test_empty_entry_is_reported_with_replace_command(self):
        self.keychain["cauldron-asc-issuer-id"] = ""
        code, _, err, seen, _ = self.run_main(["--keychain", "--tag", "v1.2.3"], workflow_constant="WF-CONST")
        self.assertEqual(code, 1)
        self.assertNotIn("env", seen)
        self.assertIn("empty", err)
        self.assertIn('security add-generic-password -U -a "$USER" -s cauldron-asc-issuer-id -w\n', err + "\n")
        self.assertNotIn('-a "$USER" -s cauldron-asc-issuer-id', err.replace(" -U -a ", " "))
        self.assert_no_secret_leaked(err)

    def test_security_failure_names_service_without_relaying_its_stderr(self):
        stub = self.fake_run

        def denied(args, **kwargs):
            if args[:2] == ["security", "find-generic-password"] and args[4] == "cauldron-asc-key-id":
                self.calls.append(list(args))
                return subprocess.CompletedProcess(args, 51, "", "STDERR-SENTINEL KEYID-SENTINEL\n")
            return stub(args, **kwargs)

        with patch.object(self, "fake_run", denied):
            code, out, err, seen, _ = self.run_main(["--keychain", "--tag", "v1.2.3"], workflow_constant="WF-CONST")
        self.assertEqual(code, 1)
        self.assertNotIn("env", seen)
        self.assertIn("cauldron-asc-key-id", err)
        self.assertIn("51", err)
        self.assertNotIn("STDERR-SENTINEL", out + err)
        self.assert_no_secret_leaked(out, err)

    def test_key_path_entry_must_name_an_existing_file(self):
        self.keychain["cauldron-asc-key-path"] = self.key_path + ".gone"
        code, _, err, seen, _ = self.run_main(["--keychain", "--tag", "v1.2.3"], workflow_constant="WF-CONST")
        self.assertEqual(code, 1)
        self.assertIn("cauldron-asc-key-path", err)
        self.assertNotIn(self.key_path, err)
        self.assertNotIn("env", seen)
        self.assert_no_secret_leaked(err)

    def test_workflow_id_defaults_to_constant_and_flag_overrides(self):
        for extra, expected in (([], "/ciWorkflows/WF-CONST/"), (["--workflow-id", "WF-FLAG"], "/ciWorkflows/WF-FLAG/")):
            with self.subTest(extra=extra):
                code, _, err, seen, _ = self.run_main(["--keychain", "--tag", "v1.2.3", *extra],
                                                      workflow_constant="WF-CONST")
                self.assertEqual(code, 0, err)
                self.assertTrue(any(expected in url for url in seen["urls"]), seen["urls"])

    def test_missing_workflow_id_names_the_constant_before_reading_keychain(self):
        code, _, err, seen, _ = self.run_main(["--keychain", "--tag", "v1.2.3"], workflow_constant=None)
        self.assertEqual(code, 1)
        self.assertIn("XCODE_CLOUD_WORKFLOW_ID", err)
        self.assertIn("tools/cloud_status.py", err)
        self.assertNotIn("env", seen)
        self.assertFalse([call for call in self.calls if call[0] == "security"])

    def test_workflow_constant_is_an_app_store_connect_id(self):
        self.assertRegex(cloud.XCODE_CLOUD_WORKFLOW_ID or "",
                         r"^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$")

if __name__ == "__main__":
    unittest.main()
