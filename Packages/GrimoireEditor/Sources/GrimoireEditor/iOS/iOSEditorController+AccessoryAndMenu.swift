#if os(iOS)
import GrimoireCore
import UIKit

/// Keyboard accessory actions, block menu triggers, and long-press edit menu construction on iOS.
extension EditorController {
    var isBlockMenuOpen: Bool {
        accessory.model.isShowingBlockMenu
    }

    var formatBarButtonTitles: [String] {
        EditorFormatBarView.buttonTitles(in: wording)
    }

    func configureAccessory() {
        textView.inputAccessoryView = accessory.container
        accessory.updateWording(core.wording)
        syncUndoState()

        core.onBlockMenuShow = { [weak self] _ in
            self?.accessory.showBlockMenu(for: self?.textView)
        }
        core.onBlockMenuClose = { [weak self] in
            self?.accessory.closeBlockMenu(for: self?.textView)
        }
        core.onStreamingChange = { [weak self] state in
            self?.accessory.updateStreaming(state, for: self?.textView)
        }

        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            .NSUndoManagerCheckpoint,
            .NSUndoManagerDidUndoChange,
            .NSUndoManagerDidRedoChange,
        ]
        for name in names {
            let observer = center.addObserver(forName: name, object: core.undoManager, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.syncUndoState()
                }
            }
            undoObservers.add(observer)
        }
    }

    func syncUndoState() {
        accessory.updateUndoState(canUndo: core.undoManager.canUndo, canRedo: core.undoManager.canRedo)
    }

    func handleAccessoryAction(_ action: EditorAccessoryAction) {
        switch action {
        case .openBlockMenu:
            openBlockMenuFromAccessory()
        case .closeBlockMenu:
            closeBlockMenuFromAccessory()
        case .format(let format):
            performFormat(format)
        case .undo:
            performUndo()
        case .redo:
            performRedo()
        case .dismissKeyboard:
            dismissKeyboard()
        case .keepStreamed:
            keepStreamedText()
        case .discardStreamed:
            discardStreamedText()
        }
    }

    public func openBlockMenuFromAccessory() {
        core.openBlockMenu()
    }

    public func closeBlockMenuFromAccessory() {
        core.closeBlockMenu()
    }

    public func chooseBlockMenuItem(_ position: Int) {
        core.chooseBlockMenuItem(position)
    }

    func configureKeyCommands() {
        textView.keyCommandBindings = KeyCommandBindings(
            isStreamingActive: { [weak self] in self?.core.isStreaming ?? false },
            onStreamingEscape: { [weak self] in self?.handleStreamingEscape() ?? false },
            onStreamingConfirm: { [weak self] in self?.handleStreamingConfirm() ?? false },
            isBlockMenuOpen: { [weak self] in self?.core.blockMenu.isOpen ?? false },
            onBlockMenuUp: { [weak self] in self?.moveBlockMenuSelection(by: -1) ?? false },
            onBlockMenuDown: { [weak self] in self?.moveBlockMenuSelection(by: 1) ?? false },
            onBlockMenuChoose: { [weak self] in self?.chooseSelectedBlockMenuItem() ?? false },
            onBlockMenuClose: { [weak self] in self?.closeBlockMenuFromKeyCommand() ?? false },
            onIndent: { [weak self] in self?.handleIndentKeyCommand() ?? false },
            onOutdent: { [weak self] in self?.handleOutdentKeyCommand() ?? false }
        )
    }

    @discardableResult
    func moveBlockMenuSelection(by step: Int) -> Bool {
        guard core.blockMenu.isOpen else { return false }
        core.blockMenu.moveSelection(by: step)
        return true
    }

    @discardableResult
    func chooseSelectedBlockMenuItem() -> Bool {
        guard core.blockMenu.isOpen else { return false }
        guard !core.blockMenu.items.isEmpty else {
            core.closeBlockMenu()
            return true
        }
        core.chooseBlockMenuItem(core.blockMenu.selected)
        syncUndoState()
        return true
    }

    @discardableResult
    func closeBlockMenuFromKeyCommand() -> Bool {
        guard core.blockMenu.isOpen else { return false }
        if case .language(let codeLine) = core.blockMenuSession?.mode {
            let typed = textView.editorSelection.location - (core.blockMenuSession?.start ?? 0)
            core.closeBlockMenu()
            textView.editorSelection = NSRange(location: codeLine + max(0, typed), length: 0)
        } else {
            core.closeBlockMenu()
        }
        return true
    }

    public func performFormat(_ action: FormatAction) {
        core.performFormat(action)
        syncUndoState()
    }

    public func performUndo() {
        textView.undoManager?.undo()
        syncUndoState()
    }

    public func performRedo() {
        textView.undoManager?.redo()
        syncUndoState()
    }

    public func dismissKeyboard() {
        core.closeBlockMenu()
        textView.resignFirstResponder()
    }

    // MARK: - Long-Press Edit Menu

    func buildEditMenu(for range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        let spelling = spellingInfo(at: range)
        let items = core.editMenuItems(
            at: range.location,
            misspelledWord: spelling?.word,
            spellingRange: spelling?.range,
            spellingSuggestions: spelling?.suggestions ?? [],
            includeBlockMenu: true,
            includeImageActions: false)
        let availability = core.blockMoveAvailability(at: range.location)
        let elements = uiMenuElements(from: items, moveAvailability: availability)
        return UIMenu(children: elements + suggestedActions)
    }

    private func uiMenuElements(
        from items: [EditorMenuItem],
        moveAvailability: (canMoveUp: Bool, canMoveDown: Bool)
    ) -> [UIMenuElement] {
        var groups: [[UIMenuElement]] = [[]]
        for item in items {
            switch item {
            case .action(let title, let isDestructive, let perform):
                var attributes: UIMenuElement.Attributes = isDestructive ? .destructive : []
                if title == String(localized: "Move Up"), !moveAvailability.canMoveUp {
                    attributes.insert(.disabled)
                } else if title == String(localized: "Move Down"), !moveAvailability.canMoveDown {
                    attributes.insert(.disabled)
                }
                let symbol = EditorCore.menuSymbol(for: title).flatMap { UIImage(systemName: $0) }
                let action = UIAction(title: title, image: symbol, attributes: attributes) { _ in perform() }
                groups[groups.count - 1].append(action)
            case .submenu(let title, let children):
                let symbol = EditorCore.menuSymbol(for: title).flatMap { UIImage(systemName: $0) }
                let childElements = uiMenuElements(from: children, moveAvailability: moveAvailability)
                let submenu = UIMenu(title: title, image: symbol, children: childElements)
                groups[groups.count - 1].append(submenu)
            case .separator:
                if !groups[groups.count - 1].isEmpty {
                    groups.append([])
                }
            }
        }
        let nonEmpty = groups.filter { !$0.isEmpty }
        if nonEmpty.count <= 1 {
            return nonEmpty.first ?? []
        }
        return nonEmpty.flatMap { group -> [UIMenuElement] in
            if group.count == 1, group[0] is UIMenu {
                return group
            }
            return [UIMenu(title: "", options: .displayInline, children: group)]
        }
    }

    private struct SpellingMatch {
        let word: String
        let range: NSRange
        let suggestions: [String]
    }

    private func spellingInfo(at range: NSRange) -> SpellingMatch? {
        guard textChecking.spelling else { return nil }
        let nsText = textView.editorText as NSString
        guard nsText.length > 0 else { return nil }
        let targetRange: NSRange
        if range.length > 0 {
            targetRange = range
        } else if let word = wordRange(around: range.location, in: nsText) {
            targetRange = word
        } else {
            return nil
        }
        guard targetRange.length > 0, NSMaxRange(targetRange) <= nsText.length,
            !ProseExclusions.overlaps(
                targetRange, ProseExclusions.ranges(in: targetRange, text: nsText, index: index))
        else { return nil }
        let checker = UITextChecker()
        let language = preferredSpellingLanguage()
        let miss = checker.rangeOfMisspelledWord(
            in: nsText as String, range: targetRange, startingAt: targetRange.location, wrap: false, language: language)
        guard miss.location != NSNotFound else { return nil }
        let word = nsText.substring(with: miss)
        let suggestions = Array(
            (checker.guesses(forWordRange: miss, in: nsText as String, language: language) ?? []).prefix(5))
        guard !suggestions.isEmpty || core.onLearnWord != nil else { return nil }
        return SpellingMatch(word: word, range: miss, suggestions: suggestions)
    }

    private func wordRange(around offset: Int, in text: NSString) -> NSRange? {
        let clamped = min(max(0, offset), text.length)
        var start = clamped
        while start > 0, isWordCharacter(text.character(at: start - 1)) {
            start -= 1
        }
        var end = clamped
        while end < text.length, isWordCharacter(text.character(at: end)) {
            end += 1
        }
        guard end > start else { return nil }
        return NSRange(location: start, length: end - start)
    }

    private func isWordCharacter(_ unit: unichar) -> Bool {
        guard let scalar = UnicodeScalar(unit) else { return false }
        return CharacterSet.alphanumerics.contains(scalar) || scalar == "'" || scalar == "\u{2019}"
    }

    private func preferredSpellingLanguage() -> String {
        let available = UITextChecker.availableLanguages
        if let docLang = index.document.frontmatter?.value(forKey: "lang") {
            if available.contains(docLang) { return docLang }
            if let match = available.first(where: { $0.hasPrefix(docLang) }) { return match }
        }
        let preferred: [String] = [
            Locale.current.identifier,
            Locale.current.language.languageCode?.identifier,
            "en_US",
            "en",
        ].compactMap { $0 }
        for candidate in preferred {
            if available.contains(candidate) { return candidate }
            if let match = available.first(where: { $0.hasPrefix(candidate) }) { return match }
        }
        return available.first ?? "en"
    }
}
#endif
