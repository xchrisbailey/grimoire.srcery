#if os(iOS)
import GrimoireCore
import UIKit

/// Drives an iOS `MarkdownTextView` through the shared `EditorCore`: Dynamic Type scaling,
/// TextKit 2 incremental styling, auto-pairing, pasteboard conversion, find, and checking.
@MainActor
public final class EditorController: NSObject {
    public let textView: MarkdownTextView
    public let core: EditorCore
    public internal(set) var index: BlockIndex {
        get { core.index }
        set { core.index = newValue }
    }
    public var styler: MarkdownStyler { core.styler }

    private var baseTheme: EditorTheme
    private var lastLoadedCategory: UIContentSizeCategory?
    let accessory: EditorAccessoryHost
    let undoObservers = UndoObserverBag()

    public var onTextChange: ((String) -> Void)? {
        get { core.onTextChange }
        set { core.onTextChange = newValue }
    }

    public var onOpenLink: ((String) -> Void)?
    public var onBeforeLargeEdit: ((Version.Reason) -> Void)? {
        get { core.onBeforeLargeEdit }
        set { core.onBeforeLargeEdit = newValue }
    }

    public var fileURL: URL? {
        get { core.fileURL }
        set { core.fileURL = newValue }
    }

    public weak var proxy: EditorProxy? {
        get { core.proxy }
        set { core.proxy = newValue }
    }

    /// Whether Apple Intelligence commands and Writing Tools are offered in this editor.
    public var intelligenceEnabled: Bool {
        get { core.intelligenceEnabled }
        set {
            guard newValue != core.intelligenceEnabled else { return }
            core.intelligenceEnabled = newValue
            applyWritingToolsBehavior()
        }
    }

    /// Plain explanation shown in the block menu when Apple Intelligence isn't available.
    public var intelligenceUnavailableMessage: String? {
        get { core.intelligenceUnavailableMessage }
        set { core.intelligenceUnavailableMessage = newValue }
    }

    /// Runs an AI command the editor planned.
    public var onIntelligence: ((IntelligenceCast) -> Void)? {
        get { core.onIntelligence }
        set { core.onIntelligence = newValue }
    }

    public var revealsAllMarkers: Bool {
        get { core.revealsAllMarkers }
        set { core.revealsAllMarkers = newValue }
    }

    public var autoPairs: Bool {
        get { core.autoPairs }
        set { core.autoPairs = newValue }
    }

    public var wording: Wording {
        get { core.wording }
        set {
            core.wording = newValue
            accessory.updateWording(newValue)
        }
    }

    public var indentsWithTabs = false

    public var typewriterScrolling: Bool {
        get { core.typewriterScrolling }
        set { core.typewriterScrolling = newValue }
    }

    public var textChecking: TextChecking = .spellingOnly {
        didSet {
            guard textChecking != oldValue else { return }
            applyTextChecking()
        }
    }

    var lastText: String {
        get { core.lastText }
        set { core.lastText = newValue }
    }

    var isLoading: Bool {
        get { core.isLoading }
        set { core.isLoading = newValue }
    }

    public var text: String { core.text }

    public var theme: EditorTheme {
        get { baseTheme }
        set {
            guard newValue != baseTheme else { return }
            baseTheme = newValue
            applyResolvedTheme()
        }
    }

    public var mode: EditorMode {
        get { core.mode }
        set {
            guard newValue != core.mode else { return }
            let anchor = core.caretScreenOffset()
            textView.caretLineColor = newValue == .raw ? styler.theme.lineHighlight : nil
            core.mode = newValue
            if let anchor { core.restoreCaretScreenOffset(anchor) }
        }
    }

    public init(theme: EditorTheme = EditorTheme()) {
        self.baseTheme = theme
        let textView = MarkdownTextView(frame: .zero, textContainer: nil)
        let scaled = Self.scaledTheme(theme, for: textView.traitCollection)
        self.textView = textView
        let core = EditorCore(textView: textView, theme: scaled)
        self.core = core
        var dispatch: ((EditorAccessoryAction) -> Void)?
        self.accessory = EditorAccessoryHost(blockMenu: core.blockMenu) { action in
            dispatch?(action)
        }
        super.init()

        dispatch = { [weak self] action in
            self?.handleAccessoryAction(action)
        }
        lastLoadedCategory = textView.traitCollection.preferredContentSizeCategory
        styler.theme.isDark = textView.isDarkAppearance
        configureTextView()
        configureAccessory()
        applyChrome(styler.theme)
        applyTextChecking()
        applyWritingToolsBehavior()
    }

