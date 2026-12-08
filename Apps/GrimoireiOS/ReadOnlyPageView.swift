import Bedrock
import GrimoireCore
import GrimoireEditor
import SwiftUI

/// Displays a page read-only using TextKit 2 (`ReadOnlyMarkdownTextView`) so scroll
/// position and layout survive folding and unfolding.
struct ReadOnlyMarkdownView: View {
    let text: String
    let fileURL: URL?
    let mode: EditorMode
    let theme: EditorTheme
    var placeholder: String?

    var body: some View {
        ReadOnlyMarkdownRepresentable(text: text, fileURL: fileURL, mode: mode, theme: theme)
            .overlay(alignment: .topLeading) {
                if text.isEmpty, let placeholder {
                    Text(placeholder)
                        .bedrockType(.body)
                        .foregroundStyle(Colors.textSubtle)
                        .padding(.horizontal, Space.s5)
                        .padding(.top, Space.s4)
                        .allowsHitTesting(false)
                }
            }
    }
}

#Preview("Read-Only Page (Light)") {
    ReadOnlyMarkdownView(
        text: """
            # Grimoire on iPhone

            > Read-only preview with **Bedrock** tokens.

            - Fold and unfold
            - Keep scroll position
            """,
        fileURL: nil,
        mode: .preview,
        theme: EditorTheme()
    )
    .background(Color.brand(\.page))
    .preferredColorScheme(.light)
}

#Preview("Read-Only Page (Dark)") {
    ReadOnlyMarkdownView(
        text: """
            # Grimoire on iPhone

            > Read-only preview with **Bedrock** tokens.

            - Fold and unfold
            - Keep scroll position
            """,
        fileURL: nil,
        mode: .preview,
        theme: EditorTheme()
    )
    .background(Color.brand(\.page))
    .preferredColorScheme(.dark)
}
