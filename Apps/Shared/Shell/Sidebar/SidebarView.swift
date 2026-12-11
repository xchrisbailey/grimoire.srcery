import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Projects and their files: the project switcher on top, one section per project folder,
/// and "Add a folder" at the foot.
struct SidebarView: View {
    @Bindable var window: WindowState

    var body: some View {
        #if os(iOS)
        @Bindable var search = window.search
        sidebarBody
            .searchable(text: $search.query, isPresented: $search.isActive, prompt: Text("Search"))
            .searchScopes($search.scope, activation: .onSearchPresentation) {
                ForEach(SidebarSearchScope.allCases) { scope in
                    Text(scope.title).tag(scope)
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(
                        Phrase.newPage.text(in: window.wording),
                        systemImage: "doc.badge.plus",
                        action: createNewPage
                    )
                    .disabled(window.folderForNewFiles == nil)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape", action: openSettings)
                }
            }
        #else
        sidebarBody
        #endif
    }

    @ContentBuilder
    private var sidebarBody: some View {
        #if os(iOS)
        if window.search.isActive {
            SearchResultsView(window: window)
        } else {
            sidebarColumns
        }
        #else
        sidebarColumns
        #endif
    }

    private var sidebarColumns: some View {
        VStack(spacing: 0) {
            ProjectSwitcher(window: window)
                .padding(.horizontal, Space.s3)
                .padding(.top, Space.s2)
                .padding(.bottom, Space.s2)

            if let workspace = window.workspace, let project = workspace.project {
                let unconnected = window.library.unconnectedFolders(for: project.id)
                let needsFolders = window.library.needsFolders(project.id)
                #if os(macOS)
                if !project.roots.isEmpty, !window.search.isActive, !window.ask.isActive {
                    SummonField(window: window)
                }
                #endif
                if project.roots.isEmpty && project.looseFiles.isEmpty {
                    if needsFolders {
                        NeedsFoldersView(window: window, folders: unconnected)
                    } else {
                        EmptyProjectView(project: project, window: window)
                    }
                } else if window.search.isActive {
                    SearchResultsView(window: window)
                } else if window.ask.isActive {
                    AskView(window: window)
                } else {
                    FileTreeView(
                        workspace: workspace,
                        selectedFile: $window.sidebarSelection,
                        actions: window.actions,
                        unconnectedFolders: unconnected,
                        onConnectFolder: { window.requestConnectSyncedFolder($0) },
                        onBrowseVersions: { url in Task { await window.browseVersions(of: url) } }
                    )
                    // A refused switch leaves the list highlighting the row that was clicked.
                    .id(window.refusedSelections)
                }
                SidebarFooter(window: window)
            } else {
                Spacer()
            }
        }
    }

    #if os(iOS)
    private func createNewPage() {
        window.newFile()
    }

    private func openSettings() {
        window.showsSettings = true
    }
    #endif
}

#Preview("Sidebar (Light)") {
    NavigationStack {
        SidebarView(
            window: WindowState(
                library: ProjectLibrary(
                    store: ProjectStore(fileURL: URL(filePath: "/tmp/grimoire-preview.json")))))
    }
    .environment(Preferences.shared)
    .environment(\.colorScheme, .light)
}

#Preview("Sidebar (Dark)") {
    NavigationStack {
        SidebarView(
            window: WindowState(
                library: ProjectLibrary(
                    store: ProjectStore(fileURL: URL(filePath: "/tmp/grimoire-preview.json")))))
    }
    .environment(Preferences.shared)
    .environment(\.colorScheme, .dark)
}
