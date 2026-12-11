import Compression
import CryptoKit
import Foundation
import GrimoireCore
import GrimoireShell
import Testing
import UIKit

@testable import Grimoire
@testable import GrimoireEditor

@Suite("iPhone Kept Versions & VersionBrowser")
@MainActor
struct PhoneVersionsTests {
    @Test func automaticVersionKeepingRecordsReasonsAndStaysPerDevice() async throws {
        let scratch = try TestScratch()
        let cloud = InMemoryKeyValueCloud()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/chapter.md", "First draft\n")

        let phoneAVersions = VersionStore(
            folder: scratch.url.appending(path: "phoneA/versions", directoryHint: .isDirectory))
        let windowA = try await openPhoneWindow(
            prefix: "phoneA", scratch: scratch, folder: folder, versions: phoneAVersions, cloud: cloud)
        defer { windowA.cleanup() }
        #expect(await windowA.select(page))
        await windowA.waitForOpen()
        let doc = try #require(windowA.document)

        // 1. Edit + save keeps `.edit` version of prior text.
        doc.text = "Second draft\n"
        try await until { !doc.isDirty && !doc.isWriting }

        // 2. EditorController Replace All triggers `onBeforeLargeEdit(.replaceAll)`.
        applyReplaceAll(query: "Second", replacement: "Third", in: doc, window: windowA)
        #expect(doc.text == "Third draft\n")
        try await until { !doc.isDirty && !doc.isWriting }

        // 3. External change reloads disk and keeps `.externalChange` of replaced text.
        try Data("Fourth draft\n".utf8).write(to: page)
        await doc.checkDisk()
        #expect(doc.text == "Fourth draft\n")

        // 4. Conflict resolved via `loadTheirs()` keeps `.conflict`.
        doc.text = "Unsaved local line\n"
        try Data("Fifth draft from disk\n".utf8).write(to: page)
        await doc.checkDisk()
        #expect(doc.conflict == "Fifth draft from disk\n")
        doc.loadTheirs()
        #expect(doc.text == "Fifth draft from disk\n")

        #expect(phoneAVersions.versions(of: page).map(\.reason) == [.conflict, .externalChange, .replaceAll, .edit])

        // Versions stay strictly per-device: nothing in cloud KVS, nothing in phoneB's VersionStore.
        let phoneBDefaults = TestUserDefaults()
        let phoneBVersions = VersionStore(
            folder: scratch.url.appending(path: "phoneB/versions", directoryHint: .isDirectory))
        let phoneBKVS = InMemoryKeyValueStore(cloud: cloud)
        let phoneBController = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "phoneB/projects.json")),
            preferences: Preferences(defaults: phoneBDefaults),
            fileModesDefaults: phoneBDefaults,
            versions: phoneBVersions,
            keyValueStore: phoneBKVS)
        _ = phoneBController
        #expect(phoneBVersions.versions(of: page).isEmpty)
        #expect(phoneBKVS.dictionaryRepresentation().keys.allSatisfy { !$0.lowercased().contains("version") })
    }

    private func openPhoneWindow(
        prefix: String, scratch: TestScratch, folder: URL,
        versions: VersionStore, cloud: InMemoryKeyValueCloud
    ) async throws -> WindowState {
        let defaults = TestUserDefaults()
        let prefs = Preferences(defaults: defaults)
        prefs.autosaveDelay = 0.05
        let controller = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "\(prefix)/projects.json")),
            preferences: prefs,
            fileModesDefaults: defaults,
            versions: versions,
            keyValueStore: InMemoryKeyValueStore(cloud: cloud))
        let window = controller.makeWindow()
        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await until { window.workspace?.folders.first?.status == .available }
        return window
    }

    private func applyReplaceAll(query: String, replacement: String, in doc: OpenDocument, window: WindowState) {
        let editorController = EditorController()
        editorController.proxy = window.editor
        window.editor.core = editorController.core
        editorController.load(doc.text, flavor: .markdown)
        editorController.onBeforeLargeEdit = { reason in doc.keepVersion(reason) }
        editorController.onTextChange = { doc.text = $0 }
        window.editor.showFind(replace: true)
        window.editor.findQuery = query
        window.editor.replacement = replacement
        window.editor.replaceAll()
    }

    @Test func versionBrowserLoadsEntriesComputesDiffRestoresAndCopies() async throws {
        let scratch = try TestScratch()
        let repo = try scratch.folder("Repo")
        let page = try scratch.file("Repo/notes.md", "Alpha line\nBeta line\n")
        try writeGitBaseline(for: page, in: repo, content: "Committed baseline\nBeta line\n")

        let store = VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory))
        store.keep("First kept\nBeta line\n", of: page, reason: .edit, now: Date(timeIntervalSince1970: 1_000))
        store.keep(
            "Second kept\nBeta line\nGamma line\n", of: page, reason: .replaceAll,
            now: Date(timeIntervalSince1970: 2_000))

        let document = try await OpenDocument.open(url: page, autosaveDelay: .seconds(60))
        document.versions = store
        defer { document.discard() }

        let entries = VersionBrowser.loadEntries(for: document)
        #expect(entries.count == 3)
        #expect(entries[0].id == "git")
        #expect(entries[0].isGitBaseline)
        #expect(entries[0].date == nil)
        #expect(entries[1].date == Date(timeIntervalSince1970: 2_000))
        #expect(entries[2].date == Date(timeIntervalSince1970: 1_000))
        #expect(entries[1].detail == VersionBrowser.describe(.replaceAll))
        #expect(entries[1].summary == "6 words · 4 lines")
        #expect(entries[2].detail == VersionBrowser.describe(.edit))

        // Diff from kept entry to current document text.
        let diff = LineDiff(from: entries[2].text, to: document.text)
        #expect(diff.added == 1)
        #expect(diff.removed == 1)

        // Copy writes to the provided pasteboard.
        let boardName = UIPasteboard.Name("grimoire-ios-version-copy-\(UUID().uuidString)")
        let board = try #require(UIPasteboard(name: boardName, create: true))
        defer { UIPasteboard.remove(withName: boardName) }
        VersionBrowser.copy(entries[2], to: board)
        #expect(board.string == "First kept\nBeta line\n")

        // Restore with an active EditorProxy keeps a `.restore` version first and updates editor + document undoably.
        let editorController = EditorController()
        let proxy = EditorProxy()
        editorController.proxy = proxy
        proxy.core = editorController.core
        editorController.fileURL = page
        editorController.load(document.text, flavor: .markdown)
        editorController.onTextChange = { document.text = $0 }

        VersionBrowser.restore(entries[2], in: document, editor: proxy)
        #expect(document.text == "First kept\nBeta line\n")
        #expect(editorController.text == "First kept\nBeta line\n")
        #expect(editorController.textView.undoManager?.canUndo == true)
        #expect(store.versions(of: page).first?.reason == .restore)
        #expect(store.versions(of: page).first.flatMap { store.text(of: $0, for: page) } == "Alpha line\nBeta line\n")

        // Restore without an attached editor still keeps `.restore` version and updates `document.text`.
        let detachedProxy = EditorProxy()
        VersionBrowser.restore(entries[1], in: document, editor: detachedProxy)
        #expect(document.text == "Second kept\nBeta line\nGamma line\n")
        #expect(store.versions(of: page).first?.reason == .restore)
        #expect(store.versions(of: page).first.flatMap { store.text(of: $0, for: page) } == "First kept\nBeta line\n")
    }

    @Test func windowStateAndCommandPaletteReachVersionBrowser() async throws {
        let scratch = try TestScratch()
        let folder = try scratch.folder("Notes")
        let page = try scratch.file("Notes/story.md", "# Story\n\nOnce upon a time.\n")
        let defaults = TestUserDefaults()
        let controller = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")),
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        defer { window.cleanup() }

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()
        try await until { window.workspace?.folders.first?.status == .available }

        // Sidebar context menu flow opens the file and presents VersionBrowser.
        await window.browseVersions(of: page)
        #expect(window.showsVersions)
        #expect(window.document?.url.standardizedFileURL == page.standardizedFileURL)

        window.showsVersions = false
        let items = CommandPalette.items(for: .incantations, in: window)
        let versionItem = try #require(
            CommandPalette.filter(items, query: "version history").first { $0.id == "file.versions" })
        versionItem.perform()
        #expect(window.showsVersions)
    }

    @Test func versionBrowserViewAndSplitViewInstantiate() async throws {
        let scratch = try TestScratch()
        let page = try scratch.file("Notes/story.md", "Hello\n")
        let document = try await OpenDocument.open(url: page, autosaveDelay: .seconds(60))
        defer { document.discard() }
        let controller = PhoneLibraryController(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")),
            preferences: Preferences(defaults: TestUserDefaults()),
            fileModesDefaults: TestUserDefaults(),
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        defer { window.cleanup() }

        _ = VersionBrowser(document: document, editor: window.editor)
        _ = PhoneSplitView(controller: controller, discardPrompt: PhoneDiscardPrompt(), window: window)
    }
}

