import GrimoireCore
import GrimoireShell
import SwiftUI

struct WindowContent: View {
    /// The project the most recently used window showed, for windows with nothing restored.
    private static let lastProjectKey = "lastProjectID"

    @Bindable var window: WindowState
    @State private var presentationID = UUID()
    @Environment(ProjectLibrary.self) private var library
    @SceneStorage("grimoire.project") private var storedProject = ""
    @SceneStorage("grimoire.file") private var storedFile = ""

    var body: some View {
        NavigationSplitView(columnVisibility: $window.columnVisibility) {
            SidebarView(window: window)
                .navigationSplitViewColumnWidth(min: 200, ideal: 250)
        } detail: {
            // The document's own actions belong to the detail column, so they migrate with it
            // when the window is narrow.
            EditorArea(window: window)
                .toolbar {
                    if let document = window.document {
                        ToolbarItem(placement: .status) { InkDot(isWet: document.isDirty) }
                            .sharedBackgroundVisibility(.hidden)
                        ToolbarItem(placement: .primaryAction) { ShareMenu(window: window, document: document) }
                        ToolbarItem(placement: .primaryAction) { ModePicker(mode: $window.editorMode) }
                    }
                }
        }
        .navigationTitle(window.document?.url.lastPathComponent ?? window.project?.name ?? "Grimoire")
        .navigationSubtitle(window.document == nil ? "" : window.project?.name ?? "")
        .overlay(alignment: .top) {
            if let palette = window.palette {
                PaletteOverlay(window: window, palette: palette) {
                    window.palette = nil
                }
            }
        }
        .toolbarVisibility(window.focusMode ? .hidden : .automatic, for: .windowToolbar)
        .background { FocusChrome(isFocused: window.focusMode) }
        .background { DocumentEditedMarker(isEdited: window.document?.isDirty ?? false) }
        .focusedSceneValue(\.windowState, window)
        .onKeyPress(.escape) {
            guard window.focusMode else { return .ignored }
            window.setFocusMode(false)
            return .handled
        }
        .onChange(of: window.columnVisibility) {
            // Opening the sidebar (its title bar button or ⌃⌘S) wakes from focus mode.
            if window.focusMode, window.columnVisibility != .detailOnly { window.setFocusMode(false) }
        }
        .onAppear { window.presentationID = presentationID }
        .task {
            let lastProject = UserDefaults.standard.string(forKey: Self.lastProjectKey) ?? ""
            let stored = (project: storedProject, file: storedFile, fallback: lastProject)
            guard window.workspace == nil else {
                ExternalOpens.shared.register(window)
                return
            }
            await ExternalOpens.shared.waitForLaunch()
            guard !Task.isCancelled else { return }
            if library.projects.isEmpty {
                do {
                    try library.createProject(named: String(localized: "Grimoire"))
                } catch {
                    window.actions.error = error
                }
            }
            await window.restore(projectID: stored.project, file: stored.file, fallbackProject: stored.fallback)
        }
        .onDisappear {
            guard window.presentationID == presentationID else { return }
            window.presentationID = nil
            if !window.closeIfClean() {
                Task { await window.close() }
            }
        }
        .onChange(of: window.projectID) {
            storedProject = window.projectID?.uuidString ?? ""
            if !storedProject.isEmpty {
                UserDefaults.standard.set(storedProject, forKey: Self.lastProjectKey)
            }
        }
        .onChange(of: window.selectedFile) { storedFile = window.restorationFile }
        .modifier(ProjectObserver(window: window))
        .modifier(SavesWithApp(window: window))
        .fileActionPrompts(
            window.actions, workspace: window.workspace,
            select: { url in Task { await window.select(url) } }
        )
    }
}
