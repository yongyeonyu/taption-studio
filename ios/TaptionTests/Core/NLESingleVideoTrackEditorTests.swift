import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

struct NLESingleVideoTrackEditorTests {
    @Test(arguments: [1, 10, 100, 300])
    func rebuildPreservesEveryUnchangedOriginal(count: Int) {
        let clips = (0..<count).map {
            mappedClip(id: "clip_\($0)", order: $0, startFrame: $0 * 30, endFrame: ($0 + 1) * 30)
        }
        #expect(NLESingleVideoTrackEngineAdapter.rebuild(
            clips.map(packageClip), originals: clips, timelineFPS: 30
        ) == clips)
    }

    @Test func rebuildResolvesUniqueAmbiguousAndMissingSourceTemplates() throws {
        let original = mappedClip(id: "original", order: 0, startFrame: 0, endFrame: 60)
        let sharedSource = try #require(NLESingleVideoTrackEngineAdapter.rebuild(
            [packageClip(original).remapped(id: "shared")], originals: [original], timelineFPS: 30
        )?.first)
        let fallback = mappedClip(id: "fallback", order: 2, startFrame: 60, endFrame: 120)
        let renamed = packageClip(original).remapped(id: "new", sourceStartFrame: 10, sourceEndFrame: 30)
        let unique = try #require(NLESingleVideoTrackEngineAdapter.rebuild(
            [renamed], originals: [original, fallback], splitTemplateID: fallback.id, timelineFPS: 30
        )?.first)
        #expect(unique.sourceURL == original.sourceURL)
        #expect(unique.sourceStartFrame == 10)
        #expect(unique.sourceEndFrame == 30)
        let ambiguous = try #require(NLESingleVideoTrackEngineAdapter.rebuild(
            [renamed], originals: [original, sharedSource, fallback],
            splitTemplateID: fallback.id, timelineFPS: 30
        )?.first)
        #expect(ambiguous.sourceURL == fallback.sourceURL)
        #expect(NLESingleVideoTrackEngineAdapter.rebuild(
            [renamed], originals: [original, sharedSource], timelineFPS: 30
        ) == nil)
        #expect(NLESingleVideoTrackEngineAdapter.rebuild(
            [renamed], originals: [fallback], timelineFPS: 30
        ) == nil)
        #expect(NLESingleVideoTrackEngineAdapter.rebuild(
            [packageClip(original)], originals: [original, original], timelineFPS: 30
        ) == nil)
        let sameID = try #require(NLESingleVideoTrackEngineAdapter.rebuild(
            [packageClip(original).remapped(sourceEndFrame: 90)],
            originals: [original, sharedSource, fallback], splitTemplateID: fallback.id, timelineFPS: 30
        )?.first)
        #expect(sameID.sourceURL == original.sourceURL)
        #expect(sameID.sourceEndFrame == 90)
    }

    @Test func trimChangesTimelineAndSourceRangeOnOneVideoTrack() throws {
        let clip = mappedClip(
            id: "clip_a",
            order: 0,
            startFrame: 0,
            endFrame: 120,
            sourceStartFrame: 30,
            sourceMediaFrameCount: 300
        )

        let application = NLESingleVideoTrackEditor.apply(
            .trim(
                clipID: clip.id,
                edge: .leading,
                direction: .shorten,
                frameDelta: 15,
                minimumFrameCount: 1
            ),
            to: [clip],
            timelineFPS: 30
        )
        guard case let .success(.trimmed(result)) = application else {
            Issue.record("Expected a successful trim, got \(application)")
            return
        }

        let updated = try #require(result.clips.first)
        // Ripple trim removes the leading source frames without opening a gap.
        #expect(updated.timelineStartFrame == 0)
        #expect(updated.timelineEndFrame == 105)
        #expect(updated.sourceStartFrame == 45)
        #expect(updated.sourceEndFrame == 150)
    }

    @Test func addCutKeepsOneTrackAndCreatesContiguousSourceRanges() throws {
        let clip = mappedClip(
            id: "clip_a",
            order: 0,
            startFrame: 0,
            endFrame: 120,
            sourceStartFrame: 30,
            sourceMediaFrameCount: 300
        )

        let application = NLESingleVideoTrackEditor.apply(
            .addCut(clipID: clip.id, timelineFrame: 60, minimumSideFrames: 1),
            to: [clip],
            timelineFPS: 30
        )
        guard case let .success(.cutAdded(result)) = application else {
            Issue.record("Expected a successful cut, got \(application)")
            return
        }

        let ordered = result.clips.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        #expect(ordered.count == 2)
        #expect(ordered.map(\.timelineTrackID) == ["video_track_0", "video_track_0"])
        #expect(ordered.map(\.timelineStartFrame) == [0, 60])
        #expect(ordered.map(\.timelineEndFrame) == [60, 120])
        #expect(ordered.map(\.sourceStartFrame) == [30, 90])
        #expect(ordered.map(\.sourceEndFrame) == [90, 150])
    }

    @Test func moveReordersAdjacentClipsWithoutChangingTheirSourceRanges() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 30),
            mappedClip(id: "clip_b", order: 1, startFrame: 30, endFrame: 90),
            mappedClip(id: "clip_c", order: 2, startFrame: 90, endFrame: 120)
        ]
        let sourceRanges = Dictionary(
            uniqueKeysWithValues: clips.map { ($0.id, $0.sourceStartFrame..<$0.sourceEndFrame) }
        )

        let application = NLESingleVideoTrackEditor.apply(
            .move(clipID: "clip_b", direction: .previous),
            to: clips,
            timelineFPS: 30
        )
        guard case let .success(.moved(result)) = application else {
            Issue.record("Expected a successful move, got \(application)")
            return
        }

        let ordered = result.clips.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        #expect(ordered.map(\.id) == ["clip_b", "clip_a", "clip_c"])
        #expect(ordered.map(\.timelineStartFrame) == [0, 60, 90])
        for clip in ordered {
            #expect(sourceRanges[clip.id] == clip.sourceStartFrame..<clip.sourceEndFrame)
        }
    }

    @Test func moveToIndexReordersAcrossTheTrackInOneCommand() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 30),
            mappedClip(id: "clip_b", order: 1, startFrame: 30, endFrame: 90),
            mappedClip(id: "clip_c", order: 2, startFrame: 90, endFrame: 120)
        ]

        let application = NLESingleVideoTrackEditor.apply(
            .moveToIndex(clipID: "clip_a", sameTrackIndex: 2),
            to: clips,
            timelineFPS: 30
        )
        guard case let .success(.moved(result)) = application else {
            Issue.record("Expected a successful exact-index move, got \(application)")
            return
        }

        #expect(result.fromIndex == 0)
        #expect(result.toIndex == 2)
        #expect(result.clips.map(\.id) == ["clip_b", "clip_c", "clip_a"])
        #expect(result.clips.map(\.timelineStartFrame) == [0, 60, 90])
        #expect(result.clips.map(\.timelineEndFrame) == [60, 90, 120])
    }

    @Test func deleteClosesGapAndPreservesNonVideoItems() throws {
        let audio = mappedClip(
            id: "audio_a",
            order: 0,
            startFrame: 0,
            endFrame: 120,
            trackID: "audio_track_0",
            trackType: "audio",
            trackOrder: 1,
            kind: .audio
        )
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 30),
            mappedClip(id: "clip_b", order: 1, startFrame: 30, endFrame: 90),
            mappedClip(id: "clip_c", order: 2, startFrame: 90, endFrame: 120),
            audio
        ]

        let application = NLESingleVideoTrackEditor.apply(
            .delete(clipID: "clip_b"),
            to: clips,
            timelineFPS: 30
        )
        guard case let .success(.deleted(result)) = application else {
            Issue.record("Expected a successful delete, got \(application)")
            return
        }

        let video = result.clips
            .filter { $0.kind == .video }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        #expect(video.map(\.id) == ["clip_a", "clip_c"])
        #expect(video.map(\.timelineStartFrame) == [0, 30])
        #expect(video.map(\.timelineEndFrame) == [30, 60])
        #expect(result.clips.first(where: { $0.id == audio.id }) == audio)
    }

    @Test func rejectsMultipleVideoTracksWithoutMutatingInput() {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 30),
            mappedClip(
                id: "clip_b",
                order: 0,
                startFrame: 30,
                endFrame: 60,
                trackID: "video_track_1",
                trackOrder: 1
            )
        ]

        let application = NLESingleVideoTrackEditor.apply(
            .delete(clipID: "clip_a"),
            to: clips,
            timelineFPS: 30
        )
        guard case .failure(.multipleVideoTracks) = application else {
            Issue.record("Expected the one-video-track gate to fail, got \(application)")
            return
        }
        #expect(clips.map(\.id) == ["clip_a", "clip_b"])
    }

    @Test func rejectsOverlappingClipsBeforeApplyingCommand() {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 60),
            mappedClip(id: "clip_b", order: 1, startFrame: 45, endFrame: 90)
        ]

        let application = NLESingleVideoTrackEditor.apply(
            .move(clipID: "clip_b", direction: .previous),
            to: clips,
            timelineFPS: 30
        )
        guard case .failure(.overlappingClips) = application else {
            Issue.record("Expected overlap validation to fail, got \(application)")
            return
        }
    }

    @Test func timelineIndexAdapterFailsClosedForDuplicateClipIdentifiers() {
        let clips = [
            mappedClip(id: "duplicate", order: 0, startFrame: 0, endFrame: 10),
            mappedClip(id: "duplicate", order: 1, startFrame: 20, endFrame: 30)
        ]
        let index = NLETimelineIndexAdapter(clips: clips)

        #expect(index.clipCount == 0)
        #expect(index.syncedClipID(at: 5) == nil)
        #expect(index.clip(id: "duplicate") == nil)
    }

    @Test func packagedEditorMatchesEstablishedPlannerForEveryEditCommand() throws {
        let audio = mappedClip(
            id: "audio_a",
            order: 0,
            startFrame: 0,
            endFrame: 140,
            trackID: "audio_track_0",
            trackType: "audio",
            trackOrder: 1,
            kind: .audio
        )
        let clips = [
            mappedClip(
                id: "clip_a",
                order: 0,
                startFrame: 0,
                endFrame: 30,
                sourceMediaFrameCount: 180
            ),
            audio,
            mappedClip(
                id: "clip_b",
                order: 1,
                startFrame: 40,
                endFrame: 90,
                sourceStartFrame: 30,
                sourceMediaFrameCount: 180
            ),
            mappedClip(
                id: "clip_c",
                order: 2,
                startFrame: 100,
                endFrame: 140,
                sourceMediaFrameCount: 180
            )
        ]

        for (command, expected) in [
            (
                NLESingleVideoTrackEditor.Command.trim(
                    clipID: "clip_b",
                    edge: .leading,
                    direction: .shorten,
                    frameDelta: 7,
                    minimumFrameCount: 1
                ),
                try #require(NLEMulticlipTimelinePlanner.adjustingClip(
                    clipID: "clip_b",
                    edge: .leading,
                    direction: .shorten,
                    frameDelta: 7,
                    in: clips,
                    timelineFPS: 30
                )).clips
            ),
            (
                .trim(
                    clipID: "clip_b",
                    edge: .leading,
                    direction: .lengthen,
                    frameDelta: 15,
                    minimumFrameCount: 1
                ),
                try #require(NLEMulticlipTimelinePlanner.adjustingClip(
                    clipID: "clip_b",
                    edge: .leading,
                    direction: .lengthen,
                    frameDelta: 15,
                    in: clips,
                    timelineFPS: 30
                )).clips
            ),
            (
                .trim(
                    clipID: "clip_b",
                    edge: .trailing,
                    direction: .lengthen,
                    frameDelta: 15,
                    minimumFrameCount: 1
                ),
                try #require(NLEMulticlipTimelinePlanner.adjustingClip(
                    clipID: "clip_b",
                    edge: .trailing,
                    direction: .lengthen,
                    frameDelta: 15,
                    in: clips,
                    timelineFPS: 30
                )).clips
            ),
            (
                .addCut(clipID: "clip_b", timelineFrame: 65, minimumSideFrames: 1),
                try #require(NLEMulticlipTimelinePlanner.splittingClip(
                    targetClipID: "clip_b",
                    at: 65,
                    in: clips,
                    timelineFPS: 30
                )).clips
            ),
            (
                .moveToIndex(clipID: "clip_a", sameTrackIndex: 2),
                try #require(NLEMulticlipTimelinePlanner.movingClip(
                    clipID: "clip_a",
                    toSameTrackIndex: 2,
                    in: clips,
                    timelineFPS: 30
                )).clips
            ),
            (
                .delete(clipID: "clip_b"),
                try #require(NLEMulticlipTimelinePlanner.deletingClip(
                    targetClipID: "clip_b",
                    from: clips,
                    timelineFPS: 30
                )).clips
            )
        ] {
            guard case let .success(outcome) = NLESingleVideoTrackEditor.apply(
                command,
                to: clips,
                timelineFPS: 30
            ) else {
                Issue.record("Package-backed edit failed for \(command)")
                continue
            }
            #expect(outcome.clips == expected)
        }
    }
}

