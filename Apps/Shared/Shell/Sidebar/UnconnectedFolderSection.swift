import Bedrock
import GrimoireCore
import SwiftUI

/// Sidebar list section for a synced folder that is not yet connected on this device while
/// other folders in the same project are already connected.
struct UnconnectedFolderSection: View {
    let folder: SyncedFolder
    let connect: () -> Void

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Space.s2) {
                Text("This synced folder isn’t connected on this device yet.")
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                if let relativePath = folder.iCloudRelativePath {
                    Text(relativePath.isEmpty ? String(localized: "iCloud Drive") : relativePath)
                        .bedrockType(.caption)
                        .foregroundStyle(Colors.textMuted)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Button("Connect Folder…", action: connect)
                    #if os(macOS)
                .controlSize(.small)
                    #endif
                    .accessibilityLabel(Text("Connect \(folder.displayName)"))
            }
            .padding(.vertical, Space.s1)
        } header: {
            HStack(spacing: Space.s2) {
                Text(folder.displayName)
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
                Image(systemName: "folder.badge.questionmark")
                    .foregroundStyle(Colors.textMuted)
                    .accessibilityLabel(Text("Needs folder"))
            }
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview("Unconnected Folder Section (Light)") {
    List {
        UnconnectedFolderSection(
            folder: SyncedFolder(id: UUID(), name: "Notes", iCloudRelativePath: "Writing/Notes"),
            connect: {})
    }
    .listStyle(.sidebar)
    .scrollContentBackground(.hidden)
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .light)
}

#Preview("Unconnected Folder Section (Dark)") {
    List {
        UnconnectedFolderSection(
            folder: SyncedFolder(id: UUID(), name: "Notes", iCloudRelativePath: nil),
            connect: {})
    }
    .listStyle(.sidebar)
    .scrollContentBackground(.hidden)
    .background(Colors.bg)
    .tint(Colors.primary)
    .bedrockFontSet(.geist)
    .environment(\.colorScheme, .dark)
}
