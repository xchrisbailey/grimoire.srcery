import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite(.mainActorGate) struct OpenDocumentConflictVersionsTests {
    @Test func openKeepsUnresolvedConflictVersionsWithoutResolving() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "current on disk")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions", directoryHint: .isDirectory))
        let conflictStore = InMemoryConflictVersionStore()
        let phoneVersion = FileConflictVersion(
            id: "v1",
            text: "from phone",
            modificationDate: Date(timeIntervalSince1970: 1_770_000_100),
            savingComputerName: "Chris's iPhone"
        )
        let ipadVersion = FileConflictVersion(
            id: "v2",
            text: "from ipad",
            modificationDate: Date(timeIntervalSince1970: 1_770_000_200),
            savingComputerName: "Chris's iPad"
        )
        await conflictStore.setVersions([phoneVersion, ipadVersion], for: file)

        let document = try await OpenDocument.open(
            url: file,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore
        )
        defer { document.discard() }

        #expect(document.conflict == nil)
        #expect(document.conflictVersions == [phoneVersion, ipadVersion])
        #expect(document.hasConflict)
        #expect(await conflictStore.resolvedCalls(for: file).isEmpty)

        let kept = versions.versions(of: file)
        #expect(kept.map(\.reason) == [.conflict, .conflict])
        #expect(Set(kept.compactMap { versions.text(of: $0, for: file) }) == ["from phone", "from ipad"])

        document.text = "local edit"
        #expect(await !document.save())
        #expect(try String(contentsOf: file, encoding: .utf8) == "current on disk")
        #expect(await !document.close())
        guard case .conflict = document.releaseRefusal else {
            Issue.record("Expected .conflict releaseRefusal, got \(String(describing: document.releaseRefusal))")
            return
        }
    }

    @Test func reopenAfterQuitMidChoiceRestoresConflictBannerWithoutDuplicates() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "current on disk")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions", directoryHint: .isDirectory))
        let conflictStore = InMemoryConflictVersionStore()
        let phoneVersion = FileConflictVersion(id: "v1", text: "from phone", savingComputerName: "Chris's iPhone")
        let ipadVersion = FileConflictVersion(id: "v2", text: "from ipad", savingComputerName: "Chris's iPad")
        await conflictStore.setVersions([phoneVersion, ipadVersion], for: file)

        let firstOpen = try await OpenDocument.open(
            url: file,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore
        )
        firstOpen.discard()

        let reopened = try await OpenDocument.open(
            url: file,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore
        )
        defer { reopened.discard() }

        #expect(reopened.conflictVersions == [phoneVersion, ipadVersion])
        #expect(versions.versions(of: file).count == 2)
        #expect(await conflictStore.resolvedCalls(for: file).isEmpty)
    }

    @Test func resumeDetectsNewlyArrivedConflictVersionsAndKeepsThemBeforeReload() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["alpha.md": "initial"])
        defer { workspace.deactivate() }

        let alpha = scratch.url.appending(path: "notes/alpha.md")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions", directoryHint: .isDirectory))
        let conflictStore = InMemoryConflictVersionStore()
        let document = try await OpenDocument.open(
            url: alpha,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore
        )
        defer { document.discard() }
        workspace.register(document)

        await workspace.suspend()
        try await Task.detached {
            try FileCoordination.writeSync(Data("reloaded from disk".utf8), to: alpha)
        }.value
        let phoneVersion = FileConflictVersion(id: "v1", text: "device 1", savingComputerName: "iPhone")
        let macVersion = FileConflictVersion(id: "v2", text: "device 2", savingComputerName: "Mac")
        await conflictStore.setVersions([phoneVersion, macVersion], for: alpha)

        await workspace.resume()

        #expect(document.text == "reloaded from disk")
        #expect(document.conflict == nil)
        #expect(document.conflictVersions == [phoneVersion, macVersion])
        #expect(await conflictStore.resolvedCalls(for: alpha).isEmpty)

        let kept = versions.versions(of: alpha)
        #expect(kept.map(\.reason) == [.externalChange, .conflict, .conflict])
        let keptPairs = kept.map { ($0.reason, versions.text(of: $0, for: alpha)) }
        #expect(keptPairs.contains { $0.0 == .conflict && $0.1 == "device 1" })
        #expect(keptPairs.contains { $0.0 == .conflict && $0.1 == "device 2" })
        #expect(keptPairs.contains { $0.0 == .externalChange && $0.1 == "initial" })

        await document.checkDisk()
        #expect(versions.versions(of: alpha).count == 3)
    }

    @Test func checkDiskRetainsConflictVersionsAlongsideOrdinaryDiskConflict() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions", directoryHint: .isDirectory))
        let conflictStore = InMemoryConflictVersionStore()
        let document = try await OpenDocument.open(
            url: file,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore
        )
        defer { document.discard() }

        document.text = "local edit"
        try scratch.file("page.md", "disk edit")
        let phoneVersion = FileConflictVersion(id: "v1", text: "icloud phone", savingComputerName: "iPhone")
        let ipadVersion = FileConflictVersion(id: "v2", text: "icloud ipad", savingComputerName: "iPad")
        await conflictStore.setVersions([phoneVersion, ipadVersion], for: file)

        await document.checkDisk()

        #expect(document.conflict == "disk edit")
        #expect(document.conflictVersions == [phoneVersion, ipadVersion])
        #expect(document.hasConflict)
        #expect(await conflictStore.resolvedCalls(for: file).isEmpty)

        let kept = versions.versions(of: file)
        #expect(kept.map(\.reason) == [.conflict, .conflict])
        #expect(Set(kept.compactMap { versions.text(of: $0, for: file) }) == ["icloud phone", "icloud ipad"])
    }
}

