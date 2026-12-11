import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

/// The adaptive two-column iPhone shell: sidebar and page side by side when unfolded,
/// collapsing to a stack when folded without branching on size class.
struct PhoneSplitView: View {
    let controller: PhoneLibraryController
    let discardPrompt: PhoneDiscardPrompt
    @Bindable var window: WindowState
    @SceneStorage("grimoire.project") private var storedProject = ""
    @SceneStorage("grimoire.file") private var storedFile = ""
    @AppStorage("lastProjectID") private var lastProject = ""
    @State private var pendingPaletteAction: (() -> Void)?

    var body: some View {
        NavigationSplitView(
            columnVisibility: $window.columnVisibility,
            preferredCompactColumn: $window.preferredCompactColumn
        ) {
            SidebarView(window: window)
                .navigationTitle(window.project?.name ?? String(localized: "Grimoire"))
                .navigationBarTitleDisplayMode(.inline)
        } detail: {
            EditorArea(window: window)
                .navigationTitle(detailTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarTitleMenu {
                    PhoneHeadingsMenu(window: window)
                }
                .toolbar {
                    PhonePageToolbar(window: window)
                }
        }
        .focusedSceneValue(\.windowState, window)
        .task(restoreOnLaunch)
        .onChange(of: window.projectID, persistProjectSelection)
        .onChange(of: window.selectedFile, persistFileSelection)
        .modifier(PhoneSceneLifecycleObserver(controller: controller, window: window))
        .modifier(ProjectObserver(window: window))
        .modifier(PhoneDiscardAlert(prompt: discardPrompt))
        .fileActionPrompts(
            window.actions, workspace: window.workspace,
            select: { url in Task { await window.select(url) } }
        )
        .sheet(isPresented: $window.showsSettings) {
            PhoneSettingsSheet()
        }
        .sheet(item: $window.versionsTarget) { target in
            VersionBrowser(document: target.document, editor: window.editor)
        }
        .sheet(item: $window.palette, onDismiss: performPendingPaletteAction) { palette in
            PhonePaletteSheet(
                window: window,
                palette: palette,
                onSelect: handlePaletteSelection)
        }
        .fileImporter(
            isPresented: $window.isImportingFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: window.allowsMultipleFolderImport,
            onCompletion: { result in
                Task { await window.completeFolderImport(result) }
            },
            onCancellation: {
                window.cancelFolderImport()
            }
        )
    }

    private func handlePaletteSelection(_ item: PaletteItem) {
        switch item.id {
        case "file.summon":
            window.palette = .summon
        case "view.headings":
            window.palette = .headings
        default:
            pendingPaletteAction = item.perform
            window.palette = nil
        }
    }

    private func performPendingPaletteAction() {
        let action = pendingPaletteAction
        pendingPaletteAction = nil
        action?()
    }

    private var detailTitle: String {
        window.document?.url.lastPathComponent
            ?? window.selectedFile?.lastPathComponent
            ?? window.project?.name
            ?? String(localized: "Grimoire")
    }

    @Sendable
    private func restoreOnLaunch() async {
        guard window.workspace == nil else { return }
        await controller.restore(
            window,
            projectID: storedProject,
            file: storedFile,
            fallbackProject: lastProject)
    }

    private func persistProjectSelection() {
        storedProject = window.projectID?.uuidString ?? ""
        if !storedProject.isEmpty { lastProject = storedProject }
    }

    private func persistFileSelection() {
        storedFile = window.restorationFile
    }
}

#Preview("Split View (Light)") {
    let controller = PhoneLibraryController()
    let discardPrompt = PhoneDiscardPrompt()
    PhoneSplitView(
        controller: controller,
        discardPrompt: discardPrompt,
        window: controller.makeWindow(discardPrompt: discardPrompt)
    )
    .environment(PreviewAppIconApplier.makeController())
    .environment(Preferences.shared)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Split View (Dark)") {
    let controller = PhoneLibraryController()
    let discardPrompt = PhoneDiscardPrompt()
    PhoneSplitView(
        controller: controller,
        discardPrompt: discardPrompt,
        window: controller.makeWindow(discardPrompt: discardPrompt)
    )
    .environment(PreviewAppIconApplier.makeController())
    .environment(Preferences.shared)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
