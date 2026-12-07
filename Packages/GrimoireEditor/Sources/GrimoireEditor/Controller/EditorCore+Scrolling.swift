import CoreGraphics
import Foundation

/// Keeping the caret's line in view: where it sits on screen when the mode changes, and in
/// the middle of the view for typewriter scrolling.
extension EditorCore {
    /// Scrolls so the caret's line sits in the middle of the view, for typewriter scrolling.
    public func centerCaret() {
        guard typewriterScrolling, let frame = caretLineFrame() else { return }
        let viewportHeight = textView.viewportSize.height
        textView.bottomOverscroll = viewportHeight / 2
        let maxY = max(0, textView.documentSize.height - viewportHeight)
        let origin = textView.scrollOffset
        textView.scrollOffset = CGPoint(x: origin.x, y: min(max(0, frame.midY - viewportHeight / 2), maxY))
    }

    /// How far the caret's line sits below the top of the visible area.
    public func caretScreenOffset() -> CGFloat? {
        guard let frame = caretLineFrame() else { return nil }
        return frame.minY - textView.scrollOffset.y
    }

    public func restoreCaretScreenOffset(_ offset: CGFloat) {
        guard let frame = caretLineFrame() else { return }
        let maxY = max(0, textView.documentSize.height - textView.viewportSize.height)
        let origin = textView.scrollOffset
        textView.scrollOffset = CGPoint(x: origin.x, y: min(max(0, frame.minY - offset), maxY))
    }

    /// The caret line's layout fragment, in the text view's coordinates.
    public func caretLineFrame() -> CGRect? {
        textView.lineFrame(forCharacterAt: textView.editorSelection.location)
    }
}
