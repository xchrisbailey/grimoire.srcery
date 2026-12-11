import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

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

    /// The template syntax page, linked from the sheet.
    private static let syntaxGuide = URL(
        string: "https://github.com/xchrisbailey/grimoire.srcery/blob/main/docs/templates.md")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s4) {
                Text("Content Template").bedrockType(.title3)
                LabeledContent("Folder") {
                    Text(folder.path(percentEncoded: false)).textSelection(.enabled)
                }
                TemplateChoiceSummary(
                    local: localAssignment, effective: effectiveAssignment, editableSource: editableSource,
                    workspace: workspace, edit: editTemplate)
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
                    if let syntaxGuide = Self.syntaxGuide {
                        Link("Template syntax", destination: syntaxGuide).bedrockType(.callout)
                    }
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
            allowsMultipleSelection: false,
            onCompletion: importSource
        )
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

    private var choices: some View {
        #if os(macOS)
        TemplateChoiceButtons(
            inherit: inheritTemplate, chooseExisting: chooseSource, create: createSource,
            noTemplate: disableTemplate)
        #else
        TemplateChoiceButtons(inherit: inheritTemplate, chooseExisting: chooseSource, noTemplate: disableTemplate)
        #endif
    }

    private func inheritTemplate() {
        changeChoice { try workspace.inheritTemplate(in: folder) }
    }

    private func disableTemplate() {
        changeChoice { try workspace.disableTemplate(in: folder) }
    }

    private var doneButton: some View {
        Button("Done", action: close)
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
    }

    private func close() {
        dismiss()
    }

    private func editTemplate(_ source: URL) {
        actions.editTemplateAfterDismissal(source)
        dismiss()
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

    private func importSource(_ result: Result<[URL], Error>) {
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
