import GrimoireCore
import GrimoireShell
import SwiftUI

/// Hardware-keyboard menu commands for iPhone: Command Palette, Quick Open, and Jump to Heading.
struct PhoneCommands: Commands {
    @FocusedValue(\.windowState) private var window
    /// Redraws the commands when wording changes.
    @AppStorage(Preferences.usesMagicWordingKey) private var usesMagicWording = false

    private var wording: Wording {
        usesMagicWording ? .magic : .plain
    }

    var body: some Commands {
        CommandGroup(after: .newItem) {
            PhoneCommandButton(shortcut: .quickOpen, window: window, wording: wording)
        }
        CommandGroup(after: .sidebar) {
            PhoneCommandButton(shortcut: .jumpToHeading, window: window, wording: wording)
            PhoneCommandButton(shortcut: .commandPalette, window: window, wording: wording)
        }
    }
}
