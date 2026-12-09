#if os(iOS)
import GrimoireCore
import UIKit
import UniformTypeIdentifiers

/// Pasteboard conversion (text, URLs, HTML, CSV) on iOS.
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
}

private extension UIPasteboard {
    func string(forPasteboardType type: String) -> String? {
        if let string = value(forPasteboardType: type) as? String { return string }
        guard let data = data(forPasteboardType: type) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
#endif
