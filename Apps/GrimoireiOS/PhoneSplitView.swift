import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// The adaptive two-column iPhone shell: sidebar and page side by side when unfolded,
/// collapsing to a stack when folded without branching on size class.
struct PhoneSplitView: View {
    let controller: PhoneLibraryController
    @Bindable var window: WindowState
    @SceneStorage("grimoire.project") private var storedProject = ""
    @SceneStorage("grimoire.file") private var storedFile = ""
    @AppStorage("lastProjectID") private var lastProject = ""
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationSplitView(columnVisibility: $window.columnVisibility) {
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
        .task(restoreOnLaunch)
        .onChange(of: window.projectID, persistProjectSelection)
        .onChange(of: window.selectedFile, persistFileSelection)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                controller.library.synchronizeSync()
            }
        }
        .modifier(PhoneProjectObserver(window: window))
        .modifier(PhoneDiscardAlert(prompt: controller.discardPrompt))
        .fileActionPrompts(
            window.actions, workspace: window.workspace,
            select: { url in Task { await window.select(url) } }
        )
        .sheet(isPresented: $window.showsSettings) {
            PhoneSettingsSheet()
        }
        .sheet(isPresented: $window.showsVersions) {
            if let document = window.document {
                VersionBrowser(document: document, editor: window.editor)
            }
        }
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
    PhoneSplitView(controller: controller, window: controller.makeWindow())
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .light)
}

#Preview("Split View (Dark)") {
    let controller = PhoneLibraryController()
    PhoneSplitView(controller: controller, window: controller.makeWindow())
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .dark)
}
