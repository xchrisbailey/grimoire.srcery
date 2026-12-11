import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// The iPhone page toolbar: Preview/Raw, Commands, Share, and Find in priority order,
/// adapting automatically to the iOS 27.1 vertical bar on the outer display and in landscape.
struct PhonePageToolbar: ToolbarContent {
    @Bindable var window: WindowState

    var body: some ToolbarContent {
        // CI and release runners build with Xcode 27.1, where `ToolbarItem.hidden(_:)` is
        // unavailable, so keep document-dependent items conditional.
        if window.document != nil {
            ToolbarItem(placement: .primaryAction) {
                Button(
                    PhonePageToolbarAction.previewMode.title(for: window.editorMode, wording: wording),
                    systemImage: PhonePageToolbarAction.previewMode.systemImage(
                        for: window.editorMode, wording: wording),
                    action: toggleEditorMode)
            }
            .visibilityPriority(PhonePageToolbarAction.previewMode.visibilityPriority)
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button(
                PhonePageToolbarAction.commands.title(for: window.editorMode, wording: wording),
                systemImage: PhonePageToolbarAction.commands.systemImage(
                    for: window.editorMode, wording: wording),
                action: showCommands)
        }
        .visibilityPriority(PhonePageToolbarAction.commands.visibilityPriority)

        if window.document != nil {
            ToolbarItem(placement: .topBarTrailing) {
                PhoneShareMenu(window: window)
            }
            .visibilityPriority(PhonePageToolbarAction.share.visibilityPriority)

            ToolbarItem(placement: .topBarTrailing) {
                Button(
                    PhonePageToolbarAction.find.title(for: window.editorMode, wording: wording),
                    systemImage: PhonePageToolbarAction.find.systemImage(
                        for: window.editorMode, wording: wording),
                    action: showFind)
            }
            .visibilityPriority(PhonePageToolbarAction.find.visibilityPriority)
        }
    }

    private var wording: Wording { window.preferences.wording }

    private func toggleEditorMode() {
        window.toggleEditorMode()
    }

    private func showCommands() {
        window.showPalette(.incantations)
    }

    private func showFind() {
        window.editor.showFind()
    }
}
