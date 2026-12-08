import Foundation
import GrimoireCore

/// A selectable project icon represented by an SF Symbol name.
public struct ProjectIcon: Identifiable, Hashable, Sendable {
    public let symbol: String
    public let label: String

    public var id: String { symbol }

    public init(symbol: String, label: String) {
        self.symbol = symbol
        self.label = label
    }
}

/// Shared catalog of project icons for sidebar project customization.
public enum ProjectAppearance {
    public static let icons: [ProjectIcon] = [
        ProjectIcon(symbol: "book.closed", label: String(localized: "Closed Book")),
        ProjectIcon(symbol: "book", label: String(localized: "Open Book")),
        ProjectIcon(symbol: "text.book.closed", label: String(localized: "Journal")),
        ProjectIcon(symbol: "doc.text", label: String(localized: "Document")),
        ProjectIcon(symbol: "note.text", label: String(localized: "Notes")),
        ProjectIcon(symbol: "folder", label: String(localized: "Folder")),
        ProjectIcon(symbol: "bookmark", label: String(localized: "Bookmark")),
        ProjectIcon(symbol: "pencil", label: String(localized: "Pencil")),
        ProjectIcon(symbol: "sparkles", label: String(localized: "Sparkles")),
        ProjectIcon(symbol: "wand.and.stars", label: String(localized: "Wand")),
        ProjectIcon(symbol: "star", label: String(localized: "Star")),
        ProjectIcon(symbol: "leaf", label: String(localized: "Leaf")),
        ProjectIcon(symbol: "lightbulb", label: String(localized: "Idea")),
        ProjectIcon(symbol: "globe", label: String(localized: "World")),
        ProjectIcon(symbol: "tray", label: String(localized: "Inbox")),
    ]
}

public extension ProjectColor {
    /// Brand palette role used to render this project colour in theme-aware chrome.
    var brandRole: KeyPath<BrandPalette, PaletteColor> {
        switch self {
        case .magic: \.magic
        case .caret: \.caret
        case .callout: \.callout
        case .sparkle: \.sparkle
        case .lavender: \.lavender
        case .link: \.link
        case .string: \.string
        case .quote: \.quote
        }
    }

    var displayName: String {
        switch self {
        case .magic: String(localized: "Indigo")
        case .caret: String(localized: "Coral")
        case .callout: String(localized: "Amber")
        case .sparkle: String(localized: "Rose")
        case .lavender: String(localized: "Lavender")
        case .link: String(localized: "Sky")
        case .string: String(localized: "Sage")
        case .quote: String(localized: "Teal")
        }
    }
}
