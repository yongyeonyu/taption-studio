import Foundation

public enum NLEClipEditSessionFailure: Error, Equatable, Sendable {
    case invalidClipSet
    case invalidSubtitleRange
    case invalidSelection
    case cannotDeleteLastClip
    case staleRevision
    case materializationFailed
}

/// Frame-only subtitle value used by the transient Clip Edit session.
///
/// `sourceSubtitleID` lets the app reattach the complete text, style, speaker
/// and avatar metadata after this package has split and remapped the interval.
public struct NLEClipEditSubtitleSlice: Equatable, Hashable, Sendable {
    public let id: UUID
    public let sourceSubtitleID: UUID
    public let startFrame: Int
    public let endFrame: Int

    public init(
        id: UUID,
        sourceSubtitleID: UUID? = nil,
        startFrame: Int,
        endFrame: Int
    ) {
        self.id = id
        self.sourceSubtitleID = sourceSubtitleID ?? id
        self.startFrame = startFrame
        self.endFrame = endFrame
    }

    public var frameCount: Int { max(0, endFrame - startFrame) }

    public func overlaps(_ clip: NLETimelineClip) -> Bool {
        startFrame < clip.timelineEndFrame
            && endFrame > clip.timelineStartFrame
    }
}

public struct NLEClipEditCommitPlan: Equatable, Sendable {
    public let clips: [NLETimelineClip]
    public let subtitles: [NLEClipEditSubtitleSlice]
    public let transitions: [NLEClipTransition]
    public let transitionDetails: [NLEClipTransitionDetails]
    public let selectedClipID: String?
    public let focusFrame: Int
    public let deletedClipIDs: Set<String>
    public let removedTransitions: [NLEClipTransition]
    public let hasChanges: Bool

    public init(
        clips: [NLETimelineClip],
        subtitles: [NLEClipEditSubtitleSlice],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = [],
        selectedClipID: String?,
        focusFrame: Int,
        deletedClipIDs: Set<String>,
        removedTransitions: [NLEClipTransition],
        hasChanges: Bool
    ) {
        self.clips = clips
        self.subtitles = subtitles
        self.transitions = transitions
        self.transitionDetails = transitionDetails
        self.selectedClipID = selectedClipID
        self.focusFrame = focusFrame
        self.deletedClipIDs = deletedClipIDs
        self.removedTransitions = removedTransitions
        self.hasChanges = hasChanges
    }
}

/// Immutable-value session state for Clip Edit. The app owns one mutable copy
/// while the mode is presented; document, Undo and save state are untouched
/// until it applies `confirm` once.
public struct NLEClipEditSessionSnapshot: Equatable, Sendable {
    fileprivate let sourceClips: [NLETimelineClip]
    fileprivate let sourceSubtitles: [NLEClipEditSubtitleSlice]
    fileprivate let sourceTransitions: [NLEClipTransition]
    fileprivate let sourceTransitionDetails: [NLEClipTransitionDetails]
    fileprivate let sourceSelectedClipID: String?
    fileprivate let timelineFPS: Double
    fileprivate let sourceProjectionCache: NLEClipEditProjectionCache
    fileprivate var baseProjectionCache: NLEClipEditProjectionCache
    fileprivate var reorderSnapshot: NLEClipReorderModeSnapshot

    public let usedPreparedProjectionCache: Bool
    public fileprivate(set) var selectedClipID: String?
    public fileprivate(set) var focusFrame: Int
    public fileprivate(set) var deletedClipIDs: Set<String>
    public fileprivate(set) var revision: Int

    public var orderedClipIDs: [String] { reorderSnapshot.orderedClipIDs }
    public var clipCount: Int { orderedClipIDs.count }
    public var canDeleteSelection: Bool {
        clipCount > 1 && selectedClipID.map(orderedClipIDs.contains) == true
    }
    public var hasChanges: Bool {
        !deletedClipIDs.isEmpty
            || orderedClipIDs != sourceProjectionCache.sourceClipIDs
    }
}

