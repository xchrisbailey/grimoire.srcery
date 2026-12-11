import AppKit
import GrimoireShell

/// SwiftUI still receives its delegate callbacks; only the release decision is interposed.
@MainActor final class WindowCloseBridge: NSObject, NSWindowDelegate {
    private weak var state: WindowState?
    private let original: (any NSWindowDelegate)?
    private var isClosing = false

    init(state: WindowState, forwarding original: (any NSWindowDelegate)?) {
        self.state = state
        self.original = original
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if original?.windowShouldClose?(sender) == false { return false }
        guard let state else { return true }
        if state.canCloseImmediately { return true }
        guard !isClosing else { return false }
        isClosing = true
        Task { @MainActor [weak self, weak sender] in
            guard let self else { return }
            defer { self.isClosing = false }
            guard let state = self.state else { return }
            guard await state.prepareWindowClose() else { return }
            if let sender {
                sender.close()
            } else {
                await state.close()
            }
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        if let state {
            state.presentationID = nil
            state.hostWindow = nil
            if !state.closeIfClean() {
                Task { await state.close() }
            }
        }
        original?.windowWillClose?(notification)
    }

    override nonisolated func responds(to selector: Selector!) -> Bool {
        MainActor.assumeIsolated {
            super.responds(to: selector) || original?.responds(to: selector) == true
        }
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        original
    }
}
