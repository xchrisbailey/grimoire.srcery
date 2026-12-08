import AppKit
import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// One window: the project sidebar and the editor.
struct ContentView: View {
    @Environment(ProjectLibrary.self) private var library
    @State private var window: WindowState?

    var body: some View {
        Group {
            if let error = library.loadError {
                ContentUnavailableView {
                    Label("Projects couldn’t be loaded", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(
                        "Your projects file is unchanged. Repair it or restore a compatible backup, then retry."
                    )
                    Text(error.localizedDescription)
                } actions: {
                    Button("Retry") { ExternalOpens.shared.retryLibraryLoad() }
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([library.storageURL])
                    }
                }
            } else if let window {
                WindowContent(window: window)
                    .background(WindowReader { window.attach(to: $0) })
            } else {
                Colors.bg
            }
        }
        .frame(minWidth: 640, minHeight: 400)
        .onAppear {
            if window == nil { window = ExternalOpens.shared.reclaimBlocked() ?? ExternalOpens.shared.makeWindow() }
            ThemeLibrary.shared.applyAppearance()
        }
    }
}

private struct WindowContent: View {
    @Bindable var window: WindowState
    @State private var presentationID = UUID()
    @Environment(ProjectLibrary.self) private var library
    @SceneStorage("grimoire.project") private var storedProject = ""
    @SceneStorage("grimoire.file") private var storedFile = ""
    /// The project the most recently used window showed, for windows with nothing restored.
    @AppStorage("lastProjectID") private var lastProject = ""
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        NavigationSplitView(columnVisibility: $window.columnVisibility) {
            SidebarView(window: window)
                .navigationSplitViewColumnWidth(min: 200, ideal: 250)
        } detail: {
            EditorArea(window: window)
        }
        .navigationTitle(window.document?.url.lastPathComponent ?? window.project?.name ?? "Grimoire")
        .navigationSubtitle(window.document == nil ? "" : window.project?.name ?? "")
        .toolbar {
            if let document = window.document {
                ToolbarItem(placement: .status) { InkDot(isWet: document.isDirty) }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .primaryAction) { ShareMenu(window: window, document: document) }
                ToolbarItem(placement: .primaryAction) { ModePicker(mode: $window.editorMode) }
            }
        }
        .overlay(alignment: .top) { paletteOverlay }
        .toolbarVisibility(window.focusMode ? .hidden : .automatic, for: .windowToolbar)
        .background(FocusChrome(isFocused: window.focusMode))
        .background(DocumentEditedMarker(isEdited: window.document?.isDirty ?? false))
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
        .onAppear {
            window.presentationID = presentationID
            let stored = (project: storedProject, file: storedFile, fallback: lastProject)
            guard window.workspace == nil else {
                ExternalOpens.shared.register(window)
                return
            }
            ExternalOpens.shared.whenLaunched {
                Task {
                    if library.projects.isEmpty {
                        do {
                            try library.createProject(named: String(localized: "Grimoire"))
                        } catch {
                            window.actions.error = error
                        }
                    }
                    await window.restore(projectID: stored.project, file: stored.file, fallbackProject: stored.fallback)
                }
            }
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
            if !storedProject.isEmpty { lastProject = storedProject }
        }
        .onChange(of: window.selectedFile) { storedFile = window.restorationFile }
        .modifier(FollowsProject(window: window))
        .modifier(SavesWithApp(window: window))
        .fileActionPrompts(
            window.actions, workspace: window.workspace,
            select: { url in Task { await window.select(url) } }
        )
    }

    // MARK: - Palettes

    @ViewBuilder private var paletteOverlay: some View {
        if let palette = window.palette {
            ZStack(alignment: .top) {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { window.palette = nil }
                PaletteView(palette: palette, items: items(for: palette)) {
                    window.palette = nil
                    DispatchQueue.main.async { window.editor.focusEditor() }
                }
                .padding(.top, Space.s16)
                .id(palette)
            }
        }
    }

    private func items(for palette: GrimoireShell.Palette) -> [PaletteItem] {
        switch palette {
        case .summon, .headings:
            CommandPalette.items(for: palette, in: window)
        case .incantations:
            Incantations.items(
                for: window, openWindow: { openWindow(id: "project") }, openSettings: { openSettings() })
        }
    }
}

/// Keeps the workspace and the editor current as the project and the preferences change.
private struct FollowsProject: ViewModifier {
    let window: WindowState

    func body(content: Content) -> some View {
        content
            .onChange(of: window.project?.roots) { Task { await window.projectRootsChanged() } }
            .onChange(of: window.project?.looseFiles) { Task { await window.projectRootsChanged() } }
            .onChange(of: window.project?.templateAssignments) { window.workspace?.refreshTemplateAssignments() }
            .onChange(of: window.project == nil) { Task { await window.reconcileDeletedProject() } }
            .onChange(of: window.workspace?.scanCount) { window.workspaceScanned() }
            .onChange(of: window.workspace?.lastError != nil) { window.reportWorkspaceError() }
            .onChange(of: Preferences.shared.fileExtensions(for: window.project)) { window.preferencesChanged() }
            .onChange(of: Preferences.shared.autosaveDelay) { window.preferencesChanged() }
            .onChange(of: Preferences.shared.fileListing) { window.preferencesChanged() }
            .onChange(of: ThemeLibrary.shared.appearance) { ThemeLibrary.shared.applyAppearance() }
    }
}

/// Saves the open file as the app or window loses focus or quits, and rechecks the disk
/// when the app comes back.
private struct SavesWithApp: ViewModifier {
    let window: WindowState

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
                Task { await window.save() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                window.saveSync()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
                Task { await window.save() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                window.refreshLooseFiles()
                Task { await window.document?.checkDisk() }
            }
    }
}
