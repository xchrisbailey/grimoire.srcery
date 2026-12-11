import Bedrock
import SwiftUI

/// A status or action banner pinned above the document editor, adapting from a single row on wide
/// windows to stacked wrapping rows on narrow screens and large Dynamic Type sizes.
struct DocumentBanner<Actions: View>: View {
    let text: String
    let iconTint: Color
    let textColor: Color
    let surface: Color
    let actions: Actions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        text: String,
        iconTint: Color,
        textColor: Color,
        surface: Color,
        @ContentBuilder actions: () -> Actions
    ) {
        self.text = text
        self.iconTint = iconTint
        self.textColor = textColor
        self.surface = surface
        self.actions = actions()
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedLayout
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s2) {
                        message
                        Spacer(minLength: Space.s2)
                        HStack(spacing: Space.s2) {
                            actions
                        }
                        #if os(macOS)
                        .controlSize(.small)
                        #endif
                    }
                    stackedLayout
                }
            }
        }
        .padding(.horizontal, Space.s4)
        .padding(.vertical, Space.s2)
        .background(surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var stackedLayout: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            message
            BannerActionsFlowLayout {
                actions
            }
            #if os(macOS)
            .controlSize(.small)
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var message: some View {
        HStack(spacing: Space.s2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(iconTint)
                .accessibilityHidden(true)
            Text(text)
                .bedrockType(.callout)
                .foregroundStyle(textColor)
        }
    }
}

#Preview("Warning Banner (Light)") {
    DocumentBanner(
        text: "notes.md changed on disk while you were editing.",
        iconTint: Colors.warning,
        textColor: Colors.warningText,
        surface: Colors.warningSubtle
    ) {
        Button("Keep Mine") {}
        Button("Load Theirs") {}
    }
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Danger Banner (Dark)") {
    DocumentBanner(
        text: "Couldn't save notes.md. The folder is read-only.",
        iconTint: Colors.danger,
        textColor: Colors.dangerText,
        surface: Colors.dangerSubtle
    ) {
        Button("Try Again") {}
    }
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
