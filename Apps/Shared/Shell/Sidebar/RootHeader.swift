import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

struct RootHeader: View {
    let folder: BoundFolder
    let workspace: Workspace
    let actions: FileActions
    let regrant: () -> Void

    @Environment(Preferences.self) private var preferences

    var body: some View {
        HStack(spacing: Space.s2) {
            Text(folder.root.displayName)
                .bedrockType(.callout)
                .foregroundStyle(Colors.textMuted)
            if folder.status == .needsAccess {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Colors.warning)
                    .accessibilityLabel(Text("Needs access"))
                    .help(Text("Needs access"))
            }
            Spacer(minLength: Space.s1)
            Text(abbreviatedLocation)
                .bedrockType(.caption)
                .foregroundStyle(Colors.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
        }
        .contentShape(.rect)
        .contextMenu {
            if let url = folder.url {
                FolderMenu(url: url, workspace: workspace, actions: actions)
                Divider()
            }
            if folder.root.alias == nil {
                Button("Set Alias…") { actions.startAlias(folder.root) }
            } else {
                Button("Rename Alias…") { actions.startAlias(folder.root) }
                Button("Remove Alias", action: removeAlias)
            }
            Divider()
            Button("Grant Access…", action: regrant)
            Button(Phrase.removeFolder.text(in: preferences.wording)) { actions.unbind(folder, from: workspace) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = folder.url else { return false }
            return actions.move(urls, into: url, workspace: workspace)
        }
    }

    private func removeAlias() {
        do {
            try workspace.setAlias("", of: folder.id)
        } catch {
            actions.error = error
        }
    }

    /// Where the folder lives. An aliased folder's own name is part of it, since the
    /// alias hides it.
    private var abbreviatedLocation: String {
        let url = folder.url ?? folder.root.lastKnownURL
        let location = (folder.root.alias == nil ? url.deletingLastPathComponent() : url).path(percentEncoded: false)
        let home = Self.userHome
        let trimmed = location.hasSuffix("/") && location.count > 1 ? String(location.dropLast()) : location
        if trimmed == home { return "~" }
        if trimmed.hasPrefix(home + "/") { return "~" + trimmed.dropFirst(home.count) }
        return trimmed
    }

    /// The real home folder; inside the sandbox `NSHomeDirectory()` is the container.
    private static let userHome: String = {
        guard let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir else { return NSHomeDirectory() }
        return String(cString: dir)
    }()
}
