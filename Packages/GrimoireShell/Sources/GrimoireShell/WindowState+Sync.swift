import Foundation
import GrimoireCore

public extension WindowState {
    var allowsMultipleFolderImport: Bool { pendingFolderImport == .addFolders }

    var isAddingFolders: Bool {
        get { pendingFolderImport == .addFolders }
        set {
            if newValue {
                pendingFolderImport = .addFolders
                isImportingFolder = true
            } else if pendingFolderImport == .addFolders {
                pendingFolderImport = nil
                isImportingFolder = false
            }
        }
    }

    var isGrantingParentFolder: Bool {
        get { pendingFolderImport == .grantParentFolder }
        set {
            if newValue {
                pendingFolderImport = .grantParentFolder
                isImportingFolder = true
            } else if pendingFolderImport == .grantParentFolder {
                pendingFolderImport = nil
                isImportingFolder = false
            }
        }
    }

    var connectingSyncedFolder: SyncedFolder? {
        get {
            guard case .connectSyncedFolder(let folder) = pendingFolderImport else { return nil }
            return folder
        }
        set {
            if let folder = newValue {
                pendingFolderImport = .connectSyncedFolder(folder)
                isImportingFolder = true
            } else if case .connectSyncedFolder = pendingFolderImport {
                pendingFolderImport = nil
                isImportingFolder = false
            }
        }
    }

    var isConnectingSyncedFolder: Bool {
        get { connectingSyncedFolder != nil }
        set { if !newValue { connectingSyncedFolder = nil } }
    }

    /// Binds folders picked by the platform file picker to this window's project, then
    /// offers to alias each new one.
    func bindFolders(_ urls: [URL]) {
        guard let projectID else { return }
        let existing = Set(project?.roots.map(\.id) ?? [])
        var bound: [FolderRoot] = []
        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let root = try library.bindFolder(url, to: projectID)
                if !existing.contains(root.id) { bound.append(root) }
            } catch {
                actions.error = error
            }
        }
        actions.offerAliases(for: bound)
    }

    /// Completes a SwiftUI `fileImporter` pick after SwiftUI dismisses `isImportingFolder`,
    /// preserving `pendingFolderImport` across dismissal so the picked URLs reach the right flow.
    func completeFolderImport(_ result: Result<[URL], any Error>) async {
        let request = pendingFolderImport
        pendingFolderImport = nil
        isImportingFolder = false

        switch result {
        case .success(let urls):
            guard !urls.isEmpty, let request else { return }
            switch request {
            case .addFolders:
                bindFolders(urls)
                await projectRootsChanged()
            case .connectSyncedFolder(let folder):
                guard let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                await connectSyncedFolder(folder.id, url: url)
            case .grantParentFolder:
                guard let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                await grantParentFolderAccess(url)
            }
        case .failure(let error):
            actions.error = error
        }
    }

    /// Clears a cancelled SwiftUI `fileImporter` folder request.
    func cancelFolderImport() {
        pendingFolderImport = nil
        isImportingFolder = false
    }

    /// Asks the platform folder picker (or SwiftUI `fileImporter` via `isGrantingParentFolder`)
    /// to choose a parent folder (such as iCloud Drive) so matching synced folders connect
    /// automatically.
    func requestGrantParentFolder() {
        guard projectID != nil else { return }
        if let onGrantParentFolder {
            onGrantParentFolder()
        } else {
            isGrantingParentFolder = true
        }
    }

    /// Saves a device-only parent folder bookmark and connects any matching synced folders.
    func grantParentFolderAccess(_ url: URL) async {
        do {
            try library.grantParentFolderAccess(url)
            await projectRootsChanged()
        } catch {
            actions.error = error
        }
    }

    /// Asks the platform folder picker (or SwiftUI `fileImporter` via `connectingSyncedFolder`)
    /// to connect a synced folder from another device.
    func requestConnectSyncedFolder(_ folder: SyncedFolder) {
        guard projectID != nil else { return }
        if let onConnectSyncedFolder {
            onConnectSyncedFolder(folder)
        } else {
            connectingSyncedFolder = folder
        }
    }

    /// Connects a picked folder URL to an unconnected synced folder slot on this device.
    func connectSyncedFolder(_ folderID: FolderRoot.ID, url: URL) async {
        guard let projectID else { return }
        do {
            try library.connectSyncedFolder(folderID, url: url, in: projectID)
            await projectRootsChanged()
        } catch {
            actions.error = error
        }
    }

    /// Switches away if the open project was removed by project sync on another device.
    func reconcileDeletedProject() async {
        guard let projectID, library.project(projectID) == nil else { return }
        let fallback = library.projects.first?.id
        _ = await selectProject(fallback, openLastFile: false)
    }
}
