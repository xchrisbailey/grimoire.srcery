import Bedrock
import GrimoireIntelligence
import SwiftUI

/// The frontmatter offer's buttons, with a spinner while a suggestion is on its way.
struct FrontmatterSuggestionActions: View {
    let suggestion: FrontmatterSuggestion?
    let isWorking: Bool
    let add: (FrontmatterSuggestion) -> Void
    let suggest: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: Space.s2) {
            if let suggestion {
                Button("Add") { add(suggestion) }
                Button("Dismiss", action: dismiss)
            } else {
                if isWorking {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Suggest", action: suggest)
                }
                Button("Not now", action: dismiss)
            }
        }
    }
}
