import GrimoireCore
import SwiftUI

/// Help ▸ Show Diagnostic Reports.
struct DiagnosticCommands: Commands {
    var body: some Commands {
        CommandGroup(after: .help) {
            Button("Show Diagnostic Reports", action: Self.show)
        }
    }

    @MainActor
    private static func show() {
        let store = DiagnosticReportStore.standard
        do {
            try store.ensureFolder()
        } catch {
            let alert = NSAlert()
            alert.messageText = String(localized: "Can't open the diagnostic reports folder")
            alert.informativeText = error.localizedDescription
            alert.runModal()
            return
        }
        NSWorkspace.shared.open(store.folder)
    }
}
