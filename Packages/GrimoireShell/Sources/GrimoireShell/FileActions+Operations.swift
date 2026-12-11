import Foundation
import GrimoireCore

public extension FileActions {
    func createFolder(in folder: URL, workspace: Workspace) {
        perform(workspace, near: folder) {
            let url = try FileOperations.createFolder(in: folder)
            workspace.setExpanded(folder, true)
            startRename(url)
        }
    }

    func startRename(_ url: URL) {
        let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        newName = isFolder ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent
        renaming = url
    }

    func finishRename(workspace: Workspace) {
        guard let url = renaming else { return }
        finishRename(url, workspace: workspace)
    }

    /// Renames `url`, which the alert already unwrapped, so dismissal clearing `renaming` can't lose the edit.
    func finishRename(_ url: URL, workspace: Workspace) {
        renaming = nil
        perform(workspace, near: url) {
            let result = workspace.rename(url, to: newName, filePresenter: filePresenterForURL?(url))
            if let renamed = result.movedURL, renamed != url { didMove?(url, renamed) }
            if let error = result.error { throw error }
        }
    }

    func banish(_ url: URL, workspace: Workspace) {
        do {
            destructivePlan = try workspace.prepareTrash(url)
            destructiveNotice = nil
        } catch { self.error = error }
    }

    func finishTrashConfiguration(_ id: UUID, workspace: Workspace) {
        do {
            destructivePlan = try workspace.prepareTrashConfigurationRemoval(id)
            destructiveNotice = nil
        } catch { self.error = error }
    }

    /// Moves dropped items into `folder`. Only items inside this workspace are accepted.
    @discardableResult
    func move(_ urls: [URL], into folder: URL, workspace: Workspace) -> Bool {
        let inside = urls.filter { workspace.reference(for: $0) != nil }
        guard !inside.isEmpty else { return false }
        for url in inside {
            perform(workspace, near: url) {
                let result = workspace.move(url, into: folder, filePresenter: filePresenterForURL?(url))
                if let moved = result.movedURL, moved != url { didMove?(url, moved) }
                if let legacy = result.legacyMovedURL, legacy != url { didMove?(url, legacy) }
                if let error = result.error { throw error }
            }
        }
        workspace.refresh(of: folder)
        return true
    }

    /// Asks for an alias for each folder in turn, prefilled with what it's called now.
    func offerAliases(for roots: [FolderRoot]) {
        aliasQueue += roots.map { AliasPrompt(id: $0.id, name: $0.name) }
        if aliasing == nil { showNextAlias() }
    }

    func startAlias(_ root: FolderRoot) {
        aliasQueue.removeAll()
        aliasing = AliasPrompt(id: root.id, name: root.name)
        newAlias = root.displayName
    }

    func finishAlias(workspace: Workspace) {
        guard let aliasing else { return }
        finishAlias(aliasing, workspace: workspace)
    }

    /// Saves the alias for `prompt`, which the alert already unwrapped, so dismissal can't lose it.
    func finishAlias(_ prompt: AliasPrompt, workspace: Workspace) {
        do {
            try workspace.setAlias(newAlias, of: prompt.id)
        } catch {
            self.error = error
        }
    }

    /// The alias prompt closed: shows the next queued folder once it's gone.
    func aliasDismissed() {
        aliasing = nil
        guard !aliasQueue.isEmpty else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            showNextAlias()
        }
    }

    func removeLooseFile(_ file: BoundFile, from workspace: Workspace) async {
        guard await willRelease?() ?? true else { return }
        do {
            try workspace.removeLooseFile(file.id)
        } catch {
            self.error = error
        }
    }

    func startRegrant(_ folderID: FolderRoot.ID) {
        regrantingFolder = folderID
        isRegrantingFolder = true
    }

    func completeRegrantPick(_ result: Result<[URL], any Error>, workspace: Workspace) {
        let folderID = regrantingFolder
        regrantingFolder = nil
        isRegrantingFolder = false
        switch result {
        case .success(let urls):
            guard let folderID, let url = urls.first else { return }
            finishRegrantPick(for: folderID, url: url, workspace: workspace)
        case .failure(let error):
            self.error = error
        }
    }

    func cancelRegrant() {
        regrantingFolder = nil
        isRegrantingFolder = false
    }

    func finishRegrantPick(for folderID: FolderRoot.ID, url: URL, workspace: Workspace) {
        regrantingFolder = nil
        isRegrantingFolder = false
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let plan = try workspace.prepareRootAccess(to: folderID, with: url)
            if plan.requiresConfirmation {
                pendingRootAccessPlan = plan
            } else {
                try workspace.confirmRootAccess(plan)
            }
        } catch {
            self.error = error
        }
    }

    func confirmPendingRootAccess(workspace: Workspace) {
        guard let plan = pendingRootAccessPlan else { return }
        confirmPendingRootAccess(plan, workspace: workspace)
    }

    /// Confirms `plan`, which the alert already unwrapped, so dismissal can't lose it.
    func confirmPendingRootAccess(_ plan: RootAccessPlan, workspace: Workspace) {
        pendingRootAccessPlan = nil
        do {
            try workspace.confirmRootAccess(plan)
        } catch {
            self.error = error
        }
    }

    func cancelPendingRootAccess() {
        pendingRootAccessPlan = nil
    }

    private func perform(_ workspace: Workspace, near url: URL, _ operation: () throws -> Void) {
        do {
            try operation()
        } catch {
            self.error = error
        }
        workspace.refresh(of: url)
    }
}

public extension Workspace {
    /// Rescans the root holding `url`.
    func refresh(of url: URL) {
        if let reference = reference(for: url) { refresh(reference.rootID) }
    }
}
