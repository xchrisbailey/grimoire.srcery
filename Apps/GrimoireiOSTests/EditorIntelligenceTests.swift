import Foundation
import GrimoireCore
import GrimoireShell
import SwiftUI
import Testing
import UIKit

@testable import Grimoire
@testable import GrimoireEditor

@Suite("iOS Apple Intelligence, Writing Tools, and Streamed Insertion")
@MainActor
struct EditorIntelligenceTests {
    @Test func writingToolsBehaviorAndLifecycleReflectIntelligenceSettingAndPauseMarkdownShortcuts() {
        let controller = EditorController()
        let textView = controller.textView
        #expect(!controller.intelligenceEnabled)
        #expect(textView.writingToolsBehavior == .none)

        controller.intelligenceEnabled = true
        #expect(textView.writingToolsBehavior == .complete)
        controller.intelligenceEnabled = false
        #expect(textView.writingToolsBehavior == .none)

        var reasons: [Version.Reason] = []
        var changes: [String] = []
        controller.onBeforeLargeEdit = { reasons.append($0) }
        controller.onTextChange = { changes.append($0) }
        controller.intelligenceEnabled = true
        controller.load("Hello world", flavor: .markdown)

        controller.openBlockMenuFromAccessory()
        #expect(controller.isBlockMenuOpen)

        controller.textViewWritingToolsWillBegin(textView)
        #expect(!controller.isBlockMenuOpen)
        #expect(reasons == [.intelligence])
        #expect(controller.core.isWritingToolsActive)

        let replaceRange = (controller.text as NSString).range(of: "world")
        let allowSlash = controller.textView(
            textView, shouldChangeTextInRanges: [NSValue(range: replaceRange)], replacementText: "/h1 (")
        #expect(allowSlash)
        textView.textStorage.replaceCharacters(in: replaceRange, with: "/h1 (")
        controller.textViewDidChange(textView)
        #expect(!controller.isBlockMenuOpen)
        #expect(controller.text == "Hello /h1 (")

        controller.textViewWritingToolsDidEnd(textView)
        #expect(!controller.core.isWritingToolsActive)
        #expect(changes.last == "Hello /h1 (")
    }

    @Test func markdownEditorIntelligenceModifierWiresControllerAndStatus() {
        var text = "Hello"
        let binding = Binding(get: { text }, set: { text = $0 })
        let proxy = EditorProxy()
        var receivedCasts: [IntelligenceCast] = []
        let editor = MarkdownEditor(text: binding, fileURL: nil)
            .proxy(proxy)
            .intelligence(enabled: true, unavailableMessage: "Unavailable") { cast in
                receivedCasts.append(cast)
            }

        let uiWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        let host = UIHostingController(rootView: editor)
        host.view.frame = uiWindow.bounds
        uiWindow.addSubview(host.view)
        uiWindow.makeKeyAndVisible()
        host.view.layoutIfNeeded()

        #expect(proxy.hasEditor)
        #expect(proxy.core?.intelligenceEnabled == true)
        #expect(proxy.core?.intelligenceUnavailableMessage == "Unavailable")
        proxy.core?.castIntelligence(named: "continue", trigger: 5..<5)
        #expect(receivedCasts.last?.command == "continue")
    }

    @Test func blockMenuAndEditMenuHideOrExplainAIActionsWhenUnavailable() throws {
        let doc = "# Notes\n\nRewrite this line.\n\n```swift\nlet x = 1\n```\n"
        let (window, controller) = makeHostedEditor(doc)
        let textView = controller.textView
        #expect(textView.becomeFirstResponder())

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
        _ = window
    }

    @Test func blockMenuAndEditMenuShowAIActionsWhenReadyAndExcludeImageActions() throws {
        let doc = "# Notes\n\nRewrite this line.\n\n```swift\nlet x = 1\n```\n\n![img](pic.png)\n"
        let (window, controller) = makeHostedEditor(doc)
        let textView = controller.textView
        #expect(textView.becomeFirstResponder())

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

        let rewriteRange = (doc as NSString).range(of: "Rewrite this line.")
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

    @Test func streamedInsertionDiscardRestoresOriginalTextWithoutUndo() async {
        let initial = "# Notes\n\nOriginal line.\n"
        let (window, controller) = makeHostedEditor(initial)
        let textView = controller.textView
        let proxy = EditorProxy()
        controller.proxy = proxy
        proxy.core = controller.core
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

        controller.handleAccessoryAction(.discardStreamed)
        #expect(!controller.isStreaming)
        #expect(!proxy.isStreaming)
        #expect(controller.accessory.model.streaming == nil)
        #expect(controller.text == initial)
        #expect(textView.undoManager?.canUndo == false)
        _ = window
    }

    @Test func streamedInsertionKeepAndHardwareKeysConfirmOrDiscardCleanly() async {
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
        controller.handleAccessoryAction(.keepStreamed)

        #expect(!controller.isStreaming)
        #expect(!proxy.isStreaming)
        #expect(controller.text == "# Notes\n\nRewritten line.\n")
        #expect(reasons == [.intelligence])
        #expect(textView.undoManager?.canUndo == true)
        controller.performUndo()
        #expect(controller.text == initial)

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

    private func flattenMenuTitles(_ menu: UIMenu) -> [String] {
        menu.children.flatMap { element -> [String] in
            if let submenu = element as? UIMenu {
                return [submenu.title] + flattenMenuTitles(submenu)
            }
            return [element.title]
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
