#if os(macOS)
import AppKit
import GrimoireCore

/// Keeps a `MarkdownTextView` and a `BlockIndex` in step: every edit updates the index
/// for the blocks around it and restyles just those, and moving the caret reveals the
/// markers of the block it lands in.
@MainActor
public final class EditorController: NSObject {
    public let textView: MarkdownTextView
    public let scrollView: NSScrollView
    public let core: EditorCore
    public internal(set) var index: BlockIndex {
        get { core.index }
        set { core.index = newValue }
    }
    public var styler: MarkdownStyler { core.styler }

    /// Called after the user changes the text.
    var onTextChange: ((String) -> Void)? {
        get { core.onTextChange }
        set { core.onTextChange = newValue }
    }
    /// Called for a ⌘-clicked link.
    var onOpenLink: ((String) -> Void)?
    /// Offered Escape before the editor uses it to select the block; returns true when it
    /// handled it (focus mode uses it to wake).
    var onEscape: (() -> Bool)?

    /// Focus mode: everything but the caret's block fades back.
    public var dimsAroundCaret: Bool {
        get { core.dimsAroundCaret }
        set { core.dimsAroundCaret = newValue }
    }
    /// The text focus mode keeps lit: the caret's block, or its sentence.
    var litRange: NSRange? {
        get { core.litRange }
        set { core.litRange = newValue }
    }

    /// The file being edited.
    var fileURL: URL? {
        get { core.fileURL }
        set { core.fileURL = newValue }
    }
    /// Where pasted and picked images are saved; nil for `assets/` next to the file.
    public var imageFolder: URL? {
        get { core.imageFolder }
        set { core.imageFolder = newValue }
    }
    /// Called when a pasted or picked image can't be saved.
    var onImageError: ((Error) -> Void)? {
        get { core.onImageError }
        set { core.onImageError = newValue }
    }
    /// Words the spell checker accepts in this file's project.
    public var projectWords: [String] = [] {
        didSet { if projectWords != oldValue { projectWordsChanged() } }
    }
    /// Called with a word to add to the project's dictionary.
    var onLearnWord: ((String) -> Void)? {
        get { core.onLearnWord }
        set { core.onLearnWord = newValue }
    }
    /// The window's handle on this editor, for find and navigation.
    weak var proxy: EditorProxy? {
        get { core.proxy }
        set { core.proxy = newValue }
    }
    /// The current find query's matches.
    var findMatches: [NSRange] { core.findMatches }
    /// Called before an edit that rewrites much of the file (Replace All, an AI insertion),
    /// so a version can be kept first.
    public var onBeforeLargeEdit: ((Version.Reason) -> Void)? {
        get { core.onBeforeLargeEdit }
        set { core.onBeforeLargeEdit = newValue }
    }
    /// Whether the AI spells and selection actions are offered.
    public var intelligenceEnabled: Bool {
        get { core.intelligenceEnabled }
        set { core.intelligenceEnabled = newValue }
    }
    /// Runs an AI command the editor planned.
    public var onIntelligence: ((IntelligenceCast) -> Void)? {
        get { core.onIntelligence }
        set { core.onIntelligence = newValue }
    }
    /// An AI response streaming in, or waiting to be kept.
    var streaming: StreamingInsertion? { core.streaming }
    private(set) lazy var streamingHint = StreamingHint(controller: self)
    /// Called when a check is switched on or off from the Edit menu.
    var onTextCheckingChange: ((TextChecking) -> Void)?

    /// Shows markdown markers on every block, not just the caret's.
    public var revealsAllMarkers: Bool {
        get { core.revealsAllMarkers }
        set { core.revealsAllMarkers = newValue }
    }

