import Foundation

/// A selectable entry in Appearance settings: either a paired light and dark **Theme** or a
/// single-appearance **Theme** that fills both slots.
public struct ThemeFamily: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let light: Theme?
    public let dark: Theme?
    public let origin: Theme.Origin

    public init(id: String, name: String, light: Theme? = nil, dark: Theme? = nil, origin: Theme.Origin) {
        self.id = id
        self.name = name
        self.light = light
        self.dark = dark
        self.origin = origin
    }

    public var isPaired: Bool { light != nil && dark != nil }

    /// The theme used in light mode: the light theme, or the only theme there is.
    public var lightTheme: Theme? { light ?? dark }
    /// The theme used in dark mode: the dark theme, or the only theme there is.
    public var darkTheme: Theme? { dark ?? light }
}

extension ThemeFamily {
    /// Built-in families in display order: Bedrock, the three Catppuccin pairs, then the rest
    /// alphabetically. Catppuccin's dark flavors each pair with Latte.
    static let builtIn: [ThemeFamily] = [
        ThemeFamily(id: "bedrock", name: "Bedrock", light: .bedrockLight, dark: .bedrockDark, origin: .builtIn),
        ThemeFamily(
            id: "catppuccin-mocha", name: "Catppuccin Mocha", light: .latte, dark: .mocha, origin: .builtIn),
        ThemeFamily(
            id: "catppuccin-frappe", name: "Catppuccin Frappé", light: .latte, dark: .frappe, origin: .builtIn),
        ThemeFamily(
            id: "catppuccin-macchiato", name: "Catppuccin Macchiato", light: .latte, dark: .macchiato,
            origin: .builtIn),
        ThemeFamily(id: "dracula", name: "Dracula", dark: .dracula, origin: .builtIn),
        ThemeFamily(id: "github", name: "GitHub", light: .githubLight, dark: .githubDark, origin: .builtIn),
        ThemeFamily(id: "gruvbox", name: "Gruvbox", light: .gruvboxLight, dark: .gruvboxDark, origin: .builtIn),
        ThemeFamily(id: "nord", name: "Nord", dark: .nord, origin: .builtIn),
        ThemeFamily(id: "one-dark", name: "One Dark", dark: .oneDark, origin: .builtIn),
        ThemeFamily(id: "rose-pine", name: "Rosé Pine", light: .rosePineDawn, dark: .rosePine, origin: .builtIn),
        ThemeFamily(
            id: "solarized", name: "Solarized", light: .solarizedLight, dark: .solarizedDark, origin: .builtIn),
        ThemeFamily(
            id: "tokyo-night", name: "Tokyo Night", light: .tokyoNightDay, dark: .tokyoNight, origin: .builtIn),
    ]

    /// A theme on its own.
    static func standalone(_ theme: Theme) -> ThemeFamily {
        ThemeFamily(
            id: theme.id, name: theme.name, light: theme.isDark ? nil : theme, dark: theme.isDark ? theme : nil,
            origin: theme.origin)
    }

    /// Imported themes as families, sorted by localized standard name. A `.vsix` origin
    /// contributing exactly one light and one dark theme pairs them; every other imported
    /// theme stays standalone.
    static func imported(_ themes: [Theme]) -> [ThemeFamily] {
        var families: [ThemeFamily] = []
        var pairedIDs: Set<String> = []
        for group in Dictionary(grouping: themes, by: \.origin).values {
            guard let first = group.first, case .imported(let fileName) = first.origin,
                (fileName as NSString).pathExtension.lowercased() == "vsix"
            else { continue }
            let lights = group.filter { !$0.isDark }
            let darks = group.filter(\.isDark)
            guard lights.count == 1, darks.count == 1 else { continue }
            let (light, dark) = (lights[0], darks[0])
            pairedIDs.formUnion([light.id, dark.id])
            families.append(
                ThemeFamily(
                    id: "imported-pair-\(light.id)-\(dark.id)",
                    name: pairedName(light: light, dark: dark, fileName: fileName), light: light, dark: dark,
                    origin: first.origin))
        }
        families += themes.filter { !pairedIDs.contains($0.id) }.map(ThemeFamily.standalone)
        return families.sorted {
            switch $0.name.localizedStandardCompare($1.name) {
            case .orderedAscending: return true
            case .orderedDescending: return false
            case .orderedSame: return $0.id < $1.id
            }
        }
    }

    /// A paired import's name: the two display names with their light or dark marker removed
    /// when what remains agrees, else the `.vsix` file's base name.
    private static func pairedName(light: Theme, dark: Theme, fileName: String) -> String {
        if let lightName = appearanceMarkerRemoved(from: light.name),
            let darkName = appearanceMarkerRemoved(from: dark.name),
            lightName.compare(darkName, options: .caseInsensitive) == .orderedSame
        {
            return lightName
        }
        return (fileName as NSString).deletingPathExtension
    }

    /// `name` without its leading or trailing light/dark marker, or nil when it has none.
    private static func appearanceMarkerRemoved(from name: String) -> String? {
        let words = name.split { $0.isWhitespace || "-–—()[]+_".contains($0) }
        guard words.count > 1 else { return nil }
        func isMarker(_ word: Substring) -> Bool {
            let marker = word.lowercased()
            return marker == "light" || marker == "dark"
        }
        let remainder: ArraySlice<Substring>
        if isMarker(words[words.count - 1]) {
            remainder = words.dropLast()
        } else if isMarker(words[0]) {
            remainder = words.dropFirst()
        } else {
            return nil
        }
        return remainder.isEmpty ? nil : remainder.joined(separator: " ")
    }
}
