# Cauldron

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/lockup-dark.svg">
  <img src="brand/lockup-light.svg" alt="Cauldron, by srcery" width="360">
</picture>

A personal recipe box. Cauldron is a native app for iPhone and Mac that keeps your recipes, reads new ones in from links, text and photos, and walks you through cooking them.

**Cauldron is in alpha.** It works, but expect bugs and changes. Builds are distributed through TestFlight, not the App Store. Tester applications aren't open yet.

[Landing page](https://xchrisbailey.github.io/cauldron.srcery/) · [Report a bug](https://github.com/xchrisbailey/cauldron.srcery/issues)

## What it does

- Keep recipes with structured ingredients, serving sizes, photos, and cooking steps.
- Import recipes from a link, pasted text, or a photographed page. Send links and text from other apps through the share sheet.
- Find recipes by name, ingredient or tag, forgiving of typos.
- Cook step by step in Cook mode, with scaled quantities, timers and a Live Activity on the Lock Screen.
- Keep your collection on your devices, with sync through your private iCloud database. There is no Cauldron account or app server.
- Choose Light (the default), Dark or Follow system in Settings, and turn on **Magic words** if you'd like the spellbook verbs: Conjure, Distill, Brew and friends. Everyday words are the default.

Cauldron is only a recipe box. Meal planning, the shopping list and macro tracking were taken out in v0.4.0 (decision 35) and may come back one day in a separate app, Macro Major.

AI recipe extraction uses your own Gemini, OpenAI, or Claude API key. Requests go directly from your device to the selected provider; provider charges may apply. A recipe read by the on-device fallback is marked rough and should be checked. See [how AI works](docs/native/ai.md) for data handling and fallback behaviour.

## Run the app

You'll need Xcode 27 and an iOS 27 simulator or macOS 27. Open [`apple/Cauldron.xcodeproj`](apple/Cauldron.xcodeproj), select the `Cauldron` scheme, and run it on an iPhone simulator or My Mac. Running on your own device requires signing and the relevant iCloud capabilities.

From `apple/`:

```sh
make ready      # lint and all tests: domain package, Mac, iOS simulator
make format     # format Swift sources
make build      # build for Mac and iOS simulator
make test-kit   # domain tests only; also works on Linux
make project    # regenerate the project after editing project.yml; needs XcodeGen
```

[`CauldronKit`](apple/CauldronKit) contains the platform-independent Swift domain logic. Run `swift test --package-path apple/CauldronKit` without Xcode, including on Linux.

## Landing page

[`site/`](site) is built with [Marrow](https://github.com/xchrisbailey/marrow). It uses the existing brand marks and bundled Geist fonts, with no JavaScript framework, analytics, or third-party requests.

[`site/assets/app`](site/assets/app) holds the app screenshots, taken from the simulator and the Mac with the sample recipes, in light and dark. Copies of `brand/site-icon-64.png`, `brand/site-icon-512.png` (exported from `brand/Cauldron.icon`), and the Geist fonts from `apple/Cauldron/Fonts/` live in `site/assets/` so the site builds standalone; CI refreshes them from those sources on deploy. The photographs and the video come from Wikimedia Commons; [`credits.json`](site/assets/credits.json) records each one's source and licence, and the footer credits them.

```sh
marrow dev -r site --open
# or build for production:
marrow build -r site --clean --minify --strict
```

The page collects nothing: tester applications aren't open, so its actions point to the GitHub repository.

The [Pages workflow](.github/workflows/pages.yml) builds and deploys the site with Marrow when landing-page or brand assets change on `main`. In the repository's **Settings → Pages → Build and deployment**, choose **GitHub Actions** as the source.

## Brand and development notes

The app and the landing page both use Chris's Bedrock design system: Geist and Geist Mono, Bedrock's colour tokens with light as the default, and Liquid Glass on the app's floating controls (decision 38 in [`docs/native/decisions.md`](docs/native/decisions.md)). The default app icon is Porcelain Brew (`brand/Cauldron.icon`), with Cobalt Enamel, Cast Iron, and Open Simmer available as alternates in Settings (decision 41; see [`brand/README.md`](brand/README.md)). [`brand/build.ts`](brand/build.ts) draws the older SVG marks and lockups in [`brand/`](brand); to regenerate them, run `bun install && bun run build` from `brand/`.

- [Contributor conventions](CLAUDE.md)
- [Native architecture and decisions](docs/native/decisions.md)
- [Recipe imports](docs/native/imports.md)
- [Export format](docs/native/export-format.md)

Cauldron began as a web app. That version is retired and preserved at [`web-final`](https://github.com/xchrisbailey/cauldron.srcery/tree/web-final); the Swift app is the current product.
