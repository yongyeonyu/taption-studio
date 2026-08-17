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
    public let orderedClipIDs: [String]
    public let revision: Int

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
        guard expectedRevision == snapshot.revision else {
            return .failure(.staleRevision)
        }
        guard isValidPermutation(snapshot) else {
            return .failure(.invalidPermutation)
        }
        guard let sourceIndex = snapshot.orderedClipIDs.firstIndex(of: clipID) else {
            return .failure(.missingClipIdentifier)
        }
        guard snapshot.orderedClipIDs.indices.contains(targetIndex) else {
            return .failure(.targetIndexOutOfRange)
        }
        guard sourceIndex != targetIndex else { return .success(snapshot) }

        var reordered = snapshot.orderedClipIDs
        let movedID = reordered.remove(at: sourceIndex)
        reordered.insert(movedID, at: targetIndex)
        return .success(NLEClipReorderModeSnapshot(
            sourceClipIDs: snapshot.sourceClipIDs,
            orderedClipIDs: reordered,
            revision: snapshot.revision + 1
        ))
    }

    public static func cancel(
        _ snapshot: NLEClipReorderModeSnapshot
    ) -> NLEClipReorderModeSnapshot {
        NLEClipReorderModeSnapshot(
            sourceClipIDs: snapshot.sourceClipIDs,
            orderedClipIDs: snapshot.sourceClipIDs,
            revision: snapshot.revision + (snapshot.hasChanges ? 1 : 0)
        )
    }

    private static func isValidPermutation(
        _ snapshot: NLEClipReorderModeSnapshot
    ) -> Bool {
        guard !snapshot.sourceClipIDs.isEmpty,
              Set(snapshot.sourceClipIDs).count == snapshot.sourceClipIDs.count,
              snapshot.orderedClipIDs.count == snapshot.sourceClipIDs.count,
              Set(snapshot.orderedClipIDs) == Set(snapshot.sourceClipIDs) else {
            return false
        }
        return true
    }
}
