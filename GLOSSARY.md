# Grimoire

Grimoire is a Markdown writing app. This glossary records its agreed domain language, including concepts for planned features.

## Language

**Content template**:
Reusable initial content for a newly created document, optionally containing placeholders.
_Avoid_: Filename template, frontmatter rule

**Content placeholder**:
A named insertion point in a content template for a new document's initial title, filename, or creation date and time.
_Avoid_: Script, expression

**Template source**:
An ordinary Markdown file whose saved contents define a content template, reusable across folder template assignments.
_Avoid_: Template snapshot

**Filename pattern**:
A pattern for a new document's name, distinct from its initial content.
_Avoid_: Content template

**Folder template assignment**:
A project's choice of content template for a folder, inherited by descendants unless a nearer folder overrides it or opts out.
_Avoid_: Folder automation rule

**Template opt-out**:
An explicit folder choice to use no content template, inherited by descendants unless a nearer folder overrides it.
_Avoid_: Missing assignment

**Project folder**:
A folder on disk that a project includes, shown as a root in the sidebar. A project has one or more.
_Avoid_: Bound root, bound folder, binding

**Project sync**:
Keeping each project's shared settings and the app's settings the same on every device the user signs in to. The pages themselves move through whichever service holds their folder, never through project sync.
_Avoid_: File sync, iCloud sync (for pages)

**Command palette**:
The searchable list of every app command, opened with ⌘K.
_Avoid_: Incantations (except in magic wording)

**Block menu**:
The menu opened by typing `/` in a page, which inserts a block such as a heading, list or table, or runs an Apple Intelligence action.
_Avoid_: Spells, spells menu (except in magic wording)

**Plain wording**:
The default vocabulary for Grimoire's user-facing feature names, describing each feature in ordinary words.
_Avoid_: Normal mode, default theme

**Magic wording**:
An optional, user-chosen vocabulary that names the same features in fantasy terms (spells, incantations, summoning). It changes names only, never behaviour.
_Avoid_: Magic mode, magic theme, spellbook mode

**Unresolved folder template assignment**:
A folder's inactive template choice or opt-out whose folder can no longer be located and which awaits explicit relinking or removal.
_Avoid_: No template, missing assignment

**Theme**:
A single light or dark color palette and syntax-highlighting style for the editor and exports (for example, *Bedrock Dark*, *Solarized Light*, or *Dracula*).
_Avoid_: Variant, swatch, sub-theme

**Theme family**:
A selectable entry in Appearance settings that holds either a paired light and dark **Theme** (for example, *Bedrock* or *Solarized*) or a single-appearance **Theme** (for example, a standalone imported VS Code theme).
_Avoid_: Theme pair, theme pack, theme bundle
