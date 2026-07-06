import Testing
@testable import Taption

struct TimelineMarkerStoreTests {
    @Test func storesMarkersSortedAndReplacesDuplicateFrames() {
        let store = TimelineMarkerStore.empty
            .adding(frame: 90, id: "m3", label: "Third", totalFrames: 120)
            .adding(frame: 10, id: "m1", label: "First", totalFrames: 120)
            .adding(frame: 90, id: "m3b", label: "Replacement", totalFrames: 120)

        #expect(store.markers.map(\.id) == ["m1", "m3b"])
        #expect(store.marker(withID: "m3") == nil)
        #expect(store.marker(withID: "m3b")?.label == "Replacement")
    }

    @Test func clampsInsertedFramesToTimelineRange() {
        let store = TimelineMarkerStore.empty
            .adding(frame: -5, id: "before", totalFrames: 100)
            .adding(frame: 250, id: "after", totalFrames: 100)

        #expect(store.marker(withID: "before")?.frame == 0)
        #expect(store.marker(withID: "after")?.frame == 100)
    }

    @Test func findsNearestMarkerWithinDistance() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 40)
        ])

        #expect(store.nearestMarker(to: 36, maximumDistance: 5)?.id == "b")
        #expect(store.nearestMarker(to: 25, maximumDistance: 5) == nil)
    }

    @Test func wrapsPreviousAndNextMarkerNavigation() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 40)
        ])

        #expect(store.markerAfter(frame: 12)?.id == "b")
        #expect(store.markerAfter(frame: 50)?.id == "a")
        #expect(store.markerBefore(frame: 38)?.id == "a")
        #expect(store.markerBefore(frame: 5)?.id == "b")
    }
}
