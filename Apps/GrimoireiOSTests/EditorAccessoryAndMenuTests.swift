import Foundation
import GrimoireCore
import Testing
import UIKit

@testable import Grimoire
@testable import GrimoireEditor

@Suite("iOS Editor Accessory, Block Menu, and Edit Menu")
@MainActor
struct EditorAccessoryAndMenuTests {
    @Test func formatBarActionsAndDoneKeepOrDismissKeyboard() {
        let (window, controller) = makeHostedEditor("make it bold")
        let textView = controller.textView
        #expect(textView.inputAccessoryView != nil)
        #expect(textView.becomeFirstResponder())
        #expect(textView.isFirstResponder)

        #expect(
            controller.formatBarButtonTitles == [
                "Blocks", "Heading", "Bold", "Italic", "List", "To-do", "Link", "Code", "Undo", "Redo", "Done",
            ])

        textView.selectedRange = NSRange(location: 8, length: 4)
        controller.handleAccessoryAction(.format(.bold))
        #expect(controller.text == "make it **bold**")
        #expect(textView.isFirstResponder)
        #expect(controller.accessory.model.canUndo)

        controller.handleAccessoryAction(.format(.italic))
        #expect(controller.text == "make it ***bold***")
        #expect(textView.isFirstResponder)

        controller.handleAccessoryAction(.undo)
        #expect(controller.text == "make it **bold**")
        #expect(controller.accessory.model.canRedo)
        #expect(textView.isFirstResponder)

        controller.handleAccessoryAction(.redo)
        #expect(controller.text == "make it ***bold***")
        #expect(textView.isFirstResponder)

        controller.handleAccessoryAction(.format(.code))
        #expect(controller.text == "make it ***`bold`***")

        controller.handleAccessoryAction(.format(.heading))
        #expect(controller.text.hasPrefix("# "))
        controller.handleAccessoryAction(.format(.list))
        #expect(controller.text.hasPrefix("- "))
        controller.handleAccessoryAction(.format(.todo))
        #expect(controller.text.hasPrefix("- [ ] "))

        controller.load("word", flavor: .markdown)
        textView.selectedRange = NSRange(location: 0, length: 4)
        controller.handleAccessoryAction(.format(.link))
        #expect(controller.text == "[word]()")
        #expect(textView.isFirstResponder)

