#if os(macOS)
import AppKit

extension MarkdownTextView: EditorTextView {
    public var editorText: String {
        get { string }
        set { string = newValue }
    }

    public var editorSelection: NSRange {
        get { selectedRange() }
        set { setSelectedRange(newValue) }
    }

    public var editorSelectedRanges: [NSRange] {
        get { selectedRanges.map(\.rangeValue) }
        set { selectedRanges = newValue.map { NSValue(range: $0) } }
    }

    public var isComposingText: Bool { hasMarkedText() }
    public var isAttachedToWindow: Bool { window != nil }

    public var scrollOffset: CGPoint {
        get { enclosingScrollView?.contentView.bounds.origin ?? .zero }
        set {
            guard let scrollView = enclosingScrollView else { return }
            let clip = scrollView.contentView
            clip.scroll(to: newValue)
            scrollView.reflectScrolledClipView(clip)
        }
    }

    public var viewportSize: CGSize {
        enclosingScrollView?.contentView.bounds.size ?? bounds.size
    }

    public var documentSize: CGSize {
        frame.size
    }

    public var editorStorage: NSMutableAttributedString? {
        textStorage
    }

    public func replaceStorageCharacters(in range: NSRange, with replacement: String) {
        textStorage?.replaceCharacters(in: range, with: replacement)
    }

    public func focusEditor() {
        window?.makeFirstResponder(self)
    }

    public func boundingRect(forCharacterRange range: NSRange) -> CGRect {
        firstRect(forCharacterRange: range, actualRange: nil)
    }

    public func lineFrame(forCharacterAt offset: Int) -> CGRect? {
        guard let layoutManager = textLayoutManager, let storage = textContentStorage,
            let location = storage.location(storage.documentRange.location, offsetBy: offset)
        else { return nil }
        layoutManager.ensureLayout(for: NSTextRange(location: location))
        guard let fragment = layoutManager.textLayoutFragment(for: location) else { return nil }
        return fragment.layoutFragmentFrame.offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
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
}
#endif
