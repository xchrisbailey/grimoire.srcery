import Bedrock
import GrimoireShell
import SwiftUI

/// Above the page: alt text written for an image, to add or leave.
struct AltTextBar: View {
    let offer: AltTextOffer
    let window: WindowState

    var body: some View {
        HStack(spacing: Space.s2) {
            Image(systemName: "photo")
                .foregroundStyle(Colors.primary)
                .accessibilityHidden(true)
            if let alt = offer.alt {
                Text("Alt text for \(offer.image.lastPathComponent): “\(alt)”")
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Add", action: window.acceptAltText)
                    .keyboardShortcut(.defaultAction)
            } else {
                Text("Describing \(offer.image.lastPathComponent)…")
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
                Spacer()
                ProgressView().controlSize(.small)
            }
            Button("Not now", action: window.dismissAltTextOffer)
        }
        .controlSize(.small)
        .padding(.horizontal, Space.s4)
        .padding(.vertical, Space.s2)
        .background(Colors.primarySubtle)
        .overlay(alignment: .bottom) { Divider() }
    }
}
