# Project rules (Bedrock)

Chris's rules for coding agents (Claude Code, Codex, OpenCode) on every project. Part A applies to all projects; Part B is Bedrock's design system for anything with a UI.

**Setup:** copy this file into the project root as `AGENTS.md`, or paste it into an existing one. In `CLAUDE.md`, add the line `@AGENTS.md`. Project-specific rules go in a `## Project` section at the end of this file. Where they conflict, the project section wins.

These rules override defaults or habits you bring. If a rule blocks the task, stop and ask; don't work around it.

# Part A: General

## A1. Dependencies

- Install with the project's package manager (look at the lockfile). Don't switch package managers.
- If a release-age, security or other install policy blocks a package, stop and ask. Don't change the policy.
- Use the docs that ship with the installed version (`node_modules/<pkg>/docs`, skills, `llms.txt`) over memory.

## A2. Workflow: Matt Pocock's skills

Matt Pocock's skills (https://github.com/mattpocock/skills) are the default way work moves from idea to shipped code.

**Install** (once per agent, one method each; installing twice duplicates every skill):

- Claude Code: `claude plugin install mattpocock-skills@claude-plugins-official`
- Codex: `codex plugin marketplace add mattpocock/skills`, then `codex plugin add mattpocock-skills@mattpocock`
- OpenCode and others: `npx skills@latest add mattpocock/skills -a opencode`, including `setup-matt-pocock-skills`

**Per repo, once:** run `/setup-matt-pocock-skills` before the other skills. It asks which issue tracker to use, the triage labels, and where docs go. Ask Chris; don't choose for him.

**The flow** for any feature or non-trivial change:

1. `grill-with-docs`: stress-test the idea and update the domain docs (glossary, ADRs).
2. `to-spec`: turn the conversation into a spec on the tracker.
3. `to-tickets`: break the spec into tracer-bullet tickets with blocking edges.
4. `implement-spec`: build the spec ticket by ticket, ending with its code review.
5. `retro`: suggest improvements to the environment after the session.

- Don't skip ahead. Without a spec and tickets from this flow, don't start implementing a feature. Small, self-contained fixes such as a typo or a one-file bug can go straight to code; say that you did.
- Move to the next step only when Chris says to, unless he asked for the whole flow end to end.
- Read the glossary and ADRs that `grill-with-docs` maintains before planning, and use their terms in code, specs and tickets.
- `implement-spec`'s review doesn't replace the gate: A8 still applies before you report done.
- If `retro` suggests something that would help every project, such as a new rule or check, say so, so it can go into Bedrock.
- Other skills in the set, such as `diagnosing-bugs` and `tdd`, are fine where they fit. The five-step flow stays the default.

## A3. Web projects: choose the stack

