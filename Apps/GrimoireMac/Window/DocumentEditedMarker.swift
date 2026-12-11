import SwiftUI

/// Mirrors the document's unsaved state onto the window, so the close button shows the
/// standard edited dot.
struct DocumentEditedMarker: NSViewRepresentable {
    let isEdited: Bool

    func makeNSView(context: Context) -> DocumentEditedMarkerView { DocumentEditedMarkerView() }

    func updateNSView(_ view: DocumentEditedMarkerView, context: Context) {
        view.isEdited = isEdited
    }
}
