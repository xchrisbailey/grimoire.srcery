import Darwin
import Foundation

public struct LifecycleResult {
    /// The identity-verified original item's destination, including when final settings persistence fails.
    public let movedURL: URL?
    /// The pre-existing unconfigured cross-volume route. This is not an identity-verified handoff.
    public let legacyMovedURL: URL?
    public let error: (any Error)?

    init(movedURL: URL?, error: (any Error)?, legacyMovedURL: URL? = nil) {
        self.movedURL = movedURL
        self.legacyMovedURL = legacyMovedURL
        self.error = error
    }
}

extension Workspace {
    public var hasPendingLifecycleOperations: Bool { !(project?.pendingLifecycleOperations.isEmpty ?? true) }

    public var lifecycleRepairURLs: [URL] {
        (project?.pendingLifecycleOperations ?? []).flatMap { operation in
            // Last-known paths are only hints for manual repair in Finder, never reconciliation evidence.
            let references = operation.kind == .trash ? [operation.source] : [operation.source, operation.destination]
            return references.compactMap { reference in
                let root =
                    folders.first { $0.id == reference.rootID }?.url
                    ?? project?.root(reference.rootID)?.lastKnownURL
                return root.map { reference.url(in: $0) }
            }
        }
    }

    public func rename(_ url: URL, to name: String, filePresenter: (any NSFilePresenter)? = nil) -> LifecycleResult {
        do {
            let destination = try FileOperations.renameDestination(url, to: name)
            return relocate(url, to: destination, filePresenter: filePresenter) {
                try lifecycleOperations.performRename(url, to: name, filePresenter: filePresenter)
            }
        } catch { return LifecycleResult(movedURL: nil, error: error) }
    }

    public func move(_ url: URL, into folder: URL, filePresenter: (any NSFilePresenter)? = nil) -> LifecycleResult {
        relocate(url, to: folder.appending(path: url.lastPathComponent), filePresenter: filePresenter) {
            try lifecycleOperations.performMove(url, into: folder, filePresenter: filePresenter)
        }
    }

    private func relocate(
        _ source: URL, to destination: URL, filePresenter: (any NSFilePresenter)?, perform: () throws -> URL
    ) -> LifecycleResult {
        let presenter = filePresenter ?? OpenDocument.activePresenter(forOrInside: source)
        return FileCoordination.withScopedMovePresenter(presenter) {
            relocateScoped(source, to: destination, perform: perform)
        }
    }

    private func relocateScoped(_ source: URL, to destination: URL, perform: () throws -> URL) -> LifecycleResult {
        var moved: URL?
        var pending: PendingLifecycleOperation?
        do {
            sync()
            try validateActiveTemplateOwners()
            try requireNoPendingLifecycle(at: source)
            try requireNoPendingLifecycle(at: destination)
            if source.standardizedFileURL == destination.standardizedFileURL {
                _ = try LifecycleIdentity(source)
                return LifecycleResult(movedURL: source, error: nil)
            }
            let preparation = try prepareRelocation(source, to: destination)
            if preparation.isLegacy {
                let legacy = try perform()
                library.relocateFoldersIfNeeded(from: source, to: legacy)
                refreshAll()
                return LifecycleResult(movedURL: nil, error: nil, legacyMovedURL: legacy)
            }
            let operation = preparation.operation
            pending = operation
            if let operation {
                try library.update(projectID, caseSensitiveNames: lifecycleOperations.caseSensitiveNames) {
                    $0.pendingLifecycleOperations.append(operation)
                }
            }
            try runRelocation(preparation: preparation, moved: &moved, perform: perform)
            guard try preparation.observation.completed(caseSensitiveNames: lifecycleOperations.caseSensitiveNames)
            else {
                throw LifecycleError.pendingRepair
            }
            moved = preparation.observation.destination
            if let operation { try finishRelocation(operation, completed: true) }
            if let moved { library.relocateFoldersIfNeeded(from: source, to: moved) }
            refreshAll()
            return LifecycleResult(movedURL: moved, error: nil)
        } catch {
            return relocationFailure(moved: moved, pending: pending, error: error)
        }
    }

