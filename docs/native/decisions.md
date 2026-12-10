# Cauldron native: decisions

Grilling session with Chris, started 2026-10-09. Background and costs: [ios-switch-cost.md](ios-switch-cost.md).

## Round 1 (2026-10-09)

1. **Data lives on the device.** SwiftData synced through iCloud (CloudKit private database), Apple Foundation Models for AI (on-device + iOS 27 Private Cloud Compute). No server.
2. **The web app and API are retired** once the native app ships.
3. **Audience: Chris only for now**, installed via TestFlight/Xcode, but built clean enough to submit to the App Store later.
4. **No households or sharing, at all.** Dropped, not deferred.
5. **Full parity in the native app**: recipes, Distill imports, Brew, Week planner, Gather list, macro tracker (diary, describe-it, log a recipe, recents/favourites, weigh-ins, targets, adaptive targets), plus HealthKit.

## Round 2 (2026-10-09)

6. **iOS 27 and macOS 27 minimum.** Needed for the Private Cloud Compute model.
7. **Same repo** (xchrisbailey/cauldron.srcery). Tag the last TypeScript version, then remove it and put the Xcode project in.
8. **Start fresh.** No data migration. Demo data appears only in debug builds.
9. **Mac app is multiplatform SwiftUI** in the same target, with Mac layout (sidebar, menus, shortcuts) from day one, shipping alongside iPhone.
10. **When AI is unavailable:** recipe parsing falls back to the on-device model and the result is marked rough. Macro estimates are queued and finished later, never guessed.
11. **Hosting is dropped.** Close deploy PRs #153–#155 and #21 as not planned. The web app is never deployed.
12. **HealthKit:** read weight, and write eaten energy, protein, carbs and fat. Don't read active energy.
13. **Look and feel:** native iOS/macOS structure (tab bar, lists, sheets, swipe actions) in srcery style, with Catppuccin Mocha/Latte, Geist and Geist Mono, and the brand voice. (Colours, wording and the icon superseded by decision 38.)

## Round 3 (2026-10-09)

14. **Apple Developer Program: Chris already has an account.**
15. **Code layout:** a pure Swift package `CauldronKit` holds the parser, scaling, macro maths, adaptive targets and copy, with the multiplatform app on top. Cloud threads can build and test `CauldronKit` on Linux.
16. **Builds:** Remote Control sessions on Chris's Mac (cauldron folder) build the app and run it on the simulator and devices.
17. **TypeScript stays on main until parity.** Then tag `web-final` and remove it in one PR.
18. **New import source:** photograph a recipe (on-device text recognition, then the same AI parsing). This is added to URL, share sheet and paste.
19. **Native extras in v1:** a Brew Live Activity (Lock Screen timers) and a today's-macros widget. Siri/Shortcuts come later.
20. **Backup:** JSON export in Settings.
21. **Tracking:** a new native epic replaces #22, with tickets in the existing format. Close #17 (video transcription) and #24 (households) as not planned.
22. **CI/CD is for TestFlight releases only.** Tests, lint and format run locally on Chris's Mac, not in CI.

## Round 4 (2026-10-09)

23. **TestFlight ships from Xcode Cloud**, triggered by a `v*` tag.
24. **Remove the existing GitHub workflows now** (PR CI and the weekly live-import check).
25. **Name "Cauldron"**, bundle ID `computer.srcery.cauldron`, iCloud container `iCloud.computer.srcery.cauldron`.
26. **Conventions:** Swift 6 strict concurrency, SwiftUI with Observation, SwiftData `@Query`, Swift Testing, Apple `swift-format` (run locally). CLAUDE.md is rewritten for the Swift stack in the first native PR.

## Round 5 (2026-10-12)

27. **Gemini Flash does the heavy AI for now** (recipe extraction, divine macros, describe-it), not Apple's Private Cloud Compute model. Chris is putting off the PCC entitlement, which needs App Store Small Business Program enrolment. The app calls the Gemini REST API directly from the device (`gemini-3.5-flash-lite` by default, overridable in Settings) with structured JSON output. There's still no server.
    - **The key is never compiled into the app.** Chris pastes his Gemini API key into Settings once. It's stored in the Keychain with iCloud Keychain sync, so iPhone and Mac both get it.
    - `RecipeAI` stays a protocol with a Gemini provider now. A PCC provider can be added later behind the same interface without touching callers.
    - The decision 10 rules still apply with Gemini as the primary: offline or no key means recipe parsing falls back to the on-device model (marked rough), and macro estimates are queued.
    - Decision 6 (iOS/macOS 27 minimum) stays, since SwiftData and on-device Foundation Models want it and PCC may come back.

