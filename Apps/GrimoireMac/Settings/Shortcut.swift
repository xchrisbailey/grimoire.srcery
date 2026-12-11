import Foundation
import GrimoireCore
import GrimoireEditor

/// A shortcut as Settings lists it.
struct Shortcut: Identifiable {
    struct Group: Identifiable {
        var title: LocalizedStringResource
        var shortcuts: [Shortcut]

        /// The section's name, unique among the groups Settings shows.
        var id: String { title.sourceKey }
    }

    /// The command's name, unique among the shortcuts in one group.
    var id: String { title.sourceKey }

    var title: LocalizedStringResource
    var keys: String
    /// Set for shortcuts Settings can change.
    var action: ShortcutAction?

    init(_ title: LocalizedStringResource, _ keys: String) {
        self.title = title
        self.keys = keys
    }

    init(_ action: ShortcutAction, in wording: Wording) {
        self.title = action.title(in: wording)
        self.keys = action.defaultCombo.display
        self.action = action
    }

    /// Fixed shortcuts a recorded one mustn't take, with what they do.
    static func fixedTitle(for combo: KeyCombo, in wording: Wording) -> LocalizedStringResource? {
        let reserved: [(KeyCombo, LocalizedStringResource)] = [
            (KeyCombo("q"), "Quit Grimoire"), (KeyCombo("h"), "Hide Grimoire"),
            (KeyCombo("m"), "Minimize"), (KeyCombo(","), "Settings…"),
            (KeyCombo("z"), "Undo"), (KeyCombo("z", [.shift, .command]), "Redo"),
            (KeyCombo("x"), "Cut"), (KeyCombo("c"), "Copy"),
            (KeyCombo("v"), "Paste"), (KeyCombo("a"), "Select All"),
            (KeyCombo("s", [.control, .command]), "Toggle Sidebar"),
        ]
        if let match = reserved.first(where: { $0.0 == combo }) { return match.1 }
        return groups(in: wording).flatMap(\.shortcuts).first { $0.action == nil && $0.keys == combo.display }?.title
    }

    /// The rows in the current wording, built each time so a flip updates the list.
    static func groups(in wording: Wording) -> [Group] {
        [
            fileGroup(in: wording), viewGroup(in: wording), findAndGoGroup(in: wording),
            intelligenceGroup(in: wording), blocksGroup(in: wording), tablesGroup(in: wording),
        ]
    }

    private static func fileGroup(in wording: Wording) -> Group {
        Group(
            title: LocalizedStringResource("File"),
            shortcuts: [
                Shortcut(.newFile, in: wording),
                Shortcut(.newWindow, in: wording),
                Shortcut(.newProject, in: wording),
                Shortcut(.addFolder, in: wording),
                Shortcut(.save, in: wording),
                Shortcut(.close, in: wording),
                Shortcut(.print, in: wording),
                Shortcut(.copyRichText, in: wording),
            ])
    }

    private static func viewGroup(in wording: Wording) -> Group {
        Group(
            title: LocalizedStringResource("View"),
            shortcuts: [
                Shortcut("Toggle Sidebar", "⌃⌘S"),
                Shortcut(.rawSource, in: wording),
                Shortcut(.focusMode, in: wording),
                Shortcut("Settings…", "⌘,"),
            ])
    }

    private static func findAndGoGroup(in wording: Wording) -> Group {
        Group(
            title: LocalizedStringResource("Find and go"),
            shortcuts: [
                Shortcut("Find…", "⌘F"),
                Shortcut("Find and Replace…", "⌥⌘F"),
                Shortcut("Find Next", "⌘G"),
                Shortcut("Find Previous", "⇧⌘G"),
                Shortcut("Use Selection for Find", "⌘E"),
                Shortcut(.findInProject, in: wording),
                Shortcut(.openQuickly, in: wording),
                Shortcut(.jumpToHeading, in: wording),
                Shortcut(.incantations, in: wording),
            ])
    }

    private static func intelligenceGroup(in wording: Wording) -> Group {
        Group(
            title: LocalizedStringResource("Intelligence"),
            shortcuts: [
                Shortcut(.askProject, in: wording),
                Shortcut(.writingTools, in: wording),
                Shortcut("Keep a response", "↩"),
                Shortcut("Stop or discard a response", "esc"),
            ])
    }

    private static func blocksGroup(in wording: Wording) -> Group {
        Group(
            title: LocalizedStringResource("Blocks"),
            shortcuts: [
                Shortcut(
                    wording == .plain
                        ? LocalizedStringResource("Insert a block") : LocalizedStringResource("Spells"), "/"),
                Shortcut("Line break in a block", "⇧↩"),
                Shortcut("Indent or outdent a list item", "⇥  ⇧⇥"),
                Shortcut("Move Block", "⌥⇧↑  ⌥⇧↓"),
                Shortcut(.duplicateBlock, in: wording),
                Shortcut(.toggleTask, in: wording),
                Shortcut("Select the block", "esc"),
                Shortcut("Open a link", "⌘-click"),
            ])
    }

    private static func tablesGroup(in wording: Wording) -> Group {
        Group(
            title: LocalizedStringResource("Tables"),
            shortcuts: [
                Shortcut("Next Cell", "⇥"),
                Shortcut("Previous Cell", "⇧⇥"),
                Shortcut("Next Row", "↩"),
            ])
    }
}