    /// Keeps the caret's line in the middle of the view while typing.
    /// Whether Tab types a tab character rather than spaces to the next tab stop, in Raw
    /// and outside lists.
    public var indentsWithTabs: Bool {
        get { core.indentsWithTabs }
        set { core.indentsWithTabs = newValue }
    }
    /// Whether brackets, quotes and backticks pair themselves and markers wrap a selection.
    public var autoPairs: Bool {
        get { core.autoPairs }
        set { core.autoPairs = newValue }
    }
    /// The vocabulary the block menu and its undo names use.
    public var wording: Wording {
        get { core.wording }
        set { core.wording = newValue }
    }
    /// What focus mode keeps lit: the caret's block or just its sentence.
    public var focusUnit: FocusUnit {
        get { core.focusUnit }
        set { core.focusUnit = newValue }
    }
    /// Shortcuts the editor handles itself.
    public var keyBindings = EditorKeyBindings()
    /// Whether Raw mode numbers its lines in the margin.
    public var showsLineNumbers = false {
        didSet { textView.showsLineNumbers = showsLineNumbers && mode == .raw }
    }

    public var typewriterScrolling: Bool {
        get { core.typewriterScrolling }
        set { core.typewriterScrolling = newValue }
    }
    /// The text last sent to or received from the owner, to tell its updates from ours.
    var lastText: String {
        get { core.lastText }
        set { core.lastText = newValue }
    }
    var revealed: Int? {
        get { core.revealed }
        set { core.revealed = newValue }
    }
    var isLoading: Bool {
        get { core.isLoading }
        set { core.isLoading = newValue }
    }
    /// The open Spells menu, if any.
    var spellSession: BlockMenuSession? {
        get { core.blockMenuSession }
        set { core.blockMenuSession = newValue }
    }
    private(set) lazy var spellsMenu = SpellsMenu(model: core.blockMenu)
    /// Where recently cast spells are remembered.
    public var defaults: UserDefaults {
        get { core.defaults }
        set { core.defaults = newValue }
    }
    private(set) lazy var blockHandle = BlockHandle(controller: self)
    private(set) lazy var codeChrome = CodeBlockChrome(controller: self)
    var isApplying: Bool {
        get { core.isApplying }
        set { core.isApplying = newValue }
    }
    /// Each editor keeps its own undo history, so it belongs to the open file.
    var undoManager: UndoManager { core.undoManager }

    public init(theme: EditorTheme = EditorTheme()) {
        let textView = MarkdownTextView(usingTextLayoutManager: true)
        self.textView = textView
        self.core = EditorCore(textView: textView, theme: theme)
        scrollView = NSScrollView()
        super.init()

        core.onPickImage = { [weak self] offset in self?.pickImage(insertingAt: offset) }
        core.onBeep = { NSSound.beep() }
        core.onBlockMenuShow = { [weak self] anchor in
            self?.showSpellsMenu(anchor: anchor)
            self?.spellsMenu.announceSelection()
        }
        core.onBlockMenuClose = { [weak self] in self?.spellsMenu.close() }
        core.onStreamingChange = { [weak self] _ in self?.streamingHint.update() }

        configureTextView(theme: theme)
        configureScrollView()
    }

    private func configureTextView(theme: EditorTheme) {
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.writingToolsBehavior = .complete
        textView.smartInsertDeleteEnabled = false
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        applyChrome(theme)
        textView.delegate = self
        textView.textStorage?.delegate = self
        textView.textLayoutManager?.delegate = self
        textView.onToggleTask = { [weak self] offset in self?.toggleTask(at: offset) }
        textView.onOpenLink = { [weak self] link in self?.onOpenLink?(link) }
        textView.onSelectBlock = { [weak self] offset in self?.selectBlock(at: offset) }
        textView.onKeyCommand = { [weak self] event in self?.handleKey(event) ?? false }
        textView.onPaste = { [weak self] pasteboard in self?.paste(from: pasteboard) ?? false }
        textView.onInsertText = { [weak self] text in self?.handlePairing(text) ?? false }
        textView.onFindAction = { [weak self] action in self?.performFindAction(action) }
        textView.onMouseMoved = { [weak self] point in
            guard let self, self.mode == .preview else { return }
            self.blockHandle.mouseMoved(to: point)
            self.codeChrome.pointerMoved(toBlock: self.blockHandle.block(at: point))
        }
        textView.onMouseExited = { [weak self] in
            self?.blockHandle.hide()
            self?.codeChrome.pointerMoved(toBlock: nil)
        }
        textView.onAppearanceChange = { [weak self] isDark in self?.appearanceChanged(isDark: isDark) }
        wireTextChecking()
    }

