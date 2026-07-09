import Foundation

/// Audio confirmation for visually-vetoed cut boundaries
/// (`manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`, item #4).
///
/// The visual verifier's `sameSceneVeto` rejects every boundary that sits inside
/// one continuous shot — a single-camera talking head has the same background
/// across a real edit cut, so a genuine cut is discarded (the R6 connected-iPad
/// log on build 128 shows the veto dropping 7/7 candidates). Those cuts still
/// line up with the audio: an editor cuts on a pause, so the boundary lands on a
/// speech-region edge (a speech↔silence transition).
///
/// This pure policy rescues a vetoed boundary when such a speech edge lies within
/// a radius, snapping the boundary onto it; a boundary with no nearby speech edge
/// (a false positive from subtle in-shot change) stays rejected. Frame math uses
/// the clip's source fps, so non-30-fps clips (e.g. 59.94) stay exact.
nonisolated enum VideoCutBoundaryAudioConfirmationPolicy {
    nonisolated struct Result: Equatable, Sendable {
        nonisolated enum Decision: String, Sendable {
            case audioConfirmed = "audio_confirmed"
            case rejected
        }

        let decision: Decision
        /// The confirmed boundary (snapped onto the audio edge) when confirmed,
        /// otherwise the original provisional frame.
        let frame: Int
        /// Frames between the provisional boundary and the audio edge it snapped
        /// to (0 when rejected).
        let snappedDistanceFrames: Int
    }

    /// - Parameters:
    ///   - provisionalFrame: the boundary the visual verifier vetoed.
    ///   - speechRanges: current VAD / speech regions (source-time seconds).
    ///   - fps: the clip's real source frame rate (must include 59.94 etc.).
    ///   - radiusFrames: how far the boundary may sit from a speech edge to
    ///     still count as the same cut.
    nonisolated static func confirm(
        provisionalFrame: Int,
        speechRanges: [WaveformSpeechRange],
        fps: Double,
        radiusFrames: Int
    ) -> Result {
        guard radiusFrames > 0, !speechRanges.isEmpty else {
            return Result(decision: .rejected, frame: provisionalFrame, snappedDistanceFrames: 0)
        }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var nearestEdge: Int?
        var nearestDistance = Int.max
        for range in speechRanges {
            let edges = [
                FrameClockSync.frame(for: range.start, fps: normalizedFPS, mode: .nearest),
                FrameClockSync.frame(for: range.end, fps: normalizedFPS, mode: .nearest)
            ]
            for edge in edges {
                let distance = abs(edge - provisionalFrame)
                if distance <= radiusFrames && distance < nearestDistance {
                    nearestEdge = edge
                    nearestDistance = distance
                }
            }
        }

        guard let nearestEdge else {
            return Result(decision: .rejected, frame: provisionalFrame, snappedDistanceFrames: 0)
        }
        return Result(
            decision: .audioConfirmed,
            frame: nearestEdge,
            snappedDistanceFrames: nearestDistance
        )
    }
}
