import GrimoireCore
import SwiftUI

extension Color {
    /// A colour for one brand role from the chosen themes, following the appearance the view
    /// shows in: the light theme in light mode, the dark theme in dark mode. `Color.brand(\.magic)`.
    ///
    /// Reading it in a view's body ties the view to the theme library, so the view redraws
    /// when a theme changes.
    @MainActor
    public static func brand(_ role: KeyPath<BrandPalette, PaletteColor>) -> BrandColor {
        let themes = ThemeLibrary.shared
        return BrandColor(
            light: themes.lightTheme.palette[keyPath: role], dark: themes.darkTheme.palette[keyPath: role])
    }

    /// One fixed palette color, for views that render a specific theme.
    public init(_ color: PaletteColor) {
        self.init(.sRGB, red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
    }
}

/// A brand role's light and dark palette values, resolved against the appearance the view shows
/// in. One implementation for both apps, so neither platform converts through its own colours.
public struct BrandColor: ShapeStyle {
    public var light: PaletteColor
    public var dark: PaletteColor

    public init(light: PaletteColor, dark: PaletteColor) {
        self.light = light
        self.dark = dark
    }

    public func resolve(in environment: EnvironmentValues) -> Color {
        Color(environment.colorScheme == .dark ? dark : light)
    }
}
