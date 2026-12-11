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

    @Test func accessoryHeightClampsTheBlockMenuOnShortAndCompactWindows() {
        #expect(
            EditorAccessorySizing.height(
                isShowingBlockMenu: false, fontScale: 1, availableHeight: 844, isCompactHeight: false) == 52)
        #expect(
            EditorAccessorySizing.height(
                isShowingBlockMenu: false, fontScale: 2, availableHeight: 390, isCompactHeight: true) == 104)

        // A portrait iPhone keeps the full block menu.
        #expect(
            EditorAccessorySizing.height(
                isShowingBlockMenu: true, fontScale: 1, availableHeight: 844, isCompactHeight: false) == 236)
        // Larger text grows it, but no further than its maximum.
        #expect(
            EditorAccessorySizing.height(
                isShowingBlockMenu: true, fontScale: 2, availableHeight: 844, isCompactHeight: false) == 280)
        // A short window, such as iPhone Duo's outer display, caps it to half the height.
        #expect(
            EditorAccessorySizing.height(
                isShowingBlockMenu: true, fontScale: 1, availableHeight: 400, isCompactHeight: false) == 200)
        // A compact-height window also holds the keyboard, so the menu gets less of it.
        #expect(
            EditorAccessorySizing.height(
                isShowingBlockMenu: true, fontScale: 1, availableHeight: 390, isCompactHeight: true) == 150)
        // Never smaller than the menu's own rows, even when the window is tiny.
        #expect(
            EditorAccessorySizing.height(
                isShowingBlockMenu: true, fontScale: 1, availableHeight: 200, isCompactHeight: true) == 150)
        // Without a window to measure, the scaled height stands.
        #expect(
            EditorAccessorySizing.height(
                isShowingBlockMenu: true, fontScale: 1, availableHeight: nil, isCompactHeight: true) == 236)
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
}
