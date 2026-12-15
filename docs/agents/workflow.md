# Local checks, completion and release evidence

These commands use Python 3's standard library and the existing Swift/Xcode toolchain. They do not push, tag, deploy schema, or run the live initializer. Evidence and full logs live under the shared Git directory's `cauldron/` folder, not in the checkout. `tools/workflow.py status` reports what actually ran.

## Focused work and final verification

From the repo root:

```sh
make -C apple test-focused PLATFORM=macos TEST=CauldronTests/ExportTests
make -C apple test-focused PLATFORM=ios 'TEST=CauldronTests/ExportTests/aSeededStoreExportsEveryRecordAndPhoto()'
python3 -B tools/checks.py package --filter CopyTests
make -C apple tooling-test
```

Use exact Xcode identifiers. A method identifier includes its parentheses; an exit-zero run with zero executed tests is a failure. The runner reads result bundles, records actual counts and classifies assertion, compilation, test-runner and selection failures separately. iOS runs share a lock; this is not permission to boot/drive an unrelated simulator. A run that finds the lock held queues behind it, printing who holds it, for up to two hours (`CAULDRON_LOCK_WAIT` seconds; `0` fails at once). To queue several runs, start them one after another.

A run's result is its exit code and the record at `.git/cauldron/runs/<id>/result.json`; the last line names it. Read that record for pass or fail. Piping the run into `tail` or `grep` reports the pipe's exit status, so a failed run reads as zero.

For UI interaction checks and inspectable image artifacts, read [UI evidence](../native/ui-evidence.md). Use the explicit isolated UI-test launch contract; a separate UI-test runner does not automatically make the app's store or services safe. Rendering success alone is not layout or accessibility verification.

During behaviour changes, use the relevant failing assertion and then focused green checks. For behaviour-preserving work, record a passing baseline. Compiler failures or intentionally empty code do not establish behavioural red. Copy catalogue, export decoding, schema and cross-platform rendering checks are related contracts, not unrelated unit tests; include them when that surface changes.

Commit the slice, merge the latest integration tip if needed, and run focused checks on the clean resulting head. Dirty-run evidence is retained for diagnosis, but does not establish committed completion. The full suite runs in CI: the PR's required checks passing on its current head are the final validation, and the lead confirms them with `gh pr checks`. `make -C apple ready` runs the same suite locally (lint, all package tests, Mac app tests, iOS app and UI tests, and tooling tests), plus the two Vision text-recognition tests CI's runners can't run. A release tag needs it; otherwise run it by hand only when a change touches text recognition. Mac UI automation remains explicit opt-in. An infrastructure retry is recorded separately from the failed run; it does not rewrite the failed record as a pass.

## Worker completion and checked integration

Keep briefs and worker-result JSON in the common Git state directory or another untracked location outside the checkout. The brief identifies one bounded ticket/slice and its acceptance IDs:

```json
{"version":1,"ticket":"example","criteria":["persists-total","rejects-overassignment"]}
```

The worker returns full commit/base SHAs, complete/partial/blocked status, every criterion and evidence, runner-record paths, remaining work, and manual checks. The full interface is in `tooling-contract.md`. A complete status cannot omit criteria, carry remaining work, or rely on failed/zero-test/stale/dirty checks. Human review still judges whether a test or change actually meets the criterion; JSON is not proof of product correctness.

Create an initially partial handoff with `tools/workflow.py template --brief /path/brief.json --base BASE --output /path/worker.json`; it refuses to overwrite an existing result. Fill it from actual work and checks, rather than treating the template as completion.

```sh
python3 -B tools/workflow.py worker-check --result /path/worker.json --brief /path/brief.json
python3 -B tools/workflow.py integrate feat/example --result /path/worker.json --brief /path/brief.json
```

Run integration from a clean, non-main integration checkout. The command validates source/target cleanliness, branch head and evidence, then fast-forwards only. Dirty/stale/conflicting work returns to its owner. It does not restructure stacks, create an untested merge commit, close issues or push. The worker must include the latest integration tip and retest before retrying.

## Local Git guardrails

