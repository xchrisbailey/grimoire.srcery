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
                Button("Restore Default Shortcuts", action: restoreDefaults)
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

    private func restoreDefaults() {
        recording = nil
        problem = nil
        preferences.resetShortcuts()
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
