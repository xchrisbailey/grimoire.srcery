import AppKit
import GrimoireCore
import GrimoireShell

@MainActor
private final class MacWindowHost {
    weak var window: NSWindow?
    var closeBridge: WindowCloseBridge?
}

@MainActor
extension WindowState {
    private var macHost: MacWindowHost {
        if let existing = platformHost as? MacWindowHost { return existing }
        let host = MacWindowHost()
        platformHost = host
        return host
    }

    var hostWindow: NSWindow? {
        get { (platformHost as? MacWindowHost)?.window }
        set { macHost.window = newValue }
    }

    /// Lets the user pick folders to bind to this window's project, then offers to alias
    /// each new one.
    func bindFolders() {
        guard projectID != nil else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = Phrase.addFolderConfirmation.text(in: preferences.wording)
        guard panel.runModal() == .OK else { return }
        bindFolders(panel.urls)
    }

    /// Sends an action to the editor, as a menu item would.
    func sendToEditor(_ action: Selector) {
        DispatchQueue.main.async { [editor] in
            editor.focusEditor()
            NSApp.sendAction(action, to: nil, from: nil)
        }
    }

    /// Runs one of the Find menu's actions on the editor.
    func sendFindAction(_ action: NSTextFinder.Action) {
        let item = NSMenuItem()
        item.tag = action.rawValue
        DispatchQueue.main.async { [editor] in
            editor.focusEditor()
            NSApp.sendAction(#selector(NSTextView.performFindPanelAction(_:)), to: nil, from: item)
        }
    }

    func attach(to host: NSWindow?) {
        guard let host else { return }
        let storage = macHost
        storage.window = host
        if let closeBridge = storage.closeBridge, host.delegate === closeBridge { return }
        let bridge = WindowCloseBridge(state: self, forwarding: host.delegate)
        storage.closeBridge = bridge
        host.delegate = bridge
    }
}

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
