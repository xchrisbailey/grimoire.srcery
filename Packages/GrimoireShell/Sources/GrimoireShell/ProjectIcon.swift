import Foundation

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
