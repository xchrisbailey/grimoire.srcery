import Bedrock
import SwiftUI

/// Wraps banner action buttons across lines when horizontal space is tight, such as on a folded iPhone.
struct BannerActionsFlowLayout: Layout {
    var horizontalSpacing: CGFloat = Space.s2
    var verticalSpacing: CGFloat = Space.s2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let layout = arrange(subviews: subviews, maxWidth: maxWidth)
        return layout.size
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let layout = arrange(subviews: subviews, maxWidth: bounds.width)
        for (index, origin) in layout.origins.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: ProposedViewSize(layout.sizes[index])
            )
        }
    }

    private struct ArrangedLayout {
        let size: CGSize
        let origins: [CGPoint]
        let sizes: [CGSize]
    }

    private func arrange(subviews: Subviews, maxWidth: CGFloat) -> ArrangedLayout {
        var origins: [CGPoint] = []
        var sizes: [CGSize] = []
        origins.reserveCapacity(subviews.count)
        sizes.reserveCapacity(subviews.count)

        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            sizes.append(size)
            rowHeight = max(rowHeight, size.height)
            maxRowWidth = max(maxRowWidth, x + size.width)
            x += size.width + horizontalSpacing
        }

        let totalHeight = subviews.isEmpty ? 0 : y + rowHeight
        return ArrangedLayout(size: CGSize(width: maxRowWidth, height: totalHeight), origins: origins, sizes: sizes)
    }
}
