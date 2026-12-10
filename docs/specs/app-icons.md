# App icons and alternate icon picker

## Problem Statement

Cauldron's current app icon (**Bubbles**) is a flat SVG rendered into a legacy `.appiconset`. While it uses Bedrock colors, it lacks the sculpted studio-3D depth, Liquid Glass layering, and per-appearance richness of modern iOS 27 / macOS 27 icons — and users have no way to choose an alternate look that fits their Dock or Home Screen alongside sibling app Grimoire.

## Solution

Replace Cauldron's default app icon with **Porcelain Brew** — packaged as a transparent-layer Icon Composer bundle (`Cauldron.icon`) — and add an **App icon** picker directly beneath **Appearance** in **Settings** on both macOS and iOS so users can switch between four Bedrock-aligned icons:

- **Porcelain Brew** (Default, `Cauldron.icon`, `alternateIconName == nil`) — matte warm-cream stoneware cauldron with a recessed cobalt-indigo liquid-glass wave window, three floating terracotta-coral bubbles, and a brushed-gold four-point star on a deep slate-navy squircle.
- **Cobalt Enamel** (`CobaltEnamel.icon`) — satin-gloss Bedrock cobalt-blue enameled ceramic Dutch oven with a cream-glazed interior rim, debossed warm-cream four-point star, and three terracotta-coral bubbles on warm archival paper (dark graphite in Dark appearance).
- **Cast Iron** (`CastIron.icon`) — matte sand-cast iron cauldron with a Bedrock cobalt enameled rim collar, twin brushed copper-terracotta loop handles, and a blind-debossed circular star seal on deep obsidian charcoal.
- **Open Simmer** (`OpenSimmer.icon`) — overhead studio view of an obsidian-charcoal and warm-cream stoneware pot filled with simmering cobalt liquid and terracotta-coral bubbles, paired with a diagonal copper-and-charcoal cooking spoon on warm archival paper (dark graphite in Dark appearance).

The icon choice applies immediately, persists per device in `UserDefaults` (never synced via CloudKit / `PreferencesRecord`), keeps consistent plain names across everyday and magic wordings via `CauldronKit`'s `Copy` module, and supports iOS 27 and macOS 27 Light, Dark, Clear, and Tinted appearances.

## Behavior & Architecture

- **Icon catalog & copy in `CauldronKit`**:
  - `AppIcon` enum (`porcelainBrew`, `cobaltEnamel`, `castIron`, `openSimmer`) with stable raw values, `defaultIcon = .porcelainBrew`, `storageKey = "appIcon"`, `alternateIconName` (`nil` for `.porcelainBrew`), `previewAssetName`, and `init(alternateIconName:)` / `resolve(storedRawValue:)` fallbacks.
  - Plain copy entries in `Copy.settings.appIcon` (`AppIconCopy`) so views contain zero string literals and icon names stay unchanged when Magic words is toggled.
- **Per-device storage & platform applier seam in `Cauldron`**:
  - `AppIconStoring` (`UserDefaultsAppIconStore` in live launches, `InMemoryAppIconStore` in `.inMemory` tests and previews) keeps the choice strictly per-device.
  - `AppIconApplying` (`LiveAppIconApplier` in live launches, `NoOpAppIconApplier` in `.inMemory` / previews) + `@Observable AppIconController` owns selection, rollback on failure, launch restoration, system reconciliation, and error state:
    - **iOS**: Reconciles with `UIApplication.shared.alternateIconName` on launch and foreground activation, and calls `UIApplication.shared.setAlternateIconName(_:)` when switching. On failure, rolls back state and surfaces a dismissible alert.
    - **macOS**: Loads the selected preview asset image via `NSImage(named:)` and assigns `NSApplication.shared.applicationIconImage` (or resets it to `nil` for `.porcelainBrew`) on selection and launch restoration.
- **Settings UI**:
  - `AppIconSection` sits directly below **Appearance** in `SettingsView`.
  - Adaptive 4-column row (`AppIconGrid`) that wraps cleanly to 2 columns on compact widths or Accessibility Dynamic Type sizes, with `56×56` squircle previews (`AppIconTile`), `Brand.Colors.primary` selection ring, VoiceOver labels/selected trait, Reduce Motion support, and a muted macOS footer explaining that alternate icons apply while Cauldron is running.
- **Asset packaging**:
  - Transparent-layer Icon Composer bundles (`brand/Cauldron.icon`, `brand/CobaltEnamel.icon`, `brand/CastIron.icon`, `brand/OpenSimmer.icon`) compiled directly into `Cauldron` via `ASSETCATALOG_COMPILER_APPICON_NAME = Cauldron` and `ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS = YES`.
  - Light and Dark 1024×1024 squircle previews rendered via `ictool` into `apple/Cauldron/Assets.xcassets/AppIconPreview-*.imageset`, plus static site favicons (`brand/site-icon-64.png`, `brand/site-icon-512.png`) consumed by `site/build.mjs`.
  - Legacy Bubbles `.appiconset` and `brand/app-icon-*.svg` files are retired.
