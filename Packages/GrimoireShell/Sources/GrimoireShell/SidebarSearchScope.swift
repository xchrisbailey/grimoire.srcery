import Foundation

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
