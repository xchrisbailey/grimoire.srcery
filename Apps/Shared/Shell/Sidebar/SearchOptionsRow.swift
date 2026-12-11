import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Find in Project's match-case, regular expression and whole-word options, with the count.
struct SearchOptionsRow: View {
    @Bindable var search: ProjectSearch
    let summary: String

    var body: some View {
        HStack(spacing: Space.s2) {
            SearchOptionToggle(
                label: "Aa", isOn: $search.caseSensitive, help: String(localized: "Match case"))
            SearchOptionToggle(
                label: ".*", isOn: $search.regex, help: String(localized: "Regular expression"))
            SearchOptionToggle(
                label: "W", isOn: $search.wholeWord, help: String(localized: "Whole words"))
            Spacer()
            Text(summary)
                .bedrockType(.caption)
                .foregroundStyle(search.isPatternInvalid ? Colors.dangerText : Colors.textMuted)
        }
    }
}
