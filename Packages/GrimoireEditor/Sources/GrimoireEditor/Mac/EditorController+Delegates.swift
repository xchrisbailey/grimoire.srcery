#if os(macOS)
import AppKit
import GrimoireCore

/// The text system's callbacks: edits update the index and restyle, selection changes
/// reveal markers and keep focus mode and the Spells menu in step.
extension EditorController: NSTextStorageDelegate {
    public nonisolated func textStorage(
        _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters) else { return }
        MainActor.assumeIsolated {
            core.didProcessEditing(editedRange: editedRange, changeInLength: delta)
        }
    }
}

extension EditorController: NSTextViewDelegate {
    public func undoManager(for view: NSTextView) -> UndoManager? {
        undoManager
    }

    public func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
        var items = spellingMenuItems(at: charIndex) + tableMenuItems(at: charIndex)
        let intelligence = intelligenceMenuItems() + imageMenuItems(at: charIndex)
        if !intelligence.isEmpty { items += intelligence + [.separator()] }
        for (position, item) in items.enumerated() { menu.insertItem(item, at: position) }
        return menu
    }

    public func textDidChange(_ notification: Notification) {
        blockHandle.hide()
        codeChrome.update()
        if dimsAroundCaret {
            litRange = nil
            updateDimming()
        }
        core.didChangeText()
        if proxy?.isFindVisible == true { updateFindMatches() }
        centerCaret()
    }

    public func textView(
        _ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?
    ) -> Bool {
        core.shouldChangeText(in: range, replacementString: text)
    }

    public func textView(
        _ view: NSTextView, willCheckTextIn range: NSRange, options: [NSSpellChecker.OptionKey: Any] = [:],
        types checkingTypes: UnsafeMutablePointer<NSTextCheckingTypes>
    ) -> [NSSpellChecker.OptionKey: Any] {
        checkingOptions(options)
    }

    // swiftlint:disable:next function_parameter_count
    public func textView(
        _ view: NSTextView, didCheckTextIn range: NSRange, types checkingTypes: NSTextCheckingTypes,
        options: [NSSpellChecker.OptionKey: Any] = [:], results: [NSTextCheckingResult], orthography: NSOrthography,
        wordCount: Int
    ) -> [NSTextCheckingResult] {
        filterCheckingResults(results, in: range)
    }

    public func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        handleCommand(selector)
    }

    public func textViewDidChangeSelection(_ notification: Notification) {
        guard !isLoading else { return }
        keepStreamedTextOnClick()
        // Arrow keys keep the line centered; clicks leave the page where it is.
        if typewriterScrolling, NSApp.currentEvent?.type == .keyDown { centerCaret() }
        if dimsAroundCaret { updateDimming() }
        if mode == .preview {
            formatTableIfLeft(for: caretBlock())
        }
        core.didChangeSelection()
        codeChrome.update()
    }
}

extension EditorController {
    /// Leaving a table tidies its pipes, once the selection change has finished.
    private func formatTableIfLeft(for block: Int?) {
        guard let previous = revealed, previous != block, previous < index.blocks.count,
            index.blocks[previous].kind == .table, !isApplying
        else { return }
        let table = index.blocks[previous].id
        DispatchQueue.main.async { [weak self] in self?.formatTable(id: table) }
    }
}

extension EditorController: NSTextLayoutManagerDelegate {
    public nonisolated func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        guard let decoration = MarkdownLayoutFragment.decoration(of: textElement) else {
            return NSTextLayoutFragment(textElement: textElement, range: textElement.elementRange)
        }
        let theme = MainActor.assumeIsolated { styler.theme }
        return MarkdownLayoutFragment(
            textElement: textElement, range: textElement.elementRange, decoration: decoration, theme: theme)
    }
}
#endif
