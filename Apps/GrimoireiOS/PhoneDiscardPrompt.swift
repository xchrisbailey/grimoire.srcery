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

    private(set) var current: Request?
    var isPresented: Bool {
        get { current != nil }
        set { if !newValue { resolve(false) } }
    }
    @ObservationIgnored private var continuation: CheckedContinuation<Bool, Never>?

    func ask(about refusal: ReleaseRefusal, name: String) async -> Bool {
        await present(.refusal(refusal, name: name))
    }

    func confirmLoss(name: String) async -> Bool {
        await present(.loss(name: name))
    }

    func resolve(_ discard: Bool) {
        current = nil
        let active = continuation
        continuation = nil
        active?.resume(returning: discard)
    }

    private func present(_ kind: Kind) async -> Bool {
        if let active = continuation {
            continuation = nil
            current = nil
            active.resume(returning: false)
        }
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            current = Request(kind: kind)
        }
    }
}
