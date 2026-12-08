import Foundation
import GrimoireCore

/// Inline and block formatting actions triggered by the iOS keyboard format bar.
public enum FormatAction: Sendable, Equatable {
    case heading
    case bold
    case italic
    case list
    case todo
    case link
    case code
}

extension EditorCore {
    /// Applies an inline or line-level formatting action through `EditorCore` so edits
    /// stay undoable, keep `BlockIndex` in sync, and preserve the keyboard session.
    public func performFormat(_ action: FormatAction) {
        if blockMenuSession != nil { closeBlockMenu() }
        switch action {
        case .heading:
            toggleBlockSpell(id: "h1", matches: isHeadingLevel1)
        case .list:
            toggleBlockSpell(id: "bullet", matches: isBulletList)
        case .todo:
            toggleBlockSpell(id: "todo", matches: isTodoList)
        case .bold:
            toggleInlineMarker("**", actionName: String(localized: "Bold"))
        case .italic:
            toggleInlineMarker("*", actionName: String(localized: "Italic"))
        case .code:
            toggleInlineMarker("`", actionName: String(localized: "Code"))
        case .link:
            insertOrWrapLink()
        }
    }

    private func isHeadingLevel1(_ kind: BlockKind) -> Bool {
        if case .heading(let level) = kind { return level == 1 }
        return false
    }

    private func isBulletList(_ kind: BlockKind) -> Bool {
        if case .listItem(let item) = kind, item.checkbox == nil, case .bullet = item.marker { return true }
        return false
    }

    private func isTodoList(_ kind: BlockKind) -> Bool {
        if case .listItem(let item) = kind { return item.checkbox != nil }
        return false
    }

    private func toggleBlockSpell(id: String, matches: (BlockKind) -> Bool) {
        let caret = textView.editorSelection.location
        let currentKind = index.blockIndex(at: caret).map { index.blocks[$0].kind }
        let targetID = currentKind.map(matches) == true ? "text" : id
        guard let spell = Spellbook.standard.first(where: { $0.id == targetID }) else { return }
        cast(spell, trigger: caret..<caret)
    }

    private func toggleInlineMarker(_ marker: String, actionName: String) {
        let selection = textView.editorSelection
        let nsText = textView.editorText as NSString
        if selection.length == 0 {
            toggleEmptyInlineMarker(marker, at: selection.location, in: nsText, actionName: actionName)
        } else {
            toggleSelectedInlineMarker(marker, selection: selection, in: nsText, actionName: actionName)
        }
    }

    private func toggleEmptyInlineMarker(
        _ marker: String, at location: Int, in text: NSString, actionName: String
    ) {
        let markerLength = marker.utf16.count
        if location >= markerLength,
            location + markerLength <= text.length,
            text.substring(with: NSRange(location: location - markerLength, length: markerLength)) == marker,
            text.substring(with: NSRange(location: location, length: markerLength)) == marker
        {
            let start = location - markerLength
            apply(
                TextEdit(range: start..<(location + markerLength), replacement: "", selection: start..<start),
                actionName: actionName)
            return
        }
        let caret = location + markerLength
        apply(
            TextEdit(range: location..<location, replacement: marker + marker, selection: caret..<caret),
            actionName: actionName)
    }

    private func toggleSelectedInlineMarker(
        _ marker: String, selection: NSRange, in text: NSString, actionName: String
    ) {
        let markerLength = marker.utf16.count
        let selected = text.substring(with: selection)
        if canUnwrapInside(selected, marker: marker) {
            let innerLength = selected.utf16.count - markerLength * 2
            let inner = (selected as NSString).substring(with: NSRange(location: markerLength, length: innerLength))
            let end = selection.location + innerLength
            apply(
                TextEdit(
                    range: selection.location..<NSMaxRange(selection), replacement: inner,
                    selection: selection.location..<end),
                actionName: actionName)
            return
        }
        if isSurrounded(selection, in: text, by: marker) {
            let start = selection.location - markerLength
            apply(
                TextEdit(
                    range: start..<(NSMaxRange(selection) + markerLength), replacement: selected,
                    selection: start..<(start + selection.length)),
                actionName: actionName)
            return
        }
        let start = selection.location + markerLength
        apply(
            TextEdit(
                range: selection.location..<NSMaxRange(selection), replacement: marker + selected + marker,
                selection: start..<(start + selection.length)),
            actionName: actionName)
    }

    private func canUnwrapInside(_ selected: String, marker: String) -> Bool {
        let markerLength = marker.utf16.count
        guard selected.utf16.count >= markerLength * 2,
            selected.hasPrefix(marker), selected.hasSuffix(marker)
        else { return false }
        if marker == "*" {
            let leadingStars = selected.prefix { $0 == "*" }.count
            let trailingStars = selected.reversed().prefix { $0 == "*" }.count
            return (leadingStars == 1 && trailingStars == 1) || (leadingStars == 3 && trailingStars == 3)
        }
        return true
    }

    private func isSurrounded(_ selection: NSRange, in text: NSString, by marker: String) -> Bool {
        let markerLength = marker.utf16.count
        guard selection.location >= markerLength, NSMaxRange(selection) + markerLength <= text.length else {
            return false
        }
        let before = text.substring(with: NSRange(location: selection.location - markerLength, length: markerLength))
        let after = text.substring(with: NSRange(location: NSMaxRange(selection), length: markerLength))
        guard before == marker, after == marker else { return false }
        if marker == "*" {
            let beforeCount = contiguousStarCount(in: text, before: selection.location)
            let afterCount = contiguousStarCount(in: text, startingAt: NSMaxRange(selection))
            return (beforeCount == 1 && afterCount == 1) || (beforeCount == 3 && afterCount == 3)
        }
        return true
    }

    private func contiguousStarCount(in text: NSString, before offset: Int) -> Int {
        var count = 0
        var cursor = offset - 1
        while cursor >= 0, text.character(at: cursor) == 42 {
            count += 1
            cursor -= 1
        }
        return count
    }

    private func contiguousStarCount(in text: NSString, startingAt offset: Int) -> Int {
        var count = 0
        var cursor = offset
        while cursor < text.length, text.character(at: cursor) == 42 {
            count += 1
            cursor += 1
        }
        return count
    }

    private func insertOrWrapLink() {
        let selection = textView.editorSelection
        let actionName = String(localized: "Link")
        if selection.length == 0 {
            let caret = selection.location + 1
            apply(
                TextEdit(
                    range: selection.location..<selection.location, replacement: "[]()", selection: caret..<caret),
                actionName: actionName)
            return
        }
        let selected = (textView.editorText as NSString).substring(with: selection)
        let replacement = "[\(selected)]()"
        let caret = selection.location + 1 + selected.utf16.count + 2
        apply(
            TextEdit(
                range: selection.location..<NSMaxRange(selection), replacement: replacement, selection: caret..<caret),
            actionName: actionName)
    }
}
