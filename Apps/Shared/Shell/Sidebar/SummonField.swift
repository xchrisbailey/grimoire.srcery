import Bedrock
import GrimoireCore
import GrimoireIntelligence
import GrimoireShell
import SwiftUI

/// Looks like a search field, as in the brand mockup; opens Open Quickly. "Ask your project"
/// sits beside it rather than over it, so VoiceOver reaches both.
struct SummonField: View {
    let window: WindowState

    var body: some View {
        HStack(spacing: Space.s1) {
            Button(action: showPalette) {
                HStack(spacing: Space.s2) {
                    Image(systemName: "magnifyingglass")
                        .accessibilityHidden(true)
                    Text(Phrase.openPage.text(in: window.wording))
                    Spacer()
                    Text(verbatim: "⌘P").bedrockType(.caption)
                }
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
                .padding(.horizontal, Space.s3)
                .padding(.vertical, Space.s1)
                .background(Colors.bgSubtle, in: .rect(cornerRadius: Radius.sm))
                .overlay { RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Colors.border) }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(Text("Open a page by name (⌘P)"))
            if IntelligenceService.shared.isAvailable(for: window.project) {
                Button(action: showAsk) {
                    Label("Ask your project", systemImage: "sparkles")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Colors.primary)
                }
                .buttonStyle(.plain)
                .help(Text("Ask your project (⇧⌘A)"))
            }
        }
        .padding(.horizontal, Space.s3)
        .padding(.bottom, Space.s2)
    }

    private func showPalette() {
        window.showPalette(.summon)
    }

    private func showAsk() {
        window.showAsk()
    }
}
