import Foundation
import GrimoireCore

/// A model's response streaming into the text: tinted while it arrives and until it's kept,
/// one undo step once kept, and gone again if discarded.
public struct StreamingInsertion {
    /// What the response replaces, where it was when streaming began.
    public var originalRange: NSRange
    public var originalText: String
    /// Where the response sits now.
    public var insertedRange: NSRange
    public var actionName: String
    public var task: Task<Void, Never>?
    public var isFinished = false

    public init(
        originalRange: NSRange, originalText: String, insertedRange: NSRange, actionName: String,
        task: Task<Void, Never>? = nil, isFinished: Bool = false
    ) {
        self.originalRange = originalRange
        self.originalText = originalText
        self.insertedRange = insertedRange
        self.actionName = actionName
        self.task = task
        self.isFinished = isFinished
    }
}

/// The platform-neutral state for the streaming hint banner ("Writing… esc to stop" or
/// "↩ keep · esc discard").
public struct StreamingHintState: Equatable, Sendable {
    public let text: String
    public let anchorOffset: Int
    public let isFinished: Bool

    public init(text: String, anchorOffset: Int, isFinished: Bool) {
        self.text = text
        self.anchorOffset = anchorOffset
        self.isFinished = isFinished
    }
}

/// Platform-neutral key events handled while a streamed response is active.
public enum StreamingKey: Sendable {
    case escape
    case confirm
    case other
}

extension EditorCore {
    /// Streams `stream`'s text (the whole response so far, each time) in place of `range`.
    /// When it finishes, ↩ keeps it as one undoable edit and esc removes it; typing on keeps it.
    public func streamInsertion(
        _ stream: AsyncThrowingStream<String, Error>, replacing range: NSRange, actionName: String,
        onError: @escaping (Error) -> Void = { _ in }
    ) {
        if streaming != nil { keepStreamedText() }
        let text = textView.editorText as NSString
        let range = NSRange(
            location: min(range.location, text.length), length: min(range.length, text.length - range.location))
        onBeforeLargeEdit?(.intelligence)
        streaming = StreamingInsertion(
            originalRange: range, originalText: text.substring(with: range), insertedRange: range,
            actionName: actionName)
        notifyStreamingChange()
        streaming?.task = Task { @MainActor [weak self] in
            do {
                for try await response in stream {
                    guard let self, self.streaming != nil else { return }
                    self.showStreamed(response)
                }
                self?.finishStreaming()
            } catch {
                self?.discardStreamedText()
                onError(error)
            }
        }
    }

    public var isStreaming: Bool { streaming != nil }

    /// True once a response has finished arriving and waits to be kept or discarded.
    public var isAwaitingKeep: Bool { streaming?.isFinished == true }

    public var streamingHintState: StreamingHintState? {
        guard let streaming else { return nil }
        let text =
            streaming.isFinished
            ? String(localized: "↩ keep · esc discard") : String(localized: "Writing… esc to stop")
        return StreamingHintState(
            text: text, anchorOffset: NSMaxRange(streaming.insertedRange), isFinished: streaming.isFinished)
    }

    /// Replaces what's streamed so far, without touching the undo history.
    private func showStreamed(_ response: String) {
        guard let current = streaming else { return }
        replaceWithoutUndo(current.insertedRange, with: response)
        streaming?.insertedRange = NSRange(location: current.insertedRange.location, length: response.utf16.count)
        tintStreamedText()
        let end = NSMaxRange(streaming?.insertedRange ?? current.insertedRange)
        isApplying = true
        textView.editorSelection = NSRange(location: end, length: 0)
        isApplying = false
        textView.scrollRangeToVisible(NSRange(location: end, length: 0))
        notifyStreamingChange()
    }

    private func finishStreaming() {
        guard streaming != nil else { return }
        streaming?.isFinished = true
        streaming?.task = nil
        if streaming?.insertedRange.length == 0 {
            discardStreamedText()
        } else {
            notifyStreamingChange()
        }
    }

    /// Keeps the response as one undoable edit.
    public func keepStreamedText() {
        guard let current = streaming else { return }
        current.task?.cancel()
        streaming = nil
        clearStreamingTint()
        let response = (textView.editorText as NSString).substring(with: current.insertedRange)
        // Put the original back quietly, then make the whole change once, with undo.
        replaceWithoutUndo(current.insertedRange, with: current.originalText)
        let start = current.originalRange.location
        let end = start + response.utf16.count
        apply(
            TextEdit(
                range: start..<(start + current.originalText.utf16.count), replacement: response, selection: end..<end),
            actionName: current.actionName)
        notifyStreamingChange()
    }

    /// Stops the response and puts back what it replaced.
    public func discardStreamedText() {
        guard let current = streaming else { return }
        current.task?.cancel()
        streaming = nil
        clearStreamingTint()
        replaceWithoutUndo(current.insertedRange, with: current.originalText)
        textView.editorSelection = NSRange(
            location: current.originalRange.location + current.originalText.utf16.count, length: 0)
        notifyStreamingChange()
    }

    /// Keys while a response is showing: escape discards, confirm keeps a finished one,
    /// other typing keeps it and carries on. Returns true when the key was used up.
    public func handleStreamingKey(_ key: StreamingKey) -> Bool {
        guard let current = streaming else { return false }
        switch key {
        case .escape:
            discardStreamedText()
            return true
        case .confirm:
            guard current.isFinished else { return true }
            keepStreamedText()
            return true
        case .other:
            guard current.isFinished else { return true }
            keepStreamedText()
            return false
        }
    }

    /// Keeps a finished response when the selection moves outside it (e.g. clicking elsewhere).
    public func keepStreamedTextIfFinished() {
        if streaming?.isFinished == true, !isApplying {
            keepStreamedText()
        }
    }

    private func notifyStreamingChange() {
        let hint = streamingHintState
        proxy?.streamingHint = hint
        onStreamingChange?(hint)
    }

    private func replaceWithoutUndo(_ range: NSRange, with text: String) {
        let undo = textView.undoManager
        undo?.disableUndoRegistration()
        isApplying = true
        if textView.shouldChangeText(in: range, replacementString: text) {
            textView.replaceStorageCharacters(in: range, with: text)
            textView.didChangeText()
        }
        isApplying = false
        undo?.enableUndoRegistration()
    }

    private func tintStreamedText() {
        guard let range = streaming?.insertedRange else { return }
        textView.setRenderingAttribute(.underlineStyle, value: PlatformUnderlineStyle.single.rawValue, for: [range])
        textView.setRenderingAttribute(.underlineColor, value: styler.theme.magic, for: [range])
    }

    private func clearStreamingTint() {
        textView.setRenderingAttribute(.underlineStyle, value: nil, for: [])
        textView.setRenderingAttribute(.underlineColor, value: nil, for: [])
    }
}
