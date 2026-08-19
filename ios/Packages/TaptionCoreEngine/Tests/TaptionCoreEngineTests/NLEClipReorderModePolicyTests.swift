import Testing
@testable import TaptionCoreEngine

@Suite("Clip reorder mode policy")
struct NLEClipReorderModePolicyTests {
    @Test func beginRejectsEmptyAndDuplicateIdentifiers() {
        #expect(NLEClipReorderModePolicy.begin(clipIDs: []) == .failure(.emptyClipSet))
        #expect(
            NLEClipReorderModePolicy.begin(clipIDs: ["a", "a"])
                == .failure(.duplicateClipIdentifier)
        )
    }

    @Test func oneClipSessionIsValidButNotReorderable() throws {
        let snapshot = try NLEClipReorderModePolicy.begin(clipIDs: ["a"]).get()
        #expect(!snapshot.canReorder)
        #expect(!snapshot.hasChanges)
    }

    @Test func fiveClipSessionMovesByStableIdentifier() throws {
        let source = try NLEClipReorderModePolicy.begin(
            clipIDs: ["a", "b", "c", "d", "e"]
        ).get()
        let moved = try NLEClipReorderModePolicy.moving(
            clipID: "b",
            to: 4,
            expectedRevision: source.revision,
            in: source
        ).get()

        #expect(moved.orderedClipIDs == ["a", "c", "d", "e", "b"])
        #expect(moved.sourceClipIDs == source.sourceClipIDs)
        #expect(moved.revision == 1)
        #expect(moved.hasChanges)
    }

    @Test func uniquelyOwnedSessionMutatesItsIndexedPermutationInPlace() throws {
        var snapshot = try NLEClipReorderModePolicy.begin(
            clipIDs: ["a", "b", "c", "d"]
        ).get()
        let firstMove = try NLEClipReorderModePolicy.move(
            clipID: "b",
            to: 3,
            expectedRevision: snapshot.revision,
            in: &snapshot
        ).get()
        #expect(firstMove)
        #expect(snapshot.orderedClipIDs == ["a", "c", "d", "b"])
        #expect(snapshot.revision == 1)

        let identity = try NLEClipReorderModePolicy.move(
            clipID: "b",
            to: 3,
            expectedRevision: snapshot.revision,
            in: &snapshot
        ).get()
        #expect(!identity)
        #expect(snapshot.revision == 1)

        let reverse = try NLEClipReorderModePolicy.move(
            clipID: "b",
            to: 0,
            expectedRevision: snapshot.revision,
            in: &snapshot
        ).get()
        #expect(reverse)
        #expect(snapshot.orderedClipIDs == ["b", "a", "c", "d"])
        #expect(snapshot.revision == 2)
    }

    @Test func sameIndexIsAnIdentityAndDoesNotAdvanceRevision() throws {
        let source = try NLEClipReorderModePolicy.begin(clipIDs: ["a", "b"]).get()
        let unchanged = try NLEClipReorderModePolicy.moving(
            clipID: "b",
            to: 1,
            expectedRevision: source.revision,
            in: source
        ).get()
        #expect(unchanged == source)
    }

    @Test func invalidTargetsAndStaleSamplesFailClosed() throws {
        let source = try NLEClipReorderModePolicy.begin(clipIDs: ["a", "b"]).get()
        #expect(
            NLEClipReorderModePolicy.moving(
                clipID: "missing",
                to: 0,
                expectedRevision: source.revision,
                in: source
            ) == .failure(.missingClipIdentifier)
        )
        #expect(
            NLEClipReorderModePolicy.moving(
                clipID: "a",
                to: 2,
                expectedRevision: source.revision,
                in: source
            ) == .failure(.targetIndexOutOfRange)
        )
        #expect(
            NLEClipReorderModePolicy.moving(
                clipID: "a",
                to: 1,
                expectedRevision: source.revision + 1,
                in: source
            ) == .failure(.staleRevision)
        )
    }

    @Test func malformedStableIDPermutationFailsClosed() {
        var malformed = NLEClipReorderModeSnapshot(
            sourceClipIDs: ["a", "b", "c"],
            orderedClipIDs: ["a", "b", "b"],
            revision: 0
        )
        #expect(
            NLEClipReorderModePolicy.moving(
                clipID: "b",
                to: 0,
                expectedRevision: 0,
                in: malformed
            ) == .failure(.invalidPermutation)
        )
        #expect(
            NLEClipReorderModePolicy.move(
                clipID: "b",
                to: 0,
                expectedRevision: 0,
                in: &malformed
            ) == .failure(.invalidPermutation)
        )
    }

    @Test func cancelRestoresSourceOrder() throws {
        let source = try NLEClipReorderModePolicy.begin(clipIDs: ["a", "b", "c"]).get()
        let moved = try NLEClipReorderModePolicy.moving(
            clipID: "c",
            to: 0,
            expectedRevision: source.revision,
            in: source
        ).get()
        let cancelled = NLEClipReorderModePolicy.cancel(moved)
        #expect(cancelled.orderedClipIDs == source.sourceClipIDs)
        #expect(!cancelled.hasChanges)
        #expect(cancelled.revision == 2)
    }

    @Test func cancelWrapsAChangedMaximumRevisionWithoutOverflow() {
        let snapshot = NLEClipReorderModeSnapshot(
            sourceClipIDs: ["a", "b"],
            orderedClipIDs: ["b", "a"],
            revision: Int.max
        )

        let cancelled = NLEClipReorderModePolicy.cancel(snapshot)

        #expect(cancelled.orderedClipIDs == ["a", "b"])
        #expect(cancelled.revision == 1)
    }
}
