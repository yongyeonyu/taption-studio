import Foundation
import Testing
@testable import Taption

/// Owner (07-25): the seam ✕ merge control may only show where the two clips
/// are an exact same-source continuation (pure un-cut: contiguous timeline,
/// `left.sourceEndFrame == right.sourceStartFrame`, shared instance lineage,
/// no retime). Pure clip-field predicate in the UI layer.
struct NLEClipCutBoundaryMergeDisplayPolicyTests {
    private func clip(
        id: String,
        order: Int,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        sourceStartFrame: Int,
        sourceEndFrame: Int,
        fps: Double = 30,
        sourceURL: URL? = URL(fileURLWithPath: "/tmp/source-a.mov"),
        displayName: String = "source-a.mov",
        sourceMediaFrameCount: Int = 1_000,
        sourceInstanceID: String = "instance-a"
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            order: order,
            kind: .video,
            sourceURL: sourceURL,
            displayName: displayName,
            timelineStartFrame: timelineStartFrame,
            timelineEndFrame: timelineEndFrame,
            timelineStart: Double(timelineStartFrame) / fps,
            timelineEnd: Double(timelineEndFrame) / fps,
            sourceFrameCount: sourceEndFrame - sourceStartFrame,
            sourceDuration: Double(sourceEndFrame - sourceStartFrame) / fps,
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceEndFrame,
            sourceMediaFrameCount: sourceMediaFrameCount,
            fps: fps,
            sourceSize: nil,
            sourceInstanceID: sourceInstanceID
        )
    }

    @Test func exactSameSourceContinuationSeamIsEligible() {
        let left = clip(
            id: "a",
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 120,
            sourceStartFrame: 0,
            sourceEndFrame: 120
        )
        let right = clip(
            id: "b",
            order: 1,
            timelineStartFrame: 120,
            timelineEndFrame: 300,
            sourceStartFrame: 120,
            sourceEndFrame: 300
        )

        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.isExactSourceContinuationSeam(
                left: left,
                right: right
            )
        )
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.mergeEligibleSeamFrames(
                in: [left, right]
            ) == [120]
        )
    }

    @Test func trimmedSeamWithSourceGapIsNotEligible() {
        let left = clip(
            id: "a",
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceEndFrame: 100
        )
        // Right clip was trimmed at its head: source resumes at 130, not 100.
        let right = clip(
            id: "b",
            order: 1,
            timelineStartFrame: 100,
            timelineEndFrame: 200,
            sourceStartFrame: 130,
            sourceEndFrame: 230
        )

        #expect(
            !NLEClipCutBoundaryMergeDisplayPolicy.isExactSourceContinuationSeam(
                left: left,
                right: right
            )
        )
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.mergeEligibleSeamFrames(
                in: [left, right]
            ).isEmpty
        )
    }

    @Test func differentSourceInstanceIsNotEligible() {
        let left = clip(
            id: "a",
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceEndFrame: 100
        )
        // Same file re-added as an independent instance.
        let right = clip(
            id: "b",
            order: 1,
            timelineStartFrame: 100,
            timelineEndFrame: 200,
            sourceStartFrame: 100,
            sourceEndFrame: 200,
            sourceInstanceID: "instance-b"
        )

        #expect(
            !NLEClipCutBoundaryMergeDisplayPolicy.isExactSourceContinuationSeam(
                left: left,
                right: right
            )
        )
    }

    @Test func differentSourceFileIsNotEligible() {
        let left = clip(
            id: "a",
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceEndFrame: 100
        )
        let right = clip(
            id: "b",
            order: 1,
            timelineStartFrame: 100,
            timelineEndFrame: 200,
            sourceStartFrame: 100,
            sourceEndFrame: 200,
            sourceURL: URL(fileURLWithPath: "/tmp/source-b.mov"),
            displayName: "source-b.mov"
        )

        #expect(
            !NLEClipCutBoundaryMergeDisplayPolicy.isExactSourceContinuationSeam(
                left: left,
                right: right
            )
        )
    }

    @Test func retimedSeamWithMismatchedFPSIsNotEligible() {
        let left = clip(
            id: "a",
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceEndFrame: 100,
            fps: 30
        )
        let right = clip(
            id: "b",
            order: 1,
            timelineStartFrame: 100,
            timelineEndFrame: 200,
            sourceStartFrame: 100,
            sourceEndFrame: 200,
            fps: 60
        )

        #expect(
            !NLEClipCutBoundaryMergeDisplayPolicy.isExactSourceContinuationSeam(
                left: left,
                right: right
            )
        )
    }

    @Test func timelineGapBetweenClipsIsNotEligible() {
        let left = clip(
            id: "a",
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceEndFrame: 100
        )
        // Source-continuous but the clips were moved apart on the timeline.
        let right = clip(
            id: "b",
            order: 1,
            timelineStartFrame: 140,
            timelineEndFrame: 240,
            sourceStartFrame: 100,
            sourceEndFrame: 200
        )

        #expect(
            !NLEClipCutBoundaryMergeDisplayPolicy.isExactSourceContinuationSeam(
                left: left,
                right: right
            )
        )
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.mergeEligibleSeamFrames(
                in: [left, right]
            ).isEmpty
        )
    }

    @Test func deleteControlExclusionRectIsCenteredOnSeamAtRailTop() {
        let rect = NLEClipCutBoundaryMergeDisplayPolicy.deleteControlExclusionRect(
            seamCenterX: 200,
            clipRailTopY: 60
        )

        #expect(rect.midX == 200)
        #expect(
            rect.midY == 60 + NLEClipCutBoundaryMergeDisplayPolicy.deleteControlCenterYOffset
        )
        #expect(rect.width == NLEClipCutBoundaryMergeDisplayPolicy.deleteControlHitSize)
        #expect(rect.height == NLEClipCutBoundaryMergeDisplayPolicy.deleteControlHitSize)
    }
}
