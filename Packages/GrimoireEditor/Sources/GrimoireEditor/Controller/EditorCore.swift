import CoreGraphics
import Foundation
import GrimoireCore

/// Platform-neutral editor controller core: keeps a `BlockIndex` and `MarkdownStyler` in
/// step with an `EditorTextView`, updates styling incrementally on edit, reveals markers on
/// the caret's block, and drives block editing and the block menu.
@MainActor
public final class EditorCore {
    public let textView: any EditorTextView
    public internal(set) var index: BlockIndex
    public let styler: MarkdownStyler
    public let undoManager = UndoManager()
    public let blockMenu = BlockMenuModel()

    /// Called after the text changes.
    public var onTextChange: ((String) -> Void)?
    /// Called before an edit that rewrites much of the file, so a version can be kept first.
    public var onBeforeLargeEdit: ((Version.Reason) -> Void)?
    /// Whether the AI commands and selection actions are offered.
    public var intelligenceEnabled = false
    /// Explanation shown when AI commands are unavailable in the block menu.
    public var intelligenceUnavailableMessage: String?
    /// True while system Writing Tools is actively editing the text view.
    public var isWritingToolsActive = false
    /// True while the editor text view is first responder (on-screen keyboard / accessory active).
    public var isEditing = false {
        didSet {
            if isEditing != oldValue { proxy?.isEditing = isEditing }
        }
    }
    /// Whether brackets, quotes and backticks pair themselves and markers wrap a selection.
    public var autoPairs = true
    /// Whether Tab inserts a literal tab character rather than spaces to the next tab stop.
    public var indentsWithTabs = false
    /// Whether straight quotes pair with curly quotes in prose.
    public var smartQuotesEnabled = false
    /// Focus mode: everything but the caret's block fades back.
    public var dimsAroundCaret = false {
        didSet {
            guard dimsAroundCaret != oldValue else { return }
            updateDimming()
        }
    }
    /// What focus mode keeps lit: the caret's block or just its sentence.
    public var focusUnit: FocusUnit = .paragraph {
        didSet {
            guard focusUnit != oldValue else { return }
            litRange = nil
            updateDimming()
        }
    }
    /// The text focus mode keeps lit: the caret's block, or its sentence.
    public internal(set) var litRange: NSRange?
    /// Keeps the caret's line in the middle of the view while typing.
    public var typewriterScrolling = false {
        didSet {
            guard typewriterScrolling != oldValue else { return }
            textView.bottomOverscroll = typewriterScrolling ? textView.viewportSize.height / 2 : 0
            if typewriterScrolling { centerCaret() }
        }
    }
    /// Runs an AI command the editor planned.
    public var onIntelligence: ((IntelligenceCast) -> Void)?
    /// Asks the host view to pick an image and insert it at the given UTF-16 offset.
    public var onPickImage: ((Int) -> Void)?
    /// Called when the block menu updates and should be shown or repositioned at the trigger offset.
    public var onBlockMenuShow: ((Int) -> Void)?
    /// Called when the block menu closes.
    public var onBlockMenuClose: (() -> Void)?
    /// The file being edited.
    public var fileURL: URL?
    /// Where pasted and picked images are saved; nil for `assets/` next to the file.
    public var imageFolder: URL?
    /// Called when a pasted or picked image can't be saved.
    public var onImageError: ((Error) -> Void)?
    /// Called when an editor action cannot proceed (for example, no match or invalid target).
    public var onBeep: (() -> Void)?
    /// Called with a word to add to the project's dictionary.
    public var onLearnWord: ((String) -> Void)?
    /// Called when streaming state changes so a platform hint view can update.
    public var onStreamingChange: ((StreamingHintState?) -> Void)?
    /// Platform hooks for native find UI (used by iOS `UIFindInteraction`).
    public var onShowFind: ((_ replace: Bool, _ query: String) -> Void)?
    public var onHideFind: (() -> Void)?
    public var onFindNavigate: ((_ backward: Bool) -> Void)?
    /// The window's handle on this editor, for find and navigation.
    public weak var proxy: EditorProxy?
    /// The current find query's matches.
    public internal(set) var findMatches: [NSRange] = []
    /// An AI response streaming in, or waiting to be kept.
    public internal(set) var streaming: StreamingInsertion?

    /// Shows markdown markers on every block, not just the caret's.
    public var revealsAllMarkers: Bool {
        get { styler.revealsAllMarkers }
        set {
            guard newValue != styler.revealsAllMarkers else { return }
            styler.revealsAllMarkers = newValue
            restyleAll()
        }
    }