    private func runRelocation(
        preparation: LifecyclePreparation,
        moved: inout URL?,
        perform: () throws -> URL
    ) throws {
        do {
            guard try !preparation.observation.completed(caseSensitiveNames: lifecycleOperations.caseSensitiveNames)
            else { throw LifecycleError.pendingRepair }
            _ = try perform()
        } catch {
            // Even a failed filesystem call can leave an uncertain outcome. Inspect identities,
            // never reverse or replay it; failed cleanup persistence must retain the intent.
            if (try? preparation.observation.completed(caseSensitiveNames: lifecycleOperations.caseSensitiveNames))
                == true
            {
                moved = preparation.observation.destination
            }
            reconcileLifecycleOperations()
            throw error
        }
    }

    private func relocationFailure(moved: URL?, pending: PendingLifecycleOperation?, error: any Error)
        -> LifecycleResult
    {
        refreshAll()
        if let pending, project?.pendingLifecycleOperations.contains(pending) == true {
            return LifecycleResult(
                movedURL: moved,
                error: LifecycleRecoveryError(operation: pending, moved: moved != nil, cause: error))
        }
        return LifecycleResult(movedURL: moved, error: error)
    }

    private func prepareRelocation(_ source: URL, to destination: URL) throws -> LifecyclePreparation {
        guard let project, let from = try lifecycleReference(for: source, isItem: true),
            let parent = try lifecycleReference(for: destination.deletingLastPathComponent()),
            !from.relativePath.isEmpty
        else { throw LifecycleError.unsupportedBoundary }
        let to = Self.destinationReference(parent: parent, name: destination.lastPathComponent)
        try requireMovableSubtree(source)
        try requireVacantDestination(destination, moving: source)
        var observation = try LifecycleObservation(
            source: source, destination: destination, roots: [rootURL(from.rootID), rootURL(to.rootID)])
        let candidates = try sourceProjectionCandidates(
            for: project.templateAssignments, source: source, from: from, identity: observation.itemIdentity)
        let (before, after) = try relocatedAssignments(
            project.templateAssignments, coordinates: [from] + candidates.map(\.source), to: to,
            source: source, destination: destination)
        let remaining = project.templateAssignments.filter { !before.contains($0) }
        try validateDestinationChoices(remaining, destination: destination)
        let projections = candidates.filter { $0.affects(before) }
        try observation.recordSourceProjections(
            projections,
            roots: Dictionary(
                uniqueKeysWithValues: projections.map { ($0.source.rootID, try rootURL($0.source.rootID)) }))
        if try !lifecycleOperations.isSameVolume(source, destination.deletingLastPathComponent())
            || observation.itemIdentity.device != observation.destinationParentIdentity.device
        {
            try requireLegacyRoute(
                source: source, destination: destination,
                distinctRoots: from.rootID != to.rootID
                    && observation.roots[0].identity != observation.roots[1].identity,
                hasConfiguration: !before.isEmpty)
            return LifecyclePreparation(operation: nil, observation: observation, isLegacy: true)
        }
        // Nothing in settings changes, so a record could only strand the item behind a repair lock
        // if the final save failed. Integration builds stored such records; they still reconcile.
        if before.isEmpty {
            return LifecyclePreparation(operation: nil, observation: observation)
        }
        try FolderTemplateAssignment.validate(remaining + after)
        let operation = PendingLifecycleOperation(
            id: UUID(), projectID: projectID, source: from, destination: to,
            rootIdentity: observation.roots[0].identity, itemIdentity: observation.itemIdentity,
            sourceParentIdentity: observation.sourceParentIdentity,
            destinationParentIdentity: observation.destinationParentIdentity,
            before: before, after: after,
            destinationRootIdentity: from.rootID == to.rootID ? nil : observation.roots[1].identity,
            sourceProjections: projections.isEmpty ? nil : projections)
        try operation.validate(in: project)
        guard !project.pendingLifecycleOperations.contains(where: { $0.conflicts(with: operation) }) else {
            throw LifecycleError.pendingRepair
        }
        return LifecyclePreparation(operation: operation, observation: observation)
    }

