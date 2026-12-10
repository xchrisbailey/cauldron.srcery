# Brand

| File | What it is |
| --- | --- |
| `mark-dark.svg`, `mark-light.svg` | The m-pot mark (64×64) in Catppuccin Mocha and Latte. |
| `lockup-dark.svg`, `lockup-light.svg` | The mark beside the `cauldron` wordmark in Geist 800. |
| `Cauldron.icon` | **Porcelain Brew** — the default Icon Composer app icon. Matte warm-cream stoneware cauldron with a recessed cobalt liquid-glass wave window, three terracotta-coral bubbles, and a brushed-gold four-point star on a deep slate-navy squircle (deepened for Dark appearance). |
| `CobaltEnamel.icon` | **Cobalt Enamel** — alternate Icon Composer app icon. Satin-gloss Bedrock cobalt enameled ceramic cauldron with a debossed cream star and three coral bubbles on warm archival paper (dark graphite squircle in Dark appearance). |
| `CastIron.icon` | **Cast Iron** — alternate Icon Composer app icon. Matte sand-cast iron cauldron with a cobalt enameled rim collar, twin brushed copper-terracotta loop handles, and a blind-debossed star seal on obsidian charcoal. |
| `OpenSimmer.icon` | **Open Simmer** — alternate Icon Composer app icon. Overhead obsidian-and-cream stoneware pot filled with shimmering cobalt liquid and coral bubbles, paired with a copper-and-charcoal spoon on warm archival paper (dark graphite squircle in Dark appearance). |
| `site-icon-64.png`, `site-icon-512.png` | Static renders of `Cauldron.icon` exported via `ictool` for `site/build.mjs`. |
| `build.ts` | Regenerates `mark-*.svg` and `lockup-*.svg` (`bun install && bun run build` from `brand/`). |

Each `.icon` bundle contains transparent-layer PNG artwork under `Assets/` and an `icon.json` manifest with Light and Dark `fill-specializations`, shadow, and Liquid Glass translucency; Clear and Tinted looks are synthesized by the system. Open any `.icon` bundle in Icon Composer (inside Xcode) to adjust glass, shadow, or per-appearance fills. Matching 1024×1024 squircle preview image sets (`AppIconPreview-PorcelainBrew`, `AppIconPreview-CobaltEnamel`, `AppIconPreview-CastIron`, `AppIconPreview-OpenSimmer`) live in `apple/Cauldron/Assets.xcassets/`.

To re-export the preview images and landing-page icons after editing a `.icon` bundle:

```sh
ICTOOL="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
"$ICTOOL" brand/Cauldron.icon --export-image --output-file brand/site-icon-64.png --platform macOS --rendition Default --width 32 --height 32 --scale 2
"$ICTOOL" brand/Cauldron.icon --export-image --output-file brand/site-icon-512.png --platform macOS --rendition Default --width 256 --height 256 --scale 2
```
