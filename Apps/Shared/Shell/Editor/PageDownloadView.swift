import Bedrock
import GrimoireShell
import SwiftUI

/// Progress and retry state shown in the editor area while opening an undownloaded page.
struct PageDownloadView: View {
    let state: PageDownloadState
    let onCancel: @MainActor () -> Void
    let onRetry: @MainActor () -> Void

    var body: some View {
        switch state {
        case .downloading(_, let name):
            ContentUnavailableView {
                VStack(spacing: Space.s3) {
                    ProgressView()
                        .controlSize(.large)
                        .accessibilityHidden(true)
                    Text(name)
                        .bedrockType(.title3)
                        .foregroundStyle(Colors.text)
                }
            } description: {
                Text("Downloading from iCloud…")
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
            } actions: {
                Button("Cancel", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Colors.bg)
        case .failed(_, let name, let message):
            ContentUnavailableView {
                Label {
                    Text("Couldn’t Download “\(name)”")
                        .bedrockType(.title3)
                } icon: {
                    Image(systemName: "icloud.and.arrow.down")
                        .foregroundStyle(Colors.textMuted)
                }
            } description: {
                Text(message)
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
            } actions: {
                Button("Retry", action: onRetry)
                    .buttonStyle(.borderedProminent)
                Button("Cancel", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Colors.bg)
        }
    }
}

#Preview("Downloading (Light)") {
    PageDownloadView(
        state: .downloading(url: URL(filePath: "/tmp/potions.md"), name: "potions.md"),
        onCancel: {},
        onRetry: {}
    )
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Downloading (Dark)") {
    PageDownloadView(
        state: .downloading(url: URL(filePath: "/tmp/potions.md"), name: "potions.md"),
        onCancel: {},
        onRetry: {}
    )
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}

#Preview("Failed (Light)") {
    PageDownloadView(
        state: .failed(
            url: URL(filePath: "/tmp/potions.md"),
            name: "potions.md",
            message: "The Internet connection appears to be offline."),
        onCancel: {},
        onRetry: {}
    )
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Failed (Dark)") {
    PageDownloadView(
        state: .failed(
            url: URL(filePath: "/tmp/potions.md"),
            name: "potions.md",
            message: "The Internet connection appears to be offline."),
        onCancel: {},
        onRetry: {}
    )
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
