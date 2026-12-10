import SwiftUI

/// The bottom-right triangle of a Theme family swatch: everything on the dark side of the
/// diagonal from the top-right corner to the bottom-left one, so a paired family keeps its
/// light palette in the top-left.
struct DiagonalDarkHalf: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
