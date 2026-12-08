import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@testable import Grimoire

@Suite("PhoneWorkspaceSuspension")
@MainActor
struct PhoneWorkspaceSuspensionTests {
    @Test func suspendAndResumeDetachesAndRestoresIOSFolderWatchersAndPresenters() async throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-ios-suspend-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: raw, withIntermediateDirectories: true)
        let root = raw.resolvingSymlinksInPath()
        defer { try? FileManager.default.removeItem(at: root) }

        let folder = root.appending(path: "Notes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let alpha = folder.appending(path: "alpha.md")
        try Data("v1".utf8).write(to: alpha)

        let defaults = UserDefaults(suiteName: "grimoire-ios-suspend-\(UUID())")!
        let library = ProjectLibrary(store: ProjectStore(fileURL: root.appending(path: "projects.json")))
        let controller = PhoneLibraryController(
            library: library,
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: root.appending(path: "versions", directoryHint: .isDirectory)))
        let window = controller.makeWindow()
        defer {
            window.document?.discard()
            window.workspace?.deactivate()
        }

        await controller.restore(window, projectID: "", file: "", fallbackProject: "")
        window.bindFolders([folder])
        await window.projectRootsChanged()

        let deadline = ContinuousClock.now + .seconds(5)
        while window.workspace?.folders.first?.status != .available, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(2))
        }
        #expect(await window.select(alpha))
        await window.waitForOpen()
        let document = try #require(window.document)

        document.text = "saved on suspend"
        await window.suspend()
        #expect(window.workspace?.isSuspended == true)
        #expect(!document.isDirty)
        #expect(try String(contentsOf: alpha, encoding: .utf8) == "saved on suspend")

        let beta = folder.appending(path: "beta.md")
        try await Task.detached {
            try FileCoordination.writeSync(Data("new file".utf8), to: beta)
            try FileCoordination.writeSync(Data("from background".utf8), to: alpha)
        }.value

        try await Task.sleep(for: .milliseconds(100))
        #expect(window.workspace?.folders.first?.tree?.documents.map(\.name) == ["alpha.md"])
        #expect(document.text == "saved on suspend")

        await window.resume()
        #expect(window.workspace?.isSuspended == false)
        #expect(window.workspace?.folders.first?.tree?.documents.map(\.name) == ["alpha.md", "beta.md"])
        #expect(document.text == "from background")
    }
}
