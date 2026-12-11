#if os(iOS)
import Bedrock
import SwiftUI

/// Keep and Discard, or Stop while the draft is still being written. Bordered, not glass:
/// the bar already sits on one glass surface, and glass on glass is what the guidelines rule out.
struct StreamingBarActions: View {
    let isFinished: Bool
    let onKeep: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        HStack(spacing: Space.s2) {
            if isFinished {
                Button("Discard", role: .destructive, action: onDiscard)
                    .buttonStyle(.bordered)
                    .frame(minWidth: 44, minHeight: 44)
                Button("Keep", action: onKeep)
                    .buttonStyle(.borderedProminent)
                    .frame(minWidth: 44, minHeight: 44)
            } else {
                Button("Stop", role: .destructive, action: onDiscard)
                    .buttonStyle(.bordered)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
    }
}
#endif
