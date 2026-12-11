#if os(iOS)
import GrimoireCore
import SwiftUI
import UIKit

/// Hosts the SwiftUI keyboard accessory (`EditorAccessoryRootView`) inside a self-sizing
/// `UIInputView` so the keyboard stays up when switching between format bar and block menu.
@MainActor
final class EditorAccessoryHost {
    let model = EditorAccessoryModel()
    let container: UIInputView
    private let hostingController: UIHostingController<EditorAccessoryRootView>
    private let heightConstraint: NSLayoutConstraint

    init(blockMenu: BlockMenuModel, perform: @escaping (EditorAccessoryAction) -> Void) {
        let inputView = UIInputView(
            frame: CGRect(x: 0, y: 0, width: 0, height: EditorAccessorySizing.compact),
            inputViewStyle: .keyboard)
        inputView.allowsSelfSizing = true
        self.container = inputView

        let host = UIHostingController(
            rootView: EditorAccessoryRootView(model: model, blockMenu: blockMenu, perform: perform))
        host.view.backgroundColor = .clear
        host.sizingOptions = []
        host.view.translatesAutoresizingMaskIntoConstraints = false
        self.hostingController = host

        inputView.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: inputView.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: inputView.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: inputView.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: inputView.bottomAnchor),
        ])
        let height = host.view.heightAnchor.constraint(equalToConstant: EditorAccessorySizing.compact)
        height.priority = .defaultHigh
        height.isActive = true
        self.heightConstraint = height
    }

    var currentHeight: CGFloat { heightConstraint.constant }

    func showBlockMenu(for textView: UITextView?) {
        let changed = !model.isShowingBlockMenu
        model.isShowingBlockMenu = true
        updateHeight(for: textView, reload: changed)
    }

    func closeBlockMenu(for textView: UITextView?) {
        let changed = model.isShowingBlockMenu
        model.isShowingBlockMenu = false
        updateHeight(for: textView, reload: changed)
    }

    func updateUndoState(canUndo: Bool, canRedo: Bool) {
        if model.canUndo != canUndo { model.canUndo = canUndo }
        if model.canRedo != canRedo { model.canRedo = canRedo }
    }

    func updateWording(_ wording: Wording) {
        if model.wording != wording { model.wording = wording }
    }

    func updateStreaming(_ state: StreamingHintState?, for textView: UITextView?) {
        let wasStreaming = model.streaming != nil
        let isStreaming = state != nil
        if model.streaming != state {
            model.streaming = state
        }
        if wasStreaming != isStreaming {
            updateHeight(for: textView, reload: true)
        }
    }

    func updateHeight(for textView: UITextView?, reload: Bool = true) {
        let traits = textView?.traitCollection ?? .current
        let target = EditorAccessorySizing.height(
            isShowingBlockMenu: model.isShowingBlockMenu,
            fontScale: UIFontMetrics(forTextStyle: .body).scaledValue(for: 1, compatibleWith: traits),
            availableHeight: textView?.window?.bounds.height,
            isCompactHeight: traits.verticalSizeClass == .compact)
        let heightChanged = abs(heightConstraint.constant - target) > 0.5
        if heightChanged {
            heightConstraint.constant = target
            container.invalidateIntrinsicContentSize()
            container.setNeedsLayout()
        }
        if reload || heightChanged, let textView, textView.window != nil {
            textView.reloadInputViews()
        }
    }
}

/// Sizes the keyboard accessory for its state and the window it sits in. The expanded block
/// menu is capped to a share of the window, so a short or landscape display (iPhone Duo's
/// outer screen) still leaves the page visible above the keyboard.
enum EditorAccessorySizing {
    /// The format bar.
    static let compact: CGFloat = 52
    /// The block menu at the default text size.
    static let expanded: CGFloat = 236
    /// The block menu at the largest text size it grows to.
    static let expandedMaximum: CGFloat = 280
    /// Below this the menu's own rows stop fitting.
    static let expandedFloor: CGFloat = 150

    static func height(
        isShowingBlockMenu: Bool,
        fontScale: CGFloat,
        availableHeight: CGFloat?,
        isCompactHeight: Bool
    ) -> CGFloat {
        let scale = max(fontScale, 1)
        guard isShowingBlockMenu else {
            return max(compact, (compact * scale).rounded())
        }
        let scaled = min(expandedMaximum, max(expanded, (expanded * scale).rounded()))
        guard let availableHeight, availableHeight > 0 else { return scaled }
        // A compact-height window is landscape or Duo's outer display, where the keyboard
        // already leaves little of the window for the page.
        let share: CGFloat = isCompactHeight ? 0.34 : 0.5
        return min(scaled, max(expandedFloor, (availableHeight * share).rounded()))
    }
}
#endif
