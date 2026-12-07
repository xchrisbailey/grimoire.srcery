#if os(macOS)
import AppKit
import GrimoireCore

/// The AI spells and selection actions (#19): the editor works out what each reads and where
/// its result goes, and the app runs the model and streams the result back in.
extension EditorController {
    /// Spells on offer: the standard ones, plus the AI spells when the model can run.
    var availableSpells: [Spell] { core.availableSpells }

    func castIntelligence(_ spell: Spell, trigger: Range<Int>) {
        core.castIntelligenceSpell(spell, trigger: trigger)
    }

    public func castIntelligence(named command: String, trigger: Range<Int>, language: String? = nil) {
        core.castIntelligence(named: command, trigger: trigger, language: language)
    }

    /// Runs a selection action: rewrite, shorten, expand or explain.
    public func runIntelligenceAction(_ action: String) {
        core.runIntelligenceAction(action)
    }

    /// The actions that make sense for the selection, as menu items.
    func intelligenceMenuItems() -> [NSMenuItem] {
        menuItems(from: core.intelligenceMenuItems())
    }

    /// ⌥⌘J: the selection actions in a menu at the selection.
    func showIntelligenceMenu() -> Bool {
        let items = intelligenceMenuItems()
        guard !items.isEmpty else { return false }
        let menu = NSMenu()
        for item in items { menu.addItem(item) }
        let selection = textView.selectedRange()
        let screen = textView.firstRect(
            forCharacterRange: NSRange(location: selection.location, length: 0), actualRange: nil)
        guard let window = textView.window else { return false }
        let point = textView.convert(window.convertFromScreen(screen).origin, from: nil)
        menu.popUp(positioning: nil, at: CGPoint(x: point.x, y: point.y + 4), in: textView)
        return true
    }
}
#endif
