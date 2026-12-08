import Foundation
import GrimoireCore
import Testing
import UIKit

@testable import Grimoire
@testable import GrimoireEditor

@Suite("iOS Editor Hardware Keyboard Bindings")
@MainActor
struct EditorHardwareKeyboardTests {
    @Test func tabAndShiftTabKeyCommandsIndentOutdentNavigateTablesAndRespectEditability() throws {
        let (window, controller) = makeHostedEditor("- One\n- Two\n")
        let textView = controller.textView
        #expect(textView.becomeFirstResponder())

        let commands = try #require(textView.keyCommands)
        let indent = try #require(commands.first { $0.input == "\t" && $0.modifierFlags.isEmpty })
        let outdent = try #require(commands.first { $0.input == "\t" && $0.modifierFlags == .shift })
        #expect(indent.wantsPriorityOverSystemBehavior)
        #expect(outdent.wantsPriorityOverSystemBehavior)

        let indentAction = try #require(indent.action)
        let outdentAction = try #require(outdent.action)
        #expect(textView.canPerformAction(indentAction, withSender: indent))
        #expect(textView.canPerformAction(outdentAction, withSender: outdent))

        let twoOffset = (controller.text as NSString).range(of: "Two").location
        textView.selectedRange = NSRange(location: twoOffset, length: 0)
        textView.perform(indentAction, with: indent)
        #expect(controller.text == "- One\n  - Two\n")
        #expect(textView.undoManager?.canUndo == true)

        textView.perform(outdentAction, with: outdent)
        #expect(controller.text == "- One\n- Two\n")

        // Undo outdent returns to nested list item.
        controller.performUndo()
        #expect(controller.text == "- One\n  - Two\n")

        // Inside a table, Tab moves to next cell and Shift-Tab moves back.
        controller.load("| a | b |\n| --- | --- |\n| 1 | 2 |\n", flavor: .markdown)
        let firstCell = (controller.text as NSString).range(of: "1").location
        textView.selectedRange = NSRange(location: firstCell, length: 0)
        textView.perform(indentAction, with: indent)
        let secondCell = (controller.text as NSString).range(of: "2")
        #expect(NSLocationInRange(textView.selectedRange.location, NSRange(location: secondCell.location, length: 2)))

        textView.perform(outdentAction, with: outdent)
        let formattedFirstCell = (controller.text as NSString).range(of: "1")
        #expect(
            NSLocationInRange(
                textView.selectedRange.location, NSRange(location: formattedFirstCell.location, length: 2)))

        // Outside lists and tables, Tab inserts spaces (or literal tab when indentsWithTabs is true).
        controller.load("Plain", flavor: .markdown)
        textView.selectedRange = NSRange(location: 0, length: 0)
        textView.perform(indentAction, with: indent)
        #expect(controller.text == "    Plain")

        controller.indentsWithTabs = true
        controller.load("Plain", flavor: .markdown)
        textView.selectedRange = NSRange(location: 0, length: 0)
        textView.perform(indentAction, with: indent)
        #expect(controller.text == "\tPlain")

