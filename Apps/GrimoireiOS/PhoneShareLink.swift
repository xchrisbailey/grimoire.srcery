import GrimoireCore
import GrimoireEditor
import SwiftUI

/// One format's share link in the page toolbar's menu.
struct PhoneShareLink: View {
    let format: PageExportFormat
    let document: OpenDocument
    let isDark: Bool
    let preferences: Preferences

    var body: some View {
        let filename = format.filename(for: document.url)
        let preview = SharePreview(filename, image: Image(systemName: format.systemImage))
        let makeFile = PhoneShareMenu.makeFile(
            for: format,
            document: document,
            isDark: isDark,
            preferences: preferences)
        switch format {
        case .markdown:
            ShareLink(item: SharedExportFile<MarkdownExportType>(make: makeFile), preview: preview) {
                Label(format.title, systemImage: format.systemImage)
            }
        case .html:
            ShareLink(item: SharedExportFile<HTMLExportType>(make: makeFile), preview: preview) {
                Label(format.title, systemImage: format.systemImage)
            }
        case .pdf:
            ShareLink(item: SharedExportFile<PDFExportType>(make: makeFile), preview: preview) {
                Label(format.title, systemImage: format.systemImage)
            }
        }
    }
}
