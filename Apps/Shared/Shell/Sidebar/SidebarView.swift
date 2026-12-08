import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

/// Projects and their files: the project switcher on top, one section per project folder,
/// and "Add a folder" at the foot.
struct SidebarView: View {
    @Bindable var window: WindowState

    @State private var preferences = Preferences.shared

    var body: some View {
        VStack(spacing: 0) {
            ProjectSwitcher(window: window)
                .padding(.horizontal, Space.s3)
                .padding(.top, Space.s2)
                .padding(.bottom, Space.s2)

            if let workspace = window.workspace, let project = workspace.project {
                let unconnected = window.library.unconnectedFolders(for: project.id)
                let needsFolders = window.library.needsFolders(project.id)
                if !project.roots.isEmpty, !window.search.isActive, !window.ask.isActive { summonField }
                if project.roots.isEmpty && project.looseFiles.isEmpty {
                    if needsFolders {
                        NeedsFoldersView(window: window, folders: unconnected)
                    } else {
                        emptyProject(of: project)
                    }
                } else if window.search.isActive {
                    SearchResultsView(window: window)
                } else if window.ask.isActive {
                    AskView(window: window)
                } else {
                    FileTreeView(
                        workspace: workspace,
                        selectedFile: Binding(
                            get: { window.selectedFile },
                            set: { url in Task { await window.select(url) } }
                        ),
                        actions: window.actions,
                        unconnectedFolders: unconnected,
                        onConnectFolder: { window.requestConnectSyncedFolder($0) },
                        onBrowseVersions: { url in Task { await window.browseVersions(of: url) } }
                    )
                    // A refused switch leaves the list highlighting the row that was clicked.
                    .id(window.refusedSelections)
                }
                footer
            } else {
                Spacer()
            }
        }
        .fileImporter(
            isPresented: $window.isImportingFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: window.isAddingFolders
        ) { result in
            handleFolderImport(result)
        }
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(
                    Phrase.newPage.text(in: preferences.wording),
                    systemImage: "doc.badge.plus",
                    action: createNewPage
                )
                .disabled(window.folderForNewFiles == nil)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape", action: openSettings)
            }
        }
        #endif
    }

    private func handleFolderImport(_ result: Result<[URL], Error>) {
        let adding = window.isAddingFolders
        let connecting = window.connectingSyncedFolder
        let grantingParent = window.isGrantingParentFolder
        window.isAddingFolders = false
        window.connectingSyncedFolder = nil
        window.isGrantingParentFolder = false

        switch result {
        case .success(let urls):
            guard !urls.isEmpty else { return }
            if adding {
                window.bindFolders(urls)
            } else if let folder = connecting, let url = urls.first {
                let accessing = url.startAccessingSecurityScopedResource()
                Task {
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    await window.connectSyncedFolder(folder.id, url: url)
                }
            } else if grantingParent, let url = urls.first {
                let accessing = url.startAccessingSecurityScopedResource()
                Task {
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    await window.grantParentFolderAccess(url)
                }
            }
        case .failure(let error):
            window.actions.error = error
        }
    }

    /// Looks like a search field, as in the brand mockup; opens Open Quickly.
    private var summonField: some View {
        Button {
            window.showPalette(.summon)
        } label: {
            HStack(spacing: Space.s2) {
                Image(systemName: "magnifyingglass")
                Text(Phrase.openPage.text(in: preferences.wording))
                Spacer()
                Text(verbatim: "⌘P").bedrockType(.caption)
            }
            .bedrockType(.callout)
            .foregroundStyle(Colors.textMuted)
            .padding(.horizontal, Space.s3)
            .padding(.vertical, Space.s1)
            .background(Colors.bgSubtle, in: .rect(cornerRadius: Radius.sm))
            .overlay { RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Colors.border) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(Text("Open a page by name (⌘P)"))
        .overlay(alignment: .trailing) {
            if IntelligenceService.shared.isAvailable(for: window.project) {
                Button {
                    window.showAsk()
                } label: {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Colors.primary)
                        .accessibilityLabel(Text("Ask your project"))
                }
                .buttonStyle(.plain)
                .padding(.trailing, Space.s10)
                .help(Text("Ask your project (⇧⌘A)"))
            }
        }
        .padding(.horizontal, Space.s3)
        .padding(.bottom, Space.s2)
    }

    private func emptyProject(of project: Project) -> some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            if project.kind == .unsorted {
                Text("Markdown files opened from Finder that belong to no project are kept here.")
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
            } else {
                Text(Phrase.emptyProject.text(in: preferences.wording))
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
            }
            Spacer()
        }
        .padding(Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack {
            Button {
                window.requestBindFolders()
            } label: {
                Label(Phrase.addFolder.text(in: preferences.wording), systemImage: "plus")
                    .bedrockType(.callout)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Colors.textMuted)
            #if os(macOS)
            Spacer()
            SettingsLink {
                Image(systemName: "gearshape")
                    .accessibilityLabel(Text("Settings"))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Colors.textMuted)
            .help(Text("Settings"))
            #endif
        }
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s2)
        .overlay(alignment: .top) { Divider() }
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
    .environment(\.colorScheme, .light)
}

#Preview("Sidebar (Dark)") {
    NavigationStack {
        SidebarView(
            window: WindowState(
                library: ProjectLibrary(
                    store: ProjectStore(fileURL: URL(filePath: "/tmp/grimoire-preview.json")))))
    }
    .environment(\.colorScheme, .dark)
}
