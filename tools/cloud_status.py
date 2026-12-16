#!/usr/bin/env python3
"""Read-only, exact-commit Xcode Cloud status from App Store Connect."""

from __future__ import annotations

import argparse
import base64
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

HOST = "api.appstoreconnect.apple.com"
BASE = f"https://{HOST}/v1"
PAGE_LIMIT = 10

# Cauldron's Xcode Cloud workflow ID in App Store Connect. --keychain uses it unless
# --workflow-id or --build-run-id is given.
XCODE_CLOUD_WORKFLOW_ID: str | None = "DC05CCA3-1742-4220-BF40-0B7D4C5218C1"

KEYCHAIN_SERVICES = (("ASC_KEY_ID", "cauldron-asc-key-id"),
                     ("ASC_ISSUER_ID", "cauldron-asc-issuer-id"),
                     ("ASC_PRIVATE_KEY_FILE", "cauldron-asc-key-path"))
SECURITY_ITEM_NOT_FOUND = 44
ROOT = Path(__file__).resolve().parents[1]
EXACT_SHA = re.compile(r"[0-9a-fA-F]{40}|[0-9a-fA-F]{64}")
RELEASE_TAG = re.compile(r"v((?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*))")


class StatusError(Exception):
    pass


class ResourceNotFound(StatusError):
    pass


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def token(env: dict[str, str] | None = None) -> str:
    source = os.environ if env is None else env
    inline = source.get("ASC_TOKEN")
    if inline:
        return inline
    key_id, issuer, private_key = (source.get(name) for name in
                                   ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_PRIVATE_KEY_FILE"))
    if not (key_id and issuer and private_key):
        raise StatusError("Credentials missing. Set ASC_TOKEN, or ASC_KEY_ID, ASC_ISSUER_ID, and ASC_PRIVATE_KEY_FILE.")
    now = int(time.time())
    header = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}, separators=(",", ":")).encode())
    claims = b64url(json.dumps({"iss": issuer, "iat": now, "exp": now + 900,
                               "aud": "appstoreconnect-v1"}, separators=(",", ":")).encode())
    signing = f"{header}.{claims}".encode()
    try:
        signature = subprocess.run(["openssl", "dgst", "-sha256", "-sign", private_key],
                                   input=signing, capture_output=True, check=True).stdout
        # OpenSSL emits ASN.1 DER ECDSA; JWT requires fixed-width r || s.
        return f"{header}.{claims}.{b64url(der_to_raw(signature))}"
    except (OSError, subprocess.CalledProcessError, ValueError) as error:
        raise StatusError("Could not create App Store Connect token; verify OpenSSL and private-key configuration.") from error


def der_to_raw(signature: bytes) -> bytes:
    """Convert an OpenSSL P-256 DER signature to the JWT 64-byte representation."""
    if len(signature) < 8 or signature[0] != 0x30:
        raise ValueError("invalid ECDSA signature")
    pos = 2
    if signature[1] & 0x80:
        n = signature[1] & 0x7f
        pos = 2 + n
    values = []
    for _ in range(2):
        if signature[pos] != 2:
            raise ValueError("invalid ECDSA integer")
        length = signature[pos + 1]
        value = signature[pos + 2:pos + 2 + length].lstrip(b"\0")
        values.append(value.rjust(32, b"\0"))
        pos += 2 + length
    raw = b"".join(values)
    if len(raw) != 64:
        raise ValueError("invalid P-256 signature length")
    return raw


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise StatusError("App Store Connect returned a redirect; refusing to forward credentials.")


