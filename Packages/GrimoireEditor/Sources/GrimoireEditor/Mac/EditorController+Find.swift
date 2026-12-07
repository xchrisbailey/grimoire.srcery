#if os(macOS)
import AppKit

/// Find and replace on macOS: maps AppKit `NSTextFinder.Action` to `EditorCore` and `EditorProxy`.
extension EditorController {
    var selectedText: String { core.selectedText }

    func focus() {
        core.focus()
    }

    /// Recomputes the matches and their tint after the query, options or text change.
    func updateFindMatches() {
        core.updateFindMatches()
    }

    /// Selects the next match after the selection (or the previous one before it),
    /// wrapping around the document.
    func findNext(backward: Bool) {
        core.findNext(backward: backward)
    }

    /// Replaces the selected match and moves to the next one.
    func replaceCurrentMatch() {
        core.replaceCurrentMatch()
    }

    /// Replaces every match in one undoable step.
    func replaceAllMatches() {
        core.replaceAllMatches()
    }

    /// The standard Find menu items, which AppKit sends as `performFindPanelAction(_:)`.
    func performFindAction(_ action: NSTextFinder.Action) {
        guard let proxy else { return }
        switch action {
        case .showFindInterface, .showReplaceInterface: proxy.showFind(replace: action == .showReplaceInterface)
        case .nextMatch, .previousMatch: findNext(backward: action == .previousMatch)
        case .replace, .replaceAndFind: replaceCurrentMatch()
        case .replaceAll, .replaceAllInSelection: replaceAllMatches()
        case .setSearchString: proxy.useSelectionForFind()
        case .hideFindInterface: proxy.hideFind()
        case .hideReplaceInterface: proxy.showsReplace = false
        case .selectAll, .selectAllInSelection: core.selectAllMatches()
        @unknown default: break
        }
    }

    // MARK: - Navigation

    var headings: [EditorProxy.Heading] { core.headings }

    func reveal(_ range: NSRange) {
        core.reveal(range)
    }

    /// Casts `spell` at the caret with nothing typed to remove.
    func castAtCaret(_ spell: Spell) {
        core.castAtCaret(spell)
    }
}
#endif
