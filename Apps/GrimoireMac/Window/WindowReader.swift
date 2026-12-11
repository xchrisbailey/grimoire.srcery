import SwiftUI

/// Hands the window that hosts a view to `onWindow`, once per window.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WindowReaderView {
        let view = WindowReaderView()
        view.coordinator = context.coordinator
        context.coordinator.onWindow = onWindow
        return view
    }

    func updateNSView(_ view: WindowReaderView, context: Context) {
        context.coordinator.onWindow = onWindow
        context.coordinator.report(view.window)
    }

    /// Holds the handler and the window last handed over, so an update that leaves the
    /// hosting window alone doesn't mutate the state being observed.
    @MainActor
    final class Coordinator {
        var onWindow: ((NSWindow?) -> Void)?
        private weak var lastReportedWindow: NSWindow?

        func report(_ window: NSWindow?) {
            guard let window, window !== lastReportedWindow else { return }
            lastReportedWindow = window
            let handler = onWindow
            // Leave the synchronous view update before the handler mutates window state.
            Task { @MainActor in handler?(window) }
        }
    }

    final class WindowReaderView: NSView {
        weak var coordinator: Coordinator?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            coordinator?.report(window)
        }
    }
}
