import Foundation

/// Track C (clean-room commercial-NLE polish): while trimming an NLE clip
/// edge, the boundary should magnet to the same cross-track targets other
/// NLE timelines expose — subtitle edges, cut/clip boundaries, the
/// playhead, and VAD speech edges — not only the subtitle/cut subset the
/// clip-trim path historically used. This is a pure composition over the
/// existing `SubtitleBoundarySnapping.candidates` builder so the C162
/// threshold/priority contracts stay in one place.
extension SubtitleBoundarySnapping {
    /// Sentinel segment ID that matches no real subtitle, so clip-trim
    /// candidate builds never suppress adjacent-subtitle edges the way a
    /// subtitle's own drag does.
    static let clipTrimNeutralExclusionSegmentID = UUID()

    /// Full cross-track candidate set for an NLE clip-trim boundary drag.
    /// Includes: timeline start/end, every subtitle/gap edge, cut and clip
    /// boundaries (`cut_exact`/`cut_detected`), the playhead (if provided),
    /// and VAD speech-range edges (which keep their tighter snap radius in
    /// `snapResult`).
    static func clipTrimCandidates(
        subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        speechRanges: [WaveformSpeechRange] = [],
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty
    ) -> [SubtitleBoundarySnapCandidate] {
        candidates(
            from: subtitles,
            fps: fps,
            totalFrames: totalFrames,
            excluding: clipTrimNeutralExclusionSegmentID,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            cutCandidates: cutCandidates
        )
    }
}
