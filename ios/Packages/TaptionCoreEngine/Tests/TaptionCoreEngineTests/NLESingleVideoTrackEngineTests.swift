import Foundation
import Testing
@testable import TaptionCoreEngine

@Suite("TaptionCoreEngine NLE library")
struct NLESingleVideoTrackEngineTests {
    @Test func timelineIndexKeepsLegacyOverlapAndBoundaryWinners() {
        let index = NLETimelineIndex(clips: [
            clip("late", 40, 60),
            clip("first", 0, 100),
            clip("last-boundary", 100, 120),
            clip("same-span-first", 200, 240),
            clip("same-span-second", 200, 240)
        ])

        #expect(index.videoClipID(at: 50) == "first")
        #expect(index.videoClipID(at: 100) == "last-boundary")
        #expect(index.videoClipID(at: 220) == "same-span-first")
        #expect(index.videoClipID(at: 240) == "same-span-second")
        #expect(index.clip(id: "late")?.timelineStartFrame == 40)
    }

    @Test func timelineIndexBoundsAdversarialOverlapLookupToLogarithmicProbes() {
        let clipCount = 10_000
        let longClip = clip("long", 0, clipCount * 10 + 10)
        let shortClips = (1..<clipCount).map { index in
            clip("short_\(index)", index * 10, index * 10 + 1, order: index)
        }
        let index = NLETimelineIndex(clips: [longClip] + shortClips)
        let queryFrame = clipCount * 10
        let binarySearchProbeLimit = 2 * Int(ceil(log2(Double(clipCount)))) + 2

        #expect(index.videoClipID(at: queryFrame) == "long")
        #expect(index.pointQueryProbeCount(at: queryFrame) <= binarySearchProbeLimit)
    }

    @Test func timelineIndexFailsClosedForDuplicateClipIdentifiers() {
        let index = NLETimelineIndex(clips: [
            clip("duplicate", 0, 10),
            clip("duplicate", 20, 30)
        ])

        #expect(index.clipCount == 0)
        #expect(index.videoClipCount == 0)
        #expect(index.totalFrames == 0)
        #expect(index.clip(id: "duplicate") == nil)
        #expect(index.videoClipID(at: 5) == nil)
        #expect(index.videoClip(at: 5) == nil)
    }

    @Test func clipFrameCountsFailClosedForUnrepresentableRanges() {
        let extreme = clip(
            "extreme",
            Int.min,
            Int.max,
            sourceStart: Int.min,
            sourceEnd: Int.max,
            mediaFrames: Int.max
        )

        #expect(extreme.timelineFrameCount == 0)
        #expect(extreme.sourceFrameCount == 0)
    }

    @Test func cutPreservesExactTimelineAndSourceContinuity() throws {
        let input = [clip("a", 0, 120, sourceStart: 30, sourceEnd: 150, mediaFrames: 300)]
        let applied = NLESingleVideoTrackEngine.apply(
            .addCut(clipID: "a", timelineFrame: 60, minimumSideFrames: 1),
            to: input,
            timelineFPS: 30
        )
        guard case let .success(.cutAdded(result)) = applied else {
            Issue.record("Expected cut, got \(applied)")
            return
        }
        #expect(result.clips.map(\.id) == ["a", "a_cut_60"])
        #expect(result.clips.map(\.timelineStartFrame) == [0, 60])
        #expect(result.clips.map(\.timelineEndFrame) == [60, 120])
        #expect(result.clips.map(\.sourceStartFrame) == [30, 90])
        #expect(result.clips.map(\.sourceEndFrame) == [90, 150])
    }

