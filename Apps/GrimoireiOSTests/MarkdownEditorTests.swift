import Foundation
import GrimoireCore
import GrimoireShell
import SwiftUI
import Testing
import UIKit

@testable import Grimoire
@testable import GrimoireEditor

@Suite("iOS MarkdownTextView & EditorController")
@MainActor
struct MarkdownEditorTests {
    @Test func usesTextKit2AndStylesWithLayoutFragments() throws {
        BrandFont.register()
        let controller = EditorController()
        let textView = controller.textView
        let markdown = "# Heading\n\n> Quoted line\n\n**Bold** body"
        controller.load(markdown, flavor: .markdown)

        #expect(textView.isEditable)
        #expect(textView.isSelectable)
        #expect(textView.textLayoutManager != nil)
        #expect(textView.textLayoutManager?.textContentManager is NSTextContentStorage)
        #expect(textView.text == markdown)

        let storage = textView.textStorage
        let headingFont = storage.attribute(.font, at: 2, effectiveRange: nil) as? UIFont
        let bodyOffset = (markdown as NSString).range(of: "body").location
        let bodyFont = storage.attribute(.font, at: bodyOffset, effectiveRange: nil) as? UIFont
        #expect((headingFont?.pointSize ?? 0) > (bodyFont?.pointSize ?? 0))

        let layoutManager = try #require(textView.textLayoutManager)
        let contentStorage = try #require(layoutManager.textContentManager as? NSTextContentStorage)
        let quoteOffset = (markdown as NSString).range(of: "Quoted").location
        let quoteLocation = try #require(
            contentStorage.location(contentStorage.documentRange.location, offsetBy: quoteOffset))
        layoutManager.ensureLayout(for: NSTextRange(location: quoteLocation))
        let fragment = layoutManager.textLayoutFragment(for: quoteLocation)
        #expect(fragment is MarkdownLayoutFragment)
    }

    @Test func editingUpdatesTextIndexAndUndoManagerWithoutTextKit1Fallback() {
        let controller = EditorController()
        let textView = controller.textView
        var observed: [String] = []
        controller.onTextChange = { observed.append($0) }

        controller.load("Hello world", flavor: .markdown)
        #expect(textView.undoManager?.canUndo == false)

        textView.selectedRange = NSRange(location: 5, length: 0)
        controller.core.apply(
            TextEdit(range: 5..<5, replacement: " brave", selection: 11..<11),
            actionName: "Insert")

        #expect(controller.text == "Hello brave world")
        #expect(observed.last == "Hello brave world")
        #expect(controller.index.document.markdown == "Hello brave world")
        #expect(textView.undoManager?.canUndo == true)

        textView.undoManager?.undo()
        #expect(controller.text == "Hello world")
        #expect(observed.last == "Hello world")

        textView.undoManager?.redo()
        #expect(controller.text == "Hello brave world")
        #expect(textView.textLayoutManager != nil)
    }

    @Test func autoPairsWrapsSelectionDeletesEmptyPairsAndContinuesLists() {
        let controller = EditorController()
        let textView = controller.textView
        controller.load("", flavor: .markdown)

        simulateTyping("(", in: controller)
        #expect(controller.text == "()")
        #expect(textView.selectedRange == NSRange(location: 1, length: 0))

        simulateTyping("x)", in: controller)
        #expect(controller.text == "(x)")
        #expect(textView.selectedRange == NSRange(location: 3, length: 0))

        simulateTyping(" [", in: controller)
        #expect(controller.text == "(x) []")
        simulateBackspace(in: controller)
        #expect(controller.text == "(x) ")

        controller.load("make it bold", flavor: .markdown)
        textView.selectedRange = NSRange(location: 8, length: 4)
        simulateTyping("**", in: controller)
        #expect(controller.text == "make it **bold**")

        controller.load("- Mandrake", flavor: .markdown)
        textView.selectedRange = NSRange(location: 10, length: 0)
        simulateTyping("\n", in: controller)
        #expect(controller.text == "- Mandrake\n- ")

        controller.load("", flavor: .markdown)
        simulateTyping("[] ", in: controller)
        #expect(controller.text == "- [ ] ")
    }

    @Test func pasteConvertsURLOverSelectionAndHTMLToMarkdown() throws {
        let controller = EditorController()
        let boardName = UIPasteboard.Name("grimoire-ios-paste-\(UUID().uuidString)")
        let board = try #require(UIPasteboard(name: boardName, create: true))
        defer { UIPasteboard.remove(withName: boardName) }

        controller.load("See the docs", flavor: .markdown)
        controller.textView.selectedRange = NSRange(location: 8, length: 4)
        board.string = "https://srcery.computer"
        #expect(controller.paste(from: board))
        #expect(controller.text == "See the [docs](https://srcery.computer)")

        controller.load("", flavor: .markdown)
        let html = "<h1>Potions</h1><p>Some <b>bold</b> and <a href=\"https://x.dev/docs\">link</a>.</p>"
        board.items = [["public.html": Data(html.utf8), "public.utf8-plain-text": "Potions Some bold and link."]]
        #expect(controller.paste(from: board))
        #expect(controller.text == "# Potions\n\nSome **bold** and [link](https://x.dev/docs).")

        controller.load("", flavor: .markdown)
        board.items = [["public.html": Data(html.utf8), "public.utf8-plain-text": "# Already **Markdown**"]]
        #expect(!controller.paste(from: board))
    }

    @Test func systemFindAndTextCheckingTraitsAreConfigured() {
        let controller = EditorController()
        let textView = controller.textView
        let proxy = EditorProxy()
        controller.proxy = proxy
        proxy.core = controller.core

        #expect(textView.isFindInteractionEnabled)
        #expect(textView.findInteraction != nil)

        controller.load("Find the ink in the inkwell", flavor: .markdown)
        textView.selectedRange = NSRange(location: 9, length: 3)
        proxy.showFind(replace: true)
        #expect(proxy.isFindVisible)
        #expect(proxy.findQuery == "ink")
        #expect(textView.findInteraction?.searchText == "ink")

        proxy.hideFind()
        #expect(!proxy.isFindVisible)

        controller.textChecking = TextChecking(
            spelling: true, grammar: true, correction: false, smartQuotes: true, smartDashes: false,
            textReplacement: true)
        #expect(textView.spellCheckingType == .yes)
        #expect(textView.grammarCheckingType == .yes)
        #expect(textView.autocorrectionType == .no)
        #expect(textView.smartQuotesType == .yes)
        #expect(textView.smartDashesType == .no)
        #expect(controller.core.smartQuotesEnabled)
    }

    @Test func linkAndTaskTapsWorkViaTextKit2() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 466, height: 600))
        let controller = EditorController()
        let textView = controller.textView
        textView.frame = window.bounds
        window.addSubview(textView)

        var openedLinks: [String] = []
        controller.onOpenLink = { openedLinks.append($0) }
        controller.load("See [runes](runes.md) here.\n\n- [ ] Ember", flavor: .markdown)
        textView.layoutIfNeeded()

        let linkRange = (controller.text as NSString).range(of: "runes")
        let linkRect = textView.boundingRect(forCharacterRange: linkRange)
        #expect(!linkRect.isEmpty)
        let tapPoint = CGPoint(x: linkRect.midX, y: linkRect.midY)
        #expect(textView.handleTap(at: tapPoint))
        #expect(openedLinks == ["runes.md"])

        let taskOffset = (controller.text as NSString).range(of: "- [ ] Ember").location
        let taskLine = try #require(textView.lineFrame(forCharacterAt: taskOffset))
        let checkboxPoint = CGPoint(
            x: textView.textContainerInset.left + textView.textContainer.lineFragmentPadding + 4,
            y: taskLine.midY)
        #expect(textView.handleTap(at: checkboxPoint))
        #expect(controller.text.contains("- [x] Ember"))
        #expect(textView.textLayoutManager != nil)
    }

    @Test func dynamicTypeTypewriterScrollingAndFoldPreserveState() throws {
        BrandFont.register()
        let base = EditorTheme()
        let large = EditorController.scaledTheme(
            base, for: UITraitCollection(preferredContentSizeCategory: .large))
        let accessible = EditorController.scaledTheme(
            base, for: UITraitCollection(preferredContentSizeCategory: .accessibilityLarge))
        #expect(accessible.bodySize > large.bodySize)
        #expect(accessible.codeSize > large.codeSize)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 669, height: 600))
        let controller = EditorController()
        let textView = controller.textView
        textView.frame = window.bounds
        window.addSubview(textView)

        let longMarkdown = (1...50)
            .map { "Paragraph \($0). " + String(repeating: "Word ", count: 24) }
            .joined(separator: "\n\n")
        controller.load(longMarkdown, flavor: .markdown)
        textView.layoutIfNeeded()

        let selectionOffset = (longMarkdown as NSString).range(of: "Paragraph 12").location
        textView.selectedRange = NSRange(location: selectionOffset, length: 9)
        textView.contentOffset = CGPoint(x: 0, y: 180)

        // Simulate folding from unfolded (669pt) to folded (466pt) and back.
        textView.frame = CGRect(x: 0, y: 0, width: 466, height: 500)
        textView.layoutIfNeeded()
        let offsetAfterFold = textView.contentOffset.y
        #expect(offsetAfterFold >= 180)
        #expect(textView.selectedRange == NSRange(location: selectionOffset, length: 9))
        #expect(textView.textLayoutManager != nil)

        // Typewriter scrolling centers the caret and adds bottom overscroll.
        controller.typewriterScrolling = true
        textView.layoutIfNeeded()
        #expect(textView.bottomOverscroll > 0)
        let caretLine = try #require(controller.core.caretLineFrame())
        let caretScreenY = caretLine.midY - textView.scrollOffset.y
        #expect(abs(caretScreenY - textView.viewportSize.height / 2) < 40)
    }

    @Test func linkResolutionAndFocusModeWordCountVisibility() {
        let file = URL(filePath: "/notes/potions.md")
        #expect(EditorLink.resolve("runes.md#sigils", from: file) == .document(URL(filePath: "/notes/runes.md")))
        #expect(
            EditorLink.resolve("https://srcery.computer", from: file)
                == .external(URL(string: "https://srcery.computer")!))
        #expect(
            ShellSettings.showsWordCount(display: .focusMode, inFocusMode: false, capabilities: .iOS))

        var openedDoc: URL?
        var openedExternal: URL?
        MarkdownEditor.open(
            "runes.md#sigils", from: file, onOpenFile: { openedDoc = $0 }, openExternal: { openedExternal = $0 })
        #expect(openedDoc?.path() == "/notes/runes.md")
        #expect(openedExternal == nil)

        MarkdownEditor.open(
            "https://srcery.computer", from: file, onOpenFile: { _ in }, openExternal: { openedExternal = $0 })
        #expect(openedExternal == URL(string: "https://srcery.computer"))
    }

    @Test func movingCaretOffDecoratedBlockUpdatesLayoutFragment() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 466, height: 600))
        let controller = EditorController()
        let textView = controller.textView
        textView.frame = window.bounds
        window.addSubview(textView)

        controller.load("First paragraph.\n\n- [ ] Ember", flavor: .markdown)
        let taskOffset = (controller.text as NSString).range(of: "- [ ] Ember").location
        textView.selectedRange = NSRange(location: taskOffset + 6, length: 0)
        controller.textViewDidChangeSelection(textView)
        textView.layoutIfNeeded()
        #expect(textView.textStorage.attribute(.grimoireDecoration, at: taskOffset, effectiveRange: nil) == nil)

        // Move caret back to paragraph 0; task line must regain its decoration and layout fragment.
        textView.selectedRange = NSRange(location: 0, length: 0)
        controller.textViewDidChangeSelection(textView)
        textView.layoutIfNeeded()
        #expect(textView.textStorage.attribute(.grimoireDecoration, at: taskOffset, effectiveRange: nil) != nil)
        let line = textView.lineFrame(forCharacterAt: taskOffset)
        let point = CGPoint(
            x: textView.textContainerInset.left + textView.textContainer.lineFragmentPadding + 4,
            y: line?.midY ?? 0)
        #expect(textView.taskLine(at: point) == taskOffset)
    }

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

    private func simulateBackspace(in controller: EditorController) {
        let textView = controller.textView
        let selection = textView.selectedRange
        let deleteRange =
            selection.length > 0
            ? selection
            : NSRange(location: max(0, selection.location - 1), length: selection.location > 0 ? 1 : 0)
        guard deleteRange.length > 0 else { return }
        let allow = controller.textView(
            textView, shouldChangeTextInRanges: [NSValue(range: deleteRange)], replacementText: "")
        if allow {
            textView.textStorage.replaceCharacters(in: deleteRange, with: "")
            textView.selectedRange = NSRange(location: deleteRange.location, length: 0)
            controller.textViewDidChange(textView)
        }
    }
}
