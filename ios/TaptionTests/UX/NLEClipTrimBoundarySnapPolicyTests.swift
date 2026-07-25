import CoreGraphics
import Testing
@testable import Taption

/// Owner 2026-07-25: "컷 길이 조정 시 자석 스냅이 되어야 함. 컷 길이 조정 자석
/// 스냅은 플레이해드와 자막세그먼트 경계가 되어야 함." Pure proof for the
/// clip-trim boundary magnet: the drag's quantized ghost frame snaps onto the
/// playhead / subtitle-segment boundaries inside the achievable trim range,
/// releases outside the radius, never violates the min-length/source-room
/// clamp, and never magnetizes back onto the dragged clip's own origin edges.
struct NLEClipTrimBoundarySnapPolicyTests {

    private func candidate(
        _ frame: Int,
        kind: String = "subtitle"
    ) -> SubtitleBoundarySnapCandidate {
        SubtitleBoundarySnapCandidate(frame: frame, segmentID: nil, kind: kind)
    }

    private func snapInput(
        candidates: [SubtitleBoundarySnapCandidate],
        thresholdFrames: Int = 6,
        excludedOriginalFrames: Set<Int> = []
    ) -> NLEClipTrimBoundarySnapInput {
        NLEClipTrimBoundarySnapInput(
            candidates: SubtitleBoundarySnapping.deduplicatedCandidates(candidates),
            fps: 30,
            thresholdFrames: thresholdFrames,
            excludedOriginalFrames: excludedOriginalFrames
        )
    }

    // MARK: - Radius (zoom-invariant points → frames, floored at the fps radius)

