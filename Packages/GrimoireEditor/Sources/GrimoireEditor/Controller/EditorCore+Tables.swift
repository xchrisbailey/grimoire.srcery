import Foundation
import GrimoireCore

/// Table navigation and editing commands shared across platforms.
public enum TableCommand: Sendable {
    case nextCell
    case previousCell
    case newline(soft: Bool)
}

/// Tables in the editor: Tab and Enter move between cells, the edit menu adds and removes
/// rows and columns, and leaving a table re-pads its pipes.
extension EditorCore {
    /// Tab, Shift-Tab and Enter inside a table.
    public func handleTableCommand(_ command: TableCommand) -> Bool {
        switch command {
        case .nextCell:
            return perform(editing.moveToNextCell(backward: false), actionName: String(localized: "Next Cell"))
        case .previousCell:
            return perform(editing.moveToNextCell(backward: true), actionName: String(localized: "Previous Cell"))
        case .newline(let soft):
            // A table row can't hold a line break, so a soft newline does nothing.
            if soft { return true }
            return perform(editing.tableNewline(), actionName: String(localized: "Next Row"))
        }
    }

    /// Re-pads the table with block id `id`, if it's still there.
    public func formatTable(id: Block.ID) {
        guard let position = index.blocks.firstIndex(where: { $0.id == id }),
            let edit = editing.formatTable(block: position)
        else { return }
        apply(edit)
    }

    public func changeTable(_ change: BlockEditing.TableChange, actionName: String) {
        perform(editing.changeTable(change), actionName: actionName)
    }

    /// Leaving a table tidies its pipes, once the selection change has finished.
    func formatTableIfLeft(for block: Int?) {
        guard let previous = revealed, previous != block, previous < index.blocks.count,
            index.blocks[previous].kind == .table, !isApplying
        else { return }
        let table = index.blocks[previous].id
        DispatchQueue.main.async { [weak self] in self?.formatTable(id: table) }
    }

    /// Table commands for the edit/context menu when the offset is inside a table.
    public func tableMenuItems(at offset: Int) -> [EditorMenuItem] {
        guard let position = index.blockIndex(at: offset), index.blocks[position].kind == .table else { return [] }
        let selection = textView.editorSelection
        if !NSLocationInRange(offset, selection) { textView.editorSelection = NSRange(location: offset, length: 0) }
        var items: [EditorMenuItem] = []
        if mode == .preview {
            items.append(
                .action(title: String(localized: "Insert Row Above")) { [weak self] in
                    self?.changeTable(.insertRowAbove, actionName: String(localized: "Insert Row"))
                })
            items.append(
                .action(title: String(localized: "Insert Row Below")) { [weak self] in
                    self?.changeTable(.insertRowBelow, actionName: String(localized: "Insert Row"))
                })
            items.append(
                .action(title: String(localized: "Insert Column Left")) { [weak self] in
                    self?.changeTable(.insertColumnLeft, actionName: String(localized: "Insert Column"))
                })
            items.append(
                .action(title: String(localized: "Insert Column Right")) { [weak self] in
                    self?.changeTable(.insertColumnRight, actionName: String(localized: "Insert Column"))
                })
            items.append(.separator)
            items.append(
                .action(title: String(localized: "Delete Row")) { [weak self] in
                    self?.changeTable(.deleteRow, actionName: String(localized: "Delete Row"))
                })
            items.append(
                .action(title: String(localized: "Delete Column")) { [weak self] in
                    self?.changeTable(.deleteColumn, actionName: String(localized: "Delete Column"))
                })
            items.append(.separator)
            let alignments: [(String, MarkdownTable.Alignment)] = [
                (String(localized: "Left"), .left), (String(localized: "Center"), .center),
                (String(localized: "Right"), .right),
            ]
            let alignChildren = alignments.map { title, alignment in
                EditorMenuItem.action(title: title) { [weak self] in
                    self?.changeTable(.align(alignment), actionName: String(localized: "Align Column"))
                }
            }
            items.append(.submenu(title: String(localized: "Align Column"), children: alignChildren))
        }
        items.append(
            .action(title: String(localized: "Format Table")) { [weak self] in
                guard let self else { return }
                self.perform(self.editing.formatTable(), actionName: String(localized: "Format Table"))
            })
        items.append(.separator)
        return items
    }
}
