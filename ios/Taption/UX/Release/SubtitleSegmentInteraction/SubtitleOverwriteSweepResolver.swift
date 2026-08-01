import Foundation

struct SubtitleOverwriteSweepResolution: Equatable, Sendable {
    let proposal: SubtitleSegmentMergeProposal?
    let crossedSegmentIDs: [UUID]
    let crossedBoundaryFrames: [Int]

    static let empty = SubtitleOverwriteSweepResolution(
        proposal: nil,
        crossedSegmentIDs: [],
        crossedBoundaryFrames: []
    )
}

nonisolated struct SubtitleOverwriteSweepIndex: Equatable, Sendable {
    struct Entry: Equatable, Sendable {
        let id: UUID
        let sourceIndex: Int
        let range: SubtitleBoundaryFrameRange
    }

    let anchorID: UUID
    let anchorRange: SubtitleBoundaryFrameRange
    let anchorEntry: Entry
    let orderedRealSegments: [Entry]
    /// Sorted once at drag begin by decreasing end frame. Moving left only
    /// changes the active prefix bound.
    let previousActivationEntries: [Entry]
    /// Sorted once at drag begin by increasing start frame. Moving right only
    /// changes the active prefix bound.
    let nextActivationEntries: [Entry]
    let sourceRevision: UInt64

    init(
        source: [SubtitleSegment],
        segmentID: UUID,
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) {
        let resolvedAnchorRange = sourceFrameRanges[segmentID]
            ?? SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 1)
        anchorID = segmentID
        anchorRange = resolvedAnchorRange
        let ordered = source.compactMap { segment in
            guard !segment.isGap,
                  let range = sourceFrameRanges[segment.id] else {
                return nil
            }
            return Entry(
                id: segment.id,
                sourceIndex: segment.index,
                range: range
            )
        }.sorted(by: Self.isOrderedBefore)
        orderedRealSegments = ordered
        anchorEntry = ordered.first(where: { $0.id == segmentID })
            ?? Entry(
                id: segmentID,
                sourceIndex: Int.min,
                range: resolvedAnchorRange
            )
        previousActivationEntries = ordered
            .filter { entry in
                entry.id != segmentID
                    && entry.range.startFrame < resolvedAnchorRange.startFrame
            }
            .sorted { lhs, rhs in
                if lhs.range.endFrame == rhs.range.endFrame {
                    return Self.isOrderedBefore(lhs, rhs)
                }
                return lhs.range.endFrame > rhs.range.endFrame
            }
        nextActivationEntries = ordered
            .filter { entry in
                entry.id != segmentID
                    && entry.range.endFrame > resolvedAnchorRange.endFrame
            }
            .sorted { lhs, rhs in
                if lhs.range.startFrame == rhs.range.startFrame {
                    return Self.isOrderedBefore(lhs, rhs)
                }
                return lhs.range.startFrame < rhs.range.startFrame
            }
        sourceRevision = SubtitleSegmentUXSourceRevision.resolve(
            orderedRealSegments: ordered
        )
    }

    static func isOrderedBefore(_ lhs: Entry, _ rhs: Entry) -> Bool {
        if lhs.range.startFrame != rhs.range.startFrame {
            return lhs.range.startFrame < rhs.range.startFrame
        }
        if lhs.sourceIndex != rhs.sourceIndex {
            return lhs.sourceIndex < rhs.sourceIndex
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

enum SubtitleOverwriteSweepDirection: Equatable, Sendable {
    case none
    case previous
    case next
}

/// Mutable drag-local state. The sorted source index never changes after begin;
/// each input frame adjusts only the candidate-prefix bounds and the entries
/// that were actually crossed or uncrossed since the previous frame.
struct SubtitleOverwriteSweepState: Equatable, Sendable {
    private(set) var direction: SubtitleOverwriteSweepDirection = .none
    fileprivate(set) var previousActiveCount = 0
    fileprivate(set) var nextActiveCount = 0
    private(set) var crossedEntries: [SubtitleOverwriteSweepIndex.Entry] = []
    private(set) var crossedSegmentIDs: [UUID] = []
    private(set) var crossedSegmentIDSet: Set<UUID> = []
    private(set) var crossedBoundaryFrames: [Int] = []
    private(set) var addedSegmentIDs: [UUID] = []
    private(set) var removedSegmentIDs: [UUID] = []
    private(set) var addedBoundaryFrames: [Int] = []
    private(set) var removedBoundaryFrames: [Int] = []
    private(set) var proposalBuildCount = 0

    private var seamFrameReferenceCounts: [Int: Int] = [:]

    mutating func prepareForUpdate() {
        addedSegmentIDs.removeAll(keepingCapacity: true)
        removedSegmentIDs.removeAll(keepingCapacity: true)
        addedBoundaryFrames.removeAll(keepingCapacity: true)
        removedBoundaryFrames.removeAll(keepingCapacity: true)
    }

    mutating func changeDirection(to newDirection: SubtitleOverwriteSweepDirection) {
        guard direction != newDirection else { return }
        clearActiveEntries(recordingDelta: true)
        previousActiveCount = 0
        nextActiveCount = 0
        direction = newDirection
    }

    mutating func add(
        _ entry: SubtitleOverwriteSweepIndex.Entry,
        seamFrame: Int
    ) {
        guard crossedSegmentIDSet.insert(entry.id).inserted else { return }
        let insertionIndex = orderedInsertionIndex(for: entry)
        crossedEntries.insert(entry, at: insertionIndex)
        crossedSegmentIDs.insert(entry.id, at: insertionIndex)
        addedSegmentIDs.append(entry.id)

        let previousCount = seamFrameReferenceCounts[seamFrame] ?? 0
        seamFrameReferenceCounts[seamFrame] = previousCount + 1
        guard previousCount == 0 else { return }
        let seamIndex = boundaryInsertionIndex(for: seamFrame)
        crossedBoundaryFrames.insert(seamFrame, at: seamIndex)
        addedBoundaryFrames.append(seamFrame)
    }

    mutating func remove(
        _ entry: SubtitleOverwriteSweepIndex.Entry,
        seamFrame: Int
    ) {
        guard crossedSegmentIDSet.remove(entry.id) != nil else { return }
        if let removalIndex = crossedEntries.firstIndex(where: { $0.id == entry.id }) {
            crossedEntries.remove(at: removalIndex)
            crossedSegmentIDs.remove(at: removalIndex)
        }
        removedSegmentIDs.append(entry.id)

        let remainingCount = max(0, (seamFrameReferenceCounts[seamFrame] ?? 1) - 1)
        if remainingCount > 0 {
            seamFrameReferenceCounts[seamFrame] = remainingCount
            return
        }
        seamFrameReferenceCounts.removeValue(forKey: seamFrame)
        if let seamIndex = crossedBoundaryFrames.firstIndex(of: seamFrame) {
            crossedBoundaryFrames.remove(at: seamIndex)
        }
        removedBoundaryFrames.append(seamFrame)
    }

    mutating func clear() {
        direction = .none
        previousActiveCount = 0
        nextActiveCount = 0
        crossedEntries.removeAll(keepingCapacity: true)
        crossedSegmentIDs.removeAll(keepingCapacity: true)
        crossedSegmentIDSet.removeAll(keepingCapacity: true)
        crossedBoundaryFrames.removeAll(keepingCapacity: true)
        seamFrameReferenceCounts.removeAll(keepingCapacity: true)
        prepareForUpdate()
        proposalBuildCount = 0
    }

    mutating func recordProposalBuild() {
        proposalBuildCount += 1
    }

    mutating func coalesceDelta() {
        let unchangedIDs = Set(addedSegmentIDs).intersection(removedSegmentIDs)
        if !unchangedIDs.isEmpty {
            addedSegmentIDs.removeAll(where: unchangedIDs.contains)
            removedSegmentIDs.removeAll(where: unchangedIDs.contains)
        }
        let unchangedFrames = Set(addedBoundaryFrames).intersection(removedBoundaryFrames)
        if !unchangedFrames.isEmpty {
            addedBoundaryFrames.removeAll(where: unchangedFrames.contains)
            removedBoundaryFrames.removeAll(where: unchangedFrames.contains)
        }
    }

    private mutating func clearActiveEntries(recordingDelta: Bool) {
        if recordingDelta {
            removedSegmentIDs.append(contentsOf: crossedSegmentIDs)
            removedBoundaryFrames.append(contentsOf: crossedBoundaryFrames)
        }
        crossedEntries.removeAll(keepingCapacity: true)
        crossedSegmentIDs.removeAll(keepingCapacity: true)
        crossedSegmentIDSet.removeAll(keepingCapacity: true)
        crossedBoundaryFrames.removeAll(keepingCapacity: true)
        seamFrameReferenceCounts.removeAll(keepingCapacity: true)
    }

    private func orderedInsertionIndex(
        for entry: SubtitleOverwriteSweepIndex.Entry
    ) -> Int {
        var lower = 0
        var upper = crossedEntries.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if SubtitleOverwriteSweepIndex.isOrderedBefore(crossedEntries[middle], entry) {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    private func boundaryInsertionIndex(for frame: Int) -> Int {
        var lower = 0
        var upper = crossedBoundaryFrames.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if crossedBoundaryFrames[middle] < frame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }
}

nonisolated enum SubtitleSegmentUXSourceRevision {
    private static let offsetBasis: UInt64 = 14_695_981_039_346_656_037
    private static let prime: UInt64 = 1_099_511_628_211

    static func resolve(
        source: [SubtitleSegment],
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> UInt64 {
        let ordered = source.compactMap { segment in
            guard !segment.isGap,
                  let range = sourceFrameRanges[segment.id] else {
                return nil
            }
            return SubtitleOverwriteSweepIndex.Entry(
                id: segment.id,
                sourceIndex: segment.index,
                range: range
            )
        }.sorted(by: SubtitleOverwriteSweepIndex.isOrderedBefore)
        return resolve(orderedRealSegments: ordered)
    }

    static func resolve(
        orderedRealSegments: [SubtitleOverwriteSweepIndex.Entry]
    ) -> UInt64 {
        var hash = offsetBasis
        func mix(_ value: UInt64) {
            hash ^= value
            hash &*= prime
        }
        mix(UInt64(orderedRealSegments.count))
        for entry in orderedRealSegments {
            for byte in entry.id.uuidString.utf8 {
                mix(UInt64(byte))
            }
            mix(UInt64(bitPattern: Int64(entry.range.startFrame)))
            mix(UInt64(bitPattern: Int64(entry.range.endFrame)))
        }
        return hash
    }
}

/// Updates the yellow-arrow overwrite sweep from the drag-begin index. Gap
/// rows affect the target frame but never enter either activation index.
enum SubtitleOverwriteSweepResolver {
    static func update(
        index: SubtitleOverwriteSweepIndex,
        state: inout SubtitleOverwriteSweepState,
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleOverwriteSweepResolution {
        state.prepareForUpdate()
        let direction = direction(
            sourceRange: index.anchorRange,
            targetRange: targetRange
        )
        state.changeDirection(to: direction)

        switch direction {
        case .none:
            break
        case .previous:
            let desiredCount = previousActiveCount(
                entries: index.previousActivationEntries,
                targetStartFrame: targetRange.startFrame
            )
            applyPreviousDelta(
                index: index,
                state: &state,
                desiredCount: desiredCount
            )
        case .next:
            let desiredCount = nextActiveCount(
                entries: index.nextActivationEntries,
                targetEndFrame: targetRange.endFrame
            )
            applyNextDelta(
                index: index,
                state: &state,
                desiredCount: desiredCount
            )
        }

        state.coalesceDelta()
        return SubtitleOverwriteSweepResolution(
            proposal: nil,
            crossedSegmentIDs: state.crossedSegmentIDs,
            crossedBoundaryFrames: state.crossedBoundaryFrames
        )
    }

    static func finish(
        index: SubtitleOverwriteSweepIndex,
        state: inout SubtitleOverwriteSweepState,
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleOverwriteSweepResolution {
        _ = update(index: index, state: &state, targetRange: targetRange)
        guard !state.crossedEntries.isEmpty else {
            return SubtitleOverwriteSweepResolution(
                proposal: nil,
                crossedSegmentIDs: state.crossedSegmentIDs,
                crossedBoundaryFrames: state.crossedBoundaryFrames
            )
        }

        let target: SubtitleSegmentMergeProposal.Target
        switch state.direction {
        case .previous:
            target = .previous
        case .next:
            target = .next
        case .none:
            return .empty
        }
        let selectedIDs = (state.crossedEntries + [index.anchorEntry])
            .sorted(by: SubtitleOverwriteSweepIndex.isOrderedBefore)
            .map(\.id)
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: selectedIDs.first ?? index.anchorID,
            rightSegmentID: selectedIDs.last ?? index.anchorID,
            keepSegmentID: index.anchorID,
            coveredSegmentIDs: state.crossedSegmentIDs,
            selectedSegmentIDs: selectedIDs,
            draggedSegmentID: index.anchorID,
            target: target,
            proposedStartFrame: targetRange.startFrame,
            proposedEndFrame: targetRange.endFrame,
            presentation: .overwriteSweep,
            sourceRevision: index.sourceRevision
        )
        state.recordProposalBuild()
        return SubtitleOverwriteSweepResolution(
            proposal: proposal,
            crossedSegmentIDs: state.crossedSegmentIDs,
            crossedBoundaryFrames: state.crossedBoundaryFrames
        )
    }

    private static func direction(
        sourceRange: SubtitleBoundaryFrameRange,
        targetRange: SubtitleBoundaryFrameRange
    ) -> SubtitleOverwriteSweepDirection {
        if targetRange.startFrame < sourceRange.startFrame {
            return .previous
        }
        if targetRange.endFrame > sourceRange.endFrame {
            return .next
        }
        return .none
    }

    private static func applyPreviousDelta(
        index: SubtitleOverwriteSweepIndex,
        state: inout SubtitleOverwriteSweepState,
        desiredCount: Int
    ) {
        let currentCount = state.previousActiveCount
        if desiredCount > currentCount {
            for entry in index.previousActivationEntries[currentCount..<desiredCount] {
                state.add(entry, seamFrame: entry.range.endFrame)
            }
        } else if desiredCount < currentCount {
            for entry in index.previousActivationEntries[desiredCount..<currentCount] {
                state.remove(entry, seamFrame: entry.range.endFrame)
            }
        }
        state.previousActiveCount = desiredCount
    }

    private static func applyNextDelta(
        index: SubtitleOverwriteSweepIndex,
        state: inout SubtitleOverwriteSweepState,
        desiredCount: Int
    ) {
        let currentCount = state.nextActiveCount
        if desiredCount > currentCount {
            for entry in index.nextActivationEntries[currentCount..<desiredCount] {
                state.add(entry, seamFrame: entry.range.startFrame)
            }
        } else if desiredCount < currentCount {
            for entry in index.nextActivationEntries[desiredCount..<currentCount] {
                state.remove(entry, seamFrame: entry.range.startFrame)
            }
        }
        state.nextActiveCount = desiredCount
    }

    private static func previousActiveCount(
        entries: [SubtitleOverwriteSweepIndex.Entry],
        targetStartFrame: Int
    ) -> Int {
        var lower = 0
        var upper = entries.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if entries[middle].range.endFrame > targetStartFrame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    private static func nextActiveCount(
        entries: [SubtitleOverwriteSweepIndex.Entry],
        targetEndFrame: Int
    ) -> Int {
        var lower = 0
        var upper = entries.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if entries[middle].range.startFrame < targetEndFrame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }
}
