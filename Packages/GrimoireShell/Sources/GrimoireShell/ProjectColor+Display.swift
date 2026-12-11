import Foundation
import GrimoireCore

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