/// Writes minimal loose git objects (blob, tree, commit, HEAD) so `GitBaseline.committedText(of:)`
/// resolves `file` without shelling out to `/usr/bin/git` (unavailable in the iOS simulator).
private func writeGitBaseline(for file: URL, in repo: URL, content: String) throws {
    let gitDir = repo.appending(path: ".git", directoryHint: .isDirectory)
    let objectsDir = gitDir.appending(path: "objects", directoryHint: .isDirectory)
    let refsDir = gitDir.appending(path: "refs/heads", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: objectsDir, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: refsDir, withIntermediateDirectories: true)

    func writeObject(type: String, payload: Data) throws -> [UInt8] {
        var raw = Data("\(type) \(payload.count)\0".utf8)
        raw.append(payload)
        let digest = Array(Insecure.SHA1.hash(data: raw))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let compressed = try zlibCompress(raw)
        let dir = objectsDir.appending(path: String(hex.prefix(2)), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try compressed.write(to: dir.appending(path: String(hex.dropFirst(2))))
        return digest
    }

    let blobSHA = try writeObject(type: "blob", payload: Data(content.utf8))
    var treePayload = Data("100644 \(file.lastPathComponent)\0".utf8)
    treePayload.append(contentsOf: blobSHA)
    let treeSHA = try writeObject(type: "tree", payload: treePayload)
    let treeHex = treeSHA.map { String(format: "%02x", $0) }.joined()
    let commitText = """
        tree \(treeHex)
        author Test <test@example.com> 1000000 +0000
        committer Test <test@example.com> 1000000 +0000

        Initial commit
        """
    let commitSHA = try writeObject(type: "commit", payload: Data(commitText.utf8))
    let commitHex = commitSHA.map { String(format: "%02x", $0) }.joined()
    try Data("ref: refs/heads/main\n".utf8).write(to: gitDir.appending(path: "HEAD"))
    try Data("\(commitHex)\n".utf8).write(to: refsDir.appending(path: "main"))
}

private func zlibCompress(_ data: Data) throws -> Data {
    // Raw deflate wrapped in a minimal zlib header (0x78 0x9C) + Adler-32 trailer.
    let capacity = max(data.count + 64, 256)
    var destination = [UInt8](repeating: 0, count: capacity)
    let written = data.withUnsafeBytes { source -> Int in
        guard let base = source.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return 0 }
        return compression_encode_buffer(
            &destination, capacity, base, data.count, nil, COMPRESSION_ZLIB)
    }
    var output = Data([0x78, 0x9C])
    output.append(contentsOf: destination.prefix(written))
    var sum1: UInt32 = 1
    var sum2: UInt32 = 0
    for byte in data {
        sum1 = (sum1 + UInt32(byte)) % 65521
        sum2 = (sum2 + sum1) % 65521
    }
    let adler = ((sum2 << 16) | sum1).bigEndian
    withUnsafeBytes(of: adler) { output.append(contentsOf: $0) }
    return output
}

private final class TestScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-versions-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: raw, withIntermediateDirectories: true)
        url = raw.resolvingSymlinksInPath()
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    func folder(_ path: String) throws -> URL {
        let folder = url.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func file(_ path: String, _ contents: String = "") throws -> URL {
        let file = url.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: file)
        return file
    }
}

private final class TestUserDefaults: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "grimoire-ios-versions-tests-\(UUID())")!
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
private func until(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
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
private extension WindowState {
    func cleanup() {
        document?.discard()
        workspace?.deactivate()
    }
}
