import Bedrock
import GrimoireCore
import SwiftUI

/// The Theme families as a direct-selection grid: three columns on macOS and two on iOS,
/// dropping to fewer at accessibility text sizes so family names stay legible.
struct ThemeFamilyGrid: View {
    let families: [ThemeFamily]
    let activeFamilyID: ThemeFamily.ID
    /// Removal for families imported from VS Code, or nil where importing isn't available.
    let remove: ((ThemeFamily) -> Void)?
    let select: (ThemeFamily) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        LazyVGrid(columns: columns, spacing: Space.s3) {
            ForEach(families) { family in
                ThemeFamilyTile(
                    family: family,
                    isSelected: family.id == activeFamilyID,
                    remove: removal(for: family),
                    action: { select(family) })
            }
        }
    }

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: Space.s3, alignment: .top),
            count: columnCount)
    }

    private var columnCount: Int {
        #if os(macOS)
        dynamicTypeSize.isAccessibilitySize ? 2 : 3
        #else
        dynamicTypeSize.isAccessibilitySize ? 1 : 2
        #endif
    }

    /// Only an imported family can be removed; a built-in one has nothing to take away.
    private func removal(for family: ThemeFamily) -> (() -> Void)? {
        guard let remove, case .imported = family.origin else { return nil }
        return { remove(family) }
    }
}

#Preview("Theme Family Grid (Light)") {
    ScrollView {
        ThemeFamilyGrid(
            families: [
                ThemeFamily(
                    id: "bedrock", name: "Bedrock", light: .bedrockLight, dark: .bedrockDark,
                    origin: .builtIn),
                ThemeFamily(
                    id: "catppuccin-mocha", name: "Catppuccin Mocha", light: .latte, dark: .mocha,
                    origin: .builtIn),
                ThemeFamily(
                    id: "dracula", name: "Dracula", light: .alucard, dark: .dracula, origin: .builtIn),
                ThemeFamily(
                    id: "github", name: "GitHub", light: .githubLight, dark: .githubDark,
                    origin: .builtIn),
                ThemeFamily(
                    id: "solarized", name: "Solarized", light: .solarizedLight, dark: .solarizedDark,
                    origin: .builtIn),
                ThemeFamily(
                    id: "imported-pair-ayu", name: "Ayu", light: .latte, dark: .frappe,
                    origin: .imported(fileName: "ayu.vsix")),
            ],
            activeFamilyID: "bedrock",
            remove: { _ in },
            select: { _ in }
        )
        .padding(Space.s5)
    }
    .frame(width: 600, height: 620)
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Theme Family Grid (Dark)") {
    ScrollView {
        ThemeFamilyGrid(
            families: [
                ThemeFamily(
                    id: "bedrock", name: "Bedrock", light: .bedrockLight, dark: .bedrockDark,
                    origin: .builtIn),
                ThemeFamily(
                    id: "catppuccin-mocha", name: "Catppuccin Mocha", light: .latte, dark: .mocha,
                    origin: .builtIn),
                ThemeFamily(
                    id: "dracula", name: "Dracula", light: .alucard, dark: .dracula, origin: .builtIn),
                ThemeFamily(
                    id: "one-dark", name: "Atom One", light: .oneLight, dark: .oneDark, origin: .builtIn),
                ThemeFamily(
                    id: "rose-pine", name: "Rosé Pine", light: .rosePineDawn, dark: .rosePine,
                    origin: .builtIn),
                ThemeFamily(
                    id: "tokyo-night", name: "Tokyo Night", light: .tokyoNightDay, dark: .tokyoNight,
                    origin: .builtIn),
                ThemeFamily(
                    id: "imported-synthwave", name: "SynthWave '84", dark: .mocha,
                    origin: .imported(fileName: "synthwave.json")),
            ],
            activeFamilyID: "catppuccin-mocha",
            remove: { _ in },
            select: { _ in }
        )
        .padding(Space.s5)
    }
    .frame(width: 600, height: 620)
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
