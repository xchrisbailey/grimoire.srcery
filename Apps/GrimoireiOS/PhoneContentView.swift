import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Root iPhone scene: handles library load errors and hosts the adaptive split view.
struct PhoneContentView: View {
    let controller: PhoneLibraryController
    @Environment(ProjectLibrary.self) private var library
    @State private var window: WindowState?

    var body: some View {
        Group {
            if let error = library.loadError {
                ContentUnavailableView {
                    Label("Projects couldn’t be loaded", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Your projects file is unchanged. Repair it or restore a compatible backup, then retry.")
                    Text(error.localizedDescription)
                } actions: {
                    Button("Retry") { library.retryLoad() }
                        .buttonStyle(.borderedProminent)
                }
            } else if let window {
                PhoneSplitView(controller: controller, window: window)
            } else {
                Colors.bg
            }
        }
        .preferredColorScheme(preferredColorScheme)
        .onAppear(perform: createWindowIfReady)
        .onChange(of: library.loadError == nil, createWindowIfReady)
    }

    private func createWindowIfReady() {
        if window == nil, library.loadError == nil {
            window = controller.makeWindow()
        }
    }

    private var preferredColorScheme: ColorScheme? {
        switch ThemeLibrary.shared.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
