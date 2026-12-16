# UI evidence

Run a focused UI test through the shared runner, for example:

```sh
make -C apple test-focused PLATFORM=ios 'TEST=CauldronUITests/RecipeBoxUITests'
```

UI tests launch the app with the Debug-only `CAULDRON_UI_TEST_IN_MEMORY=1` contract. This is
deliberately independent of XCTest's app-process environment: the child process may not inherit
`XCTestConfigurationFilePath`. Never use `-localStore` for UI testing. The explicit flag selects
a disposable in-memory SwiftData container and thereby disables the app's synced-store launch
path. UI screenshot attachments are retained in the `.xcresult` bundle; export them to a
non-repository scratch/artifact directory with `xcrun xcresulttool export attachments --path
<result.xcresult> --output-path <artifact-directory>`.

To show screenshots in a PR body, run `python3 -B tools/evidence.py --pr N SHOT.png ...` after the PR
exists. It adds them to the `evidence` branch under `pr-N/` and prints Markdown image links to paste.

`checks.py ready` is the full local suite, which release preflight needs (CI runs the same on every PR): it runs lint, package tests, Mac app tests
(`CauldronTests` only), iOS app tests and iOS UI tests, plus tooling tests. The Mac UI suite is
intentionally opt-in because it requires interactive macOS automation (and hangs at `shield(2001)` whenever `CGSSessionScreenIsLocked` is true, so the runner refuses to start Mac host-app tests on a locked screen). Run it explicitly when
needed, for example `make -C apple test-focused PLATFORM=macos TEST=CauldronUITests/RecipeBoxUITests`.
Focused UI selections retain the runner's positive executed-test and skipped-test failure guards;
opting in never silently counts an omitted or skipped UI suite as passing. Readiness evidence
records required/executed targets and says `macosUITests: opt-in-not-run`; it does not imply those
tests ran.

`RecipeBoxUITests` is a smoke test of the recipe box shell on iPhone: it launches with the
in-memory contract, checks that only Recipes and Settings are offered, and opens Settings and comes
back. A test that needs recipes adds `-seed` to the in-memory contract, which fills the disposable
store with the five demo recipes; `-seed` alone never seeds an in-memory store. The week planner's screenshot suite left with the planner (decision 35).

Attachments prove that a screen rendered, not that it has no clipping or accessibility defects.
Review exported PNGs at representative narrow and wide sizes in light and dark appearance. Human
VoiceOver, real-device sizing, and second-device/iCloud behavior remain manual checks; do not infer
those from simulator screenshots.

Keep accepted historical screenshots and any waived checks in the originating issue and runner
handoff, with the actual producing revision. An accepted waiver is not a current-head test pass.
