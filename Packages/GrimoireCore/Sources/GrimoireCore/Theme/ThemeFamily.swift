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
        ThemeFamily(id: "rose-pine", name: "Rosé Pine", dark: .rosePine, origin: .builtIn),
        ThemeFamily(
            id: "solarized", name: "Solarized", light: .solarizedLight, dark: .solarizedDark, origin: .builtIn),
        ThemeFamily(id: "tokyo-night", name: "Tokyo Night", dark: .tokyoNight, origin: .builtIn),
    ]

    /// A theme on its own until an importer pairs it with another (see the grouped theme
    /// picker's import work).
    static func standalone(_ theme: Theme) -> ThemeFamily {
        ThemeFamily(
            id: theme.id, name: theme.name, light: theme.isDark ? nil : theme, dark: theme.isDark ? theme : nil,
            origin: theme.origin)
    }
}
