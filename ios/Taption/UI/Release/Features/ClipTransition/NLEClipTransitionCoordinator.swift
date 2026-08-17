import Foundation
import TaptionCoreEngine

/// Feature-owned state for clip-transition editing. `ContentViewModel` remains
/// the MainActor bridge for playback, document mutation, Undo and persistence;
/// this value owns every draft/session/preview lifetime.
struct NLEClipTransitionCoordinator {
    var revision = 0
    var subtitleAdjustmentByPair:
        [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment] = [:]
    var projectionSnapshot: NLEClipTransitionProjectionSnapshot?
    var editPresentation: ClipTransitionEditPresentation?
    var editSession: ClipTransitionEditSession?
    var resizeSession: ClipTransitionEditSession?
    var resizePair: NLEClipTransitionPair?
    var previewTransitions: [NLEClipTransition]?
    var previewLoopRange: ClosedRange<TimeInterval>?
    var resizePreviewTimelineCache: ContentViewModel.TimelineCache?
    var resizePreviewTransitions: [NLEClipTransition]?

    mutating func advanceRevision() {
        revision = revision == Int.max ? 1 : revision + 1
    }

    mutating func clearDrafts() {
        editPresentation = nil
        editSession = nil
        resizeSession = nil
        resizePair = nil
        previewTransitions = nil
        previewLoopRange = nil
        resizePreviewTimelineCache = nil
        resizePreviewTransitions = nil
    }

    mutating func beginEdit(
        session: ClipTransitionEditSession,
        presentation: ClipTransitionEditPresentation
    ) {
        editSession = session
        editPresentation = presentation
        previewTransitions = nil
        previewLoopRange = nil
    }

    mutating func clearEdit() {
        editPresentation = nil
        editSession = nil
        previewTransitions = nil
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
        nleClipTransitionCoordinator.revision
    }

    var nleClipTransitionSubtitleAdjustmentByPair:
        [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment] {
        get { nleClipTransitionCoordinator.subtitleAdjustmentByPair }
        set {
            var coordinator = nleClipTransitionCoordinator
            coordinator.subtitleAdjustmentByPair = newValue
            nleClipTransitionCoordinator = coordinator
        }
    }

    var nleClipTransitionProjectionSnapshot:
        NLEClipTransitionProjectionSnapshot? {
        nleClipTransitionCoordinator.projectionSnapshot
    }

    var nleClipTransitionEditPresentation: ClipTransitionEditPresentation? {
        get { nleClipTransitionCoordinator.editPresentation }
        set {
            var coordinator = nleClipTransitionCoordinator
            coordinator.editPresentation = newValue
            nleClipTransitionCoordinator = coordinator
        }
    }

    var nleClipTransitionEditSession: ClipTransitionEditSession? {
        get { nleClipTransitionCoordinator.editSession }
        set {
            var coordinator = nleClipTransitionCoordinator
            coordinator.editSession = newValue
            nleClipTransitionCoordinator = coordinator
        }
    }

    var nleClipTransitionResizeSession: ClipTransitionEditSession? {
        get { nleClipTransitionCoordinator.resizeSession }
        set {
            var coordinator = nleClipTransitionCoordinator
            coordinator.resizeSession = newValue
            nleClipTransitionCoordinator = coordinator
        }
    }

    var nleClipTransitionResizePair: NLEClipTransitionPair? {
        get { nleClipTransitionCoordinator.resizePair }
        set {
            var coordinator = nleClipTransitionCoordinator
            coordinator.resizePair = newValue
            nleClipTransitionCoordinator = coordinator
        }
    }

    var nleClipTransitionPreviewTransitions: [NLEClipTransition]? {
        get { nleClipTransitionCoordinator.previewTransitions }
        set {
            var coordinator = nleClipTransitionCoordinator
            coordinator.previewTransitions = newValue
            nleClipTransitionCoordinator = coordinator
        }
    }

    var nleClipTransitionPreviewLoopRange: ClosedRange<TimeInterval>? {
        get { nleClipTransitionCoordinator.previewLoopRange }
        set {
            var coordinator = nleClipTransitionCoordinator
            coordinator.previewLoopRange = newValue
            nleClipTransitionCoordinator = coordinator
        }
    }

    var nleClipTransitionResizePreviewTimelineCache: TimelineCache? {
        get { nleClipTransitionCoordinator.resizePreviewTimelineCache }
        set {
            var coordinator = nleClipTransitionCoordinator
            coordinator.resizePreviewTimelineCache = newValue
            nleClipTransitionCoordinator = coordinator
        }
    }

    var nleClipTransitionResizePreviewTransitions: [NLEClipTransition]? {
        get { nleClipTransitionCoordinator.resizePreviewTransitions }
        set {
            var coordinator = nleClipTransitionCoordinator
            coordinator.resizePreviewTransitions = newValue
            nleClipTransitionCoordinator = coordinator
        }
    }
}
