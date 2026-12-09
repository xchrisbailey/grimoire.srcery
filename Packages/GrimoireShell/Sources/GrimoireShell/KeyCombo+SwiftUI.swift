import GrimoireCore
import SwiftUI

public extension KeyCombo {
    /// The combo as a SwiftUI menu shortcut.
    var keyboardShortcut: KeyboardShortcut {
        var modifiers: EventModifiers = []
        if self.modifiers.contains(.control) { modifiers.insert(.control) }
        if self.modifiers.contains(.option) { modifiers.insert(.option) }
        if self.modifiers.contains(.shift) { modifiers.insert(.shift) }
        if self.modifiers.contains(.command) { modifiers.insert(.command) }
        return KeyboardShortcut(keyEquivalent, modifiers: modifiers)
    }

    private var keyEquivalent: KeyEquivalent {
        switch named {
        case .return: .return
        case .tab: .tab
        case .space: .space
        case .delete: .delete
        case .forwardDelete: .deleteForward
        case .escape: .escape
        case .upArrow: .upArrow
        case .downArrow: .downArrow
        case .leftArrow: .leftArrow
        case .rightArrow: .rightArrow
        case nil: KeyEquivalent(key.first ?? " ")
        }
    }
}
