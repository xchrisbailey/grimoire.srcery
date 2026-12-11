#if os(macOS)
import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers

/// New page on the Mac: the name, the creation details, and repairing a failed template source.
struct DocumentCreationMacBody: View {
    @Bindable var actions: FileActions
    let workspace: Workspace
    let validation: String?
    let confirmTitle: String
    let confirm: () -> Void
    let cancel: () -> Void
    let createEmpty: () -> Void

    @Environment(Preferences.self) private var preferences
    @FocusState private var nameFocused: Bool
    @State private var replacementSource: URL?

    private static let markdownTypes: [UTType] = [
        UTType(filenameExtension: "md") ?? .plainText, UTType(filenameExtension: "mdx") ?? .text,
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            Text(Phrase.newPage.text(in: preferences.wording)).bedrockType(.title3)
            if let plan = actions.creationPlan {
                LabeledContent("Destination", value: plan.destination.path(percentEncoded: false))
                LabeledContent("Template source", value: TemplatePathText.of(plan, in: workspace))
                if let assignment = plan.assignment {
                    LabeledContent("Owning Folder", value: TemplatePathText.of(assignment.owner, in: workspace))
                }
            }
            HStack {
                TextField("Name", text: $actions.editedCreationStem)
                    .focused($nameFocused)
                    .onSubmit(confirmUnlessReplacing)
                Text(verbatim: ".md").foregroundStyle(Colors.textMuted)
            }
            if let message = validation ?? actions.creationNotice {
                Text(message).foregroundStyle(Colors.dangerText).textSelection(.enabled)
            }
            if let source = replacementSource {
                LabeledContent("Replacement source", value: source.path(percentEncoded: false))
                Text(
                    """
                    This repairs the owning folder shown above and descendants that inherit its choice \
                    within this project folder. \
                    Nearer overrides, opt-outs, and separate project folders are excluded. \
                    Other explicit assignments using the old source are unchanged.
                    """
                )
                .bedrockType(.callout)
                HStack {
                    Button("Discard Replacement", action: discardReplacement)
                    Spacer()
                    Button("Confirm Replacement") {
                        confirmReplacement(source)
                    }
                }
            } else if actions.creationSourceFailed {
                HStack {
                    Button("Choose Replacement…", action: chooseReplacement)
                    Button("Create Empty Once", action: createEmpty)
                        .disabled(validation != nil)
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button(confirmTitle, action: confirm)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(validation != nil || replacementSource != nil)
            }
        }
        .padding(Space.s6)
        .frame(minWidth: 420, idealWidth: 520, maxWidth: 680)
        .onAppear { nameFocused = true }
    }

    /// A replacement waiting for confirmation holds the create action, so ↩ can't skip it.
    private func confirmUnlessReplacing() {
        guard replacementSource == nil else { return }
        confirm()
    }

    private func discardReplacement() {
        replacementSource = nil
    }

    private func confirmReplacement(_ source: URL) {
        replacementSource = nil
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        actions.replaceCreationSource(source, workspace: workspace)
    }

    private func chooseReplacement() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = Self.markdownTypes
        panel.directoryURL = actions.creationPlan?.destination
        panel.message = String(localized: "Choose a Markdown template source inside a project folder.")
        panel.prompt = String(localized: "Choose Replacement…")
        guard panel.runModal() == .OK, let source = panel.url else { return }
        replacementSource = source
    }
}
#endif
