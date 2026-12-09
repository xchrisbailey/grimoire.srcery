import Foundation
import GrimoireCore

/// Platform-neutral block menu planning and block actions: `/` at the start of a block or
/// after whitespace opens the menu, typing filters it, choosing inserts or turns the block
/// and removes `/query`, and block actions move, duplicate, convert, or delete blocks.
extension EditorCore {
    private static let recentKey = "grimoire.recentSpells"

    public var recentBlockCommands: [String] {
        get { defaults.stringArray(forKey: Self.recentKey) ?? [] }
        set { defaults.set(Array(newValue.prefix(5)), forKey: Self.recentKey) }
    }

    /// Items on offer: the standard blocks (excluding image insert when no picker is wired),
    /// plus the AI actions when enabled.
    public var availableSpells: [Spell] {
        let standard = Spellbook.standard.filter { $0.id != "image" || onPickImage != nil }
        return standard + (intelligenceEnabled ? Spellbook.intelligence : [])
    }

    // MARK: - Block Menu Planning

    /// Whether a `/` at `offset` should open the block menu: at a block's start or after
    /// whitespace, and not in frontmatter, code, HTML, tables, or a link or URL.
    public func canOpenBlockMenu(at offset: Int) -> Bool {
        let text = textView.editorText as NSString
        guard offset < text.length, text.character(at: offset) == UInt16(UInt8(ascii: "/")),
            offset >= index.bodyStart || index.frontmatterRange == nil
        else { return false }
        if offset > 0 {
            let previous = text.character(at: offset - 1)
            guard previous == 32 || previous == 9 || previous == 10 || previous == 13 else { return false }
        }
        guard let position = index.blockIndex(at: offset) else { return true }
        switch index.blocks[position].kind {
        case .codeBlock, .html, .mdx, .table, .linkDefinitions: return false
        default: break
        }
        let source = index.sourceRange(of: position)
        guard source.contains(offset) else { return true }
        let relative = offset - source.lowerBound
        let spans = InlineScanner.scan(text.substring(with: NSRange(source)))
        return !spans.contains { span in
            switch span.kind {
            case .code, .autolink: span.range.contains(relative)
            case .link, .image: span.markers.last?.contains(relative) ?? false
            default: false
            }
        }
    }

    public func openBlockMenu(at offset: Int) {
        guard canOpenBlockMenu(at: offset) else { return }
        blockMenuSession = BlockMenuSession(start: offset, mode: .blocks, hasSlash: true)
        blockMenu.onChoose = { [weak self] position in self?.chooseBlockMenuItem(position) }
        updateBlockMenu()
    }

    /// Opens the block menu at the current caret without requiring a typed `/`.
    public func openBlockMenu() {
        let caret = textView.editorSelection.location
        blockMenuSession = BlockMenuSession(start: caret, mode: .blocks, hasSlash: false)
        blockMenu.onChoose = { [weak self] position in self?.chooseBlockMenuItem(position) }
        updateBlockMenu()
    }

    /// Refilters the menu from what's been typed since the `/`, or closes it when the
    /// typing has moved on.
    public func updateBlockMenu() {
        guard let session = blockMenuSession else { return }
        let text = textView.editorText as NSString
        let caret = textView.editorSelection.location
        let hasLeadingSlash = session.mode == .blocks && session.hasSlash
        let queryStart = hasLeadingSlash ? session.start + 1 : session.start
        guard caret >= queryStart,
            !hasLeadingSlash
                || (session.start < text.length && text.character(at: session.start) == UInt16(UInt8(ascii: "/")))
        else { return closeBlockMenu() }
        let query = text.substring(with: NSRange(location: queryStart, length: caret - queryStart))
        guard query.rangeOfCharacter(from: .whitespacesAndNewlines) == nil, query.count <= 24 else {
            return closeBlockMenu()
        }
        blockMenu.query = query
        refreshBlockMenuWording()
        switch session.mode {
        case .blocks:
            blockMenu.items = Spellbook.matching(query, in: availableSpells, recent: recentBlockCommands).map {
                BlockMenuModel.Item(id: $0.id, title: $0.title, subtitle: $0.subtitle, icon: $0.icon, hint: $0.hint)
            }
            blockMenu.intelligenceUnavailableMessage = intelligenceUnavailableMessage
            blockMenu.showsIntelligenceUnavailableNote =
                !intelligenceEnabled && intelligenceUnavailableMessage != nil
                && (query.isEmpty || !Spellbook.matching(query, in: Spellbook.intelligence).isEmpty)
        case .translation:
            let lowered = query.lowercased()
            blockMenu.title = String(localized: "Translate into")
            blockMenu.items = Spellbook.translationLanguages
                .filter { lowered.isEmpty || $0.lowercased().hasPrefix(lowered) }
                .map { BlockMenuModel.Item(id: $0, title: $0, subtitle: "", icon: nil, hint: "") }
            blockMenu.showsIntelligenceUnavailableNote = false
        case .language:
            let lowered = query.lowercased()
            blockMenu.title = String(localized: "Language")
            blockMenu.items = Spellbook.languages
                .filter { lowered.isEmpty || $0.hasPrefix(lowered) || $0.contains(lowered) }
                .sorted { ($0.hasPrefix(lowered) ? 0 : 1) < ($1.hasPrefix(lowered) ? 0 : 1) }
                .map { BlockMenuModel.Item(id: $0, title: $0, subtitle: "", icon: nil, hint: "") }
            blockMenu.showsIntelligenceUnavailableNote = false
        }
        blockMenu.selected = 0
        blockMenu.isOpen = true
        onBlockMenuShow?(session.start)
    }

