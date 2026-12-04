# Magic wording inventory

Answers [Inventory every magic-worded user-facing string](https://github.com/xchrisbailey/grimoire.srcery/issues/121) for the map [Plain wording by default, with an optional magic wording toggle](https://github.com/xchrisbailey/grimoire.srcery/issues/120). Taken at `main` `2a322c5`. Line numbers will drift.

Interp. means the string is built with interpolation or put together at runtime.

## Mac app (`Apps/GrimoireMac`)

| Location | String | Surface | Term | Interp. |
|---|---|---|---|---|
| Sidebar/SidebarView.swift:51 | Summon a page | Sidebar button | summon | |
| Sidebar/SidebarView.swift:90 | This grimoire is empty. Bind a folder to begin. | Sidebar empty state | grimoire (= project), bind | |
| Sidebar/SidebarView.swift:105 | Bind a folder | Sidebar footer button | bind | |
| Sidebar/FileTreeView.swift:181 | Unbind Folder | Folder context menu | unbind | |
| Sidebar/FileTreeView.swift:336 | Conjure a page | Folder context menu | conjure | |
| Sidebar/DocumentCreationSheet.swift:23 | Conjure a page | New-page sheet title | conjure | |
| Sidebar/DocumentCreationSheet.swift:106 | …inside a folder bound to this project. | Open panel message | bound | |
| Sidebar/ContentTemplateSheet.swift:29 | …within this bound root in this project. | Template sheet copy | bound root | |
| Sidebar/ContentTemplateSheet.swift:158 | …inside a folder bound to this project. | Open panel message | bound | |
| Sidebar/TemplateRecoverySection.swift:47 | …inside an accessible binding in this project. | Open panel message | binding | |
| Sidebar/DestructiveLifecyclePrompt.swift:56 | Unbind Folder | Confirmation title | unbind | |
| Sidebar/DestructiveLifecyclePrompt.swift:65 | This removes the binding and its owned template assignments… | Confirmation body | binding | |
| Window/EditorArea.swift:24 | This grimoire is empty. Bind a folder to begin. | Editor empty state | grimoire, bind | |
| Window/EditorArea.swift:26 | Choose a page in the sidebar, or conjure a new one. | Editor empty state | conjure | |
| Window/EditorArea.swift:71 | A blank page. Type / to cast a block. | Editor placeholder | cast | |
| Window/FrontmatterSuggestionBar.swift:42 | This page has no frontmatter. Conjure a title and tags? | Suggestion bar | conjure | |
| Window/WindowState.swift:127 | Bind | Open panel prompt button | bind | |
| Window/GrimoireCommands.swift:94 | Incantations… | Menu bar command | incantations | |
| Window/Intelligence.swift:67 | Cast \(title) | Undo action name (Intelligence) | cast | yes |
| Settings/ShortcutSettings.swift:171 | Incantations… | Shortcut settings row | incantations | |
| Settings/ShortcutSettings.swift:261 | Spells | Shortcut reference row | spells | |
| GrimoireMacApp.swift:55 | Grimoire \(version), bound at srcery.computer | About panel credit line | bound | yes |
| Palette/PaletteView.swift:30 | Summon a page | Palette title (Open Quickly) | summon | |
| Palette/PaletteView.swift:31 | Incantations | Palette title (commands) | incantations | |
| Palette/PaletteView.swift:47 | ↵ summon | Palette footer hint | summon | |
| Palette/PaletteView.swift:48 | ↵ cast | Palette footer hint | cast | |
| Palette/PaletteView.swift:56 | No incantations match. | Palette empty state | incantations | |
| Palette/Incantations.swift:24 | keywords: "conjure page" | Palette search keyword (New File) | conjure | |
| Palette/Incantations.swift:36 | keywords: "bind" | Palette search keyword (Add Folder…) | bind | |
| Palette/Incantations.swift:42 | keywords: "summon" | Palette search keyword (Open Quickly…) | summon | |
| Palette/Incantations.swift:209 | Cast \(spell.title) | Palette item title (slash blocks) | cast | yes |
| Palette/Incantations+Intelligence.swift:11 | Cast \(spell.title) | Palette item title (Intelligence) | cast | yes |

## iOS app

| Location | String | Surface | Term | Interp. |
|---|---|---|---|---|
| Apps/GrimoireiOS/GrimoireiOSApp.swift:14 | A blank page. Type / to cast a block. | Placeholder | cast | |

## GrimoireEditor

| Location | String | Surface | Term | Interp. |
|---|---|---|---|---|
| Mac/EditorController+Spells.swift:94 | Spells | Slash menu title, also its accessibility label (SpellsMenu.swift:145) | spells | |
| Mac/EditorController+Spells.swift:192 | Cast \(spell.title) | Undo action name ("Undo Cast Heading 1") | cast | yes |
| Mac/SpellsMenu.swift:110 | No spells match. | Slash menu empty state | spells | |
| Mac/SpellsMenu.swift:132 | ↵ cast | Slash menu footer hint | cast | |

The block titles and subtitles in `Spells/Spell.swift` (`Spellbook.standard` and `.intelligence`) are already plain ("Heading 1", "Summarize"…). Only the "Cast" prefix around them is magic.

## GrimoireCore (error messages shown in the UI)

| Location | String | Term |
|---|---|---|
| Workspace/ProjectLibrary.swift:156 | That bound folder no longer exists in the project. | bound |
| Workspace/FolderTemplateAssignment.swift:97 | …Restore bound-folder access and retry. | bound |
| Workspace/FolderTemplateAssignment.swift:101 | …accessible bound folders. For links, bind the target. | bound, bind |
| Workspace/PendingLifecycleOperation.swift:365 | …unsupported filesystem or bound-root boundary… | bound root |

## Product site (`site/index.html`)

| Line | Text | Term |
|---|---|---|
| 6 | meta description: "Editable blocks, Spells and plain files…" | Spells |
| 32 | Hero: "Write your own magic" | magic |
| 44 | "Cast a block" | cast |
| 47–48 | Toggle buttons "Spells" / "Incantations" | spells, incantations |
| 59–64, 77 | Image alt text and captions for Spells and Incantations | spells, incantations |
| 68 | "…with syntax coloring and Spells still at hand." | Spells |
| 82 | "Bind one or more folders to a project…" | bind |
| 117 | Footer: "A markdown spellbook for your Mac." | spellbook |
| assets | `spells-menu.png`, `incantations.png` screenshots show magic UI | screenshots |

The `.tome` CSS class and the `clip-tome` SVG id are internal names and aren't visible.

## README.md

| Line | Text | Term |
|---|---|---|
| 9 | "…written like a spellbook." | spellbook |
| 21 | "…bind a folder and start writing." | bind |
| 32 | "**Cast blocks as you write.** Type `/` to open the Spells menu…" | cast, Spells |
| 34 | "**Incantations.** Press ⌘K to summon every command… from casting a heading…" | incantations, summon, cast |
| 37–39 | Image alt text "The Spells menu", "The Incantations palette" (`docs/images/*.png`) | spells, incantations, screenshots |
| 42 | "…Spells still at hand." | Spells |
| 48 | "A project binds one or more folders…" | binds |
| 130 | Package table: "…Spells, export and font helpers." | Spells (developer-facing) |

## docs/

- `docs/templates.md:13, 23, 86` (user help, linked from the template sheet): "bound", "bind", "Incantations".
- `docs/RELEASING.md`, `docs/entitlements.md` and `docs/qa/*`: "bind/bound/binding" as the operational and domain term. These are developer and QA docs.

## Findings that matter for the decisions

1. **The menu bar is already mostly plain.** "New File", "Add Folder…" and "Open Quickly…" are plain in the menu bar while the sidebar and palette use "Conjure", "Bind" and "Summon" for the same actions. "Incantations…" is the only magic menu-bar item. Plain wording could reuse the existing menu-bar names.
2. **"Bind / bound / binding" is more than flavour.** Core error messages, template help and QA docs use it for the domain concept of a folder attached to a project ("bound root"). It's closer to a domain term than to decoration. The vocabulary ticket has to decide whether it gets a plain glossary term (for example "added folder" or "project folder") or stays.
3. **Five strings are interpolated** (`Cast \(title)` ×4 and the About line). These shape the switching mechanism.
4. **Palette search keywords** (`conjure page`, `bind`, `summon`) already act as aliases. That's a natural home for matching both vocabularies.
5. **The fantasy-voiced Intelligence prompt** (`Window/Intelligence.swift:78`, "a notebook of spells") is inside `#if DEBUG` and isn't user-facing, which clears that fog item.
6. Spelling settings ("Check spelling…") and the `sparkles` icons matched the search but aren't magic wording.