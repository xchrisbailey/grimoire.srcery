import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// Settings › Spelling: the checks and substitutions (the same switches as Edit › Spelling
/// and Grammar and Edit › Substitutions), and each project's own words.
struct SpellingSettings: View {
    @Environment(Preferences.self) private var preferences
    @Environment(ProjectLibrary.self) private var library
    @State private var project: Project.ID?
    @State private var newWord = ""
    private let capabilities = PlatformSettingsCapabilities.current

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Section {
                Toggle("Check spelling while typing", isOn: $preferences.checksSpelling)
                Toggle("Check grammar with spelling", isOn: $preferences.checksGrammar)
                    .disabled(!preferences.checksSpelling)
                Toggle("Correct spelling automatically", isOn: $preferences.correctsSpelling)
            } footer: {
                Text("Code, links, HTML, MDX and frontmatter are never checked or corrected.")
                    .foregroundStyle(.secondary)
            }
            Section("Substitutions") {
                Toggle("Smart quotes", isOn: $preferences.smartQuotes)
                Toggle("Smart dashes", isOn: $preferences.smartDashes)
                if capabilities.showsTextReplacement {
                    Toggle("Text replacement", isOn: $preferences.textReplacement)
                }
            }
            if capabilities.showsProjectDictionary && !library.projects.isEmpty {
                dictionarySection
            }
            Section {
                Button("Restore Defaults", action: restoreDefaults)
            }
        }
        .formStyle(.grouped)
        #if os(iOS)
        .scrollContentBackground(.hidden)
        .background(Colors.bg)
        #endif
        .onAppear { project = project ?? library.projects.first?.id }
    }

    private func restoreDefaults() {
        ShellSettings.resetSpelling(preferences, capabilities: capabilities)
    }

    private var dictionarySection: some View {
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
                        Button {
                            library.editProject(id) { $0.dictionary.removeAll { $0 == word } }
                        } label: {
                            Image(systemName: "minus.circle")
                                .accessibilityLabel(Text("Remove \(word)"))
                        }
                        .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("Add a word", text: $newWord)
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
