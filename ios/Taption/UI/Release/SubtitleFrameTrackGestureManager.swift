import SwiftUI
import Combine

struct SubtitleFrameTrackGestureCallbacks {
    let onCancelSubtitleSelectionMove: () -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onRequestSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Void
    let onTouchSelectSubtitleSegment: (UUID) -> Void
    let onCancelSubtitleSelectionAction: () -> Void
    let onUserNavigationStarted: () -> Void
}

struct SelectionMovePreviewCacheKey: Equatable {
    let dragKey: String
    let selectionID: UUID
    let anchorSegmentID: UUID
    let selectedSegmentIDs: [UUID]
    let targetSegmentID: UUID?
    let direction: SubtitleSegmentSelectionActionState.Direction?
    let selectionStartFrame: Int
    let selectionEndFrame: Int
    let smoothedTargetStartFrame: Int
    let fpsMilliframe: Int
    let totalFrames: Int
    let enableMagnetSnapping: Bool
    let magnetSnappingStrengthStep: Int
}

struct SelectionMovePreviewCache: Equatable {
    let key: SelectionMovePreviewCacheKey
    let requestedMovedFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    let requestedSnapFeedback: SubtitleBoundarySnapFeedback?
    let effectiveTargetStartFrame: Int
    let movedFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    let activeSnapFeedback: SubtitleBoundarySnapFeedback?
    let insertionCursorFrame: Int
    let insertionCursorRange: SubtitleBoundaryFrameRange
}

@MainActor
final class SubtitleFrameTrackGestureManager: ObservableObject {
    // Callbacks
    var callbacks: SubtitleFrameTrackGestureCallbacks?

    // Boundary Drag
    @Published var activeBoundaryDragKey: String?
    @Published var activeBoundaryMergePreview: SubtitleSegmentMergeProposal?
    @Published var activeBoundarySnapFeedback: SubtitleBoundarySnapFeedback?
    @Published var boundaryDragFrameSmoother = SubtitleDragFrameSmoother()
    @Published var boundaryDragOriginalSubtitles: [SubtitleSegment]?
    var boundaryDragContext: SubtitleBoundaryDragContext?
    @Published var boundaryDragPreviewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    @Published var activeBoundaryDragFrame: Int?
    @Published var boundaryMergePauseSignature: String?
    @Published var boundaryMergePauseFrame: Int?
    @Published var boundaryMergePauseUntil: Date?
    var lastBoundaryDragDiagnosticSignature: String?

    // Segment Move
    @Published var activeSegmentMoveDragKey: String?
    @Published var segmentMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @Published var segmentMoveOriginalSubtitles: [SubtitleSegment]?
    var segmentMoveContext: SubtitleBoundaryDragContext?
    @Published var segmentMoveInsertionCursorFrame: Int?
    @Published var segmentMoveInsertionCursorRange: SubtitleBoundaryFrameRange?
    @Published var segmentMovePauseLock = SubtitleMagneticPauseLock()
    @Published var segmentMoveSuppressesGapCandidateAttachment = false
    var lastSegmentMoveResolution: (
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        enableMagnetSnapping: Bool,
        magnetSnappingStrengthStep: Int,
        resolution: SubtitleSegmentMoveResolution
    )?
    var lastSegmentMoveDiagnosticSignature: String?

    // Selection Move
    @Published var activeSelectionMoveDragKey: String?
    @Published var selectionMoveFrameSmoother = SubtitleDragFrameSmoother.wholeSegmentMove()
    @Published var selectionMoveOriginalSubtitles: [SubtitleSegment]?
    var selectionMoveContext: SubtitleBoundaryDragContext?
    var lastSelectionMoveDiagnosticSignature: String?
    var selectionMovePreviewCache: SelectionMovePreviewCache?

    // Long Press & Drag Selection
    @Published var activeSegmentLongPressSelectionAction: SubtitleSegmentSelectionActionState?
    @Published var activeSegmentDragSelectionAction: SubtitleSegmentSelectionActionState?
    @Published var dragSelectionAnchorSegmentID: UUID?
    @Published var dragSelectionLastTargetFrame: Int?
    @Published var isDragSelectionActive = false
    
    // Drag Preview Clock
    let dragPreviewClock = TimelineDragPreviewClock()

    // Selection Resolution context
    @Published var cachedSelectionResolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext?
    @Published var cachedSelectionResolutionSignature: TimelineSubtitleSegmentTouchSelectionPolicy.ResolutionInvalidationSignature?
    @Published var cachedSelectionResolutionRefreshToken: TimelineSubtitleSegmentTouchSelectionPolicy.ResolutionRefreshToken?

    init() {}

    deinit {
        let clock = dragPreviewClock
        DispatchQueue.main.async {
            clock.stop()
        }
    }

    func configureCallbacks(_ callbacks: SubtitleFrameTrackGestureCallbacks) {
        self.callbacks = callbacks
    }

    func configureDragPreviewClock() {
        dragPreviewClock.configure(
            displayFPS: PlaybackRefreshClock.supportedDisplayFPS(),
            onBoundaryFrameRanges: { [weak self] ranges in
                self?.applyBoundaryPreviewFrameRanges(ranges)
            }
        )
    }

    func stopDragPreviewClock() {
        dragPreviewClock.stop()
    }

