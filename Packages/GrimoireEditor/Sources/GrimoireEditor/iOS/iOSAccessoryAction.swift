#if os(iOS)
/// Actions dispatched from the iOS keyboard accessory bar and block menu.
enum EditorAccessoryAction: Sendable, Equatable {
    case openBlockMenu
    case closeBlockMenu
    case format(FormatAction)
    case undo
    case redo
    case dismissKeyboard
    case keepStreamed
    case discardStreamed
}
#endif
