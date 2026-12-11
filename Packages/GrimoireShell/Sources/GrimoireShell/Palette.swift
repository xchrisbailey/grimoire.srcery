import GrimoireCore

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
