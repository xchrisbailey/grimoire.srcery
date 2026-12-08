import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor @Suite struct WindowStateConflictVersionsTests {
    @Test func selectOpensConflictVersionsKeepsThemInStoreAndBlocksCloseUntilResolved() async throws {
        let scratch = try Scratch()
        let fixture = try scratch.makeProject(files: ["one.md": "disk text", "two.md": "second"])
        let one = fixture.root.appending(path: "one.md")
        let two = fixture.root.appending(path: "two.md")
        let defaults = TestDefaults()
        let versions = VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory))
        let conflictStore = ShellConflictVersionStore()
        let phoneVersion = FileConflictVersion(id: "v1", text: "phone draft", savingComputerName: "iPhone")
        await conflictStore.setVersions([phoneVersion], for: one)

        let window = WindowState(
            library: fixture.library,
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: versions,
            conflictVersionStore: conflictStore
        )
        defer { window.cleanup() }
        #expect(await window.selectProject(fixture.project.id))
        try await until { window.workspace?.folders.first?.status == .available }

        #expect(await window.select(one))
        await window.waitForOpen()
        let document = try #require(window.document)

        #expect(document.conflictVersions == [phoneVersion])
        #expect(versions.versions(of: one).map(\.reason) == [.conflict])
        #expect(versions.versions(of: one).compactMap { versions.text(of: $0, for: one) } == ["phone draft"])
        #expect(!window.canCloseImmediately)

        // Trying to switch pages without resolving or discarding is refused as .conflict.
        var sawConflictRefusal = false
        window.confirmDiscardAsync = { refusal, name in
            if case .conflict = refusal, name == "one.md" {
                sawConflictRefusal = true
            }
            return false
        }
        #expect(await !window.select(two))
        #expect(sawConflictRefusal)
        #expect(await conflictStore.resolvedCalls(for: one).isEmpty)

        // Resolving via loadConflictVersion lets the window switch cleanly afterwards.
        #expect(await document.loadConflictVersion(phoneVersion))
        #expect(document.text == "phone draft")
        #expect(window.canCloseImmediately)
        #expect(await conflictStore.resolvedCalls(for: one) == [Set(["v1"])])
        #expect(await window.select(two))
        await window.waitForOpen()
        #expect(window.document?.url.standardizedFileURL == two.standardizedFileURL)
    }

    @Test func resumeDetectsNewlyArrivedConflictVersionsOnOpenDocument() async throws {
        let scratch = try Scratch()
        let fixture = try scratch.makeProject(files: ["one.md": "initial"])
        let one = fixture.root.appending(path: "one.md")
        let defaults = TestDefaults()
        let versions = VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory))
        let conflictStore = ShellConflictVersionStore()

        let window = WindowState(
            library: fixture.library,
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: versions,
            conflictVersionStore: conflictStore
        )
        defer { window.cleanup() }
        #expect(await window.selectProject(fixture.project.id))
        try await until { window.workspace?.folders.first?.status == .available }

        #expect(await window.select(one))
        await window.waitForOpen()
        let document = try #require(window.document)

        await window.suspend()
        let ipadVersion = FileConflictVersion(id: "v1", text: "from ipad", savingComputerName: "iPad")
        await conflictStore.setVersions([ipadVersion], for: one)

        await window.resume()

        #expect(document.conflictVersions == [ipadVersion])
        #expect(versions.versions(of: one).map(\.reason) == [.conflict])
        #expect(await conflictStore.resolvedCalls(for: one).isEmpty)
    }
}

private actor ShellConflictVersionStore: ConflictVersionStore {
    private var storage: [String: [FileConflictVersion]] = [:]
    private var resolvedLog: [String: [Set<String>]] = [:]

    func setVersions(_ versions: [FileConflictVersion], for url: URL) {
        storage[key(for: url)] = versions
    }

    func resolvedCalls(for url: URL) -> [Set<String>] {
        resolvedLog[key(for: url)] ?? []
    }

    func unresolvedVersions(of url: URL) async -> [FileConflictVersion] {
        storage[key(for: url)] ?? []
    }

    func resolve(
        _ versionIDs: Set<String>, of url: URL, filePresenter: (any NSFilePresenter & Sendable)?
    ) async throws {
        let pathKey = key(for: url)
        resolvedLog[pathKey, default: []].append(versionIDs)
        storage[pathKey] = (storage[pathKey] ?? []).filter { !versionIDs.contains($0.id) }
    }

    private func key(for url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
    }
}
