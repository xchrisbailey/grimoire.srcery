import Bedrock
import GrimoireCore
import GrimoireEditor
import SwiftUI

/// A theme's syntax colors as four small capsules: heading, link, string and caret, the
/// roles that tell palettes apart at a glance.
struct ThemeFamilyAccents: View {
    let theme: Theme

    var body: some View {
        HStack(spacing: Space.s1) {
            capsule(theme.palette.magic)
            capsule(theme.palette.link)
            capsule(theme.palette.string)
            capsule(theme.palette.caret)
        }
        .accessibilityHidden(true)
    }

    private func capsule(_ color: PaletteColor) -> some View {
        Capsule()
            .fill(Color(color))
            .frame(width: 10, height: 4)
    }
}
