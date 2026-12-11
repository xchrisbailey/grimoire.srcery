import Foundation
import GrimoireCore
import GrimoireEditor

extension ShortcutAction {
    /// The command's name, as its menu item or Settings writes it.
    func title(in wording: Wording) -> LocalizedStringResource {
        if let baseTitle { return baseTitle }
        return wording == .plain
            ? LocalizedStringResource("Command Palette…") : LocalizedStringResource("Incantations…")
    }

    /// The name both wordings share; nil for the command palette, whose title changes.
    private var baseTitle: LocalizedStringResource? {
        switch self {
        case .newFile: LocalizedStringResource("New File")
        case .newWindow: LocalizedStringResource("New Window")
        case .newProject: LocalizedStringResource("New Project…")
        case .addFolder: LocalizedStringResource("Add Folder…")
        case .openQuickly: LocalizedStringResource("Open Quickly…")
        case .save: LocalizedStringResource("Save")
        case .close: LocalizedStringResource("Close")
        case .print: LocalizedStringResource("Print…")
        case .copyRichText: LocalizedStringResource("Copy as Rich Text")
        case .findInProject: LocalizedStringResource("Find in Project…")
        case .askProject: LocalizedStringResource("Ask Your Project…")
        case .rawSource: LocalizedStringResource("Raw Source")
        case .focusMode: LocalizedStringResource("Focus Mode")
        case .jumpToHeading: LocalizedStringResource("Jump to Heading…")
        case .incantations: nil
        case .toggleTask: LocalizedStringResource("Toggle Task")
        case .duplicateBlock: LocalizedStringResource("Duplicate Block")
        case .writingTools: LocalizedStringResource("Rewrite, shorten or expand the selection")
        }
    }
}
