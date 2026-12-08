import Bedrock
import GrimoireCore
import GrimoireShell
import SwiftUI
import UIKit

/// The iPhone page toolbar's Share menu, offering Markdown, HTML, and paginated PDF.
struct PhoneShareMenu: View {
    let window: WindowState
    let document: OpenDocument
    @Environment(\.colorScheme) private var colorScheme
    @State private var isPreparing = false

    var body: some View {
        let wording = window.preferences.wording
        Menu {
            ForEach(PhoneShareFormat.allCases) { format in
                Button(format.title, systemImage: format.systemImage) {
                    share(format)
                }
            }
        } label: {
            Label(
                PhonePageToolbarAction.share.title(for: window.editorMode, wording: wording),
                systemImage: PhonePageToolbarAction.share.systemImage(for: window.editorMode, wording: wording))
        }
        .disabled(isPreparing)
    }

    private func share(_ format: PhoneShareFormat) {
        guard !isPreparing else { return }
        isPreparing = true
        let markdown = document.text
        let fileURL = document.url
        let isDark = colorScheme == .dark
        let preferences = window.preferences
        Task {
            defer { isPreparing = false }
            do {
                let items = try await PhonePageExport.prepareShareItems(
                    format: format,
                    markdown: markdown,
                    fileURL: fileURL,
                    isDark: isDark,
                    preferences: preferences)
                presentShareSheet(items: items)
            } catch {
                window.actions.error = error
            }
        }
    }

    private func presentShareSheet(items: [Any]) {
        guard let presenter = topViewController(), presenter.view.window != nil else { return }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            let isRTL = presenter.view.effectiveUserInterfaceLayoutDirection == .rightToLeft
            let anchorX = isRTL ? 44 : max(44, presenter.view.bounds.maxX - 44)
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: anchorX, y: 44, width: 1, height: 1)
        }
        presenter.present(controller, animated: true)
    }

    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let keyWindow =
            activeScene?.keyWindow
            ?? activeScene?.windows.first(where: \.isKeyWindow)
            ?? activeScene?.windows.first
        guard var presenter = keyWindow?.rootViewController else { return nil }
        while let presented = presenter.presentedViewController {
            presenter = presented
        }
        return presenter
    }
}

#if DEBUG
private struct PhoneShareMenuPreviewHost: View {
    @State private var window = PhoneLibraryController().makeWindow()
    @State private var document: OpenDocument?

    var body: some View {
        Group {
            if let document {
                PhoneShareMenu(window: window, document: document)
            } else {
                ProgressView()
            }
        }
        .task {
            let folder = URL.temporaryDirectory.appending(path: "grimoire-share-preview", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let page = folder.appending(path: "preview.md")
            try? Data("# Preview\n\nSample page.\n".utf8).write(to: page)
            document = try? await OpenDocument.open(url: page, autosaveDelay: .seconds(60))
        }
    }
}

#Preview("Share Menu (Light)") {
    PhoneShareMenuPreviewHost()
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .light)
}

#Preview("Share Menu (Dark)") {
    PhoneShareMenuPreviewHost()
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .dark)
}
#endif