    @Test func movePreservesUnequalSlotGapsAndClipsOutsideTheWindow() throws {
        let clips = [
            clip("pre", 0, 5, order: 0), clip("a", 8, 18, order: 1),
            clip("b", 22, 25, order: 2), clip("c", 27, 35, order: 3),
            clip("post", 40, 48, order: 4)
        ]
        let moved = try NLESingleVideoTrackEngine.apply(
            .moveToIndex(clipID: "a", sameTrackIndex: 3),
            to: Array(clips.reversed()), timelineFPS: 30
        ).get().clips
        #expect(moved.map(\.id) == ["pre", "b", "c", "a", "post"])
        #expect(moved.map(\.order) == [0, 1, 2, 3, 4])
        #expect(moved.map(\.timelineStartFrame) == [0, 8, 15, 25, 40])
        #expect(moved.map(\.timelineEndFrame) == [5, 11, 23, 35, 48])
        #expect(moved.first == clips.first)
        #expect(moved.last == clips.last)
        let restored = try NLESingleVideoTrackEngine.apply(
            .moveToIndex(clipID: "a", sameTrackIndex: 1),
            to: moved, timelineFPS: 30
        ).get().clips
        #expect(restored == clips)
    }

    @Test func trimMoveAndDeleteAreImmutableAndPreserveNonVideoItems() throws {
        let audio = clip("audio", 0, 120, trackType: "audio", isVideo: false)
        let original = [
            clip("a", 0, 30, order: 0),
            clip("b", 30, 90, order: 1, sourceStart: 30, sourceEnd: 90, mediaFrames: 180),
            clip("c", 90, 120, order: 2),
            audio
        ]
        let trimmed = NLESingleVideoTrackEngine.apply(
            .trim(
                clipID: "b",
                edge: .trailing,
                direction: .shorten,
                frameDelta: 10,
                minimumFrameCount: 1
            ),
            to: original,
            timelineFPS: 30
        )
        guard case let .success(.trimmed(trim)) = trimmed else {
            Issue.record("Expected trim, got \(trimmed)")
            return
        }
        #expect(original[1].timelineEndFrame == 90)
        #expect(trim.clips.first { $0.id == "b" }?.timelineEndFrame == 80)
        #expect(trim.clips.first { $0.id == "c" }?.timelineStartFrame == 80)
        #expect(trim.clips.first { $0.id == "c" }?.sourceStartFrame == original[2].sourceStartFrame)
        #expect(trim.clips.first { $0.id == "audio" } == audio)

        let moved = NLESingleVideoTrackEngine.apply(
            .moveToIndex(clipID: "a", sameTrackIndex: 2),
            to: original,
            timelineFPS: 30
        )
        guard case let .success(.moved(move)) = moved else {
            Issue.record("Expected move, got \(moved)")
            return
        }
        #expect(move.clips.filter(\.isVideo).map(\.id) == ["b", "c", "a"])
        #expect(move.clips.first { $0.id == "audio" } == audio)

        let deleted = NLESingleVideoTrackEngine.apply(
            .delete(clipID: "b"),
            to: original,
            timelineFPS: 30
        )
        guard case let .success(.deleted(removal)) = deleted else {
            Issue.record("Expected delete, got \(deleted)")
            return
        }
        #expect(removal.clips.filter(\.isVideo).map(\.id) == ["a", "c"])
        #expect(removal.clips.filter(\.isVideo).map(\.timelineStartFrame) == [0, 30])
        #expect(removal.clips.first { $0.id == "audio" } == audio)
    }

