import Foundation
import GrimoireCore

/// The AI selection and image actions: the editor works out what each reads and where
/// its result goes, and the app runs the model and streams the result back in.
extension EditorCore {
    /// Runs a selection action: `rewrite`, `shorten`, `expand` or `explain`.
    public func runIntelligenceAction(_ action: String) {
        guard
            let plan = IntelligencePlanner(text: textView.editorText, index: index)
                .plan(action: action, selection: textView.editorSelection)
        else {
            onBeep?()
            return
        }
        onIntelligence?(plan)
    }

    /// The Apple Intelligence actions that make sense for the current selection.
    public func intelligenceMenuItems() -> [EditorMenuItem] {
        guard intelligenceEnabled else { return [] }
        let selection = textView.editorSelection
        var items: [EditorMenuItem] = []
        if selection.length > 0 {
            let actions = [
                ("rewrite", String(localized: "Rewrite")), ("shorten", String(localized: "Shorten")),
                ("expand", String(localized: "Expand")),
            ]
            for (id, title) in actions {
                items.append(.action(title: title) { [weak self] in self?.runIntelligenceAction(id) })
            }
        }
        if let position = index.blockIndex(at: selection.location), case .codeBlock = index.blocks[position].kind {
            items.append(
                .action(title: String(localized: "Explain Code")) { [weak self] in
                    self?.runIntelligenceAction("explain")
                })
        }
        return items
    }

    /// Describe Image and Image to Markdown, for the image at `offset`.
    public func imageMenuItems(at offset: Int) -> [EditorMenuItem] {
        guard intelligenceEnabled, imageLink(at: offset) != nil else { return [] }
        return [
            .action(title: String(localized: "Describe Image")) { [weak self] in
                self?.runImageAction("describe", at: offset)
            },
            .action(title: String(localized: "Image to Markdown…")) { [weak self] in
                self?.runImageAction("transcribe", at: offset)
            },
        ]
    }
}
