import GrimoireCore

#if os(macOS)
import AppKit
#else
import UIKit
#endif

#if os(macOS)
extension NSColor {
    public convenience init(_ color: PaletteColor) {
        self.init(
            srgbRed: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255, blue: CGFloat(color.blue) / 255,
            alpha: 1)
    }
}
#else
extension UIColor {
    public convenience init(_ color: PaletteColor) {
        self.init(
            red: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255, blue: CGFloat(color.blue) / 255,
            alpha: 1)
    }
}
#endif
