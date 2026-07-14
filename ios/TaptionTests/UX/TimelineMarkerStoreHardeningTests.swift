import Foundation
import Testing
@testable import Taption

// Coverage hardening for TimelineMarker / TimelineMarkerStore.
// New file — does not touch the existing TimelineMarkerStoreTests.
@Suite struct TimelineMarkerStoreHardeningTests {

    // MARK: TimelineMarker value semantics

    @Test func markerClampsNegativeFrameToZero() {
        #expect(TimelineMarker(id: "x", frame: -7).frame == 0)
    }

    @Test func markerHasDefaultLabelAndColor() {
        let marker = TimelineMarker(id: "x", frame: 5)
        #expect(marker.label == "")
        #expect(marker.colorHex == "#FF3B30")
    }

    @Test func markerIsCodableRoundTrip() throws {
        let marker = TimelineMarker(id: "m1", frame: 42, label: "Intro", colorHex: "#123456")
        let data = try JSONEncoder().encode(marker)
        let decoded = try JSONDecoder().decode(TimelineMarker.self, from: data)
        #expect(decoded == marker)
    }

    // MARK: init dedup

    @Test func initKeepsFirstOfSameFrameAfterStableSort() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 10)
        ])
        #expect(store.count == 1)
        #expect(store.markers.first?.id == "a")
    }

    @Test func storesFromDifferentInsertionOrderAreEqual() {
        let a = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 40)
        ])
        let b = TimelineMarkerStore(markers: [
            TimelineMarker(id: "b", frame: 40),
            TimelineMarker(id: "a", frame: 10)
        ])
        #expect(a == b)
    }

    // MARK: adding clamp

    @Test func addingWithZeroTotalFramesClampsToOne() {
        let store = TimelineMarkerStore.empty.adding(frame: 50, id: "z", totalFrames: 0)
        #expect(store.marker(withID: "z")?.frame == 1)
    }

    @Test func addingAtExactTotalFramesBoundaryIsAllowed() {
        let store = TimelineMarkerStore.empty.adding(frame: 100, id: "edge", totalFrames: 100)
        #expect(store.marker(withID: "edge")?.frame == 100)
    }

    @Test func addingTwoFramesThatClampToSameFrameReplaces() {
        let store = TimelineMarkerStore.empty
            .adding(frame: 250, id: "p", totalFrames: 100)
            .adding(frame: 300, id: "q", totalFrames: 100)
        #expect(store.count == 1)
        #expect(store.marker(withID: "p") == nil)
        #expect(store.marker(withID: "q")?.frame == 100)
    }

    // MARK: removing

    @Test func removingAbsentIdIsNoOp() {
        let store = TimelineMarkerStore(markers: [TimelineMarker(id: "a", frame: 10)])
        #expect(store.removing(id: "nope") == store)
    }

    @Test func removingNearestHitRemovesThatMarker() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 40)
        ])
        let next = store.removingNearest(to: 38, maximumDistance: 5)
        #expect(next.marker(withID: "b") == nil)
        #expect(next.count == 1)
    }

    @Test func removingNearestMissIsNoOp() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 40)
        ])
        #expect(store.removingNearest(to: 25, maximumDistance: 5) == store)
    }

    @Test func removingNearestOnEmptyStoreIsNoOp() {
        #expect(TimelineMarkerStore.empty.removingNearest(to: 0, maximumDistance: 100) == .empty)
    }

    // MARK: nearestMarker

    @Test func nearestMarkerTieKeepsLowerFrame() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 30)
        ])
        #expect(store.nearestMarker(to: 20)?.id == "a")
    }

    @Test func nearestMarkerWithoutMaximumDistanceNeverFiltersOut() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 40)
        ])
        #expect(store.nearestMarker(to: 1000)?.id == "b")
    }

    @Test func nearestMarkerDistanceEqualToMaximumIsIncluded() {
        let store = TimelineMarkerStore(markers: [TimelineMarker(id: "b", frame: 40)])
        #expect(store.nearestMarker(to: 35, maximumDistance: 5)?.id == "b")
    }

    @Test func nearestMarkerOnEmptyStoreIsNil() {
        #expect(TimelineMarkerStore.empty.nearestMarker(to: 0, maximumDistance: 100) == nil)
    }

    // MARK: markerAfter / markerBefore

    @Test func markerAfterOnExactFrameWrapsToFirst() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 40)
        ])
        // 40 is not strictly > 40, so it wraps to the first marker.
        #expect(store.markerAfter(frame: 40)?.id == "a")
    }

    @Test func markerBeforeOnExactFrameWrapsToLast() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 40)
        ])
        // 10 is not strictly < 10, so it wraps to the last marker.
        #expect(store.markerBefore(frame: 10)?.id == "b")
    }

    @Test func markerAfterAndBeforeOnEmptyStoreAreNil() {
        #expect(TimelineMarkerStore.empty.markerAfter(frame: 0) == nil)
        #expect(TimelineMarkerStore.empty.markerBefore(frame: 0) == nil)
    }

    @Test func isEmptyAndCountReflectMutations() {
        #expect(TimelineMarkerStore.empty.isEmpty)
        #expect(TimelineMarkerStore.empty.count == 0)
        let store = TimelineMarkerStore.empty.adding(frame: 5, id: "a", totalFrames: 100)
        #expect(!store.isEmpty)
        #expect(store.count == 1)
    }

    @Test func updatingMemoPreservesMarkerIdentityFrameAndColor() {
        let original = TimelineMarker(id: "memo", frame: 25, label: "old", colorHex: "#123456")
        let updated = TimelineMarkerStore(markers: [original]).updatingMemo(id: "memo", memo: "new note")
        #expect(updated.marker(withID: "memo") == TimelineMarker(
            id: "memo",
            frame: 25,
            label: "new note",
            colorHex: "#123456"
        ))
    }

    @Test func updatingMemoBoundsPersistedText() {
        let updated = TimelineMarkerStore(markers: [TimelineMarker(id: "memo", frame: 25)])
            .updatingMemo(id: "memo", memo: String(repeating: "a", count: 2_100))
        #expect(updated.marker(withID: "memo")?.label.count == 2_000)
    }
}
