import Foundation
import Combine
import AVFoundation
import Photos
import QuartzCore

nonisolated enum ActiveSubtitleVisualTransactionSource: Equatable, Sendable {
    case playback
    case timelineTrackpad
    case globalCanvas

    var isTimelineScrub: Bool {
        self != .playback
    }
}

struct PlaybackActiveSubtitleVisualTransaction {
    let publishedUptime = ProcessInfo.processInfo.systemUptime
    let currentFrame: Int
    let sourceName: String
    let presentationSource: ActiveSubtitleVisualTransactionSource
    let isFinal: Bool
    let previousSubtitleID: UUID?
    let activeSubtitleID: UUID?
    let activeSubtitleText: String
    let activeSubtitleSegment: SubtitleSegment?
    /// PLB928R249: set when edit-session playback deferred the root selection
    /// publish; `editingFollowSelectionID` is the live selection target the
    /// editor mirrors in place of a `selectedSubtitleID` change.
    var carriesEditingFollowSelection = false
    var editingFollowSelectionID: UUID? = nil
    /// The edit-cursor row this same sync released to nil; the editor skips
    /// that release in its selection observer because the bus already
    /// carried the live target.
    var editingFollowReleasedSelectionID: UUID? = nil
}

/// Remembers the edit-follow target the editor last mirrored from the bus so
/// the playback-stop commit of that same ID is not handled a second time as
/// a fresh paused selection change.
@MainActor
final class PlaybackEditingFollowSelectionMirror {
    var lastMirroredID: UUID?
    var releasedSelectionID: UUID?
    /// Set once this playback run has published the edit session's playback
    /// visual selection (keyboard retained); later boundaries only record
    /// `deferredSessionSelectionID` so the edit session is not republished
    /// per boundary. The deferred target is applied once when playback stops.
    var hasAppliedPlaybackSessionSelection = false
    var deferredSessionSelectionID: UUID?
}

enum PlaybackActiveSubtitleVisualTransactionBus {
    static let publisher = PassthroughSubject<PlaybackActiveSubtitleVisualTransaction, Never>()

    @MainActor
    static func publish(_ transaction: PlaybackActiveSubtitleVisualTransaction) {
        publisher.send(transaction)
    }
}

#if DEBUG
/// Physical-device A/B seam for isolating a slow visual-transaction subscriber.
/// The default is `none`; release builds cannot suppress any shipped surface.
nonisolated enum ActiveSubtitleVisualTransactionDebugPolicy {
    nonisolated enum Surface: String {
        case none
        case subtitleEditor = "subtitle_editor"
        case subtitleFrameTrack = "subtitle_frame_track"
        case videoOverlay = "video_overlay"
        case playhead
        case all
    }

    private static let skippedSurface = Surface(
        rawValue: ProcessInfo.processInfo.environment[
            "TAPTION_DEBUG_SCRUB_BUS_SKIP_SURFACE"
        ] ?? ""
    ) ?? .none

    static func skips(_ surface: Surface, transaction: PlaybackActiveSubtitleVisualTransaction) -> Bool {
        guard transaction.presentationSource.isTimelineScrub else { return false }
        return skippedSurface == .all || skippedSurface == surface
    }
}
#endif

/// Which edge of the selected NLE clip a `<<` / `>>` transport press targets
/// while the timeline is in clip edit mode.
nonisolated enum NLEClipTransportJumpEdge: String, Sendable {
    case start
    case end
}
