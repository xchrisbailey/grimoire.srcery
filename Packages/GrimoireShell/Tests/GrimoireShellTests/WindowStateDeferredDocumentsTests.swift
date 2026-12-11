import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor @Suite struct WindowStateDeferredDocumentsTests {
    /// A published document waiting to open follows a folder that moves, including when the
    /// source is a directory URL whose path already ends in a slash.
    @Test func movingADirectoryRemapsDeferredDocumentsUnderIt() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["chapters/keep.md": "keep"])
        let window = fixture.window
        defer { window.cleanup() }

        let chapters = fixture.root.appending(path: "chapters", directoryHint: .isDirectory)
        #expect(chapters.path(percentEncoded: false).hasSuffix("/"))
        let workspace = try #require(window.workspace)
        let plan = try workspace.prepareDocument(in: chapters, filenamePattern: "Untitled")
        guard case .published(let published) = workspace.createDocument(plan, naming: .generated) else {
            Issue.record("Expected the document to publish")
            return
        }
        window.deferPublishedDocument(published)

        let moved = fixture.root.appending(path: "renamed", directoryHint: .isDirectory)
        window.moveDeferredDocuments(from: chapters, to: moved)

        let deferred = try #require(window.deferredDocuments.first)
        #expect(deferred.url.standardizedFileURL == moved.appending(path: published.url.lastPathComponent))
    }
}