Every new web project starts from **Rat Stack** (https://ratstack.sh) or **Vite+** (https://viteplus.dev). Pick the one that fits, say which and why in one or two sentences, and ask Chris before scaffolding if it isn't clear. An existing project keeps its stack; don't migrate it unasked.

| Choose **Rat Stack** when…                                                | Choose **Vite+** when…                                                                                                                                  |
| ------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| It's a full-stack product: backend logic, a database, auth, durable state | It's frontend-heavy, with light server needs at most (SSR, server functions, an API proxy via TanStack Start): SPA, dashboard, static or marketing site |
| It's hosted on Cloudflare (Workers, Durable Objects, D1/Hyperdrive)       | It's an Electron renderer, browser extension or embedded web UI                                                                                         |
| It needs the same capability exposed as HTTP, CLI, MCP and RPC            | It's a library or package (`vp pack`)                                                                                                                   |
| Infrastructure should be code alongside the app (Alchemy)                 | The backend lives elsewhere: an existing API, a third-party service, or none                                                                            |
| Effect, XState and a monorepo are acceptable overhead                     | It should be React + TanStack + ui-sdk + Bedrock design with minimal moving parts                                                                       |

If both fit, prefer **Vite+**: it's smaller, and you can move to Rat Stack later when a real backend appears.

**Rat Stack setup**

- Start from the template and follow its `AGENTS.md`. It's the repo law for architecture, commands and the check gate.
- Run its keep-or-cut step to remove pieces the project doesn't need.
- Replace its Project law and Architecture sections with this project's rules, and keep this file's Part A and Part B alongside them.
- Rat Stack's toolchain wins inside a Rat Stack repo: pnpm, Turborepo, Oxlint with Ultracite and its anti-slop rules, Oxfmt, and effect-tsrs. Don't swap in the Cloudflare Oxlint preset or loosen its fence.
- Its gate before claiming a change is ready: `pnpm turbo run check test build --summarize`.

**Vite+ setup**

- Scaffold with `vp create`, or `npm create vite-plus@latest` (or the pnpm/bun/yarn equivalent) when the global `vp` isn't installed. Use `vp migrate` to convert an existing Vite project.
- Use `vp` for the lifecycle: `vp install`, `vp dev`, `vp check` (format, lint, type checks), `vp test` (Vitest) and `vp build`.
- Lint and format config go in `vite.config.ts`, not separate files: copy `templates/vite-plus/vite.config.ts` (Cloudflare preset in `lint`, `fmt: {}`). Per-path rules use `lint.overrides`; nested lint configs are ignored.

## A4. Web libraries: TanStack first

In web work, a TanStack library is the default whenever one covers the need. Check https://tanstack.com/libraries before reaching for anything else, and use the React adapters.

| Need                                                | Use                                      | Instead of                                  |
| --------------------------------------------------- | ---------------------------------------- | ------------------------------------------- |
| App framework, SSR, server functions                | **Start** (on Vite+)                     | Next.js, Remix, React Router framework mode |
| Routing, search params, loaders                     | **Router**                               | React Router, wouter                        |
| Server state, fetching, caching, mutations          | **Query**                                | SWR, RTK Query, fetch in effects            |
| Client-first reactive data synced with an API       | **DB**                                   | ad-hoc stores                               |
| Shared client state                                 | **Store**                                | Zustand, Redux, Jotai                       |
| AI features: chat, streaming, tools                 | **AI**                                   | Vercel AI SDK, LangChain.js                 |
| Forms and validation                                | **Form**                                 | React Hook Form, Formik                     |
| Tables and data grids                               | **Table**                                | AG Grid, MUI DataGrid                       |
| Long lists                                          | **Virtual**                              | react-window, react-virtuoso                |
| App-level keyboard shortcuts                        | **Hotkeys**                              | mousetrap, react-hotkeys-hook               |
| Debounce, throttle, rate limiting, queues           | **Pacer**                                | lodash debounce, p-queue                    |
| Charts                                              | **Charts**                               | Recharts, Chart.js                          |
| Markdown / AI-stream documents, syntax highlighting | **Markdown**, **Highlight**              | remark/react-markdown, Shiki, Prism         |
| Devtools                                            | **Devtools** (with each library's panel) | —                                           |

- Follow the docs and agent skills that ship with the installed packages over memory, as in A1. Pin exact versions of libraries marked alpha or beta (Store, Pacer, Hotkeys, Devtools), and mention when you add one.
- **Division of labour with ui-sdk:** ui-sdk owns component behaviour (focus, keyboard navigation inside a control, popups, selection). TanStack owns data, routing and app state. Hotkeys is for app-wide shortcuts, not keyboard handling inside a control. Use Virtual for virtualization unless a ui-sdk component needs it tied into its own focus and selection; in that case use ui-sdk's virtualizer and say why.
- Never swap React for **Redact**, or adopt another alternative runtime, unasked.
- **Rat Stack exception:** Foldkit, Effect and Rat Stack's contracts own routing, data and state. Use TanStack only for gaps its stack doesn't cover, such as Table, Virtual, Pacer or Charts, and never in a way that bypasses a contract.
- Not covered by TanStack? Pick a small, well-maintained library, and ask Chris before adding anything sizeable.

## A5. JavaScript / TypeScript: Oxlint + Oxfmt

- Every JS/TS project lints with **Oxlint** and formats with **Oxfmt**. Outside Rat Stack, Oxlint uses **`@cloudflare/oxlint-config`**; Rat Stack keeps its own preset (A3). Don't add ESLint, Prettier, Biome or their plugins. If a project has them, migrate (`oxfmt --migrate prettier`) and remove them in a separate, clearly labelled change.
- Setup for a project without Vite+ or Rat Stack (Node scripts, CLIs, Workers), if missing:
  - Install: `npm install -D @cloudflare/oxlint-config oxlint@^1.94.0 tsrs@^7.1.0-beta.tsrs2 oxfmt`. Use the project's package manager. `tsrs` is the type-aware backend the preset needs.
  - Copy from Bedrock's `templates/js/`: `oxlint.config.ts` (the Cloudflare preset plus the React override for async JSX handlers), `.oxfmtrc.json`, and the scripts in `package.scripts.json` (`lint`, `lint:fix`, `fmt`, `fmt:check`, `typecheck`, `check`).
- In Vite+ projects, install `@cloudflare/oxlint-config` and configure it in `vite.config.ts` instead (A3). `vp check` replaces the `lint`, `fmt` and `typecheck` scripts.
- The preset doesn't run the TypeScript compiler. Keep `tsc --noEmit` in `check`, or set `typeAware` and `typeCheck` under `lint.options` in Vite+.
- Project-specific settings go **after** `...cloudflare` (in `oxlint.config.ts` or `vite.config.ts`). When adding to a preset field such as `overrides`, spread the preset's value first.
- **Fix lint errors; don't silence them.** Don't loosen or turn off preset rules to make code pass. An `oxlint-disable` comment is allowed only for a single line, with the rule name and a reason (`// oxlint-disable-next-line no-console -- CLI entry point`). Allow `no-console` with a file override for real entry points only.
- Don't hand-format code or argue with Oxfmt; run the formatter (`npm run fmt`, `vp fmt` or `pnpm fix`). Keep formatting-only changes out of feature diffs unless the project was never formatted.

## A6. Swift / SwiftUI: SwiftUI Pro skill

- Every SwiftUI project uses Paul Hudson's **SwiftUI Pro** skill (`swiftui-pro`, https://github.com/twostraws/SwiftUI-Agent-Skill).
- If it isn't installed, install it at **project scope** so it's committed with the repo, then select Claude Code, Codex and any other agents in use:
  `npx skills add https://github.com/twostraws/swiftui-agent-skill --skill swiftui-pro`
  (Claude Code plugin alternative: `/plugin marketplace add twostraws/SwiftUI-Agent-Skill`, then `/plugin install swiftui-pro@swiftui-agent-skill`.)
- If `npx` is missing, stop and ask. Don't install Node or Homebrew yourself.
- Load and follow the skill for any SwiftUI work: views, navigation, state, layout, animation, accessibility.
- Before finishing a SwiftUI change, run a SwiftUI Pro review of the files you touched (`/swiftui-pro` in Claude Code, `$swiftui-pro` in Codex) and fix what it finds.
- **Precedence:** SwiftUI Pro decides _how_ to write SwiftUI (modern APIs, state, navigation, performance, deprecated API). Bedrock's design rules (Part B) decide _what it looks like_ (colours, type, spacing, radius, component choices). If the two conflict, the design rules win on appearance and SwiftUI Pro wins on API usage. Mention any conflict in your summary.

## A7. Web and Expo: Emil Kowalski's design skills

- Every web project (Vite+, Rat Stack, Electron) and every Expo / React Native project uses Emil Kowalski's skills (https://github.com/emilkowalski/skills).
- If they aren't installed, install them at **project scope** so they're committed with the repo: `npx skills@latest add emilkowalski/skills`. Install the whole set. If `npx` is missing, stop and ask.
- Use them for motion and interaction craft:
  - `emil-design-eng` is the base skill.
  - `animate` for web motion; `animate-expo` for React Native and Expo.
  - `gestures` for drag, swipe and sheets, and `choreograph` for multi-element motion.
  - `mobile-native` for web apps used on phones.
  - `ask-emil` when unsure which skill fits.
- **Before finishing UI work:**
  - Run `review-animations` on any motion you added or changed.
  - Run `break-ui` on new screens: long text, empty lists, huge counts.
- **At the end of a session with design corrections,** run `learn-taste`. It writes the project's `DESIGN.md`. If a correction should apply to every project, such as a token, colour or type change, say so in your summary so it can go into Bedrock.
- **Precedence:**
  - Emil's skills decide motion: easing, duration, choreography, gestures, performance. They override B3's default timings.
  - Bedrock's design tokens decide colours, type, spacing and radius.
  - Component libraries are fixed by these rules: ui-sdk on the web, Effect UI in Rat Stack, native controls in SwiftUI. Use `pick-ui-library` only for a need those don't cover, such as toasts, and ask Chris before adding the library it recommends.
  - When Emil's skills and Bedrock's design rules conflict, mention it in your summary.

## A8. Before you finish

- JS/TS: the project's gate passes. Vite+: `vp check` and `vp test`. Rat Stack: `pnpm turbo run check test build --summarize`. Otherwise: `npm run check` and the relevant tests.
- Swift: the project builds, the relevant tests pass, and the SwiftUI Pro review is done.
- Web/Expo UI: `review-animations` and `break-ui` are done where A7 asks for them.
- Report what you ran, what passed, and anything you couldn't check. Don't claim something works if you didn't run it.

# Part B: Design

## B1. Tokens only

- **Do not write raw colour values** in app code: no hex, `rgb()`, `hsl()`, `oklch()`, SwiftUI `Color.blue` or `Color(red:…)`, and no Tailwind default palette classes (`bg-gray-100`, `text-blue-600`). Every colour comes from Bedrock's tokens.
- **Use semantic tokens first:** `bg`, `bg-surface`, `bg-subtle`, `bg-muted`, `border`, `border-strong`, `text`, `text-muted`, `text-subtle`, `primary`, `primary-hover`, `on-primary`, `primary-subtle`, `primary-text`, `accent*`, `info*`, `success*`, `warning*`, `danger*`, `on-danger`.
- **Use raw ramps only for** charts, tags, avatars and illustration (`teal-500`, `clay-300`…). Never use a ramp for text, backgrounds or borders of standard UI.
- **Spacing is a 4px grid**: Tailwind `p-1`…`p-16`, Swift `Space.s1`…`Space.s16`. No arbitrary values (`p-[13px]`, `mt-[7px]`).
- **Radius**: `xs` 4 · `sm` 6 · `md` 10 · `lg` 14 · `xl` 20 · `full`. Buttons and cards use `md`, sheets use `lg`, pills and avatars use `full`.
- **Type styles only**: `display`, `title1`, `title2`, `title3`, `body`, `callout`, `caption`, `code`. No ad-hoc font sizes or weights.
- **Pairings that pass contrast:**
  - Text on a fill: `on-primary` on `primary`, `on-danger` on `danger`, `text` on `warning` or `accent`.
  - Tinted fills: `*-text` on `*-subtle`.
  - `text-subtle` is for placeholders and disabled states only.
- **Missing token?** Don't invent a one-off. Name the role you need in your summary so it can be added to Bedrock (`design/tokens/semantic.json`, then `npm run build`). Never edit Bedrock's generated files inside a project.

## B2. Fonts: chosen per project

Chris picks the font at project creation. It's either **Geist** (https://vercel.com/font) or **Katagami** (https://github.com/Kevin-Liu-01/Katagami).

- **When creating a project,** ask which one, and record the answer in the `## Project` section as `Font: geist` or `Font: katagami`.
- **For an existing project without one,** ask before adding it. Until Chris answers, the system font set is the fallback.
- **Never mix sets or add other font families.** Type styles (B1) stay the same whichever set is chosen.
- Both are SIL Open Font License 1.1, so the font files can be bundled.

|                       | Geist                                                                                                     | Katagami                                                                                                                                                                                    |
| --------------------- | --------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Families              | Geist, Geist Mono, Geist Serif, Geist Pixel (display only)                                                | Katagami Sans, Round, Text, Serif, Mono, plus CJK companions                                                                                                                                |
| Web (Vite+, Electron) | `npm i @fontsource-variable/geist @fontsource-variable/geist-mono`, import both in the app entry          | No npm package. Self-host the release's font files with `@font-face` (always for Electron and offline apps), or link `https://katagami.kevinliu.studio/fonts/katagami.css` for online sites |
| Activate (web)        | `<html data-font="geist">`                                                                                | `<html data-font="katagami">`                                                                                                                                                               |
| SwiftUI               | Bundle the files from the Geist GitHub release, register them, then `.bedrockFontSet(.geist)` at the root | Bundle the release's files, register them, then `.bedrockFontSet(.katagami)`                                                                                                                |
| Expo                  | `expo-font`: load the files under the names in `fonts.geist.native` from `bedrock/tokens`                 | Same, with `fonts.katagami.native`                                                                                                                                                          |

- `design.css` swaps `--bedrock-font-sans`, `-mono` and `-serif` on `data-font`. Tailwind's `font-sans`, `font-mono` and `font-serif` follow. Never hard-code a `font-family`.
- **Registering fonts in SwiftUI:** on iOS, list the files under `UIAppFonts` in Info.plist; on macOS, set `ATSApplicationFontsPath`. `.bedrockType(_:)` then uses the chosen family and still scales with Dynamic Type.
- **Geist Pixel** is for display text only: a logo, hero numbers or a splash screen. Never use it for body or UI text.
- **Katagami's extra members:**
  - Text: long reading (articles, books, notes), applied to reading views only.
  - Round: softer interfaces, only if Chris asks for it.
  - CJK: add the companions only when the app shows Chinese, Japanese or Korean text.

## B3. Look and feel

- The canvas is `bg` (warm paper), and cards sit on `bg-surface` with a `border` hairline. Use no pure white backgrounds.
- **Borders over shadows.** Shadows belong only on floating layers: menus, popovers, dialogs, toasts.
- **One primary action per view**, in `primary`. Secondary actions are neutral: `bg-subtle` fill or `border-strong` outline, with `text`.
- Signal colours (`danger`, `warning`, `success`, `info`) mean state. Don't use them as decoration. `accent` (coral) is for highlights and empty states, never body text.
- No gradients, no emoji as icons, no coloured left-border cards, no blue-to-purple "AI" styling.
- Icons: SF Symbols on Apple, `lucide-react` on the web. Default colour is `text-muted`; use the signal token when an icon shows state.
- Motion: default to 150–200ms ease-out for enter and exit. On web and Expo, Emil's skills (A7) decide the details. Always honour `prefers-reduced-motion` / `accessibilityReduceMotion`.

## B4. Web UI (React, Electron)

**Rat Stack exception:** Rat Stack's web app is Foldkit with Effect UI headless primitives, not React. There, use Effect UI instead of ui-sdk and skip the React wrapper rules below. Keep Bedrock's look: set Rat Stack's existing CSS tokens to Bedrock's design values rather than adding a second token layer. All of B1, B2, B3 and the dark-mode rule still apply.

### Stack

- React 19+, TanStack (A4), Tailwind v4, Bedrock's `design.css` + `design.tailwind.css` (`npm i github:<owner>/bedrock`, then `@import "bedrock/design.css"`), and **ui-sdk** (`@ui-sdk/react`, `@ui-sdk/core`) for every interactive control.
- Do not add other component or behaviour libraries: no Radix, shadcn/ui, Headless UI, React Aria, Base UI, MUI, Chakra, Mantine, Ark, or Floating UI.
- Do not hand-roll keyboard navigation, focus management, typeahead, popups, drag and drop or virtualization. ui-sdk has behaviours for these (`createRovingFocus`, `createTypeahead`, `createPopup`, `createSelection`, `createReorder`, `createVirtualizer`…).

### Before building anything interactive

1. Follow the `ui-sdk` skill if it's installed (`npx skills@latest add vercel-labs/ui --skill ui-sdk`). Otherwise read `node_modules/@ui-sdk/core/skills/`.
2. Read `node_modules/@ui-sdk/react/docs/llms.txt`. Use the docs for the installed version, not memory.
3. Choose, in this order:
   - (a) an existing ui-sdk component,
   - (b) existing behaviours composed together,
   - (c) a new primitive with `definePrimitive`. Before writing one, search `docs/core.md` by heading and read `docs/rendering.md`.
4. Start with one working example with fixed data, then add edge cases: empty, loading, error, disabled, long text.

### Styled wrappers

- Style each ui-sdk component **once**, in `src/components/ui/<name>.tsx`. App code imports the wrapper, never `@ui-sdk/react/*` directly. Reuse an existing wrapper before creating one.
- Style through **`data-slot` and state attributes**, never generated ids or DOM position. Tailwind v4 data variants work directly: `data-open:`, `data-highlighted:`, `data-selected:`, `data-disabled:`, `data-placeholder:`.
- Popups use `bg-bg-surface border border-border rounded-md shadow-lg`, sized with the anchor variables: `w-(--anchor-width) max-h-(--available-height)`.
- Enter and exit animations use `data-starting-style` and `data-ending-style`, which keep the part mounted until the transition ends.
- Focus ring on every focusable part: `outline-none focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary`.

| State            | Classes                                                                             |
| ---------------- | ----------------------------------------------------------------------------------- |
| Control at rest  | `bg-bg-surface border border-border-strong text-text rounded-md px-3 h-9 text-body` |
| Open / active    | `data-open:border-primary`                                                          |
| Highlighted item | `data-highlighted:bg-bg-subtle`                                                     |
| Selected item    | `data-selected:text-primary-text data-selected:font-medium`                         |
| Placeholder      | `data-placeholder:text-text-subtle`                                                 |
| Disabled         | `data-disabled:opacity-50 data-disabled:pointer-events-none`                        |
| Invalid          | `aria-invalid:border-danger` and the message in `text-danger-text text-caption`     |

```tsx
// src/components/ui/select.tsx: reference wrapper
import * as S from '@ui-sdk/react/select';

export function Select({
  label,
  placeholder,
  items,
  ...props
}: {
  label: string;
  placeholder?: string;
  items: { value: string; label: string }[];
} & Omit<React.ComponentProps<typeof S.Select>, 'children'>) {
  return (
    <S.Select placeholder={placeholder} {...props}>
      <S.SelectLabel className="text-caption text-text-muted mb-1 block">{label}</S.SelectLabel>
      <S.SelectTrigger className="flex h-9 w-full items-center justify-between gap-2 rounded-md border border-border-strong bg-bg-surface px-3 text-body text-text outline-none focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary data-open:border-primary data-disabled:opacity-50">
        <S.SelectValue className="truncate data-placeholder:text-text-subtle" />
      </S.SelectTrigger>
      <S.SelectContent className="w-(--anchor-width) max-h-(--available-height) overflow-auto rounded-md border border-border bg-bg-surface p-1 shadow-lg transition-opacity duration-150 data-starting-style:opacity-0 data-ending-style:opacity-0">
        {items.map((i) => (
          <S.SelectItem
            key={i.value}
            value={i.value}
            className="rounded-sm px-2 py-1.5 text-body text-text data-highlighted:bg-bg-subtle data-selected:text-primary-text data-selected:font-medium data-disabled:opacity-50"
          >
            {i.label}
          </S.SelectItem>
        ))}
      </S.SelectContent>
    </S.Select>
  );
}
```

### Dark mode

- Use ui-sdk's colour-scheme preference: `createColorScheme({ storage: createLocalStorage("color-scheme"), global: true })` with `<Preferences>` from `@ui-sdk/react/preferences`. Put `preferencesScript([colorScheme])` at the top of `<head>` so there is no flash before first paint. Server-rendered apps use the `"color-scheme"` cookie via `createCookieStorage` / `readColorScheme`.
- `design.css` already responds to `data-color-scheme` on `<html>`. Semantic tokens swap on their own, so **don't use Tailwind `dark:` to change colours.** Use `dark:` only for genuinely different content, such as a different illustration.

### Check by hand

- Check by hand: Tab in, use the arrow keys, select with Enter, close with Escape. Try the empty state and both colour schemes.
- Write tests for the interactions you built with `@ui-sdk/core/testing` (keyboard, focus, ARIA).

## B5. Expo / React Native UI

- Use Bedrock's resolved colours from `bedrock/tokens`: `themes[colorScheme]` with `useColorScheme()`. Spacing comes from `space`, radius from `radius`, and type styles from `type`. Don't write raw values.
- ui-sdk and the CSS files don't apply in React Native. Motion and gestures follow `animate-expo` and `gestures` (A7).

## B6. SwiftUI UI

- Add the `Bedrock` Swift package from the repo URL (Package.swift is at its root) and `import Bedrock`. Use `Colors.*`, `Palette.*` (ramps only, per B1), `Space.*`, `Radius.*` and `.bedrockType(_:)`.
- **Native controls first**: `Button`, `Toggle`, `Picker`, `Menu`, `List`, `Form`, `NavigationStack` / `NavigationSplitView`, `.sheet`, `.inspector`, `.searchable`, `.toolbar`, `.contextMenu`. Theme them with Bedrock's tokens rather than rebuilding them.
- Set `.tint(Colors.primary)` once at the app root. Backgrounds use `Colors.bg`, and grouped content uses `Colors.bgSurface` with `.scrollContentBackground(.hidden)` where needed.
- Button styles in content: `.borderedProminent` for the one primary action, `.bordered` or `.plain` for the rest, and `role: .destructive` for destructive actions. Write a custom `ButtonStyle` only to match a Bedrock design pattern, and put it in `DesignSystem/`. Floating buttons follow Liquid Glass below.
- Text uses `.bedrockType(...)` plus `Colors.text` / `Colors.textMuted`. Never write `.font(.system(size:))` with a literal size; Dynamic Type has to work.
- Floating chrome uses Liquid Glass (below). Content surfaces stay on Bedrock colours.
- Build a custom component only when no native control fits. It must support Dynamic Type, VoiceOver labels and traits, Reduce Motion, and both appearances, with a `#Preview` for light and one for dark.
- No hardcoded colours, magic-number paddings or corner radii outside `Space` / `Radius`.

### Liquid Glass

Apps on iOS 26 / macOS 26 or later use Liquid Glass for every floating control layer.

- **Where:** tab bars, toolbars and navigation bars, sidebars, floating buttons, toolbar search fields, and sheets at partial heights. Content (lists, cards, forms, reading text, photos) stays on Bedrock surfaces (`Colors.bg`, `Colors.bgSurface`) and scrolls under the glass.
- **System first:** standard `TabView`, `NavigationStack` / `NavigationSplitView`, `.toolbar`, `.searchable` and `.sheet` are glass on their own. Don't cover them with `.toolbarBackground(...)`, an opaque `.background` or a `.presentationBackground` colour.
- **Custom floating controls** use `.glassEffect()` (`.regular`, in a `Capsule` or `.rect(cornerRadius: Radius.lg)`). Group neighbouring glass controls in one `GlassEffectContainer` so they blend and morph together.
- **Buttons on glass:** `.buttonStyle(.glass)`, and `.buttonStyle(.glassProminent)` for the one primary action, which picks up `.tint(Colors.primary)`. Buttons inside content keep `.borderedProminent` / `.bordered`.
- **Tint sparingly:** only the primary action is tinted. Signal colours tint glass only to show state.
- **Never fake it:** on iOS 26 / macOS 26, no `.blur`, materials or translucent Bedrock colours standing in for glass, and never glass on glass.
- **Accessibility:** leave Reduce Transparency and Increase Contrast to the system. Check each glass screen with both on, in light and dark.
- **Older OS versions:** an app that also runs before iOS 26 / macOS 26 gates custom glass with `if #available(iOS 26, macOS 26, *)` and falls back to `.regularMaterial`.

# Never

- Never start implementing a feature without going through the A2 flow, unless it's a small, self-contained fix.
- Never add ESLint, Prettier or Biome, or loosen the Oxlint preset (Cloudflare's or Rat Stack's) to get code to pass.
- Never use a non-TanStack library where a TanStack one covers the need (A4), unless Chris says so.
- Never add a UI library suggested by `pick-ui-library` without asking Chris.
- Never start a web project without choosing Rat Stack or Vite+ (A3), or migrate an existing project between them unasked.
- Never change an install policy or package manager to get a dependency in.
- Never report a check as passing without running it.
- Never hard-code a `font-family` or add a font outside the project's chosen set (B2).
- Never use raw colours, Tailwind default palette classes, arbitrary values, or `style={{ color: "#…" }}`.
- Never add another UI library or copy in shadcn or Radix components.
- Never import `@ui-sdk/react/*` in app code; always go through `components/ui/` wrappers.
- Never use Tailwind `dark:` for colours.
- Never reimplement focus, keyboard or popup behaviour by hand.
- Never edit Bedrock's generated files (`design.css`, `tokens.js`, `Palette.swift`…) inside a project.
- Never use `warning` (amber) or `accent` (coral) as text colours.
- Never fake Liquid Glass with blur, materials or translucent colours, or hide system glass behind an opaque bar background (B6).

## Project

Cauldron is a native SwiftUI recipe box for iOS 27 and macOS 27. `CLAUDE.md` holds its conventions (layout, commands, CauldronKit, data, copy, concurrency); read it before working.

- **Font: geist.** Geist and Geist Mono are bundled in the app and registered through `.bedrockFontSet(.geist)`. Quantities, units, times and dates use the `code` style (Geist Mono).
- **Platforms:** iOS 27 and macOS 27 only, so Liquid Glass (B6) needs no older-OS fallback.
- **Appearance:** light is the default. Settings offers Light, Dark or Follow system.
- **Wording:** everyday words by default. The magic verbs (Conjure, Distill, Summon, Brew, Banish, Divine) only appear with the Magic words switch on (#292), and errors stay in everyday words either way. Every string still comes from the copy module in `CauldronKit`.
- **Web and JS rules don't apply** (A3 to A5, A7, B4, B5). The one TypeScript file, `brand/build.ts`, is a Bun asset script with no lint setup.
- **Lint and format** are Apple `swift-format` (`make format`, `make lint`), not Oxlint.
- **Before finishing (A8):** `make ready` in `apple/` on the Mac. Cloud sessions can't build Swift; say which checks ran where.
- **Workflow (A2):** Matt Pocock's skills are set up; the tracker, labels and domain docs are in `docs/agents/`. Epics and tickets live on GitHub, and a ticket closes when its work merges.

### OpenCode

Read `CLAUDE.md` for project conventions. Shared role contracts live in `docs/agents/roles/`; OpenCode profiles select the models below.

#### Roles

| Agent | Model | Responsibility |
| --- | --- | --- |
| `orchestrator` | Sol, medium | Planning, delegation, cross-cutting work and final review (Opus equivalent) |
| `coder` | Luna, high | Bounded coding and tests (Sonnet equivalent) |
| `reviewer` | Luna, high | First-pass PR review (Sonnet equivalent) |
| `scout` | Terra, low | Read-only lookups (Haiku equivalent) |
| `shepherd` | Terra, low | Check runs and explicitly requested cleanup (Haiku equivalent) |
| `adversary` | Astra, high | Concrete failure scenarios (Fable equivalent) |

Definitions live in `.opencode/agents/`. Each points directly to its provider-neutral role contract; Claude profiles use the same contracts.

#### Handoffs

When delegating, integrating, stacking, reviewing or merging, read `docs/agents/orchestration.md` and `docs/agents/workflow.md`. Sol is the lead; use OpenCode subagent sessions and resume the same coder for fixes. Parallelize independent tickets, not dependent stages.

Give each child a standalone brief and explicit acceptance-criterion IDs. New OpenCode worktrees use `.opencode/worktrees/<issue>-<slug>`. The lead owns final validation and readiness; merging/pushing requires user authorization. Before release tags, follow the preflight in `docs/native/data-model.md`.
