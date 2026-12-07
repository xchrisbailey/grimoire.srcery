#if os(macOS)
import AppKit
import GrimoireCore

/// Alt text and image to markdown (#20): the editor says which image, and the app runs the
/// model and hands back the alt text or the markdown.
extension EditorController {
    /// Tells the app about images just pasted or picked, so it can describe them.
    func imagesAdded(_ urls: [URL]) {
        core.imagesAdded(urls)
    }

    /// The image link at the caret, or at `offset`.
    func imageLink(at offset: Int? = nil) -> ImageLink? {
        core.imageLink(at: offset)
    }

    /// Runs `describe` or `transcribe` on the image at the caret, or at `offset`.
    public func runImageAction(_ action: String, at offset: Int? = nil) {
        core.runImageAction(action, at: offset)
    }

    /// Fills in the alt text of every link to the image at `url`, as one undoable edit.
    /// Returns false when the image isn't in the page any more.
    @discardableResult
    public func setAltText(_ alt: String, forImageAt url: URL) -> Bool {
        core.setAltText(alt, forImageAt: url)
    }

    /// Puts `markdown` in as its own block after `range` (an image's link), or at the caret.
    public func insertBlock(_ markdown: String, after range: NSRange?, actionName: String) {
        core.insertBlock(markdown, after: range, actionName: actionName)
    }

    /// Describe Image and Image to Markdown, for the image under the click.
    func imageMenuItems(at offset: Int) -> [NSMenuItem] {
        menuItems(from: core.imageMenuItems(at: offset))
    }
}
#endif
