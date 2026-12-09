import Foundation
import GrimoireCore

/// One row in a palette: a page to open, a command, a heading.
public struct PaletteItem: Identifiable {
    public var id: String
    public var title: String
    public var subtitle: String
    /// The keyboard shortcut, shown at the row's end.
    public var shortcut: String
    public var icon: String?
    /// Extra text the filter matches, such as a file's path.
    public var keywords: String
    /// Heading level, for indenting the outline.
    public var indent: Int
    public var perform: () -> Void

    public init(
        id: String, title: String, subtitle: String = "", shortcut: String = "", icon: String? = nil,
        keywords: String = "", indent: Int = 0, perform: @escaping () -> Void
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.shortcut = shortcut
        self.icon = icon
        self.keywords = keywords
        self.indent = indent
        self.perform = perform
    }
}

/// The palettes that float over the window: Open Quickly (⌘P), the command palette (⌘K) and
/// the heading outline (⇧⌘J).
public enum Palette: Identifiable, Equatable, Sendable {
    case summon
    case incantations
    case headings

    public var id: Self { self }

    public var prompt: String {
        switch self {
        case .summon: String(localized: "Type part of a file name")
        case .incantations: String(localized: "Type a command")
        case .headings: String(localized: "Type part of a heading")
        }
    }

    public func title(in wording: Wording) -> String {
        switch self {
        case .summon: Phrase.openQuicklyTitle.text(in: wording)
        case .incantations: Phrase.commandPaletteTitle.text(in: wording)
        case .headings: String(localized: "Jump to a heading")
        }
    }

    /// What ↵ does, for the footer.
    public func returnHint(in wording: Wording) -> String {
        switch self {
        case .summon: Phrase.openQuicklyFooter.text(in: wording)
        case .incantations: Phrase.commandPaletteFooter.text(in: wording)
        case .headings: String(localized: "↵ jump")
        }
    }

    public func emptyMessage(in wording: Wording) -> String {
        switch self {
        case .summon: String(localized: "No pages match.")
        case .incantations: Phrase.commandPaletteEmptyState.text(in: wording)
        case .headings: String(localized: "No headings match.")
        }
    }
}
