import CoreGraphics
import Foundation
import GrimoireCore

/// Export formats offered for sharing a page.
public enum PageExportFormat: CaseIterable, Identifiable, Sendable {
    case markdown
    case html
    case pdf

    public var id: Self { self }

    public var title: String {
        switch self {
        case .markdown: String(localized: "Markdown")
        case .html: String(localized: "HTML")
        case .pdf: String(localized: "PDF")
        }
    }

    public var systemImage: String {
        switch self {
        case .markdown: "doc.text"
        case .html: "globe"
        case .pdf: "doc.richtext"
        }
    }

    public func filename(for fileURL: URL) -> String {
        let stem = PageExport.exportTitle(for: fileURL)
        switch self {
        case .markdown:
            let ext = fileURL.pathExtension
            return ext.isEmpty ? stem + ".md" : fileURL.lastPathComponent
        case .html:
            return stem + ".html"
        case .pdf:
            return stem + ".pdf"
        }
    }
}

/// Platform-neutral Markdown, self-contained HTML, and paginated PDF export helpers.
public enum PageExport {
    public static func exportTitle(for fileURL: URL) -> String {
        let stem = fileURL.deletingPathExtension().lastPathComponent
        return stem.isEmpty ? String(localized: "Untitled") : stem
    }

    public static func markdownData(markdown: String) -> Data {
        Data(markdown.utf8)
    }

    @MainActor
    public static func htmlString(
        markdown: String,
        fileURL: URL,
        isDark: Bool,
        themeLibrary: ThemeLibrary = .shared,
        preferences: Preferences = .shared
    ) -> String {
        DocumentExport.html(
            markdown: markdown,
            fileURL: fileURL,
            title: exportTitle(for: fileURL),
            style: .theme(themeLibrary.theme(dark: isDark)),
            keepsLineBreaks: !preferences.strictLineBreaks)
    }

    @MainActor
    public static func pdfData(
        markdown: String,
        fileURL: URL,
        preferences: Preferences = .shared,
        pageSize: CGSize = PagePrinter.defaultPageSize
    ) async throws -> Data {
        let html = DocumentExport.html(
            markdown: markdown,
            fileURL: fileURL,
            title: exportTitle(for: fileURL),
            style: .print,
            paged: true,
            keepsLineBreaks: !preferences.strictLineBreaks)
        let printer = PagePrinter(pageSize: pageSize)
        printer.title = fileURL.lastPathComponent
        try await printer.load(html)
        return try await printer.pdf()
    }

    @MainActor
    public static func exportData(
        format: PageExportFormat,
        markdown: String,
        fileURL: URL,
        isDark: Bool,
        themeLibrary: ThemeLibrary = .shared,
        preferences: Preferences = .shared,
        pageSize: CGSize = PagePrinter.defaultPageSize
    ) async throws -> Data {
        switch format {
        case .markdown:
            markdownData(markdown: markdown)
        case .html:
            Data(
                htmlString(
                    markdown: markdown,
                    fileURL: fileURL,
                    isDark: isDark,
                    themeLibrary: themeLibrary,
                    preferences: preferences
                ).utf8)
        case .pdf:
            try await pdfData(
                markdown: markdown,
                fileURL: fileURL,
                preferences: preferences,
                pageSize: pageSize)
        }
    }

    public static func writeTemporaryFile(
        data: Data,
        filename: String,
        directory: URL = .temporaryDirectory
    ) throws -> URL {
        let folder = directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fileURL = folder.appending(path: filename)
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    @MainActor
    public static func prepareFile(
        format: PageExportFormat,
        markdown: String,
        fileURL: URL,
        isDark: Bool,
        themeLibrary: ThemeLibrary = .shared,
        preferences: Preferences = .shared,
        pageSize: CGSize = PagePrinter.defaultPageSize,
        directory: URL = .temporaryDirectory
    ) async throws -> URL {
        let data = try await exportData(
            format: format,
            markdown: markdown,
            fileURL: fileURL,
            isDark: isDark,
            themeLibrary: themeLibrary,
            preferences: preferences,
            pageSize: pageSize)
        return try writeTemporaryFile(
            data: data,
            filename: format.filename(for: fileURL),
            directory: directory)
    }
}
