import CoreGraphics
import Foundation
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// Frame-native timeline records of a `.finalier` generation: sorted half-open
/// frame ranges keyed by stable ids (never one entry per frame), semantic
/// validation, and hydration of the existing subtitle / synced-clip indexes
/// straight from the persisted frames. Persistence itself is proven by
/// `FinalierProjectStoreTests`; here the record layer is checked at scale.
struct AISSProjectTimelineFrameSidecarStoreTests {
    private typealias Store = AISSProjectTimelineFrameSidecarStore

    // 30 minutes at 59.94 fps: 1800s * 60000/1001 ≈ 107,892 frames.
    private static let ntscRate = Store.RationalRate(numerator: 60_000, denominator: 1_001)
    private static let totalFrames = 107_892
    private static let subtitleCount = 1_000
    private static let clipCount = 314

    /// 1,000 non-overlapping subtitles spread across the 30-minute timeline —
    /// stable ids, half-open [startFrame, endFrame). One record per subtitle.
    private func makeSubtitleRecords(count: Int = subtitleCount) -> [Store.SubtitleFrameRecord] {
        (0..<count).map { i in
            let start = i * 107
            return Store.SubtitleFrameRecord(
                id: UUID().uuidString,
                index: i + 1,
                startFrame: start,
                endFrame: start + 90,
                text: "caption line \(i)",
                speaker: i % 3 == 0 ? "Speaker \(i % 2)" : nil,
                isGap: i % 50 == 49,
                source: "stt"
            )
        }
    }

    /// 314 contiguous clips — stable ids, timeline and source both half-open.
    private func makeClipRecords(count: Int = clipCount) -> [Store.ClipFrameRecord] {
        (0..<count).map { i in
            let start = i * 343
            return Store.ClipFrameRecord(
                id: "clip_\(i)",
                trackID: "video_track_0",
                trackType: "video",
                trackOrder: 0,
                order: i,
                kind: "video",
                sourceInstanceID: "instance_\(i)",
                sourceRef: "file:///media/movie_\(i).mov",
                displayName: "Clip \(i)",
                timelineStartFrame: start,
                timelineEndFrame: start + 343,
                sourceStartFrame: 100,
                sourceEndFrame: 443,
                sourceMediaFrameCount: 90_000,
                sourceFPS: Self.ntscRate,
                sourceWidth: 1_920,
                sourceHeight: 1_080,
                isDeleted: false
            )
        }
    }


