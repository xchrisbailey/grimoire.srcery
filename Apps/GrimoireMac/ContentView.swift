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
                    .background { WindowReader { window.attach(to: $0) } }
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
    /// The project the most recently used window showed, for windows with nothing restored.
    private static let lastProjectKey = "lastProjectID"

    @Bindable var window: WindowState
    @State private var presentationID = UUID()
    @Environment(ProjectLibrary.self) private var library
    @SceneStorage("grimoire.project") private var storedProject = ""
    @SceneStorage("grimoire.file") private var storedFile = ""
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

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
        .overlay(alignment: .top) { paletteOverlay }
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

    // MARK: - Palettes

    @ViewBuilder private var paletteOverlay: some View {
        if let palette = window.palette {
            ZStack(alignment: .top) {
                Button {
                    window.palette = nil
                } label: {
                    Color.clear.contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Dismiss Palette"))
                PaletteView(palette: palette, items: items(for: palette)) {
                    window.palette = nil
                    Task { @MainActor in window.editor.focusEditor() }
                }
                // Smaller margins on a short window: the palette's list shrinks rather than
                // running off the bottom at the window's 640x400 minimum.
                .padding(.top, Space.s8)
                .padding(.horizontal, Space.s4)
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
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
                // Only this window losing key saves its page, not every other window's.
                guard let resigning = notification.object as? NSWindow, resigning === window.hostWindow else { return }
                Task { await window.save() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                window.refreshLooseFiles()
                Task { await window.document?.checkDisk() }
            }
    }
}
