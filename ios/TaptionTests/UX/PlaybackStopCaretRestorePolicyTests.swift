import Foundation
import Testing
@testable import Taption

/// Owner (07-18, 355): regression coverage for the cross-segment stop restore
/// bug from `playback-stop-diagnosis-20260718-122445`. Playback started in one
/// segment, crossed into another, and the restore snapped back to the ORIGINAL
/// segment because the target was resolved from a stale (pre-commit) frame.
struct PlaybackStopCaretRestorePolicyTests {
    private static let fps: Double = 30

    /// Build a subtitle whose projected frame range is `[startFrame, endFrame)`.
    private static func segment(
        index: Int,
        startFrame: Int,
        endFrame: Int,
        isGap: Bool = false
    ) -> SubtitleSegment {
        SubtitleSegment(
            index: index,
            start: Double(startFrame) / fps,
            end: Double(endFrame) / fps,
            text: isGap ? "" : "line \(index)",
            isGap: isGap
        )
    }

    // Evidence layout: spoken A [643,747), spoken B [747,893), gap [893,979).
    private static func evidenceSubtitles() -> [SubtitleSegment] {
        [
            segment(index: 0, startFrame: 643, endFrame: 747),
            segment(index: 1, startFrame: 747, endFrame: 893),
            segment(index: 2, startFrame: 893, endFrame: 979, isGap: true)
        ]
    }

    @Test func sameSegmentStopRestoresThatSegment() {
        let subtitles = Self.evidenceSubtitles()
        let target = PlaybackStopCaretRestorePolicy.restoreTargetID(
            subtitles: subtitles,
            committedFrame: 700,
            totalFrames: 979,
            fps: Self.fps
        )
        #expect(target == subtitles[0].id)
    }

    @Test func crossSegmentStopRestoresUnderPlayheadSegmentNotStartSegment() {
        let subtitles = Self.evidenceSubtitles()
        // Playback started in segment 0 (frame 643) and stopped at the committed
        // frame 804, which lives in segment 1. The restore MUST resolve to
        // segment 1, never segment 0.
        let target = PlaybackStopCaretRestorePolicy.restoreTargetID(
            subtitles: subtitles,
            committedFrame: 804,
            totalFrames: 979,
            fps: Self.fps
        )
        #expect(target == subtitles[1].id)
        #expect(target != subtitles[0].id)
    }

    @Test func stopFrameOnSegmentBoundaryResolvesToUpperSegment() {
        let subtitles = Self.evidenceSubtitles()
        // The lower segment's range is exclusive at its upper bound; the shared
        // boundary frame belongs to the next segment.
        let target = PlaybackStopCaretRestorePolicy.restoreTargetID(
            subtitles: subtitles,
            committedFrame: 747,
            totalFrames: 979,
            fps: Self.fps
        )
        #expect(target == subtitles[1].id)
    }

    @Test func gapStopReturnsNilSoKeyboardKeepsNoCaret() {
        let subtitles = Self.evidenceSubtitles()
        let target = PlaybackStopCaretRestorePolicy.restoreTargetID(
            subtitles: subtitles,
            committedFrame: 930,
            totalFrames: 979,
            fps: Self.fps
        )
        #expect(target == nil)
    }

    @Test func frameBeforeAnySubtitleReturnsNil() {
        let subtitles = Self.evidenceSubtitles()
        let target = PlaybackStopCaretRestorePolicy.restoreTargetID(
            subtitles: subtitles,
            committedFrame: 100,
            totalFrames: 979,
            fps: Self.fps
        )
        #expect(target == nil)
    }

    @Test func naturalEndUsesTheLastMediaFrameForTargetResolution() {
        let subtitles = [
            Self.segment(index: 0, startFrame: 0, endFrame: 60),
            Self.segment(index: 1, startFrame: 60, endFrame: 120)
        ]
        let target = PlaybackStopCaretRestorePolicy.restoreTargetID(
            subtitles: subtitles,
            committedFrame: 120,
            totalFrames: 120,
            fps: Self.fps
        )
        #expect(target == subtitles[1].id)
    }

    @Test func naturalEndWithATrailingGapStillReturnsNil() {
        let subtitles = [
            Self.segment(index: 0, startFrame: 0, endFrame: 60),
            Self.segment(index: 1, startFrame: 60, endFrame: 120, isGap: true)
        ]
        let target = PlaybackStopCaretRestorePolicy.restoreTargetID(
            subtitles: subtitles,
            committedFrame: 120,
            totalFrames: 120,
            fps: Self.fps
        )
        #expect(target == nil)
    }

    @Test func programmaticCaretRestoreSelectionCarriesCommittedFrame() {
        let id = UUID()
        let selection = ProgrammaticCaretRestoreSelection(segmentID: id, committedFrame: 804)
        #expect(selection.segmentID == id)
        #expect(selection.committedFrame == 804)
        #expect(selection == ProgrammaticCaretRestoreSelection(segmentID: id, committedFrame: 804))
        #expect(selection != ProgrammaticCaretRestoreSelection(segmentID: id, committedFrame: 643))
    }
}
