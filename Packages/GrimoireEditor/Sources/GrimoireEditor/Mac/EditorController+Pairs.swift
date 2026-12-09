#if os(macOS)
import AppKit

/// Auto-pairing on macOS: delegates to `EditorCore`.
extension EditorController {
    func handlePairing(_ typed: String) -> Bool {
        core.handlePairing(typed)
    }

    func deletePair() -> Bool {
        core.deletePair()
    }
}
#endif
