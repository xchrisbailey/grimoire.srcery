import Foundation
import GrimoireCore

/// Focus mode's fade: everything but the caret's paragraph or sentence draws in the
/// marker color.
extension EditorCore {
    /// Fades all but the lit text with a rendering attribute, which changes how text draws
    /// without touching the text storage.
    public func updateDimming() {
        let lit = dimsAroundCaret ? litRangeAroundCaret() : nil
        guard lit != litRange || !dimsAroundCaret else { return }
        litRange = lit
        guard dimsAroundCaret else {
            textView.setRenderingAttribute(.foregroundColor, value: nil, for: [])
            return
        }
        let dim = styler.theme.marker
        let length = (textView.editorText as NSString).length
        var ranges: [NSRange] = []
        if let lit {
            ranges.append(NSRange(location: 0, length: lit.location))
            ranges.append(NSRange(location: NSMaxRange(lit), length: length - NSMaxRange(lit)))
        } else {
            ranges.append(NSRange(location: 0, length: length))
        }
        textView.setRenderingAttribute(.foregroundColor, value: dim, for: ranges)
    }

    /// The caret's block, or in sentence focus the sentence holding the caret. Code,
    /// tables and other blocks without sentences stay lit whole.
    private func litRangeAroundCaret() -> NSRange? {
        let caret = textView.editorSelection.location
        guard let block = index.blockIndex(at: caret) else { return nil }
        let range = NSRange(index.sourceRange(of: block))
        switch index.blocks[block].kind {
        case .paragraph, .listItem, .blockquote, .heading:
            guard focusUnit == .sentence else { return range }
            return Sentences.range(around: caret, in: range, of: textView.editorText) ?? range
        default:
            return range
        }
    }
}
