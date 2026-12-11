# Coding standards

Rules applied when reviewing a diff. Each one is a judgement call that no build step checks.

## Domain language

Names, comments, test names, and on-screen text use the terms in `GLOSSARY.md` once it exists. A word on a term's _Avoid_ list is a finding when it stands for that term, and fine when it means something else.

## Package boundaries

- Anything that needs a view or a platform type belongs in `GrimoireEditor` or an app; SwiftLint (`core_ui_free`) stops `GrimoireCore` and `GrimoireIntelligence` importing UI frameworks.
- Platform code in `GrimoireEditor` sits behind `#if os(macOS)` or `#if os(iOS)`, so both apps keep compiling. Code under `Mac/` is macOS only.
- Logic that can be tested without a window goes in a package, where `swift test` reaches it. The apps hold views and wiring.

## Bedrock & themes

- SwiftLint's `chrome_*` rules catch raw colours, font sizes, padding and radii in app chrome. What they can't see: pick the semantic token for the role (B1 in `AGENTS.md`), and keep the editor canvas, highlighting and export on `Theme`, `BrandPalette` and `BrandFont` so imported themes keep working.

## Text and offsets

- An offset or range that crosses between the document model and a text view is in UTF-16 code units, as `BlockIndex` documents. Convert at the edge when a `String.Index` or byte offset is needed, and name the unit when it isn't UTF-16.
- A document that hasn't been edited serializes to exactly the text it was parsed from. A change to the parser, a block type, or serialization comes with a case in `RoundTripTests`.
- Text the user didn't touch keeps its bytes through an edit: line endings, trailing whitespace, and frontmatter included.

## Localized strings

- On-screen text goes through the String Catalog in `Resources/Localizable.xcstrings`. The `package-strings` check enforces it for package code.

## SwiftUI previews

- When adding `@Environment(T.self)` to a view, check every `#Preview` that renders that view or any ancestor of it so previews inject `T` and don't crash the canvas.

## Timing budgets

- SwiftLint (`timing_budget_scaled`) catches a bare budget in a one-line `#expect`. It can't see a budget kept in a constant or an assertion split over lines; those still go through `budget(...)`.
- Raising a budget to make a test pass is a finding unless the diff says why the work got slower and why that is acceptable.
