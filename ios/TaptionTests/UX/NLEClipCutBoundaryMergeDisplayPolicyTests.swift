import Foundation
import SwiftUI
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

    /// Lengthening the trailing edge ripples every following clip. The seams
    /// behind and ahead of the pushed stretch are untouched cuts and keep ✕.
    @Test func lengtheningTrailingEdgeKeepsUnrelatedSeamControls() {
        let clips = trimmed(
            threeClipUncutTimeline(),
            clipID: "a",
            edge: .trailing,
            direction: .lengthen,
            frameDelta: 30
        )

        #expect(shownSeamFrames(in: clips).contains(330))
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

    /// The seam frame of an untouched boundary MOVES when anything earlier is
    /// trimmed. Keying the verdict by that frame let one boundary's edit decide
    /// another's ✕, so the verdict is keyed by the left clip's identity.
    @Test func seamVerdictIsKeyedByClipIdentityNotBySeamFrame() {
        let before = threeClipUncutTimeline()
        let after = trimmed(
            before,
            clipID: "a",
            edge: .trailing,
            direction: .shorten,
            frameDelta: 30
        )

        // The B|C boundary rippled from frame 300 to 270 without being edited.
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

    // MARK: - Owner regression (07-25): "클립 경계에서 플레이헤드의 빨콩이
    // 올라가지 않음". `video_jump_next/previous_boundary` parks the playhead
    // EXACTLY on the seam frame, where the strict-interior clip scan is false
    // for both neighbours — the upward raise died before the boundary-delete
    // detent could arm. The joinable-boundary term reopens exactly that frame.

    /// Requirement 2: with the playhead exactly on a merge-eligible seam, the
    /// clip-direction raise must stay available so the slice grip can rise and
    /// arm the boundary delete.
    @Test func exactSeamPlayheadKeepsClipRaiseAvailable() {
        let clips = threeClipUncutTimeline()
        let index = TimelinePlayheadClipIndex(clips: clips)
        let seamFrame = 120

        // The failing gate, isolated: neither neighbour strictly contains the
        // seam frame, and no splittable clip target exists there.
        #expect(!index.hasClipStrictlyContaining(frame: seamFrame))
        #expect(index.splittableClipID("a", at: seamFrame) == nil)
        #expect(index.splittableClipID("b", at: seamFrame) == nil)

        let target = NLEMulticlipTimelinePlanner.nearestJoinableClipBoundaryTarget(
            atFrame: seamFrame,
            toleranceFrames: 6,
            in: clips,
            timelineFPS: 30
        )
        #expect(target?.boundaryFrame == seamFrame)
        #expect(
            PlayheadClipSliceAvailabilityPolicy.allowsClipActions(
                hasSplittableClipTarget: false,
                hasClipStrictlyUnderPlayhead: false,
                joinableBoundaryFrame: target?.boundaryFrame,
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
        let target = NLEMulticlipTimelinePlanner.nearestJoinableClipBoundaryTarget(
            atFrame: gapFrame,
            toleranceFrames: 23,
            in: clips,
            timelineFPS: 30
        )

        #expect(!index.hasClipStrictlyContaining(frame: gapFrame))
        // The tolerance still finds the a|b seam for the arm gate...
        #expect(target?.boundaryFrame == 100)
        // ...but the raise availability does not widen off the seam frame.
        #expect(
            !PlayheadClipSliceAvailabilityPolicy.allowsClipActions(
                hasSplittableClipTarget: false,
                hasClipStrictlyUnderPlayhead: false,
                joinableBoundaryFrame: target?.boundaryFrame,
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

    // MARK: - Owner (07-25) seam ✕ vs slice grip geometry. Requirement 1 (X
    // tap merges) and requirement 2 (grip raise arms) must hold TOGETHER when
    // the playhead parks on the seam. The handle's local coordinate space
    // mirrors `PlayheadInteractiveSliceOverlay.localHandleTouchHoles`.

    private func handleRect(
        playheadX: CGFloat,
        layout: PlayheadInteractiveSliceLayout
    ) -> CGRect {
        CGRect(
            x: playheadX - CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize) / 2,
            y: layout.ovalHandleCenterY - layout.ovalHandleTouchHeight / 2,
            width: CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize),
            height: layout.ovalHandleTouchHeight
        )
    }

    /// Regular (iPad-tier) timeline: the ✕'s 26pt hit region at the rail top
    /// and the handle's touch rect are vertically disjoint, so the ✕ tap never
    /// needed the handle's permission and the carve is provably inert for the
    /// slice grip. Matches device session B626744A (rail 514.67/525.67, clip
    /// rail ≈ 76pt tall).
    @Test func regularLayoutSeamExclusionStaysClearOfHandleTouchRect() {
        var settings = EditorInterfaceSettings()
        settings.playbackWidgetPosition = .bottomOfTouchpad
        let waveformFrame = CGRect(x: 0, y: 100, width: 900, height: 110)
        let segmentsFrame = CGRect(x: 0, y: waveformFrame.maxY + 8, width: 900, height: 140)
        let layout = PlayheadInteractiveSliceLayout.resolve(
            waveformWidgetFrame: waveformFrame,
            subtitleSegmentsWidgetFrame: segmentsFrame,
            editorInterfaceSettings: settings
        )
        let playheadX: CGFloat = 450
        let handle = handleRect(playheadX: playheadX, layout: layout)
        let exclusion = NLEClipCutBoundaryMergeDisplayPolicy.deleteControlExclusionRect(
            seamCenterX: playheadX,
            clipRailTopY: layout.clipTopY
        )

        // Requirement 1: the ✕ region lies fully outside the handle rect.
        #expect(!handle.intersects(exclusion))

        // Requirement 2: the carve (clipped to the handle rect) removes
        // nothing — the resting grip grab point stays owned by the handle.
        let shape = PlayheadHandleTouchShape(
            holes: [exclusion.offsetBy(dx: -handle.minX, dy: -handle.minY)]
        )
        let local = CGRect(origin: .zero, size: handle.size)
        let path = shape.path(in: local)
        #expect(
            path.contains(
                CGPoint(x: local.midX, y: layout.gripRestingCenterY - handle.minY)
            )
        )
    }

    /// Compact (short waveform panel) timeline: here the handle's top fringe
    /// genuinely covers the ✕ region, and the carve must free exactly that
    /// intersection — the ✕ tap falls through — while the resting grip and an
    /// off-seam start inside the same fringe stay with the handle.
    @Test func compactLayoutCarveFreesSeamTapAndKeepsGripGrabbable() {
        var settings = EditorInterfaceSettings()
        settings.playbackWidgetPosition = .bottomOfTouchpad
        let waveformFrame = CGRect(x: 0, y: 100, width: 400, height: 72)
        let segmentsFrame = CGRect(x: 0, y: waveformFrame.maxY + 8, width: 400, height: 120)
        let layout = PlayheadInteractiveSliceLayout.resolve(
            waveformWidgetFrame: waveformFrame,
            subtitleSegmentsWidgetFrame: segmentsFrame,
            editorInterfaceSettings: settings
        )
        let playheadX: CGFloat = 200
        let handle = handleRect(playheadX: playheadX, layout: layout)
        let exclusion = NLEClipCutBoundaryMergeDisplayPolicy.deleteControlExclusionRect(
            seamCenterX: playheadX,
            clipRailTopY: layout.clipTopY
        )
        let overlap = handle.intersection(exclusion)

        // The conflict actually exists in this layout tier.
        #expect(!overlap.isNull && !overlap.isEmpty)

        let shape = PlayheadHandleTouchShape(
            holes: [exclusion.offsetBy(dx: -handle.minX, dy: -handle.minY)]
        )
        let local = CGRect(origin: .zero, size: handle.size)
        let path = shape.path(in: local)

        // Requirement 1: a tap starting inside the covered ✕ region falls
        // through to the ✕ button.
        #expect(
            !path.contains(
                CGPoint(x: overlap.midX - handle.minX, y: overlap.midY - handle.minY)
            )
        )
        // Requirement 2: the resting grip grab point stays with the handle.
        #expect(
            path.contains(
                CGPoint(x: local.midX, y: layout.gripRestingCenterY - handle.minY)
            )
        )
        // Requirement 3: an off-seam start at the same height (outside the
        // 26pt ✕ column) still belongs to the handle — scrub/slice unchanged.
        #expect(
            path.contains(
                CGPoint(x: local.midX - 18, y: overlap.midY - handle.minY)
            )
        )
    }
}
