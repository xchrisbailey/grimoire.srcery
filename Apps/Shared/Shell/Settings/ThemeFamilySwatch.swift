import Bedrock
import GrimoireCore
import GrimoireEditor
import SwiftUI

/// The palette preview on a Theme family tile: a paired family on the diagonal, light
/// top-left and dark bottom-right, or a single appearance full-bleed with a quiet icon.
///
/// The swatch shows both appearances whatever the app's appearance mode is, so paired
/// families stay recognizable and the grid doesn't move when the mode changes.
struct ThemeFamilySwatch: View {
    let family: ThemeFamily

    var body: some View {
        ZStack {
            if let light = family.light, let dark = family.dark {
                Color(light.palette.page)
                    .overlay(alignment: .topLeading) {
                        ThemeFamilyAccents(theme: light).padding(Space.s2)
                    }
                Color(dark.palette.page)
                    .overlay(alignment: .bottomTrailing) {
                        ThemeFamilyAccents(theme: dark).padding(Space.s2)
                    }
                    .clipShape(DiagonalDarkHalf())
            } else if let theme = family.light ?? family.dark {
                Color(theme.palette.page)
                    .overlay(alignment: .topLeading) {
                        ThemeFamilyAccents(theme: theme).padding(Space.s2)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: theme.isDark ? "moon.fill" : "sun.max.fill")
                            .bedrockType(.caption)
                            .foregroundStyle(Color(theme.palette.ink).opacity(0.55))
                            .padding(Space.s2)
                    }
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview("Theme Family Swatch (Light)") {
    VStack(spacing: Space.s3) {
        ForEach([
            ThemeFamily(
                id: "bedrock", name: "Bedrock", light: .bedrockLight, dark: .bedrockDark, origin: .builtIn),
            ThemeFamily(id: "dracula", name: "Dracula", light: .alucard, dark: .dracula, origin: .builtIn),
            ThemeFamily(id: "github-light", name: "GitHub Light", light: .githubLight, origin: .builtIn),
        ]) { family in
            ThemeFamilySwatch(family: family)
                .frame(height: 86)
                .clipShape(.rect(cornerRadius: Radius.md))
                .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Colors.border) }
        }
    }
    .padding()
    .frame(width: 320)
    .background(Colors.bg)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Theme Family Swatch (Dark)") {
    VStack(spacing: Space.s3) {
        ForEach([
            ThemeFamily(
                id: "solarized", name: "Solarized", light: .solarizedLight, dark: .solarizedDark, origin: .builtIn),
            ThemeFamily(
                id: "imported-synthwave", name: "SynthWave '84", dark: .dracula,
                origin: .imported(fileName: "synthwave.json")),
            ThemeFamily(
                id: "rose-pine", name: "Rosé Pine", light: .rosePineDawn, dark: .rosePine,
                origin: .builtIn),
        ]) { family in
            ThemeFamilySwatch(family: family)
                .frame(height: 86)
                .clipShape(.rect(cornerRadius: Radius.md))
                .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Colors.border) }
        }
    }
    .padding()
    .frame(width: 320)
    .background(Colors.bg)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