    func dragSegmentID(from key: String?) -> UUID? {
        guard let key, key.count >= 36 else { return nil }
        return UUID(uuidString: String(key.prefix(36)))
    }

    func pinnedSegmentIDs(activeSubtitleID: UUID?, selectedSubtitleID: UUID?, editingSubtitleID: UUID?, subtitleSelectionMoveState: SubtitleSegmentSelectionActionState?) -> Set<UUID> {
        var ids = Set([activeSubtitleID, selectedSubtitleID, editingSubtitleID].compactMap { $0 })
        if let id = dragSegmentID(from: activeBoundaryDragKey) {
            ids.insert(id)
        }
        if let id = dragSegmentID(from: activeSegmentMoveDragKey) {
            ids.insert(id)
        }
        if let id = dragSegmentID(from: activeSelectionMoveDragKey) {
            ids.insert(id)
        }
        if let subtitleSelectionMoveState {
            ids.formUnion(subtitleSelectionMoveState.selectedSegmentIDs)
        }
        return ids
    }

    func isSegmentMovingAsWhole(_ segmentID: UUID) -> Bool {
        if dragSegmentID(from: activeSegmentMoveDragKey) == segmentID {
            return true
        }
        if dragSegmentID(from: activeSelectionMoveDragKey) == segmentID {
            return true
        }
        if let selection = activeSegmentLongPressSelectionAction, selection.anchorSegmentID == segmentID {
            return true
        }
        if let boundaryDragKey = activeBoundaryDragKey {
            let matchesSegment = boundaryDragKey.hasPrefix(segmentID.uuidString)
            let isMoveBehavior = boundaryDragKey.hasSuffix("singleEdgeMove")
            if matchesSegment && isMoveBehavior {
                return true
            }
        }
        return false
    }

    func applyBoundaryPreviewFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard ranges != boundaryDragPreviewFrameRanges else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            self.boundaryDragPreviewFrameRanges = ranges
        }
    }

    func applySegmentMoveInsertionCursorFrame(_ frame: Int?) {
        guard frame != segmentMoveInsertionCursorFrame else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            self.segmentMoveInsertionCursorFrame = frame
        }
    }

    func applySegmentMoveInsertionCursorRange(_ range: SubtitleBoundaryFrameRange?) {
        guard range != segmentMoveInsertionCursorRange else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            self.segmentMoveInsertionCursorRange = range
        }
    }

    func applyBoundarySnapFeedback(_ feedback: SubtitleBoundarySnapFeedback?) {
        guard feedback != activeBoundarySnapFeedback else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            self.activeBoundarySnapFeedback = feedback
        }
    }

    func isPlayheadSnapFeedback(
        _ feedback: SubtitleBoundarySnapFeedback?,
        segmentID: UUID,
        edge: SubtitleBoundaryEdge
    ) -> Bool {
        guard let feedback else { return false }
        return feedback.segmentID == segmentID
            && feedback.edge == edge
            && feedback.candidateKind == "playhead"
    }

    func forcedBoundarySnapFeedback(
        in blocks: [SegmentTimelineBlock],
        totalFrames: Int
    ) -> SubtitleBoundarySnapFeedback? {
        guard ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_SNAP_FEEDBACK"] == "1",
              let block = blocks.first(where: { !$0.segment.isGap }) else {
            return nil
        }
        let candidateKind = ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_SNAP_FEEDBACK_KIND"]
            .flatMap { $0.isEmpty ? nil : $0 }
            ?? "snapshot"
        return SubtitleBoundarySnapFeedback(
            segmentID: block.segment.id,
            edge: .end,
            behavior: .singleEdge,
            snapFrame: FrameClockSync.clampedFrame(block.endFrame, totalFrames: max(totalFrames, 1)),
            candidateKind: candidateKind
        )
    }

    func refreshSelectionResolutionContext(subtitles: [SubtitleSegment], videoState: VideoPresentationState, force: Bool = false) {
        let refreshToken = TimelineSubtitleSegmentTouchSelectionPolicy.resolutionRefreshToken(
            for: subtitles,
            fps: videoState.normalizedFPS
        )
        guard force || refreshToken != cachedSelectionResolutionRefreshToken else { return }
        cachedSelectionResolutionRefreshToken = refreshToken

        let prepared = TimelineSubtitleSegmentTouchSelectionPolicy.prepareSelectionResolution(
            for: subtitles,
            fps: videoState.normalizedFPS
        )
        cachedSelectionResolutionSignature = prepared.signature
        cachedSelectionResolutionContext = prepared.context
    }

    func updateSegmentDragSelection(_ selection: SubtitleSegmentSelectionActionState?, animated: Bool) {
        guard activeSegmentDragSelectionAction != selection else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = !animated
        withTransaction(transaction) {
            activeSegmentDragSelectionAction = selection
        }
    }

    func clearTrackSegmentSelectionDrag() {
        guard activeSegmentDragSelectionAction != nil
            || dragSelectionAnchorSegmentID != nil
            || dragSelectionLastTargetFrame != nil
            || isDragSelectionActive else {
            return
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentDragSelectionAction = nil
            dragSelectionAnchorSegmentID = nil
            dragSelectionLastTargetFrame = nil
            isDragSelectionActive = false
        }
    }
}
