import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite(.mainActorGate) struct WorkspaceEvictionTests {
    @Test func scannerKeepsUndownloadedDocumentsAndRecordsDownloadStatus() throws {
        let scratch = try Scratch()
        let local = try scratch.file("local.md", "local")
        let cloud = try scratch.file("cloud.md", "dataless")
        try scratch.file(".placeholder.md.icloud", "")
        try scratch.file("..hidden.md.icloud", "")
        let scanner = FileScanner(isURLDownloaded: { url in
            url.standardizedFileURL != cloud.standardizedFileURL
        })

        let tree = scanner.scan(scratch.url)
        #expect(tree.documents.map(\.name) == ["cloud.md", "local.md", "placeholder.md"])
        let cloudNode = try #require(tree.node(at: cloud))
        let localNode = try #require(tree.node(at: local))
        let placeholderNode = try #require(tree.node(at: scratch.url.appending(path: "placeholder.md")))
        #expect(!cloudNode.isDownloaded)
        #expect(localNode.isDownloaded)
        #expect(!placeholderNode.isDownloaded)
    }

    @Test func transientDisappearanceDuringEvictionRescanKeepsPageAndOpenDocumentIntact() async throws {
        let scratch = try Scratch()
        let root = try scratch.folder("notes")
        let alpha = try scratch.file("notes/alpha.md", "v1")
        try scratch.file("notes/beta.md", "v2")
        let library = ProjectLibrary(store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")))
        let project = try library.createProject(named: "Notes")
        let rootRecord = try library.bindFolder(root, to: project.id)

        let lock = NSLock()
        nonisolated(unsafe) var downloaded = true
        let scanner = FileScanner(isURLDownloaded: { url in
            if url.standardizedFileURL == alpha.standardizedFileURL {
                return lock.withLock { downloaded }
            }
            return true
        })
        let workspace = Workspace(projectID: project.id, library: library, scanner: scanner)
        workspace.evictionRescanGracePeriod = .milliseconds(150)
        workspace.activate()
        defer { workspace.deactivate() }
        try await until { workspace.folders.first?.status == .available }

        let document = try await OpenDocument.open(
            url: alpha,
            autosaveDelay: .seconds(60),
            isURLDownloaded: { url in
                if url.standardizedFileURL == alpha.standardizedFileURL {
                    return lock.withLock { downloaded }
                }
                return true
            })
        defer { document.discard() }
        document.evictionGracePeriod = .milliseconds(150)
        document.text = "local work"
        workspace.register(document)

        let baselineScans = workspace.scanCount

        // Simulate iOS 27.3 Remove Download briefly dropping alpha.md from the directory listing.
        try FileManager.default.removeItem(at: alpha)
        workspace.refresh(rootRecord.id)

        try await Task.sleep(for: .milliseconds(35))
        lock.withLock { downloaded = false }
        try Data().write(to: alpha)

        try await until { workspace.scanCount > baselineScans }
        let tree = try #require(workspace.folders.first?.tree)
        #expect(tree.documents.map(\.name) == ["alpha.md", "beta.md"])
        #expect(tree.node(at: alpha)?.isDownloaded == false)
        #expect(!document.isDeletedElsewhere)
        #expect(document.text == "local work")

        // Marking the page downloaded updates its FileNode immediately.
        #expect(workspace.markDownloaded(alpha))
        #expect(workspace.folders.first?.tree?.node(at: alpha)?.isDownloaded == true)
    }
}
