# Share the app shell as a logic package plus a shared view folder

The iPhone app reuses the Mac app's shell. Logic with no views (`WindowState`, `FileActions`, the command palette's command model and platform-neutral commands, project search and Ask) moves into a `GrimoireShell` package, so `swift test` reaches it. The SwiftUI views (sidebar, palette view, editor area, shared settings panes) move into `Apps/Shared/Shell`, a folder compiled into both app targets. Views stay out of the package because strings in a package must be added to the string catalog by hand, while Xcode extracts strings from app targets automatically. The few remaining platform calls use SwiftUI-native equivalents (`fileImporter`, `openURL`) or small `#if os(macOS)` blocks rather than a host protocol.

## Considered Options

- **Everything in one package:** compiler-enforced neutrality, but every view becomes `public` and every view string needs a manual catalog entry.
- **Only a shared source folder:** cheapest, but the logic loses `swift test`, against `CODING_STANDARDS.md`.
- **A separate iPhone shell:** duplicates about 2,500 lines that would drift from the Mac.
