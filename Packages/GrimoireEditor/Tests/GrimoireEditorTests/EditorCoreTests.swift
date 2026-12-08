import CoreGraphics
import Foundation
import GrimoireCore
import Testing

@testable import GrimoireEditor

@MainActor @Suite(.serialized, EditorFixtureScope()) struct EditorCoreTests {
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

    @Test func loadAndIncrementalEditUpdateIndexAndStyling() {
        let (core, fake) = makeCore("# Title\n\nPlain text\n")
        var changedText = ""
        core.onTextChange = { changedText = $0 }

        #expect(core.index.blocks.map(\.kind) == [.heading(level: 1), .paragraph])
        #expect(fake.fontSize(at: 2) == 34)
        let plainOffset = ("# Title\n\nPlain text\n" as NSString).range(of: "Plain").location
        #expect(fake.fontSize(at: plainOffset) == 15.5)

        fake.simulateTyping("## ", at: plainOffset)

        #expect(core.index.blocks.map(\.kind) == [.heading(level: 1), .heading(level: 2)])
        #expect(fake.fontSize(at: plainOffset + 3) == 20)
        #expect(changedText == "# Title\n\n## Plain text\n")
        #expect(core.index.document.markdown == changedText)
    }

    @Test func movingSelectionRevealsMarkersInCaretsBlockAndHidesPrevious() {
        let sample = "# Title\n\nSome **bold** text.\n"
        let (core, fake) = makeCore(sample)
        let boldOffset = (sample as NSString).range(of: "bold").location

        // Caret starts at 0 in heading: heading marker '#' is visible, paragraph '**' is hidden.
        #expect(core.revealed == 0)
        #expect(fake.fontSize(at: 0) == 34)
        #expect((fake.fontSize(at: boldOffset - 1) ?? 99) < 1)

        // Move caret into paragraph: '**' is revealed and heading '#' shrinks to hidden.
        fake.editorSelection = NSRange(location: boldOffset, length: 0)
        #expect(core.revealed == 1)
        #expect(fake.fontSize(at: boldOffset - 1) == 15.5)
        #expect((fake.fontSize(at: 0) ?? 99) < 1)
    }

    @Test func revealsAllMarkersAndRawModeRevealMarkers() {
        let sample = "# Title\n\nSome **bold** text.\n"
        let (core, fake) = makeCore(sample, caret: 0)
        let boldOffset = (sample as NSString).range(of: "bold").location

        #expect((fake.fontSize(at: boldOffset - 1) ?? 99) < 1)
        core.revealsAllMarkers = true
        #expect(fake.fontSize(at: boldOffset - 1) == 15.5)
        core.revealsAllMarkers = false
        #expect((fake.fontSize(at: boldOffset - 1) ?? 99) < 1)

        core.mode = .raw
        #expect(fake.fontSize(at: boldOffset - 1) == 14)
        core.mode = .preview
        #expect((fake.fontSize(at: boldOffset - 1) ?? 99) < 1)
    }

    @Test func movingAcrossTableRowsRestylesTableMarkers() {
        let table = "| **a** | b |\n| --- | --- |\n| **1** | 2 |\n"
        let (core, fake) = makeCore(table, caret: 2)
        let row0Marker = (table as NSString).range(of: "**a**").location
        let row2Marker = (table as NSString).range(of: "**1**").location

        // Caret in row 0: row 0 inline marker is revealed; row 2 inline marker is hidden.
        #expect(core.revealed == 0)
        #expect(fake.fontSize(at: row0Marker) == 15.5)
        #expect((fake.fontSize(at: row2Marker) ?? 99) < 1)

        // Move caret to row 2 inside the same table block.
        fake.editorSelection = NSRange(location: row2Marker + 2, length: 0)
        #expect(core.revealed == 0)
        #expect(fake.fontSize(at: row2Marker) == 15.5)
        #expect((fake.fontSize(at: row0Marker) ?? 99) < 1)
    }

    @Test func slashOpensBlockMenuFiltersRemovesQueryAndRecordsUndo() {
        let (core, fake) = makeCore("Intro\n\n", caret: 7, freshDefaults: true)
        var shownAnchors: [Int] = []
        var closeCount = 0
        core.onBlockMenuShow = { shownAnchors.append($0) }
        core.onBlockMenuClose = { closeCount += 1 }

        fake.simulateTyping("/")
        #expect(core.blockMenuSession != nil)
        #expect(core.blockMenu.title == "Blocks")
        #expect(core.blockMenu.items.count == Spellbook.standard.count - 1)
        #expect(!core.blockMenu.items.contains { $0.id == "image" })
        #expect(shownAnchors.last == 7)

        fake.simulateTyping("h2")
        #expect(core.blockMenu.selectedItem?.id == "h2")

        core.chooseBlockMenuItem(core.blockMenu.selected)
        #expect(core.text == "Intro\n\n## ")
        #expect(core.blockMenuSession == nil)
        #expect(closeCount >= 1)
        #expect(core.recentBlockCommands == ["h2"])
        #expect(fake.undoManager?.undoActionName == "Insert Heading 2")
        fake.undoManager?.undo()
        #expect(core.text == "Intro\n\n/h2")
    }

    @Test func doubleSlashAndInvalidContextsCloseOrSuppressBlockMenu() {
        let (doubleSlash, fakeDouble) = makeCore("", caret: 0, freshDefaults: true)
        fakeDouble.simulateTyping("//")
        #expect(doubleSlash.text == "/")
        #expect(doubleSlash.blockMenuSession == nil)

        let (midWord, fakeMid) = makeCore("and", caret: 3, freshDefaults: true)
        fakeMid.simulateTyping("/")
        #expect(midWord.blockMenuSession == nil)

        let (inCode, fakeCode) = makeCore("```\n", caret: 4, freshDefaults: true)
        fakeCode.simulateTyping("/")
        #expect(inCode.blockMenuSession == nil)

        let (inFrontmatter, fakeFM) = makeCore("---\ntitle: \n---\n\nBody\n", caret: 11, freshDefaults: true)
        fakeFM.simulateTyping("/")
        #expect(inFrontmatter.blockMenuSession == nil)

        let (afterSpace, fakeSpace) = makeCore("Run ", caret: 4, freshDefaults: true)
        fakeSpace.simulateTyping("/")
        #expect(afterSpace.blockMenuSession != nil)
    }

    @Test func codeBlockMenuFollowsWithLanguagePicker() {
        let (core, fake) = makeCore("", caret: 0, freshDefaults: true)
        fake.simulateTyping("/code")
        core.chooseBlockMenuItem(core.blockMenu.selected)
        #expect(core.text == "```\n\n```")
        #expect(core.blockMenu.title == "Language")
        fake.simulateTyping("sw")
        #expect(core.blockMenu.selectedItem?.id == "swift")
        core.chooseBlockMenuItem(core.blockMenu.selected)
        #expect(core.text == "```swift\n\n```")
        #expect(fake.editorSelection.location == 9)
    }

    @Test func wordingAndIntelligencePlanThroughBlockMenu() {
        let (core, fake) = makeCore("# Ink\n\nSome words.\n\n", caret: 20, freshDefaults: true)
        core.intelligenceEnabled = true
        var planned: IntelligenceCast?
        core.onIntelligence = { planned = $0 }

        fake.simulateTyping("/translate")
        #expect(core.blockMenu.title == "Blocks")
        core.wording = .magic
        #expect(core.blockMenu.title == "Spells")
        #expect(core.blockMenu.returnHint == "↵ cast")

        let translateIdx = core.blockMenu.items.firstIndex { $0.id == "translate" } ?? 0
        core.chooseBlockMenuItem(translateIdx)
        #expect(planned == nil)
        #expect(core.blockMenu.title == "Translate into")
        let frenchIdx = core.blockMenu.items.firstIndex { $0.id == "French" } ?? 0
        core.chooseBlockMenuItem(frenchIdx)
        #expect(planned?.command == "translate")
        #expect(planned?.language == "French")
        #expect(planned?.source == "Some words.")
    }

    @Test func blockActionsAndTaskToggleUpdateIndexAndScroll() {
        let (core, fake) = makeCore("# A\n\nB\n\n- [ ] Task\n", caret: 6)
        core.moveBlock(0, to: 1)
        #expect(core.text == "B\n\n# A\n\n- [ ] Task\n")
        #expect(!fake.scrolledRanges.isEmpty)

        core.duplicateBlock(1)
        #expect(core.text == "B\n\n# A\n\n# A\n\n- [ ] Task\n")

        core.convertBlock(0, to: .heading(level: 2))
        #expect(core.text == "## B\n\n# A\n\n# A\n\n- [ ] Task\n")

        core.deleteBlock(2)
        #expect(core.text == "## B\n\n# A\n\n- [ ] Task\n")

        let taskOffset = (core.text as NSString).range(of: "Task").location
        core.toggleTask(at: taskOffset)
        #expect(core.text == "## B\n\n# A\n\n- [x] Task\n")
        #expect(fake.undoManager?.undoActionName == "Toggle Task")
    }
}
