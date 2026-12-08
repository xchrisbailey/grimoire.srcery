import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// The detail column: the open document, or an empty state when nothing is selected.
struct EditorArea: View {
    let window: WindowState

    @State private var preferences = Preferences.shared

    var body: some View {
        VStack(spacing: 0) {
            if let document = window.document {
                DocumentBanners(
                    document: document,
                    onRestore: { await window.restoreDeletedDocument() },
                    onClose: { window.closeDeletedDocument() })
                #if os(macOS)
                if window.editor.isFindVisible { FindBar(proxy: window.editor) }
                #endif
                FrontmatterSuggestionBar(document: document, window: window)
                #if os(macOS)
                if let offer = window.altTextOffer { AltTextBar(offer: offer, window: window) }
                #endif
                DocumentEditor(document: document, window: window)
                    // The title bar proxy icon, so the file can be dragged or ⌘-clicked like any document.
                    .navigationDocument(document.url)
                    .background(Color.brand(\.page))
            } else if let error = window.openError, let url = window.selectedFile {
                message(String(localized: "Couldn't open \(url.lastPathComponent). \(error.localizedDescription)"))
            } else if window.selectedFile != nil {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if window.workspace?.project?.roots.isEmpty ?? true {
                message(Phrase.emptyProject.text(in: preferences.wording))
            } else {
                message(Phrase.editorEmptyState.text(in: preferences.wording))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(window.document == nil ? Colors.bg : Color.brand(\.page))
        #if os(macOS)
        .sheet(item: Bindable(window).imageMarkdown) { draft in ImageMarkdownSheet(draft: draft, window: window) }
        #endif
        .sheet(isPresented: Bindable(window).showsVersions) {
            if let document = window.document { VersionBrowser(document: document, editor: window.editor) }
        }
        .overlay(alignment: .bottom) {
            if let text = window.document?.text, showsWordCount {
                WordCountStatus(
                    text: text, wordsPerMinute: preferences.readingSpeed, inFocusMode: window.focusMode)
            }
        }
    }

    private var showsWordCount: Bool {
        ShellSettings.showsWordCount(
            display: preferences.wordCount,
            inFocusMode: window.focusMode,
            capabilities: .current)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .bedrockType(.body)
            .foregroundStyle(Colors.textMuted)
            .multilineTextAlignment(.center)
            .padding(Space.s4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The live-styled markdown editor for the open document.
private struct DocumentEditor: View {
    @Bindable var document: OpenDocument
    let window: WindowState
    @State private var preferences = Preferences.shared

    var body: some View {
        #if os(macOS)
        MarkdownEditor(
            text: $document.text, fileURL: document.url, mode: window.editorMode,
            theme: ThemeLibrary.shared.editorTheme(preferences),
            placeholder: Phrase.blankPagePlaceholder.text(in: preferences.wording)
        ) { url in
            Task { await window.openLinkedFile(url) }
        }
        .dimmingAroundCaret(window.focusMode && window.editorMode == .preview && preferences.focusDimming)
        .showingAllMarkers(preferences.showsMarkers)
        .typewriterScrolling(preferences.typewriterScrolling)
        .focus(on: preferences.focusUnit)
        .autoPairs(preferences.autoPairs)
        .wording(preferences.wording)
        .lineNumbers(preferences.showsLineNumbers)
        .indentsWithTabs(preferences.indentsWithTabs)
        .keyBindings(
            EditorKeyBindings(
                toggleTask: preferences.shortcut(for: .toggleTask),
                duplicateBlock: preferences.shortcut(for: .duplicateBlock),
                writingTools: preferences.shortcut(for: .writingTools))
        )
        .imageFolder(window.imageFolder(for: document.url))
        .onImageError { window.actions.error = $0 }
        .proxy(window.editor)
        .onBeforeLargeEdit { reason in document.keepVersion(reason) }
        .intelligence(enabled: window.intelligenceReady) { cast in window.runIntelligence(cast) }
        .textChecking(preferences.textChecking) { preferences.update(from: $0) }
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
        ReadOnlyMarkdownView(
            text: document.text,
            fileURL: document.url,
            mode: window.editorMode,
            theme: ThemeLibrary.shared.editorTheme(preferences),
            placeholder: Phrase.blankPagePlaceholder.text(in: preferences.wording)
        )
        #endif
    }
}

/// The quiet line at the foot of the page: word count and reading time, and in focus
/// mode, how to leave.
private struct WordCountStatus: View {
    let text: String
    let wordsPerMinute: Double
    let inFocusMode: Bool

    private var words: Int {
        text.split { $0.isWhitespace || $0.isNewline }.count { $0.contains { $0.isLetter || $0.isNumber } }
    }

    var body: some View {
        HStack(spacing: Space.s4) {
            Text("\(words) words")
            Text("\(max(1, Int((Double(words) / max(wordsPerMinute, 1)).rounded()))) min read")
            if inFocusMode { Text("esc to wake") }
        }
        .bedrockType(.caption.numeric)
        .foregroundStyle(Colors.textMuted)
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s1)
        .modifier(WordCountSurface(inFocusMode: inFocusMode))
        .padding(.bottom, inFocusMode ? Space.s5 : Space.s3)
        .allowsHitTesting(false)
    }
}

private struct WordCountSurface: ViewModifier {
    let inFocusMode: Bool

    func body(content: Content) -> some View {
        if inFocusMode {
            content
        } else {
            content.glassEffect(.regular, in: .capsule)
        }
    }
}

/// What went wrong saving `name`, for the banner above the editor and the alert that offers to discard.
func saveFailureMessage(_ error: Error, name: String) -> String {
    let code = (error as? CocoaError)?.code
    if code == .fileWriteNoPermission || code == .fileWriteVolumeReadOnly {
        return String(localized: "Couldn't save \(name). The folder is read-only.")
    }
    return String(localized: "Couldn't save \(name). \(error.localizedDescription)")
}

/// The deleted-elsewhere banner, conflict banner (keep mine / load theirs), and save errors,
/// above the editor.
private struct DocumentBanners: View {
    let document: OpenDocument
    let onRestore: @MainActor () async -> Void
    let onClose: @MainActor () -> Void

    var body: some View {
        if document.isDeletedElsewhere {
            banner(
                String(localized: "\(document.url.lastPathComponent) was deleted elsewhere."),
                iconTint: Colors.warning,
                textColor: Colors.warningText,
                surface: Colors.warningSubtle
            ) {
                Button("Restore", action: restore)
                    .buttonStyle(.borderedProminent)
                Button("Close", action: onClose)
            }
        }
        if document.conflict != nil {
            banner(
                String(localized: "\(document.url.lastPathComponent) changed on disk while you were editing."),
                iconTint: Colors.warning,
                textColor: Colors.warningText,
                surface: Colors.warningSubtle
            ) {
                Button("Keep Mine") { Task { await document.keepMine() } }
                Button("Load Theirs") { document.loadTheirs() }
            }
        }
        if let error = document.saveError {
            banner(
                saveFailureMessage(error, name: document.url.lastPathComponent),
                iconTint: Colors.danger,
                textColor: Colors.dangerText,
                surface: Colors.dangerSubtle
            ) {
                if document.conflict == nil, !document.isDeletedElsewhere {
                    Button("Try Again") { Task { await document.save() } }
                }
            }
        }
    }

    private func restore() {
        Task { await onRestore() }
    }

    private func banner(
        _ text: String, iconTint: Color, textColor: Color, surface: Color,
        @ViewBuilder actions: () -> some View
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s2) {
                message(text, iconTint: iconTint, textColor: textColor)
                Spacer(minLength: Space.s2)
                actions()
                    .controlSize(.small)
            }
            VStack(alignment: .leading, spacing: Space.s2) {
                message(text, iconTint: iconTint, textColor: textColor)
                HStack(spacing: Space.s2) {
                    actions()
                        .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, Space.s4)
        .padding(.vertical, Space.s2)
        .background(surface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func message(_ text: String, iconTint: Color, textColor: Color) -> some View {
        HStack(spacing: Space.s2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(iconTint)
                .accessibilityHidden(true)
            Text(text)
                .bedrockType(.callout)
                .foregroundStyle(textColor)
        }
    }
}
