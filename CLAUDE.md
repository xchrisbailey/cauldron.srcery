# Cauldron

@AGENTS.md

A personal recipe box, by srcery. It is a native iOS 27 / macOS 27 SwiftUI app with no server, built for Chris and installed through TestFlight. The native build-out (epic [#157](https://github.com/xchrisbailey/cauldron.srcery/issues/157)) is finished. New work is a standalone issue, or a sub-issue of an open epic, that says what it depends on and when it's done; see `docs/agents/issue-tracker.md`. The decisions behind it are in `docs/native/decisions.md`. Meal planning and macro tracking moved out of Cauldron to a separate future app, Macro Major (decision 35, epic [#285](https://github.com/xchrisbailey/cauldron.srcery/issues/285)); don't add them back here. A recipe's own macros stay in Cauldron (decision 40).

## Layout

- `apple/Cauldron`: the multiplatform SwiftUI app (bundle ID `computer.srcery.cauldron`), one target for iPhone and Mac. `apple/CauldronTests` holds its tests.
- `apple/CauldronKit`: a local Swift package with the domain logic: the ingredient line parser, units and scaling, recipe search, imports, dates, timers, the export format and the copy module. It imports no UIKit, AppKit, SwiftUI or SwiftData, so it builds and tests on Linux.
- `apple/project.yml`: the source of the Xcode project. `Cauldron.xcodeproj` is generated from it with XcodeGen and committed (Xcode Cloud needs it). Source folders are synced, so a new Swift file needs no project change. Edit `project.yml` for targets, settings, capabilities and packages, run `make project`, and commit both. For `Config/*-Info.plist`-only changes in `project.yml`, restore `Cauldron.xcodeproj/project.pbxproj` if only XcodeGen group IDs churned (`make lint-project` checks for zero `TEMP_` IDs).
- `docs/native`: decisions, plan, and how-to notes.
- `brand/`: the brand marks, `build.ts` (which draws `mark-*.svg` and `lockup-*.svg`), and the four Icon Composer `.icon` bundles (`Cauldron.icon`, `CobaltEnamel.icon`, `CastIron.icon`, `OpenSimmer.icon`). See `brand/README.md`.
- The old TypeScript web app and API were removed at parity (#186). They live on at the `web-final` tag, with the conventions they were built under in that version of this file.

## Stack

- **Swift 6 language mode with strict concurrency**, on iOS 27 and macOS 27 only.
- **UI**: SwiftUI with Observation (`@Observable`, no `ObservableObject`). Native structure styled with Bedrock: a tab bar on iPhone, a sidebar on Mac, lists, sheets and swipe actions.
- **Data**: SwiftData, read in views with `@Query`, synced through the iCloud private database `iCloud.computer.srcery.cauldron`. There are no accounts and no sharing.
- **AI**: Gemini, OpenAI or Claude, called straight from the device behind the `RecipeAI` service, with the user's own key from the Keychain (decision 27; see `docs/native/ai.md`). Recipe parsing falls back to Apple's on-device model when the chosen provider can't be reached and is then marked rough.
- **Tests**: Swift Testing (`import Testing`, `@Test`, `#expect`) for domain and app tests. The UI automation target uses XCTest solely for Apple's `XCUIApplication` API.
- **Lint and format**: Apple `swift-format`, configured in `apple/.swift-format`.
- **CI/CD**: GitHub Actions (`.github/workflows/ci.yml`, Xcode 27 runners) runs lint, the CauldronKit, tooling and app tests (Mac and iOS simulator, unsigned) on every PR and push to main, skipping the jobs a change doesn't touch (manual `workflow_dispatch` runs everything). A ruleset requires its checks before anything merges into `main`, so merge with `gh pr merge --auto --squash`. CI is the gate for the full suite: the pre-push hook only lints, plus CauldronKit's tests when the package changed. `make ready` runs the full suite locally, which release preflight needs. Xcode Cloud ships TestFlight builds on `v*` tags and does nothing else.

## Commands

Run these from `apple/`:

- `make ready`: lint, package tests, Mac app tests, iOS app/UI tests and tooling tests. Mac UI automation is opt-in; see `docs/native/ui-evidence.md`. A release tag needs a passing run on its commit. Day to day, run focused checks for what you changed and let CI run the rest.
- `make format` rewrites sources; `make lint` fails on anything it would change and on lint rules.
- `make test-kit`: `swift test` for `CauldronKit`, including its tear property tests. This is the only one that runs on Linux.
- `make test-models`: the tear model tests of `CauldronKit` (`docs/native/tear.md`). They need Bun and aren't part of `make ready`.
- `make test-mac`, `make test-ios`: the app's tests on macOS and on the iOS simulator (`IOS_SIMULATOR` overrides the destination). On a locked Mac the host-app runner hangs at `shield(2001)`, so the runner and `make test-mac` build first, then refuse to start the tests on a locked screen (`CGSSessionScreenIsLocked`, checked before and after the build); use build-for-testing (`xcodebuild -project Cauldron.xcodeproj -scheme Cauldron -skipPackagePluginValidation -destination "platform=macOS" build-for-testing`) and CI (`App tests (mac)`).
- `make build`: build the app for both platforms. `make project`: regenerate the Xcode project from `project.yml`.

**Where work can run.** Cloud sessions are on Linux: they build and test `CauldronKit` only (`swift build` and `swift test` in `apple/CauldronKit`) and can't build the app. Anything that touches the app target, SwiftData, the simulator, a device, signing or TestFlight runs on Chris's Mac. A ticket whose "Done when" needs a device or a second iCloud device is finished by Chris; say plainly which checks you ran and which are his.

## Build order

Follow the "Depends on" line at the top of each ticket. The ingredient line parser feeds the editor and every importer, so keep it strict and keep its whole test corpus.

## Conventions

- **The web app is history, not a spec.** It is at the `web-final` tag if you need to see how something used to behave, but the Swift code and its tests are now the reference.
- **Domain logic lives in `CauldronKit`** as pure functions over plain `Sendable` value types. No SwiftData models, no views and no Apple-only frameworks in it. Use Foundation only where swift-corelibs-foundation has it on Linux.
- **Services behind protocols.** Every external dependency (the AI model, network fetches, the clock, notifications) is a protocol with a live implementation and a test double. Views and models get them through the SwiftUI environment or an initialiser. Tests use the doubles and an in-memory `ModelContainer`, never the real service.
- **SwiftData models must stay CloudKit-compatible**: every property optional or defaulted, every relationship optional with an inverse, no `@Attribute(.unique)`. Photos use `.externalStorage`. Once data has synced, schema changes are additive only. The retired planner and tracker models in `Data/Retired/` stay registered and untouched (decision 36).
- **Only `CauldronStore` opens a store.** Get every `ModelContainer` from `CauldronStore.container(_:)`, and use `.inMemory` in tests and previews. Never create one with a default configuration: SwiftData's default file is shared between unsandboxed Mac apps, and opening it once rewrote another app's data. `make lint` rejects a container made anywhere else, and the Mac app stays sandboxed. Don't write outside the repo, the app's container or the scratch directory from code or tests.
- **Ingredients** are always stored structured (quantity, unit, item, note, original line). Never store only a free-text blob.
- **Copy**: every user-facing string comes from the copy module in `CauldronKit`. Everyday words are the default; a string with a magic form (Conjure, Distill, Summon, Brew, Banish, Divine) shows it only when the Magic words switch in Settings is on (#292). Errors, quantities, step controls and the literal part of delete confirmations are always in everyday words. No string literals in views; for enforced parser scope and local exceptions, read `docs/agents/copy-lint.md`.
- **Design**: Bedrock (`AGENTS.md` Part B, epic [#295](https://github.com/xchrisbailey/cauldron.srcery/issues/295)). Colours, spacing, radius and type come from the `Bedrock` Swift package (`Colors`, `Space`, `Radius`, `.bedrockType`), read through the app's `Brand` layer; no raw colour values in the app. Light is the default appearance, with dark and Follow system in Settings. Geist for text and Geist Mono (the `code` style) for every quantity, unit, time and date. Liquid Glass on every floating control. The default app icon is Porcelain Brew (`brand/Cauldron.icon`), with three alternates selectable in Settings (decision 41).
- **Concurrency**: UI state is `@MainActor`. Don't silence the compiler with `@unchecked Sendable` or `nonisolated(unsafe)`; fix the isolation.
- **No force unwraps, `try!` or implicitly unwrapped optionals** outside tests (the linter enforces it).
- **Both platforms, both appearances.** A screen isn't done until it works on iPhone and Mac in light and dark. Use `#if os(...)` sparingly and keep it at the edge of a view.
- **Dependencies**: prefer Apple frameworks. A third-party package needs a reason in the PR, and one in `CauldronKit` must build on Linux.

## Delegation

Provider profiles in `.claude/agents/` and `.opencode/agents/` share the contracts in `docs/agents/roles/`. The main session is the lead: it owns architecture, schema, project settings/signing, and final review. Delegate bounded implementation and fact lookup through the named roles.

When delegating, integrating, stacking, reviewing or merging, read `docs/agents/orchestration.md`. For check evidence, worker-result contracts and checked integration, read `docs/agents/workflow.md`. The lead owns final validation, which is CI's required checks passing on the PR's head; workers use focused checks. Before release tags or CloudKit schema preparation, read `docs/native/data-model.md`.

## Agent skills

### Issue tracker

Before reading, publishing or updating issues, read `docs/agents/issue-tracker.md`.

### Triage labels

Before triaging or labelling issues, read `docs/agents/triage-labels.md`.

### Domain docs

Single-context. Before domain exploration or spec writing, read `docs/agents/domain.md`.
