#if os(iOS)
import Foundation
import UIKit

extension EditorController {
    /// Streams `stream`'s text (the whole response so far, each time) in place of `range`.
    /// When it finishes, Keep keeps it as one undoable edit and Discard removes it.
    public func streamInsertion(
        _ stream: AsyncThrowingStream<String, Error>, replacing range: NSRange, actionName: String,
        onError: @escaping (Error) -> Void = { _ in }
    ) {
        core.streamInsertion(stream, replacing: range, actionName: actionName, onError: onError)
    }

    public var isStreaming: Bool { core.isStreaming }

    /// True once a response has finished arriving and waits to be kept or discarded.
    public var isAwaitingKeep: Bool { core.isAwaitingKeep }

    /// Keeps the response as one undoable edit.
    public func keepStreamedText() {
        core.keepStreamedText()
        syncUndoState()
    }

    /// Stops the response and puts back what it replaced.
    public func discardStreamedText() {
        core.discardStreamedText()
        syncUndoState()
    }

    /// Handles hardware-keyboard Escape while streaming or awaiting keep.
    @discardableResult
    public func handleStreamingEscape() -> Bool {
        let handled = core.handleStreamingKey(.escape)
        if handled { syncUndoState() }
        return handled
    }

    /// Handles hardware-keyboard Return while awaiting keep.
    @discardableResult
    public func handleStreamingConfirm() -> Bool {
        let handled = core.handleStreamingKey(.confirm)
        if handled { syncUndoState() }
        return handled
    }
}

extension MarkdownTextView {
    public override var keyCommands: [UIKeyCommand]? {
        var commands = super.keyCommands ?? []
        if isStreamingActive?() == true {
            commands.append(
                UIKeyCommand(
                    title: String(localized: "Discard"),
                    action: #selector(handleStreamingEscapeCommand),
                    input: UIKeyCommand.inputEscape,
                    modifierFlags: []))
            commands.append(
                UIKeyCommand(
                    title: String(localized: "Keep"),
                    action: #selector(handleStreamingConfirmCommand),
                    input: "\r",
                    modifierFlags: []))
        }
        return commands.isEmpty ? nil : commands
    }

    @objc private func handleStreamingEscapeCommand() {
        _ = onStreamingEscape?()
    }

    @objc private func handleStreamingConfirmCommand() {
        _ = onStreamingConfirm?()
    }
}
#endif
