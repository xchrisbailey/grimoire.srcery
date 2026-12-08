import AppKit
import GrimoireCore

/// The alerts shown when a document can't be saved and the window or app wants to let go of it.
/// They run modally because the callers (closing a window, quitting) need the answer at once.
@MainActor enum DiscardPrompt {
    enum Choice { case keepEditing, discard }

    static func ask(about refusal: ReleaseRefusal, name: String) -> Choice {
        run(
            title: DiscardPromptCopy.title(for: name),
            detail: DiscardPromptCopy.detail(for: refusal, name: name),
            destructive: false)
    }

    /// Asked when no copy could be kept, so discarding would lose the changes for good.
    static func confirmLoss(name: String) -> Choice {
        run(
            title: DiscardPromptCopy.lossTitle(for: name),
            detail: DiscardPromptCopy.lossDetail(),
            destructive: true)
    }

    private static func run(title: String, detail: String, destructive: Bool) -> Choice {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = detail
        // The first button is the default, so Return keeps the changes.
        alert.addButton(withTitle: String(localized: "Keep Editing"))
        let discard = alert.addButton(withTitle: String(localized: "Discard Changes"))
        discard.hasDestructiveAction = destructive
        // NSAlert only binds Escape to a button titled Cancel. Escape here must mean Keep Editing.
        let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53 else { return event }
            NSApp.stopModal(withCode: .alertFirstButtonReturn)
            return nil
        }
        defer { escape.map(NSEvent.removeMonitor) }
        // A quit from the Dock can arrive while another app is in front.
        NSApp.activate()
        return alert.runModal() == .alertSecondButtonReturn ? .discard : .keepEditing
    }
}
