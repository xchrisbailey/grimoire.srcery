import Foundation
import GrimoireCore
import Testing

@testable import GrimoireEditor

@MainActor @Suite(.serialized, EditorFixtureScope()) struct EditorCoreFormattingAndBlockMenuTests {
    private func makeCore(
        _ text: String = "", mode: EditorMode = .preview, caret: Int? = nil, freshDefaults: Bool = false
    ) -> (EditorCore, FakeEditorTextView) {
        BrandFontTests.registerRepoFonts()
        let fake = FakeEditorTextView()
        let core = EditorCore(textView: fake)
        if freshDefaults {
            guard let preferences = EditorTestContext.preferences else {
                preconditionFailure("Fresh editor defaults require EditorFixtureScope")
            }
            let defaults = EditorTestDefaults()
            preferences.register(defaults)
            core.defaults = defaults
        }
        fake.attach(to: core)
        core.styler.highlightsSynchronously = true
        core.mode = mode
        core.load(text, flavor: .markdown)
        if let caret {
            fake.editorSelection = NSRange(location: caret, length: 0)
        }
        return (core, fake)
    }

    @Test func inlineFormatActionsWrapUnwrapAndInsertAtCaret() {
        let (core, fake) = makeCore("make it bold", caret: 0)

        fake.editorSelection = NSRange(location: 8, length: 4)
        core.performFormat(.bold)
        #expect(core.text == "make it **bold**")
        #expect(fake.editorSelection == NSRange(location: 10, length: 4))
        core.performFormat(.bold)
        #expect(core.text == "make it bold")
        #expect(fake.editorSelection == NSRange(location: 8, length: 4))

        core.performFormat(.italic)
        #expect(core.text == "make it *bold*")
        core.performFormat(.italic)
        #expect(core.text == "make it bold")

        core.performFormat(.code)
        #expect(core.text == "make it `bold`")
        core.performFormat(.code)
        #expect(core.text == "make it bold")

        core.performFormat(.link)
        #expect(core.text == "make it [bold]()")
        #expect(fake.editorSelection == NSRange(location: 15, length: 0))

        fake.undoManager?.undo()
        #expect(core.text == "make it bold")
        fake.undoManager?.redo()
        #expect(core.text == "make it [bold]()")

        core.load("Hi ", flavor: .markdown)
        fake.editorSelection = NSRange(location: 3, length: 0)
        core.performFormat(.bold)
        #expect(core.text == "Hi ****")
        #expect(fake.editorSelection == NSRange(location: 5, length: 0))
        core.performFormat(.bold)
        #expect(core.text == "Hi ")

        core.performFormat(.italic)
        #expect(core.text == "Hi **")
        #expect(fake.editorSelection == NSRange(location: 4, length: 0))

        core.load("Hi ", flavor: .markdown)
        fake.editorSelection = NSRange(location: 3, length: 0)
        core.performFormat(.code)
        #expect(core.text == "Hi ``")
        #expect(fake.editorSelection == NSRange(location: 4, length: 0))

        core.load("Hi ", flavor: .markdown)
        fake.editorSelection = NSRange(location: 3, length: 0)
        core.performFormat(.link)
        #expect(core.text == "Hi []()")
        #expect(fake.editorSelection == NSRange(location: 4, length: 0))
    }

    @Test func lineFormatActionsToggleHeadingListAndTodo() {
        let (core, fake) = makeCore("", caret: 0)

        core.performFormat(.heading)
        #expect(core.text == "# ")
        core.performFormat(.heading)
        #expect(core.text == "")

        core.load("Item", flavor: .markdown)
        fake.editorSelection = NSRange(location: 4, length: 0)
        core.performFormat(.list)
        #expect(core.text == "- Item")
        core.performFormat(.todo)
        #expect(core.text == "- [ ] Item")
        core.performFormat(.todo)
        #expect(core.text == "Item")
    }

    @Test func openingBlockMenuFromButtonFiltersWithoutSlashAndRemovesQueryOnChoose() {
        let (core, fake) = makeCore("Alpha", caret: 5, freshDefaults: true)
        core.openBlockMenu()
        #expect(core.blockMenuSession != nil)
        #expect(core.blockMenu.items.count == Spellbook.standard.count - 1)
        #expect(!core.blockMenu.items.contains { $0.id == "image" })
        #expect(core.blockMenu.query.isEmpty)

        fake.simulateTyping("h2")
        #expect(core.blockMenu.query == "h2")
        #expect(core.blockMenu.selectedItem?.id == "h2")

        core.chooseBlockMenuItem(core.blockMenu.selected)
        #expect(core.blockMenuSession == nil)
        #expect(core.text == "## Alpha")
    }

    @Test func editMenuIncludesLeadingBlockSubmenuWithTurnIntoDuplicateMoveAndDelete() throws {
        let doc = "# One\n\nTwo\n\n| a | b |\n| --- | --- |\n| 1 | 2 |\n"
        let (core, fake) = makeCore(doc)
        let twoOffset = (doc as NSString).range(of: "Two").location
        fake.editorSelection = NSRange(location: twoOffset, length: 0)

        let menu = core.editMenuItems(
            at: twoOffset, misspelledWord: "Two", spellingRange: NSRange(location: twoOffset, length: 3),
            spellingSuggestions: ["Too"], includeBlockMenu: true)

        guard case .submenu(let title, let blockChildren) = try #require(menu.first) else {
            Issue.record("Expected leading Block submenu")
            return
        }
        #expect(title == "Block")
        let childTitles = blockChildren.map(\.itemTitle)
        #expect(childTitles == ["Turn Into", "Duplicate", "Move Up", "Move Down", "Delete"])
        #expect(menu.map(\.itemTitle).contains("Too"))

        guard case .submenu(_, let turnIntoChildren) = try #require(blockChildren.first) else {
            Issue.record("Expected Turn Into submenu")
            return
        }
        let heading2Item = try #require(turnIntoChildren.first { $0.itemTitle == "Heading 2" })
        if case .action(_, _, let run) = heading2Item { run() }
        #expect(core.text.contains("## Two"))

        let afterConvertMenu = core.editMenuItems(at: twoOffset, includeBlockMenu: true)
        guard case .submenu(_, let actions) = try #require(afterConvertMenu.first) else {
            Issue.record("Expected Block submenu")
            return
        }
        if case .action(_, _, let moveUp) = actions[2] { moveUp() }
        #expect(core.text.hasPrefix("## Two\n\n# One"))

        let tableOffset = (core.text as NSString).range(of: "1").location
        let tableMenu = core.editMenuItems(at: tableOffset, includeBlockMenu: true)
        #expect(tableMenu.first?.itemTitle == "Block")
        #expect(tableMenu.map(\.itemTitle).contains("Insert Row Above"))
        #expect(tableMenu.map(\.itemTitle).contains("Format Table"))
    }

    @Test func blockMenuExplainsUnavailableIntelligenceOnlyWhenRelevant() {
        let (core, fake) = makeCore("", caret: 0, freshDefaults: true)
        core.intelligenceEnabled = false
        core.intelligenceUnavailableMessage = "This iPhone can't run Apple Intelligence."

        core.openBlockMenu()
        #expect(core.blockMenu.showsIntelligenceUnavailableNote)
        #expect(core.blockMenu.intelligenceUnavailableMessage == "This iPhone can't run Apple Intelligence.")
        #expect(!core.blockMenu.items.contains { $0.id == "summarize" })

        fake.simulateTyping("h2")
        #expect(!core.blockMenu.showsIntelligenceUnavailableNote)

        core.closeBlockMenu()
        core.load("", flavor: .markdown)
        fake.editorSelection = NSRange(location: 0, length: 0)
        core.openBlockMenu()
        fake.simulateTyping("sum")
        #expect(core.blockMenu.showsIntelligenceUnavailableNote)

        core.closeBlockMenu()
        core.intelligenceEnabled = true
        core.openBlockMenu()
        #expect(!core.blockMenu.showsIntelligenceUnavailableNote)
        #expect(core.blockMenu.items.contains { $0.id == "summarize" })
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
        let stream1 = AsyncThrowingStream<String, Error> { continuation in
            continuation.yield("Hi ")
            continuation.yield("Hi there")
            continuation.finish()
        }
        core.streamInsertion(stream1, replacing: NSRange(location: 0, length: 5), actionName: "Rewrite")
        for _ in 0..<100 where core.streaming?.isFinished != true && core.streaming != nil {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(proxy.streamingHint?.isFinished == true)
        #expect(proxy.isAwaitingKeep)

        proxy.keepStreamedText()
        #expect(!proxy.isStreaming)
        #expect(proxy.streamingHint == nil)
        #expect(core.text == "Hi there world")

        let stream2 = AsyncThrowingStream<String, Error> { continuation in
            continuation.yield("Bye")
            continuation.finish()
        }
        core.streamInsertion(stream2, replacing: NSRange(location: 0, length: 2), actionName: "Rewrite")
        for _ in 0..<100 where core.streaming?.isFinished != true && core.streaming != nil {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(proxy.isAwaitingKeep)
        proxy.discardStreamedText()
        #expect(!proxy.isStreaming)
        #expect(core.text == "Hi there world")
    }

    @Test func availableSpellsExcludesImageUnlessOnPickImageIsProvided() {
        let (core, fake) = makeCore("", caret: 0, freshDefaults: true)
        #expect(core.onPickImage == nil)
        #expect(!core.availableSpells.contains { $0.id == "image" })

        core.openBlockMenu()
        fake.simulateTyping("image")
        #expect(!core.blockMenu.items.contains { $0.id == "image" })
        core.closeBlockMenu()

        var pickedOffsets: [Int] = []
        core.onPickImage = { pickedOffsets.append($0) }
        #expect(core.availableSpells.contains { $0.id == "image" })
        core.load("", flavor: .markdown)
        fake.editorSelection = NSRange(location: 0, length: 0)
        core.openBlockMenu()
        fake.simulateTyping("image")
        #expect(core.blockMenu.items.contains { $0.id == "image" })
        core.chooseBlockMenuItem(core.blockMenu.selected)
        #expect(pickedOffsets == [0])
    }

    @Test func insertSoftTabAlignsToNextStopUnlessTabsArePreferred() {
        let (core, fake) = makeCore("ab", mode: .raw, caret: 2)
        var theme = core.styler.theme
        theme.tabWidth = 4
        core.styler.theme = theme

        #expect(core.insertSoftTab())
        #expect(core.text == "ab  ")
        #expect(fake.editorSelection == NSRange(location: 4, length: 0))

        #expect(core.insertSoftTab())
        #expect(core.text == "ab      ")

        core.indentsWithTabs = true
        #expect(!core.insertSoftTab())
        #expect(core.text == "ab      ")
    }
}

extension EditorMenuItem {
    fileprivate var itemTitle: String {
        switch self {
        case .action(let title, _, _): title
        case .submenu(let title, _): title
        case .separator: "---"
        }
    }
}
