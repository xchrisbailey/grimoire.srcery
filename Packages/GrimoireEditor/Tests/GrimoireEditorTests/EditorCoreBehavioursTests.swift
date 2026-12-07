import CoreGraphics
import Foundation
import GrimoireCore
import Testing

@testable import GrimoireEditor

@MainActor @Suite(.serialized, EditorFixtureScope()) struct EditorCoreBehavioursTests {
    private func makeCore(
        _ text: String = "", mode: EditorMode = .preview, caret: Int? = nil
    ) -> (EditorCore, FakeEditorTextView) {
        BrandFontTests.registerRepoFonts()
        let fake = FakeEditorTextView()
        let core = EditorCore(textView: fake)
        fake.attach(to: core)
        core.styler.highlightsSynchronously = true
        core.mode = mode
        core.load(text, flavor: .markdown)
        if let caret {
            fake.editorSelection = NSRange(location: caret, length: 0)
        }
        return (core, fake)
    }

    // MARK: - Pairing

    @Test func pairingBracketsBackticksApostrophesAndMarkersThroughFakeTextView() {
        let (core, fake) = makeCore("", mode: .raw)
        fake.simulateKeyInput("(x")
        #expect(core.text == "(x)")
        fake.simulateKeyInput(")")
        #expect(core.text == "(x)")
        #expect(fake.editorSelection.location == 3)
        fake.simulateKeyInput(" `code`")
        #expect(core.text == "(x) `code`")

        let (apostrophe, fakeApostrophe) = makeCore("", mode: .raw)
        fakeApostrophe.simulateKeyInput("don't")
        #expect(apostrophe.text == "don't")

        let (wrap, fakeWrap) = makeCore("make it bold", mode: .raw)
        fakeWrap.editorSelection = NSRange(location: 8, length: 4)
        fakeWrap.simulateKeyInput("*")
        fakeWrap.simulateKeyInput("*")
        #expect(wrap.text == "make it **bold**")
        #expect(fakeWrap.editorSelection == NSRange(location: 10, length: 4))

        let (pairDelete, fakeDelete) = makeCore("", mode: .raw)
        fakeDelete.simulateKeyInput("[")
        #expect(pairDelete.text == "[]")
        #expect(pairDelete.deletePair())
        #expect(pairDelete.text == "")

        let (disabled, fakeDisabled) = makeCore("", mode: .raw)
        disabled.autoPairs = false
        fakeDisabled.simulateKeyInput("(")
        #expect(disabled.text == "(")
    }

    @Test func pairingSmartQuotesAndComposingAndShortcutsThroughFakeTextView() {
        let (prose, fakeProse) = makeCore("", mode: .preview)
        prose.smartQuotesEnabled = true
        fakeProse.simulateKeyInput("\"hi\"")
        #expect(prose.text == "\u{201C}hi\u{201D}")

        let (code, fakeCode) = makeCore("```\n", mode: .preview, caret: 4)
        code.smartQuotesEnabled = true
        fakeCode.simulateKeyInput("\"x\"")
        #expect(code.text == "```\n\"x\"")

        let (composing, fakeComposing) = makeCore("", mode: .raw)
        fakeComposing.isComposingText = true
        #expect(!composing.handlePairing("("))

        let (fence, fakeFence) = makeCore("", mode: .preview)
        fakeFence.simulateKeyInput("```")
        #expect(fence.text.hasPrefix("```"))
        #expect(!fence.text.hasPrefix("````"))

        let (task, fakeTask) = makeCore("", mode: .preview)
        fakeTask.simulateKeyInput("[] ")
        #expect(task.text == "- [ ] ")
    }

    // MARK: - Scrolling & Typewriter

    @Test func typewriterScrollingSetsOverscrollAndCentersCaretThroughFakeTextView() throws {
        let lines = (1...80).map { "Line \($0)." }.joined(separator: "\n")
        let (core, fake) = makeCore(lines, caret: (lines as NSString).range(of: "Line 40").location)
        fake.viewportSize = CGSize(width: 600, height: 300)
        fake.baseDocumentHeight = 2000

        core.typewriterScrolling = true
        #expect(fake.bottomOverscroll == 150)
        let frameBefore = try #require(core.caretLineFrame())
        #expect(abs((frameBefore.midY - fake.scrollOffset.y) - 150) < 0.01)

        let line60 = (core.text as NSString).range(of: "Line 60").location
        fake.simulateTyping("x", at: line60)
        let frameAfter = try #require(core.caretLineFrame())
        #expect(abs((frameAfter.midY - fake.scrollOffset.y) - 150) < 0.01)

        core.typewriterScrolling = false
        #expect(fake.bottomOverscroll == 0)
    }

    @Test func caretScreenOffsetRestoresViewportPositionAfterLayoutShift() {
        let (core, fake) = makeCore("One\nTwo\nThree\n", caret: 4)
        fake.viewportSize = CGSize(width: 600, height: 300)
        fake.baseDocumentHeight = 1500
        var lineY: CGFloat = 400
        fake.lineFrameForOffset = { _ in CGRect(x: 24, y: lineY, width: 500, height: 20) }
        fake.scrollOffset = CGPoint(x: 0, y: 310)

        let screenOffset = core.caretScreenOffset()
        #expect(screenOffset == 90)

        lineY = 620
        core.restoreCaretScreenOffset(screenOffset ?? 0)
        #expect(fake.scrollOffset.y == 530)
    }

    // MARK: - Focus Dimming

    @Test func focusDimmingDimsEverythingExceptCaretsBlockOrSentenceThroughFakeTextView() {
        let text = "First paragraph.\n\nSecond one here. Third one there.\n\nFourth.\n"
        let (core, fake) = makeCore(text, caret: 20)

        core.dimsAroundCaret = true
        var dimmed = fake.renderingOffsets(for: .foregroundColor)
        #expect(dimmed.contains(0))
        #expect(!dimmed.contains(20))
        #expect(!dimmed.contains(40))
        #expect(dimmed.contains(55))

        core.focusUnit = .sentence
        dimmed = fake.renderingOffsets(for: .foregroundColor)
        #expect(!dimmed.contains(20))
        #expect(dimmed.contains(40))

        fake.editorSelection = NSRange(location: 2, length: 0)
        dimmed = fake.renderingOffsets(for: .foregroundColor)
        #expect(!dimmed.contains(2))
        #expect(dimmed.contains(20))

        core.dimsAroundCaret = false
        #expect(fake.renderingOffsets(for: .foregroundColor).isEmpty)
        #expect(core.text == text)
    }

    // MARK: - Paste & Images

    @Test func pasteConvertsURLSpreadsheetAndHTMLThroughFakeTextView() {
        let (urlCore, urlFake) = makeCore("See the docs")
        urlFake.editorSelection = NSRange(location: 8, length: 4)
        #expect(urlCore.paste(PasteContent(string: "https://srcery.computer")))
        #expect(urlCore.text == "See the [docs](https://srcery.computer)")
        urlFake.undoManager?.undo()
        #expect(urlCore.text == "See the docs")

        let (tsvCore, tsvFake) = makeCore("Intro\n\n", caret: 7)
        #expect(tsvCore.paste(PasteContent(string: "Potion\tQty\nInk\t3\n")))
        #expect(tsvCore.text == "Intro\n\n| Potion | Qty |\n| ------ | --- |\n| Ink    | 3   |\n")
        // Already in a table: spreadsheet paste does not nest a table.
        tsvFake.editorSelection = NSRange(location: 10, length: 0)
        #expect(!tsvCore.paste(PasteContent(string: "A\tB\n1\t2\n")))

        let (csvCore, _) = makeCore("", mode: .preview)
        #expect(csvCore.paste(PasteContent(csv: "Name,Count\nVial,2\n")))
        #expect(csvCore.text == "| Name | Count |\n| ---- | ----- |\n| Vial | 2     |\n")

        let html = Data("<h1>Potions</h1><p>Some <b>bold</b> text.</p>".utf8)
        let (htmlCore, _) = makeCore("")
        #expect(htmlCore.paste(PasteContent(string: "Potions Some bold text.", html: html)))
        #expect(htmlCore.text == "# Potions\n\nSome **bold** text.")

        // Plain markdown on the pasteboard wins over HTML.
        let (mdCore, _) = makeCore("")
        #expect(!mdCore.paste(PasteContent(string: "# Already **Markdown**", html: html)))
    }

    @Test func pasteSavesImagesHandlesErrorsAndUpdatesAltTextThroughFakeTextView() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "grimoire-core-paste-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let (core, fake) = makeCore("")
        core.fileURL = folder.appending(path: "notes/page.md")
        try FileManager.default.createDirectory(at: folder.appending(path: "notes"), withIntermediateDirectories: true)
        core.intelligenceEnabled = true
        var casts: [IntelligenceCast] = []
        core.onIntelligence = { casts.append($0) }

        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        #expect(core.paste(PasteContent(imageData: pngData)))
        #expect(core.text.hasPrefix("![pasted-"))
        let assets = folder.appending(path: "notes/assets")
        let saved = try FileManager.default.contentsOfDirectory(atPath: assets.path())
        #expect(saved.count == 1)
        #expect(core.text.contains("(assets/\(saved[0]))"))
        #expect(casts.count == 1 && casts[0].command == "alt")

        let savedURL = assets.appending(path: saved[0])
        #expect(core.setAltText("Glass vial", forImageAt: savedURL))
        #expect(core.text == "![Glass vial](assets/\(saved[0]))")
        fake.undoManager?.undo()
        #expect(core.text.hasPrefix("![pasted-"))
        fake.undoManager?.redo()

        casts.removeAll()
        fake.editorSelection = NSRange(location: 2, length: 0)
        core.runImageAction("describe")
        #expect(casts.count == 1 && casts[0].command == "describe")

        core.insertBlock("Transcribed text", after: casts[0].range, actionName: "Image to Markdown")
        #expect(core.text == "![Glass vial](assets/\(saved[0]))\n\nTranscribed text\n")

        // Relative path calculation with imageFolder override.
        core.imageFolder = folder.appending(path: "shared-assets", directoryHint: .isDirectory)
        #expect(
            EditorCore.relativePath(
                from: folder.appending(path: "notes/deep"), to: folder.appending(path: "shared-assets/moon jar.png"))
                == "../../shared-assets/moon%20jar.png")

        // Error case: block assets directory creation with a file.
        let blockedFolder = folder.appending(path: "blocked")
        try FileManager.default.createDirectory(at: blockedFolder, withIntermediateDirectories: true)
        try Data().write(to: blockedFolder.appending(path: "assets"))
        let (errCore, _) = makeCore("Keep")
        errCore.fileURL = blockedFolder.appending(path: "page.md")
        var errors: [Error] = []
        errCore.onImageError = { errors.append($0) }
        #expect(errCore.paste(PasteContent(imageData: pngData)))
        #expect(errors.count == 1)
        #expect(errCore.text == "Keep")
    }
}
