import Foundation
import GrimoireCore
import Observation

public struct CreatedDocumentOpenError: LocalizedError {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public var errorDescription: String? {
        String(
            localized:
                """
                The document was created at \(url.path(percentEncoded: false)), but couldn’t be opened.
                Open that file; don’t create another copy.
                """
        )
    }
}

/// A project folder awaiting an alias prompt, with the name it had when the prompt opened.
public struct AliasPrompt: Equatable, Sendable {
    public var id: FolderRoot.ID
    public var name: String

    public init(id: FolderRoot.ID, name: String) {
        self.id = id
        self.name = name
    }
}

/// The folder whose content template the configuration sheet edits.
public struct ContentTemplateFolder: Identifiable, Equatable, Sendable {
    public var folder: URL
    public var id: URL { folder }

    public init(folder: URL) {
        self.folder = folder
    }
}

/// Runs the tree's file operations and holds the prompts they need (rename, alias,
/// banish, errors).
@MainActor @Observable
public final class FileActions {
    public var renaming: URL?
    public var newName = ""
    /// The project folder being given an alias, and the name it had when the prompt opened.
    public var aliasing: AliasPrompt?
    public var newAlias = ""
    public var destructivePlan: DestructiveLifecyclePlan?
    public var destructiveNotice: String?
    public var regrantingFolder: FolderRoot.ID?
    public var isRegrantingFolder = false
    public var pendingRootAccessPlan: RootAccessPlan?
    public var error: Error?
    /// The error to show as an alert. Errors raised while one of the file-action sheets is open
    /// belong to that sheet, so they wait until it closes.
    public var alertError: Error? {
        get {
            guard creationPlan == nil, configuringTemplate == nil, destructivePlan == nil else { return nil }
            return error
        }
        set { error = newValue }
    }
    public var configuringTemplate: ContentTemplateFolder?
    public var creationPlan: DocumentCreationPlan?
    public var creationStem = ""
    public var creationNameEdited = false
    /// The creation sheet's name field. Editing it marks the name as the user's own.
    public var editedCreationStem: String {
        get { creationStem }
        set {
            creationStem = newValue
            creationNameEdited = true
        }
    }
    public var creationNotice: String?
    public var creationSourceFailed = false
    public var creationAttemptFailed = false
    @ObservationIgnored private var pendingHandoff: PublishedDocument?
    @ObservationIgnored private var pendingTemplateEdit: URL?
    /// Folders still to be offered an alias after this one, from binding several at once.
    @ObservationIgnored var aliasQueue: [AliasPrompt] = []
    private let preferences: Preferences

    /// Called after a page is conjured, so the window can open it.
    @ObservationIgnored public var didCreate: ((PublishedDocument) -> Void)?
    /// Called after an item is renamed or moved, with its old and new URLs.
    @ObservationIgnored public var didMove: ((URL, URL) -> Void)?
    /// Called after an item goes to the Trash.
    @ObservationIgnored public var didTrash: ((URL) -> Void)?
    /// Called before a folder or loose file leaves the project and its access ends, so the
    /// window can save what it has open while it still can.
    @ObservationIgnored public var willRelease: (() async -> Bool)?
    @ObservationIgnored public var willPerformDestructiveOperation: ((DestructiveLifecyclePlan) async -> Bool)?
    @ObservationIgnored public var didUnbind: (() -> Void)?
    @ObservationIgnored public var retryReconciliation: (() async -> Void)?
    @ObservationIgnored public var filePresenterForURL: ((URL) -> (any NSFilePresenter)?)?

    public init(preferences: Preferences = .shared) {
        self.preferences = preferences
    }

    /// Conjures a page in `folder` and opens it, then offers to name it when `rename` is set.
    @discardableResult
    public func createDocument(in folder: URL, workspace: Workspace, rename: Bool = true) -> URL? {
        do {
            let plan = try workspace.prepareDocument(in: folder, filenamePattern: preferences.newFileName)
            if plan.requiresNaming {
                creationPlan = plan
                creationStem = plan.suggestedStem
                creationNameEdited = false
                creationNotice = nil
                creationSourceFailed = false
                creationAttemptFailed = false
                return nil
            }
            return handleCreation(
                workspace.createDocument(plan, naming: .generated), workspace: workspace, rename: rename)
        } catch {
            self.error = error
            return nil
        }
    }

    public func confirmCreation(workspace: Workspace, recovery: DocumentRecoveryIntent = .retry) {
        guard let plan = creationPlan else { return }
        let naming: DocumentNamingIntent = creationNameEdited ? .edited(creationStem) : .generated
        creationSourceFailed = false
        creationAttemptFailed = false
        _ = handleCreation(
            workspace.createDocument(plan, naming: naming, recovery: recovery), workspace: workspace, rename: false)
    }

    public func cancelCreation(workspace: Workspace) {
        if let plan = creationPlan { cancelCreation(workspace: workspace, plan: plan) }
    }

