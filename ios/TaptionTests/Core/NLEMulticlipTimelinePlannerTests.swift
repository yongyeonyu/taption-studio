import CoreGraphics
import Foundation
import QuartzCore
import Testing
@testable import Taption

struct NLEMulticlipTimelinePlannerTests {
    @Test func appendsSelectedVideosToTimelineEndInSelectionOrder() {
        let existing = [
            mappedClip(
                id: "clip_0_existing",
                order: 0,
                startFrame: 0,
                endFrame: 300,
                displayName: "Existing.mov"
            )
        ]
        let appended = NLEMulticlipTimelinePlanner.appendedClips(
            after: existing,
            mediaDrafts: [
                .init(
                    sourceURL: URL(fileURLWithPath: "/tmp/Second.mov"),
                    displayName: "Second.mov",
                    duration: 4,
                    fps: 24,
                    sourceSize: CGSize(width: 1280, height: 720)
                ),
                .init(
                    sourceURL: URL(fileURLWithPath: "/tmp/Third.mov"),
                    displayName: "Third.mov",
                    duration: 2,
                    fps: 60,
                    sourceSize: CGSize(width: 1920, height: 1080)
                )
            ],
            timelineFPS: 30
        )

        #expect(appended.map(\.order) == [1, 2])
        #expect(appended.map(\.timelineStartFrame) == [300, 420])
        #expect(appended.map(\.timelineEndFrame) == [420, 480])
        #expect(appended.map(\.timelineStart) == [10, 14])
        #expect(appended.map(\.timelineEnd) == [14, 16])
        #expect(appended.map(\.sourceFrameCount) == [96, 120])
        #expect(appended.map(\.sourceStartFrame) == [0, 0])
        #expect(appended.map(\.sourceEndFrame) == [96, 120])
        #expect(appended.map(\.sourceMediaFrameCount) == [96, 120])
        #expect(appended.map(\.displayName) == ["Second.mov", "Third.mov"])
        #expect(appended[0].id == "clip_1_second")
        #expect(appended[1].id == "clip_2_third")
    }

    @Test func appendingReturnsExistingClipsPlusNewTimelineClips() {
        let existing = [
            mappedClip(
                id: "clip_0_existing",
                order: 0,
                startFrame: 0,
                endFrame: 150,
                displayName: "Existing.mov"
            )
        ]
        let timeline = NLEMulticlipTimelinePlanner.appending(
            mediaDrafts: [
                .init(
                    sourceURL: URL(fileURLWithPath: "/tmp/추가 영상.mp4"),
                    displayName: "추가 영상.mp4",
                    duration: 1,
                    fps: 30
                )
            ],
            to: existing,
            timelineFPS: 30
        )

        #expect(timeline.count == 2)
        #expect(timeline[0].id == "clip_0_existing")
        #expect(timeline[1].timelineStartFrame == 150)
        #expect(timeline[1].timelineEndFrame == 180)
        #expect(timeline[1].id == "clip_1_media")
    }

