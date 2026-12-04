# Plain and magic wording

Status: implemented on `wording/integration`, with screenshots reshot and manual QA done; not yet merged to `main`.

Published as [Spec: Plain and magic wording](https://github.com/xchrisbailey/grimoire.srcery/issues/127), labeled `ready-for-agent`.

This is the canonical implementation spec. The completed [Plain wording by default, with an optional magic wording toggle](https://github.com/xchrisbailey/grimoire.srcery/issues/120) map and its tickets' resolution comments record the decisions and their rationale. The string inventory is on the `research/magic-wording-inventory` branch (`docs/research/magic-wording-inventory.md`).

## Problem Statement

Grimoire names its features in fantasy terms: the command palette is "Incantations", the `/` menu is "Spells", opening a page is "Summon", creating one is "Conjure", inserting a block is "Cast", and adding a folder to a project is "Bind". A writer who opens Grimoire for the first time has to learn that vocabulary before the app makes sense. It's also inconsistent: the menu bar already says "New File", "Add Folder…" and "Open Quickly…" for the same actions. Error messages and help about **project folders** speak of "bound roots" and "bindings", which reads like jargon when something goes wrong.

Some users like the fantasy voice, and existing beta users are used to it.

## Solution

Every feature name inside the app uses **plain wording** by default. A toggle in Settings › Appearance, **"Use magic wording"**, switches the switchable labels back to **magic wording**. The change applies live, and the command palette can flip it too. Search in the command palette finds items by either vocabulary whichever setting is on, so muscle memory survives the switch.

Text that explains or reports errors about project folders always uses plain wording. The product site and README describe the plain default, keep their brand taglines, and mention magic wording once as an option. Existing beta users learn about it from one line in the release notes.

## User Stories

1. As a new user, I want the command palette called "Commands", so that I know what ⌘K opens without learning a metaphor.
2. As a new user, I want the menu bar item for the palette called "Command Palette…", so that it matches the term other editors use.
3. As a new user, I want the palette's empty state to say "No commands match.", so that it reads naturally.
4. As a new user, I want the palette footer to say "↵ run", so that I know what Return does.
5. As a new user, I want the Open Quickly palette titled "Open Quickly" with the footer "↵ open", so that it matches the menu bar command.
6. As a new user, I want the sidebar button to say "Open a page", so that I know it finds an existing page.
7. As a new user, I want the folder context menu and new-page sheet to say "New Page", so that creating a page is obvious.
8. As a new user, I want the empty editor to say "Choose a page in the sidebar, or create a new one.", so that I know my next step.
9. As a writer, I want the frontmatter suggestion to ask "Add a title and tags?", so that I understand what it offers.
10. As a writer, I want the `/` menu titled "Blocks", so that I know it inserts blocks.
11. As a writer, I want the block menu's empty state to say "No blocks match." and its footer "↵ insert", so that it's consistent with its title.
12. As a writer, I want the blank page placeholder to say "Type / to insert a block.", on Mac and iOS, so that I discover the block menu.
13. As a writer, I want palette items for blocks titled "Insert Heading 1" and similar, so that I know what they do.
14. As a writer, I want Apple Intelligence palette items titled by their action alone ("Summarize"), so that they don't read as "Insert Summarize".
15. As a writer, I want Undo to say "Undo Insert Heading 1" or "Undo Summarize", so that I know what I'm undoing.
16. As a writer, I want the sidebar to offer "Add a folder", so that it matches "Add Folder…" in the menu bar.
17. As a writer, I want removing a folder to say "Remove Folder from Project", so that I know the files on disk are untouched.
18. As a writer, I want the open panel's confirm button to say "Add", so that it matches what I'm doing.
19. As a writer with an empty project, I want "This project is empty. Add a folder to begin.", so that I'm not told about a "grimoire".
20. As a writer, I want error messages about missing or inaccessible folders to say "project folder", so that I understand them when something goes wrong.
21. As a writer setting up templates, I want the template sheet, open panel messages and template help to say "project folder", so that the instructions are clear.
22. As a writer, I want the About panel to say "made at srcery.computer", so that it reads plainly.
23. As a fan of the fantasy voice, I want a "Use magic wording" toggle in Settings › Appearance, so that I can bring Spells and Incantations back.
24. As a fan of the fantasy voice, I want the toggle's footer to explain which names change, so that I know what to expect before flipping it.
25. As a fan of the fantasy voice, I want the toggle to apply immediately to the menu bar, sidebar, open palettes, block menu and empty states, so that I don't have to relaunch.
26. As a fan of the fantasy voice, I want magic wording to read exactly as it does today, so that the app feels the same as before.
27. As a user, I want a command palette item, "Use Magic Wording" or "Use Plain Wording", so that I can flip the setting without opening Settings.
28. As a user used to the old names, I want typing "summon", "cast", "spell" or "incantation" in the palette to still find the right items in plain wording, so that my habits keep working.
29. As a user in magic wording, I want typing "insert", "open" or "commands" to still find items, so that either vocabulary works whatever the setting.
30. As an existing beta user, I want the update's release notes to say the wording changed and how to bring it back, so that I'm not confused after updating.
31. As an existing beta user, I want undo entries I made before flipping the setting to keep their wording, so that nothing rewrites history unexpectedly.
32. As a visitor to the product site, I want features described in plain terms (blocks, command palette, adding folders), so that I understand the app before downloading it.
33. As a visitor, I want screenshots that match the copy, so that the site is consistent.
34. As a visitor, I want to learn that magic wording exists, so that I know the fantasy voice is available.
35. As a reader of the README, I want the same plain feature names and one mention of magic wording, so that the README matches the app.
36. As a maintainer, I want every switchable label defined once with both versions side by side, so that adding or changing one can't forget its twin.
37. As a maintainer, I want a test that fails when a phrase is missing a version, so that the vocabularies can't drift.
38. As a maintainer, I want code identifiers left alone, so that this change doesn't churn unrelated code or stored keys.

## Implementation Decisions

### Vocabulary

| Surface | Plain wording | Magic wording (unchanged from today) |
|---|---|---|
| Menu bar item, Shortcut settings row | Command Palette… | Incantations… |
| Command palette title / empty state / footer | Commands / No commands match. / ↵ run | Incantations / No incantations match. / ↵ cast |
| Open Quickly palette title / footer | Open Quickly / ↵ open | Summon a page / ↵ summon |
| Sidebar button | Open a page | Summon a page |
| Folder context menu, new-page sheet title | New Page | Conjure a page |
| Editor empty state | Choose a page in the sidebar, or create a new one. | …or conjure a new one. |
| Frontmatter suggestion | This page has no frontmatter. Add a title and tags? | …Conjure a title and tags? |
| Block menu title, Shortcut settings row | Blocks / Insert a block | Spells |
| Block menu empty state / footer | No blocks match. / ↵ insert | No spells match. / ↵ cast |
| Blank page placeholder (Mac, iOS) | A blank page. Type / to insert a block. | A blank page. Type / to cast a block. (Mac only) |
| Block item (palette title, undo name) | Insert ‹block› | Cast ‹block› |
| Apple Intelligence item (palette title, undo name) | ‹action› | Cast ‹action› |
| Sidebar footer / folder context menu / confirmation title | Add a folder / Remove Folder from Project | Bind a folder / Unbind Folder |
| Open panel confirm button | Add | Bind |
| Move-to-Trash context menu item / confirmation title | Move to Trash… / Move to Trash | Banish… / Banish |
| Empty project | This project is empty. Add a folder to begin. | This grimoire is empty. Bind a folder to begin. |
| About panel line | Grimoire ‹version›, made at srcery.computer | Grimoire ‹version›, bound at srcery.computer |

- **Project folder is plain-only.** GrimoireCore error messages, the template sheet text, open panel messages, the unbind confirmation body and `docs/templates.md` say "project folder" in place of "bound folder", "bound root" and "binding". These strings are not `Phrase`s and don't switch.
- The menu bar's "New File", "Add Folder…" and "Open Quickly…" are already plain and stay as they are.
- Block names and subtitles ("Heading 1", "Summarize") are already plain and stay as they are.
- `GLOSSARY.md` defines **Plain wording**, **Magic wording**, **Project folder**, **Command palette** and **Block menu**.

### Module: phrases (GrimoireCore)

- A `Wording` enum with `.plain` and `.magic`.
- A `Phrase` enum, `CaseIterable`, with one case per fixed switchable label in the table above. `text(in: Wording) -> String` returns one of two literal localized strings. Both versions live in the existing `Localizable.xcstrings`; there's no separate table and no custom lookup.
- Labels built from pieces are functions beside `Phrase`: `insert(block:)`, `runIntelligence(action:)` and `aboutLine(version:)`, each taking a `Wording`.
- A search-terms helper returns both versions of a phrase (and of the labels built from pieces) for use as command palette keywords.
- GrimoireCore stays free of UI frameworks and Bedrock; these are strings only.

### Module: preferences (GrimoireCore)

- `Preferences.usesMagicWording: Bool`, saved under the key `settings.usesMagicWording` (the existing `settings.` convention), default `false` for new and existing users.
- A derived `wording: Wording`.
- This is a new stored key. `StoredShapeTests` covers `projects.json` and the version index, not preferences, so there's no snapshot to update. The release notes say what rolling back loses (the magic wording choice), per `docs/RELEASING.md`.

### Live updates

- SwiftUI chrome (sidebar, sheets, empty states, Settings rows) reads `Preferences.shared.wording` in `body`, and Observation redraws it.
- The menu bar redraws through an `@AppStorage` on the `usesMagicWording` key, the same way it redraws for shortcut changes.
- The command palette builds its items each time it opens and reads `Preferences.shared.wording` when it builds.
- GrimoireEditor doesn't read `Preferences`. Like its other settings, the editor gets `wording` through a `MarkdownEditor` modifier that `EditorArea` sets from `Preferences.shared.wording`. `EditorController` keeps it in a `wording` property, and the block menu and undo names read that property.
- Settings › Shortcuts builds its rows from the current wording rather than once, so its titles (and its duplicate-shortcut message) follow a flip.
- Undo action names are recorded with the wording in effect at the time and are not rewritten.

### Settings and command palette

- Settings › Appearance gets a new **Wording** section at the bottom with a toggle labelled **"Use magic wording"** and the footer *"Names features in fantasy terms: Incantations for the command palette, Spells for the block menu, Summon to open a page. Only the names change."*
- The command palette gets an item titled **"Use Magic Wording"** when plain wording is on and **"Use Plain Wording"** when magic wording is on. It flips the preference.
- Every command palette item with a switchable title carries both vocabularies in its keywords, built from the search-terms helper. The existing magic-only keywords (`conjure page`, `bind`, `summon`) are replaced by the helper's output.
- The magic wording toggle item also carries the command palette phrase's search terms, so "incantation" finds it. Block items also carry the block menu phrase's search terms, so "spell" and "blocks" find them.

### iOS

- The placeholder becomes the plain string. iOS has no toggle.

### Product site and README

- **Taglines stay as they are:** the site hero "Write your own magic", the footer "A markdown spellbook for your Mac." and the README subtitle "…written like a spellbook."
- **Site:**
  - The heading "Cast a block" becomes "Blocks and commands", and the picker becomes Preview / Blocks / Commands / Raw.
  - Captions: "**Blocks.** Type / to turn a line into…" and "**Command palette.** Press ⌘K to find every command by name…".
  - "Spells still at hand" becomes "the block menu still at hand", and "Bind one or more folders" becomes "Add one or more folders".
  - The meta description becomes "Editable blocks, a command palette and plain files…".
  - The features grid gets a new card: "**Magic wording.** Prefer Spells and Incantations? Turn on magic wording in Settings › Appearance."
- **README:**
  - "**Insert blocks as you write.** Type `/` to open the block menu…"
  - "**Command palette.** Press ⌘K to find every command in the app by name, from inserting a heading to switching themes."
  - "Spells still at hand" becomes "the block menu still at hand", and "A project binds" becomes "A project includes one or more folders…".
  - One line after the command palette paragraph mentions magic wording.
  - "Spells" stays in the developer-facing package table.
- **Screenshots:** reshoot `spells-menu.png` and `incantations.png` in plain wording as `block-menu.png` and `command-palette.png`, in both `docs/images/` and `site/assets/`. Update the alt text and the site's internal element ids to match. Keep the `data-latest-dmg`, `data-dmg-label` and `data-dmg-note` markers.

### Release

- The release notes for the release that ships this open with: *"Feature names now use plain wording (Command Palette, Blocks, Open Quickly). To bring back Spells and Incantations, turn on Settings › Appearance › Use magic wording, or run "Use Magic Wording" from the command palette."*
- No banner, sheet or onboarding change in the app.

## Testing Decisions

Tests check behaviour you can observe (the strings a user sees and what search finds), not how phrases are stored. There's no Mac app test target, and this spec doesn't add one. The two seams are:

1. **GrimoireCore: phrases and preferences.** Prior art: `PreferencesTests` (isolated `TestPreferences` defaults).
   - Every `Phrase` case, and each label function given sample arguments, has a non-empty plain and magic version, and the two differ.
   - `usesMagicWording` defaults to `false`, is saved, and changes `wording`.
   - The search terms for a phrase include both versions.
2. **GrimoireEditor: the block menu.** Prior art: `SpellsMenuTests`, which drive a real `EditorController` with fresh, isolated defaults.
   - Tests set the controller's `wording` directly, never `Preferences.shared`.
   - Typing `/` shows "Blocks" and "↵ insert" in plain wording, and "Spells" and "↵ cast" in magic wording.
   - Choosing a block records the undo action name "Insert Heading 1" in plain wording and "Cast Heading 1" in magic wording.

The command palette's wiring, Settings and the menu bar are thin app code covered by manual QA:
- Flip the toggle with the command palette, Open Quickly and the block menu open, and check that each label updates.
- Flip the toggle with Settings › Shortcuts open, and check the rows update.
- Check the menu bar, the sidebar empty states, the About panel and both palette toggle titles.
- Search "summon", "cast" and "incantation" in plain wording, and "insert" and "open" in magic wording.
- Check that existing undo entries keep their wording after a flip.
- Run `scripts/check.sh`.

## Out of Scope

- The app name "Grimoire" (About, Quit, Hide, Help and similar).
- Renaming code identifiers (`Spell`, `Spellbook`, `Incantations`, `.summon`, `.incantations`) and stored keys such as `grimoire.recentSpells`.
- SF Symbols such as `sparkles`.
- An iOS magic wording toggle, until the iOS app has Settings.
- Translation into other languages.
- Rewriting magic wording, other than moving the project-folder concept to plain wording.
- QA and release docs, which keep "bind" as an operational term.
- The menu bar's existing plain titles ("New File" and others).
- A Mac app test target.

## Further Notes

- `GrimoireCommands` already notes that "Menu bar titles stay plain, per the brand voice". "Incantations…" was the one exception; it becomes a `Phrase`.
- The "notebook of spells" Apple Intelligence prompt is `#if DEBUG` only and stays as it is.