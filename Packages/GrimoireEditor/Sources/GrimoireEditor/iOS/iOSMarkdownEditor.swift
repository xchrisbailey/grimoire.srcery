#if os(iOS)
import GrimoireCore
import SwiftUI

/// The iOS markdown editor as a SwiftUI view: a live-styled TextKit 2 `UITextView` over
/// the file's exact text, preserving scroll position, selection, and keyboard state across
/// folds and rotations.
public struct MarkdownEditor: UIViewRepresentable {
    @Binding var text: String
    var fileURL: URL?
    var placeholder: String?
    var mode: EditorMode
    var theme: EditorTheme
    var showsAllMarkers = false
    var typewriterScrolling = false
    var autoPairs = true
    var wording: Wording = .plain
    var indentsWithTabs = false
    var textChecking = TextChecking.spellingOnly
    var proxy: EditorProxy?
    var intelligenceEnabled = false
    var intelligenceUnavailableMessage: String?
    var onIntelligence: ((IntelligenceCast) -> Void)?
    var onBeforeLargeEdit: ((Version.Reason) -> Void)?
    var onOpenFile: (URL) -> Void

    public init(
        text: Binding<String>, fileURL: URL?, mode: EditorMode = .preview, theme: EditorTheme = EditorTheme(),
        placeholder: String? = nil, onOpenFile: @escaping (URL) -> Void = { _ in }
    ) {
        _text = text
        self.fileURL = fileURL
        self.mode = mode
        self.theme = theme
        self.placeholder = placeholder
        self.onOpenFile = onOpenFile
    }

    public func showingAllMarkers(_ shows: Bool) -> MarkdownEditor {
        var copy = self
        copy.showsAllMarkers = shows
        return copy
    }

    public func typewriterScrolling(_ isOn: Bool) -> MarkdownEditor {
        var copy = self
        copy.typewriterScrolling = isOn
        return copy
    }

    public func autoPairs(_ isOn: Bool) -> MarkdownEditor {
        var copy = self
        copy.autoPairs = isOn
        return copy
    }

    public func wording(_ wording: Wording) -> MarkdownEditor {
        var copy = self
        copy.wording = wording
        return copy
    }

    public func indentsWithTabs(_ usesTabs: Bool) -> MarkdownEditor {
        var copy = self
        copy.indentsWithTabs = usesTabs
        return copy
    }

    /// Spelling, grammar and substitution checks. iPhone has no Edit menu to change them, so
    /// `onChange` is accepted for parity with the Mac modifier and is never called.
    public func textChecking(_ checking: TextChecking, onChange: (TextChecking) -> Void) -> MarkdownEditor {
        var copy = self
        copy.textChecking = checking
        return copy
    }

    public func proxy(_ proxy: EditorProxy?) -> MarkdownEditor {
        var copy = self
        copy.proxy = proxy
        return copy
    }

    /// Offers Apple Intelligence actions and Writing Tools when enabled, or explains why not.
    public func intelligence(
        enabled: Bool,
        unavailableMessage: String? = nil,
        perform: @escaping (IntelligenceCast) -> Void
    ) -> MarkdownEditor {
        var copy = self
        copy.intelligenceEnabled = enabled
        copy.intelligenceUnavailableMessage = unavailableMessage
        copy.onIntelligence = perform
        return copy
    }

    public func onBeforeLargeEdit(_ action: @escaping (Version.Reason) -> Void) -> MarkdownEditor {
        var copy = self
        copy.onBeforeLargeEdit = action
        return copy
    }

    private var flavor: DocumentFlavor {
        fileURL.flatMap { DocumentFlavor(pathExtension: $0.pathExtension) } ?? .markdown
    }

    public func makeCoordinator() -> EditorController {
        EditorController()
    }

    public func makeUIView(context: Context) -> MarkdownTextView {
        let controller = context.coordinator
        controller.styler.theme.isDark = controller.textView.isDarkAppearance
        controller.theme = theme
        controller.fileURL = fileURL
        controller.styler.baseURL = fileURL?.deletingLastPathComponent()
        controller.styler.mode = mode
        controller.load(text, flavor: flavor)
        wire(controller, openURL: context.environment.openURL)
        applyPendingReveal(proxy)
        return controller.textView
    }

    public func updateUIView(_ textView: MarkdownTextView, context: Context) {
        let controller = context.coordinator
        wire(controller, openURL: context.environment.openURL)
        if controller.fileURL != fileURL {
            let isSameText = text == controller.lastText
            controller.fileURL = fileURL
            controller.styler.baseURL = fileURL?.deletingLastPathComponent()
            if isSameText {
                controller.restyleAll()
            } else {
                controller.styler.mode = mode
                controller.load(text, flavor: flavor)
            }
        } else if text != controller.lastText {
            controller.replaceText(text, flavor: flavor)
        }
        controller.mode = mode
        controller.theme = theme
        applyPendingReveal(proxy)
    }

    /// Reveals once the editor is in a window, and only while a reveal is still waiting.
    private func applyPendingReveal(_ proxy: EditorProxy?) {
        guard proxy?.hasPendingReveal == true else { return }
        Task { @MainActor in proxy?.applyPendingReveal() }
    }

    private func wire(_ controller: EditorController, openURL: OpenURLAction) {
        controller.textView.placeholder = placeholder
        controller.revealsAllMarkers = showsAllMarkers
        controller.typewriterScrolling = typewriterScrolling
        controller.autoPairs = autoPairs
        controller.wording = wording
        controller.indentsWithTabs = indentsWithTabs
        controller.textChecking = textChecking
        controller.intelligenceEnabled = intelligenceEnabled
        controller.intelligenceUnavailableMessage = intelligenceUnavailableMessage
        controller.onIntelligence = onIntelligence
        controller.onBeforeLargeEdit = onBeforeLargeEdit
        if controller.proxy !== proxy {
            controller.proxy = proxy
            proxy?.core = controller.core
        }
        controller.textView.onWindowAttached = { [weak proxy] in proxy?.applyPendingReveal() }
        let binding = $text
        controller.onTextChange = { binding.wrappedValue = $0 }
        let fileURL = fileURL
        let onOpenFile = onOpenFile
        controller.onOpenLink = { destination in
            Self.open(
                destination, from: fileURL, onOpenFile: onOpenFile, openExternal: { openURL($0) })
        }
    }

    /// Opens a tapped link: web links in the browser, markdown files in the editor, and
    /// other local URLs via the system handler.
    static func open(
        _ destination: String, from fileURL: URL?, onOpenFile: (URL) -> Void, openExternal: (URL) -> Void
    ) {
        guard let target = EditorLink.resolve(destination, from: fileURL) else { return }
        switch target {
        case .external(let url), .localFile(let url):
            openExternal(url)
        case .document(let url):
            onOpenFile(url)
        }
    }
}
#endif
