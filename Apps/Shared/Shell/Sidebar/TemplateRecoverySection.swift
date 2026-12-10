import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#endif

struct TemplateRecoverySection: View {
    let workspace: Workspace
    let actions: FileActions

    @State private var locatingAssignment: FolderTemplateAssignment?
    @State private var isLocatingAssignment = false
    @State private var pendingRecoveryPlan: TemplateRecoveryPlan?

    var body: some View {
        Section("Content Templates") {
            ForEach(workspace.unresolvedTemplateAssignments, id: \.owner) { assignment in
                VStack(alignment: .leading, spacing: Space.s2) {
                    Text("Unresolved folder template assignment (inactive)")
                    Text(path(assignment.owner)).textSelection(.enabled)
                    switch assignment.choice {
                    case .useSource(let source):
                        Text("Template Source: \(path(source))").textSelection(.enabled)
                    case .noTemplate:
                        Text("No template")
                    }
                    HStack {
                        Button("Locate Folder…") { locate(assignment) }
                        Button("Remove Assignment") { recover(assignment, locating: nil) }
                    }
                }
                .bedrockType(.callout)
                .controlSize(.small)
            }
            Button("Check Folder Template Assignments") {
                workspace.refreshTemplateAssignments()
                if let error = workspace.lastError { actions.error = error }
            }
            .controlSize(.small)
        }
        .fileImporter(
            isPresented: $isLocatingAssignment,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false,
            onCompletion: { result in
                guard let assignment = locatingAssignment else { return }
                locatingAssignment = nil
                isLocatingAssignment = false
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    recover(assignment, locating: url)
                case .failure(let error):
                    actions.error = error
                }
            },
            onCancellation: {
                locatingAssignment = nil
                isLocatingAssignment = false
            }
        )
        .alert(
            pendingRecoveryPlan?.destination == nil
                ? String(localized: "Remove Assignment") : String(localized: "Locate Folder…"),
            isPresented: Binding(
                get: { pendingRecoveryPlan != nil },
                set: { if !$0 { pendingRecoveryPlan = nil } }),
            presenting: pendingRecoveryPlan
        ) { plan in
            Button("Confirm") {
                pendingRecoveryPlan = nil
                do {
                    try workspace.confirmTemplateRecovery(plan)
                } catch {
                    actions.error = error
                }
            }
            Button("Cancel", role: .cancel) {
                pendingRecoveryPlan = nil
            }
        } message: { plan in
            Text(recoveryMessage(for: plan))
        }
    }

    private func path(_ reference: FileReference) -> String {
        templateRecoveryPath(reference, workspace: workspace)
    }

    private func locate(_ assignment: FolderTemplateAssignment) {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose the owning folder inside an accessible project folder.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        recover(assignment, locating: url)
        #else
        locatingAssignment = assignment
        isLocatingAssignment = true
        #endif
    }

    private func recover(_ assignment: FolderTemplateAssignment, locating destination: URL?) {
        do {
            pendingRecoveryPlan = try workspace.prepareTemplateRecovery(assignment, locating: destination)
        } catch {
            actions.error = error
        }
    }

    private func recoveryMessage(for plan: TemplateRecoveryPlan) -> String {
        let newOwner = plan.destination?.path(percentEncoded: false) ?? String(localized: "Inherit")
        return String(
            localized:
                """
                Owning folder: \(path(plan.assignment.owner))
                New choice location: \(newOwner)
                This changes only this explicit choice and its inherited scope in this project. \
                Nearer choices and separate project folders are unchanged. Template source references and files \
                are unchanged; a broken source still needs separate repair.
                """)
    }
}

@MainActor func templateRecoveryPath(_ reference: FileReference, workspace: Workspace) -> String {
    if let url = workspace.url(for: reference) { return url.path(percentEncoded: false) }
    let root = workspace.project?.root(reference.rootID)?.displayName ?? reference.rootID.uuidString
    return root + " [" + reference.rootID.uuidString + "]/" + reference.relativePath
}
