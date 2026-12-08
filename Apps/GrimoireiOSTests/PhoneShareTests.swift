import CoreGraphics
import Foundation
import GrimoireCore
import GrimoireShell
import ImageIO
import PDFKit
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers

@testable import Grimoire
@testable import GrimoireEditor

@Suite("iPhone Share & PDF Pagination")
@MainActor
struct PhoneShareTests {
    @Test func pagePrinterPaginatesHTMLIntoPDFWithHeaderAndFooter() async throws {
        let paragraphs = (1...24)
            .map { "Paragraph \($0). " + String(repeating: "Spellcraft ", count: 25) }
            .joined(separator: "\n\n")
        let markdown = "# Potions\n\n" + paragraphs
        let html = DocumentExport.html(
            markdown: markdown,
            fileURL: nil,
            title: "Potions",
            style: .print,
            embedFonts: false,
            paged: true)

        let printer = PagePrinter(pageSize: CGSize(width: 612, height: 792))
        printer.title = "potions.md"
        try await printer.load(html)
        let data = try await printer.pdf()

        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount >= 2)
        let firstPage = try #require(document.page(at: 0))
        let pageBounds = firstPage.bounds(for: .mediaBox)
        #expect(pageBounds.size == CGSize(width: 612, height: 792))
        let pageText = firstPage.string ?? ""
        #expect(pageText.contains("potions.md"))
        #expect(pageText.contains("1 / \(document.pageCount)"))
        #expect(pageText.contains("Potions"))
    }

    @Test func markdownExportUsesUnsavedBufferTextAndPreservesFilename() async throws {
        let scratch = try TestScratch()
        let page = try scratch.file("Notes/draft.mdx", "# Saved Title\n\nOld text on disk.\n")
        let document = try await OpenDocument.open(url: page, autosaveDelay: .seconds(60))
        defer { document.discard() }

        document.text = "# Unsaved Title\n\nFresh edits in memory.\n"
        #expect(document.isDirty)

        let exportedURL = try await PhonePageExport.prepareShareFile(
            format: .markdown,
            markdown: document.text,
            fileURL: document.url,
            isDark: false,
            directory: scratch.url.appending(path: "out", directoryHint: .isDirectory))
        #expect(exportedURL.lastPathComponent == "draft.mdx")
        let exportedText = try String(contentsOf: exportedURL, encoding: .utf8)
        #expect(exportedText == "# Unsaved Title\n\nFresh edits in memory.\n")
    }

    @Test func htmlExportInlinesImagesThroughFileCoordinatorAndUsesActiveTheme() async throws {
        let scratch = try TestScratch()
        let folder = try scratch.folder("Notes")
        let imageURL = folder.appending(path: "assets/ink.png")
        let assetsFolder = imageURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: assetsFolder, withIntermediateDirectories: true)
        try Self.makePNG().write(to: imageURL)
        let pageURL = folder.appending(path: "ledger.md")
        let markdown = "# Ledger\n\n![Ink](assets/ink.png)\n"

        let presenter = ShareTestPresenter(url: imageURL)
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let defaults = TestUserDefaults()
        let preferences = Preferences(defaults: defaults)
        let themes = ThemeLibrary(
            folder: scratch.url.appending(path: "themes", directoryHint: .isDirectory),
            defaults: defaults)
        themes.setDarkTheme(Theme.mocha.id)

        let exportedURL = try await PhonePageExport.prepareShareFile(
            format: .html,
            markdown: markdown,
            fileURL: pageURL,
            isDark: true,
            themeLibrary: themes,
            preferences: preferences,
            directory: scratch.url.appending(path: "out", directoryHint: .isDirectory))

        #expect(exportedURL.lastPathComponent == "ledger.html")
        #expect(presenter.readCount == 1)
        let html = try String(contentsOf: exportedURL, encoding: .utf8)
        #expect(html.contains("<h1 id=\"ledger\">Ledger</h1>"))
        #expect(html.contains("src=\"data:image/png;base64,"))
        #expect(html.contains("background: #1e1e2e"))
    }

    @Test func pdfExportReadsImagesThroughFileCoordinatorAndPaginates() async throws {
        let scratch = try TestScratch()
        let folder = try scratch.folder("Notes")
        let imageURL = folder.appending(path: "assets/ink.png")
        let assetsFolder = imageURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: assetsFolder, withIntermediateDirectories: true)
        try Self.makePNG().write(to: imageURL)
        let pageURL = folder.appending(path: "chapter.md")
        let filler = (1...24)
            .map { "Paragraph \($0). " + String(repeating: "Alchemy ", count: 25) }
            .joined(separator: "\n\n")
        let markdown = "# Chapter One\n\n![Ink](assets/ink.png)\n\n\(filler)\n"

        let presenter = ShareTestPresenter(url: imageURL)
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let exportedURL = try await PhonePageExport.prepareShareFile(
            format: .pdf,
            markdown: markdown,
            fileURL: pageURL,
            isDark: false,
            preferences: Preferences(defaults: TestUserDefaults()),
            pageSize: CGSize(width: 612, height: 792),
            directory: scratch.url.appending(path: "out", directoryHint: .isDirectory))

        #expect(exportedURL.lastPathComponent == "chapter.pdf")
        #expect(presenter.readCount == 1)
        let pdfDocument = try #require(PDFDocument(url: exportedURL))
        #expect(pdfDocument.pageCount >= 2)
        let firstPageText = pdfDocument.page(at: 0)?.string ?? ""
        #expect(firstPageText.contains("chapter.md"))
        #expect(firstPageText.contains("1 / \(pdfDocument.pageCount)"))
        #expect(UIPrintInteractionController.canPrint(exportedURL))
    }

    @Test func activityItemsIncludePrintableAndSaveableItemsForEveryFormat() async throws {
        let scratch = try TestScratch()
        let mdURL = try scratch.file("Notes/note.md", "# Hello\n\nBody text.")

        let mdItems = try await PhonePageExport.prepareShareItems(
            format: .markdown,
            markdown: "# Hello\n\nEdited buffer.",
            fileURL: mdURL,
            isDark: false,
            directory: scratch.url.appending(path: "out-md", directoryHint: .isDirectory))
        let mdExportURL = try #require(mdItems.compactMap { $0 as? URL }.first)
        #expect(mdExportURL.lastPathComponent == "note.md")
        #expect(try String(contentsOf: mdExportURL, encoding: .utf8) == "# Hello\n\nEdited buffer.")
        #expect(mdItems.contains { $0 is UISimpleTextPrintFormatter })
        #expect(mdItems.contains { ($0 as? UIPrintInfo)?.jobName == "note.md" })

        let htmlItems = try await PhonePageExport.prepareShareItems(
            format: .html,
            markdown: "# Hello\n\nBody text.",
            fileURL: mdURL,
            isDark: false,
            directory: scratch.url.appending(path: "out-html", directoryHint: .isDirectory))
        let htmlExportURL = try #require(htmlItems.compactMap { $0 as? URL }.first)
        #expect(htmlExportURL.lastPathComponent == "note.html")
        #expect(htmlItems.contains { $0 is UIMarkupTextPrintFormatter })
        #expect(htmlItems.contains { ($0 as? UIPrintInfo)?.jobName == "note.html" })

        let pdfItems = try await PhonePageExport.prepareShareItems(
            format: .pdf,
            markdown: "# Hello\n\nBody text.",
            fileURL: mdURL,
            isDark: false,
            directory: scratch.url.appending(path: "out-pdf", directoryHint: .isDirectory))
        let pdfExportURL = try #require(pdfItems.compactMap { $0 as? URL }.first)
        #expect(pdfExportURL.lastPathComponent == "note.pdf")
        #expect(UIPrintInteractionController.canPrint(pdfExportURL))
        #expect(pdfItems.contains { ($0 as? UIPrintInfo)?.jobName == "note.pdf" })

        for format in PhoneShareFormat.allCases {
            #expect(UIImage(systemName: format.systemImage) != nil, "Missing SF Symbol: \(format.systemImage)")
        }

        let document = try await OpenDocument.open(url: mdURL, autosaveDelay: .seconds(60))
        defer { document.discard() }
        let controller = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")),
            preferences: Preferences(defaults: TestUserDefaults()),
            fileModesDefaults: TestUserDefaults(),
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        _ = PhoneShareMenu(window: window, document: document)
        _ = PhonePageToolbar(window: window)
    }

    private static func makePNG() throws -> Data {
        let space = CGColorSpaceCreateDeviceRGB()
        guard
            let context = CGContext(
                data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let cgImage = context.makeImage()
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return data as Data
    }
}

private final class TestScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-share-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: raw, withIntermediateDirectories: true)
        url = raw.resolvingSymlinksInPath()
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    func folder(_ path: String) throws -> URL {
        let folder = url.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func file(_ path: String, _ contents: String = "") throws -> URL {
        let file = url.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: file)
        return file
    }
}

private final class TestUserDefaults: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "grimoire-ios-share-tests-\(UUID())")!
    }

    override func set(_ value: Any?, forKey key: String) {
        lock.withLock { values[key] = value }
    }

    override func object(forKey key: String) -> Any? {
        lock.withLock { values[key] } ?? super.object(forKey: key)
    }

    override func removeObject(forKey key: String) {
        set(nil, forKey: key)
    }
}

private final class ShareTestPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue
    private let lock = NSLock()
    private var _readCount = 0

    var readCount: Int { lock.withLock { _readCount } }

    init(url: URL) {
        self.presentedItemURL = url
        self.presentedItemOperationQueue = OperationQueue()
        self.presentedItemOperationQueue.maxConcurrentOperationCount = 2
    }

    func relinquishPresentedItem(toReader reader: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        lock.withLock { _readCount += 1 }
        reader(nil)
    }
}
