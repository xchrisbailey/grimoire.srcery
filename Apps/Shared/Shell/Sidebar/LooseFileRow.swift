import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

struct LooseFileRow: View {
    let file: BoundFile
    let workspace: Workspace
    let actions: FileActions
    var onBrowseVersions: ((URL) -> Void)?

    var body: some View {
        let url = file.url
        row(url)
            .tag(url ?? Self.unavailableTag(for: file))
            .selectionDisabled(url == nil)
    }

    /// A non-nil tag for an unavailable file, so an empty selection can't match it.
    private static func unavailableTag(for file: BoundFile) -> URL {
        URL(filePath: "/.grimoire-unavailable/\(file.id.uuidString)")
    }

    private func row(_ url: URL?) -> some View {
        HStack(spacing: Space.s2) {
            Label {
                Text(file.name)
                    .bedrockType(.callout)
                    .lineLimit(1)
            } icon: {
                Image(systemName: url == nil ? "exclamationmark.triangle.fill" : "doc.text")
                    .foregroundStyle(url == nil ? Colors.warning : Colors.textMuted)
            }
            Spacer(minLength: Space.s1)
            Text(url == nil ? String(localized: "Unavailable") : (url?.pathExtension.lowercased() ?? ""))
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
        }
        .help(Text(url?.path(percentEncoded: false) ?? file.file.lastKnownPath))
        .contextMenu {
            if let url, let onBrowseVersions {
                Button("Browse Versions…", systemImage: "clock.arrow.circlepath") { onBrowseVersions(url) }
            }
            #if os(macOS)
            if let url {
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            #endif
            Button("Remove from List") { Task { await actions.removeLooseFile(file, from: workspace) } }
        }
    }
}