    private func configureTextView() {
        textView.editorUndoManager = core.undoManager
        textView.delegate = self
        textView.textStorage.delegate = self
        textView.textLayoutManager?.delegate = self

        textView.onShouldChangeText = { [weak self] range, replacement in
            self?.core.shouldChangeText(in: range, replacementString: replacement) ?? true
        }
        textView.onDidChangeText = { [weak self] in
            self?.core.didChangeText()
        }
        textView.isStreamingActive = { [weak self] in
            self?.core.isStreaming ?? false
        }
        textView.onStreamingEscape = { [weak self] in
            self?.handleStreamingEscape() ?? false
        }
        textView.onStreamingConfirm = { [weak self] in
            self?.handleStreamingConfirm() ?? false
        }
        textView.onToggleTask = { [weak self] offset in
            self?.core.toggleTask(at: offset)
        }
        textView.onOpenLink = { [weak self] link in
            self?.onOpenLink?(link)
        }
        textView.onPaste = { [weak self] in
            self?.paste(from: .general) ?? false
        }
        textView.onAppearanceChange = { [weak self] isDark in
            self?.appearanceChanged(isDark: isDark)
        }
        textView.onContentSizeCategoryChange = { [weak self] in
            self?.contentSizeCategoryChanged()
        }
        textView.onLayoutSubviews = { [weak self] in
            guard let self, self.core.typewriterScrolling else { return }
            let expected = self.textView.viewportSize.height / 2
            if abs(self.textView.bottomOverscroll - expected) > 1 {
                self.textView.bottomOverscroll = expected
            }
        }

        core.onShowFind = { [weak self] replace, query in
            guard let self, let find = self.textView.findInteraction else { return }
            if !query.isEmpty { find.searchText = query }
            find.presentFindNavigator(showingReplace: replace)
        }
        core.onHideFind = { [weak self] in
            self?.textView.findInteraction?.dismissFindNavigator()
        }
        core.onFindNavigate = { [weak self] backward in
            guard let find = self?.textView.findInteraction else { return }
            if backward { find.findPrevious() } else { find.findNext() }
        }
    }

    /// Scales the editor's Core Text font sizes with the system Dynamic Type category.
    public static func scaledTheme(_ theme: EditorTheme, for traits: UITraitCollection) -> EditorTheme {
        let metrics = UIFontMetrics(forTextStyle: .body)
        var scaled = theme
        scaled.bodySize = metrics.scaledValue(for: theme.bodySize, compatibleWith: traits).rounded()
        scaled.codeSize = metrics.scaledValue(for: theme.codeSize, compatibleWith: traits).rounded()
        return scaled
    }

    private func applyResolvedTheme() {
        var resolved = Self.scaledTheme(baseTheme, for: textView.traitCollection)
        resolved.isDark = textView.isDarkAppearance
        lastLoadedCategory = textView.traitCollection.preferredContentSizeCategory
        applyChrome(resolved)
        core.theme = resolved
    }

    private func applyChrome(_ theme: EditorTheme) {
        textView.tintColor = theme.insertionPoint
        textView.typingAttributes = [.font: theme.body, .foregroundColor: theme.ink]
        textView.maxLineWidth = theme.maxLineWidth
        textView.placeholderAttributes = [.font: theme.body, .foregroundColor: theme.faint]
        textView.caretLineColor = mode == .raw ? theme.lineHighlight : nil
    }

    private func appearanceChanged(isDark: Bool) {
        guard styler.theme.isDark != isDark else { return }
        styler.theme.isDark = isDark
        restyleAll()
    }

    private func contentSizeCategoryChanged() {
        let category = textView.traitCollection.preferredContentSizeCategory
        guard category != lastLoadedCategory else { return }
        applyResolvedTheme()
        accessory.updateHeight(for: textView)
    }

    private func applyTextChecking() {
        textView.spellCheckingType = textChecking.spelling ? .yes : .no
        textView.grammarCheckingType = textChecking.grammar ? .yes : .no
        textView.autocorrectionType = textChecking.correction ? .yes : .no
        textView.smartQuotesType = textChecking.smartQuotes ? .yes : .no
        textView.smartDashesType = textChecking.smartDashes ? .yes : .no
        core.smartQuotesEnabled = textChecking.smartQuotes
        if textView.isFirstResponder {
            textView.reloadInputViews()
        }
    }

    private func applyWritingToolsBehavior() {
        textView.writingToolsBehavior = intelligenceEnabled ? .complete : .none
    }

