#if os(macOS)
import AppKit
import GrimoireCore

/// Tables on macOS: maps `NSTextView` selectors and `NSPasteboard` to `EditorCore`, and converts
/// shared `EditorMenuItem`s to `NSMenuItem`s.
extension EditorController {
    /// Tab, Shift-Tab and Enter inside a table. Nil for keys tables don't change.
    func handleTableCommand(_ selector: Selector) -> Bool? {
        let shift = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
        switch selector {
        case #selector(NSResponder.insertTab(_:)):
            return core.handleTableCommand(.nextCell)
        case #selector(NSResponder.insertBacktab(_:)):
            return core.handleTableCommand(.previousCell)
        case #selector(NSResponder.insertNewline(_:)):
            return core.handleTableCommand(.newline(soft: shift))
        case #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), #selector(NSResponder.insertLineBreak(_:)):
            return true
        default:
            return nil
        }
    }

    /// Re-pads the table with block id `id`, if it's still there.
    func formatTable(id: Block.ID) {
        core.formatTable(id: id)
    }

    func changeTable(_ change: BlockEditing.TableChange, actionName: String) {
        core.changeTable(change, actionName: actionName)
    }

    /// Adds table commands to the text view's context menu when the click is in a table.
    func tableMenuItems(at offset: Int) -> [NSMenuItem] {
        menuItems(from: core.tableMenuItems(at: offset))
    }

    /// Cells copied from Numbers, Excel or Sheets (tab-separated), or CSV, as a table.
    func tableMarkdown(from pasteboard: NSPasteboard) -> String? {
        let csvType = NSPasteboard.PasteboardType("public.comma-separated-values-text")
        return core.tableMarkdown(csv: pasteboard.string(forType: csvType), string: pasteboard.string(forType: .string))
    }

    /// Puts a block on its own lines at the caret, with blank lines around it.
    func insertBlock(_ markdown: String, actionName: String) {
        core.insertBlock(markdown, actionName: actionName)
    }

    func menuItems(from items: [EditorMenuItem]) -> [NSMenuItem] {
        items.map { item in
            switch item {
            case .action(let title, _, let perform):
                return MenuClosure.item(title, perform)
            case .submenu(let title, let children):
                let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                let submenu = NSMenu()
                for child in menuItems(from: children) { submenu.addItem(child) }
                parent.submenu = submenu
                return parent
            case .separator:
                return .separator()
            }
        }
    }
}

/// A menu item that runs a closure.
final class MenuClosure: NSObject {
    let action: @MainActor () -> Void

    init(_ action: @escaping @MainActor () -> Void) {
        self.action = action
    }

    @MainActor @objc func run() { action() }

    static func item(_ title: String, _ action: @escaping @MainActor () -> Void) -> NSMenuItem {
        let target = MenuClosure(action)
        let item = NSMenuItem(title: title, action: #selector(run), keyEquivalent: "")
        item.target = target
        item.representedObject = target
        return item
    }
}
#endif
