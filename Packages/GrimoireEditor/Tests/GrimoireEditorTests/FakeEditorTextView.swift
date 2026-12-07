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
    var onInsertText: ((String) -> Bool)?
    var onDidProcessEditing: ((NSRange, Int) -> Void)?
    var onDidChangeText: (() -> Void)?
    var onSelectionChange: (() -> Void)?

    var scrolledRanges: [NSRange] = []
    var findIndicatorRanges: [NSRange] = []
    var breakUndoCoalescingCount = 0
    var focusCount = 0
    var isComposingText = false
    var isAttachedToWindow = true
    var scrollOffset: CGPoint = .zero
    var viewportSize = CGSize(width: 600, height: 300)
    var baseDocumentHeight: CGFloat = 1200
    var bottomOverscroll: CGFloat = 0
    var rectForRange: ((NSRange) -> CGRect)?
    var lineFrameForOffset: ((Int) -> CGRect?)?
    private(set) var renderingAttributes: [NSAttributedString.Key: [(range: NSRange, value: Any)]] = [:]

    private var selectionStorage = NSRange(location: 0, length: 0)
    private var selectedRangesStorage: [NSRange] = [NSRange(location: 0, length: 0)]
    private var suppressSelectionNotification = false

    init(text: String = "") {
        if !text.isEmpty {
            storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: text)
        }
    }

    var documentSize: CGSize {
        CGSize(width: viewportSize.width, height: baseDocumentHeight + bottomOverscroll)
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
            let clamped = clamp(newValue)
            selectionStorage = clamped
            selectedRangesStorage = [clamped]
            if !suppressSelectionNotification {
                onSelectionChange?()
            }
        }
    }

    var editorSelectedRanges: [NSRange] {
        get { selectedRangesStorage }
        set {
            let clamped = newValue.map(clamp)
            selectedRangesStorage = clamped.isEmpty ? [NSRange(location: 0, length: 0)] : clamped
            selectionStorage = selectedRangesStorage[0]
            if !suppressSelectionNotification {
                onSelectionChange?()
            }
        }
    }

    func attach(to controller: EditorCore) {
        onShouldChangeText = { [weak controller] range, replacement in
            controller?.shouldChangeText(in: range, replacementString: replacement) ?? true
        }
        onInsertText = { [weak controller] text in
            controller?.handlePairing(text) ?? false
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

    func focusEditor() {
        focusCount += 1
    }

    func scrollRangeToVisible(_ range: NSRange) {
        scrolledRanges.append(range)
    }

    func showFindIndicator(for range: NSRange) {
        findIndicatorRanges.append(range)
    }

    func boundingRect(forCharacterRange range: NSRange) -> CGRect {
        rectForRange?(range) ?? CGRect(x: CGFloat(range.location * 8), y: 20, width: 8, height: 16)
    }

    func lineFrame(forCharacterAt offset: Int) -> CGRect? {
        if let custom = lineFrameForOffset { return custom(offset) }
        let nsText = storage.string as NSString
        let clamped = min(max(0, offset), nsText.length)
        var line = 0
        var cursor = 0
        while cursor < clamped {
            let lineRange = nsText.lineRange(for: NSRange(location: cursor, length: 0))
            let next = NSMaxRange(lineRange)
            if clamped < next || next <= cursor { break }
            line += 1
            cursor = next
        }
        return CGRect(x: 24, y: 30 + CGFloat(line) * 20, width: 500, height: 20)
    }

    func setRenderingAttribute(_ key: NSAttributedString.Key, value: Any?, for ranges: [NSRange]) {
        guard let value else {
            renderingAttributes.removeValue(forKey: key)
            return
        }
        renderingAttributes[key] = ranges.filter { $0.length > 0 }.map { ($0, value) }
    }

    func renderingOffsets(for key: NSAttributedString.Key) -> Set<Int> {
        var offsets = Set<Int>()
        for entry in renderingAttributes[key] ?? [] {
            offsets.formUnion(entry.range.location..<NSMaxRange(entry.range))
        }
        return offsets
    }

    func renderingRanges(for key: NSAttributedString.Key) -> [NSRange] {
        (renderingAttributes[key] ?? []).map(\.range)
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

    /// Simulates keyboard character input, giving pairing (`onInsertText`) first refusal.
    func simulateKeyInput(_ text: String, at offset: Int? = nil) {
        if let offset {
            editorSelection = NSRange(location: offset, length: 0)
        }
        for character in text {
            let typed = String(character)
            if onInsertText?(typed) == true { continue }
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

    private func clamp(_ range: NSRange) -> NSRange {
        let length = storage.length
        let location = min(max(0, range.location), length)
        let selLength = min(max(0, range.length), length - location)
        return NSRange(location: location, length: selLength)
    }

    private func clampSelection() {
        selectionStorage = clamp(selectionStorage)
        selectedRangesStorage = selectedRangesStorage.map(clamp)
    }
}