        // When not editable, indent/outdent are disabled.
        textView.isEditable = false
        #expect(!textView.canPerformAction(indentAction, withSender: indent))
        #expect(!textView.canPerformAction(outdentAction, withSender: outdent))
        _ = window
    }

    @Test func blockMenuKeyCommandsGateWhenClosedAndNavigateAndApplyWhenOpen() throws {
        let (window, controller) = makeHostedEditor("Intro\n\n")
        let textView = controller.textView
        #expect(textView.becomeFirstResponder())
        #expect(!controller.core.blockMenu.isOpen)

        let closedCommands = textView.keyCommands ?? []
        #expect(!closedCommands.contains { $0.input == UIKeyCommand.inputUpArrow && $0.modifierFlags.isEmpty })
        #expect(!closedCommands.contains { $0.input == UIKeyCommand.inputDownArrow && $0.modifierFlags.isEmpty })
        #expect(!closedCommands.contains { $0.input == "\r" && $0.modifierFlags.isEmpty })
        #expect(!closedCommands.contains { $0.input == UIKeyCommand.inputEscape && $0.modifierFlags.isEmpty })

        textView.selectedRange = NSRange(location: 7, length: 0)
        simulateTyping("/", in: controller)
        #expect(controller.isBlockMenuOpen)
        #expect(controller.core.blockMenu.isOpen)

        let commands = try blockMenuCommands(in: textView)
        #expect(commands.moveUp.wantsPriorityOverSystemBehavior)
        #expect(commands.moveDown.wantsPriorityOverSystemBehavior)
        #expect(commands.choose.wantsPriorityOverSystemBehavior)
        #expect(commands.close.wantsPriorityOverSystemBehavior)

        let itemCount = controller.core.blockMenu.items.count
        #expect(itemCount > 2)
        #expect(controller.core.blockMenu.selected == 0)
        textView.perform(commands.downAction, with: commands.moveDown)
        #expect(controller.core.blockMenu.selected == 1)
        textView.perform(commands.upAction, with: commands.moveUp)
        #expect(controller.core.blockMenu.selected == 0)
        textView.perform(commands.upAction, with: commands.moveUp)
        #expect(controller.core.blockMenu.selected == itemCount - 1)

        simulateTyping("h", in: controller)
        let h2Index = try #require(controller.core.blockMenu.items.firstIndex { $0.id == "h2" })
        while controller.core.blockMenu.selected != h2Index {
            textView.perform(commands.downAction, with: commands.moveDown)
        }
        textView.perform(commands.chooseAction, with: commands.choose)
        #expect(!controller.isBlockMenuOpen)
        #expect(!controller.core.blockMenu.isOpen)
        #expect(controller.text == "Intro\n\n## ")

        #expect(!textView.canPerformAction(commands.upAction, withSender: commands.moveUp))
        #expect(!textView.canPerformAction(commands.downAction, withSender: commands.moveDown))
        #expect(!textView.canPerformAction(commands.chooseAction, withSender: commands.choose))
        #expect(!textView.canPerformAction(commands.closeAction, withSender: commands.close))
        #expect(!(textView.keyCommands ?? []).contains { $0.input == UIKeyCommand.inputUpArrow })
        _ = window
    }

    private struct BlockMenuKeyCommandSet {
        let moveUp: UIKeyCommand
        let moveDown: UIKeyCommand
        let choose: UIKeyCommand
        let close: UIKeyCommand
        let upAction: Selector
        let downAction: Selector
        let chooseAction: Selector
        let closeAction: Selector
    }

    private func blockMenuCommands(in textView: MarkdownTextView) throws -> BlockMenuKeyCommandSet {
        let openCommands = try #require(textView.keyCommands)
        let moveUp = try #require(
            openCommands.first { $0.input == UIKeyCommand.inputUpArrow && $0.modifierFlags.isEmpty })
        let moveDown = try #require(
            openCommands.first { $0.input == UIKeyCommand.inputDownArrow && $0.modifierFlags.isEmpty })
        let choose = try #require(openCommands.first { $0.input == "\r" && $0.modifierFlags.isEmpty })
        let close = try #require(
            openCommands.first { $0.input == UIKeyCommand.inputEscape && $0.modifierFlags.isEmpty })
        let upAction = try #require(moveUp.action)
        let downAction = try #require(moveDown.action)
        let chooseAction = try #require(choose.action)
        let closeAction = try #require(close.action)
        #expect(textView.canPerformAction(upAction, withSender: moveUp))
        #expect(textView.canPerformAction(downAction, withSender: moveDown))
        #expect(textView.canPerformAction(chooseAction, withSender: choose))
        #expect(textView.canPerformAction(closeAction, withSender: close))
        return BlockMenuKeyCommandSet(
            moveUp: moveUp, moveDown: moveDown, choose: choose, close: close,
            upAction: upAction, downAction: downAction, chooseAction: chooseAction, closeAction: closeAction)
    }

    @Test func blockMenuEscapeEmptyReturnAndStreamingPreserveBehavior() async throws {
        let (window, controller) = makeHostedEditor("Note\n\n")
        let textView = controller.textView
        #expect(textView.becomeFirstResponder())

        textView.selectedRange = NSRange(location: 6, length: 0)
        simulateTyping("/zzzz", in: controller)
        let emptyCommands = try #require(textView.keyCommands)
        let choose = try #require(emptyCommands.first { $0.input == "\r" && $0.modifierFlags.isEmpty })
        let close = try #require(
            emptyCommands.first { $0.input == UIKeyCommand.inputEscape && $0.modifierFlags.isEmpty })
        #expect(controller.core.blockMenu.isOpen)
        #expect(controller.core.blockMenu.items.isEmpty)
        textView.perform(try #require(choose.action), with: choose)
        #expect(!controller.core.blockMenu.isOpen)
        #expect(controller.text == "Note\n\n/zzzz")

        controller.load("Keep me", flavor: .markdown)
        textView.selectedRange = NSRange(location: 7, length: 0)
        controller.openBlockMenuFromAccessory()
        #expect(controller.core.blockMenu.isOpen)
        textView.perform(try #require(close.action), with: close)
        #expect(!controller.core.blockMenu.isOpen)
        #expect(!controller.isBlockMenuOpen)
        #expect(controller.text == "Keep me")

        let targetRange = (controller.text as NSString).range(of: "Keep me")
        let stream = AsyncThrowingStream<String, Error> { continuation in
            continuation.yield("Streamed")
            continuation.finish()
        }
        controller.streamInsertion(stream, replacing: targetRange, actionName: "Rewrite")
        for _ in 0..<100 where !controller.isAwaitingKeep && controller.isStreaming {
            try? await Task.sleep(for: .milliseconds(10))
        }
        let streamingCommands = try #require(textView.keyCommands)
        let keep = try #require(streamingCommands.first { $0.input == "\r" && $0.modifierFlags.isEmpty })
        let discard = try #require(
            streamingCommands.first { $0.input == UIKeyCommand.inputEscape && $0.modifierFlags.isEmpty })
        let discardAction = try #require(discard.action)
        #expect(textView.canPerformAction(try #require(keep.action), withSender: keep))
        #expect(textView.canPerformAction(discardAction, withSender: discard))
        textView.perform(discardAction, with: discard)
        #expect(!controller.isStreaming)
        #expect(controller.text == "Keep me")
        _ = window
    }

    // MARK: - Helpers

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
}
