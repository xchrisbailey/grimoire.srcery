import CoreTransferable
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The share button in the title bar: the file itself, or the page as a PDF.
struct ShareMenu: View {
    let window: WindowState
    let document: OpenDocument

    var body: some View {
        Menu {
            ShareLink(item: document.url) {
                Label("Share File…", systemImage: "doc")
            }
            ShareLink(
                item: SharedPDF(name: document.url.deletingPathExtension().lastPathComponent) {
                    try await window.makePDF()
                },
                preview: SharePreview(document.url.deletingPathExtension().lastPathComponent + ".pdf")
            ) {
                Label("Share as PDF…", systemImage: "doc.richtext")
            }
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .help(Text("Share the file, or the page as a PDF"))
    }
}