    @Test func thresholdConvertsPointRadiusWithTheDragTransform() {
        // 1 point == 1 frame → the 10pt radius is 10 frames.
        #expect(
            NLEClipTrimBoundarySnapPolicy.thresholdFrames(
                fps: 30, totalFrames: 1000, contentWidth: 1000
            ) == 10
        )
        // Zoomed out 100×: the same 10 screen points cover 1000 frames.
        #expect(
            NLEClipTrimBoundarySnapPolicy.thresholdFrames(
                fps: 30, totalFrames: 100_000, contentWidth: 1000
            ) == 1000
        )
    }

    @Test func thresholdNeverDropsBelowTheEngineFPSRadius() {
        // Zoomed in 10×: 10pt is only 1 frame, but the release-side commit
        // (`resolvedNLEClipBoundarySnap`) re-snaps with the fps threshold
        // (6 frames at 30fps), so the drag radius floors there — otherwise a
        // release could land off the previewed ghost.
        #expect(
            NLEClipTrimBoundarySnapPolicy.thresholdFrames(
                fps: 30, totalFrames: 1000, contentWidth: 10_000
            ) == SubtitleBoundarySnapping.snapThresholdFrames(fps: 30)
        )
    }

    @Test func thresholdScalesWithMagnetStrengthStep() {
        // Step 5 → 1.5× multiplier, matching the app-wide magnet convention.
        #expect(
            NLEClipTrimBoundarySnapPolicy.thresholdFrames(
                fps: 30, totalFrames: 1000, contentWidth: 1000,
                magnetSnappingStrengthStep: 5
            ) == 15
        )
    }

    // MARK: - Live playhead merge (frozen static index + moving playhead)

    @Test func mergedCandidatesInsertThePlayheadSorted() {
        let merged = NLEClipTrimBoundarySnapPolicy.mergedCandidates(
            staticCandidates: [candidate(100), candidate(200, kind: "cut_exact")],
            playheadFrame: 150
        )
        #expect(merged.map(\.frame) == [100, 150, 200])
        #expect(merged[1].kind == "playhead")
    }

    @Test func mergedCandidatesKeepTheHigherPriorityKindOnCollision() {
        // Playhead (12) outranks a subtitle edge (11) at the same frame…
        let overSubtitle = NLEClipTrimBoundarySnapPolicy.mergedCandidates(
            staticCandidates: [candidate(100)],
            playheadFrame: 100
        )
        #expect(overSubtitle.count == 1)
        #expect(overSubtitle[0].kind == "playhead")
        // …but an exact cut boundary (13) outranks the playhead.
        let underCut = NLEClipTrimBoundarySnapPolicy.mergedCandidates(
            staticCandidates: [candidate(200, kind: "cut_exact")],
            playheadFrame: 200
        )
        #expect(underCut.count == 1)
        #expect(underCut[0].kind == "cut_exact")
    }

    // MARK: - Ghost resolve: magnet inside the radius

    @Test func ghostSnapsToSubtitleBoundaryWithinRadius() {
        // 1pt == 1frame; trailing edge at 300, drag +40 → raw 340; the
        // subtitle boundary at 343 sits inside the 6-frame radius.
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 40,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snapInput(candidates: [candidate(343)])
        )
        #expect(output.ghostBoundaryFrame == 343)
        #expect(output.didSnap)
        #expect(output.snappedCandidateKind == "subtitle")
        // Release commits to the SNAPPED ghost, not the raw finger frame.
        #expect(output.commit == NLEClipBoundaryGhostPolicy.Commit(
            edge: .trailing, direction: .lengthen, frameDelta: 43
        ))
    }

    @Test func ghostSnapsToThePlayheadWithinRadius() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 147,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snapInput(
                candidates: NLEClipTrimBoundarySnapPolicy.mergedCandidates(
                    staticCandidates: [candidate(600)],
                    playheadFrame: 450
                )
            )
        )
        #expect(output.ghostBoundaryFrame == 450)
        #expect(output.snappedCandidateKind == "playhead")
        #expect(output.commit?.frameDelta == 150)
    }

    @Test func ghostSnapsLeadingEdgeSymmetrically() {
        // Leading edge at 300, drag −60 → raw 240; boundary at 238 snaps.
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .leading, edgeFrame: 300, translationX: -60,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 100, upperBoundFrame: 590,
            snap: snapInput(candidates: [candidate(238)])
        )
        #expect(output.ghostBoundaryFrame == 238)
        #expect(output.commit == NLEClipBoundaryGhostPolicy.Commit(
            edge: .leading, direction: .lengthen, frameDelta: 62
        ))
    }

    @Test func nearestCandidateWinsAmongMultiple() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 40,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snapInput(candidates: [candidate(336), candidate(343)])
        )
        // Raw 340: distance 4 to 336, distance 3 to 343 → 343 wins.
        #expect(output.ghostBoundaryFrame == 343)
    }

    // MARK: - Radius escape (magnet releases outside the radius)

    @Test func ghostDoesNotSnapOutsideRadius() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 40,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snapInput(candidates: [candidate(350)])
        )
        // Raw 340 is 10 frames from 350, outside the 6-frame radius.
        #expect(output.ghostBoundaryFrame == 340)
        #expect(!output.didSnap)
        #expect(output.snappedCandidateKind == nil)
        #expect(output.commit?.frameDelta == 40)
    }

    @Test func draggingPastTheRadiusEscapesAnEarlierSnap() {
        let snap = snapInput(candidates: [candidate(343)])
        // Inside the radius → magnetized.
        let held = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 41,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snap
        )
        #expect(held.ghostBoundaryFrame == 343)
        // The finger keeps travelling: once the raw frame leaves the radius
        // the magnet releases and the ghost tracks the finger again.
        let escaped = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 50,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snap
        )
        #expect(escaped.ghostBoundaryFrame == 350)
        #expect(!escaped.didSnap)
    }

    // MARK: - Clamp survives the snap

    @Test func snapCannotProduceAFrameOutsideTheAchievableRange() {
        // Candidate 905 lies beyond the trailing source room (upper bound
        // 900): it is rejected and the ghost stays at the clamped raw frame.
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 598,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snapInput(candidates: [candidate(905)], thresholdFrames: 10)
        )
        #expect(output.ghostBoundaryFrame == 898)
        #expect(!output.didSnap)
    }

    @Test func snapRespectsTheMinimumLengthBound() {
        // Shorten drag toward the minimum-length bound (lower 200): the
        // candidate at 195 would violate it and must be rejected; the ghost
        // clamps at 200 exactly as without snapping.
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: -103,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snapInput(candidates: [candidate(195)], thresholdFrames: 10)
        )
        #expect(output.ghostBoundaryFrame == 200)
        #expect(!output.didSnap)
        #expect(output.commit == NLEClipBoundaryGhostPolicy.Commit(
            edge: .trailing, direction: .shorten, frameDelta: 100
        ))
    }

    // MARK: - Origin escape (own edges excluded)

    @Test func smallTrimEscapesItsOwnOriginBoundary() {
        // The dragged clip's own edges are cut candidates too; without the
        // exclusion a 3-frame trim would magnetize straight back onto its
        // origin and small trims would become impossible.
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 3,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snapInput(
                candidates: [candidate(100, kind: "cut_exact"), candidate(300, kind: "cut_exact")],
                excludedOriginalFrames: [100, 300]
            )
        )
        #expect(output.ghostBoundaryFrame == 303)
        #expect(!output.didSnap)
        #expect(output.commit?.frameDelta == 3)
    }

    @Test func playheadParkedOnTheOriginEdgeIsAlsoExcluded() {
        // Seek-to-edge-then-trim is common; the exclusion is frame-based, so
        // a playhead candidate sitting exactly on the origin edge cannot trap
        // the drag either (mirrors the release-side exclusion semantics).
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 4,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900,
            snap: snapInput(
                candidates: NLEClipTrimBoundarySnapPolicy.mergedCandidates(
                    staticCandidates: [],
                    playheadFrame: 300
                ),
                excludedOriginalFrames: [300]
            )
        )
        #expect(output.ghostBoundaryFrame == 304)
        #expect(!output.didSnap)
    }

    // MARK: - No snap input → legacy behavior

    @Test func nilSnapInputKeepsTheLegacyGhostResolution() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 40,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900
        )
        #expect(output.ghostBoundaryFrame == 340)
        #expect(!output.didSnap)
        #expect(output.commit?.frameDelta == 40)
    }
}
