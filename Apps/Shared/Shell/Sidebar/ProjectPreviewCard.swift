import Bedrock
import GrimoireCore
import SwiftUI

/// How the project will look in the sidebar, as the writer edits it.
struct ProjectPreviewCard: View {
    let name: String
    let icon: String
    let color: ProjectColor
    let fallbackName: String

    var body: some View {
        HStack(spacing: Space.s3) {
            Image(systemName: icon)
                .bedrockType(.title2)
                .foregroundStyle(Color.brand(color.brandRole))
                .accessibilityHidden(true)
            Text(name.isEmpty ? fallbackName : name)
                .bedrockType(.title3)
                .foregroundStyle(Colors.text)
                .lineLimit(1)
            Spacer(minLength: Space.s0)
        }
        .padding(Space.s3)
        .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.md))
        .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Colors.border) }
        .accessibilityElement(children: .combine)
    }
}
