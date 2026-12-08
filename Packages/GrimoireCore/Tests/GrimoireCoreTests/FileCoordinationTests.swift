import Foundation
import Testing

@testable import GrimoireCore

@MainActor @Suite(.mainActorGate) struct FileCoordinationTests {
    @Test func creatingPagesAndFoldersCoordinatesThroughFileCoordinator() async throws {
        let scratch = try Scratch()
        let folder = try scratch.folder("notes")

        let folderPresenter = CoordinatedTestPresenter(url: folder.appending(path: "Chapters"))
        NSFileCoordinator.addFilePresenter(folderPresenter)
        defer { NSFileCoordinator.removeFilePresenter(folderPresenter) }

        let createdFolder = try FileOperations.createFolder(in: folder, named: "Chapters")
        #expect(createdFolder.lastPathComponent == "Chapters")
        #expect(folderPresenter.writeCount == 1)

        let pageURL = createdFolder.appending(path: "Draft.md")
        let pagePresenter = CoordinatedTestPresenter(url: pageURL)
        NSFileCoordinator.addFilePresenter(pagePresenter)
        defer { NSFileCoordinator.removeFilePresenter(pagePresenter) }

        let createdPage = try FileOperations.createDocument(in: createdFolder, named: "Draft")
        #expect(createdPage == pageURL)
        #expect(pagePresenter.writeCount == 1)
    }

