import Bedrock
import GrimoireCore
import SwiftUI

/// One theme: a strip of its colors, its name and where it came from, and which
/// appearance uses it.
struct ThemeRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let theme: Theme
    let isLight: Bool
    let isDark: Bool
    let allowsRemoval: Bool
    let useForLight: () -> Void
    let useForDark: () -> Void
    let remove: () -> Void

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.s2) {
                    HStack(spacing: Space.s3) {
                        swatchStrip
                        titleBlock
                    }
                    HStack(spacing: Space.s2) {
                        pill(String(localized: "Light"), isOn: isLight, action: useForLight)
                        pill(String(localized: "Dark"), isOn: isDark, action: useForDark)
                    }
                }
            } else {
                HStack(spacing: Space.s3) {
                    swatchStrip
                    titleBlock
                    Spacer(minLength: Space.s2)
                    pill(String(localized: "Light"), isOn: isLight, action: useForLight)
                    pill(String(localized: "Dark"), isOn: isDark, action: useForDark)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s3)
        .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.md))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.md)
                .strokeBorder(isLight || isDark ? Colors.primary : Colors.border)
        }
        .contextMenu {
            Button("Use for Light", action: useForLight)
            Button("Use for Dark", action: useForDark)
            if allowsRemoval, case .imported = theme.origin {
                Divider()
                Button("Remove Theme…", role: .destructive, action: remove)
            }
        }
    }

    private var swatchStrip: some View {
        HStack(spacing: Space.s0) {
            ForEach(Array(swatches.enumerated()), id: \.offset) { _, color in
                Rectangle().fill(Color(color))
            }
        }
        #if os(macOS)
        .frame(width: 110, height: 26)
        #else
        .frame(width: 72, height: 26)
        #endif
        .clipShape(.rect(cornerRadius: Radius.sm))
        .overlay { RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Colors.border) }
        .accessibilityHidden(true)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: Space.s0) {
            Text(theme.name)
                .bedrockType(.callout)
                .foregroundStyle(Colors.text)
            Text(origin)
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
        }
    }

    private var swatches: [PaletteColor] {
        let palette = theme.palette
        return [palette.page, palette.ink, palette.magic, palette.caret, palette.callout]
    }

    private var origin: String {
        switch theme.origin {
        case .builtIn: String(localized: "Built in")
        case .imported(let fileName): String(localized: "Imported from \(fileName)")
        }
    }

    private func pill(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .textCase(.uppercase)
                .bedrockType(.caption)
                .padding(.horizontal, Space.s2)
                .padding(.vertical, Space.s1)
                .foregroundStyle(isOn ? Colors.onPrimary : Colors.textMuted)
                .background(isOn ? Colors.primary : Colors.bgSubtle, in: .capsule)
                #if os(iOS)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
                #endif
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? Text("Used in \(title) mode") : Text("Use in \(title) mode"))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .help(isOn ? Text("Used in \(title) mode") : Text("Use in \(title) mode"))
    }
}

#Preview("Theme Row (Light)") {
    VStack(spacing: Space.s2) {
        ThemeRow(
            theme: .bedrockLight,
            isLight: true,
            isDark: false,
            allowsRemoval: false,
            useForLight: {},
            useForDark: {},
            remove: {})
        ThemeRow(
            theme: .latte,
            isLight: false,
            isDark: false,
            allowsRemoval: true,
            useForLight: {},
            useForDark: {},
            remove: {})
    }
    .padding()
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Theme Row (Dark)") {
    VStack(spacing: Space.s2) {
        ThemeRow(
            theme: .bedrockDark,
            isLight: false,
            isDark: true,
            allowsRemoval: false,
            useForLight: {},
            useForDark: {},
            remove: {})
        ThemeRow(
            theme: .mocha,
            isLight: false,
            isDark: false,
            allowsRemoval: true,
            useForLight: {},
            useForDark: {},
            remove: {})
    }
    .padding()
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
