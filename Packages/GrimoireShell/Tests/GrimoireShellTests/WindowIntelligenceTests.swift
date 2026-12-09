import Foundation
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import GrimoireShell
import Testing

@MainActor @Suite struct WindowIntelligenceTests {
    @Test func intelligenceCommandsGateOnAvailabilityAndDispatchActions() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "Body"])
        let window = fixture.window
        defer { window.cleanup() }

        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()

        var available = false
        window.onCheckIntelligenceAvailable = { _ in available }
        #expect(!window.intelligenceReady)
        #expect(window.intelligenceUnavailableMessage?.isEmpty == false)
        #expect(CommandPalette.intelligenceCommands(for: window).isEmpty)

        available = true
        #expect(window.intelligenceReady)
        #expect(window.intelligenceUnavailableMessage == nil)

        var castSpells: [String] = []
        var intelligenceActions: [String] = []
        var imageActions: [String] = []
        let handlers = PaletteHandlers(
            castSpell: { castSpells.append($0.id) },
            runIntelligenceAction: { intelligenceActions.append($0) },
            runImageAction: { imageActions.append($0) }
        )

        window.preferences.usesMagicWording = false
        let plainItems = CommandPalette.items(for: .incantations, in: window, handlers: handlers)
        let summarizePlain = try #require(plainItems.first { $0.id == "spell.summarize" })
        #expect(summarizePlain.title == "Summarize")
        #expect(CommandPalette.filter(plainItems, query: "cast summarize").contains { $0.id == "spell.summarize" })

        window.preferences.usesMagicWording = true
        let magicItems = CommandPalette.items(for: .incantations, in: window, handlers: handlers)
        let summarizeMagic = try #require(magicItems.first { $0.id == "spell.summarize" })
        #expect(summarizeMagic.title == "Cast Summarize")

        summarizeMagic.perform()
        #expect(castSpells == ["summarize"])

        try #require(magicItems.first { $0.id == "ai.rewrite" }).perform()
        try #require(magicItems.first { $0.id == "ai.explain" }).perform()
        #expect(intelligenceActions == ["rewrite", "explain"])

        try #require(magicItems.first { $0.id == "ai.describe" }).perform()
        try #require(magicItems.first { $0.id == "ai.transcribe" }).perform()
        #expect(imageActions == ["describe", "transcribe"])

        window.search.begin(with: "Body")
        #expect(window.search.isActive)
        try #require(magicItems.first { $0.id == "ai.ask" }).perform()
        #expect(!window.search.isActive)
        #expect(window.ask.isActive)
    }

    @Test func mapsWritingCommandsActionNamesAndImageShortCircuit() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "Body"])
        let window = fixture.window
        defer { window.cleanup() }
        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()

        let translateCast = IntelligenceCast(
            command: "translate", source: "Bonjour", range: NSRange(location: 0, length: 4), language: "French")
        #expect(WindowState.writingCommand(for: translateCast) == .translate(language: "French"))
        let defaultTranslate = IntelligenceCast(
            command: "translate", source: "Bonjour", range: NSRange(location: 0, length: 4))
        #expect(WindowState.writingCommand(for: defaultTranslate) == .translate(language: "English"))
        let unknownCast = IntelligenceCast(
            command: "unknown", source: "Body", range: NSRange(location: 0, length: 4))
        #expect(WindowState.writingCommand(for: unknownCast) == nil)

        #expect(WindowState.actionName(for: "rewrite", wording: .plain) == "Rewrite")
        #expect(WindowState.actionName(for: "summarize", wording: .plain) == "Summarize")
        #expect(WindowState.actionName(for: "summarize", wording: .magic) == "Cast Summarize")

        var handledImages: [String] = []
        window.onImageCommand = { cast in
            guard cast.command == "describe" else { return false }
            handledImages.append(cast.source)
            return true
        }
        window.runIntelligence(
            IntelligenceCast(command: "describe", source: "/tmp/img.png", range: NSRange(location: 0, length: 0)))
        #expect(handledImages == ["/tmp/img.png"])
    }

    @Test func streamsWrappedWritingResponseAndReportsErrors() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["note.md": "Body"])
        let window = fixture.window
        defer { window.cleanup() }
        #expect(await window.select(fixture.root.appending(path: "note.md")))
        await window.waitForOpen()

        window.preferences.usesMagicWording = false
        window.streamWriting = { command, context in
            #expect(command == .summarize)
            #expect(context.source == "Hello world")
            return AsyncThrowingStream { continuation in
                continuation.yield("One")
                continuation.yield("One Two")
                continuation.finish()
            }
        }

        var streamedChunks: [String] = []
        var capturedActionName = ""
        var capturedRange = NSRange()
        var streamFinished = false
        window.onStreamReplacing = { stream, range, actionName, onError in
            capturedRange = range
            capturedActionName = actionName
            Task {
                do {
                    for try await chunk in stream { streamedChunks.append(chunk) }
                } catch {
                    onError(error)
                }
                streamFinished = true
            }
        }

        let summaryCast = IntelligenceCast(
            command: "summarize", source: "Hello world", range: NSRange(location: 2, length: 5),
            prefix: "> [!NOTE]\n> ", suffix: "\n")
        window.runIntelligence(summaryCast)
        try await until { streamFinished }

        #expect(capturedRange == NSRange(location: 2, length: 5))
        #expect(capturedActionName == "Summarize")
        #expect(streamedChunks == ["> [!NOTE]\n> One\n", "> [!NOTE]\n> One Two\n"])
    }
}
