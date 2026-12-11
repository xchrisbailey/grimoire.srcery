import Foundation
import GrimoireCore

/// A heading in the open document, for Jump to Heading.
public struct DocumentHeading: Identifiable, Hashable, Sendable {
    public var title: String
    public var level: Int
    /// UTF-16 offset where the heading's text starts.
    public var offset: Int
    public var id: Int { offset }

    public init(title: String, level: Int, offset: Int) {
        self.title = title
        self.level = level
        self.offset = offset
    }

    /// What VoiceOver reads in the heading menu: the title and the level in words, so it
    /// doesn't announce the `#` markers as repeated "number sign".
    public var spokenTitle: String {
        title.isEmpty
            ? String(localized: "Heading \(level)")
            : String(localized: "\(title), Heading \(level)")
    }

    public static func extract(from text: String, flavor: DocumentFlavor = .markdown) -> [DocumentHeading] {
        let index = BlockIndex(text: text, flavor: flavor)
        return index.blocks.indices.compactMap { position in
            guard case .heading(let level) = index.blocks[position].kind else { return nil }
            let source = index.blocks[position].source
            let prefix = MarkdownSyntax.headingMarkers(in: source).prefix
            return DocumentHeading(
                title: index.blocks[position].text,
                level: level,
                offset: index.sourceRange(of: position).lowerBound + min(prefix, source.utf16.count)
            )
        }
    }
}
