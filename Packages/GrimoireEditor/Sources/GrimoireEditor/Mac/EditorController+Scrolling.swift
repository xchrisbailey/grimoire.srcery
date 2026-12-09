#if os(macOS)
import AppKit

/// Scrolling and typewriter scrolling on macOS: delegates to `EditorCore`.
extension EditorController {
    func centerCaret() {
        core.centerCaret()
    }

    func caretScreenOffset() -> CGFloat? {
        core.caretScreenOffset()
    }

    func restoreCaretScreenOffset(_ offset: CGFloat) {
        core.restoreCaretScreenOffset(offset)
    }

    func caretLineFrame() -> CGRect? {
        core.caretLineFrame()
    }
}
#endif
