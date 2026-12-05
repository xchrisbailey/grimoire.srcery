# Project rules

Chris's rules for coding agents on Grimoire. They are the Swift and SwiftUI parts of Bedrock's shared rules (web, Expo and watchOS sections dropped), followed by this project's own section, which wins where they conflict. If a rule blocks the task, stop and ask; don't work around it.

Lints and `scripts/check.sh` enforce what they can (package boundaries, raw colours and font sizes in app chrome, package strings in the String Catalog, formatting). This file holds only what they can't.

# Part A: General

## A1. Dependencies

- Install with the project's package manager. Don't switch package managers.
- If a release-age, security or other install policy blocks a package, stop and ask. Don't change the policy.
- Use the docs that ship with the installed version over memory.

## A2. Workflow: Matt Pocock's skills

Any feature or non-trivial change follows Matt Pocock's skills (https://github.com/mattpocock/skills):

1. `grill-with-docs`: stress-test the idea and update `GLOSSARY.md` and `docs/adr/`.
2. `to-spec`: turn the conversation into a spec on the tracker.
3. `to-tickets`: break the spec into tracer-bullet tickets with blocking edges.
4. `implement-spec`: build the spec ticket by ticket, ending with its code review.
5. `retro`: suggest improvements to the environment after the session.

- Without a spec and tickets from this flow, don't start implementing a feature. Small, self-contained fixes can go straight to code; say that you did.
- Move to the next step only when Chris says to, unless he asked for the whole flow end to end.
- Use the glossary's and ADRs' terms in code, specs and tickets.
- If `retro` suggests something that would help every project, say so, so it can go into Bedrock.

## A3. SwiftUI: SwiftUI Pro skill

- Load and follow the `swiftui-pro` skill (installed in `.agents/skills/`) for SwiftUI work, and run a SwiftUI Pro review of the files you touched before finishing.
- SwiftUI Pro decides _how_ to write SwiftUI (APIs, state, navigation, performance). Part B decides _what it looks like_. Mention any conflict in your summary.

## A4. Before you finish

- `scripts/check.sh` passes at a clean head, and the SwiftUI Pro review is done.
- Report what you ran, what passed, and anything you couldn't check. Don't claim something works if you didn't run it.

# Part B: Design

## B1. Tokens

- Every colour comes from Bedrock's tokens: `Colors.*` in Swift, the CSS custom properties in `site/styles.css` on the product page. No raw colours in app chrome.
- **Semantic tokens first:** `bg`, `bgSurface`, `bgSubtle`, `bgMuted`, `border`, `borderStrong`, `text`, `textMuted`, `textSubtle`, `primary`, `onPrimary`, `primarySubtle`, `primaryText`, `accent*`, `reward*`, `info*`, `success*`, `warning*`, `danger*`.
- `Palette.*` ramps only for charts, tags, avatars and illustration, never for text, backgrounds or borders of standard UI.
- Spacing is `Space.s1`…`Space.s16` (4pt grid). Radius is `Radius.*`: buttons and cards `md`, sheets `lg`, pills and avatars `full`.
- Type is `.bedrockType(...)` with `hero`, `display`, `title1`–`title3`, `body`, `callout`, `caption`, `code`; Dynamic Type has to work. `hero` is for one glanceable number per screen at most. Numbers that must line up use `.numeric`.
- **Contrast pairings:** text on a fill uses its `on*` token (`onPrimary` on `primary`, and so on); never `text` on `accent`, `warning` or `reward`. Tinted fills use `*Text` on `*Subtle`. `textSubtle` is for placeholders and disabled states only.
- **Missing token?** Don't invent a one-off. Name the role in your summary so it can be added to Bedrock. Never edit Bedrock's generated files here.

## B2. Fonts

- Font set: Geist (Geist, Geist Mono, Geist Serif), bundled in `Resources/Fonts/` and applied with `.bedrockFontSet(.geist)` at the root. Don't add other families or hard-code a font name.
- Geist Pixel is for display text only, never body or UI text.

## B3. Look and feel

