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

**Plain wording**:
The default vocabulary for Grimoire's user-facing feature names, describing each feature in ordinary words.
_Avoid_: Normal mode, default theme

**Magic wording**:
An optional, user-chosen vocabulary that names the same features in fantasy terms (spells, incantations, summoning). It changes names only, never behaviour.
_Avoid_: Magic mode, magic theme, spellbook mode

**Unresolved folder template assignment**:
A folder's inactive template choice or opt-out whose folder can no longer be located and which awaits explicit relinking or removal.
_Avoid_: No template, missing assignment