public enum NLEClipEditSessionPolicy {
    public static func begin(
        clips: [NLETimelineClip],
        subtitles: [NLEClipEditSubtitleSlice],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = [],
        selectedClipID: String?,
        timelineFPS: Double,
        projectionCache: NLEClipEditProjectionCache? = nil
    ) -> Result<NLEClipEditSessionSnapshot, NLEClipEditSessionFailure> {
        let normalizedFPS = timelineFPS.isFinite && timelineFPS > 0 ? timelineFPS : 30
        let usesPreparedCache = projectionCache?.matches(
            clips: clips,
            subtitles: subtitles,
            transitions: transitions,
            transitionDetails: transitionDetails,
            timelineFPS: normalizedFPS
        ) == true
        guard let preparedProjection = usesPreparedCache
                ? projectionCache
                : NLEClipEditProjectionCache(
                    clips: clips,
                    subtitles: subtitles,
                    transitions: transitions,
                    transitionDetails: transitionDetails,
                    timelineFPS: normalizedFPS
                ),
              preparedProjection.clipCount > 1,
              case let .success(reorderSnapshot) = NLEClipReorderModePolicy.begin(
                  clipIDs: preparedProjection.sourceClipIDs
              ) else {
            return .failure(
                subtitles.contains(where: { $0.startFrame < 0 || $0.endFrame <= $0.startFrame })
                    ? .invalidSubtitleRange
                    : .invalidClipSet
            )
        }
        let orderedClipsByID = Dictionary(
            uniqueKeysWithValues: clips.filter(\.isVideo).map { ($0.id, $0) }
        )
        let orderedClips = preparedProjection.sourceClipIDs.compactMap {
            orderedClipsByID[$0]
        }
        guard orderedClips.count == preparedProjection.clipCount else {
            return .failure(.invalidClipSet)
        }
        let normalizedSelection = selectedClipID.flatMap { id in
            orderedClips.contains(where: { $0.id == id }) ? id : nil
        } ?? orderedClips.first?.id
        let focusFrame = normalizedSelection.flatMap { id in
            orderedClips.first(where: { $0.id == id })?.timelineStartFrame
        } ?? 0
        let normalizedSubtitles = preparedProjection.normalizedSourceSubtitles
        return .success(NLEClipEditSessionSnapshot(
            sourceClips: clips,
            sourceSubtitles: normalizedSubtitles,
            sourceTransitions: transitions,
            sourceTransitionDetails: transitionDetails,
            sourceSelectedClipID: normalizedSelection,
            timelineFPS: normalizedFPS,
            sourceProjectionCache: preparedProjection,
            baseProjectionCache: preparedProjection,
            reorderSnapshot: reorderSnapshot,
            usedPreparedProjectionCache: usesPreparedCache,
            selectedClipID: normalizedSelection,
            focusFrame: focusFrame,
            deletedClipIDs: [],
            revision: 0
        ))
    }

    public static func select(
        clipID: String,
        expectedRevision: Int,
        in snapshot: NLEClipEditSessionSnapshot
    ) -> Result<NLEClipEditSessionSnapshot, NLEClipEditSessionFailure> {
        guard expectedRevision == snapshot.revision else {
            return .failure(.staleRevision)
        }
        guard snapshot.orderedClipIDs.contains(clipID) else {
            return .failure(.invalidSelection)
        }
        guard snapshot.selectedClipID != clipID else { return .success(snapshot) }
        var updated = snapshot
        updated.selectedClipID = clipID
        updated.focusFrame = updated.baseProjectionCache.timelineStartFrame(
            for: clipID,
            orderedClipIDs: updated.orderedClipIDs
        ) ?? updated.focusFrame
        updated.revision = nextRevision(updated.revision)
        return .success(updated)
    }

