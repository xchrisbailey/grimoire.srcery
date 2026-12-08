import GrimoireCore
import GrimoireEditor
import UIKit

/// Read-only TextKit 2 markdown text view for iPhone, styled with `MarkdownStyler` and
/// `MarkdownLayoutFragment` while preserving scroll position across folds and reloads.
@MainActor
final class ReadOnlyMarkdownTextView: UITextView, NSTextLayoutManagerDelegate {
    private let styler = MarkdownStyler()
    private var index = BlockIndex(text: "")
    private var baseTheme = EditorTheme()
    private var loadedText: String?
    private var loadedFileURL: URL?
    private var loadedMode: EditorMode?
    private var loadedIsDark: Bool?
    private var loadedCategory: UIContentSizeCategory?

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        isEditable = false
        isSelectable = true
        backgroundColor = .clear
        adjustsFontForContentSizeCategory = true
        alwaysBounceVertical = true
        textContainer.widthTracksTextView = true
        textLayoutManager?.delegate = self
        styler.onImageLoaded = { [weak self] _ in self?.restyleBlocks(where: { $0.kind == .image }) }
        styler.onCodeHighlighted = { [weak self] key in self?.restyleCode(key) }
        let traits: [UITrait] = [UITraitUserInterfaceStyle.self, UITraitPreferredContentSizeCategory.self]
        registerForTraitChanges(traits) { (view: ReadOnlyMarkdownTextView, _) in
            view.refreshForTraitChange()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateInsets()
    }

    /// Loads or restyles markdown only when inputs change, keeping the reading position
    /// intact across width changes such as folding and unfolding.
    func load(text: String, fileURL: URL?, mode: EditorMode, theme: EditorTheme) {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let category = traitCollection.preferredContentSizeCategory
        if loadedText == text,
            loadedFileURL == fileURL,
            loadedMode == mode,
            baseTheme == theme,
            loadedIsDark == isDark,
            loadedCategory == category
        {
            return
        }

        let isNewFile = loadedFileURL != fileURL
        let textChanged = loadedText != text || isNewFile

        baseTheme = theme
        loadedText = text
        loadedFileURL = fileURL
        loadedMode = mode
        loadedIsDark = isDark
        loadedCategory = category

        var resolved = Self.scaledTheme(theme, for: traitCollection)
        resolved.isDark = isDark
        styler.theme = resolved
        styler.baseURL = fileURL?.deletingLastPathComponent()
        styler.mode = mode
        updateInsets()

        let flavor = fileURL.flatMap { DocumentFlavor(pathExtension: $0.pathExtension) } ?? .markdown
        if textChanged {
            self.text = text
            index = BlockIndex(text: text, flavor: flavor)
            if isNewFile {
                setContentOffset(CGPoint(x: 0, y: -adjustedContentInset.top), animated: false)
            }
        }
        styleAll()
    }

    /// Scales the editor's Core Text font sizes with the system Dynamic Type category.
    static func scaledTheme(_ theme: EditorTheme, for traits: UITraitCollection) -> EditorTheme {
        let metrics = UIFontMetrics(forTextStyle: .body)
        var scaled = theme
        scaled.bodySize = metrics.scaledValue(for: theme.bodySize, compatibleWith: traits).rounded()
        scaled.codeSize = metrics.scaledValue(for: theme.codeSize, compatibleWith: traits).rounded()
        return scaled
    }

    private func refreshForTraitChange() {
        guard let text = loadedText, let mode = loadedMode else { return }
        load(text: text, fileURL: loadedFileURL, mode: mode, theme: baseTheme)
    }

    private func updateInsets() {
        let padding = textContainer.lineFragmentPadding
        let horizontal = max(16, (bounds.width - styler.theme.maxLineWidth - padding * 2) / 2).rounded(.down)
        let inset = UIEdgeInsets(top: 16, left: horizontal, bottom: 48, right: horizontal)
        if textContainerInset != inset {
            textContainerInset = inset
        }
    }

    private func styleAll() {
        textStorage.beginEditing()
        styler.styleAll(textStorage, index: index, revealing: nil)
        textStorage.endEditing()
    }

    private func restyleBlocks(where predicate: (Block) -> Bool) {
        textStorage.beginEditing()
        for (position, block) in index.blocks.enumerated() where predicate(block) {
            styler.style(textStorage, index: index, blocks: position..<(position + 1), revealing: nil)
        }
        textStorage.endEditing()
    }

    private func restyleCode(_ key: CodeKey) {
        textStorage.beginEditing()
        for (position, block) in index.blocks.enumerated() {
            guard case .codeBlock(let language?) = block.kind, language.lowercased() == key.language else { continue }
            styler.style(textStorage, index: index, blocks: position..<(position + 1), revealing: nil)
        }
        textStorage.endEditing()
    }

    nonisolated func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager,
        textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        let theme = MainActor.assumeIsolated { styler.theme }
        return MarkdownLayoutFragment.make(for: textElement, theme: theme)
    }
}
