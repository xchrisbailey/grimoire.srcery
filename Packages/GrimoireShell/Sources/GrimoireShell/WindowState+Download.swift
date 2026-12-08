import Foundation
import GrimoireCore

/// Downloading or failed-download status for an undownloaded page being opened.
public enum PageDownloadState: Equatable, Sendable {
    case downloading(url: URL, name: String)
    case failed(url: URL, name: String, message: String)

    public var url: URL {
        switch self {
        case .downloading(let url, _), .failed(let url, _, _): url
        }
    }

    public var name: String {
        switch self {
        case .downloading(_, let name), .failed(_, let name, _): name
        }
    }
}

public extension WindowState {
    /// Cancels an active or failed page download and returns to an unselected state.
    func cancelDownload() {
        guard downloadState != nil else { return }
        cancelPendingOpen()
        openError = nil
        selectedFile = nil
        selectedLooseFile = nil
        preferredCompactColumn = .sidebar
    }

    /// Restarts a failed download for the selected page.
    func retryDownload() {
        guard case .failed(let url, let name, _) = downloadState else { return }
        cancelPendingOpen()
        openError = nil
        selectedFile = url
        selectedLooseFile = workspace?.looseFile(at: url)?.id
        downloadState = .downloading(url: url, name: name)
        preferredCompactColumn = .detail
        openTask = startOpenTask(
            url: url,
            generation: openGeneration,
            context: workspace,
            looseFileID: selectedLooseFile,
            isDownloading: true)
    }

    func isPageDownloaded(_ url: URL) -> Bool {
        let nodeDownloaded = workspace?.node(at: url)?.isDownloaded ?? true
        let checker = workspace?.isURLDownloaded ?? isURLDownloaded
        return nodeDownloaded && checker(url)
    }

    // MARK: - Search and palettes

    func showPalette(_ palette: Palette) {
        self.palette = self.palette == palette ? nil : palette
    }

    /// Toggles sidebar visibility in split view and between sidebar and detail when compact.
    func toggleSidebar() {
        columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
        preferredCompactColumn = preferredCompactColumn == .detail ? .sidebar : .detail
    }

    /// Starts Find in Project in the sidebar and brings the sidebar column into view.
    func beginSearch(with query: String? = nil) {
        search.begin(with: query, scope: .contents)
        columnVisibility = .all
        preferredCompactColumn = .sidebar
    }

    /// The trees changed: keep the index (and any search showing) current.
    func workspaceScanned() {
        guard let workspace else { return }
        index.update(from: workspace.folders)
        search.schedule(after: .zero)
    }

    /// Writes a document deleted elsewhere back to disk and refreshes its folder tree.
    @discardableResult
    func restoreDeletedDocument() async -> Bool {
        guard let document, document.isDeletedElsewhere else { return false }
        guard await document.restoreDeletedFile() else { return false }
        workspace?.refresh(of: document.url)
        return true
    }

    /// Closes a document deleted elsewhere without recreating its file on disk.
    func closeDeletedDocument() {
        guard let document, document.isDeletedElsewhere else { return }
        workspace?.unregister(document)
        document.discard()
        releaseDiscardedDocument()
    }
}
