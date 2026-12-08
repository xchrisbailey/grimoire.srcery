import GrimoireCore
import GrimoireShell
import SwiftUI

/// One menu command button for an iPhone hardware-keyboard shortcut.
struct PhoneCommandButton: View {
    let shortcut: PhoneHardwareShortcut
    let window: WindowState?
    let wording: Wording

    var body: some View {
        Button(shortcut.title(in: wording), action: perform)
            .keyboardShortcut(shortcut.keyboardShortcut)
            .disabled(!shortcut.isEnabled(for: window))
    }

    private func perform() {
        shortcut.perform(in: window)
    }
}