        controller.handleAccessoryAction(.dismissKeyboard)
        #expect(!textView.isFirstResponder)
        _ = window
    }

    @Test func slashAndBlocksButtonOpenBlockMenuFilterRemoveQueryAndKeepKeyboardUp() throws {
        let (window, controller) = makeHostedEditor("Intro\n\n")
        let textView = controller.textView
        #expect(textView.becomeFirstResponder())

        textView.selectedRange = NSRange(location: 7, length: 0)
        simulateTyping("/", in: controller)
        #expect(controller.isBlockMenuOpen)
        #expect(controller.accessory.currentHeight >= 236)
        #expect(textView.isFirstResponder)

        simulateTyping("h2", in: controller)
        #expect(controller.core.blockMenu.selectedItem?.id == "h2")
        #expect(textView.isFirstResponder)

        controller.chooseBlockMenuItem(controller.core.blockMenu.selected)
        #expect(!controller.isBlockMenuOpen)
        #expect(controller.accessory.currentHeight < 100)
        #expect(controller.text == "Intro\n\n## ")
        #expect(textView.isFirstResponder)

        // After space opens block menu; choosing Table inserts table and removes /query.
        controller.load("See ", flavor: .markdown)
        textView.selectedRange = NSRange(location: 4, length: 0)
        simulateTyping("/tab", in: controller)
        #expect(controller.isBlockMenuOpen)
        let tableIndex = try #require(controller.core.blockMenu.items.firstIndex { $0.id == "table" })
        controller.chooseBlockMenuItem(tableIndex)
        #expect(!controller.isBlockMenuOpen)
        #expect(controller.text.contains("| Column 1 | Column 2 |"))
        #expect(!controller.text.contains("/tab"))
        #expect(textView.isFirstResponder)

        // Blocks button also opens the block menu and respects Wording.
        controller.wording = .magic
        #expect(controller.formatBarButtonTitles.first == "Spells")
        controller.handleAccessoryAction(.openBlockMenu)
        #expect(controller.isBlockMenuOpen)
        #expect(controller.core.blockMenu.title == "Spells")
        #expect(textView.isFirstResponder)
        controller.handleAccessoryAction(.closeBlockMenu)
        #expect(!controller.isBlockMenuOpen)
        #expect(textView.isFirstResponder)
        _ = window
    }

    @Test func longPressEditMenuLeadsWithBlockSubmenuAndExecutesBlockActions() throws {
        let doc = "# First\n\nSecond\n"
        let (_, controller) = makeHostedEditor(doc)
        let textView = controller.textView

        let secondRange = (doc as NSString).range(of: "Second")
        let menu = try #require(
            controller.textView(textView, editMenuForTextIn: secondRange, suggestedActions: []))

        let blockMenu = try #require(menu.children.first as? UIMenu)
        #expect(blockMenu.title == "Block")
        #expect(blockMenu.children.map(\.title) == ["Turn Into", "Duplicate", "Move Up", "Move Down", "Delete"])

        let turnInto = try #require(blockMenu.children.first as? UIMenu)
        let quoteAction = try #require(turnInto.children.first { $0.title == "Quote" } as? UIAction)
        quoteAction.performWithSender(nil, target: nil)
        #expect(controller.text.contains("> Second"))

        let moveUp = try #require(
            blockSubmenu(in: controller, matching: "Second").children.first { $0.title == "Move Up" } as? UIAction)
        moveUp.performWithSender(nil, target: nil)
        #expect(controller.text.hasPrefix("> Second\n\n# First"))

        let topBlock = try blockSubmenu(in: controller, matching: "Second")
        let moveUpAtTop = try #require(topBlock.children.first { $0.title == "Move Up" } as? UIAction)
        #expect(moveUpAtTop.attributes.contains(.disabled))

        let moveDown = try #require(topBlock.children.first { $0.title == "Move Down" } as? UIAction)
        moveDown.performWithSender(nil, target: nil)
        #expect(controller.text.hasPrefix("# First\n\n> Second"))

        let dupBlock = try blockSubmenu(in: controller, matching: "Second")
        let duplicate = try #require(dupBlock.children.first { $0.title == "Duplicate" } as? UIAction)
        duplicate.performWithSender(nil, target: nil)
        #expect(controller.text.components(separatedBy: "> Second").count == 3)

        let delBlock = try blockSubmenu(in: controller, matching: "Second")
        let delete = try #require(delBlock.children.first { $0.title == "Delete" } as? UIAction)
        #expect(delete.attributes.contains(.destructive))
        delete.performWithSender(nil, target: nil)
        #expect(controller.text.components(separatedBy: "> Second").count == 2)
    }

    @Test func longPressEditMenuIncludesSpellingSuggestionsAndTableOperations() throws {
        let doc = "Wrng word\n\n| a | b |\n| --- | --- |\n| 1 | 2 |\n"
        let (_, controller) = makeHostedEditor(doc)
        let textView = controller.textView

        let spellRange = (doc as NSString).range(of: "Wrng")
        let spellMenu = try #require(
            controller.textView(textView, editMenuForTextIn: spellRange, suggestedActions: []))
        let spellTitles = flattenMenuTitles(spellMenu)
        #expect(spellMenu.children.first?.title == "Block")
        if !UITextChecker.availableLanguages.isEmpty {
            #expect(spellTitles.contains("Wrong") || spellTitles.contains("Wring"))
        }

        let tableOffset = (doc as NSString).range(of: "1").location
        let tableMenu = try #require(
            controller.textView(
                textView, editMenuForTextIn: NSRange(location: tableOffset, length: 0), suggestedActions: []))
        let tableTitles = flattenMenuTitles(tableMenu)
        #expect(tableMenu.children.first?.title == "Block")
        #expect(tableTitles.contains("Insert Row Above"))
        #expect(tableTitles.contains("Format Table"))
    }

    @Test func blockMenuAndEditMenuShowAIActionsWhenReadyAndHideOrExplainWhenUnavailable() throws {
        let doc = "# Notes\n\nRewrite this line.\n\n```swift\nlet x = 1\n```\n\n![img](pic.png)\n"
        let (window, controller) = makeHostedEditor(doc)
        let textView = controller.textView
        #expect(textView.becomeFirstResponder())

        // Unavailable: AI actions are hidden from block menu and edit menu, and block menu explains why.
        controller.intelligenceEnabled = false
        controller.intelligenceUnavailableMessage = "This iPhone can't run Apple Intelligence."
        controller.handleAccessoryAction(.openBlockMenu)
        #expect(controller.isBlockMenuOpen)
        #expect(!controller.core.blockMenu.items.contains { $0.id == "summarize" })
        #expect(controller.core.blockMenu.showsIntelligenceUnavailableNote)
        #expect(controller.core.blockMenu.intelligenceUnavailableMessage == "This iPhone can't run Apple Intelligence.")
        controller.handleAccessoryAction(.closeBlockMenu)

        let rewriteRange = (doc as NSString).range(of: "Rewrite this line.")
        textView.selectedRange = rewriteRange
        let disabledMenu = try #require(
            controller.textView(textView, editMenuForTextIn: rewriteRange, suggestedActions: []))
        let disabledTitles = flattenMenuTitles(disabledMenu)
        #expect(!disabledTitles.contains("Rewrite"))
        #expect(!disabledTitles.contains("Shorten"))
        #expect(!disabledTitles.contains("Expand"))

        // Ready: AI actions show in block menu and edit menu, but image AI actions remain excluded on iPhone v1.
        var casts: [IntelligenceCast] = []
        controller.intelligenceEnabled = true
        controller.intelligenceUnavailableMessage = nil
        controller.onIntelligence = { casts.append($0) }

        textView.selectedRange = NSRange(location: 0, length: 0)
        controller.handleAccessoryAction(.openBlockMenu)
        #expect(!controller.core.blockMenu.showsIntelligenceUnavailableNote)
        let summarizeIndex = try #require(controller.core.blockMenu.items.firstIndex { $0.id == "summarize" })
        controller.chooseBlockMenuItem(summarizeIndex)
        #expect(!controller.isBlockMenuOpen)
        #expect(casts.last?.command == "summarize")

        textView.selectedRange = rewriteRange
        let enabledMenu = try #require(
            controller.textView(textView, editMenuForTextIn: rewriteRange, suggestedActions: []))
        let enabledTitles = flattenMenuTitles(enabledMenu)
        #expect(enabledTitles.contains("Rewrite"))
        #expect(enabledTitles.contains("Shorten"))
        #expect(enabledTitles.contains("Expand"))

        let codeOffset = (doc as NSString).range(of: "let x").location
        textView.selectedRange = NSRange(location: codeOffset, length: 0)
        let codeMenu = try #require(
            controller.textView(
                textView, editMenuForTextIn: NSRange(location: codeOffset, length: 0), suggestedActions: []))
        #expect(flattenMenuTitles(codeMenu).contains("Explain Code"))

        let imageOffset = (doc as NSString).range(of: "pic.png").location
        textView.selectedRange = NSRange(location: imageOffset, length: 0)
        let imageMenu = try #require(
            controller.textView(
                textView, editMenuForTextIn: NSRange(location: imageOffset, length: 0), suggestedActions: []))
        let imageTitles = flattenMenuTitles(imageMenu)
        #expect(!imageTitles.contains("Describe Image"))
        #expect(!imageTitles.contains("Image to Markdown…"))
        _ = window
    }

    @Test func streamedInsertionDisplaysKeepDiscardBarAndKeepsOrDiscardsCleanly() async throws {
        let initial = "# Notes\n\nOriginal line.\n"
        let (window, controller) = makeHostedEditor(initial)
        let textView = controller.textView
        let proxy = EditorProxy()
        controller.proxy = proxy
        proxy.core = controller.core
        var reasons: [Version.Reason] = []
        controller.onBeforeLargeEdit = { reasons.append($0) }
        #expect(textView.becomeFirstResponder())

        let targetRange = (initial as NSString).range(of: "Original line.")
        controller.streamInsertion(
            makeStream(["Rewritten ", "line."]), replacing: targetRange, actionName: "Rewrite")
        await waitUntilStreamingFinishes(controller)

        #expect(controller.text == "# Notes\n\nRewritten line.\n")
        #expect(controller.isAwaitingKeep)
        #expect(controller.accessory.model.streaming?.isFinished == true)
        #expect(proxy.streamingHint?.isFinished == true)
        #expect(proxy.isAwaitingKeep)

        // Discard restores the original text without adding an undo entry.
        controller.handleAccessoryAction(.discardStreamed)
        #expect(!controller.isStreaming)
        #expect(!proxy.isStreaming)
        #expect(controller.accessory.model.streaming == nil)
        #expect(controller.text == initial)
        #expect(textView.undoManager?.canUndo == false)

        // Stream again and Keep: persists the edit as one undoable change.
        controller.streamInsertion(
            makeStream(["Rewritten ", "line."]), replacing: targetRange, actionName: "Rewrite")
        await waitUntilStreamingFinishes(controller)
        controller.handleAccessoryAction(.keepStreamed)

        #expect(!controller.isStreaming)
        #expect(!proxy.isStreaming)
        #expect(controller.accessory.model.streaming == nil)
        #expect(controller.text == "# Notes\n\nRewritten line.\n")
        #expect(reasons == [.intelligence, .intelligence])
        #expect(textView.undoManager?.canUndo == true)

        controller.performUndo()
        #expect(controller.text == initial)

        // Hardware/software Return keeps when awaiting keep, and Escape discards.
        controller.streamInsertion(
            makeStream(["Draft ", "two."]), replacing: targetRange, actionName: "Rewrite")
        await waitUntilStreamingFinishes(controller)
        let allowReturn = controller.textView(
            textView, shouldChangeTextInRanges: [NSValue(range: textView.selectedRange)], replacementText: "\n")
        #expect(!allowReturn)
        #expect(!controller.isStreaming)
        #expect(controller.text == "# Notes\n\nDraft two.\n")

        controller.streamInsertion(
            makeStream(["Temp."]), replacing: (controller.text as NSString).range(of: "Draft two."),
            actionName: "Rewrite")
        await waitUntilStreamingFinishes(controller)
        #expect(controller.handleStreamingEscape())
        #expect(!controller.isStreaming)
        #expect(controller.text == "# Notes\n\nDraft two.\n")
        _ = window
    }

    // MARK: - Helpers

    private func makeHostedEditor(_ text: String) -> (UIWindow, EditorController) {
        BrandFont.register()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 466, height: 678))
        let controller = EditorController()
        controller.textView.frame = window.bounds
        window.addSubview(controller.textView)
        window.makeKeyAndVisible()
        controller.load(text, flavor: .markdown)
        return (window, controller)
    }

    private func blockSubmenu(in controller: EditorController, matching substring: String) throws -> UIMenu {
        let range = (controller.text as NSString).range(of: substring)
        let menu = try #require(
            controller.textView(controller.textView, editMenuForTextIn: range, suggestedActions: []))
        return try #require(menu.children.first as? UIMenu)
    }

    private func flattenMenuTitles(_ menu: UIMenu) -> [String] {
        menu.children.flatMap { element -> [String] in
            if let submenu = element as? UIMenu {
                return [submenu.title] + flattenMenuTitles(submenu)
            }
            return [element.title]
        }
    }

    private func simulateTyping(_ string: String, in controller: EditorController) {
        let textView = controller.textView
        for character in string {
            let text = String(character)
            let range = textView.selectedRange
            let allow = controller.textView(
                textView, shouldChangeTextInRanges: [NSValue(range: range)], replacementText: text)
            if allow {
                textView.textStorage.replaceCharacters(in: range, with: text)
                textView.selectedRange = NSRange(location: range.location + text.utf16.count, length: 0)
                controller.textViewDidChange(textView)
            }
        }
    }

    private func makeStream(_ pieces: [String]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            var accumulated = ""
            for piece in pieces {
                accumulated += piece
                continuation.yield(accumulated)
            }
            continuation.finish()
        }
    }

    private func waitUntilStreamingFinishes(_ controller: EditorController) async {
        for _ in 0..<100 where !controller.isAwaitingKeep && controller.isStreaming {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}
