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
    public let selectedClipID: String?
    public let focusFrame: Int
    public let deletedClipIDs: Set<String>
    public let removedTransitions: [NLEClipTransition]
    public let hasChanges: Bool

    public init(
        clips: [NLETimelineClip],
        subtitles: [NLEClipEditSubtitleSlice],
        transitions: [NLEClipTransition],
        selectedClipID: String?,
        focusFrame: Int,
        deletedClipIDs: Set<String>,
        removedTransitions: [NLEClipTransition],
        hasChanges: Bool
    ) {
        self.clips = clips
        self.subtitles = subtitles
        self.transitions = transitions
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
    fileprivate let sourceSelectedClipID: String?
    fileprivate let timelineFPS: Double
    fileprivate var baseClips: [NLETimelineClip]
    fileprivate var baseSubtitles: [NLEClipEditSubtitleSlice]
    fileprivate var baseTransitions: [NLEClipTransition]
    fileprivate var reorderSnapshot: NLEClipReorderModeSnapshot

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
            || orderedClipIDs != sourceClips.filter(\.isVideo).map(\.id)
    }
}

public enum NLEClipEditSessionPolicy {
    public static func begin(
        clips: [NLETimelineClip],
        subtitles: [NLEClipEditSubtitleSlice],
        transitions: [NLEClipTransition],
        selectedClipID: String?,
        timelineFPS: Double
    ) -> Result<NLEClipEditSessionSnapshot, NLEClipEditSessionFailure> {
        let orderedClips = clips.filter(\.isVideo).sorted(by: timelineOrder)
        guard orderedClips.count > 1,
              Set(clips.map(\.id)).count == clips.count,
              let first = orderedClips.first,
              orderedClips.allSatisfy({ clip in
                  clip.trackIdentity == first.trackIdentity
                      && clip.timelineStartFrame >= 0
                      && clip.timelineEndFrame > clip.timelineStartFrame
              }),
              zip(orderedClips, orderedClips.dropFirst()).allSatisfy({ pair in
                  pair.0.timelineEndFrame <= pair.1.timelineStartFrame
              }),
              subtitles.allSatisfy({ $0.startFrame >= 0 && $0.endFrame > $0.startFrame }),
              case let .success(reorderSnapshot) = NLEClipReorderModePolicy.begin(
                  clipIDs: orderedClips.map(\.id)
              ) else {
            return .failure(
                subtitles.contains(where: { $0.startFrame < 0 || $0.endFrame <= $0.startFrame })
                    ? .invalidSubtitleRange
                    : .invalidClipSet
            )
        }
        let normalizedSelection = selectedClipID.flatMap { id in
            orderedClips.contains(where: { $0.id == id }) ? id : nil
        } ?? orderedClips.first?.id
        let focusFrame = normalizedSelection.flatMap { id in
            orderedClips.first(where: { $0.id == id })?.timelineStartFrame
        } ?? 0
        let normalizedSubtitles = normalizeIdentities(subtitles)
        return .success(NLEClipEditSessionSnapshot(
            sourceClips: clips,
            sourceSubtitles: normalizedSubtitles,
            sourceTransitions: transitions,
            sourceSelectedClipID: normalizedSelection,
            timelineFPS: timelineFPS.isFinite && timelineFPS > 0 ? timelineFPS : 30,
            baseClips: clips,
            baseSubtitles: normalizedSubtitles,
            baseTransitions: transitions,
            reorderSnapshot: reorderSnapshot,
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
        if let materialized = materializedClips(in: updated) {
            updated.focusFrame = materialized.first(where: { $0.id == clipID })?
                .timelineStartFrame ?? updated.focusFrame
        }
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
        guard let materializedClips = materializedClips(in: snapshot),
              let deletedClip = materializedClips.first(where: { $0.id == selectedClipID }),
              let remappedSubtitles = remapSubtitles(
                  snapshot.baseSubtitles,
                  from: snapshot.baseClips,
                  to: materializedClips
              ),
              case let .success(.deleted(deleteResult)) = NLESingleVideoTrackEngine.apply(
                  .delete(clipID: selectedClipID),
                  to: materializedClips,
                  timelineFPS: snapshot.timelineFPS
              ),
              case let .success(reorderSnapshot) = NLEClipReorderModePolicy.begin(
                  clipIDs: deleteResult.clips.filter(\.isVideo).sorted(by: timelineOrder).map(\.id)
              ) else {
            return .failure(.materializationFailed)
        }

        let subtitlesAfterDelete = deleting(
            interval: deletedClip.timelineStartFrame..<deletedClip.timelineEndFrame,
            from: remappedSubtitles
        )
        let retainedTransitions = NLEClipTransitionPlanner.retainingValidTransitions(
            afterReorderingTo: reorderSnapshot.orderedClipIDs,
            transitions: snapshot.baseTransitions
        )
        var updated = snapshot
        updated.baseClips = deleteResult.clips
        updated.baseSubtitles = subtitlesAfterDelete
        updated.baseTransitions = retainedTransitions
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
            selectedClipID: snapshot.sourceSelectedClipID,
            timelineFPS: snapshot.timelineFPS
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
        guard let clips = materializedClips(in: snapshot),
              let subtitles = remapSubtitles(
                  snapshot.baseSubtitles,
                  from: snapshot.baseClips,
                  to: clips
              ) else {
            return .failure(.materializationFailed)
        }
        let orderedIDs = clips.filter(\.isVideo).sorted(by: timelineOrder).map(\.id)
        let transitions = NLEClipTransitionPlanner.retainingValidTransitions(
            afterReorderingTo: orderedIDs,
            transitions: snapshot.baseTransitions
        )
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
            subtitles: normalizeIdentities(subtitles),
            transitions: transitions,
            selectedClipID: selectedClipID,
            focusFrame: focusFrame,
            deletedClipIDs: snapshot.deletedClipIDs,
            removedTransitions: removedTransitions,
            hasChanges: snapshot.hasChanges
        ))
    }

