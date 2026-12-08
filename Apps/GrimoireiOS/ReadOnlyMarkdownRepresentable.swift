import GrimoireEditor
import SwiftUI

/// Bridges `ReadOnlyMarkdownTextView` into SwiftUI without resetting scroll position on
/// layout or fold transitions.
struct ReadOnlyMarkdownRepresentable: UIViewRepresentable {
    let text: String
    let fileURL: URL?
    let mode: EditorMode
    let theme: EditorTheme

    func makeUIView(context: Context) -> ReadOnlyMarkdownTextView {
        let view = ReadOnlyMarkdownTextView()
        view.load(text: text, fileURL: fileURL, mode: mode, theme: theme)
        return view
    }

    func updateUIView(_ view: ReadOnlyMarkdownTextView, context: Context) {
        view.load(text: text, fileURL: fileURL, mode: mode, theme: theme)
    }
}
