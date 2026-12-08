import CoreGraphics
import Foundation
import GrimoireCore
import Testing

@testable import GrimoireEditor

@MainActor @Suite(.serialized, EditorFixtureScope()) struct EditorCoreTablesAndMenuTests {
    private func makeCore(
        _ text: String = "", mode: EditorMode = .preview, caret: Int? = nil
    ) -> (EditorCore, FakeEditorTextView) {
        makeFakeCore(text, mode: mode, caret: caret)
    }

    // MARK: - Tables & Shared Edit Menu

    @Test func tableCommandsAndLeavingTableFormattingWorkThroughFakeTextView() async throws {
        let (core, fake) = makeCore("| a | b |\n|-|-|\n| 1 | 2 |\n\nAfter", caret: 2)
        #expect(core.handleTableCommand(.nextCell))
        #expect(core.editing.tableCell?.column == 1)
        #expect(core.handleTableCommand(.previousCell))
        #expect(core.editing.tableCell?.column == 0)

        // Move to last row and press newline to add a row; soft newline does nothing.
        let cell2 = (core.text as NSString).range(of: "2").location
        fake.editorSelection = NSRange(location: cell2, length: 0)
        #expect(core.handleTableCommand(.newline(soft: true)))
        #expect(core.editing.tableCell?.row == 1)
        #expect(core.handleTableCommand(.newline(soft: false)))
        #expect(core.editing.tableCell?.row == 2)

        core.changeTable(.align(.right), actionName: "Align Column")
        #expect(core.text.contains("--:"))

        // Moving caret outside an unformatted table tidies its pipes.
        let (leaveCore, leaveFake) = makeCore("| a | b |\n|-|-|\n| 1 | 2 |\n\nAfter")
        leaveFake.editorSelection = NSRange(location: 2, length: 0)
        leaveFake.editorSelection = NSRange(location: (leaveCore.text as NSString).length, length: 0)
        try await Task.sleep(for: .milliseconds(50))
        #expect(leaveCore.text == "| a   | b   |\n| --- | --- |\n| 1   | 2   |\n\nAfter")
    }

    @Test func editMenuBuildsSpellingAndIntelligenceItemsThroughFakeTextView() {
        let doc = "# Notes\n\nWrng prose.\n\n```swift\nlet x = 1\n```\n"
        let (core, fake) = makeCore(doc)
        core.intelligenceEnabled = true
        var learned: [String] = []
        core.onLearnWord = { learned.append($0) }
        var casts: [IntelligenceCast] = []
        core.onIntelligence = { casts.append($0) }

        let wrngRange = (doc as NSString).range(of: "Wrng")
        fake.editorSelection = wrngRange
        let proseMenu = core.editMenuItems(
            at: wrngRange.location, misspelledWord: "Wrng", spellingRange: wrngRange, spellingSuggestions: ["Wrong"])
        let proseTitles = proseMenu.map(\.menuLabel)
        #expect(proseTitles.contains("Wrong"))
        #expect(proseTitles.contains("Learn Spelling in This Project"))
        #expect(proseTitles.contains("Rewrite"))
        #expect(proseTitles.contains("Shorten"))
        #expect(proseTitles.contains("Expand"))

        if case .action(_, _, let learn) = proseMenu.first(where: { $0.menuLabel == "Learn Spelling in This Project" })
        {
            learn()
        }
        #expect(learned == ["Wrng"])

        if case .action(_, _, let rewrite) = proseMenu.first(where: { $0.menuLabel == "Rewrite" }) {
            rewrite()
        }
        #expect(casts.last?.command == "rewrite")

        if case .action(_, _, let replace) = proseMenu.first(where: { $0.menuLabel == "Wrong" }) {
            replace()
        }
        #expect(core.text.contains("Wrong prose."))

        let codeOffset = (core.text as NSString).range(of: "let x").location
        fake.editorSelection = NSRange(location: codeOffset, length: 0)
        let codeMenu = core.editMenuItems(at: codeOffset)
        #expect(codeMenu.map(\.menuLabel).contains("Explain Code"))
        if case .action(_, _, let explain) = codeMenu.first(where: { $0.menuLabel == "Explain Code" }) { explain() }
        #expect(casts.last?.command == "explain")

        core.intelligenceEnabled = false
        #expect(!core.editMenuItems(at: codeOffset).map(\.menuLabel).contains("Explain Code"))
    }

    @Test func editMenuBuildsTableAndImageItemsThroughFakeTextView() throws {
        let doc = "| a | b |\n| --- | --- |\n| 1 | 2 |\n\n![img](pic.png)\n"
        let (core, fake) = makeCore(doc)
        let folder = FileManager.default.temporaryDirectory.appending(path: "grimoire-menu-\(UUID())")
        core.fileURL = folder.appending(path: "page.md")
        core.intelligenceEnabled = true
        var casts: [IntelligenceCast] = []
        core.onIntelligence = { casts.append($0) }

        let tableOffset = (doc as NSString).range(of: "1").location
        let tableMenu = core.editMenuItems(at: tableOffset)
        let tableTitles = tableMenu.map(\.menuLabel)
        #expect(tableTitles.contains("Insert Row Above"))
        #expect(tableTitles.contains("Insert Row Below"))
        #expect(tableTitles.contains("Insert Column Left"))
        #expect(tableTitles.contains("Insert Column Right"))
        #expect(tableTitles.contains("Delete Row"))
        #expect(tableTitles.contains("Delete Column"))
        #expect(tableTitles.contains("Align Column"))
        #expect(tableTitles.contains("Format Table"))

        let alignItem = try #require(tableMenu.first { $0.menuLabel == "Align Column" })
        guard case .submenu(_, let alignChildren) = alignItem else {
            Issue.record("Expected Align Column submenu")
            return
        }
        #expect(alignChildren.map(\.menuLabel) == ["Left", "Center", "Right"])
        if case .action(_, _, let alignRight) = alignChildren.last { alignRight() }
        #expect(core.text.contains("--:"))

        core.mode = .raw
        let rawTableTitles = core.editMenuItems(at: tableOffset).map(\.menuLabel)
        #expect(rawTableTitles.contains("Format Table"))
        #expect(!rawTableTitles.contains("Insert Row Above"))

        core.mode = .preview
        let imageOffset = (core.text as NSString).range(of: "pic.png").location
        fake.editorSelection = NSRange(location: imageOffset, length: 0)
        let imageMenu = core.editMenuItems(at: imageOffset)
        #expect(imageMenu.map(\.menuLabel).contains("Describe Image"))
        #expect(imageMenu.map(\.menuLabel).contains("Image to Markdown…"))
        if case .action(_, _, let describe) = imageMenu.first(where: { $0.menuLabel == "Describe Image" }) {
            describe()
        }
        #expect(casts.last?.command == "describe")

        core.intelligenceEnabled = false
        #expect(!core.editMenuItems(at: imageOffset).map(\.menuLabel).contains("Describe Image"))

        core.intelligenceEnabled = true
        let noImagesMenu = core.editMenuItems(at: imageOffset, includeImageActions: false).map(\.menuLabel)
        #expect(!noImagesMenu.contains("Describe Image"))
        #expect(!noImagesMenu.contains("Image to Markdown…"))
        #expect(EditorCore.menuSymbol(for: "Rewrite") == "sparkles")
        #expect(EditorCore.menuSymbol(for: "Shorten") == "sparkles")
        #expect(EditorCore.menuSymbol(for: "Expand") == "sparkles")
        #expect(EditorCore.menuSymbol(for: "Explain Code") == "sparkles")
    }
}

