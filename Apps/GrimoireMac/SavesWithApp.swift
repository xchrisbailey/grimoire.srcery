import GrimoireShell
import SwiftUI

/// Saves the open file as the app or window loses focus or quits, and rechecks the disk
/// when the app comes back.
struct SavesWithApp: ViewModifier {
    let window: WindowState

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
                Task { await window.save() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                window.saveSync()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
                // Only this window losing key saves its page, not every other window's.
                guard let resigning = notification.object as? NSWindow, resigning === window.hostWindow else { return }
                Task { await window.save() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                window.refreshLooseFiles()
                Task { await window.document?.checkDisk() }
            }
    }
}
