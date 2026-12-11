import Foundation
import GrimoireCore
import GrimoireEditor
import Observation

extension WindowState {
    // MARK: - Document

    /// Opens `url` in this window, saving and closing whatever was open.
    @discardableResult
    public func select(_ url: URL?, initialEditorMode: EditorMode? = nil) async -> Bool {
        if closeTask == nil,
            url?.standardizedFileURL == selectedFile?.standardizedFileURL,
            document != nil || url == nil || openTask != nil
        {
            return true
        }
        transitionGeneration &+= 1
        let transition = transitionGeneration
        if !(await closeDocument()) {
            guard transitionGeneration == transition, await resolveRefusedClose() else { return false }
        }
        guard transitionGeneration == transition else { return false }
        cancelPendingOpen()
        selectedFile = url
        selectedLooseFile = url.flatMap { workspace?.looseFile(at: $0)?.id }
        openError = nil
        guard let url else { return true }
        preferredCompactColumn = .detail
        editorMode =
            initialEditorMode
            ?? FileModes.mode(for: url, default: preferences.opensInRaw ? .raw : .preview, defaults: fileModesDefaults)
        let isDownloading = !isPageDownloaded(url)
        downloadState = isDownloading ? .downloading(url: url, name: url.lastPathComponent) : nil
        openTask = startOpenTask(
            url: url,
            generation: openGeneration,
            context: workspace,
            looseFileID: selectedLooseFile,
            isDownloading: isDownloading)
        return true
    }

    func startOpenTask(
        url: URL, generation: UInt64, context: Workspace?, looseFileID: LooseFile.ID?, isDownloading: Bool
    ) -> Task<Void, Never> {
        let downloadChecker = context?.isURLDownloaded ?? isURLDownloaded
        return Task { [weak self] in
            guard let self else { return }
            defer {
                if openGeneration == generation { openTask = nil }
            }
            do {
                let opened = try await OpenDocument.open(
                    url: url,
                    autosaveDelay: .seconds(preferences.autosaveDelay),
                    versions: versions,
                    conflictVersionStore: conflictVersionStore,
                    isURLDownloaded: downloadChecker,
                    authorizeWrite: { url in try context?.authorizeDocumentSave(at: url) })
                guard !Task.isCancelled, isCurrentOpen(url: url, generation: generation, context: context) else {
                    opened.discard()
                    return
                }
                finishOpening(opened, at: url, looseFileID: looseFileID)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, isCurrentOpen(url: url, generation: generation, context: context) else {
                    return
                }
                openError = error
                if isDownloading {
                    downloadState = .failed(
                        url: url, name: url.lastPathComponent, message: error.localizedDescription)
                }
            }
        }
    }

    private func isCurrentOpen(url: URL, generation: UInt64, context: Workspace?) -> Bool {
        openGeneration == generation
            && selectedFile?.standardizedFileURL == url.standardizedFileURL
            && workspace === context
    }

    private func finishOpening(_ opened: OpenDocument, at url: URL, looseFileID: LooseFile.ID?) {
        opened.versions = versions
        opened.didSave = { [weak self] url in
            guard let self else { return }
            workspace?.didSave(url, fileID: looseFileID)
            reportWorkspaceError()
            onDidSave?()
        }
        opened.didMove = { [weak self] from, to in
            self?.itemMoved(from: from, to: to)
        }
        document = opened
        workspace?.register(opened)
        downloadState = nil
        openError = nil
        if workspace?.markDownloaded(url) == true {
            workspaceScanned()
        }
        rememberLastOpenedFile(url)
        if let pendingReveal, pendingReveal.url.standardizedFileURL == url.standardizedFileURL {
            let range = pendingReveal.range
            self.pendingReveal = nil
            revealOpened(range, in: opened.url)
        }
    }

    /// Waits for any in-flight page open started by `select(_:)` to finish.
    public func waitForOpen() async {
        await pendingSelectionTask?.value
        await openTask?.value
    }

    /// Presents the version browser when a document is open.
    public func showVersions() {
        versionsTarget = document.map(VersionBrowserTarget.init)
    }

    /// Opens `url` if needed and presents its version browser once loaded.
    public func browseVersions(of url: URL) async {
        if document?.url.standardizedFileURL != url.standardizedFileURL {
            guard await select(url) else { return }
            await waitForOpen()
        }
        guard document?.url.standardizedFileURL == url.standardizedFileURL else { return }
        showVersions()
    }