    /// The vocabulary the block menu and its undo names use.
    public var wording: Wording = .plain {
        didSet {
            guard wording != oldValue, blockMenuSession != nil else { return }
            refreshBlockMenuWording()
        }
    }

    /// Preview or Raw.
    public var mode: EditorMode {
        get { styler.mode }
        set {
            guard newValue != styler.mode else { return }
            styler.mode = newValue
            closeBlockMenu()
            restyleAll()
        }
    }

    /// Where recently used block menu commands are remembered.
    public var defaults = UserDefaults.standard

    /// The look: light and dark themes and the editor's sizes.
    public var theme: EditorTheme {
        get { styler.theme }
        set {
            var theme = newValue
            theme.isDark = styler.theme.isDark
            guard theme != styler.theme else { return }
            styler.theme = theme
            styler.cellWidths.removeAll()
            restyleAll()
            if dimsAroundCaret {
                litRange = nil
                updateDimming()
            }
        }
    }

    public internal(set) var lastText: String = ""
    public internal(set) var revealed: Int?
    public var isLoading = false
    public var isApplying = false
    public var pendingShortcut = false
    public var pendingSlash: Int?
    public var blockMenuSession: BlockMenuSession?

    public init(textView: any EditorTextView, theme: EditorTheme = EditorTheme()) {
        self.textView = textView
        self.styler = MarkdownStyler(theme: theme)
        self.index = BlockIndex(text: "")
        styler.onImageLoaded = { [weak self] url in self?.restyleImages(showing: url) }
        styler.onCodeHighlighted = { [weak self] key in self?.restyleCode(key) }
    }

    public var text: String { textView.editorText }

    /// Replaces the whole text (opening a file, or a reload from disk). Clears undo.
    public func load(_ text: String, flavor: DocumentFlavor) {
        isLoading = true
        if blockMenuSession != nil { closeBlockMenu() }
        lastText = text
        textView.editorText = text
        index = BlockIndex(text: text, flavor: flavor)
        revealed = caretBlock()
        restyle(0..<index.blocks.count, all: true)
        textView.undoManager?.removeAllActions()
        isLoading = false
        if proxy?.isFindVisible == true { updateFindMatches() }
    }

    /// Takes new text from the owner while keeping the caret near where it was.
    public func replaceText(_ text: String, flavor: DocumentFlavor) {
        let selection = textView.editorSelection
        load(text, flavor: flavor)
        let location = min(selection.location, (text as NSString).length)
        textView.editorSelection = NSRange(location: location, length: 0)
        didChangeSelection()
    }

    // MARK: - Styling

    /// Restyles everything, for example after the file moved and relative images resolve
    /// somewhere new.
    public func restyleAll() {
        restyle(0..<index.blocks.count, all: true)
    }

    public func restyle(_ blocks: Range<Int>, all: Bool = false) {
        guard let storage = textView.editorStorage else { return }
        styler.caret = textView.editorSelection.location
        storage.beginEditing()
        if all {
            styler.styleAll(storage, index: index, revealing: revealed)
        } else {
            styler.style(storage, index: index, blocks: blocks, revealing: revealed)
        }
        storage.endEditing()
    }

    public func caretBlock() -> Int? {
        index.blockIndex(at: textView.editorSelection.location)
    }

    /// Restyles the code blocks holding `key`'s code, once it's highlighted.
    private func restyleCode(_ key: CodeKey) {
        let text = textView.editorText as NSString
        for (position, block) in index.blocks.enumerated() {
            guard case .codeBlock(let language?) = block.kind, language.lowercased() == key.language else { continue }
            let range = NSRange(index.sourceRange(of: position))
            guard NSMaxRange(range) <= text.length, let body = styler.codeBody(of: range, in: text),
                text.substring(with: body) == key.code
            else { continue }
            restyle(position..<(position + 1))
        }
    }

    private func restyleImages(showing url: URL) {
        for (position, block) in index.blocks.enumerated() where block.kind == .image {
            restyle(position..<(position + 1))
        }
    }

    // MARK: - Edits & Index Updates

    /// Updates `index` and restyles only the blocks touched by `editedRange`.
    public func didProcessEditing(editedRange: NSRange, changeInLength delta: Int) {
        guard !isLoading, let storage = textView.editorStorage else { return }
        let oldRange = editedRange.location..<(editedRange.location + editedRange.length - delta)
        let changed = index.replace(oldRange, replacementLength: editedRange.length, in: storage.string)
        let full = changed.count == index.blocks.count
        revealed = index.blockIndex(at: NSMaxRange(editedRange))
        styler.caret = NSMaxRange(editedRange)
        if full {
            styler.styleAll(storage, index: index, revealing: revealed)
        } else {
            var blocks = changed
            if let revealed, !blocks.contains(revealed) {
                blocks = min(blocks.lowerBound, revealed)..<max(blocks.upperBound, revealed + 1)
            }
            styler.style(storage, index: index, blocks: blocks, revealing: revealed)
        }
    }

