import Bedrock
import GrimoireCore
import GrimoireEditor
import SwiftUI

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

/// File › Browse Versions…: earlier versions of the open file, newest first, with the last
/// committed text when the file is in a git repository. Each shows what changed from it to
/// now, and can be restored or copied.
struct VersionBrowser: View {
    let document: OpenDocument
    let editor: EditorProxy
    @Environment(\.dismiss) private var dismiss

    @State private var entries: [Entry] = []
    @State private var selection: Entry.ID?
    /// The selected version's diff from the text as it is now, compared off the main actor.
    @State private var diff: LineDiff?
    #if os(iOS)
    @State private var copiedEntryID: Entry.ID?
    @State private var copyFeedbackCount = 0
    #endif

    struct Entry: Identifiable, Hashable, Sendable {
        var id: String
        /// Nil for the git baseline, which has no kept-version date.
        var date: Date?
        var detail: String
        var summary: String
        var isGitBaseline: Bool = false
        var text: String
    }

    var body: some View {
        #if os(macOS)
        macBody
        #else
        iosBody
        #endif
    }

    #if os(macOS)
    private var macBody: some View {
        VStack(spacing: 0) {
            HSplitView {
                List(selection: $selection) {
                    ForEach(entries) { entry in
                        entryRow(entry)
                            .tag(entry.id)
                    }
                }
                .frame(minWidth: 220, idealWidth: 240, maxWidth: 300)
                .overlay {
                    if entries.isEmpty { emptyState }
                }
                VersionDiffView(diff: diff)
                    .frame(minWidth: 420)
            }
            Divider()
            HStack {
                Text("Versions are kept for two weeks in Grimoire's own folder, not next to your files.")
                    .bedrockType(.caption)
                    .foregroundStyle(Colors.textMuted)
                Spacer()
                Button("Copy") {
                    if let selected { Self.copy(selected) }
                }
                .disabled(selected == nil)
                Button("Restore This Version") { restoreAndDismiss(selected) }
                    .disabled(selected == nil)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(Space.s3)
        }
        .frame(minWidth: 720, minHeight: 460)
        .task { await load() }
        .task(id: selection) { await updateDiff() }
    }
    #else
    private var iosBody: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView {
                        Label("No Earlier Versions", systemImage: "clock.arrow.circlepath")
                    } description: {
                        Text("No earlier versions yet. They're kept as you write.")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Colors.bg)
                } else {
                    List {
                        Section {
                            ForEach(entries) { entry in
                                NavigationLink(value: entry) {
                                    entryRow(entry)
                                }
                                .listRowBackground(Colors.bgSurface)
                            }
                        } footer: {
                            Text("Versions are kept for two weeks in Grimoire's own folder, not next to your files.")
                                .bedrockType(.caption)
                                .foregroundStyle(Colors.textMuted)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(Colors.bg)
                }
            }
            .navigationTitle("Versions")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Entry.self) { entry in
                VersionDiffScreen(entry: entry, currentText: document.text)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            let isCopied = copiedEntryID == entry.id
                            Button(
                                isCopied ? String(localized: "Copied") : String(localized: "Copy"),
                                systemImage: isCopied ? "checkmark" : "doc.on.doc"
                            ) {
                                triggerCopy(entry)
                            }
                            .sensoryFeedback(.success, trigger: copyFeedbackCount)
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Button("Restore", systemImage: "arrow.uturn.backward") {
                                restoreAndDismiss(entry)
                            }
                        }
                        .visibilityPriority(.high)
                    }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { await load() }
        .task(id: copiedEntryID) { await resetCopiedEntry() }
    }
    #endif

    private func entryRow(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            entry.title
                .bedrockType(.callout)
                .foregroundStyle(Colors.text)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s2) {
                    reasonBadge(entry.detail)
                    Spacer(minLength: Space.s1)
                    summaryLabel(entry.summary)
                }
                VStack(alignment: .leading, spacing: Space.s1) {
                    reasonBadge(entry.detail)
                    summaryLabel(entry.summary)
                }
            }
        }
        .padding(.vertical, Space.s1)
        .accessibilityElement(children: .combine)
    }

    private func reasonBadge(_ text: String) -> some View {
        Text(text)
            .bedrockType(.caption)
            .foregroundStyle(Colors.textMuted)
            .padding(.horizontal, Space.s2)
            .padding(.vertical, Space.s0)
            .background(Colors.bgSubtle, in: .rect(cornerRadius: Radius.sm))
    }

    private func summaryLabel(_ text: String) -> some View {
        Text(text)
            .bedrockType(.caption.numeric)
            .foregroundStyle(Colors.textMuted)
    }

    private var emptyState: some View {
        Text("No earlier versions yet. They're kept as you write.")
            .bedrockType(.callout)
            .foregroundStyle(Colors.textMuted)
            .multilineTextAlignment(.center)
            .padding(Space.s4)
    }

    private var selected: Entry? {
        entries.first { $0.id == selection }
    }

    private func load() async {
        let url = document.url
        let versions = document.versions
        let loaded = await Task.detached(priority: .userInitiated) {
            Self.entries(url: url, versions: versions ?? .standard)
        }.value
        guard !Task.isCancelled, let first = loaded.first else { return }
        entries = loaded
        selection = first.id
    }

    /// Compares the selected version with the page as it is now, off the main actor.
    private func updateDiff() async {
        guard let selected else {
            diff = nil
            return
        }
        let from = selected.text
        let to = document.text
        let updated = await Task.detached(priority: .userInitiated) {
            LineDiff(from: from, to: to)
        }.value
        guard !Task.isCancelled, selection == selected.id else { return }
        diff = updated
    }

    private func restoreAndDismiss(_ entry: Entry?) {
        guard let entry else { return }
        Self.restore(entry, in: document, editor: editor)
        dismiss()
    }

    #if os(iOS)
    private func triggerCopy(_ entry: Entry) {
        Self.copy(entry)
        copiedEntryID = entry.id
        copyFeedbackCount += 1
    }

    /// Returns Copy to its label a moment after feedback showed.
    private func resetCopiedEntry() async {
        guard copiedEntryID != nil else { return }
        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled else { return }
        copiedEntryID = nil
    }
    #endif
}

