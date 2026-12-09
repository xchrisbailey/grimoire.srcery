import Foundation
import GrimoireCore

/// A platform-neutral edit-menu item built by `EditorCore` and converted to `NSMenuItem` on
/// macOS or `UIMenuElement` on iOS.
public enum EditorMenuItem {
    case action(title: String, isDestructive: Bool = false, perform: @MainActor () -> Void)
    case submenu(title: String, children: [EditorMenuItem])
    case separator
}

/// Shared edit-menu planning for blocks, spelling suggestions, table operations, and Apple Intelligence.
extension EditorCore {
    private struct TurnIntoKind {
        let title: String
        let symbol: String
        let kind: BlockKind
    }

    private static let turnIntoKinds: [TurnIntoKind] = [
        TurnIntoKind(title: String(localized: "Text"), symbol: "text.alignleft", kind: .paragraph),
        TurnIntoKind(title: String(localized: "Heading 1"), symbol: "textformat.size.larger", kind: .heading(level: 1)),
        TurnIntoKind(title: String(localized: "Heading 2"), symbol: "textformat.size", kind: .heading(level: 2)),
        TurnIntoKind(
            title: String(localized: "Heading 3"),
            symbol: "textformat.size.smaller",
            kind: .heading(level: 3)),
        TurnIntoKind(title: String(localized: "Bulleted List"), symbol: "list.bullet", kind: .listItem(.bullet)),
        TurnIntoKind(title: String(localized: "Numbered List"), symbol: "list.number", kind: .listItem(.ordered())),
        TurnIntoKind(title: String(localized: "To-do"), symbol: "checklist", kind: .listItem(.task)),
        TurnIntoKind(title: String(localized: "Quote"), symbol: "text.quote", kind: .blockquote),
        TurnIntoKind(
            title: String(localized: "Code Block"),
            symbol: "chevron.left.forwardslash.chevron.right",
            kind: .codeBlock(language: nil)),
    ]

    /// SF Symbol names for block and intelligence edit-menu titles across locales.
    public static func menuSymbol(for title: String) -> String? {
        if title == String(localized: "Block") { return "square.stack" }
        if title == String(localized: "Turn Into") { return "arrow.triangle.2.circlepath" }
        if title == String(localized: "Duplicate") { return "plus.square.on.square" }
        if title == String(localized: "Move Up") { return "arrow.up" }
        if title == String(localized: "Move Down") { return "arrow.down" }
        if title == String(localized: "Delete") { return "trash" }
        if title == String(localized: "Rewrite")
            || title == String(localized: "Shorten")
            || title == String(localized: "Expand")
            || title == String(localized: "Explain Code")
        {
            return "sparkles"
        }
        return turnIntoKinds.first { $0.title == title }?.symbol
    }

    /// Whether the block at UTF-16 `offset` can move up or down.
    public func blockMoveAvailability(at offset: Int) -> (canMoveUp: Bool, canMoveDown: Bool) {
        guard let position = index.blockIndex(at: offset) else { return (false, false) }
        return (position > 0, position + 1 < index.blocks.count)
    }

    /// Builds the ordered edit-menu item list at UTF-16 `offset`.
    public func editMenuItems(
        at offset: Int, misspelledWord: String? = nil, spellingRange: NSRange? = nil,
        spellingSuggestions: [String] = [], includeBlockMenu: Bool = false,
        includeImageActions: Bool = true
    ) -> [EditorMenuItem] {
        var items: [EditorMenuItem] = []
        if includeBlockMenu {
            items += blockMenuItems(at: offset)
        }
        items +=
            spellingMenuItems(
                misspelledWord: misspelledWord, spellingRange: spellingRange, suggestions: spellingSuggestions)
            + tableMenuItems(at: offset)
        let imageItems = includeImageActions ? imageMenuItems(at: offset) : []
        let intelligence = intelligenceMenuItems() + imageItems
        if !intelligence.isEmpty { items += intelligence + [.separator] }
        return items
    }

    /// Block submenu (Turn Into, Duplicate, Move Up, Move Down, Delete) for the block at `offset`.
    public func blockMenuItems(at offset: Int) -> [EditorMenuItem] {
        guard let position = index.blockIndex(at: offset) else { return [] }
        let turnIntoChildren = Self.turnIntoKinds.map { entry in
            EditorMenuItem.action(title: entry.title) { [weak self] in
                self?.convertBlock(position, to: entry.kind)
            }
        }
        let blockSubmenu = EditorMenuItem.submenu(
            title: String(localized: "Block"),
            children: [
                .submenu(title: String(localized: "Turn Into"), children: turnIntoChildren),
                .action(title: String(localized: "Duplicate")) { [weak self] in
                    self?.duplicateBlock(position)
                },
                .action(title: String(localized: "Move Up")) { [weak self] in
                    self?.moveBlock(position, to: position - 1)
                },
                .action(title: String(localized: "Move Down")) { [weak self] in
                    self?.moveBlock(position, to: position + 1)
                },
                .action(title: String(localized: "Delete"), isDestructive: true) { [weak self] in
                    self?.deleteBlock(position)
                },
            ])
        return [blockSubmenu, .separator]
    }

    /// Spelling replacement suggestions and "Learn Spelling in This Project" when applicable.
    public func spellingMenuItems(
        misspelledWord: String? = nil, spellingRange: NSRange? = nil, suggestions: [String] = []
    ) -> [EditorMenuItem] {
        var items: [EditorMenuItem] = []
        if let spellingRange, !suggestions.isEmpty {
            for suggestion in suggestions {
                items.append(
                    .action(title: suggestion) { [weak self] in
                        self?.replaceSpelling(spellingRange, with: suggestion)
                    })
            }
        }
        if onLearnWord != nil, let word = misspelledWord {
            items.append(
                .action(title: String(localized: "Learn Spelling in This Project")) { [weak self] in
                    self?.onLearnWord?(word)
                })
        }
        if !items.isEmpty { items.append(.separator) }
        return items
    }

    private func replaceSpelling(_ range: NSRange, with replacement: String) {
        let end = range.location + replacement.utf16.count
        apply(TextEdit(range: range.location..<NSMaxRange(range), replacement: replacement, selection: end..<end))
    }
}
