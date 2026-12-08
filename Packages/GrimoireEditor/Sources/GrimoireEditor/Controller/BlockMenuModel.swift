import Foundation
import GrimoireCore
import Observation

/// An open block menu session: where its `/` sits, or after the Code block item where the
/// language goes, or after Translate where the target language goes.
public struct BlockMenuSession: Equatable, Sendable {
    public enum Mode: Equatable, Sendable {
        case blocks
        /// Picking a language; the code goes on the line starting at `codeLine`.
        case language(codeLine: Int)
        /// Picking the language to translate into, after the Translate item at `trigger`.
        case translation(trigger: Range<Int>)
    }

    /// The `/` for the block menu (or caret when opened from the format bar),
    /// or the end of the opening fence for languages.
    public var start: Int
    public var mode: Mode
    /// True when opened by typing `/` in the document; false when opened from a button.
    public var hasSlash: Bool

    public init(start: Int, mode: Mode, hasSlash: Bool = true) {
        self.start = start
        self.mode = mode
        self.hasSlash = hasSlash
    }

    /// True when nothing has been typed after the `/` yet and `offset` is right after it.
    public func isFresh(at offset: Int) -> Bool {
        mode == .blocks && hasSlash && offset == start + 1
    }
}

/// What the block menu shows: block items after `/`, or languages after Code block / Translate.
@MainActor @Observable
public final class BlockMenuModel {
    public struct Item: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let subtitle: String
        public let icon: String?
        public let hint: String

        public init(id: String, title: String, subtitle: String, icon: String?, hint: String) {
            self.id = id
            self.title = title
            self.subtitle = subtitle
            self.icon = icon
            self.hint = hint
        }
    }

    public var title = ""
    public var query = ""
    public var items: [Item] = []
    public var selected = 0
    public var isOpen = false
    /// The wording the menu's own labels use, set with the title on every keystroke.
    public var wording: Wording = .plain
    /// Explanation shown when Apple Intelligence actions are unavailable.
    public var intelligenceUnavailableMessage: String?
    public var showsIntelligenceUnavailableNote = false
    public var onChoose: ((Int) -> Void)?

    public init() {}

    public var selectedItem: Item? { items.indices.contains(selected) ? items[selected] : nil }
    public var emptyState: String { Phrase.blockMenuEmptyState.text(in: wording) }
    public var returnHint: String { Phrase.blockMenuFooter.text(in: wording) }

    public func moveSelection(by step: Int) {
        guard !items.isEmpty else { return }
        selected = (selected + step + items.count) % items.count
    }
}
