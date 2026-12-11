import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

struct TemplateRecoverySection: View {
    let workspace: Workspace
    let actions: FileActions

    @State private var locatingAssignment: FolderTemplateAssignment?
    @State private var isLocatingAssignment = false
    @State private var pendingRecoveryPlan: TemplateRecoveryPlan?

    var body: some View {
        Section("Content Templates") {
            ForEach(workspace.unresolvedTemplateAssignments) { assignment in
                VStack(alignment: .leading, spacing: Space.s2) {
                    Text("Unresolved folder template assignment (inactive)")
                    Text(TemplatePathText.of(assignment.owner, in: workspace)).textSelection(.enabled)
                    switch assignment.choice {
                    case .useSource(let source):
                        Text("Template Source: \(TemplatePathText.of(source, in: workspace))").textSelection(.enabled)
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
            Button("Check Folder Template Assignments", action: checkAssignments)
                .controlSize(.small)
        }
        .fileImporter(
            isPresented: $isLocatingAssignment,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false,
            onCompletion: importFolder,
            onCancellation: cancelLocating
        )
        .alert(
            pendingRecoveryPlan?.destination == nil
                ? String(localized: "Remove Assignment") : String(localized: "Locate Folder…"),
            item: $pendingRecoveryPlan
        ) { plan in
            Button("Confirm") { confirmRecovery(plan) }
            Button("Cancel", role: .cancel) { pendingRecoveryPlan = nil }
        } message: { plan in
            Text(recoveryMessage(for: plan))
        }
    }

    private func checkAssignments() {
        workspace.refreshTemplateAssignments()
        if let error = workspace.lastError { actions.error = error }
    }

    private func importFolder(_ result: Result<[URL], any Error>) {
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
    }

    private func cancelLocating() {
        locatingAssignment = nil
        isLocatingAssignment = false
    }

    private func confirmRecovery(_ plan: TemplateRecoveryPlan) {
        pendingRecoveryPlan = nil
        do {
            try workspace.confirmTemplateRecovery(plan)
        } catch {
            actions.error = error
        }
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
                Owning folder: \(TemplatePathText.of(plan.assignment.owner, in: workspace))
                New choice location: \(newOwner)
                This changes only this explicit choice and its inherited scope in this project. \
                Nearer choices and separate project folders are unchanged. Template source references and files \
                are unchanged; a broken source still needs separate repair.
                """)
    }
}
