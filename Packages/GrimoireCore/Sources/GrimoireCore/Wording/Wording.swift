import Foundation

/// The two vocabularies for Grimoire's feature names: plain wording by default, or the
/// fantasy names a user can turn on in Settings › Appearance.
public enum Wording: CaseIterable, Sendable {
    case plain
    case magic
}

/// Every fixed label that switches between plain and magic wording. Labels built from
/// pieces are functions below; text that explains project folders stays plain.
public enum Phrase: CaseIterable, Sendable {
    case commandPaletteItem
    case commandPaletteTitle
    case commandPaletteEmptyState
    case commandPaletteFooter
    case openQuicklyTitle
    case openQuicklyFooter
    case openPage
    case newPage
    case editorEmptyState
    case frontmatterSuggestion
    case blockMenuTitle
    case blockMenuShortcut
    case blockMenuEmptyState
    case blockMenuFooter
    case blankPagePlaceholder
    case addFolder
    case removeFolder
    case addFolderConfirmation
    case moveToTrashItem
    case moveToTrashConfirmation
    case emptyProject

    public func text(in wording: Wording) -> String {
        let versions = versions
        return wording == .plain ? versions.plain : versions.magic
    }

    /// Both versions side by side, so a new label can't forget its twin.
    private var versions: (plain: String, magic: String) {
        switch self {
        case .commandPaletteItem:
            (String(localized: "Command Palette…"), String(localized: "Incantations…"))
        case .commandPaletteTitle:
            (String(localized: "Commands"), String(localized: "Incantations"))
        case .commandPaletteEmptyState:
            (String(localized: "No commands match."), String(localized: "No incantations match."))
        case .commandPaletteFooter:
            (String(localized: "↵ run"), String(localized: "↵ cast"))
        case .openQuicklyTitle:
            (String(localized: "Open Quickly"), String(localized: "Summon a page"))
        case .openQuicklyFooter:
            (String(localized: "↵ open"), String(localized: "↵ summon"))
        case .openPage:
            (String(localized: "Open a page"), String(localized: "Summon a page"))
        case .newPage:
            (String(localized: "New Page"), String(localized: "Conjure a page"))
        case .editorEmptyState:
            (
                String(localized: "Choose a page in the sidebar, or create a new one."),
                String(localized: "Choose a page in the sidebar, or conjure a new one.")
            )
        case .frontmatterSuggestion:
            (
                String(localized: "This page has no frontmatter. Add a title and tags?"),
                String(localized: "This page has no frontmatter. Conjure a title and tags?")
            )
        case .blockMenuTitle:
            (String(localized: "Blocks"), String(localized: "Spells"))
        case .blockMenuShortcut:
            (String(localized: "Insert a block"), String(localized: "Spells"))
        case .blockMenuEmptyState:
            (String(localized: "No blocks match."), String(localized: "No spells match."))
        case .blockMenuFooter:
            (String(localized: "↵ insert"), String(localized: "↵ cast"))
        case .blankPagePlaceholder:
            (
                String(localized: "A blank page. Type / to insert a block."),
                String(localized: "A blank page. Type / to cast a block.")
            )
        case .addFolder:
            (String(localized: "Add a folder"), String(localized: "Bind a folder"))
        case .removeFolder:
            (String(localized: "Remove Folder from Project"), String(localized: "Unbind Folder"))
        case .addFolderConfirmation:
            (String(localized: "Add"), String(localized: "Bind"))
        case .moveToTrashItem:
            (String(localized: "Move to Trash…"), String(localized: "Banish…"))
        case .moveToTrashConfirmation:
            (String(localized: "Move to Trash"), String(localized: "Banish"))
        case .emptyProject:
            (
                String(localized: "This project is empty. Add a folder to begin."),
                String(localized: "This grimoire is empty. Bind a folder to begin.")
            )
        }
    }
}

extension Phrase {
    /// A block item's palette title and undo name.
    public static func insert(block: String, in wording: Wording) -> String {
        wording == .plain ? String(localized: "Insert \(block)") : String(localized: "Cast \(block)")
    }

    /// An Apple Intelligence item's palette title and undo name: the action alone in plain
    /// wording.
    public static func runIntelligence(action: String, in wording: Wording) -> String {
        wording == .plain ? action : String(localized: "Cast \(action)")
    }

    /// The About panel's line.
    public static func aboutLine(version: String, in wording: Wording) -> String {
        wording == .plain
            ? String(localized: "Grimoire \(version), made at srcery.computer")
            : String(localized: "Grimoire \(version), bound at srcery.computer")
    }

    /// Both wordings of a phrase or of a label built from pieces, for command palette
    /// keywords, so search finds a row whichever vocabulary the user remembers.
    public static func searchTerms(of label: (Wording) -> String) -> String {
        Wording.allCases.map(label).joined(separator: " ")
    }

    public var searchTerms: String { Self.searchTerms(of: { text(in: $0) }) }
}