def get_json(url: str, bearer: str) -> dict:
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != "https" or parsed.hostname != HOST or parsed.port not in (None, 443):
        raise StatusError("Refusing an untrusted App Store Connect URL.")
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {bearer}",
                                                    "Accept": "application/json"}, method="GET")
    opener = urllib.request.build_opener(NoRedirect)
    try:
        with opener.open(request, timeout=20) as response:
            return json.loads(response.read())
    except StatusError:
        raise
    except urllib.error.HTTPError as error:
        if error.code == 404:
            raise ResourceNotFound("App Store Connect resource was not found.") from None
        raise StatusError(f"App Store Connect request failed with HTTP {error.code}.") from None
    except (urllib.error.URLError, TimeoutError, ValueError, OSError):
        raise StatusError("App Store Connect request failed (network or invalid response).") from None


def resource(url: str, bearer: str) -> dict:
    data = get_json(url, bearer).get("data")
    if not isinstance(data, dict):
        raise StatusError("App Store Connect response omitted the requested resource.")
    return data


def pages(url: str, bearer: str) -> list[dict]:
    result, seen = [], set()
    for _ in range(PAGE_LIMIT):
        if url in seen:
            raise StatusError("App Store Connect pagination loop detected.")
        seen.add(url)
        response = get_json(url, bearer)
        data = response.get("data", [])
        if not isinstance(data, list):
            raise StatusError("App Store Connect returned an invalid collection.")
        result.extend(item for item in data if isinstance(item, dict))
        nxt = response.get("links", {}).get("next")
        if not nxt:
            return result
        url = urllib.parse.urljoin(BASE + "/", nxt)
        # Validate before the next request; never send the bearer to a foreign host.
        parsed = urllib.parse.urlsplit(url)
        if parsed.scheme != "https" or parsed.hostname != HOST:
            raise StatusError("Refusing an untrusted pagination URL.")
    raise StatusError("App Store Connect pagination exceeded the safety limit.")


def exact_run_commit(run: dict) -> tuple[str, str, dict]:
    attrs = run.get("attributes")
    if not isinstance(attrs, dict) or type(attrs.get("isPullRequestBuild")) is not bool:
        raise StatusError("Build run is missing Apple's documented isPullRequestBuild boolean.")
    # sourceCommit is the commit Xcode Cloud built, for tag, branch and pull-request builds alike;
    # destinationCommit is null except as a pull request's target branch.
    field = "sourceCommit"
    metadata = attrs.get(field)
    if not isinstance(metadata, dict):
        raise StatusError(f"Build run is missing Apple's {field} commit metadata object.")
    sha = metadata.get("commitSha")
    if not isinstance(sha, str) or not re.fullmatch(r"[0-9a-fA-F]{40}|[0-9a-fA-F]{64}", sha):
        raise StatusError(f"Build run has no valid {field}.commitSha.")
    return sha.lower(), field, attrs


def build_release_metadata(build: dict, bearer: str) -> dict:
    build_id = build.get("id")
    attrs = build.get("attributes")
    if not isinstance(build_id, str) or not isinstance(attrs, dict):
        raise StatusError("App Store Connect returned a build without its documented id/attributes.")
    url = (f"{BASE}/builds/{urllib.parse.quote(build_id, safe='')}/preReleaseVersion?"
           + urllib.parse.urlencode({"fields[preReleaseVersions]": "version,platform"}))
    try:
        related = get_json(url, bearer).get("data")
    except ResourceNotFound:
        related = None
    release_attrs = related.get("attributes") if isinstance(related, dict) else None
    if not isinstance(release_attrs, dict):
        release_attrs = {}
    marketing_version = release_attrs.get("version")
    platform = release_attrs.get("platform")
    return {"id": build_id, "buildNumber": attrs.get("version"),
            "platform": platform if isinstance(platform, str) else None,
            "marketingVersion": marketing_version if isinstance(marketing_version, str) else None,
            "processingState": attrs.get("processingState")}


