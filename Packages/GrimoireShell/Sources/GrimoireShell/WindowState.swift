import Foundation
import GrimoireCore
import GrimoireEditor
import GrimoireIntelligence
import Observation
import SwiftUI

/// Alt text offered for an image: still being written while `alt` is nil.
public struct AltTextOffer: Equatable, Sendable {
    public var image: URL
    public var alt: String?

    public init(image: URL, alt: String? = nil) {
        self.image = image
        self.alt = alt
    }
}

/// An image read as markdown, waiting in a sheet to be checked and put in.
public struct ImageMarkdownDraft: Identifiable, Equatable, Sendable {
    public let id = UUID()
    /// Nil while the image is still being read.
    public var markdown: String?
    /// The image's link, to put the markdown after; nil for the caret.
    public var after: NSRange?

    public init(markdown: String? = nil, after: NSRange? = nil) {
        self.markdown = markdown
        self.after = after
    }
}

/// Identifies the open document presented in the Version Browser sheet.
public struct VersionBrowserTarget: Identifiable, Equatable {
    public let document: OpenDocument
    public var id: ObjectIdentifier { ObjectIdentifier(document) }

    public init(document: OpenDocument) {
        self.document = document
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }
}

/// Everything one window shows: its project, the open workspace, the selected file and
/// the document being edited. One project per window, one document per window.
@MainActor @Observable
public final class WindowState {
    public enum FolderImportKind: Equatable, Sendable {
        case addFolders
        case connectSyncedFolder(SyncedFolder)
        case grantParentFolder
    }

    public enum ProjectPrompt: Equatable, Sendable {
        case new
        case rename(Project.ID)
    }

    public let library: ProjectLibrary
    public let preferences: Preferences
    public let actions: FileActions
    public let editor = EditorProxy()
    public private(set) var index = ProjectIndex()
    public let search = ProjectSearch()
    public let ask = ProjectAsk()
    public var semantic: SemanticIndex?
    public var palette: Palette?
    public var versionsTarget: VersionBrowserTarget?
    public var showsVersions: Bool {
        get { versionsTarget != nil }
        set {
            if newValue {
                if let document { versionsTarget = VersionBrowserTarget(document: document) }
            } else {
                versionsTarget = nil
            }
        }
    }
    public var altTextOffer: AltTextOffer?
    public var imageMarkdown: ImageMarkdownDraft?

    public internal(set) var projectID: Project.ID?
    public internal(set) var workspace: Workspace?
    public internal(set) var selectedFile: URL?
    public var refusedSelections = 0
    public internal(set) var selectedLooseFile: LooseFile.ID?
    public internal(set) var document: OpenDocument?
    @ObservationIgnored public var deferredDocuments: [DeferredDocument] = []
    @ObservationIgnored public var receivedPublications: Set<UUID> = []
    @ObservationIgnored public var presentationID: UUID?
    @ObservationIgnored public var platformHost: AnyObject?
    public var openError: Error?
    public internal(set) var downloadState: PageDownloadState?
    @ObservationIgnored public var isURLDownloaded: @Sendable (URL) -> Bool = { FileScanner.isDownloaded($0) }
    public var projectPrompt: ProjectPrompt?
    public var isImportingFolder = false
    public var pendingFolderImport: FolderImportKind?
    public var showsSettings = false
    public var focusMode = false
    /// Preview or Raw for the open file. Each file remembers its own.
    public var editorMode: EditorMode = .preview {
        didSet {
            if let selectedFile, editorMode != oldValue {
                FileModes.remember(editorMode, for: selectedFile, defaults: fileModesDefaults)
            }
        }
    }

    /// Switches the open page between Preview and Raw, remembering the choice per file.
    public func toggleEditorMode() {
        editorMode = editorMode == .preview ? .raw : .preview
    }

    /// Whether the open page shows Raw rather than Preview, for the View menu's toggle.
    public var isRawSource: Bool {
        get { editorMode == .raw }
        set { editorMode = newValue ? .raw : .preview }
    }

    /// Whether focus mode is on, for the View menu's toggle.
    public var isFocusMode: Bool {
        get { focusMode }
        set { setFocusMode(newValue) }
    }
    public var columnVisibility: NavigationSplitViewVisibility = .all
    public var preferredCompactColumn: NavigationSplitViewColumn = .sidebar
    @ObservationIgnored private var visibilityBeforeFocus: NavigationSplitViewVisibility = .all

