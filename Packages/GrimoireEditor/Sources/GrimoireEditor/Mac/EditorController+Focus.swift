#if os(macOS)
import AppKit

/// Focus mode dimming on macOS: delegates to `EditorCore`.
extension EditorController {
    func updateDimming() {
        core.updateDimming()
    }
}
#endif