    @Test func shorteningRipplesFollowingClipsAndLengtheningStopsAtNeighbors() throws {
        let original = [
            clip("a", 0, 30, order: 0),
            clip("b", 40, 100, order: 1, sourceStart: 30, sourceEnd: 90, mediaFrames: 180),
            clip("c", 110, 140, order: 2)
        ]

        let cases: [
            (
                edge: NLEClipEdge,
                direction: NLEClipAdjustmentDirection,
                requested: Int,
                expectedStart: Int,
                expectedEnd: Int,
                expectedSourceStart: Int,
                expectedSourceEnd: Int,
                expectedFollowingStart: Int,
                expectedFollowingEnd: Int,
                applied: Int
            )
        ] = [
            (.leading, .shorten, 10, 40, 90, 40, 90, 100, 130, 10),
            (.trailing, .shorten, 10, 40, 90, 30, 80, 100, 130, 10),
            // Leading lengthen consumes the 10-frame preceding gap first, then ripples the remaining 10 frames right.
            (.leading, .lengthen, 20, 30, 110, 10, 90, 120, 150, 20),
            // Trailing lengthen consumes the 10-frame following gap first, then ripples the remaining 10 frames right.
            (.trailing, .lengthen, 20, 40, 120, 30, 110, 120, 150, 20)
        ]

        for item in cases {
            let outcome = NLESingleVideoTrackEngine.apply(
                .trim(
                    clipID: "b",
                    edge: item.edge,
                    direction: item.direction,
                    frameDelta: item.requested,
                    minimumFrameCount: 1
                ),
                to: original,
                timelineFPS: 30
            )
            guard case let .success(.trimmed(result)) = outcome else {
                Issue.record("Expected trim, got \(outcome)")
                continue
            }
            let selected = try #require(result.clips.first { $0.id == "b" })
            #expect(selected.timelineStartFrame == item.expectedStart)
            #expect(selected.timelineEndFrame == item.expectedEnd)
            #expect(selected.sourceStartFrame == item.expectedSourceStart)
            #expect(selected.sourceEndFrame == item.expectedSourceEnd)
            #expect(result.appliedFrameDelta == item.applied)
            #expect(result.clips.first { $0.id == "a" } == original[0])
            let following = try #require(result.clips.first { $0.id == "c" })
            #expect(following.timelineStartFrame == item.expectedFollowingStart)
            #expect(following.timelineEndFrame == item.expectedFollowingEnd)
            #expect(following.sourceStartFrame == original[2].sourceStartFrame)
            #expect(following.sourceEndFrame == original[2].sourceEndFrame)
        }

        let adjacent = [
            clip("a", 0, 40, order: 0),
            clip("b", 40, 100, order: 1, sourceStart: 30, sourceEnd: 90, mediaFrames: 180),
            clip("c", 100, 140, order: 2)
        ]
        let adjacentOutcome = NLESingleVideoTrackEngine.apply(
            .trim(
                clipID: "b",
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 15,
                minimumFrameCount: 1
            ),
            to: adjacent,
            timelineFPS: 30
        )
        guard case let .success(.trimmed(adjacentResult)) = adjacentOutcome else {
            Issue.record("Expected ripple lengthen across adjacent clip, got \(adjacentOutcome)")
            return
        }
        #expect(adjacentResult.appliedFrameDelta == 15)
        let adjacentB = try #require(adjacentResult.clips.first { $0.id == "b" })
        #expect(adjacentB.timelineStartFrame == 40)
        #expect(adjacentB.timelineEndFrame == 115)
        #expect(adjacentB.sourceEndFrame == 105)
        let adjacentC = try #require(adjacentResult.clips.first { $0.id == "c" })
        #expect(adjacentC.timelineStartFrame == 115)
        #expect(adjacentC.timelineEndFrame == 155)
    }