    /// Without a managed copy there is no way to carry configuration across volumes,
    /// so refuse with advice instead of the generic boundary text. Admission runs first
    /// so a move that needs repair still reports repair, not the advice to change choices.
    private func requireLegacyRoute(
        source: URL, destination: URL, distinctRoots: Bool, hasConfiguration: Bool
    ) throws {
        guard distinctRoots else { throw LifecycleError.unsupportedBoundary }
        do {
            try requireLegacyAdmission(source: source, destination: destination)
        } catch LifecycleError.configurationProtected {
            throw LifecycleError.crossVolumeConfiguration
        }
        guard !hasConfiguration else { throw LifecycleError.crossVolumeConfiguration }
    }

    private func validateDestinationChoices(_ assignments: [FolderTemplateAssignment], destination: URL) throws {
        let caseSensitive = lifecycleOperations.caseSensitiveNames(destination.deletingLastPathComponent())
        for assignment in assignments {
            guard let ownerURL = url(for: assignment.owner) else { continue }
            if try LifecyclePath.destinationContains(ownerURL, destination: destination, caseSensitive: caseSensitive) {
                throw LifecycleError.conflict
            }
        }
    }

    private func requireMovableSubtree(_ source: URL) throws {
        // Physical root relocation and separately bound descendants belong to different tickets.
        for bound in templateRoots {
            guard let url = bound.url else { continue }
            if try LifecyclePath.reference(rootID: bound.id, root: source, url: url) != nil {
                throw LifecycleError.unsupportedBoundary
            }
        }
    }

    private func requireVacantDestination(_ destination: URL, moving source: URL) throws {
        let sameParent =
            try LifecycleIdentity(source.deletingLastPathComponent())
            == LifecycleIdentity(destination.deletingLastPathComponent())
        let caseAlias =
            try sameParent
            && LifecyclePath.namesEqual(
                source.lastPathComponent, destination.lastPathComponent,
                caseSensitive: lifecycleOperations.caseSensitiveNames(destination.deletingLastPathComponent()))
        var info = stat()
        guard lstat(destination.path(percentEncoded: false), &info) == 0 else {
            guard errno == ENOENT else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            return
        }
        // Only the original entry's case alias may already answer the prospective name.
        if caseAlias,
            try !LifecycleObservation.hasExactEntry(destination),
            let identity = try? LifecycleIdentity(destination), try identity == LifecycleIdentity(source),
            sameParent
        {
            return
        }
        throw FileOperationError.alreadyExists(destination.lastPathComponent)
    }

    static func destinationReference(parent: FileReference, name: String, suffix: String = "") -> FileReference {
        FileReference(
            rootID: parent.rootID,
            relativePath: ([parent.relativePath, name, suffix].filter { !$0.isEmpty }).joined(separator: "/"))
    }

    private func rootURL(_ id: UUID) throws -> URL {
        guard let root = templateRoots.first(where: { $0.id == id })?.url else { throw LifecycleError.pendingRepair }
        return root
    }

    /// `isItem` marks the moved item: a bound root's own folder can't be moved, and granting access won't help.
    func lifecycleReference(for url: URL, isItem: Bool = false) throws -> FileReference? {
        let roots = templateRoots
        for root in project?.roots ?? [] where !roots.contains(where: { $0.id == root.id }) {
            // Inaccessible bindings can deny an ambiguous boundary, never grant ownership
            // through their last-known paths or let an outer binding silently take over.
            let hint = (try? FolderBookmark.resolve(root.bookmark).url) ?? root.lastKnownURL
            if try LifecyclePath.overlaps(url, hint, caseSensitiveNames: lifecycleOperations.caseSensitiveNames) {
                // No record is involved: tell the user which binding to grant instead of asking for a repair.
                if let inside = try LifecyclePath.reference(rootID: root.id, root: hint, url: url) {
                    if isItem, inside.relativePath.isEmpty { throw LifecycleError.unsupportedBoundary }
                    throw LifecycleError.containingFolderUnavailable(root.displayName)
                }
                throw LifecycleError.pendingRepair
            }
        }
        var best: (reference: FileReference, depth: Int)?
        for folder in roots {
            guard let root = folder.url,
                let reference = try LifecyclePath.reference(rootID: folder.id, root: root, url: url)
            else { continue }
            let depth = try LifecyclePath.components(root).count
            if depth > (best?.depth ?? -1) { best = (reference, depth) }
        }
        return best?.reference
    }