    @Test func clipTapFocusesClipStartFrameAndTime() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 300),
            mappedClip(id: "clip_b", order: 1, startFrame: 300, endFrame: 450)
        ]
        let focus = try #require(
            NLEMulticlipTimelinePlanner.focusTarget(
                for: "clip_b",
                in: clips,
                timelineFPS: 30
            )
        )

        #expect(focus.clipID == "clip_b")
        #expect(focus.frame == 300)
        #expect(focus.time == 10)
    }

    @Test func clipNavigationMovesWithinSameTimelineTrackAndClampsAtEdges() {
        let clips = [
            mappedClip(id: "main_a", order: 0, startFrame: 0, endFrame: 300),
            mappedClip(id: "overlay_a", order: 2, startFrame: 150, endFrame: 240, trackID: "overlay", trackOrder: 1),
            mappedClip(id: "main_b", order: 1, startFrame: 300, endFrame: 450)
        ]

        #expect(
            NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: "main_a",
                direction: .next,
                in: clips
            ) == "main_b"
        )
        #expect(
            NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: "main_b",
                direction: .next,
                in: clips
            ) == "main_b"
        )
        #expect(
            NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: "main_b",
                direction: .previous,
                in: clips
            ) == "main_a"
        )
        #expect(
            NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: "overlay_a",
                direction: .next,
                in: clips
            ) == "overlay_a"
        )
    }

    @Test func clipStripBlocksResolveTimelineFractionsAndSelection() {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov"),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, displayName: "B.mov")
        ]

        let blocks = NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: clips,
            totalFrames: 150,
            selectedClipID: "clip_b"
        )

        #expect(blocks.map(\.id) == ["clip_a", "clip_b"])
        #expect(blocks.map(\.displayName) == ["A.mov", "B.mov"])
        #expect(blocks[0].leadingFraction == 0)
        #expect(blocks[0].widthFraction == 0.6)
        #expect(blocks[1].leadingFraction == 0.6)
        #expect(blocks[1].widthFraction == 0.4)
        #expect(blocks.map(\.isSelected) == [false, true])
    }

    @Test @MainActor func clipStripBlockCacheReusesBlocksForUnchangedSignature() {
        let cache = NLEClipStripBlockCacheOwner()
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov"),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, displayName: "B.mov")
        ]

        let first = cache.blocks(for: clips, totalFrames: 150, selectedClipID: "clip_b")
        let second = cache.blocks(for: clips, totalFrames: 150, selectedClipID: "clip_b")

        #expect(first == second)
        #expect(cache.rebuildCount == 1)
        #expect(cache.hitCount == 1)
    }

    @Test @MainActor func hiddenLowZoomTimelineSkipsClipBlockBuilderAcrossRepeatedTicks() {
        let cache = NLEClipStripBlockCacheOwner()
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov"),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, displayName: "B.mov")
        ]

        for _ in 0..<10_000 {
            #expect(cache.blocks(
                for: clips,
                totalFrames: 54_000,
                selectedClipID: "clip_b",
                showsBlocks: false
            ).isEmpty)
        }

        #expect(cache.rebuildCount == 0)
        #expect(cache.hitCount == 0)
    }

    @Test @MainActor func clipStripBlockCacheRebuildsForVisibleTimelineSignatureChanges() {
        let cache = NLEClipStripBlockCacheOwner()
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov"),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, displayName: "B.mov")
        ]

        let unselected = cache.blocks(for: clips, totalFrames: 150, selectedClipID: nil)
        let selected = cache.blocks(for: clips, totalFrames: 150, selectedClipID: "clip_b")
        let widerTimeline = cache.blocks(for: clips, totalFrames: 300, selectedClipID: "clip_b")
        let renamed = cache.blocks(
            for: [
                mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A2.mov"),
                mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, displayName: "B.mov")
            ],
            totalFrames: 300,
            selectedClipID: "clip_b"
        )

        #expect(unselected.map(\.isSelected) == [false, false])
        #expect(selected.map(\.isSelected) == [false, true])
        #expect(widerTimeline[0].widthFraction == 0.3)
        #expect(renamed.map(\.displayName) == ["A2.mov", "B.mov"])
        #expect(cache.rebuildCount == 4)
        #expect(cache.hitCount == 0)
    }

    @Test @MainActor func denseClipRevisionCachesStayInside240HzInputBudget() {
        let clipCount = 1_288
        let framesPerClip = 30
        let totalFrames = clipCount * framesPerClip
        let clips = (0..<clipCount).map { index in
            mappedClip(
                id: "clip_\(index)",
                order: index,
                startFrame: index * framesPerClip,
                endFrame: (index + 1) * framesPerClip,
                displayName: "Clip \(index).mov"
            )
        }
        let blockCache = NLEClipStripBlockCacheOwner()
        let presentationCache = NLEClipStripPresentationCacheOwner()
        let projectionKey = NLEClipTransitionProjectionKey(
            topologyRevision: 73,
            transitionRevision: 0,
            inputFingerprint: 91
        )
        let blocks = blockCache.blocks(
            for: clips,
            totalFrames: totalFrames,
            selectedClipID: "clip_640",
            timelineRevision: 73
        )
        _ = presentationCache.presentation(
            canonicalBlocks: blocks,
            timelineRevision: 73,
            totalFrames: totalFrames,
            projection: nil,
            projectionKey: projectionKey,
            transitions: [],
            selectedClipID: "clip_640",
            selectedTransitionPair: nil,
            isPlaying: false,
            showsBlocks: true
        )

        var sampleMilliseconds: [Double] = []
        sampleMilliseconds.reserveCapacity(240)
        for _ in 0..<240 {
            let started = CACurrentMediaTime()
            let cachedBlocks = blockCache.blocks(
                for: clips,
                totalFrames: totalFrames,
                selectedClipID: "clip_640",
                timelineRevision: 73
            )
            let cachedPresentation = presentationCache.presentation(
                canonicalBlocks: cachedBlocks,
                timelineRevision: 73,
                totalFrames: totalFrames,
                projection: nil,
                projectionKey: projectionKey,
                transitions: [],
                selectedClipID: "clip_640",
                selectedTransitionPair: nil,
                isPlaying: false,
                showsBlocks: true
            )
            #expect(cachedPresentation.spineClips.count == clipCount)
            sampleMilliseconds.append(
                (CACurrentMediaTime() - started) * 1_000
            )
        }

        let sortedSamples = sampleMilliseconds.sorted()
        let p95Index = Int(
            (Double(sortedSamples.count - 1) * 0.95).rounded()
        )
        let p95Milliseconds = sortedSamples[p95Index]
        let maximumMilliseconds = sortedSamples.last ?? .infinity
        print(
            "dense_clip_revision_cache_240hz_proxy"
                + " samples=\(sortedSamples.count)"
                + " p95_ms=\(p95Milliseconds)"
                + " max_ms=\(maximumMilliseconds)"
                + " clip_count=\(clipCount)"
        )
        #expect(
            p95Milliseconds
                <= InteractionFrameBudgetPolicy.budgetMilliseconds(
                    displayFPS: 240,
                    targetHz: 240
                )
        )
        #expect(maximumMilliseconds <= 4.167)
        #expect(blockCache.rebuildCount == 1)
        #expect(blockCache.hitCount == 240)
        #expect(blockCache.signatureMaterializationCount == 0)
        #expect(presentationCache.rebuildCount == 1)
        #expect(presentationCache.hitCount == 240)

        let revisedBlocks = blockCache.blocks(
            for: clips,
            totalFrames: totalFrames,
            selectedClipID: "clip_640",
            timelineRevision: 74
        )
        _ = presentationCache.presentation(
            canonicalBlocks: revisedBlocks,
            timelineRevision: 74,
            totalFrames: totalFrames,
            projection: nil,
            projectionKey: projectionKey,
            transitions: [],
            selectedClipID: "clip_640",
            selectedTransitionPair: nil,
            isPlaying: false,
            showsBlocks: true
        )
        #expect(blockCache.rebuildCount == 2)
        #expect(blockCache.signatureMaterializationCount == 0)
        #expect(presentationCache.rebuildCount == 2)
    }

    @Test func deletingClipUsesSelectedOrPlayheadSyncedClipAndClosesGap() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150),
            mappedClip(id: "clip_c", order: 2, startFrame: 150, endFrame: 240)
        ]

        #expect(
            NLEMulticlipTimelinePlanner.clipDeletionTargetID(
                selectedClipID: "clip_a",
                currentFrame: 100,
                in: clips
            ) == "clip_a"
        )
        #expect(
            NLEMulticlipTimelinePlanner.clipDeletionTargetID(
                selectedClipID: nil,
                currentFrame: 100,
                in: clips
            ) == "clip_b"
        )
        #expect(
            NLEMulticlipTimelinePlanner.clipDeletionTargetID(
                selectedClipID: "missing_clip",
                currentFrame: 100,
                in: clips
            ) == "clip_b"
        )
        #expect(
            NLEMulticlipTimelinePlanner.clipDeletionTargetID(
                selectedClipID: "missing_clip",
                currentFrame: 10_000,
                in: clips
            ) == nil
        )

        let result = try #require(
            NLEMulticlipTimelinePlanner.deletingClip(
                targetClipID: "clip_b",
                from: clips,
                timelineFPS: 30
            )
        )

        #expect(result.deletedClipID == "clip_b")
        #expect(result.clips.map(\.id) == ["clip_a", "clip_c"])
        #expect(result.clips.map(\.timelineStartFrame) == [0, 90])
        #expect(result.clips.map(\.timelineEndFrame) == [90, 180])
        #expect(result.clips.map(\.sourceStartFrame) == [0, 0])
        #expect(result.clips.map(\.sourceEndFrame) == [90, 90])
        #expect(result.focusedClipID == "clip_c")
        #expect(result.focusFrame == 90)
        #expect(result.timelineTotalFrames == 180)
    }

    @Test func syncedClipIndexPreservesBoundaryGapAndVideoFilterContract() {
        let clips = [
            mappedClip(id: "clip_b", order: 1, startFrame: 100, endFrame: 150, displayName: "B.mov"),
            mappedClip(
                id: "subtitle_track",
                order: 2,
                startFrame: 20,
                endFrame: 80,
                displayName: "Subs.srt",
                trackType: "subtitle",
                kind: .subtitle
            ),
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov"),
            mappedClip(
                id: "audio_on_video_track",
                order: 3,
                startFrame: 160,
                endFrame: 180,
                displayName: "Audio.mov",
                trackType: "video",
                kind: .audio
            )
        ]
        let index = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: clips)

        #expect(index.clipCount == 3)
        #expect(index.syncedClipID(at: 10) == "clip_a")
        #expect(index.syncedClipID(at: 90) == "clip_a")
        #expect(index.syncedClipID(at: 95) == nil)
        #expect(index.syncedClipID(at: 100) == "clip_b")
        #expect(index.syncedClipID(at: 150) == "clip_b")
        #expect(index.syncedClipID(at: 170) == "audio_on_video_track")
        #expect(NLEMulticlipTimelinePlanner.syncedClipID(at: 170, in: clips) == "audio_on_video_track")
    }

    @Test func rebuiltSyncedClipIndexReflectsTimelineChanges() {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150)
        ]
        let index = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: clips)
        let moved = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 120),
            mappedClip(id: "clip_b", order: 1, startFrame: 120, endFrame: 180)
        ]

        #expect(index.syncedClipID(at: 100) == "clip_b")
        let movedIndex = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: moved)
        #expect(movedIndex.syncedClipID(at: 100) == "clip_a")
    }

    @Test func syncedClipIndexPreservesEarliestOverlapWinnerAndProvidesIDLookup() {
        let clips = [
            mappedClip(id: "wide", order: 0, startFrame: 0, endFrame: 300),
            mappedClip(id: "middle", order: 1, startFrame: 100, endFrame: 200),
            mappedClip(id: "late", order: 2, startFrame: 150, endFrame: 250)
        ]
        let index = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: clips)

        #expect(index.syncedClipID(at: 175) == "wide")
        #expect(index.syncedClipID(at: 300) == "wide")
        #expect(index.clip(id: "middle")?.timelineStartFrame == 100)
        #expect(index.clip(id: "missing") == nil)
    }

    @Test func playheadClipIndexPreservesStrictActionBoundaryContract() {
        let clip = mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90)
        let index = TimelinePlayheadClipIndex(clips: [clip])

        #expect(index.syncedClipID(at: 90) == clip.id)
        #expect(index.hasClipStrictlyContaining(frame: 0) == false)
        #expect(index.hasClipStrictlyContaining(frame: 1))
        #expect(index.hasClipStrictlyContaining(frame: 89))
        #expect(index.hasClipStrictlyContaining(frame: 90) == false)
        #expect(index.splittableClipID(clip.id, at: 0) == nil)
        #expect(index.splittableClipID(clip.id, at: 1) == clip.id)
        #expect(index.clip(id: clip.id) == clip)
    }

    @Test func movingClipReordersAdjacentSameTrackClipsAndPreservesSourceRanges() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov", sourceStartFrame: 10, sourceMediaFrameCount: 160),
            mappedClip(id: "clip_b", order: 1, startFrame: 100, endFrame: 160, displayName: "B.mov", fps: 24, sourceStartFrame: 12, sourceMediaFrameCount: 120),
            mappedClip(id: "clip_c", order: 2, startFrame: 160, endFrame: 240, displayName: "C.mov"),
            mappedClip(id: "overlay", order: 3, startFrame: 20, endFrame: 40, displayName: "Overlay.mov", trackID: "overlay", trackOrder: 1)
        ]

        let firstAvailability = try #require(
            NLEMulticlipTimelinePlanner.moveAvailability(for: "clip_a", in: clips)
        )
        #expect(firstAvailability.canMovePrevious == false)
        #expect(firstAvailability.canMoveNext == true)
        let middleAvailability = try #require(
            NLEMulticlipTimelinePlanner.moveAvailability(for: "clip_b", in: clips)
        )
        #expect(middleAvailability.canMovePrevious == true)
        #expect(middleAvailability.canMoveNext == true)
        let overlayAvailability = try #require(
            NLEMulticlipTimelinePlanner.moveAvailability(for: "overlay", in: clips)
        )
        #expect(overlayAvailability.canMovePrevious == false)
        #expect(overlayAvailability.canMoveNext == false)

        let movedPrevious = try #require(
            NLEMulticlipTimelinePlanner.movingClip(
                clipID: "clip_b",
                direction: .previous,
                in: clips,
                timelineFPS: 30
            )
        )

        #expect(movedPrevious.movedClipID == "clip_b")
        #expect(movedPrevious.displacedClipID == "clip_a")
        #expect(movedPrevious.fromIndex == 1)
        #expect(movedPrevious.toIndex == 0)
        #expect(movedPrevious.clips.map(\.id) == ["clip_b", "clip_a", "clip_c", "overlay"])
        #expect(movedPrevious.clips.map(\.order) == [0, 1, 2, 3])
        #expect(movedPrevious.clips.map(\.timelineStartFrame) == [0, 70, 160, 20])
        #expect(movedPrevious.clips.map(\.timelineEndFrame) == [60, 160, 240, 40])
        #expect(movedPrevious.clips[0].sourceStartFrame == 12)
        #expect(movedPrevious.clips[0].sourceEndFrame == 60)
        #expect(movedPrevious.clips[1].sourceStartFrame == 10)
        #expect(movedPrevious.clips[1].sourceEndFrame == 100)
        #expect(movedPrevious.clips[3] == clips[3])
        #expect(movedPrevious.timelineStartFrame == 0)
        #expect(movedPrevious.timelineEndFrame == 60)
        #expect(movedPrevious.timelineTotalFrames == 240)
        #expect(
            NLEMulticlipTimelinePlanner.movingClip(
                clipID: "clip_b",
                direction: .previous,
                in: movedPrevious.clips,
                timelineFPS: 30
            ) == nil
        )

        let movedNext = try #require(
            NLEMulticlipTimelinePlanner.movingClip(
                clipID: "clip_b",
                direction: .next,
                in: movedPrevious.clips,
                timelineFPS: 30
            )
        )
        #expect(movedNext.fromIndex == 0)
        #expect(movedNext.toIndex == 1)
        #expect(movedNext.clips.map(\.id) == ["clip_a", "clip_b", "clip_c", "overlay"])
        #expect(movedNext.clips.map(\.timelineStartFrame) == [0, 100, 160, 20])
        #expect(movedNext.clips.map(\.timelineEndFrame) == [90, 160, 240, 40])
    }

    @Test func movingClipToExactIndexReordersAcrossMultipleNeighboursAtomically() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 30),
            mappedClip(id: "clip_b", order: 1, startFrame: 35, endFrame: 95),
            mappedClip(id: "clip_c", order: 2, startFrame: 105, endFrame: 150),
            mappedClip(id: "clip_d", order: 3, startFrame: 150, endFrame: 180)
        ]
        let sourceRanges = Dictionary(
            uniqueKeysWithValues: clips.map { ($0.id, $0.sourceStartFrame..<$0.sourceEndFrame) }
        )

        let movedToEnd = try #require(
            NLEMulticlipTimelinePlanner.movingClip(
                clipID: "clip_a",
                toSameTrackIndex: 3,
                in: clips,
                timelineFPS: 30
            )
        )

        #expect(movedToEnd.fromIndex == 0)
        #expect(movedToEnd.toIndex == 3)
        #expect(movedToEnd.direction == .next)
        #expect(movedToEnd.clips.map(\.id) == ["clip_b", "clip_c", "clip_d", "clip_a"])
        #expect(movedToEnd.clips.map(\.timelineStartFrame) == [0, 65, 120, 150])
        #expect(movedToEnd.clips.map(\.timelineEndFrame) == [60, 110, 150, 180])
        #expect(movedToEnd.timelineTotalFrames == 180)
        for clip in movedToEnd.clips {
            #expect(sourceRanges[clip.id] == clip.sourceStartFrame..<clip.sourceEndFrame)
        }

        let movedBackToFront = try #require(
            NLEMulticlipTimelinePlanner.movingClip(
                clipID: "clip_a",
                toSameTrackIndex: 0,
                in: movedToEnd.clips,
                timelineFPS: 30
            )
        )
        #expect(movedBackToFront.direction == .previous)
        #expect(movedBackToFront.clips.map(\.id) == ["clip_a", "clip_b", "clip_c", "clip_d"])
        #expect(movedBackToFront.clips.map(\.timelineStartFrame) == [0, 35, 105, 150])
        #expect(movedBackToFront.clips.map(\.timelineEndFrame) == [30, 95, 150, 180])
    }

    @Test func splittingClipCutsSelectedClipAndKeepsTimelineDuration() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, fps: 24),
            mappedClip(id: "clip_c", order: 2, startFrame: 150, endFrame: 240)
        ]

        let result = try #require(
            NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: "clip_b",
                at: 120,
                in: clips,
                timelineFPS: 30
            )
        )

        #expect(result.originalClipID == "clip_b")
        #expect(result.rightClipID == "clip_b_cut_120")
        #expect(result.splitFrame == 120)
        #expect(result.timelineTotalFrames == 240)
        #expect(result.clips.map(\.id) == ["clip_a", "clip_b", "clip_b_cut_120", "clip_c"])
        #expect(result.clips.map(\.order) == [0, 1, 2, 3])
        #expect(result.clips.map(\.timelineStartFrame) == [0, 90, 120, 150])
        #expect(result.clips.map(\.timelineEndFrame) == [90, 120, 150, 240])
        #expect(result.clips[1].sourceFrameCount == 24)
        #expect(result.clips[2].sourceFrameCount == 24)
        #expect(result.clips[1].sourceStartFrame == 0)
        #expect(result.clips[1].sourceEndFrame == 24)
        #expect(result.clips[2].sourceStartFrame == 24)
        #expect(result.clips[2].sourceEndFrame == 48)
    }

    @Test func mergingAllVideoClipsToSingleCollapsesContiguousSplits() throws {
        let base = [mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 240)]
        let firstSplit = try #require(
            NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: "clip_a",
                at: 80,
                in: base,
                timelineFPS: 30
            )
        )
        let secondSplit = try #require(
            NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: "clip_a_cut_80",
                at: 160,
                in: firstSplit.clips,
                timelineFPS: 30
            )
        )
        #expect(secondSplit.clips.count == 3)

        let merged = try #require(
            NLEMulticlipTimelinePlanner.mergingAllVideoClipsToSingle(
                in: secondSplit.clips,
                timelineFPS: 30
            )
        )
        #expect(merged.filter { $0.kind == .video }.count == 1)
        #expect(merged.first?.timelineStartFrame == 0)
        #expect(merged.first?.timelineEndFrame == 240)
    }

    @Test func mergingAllVideoClipsToSingleDeclinesUnmergeableTimeline() {
        // Different-source adjacent clips cannot be healed into one, so the reset
        // declines (nil) rather than corrupt the timeline.
        let differentSources = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov"),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, displayName: "B.mov")
        ]
        #expect(
            NLEMulticlipTimelinePlanner.mergingAllVideoClipsToSingle(
                in: differentSources,
                timelineFPS: 30
            ) == nil
        )
    }

    @Test func joiningAdjacentClipHealsOnlySameSourceSplitPieces() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, fps: 24),
            mappedClip(id: "clip_c", order: 2, startFrame: 150, endFrame: 240)
        ]
        let split = try #require(
            NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: "clip_b",
                at: 120,
                in: clips,
                timelineFPS: 30
            )
        )

        let joined = try #require(
            NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                clipID: "clip_b_cut_120",
                direction: .previous,
                in: split.clips,
                timelineFPS: 30
            )
        )

        #expect(joined.keptClipID == "clip_b")
        #expect(joined.removedClipID == "clip_b_cut_120")
        #expect(joined.leftClipID == "clip_b")
        #expect(joined.rightClipID == "clip_b_cut_120")
        #expect(joined.timelineStartFrame == 90)
        #expect(joined.timelineEndFrame == 150)
        #expect(joined.timelineTotalFrames == 240)
        #expect(joined.clips.map(\.id) == ["clip_a", "clip_b", "clip_c"])
        #expect(joined.clips.map(\.order) == [0, 1, 2])
        #expect(joined.clips.map(\.timelineStartFrame) == [0, 90, 150])
        #expect(joined.clips.map(\.timelineEndFrame) == [90, 150, 240])
        #expect(joined.clips[1].sourceFrameCount == 48)
        #expect(joined.clips[1].sourceStartFrame == 0)
        #expect(joined.clips[1].sourceEndFrame == 48)

        let differentSources = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov"),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, displayName: "B.mov")
        ]
        #expect(
            NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                clipID: "clip_b",
                direction: .previous,
                in: differentSources,
                timelineFPS: 30
            ) == nil
        )

        let nonContiguousSource = [
            mappedClip(id: "clip_d", order: 0, startFrame: 0, endFrame: 30),
            mappedClip(id: "clip_d_cut_30", order: 1, startFrame: 30, endFrame: 60, sourceStartFrame: 40, sourceMediaFrameCount: 100)
        ]
        #expect(
            NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                clipID: "clip_d_cut_30",
                direction: .previous,
                in: nonContiguousSource,
                timelineFPS: 30
            ) == nil
        )
    }

    @Test func nearestJoinableClipBoundaryTargetFindsOnlyNearbyHealCut() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, fps: 24),
            mappedClip(id: "clip_c", order: 2, startFrame: 150, endFrame: 240)
        ]
        let split = try #require(
            NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: "clip_b",
                at: 120,
                in: clips,
                timelineFPS: 30
            )
        )

        let target = try #require(
            NLEMulticlipTimelinePlanner.nearestJoinableClipBoundaryTarget(
                atFrame: 124,
                toleranceFrames: 6,
                in: split.clips,
                timelineFPS: 30
            )
        )

        #expect(target.selectedClipID == "clip_b")
        #expect(target.leftClipID == "clip_b")
        #expect(target.rightClipID == "clip_b_cut_120")
        #expect(target.boundaryFrame == 120)
        #expect(target.frameDistance == 4)
        #expect(target.edge == .trailing)
        #expect(target.joinDirection == .next)

        #expect(
            NLEMulticlipTimelinePlanner.nearestJoinableClipBoundaryTarget(
                atFrame: 127,
                toleranceFrames: 6,
                in: split.clips,
                timelineFPS: 30
            ) == nil
        )

        let differentSources = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov"),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, displayName: "B.mov")
        ]
        #expect(
            NLEMulticlipTimelinePlanner.nearestJoinableClipBoundaryTarget(
                atFrame: 90,
                toleranceFrames: 6,
                in: differentSources,
                timelineFPS: 30
            ) == nil
        )
    }

    @Test func analysisBoundaryJoinsBySourceInstanceLineageWithoutLegacyIDPrefix() throws {
        let clips = [
            mappedClip(
                id: "analysis-left",
                order: 0,
                startFrame: 0,
                endFrame: 90,
                sourceMediaFrameCount: 180,
                instance: "analysis-run-1"
            ),
            mappedClip(
                id: "analysis-right",
                order: 1,
                startFrame: 90,
                endFrame: 180,
                sourceStartFrame: 90,
                sourceMediaFrameCount: 180,
                instance: "analysis-run-1"
            )
        ]

        let target = try #require(
            NLEMulticlipTimelinePlanner.nearestJoinableClipBoundaryTarget(
                atFrame: 90,
                toleranceFrames: 0,
                in: clips,
                timelineFPS: 30
            )
        )
        #expect(target.leftClipID == "analysis-left")
        #expect(target.rightClipID == "analysis-right")
        #expect(
            NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                clipID: target.selectedClipID,
                direction: target.joinDirection,
                in: clips,
                timelineFPS: 30
            )?.clips.count == 1
        )
    }

    @Test func clipMergeProposalOpensOnlyWhenLengthenWouldCrossNeighbor() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, displayName: "A.mov", sourceMediaFrameCount: 180),
            mappedClip(id: "clip_b", order: 1, startFrame: 100, endFrame: 150, displayName: "B.mov"),
            mappedClip(id: "overlay", order: 2, startFrame: 20, endFrame: 140, displayName: "Overlay.mov", trackID: "overlay", trackOrder: 1)
        ]

        #expect(
            NLEMulticlipTimelinePlanner.clipMergeProposal(
                clipID: "clip_a",
                edge: .trailing,
                requestedFrameDelta: 10,
                in: clips,
                timelineFPS: 30
            ) == nil
        )

        let proposal = try #require(
            NLEMulticlipTimelinePlanner.clipMergeProposal(
                clipID: "clip_a",
                edge: .trailing,
                requestedFrameDelta: 11,
                in: clips,
                timelineFPS: 30
            )
        )
        #expect(proposal.clipID == "clip_a")
        #expect(proposal.coveredClipID == "clip_b")
        #expect(proposal.target == .next)
        #expect(proposal.proposedStartFrame == 0)
        #expect(proposal.proposedEndFrame == 150)
        #expect(!proposal.allowsMerge)
        #expect(proposal.allowsOverwrite)

        let overwritten = try #require(
            NLEMulticlipTimelinePlanner.overwritingClip(
                proposal: proposal,
                in: clips,
                timelineFPS: 30
            )
        )
        #expect(overwritten.keptClipID == "clip_a")
        #expect(overwritten.removedClipID == "clip_b")
        #expect(overwritten.clips.map(\.id) == ["clip_a", "overlay"])
        #expect(overwritten.clips[0].timelineStartFrame == 0)
        #expect(overwritten.clips[0].timelineEndFrame == 150)
        #expect(overwritten.clips[0].sourceStartFrame == 0)
        #expect(overwritten.clips[0].sourceEndFrame == 150)
        #expect(overwritten.clips[1].id == "overlay")
    }

    @Test func clipMergeProposalHealsSplitPiecesAndRejectsSourceExhaustion() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, fps: 24),
            mappedClip(id: "clip_c", order: 2, startFrame: 150, endFrame: 240)
        ]
        let split = try #require(
            NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: "clip_b",
                at: 120,
                in: clips,
                timelineFPS: 30
            )
        )

        let mergeProposal = try #require(
            NLEMulticlipTimelinePlanner.clipMergeProposal(
                clipID: "clip_b",
                edge: .trailing,
                requestedFrameDelta: 1,
                in: split.clips,
                timelineFPS: 30
            )
        )
        #expect(mergeProposal.coveredClipID == "clip_b_cut_120")
        #expect(mergeProposal.allowsMerge)
        #expect(mergeProposal.joinDirection == .next)

        let exhausted = [
            mappedClip(id: "clip_d", order: 0, startFrame: 0, endFrame: 90, displayName: "D.mov", sourceMediaFrameCount: 90),
            mappedClip(id: "clip_e", order: 1, startFrame: 90, endFrame: 150, displayName: "E.mov")
        ]
        #expect(
            NLEMulticlipTimelinePlanner.clipMergeProposal(
                clipID: "clip_d",
                edge: .trailing,
                requestedFrameDelta: 1,
                in: exhausted,
                timelineFPS: 30
            ) == nil
        )
    }

    @Test func adjustmentAvailabilityDisablesArrowsAtHardBoundaries() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, sourceMediaFrameCount: 120),
            mappedClip(id: "clip_b", order: 1, startFrame: 120, endFrame: 121, sourceStartFrame: 30, sourceMediaFrameCount: 90),
            mappedClip(id: "clip_c", order: 2, startFrame: 150, endFrame: 240, sourceStartFrame: 30, sourceMediaFrameCount: 120)
        ]

        let first = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: "clip_a",
                in: clips,
                minimumFrameCount: 2
            )
        )
        #expect(first.canLengthenLeading == false)
        #expect(first.canLengthenTrailing == true)
        #expect(first.nextGapFrames == 30)
        #expect(first.canShortenLeading == true)
        #expect(first.canShortenTrailing == true)

        let middle = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: "clip_b",
                in: clips,
                minimumFrameCount: 2
            )
        )
        #expect(middle.frameCount == 1)
        #expect(middle.canShortenLeading == false)
        #expect(middle.canShortenTrailing == false)
        #expect(middle.canLengthenLeading == true)
        #expect(middle.canLengthenTrailing == true)
        #expect(middle.previousGapFrames == 30)
        #expect(middle.nextGapFrames == 29)

        let last = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: "clip_c",
                in: clips,
                minimumFrameCount: 2
            )
        )
        #expect(last.canLengthenLeading == true)
        #expect(last.canLengthenTrailing == false)
        #expect(last.previousGapFrames == 29)
    }

    @Test func adjustingClipLengthensIntoGapAndShortensToMinimum() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 120, endFrame: 180, sourceStartFrame: 30, sourceMediaFrameCount: 120),
            mappedClip(id: "clip_c", order: 2, startFrame: 210, endFrame: 270)
        ]

        let lengthenedLeading = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_b",
                edge: .leading,
                direction: .lengthen,
                frameDelta: 100,
                in: clips,
                timelineFPS: 30,
                minimumFrameCount: 10
            )
        )
        #expect(lengthenedLeading.appliedFrameDelta == 30)
        #expect(lengthenedLeading.clips.map(\.timelineStartFrame) == [0, 90, 210])
        #expect(lengthenedLeading.clips.map(\.timelineEndFrame) == [90, 180, 270])
        #expect(lengthenedLeading.clips[1].sourceFrameCount == 90)
        #expect(lengthenedLeading.clips[1].sourceStartFrame == 0)
        #expect(lengthenedLeading.clips[1].sourceEndFrame == 90)

        let shortenedTrailing = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_b",
                edge: .trailing,
                direction: .shorten,
                frameDelta: 100,
                in: lengthenedLeading.clips,
                timelineFPS: 30,
                minimumFrameCount: 10
            )
        )
        #expect(shortenedTrailing.appliedFrameDelta == 80)
        #expect(shortenedTrailing.clips[1].timelineStartFrame == 90)
        #expect(shortenedTrailing.clips[1].timelineEndFrame == 100)
        #expect(shortenedTrailing.clips[1].sourceFrameCount == 10)
        #expect(shortenedTrailing.clips[1].sourceStartFrame == 0)
        #expect(shortenedTrailing.clips[1].sourceEndFrame == 10)
        #expect(shortenedTrailing.clips.map(\.timelineStartFrame) == [0, 90, 130])
        #expect(shortenedTrailing.clips.map(\.timelineEndFrame) == [90, 100, 190])

        let lengthenedTrailing = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_b",
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 999,
                in: shortenedTrailing.clips,
                timelineFPS: 30,
                minimumFrameCount: 10
            )
        )
        #expect(lengthenedTrailing.appliedFrameDelta == 110)
        #expect(lengthenedTrailing.clips[1].timelineEndFrame == 210)
        #expect(lengthenedTrailing.clips[1].sourceFrameCount == 120)
        #expect(lengthenedTrailing.clips[1].sourceStartFrame == 0)
        #expect(lengthenedTrailing.clips[1].sourceEndFrame == 120)
        #expect(lengthenedTrailing.clips[2].timelineStartFrame == 210)
        #expect(lengthenedTrailing.clips[2].timelineEndFrame == 270)
        #expect(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_b",
                edge: .leading,
                direction: .lengthen,
                frameDelta: 1,
                in: lengthenedLeading.clips,
                timelineFPS: 30,
                minimumFrameCount: 10
            ) == nil
        )
    }

    @Test func shorteningClipRipplesFollowingClipsWithoutCreatingGap() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150),
            mappedClip(id: "clip_c", order: 2, startFrame: 150, endFrame: 210)
        ]

        let trailing = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_a",
                edge: .trailing,
                direction: .shorten,
                frameDelta: 30,
                in: clips,
                timelineFPS: 30,
                minimumFrameCount: 1
            )
        )
        #expect(trailing.clips.map(\.timelineStartFrame) == [0, 60, 120])
        #expect(trailing.clips.map(\.timelineEndFrame) == [60, 120, 180])
        #expect(trailing.timelineTotalFrames == 180)

        let leading = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_b",
                edge: .leading,
                direction: .shorten,
                frameDelta: 30,
                in: clips,
                timelineFPS: 30,
                minimumFrameCount: 1
            )
        )
        #expect(leading.clips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(leading.clips.map(\.timelineEndFrame) == [90, 120, 180])
        #expect(leading.clips[1].sourceStartFrame == 30)
        #expect(leading.clips[1].sourceEndFrame == 60)
        #expect(leading.timelineTotalFrames == 180)
    }

    @Test func snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 120, endFrame: 180, sourceStartFrame: 24, sourceMediaFrameCount: 120),
            mappedClip(id: "clip_c", order: 2, startFrame: 210, endFrame: 270),
            mappedClip(id: "overlay", order: 3, startFrame: 10, endFrame: 40, trackID: "overlay", trackOrder: 1)
        ]

        let snapped = try #require(
            NLEMulticlipTimelinePlanner.snappingClipToPreviousGap(
                clipID: "clip_b",
                in: clips,
                timelineFPS: 30
            )
        )

        #expect(snapped.clipID == "clip_b")
        #expect(snapped.previousClipID == "clip_a")
        #expect(snapped.removedGapStartFrame == 90)
        #expect(snapped.removedGapEndFrame == 120)
        #expect(snapped.removedGapFrameCount == 30)
        #expect(snapped.originalTimelineStartFrame == 120)
        #expect(snapped.originalTimelineEndFrame == 180)
        #expect(snapped.timelineStartFrame == 90)
        #expect(snapped.timelineEndFrame == 150)
        #expect(snapped.timelineTotalFrames == 270)
        #expect(snapped.clips.map(\.id) == ["clip_a", "clip_b", "clip_c", "overlay"])
        #expect(snapped.clips.map(\.timelineStartFrame) == [0, 90, 210, 10])
        #expect(snapped.clips.map(\.timelineEndFrame) == [90, 150, 270, 40])
        #expect(snapped.clips[1].sourceStartFrame == clips[1].sourceStartFrame)
        #expect(snapped.clips[1].sourceEndFrame == clips[1].sourceEndFrame)
        #expect(snapped.clips[1].sourceFrameCount == clips[1].sourceFrameCount)
        #expect(snapped.clips[2] == clips[2])
        #expect(snapped.clips[3] == clips[3])

        #expect(
            NLEMulticlipTimelinePlanner.snappingClipToPreviousGap(
                clipID: "clip_a",
                in: clips,
                timelineFPS: 30
            ) == nil
        )
        let clipCSnap = try #require(
            NLEMulticlipTimelinePlanner.snappingClipToPreviousGap(
                clipID: "clip_c",
                in: snapped.clips,
                timelineFPS: 30
            )
        )
        #expect(clipCSnap.previousClipID == "clip_b")
        #expect(clipCSnap.removedGapFrameCount == 60)
        #expect(clipCSnap.timelineStartFrame == 150)
        #expect(clipCSnap.timelineEndFrame == 210)
    }

    @Test func trailingLengthenStopsAtFollowingClipWhenNoGapExists() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, sourceMediaFrameCount: 180),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150),
            mappedClip(id: "clip_c", order: 2, startFrame: 150, endFrame: 210)
        ]

        let availability = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: "clip_a",
                in: clips,
                minimumFrameCount: 10
            )
        )
        #expect(availability.nextGapFrames == 0)
        #expect(availability.canLengthenTrailing)
        #expect(availability.trailingLengthenRoomFrames == 90)
        let lengthened = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_a",
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 30,
                in: clips,
                timelineFPS: 30,
                minimumFrameCount: 10
            )
        )
        #expect(lengthened.appliedFrameDelta == 30)
        #expect(lengthened.clips.map(\.timelineStartFrame) == [0, 120, 180])
        #expect(lengthened.clips.map(\.timelineEndFrame) == [120, 180, 240])
        #expect(lengthened.timelineTotalFrames == 240)
    }

    @Test func trailingLengthenExtendsLastClipIntoRemainingSource() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, sourceMediaFrameCount: 210)
        ]

        let adjusted = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_b",
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 45,
                in: clips,
                timelineFPS: 30,
                minimumFrameCount: 10
            )
        )

        #expect(adjusted.appliedFrameDelta == 45)
        #expect(adjusted.clips.map(\.timelineStartFrame) == [0, 90])
        #expect(adjusted.clips.map(\.timelineEndFrame) == [90, 195])
        #expect(adjusted.clips[1].sourceEndFrame == 105)
        #expect(adjusted.timelineTotalFrames == 195)
    }

    @Test func leadingLengthenStopsAtPreviousClipWhenNoGapExists() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, sourceMediaFrameCount: 120),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, sourceStartFrame: 30, sourceMediaFrameCount: 120),
            mappedClip(id: "clip_c", order: 2, startFrame: 150, endFrame: 210, sourceMediaFrameCount: 120)
        ]

        let availability = try #require(
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: "clip_b",
                in: clips,
                minimumFrameCount: 10
            )
        )
        #expect(availability.previousGapFrames == 0)
        #expect(availability.canLengthenLeading)
        #expect(availability.leadingLengthenRoomFrames == 30)
        let lengthened = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_b",
                edge: .leading,
                direction: .lengthen,
                frameDelta: 999,
                in: clips,
                timelineFPS: 30,
                minimumFrameCount: 10
            )
        )
        #expect(lengthened.appliedFrameDelta == 30)
        #expect(lengthened.clips.map(\.timelineStartFrame) == [0, 90, 180])
        #expect(lengthened.clips.map(\.timelineEndFrame) == [90, 180, 240])
        #expect(lengthened.clips[1].sourceStartFrame == 0)
        #expect(lengthened.clips[1].sourceEndFrame == 90)
        #expect(lengthened.timelineTotalFrames == 240)
    }

    // MARK: - KPD-154 #5 per-instance lineage

    // A media-add mints a fresh instance token every time, so re-adding the same
    // file (same URL/displayName) yields independent instances.
    @Test func appendedClipsMintDistinctLineagePerMediaAdd() {
        let draft = NLEMulticlipTimelinePlanner.MediaDraft(
            sourceURL: URL(fileURLWithPath: "/tmp/Same.mov"),
            displayName: "Same.mov",
            duration: 3,
            fps: 30,
            sourceSize: CGSize(width: 1280, height: 720)
        )
        let clips = NLEMulticlipTimelinePlanner.appendedClips(
            after: [],
            mediaDrafts: [draft, draft],
            timelineFPS: 30
        )
        #expect(clips.count == 2)
        #expect(clips[0].sourceInstanceID != clips[1].sourceInstanceID)

        let laterClips = NLEMulticlipTimelinePlanner.appendedClips(
            after: clips,
            mediaDrafts: [draft],
            timelineFPS: 30
        )
        #expect(laterClips[0].sourceInstanceID != clips[0].sourceInstanceID)
        #expect(laterClips[0].sourceInstanceID != clips[1].sourceInstanceID)
    }

    // Split derives both pieces from one instance and must copy its lineage — a
    // minted (non-fallback) origin token proves propagation, not coincidence.
    @Test func splittingClipPropagatesLineageToBothPieces() throws {
        let clips = [mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, instance: "minted-a")]
        let result = try #require(
            NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: "clip_a",
                at: 45,
                in: clips,
                timelineFPS: 30
            )
        )
        #expect(result.clips.count == 2)
        #expect(result.clips[0].sourceInstanceID == "minted-a")
        #expect(result.clips[1].sourceInstanceID == "minted-a")
    }

    // Trim/adjust and reorder both route through `remappingClip`, so they retain
    // the clip's instance lineage (as do join/overwrite/gap-snap/delete-shift).
    @Test func adjustingAndMovingClipsKeepLineage() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, instance: "minted-a"),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 150, instance: "minted-b")
        ]
        let adjusted = try #require(
            NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: "clip_a",
                edge: .trailing,
                direction: .shorten,
                frameDelta: 30,
                in: clips,
                timelineFPS: 30
            )
        )
        #expect(adjusted.clips.first { $0.id == "clip_a" }?.sourceInstanceID == "minted-a")

        let moved = try #require(
            NLEMulticlipTimelinePlanner.movingClip(
                clipID: "clip_b",
                direction: .previous,
                in: clips,
                timelineFPS: 30
            )
        )
        #expect(moved.clips.first { $0.id == "clip_a" }?.sourceInstanceID == "minted-a")
        #expect(moved.clips.first { $0.id == "clip_b" }?.sourceInstanceID == "minted-b")
    }
}

