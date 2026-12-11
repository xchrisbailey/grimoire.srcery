import Bedrock
import GrimoireShell
import SwiftUI

/// The markdown read from an image, editable, before it goes in.
struct ImageMarkdownSheet: View {
    let draft: ImageMarkdownDraft
    let window: WindowState
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Text("Image to Markdown").bedrockType(.title3)
            if draft.markdown == nil {
                HStack(spacing: Space.s2) {
                    ProgressView().controlSize(.small)
                    Text("Reading the image…").bedrockType(.callout).foregroundStyle(Colors.textMuted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                TextEditor(text: $text)
                    .bedrockType(.code)
                    .accessibilityLabel(Text("Extracted Markdown"))
                    .scrollContentBackground(.hidden)
                    .padding(Space.s2)
                    .background(Colors.bgSubtle, in: .rect(cornerRadius: Radius.sm))
            }
            HStack {
                Spacer()
                Button("Cancel", action: window.dismissImageMarkdown)
                    .keyboardShortcut(.cancelAction)
                Button("Insert") { window.insertImageMarkdown(text, after: draft.after) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.markdown == nil)
            }
        }
        .padding(Space.s5)
        .frame(
            minWidth: 420, idealWidth: 560, maxWidth: 720,
            minHeight: 280, idealHeight: 420, maxHeight: 640
        )
        .onChange(of: draft.markdown, initial: true) { _, markdown in
            if let markdown { text = markdown }
        }
    }
}
