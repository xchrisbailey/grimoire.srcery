#if os(macOS)
import AppKit
import GrimoireCore

/// Keys and commands that act on blocks: Enter, Backspace, Tab, moving and duplicating
/// blocks, toggling tasks and turning blocks into other kinds.
extension EditorController {
    var editing: BlockEditing { core.editing }

    /// Makes `edit` through the text view, so it's undoable and the index follows it.
    func apply(_ edit: TextEdit, actionName: String? = nil) {
        core.apply(edit, actionName: actionName)
    }

    /// Handles the text view's standard commands. Returns false to let it act as usual.
    func handleCommand(_ selector: Selector) -> Bool {
        if spellSession == nil, selector == #selector(NSResponder.deleteBackward(_:)), deletePair() { return true }
        if let handled = handleModalCommand(selector) { return handled }
        let shift = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
        let edit: TextEdit?
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            edit = editing.newline(soft: shift)
        case #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), #selector(NSResponder.insertLineBreak(_:)):
            edit = editing.newline(soft: true)
        case #selector(NSResponder.deleteBackward(_:)):
            edit = editing.backspace()
        case #selector(NSResponder.insertTab(_:)):
            edit = editing.indent(outdent: false)
        case #selector(NSResponder.insertBacktab(_:)):
            edit = editing.indent(outdent: true)
        default:
            return handleBlockCommand(selector)
        }
        guard let edit else {
            return selector == #selector(NSResponder.insertTab(_:)) && insertSoftTab()
        }
        apply(edit)
        return true
    }

    /// Tab outside a list: spaces up to the next tab stop, unless tabs are preferred.
    /// Returns false to let the text view type a tab.
    func insertSoftTab() -> Bool {
        guard !indentsWithTabs else { return false }
        let selection = textView.selectedRange()
        let text = textView.string as NSString
        let lineStart = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
        let width = max(1, styler.theme.tabWidth)
        var column = 0
        for offset in lineStart..<selection.location {
            column = text.character(at: offset) == 9 ? (column / width + 1) * width : column + 1
        }
        textView.insertText(String(repeating: " ", count: width - column % width), replacementRange: selection)
        return true
    }

    /// Commands something else gets first: the open Spells menu, focus mode's Escape, Raw
    /// mode, and tables. Nil when none of them claims it.
    private func handleModalCommand(_ selector: Selector) -> Bool? {
        if spellSession != nil, handleSpellsCommand(selector) { return true }
        if selector == #selector(NSResponder.cancelOperation(_:)), onEscape?() == true { return true }
        if mode == .raw { return handleRawCommand(selector) }
        if editing.tableCell != nil, let handled = handleTableCommand(selector) { return handled }
        return nil
    }

    /// Raw mode keeps one block behavior: Enter continues a list. Tab follows the
    /// indentation setting.
    private func handleRawCommand(_ selector: Selector) -> Bool {
        if selector == #selector(NSResponder.insertTab(_:)) { return insertSoftTab() }
        let shift = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
        guard selector == #selector(NSResponder.insertNewline(_:)), !shift,
            let block = editing.currentBlock, index.blocks[block].kind.isListItem,
            let edit = editing.newline()
        else { return false }
        apply(edit)
        return true
    }

    /// ⌥⇧↑ and ⌥⇧↓ move the block; Esc selects it.
    private func handleBlockCommand(_ selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveParagraphBackwardAndModifySelection(_:)):
            return perform(editing.moveBlock(upward: true), actionName: String(localized: "Move Block"))
        case #selector(NSResponder.moveParagraphForwardAndModifySelection(_:)):
            return perform(editing.moveBlock(upward: false), actionName: String(localized: "Move Block"))
        case #selector(NSResponder.cancelOperation(_:)):
            guard let block = editing.blockSelection() else { return false }
            textView.setSelectedRange(NSRange(block))
            return true
        default:
            return false
        }
    }

    /// Key equivalents the text view doesn't map to commands: Toggle Task (⌘↩),
    /// Duplicate Block (⇧⌘D) and the writing tools (⌥⌘J), or whatever Settings set them to.
    func handleKey(_ event: NSEvent) -> Bool {
        if handleStreamingKey(event) { return true }
        guard let combo = KeyCombo(event: event) else { return false }
        if combo == keyBindings.writingTools { return showIntelligenceMenu() }
        guard mode == .preview else { return false }
        if combo == keyBindings.toggleTask {
            return perform(editing.toggleTask(), actionName: String(localized: "Toggle Task"))
        }
        if combo == keyBindings.duplicateBlock {
            return perform(editing.duplicateBlock(), actionName: String(localized: "Duplicate Block"))
        }
        return false
    }

    @discardableResult
    func perform(_ edit: TextEdit?, actionName: String) -> Bool {
        core.perform(edit, actionName: actionName)
    }

    /// Selects the whole block at `offset`, for ⌘-click.
    func selectBlock(at offset: Int) {
        core.selectBlock(at: offset)
    }

    // MARK: - Block menu

    public func moveBlock(_ source: Int, to destination: Int) {
        core.moveBlock(source, to: destination)
    }

    public func duplicateBlock(_ position: Int) {
        core.duplicateBlock(position)
    }

    public func deleteBlock(_ position: Int) {
        core.deleteBlock(position)
    }

    public func convertBlock(_ position: Int, to kind: BlockKind) {
        core.convertBlock(position, to: kind)
    }
}
#endif