private func mappedClip(
    id: String,
    order: Int,
    startFrame: Int,
    endFrame: Int,
    sourceStartFrame: Int = 0,
    sourceMediaFrameCount: Int? = nil,
    trackID: String = "video_track_0",
    trackType: String = "video",
    trackOrder: Int = 0,
    kind: MediaAssetKind = .video
) -> AISSProjectMappedClip {
    let frameCount = max(1, endFrame - startFrame)
    let sourceEndFrame = sourceStartFrame + frameCount
    return AISSProjectMappedClip(
        id: id,
        timelineTrackID: trackID,
        timelineTrackType: trackType,
        timelineTrackOrder: trackOrder,
        order: order,
        kind: kind,
        sourceURL: URL(fileURLWithPath: "/tmp/\(id).mov"),
        displayName: "\(id).mov",
        timelineStartFrame: startFrame,
        timelineEndFrame: endFrame,
        timelineStart: FrameClockSync.time(for: startFrame, fps: 30),
        timelineEnd: FrameClockSync.time(for: endFrame, fps: 30),
        sourceFrameCount: frameCount,
        sourceDuration: FrameClockSync.time(for: frameCount, fps: 30),
        sourceStartFrame: sourceStartFrame,
        sourceEndFrame: sourceEndFrame,
        sourceMediaFrameCount: max(sourceMediaFrameCount ?? sourceEndFrame, sourceEndFrame),
        fps: 30,
        sourceSize: CGSize(width: 1_920, height: 1_080),
        sourceInstanceID: "instance_\(id)"
    )
}
