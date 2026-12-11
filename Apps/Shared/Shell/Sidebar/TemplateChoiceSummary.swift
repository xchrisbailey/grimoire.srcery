import GrimoireCore
import GrimoireShell
import SwiftUI

/// The folder's own content template choice and the choice in effect, as the configuration
/// sheet lists them.
struct TemplateChoiceSummary: View {
    let local: Result<FolderTemplateAssignment?, Error>
    let effective: Result<FolderTemplateAssignment?, Error>
    let editableSource: URL?
    let workspace: Workspace
    let edit: (URL) -> Void

    var body: some View {
        switch local {
        case .failure(let failure):
            Text(failure.localizedDescription).foregroundStyle(.secondary)
        case .success(.some(let assignment)):
            if assignment.state == .unresolved {
                Text("Unresolved folder template assignment (inactive)")
            }
            switch assignment.choice {
            case .useSource:
                LabeledContent("Folder Choice", value: String(localized: "Use a template"))
            case .noTemplate:
                LabeledContent("Folder Choice", value: String(localized: "No template"))
            }
        case .success(.none):
            LabeledContent("Folder Choice", value: String(localized: "Inherit"))
        }
        switch effective {
        case .failure(let failure):
            Text(failure.localizedDescription).foregroundStyle(.secondary)
        case .success(.some(let assignment)):
            if (try? local.get())?.owner == assignment.owner {
                LabeledContent("Owning Folder", value: displayPath(assignment.owner))
            } else {
                LabeledContent("Inherited From", value: displayPath(assignment.owner))
            }
            switch assignment.choice {
            case .useSource(let source):
                LabeledContent("Template Source", value: displayPath(source)).textSelection(.enabled)
                if let source = editableSource {
                    Button("Edit Template") { edit(source) }
                }
            case .noTemplate:
                Text("No template (effective choice)")
            }
        case .success(.none):
            Text("No effective content template.")
        }
    }

    private func displayPath(_ reference: FileReference) -> String {
        if let url = workspace.url(for: reference) { return url.path(percentEncoded: false) }
        let root = workspace.project?.root(reference.rootID)?.displayName ?? reference.rootID.uuidString
        return root + " [" + reference.rootID.uuidString + "]/" + reference.relativePath
    }
}