    /// The active vocabulary (plain or magic wording) for user-facing labels.
    public var wording: Wording { preferences.wording }
    @ObservationIgnored var fileModesDefaults: UserDefaults
    @ObservationIgnored let versions: VersionStore
    @ObservationIgnored let conflictVersionStore: any ConflictVersionStore
    @ObservationIgnored public var altTextTask: Task<Void, Never>?
    @ObservationIgnored public var imageMarkdownTask: Task<Void, Never>?
    @ObservationIgnored var openTask: Task<Void, Never>?
    @ObservationIgnored var pendingSelectionTask: Task<Void, Never>?
    @ObservationIgnored var openGeneration: UInt64 = 0
    @ObservationIgnored var closeTask: Task<Bool, Never>?
    @ObservationIgnored var closeTaskID: UInt64 = 0
    @ObservationIgnored var transitionGeneration: UInt64 = 0
    @ObservationIgnored var pendingReveal: (url: URL, range: NSRange)?

    // MARK: - Platform and multi-window hooks

    @ObservationIgnored public var confirmDiscard: ((ReleaseRefusal, String) -> Bool)?
    @ObservationIgnored public var confirmDiscardLoss: ((String) -> Bool)?
    @ObservationIgnored public var confirmDiscardAsync: (@MainActor (ReleaseRefusal, String) async -> Bool)?
    @ObservationIgnored public var confirmDiscardLossAsync: (@MainActor (String) async -> Bool)?
    @ObservationIgnored public var onBindFolders: (() -> Void)?
    @ObservationIgnored public var onGrantParentFolder: (() -> Void)?
    @ObservationIgnored public var onConnectSyncedFolder: ((SyncedFolder) -> Void)?
    @ObservationIgnored public var onDeleteProject: ((Project.ID) async throws -> Bool)?
    @ObservationIgnored public var openExternalURL: ((URL) -> Void)?
    @ObservationIgnored public var onRevealRange: ((NSRange) -> Void)?
    @ObservationIgnored public var onCheckIntelligenceAvailable: ((Project?) -> Bool)?
    @ObservationIgnored public var onImageCommand: ((IntelligenceCast) -> Bool)?
    @ObservationIgnored public var onStreamIntoSelection:
        ((AsyncThrowingStream<String, Error>, String, @escaping (Error) -> Void) -> Void)?
    @ObservationIgnored public var onStreamReplacing:
        ((AsyncThrowingStream<String, Error>, NSRange, String, @escaping (Error) -> Void) -> Void)?
    @ObservationIgnored public var streamWriting:
        ((WritingCommand, WritingContext) -> AsyncThrowingStream<String, Error>)?
    @ObservationIgnored public var streamRequest: ((IntelligenceRequest) -> AsyncThrowingStream<String, Error>)?
    @ObservationIgnored public var onBringToFront: (() -> Void)?
    @ObservationIgnored public var onDidSave: (() -> Void)?
    @ObservationIgnored public var onItemMoved: ((URL, URL) -> Void)?
    @ObservationIgnored public var onItemTrashed: ((URL) -> Void)?
    @ObservationIgnored public var onWillRelease: (() async -> Bool)?
    @ObservationIgnored public var onDidUnbind: (() -> Void)?
    @ObservationIgnored public var onWillPerformDestructiveOperation: ((DestructiveLifecyclePlan) async -> Bool)?
    @ObservationIgnored public var onCloseBlocked: (() -> Void)?
    @ObservationIgnored public var onClosed: (() -> Void)?
    /// Wraps `suspend()` in platform background execution time (such as `beginBackgroundTask` on iOS).
    @ObservationIgnored public var withBackgroundTime: ((@MainActor () async -> Void) async -> Void)?

