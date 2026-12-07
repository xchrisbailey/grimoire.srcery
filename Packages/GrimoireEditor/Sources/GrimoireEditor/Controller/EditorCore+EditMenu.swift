import Foundation
import GrimoireCore

/// A platform-neutral edit-menu item built by `EditorCore` and converted to `NSMenuItem` on
/// macOS or `UIMenuElement` on iOS.
public enum EditorMenuItem {
    case action(title: String, isDestructive: Bool = false, perform: @MainActor () -> Void)
    case submenu(title: String, children: [EditorMenuItem])
    case separator
}

/// Shared edit-menu planning for spelling suggestions, table operations, and Apple Intelligence.
extension EditorCore {
    /// Builds the ordered edit-menu item list at UTF-16 `offset`.
    public func editMenuItems(
        at offset: Int, misspelledWord: String? = nil, spellingRange: NSRange? = nil,
        spellingSuggestions: [String] = []
    ) -> [EditorMenuItem] {
        var items =
            spellingMenuItems(
                misspelledWord: misspelledWord, spellingRange: spellingRange, suggestions: spellingSuggestions)
            + tableMenuItems(at: offset)
        let intelligence = intelligenceMenuItems() + imageMenuItems(at: offset)
        if !intelligence.isEmpty { items += intelligence + [.separator] }
        return items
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
