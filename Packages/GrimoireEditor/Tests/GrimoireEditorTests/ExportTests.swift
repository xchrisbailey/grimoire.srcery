import CoreGraphics
import Foundation
import GrimoireCore
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import GrimoireEditor

@MainActor @Suite(.serialized) struct ExportTests {
    static let sample = """
        ---
        title: Potions
        ---

        import Figure from './Figure'

        # Potion ledger

        Brews from the **autumn** batch, see [runes](runes.md) & 3 < 4.

        - [ ] Ember draught
        - [x] Moonwater tincture

        > [!NOTE]
        > Keep the volatile ones up high.

        | Potion | Strength |
        | --- | ---: |
        | Ember | 3 |
        | Moonwater | 12 |

        ```swift
        let brew = "ink" // stir
        ```

        ![Ink](assets/ink.png)

        """

    func writeSample() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "grimoire-export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appending(path: "assets"), withIntermediateDirectories: true)
        let png = try makePNG(width: 120, height: 60)
        try png.write(to: folder.appending(path: "assets/ink.png"))
        let file = folder.appending(path: "ledger.mdx")
        try Data(Self.sample.utf8).write(to: file)
        return file
    }

    private func makePNG(width: Int, height: Int) throws -> Data {
        let space = CGColorSpaceCreateDeviceRGB()
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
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

    @Test func rendersASelfContainedPage() throws {
        BrandFontTests.registerRepoFonts()
        let file = try writeSample()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let html = DocumentExport.html(markdown: Self.sample, fileURL: file, title: "ledger", style: .theme(.mocha))
        #expect(html.contains("<h1 id=\"potion-ledger\">Potion ledger</h1>"))
        #expect(html.contains("<strong>autumn</strong>"))
        #expect(html.contains("&amp; 3 &lt; 4"))
        #expect(!html.contains("title: Potions"))
        #expect(!html.contains("import Figure"))
        #expect(html.contains("<input type=\"checkbox\" disabled checked />"))
        #expect(html.contains("callout-note"))
        #expect(html.contains("<th style=\"text-align: right\">Strength</th>"))
        #expect(html.contains("color: #cba6f7\">let</span>"))
        #expect(html.contains("src=\"data:image/png;base64,"))
        #expect(html.contains("@font-face"))
        #expect(html.contains("background: #1e1e2e"))
    }

    @Test func breaksPagesBetweenBlocks() {
        let pages = PagePrinter.pageBreaks(
            height: 2_000, blockTops: [0, 300, 700, 1_100, 1_500, 1_900], pageHeight: 800)
        #expect(pages.map(\.lowerBound) == [0, 700, 1_500])
        #expect(pages.last?.upperBound == 2_000)
        // A block taller than a page is cut at the page's foot.
        let tall = PagePrinter.pageBreaks(height: 2_000, blockTops: [0], pageHeight: 800)
        #expect(tall.map(\.lowerBound) == [0, 800, 1_600])
    }

    @Test func printStyleIsDarkOnWhite() throws {
        BrandFontTests.registerRepoFonts()
        let html = DocumentExport.html(
            markdown: "# Ink\n", fileURL: nil, title: "ink", style: .print, embedFonts: false, paged: true)
        #expect(html.contains("background: #ffffff"))
        #expect(html.contains("<body class=\"paged\">"))
        #expect(!html.contains("@font-face"))
    }

    @Test func pageExportPreparesTitleDataHTMLAndFiles() async throws {
        BrandFontTests.registerRepoFonts()
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-page-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let noteURL = folder.appending(path: "draft.mdx")
        #expect(PageExport.exportTitle(for: noteURL) == "draft")
        #expect(PageExport.exportTitle(for: try #require(URL(string: "untitled://"))) == "Untitled")
        #expect(PageExportFormat.markdown.filename(for: noteURL) == "draft.mdx")
        #expect(PageExportFormat.markdown.filename(for: folder.appending(path: "untitled")) == "untitled.md")
        #expect(PageExportFormat.html.filename(for: noteURL) == "draft.html")
        #expect(PageExportFormat.pdf.filename(for: noteURL) == "draft.pdf")

        let defaults = EditorTestDefaults()
        let preferences = Preferences(defaults: defaults)
        let themes = ThemeLibrary(
            folder: folder.appending(path: "themes", directoryHint: .isDirectory), defaults: defaults)
        themes.setDarkTheme(Theme.mocha.id)

        let outDir = folder.appending(path: "out", directoryHint: .isDirectory)
        let mdFile = try await PageExport.prepareFile(
            format: .markdown,
            markdown: "# Unsaved\n\nBody.\n",
            fileURL: noteURL,
            isDark: false,
            themeLibrary: themes,
            preferences: preferences,
            directory: outDir)
        #expect(mdFile.lastPathComponent == "draft.mdx")
        #expect(try String(contentsOf: mdFile, encoding: .utf8) == "# Unsaved\n\nBody.\n")

        let htmlFile = try await PageExport.prepareFile(
            format: .html,
            markdown: "# Ledger\n\nBody.\n",
            fileURL: noteURL,
            isDark: true,
            themeLibrary: themes,
            preferences: preferences,
            directory: outDir)
        #expect(htmlFile.lastPathComponent == "draft.html")
        let html = try String(contentsOf: htmlFile, encoding: .utf8)
        #expect(html.contains("<h1 id=\"ledger\">Ledger</h1>"))
        #expect(html.contains("background: #1e1e2e"))
    }
}
