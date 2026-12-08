import Foundation
import GrimoireCore
import GrimoireEditor
import UIKit

/// Formats offered by the iPhone page Share menu.
enum PhoneShareFormat: CaseIterable, Identifiable, Sendable {
    case markdown
    case html
    case pdf

    var id: Self { self }

    var title: String {
        switch self {
        case .markdown: String(localized: "Markdown")
        case .html: String(localized: "HTML")
        case .pdf: String(localized: "PDF")
        }
    }

    var systemImage: String {
        switch self {
        case .markdown: "doc.text"
        case .html: "globe"
        case .pdf: "doc.richtext"
        }
    }

    func filename(for fileURL: URL) -> String {
        let stem = PhonePageExport.exportTitle(for: fileURL)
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

/// Prepares Markdown, self-contained HTML, and paginated PDF exports for the iPhone share sheet.
enum PhonePageExport {
    static func exportTitle(for fileURL: URL) -> String {
        let stem = fileURL.deletingPathExtension().lastPathComponent
        return stem.isEmpty ? String(localized: "Untitled") : stem
    }

    static func markdownData(markdown: String) -> Data {
        Data(markdown.utf8)
    }

    @MainActor
    static func htmlString(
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
    static func pdfData(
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

    static func writeTemporaryFile(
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
    static func prepareShareFile(
        format: PhoneShareFormat,
        markdown: String,
        fileURL: URL,
        isDark: Bool,
        themeLibrary: ThemeLibrary = .shared,
        preferences: Preferences = .shared,
        pageSize: CGSize = PagePrinter.defaultPageSize,
        directory: URL = .temporaryDirectory
    ) async throws -> URL {
        let data: Data =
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
        return try writeTemporaryFile(
            data: data,
            filename: format.filename(for: fileURL),
            directory: directory)
    }

    /// Prepares the temporary file URL together with print metadata/formatter so both
    /// Save to Files and Print work natively from `UIActivityViewController` for every format.
    @MainActor
    static func prepareShareItems(
        format: PhoneShareFormat,
        markdown: String,
        fileURL: URL,
        isDark: Bool,
        themeLibrary: ThemeLibrary = .shared,
        preferences: Preferences = .shared,
        pageSize: CGSize = PagePrinter.defaultPageSize,
        directory: URL = .temporaryDirectory
    ) async throws -> [Any] {
        let filename = format.filename(for: fileURL)
        let printInfo = UIPrintInfo(dictionary: nil)
        printInfo.jobName = filename
        printInfo.outputType = .general

        switch format {
        case .markdown:
            let url = try writeTemporaryFile(
                data: markdownData(markdown: markdown),
                filename: filename,
                directory: directory)
            return [url, printInfo, UISimpleTextPrintFormatter(text: markdown)]
        case .html:
            let html = htmlString(
                markdown: markdown,
                fileURL: fileURL,
                isDark: isDark,
                themeLibrary: themeLibrary,
                preferences: preferences)
            let url = try writeTemporaryFile(
                data: Data(html.utf8),
                filename: filename,
                directory: directory)
            return [url, printInfo, UIMarkupTextPrintFormatter(markupText: html)]
        case .pdf:
            let data = try await pdfData(
                markdown: markdown,
                fileURL: fileURL,
                preferences: preferences,
                pageSize: pageSize)
            let url = try writeTemporaryFile(
                data: data,
                filename: filename,
                directory: directory)
            return [url, printInfo]
        }
    }
}
