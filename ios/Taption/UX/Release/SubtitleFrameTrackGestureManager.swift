import SwiftUI
import Combine
import QuartzCore

enum SubtitleTransportMoveDirection: Hashable, Sendable {
    case previous
    case next
}

struct SubtitleFrameTrackGestureCallbacks {
    let onCancelSubtitleSelectionMove: () -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onRequestSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onApplySubtitleSegmentUXCommitPlan:
        (SubtitleSegmentUXCommitPlan, SubtitleBoundaryEdge) -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Int?
    let onCancelSubtitleSegmentMove: (UUID) -> Void
    let onTouchSelectSubtitleSegment: (UUID) -> Void
    let onCancelSubtitleSelectionAction: () -> Void
    let onUserNavigationStarted: () -> Void
    let onScrubToFrame: (Int, Bool) -> Void
    let onCommitSubtitleMoveToFrame: (Int) -> Void
}

struct SubtitleBoundaryDragAdjustmentSummary {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let behavior: SubtitleBoundaryDragBehavior
    let sourceCount: Int
    let sourceRealCount: Int
    let sourceGapCount: Int
    let fps: Double
    let totalFrames: Int
    var enableMagnetSnapping: Bool
    var updateCount = 0
    var adjustedFrameRangesCount = 0
    var adjustedFrameRangesTotalMS: Double = 0
    var adjustedFrameRangesMaxMS: Double = 0
    var adjustedRowsCount = 0
    var adjustedRowsTotalMS: Double = 0
    var adjustedRowsMaxMS: Double = 0
    var frameRangesByIDCount = 0
    var frameRangesByIDTotalMS: Double = 0
    var baseBoundaryFieldsCount = 0
    var baseBoundaryFieldsTotalMS: Double = 0
    var singleGapAttachmentLookupCount = 0
    var singleGapAttachmentLookupMS: Double = 0
    var wholeSegmentCursorLookupCount = 0
    var wholeSegmentCursorLookupMS: Double = 0
    var snapCandidateCacheBuildCount = 0
    var snapCandidateCacheReuseCount = 0
    var snapCandidateCacheCandidateCount = 0
    var snapCandidateCacheCutCandidateCount = 0
    var previewFrameRangesChangedCount = 0
    var dragPreviewScheduleCount = 0
    var dragPreviewScheduledRangeCountMax = 0

    init(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        source: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        enableMagnetSnapping: Bool
    ) {
        self.segmentID = segmentID
        self.edge = edge
        self.behavior = behavior
        self.sourceCount = source.count
        self.sourceRealCount = source.filter { !$0.isGap }.count
        self.sourceGapCount = source.filter(\.isGap).count
        self.fps = fps
        self.totalFrames = totalFrames
        self.enableMagnetSnapping = enableMagnetSnapping
    }

    mutating func recordUpdate(enableMagnetSnapping: Bool) {
        self.enableMagnetSnapping = enableMagnetSnapping
        updateCount += 1
    }

    mutating func recordAdjustedFrameRanges(elapsedMS: Double) {
        adjustedFrameRangesCount += 1
        adjustedFrameRangesTotalMS += elapsedMS
        adjustedFrameRangesMaxMS = max(adjustedFrameRangesMaxMS, elapsedMS)
    }

    mutating func recordAdjustedRows(elapsedMS: Double) {
        adjustedRowsCount += 1
        adjustedRowsTotalMS += elapsedMS
        adjustedRowsMaxMS = max(adjustedRowsMaxMS, elapsedMS)
    }

    mutating func recordFrameRangesByID(elapsedMS: Double) {
        frameRangesByIDCount += 1
        frameRangesByIDTotalMS += elapsedMS
    }

    mutating func recordBaseBoundaryFields(elapsedMS: Double) {
        baseBoundaryFieldsCount += 1
        baseBoundaryFieldsTotalMS += elapsedMS
    }

    mutating func recordSingleGapAttachmentLookup(elapsedMS: Double) {
        singleGapAttachmentLookupCount += 1
        singleGapAttachmentLookupMS += elapsedMS
    }

    mutating func recordWholeSegmentCursorLookup(elapsedMS: Double) {
        wholeSegmentCursorLookupCount += 1
        wholeSegmentCursorLookupMS += elapsedMS
    }

    mutating func recordSnapCandidateCacheBuilt(candidateCount: Int, cutCandidateCount: Int) {
        snapCandidateCacheBuildCount += 1
        snapCandidateCacheCandidateCount = candidateCount
        snapCandidateCacheCutCandidateCount = cutCandidateCount
    }

    mutating func recordSnapCandidateCacheReused(candidateCount: Int, cutCandidateCount: Int) {
        snapCandidateCacheReuseCount += 1
        snapCandidateCacheCandidateCount = candidateCount
        snapCandidateCacheCutCandidateCount = cutCandidateCount
    }

    mutating func recordPreviewFrameRangesChanged() {
        previewFrameRangesChangedCount += 1
    }

    mutating func recordDragPreviewSchedule(rangeCount: Int) {
        dragPreviewScheduleCount += 1
        dragPreviewScheduledRangeCountMax = max(dragPreviewScheduledRangeCountMax, rangeCount)
    }

