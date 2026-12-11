#if os(iOS)
import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI

/// New page on iPhone: the name, the creation details, and the create or retry action.
struct DocumentCreationIOSBody: View {
    @Bindable var actions: FileActions
    let workspace: Workspace
    let validation: String?
    let confirmTitle: String
    let confirm: () -> Void
    let cancel: () -> Void
    let createEmpty: () -> Void

    @Environment(Preferences.self) private var preferences
    @FocusState private var nameFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    HStack {
                        TextField("Name", text: $actions.editedCreationStem)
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
                        LabeledContent("Destination", value: plan.destination.path(percentEncoded: false))
                        LabeledContent("Template source", value: TemplatePathText.of(plan, in: workspace))
                        if let assignment = plan.assignment {
                            LabeledContent(
                                "Owning Folder", value: TemplatePathText.of(assignment.owner, in: workspace))
                        }
                    }
                }

                if actions.creationSourceFailed {
                    Section {
                        Button("Create Empty", action: createEmpty)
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
                    Button("Cancel", role: .cancel, action: cancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmTitle, action: confirm)
                        .disabled(validation != nil)
                }
            }
        }
        .onAppear { nameFocused = true }
    }
}
#endif
