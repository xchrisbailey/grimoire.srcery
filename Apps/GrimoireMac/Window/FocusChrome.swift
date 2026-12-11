import SwiftUI

/// In focus mode the title bar goes transparent and its buttons fade until the pointer
/// comes near them.
struct FocusChrome: NSViewRepresentable {
    let isFocused: Bool

    func makeNSView(context: Context) -> FocusChromeView { FocusChromeView() }

    func updateNSView(_ view: FocusChromeView, context: Context) {
        view.isFocused = isFocused
    }
}
