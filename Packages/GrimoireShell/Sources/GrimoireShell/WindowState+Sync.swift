import Foundation
import GrimoireCore

public extension WindowState {
    /// Whether any sidebar folder-picker prompt (`Add Folder`, `Connect…`, or `Parent Folder`)
    /// is currently active.
    var isImportingFolder: Bool {
        get { isAddingFolders || isConnectingSyncedFolder || isGrantingParentFolder }
        set {
            if !newValue {
                isAddingFolders = false
                connectingSyncedFolder = nil
                isGrantingParentFolder = false
            }
        }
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
