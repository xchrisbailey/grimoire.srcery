import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#endif

struct ContentTemplateSheet: View {
    let folder: URL
    let workspace: Workspace
    let actions: FileActions
    @Environment(\.dismiss) private var dismiss
    @State private var failure: AssignmentFailure?
    @State private var localAssignment: Result<FolderTemplateAssignment?, Error> = .success(nil)
    @State private var effectiveAssignment: Result<FolderTemplateAssignment?, Error> = .success(nil)
    @State private var editableSource: URL?
    @State private var isChoosingSource = false

    private static let markdownTypes: [UTType] = [
        UTType(filenameExtension: "md") ?? .plainText, UTType(filenameExtension: "mdx") ?? .text,
    ]

    private static let syntaxGuide = URL(
        string: "https://github.com/xchrisbailey/grimoire.srcery/blob/main/docs/templates.md")!

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s4) {
                Text("Content Template").bedrockType(.title3)
                LabeledContent("Folder") {
                    Text(folder.path(percentEncoded: false)).textSelection(.enabled)
                }
                localChoice
                effectiveChoice
                Text("This choice applies to this folder and its descendants within this project folder.")
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
                VStack(alignment: .leading, spacing: Space.s1) {
                    Text(
                        """
                        Templates can use {title}, {filename}, {date} and {time}. \
                        Add :yaml, as in {title:yaml}, for a quoted frontmatter value.
                        """
                    )
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
                    Link("Template syntax", destination: Self.syntaxGuide).bedrockType(.callout)
                }
                actionRow
            }
            .padding(Space.s6)
        }
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 560, maxWidth: 700, minHeight: 280, idealHeight: 440)
        #else
        .frame(maxWidth: 560)
        #endif
        .onAppear(perform: refreshChoices)
        .onChange(of: workspace.project) { refreshChoices() }
        .fileImporter(
            isPresented: $isChoosingSource,
            allowedContentTypes: Self.markdownTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let source = urls.first else { return }
                let accessing = source.startAccessingSecurityScopedResource()
                defer { if accessing { source.stopAccessingSecurityScopedResource() } }
                assignSource(source)
            case .failure(let error):
                failure = AssignmentFailure(error: error)
            }
        }
        .alert(failure?.error.localizedDescription ?? "", item: $failure) { failure in
            if let source = failure.unassignedSource {
                Button("Open Created Source") {
                    actions.openTemplateAfterDismissal(source, workspace: workspace)
                    dismiss()
                }
            }
        } message: { failure in
            if let source = failure.unassignedSource {
                Text(
                    """
                    The empty source was created at \(source.url.path(percentEncoded: false)), but its assignment \
                    was not saved. The previous choice is unchanged. After fixing project settings, use \
                    Choose Existing File… to assign this source; do not create it again.
                    """
                )
            }
        }
    }

    /// Side by side when there's room; the choices stack above Done at narrow widths.
    private var actionRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s3) {
                choices
                Spacer(minLength: Space.s3)
                doneButton
            }
            VStack(alignment: .leading, spacing: Space.s2) {
                choices
                doneButton
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    @ViewBuilder private var choices: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s2) { choiceButtons }
            VStack(alignment: .leading, spacing: Space.s2) { choiceButtons }
        }
    }

    @ViewBuilder private var choiceButtons: some View {
        Button("Inherit") { changeChoice { try workspace.inheritTemplate(in: folder) } }
        Menu("Use a template") {
            Button("Choose Existing File…", action: chooseSource)
            #if os(macOS)
            Button("Create Template…", action: createSource)
            #endif
        }
        Button("No template") { changeChoice { try workspace.disableTemplate(in: folder) } }
    }

    private var doneButton: some View {
        Button("Done") { dismiss() }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
    }

    @ViewBuilder private var localChoice: some View {
        switch localAssignment {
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
    }

    @ViewBuilder private var effectiveChoice: some View {
        switch effectiveAssignment {
        case .failure(let failure):
            Text(failure.localizedDescription).foregroundStyle(.secondary)
        case .success(.some(let assignment)):
            let local = try? localAssignment.get()
            if local?.owner == assignment.owner {
                LabeledContent("Owning Folder", value: displayPath(assignment.owner))
            } else {
                LabeledContent("Inherited From", value: displayPath(assignment.owner))
            }
            switch assignment.choice {
            case .useSource(let source):
                LabeledContent("Template Source", value: displayPath(source)).textSelection(.enabled)
                if let source = editableSource {
                    Button("Edit Template") {
                        actions.editTemplateAfterDismissal(source)
                        dismiss()
                    }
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

    private func changeChoice(_ edit: () throws -> Void) {
        failure = nil
        do { try edit() } catch { failure = AssignmentFailure(error: error) }
    }

    private func refreshChoices() {
        // Inspection refreshes bound-root access; do that on events, not during view evaluation.
        localAssignment = Result(catching: { try workspace.templateAssignment(for: folder) })
        effectiveAssignment = Result(catching: { try workspace.effectiveTemplateAssignment(for: folder) })
        editableSource = (try? effectiveAssignment.get()).flatMap { try? workspace.templateSourceURL(for: $0) }
    }

    private func chooseSource() {
        failure = nil
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = Self.markdownTypes
        panel.directoryURL = folder
        panel.message = String(localized: "Choose a Markdown template source inside a project folder.")
        panel.prompt = String(localized: "Use Template")
        guard panel.runModal() == .OK, let source = panel.url else { return }
        assignSource(source)
        #else
        isChoosingSource = true
        #endif
    }

    private func assignSource(_ source: URL) {
        do {
            try workspace.assignTemplate(source, to: folder)
        } catch {
            failure = AssignmentFailure(error: error)
        }
    }

    /// An assignment failure, with the created source it may have left unassigned.
    private struct AssignmentFailure {
        var error: Error
        var unassignedSource: PublishedDocument?
    }

    #if os(macOS)
    private func createSource() {
        failure = nil
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = false
        panel.directoryURL = folder
        panel.nameFieldStringValue = "Template.md"
        panel.prompt = String(localized: "Create Template")
        panel.message = String(
            localized:
                """
                Create an empty Markdown template source inside a project folder. \
                Existing files are never replaced; a numbered name is used instead.
                """
        )
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            guard url.pathExtension.lowercased() == "md" else { throw TemplateAssignmentError.ineligibleSource }
            let plan = try workspace.prepareTemplateSource(in: url.deletingLastPathComponent(), assigningTo: folder)
            switch workspace.createTemplateSource(plan, named: url.deletingPathExtension().lastPathComponent) {
            case .assigned(let source):
                actions.openTemplateAfterDismissal(source, workspace: workspace)
                dismiss()
            case .unassigned(let source, let error):
                workspace.refresh(of: source.url)
                failure = AssignmentFailure(error: error, unassignedSource: source)
            case .failed(let error):
                failure = AssignmentFailure(error: error)
            case .cancelled:
                break
            }
        } catch {
            failure = AssignmentFailure(error: error)
        }
    }
    #endif
}
