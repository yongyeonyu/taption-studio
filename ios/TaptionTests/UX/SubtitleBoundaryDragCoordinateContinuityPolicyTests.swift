import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner build 663 live regression: a subtitle END-handle drag committed frame
/// 143 while every neighbouring frame was in the 47,000s, collapsing the
/// segment to `start + minimumFrames` (device log: `result_start_frame 46890`,
/// `result_end_frame 46896`).
///
/// The device numbers are reused verbatim so the pin fails if the invariant is
/// ever loosened back.
struct SubtitleBoundaryDragCoordinateContinuityPolicyTests {
    // Device session 633850C9, 00:10:22 (contentWidth/offset from the same
    // `subtitle_static_render_surface_rebuilt` line).
    private let contentWidth: CGFloat = 202_306.02
    private let contentOffsetX: CGFloat = -93_419
    private let viewportWidth: CGFloat = 956.2

    @Test func acceptsTheDragBeginSampleFromTheDeviceLog() {
        let verdict = SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
            locationX: 93_795.3,
            contentOffsetX: contentOffsetX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth
        )
        #expect(verdict.isAccepted)
        #expect(verdict.rejectionReason.isEmpty)
    }

    @Test func rejectsTheViewportSpaceSampleThatCollapsedTheSegment() {
        let verdict = SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
            locationX: 368.8,
            contentOffsetX: contentOffsetX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth
        )
        #expect(!verdict.isAccepted)
        #expect(verdict.rejectionReason == "location_left_of_visible_content_window")
    }

    @Test func acceptsSamplesInsideTheMarginedVisibleWindow() {
        // Visible window is [93419, 94375]; margin is max(240, 478) = 478.
        for locationX in [CGFloat(93_419), 94_375, 92_950, 94_800] {
            #expect(
                SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
                    locationX: locationX,
                    contentOffsetX: contentOffsetX,
                    viewportWidth: viewportWidth,
                    contentWidth: contentWidth
                ).isAccepted
            )
        }
    }

    @Test func rejectsSamplesPastTheRightEdgeToo() {
        let verdict = SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
            locationX: 120_000,
            contentOffsetX: contentOffsetX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth
        )
        #expect(!verdict.isAccepted)
        #expect(verdict.rejectionReason == "location_right_of_visible_content_window")
    }

    @Test func failsOpenWhenGeometryCannotProveAViolation() {
        // No viewport geometry yet.
        #expect(
            SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
                locationX: 368.8,
                contentOffsetX: 0,
                viewportWidth: 0,
                contentWidth: contentWidth
            ).isAccepted
        )
        // Fit-to-view: content is not scrollable, so no space confusion exists.
        #expect(
            SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
                locationX: 12,
                contentOffsetX: 0,
                viewportWidth: 956.2,
                contentWidth: 956.2
            ).isAccepted
        )
        // Non-finite inputs.
        #expect(
            SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
                locationX: .nan,
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            ).isAccepted
        )
        #expect(
            SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
                locationX: 368.8,
                contentOffsetX: .infinity,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            ).isAccepted
        )
    }

    // MARK: - Release fail-closed

    @Test func releaseInsidePreviewRangeCommitsUnchanged() {
        let result = SubtitleBoundaryDragCoordinateContinuityPolicy.committedFrame(
            releaseFrame: 47_090,
            lastAcceptedPreviewFrame: 47_091,
            previewRange: 47_050...47_100,
            toleranceFrames: 5_078
        )
        #expect(result.frame == 47_090)
        #expect(!result.didFailClosed)
    }

    @Test func releaseFarOutsidePreviewRangeFailsClosedToLastPreview() {
        let result = SubtitleBoundaryDragCoordinateContinuityPolicy.committedFrame(
            releaseFrame: 143,
            lastAcceptedPreviewFrame: 47_091,
            previewRange: 47_050...47_100,
            toleranceFrames: 5_078
        )
        #expect(result.frame == 47_091)
        #expect(result.didFailClosed)
    }

    @Test func releaseWithinToleranceOfPreviewRangeIsKept() {
        let result = SubtitleBoundaryDragCoordinateContinuityPolicy.committedFrame(
            releaseFrame: 47_600,
            lastAcceptedPreviewFrame: 47_091,
            previewRange: 47_050...47_100,
            toleranceFrames: 5_078
        )
        #expect(result.frame == 47_600)
        #expect(!result.didFailClosed)
    }

    @Test func missingPreviewHistoryCommitsTheReleaseFrame() {
        let result = SubtitleBoundaryDragCoordinateContinuityPolicy.committedFrame(
            releaseFrame: 143,
            lastAcceptedPreviewFrame: nil,
            previewRange: nil
        )
        #expect(result.frame == 143)
        #expect(!result.didFailClosed)
    }

    @MainActor
    @Test func releaseToleranceScalesWithTimelineLength() {
        #expect(
            SubtitleFrameTrackGestureManager.boundaryDragReleaseToleranceFrames(
                totalFrames: 101_557
            ) == 5_077
        )
        // Short timelines keep a usable floor.
        #expect(
            SubtitleFrameTrackGestureManager.boundaryDragReleaseToleranceFrames(
                totalFrames: 120
            ) == 60
        )
    }

    // MARK: - Wiring pins (mutation-detectable)

    @Test func bothBoundaryHandlesGateEveryDragSample() throws {
        let handleSource = try sourceText(
            "Taption/UI/Release/TimelineDiamondHandleView.swift"
        )
        // Two handle kinds (arrow + diamond) each gate onChanged and onEnded.
        #expect(
            handleSource.components(
                separatedBy: "let continuity = dragSampleContinuity(locationX: value.location.x)"
            ).count == 3
        )
        #expect(
            handleSource.components(
                separatedBy: "let releaseContinuity = dragSampleContinuity(locationX: value.location.x)"
            ).count == 3
        )
        #expect(
            handleSource.components(
                separatedBy: "SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate("
            ).count == 3
        )
        #expect(handleSource.contains("coordinate_space_sample_rejected"))
        #expect(handleSource.contains("lastAcceptedTargetFrame = targetFrame"))
    }

    @Test func trackViewFeedsLiveViewportGeometryToEveryHandle() throws {
        let trackSource = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        // 4 diamond handles + 2 arrow handles.
        #expect(
            trackSource.components(
                separatedBy: "dragViewportContentOffsetX: layout.contentOffsetX,"
            ).count == 7
        )
        #expect(
            trackSource.components(
                separatedBy: "dragViewportWidth: layout.viewportWidth,"
            ).count == 7
        )
    }

    @Test func gestureManagerFailsClosedOnAnOutOfRangeRelease() throws {
        let dragSource = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift"
        )
        #expect(dragSource.contains("recordBoundaryDragRawTargetFrame(targetFrame)"))
        #expect(
            dragSource.contains(
                "SubtitleBoundaryDragCoordinateContinuityPolicy.committedFrame("
            )
        )
        #expect(dragSource.contains("subtitle_boundary_drag_release_out_of_preview_range"))
        #expect(dragSource.contains("targetFrame requestedTargetFrame: Int,"))
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
