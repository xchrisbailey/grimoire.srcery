import AppKit
import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import GrimoireShell
import ImageIO
import SwiftUI

/// Alt text and image to markdown (#20): runs the model on an image and offers the result.
@MainActor
extension WindowState {
    /// Handles the image commands from the editor. False for anything else.
    func runImageCommand(_ cast: IntelligenceCast) -> Bool {
        let url = URL(filePath: cast.source)
        switch cast.command {
        case "alt":
            switch Preferences.shared.altText {
            case .never: break
            case .ask: offerAltText(for: url)
            case .always: describe(url, apply: true)
            }
        case "describe":
            offerAltText(for: url)
        case "transcribe":
            transcribeImage(at: url, after: cast.range)
        default:
            return false
        }
        return true
    }

    /// Reads the image on the clipboard as markdown, for a look before it goes in.
    func pasteImageAsMarkdown() {
        guard let image = NSImage(pasteboard: .general)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            NSSound.beep()
            return
        }
        readAsMarkdown(image, after: nil)
    }

    private func offerAltText(for url: URL) {
        altTextOffer = AltTextOffer(image: url, alt: nil)
        describe(url, apply: false)
    }

    private func describe(_ url: URL, apply: Bool) {
        altTextTask?.cancel()
        altTextTask = Task {
            do {
                guard let image = await Self.loadImage(url) else { throw IntelligenceError.noText }
                guard !Task.isCancelled else { return }
                let alt = try await IntelligenceService.shared.describeImage(image)
                guard !Task.isCancelled else { return }
                if apply {
                    editor.setAltText(alt, forImageAt: url)
                } else if altTextOffer?.image == url {
                    altTextOffer?.alt = alt
                }
            } catch {
                guard !Task.isCancelled else { return }
                if altTextOffer?.image == url { altTextOffer = nil }
                actions.error = error
            }
        }
    }

    /// Fills in the offered alt text.
    func acceptAltText() {
        guard let offer = altTextOffer, let alt = offer.alt else { return }
        altTextOffer = nil
        if !editor.setAltText(alt, forImageAt: offer.image) { NSSound.beep() }
    }

    /// Leaves the offered alt text alone and stops writing it.
    func dismissAltTextOffer() {
        altTextTask?.cancel()
        altTextTask = nil
        altTextOffer = nil
    }

    private func transcribeImage(at url: URL, after range: NSRange?) {
        readAsMarkdown(after: range) { await Self.loadImage(url) }
    }

    private func readAsMarkdown(_ image: CGImage, after range: NSRange?) {
        readAsMarkdown(after: range) { image }
    }

    private func readAsMarkdown(after range: NSRange?, load: @escaping @MainActor () async -> CGImage?) {
        let draft = ImageMarkdownDraft(markdown: nil, after: range)
        imageMarkdown = draft
        imageMarkdownTask?.cancel()
        imageMarkdownTask = Task {
            do {
                guard let image = await load() else { throw IntelligenceError.noText }
                guard !Task.isCancelled else { return }
                let markdown = try await IntelligenceService.shared.markdown(from: image)
                guard !Task.isCancelled, imageMarkdown?.id == draft.id else { return }
                imageMarkdown?.markdown = markdown
            } catch {
                guard !Task.isCancelled, imageMarkdown?.id == draft.id else { return }
                imageMarkdown = nil
                actions.error = error
            }
        }
    }

    /// Puts the checked markdown in.
    func insertImageMarkdown(_ markdown: String, after range: NSRange?) {
        imageMarkdownTask?.cancel()
        imageMarkdownTask = nil
        imageMarkdown = nil
        guard !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        editor.insertBlock(markdown, after: range, actionName: String(localized: "Image to Markdown"))
    }

    /// Leaves the image alone and stops reading it.
    func dismissImageMarkdown() {
        imageMarkdownTask?.cancel()
        imageMarkdownTask = nil
        imageMarkdown = nil
    }

    /// Loads and decodes the image off the main actor, so a large or slow download doesn't
    /// stall the window.
    private nonisolated static func loadImage(_ url: URL) async -> CGImage? {
        try? await FileCoordination.coordinateRead(at: url) { actualURL in
            guard let source = CGImageSourceCreateWithURL(actualURL as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
    }
}

/// Above the page: alt text written for an image, to add or leave.
struct AltTextBar: View {
    let offer: AltTextOffer
    let window: WindowState

    var body: some View {
        HStack(spacing: Space.s2) {
            Image(systemName: "photo")
                .foregroundStyle(Colors.primary)
                .accessibilityHidden(true)
            if let alt = offer.alt {
                Text("Alt text for \(offer.image.lastPathComponent): “\(alt)”")
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Add") { window.acceptAltText() }
                    .keyboardShortcut(.defaultAction)
            } else {
                Text("Describing \(offer.image.lastPathComponent)…")
                    .bedrockType(.callout)
                    .foregroundStyle(Colors.textMuted)
                Spacer()
                ProgressView().controlSize(.small)
            }
            Button("Not now") { window.dismissAltTextOffer() }
        }
        .controlSize(.small)
        .padding(.horizontal, Space.s4)
        .padding(.vertical, Space.s2)
        .background(Colors.primarySubtle)
        .overlay(alignment: .bottom) { Divider() }
    }
}

/// The markdown read from an image, editable, before it goes in.
struct ImageMarkdownSheet: View {
    let draft: ImageMarkdownDraft
    let window: WindowState
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Text("Image to Markdown").bedrockType(.title3)
            if draft.markdown == nil {
                HStack(spacing: Space.s2) {
                    ProgressView().controlSize(.small)
                    Text("Reading the image…").bedrockType(.callout).foregroundStyle(Colors.textMuted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                TextEditor(text: $text)
                    .bedrockType(.code)
                    .accessibilityLabel(Text("Extracted Markdown"))
                    .scrollContentBackground(.hidden)
                    .padding(Space.s2)
                    .background(Colors.bgSubtle, in: .rect(cornerRadius: Radius.sm))
            }
            HStack {
                Spacer()
                Button("Cancel") { window.dismissImageMarkdown() }
                    .keyboardShortcut(.cancelAction)
                Button("Insert") { window.insertImageMarkdown(text, after: draft.after) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.markdown == nil)
            }
        }
        .padding(Space.s5)
        .frame(
            minWidth: 420, idealWidth: 560, maxWidth: 720,
            minHeight: 280, idealHeight: 420, maxHeight: 640
        )
        .onChange(of: draft.markdown, initial: true) { _, markdown in
            if let markdown { text = markdown }
        }
    }
}
