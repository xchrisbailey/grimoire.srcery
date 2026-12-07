import Foundation
import GrimoireCore

/// Alt text and image to markdown (#20): the editor says which image, and the app runs the
/// model and hands back the alt text or the markdown.
extension EditorCore {
    /// Tells the app about images just pasted or picked, so it can describe them.
    public func imagesAdded(_ urls: [URL]) {
        guard intelligenceEnabled else { return }
        for url in urls {
            onIntelligence?(
                IntelligenceCast(
                    command: "alt", source: url.path(percentEncoded: false), range: NSRange(location: 0, length: 0)))
        }
    }

    /// The image link at the caret, or at `offset`.
    public func imageLink(at offset: Int? = nil) -> ImageLink? {
        ImageLink.at(offset ?? textView.editorSelection.location, in: textView.editorText)
    }

    /// Runs `describe` or `transcribe` on the image at the caret, or at `offset`.
    public func runImageAction(_ action: String, at offset: Int? = nil) {
        guard let link = imageLink(at: offset), let url = link.fileURL(relativeTo: fileURL?.deletingLastPathComponent())
        else {
            onBeep?()
            return
        }
        onIntelligence?(
            IntelligenceCast(command: action, source: url.path(percentEncoded: false), range: link.range))
    }

    /// Fills in the alt text of every link to the image at `url`, as one undoable edit.
    /// Returns false when the image isn't in the page any more.
    @discardableResult
    public func setAltText(_ alt: String, forImageAt url: URL) -> Bool {
        let folder = fileURL?.deletingLastPathComponent()
        let target = url.standardizedFileURL.resolvingSymlinksInPath()
        let links = ImageLink.all(in: textView.editorText).filter {
            $0.fileURL(relativeTo: folder)?.resolvingSymlinksInPath() == target
        }
        guard !links.isEmpty else { return false }
        let alt = ImageLink.escapedAlt(alt)
        let text = textView.editorText as NSString
        // One edit from the first alt text to the last, so it undoes in one step.
        let start = links[0].altRange.location
        let end = NSMaxRange(links[links.count - 1].altRange)
        var replacement = ""
        var cursor = start
        for link in links {
            replacement +=
                text.substring(with: NSRange(location: cursor, length: link.altRange.location - cursor)) + alt
            cursor = NSMaxRange(link.altRange)
        }
        let caret = textView.editorSelection.location
        let shift = links.filter { NSMaxRange($0.altRange) <= caret }.reduce(0) {
            $0 + alt.utf16.count - $1.altRange.length
        }
        let selection = caret > end ? caret + shift : min(caret, start + replacement.utf16.count)
        apply(
            TextEdit(range: start..<end, replacement: replacement, selection: selection..<selection),
            actionName: String(localized: "Describe Image"))
        return true
    }

    /// Puts `markdown` in as its own block after `range` (an image's link), or at the caret.
    public func insertBlock(_ markdown: String, after range: NSRange?, actionName: String) {
        if let range {
            textView.editorSelection = NSRange(
                location: min(NSMaxRange(range), textView.editorText.utf16.count), length: 0)
        }
        insertBlock(markdown, actionName: actionName)
    }

    /// Puts a block on its own lines at the caret, with blank lines around it.
    public func insertBlock(_ markdown: String, actionName: String) {
        let text = textView.editorText as NSString
        let selection = textView.editorSelection
        let line = text.lineRange(for: NSRange(location: selection.location, length: 0))
        let lineIsBlank = text.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let before = selection.location == 0 || (lineIsBlank && line.location == selection.location) ? "" : "\n\n"
        let afterLocation = NSMaxRange(selection)
        let after = afterLocation >= text.length ? "\n" : "\n\n"
        let replacement = before + markdown + after
        let end = selection.location + before.utf16.count + markdown.utf16.count
        apply(
            TextEdit(range: selection.location..<afterLocation, replacement: replacement, selection: end..<end),
            actionName: actionName)
    }

    /// Cells copied from Numbers, Excel or Sheets (tab-separated), or CSV, as a table.
    public func tableMarkdown(csv: String?, string: String?) -> String? {
        guard editing.tableCell == nil else { return nil }
        if let csv, let table = MarkdownTable(delimited: csv, csv: true) {
            return table.markdown
        }
        guard let string, string.contains("\t"), let table = MarkdownTable(delimited: string) else { return nil }
        return table.markdown
    }
}
