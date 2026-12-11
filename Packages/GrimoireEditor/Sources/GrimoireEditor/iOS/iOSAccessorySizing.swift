#if os(iOS)
import Foundation

/// Sizes the keyboard accessory for its state and the window it sits in. The expanded block
/// menu is capped to a share of the window, so a short or landscape display (iPhone Duo's
/// outer screen) still leaves the page visible above the keyboard.
enum EditorAccessorySizing {
    /// The format bar.
    static let compact: CGFloat = 52
    /// The block menu at the default text size.
    static let expanded: CGFloat = 236
    /// The block menu at the largest text size it grows to.
    static let expandedMaximum: CGFloat = 280
    /// Below this the menu's own rows stop fitting.
    static let expandedFloor: CGFloat = 150

    static func height(
        isShowingBlockMenu: Bool,
        fontScale: CGFloat,
        availableHeight: CGFloat?,
        isCompactHeight: Bool
    ) -> CGFloat {
        let scale = max(fontScale, 1)
        guard isShowingBlockMenu else {
            return max(compact, (compact * scale).rounded())
        }
        let scaled = min(expandedMaximum, max(expanded, (expanded * scale).rounded()))
        guard let availableHeight, availableHeight > 0 else { return scaled }
        // A compact-height window is landscape or Duo's outer display, where the keyboard
        // already leaves little of the window for the page.
        let share: CGFloat = isCompactHeight ? 0.34 : 0.5
        return min(scaled, max(expandedFloor, (availableHeight * share).rounded()))
    }
}
#endif
