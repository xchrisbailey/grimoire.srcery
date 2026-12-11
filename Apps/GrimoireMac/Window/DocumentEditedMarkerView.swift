import AppKit

/// Mirrors the document's unsaved state onto its window, including when the view moves to a
/// window after SwiftUI set the state.
final class DocumentEditedMarkerView: NSView {
    var isEdited = false {
        didSet { if isEdited != oldValue { apply() } }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        apply()
    }

    private func apply() {
        guard let window, window.isDocumentEdited != isEdited else { return }
        window.isDocumentEdited = isEdited
    }
}
