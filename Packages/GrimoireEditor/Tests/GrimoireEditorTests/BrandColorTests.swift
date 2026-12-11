import GrimoireCore
import SwiftUI
import Testing

@testable import GrimoireEditor

@Suite struct BrandColorTests {
    private let light = PaletteColor(hex: 0x112233)
    private let dark = PaletteColor(hex: 0xAABBCC)

    /// The style resolves to the light palette in light mode and the dark one in dark mode,
    /// whichever platform it renders on.
    @Test func resolvesToThePaletteColorForTheAppearance() {
        let style = BrandColor(light: light, dark: dark)
        var environment = EnvironmentValues()
        environment.colorScheme = .light
        #expect(style.resolve(in: environment).resolve(in: environment) == Color(light).resolve(in: environment))
        environment.colorScheme = .dark
        #expect(style.resolve(in: environment).resolve(in: environment) == Color(dark).resolve(in: environment))
    }
}
