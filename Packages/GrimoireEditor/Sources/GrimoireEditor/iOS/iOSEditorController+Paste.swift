#if os(iOS)
import GrimoireCore
import UIKit
import UniformTypeIdentifiers

/// Pasteboard conversion (text, URLs, HTML, CSV) and soft-tab insertion on iOS.
extension EditorController {
    @discardableResult
    public func paste(from pasteboard: UIPasteboard) -> Bool {
        let htmlType = UTType.html.identifier
        let csvType = UTType.commaSeparatedText.identifier
        let plainString = pasteboard.string
        let urlString = pasteboard.url?.absoluteString
        let content = PasteContent(
            csv: pasteboard.string(forPasteboardType: csvType),
            string: plainString ?? urlString,
            html: pasteboard.data(forPasteboardType: htmlType))
        if core.paste(content) { return true }
        // When a pasteboard holds only a URL without a plain-text representation and no text
        // is selected, insert the URL string directly rather than leaving super.paste empty.
        if plainString == nil, let urlString {
            let selection = textView.editorSelection
            let end = selection.location + urlString.utf16.count
            core.apply(
                TextEdit(
                    range: selection.location..<NSMaxRange(selection), replacement: urlString,
                    selection: end..<end),
                actionName: String(localized: "Paste"))
            return true
        }
        return false
    }

    func insertSoftTab() -> Bool {
        guard !indentsWithTabs else { return false }
        let selection = textView.editorSelection
        let text = textView.editorText as NSString
        let lineStart = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
        let width = max(1, styler.theme.tabWidth)
        var column = 0
        for offset in lineStart..<selection.location {
            column = text.character(at: offset) == 9 ? (column / width + 1) * width : column + 1
        }
        let spaces = String(repeating: " ", count: width - column % width)
        let end = selection.location + spaces.utf16.count
        core.apply(
            TextEdit(
                range: selection.location..<NSMaxRange(selection), replacement: spaces,
                selection: end..<end))
        return true
    }
}

private extension UIPasteboard {
    func string(forPasteboardType type: String) -> String? {
        if let string = value(forPasteboardType: type) as? String { return string }
        guard let data = data(forPasteboardType: type) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
#endif
