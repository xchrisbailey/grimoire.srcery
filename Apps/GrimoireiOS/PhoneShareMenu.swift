import Bedrock
import CoreTransferable
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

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
                    shareLink(for: format, document: document)
                }
            } label: {
                Label(
                    PhonePageToolbarAction.share.title(for: window.editorMode, wording: wording),
                    systemImage: PhonePageToolbarAction.share.systemImage(
                        for: window.editorMode, wording: wording))
            }
        }
    }

    @ContentBuilder
    private func shareLink(for format: PageExportFormat, document: OpenDocument) -> some View {
        let filename = format.filename(for: document.url)
        let preview = SharePreview(filename, image: Image(systemName: format.systemImage))
        let makeFile = Self.makeFile(
            for: format,
            document: document,
            isDark: colorScheme == .dark,
            preferences: window.preferences)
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

protocol PhoneExportContentType {
    static var contentType: UTType { get }
}

enum MarkdownExportType: PhoneExportContentType {
    static var contentType: UTType { UTType(filenameExtension: "md") ?? .plainText }
}

enum HTMLExportType: PhoneExportContentType {
    static var contentType: UTType { .html }
}

enum PDFExportType: PhoneExportContentType {
    static var contentType: UTType { .pdf }
}

struct SharedExportFile<Kind: PhoneExportContentType>: Transferable {
    let make: @MainActor () async throws -> URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: Kind.contentType) { item in
            SentTransferredFile(try await item.make())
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
