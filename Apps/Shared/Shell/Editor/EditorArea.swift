import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireShell
import SwiftUI

/// The detail column: the open document, or an empty state when nothing is selected.
struct EditorArea: View {
    let window: WindowState

    @Environment(Preferences.self) private var preferences

    var body: some View {
        VStack(spacing: 0) {
            if let document = window.document {
                DocumentBanners(
                    document: document,
                    onRestore: { await window.restoreDeletedDocument() },
                    onClose: { window.closeDeletedDocument() })
                #if os(macOS)
                if window.editor.isFindVisible { FindBar(proxy: window.editor) }
                FrontmatterSuggestionBar(document: document, window: window)
                if let offer = window.altTextOffer { AltTextBar(offer: offer, window: window) }
                #endif
                DocumentEditor(document: document, window: window)
                    // The title bar proxy icon, so the file can be dragged or ⌘-clicked like any document.
                    .navigationDocument(document.url)
                    .background(Color.brand(\.page))
            } else if let downloadState = window.downloadState {
                PageDownloadView(
                    state: downloadState,
                    onCancel: cancelDownload,
                    onRetry: retryDownload)
            } else if let error = window.openError, let url = window.selectedFile {
                ContentUnavailableView {
                    Label(
                        String(
                            localized:
                                "Couldn't open \(url.lastPathComponent). \(error.localizedDescription)"),
                        systemImage: "exclamationmark.triangle")
                }
            } else if window.selectedFile != nil {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if window.workspace?.project?.roots.isEmpty ?? true {
                ContentUnavailableView {
                    Label(Phrase.emptyProject.text(in: preferences.wording), systemImage: "folder")
                }
            } else {
                ContentUnavailableView {
                    Label(Phrase.editorEmptyState.text(in: preferences.wording), systemImage: "doc.text")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(window.document == nil ? Colors.bg : Color.brand(\.page))
        #if os(macOS)
        .sheet(item: Bindable(window).imageMarkdown) { draft in ImageMarkdownSheet(draft: draft, window: window) }
        .sheet(item: Bindable(window).versionsTarget) { target in
            VersionBrowser(document: target.document, editor: window.editor)
        }
        #endif
        #if os(iOS)
        // A real bar rather than an overlay: the editor reserves the space, and the keyboard
        // and home indicator move it instead of it guessing their size.
        .safeAreaBar(edge: .bottom) {
            if let streaming = streamedHint {
                EditorStreamingBarView(
                    isFinished: streaming.isFinished,
                    expands: false,
                    onKeep: keepStreamedText,
                    onDiscard: discardStreamedText
                )
                .glassEffect(.regular, in: .capsule)
            }
        }
        .overlay(alignment: .bottom) {
            if streamedHint == nil { wordCountStatus }
        }
        #else
        .overlay(alignment: .bottom) { wordCountStatus }
        #endif
    }

    @ViewBuilder private var wordCountStatus: some View {
        if let text = window.document?.text, showsWordCount {
            WordCountStatus(
                text: text, wordsPerMinute: preferences.readingSpeed, inFocusMode: window.focusMode)
        }
    }

    #if os(iOS)
    /// The streaming hint, but only while the keyboard is down and the bar floats below.
    private var streamedHint: StreamingHintState? {
        window.editor.isEditing ? nil : window.editor.streamingHint
    }

    private func keepStreamedText() {
        window.editor.keepStreamedText()
    }

    private func discardStreamedText() {
        window.editor.discardStreamedText()
    }
    #endif

    private var showsWordCount: Bool {
        ShellSettings.showsWordCount(
            display: preferences.wordCount,
            inFocusMode: window.focusMode,
            capabilities: .current)
    }

    private func cancelDownload() {
        window.cancelDownload()
    }

    private func retryDownload() {
        window.retryDownload()
    }
}

/// The live-styled markdown editor for the open document.
private struct DocumentEditor: View {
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

/// The quiet line at the foot of the page: word count and reading time, and in focus
/// mode, how to leave.
private struct WordCountStatus: View {
    let text: String
    let wordsPerMinute: Double
    let inFocusMode: Bool

    /// Counted once per page edit rather than on every render.
    @State private var words = 0

    var body: some View {
        HStack(spacing: Space.s4) {
            Text(CountText.words(words))
            Text("\(max(1, Int((Double(words) / max(wordsPerMinute, 1)).rounded()))) min read")
            if inFocusMode { Text("esc to wake") }
        }
        .bedrockType(.caption.numeric)
        .foregroundStyle(Colors.textMuted)
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s1)
        .glassEffect(inFocusMode ? .identity : .regular, in: .capsule)
        .padding(.bottom, inFocusMode ? Space.s5 : Space.s3)
        .allowsHitTesting(false)
        .onChange(of: text, initial: true) {
            words = Self.countWords(in: text)
        }
    }

    private static func countWords(in text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count { $0.contains { $0.isLetter || $0.isNumber } }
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
