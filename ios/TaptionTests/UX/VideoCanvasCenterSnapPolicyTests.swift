import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct VideoCanvasCenterSnapPolicyTests {
    @Test func visualGridIsTwiceAsDenseWithoutChangingTheSnapLattice() {
        #expect(VideoCanvasCenterSnapPolicy.defaultGridSpacing == 10)
        #expect(
            VideoCanvasAdjustmentVisualContract.visualGridSpacing
                == VideoCanvasCenterSnapPolicy.defaultGridSpacing / 2
        )
    }

    @Test func previewPublicationIsDistinctAndClockedAtTwoHundredFortyHertz() {
        let baseline = VideoCanvasDisplaySettings.default
        #expect(VideoCanvasAdjustmentPreviewPolicy.shouldPublish(previous: nil, next: baseline))
        #expect(!VideoCanvasAdjustmentPreviewPolicy.shouldPublish(previous: baseline, next: baseline))

        var moved = baseline
        moved.positionX += 0.1
        #expect(VideoCanvasAdjustmentPreviewPolicy.shouldPublish(previous: baseline, next: moved))
        #expect(
            !VideoCanvasAdjustmentPreviewPolicy.isPublicationDue(
                lastUptime: 1,
                currentUptime: 1 + (1.0 / 240.0) - 0.000_001
            )
        )
        #expect(
            VideoCanvasAdjustmentPreviewPolicy.isPublicationDue(
                lastUptime: 1,
                currentUptime: 1 + (1.0 / 240.0)
            )
        )
    }

    @Test func twoHundredFortyPreviewSamplesStayInsideOneInputBudget() {
        var durations: [Double] = []
        durations.reserveCapacity(240)
        var previous: VideoCanvasDisplaySettings?
        for index in 0..<240 {
            var next = VideoCanvasDisplaySettings.default
            next.positionX = Double(index) * 0.125
            let started = ProcessInfo.processInfo.systemUptime
            _ = VideoCanvasAdjustmentPreviewPolicy.shouldPublish(previous: previous, next: next)
            _ = VideoCanvasCenterSnapPolicy.snap(
                candidate: CGPoint(x: next.positionX, y: next.positionY),
                axis: .both
            )
            durations.append((ProcessInfo.processInfo.systemUptime - started) * 1_000)
            previous = next
        }
        let sorted = durations.sorted()
        let p95 = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
        #expect(p95 <= InteractionFrameBudgetPolicy.budgetMilliseconds())
    }

    @Test func HorizontalDragSnapsToCentreWithinTheWindow() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 5, y: 40),
            axis: .horizontal,
            snapWidth: 8
        )

        #expect(result.position.x == 0)
        #expect(result.position.y == 40) // the locked-out axis is untouched
        #expect(result.snappedHorizontal)
        #expect(!result.snappedVertical)
        #expect(result.snappedAny)
    }

    @Test func HorizontalDragOutsideCentreWindowStillSnapsToGrid() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 20, y: 0),
            axis: .horizontal,
            snapWidth: 8
        )

        #expect(result.position.x == 20)
        #expect(!result.snappedHorizontal)
        #expect(result.gridSnappedHorizontal)
        #expect(result.snappedAny)
    }

    @Test func VerticalDragSnapsToCentreWithinTheWindow() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 30, y: -6),
            axis: .vertical,
            snapWidth: 8
        )

        #expect(result.position.y == 0)
        #expect(result.position.x == 30)
        #expect(result.snappedVertical)
        #expect(!result.snappedHorizontal)
    }

    @Test func SnapWindowIsInclusiveAtTheBoundary() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: -8, y: 0),
            axis: .horizontal,
            snapWidth: 8
        )

        #expect(result.snappedHorizontal)
        #expect(result.position.x == 0)
    }

    @Test func NoAxisNeverSnaps() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 2, y: 2),
            axis: .none,
            snapWidth: 8
        )

        #expect(result.position == CGPoint(x: 2, y: 2))
        #expect(!result.snappedAny)
    }

    @Test func FreeDragMovesAndSnapsBothAxesIndependently() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 5, y: 21.4),
            axis: .both,
            snapWidth: 8,
            gridSpacing: 10,
            gridSnapWidth: 2
        )

        #expect(result.position == CGPoint(x: 0, y: 20))
        #expect(result.snappedHorizontal)
        #expect(!result.snappedVertical)
        #expect(!result.gridSnappedHorizontal)
        #expect(result.gridSnappedVertical)
        #expect(result.snappedAny)
    }

    @Test func FreeDragOutsideCenterAndGridWindowsRemainsContinuous() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 13, y: -26.5),
            axis: .both,
            snapWidth: 8,
            gridSpacing: 10,
            gridSnapWidth: 2
        )

        #expect(result.position == CGPoint(x: 13, y: -26.5))
        #expect(!result.snappedAny)
        #expect(result.hapticTarget == nil)
    }

    @Test func DistinctGridLinesProduceDistinctHapticTargetsWithoutAnUnsnappedSample() {
        let first = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 0, y: 10),
            axis: .both
        )
        let second = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 0, y: 20),
            axis: .both
        )

        #expect(first.snappedAny)
        #expect(second.snappedAny)
        #expect(first.hapticTarget != second.hapticTarget)
        #expect(first.hapticTarget?.horizontal == 0)
        #expect(first.hapticTarget?.vertical == 10)
        #expect(second.hapticTarget?.vertical == 20)
    }
}
