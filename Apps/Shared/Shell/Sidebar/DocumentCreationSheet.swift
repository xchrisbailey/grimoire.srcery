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
    @State private var stem = ""
    @State private var replacementSource: URL?
    @State private var isChoosingReplacement = false
    @State private var preferences = Preferences.shared

    private static let markdownTypes: [UTType] = [
        UTType(filenameExtension: "md") ?? .plainText, UTType(filenameExtension: "mdx") ?? .text,
    ]

    private var validation: String? {
        guard actions.creationNameEdited else { return nil }
        do {
            try DocumentNameError.validate(stem)
            return nil
        } catch { return error.localizedDescription }
    }

    private var confirmTitle: String {
        actions.creationSourceFailed || actions.creationAttemptFailed
            ? String(localized: "Retry")
            : String(localized: "Create")
    }

    var body: some View {
        Group {
            #if os(iOS)
            iOSBody
            #else
            macOSBody
            #endif
        }
        .onAppear {
            stem = actions.creationStem
            nameFocused = true
        }
        .onChange(of: stem) { _, newValue in
            guard newValue != actions.creationStem else { return }
            actions.creationStem = newValue
            actions.creationNameEdited = true
        }
        .onChange(of: actions.creationStem) { _, newValue in
            if stem != newValue { stem = newValue }
        }
        .fileImporter(
            isPresented: $isChoosingReplacement,
            allowedContentTypes: Self.markdownTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                replacementSource = urls.first
            case .failure(let error):
                actions.creationNotice = error.localizedDescription
            }
        }
    }

    #if os(iOS)
    private var iOSBody: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    HStack {
                        TextField("Name", text: $stem)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit(confirm)
                        Text(verbatim: ".md")
                            .foregroundStyle(Colors.textMuted)
                    }
                    if let message = validation ?? actions.creationNotice {
                        Text(message)
                            .bedrockType(.callout)
                            .foregroundStyle(Colors.dangerText)
                            .textSelection(.enabled)
                    }
                }

                if let plan = actions.creationPlan {
                    Section("Details") {
                        LabeledContent("Destination", value: plan.destination.path)
                        LabeledContent("Template source", value: sourcePath(plan))
                        if let assignment = plan.assignment {
                            LabeledContent("Owning Folder", value: ownerPath(assignment.owner))
                        }
                    }
                }

                if let source = replacementSource {
                    Section("Replacement source") {
                        Text(source.path)
                            .bedrockType(.callout)
                            .textSelection(.enabled)
                        Text(
                            """
                            This repairs the owning folder shown above and descendants that inherit its choice \
                            within this project folder. \
                            Nearer overrides, opt-outs, and separate project folders are excluded. \
                            Other explicit assignments using the old source are unchanged.
                            """
                        )
                        .bedrockType(.callout)
                        .foregroundStyle(Colors.textMuted)
                        Button("Confirm Replacement") {
                            confirmReplacement(source)
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Discard Replacement", role: .cancel, action: discardReplacement)
                    }
                } else if actions.creationSourceFailed {
                    Section("Template recovery") {
                        Button("Choose Replacement…", action: chooseReplacement)
                        Button("Create Empty Once", action: createEmptyOnce)
                            .disabled(validation != nil)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Colors.bg)
            .navigationTitle(Phrase.newPage.text(in: preferences.wording))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel, action: cancelCreation)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmTitle, action: confirm)
                        .disabled(validation != nil || replacementSource != nil)
                }
            }
        }
    }
    #endif

    #if os(macOS)
    private var macOSBody: some View {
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
                TextField("Name", text: $stem)
                    .focused($nameFocused)
                    .onSubmit(confirm)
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
                    Button("Discard Replacement", action: discardReplacement)
                    Spacer()
                    Button("Confirm Replacement") {
                        confirmReplacement(source)
                    }
                }
            } else if actions.creationSourceFailed {
                HStack {
                    Button("Choose Replacement…", action: chooseReplacement)
                    Button("Create Empty Once", action: createEmptyOnce)
                        .disabled(validation != nil)
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancelCreation)
                    .keyboardShortcut(.cancelAction)
                Button(confirmTitle, action: confirm)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(validation != nil || replacementSource != nil)
            }
        }
        .padding(Space.s6)
        .frame(width: 520)
    }
    #endif

    private func confirm() {
        guard validation == nil, replacementSource == nil else { return }
        actions.confirmCreation(workspace: workspace)
    }

    private func cancelCreation() {
        actions.cancelCreation(workspace: workspace)
    }

    private func createEmptyOnce() {
        actions.confirmCreation(workspace: workspace, recovery: .createEmptyOnce)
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
