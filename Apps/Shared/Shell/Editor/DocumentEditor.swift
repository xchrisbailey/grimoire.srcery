import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// The live-styled markdown editor for the open document.
struct DocumentEditor: View {
    @Bindable var document: OpenDocument
    let window: WindowState
    @Environment(Preferences.self) private var preferences

    var body: some View {
        let editor = MarkdownEditor(
            text: $document.text, fileURL: document.url, mode: window.editorMode,
            theme: ThemeLibrary.shared.editorTheme(preferences),
            placeholder: Phrase.blankPagePlaceholder.text(in: preferences.wording)
        ) { url in
            Task { await window.openLinkedFile(url) }
        }
        .showingAllMarkers(preferences.showsMarkers)
        .typewriterScrolling(preferences.typewriterScrolling)
        .autoPairs(preferences.autoPairs)
        .wording(preferences.wording)
        .indentsWithTabs(preferences.indentsWithTabs)
        .proxy(window.editor)
        .onBeforeLargeEdit { reason in document.keepVersion(reason) }
        .textChecking(preferences.textChecking) { preferences.update(from: $0) }

        #if os(macOS)
        editor
            .dimmingAroundCaret(window.focusMode && window.editorMode == .preview && preferences.focusDimming)
            .focus(on: preferences.focusUnit)
            .lineNumbers(preferences.showsLineNumbers)
            .keyBindings(
                EditorKeyBindings(
                    toggleTask: preferences.shortcut(for: .toggleTask),
                    duplicateBlock: preferences.shortcut(for: .duplicateBlock),
                    writingTools: preferences.shortcut(for: .writingTools))
            )
            .imageFolder(window.imageFolder(for: document.url))
            .onImageError { window.actions.error = $0 }
            .intelligence(enabled: window.intelligenceReady) { cast in window.runIntelligence(cast) }
            .projectDictionary(window.project?.dictionary ?? []) { word in
                guard let id = window.projectID else { return }
                do {
                    try window.library.learnWord(word, in: id)
                } catch {
                    window.actions.error = error
                }
            }
            .onEscape {
                guard window.focusMode else { return false }
                window.setFocusMode(false)
                return true
            }
        #else
        editor
            .intelligence(
                enabled: window.intelligenceReady,
                unavailableMessage: window.intelligenceUnavailableMessage
            ) { cast in
                window.runIntelligence(cast)
            }
        #endif
    }
}