extension VersionBrowser.Entry {
    /// The version's date, formatted in the view's locale and time zone; the git baseline
    /// is named instead.
    var title: Text {
        guard let date else { return Text("Last committed") }
        return Text(date, format: .dateTime.month(.abbreviated).day().year().hour().minute())
    }
}

extension VersionBrowser {
    static func loadEntries(for document: OpenDocument) -> [Entry] {
        entries(url: document.url, versions: document.versions ?? .standard)
    }

    /// Reads the committed and kept versions. It reads git objects and files, so call it off
    /// the main actor.
    nonisolated static func entries(url: URL, versions: VersionStore) -> [Entry] {
        var entries: [Entry] = []
        if let committed = GitBaseline.committedText(of: url) {
            entries.append(
                Entry(
                    id: "git",
                    date: nil,
                    detail: String(localized: "From git, read-only"),
                    summary: summaryText(for: committed),
                    isGitBaseline: true,
                    text: committed))
        }
        for version in versions.versions(of: url) {
            guard let text = versions.text(of: version, for: url) else { continue }
            entries.append(
                Entry(
                    id: version.id.uuidString,
                    date: version.date,
                    detail: describe(version.reason),
                    summary: summaryText(for: text),
                    text: text))
        }
        return entries
    }

    nonisolated static func describe(_ reason: Version.Reason) -> String {
        switch reason {
        case .edit: String(localized: "Before editing")
        case .replaceAll: String(localized: "Before Replace All")
        case .externalChange: String(localized: "Before another app changed it")
        case .conflict: String(localized: "Before a conflict was resolved")
        case .restore: String(localized: "Before restoring a version")
        case .intelligence: String(localized: "Before an AI edit")
        }
    }

    nonisolated static func metrics(for text: String) -> (words: Int, lines: Int) {
        let words = text.split { $0.isWhitespace || $0.isNewline }.count {
            $0.contains { $0.isLetter || $0.isNumber }
        }
        let lines = text.isEmpty ? 0 : text.split(separator: "\n", omittingEmptySubsequences: false).count
        return (words, lines)
    }

    nonisolated static func summaryText(for text: String) -> String {
        let (words, lines) = metrics(for: text)
        return String(
            AttributedString(
                localized: "^[\(words) word](inflect: true) · ^[\(lines) line](inflect: true)"
            ).characters)
    }

    /// Restores the version as one undoable edit when the editor owns this document,
    /// keeping the current text as a version first.
    static func restore(_ entry: Entry, in document: OpenDocument, editor: EditorProxy) {
        document.keepVersion(.restore)
        let matchesDocument =
            editor.fileURL == nil
            || editor.fileURL?.standardizedFileURL == document.url.standardizedFileURL
        if editor.hasEditor, matchesDocument {
            editor.replaceText(entry.text, actionName: String(localized: "Restore Version"))
        }
        if document.text != entry.text {
            document.text = entry.text
        }
    }

    #if os(macOS)
    static func copy(_ entry: Entry, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(entry.text, forType: .string)
    }
    #elseif os(iOS)
    static func copy(_ entry: Entry, to pasteboard: UIPasteboard = .general) {
        pasteboard.string = entry.text
    }
    #endif
}

#if DEBUG
private struct VersionBrowserPreviewHost: View {
    @State private var document: OpenDocument?

    var body: some View {
        Group {
            if let document {
                VersionBrowser(document: document, editor: EditorProxy())
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Colors.bg)
            }
        }
        .task {
            guard document == nil else { return }
            let root = FileManager.default.temporaryDirectory
                .appending(path: "grimoire-version-preview-\(UUID().uuidString)", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let page = root.appending(path: "chapter.md")
            try? Data("# Chapter One\n\nUpdated paragraph on iPhone.\n".utf8).write(to: page)
            let store = VersionStore(folder: root.appending(path: "versions", directoryHint: .isDirectory))
            store.keep(
                "# Chapter One\n\nEarlier paragraph before editing.\n", of: page, reason: .edit,
                now: Date.now.addingTimeInterval(-300))
            store.keep(
                "# Chapter One\n\nDraft before Replace All.\n", of: page, reason: .replaceAll,
                now: Date.now.addingTimeInterval(-3600))
            if let opened = try? await OpenDocument.open(url: page, autosaveDelay: .seconds(60)) {
                opened.versions = store
                document = opened
            }
        }
    }
}

#Preview("Version Browser (Light)") {
    VersionBrowserPreviewHost()
        .environment(\.colorScheme, .light)
}

#Preview("Version Browser (Dark)") {
    VersionBrowserPreviewHost()
        .environment(\.colorScheme, .dark)
}
#endif
