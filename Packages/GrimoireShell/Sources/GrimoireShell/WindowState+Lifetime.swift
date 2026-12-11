import Foundation
import GrimoireCore

/// A published file is never created again just because opening its editor was deferred.
public struct DeferredDocument: Sendable {
    public var url: URL
    public let publication: PublishedDocument

    public init(url: URL, publication: PublishedDocument) {
        self.url = url
        self.publication = publication
    }
}

public struct CreatedDocumentsOpenError: LocalizedError {
    public let failures: [CreatedDocumentOpenError]

    public init(failures: [CreatedDocumentOpenError]) {
        self.failures = failures
    }

    public var errorDescription: String? {
        failures.compactMap(\.errorDescription).joined(separator: "\n\n")
    }
}

public extension WindowState {
    func configureDestructiveActions() {
        actions.didUnbind = { [weak self] in
            guard let self else { return }
            if let onDidUnbind {
                onDidUnbind()
            } else {
                Task { await self.projectRootsChanged() }
            }
        }
        actions.willPerformDestructiveOperation = { [weak self] plan in
            guard let self else { return false }
            if let onWillPerformDestructiveOperation {
                return await onWillPerformDestructiveOperation(plan)
            }
            return await prepareForRelease()
        }
    }

    func prepareProjectDeletion() async -> Bool {
        // Publication handoffs are resolved separately, without changing selection during a staged deletion.
        guard deferredDocuments.isEmpty else { return false }
        while let doc = document, !doc.isDeletedElsewhere, doc.isDirty || doc.hasConflict || doc.isWriting {
            guard await doc.save() else {
                if let error = document?.saveError { actions.error = error }
                bringToFront()
                return false
            }
        }
        return true
    }

    enum DiscardOffer: Equatable, Sendable { case discarded, keptEditing, notOffered }

    /// Saves the document so its window, project access or the app can let go of it.
    /// With `offeringDiscard`, a conflict or a failing save asks the user whether to give up
    /// the edits instead of only refusing. Destructive file operations never offer it.
    func prepareForRelease(offeringDiscard: Bool = false) async -> Bool {
        if !(await saveAllForRelease()) {
            switch offeringDiscard ? await offerToDiscardAsync() : .notOffered {
            case .discarded:
                await resumePublishedDocuments()
            case .keptEditing:
                return false
            case .notOffered:
                if let error = document?.saveError { actions.error = error }
                bringToFront()
                return false
            }
        }
        guard deferredDocuments.isEmpty else {
            if let openError { actions.error = openError }
            return false
        }
        return true
    }

    private func saveAllForRelease() async -> Bool {
        while let doc = document, !doc.isDeletedElsewhere, doc.isDirty || doc.hasConflict || doc.isWriting {
            guard await doc.save() else { return false }
        }
        await resumePublishedDocuments()
        return true
    }

    func prepareWindowClose() async -> Bool {
        await prepareForRelease(offeringDiscard: true)
    }

    /// Stops alt text and image-to-markdown work when the window lets go of its document.
    func cancelImageWork() {
        altTextTask?.cancel()
        altTextTask = nil
        imageMarkdownTask?.cancel()
        imageMarkdownTask = nil
    }

    /// Synchronous coordinated release check, kept for Mac app termination (#161).
    func prepareTermination() -> Bool {
        if document?.isDeletedElsewhere == true { return true }
        if !saveSync() {
            switch offerToDiscard() {
            case .discarded:
                break
            case .keptEditing:
                return false
            case .notOffered:
                if let error = document?.saveError { actions.error = error }
                bringToFront()
                return false
            }
        }
        return true
    }

    /// Saves pending edits (waiting for in-flight writes) and removes folder watchers and
    /// page presenters, holding platform background time when `withBackgroundTime` is provided.
    func suspend() async {
        if let withBackgroundTime {
            await withBackgroundTime { [weak self] in
                await self?.performSuspend()
            }
        } else {
            await performSuspend()
        }
    }

    /// Re-attaches folder watchers and page presenters, rescans project folders, updates the
    /// search index, and checks the open page against the disk.
    func resume() async {
        let docs = document.map { [$0] } ?? []
        if let workspace {
            let moves = workspace.refreshLooseFiles()
            for move in moves where move.id == selectedLooseFile {
                if let selectedFile { itemMoved(from: selectedFile, to: move.to) }
            }
            reportWorkspaceError()
            await workspace.resume(documents: docs)
            workspaceScanned()
        } else {
            for doc in docs {
                doc.resumePresenter()
                await doc.checkDisk()
            }
        }
    }

    private func performSuspend() async {
        let docs = document.map { [$0] } ?? []
        if let workspace {
            await workspace.suspend(documents: docs)
        } else {
            for doc in docs {
                await doc.flushForSuspension()
                doc.pausePresenter()
            }
        }
    }

    /// After the open document refused to close: true once its edits were discarded. Otherwise the
    /// refusal stands, and a refusal that wasn't offered for discarding is shown rather than silent.
    func resolveRefusedClose() async -> Bool {
        switch await offerToDiscardAsync() {
        case .discarded:
            return true
        case .keptEditing:
            break
        case .notOffered:
            if let error = document?.saveError { actions.error = error }
            bringToFront()
        }
        refusedSelections += 1
        return false
    }

