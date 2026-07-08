import Foundation
import Testing
@testable import Taption

struct SegmentInteractionInvalidationTests {
    private typealias Core = SegmentInteractionInvalidation
    private typealias State = SegmentInteractionInvalidation.State

    private let a = UUID()
    private let b = UUID()
    private let c = UUID()

    @Test func selectingOneMoreSegmentChangesOnlyThatSegment() {
        let old = State(selected: [a, b])
        let new = State(selected: [a, b, c])
        #expect(Core.changedSegmentIDs(from: old, to: new) == [c])
    }

    @Test func deselectingOneSegmentChangesOnlyThatSegment() {
        let old = State(selected: [a, b, c])
        let new = State(selected: [a, c])
        #expect(Core.changedSegmentIDs(from: old, to: new) == [b])
    }

    @Test func editingMoveChangesPreviousAndNextSegment() {
        let old = State(selected: [a], editing: a)
        let new = State(selected: [a], editing: b)
        #expect(Core.changedSegmentIDs(from: old, to: new) == [a, b])
    }

    @Test func beginEditingChangesOnlyTheEditedSegment() {
        let old = State(selected: [a])
        let new = State(selected: [a], editing: a)
        #expect(Core.changedSegmentIDs(from: old, to: new) == [a])
    }

    @Test func endEditingChangesOnlyTheFormerlyEditedSegment() {
        let old = State(selected: [a], editing: a)
        let new = State(selected: [a])
        #expect(Core.changedSegmentIDs(from: old, to: new) == [a])
    }

    @Test func noChangeInvalidatesNothing() {
        let state = State(selected: [a, b], editing: b)
        #expect(Core.changedSegmentIDs(from: state, to: state).isEmpty)
    }

    @Test func selectingWithinLargeSelectionStaysIsolated() {
        // 300 already-selected segments; selecting one more must touch exactly one.
        var many = Set((0..<300).map { _ in UUID() })
        let old = State(selected: many)
        let added = UUID()
        many.insert(added)
        let new = State(selected: many)
        #expect(Core.changedSegmentIDs(from: old, to: new) == [added])
        #expect(Core.isIsolated(from: old, to: new, within: 1))
    }

    @Test func combinedSelectionAndEditingChangeIsUnionOfDeltas() {
        // deselect b, select c, move editing a -> c
        let old = State(selected: [a, b], editing: a)
        let new = State(selected: [a, c], editing: c)
        // selection symmetric diff = {b, c}; editing change adds {a, c}
        #expect(Core.changedSegmentIDs(from: old, to: new) == [a, b, c])
    }
}
