import TaptionCoreEngine

/// App-facing seam for the package-owned clip reorder session policy.
nonisolated enum NLEClipReorderModeEngineAdapter {
    nonisolated struct Snapshot: Equatable, Sendable {
        fileprivate let packaged: NLEClipReorderModeSnapshot

        var orderedClipIDs: [String] { packaged.orderedClipIDs }
        var canReorder: Bool { packaged.canReorder }
        var hasChanges: Bool { packaged.hasChanges }
        var revision: Int { packaged.revision }
    }

    static func begin(clipIDs: [String]) -> Snapshot? {
        guard case let .success(snapshot) = NLEClipReorderModePolicy.begin(
            clipIDs: clipIDs
        ) else {
            return nil
        }
        return Snapshot(packaged: snapshot)
    }

    static func moving(
        clipID: String,
        to targetIndex: Int,
        expectedRevision: Int,
        in snapshot: Snapshot
    ) -> Snapshot? {
        guard case let .success(updated) = NLEClipReorderModePolicy.moving(
            clipID: clipID,
            to: targetIndex,
            expectedRevision: expectedRevision,
            in: snapshot.packaged
        ) else {
            return nil
        }
        return Snapshot(packaged: updated)
    }
}
