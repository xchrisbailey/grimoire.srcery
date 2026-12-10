# Grouped direct-select theme picker

Published as [Spec: Grouped direct-select theme picker](https://github.com/xchrisbailey/grimoire.srcery/issues/200), labeled `ready-for-agent`.

## Problem Statement

Choosing an editor theme in Grimoire's Appearance settings currently requires juggling two separate Light and Dark dropdown menus above a long vertical list of individual theme rows, each with separate Light and Dark pill buttons. Users who simply want to switch to Solarized, GitHub, Gruvbox, Catppuccin, or Dracula have to pick twice (or hunt through separate Light and Dark variants), and the list layout makes it hard to compare palettes at a glance on both macOS and iOS.

## Solution

Replace the Light and Dark theme dropdowns and the flat theme row list in **Settings › Appearance** on both macOS and iOS with a single direct-selection visual grid of **Theme families**.

Each paired **Theme family** (such as *Bedrock*, *GitHub*, *Gruvbox*, *Solarized*, *Catppuccin Mocha*, *Catppuccin Frappé*, *Catppuccin Macchiato*, or an auto-paired light+dark VS Code `.vsix` extension) renders as an **Editorial Swatch Card** with a crisp 45° diagonal split showing its light palette on the top-left and its dark palette on the bottom-right, each carrying four syntax accent capsules. Single-appearance **Theme families** (such as *Dracula*, *Nord*, *One Dark*, *Rosé Pine*, *Tokyo Night*, or standalone imported VS Code themes) render full-bleed in their palette with a quiet appearance icon. Clicking or tapping any tile immediately selects that **Theme family** for both light and dark appearances without changing the app's `AppearanceMode`, and the **Command palette** mirrors the exact same **Theme family** list with one `Theme: <Family Name>` command per family.

## User Stories

1. As a macOS or iOS user, I want to see all available **Theme families** in a single direct-selection visual grid inside **Settings › Appearance**, so that I can compare palettes at a glance without scrolling through a tall list or using two separate Light and Dark dropdowns.
2. As a user, I want clicking or tapping a paired **Theme family** (such as *Bedrock*, *GitHub*, *Gruvbox*, or *Solarized*) to set both my light and dark editor themes together in one action, so that my editor switches cleanly with system appearance without extra configuration.
3. As a user, I want cross-family mix-and-match removed from the Appearance settings UI, so that there is always one clear active **Theme family** with no split-selection badges or extra per-appearance pickers.
4. As a user who prefers a dark-only **Theme family** (such as *Dracula*, *Nord*, *One Dark*, *Rosé Pine*, or *Tokyo Night*), I want clicking that tile to apply it to both the light and dark editor slots immediately without changing my `AppearanceMode` (`Match System`, `Light`, or `Dark`), so that my editor updates right away while my app chrome keeps following my chosen appearance mode.
5. As a user who prefers Catppuccin, I want *Catppuccin Mocha*, *Catppuccin Frappé*, and *Catppuccin Macchiato* each presented as a paired **Theme family** with *Catppuccin Latte* as its light **Theme**, so that every dark flavor is one click away with the standard diagonal-split tile and still gives me *Latte* in light mode.
6. As a user browsing the theme grid, I want **Theme families** ordered with *Bedrock* first, then the three *Catppuccin* families (*Mocha*, *Frappé*, *Macchiato*), then the remaining built-in families alphabetically (*Dracula*, *GitHub*, *Gruvbox*, *Nord*, *One Dark*, *Rosé Pine*, *Solarized*, *Tokyo Night*), and finally imported families alphabetically, so that Grimoire's defaults are prominent and every other theme is easy to scan.
7. As a user, I want each paired **Theme family** tile to display a 45° diagonal split with the light page background top-left and dark page background bottom-right, each carrying four syntax accent capsules (`magic`, `link`, `string`, `caret`) and the family name beneath, so that I can immediately recognize both appearances of a theme.
8. As a user who switches between `Match System`, `Light`, and `Dark` in **Settings › Appearance**, I want paired **Theme family** tiles to always keep their diagonal split rather than flattening to a single color, so that paired families remain visually distinct from single-appearance themes and the grid does not visually jump when I toggle appearance.
9. As a user, I want single-appearance **Theme family** tiles (such as *Dracula* or a standalone dark `.json` import) to render full-bleed in their palette with their four syntax accent capsules and a quiet `moon.fill` (or `sun.max.fill`) indicator, so that I can tell at a glance that the theme has only one appearance.
10. As a user, I want the currently active **Theme family** tile highlighted with a primary-color selection border and a checkmark badge, so that I can tell immediately which theme is active.
11. As a macOS user, I want the theme grid displayed in 3 columns inside a bounded scroll container in the 600pt Settings window, so that all tiles remain easy to scan without pushing the rest of Appearance settings off screen.
12. As an iOS user, I want the theme grid displayed in 2 columns inside the Appearance settings scroll view, so that every diagonal-split tile has enough width to read cleanly on narrow iPhone screens.
13. As a macOS user importing a single `.json` or `.tmTheme` VS Code theme file, I want it to appear as a standalone single-appearance **Theme family** in the grid and activate immediately, so that I can see my imported theme right away.
14. As a macOS user importing a `.vsix` extension that contributes exactly one light **Theme** and one dark **Theme**, I want Grimoire to auto-group them into one paired diagonal-split **Theme family** and activate it immediately, so that dual-mode VS Code extensions behave just like paired built-in families.
15. As a macOS user importing a `.vsix` extension that contributes any other combination of themes (such as multiple dark variants or only one theme), I want each imported **Theme** to appear as its own standalone single-appearance **Theme family** without fragile name-matching heuristics, and the first imported family to activate immediately.
16. As a macOS user, I want to remove an imported **Theme family** from its context menu (**Remove Theme…** behind a confirmation dialog), and when removing an auto-paired `.vsix` family I want both underlying **Theme**s removed together (falling back to *Bedrock* if that family was active), so that removing a tile cleans up the whole family without touching the original file on disk.
17. As a macOS user, I want the existing VS Code drag-and-drop import zone and "Borrow a look from VS Code…" button to remain available alongside the new theme grid, so that importing themes stays effortless.
18. As a user opening the **Command palette** (`⌘K`), I want one `Theme: <Family Name>` command per **Theme family** (for example, `Theme: Bedrock`, `Theme: Catppuccin Mocha`, `Theme: Dracula`, and any imported families) instead of separate `"Use X in Light Mode"` / `"Use X in Dark Mode"` commands, so that switching themes from the keyboard matches the grouped Settings grid.
19. As a user opening the **Command palette** (`⌘K`), I want the three `Appearance: Match System`, `Appearance: Light`, and `Appearance: Dark` commands to remain unchanged, so that switching app appearance from the keyboard still works the same way.
20. As a user with both a Mac and an iPhone signed into iCloud, I want my **Theme family** choice to keep syncing through **Project sync** using the existing `settings.theme.light` and `settings.theme.dark` keys, so that syncing works seamlessly across devices and older builds without any migration.
21. As an iOS user whose Mac has selected an imported VS Code **Theme** that is not installed on iOS, I want iOS to fall back non-destructively to *Bedrock* (highlighting the *Bedrock* tile in the grid) without overwriting the synced macOS theme identifiers unless I explicitly tap a tile on iOS, so that opening Settings on iPhone never clobbers my Mac's imported theme.
22. As a user upgrading from an earlier build (or syncing with an older device) that has a legacy mixed pair such as *GitHub Light* + *Dracula*, I want my existing light and dark themes preserved until I pick a tile, and I want the Settings grid to highlight the **Theme family** matching my current active appearance, so that the grid never looks broken or unselected and clicking any tile cleanly snaps both slots to the chosen family.
23. As a user clicking **Restore Defaults** in **Settings › Appearance**, I want the active **Theme family** reset to *Bedrock* alongside the other Appearance defaults, so that resetting Appearance behaves predictably on both macOS and iOS.
24. As a VoiceOver user, I want each theme tile to announce its family name and appearance coverage (for example, `"Bedrock, Light and Dark"` or `"Dracula, Dark only"`), carry the selected trait when active, and hide purely decorative swatch shapes from the accessibility tree, so that I can browse and pick themes cleanly without seeing the previews.
25. As a user with Dynamic Type enlarged or Reduce Motion enabled, I want the theme grid to adapt to fewer columns at accessibility text sizes so family labels stay legible, and selection transitions to respect Reduce Motion, so that the picker remains comfortable to use.
26. As a macOS keyboard user, I want to navigate and activate theme tiles with standard focus and keyboard controls (`Tab`, `Space`, `Return`), so that I can pick a theme without using a mouse.

## Implementation Decisions

- **Domain model in `GrimoireCore`**:
  - Introduce a value type `ThemeFamily` (representing the **Theme family** glossary concept) alongside `Theme` in `GrimoireCore`, encoding a paired light+dark **Theme** or a single-appearance **Theme** with stable identifier, display name, origin, and resolved light/dark themes.
  - Trimmed decision shape from the approved prototype (`prototype/197-theme-tile-grid`):
    ```swift
    public struct ThemeFamily: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let light: Theme?
        public let dark: Theme?
        public let origin: Theme.Origin

        public var isPaired: Bool { light != nil && dark != nil }
        public var lightTheme: Theme? { light ?? dark }
        public var darkTheme: Theme? { dark ?? light }
    }
    ```
  - **Built-in grouping and ordering**: Compute built-in **Theme families** deterministically on `ThemeLibrary`:
    1. *Bedrock* (`bedrock-light` + `bedrock-dark`).
    2. Three *Catppuccin* paired families: *Catppuccin Mocha*, *Catppuccin Frappé*, and *Catppuccin Macchiato*, each paired with *Catppuccin Latte* as its light **Theme**.
    3. Remaining built-in families sorted alphabetically by display name: *Dracula* (dark-only), *GitHub* (pair), *Gruvbox* (pair), *Nord* (dark-only), *One Dark* (dark-only), *Rosé Pine* (dark-only), *Solarized* (pair), *Tokyo Night* (dark-only).
  - **Imported VS Code theme grouping and ordering**:
    - Group imported **Theme**s sharing the same `.imported(fileName:)` origin **only** when that origin contains exactly 1 light **Theme** and 1 dark **Theme** from a `.vsix` archive, producing one paired **Theme family** named from the shared prefix (or extension/file base name when no clean shared prefix exists).
    - Keep single `.json` / `.tmTheme` imports and `.vsix` extensions with any other light/dark count as standalone single-appearance **Theme families**. Do not apply heuristic name-stripping across separate files.
    - Append imported **Theme families** after built-in families, sorted alphabetically by localized standard name.
  - **Selection and activation**:
    - Add a family-level selection API on `ThemeLibrary` (e.g. `selectFamily(_:)`) that writes both `lightThemeID` and `darkThemeID` from `family.lightTheme` and `family.darkTheme` without modifying `appearance` (`AppearanceMode`).
    - Update `importThemes(from:)` so importing activates the newly created **Theme family** (setting both slots for a paired `.vsix`, or activating the first newly imported family when multiple standalone themes are imported).
    - Add family-level removal on `ThemeLibrary` (e.g. `removeFamily(_:)`) that removes all underlying imported **Theme**s in that family and resets any matching active slot back to *Bedrock* (`bedrockLight` / `bedrockDark`).
  - **Active family resolution**:
    - Provide a pure resolution method on `ThemeLibrary` (for example `activeFamily(isDark:)`) that returns the currently selected `ThemeFamily`:
      - If effective `lightTheme` and `darkTheme` match a single family, return that family.
      - If effective `lightTheme` and `darkTheme` belong to different families (legacy or synced mixed pair), return the family matching the current active appearance (`darkTheme` when `isDark`, `lightTheme` otherwise) without mutating stored IDs.
      - Because `lightTheme` and `darkTheme` already fall back non-destructively to *Bedrock* when a synced imported theme ID is missing locally, iOS automatically resolves to *Bedrock* without overwriting `lightThemeID` or `darkThemeID`.
- **iCloud KVS sync (`SettingsSync` in `GrimoireCore`)**:
  - Keep the existing `settings.theme.light`, `settings.theme.dark`, and `settings.theme.appearance` keys unchanged in accordance with ADR 0002. No new sync keys and no schema migration.
- **Command palette (`GrimoireShell`)**:
  - Update `CommandPalette.themeCommands` to emit one `PaletteItem` per `ThemeFamily` in `themeLibrary.families` with title `Theme: <Family Name>` and action `themeLibrary.selectFamily(family)`, replacing the per-appearance `"Use <Theme> in Light/Dark Mode"` commands.
  - Keep the three `Appearance: Match System`, `Appearance: Light`, and `Appearance: Dark` commands unchanged.
- **Shared Settings UI (`AppearanceSettings` in the shared app shell, per ADR 0001)**:
  - Remove the Light/Dark `themePicker` dropdowns and the `ThemeRow` list (retiring `ThemeRow` once unused).
  - Replace them with the **Editorial Swatch Cards** grid (approved Variant A from `prototype/197-theme-tile-grid`):
    - Adaptive grid: 3 columns on macOS (inside a bounded scroll container in the 600pt Settings window), 2 columns on iOS, collapsing to fewer columns at accessibility Dynamic Type sizes.
    - Paired tiles always render the 45° diagonal split (light `palette.page` top-left, dark `palette.page` bottom-right) with four syntax accent capsules (`magic`, `link`, `string`, `caret`) per half and the family name beneath, regardless of `AppearanceMode`.
    - Single-appearance tiles render full-bleed in their palette with their four syntax accent capsules and a quiet `moon.fill` (or `sun.max.fill`) indicator.
    - Active tile displays a `Colors.primary` 2pt selection border and checkmark badge; all app chrome uses Bedrock tokens (`Colors.*`, `Space.*`, `Radius.*`, `.bedrockType(...)`) while tile swatches render each theme's `BrandPalette` colors.
    - On macOS, imported family tiles provide a context menu with destructive **Remove Theme…** wired to the confirmation dialog (confirming removal of the family) and preserve the VS Code drop zone and "Borrow a look from VS Code…" button.
    - Accessibility: combined VoiceOver label (`"<Family>, Light and Dark"` or `"<Family>, Dark only"` / `"Light only"`), `.isSelected` trait on the active tile, decorative swatch shapes hidden from VoiceOver, `accessibilityReduceMotion` respected on selection changes, standard macOS focus/keyboard activation, and Light + Dark `#Preview` blocks.
  - Ensure all new user-facing strings (such as `Theme: <Family Name>` and VoiceOver appearance descriptions) are localized in the String Catalogs as enforced by `scripts/check.sh`.

## Testing Decisions

- **Testing philosophy**: Test observable external behavior through existing public module interfaces rather than SwiftUI view internals or layout geometry. No new test seams are needed.
- **Primary seam — `ThemeLibrary` in `GrimoireCoreTests`** (prior art: existing `ThemeTests` using temporary directories and `TestDefaults`):
  - Built-in `families` grouping and exact ordering (*Bedrock*, three *Catppuccin* pairs each with *Latte*, remaining built-ins A–Z).
  - Imported VS Code grouping: single `.json` stays standalone; `.vsix` with 1 light + 1 dark auto-pairs into one family; `.vsix` with 2+ dark or 1-only stays standalone; imported families sort A–Z after built-ins.
  - `selectFamily(_:)` writes both `lightThemeID` and `darkThemeID` for paired families and writes the same ID to both slots for single-appearance families, without altering `appearance` (`AppearanceMode`).
  - `activeFamily(isDark:)` resolves exact matches, legacy mixed pairs (matching the active appearance without mutating stored IDs), and missing imported themes (non-destructive fallback to *Bedrock*).
  - `importThemes(from:)` activates the newly imported family (both slots for a paired `.vsix`), and `removeFamily(_:)` removes all underlying imported themes and resets active slots to *Bedrock* if that family was active.
- **Sync seam — `SettingsSync` in `GrimoireCoreTests`** (prior art: `SettingsSyncTests` with in-memory `KeyValueStore`):
  - Verify selecting paired and single-appearance families syncs strictly through `settings.theme.light` and `settings.theme.dark` with no extra keys.
  - Verify non-destructive iOS fallback for a synced missing imported theme preserves remote IDs until the user selects a family locally.
- **Shell seam — `CommandPalette` & `ShellSettings` in `GrimoireShellTests`** (prior art: `CommandPaletteTests`, `PhoneCommandPaletteTests`, `ShellSettingsTests`, `ShellSettingsResetTests`):
  - Verify `CommandPalette.themeCommands` emits one `Theme: <Family Name>` command per **Theme family** (setting both light and dark slots together) and retains the three `Appearance: …` commands.
  - Verify `ShellSettings.resetAppearance` resets the active **Theme family** back to *Bedrock*.

## Out of Scope

- Authoring new built-in light palettes for dark-only themes (*Dracula*, *Nord*, *One Dark*, *Rosé Pine*, *Tokyo Night* stay dark-only).
- Cross-family mix-and-match UI (secondary per-appearance pickers, context-menu "Use for Light / Dark" overrides, or split-selection badges).
- Theme search/filtering inside Settings or hover live-preview.
- Redesigning the VS Code theme importer format support or the **Command palette** UI beyond updating its theme commands to **Theme families**.
- Syncing imported VS Code theme files themselves across devices through iCloud.

## Further Notes

- Originating wayfinding map: [Grouped direct-select theme picker](https://github.com/xchrisbailey/grimoire.srcery/issues/194) and its five resolved decision tickets (#195–#199).
- Approved visual prototype primary source: branch `prototype/197-theme-tile-grid` (commit `eb037b7`, **Variant A — Editorial Swatch Cards**). Rewrite cleanly to production standards when implementing rather than copying throwaway prototype scaffolding.
- Canonical terms **Theme** and **Theme family** are recorded in `GLOSSARY.md`.
- All SwiftUI changes must adhere to Bedrock design tokens, Liquid Glass guidelines, `scripts/check.sh`, and a SwiftUI Pro review.