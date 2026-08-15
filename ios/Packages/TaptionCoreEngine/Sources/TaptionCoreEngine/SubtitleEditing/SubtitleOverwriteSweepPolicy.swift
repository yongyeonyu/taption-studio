import Foundation

/// UI- and document-free row consumed by overwrite-sweep calculations.
public struct PackagedSubtitleOverwriteSweepRow: Equatable, Sendable {
    public let id: UUID
    public let sourceIndex: Int
    public let frameRange: PackagedSubtitleSegmentFrameRange
    public let isSilence: Bool

    public init(
        id: UUID,
        sourceIndex: Int,
        frameRange: PackagedSubtitleSegmentFrameRange,
        isSilence: Bool
    ) {
        self.id = id
        self.sourceIndex = sourceIndex
        self.frameRange = frameRange
        self.isSilence = isSilence
    }
}

public struct PackagedSubtitleOverwriteSweepIndex: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public let id: UUID
        public let sourceIndex: Int
        public let frameRange: PackagedSubtitleSegmentFrameRange

        public init(
            id: UUID,
            sourceIndex: Int,
            frameRange: PackagedSubtitleSegmentFrameRange
        ) {
            self.id = id
            self.sourceIndex = sourceIndex
            self.frameRange = frameRange
        }
    }

    public let anchorID: UUID
    public let anchorRange: PackagedSubtitleSegmentFrameRange
    public let anchorEntry: Entry
    public let orderedRealSegments: [Entry]
    public let previousActivationEntries: [Entry]
    public let nextActivationEntries: [Entry]
    public let sourceRevision: UInt64

    public init(
        rows: [PackagedSubtitleOverwriteSweepRow],
        anchorID: UUID,
        fallbackAnchorRange: PackagedSubtitleSegmentFrameRange = .init(
            startFrame: 0,
            endFrame: 1
        )
    ) {
        let resolvedAnchorRange = rows.first(where: { $0.id == anchorID })?
            .frameRange ?? fallbackAnchorRange
        self.anchorID = anchorID
        anchorRange = resolvedAnchorRange
        let ordered = rows.compactMap { row -> Entry? in
            guard !row.isSilence else { return nil }
            return Entry(
                id: row.id,
                sourceIndex: row.sourceIndex,
                frameRange: row.frameRange
            )
        }.sorted(by: Self.isOrderedBefore)
        orderedRealSegments = ordered
        anchorEntry = ordered.first(where: { $0.id == anchorID })
            ?? Entry(
                id: anchorID,
                sourceIndex: .min,
                frameRange: resolvedAnchorRange
            )
        previousActivationEntries = ordered
            .filter {
                $0.id != anchorID
                    && $0.frameRange.startFrame
                        < resolvedAnchorRange.startFrame
            }
            .sorted { lhs, rhs in
                if lhs.frameRange.endFrame == rhs.frameRange.endFrame {
                    return Self.isOrderedBefore(lhs, rhs)
                }
                return lhs.frameRange.endFrame > rhs.frameRange.endFrame
            }
        nextActivationEntries = ordered
            .filter {
                $0.id != anchorID
                    && $0.frameRange.endFrame > resolvedAnchorRange.endFrame
            }
            .sorted { lhs, rhs in
                if lhs.frameRange.startFrame == rhs.frameRange.startFrame {
                    return Self.isOrderedBefore(lhs, rhs)
                }
                return lhs.frameRange.startFrame < rhs.frameRange.startFrame
            }
        sourceRevision = PackagedSubtitleSegmentSourceRevision.resolve(
            orderedRealSegments: ordered
        )
    }

    public static func isOrderedBefore(_ lhs: Entry, _ rhs: Entry) -> Bool {
        if lhs.frameRange.startFrame != rhs.frameRange.startFrame {
            return lhs.frameRange.startFrame < rhs.frameRange.startFrame
        }
        if lhs.sourceIndex != rhs.sourceIndex {
            return lhs.sourceIndex < rhs.sourceIndex
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

public enum PackagedSubtitleOverwriteSweepDirection: Equatable, Sendable {
    case none
    case previous
    case next
}

public struct PackagedSubtitleOverwriteSweepProposal: Equatable, Sendable {
    public let anchorID: UUID
    public let coveredSegmentIDs: [UUID]
    public let selectedSegmentIDs: [UUID]
    public let direction: PackagedSubtitleOverwriteSweepDirection
    public let proposedRange: PackagedSubtitleSegmentFrameRange
    public let sourceRevision: UInt64

    public init(
        anchorID: UUID,
        coveredSegmentIDs: [UUID],
        selectedSegmentIDs: [UUID],
        direction: PackagedSubtitleOverwriteSweepDirection,
        proposedRange: PackagedSubtitleSegmentFrameRange,
        sourceRevision: UInt64
    ) {
        self.anchorID = anchorID
        self.coveredSegmentIDs = coveredSegmentIDs
        self.selectedSegmentIDs = selectedSegmentIDs
        self.direction = direction
        self.proposedRange = proposedRange
        self.sourceRevision = sourceRevision
    }
}

public struct PackagedSubtitleOverwriteSweepResolution: Equatable, Sendable {
    public let proposal: PackagedSubtitleOverwriteSweepProposal?
    public let crossedSegmentIDs: [UUID]
    public let crossedBoundaryFrames: [Int]

    public init(
        proposal: PackagedSubtitleOverwriteSweepProposal?,
        crossedSegmentIDs: [UUID],
        crossedBoundaryFrames: [Int]
    ) {
        self.proposal = proposal
        self.crossedSegmentIDs = crossedSegmentIDs
        self.crossedBoundaryFrames = crossedBoundaryFrames
    }

    public static let empty = PackagedSubtitleOverwriteSweepResolution(
        proposal: nil,
        crossedSegmentIDs: [],
        crossedBoundaryFrames: []
    )
}

/// Mutable, timer-free state for one overwrite drag. The immutable index owns
/// all sorting; each update changes only the crossed prefix delta.
public struct PackagedSubtitleOverwriteSweepState: Equatable, Sendable {
    public fileprivate(set) var direction:
        PackagedSubtitleOverwriteSweepDirection = .none
    fileprivate var previousActiveCount = 0
    fileprivate var nextActiveCount = 0
    fileprivate var crossedEntries:
        [PackagedSubtitleOverwriteSweepIndex.Entry] = []
    public fileprivate(set) var crossedSegmentIDs: [UUID] = []
    public fileprivate(set) var crossedSegmentIDSet: Set<UUID> = []
    public fileprivate(set) var crossedBoundaryFrames: [Int] = []
    public fileprivate(set) var addedSegmentIDs: [UUID] = []
    public fileprivate(set) var removedSegmentIDs: [UUID] = []
    public fileprivate(set) var addedBoundaryFrames: [Int] = []
    public fileprivate(set) var removedBoundaryFrames: [Int] = []
    public fileprivate(set) var proposalBuildCount = 0
    private var seamFrameReferenceCounts: [Int: Int] = [:]

    public init() {}

    public mutating func clear() {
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

    fileprivate mutating func prepareForUpdate() {
        addedSegmentIDs.removeAll(keepingCapacity: true)
        removedSegmentIDs.removeAll(keepingCapacity: true)
        addedBoundaryFrames.removeAll(keepingCapacity: true)
        removedBoundaryFrames.removeAll(keepingCapacity: true)
    }

    fileprivate mutating func changeDirection(
        to newDirection: PackagedSubtitleOverwriteSweepDirection
    ) {
        guard direction != newDirection else { return }
        clearActiveEntries(recordingDelta: true)
        previousActiveCount = 0
        nextActiveCount = 0
        direction = newDirection
    }

    fileprivate mutating func add(
        _ entry: PackagedSubtitleOverwriteSweepIndex.Entry,
        seamFrame: Int
    ) {
        guard crossedSegmentIDSet.insert(entry.id).inserted else { return }
        let insertionIndex = orderedInsertionIndex(for: entry)
        crossedEntries.insert(entry, at: insertionIndex)
        crossedSegmentIDs.insert(entry.id, at: insertionIndex)
        addedSegmentIDs.append(entry.id)
        let priorCount = seamFrameReferenceCounts[seamFrame] ?? 0
        seamFrameReferenceCounts[seamFrame] = priorCount + 1
        guard priorCount == 0 else { return }
        let seamIndex = boundaryInsertionIndex(for: seamFrame)
        crossedBoundaryFrames.insert(seamFrame, at: seamIndex)
        addedBoundaryFrames.append(seamFrame)
    }

    fileprivate mutating func remove(
        _ entry: PackagedSubtitleOverwriteSweepIndex.Entry,
        seamFrame: Int
    ) {
        guard crossedSegmentIDSet.remove(entry.id) != nil else { return }
        if let index = crossedEntries.firstIndex(where: { $0.id == entry.id }) {
            crossedEntries.remove(at: index)
            crossedSegmentIDs.remove(at: index)
        }
        removedSegmentIDs.append(entry.id)
        let remaining = max(
            0,
            (seamFrameReferenceCounts[seamFrame] ?? 1) - 1
        )
        if remaining > 0 {
            seamFrameReferenceCounts[seamFrame] = remaining
            return
        }
        seamFrameReferenceCounts.removeValue(forKey: seamFrame)
        if let index = crossedBoundaryFrames.firstIndex(of: seamFrame) {
            crossedBoundaryFrames.remove(at: index)
        }
        removedBoundaryFrames.append(seamFrame)
    }

    fileprivate mutating func coalesceDelta() {
        let unchangedIDs = Set(addedSegmentIDs).intersection(removedSegmentIDs)
        addedSegmentIDs.removeAll(where: unchangedIDs.contains)
        removedSegmentIDs.removeAll(where: unchangedIDs.contains)
        let unchangedFrames = Set(addedBoundaryFrames)
            .intersection(removedBoundaryFrames)
        addedBoundaryFrames.removeAll(where: unchangedFrames.contains)
        removedBoundaryFrames.removeAll(where: unchangedFrames.contains)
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
        for entry: PackagedSubtitleOverwriteSweepIndex.Entry
    ) -> Int {
        var lower = 0
        var upper = crossedEntries.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if PackagedSubtitleOverwriteSweepIndex.isOrderedBefore(
                crossedEntries[middle],
                entry
            ) {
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

public enum PackagedSubtitleSegmentSourceRevision {
    private static let offsetBasis: UInt64 = 14_695_981_039_346_656_037
    private static let prime: UInt64 = 1_099_511_628_211

    public static func resolve(
        rows: [PackagedSubtitleOverwriteSweepRow]
    ) -> UInt64 {
        let ordered = rows.compactMap { row ->
            PackagedSubtitleOverwriteSweepIndex.Entry? in
            guard !row.isSilence else { return nil }
            return .init(
                id: row.id,
                sourceIndex: row.sourceIndex,
                frameRange: row.frameRange
            )
        }.sorted(by: PackagedSubtitleOverwriteSweepIndex.isOrderedBefore)
        return resolve(orderedRealSegments: ordered)
    }

    fileprivate static func resolve(
        orderedRealSegments: [PackagedSubtitleOverwriteSweepIndex.Entry]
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
            mix(UInt64(bitPattern: Int64(entry.frameRange.startFrame)))
            mix(UInt64(bitPattern: Int64(entry.frameRange.endFrame)))
        }
        return hash
    }
}

public enum PackagedSubtitleOverwriteSweepPolicy {
    public static func update(
        index: PackagedSubtitleOverwriteSweepIndex,
        state: inout PackagedSubtitleOverwriteSweepState,
        targetRange: PackagedSubtitleSegmentFrameRange
    ) -> PackagedSubtitleOverwriteSweepResolution {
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
            applyPreviousDelta(
                index: index,
                state: &state,
                desiredCount: previousActiveCount(
                    entries: index.previousActivationEntries,
                    targetStartFrame: targetRange.startFrame
                )
            )
        case .next:
            applyNextDelta(
                index: index,
                state: &state,
                desiredCount: nextActiveCount(
                    entries: index.nextActivationEntries,
                    targetEndFrame: targetRange.endFrame
                )
            )
        }
        state.coalesceDelta()
        return .init(
            proposal: nil,
            crossedSegmentIDs: state.crossedSegmentIDs,
            crossedBoundaryFrames: state.crossedBoundaryFrames
        )
    }

    public static func finish(
        index: PackagedSubtitleOverwriteSweepIndex,
        state: inout PackagedSubtitleOverwriteSweepState,
        targetRange: PackagedSubtitleSegmentFrameRange
    ) -> PackagedSubtitleOverwriteSweepResolution {
        _ = update(index: index, state: &state, targetRange: targetRange)
        guard !state.crossedEntries.isEmpty,
              state.direction != .none else {
            return .init(
                proposal: nil,
                crossedSegmentIDs: state.crossedSegmentIDs,
                crossedBoundaryFrames: state.crossedBoundaryFrames
            )
        }
        let selectedIDs = (state.crossedEntries + [index.anchorEntry])
            .sorted(by: PackagedSubtitleOverwriteSweepIndex.isOrderedBefore)
            .map(\.id)
        let proposal = PackagedSubtitleOverwriteSweepProposal(
            anchorID: index.anchorID,
            coveredSegmentIDs: state.crossedSegmentIDs,
            selectedSegmentIDs: selectedIDs,
            direction: state.direction,
            proposedRange: targetRange,
            sourceRevision: index.sourceRevision
        )
        state.proposalBuildCount += 1
        return .init(
            proposal: proposal,
            crossedSegmentIDs: state.crossedSegmentIDs,
            crossedBoundaryFrames: state.crossedBoundaryFrames
        )
    }

    private static func direction(
        sourceRange: PackagedSubtitleSegmentFrameRange,
        targetRange: PackagedSubtitleSegmentFrameRange
    ) -> PackagedSubtitleOverwriteSweepDirection {
        if targetRange.startFrame < sourceRange.startFrame { return .previous }
        if targetRange.endFrame > sourceRange.endFrame { return .next }
        return .none
    }

    private static func applyPreviousDelta(
        index: PackagedSubtitleOverwriteSweepIndex,
        state: inout PackagedSubtitleOverwriteSweepState,
        desiredCount: Int
    ) {
        let currentCount = state.previousActiveCount
        if desiredCount > currentCount {
            for entry in index.previousActivationEntries[currentCount..<desiredCount] {
                state.add(entry, seamFrame: entry.frameRange.endFrame)
            }
        } else if desiredCount < currentCount {
            for entry in index.previousActivationEntries[desiredCount..<currentCount] {
                state.remove(entry, seamFrame: entry.frameRange.endFrame)
            }
        }
        state.previousActiveCount = desiredCount
    }

    private static func applyNextDelta(
        index: PackagedSubtitleOverwriteSweepIndex,
        state: inout PackagedSubtitleOverwriteSweepState,
        desiredCount: Int
    ) {
        let currentCount = state.nextActiveCount
        if desiredCount > currentCount {
            for entry in index.nextActivationEntries[currentCount..<desiredCount] {
                state.add(entry, seamFrame: entry.frameRange.startFrame)
            }
        } else if desiredCount < currentCount {
            for entry in index.nextActivationEntries[desiredCount..<currentCount] {
                state.remove(entry, seamFrame: entry.frameRange.startFrame)
            }
        }
        state.nextActiveCount = desiredCount
    }

    private static func previousActiveCount(
        entries: [PackagedSubtitleOverwriteSweepIndex.Entry],
        targetStartFrame: Int
    ) -> Int {
        var lower = 0
        var upper = entries.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if entries[middle].frameRange.endFrame > targetStartFrame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    private static func nextActiveCount(
        entries: [PackagedSubtitleOverwriteSweepIndex.Entry],
        targetEndFrame: Int
    ) -> Int {
        var lower = 0
        var upper = entries.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if entries[middle].frameRange.startFrame < targetEndFrame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }
}
