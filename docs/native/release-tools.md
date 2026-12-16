# Release planning and Xcode Cloud status

These commands are advisory/status tools. Neither performs a build, signs, initializes CloudKit, creates a tag, modifies release evidence, or claims TestFlight delivery.

## Read-only release plan

```sh
python3 -B tools/release.py plan
python3 -B tools/release.py plan v1.2.3
```

The plan is based exclusively on committed `HEAD`. Dirty staged, unstaged, and untracked edits are explicitly excluded, so it never combines a work-in-progress version with a committed schema fingerprint. Its output reports project/generated version consistency, the previous reachable release tag, changed model/registry source paths, and required human schema evidence. A first release has no prior comparison and reports schema evidence as required. “Advisory” is not preflight success: follow the release preflight and schema instructions in `docs/agents/workflow.md` and `docs/native/data-model.md`.

## Read-only App Store Connect status

Provide an exact 40- or 64-character commit SHA and either an App Store Connect Xcode Cloud build-run ID or workflow ID:

```sh
python3 -B tools/cloud_status.py <exact-commit-sha> --workflow-id <workflow-id> --version 1.2.3 --tag v1.2.3
python3 -B tools/cloud_status.py <exact-commit-sha> --build-run-id <build-run-id>
```

Authentication supports either a pre-issued bearer token in `ASC_TOKEN`, or an API key configured with `ASC_KEY_ID`, `ASC_ISSUER_ID`, and `ASC_PRIVATE_KEY_FILE` (path to the private `.p8` file). Do not put credentials in command arguments, repository files, or logs. Use an App Store Connect key with the least privileges suitable for reading Xcode Cloud data. The client itself sends GET requests only, fixes the API host to `api.appstoreconnect.apple.com`, refuses redirects and untrusted pagination links, and bounds pagination. It does not log authorization material; auth/network errors are sanitized. Credential setup and any live permission/auth validation are human tasks.

The report uses Apple's documented [`CiBuildRun` schema](https://developer.apple.com/documentation/appstoreconnectapi/cibuildrun): the requested SHA is matched to `attributes.sourceCommit.commitSha`, the commit Xcode Cloud built, for tag, branch and pull-request builds alike. `destinationCommit` is null for tag and branch builds (it names a pull request's target branch), so it is never used. The commit is a metadata object, not a scalar string. Missing/malformed documented commit metadata is an explicit error, not a guessed fallback. The status reports which field matched.

The report returns Apple's build-run progress/completion values. For each CI build it keeps `Build.attributes.version` as `buildNumber`, then reads the documented related `preReleaseVersion` resource for the marketing `version` and `platform`. The optional `--version` is compared only with that marketing version; missing relationship data is `unknown`, and a known nonmatch is `mismatch`. Multiple builds retain their individual numbers, marketing versions, and platforms. Build-run/build metadata is not evidence of TestFlight delivery. Verify TestFlight separately. See Apple's [`CiBuildRun` endpoint](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-cibuildruns-_id_), [`builds` endpoint](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-cibuildruns-_id_-builds), [`Build preReleaseVersion relationship endpoint`](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-builds-_id_-prereleaseversion), and [`PrereleaseVersion` schema](https://developer.apple.com/documentation/appstoreconnectapi/prereleaseversion).

### Post-tag status from the Keychain

On the release Mac, `--keychain` reads the API key from the login Keychain instead of the environment. Store each value once; `security` prompts for it, so it never lands in shell history or `ps`:

```sh
security add-generic-password -a "$USER" -s cauldron-asc-key-id -w
security add-generic-password -a "$USER" -s cauldron-asc-issuer-id -w
security add-generic-password -a "$USER" -s cauldron-asc-key-path -w   # path to the .p8 file
```

To replace an entry, or fill one that exists but is empty, add `-U` before `-a`. The `.p8` itself stays a file; only its path is in the Keychain.

After pushing a release tag:

```sh
python3 -B tools/cloud_status.py --keychain --tag v1.2.3
```

With `--keychain`, `--tag` resolves the tag's commit with `git rev-parse refs/tags/v1.2.3^{commit}` and implies `--version 1.2.3`; a different `--version`, or a commit SHA that isn't the tag's, is an error. Fetch tags first if the tag was made elsewhere. An exact SHA still works in place of `--tag`.

The workflow ID comes from `XCODE_CLOUD_WORKFLOW_ID` at the top of `tools/cloud_status.py`. It holds Cauldron's TestFlight workflow; `--workflow-id` overrides it, and if it's ever cleared to `None` the command stops and says where to set it. `--build-run-id` skips the workflow lookup.

The Keychain values go to the status code as `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_PRIVATE_KEY_FILE`. Any `ASC_TOKEN` in your shell is dropped, so a stale token can't win. The values are never printed or passed on a command line; the one exception is the existing OpenSSL signing step, which takes the `.p8` path as an argument, as it does without `--keychain`. A missing entry names its service and the `security add-generic-password` command to add it; an empty one gets the `-U` command to replace it. If `security` fails for another reason, such as denied access, the error gives the service and exit code but not `security`'s own output.
