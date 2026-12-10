# App icons and alternate icon picker

Published as [Spec: App icons and alternate icon picker](https://github.com/xchrisbailey/grimoire.srcery/issues/185), labeled `ready-for-agent`.

## Problem Statement

Grimoire's current app icon is a flat Catppuccin-colored SVG created at the start of the project. Since then, Grimoire's visual language has moved to Bedrock tokens (warm archival paper, obsidian charcoal, cobalt primary, terracotta accent) and macOS 27 / iOS 27 Liquid Glass. The original flat icon looks dated alongside the current app chrome and modern system icons, and users have no way to choose an alternate look that fits their Dock or Home Screen.

## Solution

Replace Grimoire's default app icon with **Ink Tome** — a sculpted, Liquid Glass-ready evolution of the original ink-filled parchment spellbook — and add an **App Icon** picker in **Settings › Appearance** on both macOS and iOS so users can switch between four Bedrock-aligned icons:

- **Ink Tome** (Default) — warm parchment spellbook with a terracotta leather clasp, recessed liquid-glass cobalt ink wave, and brushed-gold four-point star.
- **Linen Tome** — cobalt bookcloth hardcover with a debossed markdown `#` emblem and terracotta silk bookmark on warm paper.
- **Obsidian Spine** — matte graphite leather tome with a stitched cobalt spine, brushed copper-terracotta clasp, and blind-debossed star seal.
- **Open Folio** — overhead open archival spread with abstract cobalt and gray markdown lines, terracotta gutter ribbon, and a charcoal-and-silver fountain pen.

The icon choice applies immediately, persists per device (never synced via project sync), and supports macOS 27 and iOS 27 Light, Dark, Clear, and Tinted appearances.

## User Stories

1. As a macOS user, I want Grimoire's default app icon to be **Ink Tome**, so that the app in Finder, Applications, and the Dock matches Grimoire's modern Bedrock and Liquid Glass design.
2. As an iOS user, I want Grimoire's default Home Screen icon to be **Ink Tome**, so that it looks native alongside iOS 27 icons.
3. As a user on macOS 27 or iOS 27, I want all four icons built from clean transparent-layer artwork packaged in Icon Composer bundles rather than flat baked backdrops, so that Light, Dark, Clear, and Tinted icon appearances render cleanly.
4. As a user, I want to open **Settings › Appearance** and see an **App Icon** section near the top (right under the Light / Dark / Match System picker), so that I can find and change the icon without hunting through tabs.
5. As a user, I want to see all four icons (**Ink Tome**, **Linen Tome**, **Obsidian Spine**, **Open Folio**) side by side as crisp squircle previews with their names underneath, so that I can compare them at a glance.
6. As a user, I want the currently active icon clearly highlighted with a primary-color selection ring and accessible selected trait, so that I always know which icon is active.
7. As a user, I want selecting a different icon in Settings to apply immediately without restarting Grimoire, so that I get instant visual feedback.
8. As an iOS user, I want selecting an alternate icon to update my Home Screen and App Switcher icon persistently through the system alternate-icon API, so that my choice stays active even when Grimoire isn't running.
9. As a macOS user, I want selecting an alternate icon to update Grimoire's Dock icon, App Switcher icon, and About window icon immediately while Grimoire is running, so that my choice is visible across the desktop.
10. As a macOS user, I want Grimoire to re-apply my saved alternate icon automatically on launch, so that my chosen Dock icon returns every time I open the app.
11. As a macOS user, I want a brief caption beneath the App Icon picker explaining that alternate icons apply while Grimoire is running, so that I'm not surprised when Finder or a quit Dock tile shows the default Ink Tome icon.
12. As a user switching back to **Ink Tome** (the default), I want the app to restore the bundle default icon cleanly (`nil` alternate icon name on iOS, cleared runtime override on macOS), so that the default behaves identically to a fresh install.
13. As a user with both a Mac and an iPhone signed into iCloud, I want my chosen app icon to stay per-device rather than syncing via project sync, so that I can use different icons on my Dock and Home Screen and never get unexpected iOS system icon-change alerts from background sync.
14. As a user who switches between plain wording and magic wording, I want the four icon names (**Ink Tome**, **Linen Tome**, **Obsidian Spine**, **Open Folio**) to stay consistent across both vocabularies, so that icon names don't unexpectedly rename themselves.
15. As a user who clicks **Restore Defaults** in **Settings › Appearance**, I want the app icon to reset to **Ink Tome** alongside the other Appearance defaults, so that resetting Appearance is complete and predictable.
16. As an iOS user, if the system rejects an alternate icon change (for example, when alternate icons aren't supported or a system error occurs), I want Grimoire to keep the picker selection consistent with the actual active icon and present an understandable error, so that the UI never lies about my active icon.
17. As a user whose local defaults contain an unrecognized or removed icon identifier (for example, from an older build or manual edit), I want Grimoire to fall back gracefully to **Ink Tome** without crashing or breaking Settings, so that upgrades and corrupted preferences stay safe.
18. As an iOS user whose system icon state differs from the cached preference on launch, I want Settings to reconcile with the system's active alternate icon name, so that the selected state is always accurate.
19. As a VoiceOver user, I want each icon button in the picker to announce its name, selected state, and button role clearly, so that I can pick an icon without seeing the previews.
20. As a user with Dynamic Type enlarged or Reduce Motion enabled, I want the App Icon picker labels to scale legibly (wrapping or adapting gracefully on narrow iPhone widths) and selection transitions to respect Reduce Motion, so that the picker remains comfortable to use.
21. As a user who opens the command palette (`⌘K`), I want app icon switching to stay out of the command palette, so that command search isn't cluttered with four rarely-used entries.
22. As a maintainer, I want the four icons defined in a single strongly typed catalog with stable identifiers, display names, preview asset names, and platform alternate-icon identifiers, so that adding or renaming an icon can't drift between macOS, iOS, and tests.
23. As a maintainer, I want the build configuration to compile the default icon and all three alternate icons into both app targets cleanly under strict checks, so that CI and release packaging catch missing icon assets early.

## Implementation Decisions

- **Icon catalog in `GrimoireCore`**: Define a single `AppIcon` enum (`inkTome`, `linenTome`, `obsidianSpine`, `openFolio`) with stable raw string identifiers, localized display names (shared across plain wording and magic wording), preview asset identifiers, and the platform alternate-icon name (`nil` for `inkTome`, non-nil for the three alternates).
- **Per-device preference storage**: Store the selected `AppIcon` in `Preferences` backed by local `UserDefaults`, defaulting to `inkTome` and falling back to `inkTome` on unrecognized stored values. Do not register a sync descriptor in `SettingsSync`, keeping app icon selection strictly per-device in accordance with ADR 0002.
- **Appearance reset integration**: Extend `ShellSettings.resetAppearance` so restoring Appearance defaults resets the preferred app icon back to `inkTome` on both platforms and triggers the platform icon applier.
- **Single platform-applier seam in `GrimoireShell`**: Introduce an `AppIconApplying` protocol and an observable `AppIconController` in `GrimoireShell` that owns reading, applying, launching/reconciling, and error handling for app icon changes:
  - **iOS implementation**: Reads the system's current alternate icon name on launch/reconciliation and calls `UIApplication.shared.setAlternateIconName(_:)` asynchronously when switching. If the system call fails, `AppIconController` preserves the previous active icon and publishes the error for the Settings view to display.
  - **macOS implementation**: Loads the chosen icon's rendered image from the app bundle and assigns `NSApplication.shared.applicationIconImage` (or resets it to `nil` for `inkTome`). Called both when the user selects an icon and once during Mac app startup so the saved choice is restored on launch.
- **Asset packaging and Icon Composer bundles**:
  - Replace the existing default `.icon` bundle's flat Catppuccin artwork with clean, transparent-layer artwork for **Ink Tome** (with matched Light and Dark appearance fills in the Icon Composer manifest).
  - Add clean, transparent-layer `.icon` bundles (and/or Asset Catalog alternate app icon sets as required by Xcode 27 for iOS alternate icons and macOS runtime image loading) for **Linen Tome**, **Obsidian Spine**, and **Open Folio**, plus crisp squircle preview images for the Settings picker.
  - Retire the original flat Catppuccin icon assets from the app targets.
  - Enable alternate app icon compilation in the project generation spec so all four icons are bundled cleanly into both targets.
- **Shared Settings UI**:
  - Add a dedicated **App Icon** section in the shared Appearance settings view, placed directly beneath the Light / Dark / Match System segmented picker.
  - Render the four icons in a balanced horizontal row (adapting cleanly at larger Dynamic Type sizes) using Bedrock tokens (`Colors.primary` selection ring, `Colors.bgSurface`, `Colors.border`, `Colors.text`, `Colors.textMuted`, `Space.*`, `Radius.*`, `.bedrockType(...)`), full VoiceOver accessibility labels/traits, Reduce Motion support, and both Light and Dark `#Preview` blocks.
  - On macOS, show a concise muted caption below the row explaining that alternate icons apply while Grimoire is running.
  - Do not register icon-switching commands in the command palette.
- **Brand documentation**: Update the Brand README to document the new four-icon set and how the icon bundles are structured.

## Testing Decisions

- **Testing philosophy**: Test observable external behavior through public module interfaces rather than internal layout or SwiftUI view internals.
- **Existing seams (`GrimoireCoreTests` & `GrimoireShellTests`)**:
  - Test `Preferences` (using `TestDefaults`) for default value (`inkTome`), persistence round-trip across all four cases, and safe fallback to `inkTome` when `UserDefaults` holds an unknown value.
  - Test `SettingsSync` (using in-memory `KeyValueStore` prior art) to verify that changing `appIcon` never writes to the synced key-value store and that external sync updates never overwrite the local `appIcon`.
  - Test `ShellSettings.resetAppearance` (extending existing `ShellSettingsResetTests` prior art) to verify resetting Appearance restores `inkTome`.
- **Single new seam (`AppIconApplying` + `AppIconController` in `GrimoireShellTests`)**:
  - Inject a fake `AppIconApplying` implementation into `AppIconController` to test:
    - Selecting each of the four icons updates state and invokes the applier with the expected icon (`nil` alternate name for `inkTome`, specific alternate names for the other three).
    - Selecting the already-active icon is an idempotent no-op.
    - Launch restoration applies a saved alternate icon and leaves the default untouched when `inkTome` is saved.
    - Reconciling against platform state (iOS) updates the active selection if the system reports a different icon.
    - When the applier throws an error, `AppIconController` surfaces the error and rolls back the active selection so UI state never drifts from the platform.
- **Build & asset verification**:
  - Regenerate the Xcode project, run `scripts/check.sh` in strict mode, and build both macOS and iOS targets to verify all four icon bundles and alternate icon declarations compile cleanly.

## Out of Scope

- Retaining the original flat Catppuccin SVG icon as a "Classic" option.
- Updating `Brand/wordmark-light.svg`, `Brand/wordmark-dark.svg`, or the release DMG background artwork.
- Syncing the selected app icon across devices through project sync.
- Adding app icon switching commands to the command palette (`⌘K`).
- Separate magic wording names for the four icons.
- Changing Finder's static on-disk app bundle icon on macOS when Grimoire is not running (which requires mutating the signed bundle or custom Finder icon metadata and breaks notarized code signatures).

## Further Notes

- The four approved concept mockups live in the design session artifacts and serve as the visual reference for generating the clean, transparent-layer production assets.
- All SwiftUI changes must follow the repository's Bedrock token rules, Liquid Glass guidelines, and pass a SwiftUI Pro review before shipping.