    public func load(_ text: String, flavor: DocumentFlavor) {
        textView.caretLineColor = mode == .raw ? styler.theme.lineHighlight : nil
        core.load(text, flavor: flavor)
        textView.updatePlaceholderVisibility()
        syncUndoState()
    }

    public func replaceText(_ text: String, flavor: DocumentFlavor) {
        core.replaceText(text, flavor: flavor)
        textView.updatePlaceholderVisibility()
        syncUndoState()
    }

    public func restyleAll() {
        core.restyleAll()
    }
}

// MARK: - Delegates

extension EditorController: NSTextStorageDelegate {
    public nonisolated func textStorage(
        _ textStorage: NSTextStorage,
        didProcessEditing editedMask: NSTextStorage.EditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters) else { return }
        MainActor.assumeIsolated {
            core.didProcessEditing(editedRange: editedRange, changeInLength: delta)
        }
    }
}

extension EditorController: UITextViewDelegate {
    public func textView(
        _ textView: UITextView,
        shouldChangeTextInRanges ranges: [NSValue],
        replacementText text: String
    ) -> Bool {
        guard ranges.count == 1, let range = ranges.first?.rangeValue else { return true }
        if core.isWritingToolsActive || self.textView.isWritingToolsActive {
            return core.shouldChangeText(in: range, replacementString: text)
        }
        if !core.isApplying, core.isStreaming {
            if text == "\n" {
                _ = handleStreamingConfirm()
                return false
            }
            if core.handleStreamingKey(.other) {
                return false
            }
            syncUndoState()
        }
        if !core.isApplying, !self.textView.isComposingText,
            handleKeyboardEdit(in: range, replacementText: text)
        {
            return false
        }
        return core.shouldChangeText(in: range, replacementString: text)
    }

    private func handleKeyboardEdit(in range: NSRange, replacementText text: String) -> Bool {
        if text.isEmpty { return handleBackspace(in: range) }
        if text == "\n" { return handleNewline() }
        if text == "\t" { return handleTab() }
        return core.handlePairing(text)
    }

    private func handleBackspace(in range: NSRange) -> Bool {
        let selection = textView.editorSelection
        guard selection.length == 0, NSMaxRange(range) == selection.location else { return false }
        if core.blockMenuSession == nil, core.deletePair() { return true }
        guard mode == .preview, let edit = core.editing.backspace() else { return false }
        core.apply(edit)
        return true
    }

    private func handleNewline() -> Bool {
        if mode == .raw {
            guard let block = core.editing.currentBlock, index.blocks[block].kind.isListItem,
                let edit = core.editing.newline()
            else { return false }
            core.apply(edit)
            return true
        }
        if core.editing.tableCell != nil, core.handleTableCommand(.newline(soft: false)) { return true }
        guard let edit = core.editing.newline() else { return false }
        core.apply(edit)
        return true
    }

    private func handleTab() -> Bool {
        guard mode == .preview else { return insertSoftTab() }
        if core.editing.tableCell != nil, core.handleTableCommand(.nextCell) { return true }
        if let edit = core.editing.indent(outdent: false) {
            core.apply(edit)
            return true
        }
        return insertSoftTab()
    }

    public func textViewDidChange(_ textView: UITextView) {
        self.textView.updatePlaceholderVisibility()
        core.didChangeText()
        syncUndoState()
    }

    public func textViewDidBeginEditing(_ textView: UITextView) {
        core.isEditing = true
    }

    public func textViewDidEndEditing(_ textView: UITextView) {
        core.isEditing = false
    }

    public func textViewDidChangeSelection(_ textView: UITextView) {
        guard !isLoading else { return }
        core.keepStreamedTextIfFinished()
        self.textView.updateSelectionDisplay()
        core.didChangeSelection()
    }

    public func textViewWritingToolsWillBegin(_ textView: UITextView) {
        core.closeBlockMenu()
        core.keepStreamedTextIfFinished()
        core.isWritingToolsActive = true
        core.onBeforeLargeEdit?(.intelligence)
    }

    public func textViewWritingToolsDidEnd(_ textView: UITextView) {
        core.isWritingToolsActive = false
        self.textView.updatePlaceholderVisibility()
        core.restyleAll()
        core.didChangeText()
        syncUndoState()
    }

    public func textView(
        _ textView: UITextView,
        editMenuForTextIn range: NSRange,
        suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        buildEditMenu(for: range, suggestedActions: suggestedActions)
    }
}

extension EditorController: NSTextLayoutManagerDelegate {
    public nonisolated func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager,
        textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        let theme = MainActor.assumeIsolated { styler.theme }
        return MarkdownLayoutFragment.make(for: textElement, theme: theme)
    }
}
#endif