    func fields(status: String) -> [String: AutomationLogValue] {
        [
            "segment_id": .string(segmentID.uuidString),
            "edge": .string(edge.rawValue),
            "behavior": .string(behavior.rawValue),
            "source_count": .int(sourceCount),
            "source_real_count": .int(sourceRealCount),
            "source_gap_count": .int(sourceGapCount),
            "fps": .double(fps),
            "total_frames": .int(totalFrames),
            "enable_magnet_snapping": .bool(enableMagnetSnapping),
            "boundary_drag_update_count": .int(updateCount),
            "adjusted_frame_ranges_count": .int(adjustedFrameRangesCount),
            "adjusted_frame_ranges_total_ms": .double(adjustedFrameRangesTotalMS),
            "adjusted_frame_ranges_max_ms": .double(adjustedFrameRangesMaxMS),
            "adjusted_rows_count": .int(adjustedRowsCount),
            "adjusted_rows_total_ms": .double(adjustedRowsTotalMS),
            "adjusted_rows_max_ms": .double(adjustedRowsMaxMS),
            "frame_ranges_by_id_count": .int(frameRangesByIDCount),
            "frame_ranges_by_id_total_ms": .double(frameRangesByIDTotalMS),
            "base_boundary_fields_count": .int(baseBoundaryFieldsCount),
            "base_boundary_fields_total_ms": .double(baseBoundaryFieldsTotalMS),
            "single_gap_attachment_lookup_count": .int(singleGapAttachmentLookupCount),
            "single_gap_attachment_lookup_ms": .double(singleGapAttachmentLookupMS),
            "whole_segment_cursor_lookup_count": .int(wholeSegmentCursorLookupCount),
            "whole_segment_cursor_lookup_ms": .double(wholeSegmentCursorLookupMS),
            "snap_candidate_cache_build_count": .int(snapCandidateCacheBuildCount),
            "snap_candidate_cache_reuse_count": .int(snapCandidateCacheReuseCount),
            "snap_candidate_cache_candidate_count": .int(snapCandidateCacheCandidateCount),
            "snap_candidate_cache_cut_candidate_count": .int(snapCandidateCacheCutCandidateCount),
            "snap_candidate_cache_owner": .string("boundary_drag_session"),
            "preview_frame_ranges_changed_count": .int(previewFrameRangesChangedCount),
            "drag_preview_schedule_count": .int(dragPreviewScheduleCount),
            "drag_preview_scheduled_range_count_max": .int(dragPreviewScheduledRangeCountMax),
            "current_session_marker": .bool(true),
            "status": .string(status)
        ]
    }
}

#if DEBUG
struct SelectionMoveLatencyStageSnapshot {
    let preflightMilliseconds: [Double]
    let policyMilliseconds: [Double]
    let snapPauseMilliseconds: [Double]
    let cursorMilliseconds: [Double]
    let livePublishMilliseconds: [Double]
    let presentationStateMilliseconds: [Double]
    let diagnosticsMilliseconds: [Double]
    let totalMilliseconds: [Double]
}

/// Fixed-slot attribution for the physical E9 selection-move budget probe.
/// Launch gating and preallocated scalar arrays keep the probe observational;
/// it performs no logging, locking or dictionary construction per input tick.
struct SelectionMoveLatencyStageProbe {
    static let isEnabled: Bool = {
        let environment = ProcessInfo.processInfo.environment
        return environment["TAPTION_BETA_DEVICE_TEST"] == "1"
            && environment["TAPTION_BETA_DEVICE_TEST_PLAN"]
                == "interaction_performance"
    }()

    private var preflightMilliseconds: [Double] = []
    private var policyMilliseconds: [Double] = []
    private var snapPauseMilliseconds: [Double] = []
    private var cursorMilliseconds: [Double] = []
    private var livePublishMilliseconds: [Double] = []
    private var presentationStateMilliseconds: [Double] = []
    private var diagnosticsMilliseconds: [Double] = []
    private var totalMilliseconds: [Double] = []

    mutating func reset() {
        preflightMilliseconds.removeAll(keepingCapacity: true)
        policyMilliseconds.removeAll(keepingCapacity: true)
        snapPauseMilliseconds.removeAll(keepingCapacity: true)
        cursorMilliseconds.removeAll(keepingCapacity: true)
        livePublishMilliseconds.removeAll(keepingCapacity: true)
        presentationStateMilliseconds.removeAll(keepingCapacity: true)
        diagnosticsMilliseconds.removeAll(keepingCapacity: true)
        totalMilliseconds.removeAll(keepingCapacity: true)
        preflightMilliseconds.reserveCapacity(32)
        policyMilliseconds.reserveCapacity(32)
        snapPauseMilliseconds.reserveCapacity(32)
        cursorMilliseconds.reserveCapacity(32)
        livePublishMilliseconds.reserveCapacity(32)
        presentationStateMilliseconds.reserveCapacity(32)
        diagnosticsMilliseconds.reserveCapacity(32)
        totalMilliseconds.reserveCapacity(32)
    }

