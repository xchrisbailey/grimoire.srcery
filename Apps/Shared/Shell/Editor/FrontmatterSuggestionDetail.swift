import Bedrock
import GrimoireIntelligence
import GrimoireShell
import SwiftUI

/// The suggestion's title and summary, or the offer's prompt while there is none yet.
struct FrontmatterSuggestionDetail: View {
    let suggestion: FrontmatterSuggestion?
    let prompt: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let suggestion {
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(suggestion.title)
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.text)
                Text(suggestion.summaryLine)
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
        } else {
            Text(prompt)
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
        }
    }
}
