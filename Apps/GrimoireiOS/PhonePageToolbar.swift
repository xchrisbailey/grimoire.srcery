import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// The iPhone page toolbar: Preview/Raw, Commands, Share, and Find in priority order,
/// adapting automatically to the iOS 27.1 vertical bar on the outer display and in landscape.
struct PhonePageToolbar: ToolbarContent {
    @Bindable var window: WindowState

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button(
                PhonePageToolbarAction.previewMode.title(for: window.editorMode, wording: wording),
                systemImage: PhonePageToolbarAction.previewMode.systemImage(
                    for: window.editorMode, wording: wording),
                action: toggleEditorMode)
        }
        .visibilityPriority(PhonePageToolbarAction.previewMode.visibilityPriority)
        .hidden(!hasDocument)

        ToolbarItem(placement: .topBarTrailing) {
            Button(
                PhonePageToolbarAction.commands.title(for: window.editorMode, wording: wording),
                systemImage: PhonePageToolbarAction.commands.systemImage(
                    for: window.editorMode, wording: wording),
                action: showCommands)
        }
        .visibilityPriority(PhonePageToolbarAction.commands.visibilityPriority)

        ToolbarItem(placement: .topBarTrailing) {
            if let document = window.document {
                ShareLink(item: document.url) {
                    Label(
                        PhonePageToolbarAction.share.title(for: window.editorMode, wording: wording),
                        systemImage: PhonePageToolbarAction.share.systemImage(
                            for: window.editorMode, wording: wording))
                }
            } else {
                Button(
                    PhonePageToolbarAction.share.title(for: window.editorMode, wording: wording),
                    systemImage: PhonePageToolbarAction.share.systemImage(
                        for: window.editorMode, wording: wording),
                    action: noAction
                )
                .disabled(true)
            }
        }
        .visibilityPriority(PhonePageToolbarAction.share.visibilityPriority)
        .hidden(!hasDocument)

        ToolbarItem(placement: .topBarTrailing) {
            Button(
                PhonePageToolbarAction.find.title(for: window.editorMode, wording: wording),
                systemImage: PhonePageToolbarAction.find.systemImage(
                    for: window.editorMode, wording: wording),
                action: showFind)
        }
        .visibilityPriority(PhonePageToolbarAction.find.visibilityPriority)
        .hidden(!hasDocument)
    }

    private var hasDocument: Bool { window.document != nil }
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

    private func noAction() {}
}
