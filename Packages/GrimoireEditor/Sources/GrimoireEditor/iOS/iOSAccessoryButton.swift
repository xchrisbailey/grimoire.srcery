#if os(iOS)
import Bedrock
import Foundation
import SwiftUI

/// Icon-only button sized to a 44×44 tap target for the keyboard format bar.
struct EditorAccessoryButton: View {
    let title: LocalizedStringResource
    let symbol: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .bedrockType(.body)
            .foregroundStyle(isEnabled ? Colors.textMuted : Colors.textSubtle)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
            .buttonStyle(.plain)
    }
}

#Preview("Light") {
    HStack {
        EditorAccessoryButton(title: "Bold", symbol: "bold") {}
        EditorAccessoryButton(title: "Undo", symbol: "arrow.uturn.backward") {}
            .disabled(true)
    }
    .padding(Space.s2)
    .background(Colors.bgSurface)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Dark") {
    HStack {
        EditorAccessoryButton(title: "Bold", symbol: "bold") {}
        EditorAccessoryButton(title: "Undo", symbol: "arrow.uturn.backward") {}
            .disabled(true)
    }
    .padding(Space.s2)
    .background(Colors.bgSurface)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
#endif