    private static func materializedClips(
        in snapshot: NLEClipEditSessionSnapshot
    ) -> [NLETimelineClip]? {
        var clips = snapshot.baseClips
        for (targetIndex, clipID) in snapshot.orderedClipIDs.enumerated() {
            let currentIDs = clips.filter(\.isVideo).sorted(by: timelineOrder).map(\.id)
            guard let currentIndex = currentIDs.firstIndex(of: clipID) else { return nil }
            guard currentIndex != targetIndex else { continue }
            guard case let .success(.moved(result)) = NLESingleVideoTrackEngine.apply(
                .moveToIndex(clipID: clipID, sameTrackIndex: targetIndex),
                to: clips,
                timelineFPS: snapshot.timelineFPS
            ) else {
                return nil
            }
            clips = result.clips
        }
        return clips
    }

    private struct OwnedSubtitlePiece {
        let slice: NLEClipEditSubtitleSlice
        let clipID: String?
        let localStartFrame: Int
        let localEndFrame: Int
    }

    private static func remapSubtitles(
        _ subtitles: [NLEClipEditSubtitleSlice],
        from previousClips: [NLETimelineClip],
        to updatedClips: [NLETimelineClip]
    ) -> [NLEClipEditSubtitleSlice]? {
        let previous = previousClips.filter(\.isVideo).sorted(by: timelineOrder)
        let updatedByID = Dictionary(
            updatedClips.filter(\.isVideo).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        guard previous.count == updatedByID.count,
              previous.allSatisfy({ updatedByID[$0.id] != nil }) else {
            return nil
        }

        var output: [NLEClipEditSubtitleSlice] = []
        for subtitle in subtitles {
            var pieces: [OwnedSubtitlePiece] = []
            var cursor = subtitle.startFrame
            for clip in previous where clip.timelineStartFrame < subtitle.endFrame {
                guard clip.timelineEndFrame > subtitle.startFrame else { continue }
                if cursor < min(subtitle.endFrame, clip.timelineStartFrame) {
                    pieces.append(OwnedSubtitlePiece(
                        slice: subtitle,
                        clipID: nil,
                        localStartFrame: cursor,
                        localEndFrame: min(subtitle.endFrame, clip.timelineStartFrame)
                    ))
                }
                let overlapStart = max(subtitle.startFrame, clip.timelineStartFrame)
                let overlapEnd = min(subtitle.endFrame, clip.timelineEndFrame)
                if overlapEnd > overlapStart {
                    pieces.append(OwnedSubtitlePiece(
                        slice: subtitle,
                        clipID: clip.id,
                        localStartFrame: overlapStart - clip.timelineStartFrame,
                        localEndFrame: overlapEnd - clip.timelineStartFrame
                    ))
                    cursor = max(cursor, overlapEnd)
                }
            }
            if cursor < subtitle.endFrame {
                pieces.append(OwnedSubtitlePiece(
                    slice: subtitle,
                    clipID: nil,
                    localStartFrame: cursor,
                    localEndFrame: subtitle.endFrame
                ))
            }
            if pieces.isEmpty {
                output.append(subtitle)
                continue
            }
            for (pieceIndex, piece) in pieces.enumerated() {
                let start: Int
                let end: Int
                if let clipID = piece.clipID, let updated = updatedByID[clipID] {
                    start = updated.timelineStartFrame + piece.localStartFrame
                    end = updated.timelineStartFrame + piece.localEndFrame
                } else {
                    start = piece.localStartFrame
                    end = piece.localEndFrame
                }
                guard end > start else { continue }
                output.append(NLEClipEditSubtitleSlice(
                    id: pieceIndex == 0
                        ? piece.slice.id
                        : derivedIdentity(
                            from: piece.slice.id,
                            ordinal: pieceIndex
                        ),
                    sourceSubtitleID: subtitle.sourceSubtitleID,
                    startFrame: start,
                    endFrame: end
                ))
            }
        }
        return normalizeIdentities(output)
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
        return normalizeIdentities(output)
    }

    private static func normalizeIdentities(
        _ subtitles: [NLEClipEditSubtitleSlice]
    ) -> [NLEClipEditSubtitleSlice] {
        let ordered = subtitles.filter { $0.endFrame > $0.startFrame }.sorted {
            if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
            if $0.endFrame != $1.endFrame { return $0.endFrame < $1.endFrame }
            return $0.id.uuidString < $1.id.uuidString
        }
        var usedIDs = Set<UUID>()
        var duplicateOrdinals: [UUID: Int] = [:]
        return ordered.map { subtitle in
            var identity = subtitle.id
            while usedIDs.contains(identity) {
                let ordinal = duplicateOrdinals[subtitle.id, default: 0] + 1
                duplicateOrdinals[subtitle.id] = ordinal
                identity = derivedIdentity(from: subtitle.id, ordinal: ordinal)
            }
            usedIDs.insert(identity)
            return NLEClipEditSubtitleSlice(
                id: identity,
                sourceSubtitleID: subtitle.sourceSubtitleID,
                startFrame: subtitle.startFrame,
                endFrame: subtitle.endFrame
            )
        }
    }

    private static func derivedIdentity(from sourceID: UUID, ordinal: Int) -> UUID {
        let input = Array("\(sourceID.uuidString)#\(ordinal)".utf8)
        func fnv1a(seed: UInt64) -> UInt64 {
            input.reduce(seed) { partial, byte in
                (partial ^ UInt64(byte)) &* 1_099_511_628_211
            }
        }
        let high = fnv1a(seed: 14_695_981_039_346_656_037)
        let low = fnv1a(seed: 7_803_984_229_866_677_507)
        var bytes = Array(repeating: UInt8.zero, count: 16)
        for index in 0..<8 {
            let shift = UInt64((7 - index) * 8)
            bytes[index] = UInt8(truncatingIfNeeded: high >> shift)
            bytes[index + 8] = UInt8(truncatingIfNeeded: low >> shift)
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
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