    @Test func renameMoveAndTrashCoordinateThroughFileCoordinator() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["alpha.md": "ink"])
        defer { workspace.deactivate() }
        let alpha = scratch.url.appending(path: "notes/alpha.md")
        let archive = try scratch.folder("notes/archive")

        let presenter = LifecycleTestPresenter(url: alpha)
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let renameResult = workspace.rename(alpha, to: "beta")
        let beta = try #require(renameResult.movedURL)
        #expect(renameResult.error == nil)
        try await until { presenter.movedToURLs.contains(beta) }
        #expect(presenter.writeCount >= 1)

        // Case-only rename must also succeed through coordination.
        let caseResult = workspace.rename(beta, to: "Beta")
        let upperBeta = try #require(caseResult.movedURL)
        #expect(caseResult.error == nil)
        #expect(upperBeta.lastPathComponent == "Beta.md")

        let moveResult = workspace.move(upperBeta, into: archive)
        let archived = try #require(moveResult.movedURL)
        #expect(moveResult.error == nil)
        try await until {
            presenter.movedToURLs.contains { $0.resolvingSymlinksInPath() == archived.resolvingSymlinksInPath() }
        }
        #expect(presenter.movedToURLs.contains { $0.resolvingSymlinksInPath() == archived.resolvingSymlinksInPath() })

        let plan = try workspace.prepareTrash(archived)
        let trashed = try workspace.confirmDestructiveOperation(plan)
        #expect(trashed == .trashed)
        try await until { presenter.deletionCount >= 1 }
        #expect(presenter.deletionCount >= 1)
    }

    @Test func templateSourceReadsCoordinateThroughFileCoordinator() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["template.md": "# {title}\n"])
        defer { workspace.deactivate() }
        let posts = try scratch.folder("notes/posts")
        let source = scratch.url.appending(path: "notes/template.md")

        let presenter = CoordinatedTestPresenter(url: source)
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        try workspace.assignTemplate(source, to: posts)
        #expect(presenter.readCount == 1)

        let plan = try workspace.prepareDocument(in: posts, filenamePattern: "New")
        guard case .published(let created) = workspace.createDocument(plan, naming: .edited("Spells")) else {
            Issue.record("Expected template-backed document creation to succeed")
            return
        }
        #expect(presenter.readCount == 2)
        #expect(try String(contentsOf: created.url, encoding: .utf8) == "# Spells\n")
    }

    @Test func projectIndexReadsThroughFileCoordinatorOffMainActor() async throws {
        let scratch = try Scratch()
        let (workspace, _) = try await scratch.workspace(files: ["potions.md": "Ink of recall.\n"])
        defer { workspace.deactivate() }
        let potions = try #require(workspace.folders.first?.tree?.documents.first?.url)

        let presenter = CoordinatedTestPresenter(url: potions)
        presenter.holdReads = true
        NSFileCoordinator.addFilePresenter(presenter)
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        let index = ProjectIndex()
        index.update(from: workspace.folders)
        try await until { presenter.readHoldCount == 1 }

        presenter.holdReads = false
        presenter.releaseNextRead()
        await index.waitUntilRead()
        #expect(presenter.readCount == 1)
        #expect(index.text(of: potions) == "Ink of recall.\n")
    }

    @Test func gitBaselineReadsThroughFileCoordinator() throws {
        let scratch = try Scratch()
        let repo = try scratch.folder("repo")
        let tests = GitBaselineTests()
        try tests.git(["init", "-q", "-b", "main"], in: repo)
        let file = try scratch.file("repo/notes/potions.md", "# Potions\n\nInk.\n")
        try tests.git(["add", "."], in: repo)
        try tests.git(["commit", "-q", "-m", "first"], in: repo)
        try Data("# Potions\n\nEdited.\n".utf8).write(to: file)

        let headPresenter = CoordinatedTestPresenter(url: repo.appending(path: ".git/HEAD"))
        let refPresenter = CoordinatedTestPresenter(url: repo.appending(path: ".git/refs/heads/main"))
        NSFileCoordinator.addFilePresenter(headPresenter)
        NSFileCoordinator.addFilePresenter(refPresenter)
        defer {
            NSFileCoordinator.removeFilePresenter(headPresenter)
            NSFileCoordinator.removeFilePresenter(refPresenter)
        }

        #expect(GitBaseline.committedText(of: file) == "# Potions\n\nInk.\n")
        #expect(headPresenter.readCount >= 1)
        #expect(refPresenter.readCount >= 1)

        try tests.git(["gc", "-q", "--aggressive"], in: repo)
        let packDir = repo.appending(path: ".git/objects/pack")
        let idx = try #require(
            try FileManager.default.contentsOfDirectory(at: packDir, includingPropertiesForKeys: nil)
                .first { $0.pathExtension == "idx" })
        let pack = idx.deletingPathExtension().appendingPathExtension("pack")
        let idxPresenter = CoordinatedTestPresenter(url: idx)
        let packPresenter = CoordinatedTestPresenter(url: pack)
        NSFileCoordinator.addFilePresenter(idxPresenter)
        NSFileCoordinator.addFilePresenter(packPresenter)
        defer {
            NSFileCoordinator.removeFilePresenter(idxPresenter)
            NSFileCoordinator.removeFilePresenter(packPresenter)
        }

        #expect(GitBaseline.committedText(of: file) == "# Potions\n\nInk.\n")
        #expect(idxPresenter.readCount >= 1)
        #expect(packPresenter.readCount >= 1)
    }

    @Test func appPrivateStoresStayUncoordinated() throws {
        let scratch = try Scratch()
        let projectsFile = scratch.url.appending(path: "app-support/projects.json")
        let syncedFile = scratch.url.appending(path: "app-support/synced-projects.json")
        let versionsDir = scratch.url.appending(path: "app-support/versions", directoryHint: .isDirectory)
        let themesDir = scratch.url.appending(path: "app-support/themes", directoryHint: .isDirectory)
        let diagnosticsDir = scratch.url.appending(path: "app-support/diagnostics", directoryHint: .isDirectory)
        let docURL = try scratch.file("notes/page.md", "v1")

        let projectsPresenter = CoordinatedTestPresenter(url: projectsFile)
        let syncedPresenter = CoordinatedTestPresenter(url: syncedFile)
        let versionsPresenter = CoordinatedTestPresenter(url: versionsDir)
        let themesPresenter = CoordinatedTestPresenter(url: themesDir)
        let diagnosticsPresenter = CoordinatedTestPresenter(url: diagnosticsDir)
        let presenters = [projectsPresenter, syncedPresenter, versionsPresenter, themesPresenter, diagnosticsPresenter]
        for presenter in presenters { NSFileCoordinator.addFilePresenter(presenter) }
        defer { for presenter in presenters { NSFileCoordinator.removeFilePresenter(presenter) } }

        let projectStore = ProjectStore(fileURL: projectsFile)
        try projectStore.save([Project(name: "Notes")])
        #expect(try projectStore.load().count == 1)

        let syncedStore = SyncedProjectStore(fileURL: syncedFile)
        try syncedStore.save(SyncedProjectState())
        _ = try syncedStore.load()

        let versions = VersionStore(folder: versionsDir)
        #expect(versions.keepConfirmed("v1", of: docURL, reason: .edit))
        let kept = versions.versions(of: docURL)
        #expect(kept.count == 1)
        #expect(versions.text(of: kept[0], for: docURL) == "v1")

        let sourceTheme = try scratch.file("import/custom.json", #"{"name":"Custom","type":"dark","colors":{}}"#)
        let themeLibrary = ThemeLibrary(
            folder: themesDir, defaults: UserDefaults(suiteName: "grimoire-private-test-\(UUID())")!)
        _ = try themeLibrary.importThemes(from: sourceTheme)

        let diagnostics = DiagnosticReportStore(folder: diagnosticsDir)
        _ = try diagnostics.save(Data("{}".utf8), endDate: .now)
        #expect(diagnostics.reports().count == 1)

        for presenter in presenters {
            #expect(presenter.readCount == 0)
            #expect(presenter.writeCount == 0)
        }
    }
}

private final class LifecycleTestPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    private let lock = NSLock()
    private var _presentedItemURL: URL?
    private var _writeCount = 0
    private var _deletionCount = 0
    private var _movedToURLs: [URL] = []

    let presentedItemOperationQueue: OperationQueue

    var presentedItemURL: URL? { lock.withLock { _presentedItemURL } }
    var writeCount: Int { lock.withLock { _writeCount } }
    var deletionCount: Int { lock.withLock { _deletionCount } }
    var movedToURLs: [URL] { lock.withLock { _movedToURLs } }

    init(url: URL) {
        self._presentedItemURL = url
        self.presentedItemOperationQueue = OperationQueue()
        self.presentedItemOperationQueue.maxConcurrentOperationCount = 4
    }

    func relinquishPresentedItem(toWriter writer: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        lock.withLock { _writeCount += 1 }
        writer(nil)
    }

    func accommodatePresentedItemDeletion(completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        lock.withLock { _deletionCount += 1 }
        completionHandler(nil)
    }

    func presentedItemDidMove(to newURL: URL) {
        lock.withLock {
            _presentedItemURL = newURL
            _movedToURLs.append(newURL)
        }
    }
}
