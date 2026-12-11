import Foundation
import GrimoireCore
import GrimoireIntelligence
import Observation

/// Which mode the sidebar search field searches over: page names or page contents.
public enum SidebarSearchScope: String, CaseIterable, Identifiable, Hashable, Sendable {
    case pages
    case contents

    public var id: Self { self }

    public var title: String {
        switch self {
        case .pages: String(localized: "Pages")
        case .contents: String(localized: "Contents")
        }
    }
}

/// Find in Project (⇧⌘E): a query over every page in the window's project, with results
/// listed in the sidebar by file or filtered by page name.
@MainActor @Observable
public final class ProjectSearch {
    public var isActive = false {
        didSet {
            if !isActive {
                task?.cancel()
                isSearching = false
            } else if oldValue != isActive {
                schedule()
            }
        }
    }
    public var scope: SidebarSearchScope = .pages {
        didSet { if scope != oldValue { schedule() } }
    }
    public var query = "" {
        didSet { if query != oldValue { schedule() } }
    }
    public var caseSensitive = false {
        didSet { if caseSensitive != oldValue { schedule() } }
    }
    public var regex = false {
        didSet { if regex != oldValue { schedule() } }
    }
    public var wholeWord = false {
        didSet { if wholeWord != oldValue { schedule() } }
    }
    public private(set) var results: [FileMatches] = []
    /// Pages matching `query` by name and path, for the Pages sidebar scope. Recomputed when
    /// the query, scope, or project index changes, never on view reads.
    public private(set) var pageResults: [IndexedDocument] = []
    /// Whether the query is a regular expression that doesn't compile. Kept beside the query
    /// so the sidebar doesn't compile one per body evaluation.
    public private(set) var isPatternInvalid = false
    /// Passages that match the query's meaning without containing it, when intelligence is on.
    public private(set) var related: [PassageHit] = []
    public private(set) var isSearching = false
    /// Bumped to ask the search field to take focus.
    public private(set) var focusRequest = 0

    @ObservationIgnored public var index: ProjectIndex? {
        didSet { pageResults = [] }
    }
    @ObservationIgnored public var semantic: (() -> SemanticIndex?)?
    /// Finds passages related by meaning. Replaced in tests to control when a lookup returns.
    @ObservationIgnored public var relatedProvider: (String, SemanticIndex?) async -> [PassageHit] = { query, index in
        await related(to: query, in: index)
    }
    @ObservationIgnored private var task: Task<Void, Never>?

    public init() {}

    public var search: TextSearch {
        TextSearch(query, caseSensitive: caseSensitive, regex: regex, wholeWord: wholeWord)
    }

    public var matchCount: Int { results.reduce(0) { $0 + $1.matches.count } }

    public func begin(with query: String? = nil, scope: SidebarSearchScope = .contents) {
        self.scope = scope
        if let query, !query.isEmpty { self.query = query }
        isActive = true
        focusRequest += 1
        schedule()
    }

    public func end() {
        isActive = false
        task?.cancel()
    }

    /// Searches again after a short pause in typing, or now when the index changed.
    public func schedule(after delay: Duration = .milliseconds(120)) {
        task?.cancel()
        let search = search
        refreshPageResults(isInvalid: search.isInvalid)
        guard isActive, scope == .contents, let index, !isPatternInvalid, !query.isEmpty else {
            results = []
            related = []
            isSearching = false
            return
        }
        let semantic = regex ? nil : semantic?()
        isSearching = true
        task = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await index.waitUntilRead()
            guard !Task.isCancelled else { return }
            let results = await index.search(search)
            guard !Task.isCancelled, let self else { return }
            self.results = results
            let related = await self.relatedProvider(search.query, semantic)
            guard !Task.isCancelled else { return }
            self.related = related
            self.isSearching = false
        }
    }

    /// Caches the page-name ranking and pattern validity for this query, so a view body
    /// only reads them.
    private func refreshPageResults(isInvalid: Bool) {
        isPatternInvalid = isInvalid
        guard scope == .pages, let index else { return }
        pageResults = FuzzyMatch.rank(index.documents, by: query) { $0.name + " " + $0.path }
    }

    /// The best passages by meaning that don't contain the query itself (those are in the
    /// results already). Only for queries of a few letters or more.
    private static func related(to query: String, in index: SemanticIndex?) async -> [PassageHit] {
        guard let index, query.count >= 4 else { return [] }
        let hits = await index.search(query, limit: 12)
        return Array(
            hits.filter { $0.score >= 0.3 && $0.passage.text.range(of: query, options: .caseInsensitive) == nil }
                .prefix(5))
    }
}