private func mappedClip(
    id: String,
    order: Int,
    startFrame: Int,
    endFrame: Int,
    displayName: String = "Clip.mov",
    fps: Double = 30,
    trackID: String = "video_track_0",
    trackType: String = "video",
    trackOrder: Int = 0,
    kind: MediaAssetKind = .video,
    sourceStartFrame: Int = 0,
    sourceMediaFrameCount: Int? = nil,
    instance: String? = nil
) -> AISSProjectMappedClip {
    let duration = FrameClockSync.time(for: max(1, endFrame - startFrame), fps: 30)
    let sourceFrameCount = max(1, FrameClockSync.frameCount(duration: duration, fps: fps))
    return AISSProjectMappedClip(
        id: id,
        timelineTrackID: trackID,
        timelineTrackType: trackType,
        timelineTrackOrder: trackOrder,
        order: order,
        kind: kind,
        sourceURL: URL(fileURLWithPath: "/tmp/\(displayName)"),
        displayName: displayName,
        timelineStartFrame: startFrame,
        timelineEndFrame: endFrame,
        timelineStart: FrameClockSync.time(for: startFrame, fps: 30),
        timelineEnd: FrameClockSync.time(for: endFrame, fps: 30),
        sourceFrameCount: sourceFrameCount,
        sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
        sourceStartFrame: sourceStartFrame,
        sourceEndFrame: sourceStartFrame + sourceFrameCount,
        sourceMediaFrameCount: max(sourceMediaFrameCount ?? (sourceStartFrame + sourceFrameCount), sourceStartFrame + sourceFrameCount),
        fps: fps,
        sourceSize: CGSize(width: 1920, height: 1080),
        sourceInstanceID: instance
    )
}
