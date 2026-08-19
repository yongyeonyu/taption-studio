import Foundation

public enum NLEClipReorderModeFailure: Error, Equatable, Sendable {
    case emptyClipSet
    case duplicateClipIdentifier
    case invalidPermutation
    case missingClipIdentifier
    case targetIndexOutOfRange
    case staleRevision
}

/// UI-free source of truth for one thumbnail reorder session.
///
/// The snapshot owns only stable identifiers. Frame remapping and document
/// publication remain with the NLE edit owner, and callers must apply a
/// confirmed order in one document transaction.
public struct NLEClipReorderModeSnapshot: Equatable, Sendable {
    public let sourceClipIDs: [String]
    public fileprivate(set) var orderedClipIDs: [String]
    public fileprivate(set) var revision: Int
    fileprivate var orderedIndexByClipID: [String: Int]
    fileprivate let isValidPermutation: Bool

    public var canReorder: Bool { orderedClipIDs.count > 1 }
    public var hasChanges: Bool { orderedClipIDs != sourceClipIDs }

    public init(
        sourceClipIDs: [String],
        orderedClipIDs: [String],
        revision: Int
    ) {
        self.sourceClipIDs = sourceClipIDs
        self.orderedClipIDs = orderedClipIDs
        self.revision = revision
        orderedIndexByClipID = Dictionary(
            orderedClipIDs.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        let sourceIDSet = Set(sourceClipIDs)
        isValidPermutation = !sourceClipIDs.isEmpty
            && sourceIDSet.count == sourceClipIDs.count
            && orderedClipIDs.count == sourceClipIDs.count
            && orderedIndexByClipID.count == orderedClipIDs.count
            && Set(orderedClipIDs) == sourceIDSet
    }
}

public enum NLEClipReorderModePolicy {
    public static func begin(
        clipIDs: [String]
    ) -> Result<NLEClipReorderModeSnapshot, NLEClipReorderModeFailure> {
        guard !clipIDs.isEmpty else { return .failure(.emptyClipSet) }
        guard Set(clipIDs).count == clipIDs.count else {
            return .failure(.duplicateClipIdentifier)
        }
        return .success(NLEClipReorderModeSnapshot(
            sourceClipIDs: clipIDs,
            orderedClipIDs: clipIDs,
            revision: 0
        ))
    }

    public static func moving(
        clipID: String,
        to targetIndex: Int,
        expectedRevision: Int,
        in snapshot: NLEClipReorderModeSnapshot
    ) -> Result<NLEClipReorderModeSnapshot, NLEClipReorderModeFailure> {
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

    /// Mutates one uniquely owned reorder session in place.
    ///
    /// The app's 240 Hz input path owns a single snapshot for the lifetime of
    /// the gesture. Keeping its stable-ID index and permutation buffer inside
    /// that value removes full-set validation, linear ID lookup and a fresh
    /// array allocation from every pointer sample. The immutable `moving` API
    /// remains available for value-oriented clients.
    public static func move(
        clipID: String,
        to targetIndex: Int,
        expectedRevision: Int,
        in snapshot: inout NLEClipReorderModeSnapshot
    ) -> Result<Bool, NLEClipReorderModeFailure> {
        guard expectedRevision == snapshot.revision else {
            return .failure(.staleRevision)
        }
        guard snapshot.isValidPermutation else {
            return .failure(.invalidPermutation)
        }
        guard let sourceIndex = snapshot.orderedIndexByClipID[clipID] else {
            return .failure(.missingClipIdentifier)
        }
        guard snapshot.orderedClipIDs.indices.contains(targetIndex) else {
            return .failure(.targetIndexOutOfRange)
        }
        guard sourceIndex != targetIndex else { return .success(false) }

        let movedID = snapshot.orderedClipIDs.remove(at: sourceIndex)
        snapshot.orderedClipIDs.insert(movedID, at: targetIndex)
        for index in min(sourceIndex, targetIndex)...max(sourceIndex, targetIndex) {
            snapshot.orderedIndexByClipID[snapshot.orderedClipIDs[index]] = index
        }
        snapshot.revision = snapshot.revision == Int.max
            ? 1
            : snapshot.revision + 1
        return .success(true)
    }

    public static func cancel(
        _ snapshot: NLEClipReorderModeSnapshot
    ) -> NLEClipReorderModeSnapshot {
        let cancelledRevision: Int
        if snapshot.hasChanges {
            cancelledRevision = snapshot.revision == Int.max
                ? 1
                : snapshot.revision + 1
        } else {
            cancelledRevision = snapshot.revision
        }
        return NLEClipReorderModeSnapshot(
            sourceClipIDs: snapshot.sourceClipIDs,
            orderedClipIDs: snapshot.sourceClipIDs,
            revision: cancelledRevision
        )
    }

}
