import CoreGraphics
import CoreText
import Foundation
import GrimoireCore

@testable import GrimoireEditor

/// Platform-neutral fake `EditorTextView` backed by `NSMutableAttributedString` and `UndoManager`.
@MainActor
final class FakeEditorTextView: EditorTextView {
    let storage = NSMutableAttributedString()
    let undoManager: UndoManager? = UndoManager()

    var textLayoutManager: PlatformTextLayoutManager? { nil }
    var textContentStorage: PlatformTextContentStorage? { nil }
    var editorStorage: NSMutableAttributedString? { storage }

    var onShouldChangeText: ((NSRange, String?) -> Bool)?
    var onDidProcessEditing: ((NSRange, Int) -> Void)?
    var onDidChangeText: (() -> Void)?
    var onSelectionChange: (() -> Void)?

    var scrolledRanges: [NSRange] = []
    var breakUndoCoalescingCount = 0
    var rectForRange: ((NSRange) -> CGRect)?

    private var selectionStorage = NSRange(location: 0, length: 0)
    private var suppressSelectionNotification = false

    init(text: String = "") {
        if !text.isEmpty {
            storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: text)
        }
    }

    var editorText: String {
        get { storage.string }
        set {
            let full = NSRange(location: 0, length: storage.length)
            storage.replaceCharacters(in: full, with: newValue)
            clampSelection()
        }
    }

    var editorSelection: NSRange {
        get { selectionStorage }
        set {
            let length = storage.length
            let location = min(max(0, newValue.location), length)
            let selLength = min(max(0, newValue.length), length - location)
            selectionStorage = NSRange(location: location, length: selLength)
            if !suppressSelectionNotification {
                onSelectionChange?()
            }
        }
    }

    func attach(to controller: EditorCore) {
        onShouldChangeText = { [weak controller] range, replacement in
            controller?.shouldChangeText(in: range, replacementString: replacement) ?? true
        }
        onDidProcessEditing = { [weak controller] editedRange, delta in
            controller?.didProcessEditing(editedRange: editedRange, changeInLength: delta)
        }
        onDidChangeText = { [weak controller] in
            controller?.didChangeText()
        }
        onSelectionChange = { [weak controller] in
            controller?.didChangeSelection()
        }
    }

    func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool {
        onShouldChangeText?(range, replacementString) ?? true
    }

    func replaceStorageCharacters(in range: NSRange, with replacement: String) {
        let previousText = (storage.string as NSString).substring(with: range)
        let replacementRange = NSRange(location: range.location, length: replacement.utf16.count)
        let delta = replacementRange.length - range.length

        if let undoManager, undoManager.isUndoRegistrationEnabled {
            let previousSelection = selectionStorage
            undoManager.registerUndo(withTarget: self) { target in
                target.performUndoReplace(
                    range: replacementRange, with: previousText, restoringSelection: previousSelection)
            }
        }

        storage.replaceCharacters(in: range, with: replacement)
        onDidProcessEditing?(replacementRange, delta)
    }

    private func performUndoReplace(range: NSRange, with replacement: String, restoringSelection selection: NSRange) {
        replaceStorageCharacters(in: range, with: replacement)
        suppressSelectionNotification = true
        editorSelection = selection
        suppressSelectionNotification = false
        didChangeText()
    }

    func didChangeText() {
        onDidChangeText?()
    }

    func breakUndoCoalescing() {
        breakUndoCoalescingCount += 1
        guard let undoManager, undoManager.groupingLevel > 0 else { return }
        undoManager.endUndoGrouping()
        undoManager.beginUndoGrouping()
    }

    func scrollRangeToVisible(_ range: NSRange) {
        scrolledRanges.append(range)
    }

    func boundingRect(forCharacterRange range: NSRange) -> CGRect {
        rectForRange?(range) ?? CGRect(x: CGFloat(range.location * 8), y: 20, width: 8, height: 16)
    }

    /// Simulates user typing character-by-character through the standard edit hooks.
    func simulateTyping(_ text: String, at offset: Int? = nil) {
        if let offset {
            editorSelection = NSRange(location: offset, length: 0)
        }
        for character in text {
            let typed = String(character)
            let range = editorSelection
            guard shouldChangeText(in: range, replacementString: typed) else { continue }
            replaceStorageCharacters(in: range, with: typed)
            let caret = range.location + typed.utf16.count
            suppressSelectionNotification = true
            editorSelection = NSRange(location: caret, length: 0)
            suppressSelectionNotification = false
            didChangeText()
        }
    }

    func fontSize(at offset: Int) -> CGFloat? {
        guard offset < storage.length,
            let raw = storage.attribute(.font, at: offset, effectiveRange: nil)
        else { return nil }
        let cfFont = raw as CFTypeRef
        guard CFGetTypeID(cfFont) == CTFontGetTypeID() else { return nil }
        let font = unsafeDowncast(cfFont, to: CTFont.self)
        return CTFontGetSize(font)
    }

    private func clampSelection() {
        let length = storage.length
        let location = min(selectionStorage.location, length)
        let selLength = min(selectionStorage.length, length - location)
        selectionStorage = NSRange(location: location, length: selLength)
    }
}
