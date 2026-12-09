import Bedrock
import GrimoireCore
import SwiftUI

/// One unconnected synced folder card shown in `NeedsFoldersView`.
struct SyncedFolderRow: View {
    let folder: SyncedFolder
    let connect: () -> Void

    var body: some View {
        HStack(spacing: Space.s2) {
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(folder.displayName)
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.text)
                    .lineLimit(1)
                if let relativePath = folder.iCloudRelativePath {
                    Text(relativePath.isEmpty ? String(localized: "iCloud Drive") : relativePath)
                        .bedrockType(.caption)
                        .foregroundStyle(Colors.textMuted)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            Spacer(minLength: Space.s2)
            Button("Connect…", action: connect)
                .buttonStyle(.bordered)
                #if os(macOS)
            .controlSize(.small)
                #endif
                .accessibilityLabel(Text("Connect \(folder.displayName)"))
        }
        .padding(Space.s2)
        .background(Colors.bgSurface, in: .rect(cornerRadius: Radius.md))
        .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Colors.border) }
    }
}

#Preview("Synced Folder Row (Light)") {
    SyncedFolderRow(
        folder: SyncedFolder(id: UUID(), name: "Drafts", alias: "Book Drafts", iCloudRelativePath: "Writing/Drafts"),
        connect: {}
    )
    .padding()
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Synced Folder Row (Dark)") {
    SyncedFolderRow(
        folder: SyncedFolder(id: UUID(), name: "Research", iCloudRelativePath: ""),
        connect: {}
    )
    .padding()
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
