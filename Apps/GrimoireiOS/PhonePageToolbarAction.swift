import GrimoireCore
import GrimoireEditor
import SwiftUI

/// Actions in the iPhone page toolbar, ordered from highest to lowest visibility priority
/// so less critical items move into the system overflow menu first.
enum PhonePageToolbarAction: CaseIterable, Identifiable, Sendable {
    case previewMode
    case commands
    case share
    case find

    var id: Self { self }

    var visibilityPriority: ToolbarItemVisibilityPriority {
        switch self {
        case .previewMode: .high
        case .commands: ToolbarItemVisibilityPriority(higherThan: .automatic)
        case .share: .automatic
        case .find: .low
        }
    }

    func title(for editorMode: EditorMode, wording: Wording) -> String {
        switch self {
        case .previewMode:
            if editorMode == .preview {
                String(localized: "Show Raw Source")
            } else {
                String(localized: "Show Preview")
            }
        case .commands:
            Phrase.commandPaletteTitle.text(in: wording)
        case .share:
            String(localized: "Share")
        case .find:
            String(localized: "Find")
        }
    }

    func systemImage(for editorMode: EditorMode, wording: Wording) -> String {
        switch self {
        case .previewMode:
            editorMode == .preview ? "chevron.left.forwardslash.chevron.right" : "eye"
        case .commands:
            wording == .magic ? "wand.and.stars" : "command"
        case .share:
            "square.and.arrow.up"
        case .find:
            "magnifyingglass"
        }
    }
}
