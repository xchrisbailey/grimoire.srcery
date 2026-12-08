import Foundation
import GrimoireCore

/// Where a tapped markdown link points, resolved relative to the open document.
public enum EditorLinkTarget: Equatable, Sendable {
    case external(URL)
    case document(URL)
    case localFile(URL)
}

/// Resolves a markdown link destination relative to the open page's URL.
public enum EditorLink {
    public static func resolve(_ destination: String, from fileURL: URL?) -> EditorLinkTarget? {
        let trimmed = destination.trimmingCharacters(in: .whitespaces)
        if let url = URL(string: trimmed), let scheme = url.scheme, scheme != "file" {
            return .external(url)
        }
        let path =
            trimmed.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        guard !path.isEmpty, let folder = fileURL?.deletingLastPathComponent() else { return nil }
        let decoded = path.removingPercentEncoding ?? path
        let target =
            decoded.hasPrefix("/") ? URL(filePath: decoded) : folder.appending(path: decoded).standardizedFileURL
        if GrimoireCore.documentExtensions.contains(target.pathExtension.lowercased()) {
            return .document(target)
        }
        return .localFile(target)
    }
}