def status(commit: str, version: str | None = None, tag: str | None = None,
           build_run_id: str | None = None, workflow_id: str | None = None,
           env: dict[str, str] | None = None) -> dict:
    if not EXACT_SHA.fullmatch(commit):
        raise StatusError("Commit must be an exact 40- or 64-character hexadecimal SHA.")
    bearer = token(env)
    run_data = None
    if build_run_id:
        run_data = resource(f"{BASE}/ciBuildRuns/{urllib.parse.quote(build_run_id, safe='')}", bearer)
    elif workflow_id:
        runs = pages(f"{BASE}/ciWorkflows/{urllib.parse.quote(workflow_id, safe='')}/buildRuns?limit=200", bearer)
        for item in runs:
            run_commit, _, _ = exact_run_commit(item)
            if run_commit == commit.lower():
                run_data = item
                break
    else:
        raise StatusError("Provide --build-run-id or --workflow-id to query a bounded resource collection.")
    if run_data is None:
        return {"status": "not-found", "requestedCommit": commit, "verifiedCommit": None,
                "version": version, "versionStatus": "unknown",
                "buildRun": None, "message": "No build run for the exact requested commit."}
    verified_commit, commit_field, attrs = exact_run_commit(run_data)
    if verified_commit != commit.lower():
        raise StatusError("The requested build run belongs to a different commit.")
    run_id = run_data.get("id")
    builds = pages(f"{BASE}/ciBuildRuns/{urllib.parse.quote(str(run_id), safe='')}/builds?limit=200", bearer)
    build_statuses = [build_release_metadata(build, bearer) for build in builds]
    release_versions = [item["marketingVersion"] for item in build_statuses
                        if item["marketingVersion"] is not None]
    all_versions_known = bool(build_statuses) and len(release_versions) == len(build_statuses)
    if version is None:
        version_status = "unknown"
    elif any(release_version != version for release_version in release_versions):
        version_status = "mismatch"
    elif all_versions_known:
        version_status = "matched"
    else:
        version_status = "unknown"
    return {"status": attrs.get("completionStatus") or attrs.get("executionProgress") or "unknown",
            "requestedCommit": commit, "verifiedCommit": verified_commit,
            "commitField": f"attributes.{commit_field}.commitSha",
            "commitType": "pull-request-source" if attrs["isPullRequestBuild"] else "branch-or-tag",
            "version": version, "versionStatus": version_status,
            "tag": tag, "buildRun": {"id": run_id, "url": f"https://appstoreconnect.apple.com/ci/builds/{urllib.parse.quote(str(run_id), safe='')}",
                                      "progress": attrs.get("executionProgress"),
                                      "completion": attrs.get("completionStatus")},
             "builds": build_statuses}


def setup_command(service: str, replace: bool = False) -> str:
    # Nothing after -w, so security prompts and the secret stays out of shell history and ps.
    update = " -U" if replace else ""
    return f'security add-generic-password{update} -a "$USER" -s {service} -w'


def keychain_value(service: str) -> str | None:
    """Return a generic password's value ("" when it is empty), or None when the entry is missing."""
    try:
        # Only the service name goes on the command line; the value comes back on stdout.
        result = subprocess.run(["security", "find-generic-password", "-w", "-s", service],
                                stdin=subprocess.DEVNULL, capture_output=True, text=True)
    except OSError:
        raise StatusError("Could not run the macOS security tool to read Keychain credentials.") from None
    if result.returncode == SECURITY_ITEM_NOT_FOUND:
        return None
    if result.returncode:
        raise StatusError(f"Could not read Keychain entry {service} (security exited {result.returncode}).")
    return result.stdout.rstrip("\n")


