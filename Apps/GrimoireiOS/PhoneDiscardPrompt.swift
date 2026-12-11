import Foundation
import GrimoireCore
import Observation

/// Bridges `WindowState`'s async discard confirmation hooks to a SwiftUI alert on iPhone.
@MainActor @Observable
final class PhoneDiscardPrompt {
    enum Kind {
        case refusal(ReleaseRefusal, name: String)
        case loss(name: String)
    }

    struct Request: Identifiable {
        let id = UUID()
        let kind: Kind
    }

    /// The request on screen. Clearing it outside `resolve(_:)` means the alert was dismissed,
    /// so the edit is kept, as closing the alert always did.
    var current: Request? {
        didSet {
            guard current == nil, let continuation else { return }
            self.continuation = nil
            continuation.resume(returning: false)
        }
    }
    @ObservationIgnored private var continuation: CheckedContinuation<Bool, Never>?

    func ask(about refusal: ReleaseRefusal, name: String) async -> Bool {
        await present(.refusal(refusal, name: name))
    }

    func confirmLoss(name: String) async -> Bool {
        await present(.loss(name: name))
    }

    func resolve(_ discard: Bool) {
        guard let continuation else { return }
        self.continuation = nil
        current = nil
        continuation.resume(returning: discard)
    }

    private func present(_ kind: Kind) async -> Bool {
        resolve(false)
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            current = Request(kind: kind)
        }
    }
}