    private func configureScrollView() {
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.contentView.drawsBackground = false
    }

    public var text: String { core.text }

    /// The look: the light and dark themes and the editor's sizes. Setting a different one
    /// restyles the text in place.
    public var theme: EditorTheme {
        get { core.theme }
        set {
            var theme = newValue
            theme.isDark = styler.theme.isDark
            guard theme != styler.theme else { return }
            applyChrome(theme)
            core.theme = theme
            blockHandle.applyTheme(theme)
            codeChrome.applyTheme(theme)
        }
    }

    /// The text view's own colors: caret, selection, typing and the placeholder.
    private func applyChrome(_ theme: EditorTheme) {
        textView.insertionPointColor = theme.insertionPoint
        textView.selectedTextAttributes = [.backgroundColor: theme.selection]
        textView.typingAttributes = [.font: theme.body, .foregroundColor: theme.ink]
        textView.maxLineWidth = theme.maxLineWidth
        textView.placeholderAttributes = [.font: theme.body, .foregroundColor: theme.faint]
        textView.caretLineColor = mode == .raw ? theme.lineHighlight : nil
        textView.lineNumberAttributes = [
            .font: theme.font(size: theme.codeSize * 0.8, monospaced: true),
            .foregroundColor: theme.editorColor(\.gutter),
        ]
    }

    /// Light and dark themes can set different font styles, so the text is restyled when
    /// the appearance flips. Colors follow by themselves.
    private func appearanceChanged(isDark: Bool) {
        guard styler.theme.isDark != isDark else { return }
        styler.theme.isDark = isDark
        restyleAll()
    }

    /// Preview or Raw. Switching restyles the same text in place: no reload, the undo
    /// history stays, and the caret's line stays where it was on screen.
    public var mode: EditorMode {
        get { core.mode }
        set {
            guard newValue != core.mode else { return }
            let anchor = caretScreenOffset()
            textView.caretLineColor = newValue == .raw ? styler.theme.lineHighlight : nil
            textView.showsLineNumbers = showsLineNumbers && newValue == .raw
            blockHandle.hide()
            core.mode = newValue
            codeChrome.update()
            if let anchor { restoreCaretScreenOffset(anchor) }
        }
    }

    /// Replaces the whole text (opening a file, or a reload from disk). Clears undo.
    public func load(_ text: String, flavor: DocumentFlavor) {
        textView.caretLineColor = mode == .raw ? styler.theme.lineHighlight : nil
        core.load(text, flavor: flavor)
    }

    /// Takes new text from the owner while keeping the caret near where it was.
    public func replaceText(_ text: String, flavor: DocumentFlavor) {
        let selection = textView.selectedRange()
        load(text, flavor: flavor)
        let location = min(selection.location, (text as NSString).length)
        textView.setSelectedRange(NSRange(location: location, length: 0))
    }

    // MARK: - Styling

    /// Restyles everything, for example after the file moved and relative images resolve
    /// somewhere new.
    public func restyleAll() {
        core.restyleAll()
    }

    func restyle(_ blocks: Range<Int>, all: Bool = false) {
        core.restyle(blocks, all: all)
    }

    func caretBlock() -> Int? {
        core.caretBlock()
    }

    // MARK: - Tasks

    /// Flips the checkbox on the task line starting at `offset`, as an undoable edit.
    func toggleTask(at offset: Int) {
        core.toggleTask(at: offset)
    }
}
#endif