    public static func move(
        clipID: String,
        to targetIndex: Int,
        expectedRevision: Int,
        in snapshot: inout NLEClipEditSessionSnapshot
    ) -> Result<Bool, NLEClipEditSessionFailure> {
        guard expectedRevision == snapshot.revision else {
            return .failure(.staleRevision)
        }
        let reorderRevision = snapshot.reorderSnapshot.revision
        switch NLEClipReorderModePolicy.move(
            clipID: clipID,
            to: targetIndex,
            expectedRevision: reorderRevision,
            in: &snapshot.reorderSnapshot
        ) {
        case .failure:
            return .failure(.invalidSelection)
        case .success(false):
            return .success(false)
        case .success(true):
            snapshot.selectedClipID = clipID
            snapshot.revision = nextRevision(snapshot.revision)
            return .success(true)
        }
    }

    public static func moving(
        clipID: String,
        to targetIndex: Int,
        expectedRevision: Int,
        in snapshot: NLEClipEditSessionSnapshot
    ) -> Result<NLEClipEditSessionSnapshot, NLEClipEditSessionFailure> {
        var updated = snapshot
        switch move(
            clipID: clipID,
            to: targetIndex,
            expectedRevision: expectedRevision,
            in: &updated
        ) {
        case .success:
            return .success(updated)
        case .failure(let failure):
            return .failure(failure)
        }
    }

    public static func stageDelete(
        selectedClipID: String,
        expectedRevision: Int,
        in snapshot: NLEClipEditSessionSnapshot
    ) -> Result<NLEClipEditSessionSnapshot, NLEClipEditSessionFailure> {
        guard expectedRevision == snapshot.revision else {
            return .failure(.staleRevision)
        }
        guard snapshot.orderedClipIDs.contains(selectedClipID) else {
            return .failure(.invalidSelection)
        }
        guard snapshot.orderedClipIDs.count > 1 else {
            return .failure(.cannotDeleteLastClip)
        }
        guard case let .success(materialized) = snapshot.baseProjectionCache.materialize(
                  orderedClipIDs: snapshot.orderedClipIDs
              ),
              let deletedClip = materialized.clips.first(where: { $0.id == selectedClipID }),
              case let .success(.deleted(deleteResult)) = NLESingleVideoTrackEngine.apply(
                  .delete(clipID: selectedClipID),
                  to: materialized.clips,
                  timelineFPS: snapshot.timelineFPS
              ),
              case let .success(reorderSnapshot) = NLEClipReorderModePolicy.begin(
                  clipIDs: deleteResult.clips.filter(\.isVideo).sorted(by: timelineOrder).map(\.id)
              ) else {
            return .failure(.materializationFailed)
        }

        let subtitlesAfterDelete = deleting(
            interval: deletedClip.timelineStartFrame..<deletedClip.timelineEndFrame,
            from: materialized.subtitles
        )
        let retainedTransitions = NLEClipTransitionPlanner.retainingValidTransitions(
            afterReorderingTo: reorderSnapshot.orderedClipIDs,
            transitions: materialized.transitions
        )
        let retainedPairs = Set(retainedTransitions.map(\.pair))
        let retainedTransitionDetails = materialized.transitionDetails.filter {
            retainedPairs.contains($0.pair)
        }
        guard let projectionCache = NLEClipEditProjectionCache(
            clips: deleteResult.clips,
            subtitles: subtitlesAfterDelete,
            transitions: retainedTransitions,
            transitionDetails: retainedTransitionDetails,
            timelineFPS: snapshot.timelineFPS
        ) else {
            return .failure(.materializationFailed)
        }
        var updated = snapshot
        updated.baseProjectionCache = projectionCache
        updated.reorderSnapshot = reorderSnapshot
        updated.selectedClipID = deleteResult.focusedClipID
        updated.focusFrame = deleteResult.focusFrame
        updated.deletedClipIDs.insert(selectedClipID)
        updated.revision = nextRevision(snapshot.revision)
        return .success(updated)
    }

