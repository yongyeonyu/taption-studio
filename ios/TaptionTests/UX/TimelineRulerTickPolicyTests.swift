import CoreGraphics
import Testing
@testable import Taption

struct TimelineRulerTickPolicyTests {
    @Test func rulerSpacingConstantsPreferLessDenseFitViewTicks() {
        #expect(TimelineRulerTickPolicy.minimumFrameTickPixelSpacing == 8)
        #expect(TimelineRulerTickPolicy.minimumSecondTickPixelSpacing == 32)
        #expect(TimelineRulerTickPolicy.minimumSecondLabelPixelSpacing == 170)
    }

    @Test func frameTicksEnumerateEveryVisibleFrameAtThirtyFPS() {
        let frames = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: 0...60,
            totalFrames: 1_800
        )

        #expect(frames.count == 60)
        #expect(frames.first == 0)
        #expect(frames.last == 59)
    }

    @Test func frameTicksEnumerateEveryVisibleFrameAtSixtyFPS() {
        let frames = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: 0...120,
            totalFrames: 3_600
        )

        #expect(frames.count == 120)
        #expect(frames.first == 0)
        #expect(frames.last == 119)
    }

    @Test func frameTicksThinOnlyWhenViewportWouldDrawTooManyFrames() {
        let frames = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: 0...20_000,
            totalFrames: 20_000,
            maximumRenderableTickCount: 10_000
        )

        #expect(frames.count == 10_001)
        #expect(frames.first == 0)
        #expect(frames.last == 19_999)
    }

    @Test func frameTicksClampToWidthSpacing() {
        let frames = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: 0...20_000,
            totalFrames: 20_000,
            width: 320
        )

        #expect(frames.first == 0)
        #expect(frames.last == 19_999)
        #expect(frames.count < 200)
    }

    @Test func frameTicksUseWiderAdaptiveSpacingForLongRangesWhenFPSIsProvided() {
        let baseline = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: 0...9_000,
            totalFrames: 9_000,
            width: 320
        )
        let adapted = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: 0...9_000,
            totalFrames: 9_000,
            fps: 30,
            width: 320
        )

        #expect(adapted.first == 0)
        #expect(adapted.last == 8_999)
        #expect(adapted.count < baseline.count)
    }

    @Test func secondMarksRespectWidthSpacing() {
        let seconds = TimelineRulerTickPolicy.secondMarks(
            visibleFrameRange: 0...30_000,
            fps: 30,
            width: 320
        )

        #expect(seconds.first == 0)
        #expect(seconds.last == 1000)
        #expect(seconds.count < 200)
    }

    @Test func secondMarksIncreaseStepForLongFitRanges() {
        let seconds = TimelineRulerTickPolicy.secondMarks(
            visibleFrameRange: 0...18_000,
            fps: 30,
            width: 600
        )

        #expect(Array(seconds.prefix(3)) == [0, 60, 120])
    }

    @Test func secondMarksAdvanceOneSecondAtATime() {
        let seconds = TimelineRulerTickPolicy.secondMarks(
            visibleFrameRange: 10...95,
            fps: 30
        )

        #expect(seconds == [0, 1, 2, 3, 4])
    }

    @Test func labelStepStaysAtOneSecondWhenViewportIsTight() {
        let labelStep = TimelineRulerTickPolicy.labelSecondStep(
            visibleFrameRange: 0...120,
            fps: 30,
            width: 1_000
        )

        #expect(labelStep == 1)
    }

    @Test func labelStepScalesUpForLongFitRanges() {
        let labelStep = TimelineRulerTickPolicy.labelSecondStep(
            visibleFrameRange: 0...18_000,
            fps: 30,
            width: 600
        )

        #expect(labelStep == 300)
    }

    @Test func secondMarkFrameUsesSameFrameGridAsPlayheadMath() {
        let secondFrame = TimelineRulerTickPolicy.secondMarkFrame(
            second: 3,
            fps: 29.97,
            totalFrames: 10_000
        )

        #expect(secondFrame == FrameClockSync.frame(for: 3, fps: 29.97))
    }

    @Test func niceSecondStepSupportsIntermediateStepsForSmootherClustering() {
        #expect(TimelineRulerTickPolicy.niceSecondStep(minimumSeconds: 2.1) == 3)
        #expect(TimelineRulerTickPolicy.niceSecondStep(minimumSeconds: 5.1) == 6)
        #expect(TimelineRulerTickPolicy.niceSecondStep(minimumSeconds: 8.1) == 10)
    }

    @Test func secondLabelsAlwaysShowFirstAndLastVisibleMarks() {
        #expect(
            TimelineRulerTickPolicy.shouldShowSecondLabel(
                second: 61,
                firstVisibleSecond: 61,
                lastVisibleSecond: 92,
                labelStep: 30
            )
        )
        #expect(
            TimelineRulerTickPolicy.shouldShowSecondLabel(
                second: 92,
                firstVisibleSecond: 61,
                lastVisibleSecond: 92,
                labelStep: 30
            )
        )
        #expect(
            TimelineRulerTickPolicy.shouldShowSecondLabel(
                second: 75,
                firstVisibleSecond: 61,
                lastVisibleSecond: 92,
                labelStep: 30
            ) == false
        )
    }

    @Test func resolvedSecondLabelsAlwaysKeepsFirstAndLastWhenViewportIsDense() {
        let labels = TimelineRulerTickPolicy.resolvedSecondLabels(
            candidates: [
                .init(second: 0, x: 8),
                .init(second: 10, x: 26),
                .init(second: 20, x: 44),
                .init(second: 30, x: 62),
                .init(second: 40, x: 80)
            ],
            minimumPixelSpacing: 170
        )

        #expect(labels == Set([0, 40]))
    }

    @Test func resolvedSecondLabelsDropsNearEndCollisionToKeepLastMarkVisible() {
        let labels = TimelineRulerTickPolicy.resolvedSecondLabels(
            candidates: [
                .init(second: 0, x: 0),
                .init(second: 10, x: 180),
                .init(second: 20, x: 340),
                .init(second: 30, x: 500),
                .init(second: 40, x: 520)
            ],
            minimumPixelSpacing: 170
        )

        #expect(labels == Set([0, 10, 40]))
    }

    @Test func resolvedSecondLabelsIgnoresNonFiniteViewportPositions() {
        let labels = TimelineRulerTickPolicy.resolvedSecondLabels(
            candidates: [
                .init(second: 0, x: 10),
                .init(second: 1, x: .nan),
                .init(second: 2, x: .infinity),
                .init(second: 3, x: 210)
            ],
            minimumPixelSpacing: 170
        )

        #expect(labels == Set([0, 3]))
    }

    @MainActor
    @Test func rulerPrimitiveFactoryBuildsFrameAndSecondTickRects() throws {
        let primitives = TimelineRulerPrimitiveFactory.tickPrimitives(
            frameTickPixelPositions: [0, 8, .nan],
            secondTickPixelPositions: [0, 32, .infinity],
            palette: EditorChromePalette(isWhiteModeEnabled: false)
        )

        #expect(primitives.count == 4)
        let frameTicks = primitives.filter { $0.role == .rulerFrameTick }
        #expect(frameTicks.map(\.rect) == [
            CGRect(x: -0.5, y: 33, width: 1, height: 10),
            CGRect(x: 7.5, y: 33, width: 1, height: 10)
        ])

        let secondTicks = primitives.filter { $0.role == .rulerSecondTick }
        #expect(secondTicks.map(\.rect) == [
            CGRect(x: -0.5, y: 18.5, width: 1, height: 25),
            CGRect(x: 31.5, y: 18.5, width: 1, height: 25)
        ])
    }
}