@MainActor @Suite(.mainActorGate) struct OpenDocumentConflictResolutionTests {
    @Test func keepMineWritesToDiskAndMarksVersionsResolvedOnlyAfterWriteSucceeds() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions", directoryHint: .isDirectory))
        let conflictStore = InMemoryConflictVersionStore()
        let phoneVersion = FileConflictVersion(id: "v1", text: "phone text", savingComputerName: "iPhone")
        let ipadVersion = FileConflictVersion(id: "v2", text: "ipad text", savingComputerName: "iPad")
        await conflictStore.setVersions([phoneVersion, ipadVersion], for: file)

        var shouldFailWrite = true
        let document = try await OpenDocument.open(
            url: file,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore,
            authorizeWrite: { _ in
                if shouldFailWrite { throw CocoaError(.fileWriteNoPermission) }
            }
        )
        defer { document.discard() }

        document.text = "mine wins"
        #expect(await !document.keepMine())
        #expect(document.saveError != nil)
        #expect(document.conflictVersions == [phoneVersion, ipadVersion])
        #expect(await conflictStore.resolvedCalls(for: file).isEmpty)
        #expect(try String(contentsOf: file, encoding: .utf8) == "initial")

        shouldFailWrite = false
        #expect(await document.keepMine())
        #expect(document.saveError == nil)
        #expect(!document.hasConflict)
        #expect(document.conflictVersions.isEmpty)
        #expect(!document.isDirty)
        #expect(try String(contentsOf: file, encoding: .utf8) == "mine wins")
        #expect(await conflictStore.resolvedCalls(for: file) == [Set(["v1", "v2"])])
        #expect(await conflictStore.currentVersions(for: file).isEmpty)
    }

    @Test func loadConflictVersionKeepsEditorAndDiskVersionsFirstAndResolvesOnlyAfterWriteSucceeds() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions", directoryHint: .isDirectory))
        let conflictStore = InMemoryConflictVersionStore()

        var shouldFailWrite = true
        let document = try await OpenDocument.open(
            url: file,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore,
            authorizeWrite: { _ in
                if shouldFailWrite { throw CocoaError(.fileWriteNoPermission) }
            }
        )
        defer { document.discard() }

        document.text = "my unsaved edits"
        try scratch.file("page.md", "disk edit")
        let phoneVersion = FileConflictVersion(id: "v1", text: "from phone", savingComputerName: "iPhone")
        let ipadVersion = FileConflictVersion(id: "v2", text: "from ipad", savingComputerName: "iPad")
        await conflictStore.setVersions([phoneVersion, ipadVersion], for: file)
        await document.checkDisk()

        #expect(await !document.loadConflictVersion(phoneVersion))
        #expect(document.saveError != nil)
        #expect(document.text == "my unsaved edits")
        #expect(document.conflict == "disk edit")
        #expect(document.conflictVersions == [phoneVersion, ipadVersion])
        #expect(await conflictStore.resolvedCalls(for: file).isEmpty)
        #expect(try String(contentsOf: file, encoding: .utf8) == "disk edit")

        shouldFailWrite = false
        #expect(await document.loadConflictVersion(phoneVersion))
        #expect(document.saveError == nil)
        #expect(document.text == "from phone")
        #expect(document.savedText == "from phone")
        #expect(!document.isDirty)
        #expect(!document.hasConflict)
        #expect(try String(contentsOf: file, encoding: .utf8) == "from phone")
        #expect(await conflictStore.resolvedCalls(for: file) == [Set(["v1", "v2"])])

        let keptTexts = Set(versions.versions(of: file).compactMap { versions.text(of: $0, for: file) })
        #expect(keptTexts.isSuperset(of: ["from phone", "from ipad", "my unsaved edits", "disk edit"]))
    }

    @Test func loadCurrentDiskResolvesOrdinaryConflictAndConflictVersionsTogether() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions", directoryHint: .isDirectory))
        let conflictStore = InMemoryConflictVersionStore()
        let document = try await OpenDocument.open(
            url: file,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore
        )
        defer { document.discard() }

        document.text = "my unsaved edits"
        try scratch.file("page.md", "disk edit")
        let phoneVersion = FileConflictVersion(id: "v1", text: "from phone", savingComputerName: "iPhone")
        await conflictStore.setVersions([phoneVersion], for: file)
        await document.checkDisk()

        #expect(await document.loadCurrentDisk())
        #expect(document.text == "disk edit")
        #expect(document.savedText == "disk edit")
        #expect(!document.isDirty)
        #expect(!document.hasConflict)
        #expect(await conflictStore.resolvedCalls(for: file) == [Set(["v1"])])

        let keptTexts = Set(versions.versions(of: file).compactMap { versions.text(of: $0, for: file) })
        #expect(keptTexts == ["from phone", "my unsaved edits"])
    }

    @Test func newConflictVersionArrivingDuringResolutionIsNotDropped() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions", directoryHint: .isDirectory))
        let conflictStore = InMemoryConflictVersionStore()
        let firstVersion = FileConflictVersion(id: "v1", text: "first remote", savingComputerName: "iPhone")
        await conflictStore.setVersions([firstVersion], for: file)

        let document = try await OpenDocument.open(
            url: file,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore
        )
        defer { document.discard() }

        let arrivingVersion = FileConflictVersion(id: "v2", text: "arrived mid-choice", savingComputerName: "iPad")
        await conflictStore.setArriveDuringResolve([arrivingVersion])

        document.text = "mine"
        #expect(await document.keepMine())
        #expect(document.conflictVersions == [arrivingVersion])
        #expect(document.hasConflict)
        #expect(await conflictStore.resolvedCalls(for: file) == [Set(["v1"])])
        let keptTexts = Set(versions.versions(of: file).compactMap { versions.text(of: $0, for: file) })
        #expect(keptTexts.isSuperset(of: ["first remote", "arrived mid-choice"]))
    }

    @Test func resolveFailureLeavesConflictVersionsActiveAndSurfacesError() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "initial")
        let versions = VersionStore(folder: scratch.url.appending(path: "Versions", directoryHint: .isDirectory))
        let conflictStore = InMemoryConflictVersionStore()
        let phoneVersion = FileConflictVersion(id: "v1", text: "remote", savingComputerName: "iPhone")
        await conflictStore.setVersions([phoneVersion], for: file)
        await conflictStore.setResolveError(CocoaError(.fileWriteNoPermission))

        let document = try await OpenDocument.open(
            url: file,
            autosaveDelay: .seconds(60),
            versions: versions,
            conflictVersionStore: conflictStore
        )
        defer { document.discard() }

        document.text = "mine"
        #expect(await !document.keepMine())
        #expect(document.saveError != nil)
        #expect(document.conflictVersions == [phoneVersion])
        #expect(document.hasConflict)
    }

    @Test func fileVersionConflictStoreReadsRealFileWithoutBlocking() async throws {
        let scratch = try Scratch()
        let file = try scratch.file("page.md", "clean")
        let store = FileVersionConflictStore()
        let versions = await store.unresolvedVersions(of: file)
        #expect(versions.isEmpty)
        try await store.resolve([], of: file, filePresenter: nil)
    }
}

