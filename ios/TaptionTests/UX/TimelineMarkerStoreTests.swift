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

    @Test func findsLastPlaybackMarkerInsideHalfOpenCrossingRange() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "a", frame: 10),
            TimelineMarker(id: "b", frame: 20),
            TimelineMarker(id: "c", frame: 30)
        ])

        #expect(store.lastMarker(after: 9, through: 20)?.id == "b")
        #expect(store.lastMarker(after: 10, through: 20)?.id == "b")
        #expect(store.lastMarker(after: 20, through: 20) == nil)
        #expect(store.lastMarker(after: 20, through: 29) == nil)
        #expect(store.lastMarker(after: 20, through: 30)?.id == "c")
    }

    @Test func updatingMemoWritesBothFieldsIndependently() {
        // Owner (07-18 round 2): a marker holds a memo AND a chapter title.
        let store = TimelineMarkerStore(markers: [TimelineMarker(id: "a", frame: 10)])
            .updatingMemo(id: "a", memo: "private note", chapterTitle: "Intro")

        #expect(store.marker(withID: "a")?.label == "private note")
        #expect(store.marker(withID: "a")?.chapterTitle == "Intro")
        #expect(store.marker(withID: "a")?.hasChapterTitle == true)

        // Omitting the chapter keeps it (memo-only edits).
        let memoEdited = store.updatingMemo(id: "a", memo: "note v2")
        #expect(memoEdited.marker(withID: "a")?.chapterTitle == "Intro")
        #expect(memoEdited.marker(withID: "a")?.label == "note v2")
    }

    @Test func movingPreservesIdentityAndContentAtTheExactDestinationFrame() {
        let marker = TimelineMarker(
            id: "move",
            frame: 10,
            label: " memo ",
            colorHex: "#123456",
            chapterTitle: " Chapter "
        )
        let result = TimelineMarkerStore(markers: [marker]).moving(
            id: marker.id,
            toFrame: 80,
            totalFrames: 120
        )

        #expect(result.result == .moved)
        #expect(result.store.marker(withID: marker.id)?.frame == 80)
        #expect(result.store.marker(withID: marker.id)?.label == marker.label)
        #expect(result.store.marker(withID: marker.id)?.chapterTitle == marker.chapterTitle)
        #expect(result.store.marker(withID: marker.id)?.colorHex == marker.colorHex)
    }

    @Test func movingNeverReplacesAnOccupiedDestination() {
        let store = TimelineMarkerStore(markers: [
            TimelineMarker(id: "source", frame: 10, label: "source"),
            TimelineMarker(id: "destination", frame: 80, chapterTitle: "destination")
        ])
        let result = store.moving(id: "source", toFrame: 80, totalFrames: 120)

        #expect(result.result == .destinationOccupied)
        #expect(result.store == store)
        #expect(result.store.marker(withID: "source")?.frame == 10)
        #expect(result.store.marker(withID: "destination")?.frame == 80)
    }

    @Test func markerPlacementUsesTheSharedSnapCandidatePolicy() {
        let candidates = [
            SubtitleBoundarySnapCandidate(frame: 100, segmentID: nil, kind: "subtitle"),
            SubtitleBoundarySnapCandidate(frame: 160, segmentID: nil, kind: "cut_exact")
        ]

        #expect(
            TimelineMarkerPlacementPolicy.snappedFrame(
                requestedFrame: 96,
                candidates: candidates,
                fps: 30,
                totalFrames: 240
            ) == 100
        )
        #expect(
            TimelineMarkerPlacementPolicy.snappedFrame(
                requestedFrame: 96,
                candidates: candidates,
                fps: 30,
                totalFrames: 240,
                enableMagnetSnapping: false
            ) == 96
        )
    }

    @Test func markerContentKindUsesTrimmedChapterAndMemoFields() {
        #expect(TimelineMarker(id: "none", frame: 0).contentKind == .unannotated)
        #expect(TimelineMarker(id: "chapter", frame: 0, chapterTitle: " Intro ").contentKind == .chapter)
        #expect(TimelineMarker(id: "memo", frame: 0, label: " Note ").contentKind == .memo)
        #expect(
            TimelineMarker(id: "both", frame: 0, label: " Note ", chapterTitle: " Intro ").contentKind
                == .chapterAndMemo
        )
    }

    @Test func markersPersistedBeforeTheKindSplitDecodeAsMemos() throws {
        // A marker JSON written before `kind` existed must load, not fail,
        // and must classify as a plain memo.
        let legacyJSON = Data(
            ##"{"id":"a","frame":10,"label":"old","colorHex":"#FF3B30"}"##.utf8
        )
        let decoded = try JSONDecoder().decode(TimelineMarker.self, from: legacyJSON)
        #expect(decoded.kind == .memo)
        #expect(decoded.label == "old")

        // A kind-split chapter marker migrates its label into chapterTitle.
        let splitEra = Data(
            #"{"id":"b","frame":20,"label":"Topic","kind":"youtube_chapter"}"#.utf8
        )
        let migrated = try JSONDecoder().decode(TimelineMarker.self, from: splitEra)
        #expect(migrated.chapterTitle == "Topic")
        #expect(migrated.label.isEmpty)

        // And the current two-field form round-trips unchanged.
        let chapter = TimelineMarker(id: "c", frame: 30, label: "note", chapterTitle: "Topic")
        let reencoded = try JSONDecoder().decode(
            TimelineMarker.self,
            from: try JSONEncoder().encode(chapter)
        )
        #expect(reencoded == chapter)
    }
}
