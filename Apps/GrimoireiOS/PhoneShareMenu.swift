import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// The iPhone page toolbar's Share menu, offering Markdown, HTML, and paginated PDF via `ShareLink`.
struct PhoneShareMenu: View {
    let window: WindowState
    /// The page to share; nil uses the window's open page.
    var document: OpenDocument?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let document = document ?? window.document {
            let wording = window.preferences.wording
            Menu {
                ForEach(PageExportFormat.allCases) { format in
                    PhoneShareLink(
                        format: format, document: document, isDark: colorScheme == .dark,
                        preferences: window.preferences)
                }
            } label: {
                Label(
                    PhonePageToolbarAction.share.title(for: window.editorMode, wording: wording),
                    systemImage: PhonePageToolbarAction.share.systemImage(
                        for: window.editorMode, wording: wording))
            }
        }
    }

    /// Builds the export when the share runs, so reading the page's text never subscribes
    /// the toolbar to typing.
    static func makeFile(
        for format: PageExportFormat,
        document: OpenDocument,
        isDark: Bool,
        preferences: Preferences,
        directory: URL = .temporaryDirectory
    ) -> @MainActor () async throws -> URL {
        {
            try await PageExport.prepareFile(
                format: format,
                markdown: document.text,
                fileURL: document.url,
                isDark: isDark,
                preferences: preferences,
                directory: directory)
        }
    }
}

#if DEBUG
private struct PhoneShareMenuPreviewHost: View {
    @State private var window = PhoneLibraryController().makeWindow()
    @State private var document: OpenDocument?

    var body: some View {
        Group {
            if let document {
                PhoneShareMenu(window: window, document: document)
            } else {
                ProgressView()
            }
        }
        .task {
            let folder = URL.temporaryDirectory.appending(path: "grimoire-share-preview", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let page = folder.appending(path: "preview.md")
            try? Data("# Preview\n\nSample page.\n".utf8).write(to: page)
            document = try? await OpenDocument.open(url: page, autosaveDelay: .seconds(60))
        }
    }
}

#Preview("Share Menu (Light)") {
    PhoneShareMenuPreviewHost()
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .light)
}

#Preview("Share Menu (Dark)") {
    PhoneShareMenuPreviewHost()
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .dark)
}
#endif
