import CoreGraphics
import Foundation

/// The platform-neutral interface between the shared editor controller and a TextKit 2
/// text view (`NSTextView` on macOS, `UITextView` on iOS, or a fake in tests).
@MainActor
public protocol EditorTextView: AnyObject {
    /// The full document text.
    var editorText: String { get set }
    /// The active selection range in UTF-16 code units.
    var editorSelection: NSRange { get set }
    /// The TextKit 2 layout manager, if backed by a real TextKit 2 stack.
    var textLayoutManager: PlatformTextLayoutManager? { get }
    /// The TextKit 2 content storage, if backed by a real TextKit 2 stack.
    var textContentStorage: PlatformTextContentStorage? { get }
    /// The mutable attributed storage styled by `MarkdownStyler`.
    var editorStorage: NSMutableAttributedString? { get }
    /// The undo manager attached to this text view.
    var undoManager: UndoManager? { get }

    /// Asks whether `range` may change to `replacementString` and prepares undo state.
    func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool
    /// Replaces the UTF-16 `range` in the backing storage with `replacement`.
    func replaceStorageCharacters(in range: NSRange, with replacement: String)
    /// Completes an edit cycle after characters and selection have updated.
    func didChangeText()
    /// Ends the current typing undo group so the next edit becomes its own undo step.
    func breakUndoCoalescing()
    /// Scrolls the view so `range` is visible.
    func scrollRangeToVisible(_ range: NSRange)
    /// Returns the bounding rectangle for `range`, used to anchor floating UI.
    func boundingRect(forCharacterRange range: NSRange) -> CGRect
}
