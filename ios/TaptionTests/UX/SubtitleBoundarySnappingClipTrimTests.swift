import Foundation
import Testing
@testable import Taption

/// Track C cross-track clip-trim snapping: pins the pure candidate
/// composition (`SubtitleBoundarySnapping.clipTrimCandidates`) that the NLE
/// clip-trim path feeds into `snapResult`. Arithmetic fixtures only.
struct SubtitleBoundarySnappingClipTrimTests {
    private func subtitle(index: Int, startFrame: Int, endFrame: Int, fps: Double = 30) -> SubtitleSegment {
        SubtitleSegment(
            index: index,
            start: FrameClockSync.time(for: startFrame, fps: fps),
            end: FrameClockSync.time(for: endFrame, fps: fps),
            text: "s\(index)"
        )
    }

    @Test func clipTrimCandidatesIncludePlayheadCutVADAndAllSubtitleEdges() {
        let candidates = SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: [subtitle(index: 1, startFrame: 30, endFrame: 60)],
            fps: 30,
            totalFrames: 120,
            playheadFrame: 75,
            speechRanges: [WaveformSpeechRange(start: 3.0, end: 3.4)],
            cutCandidates: TimelineCutBoundaryCandidateStore.exact(frames: [100], totalFrames: 120)
        )

        func kind(at frame: Int) -> String? {
            candidates.first(where: { $0.frame == frame })?.kind
        }

        // Timeline ends.
        #expect(kind(at: 0) == "timeline")
        #expect(kind(at: 120) == "timeline")
        // Both subtitle edges survive (no adjacent-edge suppression for clip trims).
        #expect(kind(at: 30) == "subtitle")
        #expect(kind(at: 60) == "subtitle")
        // Playhead, clip/cut boundary, and VAD speech edges.
        #expect(kind(at: 75) == "playhead")
        #expect(kind(at: 100) == "cut_exact")
        #expect(kind(at: 90) == "vad")
        #expect(kind(at: 102) == "vad")
    }

    @Test func clipTrimCandidatesClampPlayheadIntoTimelineAndDeduplicateByPriority() {
        let candidates = SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: [subtitle(index: 1, startFrame: 30, endFrame: 60)],
            fps: 30,
            totalFrames: 120,
            playheadFrame: 999,
            cutCandidates: TimelineCutBoundaryCandidateStore.exact(frames: [60], totalFrames: 120)
        )

        // Playhead beyond the timeline clamps to the last frame; the
        // clamped playhead outranks the timeline-end candidate there.
        #expect(candidates.first(where: { $0.frame == 120 })?.kind == "playhead")
        // At frame 60 the exact cut boundary outranks the subtitle edge.
        #expect(candidates.first(where: { $0.frame == 60 })?.kind == "cut_exact")
        // Deduplicated: one candidate per frame.
        #expect(Set(candidates.map(\.frame)).count == candidates.count)
    }

    @Test func clipTrimBoundarySnapsToPlayheadWithinThreshold() {
        let candidates = SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: [],
            fps: 30,
            totalFrames: 300,
            playheadFrame: 150
        )

        // Threshold at 30fps default strength is max(6, round(30*0.098)) = 6.
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 154,
            candidates: candidates,
            fps: 30,
            minimumFrame: 1,
            maximumFrame: 299
        )

        #expect(result.snappedFrame == 150)
        #expect(result.candidate?.kind == "playhead")

        let outside = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 157,
            candidates: candidates,
            fps: 30,
            minimumFrame: 1,
            maximumFrame: 299
        )
        #expect(outside.snappedFrame == 157)
        #expect(!outside.didSnap)
    }

    @Test func clipTrimMagnetOffAndOriginalEdgeExclusionEscapesStillHold() {
        let candidates = SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: [subtitle(index: 1, startFrame: 148, endFrame: 200)],
            fps: 30,
            totalFrames: 300,
            playheadFrame: 150
        )

        // Magnet-off escape: requested frame passes through untouched.
        let magnetOff = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 149,
            candidates: candidates,
            fps: 30,
            minimumFrame: 1,
            maximumFrame: 299,
            enableMagnetSnapping: false
        )
        #expect(magnetOff.snappedFrame == 149)
        #expect(!magnetOff.didSnap)

        // The trimming clip's own current edges are excluded so the drag can
        // leave its origin; nearby non-excluded candidates still win.
        let excludingOwnEdges = SubtitleBoundarySnapping.snapResult(
            requestedFrame: 149,
            candidates: candidates,
            fps: 30,
            minimumFrame: 1,
            maximumFrame: 299,
            excludedOriginalFrames: [150]
        )
        #expect(excludingOwnEdges.snappedFrame == 148)
        #expect(excludingOwnEdges.candidate?.kind == "subtitle")
    }
}