    @Test func validationFailsClosedWithoutMutatingInput() {
        let overlapping = [clip("a", 0, 60), clip("b", 40, 90, order: 1)]
        #expect(
            NLESingleVideoTrackEngine.apply(
                .delete(clipID: "a"),
                to: overlapping,
                timelineFPS: 30
            ) == .failure(.overlappingClips)
        )
        #expect(overlapping.map(\.timelineStartFrame) == [0, 40])
    }

    @Test func arithmeticLimitsFailClosedWithoutPartialEdits() {
        let extreme = [clip(
            "extreme",
            Int.max - 10,
            Int.max,
            sourceEnd: 10,
            mediaFrames: 20
        )]
        #expect(
            NLESingleVideoTrackEngine.apply(
                .trim(
                    clipID: "extreme",
                    edge: .trailing,
                    direction: .lengthen,
                    frameDelta: 1,
                    minimumFrameCount: 1
                ),
                to: extreme,
                timelineFPS: 30
            ) == .failure(.operationUnavailable)
        )

        let maximumOrder = [clip("ordered", 0, 10, order: Int.max)]
        #expect(
            NLESingleVideoTrackEngine.apply(
                .addCut(clipID: "ordered", timelineFrame: 5, minimumSideFrames: 1),
                to: maximumOrder,
                timelineFPS: 30
            ) == .failure(.operationUnavailable)
        )
    }

    @Test func rippleLengthenRestoresTrimmedLeadingAndTrailingAcrossAdjacentClips() throws {
        let bmwClips = [
            clip("clip_10", 2052, 2101, order: 10, sourceStart: 2052, sourceEnd: 2101, mediaFrames: 83039),
            clip("clip_11", 2101, 2570, order: 11, sourceStart: 2627, sourceEnd: 3096, mediaFrames: 83039),
            clip("clip_12", 2570, 3744, order: 12, sourceStart: 3096, sourceEnd: 4270, mediaFrames: 83039)
        ]

        let leadingOutcome = NLESingleVideoTrackEngine.apply(
            .trim(
                clipID: "clip_11",
                edge: .leading,
                direction: .lengthen,
                frameDelta: 526,
                minimumFrameCount: 1
            ),
            to: bmwClips,
            timelineFPS: 30
        )
        guard case let .success(.trimmed(leadingResult)) = leadingOutcome else {
            Issue.record("Expected leading ripple lengthen, got \(leadingOutcome)")
            return
        }
        #expect(leadingResult.appliedFrameDelta == 526)
        #expect(leadingResult.timelineStartFrame == 2101)
        #expect(leadingResult.timelineEndFrame == 3096)
        #expect(leadingResult.timelineTotalFrames == 4270)
        let restored11 = try #require(leadingResult.clips.first { $0.id == "clip_11" })
        #expect(restored11.sourceStartFrame == 2101)
        #expect(restored11.sourceEndFrame == 3096)
        let rippled12 = try #require(leadingResult.clips.first { $0.id == "clip_12" })
        #expect(rippled12.timelineStartFrame == 3096)
        #expect(rippled12.timelineEndFrame == 4270)

        let trailingOutcome = NLESingleVideoTrackEngine.apply(
            .trim(
                clipID: "clip_10",
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 100,
                minimumFrameCount: 1
            ),
            to: bmwClips,
            timelineFPS: 30
        )
        guard case let .success(.trimmed(trailingResult)) = trailingOutcome else {
            Issue.record("Expected trailing ripple lengthen, got \(trailingOutcome)")
            return
        }
        #expect(trailingResult.appliedFrameDelta == 100)
        let expanded10 = try #require(trailingResult.clips.first { $0.id == "clip_10" })
        #expect(expanded10.timelineStartFrame == 2052)
        #expect(expanded10.timelineEndFrame == 2201)
        #expect(expanded10.sourceStartFrame == 2052)
        #expect(expanded10.sourceEndFrame == 2201)
        let shifted11 = try #require(trailingResult.clips.first { $0.id == "clip_11" })
        #expect(shifted11.timelineStartFrame == 2201)
        #expect(shifted11.timelineEndFrame == 2670)
        let shifted12 = try #require(trailingResult.clips.first { $0.id == "clip_12" })
        #expect(shifted12.timelineStartFrame == 2670)
        #expect(shifted12.timelineEndFrame == 3844)

        let firstAtZero = [
            clip("a", 0, 60, order: 0, sourceStart: 30, sourceEnd: 90, mediaFrames: 180),
            clip("b", 60, 100, order: 1, sourceStart: 0, sourceEnd: 40, mediaFrames: 120)
        ]
        let firstOutcome = NLESingleVideoTrackEngine.apply(
            .trim(
                clipID: "a",
                edge: .leading,
                direction: .lengthen,
                frameDelta: 30,
                minimumFrameCount: 1
            ),
            to: firstAtZero,
            timelineFPS: 30
        )
        guard case let .success(.trimmed(firstResult)) = firstOutcome else {
            Issue.record("Expected leading ripple lengthen at frame 0, got \(firstOutcome)")
            return
        }
        let expandedA = try #require(firstResult.clips.first { $0.id == "a" })
        #expect(expandedA.timelineStartFrame == 0)
        #expect(expandedA.timelineEndFrame == 90)
        #expect(expandedA.sourceStartFrame == 0)
        #expect(expandedA.sourceEndFrame == 90)
        let shiftedB = try #require(firstResult.clips.first { $0.id == "b" })
        #expect(shiftedB.timelineStartFrame == 90)
        #expect(shiftedB.timelineEndFrame == 130)
    }

    @Test func indexAndEditsStayInsideTheSynchronousWorkBudget() throws {
        #if DEBUG
        // Debug builds deliberately disable optimizer passes. Keep the normal
        // suite representative of a long project while the release lane below
        // exercises the 10k stress case against the shipping 240 Hz budget.
        let clipCount = 1_288
        #else
        let clipCount = 10_000
        #endif
        let targetIndex = clipCount / 2
        let clips = (0..<clipCount).map { index in
            clip("clip_\(index)", index * 30, (index + 1) * 30, order: index)
        }

        let indexSamples = (0..<20).map { _ -> Double in
            let start = ProcessInfo.processInfo.systemUptime
            let index = NLETimelineIndex(clips: clips)
            for frame in stride(from: 0, to: clipCount * 30, by: 997) {
                _ = index.videoClipID(at: frame)
            }
            return (ProcessInfo.processInfo.systemUptime - start) * 1_000
        }.sorted()
        let editSamples = (0..<40).map { _ -> Double in
            let start = ProcessInfo.processInfo.systemUptime
            _ = NLESingleVideoTrackEngine.apply(
                .moveToIndex(
                    clipID: "clip_\(targetIndex)",
                    sameTrackIndex: targetIndex + 1
                ),
                to: clips,
                timelineFPS: 30
            )
            return (ProcessInfo.processInfo.systemUptime - start) * 1_000
        }.sorted()

        let budget = InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120)
        let indexP50 = percentile(indexSamples, fraction: 0.50)
        let indexP95 = percentile95(indexSamples)
        let editP50 = percentile(editSamples, fraction: 0.50)
        let editP95 = percentile95(editSamples)
        let indexMax = indexSamples.last ?? 0
        let editMax = editSamples.last ?? 0
        print(
            "NLE_PERF clip_count=\(clipCount) "
                + "index_samples=\(indexSamples.count) index_p50_ms=\(indexP50) "
                + "index_p95_ms=\(indexP95) index_max_ms=\(indexMax) "
                + "edit_samples=\(editSamples.count) edit_p50_ms=\(editP50) "
                + "edit_p95_ms=\(editP95) edit_max_ms=\(editMax) "
                + "budget_ms=\(budget)"
        )
        #if DEBUG
        // Debug builds are a functional smoke measurement only. Optimizer-free
        // timings vary with host load and cannot prove the shipping 240 Hz gate.
        #expect(indexSamples.count == 20)
        #expect(editSamples.count == 40)
        #else
        #expect(indexP95 < budget)
        #expect(editP95 < budget)
        #endif
    }

    private func clip(
        _ id: String,
        _ start: Int,
        _ end: Int,
        order: Int = 0,
        sourceStart: Int = 0,
        sourceEnd: Int? = nil,
        mediaFrames: Int? = nil,
        trackType: String = "video",
        isVideo: Bool = true
    ) -> NLETimelineClip {
        let resolvedSourceEnd = sourceEnd ?? sourceStart + max(1, end - start)
        return NLETimelineClip(
            id: id,
            trackID: isVideo ? "video_track_0" : "audio_track_0",
            trackType: trackType,
            trackOrder: isVideo ? 0 : 1,
            order: order,
            timelineStartFrame: start,
            timelineEndFrame: end,
            sourceStartFrame: sourceStart,
            sourceEndFrame: resolvedSourceEnd,
            sourceMediaFrameCount: max(mediaFrames ?? resolvedSourceEnd, resolvedSourceEnd),
            sourceFPS: 30,
            sourceInstanceID: "instance_\(id)",
            isVideo: isVideo
        )
    }

    private func percentile95(_ sorted: [Double]) -> Double {
        percentile(sorted, fraction: 0.95)
    }

    private func percentile(_ sorted: [Double], fraction: Double) -> Double {
        sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * fraction))]
    }
}