    @inline(__always)
    mutating func record(
        preflight: Double,
        policy: Double,
        snapPause: Double,
        cursor: Double,
        livePublish: Double,
        presentationState: Double,
        diagnostics: Double,
        total: Double
    ) {
        guard Self.isEnabled else { return }
        preflightMilliseconds.append(preflight)
        policyMilliseconds.append(policy)
        snapPauseMilliseconds.append(snapPause)
        cursorMilliseconds.append(cursor)
        livePublishMilliseconds.append(livePublish)
        presentationStateMilliseconds.append(presentationState)
        diagnosticsMilliseconds.append(diagnostics)
        totalMilliseconds.append(total)
    }

    var snapshot: SelectionMoveLatencyStageSnapshot {
        SelectionMoveLatencyStageSnapshot(
            preflightMilliseconds: preflightMilliseconds,
            policyMilliseconds: policyMilliseconds,
            snapPauseMilliseconds: snapPauseMilliseconds,
            cursorMilliseconds: cursorMilliseconds,
            livePublishMilliseconds: livePublishMilliseconds,
            presentationStateMilliseconds: presentationStateMilliseconds,
            diagnosticsMilliseconds: diagnosticsMilliseconds,
            totalMilliseconds: totalMilliseconds
        )
    }
}
#endif

@MainActor
final class SubtitleFrameTrackGestureManager: ObservableObject {
    // Callbacks
    var callbacks: SubtitleFrameTrackGestureCallbacks?
    weak var livePresentationCoordinator:
        SubtitleTimelineCommittedPresentationCoordinator?

    // Boundary Drag
    @Published var activeBoundaryDragKey: String?
    @Published var activeBoundaryMergePreview: SubtitleSegmentMergeProposal?
    @Published var activeBoundarySnapFeedback: SubtitleBoundarySnapFeedback?
    @Published var boundaryDragFrameSmoother = SubtitleDragFrameSmoother()
    @Published var boundaryDragOriginalSubtitles: [SubtitleSegment]?
    @Published var boundaryDragPreviewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    /// Every whole-segment move replacement, including crossed subtitles whose
    /// geometry remains canonical.  SwiftUI uses this only to suppress stale
    /// fallback pixels while the retained lane owns the black/red/white body.
    @Published private(set) var liveWholeSegmentMoveReplacementSegmentIDs:
        Set<UUID> = []

