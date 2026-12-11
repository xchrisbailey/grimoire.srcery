import Bedrock
import GrimoireCore
import SwiftUI

/// One conflict action, tied to the page it resolves so a change of page drops it.
private struct ConflictResolution: Equatable {
    enum Action: Equatable {
        case keepMine
        case loadCurrentDisk
        case loadVersion(FileConflictVersion)
    }

    var url: URL
    var action: Action
}

/// Conflict banner offering Keep Mine, Load Current Disk / Load Theirs when a disk conflict exists,
/// and a Load button for every unresolved file-provider conflict version.
struct DocumentConflictBanner: View {
    let document: OpenDocument

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @State private var resolution: ConflictResolution?

    private var isResolving: Bool { resolution != nil }

    private var fileName: String { document.url.lastPathComponent }

    private var messageText: String {
        let versionsCount = document.conflictVersions.count
        if document.conflict != nil, versionsCount > 0 {
            return String(localized: "\(fileName) changed on disk and has iCloud conflict versions.")
        }
        if versionsCount > 0 {
            return String(localized: "\(fileName) has ^[\(versionsCount) iCloud conflict version](inflect: true).")
        }
        return String(localized: "\(fileName) changed on disk while you were editing.")
    }

    var body: some View {
        DocumentBanner(
            text: messageText,
            iconTint: Colors.warning,
            textColor: Colors.warningText,
            surface: Colors.warningSubtle
        ) {
            Button("Keep Mine", action: keepMine)
                .disabled(isResolving)
            if document.conflict != nil {
                Button(
                    document.conflictVersions.isEmpty
                        ? String(localized: "Load Theirs")
                        : String(localized: "Load Current Disk"),
                    action: loadCurrentDisk
                )
                .disabled(isResolving)
            }
            ForEach(document.conflictVersions.enumerated(), id: \.element.id) { index, version in
                Button(loadVersionTitle(version, index: index)) {
                    loadConflictVersion(version)
                }
                .disabled(isResolving)
            }
        }
        .task(id: resolution) { await runResolution() }
        .onChange(of: document.url) { _, _ in resolution = nil }
    }

    private func loadVersionTitle(_ version: FileConflictVersion, index: Int) -> String {
        let detail = versionDetail(version, index: index)
        return String(localized: "Load \(detail)")
    }

    private func versionDetail(_ version: FileConflictVersion, index: Int) -> String {
        let device = version.savingComputerName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatStyle = Date.FormatStyle(
            date: .abbreviated,
            time: .shortened,
            locale: locale,
            calendar: calendar,
            timeZone: timeZone
        )
        let formattedDate = version.modificationDate?.formatted(formatStyle)
        switch (device?.isEmpty == false ? device : nil, formattedDate) {
        case (let name?, let date?):
            return "\(name) · \(date)"
        case (let name?, nil):
            return name
        case (nil, let date?):
            return date
        case (nil, nil):
            return String(localized: "Conflict Version \(index + 1)")
        }
    }

    private func keepMine() {
        resolve(.keepMine)
    }

    private func loadCurrentDisk() {
        if document.conflictVersions.isEmpty {
            document.loadTheirs()
            return
        }
        resolve(.loadCurrentDisk)
    }

    private func loadConflictVersion(_ version: FileConflictVersion) {
        resolve(.loadVersion(version))
    }

    private func resolve(_ action: ConflictResolution.Action) {
        guard resolution == nil else { return }
        resolution = ConflictResolution(url: document.url, action: action)
    }

    private func runResolution() async {
        guard let resolution else { return }
        defer { if self.resolution == resolution { self.resolution = nil } }
        guard resolution.url == document.url else { return }
        switch resolution.action {
        case .keepMine:
            await document.keepMine()
        case .loadCurrentDisk:
            await document.loadCurrentDisk()
        case .loadVersion(let version):
            await document.loadConflictVersion(version)
        }
    }
}

#if DEBUG
private struct PreviewConflictStore: ConflictVersionStore {
    let versions: [FileConflictVersion]

    func unresolvedVersions(of url: URL) async -> [FileConflictVersion] { versions }
    func resolve(
        _ versionIDs: Set<String>, of url: URL, filePresenter: (any NSFilePresenter & Sendable)?
    ) async throws {}
}

private struct DocumentConflictBannerPreviewHost: View {
    @State private var document: OpenDocument?

    var body: some View {
        VStack {
            if let document {
                DocumentConflictBanner(document: document)
            }
            Spacer()
        }
        .task {
            guard document == nil else { return }
            let root = FileManager.default.temporaryDirectory
                .appending(path: "grimoire-conflict-preview-\(UUID().uuidString)", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let page = root.appending(path: "notes.md")
            try? Data("Current text".utf8).write(to: page)
            let store = PreviewConflictStore(versions: [
                FileConflictVersion(
                    id: "v1",
                    text: "Phone draft",
                    modificationDate: .now.addingTimeInterval(-300),
                    savingComputerName: "Chris's iPhone"
                ),
                FileConflictVersion(
                    id: "v2",
                    text: "Mac draft",
                    modificationDate: .now.addingTimeInterval(-900),
                    savingComputerName: "Chris's Mac"
                ),
            ])
            document = try? await OpenDocument.open(
                url: page,
                autosaveDelay: .seconds(60),
                conflictVersionStore: store
            )
        }
    }
}

#Preview("Conflict Versions Banner (Light)") {
    DocumentConflictBannerPreviewHost()
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .light)
}

#Preview("Conflict Versions Banner (Dark)") {
    DocumentConflictBannerPreviewHost()
        .tint(Colors.primary)
        .bedrockFontSet(.geist)
        .environment(\.colorScheme, .dark)
}
#endif
