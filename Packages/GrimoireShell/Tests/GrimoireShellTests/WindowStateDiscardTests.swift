import Foundation
import GrimoireCore
import GrimoireShell
import Testing

@MainActor @Suite struct WindowStateDiscardTests {
    @Test func asyncDiscardHooksGateSwitchAndVersionLossConfirmation() async throws {
        let scratch = try Scratch()
        let unwritableVersionsRoot = try scratch.file("not-a-directory", "blocker")
        let projectFixture = try scratch.makeProject(files: ["one.md": "initial", "two.md": "second"])
        let defaults = TestDefaults()
        let window = WindowState(
            library: projectFixture.library, preferences: Preferences(defaults: defaults), fileModesDefaults: defaults,
            versions: VersionStore(folder: unwritableVersionsRoot))
        #expect(await window.selectProject(projectFixture.project.id))
        try await until { window.workspace?.folders.first?.status == .available }

        let one = projectFixture.root.appending(path: "one.md")
        let two = projectFixture.root.appending(path: "two.md")
        #expect(await window.select(one))
        await window.waitForOpen()
        window.document?.text = "unsaved edits"
        try Data("elsewhere".utf8).write(to: one)
        await window.document?.checkDisk()

        @MainActor final class Decision {
            var allowDiscard = false
            var allowLoss = false
            var discardPrompts = 0
            var lossPrompts = 0
        }
        let decision = Decision()
        window.confirmDiscardAsync = { _, name in
            decision.discardPrompts += 1
            #expect(name == "one.md")
            return decision.allowDiscard
        }
        window.confirmDiscardLossAsync = { name in
            decision.lossPrompts += 1
            #expect(name == "one.md")
            return decision.allowLoss
        }

        #expect(await !window.select(two))
        #expect(decision.discardPrompts == 1)
        #expect(decision.lossPrompts == 0)
        #expect(window.refusedSelections == 1)

        decision.allowDiscard = true
        #expect(await !window.select(two))
        #expect(decision.discardPrompts == 2)
        #expect(decision.lossPrompts == 1)
        #expect(window.document?.text == "unsaved edits")

        decision.allowLoss = true
        #expect(await window.select(two))
        await window.waitForOpen()
        #expect(decision.discardPrompts == 3)
        #expect(decision.lossPrompts == 2)
        #expect(window.document?.url.standardizedFileURL == two.standardizedFileURL)
        #expect(try String(contentsOf: one, encoding: .utf8) == "elsewhere")
        #expect(await window.close())
    }
}