@MainActor @Suite(.serialized, EditorFixtureScope()) struct EditorCoreStreamingAndFindTests {
    private func makeCore(
        _ text: String = "", mode: EditorMode = .preview, caret: Int? = nil
    ) -> (EditorCore, FakeEditorTextView) {
        makeFakeCore(text, mode: mode, caret: caret)
    }

    // MARK: - Streamed Insertion

    private func makeStream(_ pieces: [String], failing: Bool = false) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            var text = ""
            for piece in pieces {
                text += piece
                continuation.yield(text)
            }
            if failing {
                continuation.finish(throwing: CocoaError(.featureUnsupported))
            } else {
                continuation.finish()
            }
        }
    }

    private func waitUntilStreamingFinishes(_ core: EditorCore) async {
        for _ in 0..<100 where core.streaming?.isFinished != true && core.streaming != nil {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func streamedInsertionTintsUpdatesHintAndKeepsAsOneUndoThroughFakeTextView() async {
        let sample = "# Potions\n\nInk of recall.\n"
        let (core, fake) = makeCore(sample)
        var reasons: [Version.Reason] = []
        core.onBeforeLargeEdit = { reasons.append($0) }
        var hints: [StreamingHintState?] = []
        core.onStreamingChange = { hints.append($0) }

        let end = (sample as NSString).length
        core.streamInsertion(
            makeStream(["\nThe ", "ink ", "dries."]), replacing: NSRange(location: end, length: 0),
            actionName: "Continue")
        await waitUntilStreamingFinishes(core)

        #expect(core.text == sample + "\nThe ink dries.")
        #expect(core.isStreaming)
        #expect(core.isAwaitingKeep)
        #expect(core.streamingHintState?.text == "↩ keep · esc discard")
        #expect(hints.first??.text == "Writing… esc to stop")
        #expect(!fake.renderingRanges(for: .underlineStyle).isEmpty)
        #expect(!fake.renderingRanges(for: .underlineColor).isEmpty)

        #expect(core.handleStreamingKey(.confirm))
        #expect(!core.isStreaming)
        #expect(core.streamingHintState == nil)
        #expect(fake.renderingRanges(for: .underlineStyle).isEmpty)
        #expect(core.text == sample + "\nThe ink dries.")
        #expect(reasons == [.intelligence])
        fake.undoManager?.undo()
        #expect(core.text == sample)
    }

    @Test func streamedInsertionEscapeTypingAndFailureBehaveThroughFakeTextView() async {
        let sample = "# Potions\n\nInk of recall.\n"
        let (escapeCore, escapeFake) = makeCore(sample)
        let recall = (sample as NSString).range(of: "Ink of recall.")
        escapeCore.streamInsertion(makeStream(["Quill ", "of memory."]), replacing: recall, actionName: "Rewrite")
        await waitUntilStreamingFinishes(escapeCore)
        #expect(escapeCore.text.contains("Quill of memory."))
        #expect(escapeCore.handleStreamingKey(.escape))
        #expect(escapeCore.text == sample)
        #expect(escapeFake.undoManager?.canUndo == false)
        #expect(escapeFake.renderingRanges(for: .underlineStyle).isEmpty)

        let (typeCore, _) = makeCore(sample)
        typeCore.streamInsertion(makeStream(["!"]), replacing: NSRange(location: 2, length: 0), actionName: "Spell")
        await waitUntilStreamingFinishes(typeCore)
        #expect(!typeCore.handleStreamingKey(.other))
        #expect(!typeCore.isStreaming)
        #expect(typeCore.text.hasPrefix("# !Potions"))

        let (failCore, _) = makeCore(sample)
        var failure: Error?
        failCore.streamInsertion(
            makeStream(["half"], failing: true), replacing: NSRange(location: 0, length: 0), actionName: "Spell"
        ) { failure = $0 }
        for _ in 0..<100 where failure == nil { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(failure != nil)
        #expect(failCore.text == sample)
        #expect(!failCore.isStreaming)
    }

    @Test func proxyExposesStreamingKeepDiscardAndWritingToolsPausesSlashAndShortcuts() async {
        let (core, fake) = makeCore("Hello world", caret: 0)
        let proxy = EditorProxy()
        core.proxy = proxy
        proxy.core = core

        core.isWritingToolsActive = true
        fake.simulateTyping("/h1 ")
        #expect(core.blockMenuSession == nil)
        #expect(core.text.hasPrefix("/h1 "))
        core.isWritingToolsActive = false

        core.load("Hello world", flavor: .markdown)
        core.streamInsertion(
            makeStream(["Hi ", "there"]), replacing: NSRange(location: 0, length: 5), actionName: "Rewrite")
        await waitUntilStreamingFinishes(core)
        #expect(proxy.streamingHint?.isFinished == true)
        #expect(proxy.isAwaitingKeep)

        proxy.keepStreamedText()
        #expect(!proxy.isStreaming)
        #expect(proxy.streamingHint == nil)
        #expect(core.text == "Hi there world")

        core.streamInsertion(
            makeStream(["Bye"]), replacing: NSRange(location: 0, length: 2), actionName: "Rewrite")
        await waitUntilStreamingFinishes(core)
        #expect(proxy.isAwaitingKeep)
        proxy.discardStreamedText()
        #expect(!proxy.isStreaming)
        #expect(core.text == "Hi there world")
    }

    // MARK: - Find Matching & EditorProxy

    private static let findSample = """
        # Potions

        Ink of recall. More ink, more ink-wells.

        ## Storage

        Keep the ink dry.

        """

    @Test func findMatchesWrapFilterSelectAllAndSeedSelectionThroughFakeTextView() {
        let (core, fake) = makeCore(Self.findSample)
        let proxy = EditorProxy()
        core.proxy = proxy
        proxy.core = core

        proxy.showFind()
        proxy.findQuery = "ink"
        #expect(proxy.matchCount == 4)
        #expect(fake.renderingRanges(for: .backgroundColor).count == 4)

        proxy.findNext()
        #expect(core.selectedText == "Ink")
        #expect(proxy.currentMatch == 0)
        #expect(fake.findIndicatorRanges.last == fake.editorSelection)
        proxy.findNext()
        proxy.findNext()
        proxy.findNext()
        #expect(proxy.currentMatch == 3)
        proxy.findNext()
        #expect(proxy.currentMatch == 0)
        proxy.findPrevious()
        #expect(proxy.currentMatch == 3)

        proxy.caseSensitive = true
        #expect(proxy.matchCount == 3)
        proxy.findQuery = "in"
        #expect(proxy.matchCount == 3)
        proxy.wholeWord = true
        #expect(proxy.matchCount == 0)

        proxy.wholeWord = false
        proxy.caseSensitive = false
        proxy.findQuery = "ink"
        core.selectAllMatches()
        #expect(fake.editorSelectedRanges.count == 4)

        fake.editorSelection = (Self.findSample as NSString).range(of: "recall")
        proxy.showFind(replace: true)
        #expect(proxy.findQuery == "recall")
        #expect(proxy.isFindVisible && proxy.showsReplace)
        proxy.hideFind()
        #expect(!proxy.isFindVisible)
        #expect(core.findMatches.isEmpty)
        #expect(fake.renderingRanges(for: .backgroundColor).isEmpty)
        #expect(fake.focusCount >= 1)
    }

    @Test func findReplacesOneAndAllWithRegexThroughFakeTextView() {
        let (core, fake) = makeCore(Self.findSample)
        let proxy = EditorProxy()
        core.proxy = proxy
        proxy.core = core

        proxy.showFind(replace: true)
        proxy.findQuery = "ink"
        proxy.replacement = "quill"
        proxy.findNext()
        proxy.replaceCurrent()
        #expect(core.text.contains("quill of recall"))
        #expect(proxy.matchCount == 3)

        var reasons: [Version.Reason] = []
        core.onBeforeLargeEdit = { reasons.append($0) }
        proxy.replaceAll()
        #expect(!core.text.lowercased().contains("ink"))
        #expect(core.text.contains("quill-wells"))
        #expect(reasons == [.replaceAll])
        fake.undoManager?.undo()
        #expect(core.text.contains("ink-wells"))
        #expect(core.text.contains("quill of recall"))

        proxy.regex = true
        proxy.findQuery = "(\\w+)-wells"
        proxy.replacement = "$1 pots"
        proxy.replaceAll()
        #expect(core.text.contains("more ink pots."))
        proxy.findQuery = "("
        #expect(proxy.search.isInvalid)
        #expect(proxy.matchCount == 0)
    }

    @Test func proxyNavigationRevealAndSpellCastingThroughFakeTextView() throws {
        let sample = "# Potions\n\nKeep the ink dry.\n"
        let (core, fake) = makeCore(sample)
        let url = URL(filePath: "/tmp/potions.md")
        core.fileURL = url
        let proxy = EditorProxy()
        core.proxy = proxy
        proxy.core = core

        #expect(proxy.headings.map(\.title) == ["Potions"])
        #expect(proxy.headings.map(\.level) == [1])

        fake.isAttachedToWindow = false
        let dryRange = (sample as NSString).range(of: "dry")
        proxy.revealWhenReady(dryRange, in: url)
        #expect(fake.editorSelection != dryRange)
        fake.isAttachedToWindow = true
        proxy.applyPendingReveal()
        #expect(fake.editorSelection == dryRange)
        #expect(fake.findIndicatorRanges.last == dryRange)

        let quote = try #require(Spellbook.standard.first { $0.id == "quote" })
        fake.editorSelection = NSRange(location: (sample as NSString).range(of: "Keep").location, length: 0)
        proxy.cast(quote)
        #expect(core.text.contains("> Keep the ink dry."))

        proxy.replaceText("# Restored\n", actionName: "Restore Version")
        #expect(core.text == "# Restored\n")
        fake.undoManager?.undo()
        #expect(core.text.contains("> Keep the ink dry."))
    }
}

extension EditorMenuItem {
    fileprivate var menuLabel: String {
        switch self {
        case .action(let title, _, _): title
        case .submenu(let title, _): title
        case .separator: "---"
        }
    }
}

@MainActor private func makeFakeCore(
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
