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

/// Snap targets and radius for a LIVE clip-trim boundary drag (owner
/// 2026-07-25: "컷 길이 조정 자석 스냅은 플레이해드와 자막세그먼트 경계가 되어야
/// 함"). The release commit (`adjustSelectedNLEClip` →
/// `resolvedNLEClipBoundarySnap`) already magnetizes through
/// `SubtitleBoundarySnapping.snapResult`; this policy gives the in-drag ghost
/// the same magnet so the shadow shows the snap while the finger is down and
/// release lands exactly where the shadow showed it.
nonisolated enum NLEClipTrimBoundarySnapPolicy {
    /// Magnet radius in screen points, so the snap has the same finger feel at
    /// every zoom. 10pt matches the collapsed-timeline playhead magnet
    /// (`playheadSnapThresholdFrames` uses totalFrames/100 ≈ 1% of a
    /// fit-to-view content width ≈ 10pt on iPad).
    static let snapRadiusPoints: CGFloat = 10

    /// The frame radius for one drag sample: the point radius converted with
    /// the drag's own frames-per-point transform, scaled by the user's magnet
    /// strength — then floored at the engine's fps-based threshold. The floor
    /// is a contract, not a tuning choice: the release path re-snaps the
    /// committed delta with that fps threshold, so a *smaller* drag-side
    /// radius would let a release land off the previewed ghost.
    static func thresholdFrames(
        fps: Double,
        totalFrames: Int,
        contentWidth: CGFloat,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> Int {
        let resolvedContentWidth = max(Double(contentWidth), 1)
        let framesPerPoint = Double(max(totalFrames, 1)) / resolvedContentWidth
        let pointRadiusFrames = Int((Double(snapRadiusPoints) * framesPerPoint).rounded())
        let scaledPointRadiusFrames = SubtitleBoundarySnapping.scaledThresholdFrames(
            baseFrames: pointRadiusFrames,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        return max(
            scaledPointRadiusFrames,
            SubtitleBoundarySnapping.snapThresholdFrames(
                fps: fps,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        )
    }

    /// The frozen per-drag candidate set plus the LIVE playhead frame. The
    /// static targets (subtitle/gap edges, cut and clip boundaries, VAD edges,
    /// timeline ends) cannot change mid-drag — the gesture is preview-only
    /// until release — but the playhead can (fixed-center edge auto-scroll),
    /// so it is merged per playhead change instead of being frozen stale.
    static func mergedCandidates(
        staticCandidates: [SubtitleBoundarySnapCandidate],
        playheadFrame: Int
    ) -> [SubtitleBoundarySnapCandidate] {
        SubtitleBoundarySnapping.deduplicatedCandidates(
            staticCandidates + [
                SubtitleBoundarySnapCandidate(
                    frame: max(0, playheadFrame),
                    segmentID: nil,
                    kind: "playhead"
                )
            ]
        )
    }
}

/// One drag sample's complete snap request, resolved inside
/// ``NLEClipBoundaryGhostPolicy/resolve`` between frame quantization and the
/// commit derivation so the ghost, the auto-scroll target and the release
/// commit all see the same snapped frame.
nonisolated struct NLEClipTrimBoundarySnapInput: Equatable, Sendable {
    /// Sorted/deduplicated candidates for this sample (static set + playhead).
    let candidates: [SubtitleBoundarySnapCandidate]
    let fps: Double
    /// Radius from ``NLEClipTrimBoundarySnapPolicy/thresholdFrames``.
    let thresholdFrames: Int
    /// The dragged clip's own current edges: excluded so a small trim can
    /// always escape its origin instead of magnetizing back onto it (same
    /// exclusion the release-side `resolvedNLEClipBoundarySnap` applies).
    let excludedOriginalFrames: Set<Int>
}