actor InMemoryConflictVersionStore: ConflictVersionStore {
    private var storage: [String: [FileConflictVersion]] = [:]
    private var resolvedLog: [String: [Set<String>]] = [:]
    private var resolveError: (any Error)?
    private var arriveDuringResolve: [FileConflictVersion] = []

    func setVersions(_ versions: [FileConflictVersion], for url: URL) {
        storage[key(for: url)] = versions
    }

    func setResolveError(_ error: (any Error)?) {
        resolveError = error
    }

    func setArriveDuringResolve(_ versions: [FileConflictVersion]) {
        arriveDuringResolve = versions
    }

    func resolvedCalls(for url: URL) -> [Set<String>] {
        resolvedLog[key(for: url)] ?? []
    }

    func currentVersions(for url: URL) -> [FileConflictVersion] {
        storage[key(for: url)] ?? []
    }

    func unresolvedVersions(of url: URL) async -> [FileConflictVersion] {
        storage[key(for: url)] ?? []
    }

    func resolve(
        _ versionIDs: Set<String>, of url: URL, filePresenter: (any NSFilePresenter & Sendable)?
    ) async throws {
        let pathKey = key(for: url)
        resolvedLog[pathKey, default: []].append(versionIDs)
        if let resolveError {
            throw resolveError
        }
        var remaining = (storage[pathKey] ?? []).filter { !versionIDs.contains($0.id) }
        if !arriveDuringResolve.isEmpty {
            remaining.append(contentsOf: arriveDuringResolve)
            arriveDuringResolve = []
        }
        storage[pathKey] = remaining
    }

    private func key(for url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
    }
}
