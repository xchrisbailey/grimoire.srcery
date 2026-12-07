import Foundation
import GrimoireCore
import GrimoireIntelligence
import Observation

/// Ask your project: a question about the project's pages, answered on the device from the
/// passages that match it, with each source cited.
@MainActor @Observable
public final class ProjectAsk {
    public var isActive = false
    public var question = ""
    public private(set) var asked = ""
    public private(set) var answer: ProjectAnswer?
    public private(set) var isAnswering = false
    public private(set) var error: String?
    /// Bumped to ask the question field to take focus.
    public private(set) var focusRequest = 0

    @ObservationIgnored public var answerProvider:
        (String, SemanticIndex) -> AsyncThrowingStream<ProjectAnswer, Error> = { question, index in
            IntelligenceService.shared.answer(question, from: index)
        }
    @ObservationIgnored private var task: Task<Void, Never>?

    public init() {}

    public func begin() {
        isActive = true
        focusRequest += 1
    }

    public func end() {
        isActive = false
        task?.cancel()
        isAnswering = false
    }

    public func ask(_ index: SemanticIndex) {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        task?.cancel()
        asked = question
        answer = nil
        error = nil
        isAnswering = true
        let stream = answerProvider(question, index)
        task = Task { [weak self] in
            do {
                for try await partial in stream {
                    guard !Task.isCancelled else { return }
                    self?.answer = partial
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self?.error = error.localizedDescription
            }
            guard !Task.isCancelled else { return }
            self?.isAnswering = false
        }
    }
}

@MainActor
public extension WindowState {
    /// The semantic index for this project, made when intelligence is on for it.
    func currentSemanticIndex() -> SemanticIndex? {
        guard let projectID, intelligenceAllowed, SemanticIndex.isAvailable else {
            semantic = nil
            return nil
        }
        if semantic == nil {
            semantic = SemanticIndex(file: SemanticIndex.file(for: projectID))
            indexMeanings()
        }
        return semantic
    }

    /// Embeds pages the project index has read that are new or changed.
    func indexMeanings() {
        guard let semantic = currentSemanticIndex() else { return }
        semantic.update(
            from: index.readDocuments.map {
                IndexSource(url: $0.document.url, path: $0.document.path, modified: $0.modified, text: $0.text)
            })
    }

    /// Whether AI may run for this project (the model itself may still be missing).
    private var intelligenceAllowed: Bool {
        preferences.intelligenceEnabled(for: project)
    }

    func askProject() {
        guard let index = currentSemanticIndex() else { return }
        ask.ask(index)
    }

    func showAsk() {
        search.end()
        ask.begin()
        _ = currentSemanticIndex()
    }
}