    public init(
        library: ProjectLibrary,
        preferences: Preferences = .shared,
        fileModesDefaults: UserDefaults = .standard,
        versions: VersionStore = .standard,
        conflictVersionStore: any ConflictVersionStore = FileVersionConflictStore()
    ) {
        self.library = library
        self.preferences = preferences
        self.actions = FileActions(preferences: preferences)
        self.fileModesDefaults = fileModesDefaults
        self.versions = versions
        self.conflictVersionStore = conflictVersionStore
        search.semantic = { [weak self] in self?.currentSemanticIndex() }
        actions.didCreate = { [weak self] created in
            guard let self else { return }
            let previous = pendingSelectionTask
            pendingSelectionTask = Task {
                _ = await previous?.value
                await self.openCreatedDocument(created)
            }
        }
        actions.didMove = { [weak self] from, to in
            guard let self else { return }
            if let onItemMoved {
                onItemMoved(from, to)
            } else {
                itemMoved(from: from, to: to)
            }
        }
        actions.didTrash = { [weak self] url in
            guard let self else { return }
            if let onItemTrashed {
                onItemTrashed(url)
            } else {
                itemTrashed(url)
            }
        }
        actions.willRelease = { [weak self] in
            guard let self else { return false }
            if let onWillRelease { return await onWillRelease() }
            return await prepareForRelease()
        }
        configureDestructiveActions()
        actions.retryReconciliation = { [weak self] in await self?.retryRecovery() }
        actions.filePresenterForURL = { [weak self] url in
            guard let self, let document else { return nil }
            let docPath = document.url.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
            let itemPath = url.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
            let prefix = itemPath.hasSuffix("/") ? itemPath : itemPath + "/"
            if docPath == itemPath || docPath.hasPrefix(prefix) {
                return document.filePresenter
            }
            return nil
        }
    }

    public var project: Project? { projectID.flatMap(library.project) }

    // MARK: - Project

    /// Shows project `id`, reopening the file it last had open unless `openLastFile` is false.
    @discardableResult
    public func selectProject(_ id: Project.ID?, openLastFile: Bool = true) async -> Bool {
        guard id != projectID else { return true }
        transitionGeneration &+= 1
        let transition = transitionGeneration
        guard await prepareForRelease(offeringDiscard: true), transitionGeneration == transition,
            await closeDocument(), transitionGeneration == transition
        else { return false }
        cancelPendingOpen()
        workspace?.deactivate()
        projectID = id
        selectedFile = nil
        selectedLooseFile = nil
        guard let id else {
            workspace = nil
            return true
        }
        index = ProjectIndex()
        search.index = index
        search.end()
        ask.end()
        semantic = nil
        index.onRead = { [weak self] in self?.indexMeanings() }
        let extensions = Set(preferences.fileExtensions(for: library.project(id)))
        let workspace = Workspace(
            projectID: id, library: library,
            scanner: FileScanner(extensions: extensions, listing: preferences.fileListing))
        workspace.activate()
        self.workspace = workspace
        if openLastFile, let reference = project?.lastOpenedFile, let url = workspace.url(for: reference) {
            await select(url)
        }
        return true
    }

    /// Asks the platform folder picker (or SwiftUI `fileImporter` via `isAddingFolders`) to
    /// choose folders for this window's project.
    public func requestBindFolders() {
        guard projectID != nil else { return }
        if let onBindFolders {
            onBindFolders()
        } else {
            isAddingFolders = true
        }
    }

    /// Deletes `id`, coordinating multi-window projects through `onDeleteProject` when set.
    @discardableResult
    public func deleteProject(_ id: Project.ID) async throws -> Bool {
        if let onDeleteProject {
            return try await onDeleteProject(id)
        }
        while true {
            guard await prepareProjectDeletion() else { return false }
            let needsSave =
                (document?.isDeletedElsewhere == false && document?.isDirty == true)
                || (document?.isWriting == true)
            if !needsSave && deferredDocuments.isEmpty { break }
        }
        try library.deleteProject(id)
        if projectID == id {
            let fallback = library.projects.first?.id
            let transitioned = await selectProject(fallback, openLastFile: false)
            precondition(transitioned, "A prepared project deletion must retire its saved documents")
        }
        return true
    }

    /// Focus mode shows only the editor: the sidebar and toolbar step away until esc.
    public func setFocusMode(_ isOn: Bool) {
        guard isOn != focusMode else { return }
        focusMode = isOn
        if isOn {
            visibilityBeforeFocus = columnVisibility
            columnVisibility = .detailOnly
        } else {
            columnVisibility = visibilityBeforeFocus
        }
    }

    /// The sidebar's selection. Setting it opens that page, or closes the current one.
    public var sidebarSelection: URL? {
        get { selectedFile }
        set {
            Task { await select(newValue) }
        }
    }
}

public extension FocusedValues {
    /// The key window's state, for menu bar commands.
    @Entry var windowState: WindowState?
}
