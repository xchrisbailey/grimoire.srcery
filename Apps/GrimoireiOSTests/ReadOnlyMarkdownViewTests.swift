import Foundation
import GrimoireCore
import GrimoireEditor
import Testing
import UIKit

@testable import Grimoire

@Suite("ReadOnlyMarkdownTextView")
@MainActor
struct ReadOnlyMarkdownViewTests {
    @Test func usesTextKit2AndReadOnlyConfiguration() {
        let textView = ReadOnlyMarkdownTextView()
        #expect(textView.isEditable == false)
        #expect(textView.isSelectable == true)
        #expect(textView.textLayoutManager != nil)
        #expect(textView.textLayoutManager?.textContentManager is NSTextContentStorage)
    }

    @Test func loadsAndStylesMarkdownWithDecorations() throws {
        let textView = ReadOnlyMarkdownTextView()
        let markdown = "# Heading\n\n> Quoted line\n\n**Bold** body"
        textView.load(text: markdown, fileURL: nil, mode: .preview, theme: EditorTheme())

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

    @Test func preservesScrollPositionAcrossResizeAndUnchangedReload() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 669, height: 600))
        let textView = ReadOnlyMarkdownTextView()
        textView.frame = window.bounds
        window.addSubview(textView)

        let longMarkdown = (1...50)
            .map { "Paragraph \($0). " + String(repeating: "Word ", count: 24) }
            .joined(separator: "\n\n")
        textView.load(text: longMarkdown, fileURL: nil, mode: .preview, theme: EditorTheme())
        textView.layoutIfNeeded()
        textView.contentOffset = CGPoint(x: 0, y: 180)

        // Simulate folding to the narrower outer display: TextKit 2 reflows and anchors the
        // reading position (scroll offset grows with wrapped lines rather than resetting to 0).
        textView.frame = CGRect(x: 0, y: 0, width: 466, height: 500)
        textView.layoutIfNeeded()
        let offsetAfterFold = textView.contentOffset.y
        #expect(offsetAfterFold >= 180)

        // Calling load again with unchanged state must not reset the scroll position.
        textView.load(text: longMarkdown, fileURL: nil, mode: .preview, theme: EditorTheme())
        #expect(textView.contentOffset.y == offsetAfterFold)
    }

    @Test func scalesEditorThemeForDynamicType() {
        let base = EditorTheme()
        let large = ReadOnlyMarkdownTextView.scaledTheme(
            base, for: UITraitCollection(preferredContentSizeCategory: .large))
        let accessible = ReadOnlyMarkdownTextView.scaledTheme(
            base, for: UITraitCollection(preferredContentSizeCategory: .accessibilityLarge))

        #expect(accessible.bodySize > large.bodySize)
        #expect(accessible.codeSize > large.codeSize)
    }
}
