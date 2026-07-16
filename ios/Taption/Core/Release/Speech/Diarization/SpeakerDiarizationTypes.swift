import Foundation

/// A single continuous speech turn attributed to one speaker, as produced by a
/// diarization engine. Times are seconds on the media timeline (matching
/// `SubtitleSegment.start`/`.end`).
nonisolated struct DiarizedSpeakerTurn: Equatable, Sendable {
    /// Engine-local speaker index (0-based). Mapped to Taption speaker slots by
    /// `SpeakerDiarizationAssignmentMapper`.
    let speakerIndex: Int
    let startSeconds: TimeInterval
    let endSeconds: TimeInterval

    nonisolated init(speakerIndex: Int, startSeconds: TimeInterval, endSeconds: TimeInterval) {
        self.speakerIndex = speakerIndex
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
    }

    var durationSeconds: TimeInterval {
        max(0, endSeconds - startSeconds)
    }
}

nonisolated enum SpeakerDiarizationEngineError: Error, Equatable {
    /// The concrete engine (e.g. FluidAudio) is not linked/available in this build.
    case engineUnavailable
    case modelNotInstalled
    case audioUnavailable
}

/// Boundary to the concrete on-device diarization engine (FluidAudio, per owner
/// decision). Keeping this a protocol lets all Taption-side logic — download,
/// mapping, the post-STT hook, and the manual menu — be implemented and tested
/// now, with the SPM-linked engine as the single remaining wiring point.
protocol SpeakerDiarizationEngine: Sendable {
    /// Runs diarization over the audio at `audioURL` using the model installed at
    /// `modelDirectoryURL`, returning speaker turns on the media timeline.
    func diarize(audioURL: URL, modelDirectoryURL: URL) async throws -> [DiarizedSpeakerTurn]
}

/// Placeholder engine used until the FluidAudio SPM package is linked. It always
/// reports `engineUnavailable` so the feature degrades to a safe no-op rather than
/// crashing, and so the whole diarization stack compiles without the dependency.
struct UnavailableSpeakerDiarizationEngine: SpeakerDiarizationEngine {
    nonisolated init() {}

    func diarize(audioURL: URL, modelDirectoryURL: URL) async throws -> [DiarizedSpeakerTurn] {
        throw SpeakerDiarizationEngineError.engineUnavailable
    }
}
