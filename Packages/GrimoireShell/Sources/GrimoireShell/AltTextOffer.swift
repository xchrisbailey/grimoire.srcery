import Foundation

/// Alt text offered for an image: still being written while `alt` is nil.
public struct AltTextOffer: Equatable, Sendable {
    public var image: URL
    public var alt: String?

    public init(image: URL, alt: String? = nil) {
        self.image = image
        self.alt = alt
    }
}
