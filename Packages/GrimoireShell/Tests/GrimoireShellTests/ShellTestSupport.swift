import Foundation
import GrimoireCore
import GrimoireShell
import Testing

struct ProjectFixture {
    let library: ProjectLibrary
    let project: Project
    let root: URL
}

@MainActor
struct WindowFixture {
    let window: WindowState
    let library: ProjectLibrary
    let project: Project
    let root: URL
    let defaults: TestDefaults
    let versions: VersionStore
}

/// A fresh folder under the temporary directory, removed when the value is.
final class Scratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-shell-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: raw, withIntermediateDirectories: true)
        url = raw.resolvingSymlinksInPath()
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    @discardableResult
    func file(_ path: String, _ contents: String = "") throws -> URL {
        let file = url.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: file)
        return file
    }

    @discardableResult
    func folder(_ path: String) throws -> URL {
        let folder = url.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @MainActor
    func makeProject(
        named name: String = "Notes", folder: String = "notes", files: [String: String] = [:]
    ) throws -> ProjectFixture {
        let root = try self.folder(folder)
        for (path, text) in files { try file(folder + "/" + path, text) }
        let library = ProjectLibrary(store: ProjectStore(fileURL: url.appending(path: "projects.json")))
        let project = try library.createProject(named: name)
        try library.bindFolder(root, to: project.id)
        return ProjectFixture(library: library, project: project, root: root)
    }

    @MainActor
    func makeWindow(files: [String: String] = [:]) async throws -> WindowFixture {
        let fixture = try makeProject(files: files)
        let defaults = TestDefaults()
        let preferences = Preferences(defaults: defaults)
        let versions = VersionStore(folder: url.appending(path: "versions", directoryHint: .isDirectory))
        let window = WindowState(
            library: fixture.library, preferences: preferences, fileModesDefaults: defaults, versions: versions)
        #expect(await window.selectProject(fixture.project.id))
        try await until { window.workspace?.folders.first?.status == .available }
        return WindowFixture(
            window: window, library: fixture.library, project: fixture.project, root: fixture.root,
            defaults: defaults, versions: versions)
    }
}

final class TestDefaults: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "grimoire-shell-tests-\(UUID())")!
    }

    override func set(_ value: Any?, forKey key: String) {
        lock.withLock { values[key] = value }
    }

    override func object(forKey key: String) -> Any? {
        lock.withLock { values[key] } ?? super.object(forKey: key)
    }

    override func removeObject(forKey key: String) {
        set(nil, forKey: key)
    }
}

@MainActor
func until(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("Timed out waiting for condition")
            return
        }
        try await Task.sleep(for: .milliseconds(2))
    }
}

@MainActor
extension WindowState {
    func cleanup() {
        document?.discard()
        workspace?.deactivate()
    }
}

/// An `NSFilePresenter` test seam that records coordinated reads/writes and can pause
/// coordination off the main actor until the test releases it.
final class CoordinatedTestPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue
    private let lock = NSLock()
    private var _holdReads = false
    private var _holdWrites = false
    private var _readCount = 0
    private var _writeCount = 0
    private var pendingReads: [() -> Void] = []
    private var pendingWrites: [() -> Void] = []

    var holdReads: Bool {
        get { lock.withLock { _holdReads } }
        set { lock.withLock { _holdReads = newValue } }
    }

    var holdWrites: Bool {
        get { lock.withLock { _holdWrites } }
        set { lock.withLock { _holdWrites = newValue } }
    }

    var readCount: Int { lock.withLock { _readCount } }
    var writeCount: Int { lock.withLock { _writeCount } }
    var readHoldCount: Int { lock.withLock { pendingReads.count } }
    var writeHoldCount: Int { lock.withLock { pendingWrites.count } }

    init(url: URL) {
        self.presentedItemURL = url
        self.presentedItemOperationQueue = OperationQueue()
        self.presentedItemOperationQueue.maxConcurrentOperationCount = 4
    }

    func relinquishPresentedItem(toReader reader: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        let shouldHold: Bool = lock.withLock {
            _readCount += 1
            if _holdReads {
                pendingReads.append { reader(nil) }
                return true
            }
            return false
        }
        if !shouldHold { reader(nil) }
    }

    func relinquishPresentedItem(toWriter writer: @escaping @Sendable ((@Sendable () -> Void)?) -> Void) {
        let shouldHold: Bool = lock.withLock {
            _writeCount += 1
            if _holdWrites {
                pendingWrites.append { writer(nil) }
                return true
            }
            return false
        }
        if !shouldHold { writer(nil) }
    }

    func releaseNextRead() {
        let release: (() -> Void)? = lock.withLock {
            pendingReads.isEmpty ? nil : pendingReads.removeFirst()
        }
        release?()
    }

    func releaseNextWrite() {
        let release: (() -> Void)? = lock.withLock {
            pendingWrites.isEmpty ? nil : pendingWrites.removeFirst()
        }
        release?()
    }
}
