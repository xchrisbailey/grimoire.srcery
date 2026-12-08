import GrimoireCore
import GrimoireShell
import SwiftUI

/// Hardware-keyboard shortcuts supported on iPhone: Command Palette (⌘K),
/// Quick Open (⌘P), and Jump to Heading (⌘⇧J), using the Mac's defaults.
enum PhoneHardwareShortcut: CaseIterable, Identifiable, Sendable {
    case commandPalette
    case quickOpen
    case jumpToHeading

    var id: Self { self }

    var action: ShortcutAction {
        switch self {
        case .commandPalette: .incantations
        case .quickOpen: .openQuickly
        case .jumpToHeading: .jumpToHeading
        }
    }

    var defaultCombo: KeyCombo {
        action.defaultCombo
    }

    var keyboardShortcut: KeyboardShortcut {
        defaultCombo.keyboardShortcut
    }

    var palette: GrimoireShell.Palette {
        switch self {
        case .commandPalette: .incantations
        case .quickOpen: .summon
        case .jumpToHeading: .headings
        }
    }

    func title(in wording: Wording) -> String {
        switch self {
        case .commandPalette: Phrase.commandPaletteItem.text(in: wording)
        case .quickOpen: Phrase.openQuicklyTitle.text(in: wording)
        case .jumpToHeading: String(localized: "Jump to Heading…")
        }
    }

    @MainActor
    func isEnabled(for window: WindowState?) -> Bool {
        guard let window else { return false }
        switch self {
        case .commandPalette: return true
        case .quickOpen: return window.project != nil
        case .jumpToHeading: return window.document != nil
        }
    }

    @MainActor
    func perform(in window: WindowState?) {
        guard isEnabled(for: window) else { return }
        window?.showPalette(palette)
    }
}
