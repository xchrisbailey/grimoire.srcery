import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// Shown in the sidebar when a synced project arrived from another device and has no
/// connected folders yet on this device.
struct NeedsFoldersView: View {
    let window: WindowState
    let folders: [SyncedFolder]

    @State private var preferences = Preferences.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s3) {
                Label("Needs its folders", systemImage: "folder.badge.questionmark")
                    .bedrockType(.callout)
                    .bold()
                    .foregroundStyle(Colors.text)

                Text(
                    """
                    This project synced from another device. Connect its folders on this device to view and edit its \
                    pages.
                    """
                )
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)

                if folders.isEmpty {
                    Button(Phrase.addFolder.text(in: preferences.wording)) {
                        window.requestBindFolders()
                    }
                    .buttonStyle(.borderedProminent)
                    #if os(macOS)
                    .controlSize(.small)
                    #endif
                } else {
                    VStack(alignment: .leading, spacing: Space.s2) {
                        ForEach(folders) { folder in
                            SyncedFolderRow(
                                folder: folder,
                                connect: { window.requestConnectSyncedFolder(folder) })
                        }
                    }
                    if folders.contains(where: { $0.iCloudRelativePath != nil }) {
                        VStack(alignment: .leading, spacing: Space.s2) {
                            Button("Choose Parent Folder…", action: window.requestGrantParentFolder)
                                .buttonStyle(.bordered)
                                #if os(macOS)
                            .controlSize(.small)
                                #endif
                            Text(
                                """
                                Or grant access to iCloud Drive or a parent folder once to connect matching folders \
                                inside it automatically.
                                """
                            )
                            .bedrockType(.caption)
                            .foregroundStyle(Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, Space.s1)
                    }
                }
            }
            .padding(Space.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview("Needs Folders (Light)") {
    let store = ProjectStore(fileURL: FileManager.default.temporaryDirectory.appending(path: "preview-projects.json"))
    let library = ProjectLibrary(store: store)
    let window = WindowState(library: library)
    NeedsFoldersView(
        window: window,
        folders: [
            SyncedFolder(id: UUID(), name: "Drafts", alias: "Book Drafts", iCloudRelativePath: "Writing/Drafts"),
            SyncedFolder(id: UUID(), name: "Research", iCloudRelativePath: nil),
        ]
    )
    .frame(width: 250, height: 320)
    .background(Colors.bg)
    .preferredColorScheme(.light)
}

#Preview("Needs Folders (Dark)") {
    let store = ProjectStore(fileURL: FileManager.default.temporaryDirectory.appending(path: "preview-projects.json"))
    let library = ProjectLibrary(store: store)
    let window = WindowState(library: library)
    NeedsFoldersView(
        window: window,
        folders: [
            SyncedFolder(id: UUID(), name: "Drafts", alias: "Book Drafts", iCloudRelativePath: "Writing/Drafts")
        ]
    )
    .frame(width: 250, height: 320)
    .background(Colors.bg)
    .preferredColorScheme(.dark)
}
