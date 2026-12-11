import AppKit
import Bedrock
import GrimoireCore
import GrimoireEditor
import SwiftUI

/// Settings › Shortcuts: click a menu command's shortcut to record a new one. Shortcuts
/// that belong to macOS or to typing are listed but fixed.
struct ShortcutSettings: View {
    @Environment(Preferences.self) private var preferences
    @State private var recording: ShortcutAction?
    @State private var problem: LocalizedStringResource?

    /// Shown under the shortcuts while nothing is wrong.
    private static var recorderHelp: LocalizedStringResource {
        LocalizedStringResource("While recording, Delete removes the shortcut and Escape cancels.")
    }

    var body: some View {
        Form {
            ForEach(Shortcut.groups(in: preferences.wording)) { group in
                Section(group.title) {
                    ForEach(group.shortcuts) { shortcut in
                        LabeledContent(shortcut.title) {
                            if let action = shortcut.action {
                                ShortcutRecorder(
                                    action: action, title: shortcut.title, combo: preferences.shortcut(for: action),
                                    isRecording: recording == action,
                                    begin: { begin(action) }, finish: { finish(action, with: $0) })
                            } else {
                                Text(shortcut.keys)
                                    .bedrockType(.caption.numeric)
                                    .foregroundStyle(Colors.textMuted)
                            }
                        }
                    }
                }
            }
            Section {
                Button("Restore Default Shortcuts") {
                    recording = nil
                    problem = nil
                    preferences.resetShortcuts()
                }
                .disabled(preferences.shortcutOverrides.isEmpty)
            } footer: {
                Text(problem ?? Self.recorderHelp)
                    .foregroundStyle(problem == nil ? Colors.textMuted : Colors.dangerText)
            }
        }
        .formStyle(.grouped)
        .frame(minHeight: 480)
        .onDisappear { recording = nil }
        // A conflict message names a command in the wording it was found in; drop it on a flip.
        .onChange(of: preferences.wording) { problem = nil }
    }

    private func begin(_ action: ShortcutAction) {
        problem = nil
        recording = recording == action ? nil : action
    }

    /// Takes the recorder's result: `.cancel` changes nothing, `.clear` removes the
    /// shortcut, and a combo replaces it unless something else already uses it.
    private func finish(_ action: ShortcutAction, with result: ShortcutRecorder.Result) {
        recording = nil
        switch result {
        case .cancel:
            problem = nil
        case .clear:
            problem = nil
            preferences.setShortcut(nil, for: action)
        case .combo(let combo):
            if !combo.isMenuShortcut {
                problem = LocalizedStringResource("Shortcuts need ⌘ or ⌃, so typing never sets them off.")
            } else if let other = preferences.action(using: combo, except: action) {
                problem = LocalizedStringResource(
                    "\(combo.display) is already used for \(other.title(in: preferences.wording)).")
            } else if let fixed = Shortcut.fixedTitle(for: combo, in: preferences.wording) {
                problem = LocalizedStringResource("\(combo.display) is already used for \(fixed).")
            } else {
                problem = nil
                preferences.setShortcut(combo, for: action)
            }
        }
    }
}

/// The current shortcut as a button; clicked, it waits for the next key press.
private struct ShortcutRecorder: View {
    enum Result {
        case cancel, clear
        case combo(KeyCombo)
    }

    let action: ShortcutAction
    let title: LocalizedStringResource
    let combo: KeyCombo?
    let isRecording: Bool
    let begin: () -> Void
    let finish: (Result) -> Void
    @State private var monitor: Any?

    var body: some View {
        Button(action: begin) {
            Text(label)
                .bedrockType(.caption.numeric)
                .foregroundStyle(isRecording ? Colors.primaryText : Colors.text)
                .frame(minWidth: 72)
                .padding(.horizontal, Space.s2)
                .padding(.vertical, Space.s1)
                .background(Colors.bgSubtle, in: .rect(cornerRadius: Radius.sm))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .strokeBorder(isRecording ? Colors.primary : Colors.border)
                }
        }
        .buttonStyle(.plain)
        .help(Text("Click, then press the new shortcut"))
        .accessibilityLabel(Text(LocalizedStringResource("\(title) shortcut")))
        .accessibilityValue(Text(isRecording ? label : combo?.display ?? String(localized: "None")))
        .onChange(of: isRecording, initial: true) { _, isOn in isOn ? startMonitoring() : stopMonitoring() }
        .onDisappear(perform: stopMonitoring)
        .contextMenu {
            if combo != action.defaultCombo {
                Button("Use Default (\(action.defaultCombo.display))") {
                    finish(.combo(action.defaultCombo))
                }
            }
            if combo != nil {
                Button("Remove Shortcut") { finish(.clear) }
            }
        }
    }

    private var label: String {
        if isRecording { return String(localized: "Type shortcut…") }
        return combo?.display ?? String(localized: "None")
    }

    private func startMonitoring() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let combo = KeyCombo(event: event)
            if combo == KeyCombo(.escape, []) {
                finish(.cancel)
            } else if combo == KeyCombo(.delete, []) || combo == KeyCombo(.forwardDelete, []) {
                finish(.clear)
            } else if let combo {
                finish(.combo(combo))
            }
            return nil
        }
    }

    private func stopMonitoring() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

extension ShortcutAction {
    /// The command's name, as its menu item or Settings writes it.
    func title(in wording: Wording) -> LocalizedStringResource {
        if let baseTitle { return baseTitle }
        return wording == .plain
            ? LocalizedStringResource("Command Palette…") : LocalizedStringResource("Incantations…")
    }

    /// The name both wordings share; nil for the command palette, whose title changes.
    private var baseTitle: LocalizedStringResource? {
        switch self {
        case .newFile: LocalizedStringResource("New File")
        case .newWindow: LocalizedStringResource("New Window")
        case .newProject: LocalizedStringResource("New Project…")
        case .addFolder: LocalizedStringResource("Add Folder…")
        case .openQuickly: LocalizedStringResource("Open Quickly…")
        case .save: LocalizedStringResource("Save")
        case .close: LocalizedStringResource("Close")
        case .print: LocalizedStringResource("Print…")
        case .copyRichText: LocalizedStringResource("Copy as Rich Text")
        case .findInProject: LocalizedStringResource("Find in Project…")
        case .askProject: LocalizedStringResource("Ask Your Project…")
        case .rawSource: LocalizedStringResource("Raw Source")
        case .focusMode: LocalizedStringResource("Focus Mode")
        case .jumpToHeading: LocalizedStringResource("Jump to Heading…")
        case .incantations: nil
        case .toggleTask: LocalizedStringResource("Toggle Task")
        case .duplicateBlock: LocalizedStringResource("Duplicate Block")
        case .writingTools: LocalizedStringResource("Rewrite, shorten or expand the selection")
        }
    }
}

private extension LocalizedStringResource {
    /// The source key, for list identity. Resolving the text instead would bake in the locale.
    var sourceKey: String { String(describing: key) }
}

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
