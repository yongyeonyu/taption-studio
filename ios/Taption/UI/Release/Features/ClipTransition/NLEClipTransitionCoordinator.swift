import Foundation
import TaptionCoreEngine

/// Owns the clip-transition state machine, projections and preview task outside
/// `ContentViewModel`. The model composes this owner and remains responsible
/// only for document mutation, Undo, playback and persistence bridges.
@MainActor
final class NLEClipTransitionFeatureOwner {
    var coordinator = NLEClipTransitionCoordinator()

    deinit {
        coordinator.previewRebuildTask?.cancel()
    }
}

/// Feature-owned state for clip-transition editing. `ContentViewModel` remains
/// the MainActor bridge for playback, document mutation, Undo and persistence;
/// this value owns every draft/session/preview lifetime.
struct NLEClipTransitionCoordinator {
    var revision = 0
    var subtitleAdjustmentByPair:
        [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment] = [:]
    var detailsByPair:
        [NLEClipTransitionPair: NLEClipTransitionDetails] = [:]
    var projectionSnapshot: NLEClipTransitionProjectionSnapshot?
    var editPresentation: ClipTransitionEditPresentation?
    var editSession: ClipTransitionEditSession?
    var resizeSession: ClipTransitionEditSession?
    var resizePair: NLEClipTransitionPair?
    var previewTransitions: [NLEClipTransition]?
    var previewDetailsByPair:
        [NLEClipTransitionPair: NLEClipTransitionDetails]?
    var previewLoopRange: ClosedRange<TimeInterval>?
    var previewRebuildTask: Task<Void, Never>?
    var resizePreviewTimelineCache: ContentViewModel.TimelineCache?
    var resizePreviewTransitions: [NLEClipTransition]?

    mutating func advanceRevision() {
        revision = revision == Int.max ? 1 : revision + 1
    }

    mutating func clearDrafts() {
        previewRebuildTask?.cancel()
        previewRebuildTask = nil
        editPresentation = nil
        editSession = nil
        resizeSession = nil
        resizePair = nil
        previewTransitions = nil
        previewDetailsByPair = nil
        previewLoopRange = nil
        resizePreviewTimelineCache = nil
        resizePreviewTransitions = nil
    }

    mutating func beginEdit(
        session: ClipTransitionEditSession,
        presentation: ClipTransitionEditPresentation
    ) {
        previewRebuildTask?.cancel()
        previewRebuildTask = nil
        editSession = session
        editPresentation = presentation
        previewTransitions = nil
        previewDetailsByPair = nil
        previewLoopRange = nil
    }

    mutating func clearEdit() {
        previewRebuildTask?.cancel()
        previewRebuildTask = nil
        editPresentation = nil
        editSession = nil
        previewTransitions = nil
        previewDetailsByPair = nil
        previewLoopRange = nil
    }
}

struct ClipTransitionEditSession: Equatable, Sendable {
    let id: UUID
    let beforeTimeline: NLETimelineEditSnapshot
    let beforeSubtitles: [SubtitleSegment]
    let originalPlayheadFrame: Int

    init(
        id: UUID = UUID(),
        beforeTimeline: NLETimelineEditSnapshot,
        beforeSubtitles: [SubtitleSegment],
        originalPlayheadFrame: Int
    ) {
        self.id = id
        self.beforeTimeline = beforeTimeline
        self.beforeSubtitles = beforeSubtitles
        self.originalPlayheadFrame = originalPlayheadFrame
    }
}

extension ContentViewModel {
    var nleClipTransitionsRevision: Int {
        nleClipTransitionFeatureOwner.coordinator.revision
    }

    var nleClipTransitionSubtitleAdjustmentByPair:
        [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment] {
        get { nleClipTransitionFeatureOwner.coordinator.subtitleAdjustmentByPair }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.subtitleAdjustmentByPair = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }

    var nleClipTransitionDetailsByPair:
        [NLEClipTransitionPair: NLEClipTransitionDetails] {
        get { nleClipTransitionFeatureOwner.coordinator.detailsByPair }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            guard coordinator.detailsByPair != newValue else { return }
            coordinator.detailsByPair = newValue
            coordinator.advanceRevision()
            coordinator.projectionSnapshot =
                NLEClipTransitionProjectionSnapshotResolver.resolve(
                    clips: nleTimelineClips,
                    transitions: nleClipTransitions,
                    detailsByPair: newValue,
                    topologyRevision: nleTimelineClipsRevision,
                    transitionRevision: coordinator.revision,
                    cached: coordinator.projectionSnapshot
                )
            nleClipTransitionFeatureOwner.coordinator = coordinator
            nleTimelineTotalFramesCache = max(
                coordinator.projectionSnapshot?.projection.totalFrames ?? 0,
                timelineFillerState.totalFrames
            )
            invalidateTimelineCachesForClipTransitionDetailsChange()
        }
    }

    var nleClipTransitionDetails: [NLEClipTransitionDetails] {
        nleClipTransitionDetailsByPair.values.sorted {
            if $0.pair.leftClipID != $1.pair.leftClipID {
                return $0.pair.leftClipID < $1.pair.leftClipID
            }
            return $0.pair.rightClipID < $1.pair.rightClipID
        }
    }

    var nleClipTransitionProjectionSnapshot:
        NLEClipTransitionProjectionSnapshot? {
        nleClipTransitionFeatureOwner.coordinator.projectionSnapshot
    }

    var nleClipTransitionEditPresentation: ClipTransitionEditPresentation? {
        get { nleClipTransitionFeatureOwner.coordinator.editPresentation }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.editPresentation = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }

    var nleClipTransitionEditSession: ClipTransitionEditSession? {
        get { nleClipTransitionFeatureOwner.coordinator.editSession }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.editSession = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }

    var nleClipTransitionResizeSession: ClipTransitionEditSession? {
        get { nleClipTransitionFeatureOwner.coordinator.resizeSession }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.resizeSession = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }

    var nleClipTransitionResizePair: NLEClipTransitionPair? {
        get { nleClipTransitionFeatureOwner.coordinator.resizePair }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.resizePair = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }

    var nleClipTransitionPreviewTransitions: [NLEClipTransition]? {
        get { nleClipTransitionFeatureOwner.coordinator.previewTransitions }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.previewTransitions = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }

    var nleClipTransitionPreviewDetailsByPair:
        [NLEClipTransitionPair: NLEClipTransitionDetails]? {
        get { nleClipTransitionFeatureOwner.coordinator.previewDetailsByPair }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.previewDetailsByPair = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }

    var nleClipTransitionPreviewLoopRange: ClosedRange<TimeInterval>? {
        get { nleClipTransitionFeatureOwner.coordinator.previewLoopRange }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.previewLoopRange = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }

    var nleClipTransitionResizePreviewTimelineCache: TimelineCache? {
        get { nleClipTransitionFeatureOwner.coordinator.resizePreviewTimelineCache }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.resizePreviewTimelineCache = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }

    var nleClipTransitionResizePreviewTransitions: [NLEClipTransition]? {
        get { nleClipTransitionFeatureOwner.coordinator.resizePreviewTransitions }
        set {
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.resizePreviewTransitions = newValue
            nleClipTransitionFeatureOwner.coordinator = coordinator
        }
    }
}
