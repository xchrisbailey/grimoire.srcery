#if os(macOS)
import AppKit
import GrimoireCore
import UniformTypeIdentifiers

/// The Spells menu on macOS: delegates planning and state to `core` and presents the
/// floating `NSPanel` and image picker.
extension EditorController {
    var recentSpells: [String] {
        get { core.recentBlockCommands }
        set { core.recentBlockCommands = newValue }
    }

    func canCastSpell(at offset: Int) -> Bool {
        core.canOpenBlockMenu(at: offset)
    }

    func openSpells(at offset: Int) {
        core.openBlockMenu(at: offset)
    }

    func updateSpells() {
        core.updateBlockMenu()
    }

    func refreshSpellsWording() {
        core.refreshBlockMenuWording()
    }

    func showSpellsMenu(anchor: Int) {
        guard let window = textView.window else { return }
        let rect = textView.firstRect(forCharacterRange: NSRange(location: anchor, length: 0), actualRange: nil)
        spellsMenu.show(at: rect, in: window)
    }

    func closeSpells() {
        core.closeBlockMenu()
    }

    func closeSpellsIfCaretLeft() {
        core.closeBlockMenuIfCaretLeft()
    }

    // MARK: - Keys

    func handleSpellsCommand(_ selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveUp(_:)):
            spellsMenu.moveSelection(by: -1)
        case #selector(NSResponder.moveDown(_:)):
            spellsMenu.moveSelection(by: 1)
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
            guard !spellsMenu.model.items.isEmpty else {
                closeSpells()
                return false
            }
            chooseSpell(spellsMenu.model.selected)
        case #selector(NSResponder.cancelOperation(_:)):
            if case .language(let codeLine) = spellSession?.mode {
                let typed = textView.selectedRange().location - (spellSession?.start ?? 0)
                closeSpells()
                textView.setSelectedRange(NSRange(location: codeLine + max(0, typed), length: 0))
            } else {
                closeSpells()
            }
        default:
            return false
        }
        return true
    }

    // MARK: - Casting

    func chooseSpell(_ position: Int) {
        core.chooseBlockMenuItem(position)
    }

    func cast(_ spell: Spell, trigger: Range<Int>) {
        core.cast(spell, trigger: trigger)
    }

    func pickImage(insertingAt offset: Int) {
        guard let assets = assetsFolder else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let file = panel.url else { return }
        let copy: URL
        do {
            copy = try copyIntoAssets(file, assets: assets)
        } catch {
            onImageError?(ImageSaveError(underlying: error))
            return
        }
        let markdown = imageLink(copy)
        let end = offset + markdown.utf16.count
        apply(TextEdit(range: offset..<offset, replacement: markdown, selection: end..<end))
        imagesAdded([copy])
    }
}
#endif
