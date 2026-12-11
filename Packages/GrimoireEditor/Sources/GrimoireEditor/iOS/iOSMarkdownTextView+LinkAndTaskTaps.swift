#if os(iOS)
import UIKit

/// Link and task-checkbox hit testing in `MarkdownTextView` via TextKit 2.
extension MarkdownTextView {
    @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        _ = handleTap(at: recognizer.location(in: self))
    }

    @discardableResult
    func handleTap(at point: CGPoint) -> Bool {
        if let offset = taskLine(at: point) {
            onToggleTask?(offset)
            return true
        }
        if let link = link(at: point) {
            onOpenLink?(link)
            return true
        }
        return false
    }

    /// The document offset of the task line whose drawn checkbox is under `point`.
    func taskLine(at point: CGPoint) -> Int? {
        guard let layoutManager = textLayoutManager, let storage = textContentStorage else { return nil }
        let containerPoint = CGPoint(x: point.x - textContainerInset.left, y: point.y - textContainerInset.top)
        let fragment: MarkdownLayoutFragment?
        if let direct = layoutManager.textLayoutFragment(for: containerPoint) as? MarkdownLayoutFragment {
            fragment = direct
        } else if let position = closestPosition(to: CGPoint(x: bounds.midX, y: point.y)) {
            let rawOffset = offset(from: beginningOfDocument, to: position)
            let clampedOffset = min(rawOffset, max(0, textStorage.length - 1))
            if let location = storage.location(storage.documentRange.location, offsetBy: clampedOffset) {
                fragment = layoutManager.textLayoutFragment(for: location) as? MarkdownLayoutFragment
            } else {
                fragment = nil
            }
        } else {
            fragment = nil
        }
        guard let fragment, case .task(_, let indent) = fragment.decoration.kind else { return nil }
        let padding = textContainer.lineFragmentPadding
        let frame = fragment.layoutFragmentFrame
        let size = LineDecoration.checkboxSize
        let box = CGRect(
            x: padding + indent,
            y: frame.minY + fragment.firstLineCenterY - size / 2,
            width: size,
            height: size)
        let target = LineDecoration.taskHitTarget(
            around: box, in: CGRect(origin: .zero, size: textContainer.size))
        guard target.contains(containerPoint), let range = fragment.textElement?.elementRange else { return nil }
        return storage.offset(from: storage.documentRange.location, to: range.location)
    }

    /// The markdown link destination at `point`, resolved purely via TextKit 2.
    func link(at point: CGPoint) -> String? {
        guard textStorage.length > 0,
            let layoutManager = textLayoutManager,
            let storage = textContentStorage
        else { return nil }
        let containerPoint = CGPoint(x: point.x - textContainerInset.left, y: point.y - textContainerInset.top)
        guard let fragment = layoutManager.textLayoutFragment(for: containerPoint),
            let elementRange = fragment.textElement?.elementRange
        else { return nil }
        let fragmentPoint = CGPoint(
            x: containerPoint.x - fragment.layoutFragmentFrame.minX,
            y: containerPoint.y - fragment.layoutFragmentFrame.minY)
        guard
            let lineFragment = fragment.textLineFragments.first(where: {
                $0.typographicBounds.insetBy(dx: -4, dy: -4).contains(fragmentPoint)
            })
        else { return nil }
        let linePoint = CGPoint(
            x: fragmentPoint.x - lineFragment.typographicBounds.minX,
            y: fragmentPoint.y - lineFragment.typographicBounds.minY)
        let fragmentOffset = storage.offset(from: storage.documentRange.location, to: elementRange.location)
        let index = fragmentOffset + lineFragment.characterRange.location + lineFragment.characterIndex(for: linePoint)
        for candidate in [index, index - 1] where candidate >= 0 && candidate < textStorage.length {
            if let link = textStorage.attribute(.grimoireLink, at: candidate, effectiveRange: nil) as? String {
                return link
            }
        }
        return nil
    }
}

extension MarkdownTextView: UIGestureRecognizerDelegate {
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === tapRecognizer else { return true }
        let point = touch.location(in: self)
        return taskLine(at: point) != nil || link(at: point) != nil
    }
}
#endif
