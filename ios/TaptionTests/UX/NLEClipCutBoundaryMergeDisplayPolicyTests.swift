import Foundation
import SwiftUI
import struct TaptionCoreEngine.NLEClipTransition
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

    // MARK: - Owner (07-25): an edit at one boundary must never remove another
    // boundary's ✕. Seam eligibility reads only the two clips touching that
    // seam, so it has to survive every edit elsewhere on the timeline.

    /// A|B|C, one source, cut twice and never trimmed: both seams mergeable.
    private func threeClipUncutTimeline() -> [AISSProjectMappedClip] {
        [
            clip(
                id: "a",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 120
            ),
            clip(
                id: "b",
                order: 1,
                timelineStartFrame: 120,
                timelineEndFrame: 300,
                sourceStartFrame: 120,
                sourceEndFrame: 300
            ),
            clip(
                id: "c",
                order: 2,
                timelineStartFrame: 300,
                timelineEndFrame: 420,
                sourceStartFrame: 300,
                sourceEndFrame: 420
            )
        ]
    }

    /// Seam frames the clip strip would actually draw a ✕ on: the planner's
    /// `deletableTrailingBoundary` blocks after `WaveformPanelView`'s display
    /// gate. Mirrors the shipping gate exactly — identity-keyed and fail-open.
    private func shownSeamFrames(
        in clips: [AISSProjectMappedClip]
    ) -> [Int] {
        shownSeamFrames(
            blocksFrom: clips,
            gatedAgainst: clips
        )
    }

    private func shownSeamFrames(
        blocksFrom blockClips: [AISSProjectMappedClip],
        gatedAgainst gateClips: [AISSProjectMappedClip]
    ) -> [Int] {
        let eligible = NLEClipCutBoundaryMergeDisplayPolicy
            .mergeEligibleSeamClipIDs(in: gateClips)
        let known = Set(gateClips.filter(\.isVideoTimelineClip).map(\.id))
        return NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: blockClips,
            totalFrames: blockClips.map(\.timelineEndFrame).max() ?? 0,
            selectedClipID: nil
        )
        .filter { block in
            guard block.deletableTrailingBoundary else { return false }
            guard known.contains(block.id) else { return true }
            return eligible.contains(block.id)
        }
        .map(\.timelineEndFrame)
    }

    private func trimmed(
        _ clips: [AISSProjectMappedClip],
        clipID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        frameDelta: Int
    ) -> [AISSProjectMappedClip] {
        NLEMulticlipTimelinePlanner.adjustingClip(
            clipID: clipID,
            edge: edge,
            direction: direction,
            frameDelta: frameDelta,
            in: clips,
            timelineFPS: 30,
            minimumFrameCount: 1
        )?.clips ?? []
    }

    @Test func uncutThreeClipTimelineShowsBothSeamControls() {
        #expect(shownSeamFrames(in: threeClipUncutTimeline()) == [120, 300])
    }

    /// Boundary B|C is trimmed; boundary A|B is a different seam and keeps its ✕.
    @Test func trimmingAFarBoundaryKeepsAnUnrelatedSeamControl() {
        let clips = trimmed(
            threeClipUncutTimeline(),
            clipID: "c",
            edge: .trailing,
            direction: .shorten,
            frameDelta: 30
        )

        #expect(shownSeamFrames(in: clips).contains(120))
    }

    /// The clip that owns seam A|B is trimmed on its OTHER edge. Seam A|B never
    /// moved, so its ✕ must stay; seam B|C is the one that was cut into.
    @Test func trimmingTheOtherEdgeOfASeamClipKeepsThatSeamControl() {
        let clips = trimmed(
            threeClipUncutTimeline(),
            clipID: "b",
            edge: .trailing,
            direction: .shorten,
            frameDelta: 40
        )

        #expect(shownSeamFrames(in: clips).contains(120))
        #expect(!shownSeamFrames(in: clips).contains(260))
    }

    /// Lengthening consumes only a gap already present on the selected edge.
    @Test func lengtheningTrailingEdgeInsideGapKeepsUnrelatedSeamControls() {
        let shortened = [
            clip(
                id: "a", order: 0,
                timelineStartFrame: 0, timelineEndFrame: 90,
                sourceStartFrame: 0, sourceEndFrame: 90
            ),
            clip(
                id: "b", order: 1,
                timelineStartFrame: 120, timelineEndFrame: 300,
                sourceStartFrame: 120, sourceEndFrame: 300
            ),
            clip(
                id: "c", order: 2,
                timelineStartFrame: 300, timelineEndFrame: 420,
                sourceStartFrame: 300, sourceEndFrame: 420
            )
        ]
        let clips = trimmed(
            shortened,
            clipID: "a",
            edge: .trailing,
            direction: .lengthen,
            frameDelta: 30
        )

        #expect(shownSeamFrames(in: clips).contains(300))
    }

    /// The seam itself is trimmed: the source is no longer contiguous across it,
    /// so its ✕ must disappear even though the clips still touch on the timeline.
    @Test func trimmingTheSeamItselfRemovesItsControl() {
        let clips = trimmed(
            threeClipUncutTimeline(),
            clipID: "b",
            edge: .leading,
            direction: .shorten,
            frameDelta: 30
        )

        #expect(!shownSeamFrames(in: clips).contains(120))
        #expect(shownSeamFrames(in: clips).contains(270))
    }

    /// A later seam moves by the ripple delta while eligibility remains keyed
    /// by clip identity.
    @Test func rippleTrimMovesUntouchedSeamFrameAndKeepsIdentity() {
        let before = threeClipUncutTimeline()
        let after = trimmed(
            before,
            clipID: "a",
            edge: .trailing,
            direction: .shorten,
            frameDelta: 30
        )

        #expect(shownSeamFrames(in: before).contains(300))
        #expect(shownSeamFrames(in: after).contains(270))
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy
                .mergeEligibleSeamClipIDs(in: after)
                .contains("b")
        )
    }

    /// Cutting one clip again must not retire a sibling seam's ✕. The old
    /// `a` -> `a_cut_n` prefix test did exactly that: after cutting `a` at 150,
    /// the untouched `a_cut_150` | `a_cut_300` seam stopped matching. Cut-lineage
    /// roots read the same evidence order-independently.
    @Test func cuttingAnotherClipKeepsSiblingSeamsEligible() {
        // Instance token absent (legacy import), so lineage rests on the ids.
        let clips = [
            clip(
                id: "a",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 150,
                sourceInstanceID: ""
            ),
            clip(
                id: "a_cut_150",
                order: 1,
                timelineStartFrame: 150,
                timelineEndFrame: 300,
                sourceStartFrame: 150,
                sourceEndFrame: 300,
                sourceInstanceID: ""
            ),
            clip(
                id: "a_cut_300",
                order: 2,
                timelineStartFrame: 300,
                timelineEndFrame: 600,
                sourceStartFrame: 300,
                sourceEndFrame: 600,
                sourceInstanceID: ""
            ),
            clip(
                id: "a_cut_300_cut_600",
                order: 3,
                timelineStartFrame: 600,
                timelineEndFrame: 900,
                sourceStartFrame: 600,
                sourceEndFrame: 900,
                sourceInstanceID: ""
            )
        ]

        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy
                .mergeEligibleSeamClipIDs(in: clips)
                == ["a", "a_cut_150", "a_cut_300"]
        )
    }

    /// Independent media adds keep distinct lineage roots, so the fallback never
    /// collapses two separate instances of the same file into one un-cut seam —
    /// including when the file's own name slug contains `_cut_`, which is not a
    /// split marker because no frame number follows it.
    @Test func independentAddsOfTheSameFileStayIneligible() {
        let left = clip(
            id: "my_cut_video_0",
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceEndFrame: 100,
            sourceInstanceID: ""
        )
        let right = clip(
            id: "my_cut_video_1",
            order: 1,
            timelineStartFrame: 100,
            timelineEndFrame: 200,
            sourceStartFrame: 100,
            sourceEndFrame: 200,
            sourceInstanceID: ""
        )

        #expect(
            !NLEClipCutBoundaryMergeDisplayPolicy.isExactSourceContinuationSeam(
                left: left,
                right: right
            )
        )
    }

    /// The gate refines the planner; it never blanks controls on its own. If the
    /// clip list it is handed does not contain a block's clip (empty on first
    /// layout, or one update behind), that block keeps the planner's verdict.
    @Test func gateKeepsPlannerVerdictWhenClipListDoesNotKnowTheBlock() {
        #expect(
            shownSeamFrames(
                blocksFrom: threeClipUncutTimeline(),
                gatedAgainst: []
            ) == [120, 300]
        )
    }

    @Test func transportMergeRequiresTheExactEligibleSeamFrame() {
        let clips = threeClipUncutTimeline()
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.exactMergeEligibleSeamFrame(
                at: 120,
                clips: clips,
                transitions: []
            ) == 120
        )
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.exactMergeEligibleSeamFrame(
                at: 119,
                clips: clips,
                transitions: []
            ) == nil
        )
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.exactMergeEligibleSeamFrame(
                at: 121,
                clips: clips,
                transitions: []
            ) == nil
        )
    }

    @Test func transportMergeIsSuppressedAtADissolveBoundary() {
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 15
        )
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.exactMergeEligibleSeamFrame(
                at: 120,
                clips: threeClipUncutTimeline(),
                transitions: [transition]
            ) == nil
        )
    }

    @Test func exactSeamSwapsTheScissorsToTheLocalizedMergeCommand() throws {
        let releaseRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Taption/UI/Release")
        let commandSource = try String(
            contentsOf: releaseRoot.appendingPathComponent(
                "EditorCanvasView+PlayheadEditCommands.swift"
            ),
            encoding: .utf8
        )
        let menuSource = try String(
            contentsOf: releaseRoot
                .deletingLastPathComponent()
                .appendingPathComponent("Common/SharedEditorBottomMenuTransportViews.swift"),
            encoding: .utf8
        )

        #expect(commandSource.contains("if let mergeFrame = playheadExactClipMergeFrame"))
        #expect(commandSource.contains("toleranceFrames: 0"))
        #expect(menuSource.contains("AppUIStrings.mergeClipsAtPlayheadTitle"))
        #expect(menuSource.contains("Image(systemName: \"rectangle.stack.badge.plus\")"))
    }

    // The retained playhead-up and two-finger merge paths still need the
    // joinable-boundary term when the playhead is parked exactly on the seam.

    /// With the playhead exactly on a merge-eligible seam, the clip-direction
    /// raise remains available for the retained merge gesture.
    @Test func exactSeamPlayheadKeepsClipRaiseAvailable() {
        let clips = threeClipUncutTimeline()
        let index = TimelinePlayheadClipIndex(clips: clips)
        let seamFrame = 120

        // The failing gate, isolated: neither neighbour strictly contains the
        // seam frame, and no splittable clip target exists there.
        #expect(!index.hasClipStrictlyContaining(frame: seamFrame))
        #expect(index.splittableClipID("a", at: seamFrame) == nil)
        #expect(index.splittableClipID("b", at: seamFrame) == nil)

        let joinableBoundaryFrame = index.nearestMergeEligibleSeamFrame(
            at: seamFrame,
            toleranceFrames: 6
        )
        #expect(joinableBoundaryFrame == seamFrame)
        #expect(
            PlayheadClipSliceAvailabilityPolicy.allowsClipActions(
                hasSplittableClipTarget: false,
                hasClipStrictlyUnderPlayhead: false,
                joinableBoundaryFrame: joinableBoundaryFrame,
                playheadFrame: seamFrame
            )
        )
    }

    /// Requirement 3: the widening is zero-radius. A playhead hovering in a
    /// timeline gap near a joinable seam still resolves NO clip actions (the
    /// raise stays dead exactly as before), even though the boundary-delete
    /// tolerance can still see that seam.
    @Test func gapPlayheadNearSeamKeepsClipRaiseDead() {
        let clips = [
            clip(
                id: "a",
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 100,
                sourceStartFrame: 0,
                sourceEndFrame: 100
            ),
            clip(
                id: "b",
                order: 1,
                timelineStartFrame: 100,
                timelineEndFrame: 110,
                sourceStartFrame: 100,
                sourceEndFrame: 110
            ),
            clip(
                id: "c",
                order: 2,
                timelineStartFrame: 140,
                timelineEndFrame: 240,
                sourceStartFrame: 0,
                sourceEndFrame: 100,
                sourceInstanceID: "instance-c"
            )
        ]
        let gapFrame = 118
        let index = TimelinePlayheadClipIndex(clips: clips)
        let joinableBoundaryFrame = index.nearestMergeEligibleSeamFrame(
            at: gapFrame,
            toleranceFrames: 23
        )

        #expect(!index.hasClipStrictlyContaining(frame: gapFrame))
        // The tolerance still finds the a|b seam for the arm gate...
        #expect(joinableBoundaryFrame == 100)
        // ...but the raise availability does not widen off the seam frame.
        #expect(
            !PlayheadClipSliceAvailabilityPolicy.allowsClipActions(
                hasSplittableClipTarget: false,
                hasClipStrictlyUnderPlayhead: false,
                joinableBoundaryFrame: joinableBoundaryFrame,
                playheadFrame: gapFrame
            )
        )
    }

    /// Playhead strictly inside a clip keeps its availability from the strict
    /// scan alone — unchanged behaviour away from the seam.
    @Test func interiorPlayheadKeepsClipRaiseFromStrictScan() {
        let clips = threeClipUncutTimeline()
        let index = TimelinePlayheadClipIndex(clips: clips)

        #expect(index.hasClipStrictlyContaining(frame: 118))
        #expect(
            PlayheadClipSliceAvailabilityPolicy.allowsClipActions(
                hasSplittableClipTarget: false,
                hasClipStrictlyUnderPlayhead: true,
                joinableBoundaryFrame: 120,
                playheadFrame: 118
            )
        )
        // And a timeline with no joinable seam anywhere resolves nothing new.
        #expect(
            !PlayheadClipSliceAvailabilityPolicy.allowsClipActions(
                hasSplittableClipTarget: false,
                hasClipStrictlyUnderPlayhead: false,
                joinableBoundaryFrame: nil,
                playheadFrame: 118
            )
        )
    }

}
