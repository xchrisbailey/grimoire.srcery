import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// One window: the project sidebar and the editor.
struct ContentView: View {
    @Environment(ProjectLibrary.self) private var library
    @State private var window: WindowState?

    var body: some View {
        Group {
            if let error = library.loadError {
                ContentUnavailableView {
                    Label("Projects couldn’t be loaded", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(
                        "Your projects file is unchanged. Repair it or restore a compatible backup, then retry."
                    )
                    Text(error.localizedDescription)
                } actions: {
                    Button("Retry", action: ExternalOpens.shared.retryLibraryLoad)
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([library.storageURL])
                    }
                }
            } else if let window {
                WindowContent(window: window)
                    .background { WindowReader { window.attach(to: $0) } }
            } else {
                Colors.bg
            }
        }
        .frame(minWidth: 640, minHeight: 400)
        .onAppear(perform: attachWindow)
    }

    /// The block a failed native close left in place, or a new window, once the view appears.
    private func attachWindow() {
        if window == nil { window = ExternalOpens.shared.reclaimBlocked() ?? ExternalOpens.shared.makeWindow() }
        ThemeLibrary.shared.applyAppearance()
    }
}
