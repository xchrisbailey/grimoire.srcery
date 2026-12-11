import Foundation

extension LocalizedStringResource {
    /// The source key, for list identity. Resolving the text instead would bake in the locale.
    var sourceKey: String { String(describing: key) }
}