    /// Prepares shortcut expansion and block-menu opening before a text change.
    public func shouldChangeText(in range: NSRange, replacementString text: String?) -> Bool {
        if isWritingToolsActive {
            pendingShortcut = false
            pendingSlash = nil
            return true
        }
        // Shortcuts expand right after the character that completes them.
        pendingShortcut = !isApplying && mode == .preview && (text == " " || text == "`" || text == "~")
        pendingSlash = !isApplying && text == "/" ? range.location : nil
        if text == "/", blockMenuSession?.isFresh(at: range.location) == true {
            // "//" closes the menu and leaves one literal slash.
            closeBlockMenu()
            return false
        }
        return true
    }

    /// Completes shortcut expansion, updates the block menu, and notifies listeners after a text change.
    public func didChangeText() {
        if pendingShortcut {
            pendingShortcut = false
            if let edit = editing.shortcut() { apply(edit) }
        }
        if blockMenuSession != nil {
            updateBlockMenu()
        } else if let slash = pendingSlash {
            pendingSlash = nil
            openBlockMenu(at: slash)
        }
        let text = textView.editorText
        lastText = text
        onTextChange?(text)
        if dimsAroundCaret {
            litRange = nil
            updateDimming()
        }
        if proxy?.isFindVisible == true { updateFindMatches() }
        centerCaret()
    }

    /// Updates marker reveal when the caret moves between blocks (or between rows in a table).
    public func didChangeSelection() {
        guard !isLoading else { return }
        if blockMenuSession != nil, !isApplying { closeBlockMenuIfCaretLeft() }
        if dimsAroundCaret { updateDimming() }
        guard mode == .preview else { return }
        let block = caretBlock()
        formatTableIfLeft(for: block)
        guard block != revealed else {
            // Within a table, markers show only on the caret's row, so moving rows restyles it.
            if let block, index.blocks[block].kind == .table, !isApplying { restyle(block..<(block + 1)) }
            return
        }
        let previous = revealed
        revealed = block
        var touched: [Int] = []
        if let previous, previous < index.blocks.count { touched.append(previous) }
        if let block { touched.append(block) }
        for position in touched { restyle(position..<(position + 1)) }
    }
}

extension EditorCore {
    public var editing: BlockEditing {
        let selection = textView.editorSelection
        return BlockEditing(
            text: textView.editorText, index: index, selection: selection.location..<NSMaxRange(selection))
    }

    /// Applies `edit` through the text view so it is undoable and the index follows it.
    public func apply(_ edit: TextEdit, actionName: String? = nil) {
        guard !edit.isEmpty else {
            textView.editorSelection = NSRange(edit.selection)
            return
        }
        let range = NSRange(edit.range)
        guard textView.shouldChangeText(in: range, replacementString: edit.replacement) else { return }
        isApplying = true
        if actionName != nil { textView.breakUndoCoalescing() }
        textView.replaceStorageCharacters(in: range, with: edit.replacement)
        textView.editorSelection = NSRange(edit.selection)
        textView.didChangeText()
        isApplying = false
        if let actionName { textView.undoManager?.setActionName(actionName) }
        textView.scrollRangeToVisible(NSRange(edit.selection))
    }

    @discardableResult
    public func perform(_ edit: TextEdit?, actionName: String) -> Bool {
        guard let edit else { return false }
        apply(edit, actionName: actionName)
        return true
    }

    /// Inserts spaces up to the next tab stop when `indentsWithTabs` is false.
    /// Returns false when literal tabs are preferred so the caller can insert `\t`.
    @discardableResult
    public func insertSoftTab() -> Bool {
        guard !indentsWithTabs else { return false }
        let selection = textView.editorSelection
        let text = textView.editorText as NSString
        let lineStart = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
        let width = max(1, styler.theme.tabWidth)
        var column = 0
        for offset in lineStart..<selection.location {
            column = text.character(at: offset) == 9 ? (column / width + 1) * width : column + 1
        }
        let spaces = String(repeating: " ", count: width - column % width)
        let end = selection.location + spaces.utf16.count
        apply(
            TextEdit(
                range: selection.location..<NSMaxRange(selection), replacement: spaces,
                selection: end..<end))
        return true
    }
}
