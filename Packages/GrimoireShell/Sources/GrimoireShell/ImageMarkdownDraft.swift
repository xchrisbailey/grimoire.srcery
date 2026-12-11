import Foundation

/// An image read as markdown, waiting in a sheet to be checked and put in.
public struct ImageMarkdownDraft: Identifiable, Equatable, Sendable {
    public let id = UUID()
    /// Nil while the image is still being read.
    public var markdown: String?
    /// The image's link, to put the markdown after; nil for the caret.
    public var after: NSRange?

    public init(markdown: String? = nil, after: NSRange? = nil) {
        self.markdown = markdown
        self.after = after
    }
}
