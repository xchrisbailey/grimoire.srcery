import Foundation

struct WeakDocument {
    weak var value: OpenDocument?
}

extension Workspace {
    /// Tracks an open page weakly so `suspend()` saves and pauses its presenter and `resume()`
    /// re-attaches it and checks it against disk.
    public func register(_ document: OpenDocument) {
        pruneTrackedDocuments()
        trackedDocuments[ObjectIdentifier(document)] = WeakDocument(value: document)
        if isSuspended, desiredSuspended {
            document.pausePresenter()
        }
    }

    /// Stops tracking `document` for suspension and resume.
    public func unregister(_ document: OpenDocument) {
        trackedDocuments.removeValue(forKey: ObjectIdentifier(document))
        pruneTrackedDocuments()
    }

    /// Saves pending edits and waits for in-flight writes, then removes every folder watcher
    /// and page presenter.
    public func suspend(documents: [OpenDocument] = []) async {
        for doc in documents { register(doc) }
        desiredSuspended = true
        let generation = suspensionGeneration
        let previous = lifecycleTask
        lifecycleTaskID &+= 1
        let taskID = lifecycleTaskID
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, self.isActive, self.desiredSuspended, self.suspensionGeneration == generation else {
                return
            }
            await self.performSuspend(generation: generation)
        }
        lifecycleTask = task
        await task.value
        if lifecycleTaskID == taskID { lifecycleTask = nil }
    }

    /// Re-adds folder watchers and page presenters, rescans every folder, and checks open
    /// pages against the disk.
    public func resume(documents: [OpenDocument] = []) async {
        desiredSuspended = false
        for doc in documents { register(doc) }
        let generation = suspensionGeneration
        let previous = lifecycleTask
        lifecycleTaskID &+= 1
        let taskID = lifecycleTaskID
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, self.isActive, !self.desiredSuspended, self.suspensionGeneration == generation else {
                return
            }
            await self.performResume(generation: generation)
        }
        lifecycleTask = task
        await task.value
        if lifecycleTaskID == taskID { lifecycleTask = nil }
    }

    private func performSuspend(generation: UInt64) async {
        for doc in activeTrackedDocuments() {
            await doc.flushForSuspension()
            guard isActive, desiredSuspended, suspensionGeneration == generation else { return }
        }
        guard isActive, desiredSuspended, suspensionGeneration == generation else { return }
        isSuspended = true
        for task in scans.values { task.cancel() }
        scans.removeAll()
        for watcher in watchers.values { watcher.stop() }
        watchers.removeAll()
        for doc in activeTrackedDocuments() {
            doc.pausePresenter()
        }
    }

    private func performResume(generation: UInt64) async {
        guard isActive, !desiredSuspended, suspensionGeneration == generation else { return }
        isSuspended = false
        sync()
        for folder in folders {
            if let url = folder.url, watchers[folder.id] == nil {
                startWatching(folder.id, url: url)
            }
        }
        let docs = activeTrackedDocuments()
        for doc in docs {
            doc.resumePresenter()
        }
        refreshLooseFiles()
        refreshAll()
        for task in Array(scans.values) {
            await task.value
            guard isActive, !desiredSuspended, suspensionGeneration == generation else { return }
        }
        for doc in docs {
            guard isActive, !desiredSuspended, suspensionGeneration == generation else { return }
            await doc.checkDisk()
        }
    }

    private func activeTrackedDocuments() -> [OpenDocument] {
        pruneTrackedDocuments()
        return trackedDocuments.values.compactMap(\.value)
    }

    private func pruneTrackedDocuments() {
        trackedDocuments = trackedDocuments.filter { $0.value.value != nil }
    }
}
