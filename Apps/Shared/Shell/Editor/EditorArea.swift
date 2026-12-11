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
        .background(window.document == nil ? AnyShapeStyle(Colors.bg) : AnyShapeStyle(Color.brand(\.page)))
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
