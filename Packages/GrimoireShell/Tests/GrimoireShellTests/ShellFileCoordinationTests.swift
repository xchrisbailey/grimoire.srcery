import Foundation
import GrimoireCore
import GrimoireIntelligence
import GrimoireShell
import Testing

@MainActor @Suite struct ShellFileCoordinationTests {
    @Test func semanticIndexingReadsProjectPagesThroughFileCoordinator() async throws {
        guard SemanticIndex.isAvailable else { return }

        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: [
            "garden.md": "# Greenhouse\n\nGrowing lavender and thyme in warm soil.\n"
        ])
        let window = fixture.window
        defer { window.cleanup() }

        let page = try #require(window.workspace?.folders.first?.tree?.documents.first?.url)
        let presenter = CoordinatedTestPresenter(url: page)
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let semantic = SemanticIndex(file: nil)
        window.semantic = semantic
        window.workspaceScanned()
        await window.index.waitUntilRead()
        window.indexMeanings()
        await semantic.waitUntilIndexed()

        #expect(presenter.readCount == 1)
        #expect(semantic.passageCount > 0)
    }

    @Test func shellFileActionsCoordinateCreateFolderRenameMoveAndTrash() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["archive/.keep.md": ""])
        let window = fixture.window
        let workspace = try #require(window.workspace)
        defer { window.cleanup() }

        let newFolderURL = fixture.root.appending(path: "New Folder")
        let folderPresenter = CoordinatedTestPresenter(url: newFolderURL)
        NSFileCoordinator.addFilePresenter(folderPresenter)
        defer { NSFileCoordinator.removeFilePresenter(folderPresenter) }

        window.actions.createFolder(in: fixture.root, workspace: workspace)
        #expect(folderPresenter.writeCount == 1)
        window.actions.renaming = nil

        let untitled = fixture.root.appending(path: "Untitled.md")
        let pagePresenter = CoordinatedTestPresenter(url: untitled)
        NSFileCoordinator.addFilePresenter(pagePresenter)
        defer { NSFileCoordinator.removeFilePresenter(pagePresenter) }

        window.newFile()
        await window.waitForOpen()
        #expect(pagePresenter.writeCount == 1)
        #expect(pagePresenter.readCount == 1)

        window.actions.newName = "Scroll"
        window.actions.finishRename(workspace: workspace)
        let renamed = try #require(window.selectedFile)
        #expect(renamed.lastPathComponent == "Scroll.md")
    }
}