## Round 6 (2026-10-14)

28. **Any AI provider the cook has a key for.** Gemini, OpenAI or Claude, chosen in Settings, each with its own Keychain key; the cheapest capable model is the default for each (Gemini Flash-Lite, GPT Luna, Claude Haiku). Decision 27's rules carry over to whichever is chosen.
29. **The week starts on any day**, chosen in Settings and synced (the web offered Monday or Sunday, kept per browser). Stirring a recipe into the week can spread it over several days, one serving a day by default for meal prep.

## Round 7: parity (2026-10-15)

The #186 audit read the web app against the native one, area by area. Chris's calls:

30. **Fixed to match the web:** copy a diary day or meal; duplicate a recipe; filter the library by tag and rename a tag, with "Clear filters"; mark brewed from the recipe page; log a recipe from Brew's last step; tick off ingredients on the recipe page; print a recipe; fix and reset a misread ingredient line in the editor; add or change a step timer; keep an unfinished new recipe and offer to restore it; field errors shown on leaving the field; ⌘K quick-open on the Mac; an import's macros estimated into the draft for review (queued only when the AI can't be reached); the web's limits on queued estimate input; Brew using the page's unit choice, which is remembered; a dropped recipe going through the spread step and landing where it was dropped; search covering descriptions and plurals, with the web's sort tie-break; Brew without steps offering Edit; free-text meal titles counted as the web counts them.
31. **Units are metric by default** (cm, kg) on every screen, as on the web, until the cook chooses otherwise.
32. **Dropped:** the library's grid/list toggle. The native list of cards stays.
33. **Gone with the server (decisions 1, 2, 11 and 27):**
    - Instagram captions come from the post page's preview tags only; the web read them through Meta's oEmbed with a token, which needs a server.
    - Imports run on the device, inside the import sheet: no job queue that survives a relaunch, no 100-a-day import budget (the provider's own rate limit applies), and the import text isn't kept for seven days.
    - Accounts, sign-in, households, hosting, rate limiting and the photo upload pipeline (decisions 1, 2, 4 and 11).

## Round 8: retire the web app (2026-10-16)

34. **Parity is called.** After v0.3.0, Chris said the native app covers everything, so #186's week of native-only use is waived. The TypeScript web app and API are removed from the repo, and the last version is at the `web-final` tag on main. `brand/build.ts` stays, as a small Bun package of its own, because it draws the Apple app icons.

## Round 9: just a recipe box (2026-12-01)

35. **Cauldron is only a recipe box.** Chris moved meal planning (the Week, Gather and the pantry) and macro counting (the Tracker, HealthKit, the macros widget, and macros shown or estimated on recipes) out of Cauldron, to a separate app for later, Macro Major. Epic [#285](https://github.com/xchrisbailey/cauldron.srcery/issues/285). What stays: the library, the editor, imports and the share sheet, AI recipe reading with the on-device fallback, forgiving search, Brew with its timers and Live Activity, tags, cooks, photos, print and export.
36. **Nothing in iCloud is deleted.** The production CloudKit schema can't drop a record type or a field, so every planner and tracker model stays registered in `CauldronStore.models`, field for field, in `Data/Retired/`, and nothing reads or writes it. The local store needs no migration and the schema doesn't change, so a release needs no CloudKit deploy. A recipe's stored macros stay and keep exporting, but nothing shows or estimates them. Before the first build without these screens, Chris kept a final export from 0.3.12 ([#275](https://github.com/xchrisbailey/cauldron.srcery/issues/275)).
37. **The export format is version 2**: it drops the plan, Gather, pantry and tracker sections and `preferences.weekStartsOn`. A version 1 file still reads.

## Round 10: Bedrock (2026-12-01)

38. **Cauldron adopts Bedrock**, Chris's design system (github.com/xchrisbailey/bedrock), in place of Catppuccin. Epic [#295](https://github.com/xchrisbailey/cauldron.srcery/issues/295); the approved mockups are in `docs/native/bedrock/mockups.html`.
    - **Tokens only.** The app and its extensions link the `Bedrock` Swift package and read its semantic colours through `Brand.Colors` (bg, bgSurface, text, primary, the signals); the clay and teal ramps appear only on tag chips (`Brand.Tags`). Spacing and radii are `Space` and `Radius`, and text goes through `.bedrockType` with Bedrock's eight styles. The Catppuccin colour sets are gone, and `make lint` rejects raw, system and `Palette` colours outside `Shared/BrandColors.swift`.
    - **Geist stays**, as Bedrock's Geist font set (`.bedrockFontSet(.geist)` at every window root), with every quantity, unit, time and date in the `code` style (Geist Mono).
    - **Light is the default.** Settings › Appearance offers Light, Dark or Follow system, per device. A choice saved as Latte, Mocha or System becomes Light, Dark or Follow system.
    - **Liquid Glass on everything that floats:** the system tab bar with the search tab beside it, the toolbars and the Mac's sidebar (no opaque bar backgrounds), New recipe (+) and Start cooking as tinted glass, Cook mode's Previous and Next in one glass bar, and the Import sheet at a partial height. Content stays on `bg` and `bgSurface` and scrolls under the glass. Only the one primary action is tinted.
    - **Everyday words by default.** Every string with a spellbook verb has an everyday form, which the app shows unless the device's **Magic words** switch in Settings is on (off by default). Errors, quantities and the literal part of delete confirmations use everyday words in both modes. CauldronKit's tests hold every magic string to an everyday form and keep magic words out of everyday text.
    - **Simmer is the app icon** (iPhone light, dark and tinted, and every Mac size), and `brand/build.ts` no longer writes the icon set. (Replaced by Bubbles in decision 39.) The app shows no mark of its own inside its screens, so there is nothing else to swap.
39. **Bubbles replaces Simmer as the app icon** (2026-12-02). Simmer's detailed 3D render blurred at home-screen size. Bubbles follows Apple's app icon guidance: one focal shape (a paper cauldron with three coral bubbles rising, on an indigo tile), flat layers that Liquid Glass lights on its own, and light, dark and tinted versions, in Bedrock's colours. Chris picked it from three options (Flame, Bubbles, Above). `brand/build.ts` draws it from one definition and writes every iPhone and Mac size into `AppIcon.appiconset`, with `@resvg/resvg-js` as its one dependency for rendering.

## Round 11: recipe macros come back (2026-12-07)

40. **Recipes show and estimate macros again.** Decision 35 took out more than Chris meant: macro *tracking* (the Tracker, targets, HealthKit, the macros widget) stays in Macro Major, but a recipe's own macros come back as they were before #279. The recipe page's macros section, the macro line on recipe cards, the editor's macro fields, the estimate during an import and in the share sheet, and Settings' estimate for every recipe without macros all return, restyled to Bedrock and with copy in both forms (everyday "Estimate macros", magic "Divine macros").
    - **Decision 10 holds:** estimates come from the chosen cloud provider. With no key or no network they are queued and finished later, never guessed on the device. A keyless on-device estimate is a separate, later spec.
    - **The queue's record comes back into use.** `AIJobRecord` and `RecipeRecord.aiJobs` were kept field for field (decision 36), so the schema doesn't change and no CloudKit deploy is needed. Only `recipeMacros` jobs run, including any left waiting from 0.3.x; a leftover `mealEstimate` job or diary entry from the Tracker is never read, changed or deleted.
    - Decision 36's "nothing shows or estimates them" no longer applies to a recipe's macros; the rest of 35 and 36 stands.

## Round 12: Liquid Glass app icons (2026-12-10)

41. **Porcelain Brew and three alternates replace Bubbles.** Cauldron adopts the same Icon Composer (`.icon`) workflow and Settings picker pattern as Grimoire (`docs/specs/app-icons.md`): **Porcelain Brew** (`brand/Cauldron.icon`) is the default icon, with **Cobalt Enamel**, **Cast Iron**, and **Open Simmer** available per device in Settings › App icon (`UserDefaults`, never synced in `PreferencesRecord`). Transparent-layer PNG artwork and Light/Dark `fill-specializations` replace `AppIcon.appiconset` and `brand/build.ts`'s SVG icon export; `site/build.mjs` reads static PNGs exported from `brand/Cauldron.icon` via `ictool`.
