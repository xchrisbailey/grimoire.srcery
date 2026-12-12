import Bedrock
import GrimoireCore
import SwiftUI

/// One Theme family in the Appearance grid: its swatch, its name and the active checkmark.
///
/// Clicking or tapping selects the family for both appearances at once. A family imported
/// from VS Code also offers removal, where importing is available.
struct ThemeFamilyTile: View {
    let family: ThemeFamily
    let isSelected: Bool
    let remove: (() -> Void)?
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // A tile without removal gets no context menu at all, rather than an empty one.
        if let remove {
            tile.contextMenu {
                Button("Remove Theme…", role: .destructive, action: remove)
            }
        } else {
            tile
        }
    }

    private var tile: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Space.s2) {
                swatch
                Text(family.name)
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.text)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect(cornerRadius: Radius.md))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isSelected)
    }

    private var swatch: some View {
        ThemeFamilySwatch(family: family)
            .frame(height: 86)
            .clipShape(.rect(cornerRadius: Radius.md))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.md)
                    .strokeBorder(
                        isSelected ? Colors.primary : Colors.border, lineWidth: isSelected ? 2 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .bedrockType(.caption)
                        .foregroundStyle(Colors.onPrimary)
                        .padding(Space.s1)
                        .background(Colors.primary, in: .circle)
                        .padding(Space.s1)
                        .accessibilityHidden(true)
                }
            }
    }

    /// The family's name and the appearances it covers, so VoiceOver doesn't enumerate the
    /// decorative swatch.
    private var accessibilityLabel: Text {
        switch (family.light, family.dark) {
        case (_?, _?): Text("\(family.name), Light and Dark")
        case (_?, nil): Text("\(family.name), Light only")
        case (nil, _?): Text("\(family.name), Dark only")
        case (nil, nil): Text(verbatim: family.name)
        }
    }
}

#Preview("Theme Family Tile (Light)") {
    HStack(alignment: .top, spacing: Space.s3) {
        ThemeFamilyTile(
            family: ThemeFamily(
                id: "bedrock", name: "Bedrock", light: .bedrockLight, dark: .bedrockDark,
                origin: .builtIn),
            isSelected: true, remove: nil, action: {})
        ThemeFamilyTile(
            family: ThemeFamily(
                id: "dracula", name: "Dracula", light: .alucard, dark: .dracula, origin: .builtIn),
            isSelected: false, remove: nil, action: {})
        ThemeFamilyTile(
            family: ThemeFamily(
                id: "imported-pair-ayu", name: "Ayu", light: .latte, dark: .mocha,
                origin: .imported(fileName: "ayu.vsix")),
            isSelected: false, remove: {}, action: {})
    }
    .padding()
    .frame(width: 560)
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Theme Family Tile (Dark)") {
    HStack(alignment: .top, spacing: Space.s3) {
        ThemeFamilyTile(
            family: ThemeFamily(
                id: "catppuccin-mocha", name: "Catppuccin Mocha", light: .latte, dark: .mocha,
                origin: .builtIn),
            isSelected: false, remove: nil, action: {})
        ThemeFamilyTile(
            family: ThemeFamily(
                id: "solarized", name: "Solarized", light: .solarizedLight, dark: .solarizedDark,
                origin: .builtIn),
            isSelected: true, remove: nil, action: {})
        ThemeFamilyTile(
            family: ThemeFamily(
                id: "imported-synthwave", name: "SynthWave '84", dark: .dracula,
                origin: .imported(fileName: "synthwave.json")),
            isSelected: false, remove: nil, action: {})
    }
    .padding()
    .frame(width: 560)
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
