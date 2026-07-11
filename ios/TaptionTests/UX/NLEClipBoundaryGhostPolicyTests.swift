import CoreGraphics
import Testing
@testable import Taption

/// Owner queue (2026-07-11, "클립 경계 그림자 프리뷰"): after selecting a clip,
/// dragging its boundary must preview the destination like a shadow and commit
/// the trim only on release. Pure proof for ``NLEClipBoundaryGhostPolicy``:
/// the ghost frame resolves from a drag offset, release commits to that exact
/// ghost frame (so the boundary lands where the shadow showed it), and a
/// zero-effect release commits nothing.
struct NLEClipBoundaryGhostPolicyTests {

    // MARK: - Translation → frames (position-based, both edges)

    @Test func signedFrameDeltaIsPositionBasedAndFrameQuantized() {
        // contentWidth == totalFrames → 1 point == 1 frame.
        #expect(
            NLEClipBoundaryGhostPolicy.signedFrameDelta(
                translationX: 40, totalFrames: 1000, contentWidth: 1000
            ) == 40
        )
        // Dragging left is a negative (earlier-frame) delta for both edges.
        #expect(
            NLEClipBoundaryGhostPolicy.signedFrameDelta(
                translationX: -40, totalFrames: 1000, contentWidth: 1000
            ) == -40
        )
        // Zoomed-in content: fewer points cover more frames.
        #expect(
            NLEClipBoundaryGhostPolicy.signedFrameDelta(
                translationX: 40, totalFrames: 2000, contentWidth: 1000
            ) == 80
        )
        // Sub-frame drags quantize toward zero (never overshoot a frame).
        #expect(
            NLEClipBoundaryGhostPolicy.signedFrameDelta(
                translationX: 1, totalFrames: 1000, contentWidth: 2000
            ) == 0
        )
        #expect(
            NLEClipBoundaryGhostPolicy.signedFrameDelta(
                translationX: 3, totalFrames: 1000, contentWidth: 2000
            ) == 1
        )
        // Non-finite translation is inert.
        #expect(
            NLEClipBoundaryGhostPolicy.signedFrameDelta(
                translationX: .infinity, totalFrames: 1000, contentWidth: 1000
            ) == 0
        )
    }

    // MARK: - Ghost destination (tracks the finger, clamps to room)

    @Test func ghostTracksTranslationForTrailingEdge() {
        #expect(
            NLEClipBoundaryGhostPolicy.ghostBoundaryFrame(
                edgeFrame: 300, translationX: 40, totalFrames: 1000,
                contentWidth: 1000, lowerBoundFrame: 200, upperBoundFrame: 900
            ) == 340
        )
        #expect(
            NLEClipBoundaryGhostPolicy.ghostBoundaryFrame(
                edgeFrame: 300, translationX: -50, totalFrames: 1000,
                contentWidth: 1000, lowerBoundFrame: 200, upperBoundFrame: 900
            ) == 250
        )
    }

    @Test func ghostTracksTranslationForLeadingEdge() {
        // The leading edge follows the finger identically (position-based); the
        // shorten/lengthen meaning is derived only at commit time.
        #expect(
            NLEClipBoundaryGhostPolicy.ghostBoundaryFrame(
                edgeFrame: 300, translationX: 40, totalFrames: 1000,
                contentWidth: 1000, lowerBoundFrame: 100, upperBoundFrame: 590
            ) == 340
        )
        #expect(
            NLEClipBoundaryGhostPolicy.ghostBoundaryFrame(
                edgeFrame: 300, translationX: -60, totalFrames: 1000,
                contentWidth: 1000, lowerBoundFrame: 100, upperBoundFrame: 590
            ) == 240
        )
    }

    @Test func ghostClampsToAchievableRange() {
        // Past the trailing lengthen room → pinned at the upper bound.
        #expect(
            NLEClipBoundaryGhostPolicy.ghostBoundaryFrame(
                edgeFrame: 300, translationX: 700, totalFrames: 1000,
                contentWidth: 1000, lowerBoundFrame: 200, upperBoundFrame: 900
            ) == 900
        )
        // Past the leading lengthen room → pinned at the lower bound.
        #expect(
            NLEClipBoundaryGhostPolicy.ghostBoundaryFrame(
                edgeFrame: 300, translationX: -400, totalFrames: 1000,
                contentWidth: 1000, lowerBoundFrame: 100, upperBoundFrame: 590
            ) == 100
        )
    }

    @Test func ghostNormalizesReversedBounds() {
        #expect(
            NLEClipBoundaryGhostPolicy.ghostBoundaryFrame(
                edgeFrame: 300, translationX: 700, totalFrames: 1000,
                contentWidth: 1000, lowerBoundFrame: 900, upperBoundFrame: 200
            ) == 900
        )
    }

    // MARK: - Release commits to the ghost frame

    /// The boundary frame a commit lands on, reconstructed from its
    /// edge/direction/delta — must equal the ghost the shadow showed.
    private func committedEdgeFrame(
        from commit: NLEClipBoundaryGhostPolicy.Commit,
        edgeFrame: Int
    ) -> Int {
        switch (commit.edge, commit.direction) {
        case (.leading, .shorten): return edgeFrame + commit.frameDelta
        case (.leading, .lengthen): return edgeFrame - commit.frameDelta
        case (.trailing, .lengthen): return edgeFrame + commit.frameDelta
        case (.trailing, .shorten): return edgeFrame - commit.frameDelta
        }
    }

    @Test func releaseCommitsTrailingLengthenToGhost() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 120,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900
        )
        #expect(output.ghostBoundaryFrame == 420)
        #expect(output.commit?.edge == .trailing)
        #expect(output.commit?.direction == .lengthen)
        #expect(output.commit?.frameDelta == 120)
        #expect(output.movesBoundary)
        if let commit = output.commit {
            #expect(committedEdgeFrame(from: commit, edgeFrame: 300) == output.ghostBoundaryFrame)
        }
    }

    @Test func releaseCommitsTrailingShortenToGhost() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: -80,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900
        )
        #expect(output.ghostBoundaryFrame == 220)
        #expect(output.commit == NLEClipBoundaryGhostPolicy.Commit(
            edge: .trailing, direction: .shorten, frameDelta: 80
        ))
    }

    @Test func releaseCommitsLeadingShortenToGhost() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .leading, edgeFrame: 300, translationX: 60,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 100, upperBoundFrame: 590
        )
        #expect(output.ghostBoundaryFrame == 360)
        #expect(output.commit == NLEClipBoundaryGhostPolicy.Commit(
            edge: .leading, direction: .shorten, frameDelta: 60
        ))
        if let commit = output.commit {
            #expect(committedEdgeFrame(from: commit, edgeFrame: 300) == 360)
        }
    }

    @Test func releaseCommitsLeadingLengthenToGhost() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .leading, edgeFrame: 300, translationX: -60,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 100, upperBoundFrame: 590
        )
        #expect(output.ghostBoundaryFrame == 240)
        #expect(output.commit == NLEClipBoundaryGhostPolicy.Commit(
            edge: .leading, direction: .lengthen, frameDelta: 60
        ))
    }

    @Test func clampedReleaseCommitsToTheClampedGhost() {
        // Overshoot the trailing room: shadow and commit both land at the bound.
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 700,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900
        )
        #expect(output.ghostBoundaryFrame == 900)
        #expect(output.commit?.frameDelta == 600)
        #expect(output.commit?.direction == .lengthen)
        if let commit = output.commit {
            #expect(committedEdgeFrame(from: commit, edgeFrame: 300) == 900)
        }
    }

    // MARK: - Zero-effect releases commit nothing

    @Test func zeroDeltaReleaseCommitsNothing() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 300, translationX: 0,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900
        )
        #expect(output.ghostBoundaryFrame == 300)
        #expect(output.commit == nil)
        #expect(!output.movesBoundary)
    }

    @Test func subFrameReleaseCommitsNothing() {
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .leading, edgeFrame: 300, translationX: 1,
            totalFrames: 1000, contentWidth: 2000,
            lowerBoundFrame: 100, upperBoundFrame: 590
        )
        #expect(output.ghostBoundaryFrame == 300)
        #expect(output.commit == nil)
    }

    @Test func edgePinnedAgainstBoundCommitsNothing() {
        // Already at the trailing room limit; dragging further out clamps back
        // to the same frame → no net move, so nothing commits.
        let output = NLEClipBoundaryGhostPolicy.resolve(
            edge: .trailing, edgeFrame: 900, translationX: 40,
            totalFrames: 1000, contentWidth: 1000,
            lowerBoundFrame: 200, upperBoundFrame: 900
        )
        #expect(output.ghostBoundaryFrame == 900)
        #expect(output.commit == nil)
    }

    // MARK: - Direction derivation

    @Test func directionMapsEdgeMovementToTrim() {
        #expect(NLEClipBoundaryGhostPolicy.direction(edge: .leading, netFrames: 5) == .shorten)
        #expect(NLEClipBoundaryGhostPolicy.direction(edge: .leading, netFrames: -5) == .lengthen)
        #expect(NLEClipBoundaryGhostPolicy.direction(edge: .trailing, netFrames: 5) == .lengthen)
        #expect(NLEClipBoundaryGhostPolicy.direction(edge: .trailing, netFrames: -5) == .shorten)
    }
}