    /// The replacement set is owned by this manager.  Gesture extensions use
    /// this narrow reset path instead of exposing the published setter.
    func clearLiveWholeSegmentMoveReplacementSegmentIDs() {
        liveWholeSegmentMoveReplacementSegmentIDs = []
    }
    @Published var activeBoundaryDragFrame: Int?
    @Published var boundaryMergePauseSignature: String?
    @Published var boundaryMergePauseFrame: Int?
    @Published var boundaryMergePauseUntil: Date?
    var boundaryDragContext: SubtitleBoundaryDragContext?
    var boundaryDragRealRowsContext: SubtitleBoundaryDragContext?
    var boundaryDragSnapCandidateCache: SubtitleBoundarySnapCandidateCache?
    var lastBoundaryDragDiagnosticSignature: String?
    var boundaryDragAdjustmentSummary: SubtitleBoundaryDragAdjustmentSummary?
    /// Span of raw handle target frames this drag session actually previewed,
    /// plus the last one. A release frame outside that span (build 663
    /// coordinate-space fault) fails closed to the last previewed frame instead
    /// of committing a destination the user never saw.
    var boundaryDragRawTargetFrameSpan: ClosedRange<Int>?
    var lastBoundaryDragRawTargetFrame: Int?
    var boundaryCommitPreviewAwaitingModel = false
    var lastPublishedLiveVisualKind:
        SubtitleTimelineLivePresentationPacket.VisualKind = .none
    var lastPublishedLiveBoundaryEdge: SubtitleTimelineLiveBoundaryEdge?
    var lastPublishedLiveSelectedSegmentID: UUID?
    var lastPublishedLiveMovingSegmentID: UUID?
    var lastPublishedLiveMergePreviewSegmentIDs: Set<UUID> = []
    var lastPublishedSourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange] = [:]
    var lastPublishedOverwriteBoundaryFrames: [Int] = []
    var lastPublishedSharpSegmentIDs: Set<UUID> = []
    var lastPublishedDimmedSegmentIDs: Set<UUID> = []
    var subtitleSegmentUXController = SubtitleSegmentUXController()
    var activeOverwriteSweepResolution: SubtitleOverwriteSweepResolution?

    // Segment Move
    @Published var activeSegmentMoveDragKey: String?
    @Published var segmentMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @Published var segmentMoveOriginalSubtitles: [SubtitleSegment]?
    @Published var segmentMoveInsertionCursorFrame: Int?
    @Published var segmentMoveInsertionCursorRange: SubtitleBoundaryFrameRange?
    @Published var segmentMovePauseLock = SubtitleMagneticPauseLock()
    @Published var segmentMoveSuppressesGapCandidateAttachment = false
    var lastSegmentMoveResolution: SubtitleSegmentMoveResolutionCache?
    /// Diagnostics-only session state. The revision is the durable correlation
    /// key; these sets record what the resolver claimed before the packet was
    /// delivered to retained and SwiftUI fallback surfaces.
    var wholeSegmentMoveObservedAffectedSegmentIDs: Set<UUID> = []
    var wholeSegmentMovePresentationPublishCount = 0
    var lastWholeSegmentMoveLiveGeneration: UInt64?
    var lastSegmentMoveInputDiagnostic: SubtitleSegmentMoveInputDiagnostic?
    var lastWholeSegmentMovePresentationDiagnosticIDs: Set<UUID> = []
    var lastWholeSegmentMovePresentationCheapAnomaly = false
    var segmentMoveContext: SubtitleBoundaryDragContext?
    var segmentMoveBoundaryIndex: SubtitleSegmentMoveBoundaryIndex?
    /// Prepared once at gesture begin. Preview samples must not scan the full
    /// subtitle document merely to omit non-rendered silence rows.
    var segmentMoveVisibleSegmentIDs: Set<UUID> = []
    /// Monotonic identity for the immutable source/context captured at gesture
    /// begin. A cached preview from an older session is never release authority.
    var segmentMoveSourceSessionRevision: UInt64 = 0
    var segmentMoveTargetStartFrameSpan: ClosedRange<Int>?
    var lastSegmentMoveTargetStartFrame: Int?
    var hasAcceptedSegmentMovePreviewSample = false
    /// Edge auto-scroll moves the viewport while the finger stays at the edge.
    /// Keep that consumed distance in frame space and add it to every later
    /// gesture sample, so the preview cannot snap back to the raw touch delta.
    var wholeSegmentMoveAutoScrollFrameDelta = 0
    /// Content-space distance consumed by the edge-scroll clock since gesture
    /// begin. Fixed-center navigation can advance before SwiftUI refreshes the
    /// gesture closure's layout snapshot, so frame compensation is derived
    /// from the part of this distance that the latest finger sample has not
    /// reflected yet.
    var wholeSegmentMoveAutoScrollContentOffsetDelta: CGFloat = 0
    var latestSegmentMoveGestureTargetStartFrame: Int?
    @Published var activeSegmentMoveDragScreenX: CGFloat?
    var segmentMoveInitialDragScreenX: CGFloat?
    var segmentMoveHasPhysicalHorizontalMovement = false
    var segmentMoveGrabOffsetFrames: Int?
    var segmentMoveFingerContentWidth: CGFloat?
    var segmentMoveInitialContentOffsetX: CGFloat?
    var segmentMoveLatestFingerContentOffsetX: CGFloat?
    var segmentMoveUsesFingerAnchoredGeometry = false
    var segmentMovePinsMidpointToPlayhead = false
    var segmentMovePinnedOriginalPlayheadFrame: Int?
    var subtitleMoveModeSegmentID: UUID?
    var subtitleMoveModeRealSegmentIDs: [UUID] = []
    var subtitleMoveModeOriginalIndex: Int?
    var subtitleMoveModeIndex: Int?
    var subtitleMoveModeLatestTargetStartFrame: Int?
    var subtitleMoveModeCommitBoundaryFrame: Int?
    var subtitleMoveModePreviewDirection:
        SubtitleSegmentDragPreviewPolicy.MoveCursorDirection?
    var subtitleMoveModeDidPreview = false
    /// Body-origin whole-subtitle movement uses the dedicated reorder visual.
    var activeSegmentMoveVisualKind:
        SubtitleTimelineLivePresentationPacket.VisualKind = .segmentMove

    // Selection Move
    @Published var activeSelectionMoveDragKey: String?
    // The target is derived from the current physical finger coordinate on
    // every sample. A reversal-confirmation filter made a same-gesture
    // left→right→left move appear stuck; selection movement must respond on
    // the first frame in the new direction.
    @Published var selectionMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @Published var selectionMoveOriginalSubtitles: [SubtitleSegment]?
    var lastSelectionMoveDiagnosticSignature: String?
    var lastSelectionMoveDiagnosticUptime: TimeInterval = 0
    var selectionMoveContext: SubtitleBoundaryDragContext?
    var selectionMovePreviewContext: SubtitleSelectionMovePreviewContext?
    var activeSelectionMoveAction: SubtitleSegmentSelectionActionState?
    var latestSelectionMoveGestureTargetStartFrame: Int?
    #if DEBUG
    var selectionMoveLatencyStageProbe = SelectionMoveLatencyStageProbe()
    #endif

    // Long Press & Drag Selection
    @Published var activeSegmentLongPressSelectionAction: SubtitleSegmentSelectionActionState?
    @Published var activeSegmentDragSelectionAction: SubtitleSegmentSelectionActionState?
    @Published var dragSelectionAnchorSegmentID: UUID?
    @Published var dragSelectionLastTargetFrame: Int?
    @Published var isDragSelectionActive = false
    var activeSegmentLongPressInputRoute = ""
    var activeSegmentLongPressCorrelationID = ""
    var activeSegmentLongPressUpdateCount = 0
    var activeSegmentLongPressStartedUptime: TimeInterval?
    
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

    func configureLivePresentationCoordinator(
        _ coordinator: SubtitleTimelineCommittedPresentationCoordinator?
    ) {
        livePresentationCoordinator = coordinator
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

    func dragBoundaryEdge(from key: String?) -> SubtitleBoundaryEdge? {
        guard let key else { return nil }
        if key.contains("-\(SubtitleBoundaryEdge.start.rawValue)-") {
            return .start
        }
        if key.contains("-\(SubtitleBoundaryEdge.end.rawValue)-") {
            return .end
        }
        return nil
    }

    var livePresentationSelectedSegmentID: UUID? {
        dragSegmentID(from: activeBoundaryDragKey)
            ?? dragSegmentID(from: activeSegmentMoveDragKey)
            ?? dragSegmentID(from: activeSelectionMoveDragKey)
            ?? activeSegmentLongPressSelectionAction?.anchorSegmentID
    }

    var livePresentationMovingSegmentID: UUID? {
        dragSegmentID(from: activeSegmentMoveDragKey)
            ?? dragSegmentID(from: activeSelectionMoveDragKey)
            ?? (activeBoundaryDragKey?.hasSuffix("singleEdgeMove") == true
                ? dragSegmentID(from: activeBoundaryDragKey)
                : nil)
            ?? activeSegmentLongPressSelectionAction?.anchorSegmentID
    }

    var dragPreviewSourceFrameRanges: [UUID: SubtitleBoundaryFrameRange]? {
        if activeBoundaryDragKey != nil {
            return boundaryDragContext?.ranges
        }
        if activeSegmentMoveDragKey != nil {
            return segmentMoveContext?.ranges
        }
        if activeSelectionMoveDragKey != nil {
            return selectionMoveContext?.ranges
        }
        return nil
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

    func isSegmentReordering(_ segmentID: UUID) -> Bool {
        activeSegmentMoveVisualKind == .segmentReorder
            && dragSegmentID(from: activeSegmentMoveDragKey) == segmentID
    }

    @discardableResult
    func applyBoundaryPreviewFrameRanges(
        _ ranges: [UUID: SubtitleBoundaryFrameRange],
        wholeSegmentMoveAffectedSegmentIDs: Set<UUID> = []
    ) -> SubtitleTimelineCommittedPresentationCoordinator.PublishSummary? {
        let visualKind: SubtitleTimelineLivePresentationPacket.VisualKind = {
            if activeSegmentMoveDragKey != nil
                || activeSelectionMoveDragKey != nil
                || activeBoundaryDragKey?.hasSuffix("singleEdgeMove") == true {
                return activeSegmentMoveDragKey != nil
                    ? activeSegmentMoveVisualKind
                    : .segmentMove
            }
            return activeBoundaryDragKey == nil ? .none : .boundaryTrim
        }()
        let selectedSegmentID = livePresentationSelectedSegmentID
        let activeBoundaryEdge: SubtitleTimelineLiveBoundaryEdge? = {
            guard visualKind == .boundaryTrim else { return nil }
            switch dragBoundaryEdge(from: activeBoundaryDragKey) {
            case .start: return .start
            case .end: return .end
            case nil: return nil
            }
        }()
        let movingSegmentID = visualKind.isWholeSegmentMove
            ? livePresentationMovingSegmentID
            : nil
        let mergePreviewSegmentIDs = Set(
            (activeBoundaryMergePreview?.coveredSegmentIDs ?? [])
                + [activeBoundaryMergePreview?.draggedSegmentID]
                    .compactMap { $0 }
        )
        let sourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange] = {
            // A whole-subtitle move owns the only visible replacement while
            // the finger is down.  Keeping an old source ghost leaves the
            // previous caption visible behind the new black/red replacement.
            guard visualKind != .none,
                  !visualKind.isWholeSegmentMove,
                  let selectedSegmentID,
                  let sourceRange = dragPreviewSourceFrameRanges?[selectedSegmentID],
                  ranges[selectedSegmentID] != nil,
                  ranges[selectedSegmentID] != sourceRange else {
                return [:]
            }
            return [selectedSegmentID: sourceRange]
        }()
        let overwriteBoundaryFrames =
            activeOverwriteSweepResolution?.crossedBoundaryFrames ?? []
        let protectedDelta = subtitleSegmentUXController.latestDelta
        let sharpSegmentIDs: Set<UUID> = {
            if let protectedDelta,
               !protectedDelta.sharpSegmentIDs.isEmpty {
                return protectedDelta.sharpSegmentIDs
            }
            return visualKind.isWholeSegmentMove ? Set(ranges.keys) : []
        }()
        let dimmedSegmentIDs = protectedDelta?.dimmedSegmentIDs ?? []
        let wholeSegmentMoveReplacementSegmentIDs =
            SubtitleWholeSegmentMoveVisualPolicy
            .accumulatedReplacementSegmentIDs(
                previousSegmentIDs:
                    liveWholeSegmentMoveReplacementSegmentIDs,
                visualKind: visualKind,
                previewSegmentIDs: Set(ranges.keys),
                sharpSegmentIDs: sharpSegmentIDs,
                dimmedSegmentIDs: dimmedSegmentIDs,
                affectedSegmentIDs: wholeSegmentMoveAffectedSegmentIDs
            )
        if visualKind.isWholeSegmentMove {
            wholeSegmentMoveObservedAffectedSegmentIDs.formUnion(
                wholeSegmentMoveAffectedSegmentIDs
            )
        }
        let rangesChanged = ranges != boundaryDragPreviewFrameRanges
        let replacementSegmentIDsChanged =
            wholeSegmentMoveReplacementSegmentIDs
                != liveWholeSegmentMoveReplacementSegmentIDs
        guard rangesChanged
                || visualKind != lastPublishedLiveVisualKind
                || activeBoundaryEdge != lastPublishedLiveBoundaryEdge
                || selectedSegmentID != lastPublishedLiveSelectedSegmentID
                || movingSegmentID != lastPublishedLiveMovingSegmentID
                || mergePreviewSegmentIDs != lastPublishedLiveMergePreviewSegmentIDs
                || sourceGhostFrameRanges != lastPublishedSourceGhostFrameRanges
                || overwriteBoundaryFrames != lastPublishedOverwriteBoundaryFrames
                || sharpSegmentIDs != lastPublishedSharpSegmentIDs
                || dimmedSegmentIDs != lastPublishedDimmedSegmentIDs
                || replacementSegmentIDsChanged else {
            return nil
        }
        lastPublishedLiveVisualKind = visualKind
        lastPublishedLiveBoundaryEdge = activeBoundaryEdge
        lastPublishedLiveSelectedSegmentID = selectedSegmentID
        lastPublishedLiveMovingSegmentID = movingSegmentID
        lastPublishedLiveMergePreviewSegmentIDs = mergePreviewSegmentIDs
        lastPublishedSourceGhostFrameRanges = sourceGhostFrameRanges
        lastPublishedOverwriteBoundaryFrames = overwriteBoundaryFrames
        lastPublishedSharpSegmentIDs = sharpSegmentIDs
        lastPublishedDimmedSegmentIDs = dimmedSegmentIDs
        // Publish the SwiftUI fallback's suppression IDs before delivering the
        // retained packet.  The coordinator calls consumers synchronously, so
        // publishing the packet first left one input-frame where a moved or
        // crossed subtitle could still draw its canonical/blue outline behind
        // the black/red replacement.  Both surfaces now observe this exact
        // packet state in the same main-actor callback; retained layers remain
        // the immediate visible owner, while SwiftUI only suppresses stale
        // fallback pixels.
        if rangesChanged || replacementSegmentIDsChanged {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if rangesChanged {
                    self.boundaryDragPreviewFrameRanges = ranges
                }
                if replacementSegmentIDsChanged {
                    self.liveWholeSegmentMoveReplacementSegmentIDs =
                        wholeSegmentMoveReplacementSegmentIDs
                }
            }
        }
        // STRICT 240-HZ CONTRACT: publish the vector fill, subtitle text,
        // arrows and attached diamonds inline before this input callback
        // returns.  It shares the already-published suppression state above;
        // no delayed SwiftUI transaction may reveal canonical pixels.
        let publishSummary = livePresentationCoordinator?.publishLive(
            phase: .changed,
            visualKind: visualKind,
            activeBoundaryEdge: activeBoundaryEdge,
            frameRanges: ranges,
            sourceGhostFrameRanges: sourceGhostFrameRanges,
            overwriteBoundaryFrames: overwriteBoundaryFrames,
            selectedSegmentID: selectedSegmentID,
            movingSegmentID: movingSegmentID,
            mergePreviewSegmentIDs: mergePreviewSegmentIDs,
            sharpSegmentIDs: sharpSegmentIDs,
            dimmedSegmentIDs: dimmedSegmentIDs,
            wholeSegmentMoveReplacementSegmentIDs:
                wholeSegmentMoveReplacementSegmentIDs
        )
        if visualKind.isWholeSegmentMove {
            lastWholeSegmentMoveLiveGeneration = publishSummary?.liveGeneration
                ?? lastWholeSegmentMoveLiveGeneration
        }
        recordWholeSegmentMovePresentationPublishIfNeeded(
            visualKind: visualKind,
            selectedSegmentID: selectedSegmentID,
            movingSegmentID: movingSegmentID,
            ranges: ranges,
            sourceGhostFrameRanges: sourceGhostFrameRanges,
            replacementSegmentIDs: wholeSegmentMoveReplacementSegmentIDs,
            replacementSegmentIDsChanged: replacementSegmentIDsChanged,
            publishSummary: publishSummary
        )
        return publishSummary
    }

    private func recordWholeSegmentMovePresentationPublishIfNeeded(
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        selectedSegmentID: UUID?,
        movingSegmentID: UUID?,
        ranges: [UUID: SubtitleBoundaryFrameRange],
        sourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        replacementSegmentIDs: Set<UUID>,
        replacementSegmentIDsChanged: Bool,
        publishSummary:
            SubtitleTimelineCommittedPresentationCoordinator.PublishSummary?
    ) {
        guard visualKind.isWholeSegmentMove else { return }
        wholeSegmentMovePresentationPublishCount += 1
        let movingMissingReplacement = movingSegmentID.map {
            !replacementSegmentIDs.contains($0)
        } ?? false
        let cheapAnomaly = publishSummary == nil
            || publishSummary?.allMountedConsumersApplied == false
            || publishSummary?.consumerCount == 0
            || movingMissingReplacement
            || !sourceGhostFrameRanges.isEmpty
        let identityAnomaly = ranges.keys.contains {
            !replacementSegmentIDs.contains($0)
        } || wholeSegmentMoveObservedAffectedSegmentIDs.contains {
            !replacementSegmentIDs.contains($0)
        } || replacementSegmentIDs
            != liveWholeSegmentMoveReplacementSegmentIDs
        let anomaly = cheapAnomaly || identityAnomaly
        let anomalyChanged = anomaly
            != lastWholeSegmentMovePresentationCheapAnomaly
        let shouldRecord = anomaly
            && (anomalyChanged
                || replacementSegmentIDsChanged
                || replacementSegmentIDs
                    != lastWholeSegmentMovePresentationDiagnosticIDs)
        lastWholeSegmentMovePresentationCheapAnomaly = anomaly
        guard shouldRecord else {
            return
        }
        let frameRangeIDs = Set(ranges.keys)
        let missingFrameReplacementIDs = frameRangeIDs.subtracting(
            replacementSegmentIDs
        )
        let missingAffectedReplacementIDs =
            wholeSegmentMoveObservedAffectedSegmentIDs.subtracting(
                replacementSegmentIDs
            )
        let fallbackSuppressionIDs =
            liveWholeSegmentMoveReplacementSegmentIDs
        let fallbackMismatchIDs = replacementSegmentIDs.symmetricDifference(
            fallbackSuppressionIDs
        )
        let hasAnomaly = anomaly
            || !missingFrameReplacementIDs.isEmpty
            || !missingAffectedReplacementIDs.isEmpty
            || !fallbackMismatchIDs.isEmpty
            || movingMissingReplacement
            || !sourceGhostFrameRanges.isEmpty
        lastWholeSegmentMovePresentationDiagnosticIDs = replacementSegmentIDs

        let sourceRangeMap = segmentMoveContext?.ranges
            ?? selectionMoveContext?.ranges
            ?? boundaryDragContext?.ranges
            ?? [:]
        let sourceRanges = sourceRangeMap.filter {
            replacementSegmentIDs.contains($0.key)
        }
        AutomationLogger.shared.log(
            hasAnomaly
                ? "subtitle_whole_move_resolver_packet_anomaly"
                : "subtitle_whole_move_resolver_packet_published",
            fields: [
                "move_session_revision": .string(
                    String(segmentMoveSourceSessionRevision)
                ),
                "publish_sample_index": .int(
                    wholeSegmentMovePresentationPublishCount
                ),
                "live_generation": .string(
                    publishSummary?.liveGeneration.map { String($0) } ?? ""
                ),
                "active_segment_move_key": .string(
                    activeSegmentMoveDragKey ?? ""
                ),
                "visual_kind": .string(visualKind.rawValue),
                "selected_segment_id": .string(
                    selectedSegmentID?.uuidString ?? ""
                ),
                "moving_segment_id": .string(
                    movingSegmentID?.uuidString ?? ""
                ),
                "resolver_frame_range_count": .int(ranges.count),
                "resolver_frame_range_ids": .string(
                    AutomationLogger.sortedIDList(ranges.keys)
                ),
                "resolver_frame_ranges": .string(
                    AutomationLogger.sortedFrameRangeMap(ranges)
                ),
                "source_frame_ranges": .string(
                    AutomationLogger.sortedFrameRangeMap(sourceRanges)
                ),
                "observed_affected_segment_count": .int(
                    wholeSegmentMoveObservedAffectedSegmentIDs.count
                ),
                "observed_affected_segment_ids": .string(
                    AutomationLogger.sortedIDList(
                        wholeSegmentMoveObservedAffectedSegmentIDs
                    )
                ),
                "replacement_segment_count": .int(
                    replacementSegmentIDs.count
                ),
                "replacement_segment_ids": .string(
                    AutomationLogger.sortedIDList(replacementSegmentIDs)
                ),
                "swiftui_fallback_suppression_ids": .string(
                    AutomationLogger.sortedIDList(fallbackSuppressionIDs)
                ),
                "frame_ids_missing_replacement_ids": .string(
                    AutomationLogger.sortedIDList(
                        missingFrameReplacementIDs
                    )
                ),
                "affected_ids_missing_replacement_ids": .string(
                    AutomationLogger.sortedIDList(
                        missingAffectedReplacementIDs
                    )
                ),
                "fallback_suppression_mismatch_ids": .string(
                    AutomationLogger.sortedIDList(fallbackMismatchIDs)
                ),
                "moving_missing_replacement": .bool(
                    movingMissingReplacement
                ),
                "source_ghost_count": .int(sourceGhostFrameRanges.count),
                "mounted_consumer_count": .int(
                    publishSummary?.consumerCount ?? 0
                ),
                "applied_consumer_count": .int(
                    publishSummary?.appliedConsumerCount ?? 0
                ),
                "fanout_elapsed_ms": .double(
                    publishSummary?.elapsedMilliseconds ?? -1
                ),
                "maximum_consumer_ms": .double(
                    publishSummary?.maximumConsumerMilliseconds ?? -1
                ),
                "status": .string(hasAnomaly ? "anomaly" : "sampled")
            ]
        )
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

extension SubtitleFrameTrackGestureManager {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SubtitleFrameTrackGestureManager.activeBoundaryDragKey,
            \SubtitleFrameTrackGestureManager._activeBoundaryDragKey,
            \SubtitleFrameTrackGestureManager.activeBoundaryMergePreview,
            \SubtitleFrameTrackGestureManager._activeBoundaryMergePreview,
            \SubtitleFrameTrackGestureManager.activeBoundarySnapFeedback,
            \SubtitleFrameTrackGestureManager._activeBoundarySnapFeedback,
            \SubtitleFrameTrackGestureManager.boundaryDragFrameSmoother,
            \SubtitleFrameTrackGestureManager._boundaryDragFrameSmoother,
            \SubtitleFrameTrackGestureManager.boundaryDragOriginalSubtitles,
            \SubtitleFrameTrackGestureManager._boundaryDragOriginalSubtitles,
            \SubtitleFrameTrackGestureManager.boundaryDragPreviewFrameRanges,
            \SubtitleFrameTrackGestureManager._boundaryDragPreviewFrameRanges,
            \SubtitleFrameTrackGestureManager.liveWholeSegmentMoveReplacementSegmentIDs,
            \SubtitleFrameTrackGestureManager._liveWholeSegmentMoveReplacementSegmentIDs,
            \SubtitleFrameTrackGestureManager.activeBoundaryDragFrame,
            \SubtitleFrameTrackGestureManager._activeBoundaryDragFrame,
            \SubtitleFrameTrackGestureManager.boundaryMergePauseSignature,
            \SubtitleFrameTrackGestureManager._boundaryMergePauseSignature,
            \SubtitleFrameTrackGestureManager.boundaryMergePauseFrame,
            \SubtitleFrameTrackGestureManager._boundaryMergePauseFrame,
            \SubtitleFrameTrackGestureManager.boundaryMergePauseUntil,
            \SubtitleFrameTrackGestureManager._boundaryMergePauseUntil,
            \SubtitleFrameTrackGestureManager.activeSegmentMoveDragKey,
            \SubtitleFrameTrackGestureManager._activeSegmentMoveDragKey,
            \SubtitleFrameTrackGestureManager.segmentMoveFrameSmoother,
            \SubtitleFrameTrackGestureManager._segmentMoveFrameSmoother,
            \SubtitleFrameTrackGestureManager.segmentMoveOriginalSubtitles,
            \SubtitleFrameTrackGestureManager._segmentMoveOriginalSubtitles,
            \SubtitleFrameTrackGestureManager.segmentMoveInsertionCursorFrame,
            \SubtitleFrameTrackGestureManager._segmentMoveInsertionCursorFrame,
            \SubtitleFrameTrackGestureManager.segmentMoveInsertionCursorRange,
            \SubtitleFrameTrackGestureManager._segmentMoveInsertionCursorRange,
            \SubtitleFrameTrackGestureManager.segmentMovePauseLock,
            \SubtitleFrameTrackGestureManager._segmentMovePauseLock,
            \SubtitleFrameTrackGestureManager.segmentMoveSuppressesGapCandidateAttachment,
            \SubtitleFrameTrackGestureManager._segmentMoveSuppressesGapCandidateAttachment,
            \SubtitleFrameTrackGestureManager.activeSegmentMoveDragScreenX,
            \SubtitleFrameTrackGestureManager._activeSegmentMoveDragScreenX,
            \SubtitleFrameTrackGestureManager.activeSelectionMoveDragKey,
            \SubtitleFrameTrackGestureManager._activeSelectionMoveDragKey,
            \SubtitleFrameTrackGestureManager.selectionMoveFrameSmoother,
            \SubtitleFrameTrackGestureManager._selectionMoveFrameSmoother,
            \SubtitleFrameTrackGestureManager.selectionMoveOriginalSubtitles,
            \SubtitleFrameTrackGestureManager._selectionMoveOriginalSubtitles,
            \SubtitleFrameTrackGestureManager.activeSegmentLongPressSelectionAction,
            \SubtitleFrameTrackGestureManager._activeSegmentLongPressSelectionAction,
            \SubtitleFrameTrackGestureManager.activeSegmentDragSelectionAction,
            \SubtitleFrameTrackGestureManager._activeSegmentDragSelectionAction,
            \SubtitleFrameTrackGestureManager.dragSelectionAnchorSegmentID,
            \SubtitleFrameTrackGestureManager._dragSelectionAnchorSegmentID,
            \SubtitleFrameTrackGestureManager.dragSelectionLastTargetFrame,
            \SubtitleFrameTrackGestureManager._dragSelectionLastTargetFrame,
            \SubtitleFrameTrackGestureManager.isDragSelectionActive,
            \SubtitleFrameTrackGestureManager._isDragSelectionActive,
            \SubtitleFrameTrackGestureManager.cachedSelectionResolutionContext,
            \SubtitleFrameTrackGestureManager._cachedSelectionResolutionContext,
            \SubtitleFrameTrackGestureManager.cachedSelectionResolutionSignature,
            \SubtitleFrameTrackGestureManager._cachedSelectionResolutionSignature,
            \SubtitleFrameTrackGestureManager.cachedSelectionResolutionRefreshToken,
            \SubtitleFrameTrackGestureManager._cachedSelectionResolutionRefreshToken
        ]
    }
}
