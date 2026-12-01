import Foundation
import TaptionSpeechPolicy

extension Notification.Name {
    /// Menu intent for the filler/silence cleanup popup (`AIASST1128`).
    static let taptionPresentSpeechCleanup = Notification.Name("taption.present_speech_cleanup")
}

/// Document generations a candidate list was found against. Any change makes
/// the list stale.
struct SpeechCleanupRevision: Equatable, Sendable {
    let subtitles: Int
    let speech: Int
    let timeline: Int
}

/// Immutable, frame-native input built by the app bridge.
struct SpeechCleanupInput: Equatable, Sendable {
    let cues: [SpeechCleanupCue]
    let speechRegions: [SpeechCleanupFrameRange]
    let totalFrames: Int
    let fps: Double
    let revision: SpeechCleanupRevision
}

enum SpeechCleanupUnavailableReason: Equatable, Sendable {
    case noMedia
    case speechDetectionMissing
    case hiddenClipsOrTransitions
}

enum SpeechCleanupSnapshotResult: Equatable, Sendable {
    case ready(SpeechCleanupInput)
    case unavailable(SpeechCleanupUnavailableReason)
}

enum SpeechCleanupApplyResult: Equatable, Sendable {
    case applied(removedFrames: Int)
    case refused
}

/// Cut candidates kept on the timeline after the popup closes (`FEAT-031`
/// "candidate stripes"). Drawn only while the timeline they were found on is
/// unchanged, so a stripe never lands on other frames.
struct SpeechCleanupTimelineMarks: Equatable, Sendable {
    let ranges: [SpeechCleanupFrameRange]
    let timelineRevision: Int
    let totalFrames: Int

    func visibleRanges(timelineRevision current: Int, totalFrames currentTotal: Int) -> [SpeechCleanupFrameRange] {
        guard current == timelineRevision, currentTotal == totalFrames else { return [] }
        return ranges
    }
}

enum SpeechCleanupPhase: Equatable, Sendable {
    case analyzing
    case ready
    case applying
    case applied(rangeCount: Int, removedFrames: Int)
    case failed
    case stale
}

struct SpeechCleanupState: Equatable, Sendable {
    let unavailable: SpeechCleanupUnavailableReason?
    let revision: SpeechCleanupRevision?
    let fps: Double
    let totalFrames: Int
    var candidates: [SpeechCleanupCandidate] = []
    var selectedIDs: Set<String> = []
    var phase: SpeechCleanupPhase

    init(unavailable reason: SpeechCleanupUnavailableReason) {
        unavailable = reason
        revision = nil
        fps = 0
        totalFrames = 0
        phase = .ready
    }

    init(input: SpeechCleanupInput, phase: SpeechCleanupPhase) {
        unavailable = nil
        revision = input.revision
        fps = input.fps
        totalFrames = input.totalFrames
        self.phase = phase
    }

    /// Selection changes only while a fresh, idle list is shown.
    var isSelectable: Bool { unavailable == nil && phase == .ready }

    var selectedCandidates: [SpeechCleanupCandidate] {
        candidates.filter { selectedIDs.contains($0.id) }
    }

    var selectedCutPlan: [SpeechCleanupFrameRange] {
        SpeechCleanupCandidateDetector.cutPlan(for: selectedCandidates)
    }

    var selectedCutFrameCount: Int {
        selectedCutPlan.reduce(0) { $0 + $1.length }
    }

    func seconds(_ frames: Int) -> Double {
        fps > 0 ? Double(frames) / fps : 0
    }
}
