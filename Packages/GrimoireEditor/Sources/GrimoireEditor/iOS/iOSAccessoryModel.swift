#if os(iOS)
import GrimoireCore
import Observation

/// Observable state for the iOS keyboard accessory view (format bar vs. block menu).
@MainActor @Observable
final class EditorAccessoryModel {
    var isShowingBlockMenu = false
    var canUndo = false
    var canRedo = false
    var wording: Wording = .plain
}
#endif
