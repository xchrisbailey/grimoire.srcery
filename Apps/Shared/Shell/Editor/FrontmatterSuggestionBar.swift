import Bedrock
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import GrimoireShell
import SwiftUI

/// Above a page with no frontmatter: an offer to add a title, tags and summary. It
/// never writes anything until "Add" is chosen, and "Not now" hides it for that page.
struct FrontmatterSuggestionBar: View {
    let document: OpenDocument
    let window: WindowState

    @State private var suggestion: FrontmatterSuggestion?
    @State private var isWorking = false
    @Environment(Preferences.self) private var preferences
    @State private var request: SuggestionRequest?
    @AppStorage("grimoire.dismissedFrontmatter") private var dismissed = ""

    private var path: String { document.url.standardizedFileURL.path(percentEncoded: false) }

    /// One ask for a suggestion, keyed by the page it was asked of so switching pages drops it.
    private struct SuggestionRequest: Equatable {
        var url: URL
        var token: Int
    }

    private var isOffered: Bool {
        // Cheap checks first: this runs as the page is typed in.
        window.intelligenceReady && !document.text.hasPrefix("---") && document.text.utf8.count >= 400
            && !isDismissed
    }

    /// Whether the page was dismissed before, without building a Set on every keystroke.
    private var isDismissed: Bool {
        let page = Substring(path)
        return dismissed.split(separator: "\n").contains(page)
    }

    var body: some View {
        Group {
            if isOffered {
                HStack(spacing: Space.s2) {
                    Image(systemName: "sparkle")
                        .foregroundStyle(Colors.primary)
                        .accessibilityHidden(true)
                    if let suggestion {
                        VStack(alignment: .leading, spacing: Space.s1) {
                            Text(suggestion.title).bedrockType(.callout).foregroundStyle(Colors.text)
                            Text("\(suggestion.tags.joined(separator: " · ")) — \(suggestion.summary)")
                                .bedrockType(.caption)
                                .foregroundStyle(Colors.textMuted)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button("Add") { add(suggestion) }
                        Button("Dismiss", action: dismiss)
                    } else {
                        Text(Phrase.frontmatterSuggestion.text(in: preferences.wording))
                            .bedrockType(.callout)
                            .foregroundStyle(Colors.textMuted)
                        Spacer()
                        if isWorking {
                            ProgressView().controlSize(.small)
                        } else {
                            Button("Suggest", action: suggest)
                        }
                        Button("Not now", action: dismiss)
                    }
                }
                .controlSize(.small)
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s2)
                .background(Colors.primarySubtle)
                .overlay(alignment: .bottom) { Divider() }
            }
        }
        // The bar is only offered on some pages, so watch the page outside that check.
        .onChange(of: document.url) { _, _ in
            suggestion = nil
            request = nil
            isWorking = false
        }
        .task(id: request) {
            guard let request, request.url == document.url else { return }
            isWorking = true
            defer {
                if self.request == request {
                    isWorking = false
                    self.request = nil
                }
            }
            do {
                let suggestion = try await IntelligenceService.shared.suggestFrontmatter(for: document.text)
                guard !Task.isCancelled, request.url == document.url else { return }
                self.suggestion = suggestion
            } catch {
                guard !Task.isCancelled, request.url == document.url else { return }
                window.actions.error = error
            }
        }
    }

    private func suggest() {
        request = SuggestionRequest(url: document.url, token: (request?.token ?? 0) + 1)
    }

    private func add(_ suggestion: FrontmatterSuggestion) {
        document.keepVersion(.intelligence)
        window.editor.replaceText(suggestion.yaml + document.text, actionName: String(localized: "Add Frontmatter"))
        self.suggestion = nil
    }

    private func dismiss() {
        let pages = dismissed.split(separator: "\n")
        let updated = pages.contains(Substring(path)) ? pages.map(String.init) : pages.map(String.init) + [path]
        dismissed = updated.sorted().joined(separator: "\n")
        suggestion = nil
    }
}
