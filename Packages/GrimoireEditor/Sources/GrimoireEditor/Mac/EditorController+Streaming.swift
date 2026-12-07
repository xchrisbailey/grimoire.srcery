#if os(macOS)
import AppKit

extension EditorController {
    /// Streams `stream`'s text (the whole response so far, each time) in place of `range`.
    /// When it finishes, ↩ keeps it as one undoable edit and esc removes it; typing on keeps it.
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
    }

    /// Stops the response and puts back what it replaced.
    public func discardStreamedText() {
        core.discardStreamedText()
    }

    /// Keys while a response is showing: esc discards, ↩ keeps a finished one, other typing
    /// keeps it and carries on. Returns true when the key was used up.
    func handleStreamingKey(_ event: NSEvent) -> Bool {
        let key: StreamingKey =
            switch event.keyCode {
            case 53: .escape
            case 36, 76: .confirm
            default: .other
            }
        return core.handleStreamingKey(key)
    }

    /// Clicking elsewhere keeps a finished response.
    func keepStreamedTextOnClick() {
        if NSApp.currentEvent?.type == .leftMouseDown {
            core.keepStreamedTextIfFinished()
        }
    }
}

/// The quiet line under a streaming response: "esc to stop" while it arrives, then "↩ keep ·
/// esc discard".
@MainActor
final class StreamingHint {
    private weak var controller: EditorController?
    private let label = NSTextField(labelWithString: "")

    init(controller: EditorController) {
        self.controller = controller
        label.isHidden = true
        label.isBordered = false
        label.drawsBackground = true
        label.wantsLayer = true
        label.layer?.cornerRadius = 5
        controller.textView.addSubview(label)
    }

    func update() {
        guard let controller, let state = controller.core.streamingHintState else {
            label.isHidden = true
            return
        }
        let theme = controller.styler.theme
        label.attributedStringValue = NSAttributedString(
            string: " " + state.text + " ", attributes: [.font: theme.metadata, .foregroundColor: theme.faint])
        label.backgroundColor = theme.codeBackground
        label.sizeToFit()
        let end = NSRange(location: state.anchorOffset, length: 0)
        let screen = controller.textView.firstRect(forCharacterRange: end, actualRange: nil)
        guard let window = controller.textView.window else {
            label.isHidden = true
            return
        }
        let inWindow = window.convertFromScreen(screen)
        let point = controller.textView.convert(inWindow.origin, from: nil)
        label.setFrameOrigin(CGPoint(x: max(point.x, controller.textView.textContainerOrigin.x), y: point.y + 6))
        label.isHidden = false
    }

    var isVisible: Bool { !label.isHidden }
    var text: String { label.stringValue.trimmingCharacters(in: .whitespaces) }
}
#endif
