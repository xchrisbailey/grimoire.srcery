#if os(macOS)
import Bedrock
import SwiftUI

/// Settings › Appearance's drop target for a VS Code theme file or extension.
struct ThemeDropZone: View {
    let importThemes: (URL) -> Void
    @State private var isDropTargeted = false

    var body: some View {
        HStack(spacing: Space.s3) {
            Image(systemName: "sparkle")
                .bedrockType(.title3)
                .foregroundStyle(Colors.primary)
                .accessibilityHidden(true)
            Text("Drop a VS Code theme here (.json or .vsix) to borrow its look.")
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            Spacer(minLength: Space.s0)
        }
        .padding(Space.s4)
        .frame(maxWidth: .infinity)
        .background(isDropTargeted ? Colors.primarySubtle : .clear, in: .rect(cornerRadius: Radius.lg))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.lg)
                .strokeBorder(
                    isDropTargeted ? Colors.primary : Colors.borderStrong,
                    style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
        .dropDestination(for: URL.self) { urls, _ in
            for url in urls { importThemes(url) }
            return !urls.isEmpty
        } isTargeted: {
            isDropTargeted = $0
        }
    }
}
#endif
