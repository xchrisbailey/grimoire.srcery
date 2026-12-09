#if os(iOS)
import UIKit
import UniformTypeIdentifiers

/// The iOS editor's TextKit 2 text view: centered column of readable width, placeholder,
/// Dynamic Type trait tracking, system find, link/task taps, and pasteboard hooks.
/// Never accesses `layoutManager` (which triggers TextKit 1 fallback on `UITextView`).
@MainActor
public final class MarkdownTextView: UITextView {
    var onWindowAttached: (() -> Void)?
    var onOpenLink: ((String) -> Void)?
    var onToggleTask: ((Int) -> Void)?
    var onPaste: (() -> Bool)?
    var onAppearanceChange: ((Bool) -> Void)?
    var onContentSizeCategoryChange: (() -> Void)?
    var onLayoutSubviews: (() -> Void)?

    var onShouldChangeText: ((NSRange, String?) -> Bool)?
    var onDidChangeText: (() -> Void)?
    var keyCommandBindings = KeyCommandBindings()
    var editorUndoManager: UndoManager?

    var maxLineWidth: CGFloat = 680 {
        didSet {
            if maxLineWidth != oldValue { updateInsets() }
        }
    }

    var verticalInset: CGFloat = 16 {
        didSet {
            if verticalInset != oldValue { updateInsets() }
        }
    }

    /// Extra room below the text so typewriter scrolling can center the last line.
    public var bottomOverscroll: CGFloat = 0 {
        didSet {
            if bottomOverscroll != oldValue { updateInsets() }
        }
    }

    var caretLineColor: UIColor? {
        didSet { setNeedsDisplay() }
    }

    var placeholder: String? {
        didSet {
            placeholderLabel.text = placeholder
            updatePlaceholderVisibility()
        }
    }

    var placeholderAttributes: [NSAttributedString.Key: Any] = [:] {
        didSet {
            if let font = placeholderAttributes[.font] as? UIFont {
                placeholderLabel.font = font
            }
            if let color = placeholderAttributes[.foregroundColor] as? UIColor {
                placeholderLabel.textColor = color
            }
            layoutPlaceholder()
        }
    }

    private let placeholderLabel = UILabel()
    lazy var tapRecognizer: UITapGestureRecognizer = {
        let recognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        recognizer.delegate = self
        recognizer.cancelsTouchesInView = true
        return recognizer
    }()

    public override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        configure()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        isEditable = true
        isSelectable = true
        backgroundColor = .clear
        adjustsFontForContentSizeCategory = true
        alwaysBounceVertical = true
        keyboardDismissMode = .interactive
        isFindInteractionEnabled = true
        dataDetectorTypes = []
        textContainer.widthTracksTextView = true

        placeholderLabel.numberOfLines = 0
        placeholderLabel.isUserInteractionEnabled = false
        placeholderLabel.isHidden = true
        addSubview(placeholderLabel)
        addGestureRecognizer(tapRecognizer)
        updateInsets()

        let traits: [UITrait] = [UITraitUserInterfaceStyle.self, UITraitPreferredContentSizeCategory.self]
        registerForTraitChanges(traits) { (view: MarkdownTextView, previous: UITraitCollection) in
            if view.traitCollection.userInterfaceStyle != previous.userInterfaceStyle {
                view.onAppearanceChange?(view.isDarkAppearance)
            }
            if view.traitCollection.preferredContentSizeCategory != previous.preferredContentSizeCategory {
                view.onContentSizeCategoryChange?()
            }
        }
    }

    var isDarkAppearance: Bool {
        traitCollection.userInterfaceStyle == .dark
    }

    public override var undoManager: UndoManager? {
        editorUndoManager ?? super.undoManager
    }

    public override var text: String! {
        didSet {
            updatePlaceholderVisibility()
            if caretLineColor != nil { setNeedsDisplay() }
        }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { onWindowAttached?() }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        updateInsets()
        layoutPlaceholder()
        onLayoutSubviews?()
    }

    public override func draw(_ rect: CGRect) {
        if let caretLineColor, selectedRange.length == 0, let line = lineFrame(forCharacterAt: selectedRange.location) {
            let padding = textContainer.lineFragmentPadding
            let highlight = CGRect(
                x: textContainerInset.left + padding - 6,
                y: line.minY,
                width: max(0, bounds.width - textContainerInset.left - textContainerInset.right - padding * 2 + 12),
                height: line.height)
            caretLineColor.setFill()
            UIRectFill(highlight)
        }
        super.draw(rect)
    }

    public override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if let allowed = canPerformKeyCommandAction(action) {
            return allowed
        }
        if action == #selector(paste(_:)), isEditable {
            let board = UIPasteboard.general
            if board.hasStrings || board.hasURLs || board.contains(pasteboardTypes: [UTType.html.identifier]) {
                return true
            }
        }
        return super.canPerformAction(action, withSender: sender)
    }

    public override func paste(_ sender: Any?) {
        if onPaste?() == true { return }
        super.paste(sender)
    }

    public override func scrollRangeToVisible(_ range: NSRange) {
        let rect =
            range.length > 0
            ? boundingRect(forCharacterRange: range)
            : (lineFrame(forCharacterAt: range.location) ?? .zero)
        let visibleHeight = viewportSize.height
        guard !rect.isNull, rect.height > 0, visibleHeight > 0 else {
            super.scrollRangeToVisible(range)
            return
        }
        let visibleTop = scrollOffset.y
        if rect.minY < visibleTop || rect.maxY > visibleTop + visibleHeight {
            let maxY = max(0, max(documentSize.height, rect.maxY + textContainerInset.bottom) - visibleHeight)
            let targetY = min(max(0, rect.midY - visibleHeight / 2), maxY)
            scrollOffset = CGPoint(x: scrollOffset.x, y: targetY)
        }
    }

    func updateInsets() {
        let padding = textContainer.lineFragmentPadding
        let horizontal = max(16, (bounds.width - maxLineWidth - padding * 2) / 2).rounded(.down)
        let inset = UIEdgeInsets(top: verticalInset, left: horizontal, bottom: 48 + bottomOverscroll, right: horizontal)
        if textContainerInset != inset {
            textContainerInset = inset
        }
        layoutPlaceholder()
    }

    func updatePlaceholderVisibility() {
        placeholderLabel.isHidden = !text.isEmpty || (placeholder?.isEmpty ?? true)
    }

    private func layoutPlaceholder() {
        let padding = textContainer.lineFragmentPadding
        let x = textContainerInset.left + padding
        let width = max(0, bounds.width - x - textContainerInset.right - padding)
        let size = placeholderLabel.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        placeholderLabel.frame = CGRect(x: x, y: textContainerInset.top, width: width, height: size.height)
    }

    func updateSelectionDisplay() {
        if caretLineColor != nil { setNeedsDisplay() }
    }
}
#endif
