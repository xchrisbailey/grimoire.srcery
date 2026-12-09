import Foundation
import GrimoireCore
import GrimoireIntelligence
import GrimoireShell
import Synchronization
import Testing

private struct TestAskError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor @Suite struct ProjectAskTests {
    @Test func streamsPartialAnswersAndHandlesEmptyQuestions() async throws {
        let ask = ProjectAsk()
        let semantic = SemanticIndex(file: nil)

        ask.begin()
        #expect(ask.isActive)
        #expect(ask.focusRequest == 1)

        ask.question = "   \n "
        ask.ask(semantic)
        #expect(!ask.isAnswering)
        #expect(ask.asked.isEmpty)

        var hits: [PassageHit] = []
        if SemanticIndex.isAvailable {
            let url = URL(filePath: "/tmp/notes.md")
            semantic.update(from: [
                IndexSource(url: url, path: "notes/notes.md", modified: .now, text: "# Intro\n\nAlchemy notes.")
            ])
            await semantic.waitUntilIndexed()
            hits = await semantic.search("alchemy", limit: 1)
        }

        ask.answerProvider = { question, _ in
            #expect(question == "What is alchemy?")
            return AsyncThrowingStream { continuation in
                Task { @MainActor in
                    continuation.yield(ProjectAnswer(text: "Alchemy is", sources: hits))
                    try? await Task.sleep(for: .milliseconds(10))
                    continuation.yield(ProjectAnswer(text: "Alchemy is a craft [1].", sources: hits))
                    continuation.finish()
                }
            }
        }

        ask.question = "  What is alchemy?  "
        ask.ask(semantic)
        #expect(ask.asked == "What is alchemy?")
        #expect(ask.isAnswering)

        try await until { !ask.isAnswering }
        #expect(ask.answer?.text == "Alchemy is a craft [1].")
        if !hits.isEmpty {
            #expect(ask.answer?.citedNumbers == [1])
        }
        #expect(ask.error == nil)
    }

    @Test func recordsErrorsWhenAnsweringFails() async throws {
        let ask = ProjectAsk()
        let semantic = SemanticIndex(file: nil)

        ask.answerProvider = { _, _ in
            AsyncThrowingStream { continuation in
                continuation.finish(throwing: TestAskError(message: "Model offline"))
            }
        }
        ask.question = "Failing question"
        ask.ask(semantic)
        try await until { !ask.isAnswering }
        #expect(ask.error == "Model offline")
        #expect(ask.answer == nil)
    }

    @Test func cancelsInFlightRequestsOnNewQuestionAndEnd() async throws {
        let ask = ProjectAsk()
        let semantic = SemanticIndex(file: nil)

        let cancelledFirst = Mutex(false)
        ask.answerProvider = { question, _ in
            if question == "First" {
                return AsyncThrowingStream { continuation in
                    continuation.onTermination = { _ in cancelledFirst.withLock { $0 = true } }
                }
            }
            return AsyncThrowingStream { continuation in
                continuation.yield(ProjectAnswer(text: "Second answer", sources: []))
                continuation.finish()
            }
        }
        ask.begin()
        ask.question = "First"
        ask.ask(semantic)
        #expect(ask.isAnswering)

        ask.question = "Second"
        ask.ask(semantic)
        try await until { cancelledFirst.withLock { $0 } && !ask.isAnswering }
        #expect(ask.asked == "Second")
        #expect(ask.answer?.text == "Second answer")

        let cancelledThird = Mutex(false)
        ask.answerProvider = { _, _ in
            AsyncThrowingStream { continuation in
                continuation.onTermination = { _ in cancelledThird.withLock { $0 = true } }
            }
        }
        ask.question = "Third"
        ask.ask(semantic)
        #expect(ask.isAnswering)
        ask.end()
        #expect(!ask.isActive)
        #expect(!ask.isAnswering)
        try await until { cancelledThird.withLock { $0 } }
    }

    @Test func showAskDeactivatesSearchAndActivatesAsk() async throws {
        let scratch = try Scratch()
        let fixture = try await scratch.makeWindow(files: ["a.md": "Notes"])
        let window = fixture.window
        defer { window.cleanup() }

        window.search.begin(with: "Notes")
        #expect(window.search.isActive)

        window.showAsk()
        #expect(!window.search.isActive)
        #expect(window.ask.isActive)
    }
}