    /// Cancels the creation that presented `plan`, which a sheet's dismissal may already have cleared.
    public func cancelCreation(workspace: Workspace, plan: DocumentCreationPlan) {
        _ = workspace.createDocument(plan, naming: .generated, confirmed: false)
        if creationPlan?.id == plan.id { creationPlan = nil }
    }

    public func replaceCreationSource(_ source: URL, workspace: Workspace) {
        guard let plan = creationPlan else { return }
        switch workspace.repairDocumentTemplate(plan, replacement: source) {
        case .repaired(let updated):
            creationPlan = updated
            creationSourceFailed = false
            creationAttemptFailed = false
            creationNotice = String(
                localized:
                    "The replacement was saved. You can create the document or cancel without undoing the repair.")
        case .reviewNeeded(let updated):
            _ = handleCreation(.reviewNeeded(updated), workspace: workspace, rename: false)
        case .failed(let failure):
            creationNotice = failure.localizedDescription
        case .savedButUnavailable(let failure):
            creationSourceFailed = false
            creationAttemptFailed = true
            creationNotice =
                String(
                    localized:
                        """
                        The replacement was saved, but creation details are unavailable.
                        \(failure.localizedDescription)
                        """
                )
        case .cancelled:
            break
        }
    }

    public func creationDismissed() {
        creationPlan = nil
        guard let published = pendingHandoff else { return }
        pendingHandoff = nil
        didCreate?(published)
    }

    public func openTemplateAfterDismissal(_ source: PublishedDocument, workspace: Workspace) {
        workspace.refresh(of: source.url)
        workspace.setExpanded(source.url.deletingLastPathComponent(), true)
        pendingHandoff = source
    }

    public func editTemplateAfterDismissal(_ source: URL) {
        pendingTemplateEdit = source
    }

    public func templateConfigurationDismissed(select: (URL) -> Void) {
        configuringTemplate = nil
        if let source = pendingTemplateEdit {
            pendingTemplateEdit = nil
            select(source)
        }
        creationDismissed()
    }

    private func handleCreation(_ result: DocumentCreationResult, workspace: Workspace, rename: Bool) -> URL? {
        switch result {
        case .published(let published):
            return finishCreation(published, workspace: workspace, rename: rename)
        case .reviewNeeded(let updated):
            creationSourceFailed = false
            creationAttemptFailed = false
            if creationPlan == nil {
                creationStem = updated.suggestedStem
                creationNameEdited = false
            }
            creationPlan = updated
            creationNotice = String(localized: "Creation details changed. Review them, then confirm again.")
        case .invalidName(let failure):
            creationNotice = failure.localizedDescription
        case .sourceFailure(let plan, let failure):
            showSourceFailure(plan, failure: failure, workspace: workspace)
        case .failed(let failure), .contextUnavailable(let failure):
            creationAttemptFailed = true
            creationNotice = failure.localizedDescription
            if creationPlan == nil { error = failure }
        case .publishedButUnavailable(let url):
            creationPlan = nil
            creationNotice = nil
            error = CreatedDocumentOpenError(url: url)
        case .alreadyPublished:
            creationPlan = nil
            creationNotice = nil
        case .cancelled:
            break
        }
        return nil
    }

    private func creationSourcePath(_ plan: DocumentCreationPlan) -> String {
        if let url = plan.source { return url.path(percentEncoded: false) }
        if case .useSource(let reference) = plan.assignment?.choice {
            return "[" + reference.rootID.uuidString + "]/" + reference.relativePath
        }
        return ""
    }

    private func finishCreation(_ published: PublishedDocument, workspace: Workspace, rename: Bool) -> URL {
        workspace.refresh(of: published.url)
        workspace.setExpanded(published.url.deletingLastPathComponent(), true)
        // Destination review can present a sheet even when the output keeps legacy editor behavior.
        let awaitsDismissal = creationPlan != nil
        creationPlan = nil
        creationNotice = nil
        if awaitsDismissal {
            pendingHandoff = published
        } else {
            didCreate?(published)
            if rename { startRename(published.url) }
        }
        return published.url
    }

    private func showSourceFailure(_ plan: DocumentCreationPlan, failure: Error, workspace: Workspace) {
        creationPlan = plan
        if !creationNameEdited { creationStem = plan.suggestedStem }
        creationSourceFailed = true
        let ownerPath = plan.assignment.flatMap { workspace.url(for: $0.owner) }?.path(percentEncoded: false) ?? ""
        creationNotice =
            String(
                localized:
                    """
                    Template source: \(creationSourcePath(plan))
                    Owning folder: \(ownerPath)
                    \(failure.localizedDescription)
                    """
            )
    }

    func showNextAlias() {
        guard aliasing == nil, !aliasQueue.isEmpty else { return }
        let next = aliasQueue.removeFirst()
        aliasing = next
        newAlias = next.name
    }
}
