#if os(iOS)
/// One button descriptor in the iOS keyboard format bar.
struct EditorFormatBarItem: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let action: EditorAccessoryAction
}
#endif
