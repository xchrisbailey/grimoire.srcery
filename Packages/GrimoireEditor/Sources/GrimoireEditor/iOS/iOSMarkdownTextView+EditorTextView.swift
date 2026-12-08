#if os(iOS)
import UIKit

extension MarkdownTextView: EditorTextView {
    public var editorText: String {
        get { text ?? "" }
        set {
            text = newValue
            selectedRange = NSRange(location: 0, length: 0)
            updatePlaceholderVisibility()
        }
    }

    public var editorSelection: NSRange {
        get { selectedRange }
        set {
            selectedRange = clampedRange(newValue)
            updateSelectionDisplay()
        }
    }

    public var editorSelectedRanges: [NSRange] {
        get { [selectedRange] }
        set {
            if let first = newValue.first {
                editorSelection = first
            }
        }
    }

    public var isComposingText: Bool {
        markedTextRange != nil
    }

    public var isAttachedToWindow: Bool {
        window != nil
    }

    public var scrollOffset: CGPoint {
        get {
            CGPoint(x: contentOffset.x + adjustedContentInset.left, y: contentOffset.y + adjustedContentInset.top)
        }
        set {
            setContentOffset(
                CGPoint(x: newValue.x - adjustedContentInset.left, y: newValue.y - adjustedContentInset.top),
                animated: false)
        }
    }

    public var viewportSize: CGSize {
        let inset = adjustedContentInset
        return CGSize(
            width: max(0, bounds.width - inset.left - inset.right),
            height: max(0, bounds.height - inset.top - inset.bottom))
    }

    public var documentSize: CGSize {
        let layoutHeight =
            (textLayoutManager?.usageBoundsForTextContainer.height ?? 0)
            + textContainerInset.top + textContainerInset.bottom
        return CGSize(width: max(bounds.width, contentSize.width), height: max(contentSize.height, layoutHeight))
    }

    public var textContentStorage: PlatformTextContentStorage? {
        textLayoutManager?.textContentManager as? NSTextContentStorage
    }

    public var editorStorage: NSMutableAttributedString? {
        textStorage
    }

    public func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool {
        onShouldChangeText?(range, replacementString) ?? true
    }

    public func replaceStorageCharacters(in range: NSRange, with replacement: String) {
        let clamped = clampedRange(range)
        let previousText = (textStorage.string as NSString).substring(with: clamped)
        let replacementRange = NSRange(location: clamped.location, length: replacement.utf16.count)
        if let undoManager, undoManager.isUndoRegistrationEnabled {
            let previousSelection = selectedRange
            undoManager.registerUndo(withTarget: self) { target in
                target.performUndoReplace(
                    range: replacementRange, with: previousText, restoringSelection: previousSelection)
            }
        }
        textStorage.replaceCharacters(in: clamped, with: replacement)
        updatePlaceholderVisibility()
        if caretLineColor != nil { setNeedsDisplay() }
    }

    private func performUndoReplace(
        range: NSRange, with replacement: String, restoringSelection selection: NSRange
    ) {
        replaceStorageCharacters(in: range, with: replacement)
        editorSelection = selection
        didChangeText()
    }

    public func didChangeText() {
        updatePlaceholderVisibility()
        onDidChangeText?()
    }

    public func breakUndoCoalescing() {
        guard let undoManager, undoManager.groupingLevel > 0 else { return }
        undoManager.endUndoGrouping()
        undoManager.beginUndoGrouping()
    }

    public func focusEditor() {
        becomeFirstResponder()
    }

    public func showFindIndicator(for range: NSRange) {}

    public func boundingRect(forCharacterRange range: NSRange) -> CGRect {
        guard let layoutManager = textLayoutManager, let storage = textContentStorage else { return .zero }
        let clamped = clampedRange(range)
        guard let start = storage.location(storage.documentRange.location, offsetBy: clamped.location) else {
            return .zero
        }
        let end = storage.location(start, offsetBy: clamped.length) ?? start
        guard let textRange = NSTextRange(location: start, end: end) else { return .zero }
        layoutManager.ensureLayout(for: textRange)
        var union: CGRect = .null
        layoutManager.enumerateTextSegments(in: textRange, type: .standard, options: []) { _, frame, _, _ in
            union = union.union(frame)
            return true
        }
        guard !union.isNull else {
            return lineFrame(forCharacterAt: clamped.location) ?? .zero
        }
        return union.offsetBy(dx: textContainerInset.left, dy: textContainerInset.top)
    }

    public func lineFrame(forCharacterAt offset: Int) -> CGRect? {
        guard let layoutManager = textLayoutManager, let storage = textContentStorage else { return nil }
        let clamped = min(max(0, offset), textStorage.length)
        guard let location = storage.location(storage.documentRange.location, offsetBy: clamped) else {
            return nil
        }
        let textRange = NSTextRange(location: location)
        layoutManager.ensureLayout(for: textRange)
        if let fragment = layoutManager.textLayoutFragment(for: location) {
            return fragment.layoutFragmentFrame.offsetBy(dx: textContainerInset.left, dy: textContainerInset.top)
        }
        var caretSegment: CGRect?
        layoutManager.enumerateTextSegments(in: textRange, type: .standard, options: []) { _, frame, _, _ in
            caretSegment = frame
            return false
        }
        return caretSegment?.offsetBy(dx: textContainerInset.left, dy: textContainerInset.top)
    }

    public func setRenderingAttribute(_ key: NSAttributedString.Key, value: Any?, for ranges: [NSRange]) {
        guard let layoutManager = textLayoutManager, let storage = textContentStorage else { return }
        let documentRange = storage.documentRange
        layoutManager.removeRenderingAttribute(key, for: documentRange)
        guard let value else { return }
        for range in ranges where range.length > 0 {
            guard let start = storage.location(documentRange.location, offsetBy: range.location),
                let end = storage.location(start, offsetBy: range.length),
                let textRange = NSTextRange(location: start, end: end)
            else { continue }
            layoutManager.addRenderingAttribute(key, value: value, for: textRange)
        }
    }

    private func clampedRange(_ range: NSRange) -> NSRange {
        let length = textStorage.length
        let location = min(max(0, range.location), length)
        let count = min(max(0, range.length), length - location)
        return NSRange(location: location, length: count)
    }
}
#endif