    public static func reset(
        _ snapshot: NLEClipEditSessionSnapshot
    ) -> NLEClipEditSessionSnapshot {
        guard case let .success(restored) = begin(
            clips: snapshot.sourceClips,
            subtitles: snapshot.sourceSubtitles,
            transitions: snapshot.sourceTransitions,
            transitionDetails: snapshot.sourceTransitionDetails,
            selectedClipID: snapshot.sourceSelectedClipID,
            timelineFPS: snapshot.timelineFPS,
            projectionCache: snapshot.sourceProjectionCache
        ) else {
            return snapshot
        }
        var restoredWithRevision = restored
        restoredWithRevision.revision = snapshot.hasChanges
            ? nextRevision(snapshot.revision)
            : snapshot.revision
        return restoredWithRevision
    }

    public static func cancel(
        _ snapshot: NLEClipEditSessionSnapshot
    ) -> NLEClipEditSessionSnapshot {
        reset(snapshot)
    }

    public static func confirm(
        _ snapshot: NLEClipEditSessionSnapshot
    ) -> Result<NLEClipEditCommitPlan, NLEClipEditSessionFailure> {
        guard case let .success(materialized) = snapshot.baseProjectionCache.materialize(
            orderedClipIDs: snapshot.orderedClipIDs
        ) else {
            return .failure(.materializationFailed)
        }
        let clips = materialized.clips
        let subtitles = materialized.subtitles
        let transitions = materialized.transitions
        let transitionDetails = materialized.transitionDetails
        let retainedPairs = Set(transitions.map(\.pair))
        let removedTransitions = snapshot.sourceTransitions.filter {
            !retainedPairs.contains($0.pair)
        }
        let selectedClipID = snapshot.selectedClipID.flatMap { id in
            clips.contains(where: { $0.id == id }) ? id : nil
        }
        let focusFrame = selectedClipID.flatMap { id in
            clips.first(where: { $0.id == id })?.timelineStartFrame
        } ?? 0
        return .success(NLEClipEditCommitPlan(
            clips: clips,
            subtitles: subtitles,
            transitions: transitions,
            transitionDetails: transitionDetails,
            selectedClipID: selectedClipID,
            focusFrame: focusFrame,
            deletedClipIDs: snapshot.deletedClipIDs,
            removedTransitions: removedTransitions,
            hasChanges: snapshot.hasChanges
        ))
    }

    private static func deleting(
        interval: Range<Int>,
        from subtitles: [NLEClipEditSubtitleSlice]
    ) -> [NLEClipEditSubtitleSlice] {
        let removedFrames = max(0, interval.upperBound - interval.lowerBound)
        var output: [NLEClipEditSubtitleSlice] = []
        for subtitle in subtitles {
            if subtitle.endFrame <= interval.lowerBound {
                output.append(subtitle)
                continue
            }
            if subtitle.startFrame >= interval.upperBound {
                output.append(NLEClipEditSubtitleSlice(
                    id: subtitle.id,
                    sourceSubtitleID: subtitle.sourceSubtitleID,
                    startFrame: subtitle.startFrame - removedFrames,
                    endFrame: subtitle.endFrame - removedFrames
                ))
                continue
            }
            if subtitle.startFrame < interval.lowerBound {
                output.append(NLEClipEditSubtitleSlice(
                    id: subtitle.id,
                    sourceSubtitleID: subtitle.sourceSubtitleID,
                    startFrame: subtitle.startFrame,
                    endFrame: interval.lowerBound
                ))
            }
            if subtitle.endFrame > interval.upperBound {
                output.append(NLEClipEditSubtitleSlice(
                    id: UUID(),
                    sourceSubtitleID: subtitle.sourceSubtitleID,
                    startFrame: interval.lowerBound,
                    endFrame: subtitle.endFrame - removedFrames
                ))
            }
        }
        return NLEClipEditProjectionCache.normalizeIdentities(output)
    }

    private static func timelineOrder(_ lhs: NLETimelineClip, _ rhs: NLETimelineClip) -> Bool {
        if lhs.trackOrder != rhs.trackOrder { return lhs.trackOrder < rhs.trackOrder }
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        if lhs.timelineEndFrame != rhs.timelineEndFrame {
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.id < rhs.id
    }

    private static func nextRevision(_ revision: Int) -> Int {
        revision == Int.max ? 1 : revision + 1
    }
}