    /// Retitles an open menu and its footer after a wording change; what it lists stays put.
    public func refreshBlockMenuWording() {
        guard let session = blockMenuSession else { return }
        blockMenu.wording = wording
        if session.mode == .blocks {
            blockMenu.title = Phrase.blockMenuTitle.text(in: wording)
        }
    }

    public func closeBlockMenu() {
        blockMenuSession = nil
        blockMenu.isOpen = false
        blockMenu.query = ""
        blockMenu.showsIntelligenceUnavailableNote = false
        onBlockMenuClose?()
    }

    public func closeBlockMenuIfCaretLeft() {
        guard let session = blockMenuSession else { return }
        let selection = textView.editorSelection
        let end = session.start + 1 + 24
        if selection.length > 0 || selection.location < session.start || selection.location > end {
            closeBlockMenu()
        }
    }

    public func chooseBlockMenuItem(_ position: Int) {
        guard let session = blockMenuSession, blockMenu.items.indices.contains(position) else { return }
        let item = blockMenu.items[position]
        let caret = textView.editorSelection.location
        closeBlockMenu()
        switch session.mode {
        case .blocks:
            guard let spell = availableSpells.first(where: { $0.id == item.id }) else { return }
            if spell.effect == .intelligence {
                castIntelligenceSpell(spell, trigger: session.start..<caret)
            } else {
                cast(spell, trigger: session.start..<caret)
            }
        case .translation(let trigger):
            castIntelligence(named: "translate", trigger: trigger.lowerBound..<caret, language: item.id)
        case .language(let codeLine):
            // `codeLine` was measured before any language was typed, so the code line now
            // starts the language's length after it.
            let target = codeLine + item.id.utf16.count
            apply(TextEdit(range: session.start..<caret, replacement: item.id, selection: target..<target))
        }
    }

    public func cast(_ spell: Spell, trigger: Range<Int>) {
        let result = SpellCaster(text: textView.editorText, trigger: trigger).cast(spell)
        apply(result.edit, actionName: Phrase.insert(block: spell.title, in: wording))
        recentBlockCommands = [spell.id] + recentBlockCommands.filter { $0 != spell.id }
        switch result.followUp {
        case .none:
            break
        case .pickLanguage(let fenceEnd, let codeLine):
            blockMenuSession = BlockMenuSession(start: fenceEnd, mode: .language(codeLine: codeLine))
            blockMenu.onChoose = { [weak self] position in self?.chooseBlockMenuItem(position) }
            updateBlockMenu()
        case .pickImage(let offset):
            onPickImage?(offset)
        }
    }

    public func castIntelligenceSpell(_ spell: Spell, trigger: Range<Int>) {
        recentBlockCommands = [spell.id] + recentBlockCommands.filter { $0 != spell.id }
        if spell.id == "translate" {
            // Ask which language first; what's typed after the command filters the list.
            blockMenuSession = BlockMenuSession(start: trigger.upperBound, mode: .translation(trigger: trigger))
            blockMenu.onChoose = { [weak self] position in self?.chooseBlockMenuItem(position) }
            updateBlockMenu()
            return
        }
        castIntelligence(named: spell.id, trigger: trigger)
    }

    public func castIntelligence(named command: String, trigger: Range<Int>, language: String? = nil) {
        let plan = IntelligencePlanner(text: textView.editorText, index: index)
            .plan(command, trigger: trigger, language: language)
        onIntelligence?(plan)
    }

    // MARK: - Block & Task Actions

    /// Flips the checkbox on the task line starting at `offset`, as an undoable edit.
    public func toggleTask(at offset: Int) {
        let text = textView.editorText as NSString
        let line = text.lineRange(for: NSRange(location: offset, length: 0))
        let selection = textView.editorSelection
        guard
            let edit = BlockEditing.toggleTask(
                onLine: line, in: text, selection: selection.location..<NSMaxRange(selection))
        else { return }
        apply(edit, actionName: String(localized: "Toggle Task"))
    }

    /// Selects the whole block at `offset`.
    public func selectBlock(at offset: Int) {
        guard let position = index.blockIndex(at: offset) else { return }
        textView.editorSelection = NSRange(index.sourceRange(of: position))
    }

    public func moveBlock(_ source: Int, to destination: Int) {
        perform(editing.moveBlock(source, to: destination), actionName: String(localized: "Move Block"))
    }

    public func duplicateBlock(_ position: Int) {
        placeCaret(in: position)
        perform(editing.duplicateBlock(), actionName: String(localized: "Duplicate Block"))
    }

    public func deleteBlock(_ position: Int) {
        perform(editing.deleteBlock(position), actionName: String(localized: "Delete Block"))
    }

    public func convertBlock(_ position: Int, to kind: BlockKind) {
        placeCaret(in: position)
        perform(editing.convert(position, to: kind), actionName: String(localized: "Turn Into"))
    }

    private func placeCaret(in position: Int) {
        let source = index.sourceRange(of: position)
        let selection = textView.editorSelection
        if !source.contains(selection.location) {
            textView.editorSelection = NSRange(location: source.upperBound, length: 0)
        }
    }
}