    /// Asks about discarding the open document's unsaved edits, supporting async SwiftUI alerts
    /// as well as synchronous Mac modal alerts.
    func offerToDiscardAsync() async -> DiscardOffer {
        guard confirmDiscardAsync != nil || confirmDiscardLossAsync != nil else {
            return offerToDiscard()
        }
        guard let document, let refusal = document.releaseRefusal else { return .notOffered }
        let expectedDocument = document
        let expectedTransition = transitionGeneration
        let name = document.url.lastPathComponent
        bringToFront()
        guard let shouldDiscard = await askDiscardDecision(refusal: refusal, name: name),
            self.document === expectedDocument, transitionGeneration == expectedTransition
        else {
            return .keptEditing
        }
        guard shouldDiscard else { return .keptEditing }
        if expectedDocument.discardEdits() == .versionNotKept {
            let allowLoss = await askDiscardLossDecision(name: name)
            guard self.document === expectedDocument, transitionGeneration == expectedTransition, allowLoss else {
                return .keptEditing
            }
            expectedDocument.discardEdits(requiringKeptVersion: false)
        }
        releaseDiscardedDocument()
        return .discarded
    }

    private func askDiscardDecision(refusal: ReleaseRefusal, name: String) async -> Bool? {
        if let confirmDiscardAsync {
            return await confirmDiscardAsync(refusal, name)
        }
        return confirmDiscard?(refusal, name)
    }

    private func askDiscardLossDecision(name: String) async -> Bool {
        if let confirmDiscardLossAsync {
            return await confirmDiscardLossAsync(name)
        }
        return confirmDiscardLoss?(name) ?? false
    }

    /// Asks about discarding the open document's unsaved edits, once it has refused to be released.
    /// A pending move or trash holding the file is not offered: recovery settles that, and
    /// discarding here would not.
    func offerToDiscard() -> DiscardOffer {
        guard let document, let refusal = document.releaseRefusal else { return .notOffered }
        let name = document.url.lastPathComponent
        bringToFront()
        guard let confirmDiscard else { return .notOffered }
        guard confirmDiscard(refusal, name) else { return .keptEditing }
        if document.discardEdits() == .versionNotKept {
            guard confirmDiscardLoss?(name) == true else { return .keptEditing }
            document.discardEdits(requiringKeptVersion: false)
        }
        releaseDiscardedDocument()
        return .discarded
    }

    func retryRecovery() async {
        workspace?.reconcileLifecycleOperations()
        actions.error = workspace?.lastError
        await save()
    }

    func deferPublishedDocument(_ created: PublishedDocument) {
        guard receivedPublications.insert(created.id).inserted else { return }
        deferredDocuments.append(DeferredDocument(url: created.url, publication: created))
    }

    func resumePublishedDocuments() async {
        var failures: [CreatedDocumentOpenError] = []
        defer {
            if failures.count == 1 {
                actions.error = failures.first
            } else if !failures.isEmpty {
                actions.error = CreatedDocumentsOpenError(failures: failures)
            }
        }
        while let pending = deferredDocuments.first {
            do {
                guard try pending.publication.matchesPublishedItem(at: pending.url) else {
                    throw CreatedDocumentOpenError(url: pending.url)
                }
                guard
                    await select(
                        pending.url, initialEditorMode: pending.publication.editorCaretUTF16 == nil ? nil : .raw),
                    selectedFile?.standardizedFileURL == pending.url.standardizedFileURL
                else { return }
                deferredDocuments.removeFirst()
                if let caret = pending.publication.editorCaretUTF16 {
                    editor.revealWhenReady(NSRange(location: caret, length: 0), in: pending.url)
                }
            } catch {
                // Missing/replaced publications are terminal handoff failures, not dirty buffers.
                // Drain them without opening replacements, while leaving retryable handoffs queued.
                if error is CreatedDocumentOpenError || Self.isMissingPublishedFile(error) {
                    deferredDocuments.removeFirst()
                    failures.append(CreatedDocumentOpenError(url: pending.url))
                    continue
                }
                openError = error
                return
            }
        }
    }

    private static func isMissingPublishedFile(_ error: any Error) -> Bool {
        if let error = error as? POSIXError { return error.code == .ENOENT || error.code == .ENOTDIR }
        guard let error = error as? CocoaError else { return false }
        return error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile
    }

    func moveDeferredDocuments(from: URL, to: URL) {
        let fromPath = from.standardizedFileURL.path(percentEncoded: false)
        let prefix = fromPath.hasSuffix("/") ? fromPath : fromPath + "/"
        for index in deferredDocuments.indices {
            let path = deferredDocuments[index].url.standardizedFileURL.path(percentEncoded: false)
            if path == fromPath {
                deferredDocuments[index].url = to
            } else if path.hasPrefix(prefix) {
                deferredDocuments[index].url = to.appending(path: String(path.dropFirst(prefix.count)))
            }
        }
    }
}
