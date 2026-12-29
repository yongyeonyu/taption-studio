import Foundation
import Testing
@testable import TaptionCoreEngine

@Suite(.serialized)
struct NLEClipEditProjectionCacheTests {
    @Test func archiveRoundTripPreservesFrameExactMaterialization() throws {
        let sourceSubtitleID = UUID(
            uuidString: "00000000-0000-0000-0000-000000000201"
        )!
        let clips = [clip("a", 0), clip("b", 10)]
        let subtitles = [NLEClipEditSubtitleSlice(
            id: sourceSubtitleID,
            startFrame: 8,
            endFrame: 14
        )]
        let sourceTransition = transition("a", "b")
        let sourceDetails = NLEClipTransitionDetails(
            pair: sourceTransition.pair,
            kind: sourceTransition.kind,
            framesBeforeEditPoint: 0,
            framesAfterEditPoint: 2
        )
        let cache = try #require(NLEClipEditProjectionCache(
            clips: clips,
            subtitles: subtitles,
            transitions: [sourceTransition],
            transitionDetails: [sourceDetails],
            timelineFPS: 30
        ))

        let data = try JSONEncoder().encode(cache)
        let restored = try JSONDecoder().decode(
            NLEClipEditProjectionCache.self,
            from: data
        )
        #expect(restored == cache)

        let materialized = try restored.materialize(
            orderedClipIDs: ["b", "a"]
        ).get()
        #expect(materialized.clips.map(\.id) == ["b", "a"])
        #expect(
            materialized.subtitles.map { $0.startFrame..<$0.endFrame }
                == [0..<4, 18..<20]
        )
        #expect(
            materialized.subtitles.allSatisfy {
                $0.sourceSubtitleID == sourceSubtitleID
            }
        )
        #expect(materialized.transitions.isEmpty)
        #expect(materialized.transitionDetails.isEmpty)

        let unchanged = try restored.materialize(
            orderedClipIDs: ["a", "b"]
        ).get()
        #expect(unchanged.transitionDetails == [sourceDetails])
    }

    @Test func legacyArchiveWithoutTransitionDetailsDecodesAsEmpty() throws {
        let cache = try #require(NLEClipEditProjectionCache(
            clips: [clip("a", 0), clip("b", 10)],
            subtitles: [],
            transitions: [transition("a", "b")],
            timelineFPS: 30
        ))
        let data = try JSONEncoder().encode(cache)
        var object = try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        object.removeValue(forKey: "sourceTransitionDetails")
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let restored = try JSONDecoder().decode(
            NLEClipEditProjectionCache.self,
            from: legacyData
        )
        #expect(restored.transitionDetailCount == 0)
        #expect(
            try restored.materialize(orderedClipIDs: ["a", "b"]).get()
                .transitionDetails.isEmpty
        )
    }

    @Test func sessionConsumesExactPreparedCacheAndRejectsStaleCache() throws {
        let clips = [clip("a", 0), clip("b", 10), clip("c", 20)]
        let subtitles = [NLEClipEditSubtitleSlice(
            id: UUID(),
            startFrame: 2,
            endFrame: 8
        )]
        let cache = try #require(NLEClipEditProjectionCache(
            clips: clips,
            subtitles: subtitles,
            transitions: [],
            timelineFPS: 30
        ))
        let hit = try NLEClipEditSessionPolicy.begin(
            clips: clips,
            subtitles: subtitles,
            transitions: [],
            selectedClipID: "b",
            timelineFPS: 30,
            projectionCache: cache
        ).get()
        #expect(hit.usedPreparedProjectionCache)

        let changedSubtitles = [NLEClipEditSubtitleSlice(
            id: subtitles[0].id,
            startFrame: 3,
            endFrame: 8
        )]
        let miss = try NLEClipEditSessionPolicy.begin(
            clips: clips,
            subtitles: changedSubtitles,
            transitions: [],
            selectedClipID: "b",
            timelineFPS: 30,
            projectionCache: cache
        ).get()
        #expect(!miss.usedPreparedProjectionCache)
        #expect(
            try NLEClipEditSessionPolicy.confirm(miss).get()
                .subtitles.first?.startFrame == 3
        )
    }

    @Test func duplicateClipIdentityFailsClosed() {
        #expect(NLEClipEditProjectionCache(
            clips: [clip("duplicate", 0), clip("duplicate", 10)],
            subtitles: [],
            transitions: [],
            timelineFPS: 30
        ) == nil)
    }

    @Test func mixedTrackPermutationKeepsAudioAndMapsSplitCaptionsToTheirOwners() throws {
        let audio = NLETimelineClip(
            id: "audio", trackID: "audio", trackType: "audio", trackOrder: 1, order: 0,
            timelineStartFrame: 1, timelineEndFrame: 25, sourceStartFrame: 3, sourceEndFrame: 27,
            sourceMediaFrameCount: 30, sourceFPS: 30, sourceInstanceID: "audio", isVideo: false
        )
        let id = UUID()
        let cache = try #require(NLEClipEditProjectionCache(
            clips: [audio, clip("b", 12, length: 15), clip("a", 0)],
            subtitles: [.init(id: id, startFrame: 8, endFrame: 14)],
            transitions: [], timelineFPS: 30
        ))
        for badOrder in [["a", "a"], ["b", "audio"], ["a", "missing"], ["b"]] {
            #expect(cache.materialize(orderedClipIDs: badOrder) == .failure(.invalidPermutation))
        }
        let moved = try cache.materialize(orderedClipIDs: ["b", "a"]).get()
        #expect(moved.clips.map(\.id) == ["b", "a", "audio"])
        #expect(moved.clips.last == audio)
        #expect(moved.subtitles.map { $0.startFrame..<$0.endFrame } == [0..<2, 10..<12, 25..<27])
        #expect(moved.subtitles.allSatisfy { $0.sourceSubtitleID == id })
        #expect(Set(moved.subtitles.map(\.id)).count == 3)
    }

    @Test func staleTransitionDetailsFailBeforeRetainedFiltering() {
        let transition = transition("a", "b")
        let staleDetails = NLEClipTransitionDetails(
            pair: NLEClipTransitionPair(
                leftClipID: "detached",
                rightClipID: "pair"
            ),
            kind: transition.kind,
            framesBeforeEditPoint: 1,
            framesAfterEditPoint: 1
        )

        #expect(NLEClipEditProjectionCache(
            clips: [clip("a", 0), clip("b", 10)],
            subtitles: [],
            transitions: [transition],
            transitionDetails: [staleDetails],
            timelineFPS: 30
        ) == nil)
    }

    @Test func twoHundredNinetyNineDeletesLeaveOneValidClip() throws {
        var session = try NLEClipEditSessionPolicy.begin(
            clips: (0..<300).map { clip("clip_\($0)", $0 * 10) },
            subtitles: [],
            transitions: [],
            selectedClipID: "clip_0",
            timelineFPS: 30
        ).get()
        for index in 0..<299 {
            session = try NLEClipEditSessionPolicy.stageDelete(
                selectedClipID: "clip_\(index)",
                expectedRevision: session.revision,
                in: session
            ).get()
        }
        #expect(session.orderedClipIDs == ["clip_299"])
        #expect(!session.canDeleteSelection)
        #expect(
            try NLEClipEditSessionPolicy.confirm(session).get()
                .clips.filter(\.isVideo).map(\.id) == ["clip_299"]
        )
    }

    @Test func denseProjectionMaterializesInLinearTime() throws {
        let clipCount = 300
        let clips = (0..<clipCount).map { clip("clip_\($0)", $0 * 30, length: 30) }
        let subtitles = (0..<1_000).map { index in
            let start = (index * 7) % (clipCount * 30 - 5)
            return NLEClipEditSubtitleSlice(
                id: UUID(),
                startFrame: start,
                endFrame: start + 5
            )
        }
        let cache = try #require(NLEClipEditProjectionCache(
            clips: clips,
            subtitles: subtitles,
            transitions: [],
            timelineFPS: 30
        ))
        let reversed = clips.map(\.id).reversed()
        var samples: [Double] = []
        samples.reserveCapacity(60)
        for _ in 0..<60 {
            let startedAt = ProcessInfo.processInfo.systemUptime
            let result = try cache.materialize(
                orderedClipIDs: Array(reversed)
            ).get()
            samples.append(
                (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
            )
            #expect(result.clips.count == clipCount)
            #expect(result.subtitles.count >= subtitles.count)
        }
        let sorted = samples.sorted()
        let p95 = sorted[min(sorted.count - 1, 56)]
        print(
            "nle_clip_edit_projection_dense"
                + " p50_ms=\(sorted[sorted.count / 2])"
                + " p95_ms=\(p95)"
                + " max_ms=\(sorted.last ?? 0)"
                + " count=\(samples.count)"
        )
        #expect(p95 <= 8.333)
    }

    private func clip(
        _ id: String,
        _ start: Int,
        length: Int = 10
    ) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video",
            trackType: "video",
            trackOrder: 0,
            order: start,
            timelineStartFrame: start,
            timelineEndFrame: start + length,
            sourceStartFrame: 0,
            sourceEndFrame: length,
            sourceMediaFrameCount: length,
            sourceFPS: 30,
            sourceInstanceID: id,
            isVideo: true
        )
    }

    private func transition(_ left: String, _ right: String) -> NLEClipTransition {
        NLEClipTransition(
            leftClipID: left,
            rightClipID: right,
            durationFrames: 2
        )
    }
}
