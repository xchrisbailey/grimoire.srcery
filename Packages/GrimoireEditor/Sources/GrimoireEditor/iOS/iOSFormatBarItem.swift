#if os(iOS)
import Foundation

/// One button descriptor in the iOS keyboard format bar.
struct EditorFormatBarItem: Identifiable, Sendable {
    let id: String
    let title: LocalizedStringResource
    let symbol: String
    let action: EditorAccessoryAction
}
#endif