- The canvas is `bg`, and cards sit on `bgSurface` with a `border` hairline. No pure white backgrounds.
- Borders over shadows. Shadows belong only on floating layers: menus, popovers, dialogs, toasts.
- One primary action per view, in `primary`. Secondary actions are neutral.
- Signal colours (`danger`, `warning`, `success`, `info`) mean state, not decoration. `accent` is for highlights and empty states, never body text. `reward` is for achievements only.
- No gradients, no emoji as icons, no coloured left-border cards, no blue-to-purple "AI" styling.
- Icons are SF Symbols, `textMuted` by default, the signal token when an icon shows state.
- Motion defaults to 150–200ms ease-out, and always honours `accessibilityReduceMotion`.

## B4. SwiftUI UI

- `import Bedrock` and set `.tint(Colors.primary)` once at the app root. Backgrounds use `Colors.bg`; grouped content uses `Colors.bgSurface` with `.scrollContentBackground(.hidden)` where needed.
- Native controls first (`Button`, `Toggle`, `Picker`, `Menu`, `List`, `Form`, `NavigationStack` / `NavigationSplitView`, `.sheet`, `.inspector`, `.searchable`, `.toolbar`, `.contextMenu`), themed with tokens rather than rebuilt.
- Buttons in content: `.borderedProminent` for the one primary action, `.bordered` or `.plain` for the rest, `role: .destructive` for destructive actions. A custom `ButtonStyle` only to match a Bedrock pattern.
- A custom component only when no native control fits. It supports Dynamic Type, VoiceOver labels and traits, Reduce Motion, and both appearances, with a light and a dark `#Preview`.

### Liquid Glass

- Floating chrome (tab bars, toolbars, navigation bars, sidebars, floating buttons, toolbar search fields, partial-height sheets) is Liquid Glass. Content stays on Bedrock surfaces and scrolls under it.
- Standard containers are glass on their own. Don't cover them with `.toolbarBackground(...)`, an opaque `.background` or a `.presentationBackground` colour.
- Custom floating controls use `.glassEffect()`; group neighbours in one `GlassEffectContainer`. Buttons on glass use `.buttonStyle(.glass)`, and `.glassProminent` for the one primary action.
- Tint only the primary action; signal colours tint glass only to show state.
- Never fake glass with `.blur`, materials or translucent colours, and never put glass on glass. Leave Reduce Transparency and Increase Contrast to the system, and check glass screens with both on.

## Project

- **Stack & layout:** Native macOS 27 / iOS 27 SwiftUI + Core Text app (`Apps/GrimoireMac`, `Apps/GrimoireiOS`, `Packages/GrimoireCore`, `Packages/GrimoireEditor`, `Packages/GrimoireIntelligence`, XcodeGen `project.yml`) plus a dependency-free static product page (`site/`).
- **App chrome vs. editor canvas:** SwiftUI app chrome uses Bedrock tokens and Liquid Glass. The markdown document editor canvas, syntax highlighting, and HTML/PDF export use `Theme`, `ThemeLibrary`, `BrandPalette`, and `BrandFont.ctFont(...)` so user-selectable and imported VS Code themes keep working.
- **Product site (`site/`):** Dependency-free HTML, CSS, and JS aligned to Bedrock tokens.
- **Checks:** `scripts/check.sh` from the repository root at a clean head; see `docs/development.md`.

### Issue tracker

Issues and specs live in GitHub Issues for `xchrisbailey/grimoire.srcery`. See `docs/agents/issue-tracker.md`.

### Triage labels

Each triage role's GitHub label has the same name: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`.

### Domain docs

Single context: terms in `GLOSSARY.md`, decisions in `docs/adr/`. Read both before planning. If proposed work contradicts an ADR, say so explicitly.

### Git workflow

Write each commit subject as a plain imperative sentence, the way the history does: `Speed up CI: cache builds, one iOS slice, parse speed on main only`.
Commit and push completed changes to the GitHub remote. Before pushing, check the working tree and confirm the branch is up to date with its remote counterpart.

### Orchestration

The main session (Opus 5.5) plans, delegates, reviews, and merges; all coding and test writing goes to the `coder` agent. A session spawned as a `coder`, `reviewer`, `shepherd`, `scout`, or `adversary` follows its own file in `.claude/agents/` instead. When delegating a ticket, starting an agent team, reviewing a coder's branch, or running a skill that writes code, read `docs/agents/orchestration.md`.

### Coding standards

Review a diff against `CODING_STANDARDS.md`.