    private func makeProjectURL() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-frame-records-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Sample.finalier", isDirectory: true)
    }

    private func segments(from records: [Store.SubtitleFrameRecord], fps: Double) -> [SubtitleSegment] {
        TimelineFrameSidecarIndexBuilder.subtitleSegments(from: records, fps: fps)
    }

    private func mappedClips(from records: [Store.ClipFrameRecord]) -> [AISSProjectMappedClip] {
        TimelineFrameSidecarIndexBuilder.clips(from: records)
    }

    @Test func largeProjectRoundTripsExactStableIDsAndFrameRanges() throws {
        let projectURL = try makeProjectURL()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent())
        }
        let fps = Self.ntscRate.framesPerSecond
        let expectedSubtitles = makeSubtitleRecords()
        let expectedClips = makeClipRecords()
        let snapshot = TaptionFinalierSaveSnapshot(
            destinationURL: projectURL,
            subtitles: segments(from: expectedSubtitles, fps: fps),
            clips: mappedClips(from: expectedClips),
            fps: fps,
            totalFrames: Self.totalFrames,
            environment: .empty,
            styleSettings: .desktopDefault
        )
        _ = try FinalierProjectStore.publish(snapshot: snapshot)
        let opened = try FinalierProjectStore.open(url: projectURL)

        let subtitleRecords = opened.decoded.subtitles.records
        #expect(subtitleRecords.count == Self.subtitleCount)
        #expect(subtitleRecords.map(\.id) == expectedSubtitles.sorted(by: Store.subtitleOrder).map(\.id))
        #expect(subtitleRecords.map(\.startFrame) == expectedSubtitles.sorted(by: Store.subtitleOrder).map(\.startFrame))
        #expect(subtitleRecords.map(\.endFrame) == expectedSubtitles.sorted(by: Store.subtitleOrder).map(\.endFrame))
        #expect(subtitleRecords.map(\.isGap) == expectedSubtitles.sorted(by: Store.subtitleOrder).map(\.isGap))
        let clipRecords = opened.decoded.timeline.clips
        #expect(clipRecords.count == Self.clipCount)
        #expect(clipRecords.map(\.id) == expectedClips.sorted(by: Store.clipOrder).map(\.id))
        #expect(clipRecords.map(\.timelineStartFrame) == expectedClips.map(\.timelineStartFrame))
        #expect(clipRecords.map(\.sourceInstanceID) == expectedClips.map(\.sourceInstanceID))
        #expect(opened.decoded.timeline.fps == Self.ntscRate)
        #expect(opened.decoded.timeline.totalFrames >= Self.totalFrames)
        // Persisted as ranges: far fewer records than frames.
        #expect(subtitleRecords.count < Self.totalFrames)
    }

    @Test func v2RoundTripsSignedSubtitleFramesAndClipsPlaybackAtZero() throws {
        let negative = Store.SubtitleFrameRecord(
            id: UUID().uuidString, index: 7, startFrame: -45, endFrame: 30,
            text: "signed", speaker: nil, isGap: false, source: "manual"
        )
        let segment = TimelineFrameSidecarIndexBuilder.subtitleSegments(from: [negative], fps: 30)[0]
        #expect(SubtitleTimeEditing.signedFrame(for: segment.start, fps: 30) == -45)
        #expect(SubtitleTimeEditing.signedFrame(for: segment.end, fps: 30) == 30)
        let index = TimelineFrameSidecarIndexBuilder.subtitleFrameIndex(from: [negative], fps: 30)
        #expect(index.activeSegmentID(currentFrame: 0) == UUID(uuidString: negative.id))
        #expect(Store.validate(subtitleRecords: [negative]))
        #expect(!Store.validate(subtitleRecords: [negative], allowsNegativeStart: false))
    }

    @Test func hydratedRecordsPrewarmSubtitleAndClipIndexesWithWorkingLookups() throws {
        let subtitles = makeSubtitleRecords()
        let clips = makeClipRecords()
        let subtitleIndex = TimelineFrameSidecarIndexBuilder.subtitleFrameIndex(
            from: subtitles, fps: Self.ntscRate.framesPerSecond
        )
        #expect(subtitleIndex.segmentCount == Self.subtitleCount)
        let middle = subtitles[500]
        #expect(subtitleIndex.activeSegmentID(currentFrame: middle.startFrame + 10)
            == UUID(uuidString: middle.id))
        #expect(subtitleIndex.segment(id: UUID(uuidString: middle.id)!)?.text == middle.text)
        #expect(subtitleIndex.activeSegmentID(currentFrame: middle.startFrame + 100) == nil)

        let clipIndex = TimelineFrameSidecarIndexBuilder.clipIndex(from: clips)
        #expect(clipIndex.clipCount == Self.clipCount)
        let target = clips[200]
        #expect(clipIndex.syncedClipID(at: target.timelineStartFrame + 5) == target.id)
        #expect(clipIndex.clip(id: target.id)?.timelineEndFrame == target.timelineEndFrame)
    }

    @Test func recordsAreSortedRangesNotPerFrameObjects() throws {
        let subtitles = makeSubtitleRecords()
        let clips = makeClipRecords()
        #expect(subtitles.count < Self.totalFrames / 50)
        #expect(subtitles == subtitles.sorted(by: Store.subtitleOrder))
        #expect(clips == clips.sorted(by: Store.clipOrder))
        #expect(Store.validate(subtitleRecords: subtitles))
        #expect(Store.validate(clipRecords: clips))
        // Unsorted input is not a valid record set.
        #expect(!Store.validate(subtitleRecords: subtitles.reversed()))
    }

    @Test func malformedRecordsAreRejectedBeforeAnythingIsWritten() throws {
        let projectURL = try makeProjectURL()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent())
        }
        // Zero-length and duplicate-id ranges are not valid half-open ranges.
        let duplicateID = UUID()
        let overlapping = [
            SubtitleSegment(id: duplicateID, index: 1, start: 0, end: 1, text: "a"),
            SubtitleSegment(id: duplicateID, index: 2, start: 2, end: 3, text: "b")
        ]
        let snapshot = TaptionFinalierSaveSnapshot(
            destinationURL: projectURL, subtitles: overlapping, clips: [], fps: 30, totalFrames: 100,
            environment: .empty, styleSettings: .desktopDefault
        )
        #expect(throws: FinalierProjectStoreError.self) {
            try FinalierProjectStore.publish(snapshot: snapshot)
        }
        #expect(!FileManager.default.fileExists(atPath: projectURL.path))
    }

    @Test func contentViewModelBuildersMapModelsToFrameRecordsAndRoundTrip() throws {
        let projectURL = try makeProjectURL()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent())
        }
        let fps = 60_000.0 / 1_001.0
        let avatarPerformance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(pack: .expression, tile: 5),
            animationSeed: 314
        )
        let segments = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "one", source: "stt"),
            SubtitleSegment(
                index: 2, start: 1.5, end: 2.25, text: "two", speaker: "00",
                speakerAvatarLinePerformances: [avatarPerformance]
            ),
            SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "three", isGap: true)
        ]
        let clips = (0..<2).map { i in
            AISSProjectMappedClip(
                id: "clip_\(i)", order: i, kind: .video,
                sourceURL: URL(string: "file:///m\(i).mov"), displayName: "Clip \(i)",
                timelineStartFrame: i * 60, timelineEndFrame: (i + 1) * 60,
                timelineStart: Double(i), timelineEnd: Double(i + 1),
                sourceFrameCount: 60, sourceDuration: 1.0, sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 600, fps: fps, sourceSize: CGSize(width: 1920, height: 1080)
            )
        }
        let subtitleRecords = ContentViewModel.timelineSubtitleFrameRecords(from: segments, fps: fps)
        let clipRecords = ContentViewModel.timelineClipFrameRecords(from: clips)
        #expect(subtitleRecords[0].startFrame == FrameClockSync.frame(for: 0.0, fps: fps, mode: .nearest))
        #expect(subtitleRecords[1].startFrame == FrameClockSync.frame(for: 1.5, fps: fps, mode: .nearest))
        #expect(subtitleRecords.map(\.text) == ["one", "two", "three"])
        #expect(subtitleRecords[1].speakerAvatarLinePerformances?.first == avatarPerformance.normalized)
        #expect(clipRecords[1].timelineStartFrame == 60)
        #expect(clipRecords[0].sourceFPS == Self.ntscRate)

        _ = try FinalierProjectStore.publish(snapshot: TaptionFinalierSaveSnapshot(
            destinationURL: projectURL, subtitles: segments, clips: clips, fps: fps, totalFrames: 120,
            environment: .empty, styleSettings: .desktopDefault
        ))
        let opened = try FinalierProjectStore.open(url: projectURL)
        let clipIndex = TimelineFrameSidecarIndexBuilder.clipIndex(
            from: opened.decoded.timeline.clips.map {
                $0.replacingSourceRef($0.sourceRef.flatMap { opened.mediaURLByID[$0]?.absoluteString })
            }
        )
        #expect(clipIndex.clipCount == 2)
        #expect(clipIndex.syncedClipID(at: 70) == "clip_1")
        let restored = TimelineFrameSidecarIndexBuilder.subtitleSegments(
            from: opened.decoded.subtitles.records, fps: fps
        )
        #expect(restored[1].speakerAvatarPerformance(at: 0) == avatarPerformance.normalized)
        #expect(restored.map(\.isGap) == [false, false, true])
    }
}
