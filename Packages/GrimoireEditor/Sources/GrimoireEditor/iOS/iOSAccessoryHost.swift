#if os(iOS)
import Bedrock
import GrimoireCore
import SwiftUI
import UIKit

/// Hosts the SwiftUI keyboard accessory (`EditorAccessoryRootView`) inside a self-sizing
/// `UIInputView` so the keyboard stays up when switching between format bar and block menu.
@MainActor
final class EditorAccessoryHost {
    let model = EditorAccessoryModel()
    let container: UIInputView
    private let hostingController: UIHostingController<AnyView>
    private let heightConstraint: NSLayoutConstraint

    private static let compactHeight: CGFloat = 52
    private static let expandedHeight: CGFloat = 236

    init(blockMenu: BlockMenuModel, perform: @escaping (EditorAccessoryAction) -> Void) {
        let inputView = UIInputView(
            frame: CGRect(x: 0, y: 0, width: 0, height: Self.compactHeight),
            inputViewStyle: .keyboard)
        inputView.allowsSelfSizing = true
        self.container = inputView

        let root = AnyView(
            EditorAccessoryRootView(model: model, blockMenu: blockMenu, perform: perform)
                .tint(Colors.primary)
                .bedrockFontSet(.geist)
        )
        let host = UIHostingController(rootView: root)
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
        let height = host.view.heightAnchor.constraint(equalToConstant: Self.compactHeight)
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
        let metrics = UIFontMetrics(forTextStyle: .body)
        let target: CGFloat =
            if model.isShowingBlockMenu {
                min(
                    280,
                    max(
                        Self.expandedHeight,
                        metrics.scaledValue(for: Self.expandedHeight, compatibleWith: traits).rounded()))
            } else {
                max(Self.compactHeight, metrics.scaledValue(for: Self.compactHeight, compatibleWith: traits).rounded())
            }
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
#endif
