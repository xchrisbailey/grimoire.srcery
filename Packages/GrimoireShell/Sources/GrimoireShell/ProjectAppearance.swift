import Foundation
import GrimoireCore

/// A selectable project icon represented by an SF Symbol name.
public struct ProjectIcon: Identifiable, Hashable, Sendable {
    public let symbol: String
    public let label: LocalizedStringResource

    public var id: String { symbol }

    public init(symbol: String, label: LocalizedStringResource) {
        self.symbol = symbol
        self.label = label
    }

    /// `LocalizedStringResource` isn't `Hashable`, and the symbol already identifies an icon.
    public func hash(into hasher: inout Hasher) {
        hasher.combine(symbol)
    }
}

/// Shared catalog of project icons for sidebar project customization.
public enum ProjectAppearance {
    public static let icons: [ProjectIcon] = [
        ProjectIcon(symbol: "book.closed", label: LocalizedStringResource("Closed Book")),
        ProjectIcon(symbol: "book", label: LocalizedStringResource("Open Book")),
        ProjectIcon(symbol: "text.book.closed", label: LocalizedStringResource("Journal")),
        ProjectIcon(symbol: "doc.text", label: LocalizedStringResource("Document")),
        ProjectIcon(symbol: "note.text", label: LocalizedStringResource("Notes")),
        ProjectIcon(symbol: "folder", label: LocalizedStringResource("Folder")),
        ProjectIcon(symbol: "bookmark", label: LocalizedStringResource("Bookmark")),
        ProjectIcon(symbol: "pencil", label: LocalizedStringResource("Pencil")),
        ProjectIcon(symbol: "sparkles", label: LocalizedStringResource("Sparkles")),
        ProjectIcon(symbol: "wand.and.stars", label: LocalizedStringResource("Wand")),
        ProjectIcon(symbol: "star", label: LocalizedStringResource("Star")),
        ProjectIcon(symbol: "leaf", label: LocalizedStringResource("Leaf")),
        ProjectIcon(symbol: "lightbulb", label: LocalizedStringResource("Idea")),
        ProjectIcon(symbol: "globe", label: LocalizedStringResource("World")),
        ProjectIcon(symbol: "tray", label: LocalizedStringResource("Inbox")),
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
