#if os(iOS)
import UIKit

/// Hardware-keyboard callbacks wired from `EditorController` into `MarkdownTextView`.
struct KeyCommandBindings {
    var isStreamingActive: (() -> Bool)?
    var onStreamingEscape: (() -> Bool)?
    var onStreamingConfirm: (() -> Bool)?
    var isBlockMenuOpen: (() -> Bool)?
    var onBlockMenuUp: (() -> Bool)?
    var onBlockMenuDown: (() -> Bool)?
    var onBlockMenuChoose: (() -> Bool)?
    var onBlockMenuClose: (() -> Bool)?
    var onIndent: (() -> Bool)?
    var onOutdent: (() -> Bool)?
}

/// Hardware-keyboard `UIKeyCommand` bindings for `MarkdownTextView` on iOS:
/// Tab / Shift-Tab indentation, block menu navigation, and streaming Keep / Discard.
extension MarkdownTextView {
    public override var keyCommands: [UIKeyCommand]? {
        var commands = super.keyCommands ?? []
        if isEditable {
            commands.append(
                priorityCommand(
                    title: String(localized: "Indent"),
                    action: #selector(handleIndentCommand),
                    input: "\t",
                    modifierFlags: []))
            commands.append(
                priorityCommand(
                    title: String(localized: "Outdent"),
                    action: #selector(handleOutdentCommand),
                    input: "\t",
                    modifierFlags: [.shift]))
        }
        if keyCommandBindings.isBlockMenuOpen?() == true {
            commands.append(
                priorityCommand(
                    title: String(localized: "Previous"),
                    action: #selector(handleBlockMenuUpCommand),
                    input: UIKeyCommand.inputUpArrow,
                    modifierFlags: []))
            commands.append(
                priorityCommand(
                    title: String(localized: "Next"),
                    action: #selector(handleBlockMenuDownCommand),
                    input: UIKeyCommand.inputDownArrow,
                    modifierFlags: []))
            commands.append(
                priorityCommand(
                    title: String(localized: "Insert"),
                    action: #selector(handleBlockMenuChooseCommand),
                    input: "\r",
                    modifierFlags: []))
            commands.append(
                priorityCommand(
                    title: String(localized: "Close"),
                    action: #selector(handleBlockMenuCloseCommand),
                    input: UIKeyCommand.inputEscape,
                    modifierFlags: []))
        } else if keyCommandBindings.isStreamingActive?() == true {
            commands.append(
                priorityCommand(
                    title: String(localized: "Discard"),
                    action: #selector(handleStreamingEscapeCommand),
                    input: UIKeyCommand.inputEscape,
                    modifierFlags: []))
            commands.append(
                priorityCommand(
                    title: String(localized: "Keep"),
                    action: #selector(handleStreamingConfirmCommand),
                    input: "\r",
                    modifierFlags: []))
        }
        return commands.isEmpty ? nil : commands
    }

    func canPerformKeyCommandAction(_ action: Selector) -> Bool? {
        switch action {
        case #selector(handleIndentCommand):
            return isEditable && keyCommandBindings.onIndent != nil
        case #selector(handleOutdentCommand):
            return isEditable && keyCommandBindings.onOutdent != nil
        case #selector(handleBlockMenuUpCommand),
            #selector(handleBlockMenuDownCommand),
            #selector(handleBlockMenuChooseCommand),
            #selector(handleBlockMenuCloseCommand):
            return keyCommandBindings.isBlockMenuOpen?() == true
        case #selector(handleStreamingEscapeCommand), #selector(handleStreamingConfirmCommand):
            return keyCommandBindings.isStreamingActive?() == true
        default:
            return nil
        }
    }

    private func priorityCommand(
        title: String,
        action: Selector,
        input: String,
        modifierFlags: UIKeyModifierFlags
    ) -> UIKeyCommand {
        let command = UIKeyCommand(title: title, action: action, input: input, modifierFlags: modifierFlags)
        command.wantsPriorityOverSystemBehavior = true
        return command
    }

    @objc private func handleIndentCommand() {
        _ = keyCommandBindings.onIndent?()
    }

    @objc private func handleOutdentCommand() {
        _ = keyCommandBindings.onOutdent?()
    }

    @objc private func handleBlockMenuUpCommand() {
        _ = keyCommandBindings.onBlockMenuUp?()
    }

    @objc private func handleBlockMenuDownCommand() {
        _ = keyCommandBindings.onBlockMenuDown?()
    }

    @objc private func handleBlockMenuChooseCommand() {
        _ = keyCommandBindings.onBlockMenuChoose?()
    }

    @objc private func handleBlockMenuCloseCommand() {
        _ = keyCommandBindings.onBlockMenuClose?()
    }

    @objc private func handleStreamingEscapeCommand() {
        _ = keyCommandBindings.onStreamingEscape?()
    }

    @objc private func handleStreamingConfirmCommand() {
        _ = keyCommandBindings.onStreamingConfirm?()
    }
}
#endif
