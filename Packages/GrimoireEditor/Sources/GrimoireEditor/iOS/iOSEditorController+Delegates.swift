#if os(iOS)
import GrimoireCore
import UIKit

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

    func handleTab() -> Bool {
        guard mode == .preview else { return insertSoftTab() }
        if core.editing.tableCell != nil, core.handleTableCommand(.nextCell) { return true }
        if let edit = core.editing.indent(outdent: false) {
            core.apply(edit, actionName: String(localized: "Indent"))
            return true
        }
        return insertSoftTab()
    }

    @discardableResult
    func handleIndentKeyCommand() -> Bool {
        if handleTab() {
            syncUndoState()
            return true
        }
        // When `indentsWithTabs` is true outside lists and tables, `insertSoftTab()`
        // returns false so `shouldChangeText` falls back to inserting a literal tab;
        // a `UIKeyCommand` intercepts the key press, so insert the tab explicitly here.
        let selection = textView.editorSelection
        let end = selection.location + 1
        core.apply(
            TextEdit(
                range: selection.location..<NSMaxRange(selection), replacement: "\t",
                selection: end..<end),
            actionName: String(localized: "Indent"))
        syncUndoState()
        return true
    }

    @discardableResult
    func handleOutdentKeyCommand() -> Bool {
        guard mode == .preview else { return false }
        if core.editing.tableCell != nil, core.handleTableCommand(.previousCell) {
            syncUndoState()
            return true
        }
        guard let edit = core.editing.indent(outdent: true) else { return false }
        core.apply(edit, actionName: String(localized: "Outdent"))
        syncUndoState()
        return true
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