    /// Runs after bound-root access is resolved. It only commits an observed outcome; it never moves files.
    public func reconcileLifecycleOperations() {
        lastError = nil
        for operation in project?.pendingLifecycleOperations ?? [] {
            do {
                try finishRelocation(operation, completed: observedCompletion(of: operation))
            } catch { lastError = LifecycleRecoveryError(operation: operation, moved: false, cause: error) }
        }
    }

    /// Authorizes atomic replacement only after relevant recovery evidence is durably retired.
    /// Does not reconcile unrelated intent or take ownership of the document.
    /// Foreign project intent denies the write until its owning workspace reconciles it.
    public func authorizeDocumentSave(at url: URL) throws {
        guard library.loadError == nil, let project else { throw LifecycleError.pendingRepair }
        try library.requireNoForeignPendingSave(
            at: url, requesting: projectID,
            accessibleRoots: folders.compactMap(\.url), caseSensitiveNames: lifecycleOperations.caseSensitiveNames)
        for operation in project.pendingLifecycleOperations {
            let relevant = try LifecyclePath.reserves(
                url, operation: operation, roots: reservationRoots(for: operation),
                caseSensitiveNames: lifecycleOperations.caseSensitiveNames)
            guard relevant else { continue }
            do {
                try finishRelocation(operation, completed: observedCompletion(of: operation))
            } catch {
                throw LifecycleRecoveryError(operation: operation, moved: false, cause: error)
            }
        }
        try requireNoPendingLifecycle(at: url)
    }

    private func observedCompletion(of operation: PendingLifecycleOperation) throws -> Bool {
        // A restarted trash has no durable destination receipt. Neither absence nor a
        // restored original proves its outcome; only scoped settings-only repair can retire it.
        guard operation.kind != .trash else { throw LifecycleError.pendingRepair }
        let roots = try Dictionary(uniqueKeysWithValues: operation.rootIdentities.keys.map { ($0, try rootURL($0)) })
        return try LifecycleObservation(operation: operation, roots: roots)
            .completed(caseSensitiveNames: lifecycleOperations.caseSensitiveNames)
    }

    private func finishRelocation(_ operation: PendingLifecycleOperation, completed: Bool) throws {
        try library.finishLifecycleOperation(operation, in: projectID, completed: completed)
    }

    func requireNoPendingLifecycle(at url: URL, excluding exempt: Set<UUID> = []) throws {
        try library.requireNoForeignPendingSave(
            at: url, requesting: projectID, accessibleRoots: folders.compactMap(\.url),
            caseSensitiveNames: lifecycleOperations.caseSensitiveNames)
        for operation in project?.pendingLifecycleOperations ?? [] where !exempt.contains(operation.id) {
            if try LifecyclePath.reserves(
                url, operation: operation, roots: reservationRoots(for: operation),
                caseSensitiveNames: lifecycleOperations.caseSensitiveNames)
            {
                throw LifecycleError.pendingRepair
            }
        }
    }

    private func reservationRoots(for operation: PendingLifecycleOperation) throws -> [UUID: URL] {
        try Dictionary(
            uniqueKeysWithValues: operation.rootIdentities.keys.map { id in
                guard
                    let root = self.url(for: FileReference(rootID: id, relativePath: ""))
                        ?? project?.root(id)?.lastKnownURL
                else { throw LifecycleError.pendingRepair }
                return (id, root)
            })
    }

    /// Out-of-scope destructive operations must not silently orphan project configuration.
    public func requireUnconfiguredLifecycleItem(_ url: URL) throws {
        try requireNoPendingLifecycle(at: url)
        for assignment in project?.templateAssignments ?? [] {
            let references =
                [assignment.owner]
                + {
                    if case .useSource(let source) = assignment.choice { return [source] }
                    return []
                }()
            for reference in references {
                guard let referenced = self.url(for: reference) else { continue }
                if FileReference(rootID: reference.rootID, rootURL: url, url: referenced) != nil {
                    throw LifecycleError.configurationProtected
                }
            }
        }
    }
}
