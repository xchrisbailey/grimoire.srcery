import Foundation
import GrimoireCore
import Observation

/// A handle the window keeps on its editor: find and replace, the heading outline, casting
/// spells from the block menu, and jumping to a match from project search.
@MainActor @Observable
public final class EditorProxy {
    // MARK: Find

    public var findQuery = "" {
        didSet { if findQuery != oldValue { core?.updateFindMatches() } }
    }
    public var replacement = ""
    public var caseSensitive = false {
        didSet { if caseSensitive != oldValue { core?.updateFindMatches() } }
    }
    public var regex = false {
        didSet { if regex != oldValue { core?.updateFindMatches() } }
    }
    public var wholeWord = false {
        didSet { if wholeWord != oldValue { core?.updateFindMatches() } }
    }
    public internal(set) var isFindVisible = false
    public internal(set) var showsReplace = false
    /// How many matches the query has, and which one is selected (nil when none is).
    public internal(set) var matchCount = 0
    public internal(set) var currentMatch: Int?
    /// Bumped to ask the find bar to focus its search field.
    public internal(set) var findFocusRequest = 0

    public var search: TextSearch {
        TextSearch(findQuery, caseSensitive: caseSensitive, regex: regex, wholeWord: wholeWord)
    }

    /// Current streamed-insertion hint, observed by SwiftUI overlays when the keyboard is dismissed.
    public internal(set) var streamingHint: StreamingHintState?
    /// True while the editor text view is actively editing (first responder).
    public internal(set) var isEditing = false

    @ObservationIgnored weak var core: EditorCore? {
        didSet {
            streamingHint = core?.streamingHintState
            isEditing = core?.isEditing ?? false
        }
    }
    @ObservationIgnored private var pendingReveal: (url: URL, range: NSRange)?

    public init() {}

    /// Shows the find bar, seeded with the selection when it's a short single line.
    public func showFind(replace: Bool = false) {
        if let selected = core?.selectedText, !selected.isEmpty, selected.count < 200, !selected.contains("\n") {
            findQuery = selected
        }
        isFindVisible = true
        showsReplace = showsReplace || replace
        findFocusRequest += 1
        if let onShowFind = core?.onShowFind {
            onShowFind(replace, findQuery)
        } else {
            core?.updateFindMatches()
        }
    }

    public func hideFind() {
        isFindVisible = false
        if let onHideFind = core?.onHideFind {
            onHideFind()
        } else {
            core?.updateFindMatches()
            core?.focus()
        }
    }

    public func findNext() {
        if let onFindNavigate = core?.onFindNavigate {
            onFindNavigate(false)
        } else {
            core?.findNext(backward: false)
        }
    }

    public func findPrevious() {
        if let onFindNavigate = core?.onFindNavigate {
            onFindNavigate(true)
        } else {
            core?.findNext(backward: true)
        }
    }
    public func replaceCurrent() { core?.replaceCurrentMatch() }
    public func replaceAll() { core?.replaceAllMatches() }

    /// Uses the selection as the search text without showing the bar (⌘E).
    public func useSelectionForFind() {
        guard let selected = core?.selectedText, !selected.isEmpty else { return }
        findQuery = selected
    }

    // MARK: Navigation

    /// The open document's headings, in order.
    public var headings: [Heading] { core?.headings ?? [] }

    /// Selects `range` in the document, scrolls to it and puts the focus in the editor.
    public func reveal(_ range: NSRange) {
        core?.reveal(range)
    }

    /// A newly opened document may reuse an editor or mount after its naming sheet closes.
    public func revealWhenReady(_ range: NSRange, in url: URL) {
        pendingReveal = (url, range)
        applyPendingReveal()
    }

    /// Whether a reveal is waiting for its editor to mount or its document to match.
    public var hasPendingReveal: Bool { pendingReveal != nil }

    public func cancelPendingReveal() { pendingReveal = nil }

    public func applyPendingReveal() {
        guard let pending = pendingReveal, let core,
            core.fileURL?.standardizedFileURL == pending.url.standardizedFileURL,
            core.textView.isAttachedToWindow,
            pending.range.location <= core.textView.editorText.utf16.count
        else { return }
        pendingReveal = nil
        core.reveal(pending.range)
    }

    /// Casts a spell at the caret, as if it were chosen from the block menu.
    public func cast(_ spell: Spell) {
        core?.castAtCaret(spell)
    }

    public var hasEditor: Bool { core != nil }
    public var fileURL: URL? { core?.fileURL }

    /// The selected text, empty when nothing is selected.
    public var selectedText: String { core?.selectedText ?? "" }

    /// Replaces the whole text as one undoable edit, keeping the caret near where it was.
    public func replaceText(_ text: String, actionName: String) {
        guard let core else { return }
        let caret = min(core.textView.editorSelection.location, (text as NSString).length)
        core.apply(
            TextEdit.difference(from: core.text, to: text, selection: caret..<caret), actionName: actionName)
    }

    /// Streams a model's response in place of the selection (or at the caret). See
    /// `EditorCore.streamInsertion`.
    public func streamIntoSelection(
        _ stream: AsyncThrowingStream<String, Error>, actionName: String, onError: @escaping (Error) -> Void = { _ in }
    ) {
        guard let core else { return }
        core.focus()
        core.streamInsertion(
            stream, replacing: core.textView.editorSelection, actionName: actionName, onError: onError)
    }

    /// Streams a model's response in place of `range`.
    public func stream(
        _ stream: AsyncThrowingStream<String, Error>, replacing range: NSRange, actionName: String,
        onError: @escaping (Error) -> Void = { _ in }
    ) {
        core?.focus()
        core?.streamInsertion(stream, replacing: range, actionName: actionName, onError: onError)
    }

    public var isStreaming: Bool { streamingHint != nil || (core?.isStreaming ?? false) }

    /// True once a response has finished arriving and waits to be kept or discarded.
    public var isAwaitingKeep: Bool { streamingHint?.isFinished ?? (core?.isAwaitingKeep ?? false) }

    /// Keeps the active streamed response as one undoable edit.
    public func keepStreamedText() {
        core?.keepStreamedText()
    }

    /// Stops or discards the active streamed response and restores the original text.
    public func discardStreamedText() {
        core?.discardStreamedText()
    }

    /// Runs a selection action: `rewrite`, `shorten`, `expand` or `explain`.
    public func runIntelligenceAction(_ action: String) {
        core?.focus()
        core?.runIntelligenceAction(action)
    }

    /// Runs `describe` or `transcribe` on the image at the caret.
    public func runImageAction(_ action: String) {
        core?.runImageAction(action)
    }

    /// Whether the caret is on an image.
    public var caretIsOnImage: Bool { core?.imageLink() != nil }

    /// Fills in the alt text of the image at `url`. False when it's no longer in the page.
    @discardableResult
    public func setAltText(_ alt: String, forImageAt url: URL) -> Bool {
        core?.setAltText(alt, forImageAt: url) ?? false
    }

    /// Puts `markdown` in as its own block after `range`, or at the caret.
    public func insertBlock(_ markdown: String, after range: NSRange? = nil, actionName: String) {
        core?.focus()
        core?.insertBlock(markdown, after: range, actionName: actionName)
    }

    /// Puts the keyboard focus in the editor.
    public func focusEditor() {
        core?.focus()
    }

    public struct Heading: Identifiable, Hashable, Sendable {
        public var title: String
        public var level: Int
        /// Where the heading's text starts.
        public var offset: Int
        public var id: Int { offset }
    }
}
