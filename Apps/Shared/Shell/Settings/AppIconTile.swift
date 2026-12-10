import Bedrock
import GrimoireCore
import SwiftUI

/// One selectable app icon option with its squircle preview, label, and selection ring.
struct AppIconTile: View {
    let icon: AppIcon
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: Space.s2) {
                Image(icon.previewAssetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 56)
                    .clipShape(.rect(cornerRadius: Radius.lg))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.lg)
                            .strokeBorder(Colors.border, lineWidth: 1)
                    }
                    .padding(Space.s1)
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: Radius.xl)
                                .strokeBorder(Colors.primary, lineWidth: 2)
                        }
                    }
                    .accessibilityHidden(true)

                Text(icon.displayName)
                    .bedrockType(.caption)
                    .bold(isSelected)
                    .foregroundStyle(isSelected ? Colors.text : Colors.textMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .top)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(icon.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isSelected)
    }
}

#Preview("App Icon Tile (Light)") {
    HStack(spacing: Space.s3) {
        AppIconTile(icon: .inkTome, isSelected: true, action: {})
        AppIconTile(icon: .linenTome, isSelected: false, action: {})
    }
    .padding()
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("App Icon Tile (Dark)") {
    HStack(spacing: Space.s3) {
        AppIconTile(icon: .obsidianSpine, isSelected: true, action: {})
        AppIconTile(icon: .openFolio, isSelected: false, action: {})
    }
    .padding()
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
