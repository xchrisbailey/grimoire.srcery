import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@testable import Grimoire

/// Each scene owns its discard prompt, so two open windows on iPad or iPhone Duo never share
/// an alert or cancel each other's unanswered ask.
@Suite("PhoneDiscardPromptIsolation")
@MainActor
struct PhoneDiscardPromptIsolationTests {
    @Test func promptsAreIsolatedBetweenScenes() async throws {
        let scratch = try DiscardPromptScratch()
        let library = ProjectLibrary(
            store: ProjectStore(fileURL: scratch.url.appending(path: "projects.json")))
        let defaults = DiscardPromptDefaults()
        let controller = PhoneLibraryController(
            library: library,
            preferences: Preferences(defaults: defaults),
            fileModesDefaults: defaults,
            versions: VersionStore(folder: scratch.url.appending(path: "versions", directoryHint: .isDirectory)))
        let firstPrompt = PhoneDiscardPrompt()
        let secondPrompt = PhoneDiscardPrompt()
        let firstWindow = controller.makeWindow(discardPrompt: firstPrompt)
        let secondWindow = controller.makeWindow(discardPrompt: secondPrompt)
        defer {
            firstWindow.discardForTest()
            secondWindow.discardForTest()
        }

        let firstAsk = Task { await firstWindow.confirmDiscardAsync?(.conflict, "first.md") ?? false }
        try await discardPromptUntil { firstPrompt.current != nil }
        #expect(secondPrompt.current == nil)

        // The second scene's ask must not cancel the first scene's still-open prompt.
        let secondAsk = Task { await secondWindow.confirmDiscardAsync?(.conflict, "second.md") ?? false }
        try await discardPromptUntil { secondPrompt.current != nil }
        #expect(firstPrompt.current != nil)

        firstPrompt.resolve(true)
        #expect(await firstAsk.value == true)
        #expect(secondPrompt.current != nil)

        secondPrompt.resolve(false)
        #expect(await secondAsk.value == false)
    }

    @Test func dismissingTheAlertKeepsEditing() async throws {
        let prompt = PhoneDiscardPrompt()
        let ask = Task { await prompt.confirmLoss(name: "one.md") }
        try await discardPromptUntil { prompt.current != nil }

        // SwiftUI clears the alert's item binding when it is dismissed, which keeps the edit.
        prompt.current = nil

        #expect(await ask.value == false)
        #expect(prompt.current == nil)
    }
}

private final class DiscardPromptScratch {
    let url: URL

    init() throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "grimoire-discard-prompt-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: raw, withIntermediateDirectories: true)
        url = raw.resolvingSymlinksInPath()
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

private final class DiscardPromptDefaults: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "grimoire-discard-prompt-\(UUID())")!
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
private func discardPromptUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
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
    func discardForTest() {
        document?.discard()
        workspace?.deactivate()
    }
}