    func cancelPendingOpen() {
        openTask?.cancel()
        openTask = nil
        openGeneration &+= 1
        downloadState = nil
        pendingReveal = nil
    }

    /// Opens a markdown file a link pointed at: in this window when it's inside the
    /// project, otherwise with the platform's external handler.
    public func openLinkedFile(_ url: URL) async {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            openError = CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: url.path(percentEncoded: false)])
            return
        }
        if workspace?.reference(for: url) != nil {
            await select(url)
        } else {
            openExternalURL?(url)
        }
    }

    /// The folder new files go in, as Settings › General says: beside the open file, at
    /// the top of the first project folder, or in a named folder inside it (which may not
    /// exist yet).
    public var folderForNewFiles: URL? {
        let first = workspace?.folders.first { $0.status == .available }?.url
        switch preferences.newFileLocation {
        case .besideSelection:
            if let selectedFile, workspace?.reference(for: selectedFile) != nil {
                return selectedFile.deletingLastPathComponent()
            }
            return first
        case .firstFolder:
            return first
        case .subfolder:
            return FileNaming.folderComponents(preferences.newFileFolder).reduce(first) {
                $0?.appending(path: $1, directoryHint: .isDirectory)
            }
        }
    }

    /// Where images pasted into `url` are saved, when Settings puts them at the top of the
    /// project folder. Nil keeps the editor's default, `assets/` next to the page.
    public func imageFolder(for url: URL) -> URL? {
        guard preferences.imageLocation(for: project) == .projectFolder,
            let root = workspace?.folder(containing: url)?.url
        else { return nil }
        return root.appending(path: "assets", directoryHint: .isDirectory)
    }

    /// Opens `url` and selects `range` in it, for a search result.
    public func open(_ url: URL, revealing range: NSRange) async {
        if document?.url.standardizedFileURL == url.standardizedFileURL {
            preferredCompactColumn = .detail
            revealOpened(range, in: document?.url ?? url)
            return
        }
        guard await select(url) else { return }
        if document?.url.standardizedFileURL == url.standardizedFileURL {
            revealOpened(range, in: document?.url ?? url)
        } else if selectedFile?.standardizedFileURL == url.standardizedFileURL {
            pendingReveal = (url, range)
        }
    }

    private func revealOpened(_ range: NSRange, in url: URL) {
        if let onRevealRange {
            onRevealRange(range)
            return
        }
        editor.revealWhenReady(range, in: url)
    }

    /// The open document's headings, in order.
    public var headings: [DocumentHeading] {
        if editor.hasEditor {
            return editor.headings.map { DocumentHeading(title: $0.title, level: $0.level, offset: $0.offset) }
        }
        guard let document else { return [] }
        let flavor = DocumentFlavor(pathExtension: document.url.pathExtension) ?? .markdown
        return DocumentHeading.extract(from: document.text, flavor: flavor)
    }

    /// Selects `range` in the active editor and reveals it.
    public func reveal(_ range: NSRange) {
        preferredCompactColumn = .detail
        if let onRevealRange {
            onRevealRange(range)
            return
        }
        editor.reveal(range)
    }

    public func newFile() {
        guard let workspace, let folder = folderForNewFiles else { return }
        actions.createDocument(in: folder, workspace: workspace)
    }

    func openCreatedDocument(_ created: PublishedDocument) async {
        deferPublishedDocument(created)
        await resumePublishedDocuments()
    }

    func closeDocument() async -> Bool {
        if let existing = closeTask {
            _ = await existing.value
        }
        guard let doc = document else {
            cancelPendingOpen()
            editor.cancelPendingReveal()
            openError = nil
            return true
        }
        if doc.isDeletedElsewhere || (!doc.isDirty && !doc.hasConflict && !doc.isWriting) {
            workspace?.unregister(doc)
            doc.discard()
            cancelPendingOpen()
            editor.cancelPendingReveal()
            document = nil
            openError = nil
            return true
        }
        closeTaskID &+= 1
        let taskID = closeTaskID
        let task = Task<Bool, Never> { @MainActor [weak self] in
            let closed = await doc.close()
            guard let self, closed else { return false }
            self.workspace?.unregister(doc)
            if self.document === doc {
                self.cancelPendingOpen()
                self.editor.cancelPendingReveal()
                self.document = nil
                self.openError = nil
            }
            return true
        }
        closeTask = task
        let closed = await task.value
        if closeTaskID == taskID { closeTask = nil }
        return closed
    }

    public func itemMoved(from: URL, to: URL) {
        moveDeferredDocuments(from: from, to: to)
        guard let current = selectedFile else { return }
        let fromPath = from.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        let currentPath = current.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        let newURL: URL
        if currentPath == fromPath {
            newURL = to
        } else if currentPath.hasPrefix(fromPath.hasSuffix("/") ? fromPath : fromPath + "/") {
            let rest = currentPath.dropFirst(fromPath.count).trimmingPrefix("/")
            newURL = to.appending(path: String(rest))
        } else {
            return
        }
        selectedFile = newURL
        FileModes.remember(editorMode, for: newURL, defaults: fileModesDefaults)
        document?.moved(to: newURL)
        rememberLastOpenedFile(newURL)
    }

    public func itemTrashed(_ url: URL) {
        guard let current = selectedFile else { return }
        guard (try? DestructiveLifecyclePlan.affects(url, document: current)) == true else { return }
        cancelPendingOpen()
        if let doc = document {
            workspace?.unregister(doc)
            doc.discard()
        }
        document = nil
        selectedFile = nil
    }

    /// Lets go of a document whose edits the user chose to discard. Nothing is written to its file.
    public func releaseDiscardedDocument() {
        cancelPendingOpen()
        editor.cancelPendingReveal()
        if let doc = document { workspace?.unregister(doc) }
        document = nil
        openError = nil
        selectedFile = nil
        selectedLooseFile = nil
    }

    /// Settings changed which files are listed, or how long edits wait to save.
    public func preferencesChanged() {
        workspace?.setExtensions(Set(preferences.fileExtensions(for: project)))
        workspace?.setListing(preferences.fileListing)
        document?.autosaveDelay = .seconds(preferences.autosaveDelay)
    }

    @discardableResult
    public func save() async -> Bool {
        if let document {
            guard await document.save() else { return false }
        }
        await resumePublishedDocuments()
        return true
    }

    /// Synchronous coordinated save, kept for Mac app termination (#161).
    @discardableResult
    public func saveSync() -> Bool {
        document?.saveSync() ?? true
    }

    /// Root changes must not release access while this window still needs it to save.
    public func projectRootsChanged() async {
        guard await prepareForRelease() else { return }
        workspace?.sync()
        reportWorkspaceError()
        let listed = selectedLooseFile.map { workspace?.isListed($0) ?? false } ?? false
        if let url = selectedFile, workspace?.reference(for: url) == nil, !listed { await select(nil) }
    }

    /// Whether the window can close synchronously without awaiting an async save or prompt.
    public var canCloseImmediately: Bool {
        guard deferredDocuments.isEmpty, closeTask == nil else { return false }
        guard let document else { return true }
        return document.isDeletedElsewhere || (!document.isDirty && !document.hasConflict && !document.isWriting)
    }

    /// Closes a window synchronously when it has no unsaved edits, conflict, or pending handoffs.
    @discardableResult
    public func closeIfClean() -> Bool {
        guard canCloseImmediately else { return false }
        cancelPendingOpen()
        cancelImageWork()
        editor.cancelPendingReveal()
        if let doc = document {
            workspace?.unregister(doc)
            doc.discard()
        }
        document = nil
        openError = nil
        workspace?.deactivate()
        onClosed?()
        return true
    }

    @discardableResult
    public func close() async -> Bool {
        cancelImageWork()
        transitionGeneration &+= 1
        let transition = transitionGeneration
        guard await prepareForRelease(offeringDiscard: true), transitionGeneration == transition,
            await closeDocument(), transitionGeneration == transition
        else {
            onCloseBlocked?()
            return false
        }
        workspace?.deactivate()
        onClosed?()
        return true
    }

    private func rememberLastOpenedFile(_ url: URL) {
        guard let projectID, let reference = workspace?.reference(for: url) else { return }
        do {
            try library.update(projectID) { $0.lastOpenedFile = reference }
        } catch {
            actions.error = error
        }
    }
}