def keychain_environment() -> dict[str, str]:
    """The status code's environment: Keychain credentials in, any stale ASC_TOKEN out."""
    env = {name: value for name, value in os.environ.items() if name != "ASC_TOKEN"}
    missing, empty = [], []
    for name, service in KEYCHAIN_SERVICES:
        value = keychain_value(service)
        if value is None:
            missing.append(service)
        elif not value:
            empty.append(service)
        else:
            env[name] = value
    problems = []
    if missing:
        problems.append("Keychain credentials missing: " + ", ".join(missing)
                        + ". Add each one; security prompts for the value:\n"
                        + "\n".join(f"  {setup_command(service)}" for service in missing))
    if empty:
        # The entry exists, so a plain add fails with "already exists"; -U replaces it.
        problems.append("Keychain credentials empty: " + ", ".join(empty)
                        + ". Replace each one; security prompts for the value:\n"
                        + "\n".join(f"  {setup_command(service, replace=True)}" for service in empty))
    if problems:
        raise StatusError("\n".join(problems))
    env["ASC_PRIVATE_KEY_FILE"] = os.path.expanduser(env["ASC_PRIVATE_KEY_FILE"])
    if not os.path.isfile(env["ASC_PRIVATE_KEY_FILE"]):
        raise StatusError("Keychain entry cauldron-asc-key-path does not point to a .p8 file. Replace it: "
                          + setup_command("cauldron-asc-key-path", replace=True))
    return env


def tag_commit(tag: str) -> str:
    try:
        result = subprocess.run(["git", "rev-parse", "--verify", "--quiet", f"refs/tags/{tag}^{{commit}}"],
                                cwd=ROOT, stdin=subprocess.DEVNULL, capture_output=True, text=True)
    except OSError:
        raise StatusError("Could not run git to resolve the tag.") from None
    sha = result.stdout.strip()
    if result.returncode or not EXACT_SHA.fullmatch(sha):
        raise StatusError(f"Tag {tag} was not found locally or does not point to a commit. Run git fetch --tags and retry.")
    return sha.lower()


def keychain_status(commit: str | None, version: str | None, tag: str | None,
                    build_run_id: str | None, workflow_id: str | None) -> dict:
    # Cheap argument checks come first so a bad invocation never touches the Keychain.
    if tag is not None:
        match = RELEASE_TAG.fullmatch(tag)
        if not match:
            raise StatusError("--tag must look like vX.Y.Z.")
        if version is not None and version != match[1]:
            raise StatusError(f"--version {version} does not match --tag {tag}.")
        version = match[1]
    elif commit is None:
        raise StatusError("Give an exact commit SHA or --tag vX.Y.Z.")
    if commit is not None and not EXACT_SHA.fullmatch(commit):
        raise StatusError("Commit must be an exact 40- or 64-character hexadecimal SHA.")
    if build_run_id is None:
        workflow_id = workflow_id or XCODE_CLOUD_WORKFLOW_ID
        if not workflow_id:
            raise StatusError("No Xcode Cloud workflow ID. Set XCODE_CLOUD_WORKFLOW_ID in tools/cloud_status.py, "
                              "or pass --workflow-id.")
    if tag is not None:
        resolved = tag_commit(tag)
        if commit is not None and commit.lower() != resolved:
            raise StatusError(f"Tag {tag} points to a different commit than the one given.")
        commit = resolved
    return status(commit, version, tag, build_run_id, workflow_id, env=keychain_environment())


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("commit", nargs="?")
    parser.add_argument("--version")
    parser.add_argument("--tag")
    parser.add_argument("--build-run-id")
    parser.add_argument("--workflow-id")
    parser.add_argument("--keychain", action="store_true",
                        help="read credentials from the login Keychain; --tag vX.Y.Z then resolves the commit "
                             "and version, and the workflow ID defaults to XCODE_CLOUD_WORKFLOW_ID")
    args = parser.parse_args(argv)
    if not args.keychain and args.commit is None:
        parser.error("the commit argument is required without --keychain")
    try:
        if args.keychain:
            result = keychain_status(args.commit, args.version, args.tag, args.build_run_id, args.workflow_id)
        else:
            result = status(args.commit, args.version, args.tag, args.build_run_id, args.workflow_id)
        print(json.dumps(result, indent=2))
        return 0
    except StatusError as error:
        print(f"cloud-status: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
