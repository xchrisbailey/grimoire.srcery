import Foundation
import GrimoireIntelligence

extension FrontmatterSuggestion {
    /// The tags and summary under the suggested title. A suggestion with no tags shows its
    /// summary alone, without a dangling separator.
    public var summaryLine: String {
        let tags = tags.formatted()
        guard !tags.isEmpty else { return summary }
        return String(localized: "\(tags) — \(summary)")
    }
}