Run `make -C apple setup-hooks` in the owning checkout. Installation is repository-local, refuses a different existing hooks path, and leaves hook files and user changes intact. The configured path is absolute to that checkout; keep it available, and reinstall after relocating it. Hooks use their owning tools but inspect the active worktree.

- Pre-commit checks **staged** Swift formatting/store/button policies, JSON/property-list parsing and Python syntax. It never formats, stages or stashes. Partially staged working copies do not substitute for staged content.
- Swift-aware [copy lint](copy-lint.md) checks visible literal/interpolated view titles in both staged and full-source checks. Keep exceptions attached to the specific call with a reason.
- Pre-push requires a clean checked-out revision for native/tooling/release changes. Native changes run `make lint`, plus CauldronKit's tests when the package changed; the full suite is CI's job. Tooling changes run tooling tests. Both test runs go through the pushed worktree's `tools/checks.py`, so the push shows its one-line result, run record path and any failing test names, and the full output stays in the run's log. The hook's own code checks that record before accepting a pass. A failing, zero-test or runner-failed run, or a record that doesn't match the pushed head, blocks the push. Other revisions must be validated from their own clean checkout.
- A release tag (`v*`) needs the tagged commit to be the clean checked-out HEAD and that commit/version's successful preflight, which already required the full suite. So a tag-only push runs no lint or tests; a branch pushed alongside it is still checked.
- For a new destination ref, no destination comparison commit is advertised. The hook compares from the merge base with the push remote's own `refs/remotes/<remote>/main`, never another remote's. Without a remote name or that tracking ref, or with no common ancestor (orphan branch, shallow clone), it checks the whole introduced history. Workers return local commits; the lead pushes native branches after review.
- As with any local Git hook, deliberate `--no-verify` bypasses it; these are local guardrails, not a remote security boundary. The server-side gate is CI: a ruleset on `main` requires its checks before a merge (`.github/workflows/ci.yml`).

## Release preparation

Read `docs/native/data-model.md` before schema work or any `v*` tag. Builds, development schema initialization, production promotion and TestFlight distribution are different events.

Start with `python3 -B tools/release.py plan VERSION` to inspect committed version consistency, changed model/registry sources and attestation requirements before building. The plan is read-only and advisory, not release approval. Resolve pending edits and finalize the version before the final readiness run. See [release tools](../native/release-tools.md) for revision scope and the authenticated, read-only Xcode Cloud status command; a tag or local test result cannot establish Apple's build or delivery state.

1. Set the version with `python3 -B tools/release.py bump X.Y.Z`, which edits only the version lines in `project.yml` and the generated project (`make project` also reorders unrelated entries). Commit it and run `make -C apple ready` on the clean release revision.
2. Use `python3 -B tools/release.py build --configuration Debug`, then the same command with `Release`, to create signed artifacts and revision-bound provenance without launching the app. Read the output paths. Missing or wrong signing fails preflight rather than weakening the runtime guard.
3. If models/registry changed since the preceding release, initialize Development using the guarded scratch-store command, then inspect **Development → Schema → Deploy Schema Changes** in CloudKit Console. Deploy listed changes and record `record-schema VERSION --phase deployed --note '...'`; if there is nothing to deploy, record `--phase production-current` and accurately describe that inspection. Both require matching initialization evidence. These are explicit human attestations, not remote API verification; never record `deployed` unless a deployment actually occurred. Stale or missing attestations block preflight; unchanged schema is reported as unchanged.
4. Run `make -C apple release-preflight VERSION=vX.Y.Z DEBUG_APP=/path/Debug/Cauldron.app RELEASE_APP=/path/Release/Cauldron.app`. It checks version, current-head full validation, signed environments/container/team, artifact provenance and required schema attestations. It does not make a tag.
5. Only with user authorization, create/push the version tag at the preflighted commit. The pre-push hook checks that evidence. Verify the Xcode Cloud result separately before claiming distribution.

When a phase changes, report its outcome or blocker. Keep bounded checks in the foreground when nothing independent can advance; never run `sleep`/`ps` polling loops over background `xcodebuild` or `make` commands, and do not repeatedly end the task with pending-job messages. Completion names the tested revision, actual results, and any explicit human checks left open.
