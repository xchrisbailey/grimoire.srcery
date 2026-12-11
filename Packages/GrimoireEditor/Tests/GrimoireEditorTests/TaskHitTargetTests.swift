import CoreGraphics
import Testing

@testable import GrimoireEditor

/// The touch area for a drawn task checkbox: at least 44 points a side on iOS, still
/// centred on the checkbox, and kept inside the text container.
@Suite struct TaskHitTargetTests {
    private let container = CGRect(x: 0, y: 0, width: 320, height: 600)

    @Test func aSmallCheckboxGetsAFortyFourPointTargetCentredOnIt() {
        let checkbox = CGRect(x: 100, y: 200, width: 15, height: 15)
        let target = LineDecoration.taskHitTarget(around: checkbox, in: container)
        #expect(target.size == CGSize(width: 44, height: 44))
        #expect(target.midX == checkbox.midX)
        #expect(target.midY == checkbox.midY)
    }

    @Test func theTargetStopsAtTheContainersLeadingEdge() {
        let checkbox = CGRect(x: -3, y: 200, width: 15, height: 15)
        let target = LineDecoration.taskHitTarget(around: checkbox, in: container)
        #expect(target.minX == 0)
        #expect(target.width == 44)
    }

    @Test func theTargetIsPulledBackFromTheContainersTrailingEdge() {
        let checkbox = CGRect(x: 310, y: 200, width: 15, height: 15)
        let target = LineDecoration.taskHitTarget(around: checkbox, in: container)
        #expect(target.maxX == container.maxX)
        #expect(target.width == 44)
    }

    @Test func aCheckboxAlreadyBiggerThanTheMinimumKeepsItsSize() {
        let checkbox = CGRect(x: 100, y: 200, width: 60, height: 60)
        let target = LineDecoration.taskHitTarget(around: checkbox, in: container)
        #expect(target.size == checkbox.size)
    }

    @Test func aContainerNarrowerThanTheTargetIsNotOvershot() {
        let narrow = CGRect(x: 0, y: 0, width: 30, height: 600)
        let checkbox = CGRect(x: 10, y: 200, width: 15, height: 15)
        let target = LineDecoration.taskHitTarget(around: checkbox, in: narrow)
        #expect(target.minX == 0)
        #expect(target.maxX == 30)
    }
}
