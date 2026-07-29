import Testing
import CoreGraphics
@testable import Taption

/// Owner 2026-07-29 spec 5/6/7: edit mode must render the ruler / clip / subtitle
/// segment / global-canvas surfaces at the SAME heights normal mode uses, hand
/// the reclaimed space to the touch widget, and size the video stage to that
/// height at 16:9 without a letterbox.
@Suite("LandscapeEditingTimelineStackHeightPolicy")
struct LandscapeEditingTimelineStackHeightPolicyTests {
    /// iPad 13" landscape content canvas.
    private let canvas = CGSize(width: 1_366, height: 1_024)
    private let segmentBlockHeight: CGFloat = 66

    private func normalModeLayout() -> EditorPadLandscapeLayout {
        EditorWidgetLayoutBuilder.makePadLandscapeLayout(
            for: canvas,
            hasTopBanner: false,
            layoutPreference: nil
        )
    }

    private func heights(
        availableFrameHeight: CGFloat = 665
    ) -> LandscapeEditingTimelineStackHeightPolicy.Heights {
        let normal = normalModeLayout()
        return LandscapeEditingTimelineStackHeightPolicy.heights(
            normalModeWaveformHeight: normal.waveformHeight,
            normalModeSegmentsPanelHeight: normal.segmentsHeight,
            segmentBlockHeight: segmentBlockHeight,
            availableFrameHeight: availableFrameHeight
        )
    }

    // MARK: - Spec 7: the four surfaces use the NORMAL-MODE values

    @Test func waveformLaneEqualsTheNormalModeWaveformHeightExactly() {
        let normal = normalModeLayout()
        #expect(heights().waveformHeight == normal.waveformHeight)
    }

    @Test func subtitleTrackAndGlobalCanvasEqualTheNormalModeResolvedMetrics() {
        let normal = normalModeLayout()
        let normalMetrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: normal.segmentsHeight,
            trackHeightOverride: segmentBlockHeight + 6
        )
        let resolved = heights()
        #expect(resolved.subtitleTrackHeight == normalMetrics.trackHeight)
        #expect(resolved.trackToGlobalCanvasSpacing == normalMetrics.trackToGlobalCanvasSpacing)
        #expect(resolved.globalCanvasHeight == normalMetrics.globalCanvasHeight)
    }

    /// The regression this spec exists for: edit mode used
    /// `SubtitleSegmentsPanelLayoutMetrics.timelineStackOnly`, whose global
    /// canvas is "everything left over". On this canvas that produced a canvas
    /// several times taller than normal mode's.
    @Test func globalCanvasIsNoLongerTheWholeLeftoverOfTheEditModeStack() {
        let resolved = heights()
        let legacyStackHeight = 0.58 * 665.0
        let legacySegmentsHeight = legacyStackHeight * (1 - 0.38)
        let legacyMetrics = SubtitleSegmentsPanelLayoutMetrics.timelineStackOnly(
            for: legacySegmentsHeight,
            trackHeightOverride: segmentBlockHeight + 6
        )
        #expect(legacyMetrics.globalCanvasHeight > resolved.globalCanvasHeight * 2)
        #expect(resolved.globalCanvasHeight <= 44)
    }

    // MARK: - Spec 5: the reclaimed height goes to the touch widget

    @Test func touchWidgetGetsEverythingBelowTheStack() {
        let frameHeight: CGFloat = 665
        let resolved = heights(availableFrameHeight: frameHeight)
        let legacyStackHeight = 0.58 * frameHeight
        #expect(resolved.totalHeight < legacyStackHeight)
        // Touch widget = frame height - stack height.
        #expect(frameHeight - resolved.totalHeight > frameHeight - legacyStackHeight)
    }

    @Test func stackNeverEatsTheTouchWidgetMinimumOnAShortFrame() {
        let frameHeight: CGFloat = 260
        let resolved = heights(availableFrameHeight: frameHeight)
        #expect(
            resolved.totalHeight
                <= frameHeight - LandscapeEditingTimelineStackHeightPolicy.minimumTouchWidgetHeight + 0.001
        )
        #expect(resolved.globalCanvasHeight >= LandscapeEditingTimelineStackHeightPolicy.minimumGlobalCanvasHeight)
        #expect(resolved.subtitleTrackHeight >= LandscapeEditingTimelineStackHeightPolicy.minimumSubtitleTrackHeight)
    }

    @Test func waveformIsTheFirstSurfaceToGiveHeightBack() {
        let normal = normalModeLayout()
        let tight = heights(availableFrameHeight: 340)
        #expect(tight.waveformHeight < normal.waveformHeight)
        let normalMetrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: normal.segmentsHeight,
            trackHeightOverride: segmentBlockHeight + 6
        )
        #expect(tight.globalCanvasHeight == normalMetrics.globalCanvasHeight)
    }

    // MARK: - Spec 7: 16:9 video with no letterbox

    @Test func videoTrailingEdgeIsTheLetterboxFreeSixteenByNineWidth() {
        let resolved = heights()
        let trailing = LandscapeEditingTimelineStackHeightPolicy
            .aspectMatchedVideoTrailingEdgePercent(
                timelineStackHeight: resolved.totalHeight,
                containerWidth: canvas.width,
                aspectRatio: EditorWidgetLayoutBuilder.padLandscapeDefaultVideoAspectRatio
            )
        let width = ((trailing + 50) / 100) * canvas.width
        // width / height == 16:9 exactly -> no letterbox, no crop.
        #expect(abs(width / resolved.totalHeight - 16.0 / 9.0) < 0.0001)
    }

    @Test func aspectMatchedTrailingEdgeIsUndefinedSafeForDegenerateInput() {
        #expect(
            LandscapeEditingTimelineStackHeightPolicy.aspectMatchedVideoTrailingEdgePercent(
                timelineStackHeight: 0,
                containerWidth: canvas.width,
                aspectRatio: 16.0 / 9.0
            ) == -50
        )
        #expect(
            LandscapeEditingTimelineStackHeightPolicy.aspectMatchedVideoTrailingEdgePercent(
                timelineStackHeight: 200,
                containerWidth: 0,
                aspectRatio: 16.0 / 9.0
            ) == -50
        )
    }

    // MARK: - Spec 6: the "ㄴ" vertical drag clamp

    @Test func timelineStackBottomClampKeepsBothTheStackAndTheTouchWidgetAlive() {
        let frameTopY: CGFloat = 0
        let keyboardTopY: CGFloat = 665
        let minimumStack = LandscapeEditingTimelineStackHeightPolicy.minimumWaveformHeight
            + LandscapeEditingTimelineStackHeightPolicy.minimumSubtitleTrackHeight
            + LandscapeEditingTimelineStackHeightPolicy.minimumGlobalCanvasHeight

        let dragToZero = LandscapeEditingTimelineStackHeightPolicy.clampedTimelineStackBottomY(
            -500,
            frameTopY: frameTopY,
            keyboardTopY: keyboardTopY
        )
        #expect(dragToZero == frameTopY + minimumStack)

        let dragToKeyboard = LandscapeEditingTimelineStackHeightPolicy.clampedTimelineStackBottomY(
            5_000,
            frameTopY: frameTopY,
            keyboardTopY: keyboardTopY
        )
        #expect(
            dragToKeyboard
                == keyboardTopY - LandscapeEditingTimelineStackHeightPolicy.minimumTouchWidgetHeight
        )

        let inRange = LandscapeEditingTimelineStackHeightPolicy.clampedTimelineStackBottomY(
            300,
            frameTopY: frameTopY,
            keyboardTopY: keyboardTopY
        )
        #expect(inRange == 300)
    }
}
