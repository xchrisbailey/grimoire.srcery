import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

struct DocumentCreationSheet: View {
    @Bindable var actions: FileActions
    let workspace: Workspace
    @FocusState private var nameFocused: Bool
    @State private var replacementSource: URL?
    @State private var isChoosingReplacement = false
    @State private var preferences = Preferences.shared

    private static let markdownTypes: [UTType] = [
        UTType(filenameExtension: "md") ?? .plainText, UTType(filenameExtension: "mdx") ?? .text,
    ]

    private var validation: String? {
        guard actions.creationNameEdited else { return nil }
        do {
            try DocumentNameError.validate(actions.creationStem)
            return nil
        } catch { return error.localizedDescription }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            Text(Phrase.newPage.text(in: preferences.wording)).bedrockType(.title3)
            if let plan = actions.creationPlan {
                LabeledContent("Destination", value: plan.destination.path)
                LabeledContent("Template source", value: sourcePath(plan))
                if let assignment = plan.assignment {
                    LabeledContent("Owning Folder", value: ownerPath(assignment.owner))
                }
            }
            HStack {
                TextField(
                    "Name",
                    text: Binding(
                        get: { actions.creationStem },
                        set: {
                            actions.creationStem = $0
                            actions.creationNameEdited = true
                        })
                )
                .focused($nameFocused)
                .onSubmit { confirm() }
                Text(verbatim: ".md").foregroundStyle(Colors.textMuted)
            }
            if let message = validation ?? actions.creationNotice {
                Text(message).foregroundStyle(Colors.dangerText).textSelection(.enabled)
            }
            if let source = replacementSource {
                LabeledContent("Replacement source", value: source.path)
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
                    Button("Discard Replacement") { replacementSource = nil }
                    Spacer()
                    Button("Confirm Replacement") {
                        replacementSource = nil
                        let accessing = source.startAccessingSecurityScopedResource()
                        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
                        actions.replaceCreationSource(source, workspace: workspace)
                    }
                }
            } else if actions.creationSourceFailed {
                HStack {
                    Button("Choose Replacement…", action: chooseReplacement)
                    Button("Create Empty Once") {
                        actions.confirmCreation(workspace: workspace, recovery: .createEmptyOnce)
                    }
                    .disabled(validation != nil)
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { actions.cancelCreation(workspace: workspace) }
                    .keyboardShortcut(.cancelAction)
                Button(
                    actions.creationSourceFailed || actions.creationAttemptFailed
                        ? String(localized: "Retry") : String(localized: "Create")
                ) { confirm() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction).disabled(validation != nil || replacementSource != nil)
            }
        }
        .padding(Space.s6)
        #if os(macOS)
        .frame(width: 520)
        #else
        .frame(maxWidth: 520)
        #endif
        .onAppear { nameFocused = true }
        .fileImporter(
            isPresented: $isChoosingReplacement,
            allowedContentTypes: Self.markdownTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                replacementSource = urls.first
            case .failure(let error):
                actions.error = error
            }
        }
    }

    private func confirm() {
        guard validation == nil, replacementSource == nil else { return }
        actions.confirmCreation(workspace: workspace)
    }

    private func chooseReplacement() {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = Self.markdownTypes
        panel.directoryURL = actions.creationPlan?.destination
        panel.message = String(localized: "Choose a Markdown template source inside a project folder.")
        panel.prompt = String(localized: "Choose Replacement…")
        guard panel.runModal() == .OK, let source = panel.url else { return }
        replacementSource = source
        #else
        isChoosingReplacement = true
        #endif
    }

    private func ownerPath(_ owner: FileReference) -> String {
        workspace.url(for: owner)?.path ?? "[" + owner.rootID.uuidString + "]/" + owner.relativePath
    }

    private func sourcePath(_ plan: DocumentCreationPlan) -> String {
        if let source = plan.source { return source.path }
        if case .useSource(let reference) = plan.assignment?.choice { return ownerPath(reference) }
        return String(localized: "No template")
    }
}

struct DocumentCreationPrompt: ViewModifier {
    @Bindable var actions: FileActions
    let workspace: Workspace?

    func body(content: Content) -> some View {
        content.sheet(
            isPresented: Binding(
                get: { actions.creationPlan != nil },
                set: {
                    if !$0, let workspace { actions.cancelCreation(workspace: workspace) }
                }),
            onDismiss: { actions.creationDismissed() },
            content: {
                if let workspace { DocumentCreationSheet(actions: actions, workspace: workspace) }
            })
    }
}
