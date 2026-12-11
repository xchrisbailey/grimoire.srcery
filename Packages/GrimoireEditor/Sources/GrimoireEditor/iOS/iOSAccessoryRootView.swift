#if os(iOS)
import Bedrock
import SwiftUI

/// Root view inside the `UIHostingController`-backed `inputAccessoryView`, switching smoothly
/// between the format bar and the expanded block menu.
struct EditorAccessoryRootView: View {
    @Bindable var model: EditorAccessoryModel
    @Bindable var blockMenu: BlockMenuModel
    let perform: (EditorAccessoryAction) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if model.isShowingBlockMenu {
                EditorBlockMenuView(model: blockMenu, onClose: closeBlockMenu)
            } else if let streaming = model.streaming {
                EditorStreamingBarView(
                    isFinished: streaming.isFinished,
                    onKeep: keepStreamed,
                    onDiscard: discardStreamed)
            } else {
                EditorFormatBarView(
                    canUndo: model.canUndo,
                    canRedo: model.canRedo,
                    wording: model.wording,
                    perform: perform)
            }
        }
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: model.isShowingBlockMenu)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: model.streaming != nil)
    }

    private func closeBlockMenu() {
        perform(.closeBlockMenu)
    }

    private func keepStreamed() {
        perform(.keepStreamed)
    }

    private func discardStreamed() {
        perform(.discardStreamed)
    }
}

#Preview("Light - Format Bar") {
    let model = EditorAccessoryModel()
    model.canUndo = true
    return EditorAccessoryRootView(model: model, blockMenu: BlockMenuModel()) { _ in }
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .light)
}

#Preview("Dark - Block Menu") {
    let model = EditorAccessoryModel()
    model.isShowingBlockMenu = true
    let blockMenu = BlockMenuModel()
    blockMenu.title = "Blocks"
    blockMenu.items = Spellbook.standard.prefix(4).map {
        BlockMenuModel.Item(id: $0.id, title: $0.title, subtitle: $0.subtitle, icon: $0.icon, hint: $0.hint)
    }
    return EditorAccessoryRootView(model: model, blockMenu: blockMenu) { _ in }
        .frame(height: 236)
        .background(Colors.bgSurface)
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .dark)
}
#endif
