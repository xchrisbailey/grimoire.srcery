import GrimoireCore
import GrimoireShell
import SwiftUI

/// Settings › Spelling's project dictionary: the words a project spells right, and adding one.
struct ProjectDictionarySection: View {
    @Environment(ProjectLibrary.self) private var library
    @State private var project: Project.ID?
    @State private var newWord = ""

    var body: some View {
        @Bindable var library = library
        Section {
            Picker("Project", selection: $project) {
                ForEach(library.projects) { project in
                    Text(project.name).tag(Optional(project.id))
                }
            }
            if let id = project, let current = library.project(id) {
                ForEach(current.dictionary, id: \.self) { word in
                    HStack {
                        Text(word)
                        Spacer()
                        Button("Remove \(word)", systemImage: "minus.circle") {
                            library.editProject(id) { $0.dictionary.removeAll { $0 == word } }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("Add a word", text: $newWord)
                        .autocorrectionDisabled()
                        .onSubmit { add(to: id) }
                    Button("Add") { add(to: id) }
                        .disabled(newWord.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        } header: {
            Text("Project dictionary")
        } footer: {
            Text(
                "Words here are spelled right in this project's pages. Right-click a misspelled word to add it."
            )
            .foregroundStyle(.secondary)
        }
        .onAppear { project = project ?? library.projects.first?.id }
    }

    private func add(to id: Project.ID) {
        let word = newWord.trimmingCharacters(in: .whitespaces)
        guard !word.isEmpty else { return }
        do {
            try library.learnWord(word, in: id)
            newWord = ""
        } catch {
            library.lastError = error
        }
    }
}
