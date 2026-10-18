import AVFoundation
import CoreVideo
import Photos
import UIKit
import TaptionCoreEngine
import XCTest
@testable import Taption

/// Fixture bytes and expected frame IDs come from avs_sync_fixture.py, whose
/// rational oracle does not call any app timing code. Stage fixtures in Documents/AVS920D001.
final class BurnedSubtitleExportContentSyncTests: XCTestCase {
    func testClockNormalizationUsesResamplingWithoutChangingLargerRetimes() {
        XCTAssertEqual(BurnedSubtitleVideoExportRenderer.audioTimePitchAlgorithm(maxScaleDeviation: 0), .varispeed)
        XCTAssertEqual(BurnedSubtitleVideoExportRenderer.audioTimePitchAlgorithm(maxScaleDeviation: 0.00000084), .varispeed)
        XCTAssertEqual(BurnedSubtitleVideoExportRenderer.audioTimePitchAlgorithm(maxScaleDeviation: 0.002), .varispeed)
        XCTAssertEqual(BurnedSubtitleVideoExportRenderer.audioTimePitchAlgorithm(maxScaleDeviation: 0.00201), .spectral)
        XCTAssertEqual(BurnedSubtitleVideoExportRenderer.audioTimePitchAlgorithm(maxScaleDeviation: 0.5), .spectral)
    }
    func testGeneration96MappingCoalesces133ClipsToTwoMatchingAVRuns() {
        // Independent snapshot: only frame boundaries, no project IDs or content.
        let ranges: [Range<Int>] = [0..<329, 329..<463, 463..<635, 635..<875, 875..<1050, 1050..<2243, 2243..<2695, 2695..<3386, 3386..<3614, 3614..<3743, 3743..<4226, 4226..<4718, 4718..<5713, 5713..<5915, 5915..<7201, 7201..<7482, 7482..<8069, 8069..<8652, 8652..<9228, 9228..<9628, 9628..<10514, 10514..<11373, 11373..<11907, 11907..<12099, 12099..<12293, 12293..<12570, 12570..<12753, 12753..<13205, 13205..<13850, 13850..<14026, 14026..<14457, 14457..<14765, 14765..<15142, 15142..<15695, 15695..<15932, 15932..<16882, 16882..<17201, 17201..<17424, 17424..<18008, 18008..<18545, 18545..<18787, 18787..<19437, 19437..<19706, 19706..<19931, 19931..<21032, 21032..<21717, 21717..<21901, 21901..<22099, 22099..<22872, 22872..<23183, 23183..<23788, 23788..<23968, 23968..<25193, 25193..<25831, 25831..<26322, 26322..<26592, 26592..<27155, 27155..<27300, 27300..<27910, 27910..<28173, 28173..<28584, 28584..<28916, 28916..<29380, 29380..<30694, 30694..<30999, 30999..<31181, 31181..<33119, 33119..<33477, 33477..<34425, 34425..<35758, 35758..<36814, 36814..<37041, 37041..<37245, 37245..<37392, 37392..<37819, 37819..<39235, 39235..<39446, 39446..<39963, 39963..<41271, 41271..<41445, 41445..<42107, 43237..<43594, 43594..<43834, 43834..<44595, 44595..<45488, 45488..<45864, 45864..<46494, 46494..<46659, 46659..<47042, 47042..<47207, 47207..<47923, 47923..<48173, 48173..<48493, 48493..<48742, 48742..<48969, 48969..<49160, 49160..<49759, 49759..<50072, 50072..<52105, 52105..<52325, 52325..<52908, 52908..<53672, 53672..<53916, 53916..<54326, 54326..<54918, 54918..<55508, 55508..<55879, 55879..<56398, 56398..<56527, 56527..<57788, 57788..<58211, 58211..<58498, 58498..<58726, 58726..<58832, 58832..<59136, 59136..<59303, 59303..<60060, 60060..<61372, 61372..<62698, 62698..<63433, 63433..<63694, 63694..<64477, 64477..<65176, 65176..<65691, 65691..<66008, 66008..<67130, 67130..<68570, 68570..<69336, 69336..<70739, 70739..<72994, 72994..<73546, 73546..<74828, 74828..<76074]
        var cursor = 0
        let clips = ranges.enumerated().map { index, range -> AISSProjectMappedClip in
            defer { cursor += range.count }
            return AISSProjectMappedClip(
                id: "snapshot_\(index)", timelineTrackID: "video_track_0", timelineTrackOrder: 0,
                order: index, kind: .video, sourceURL: URL(fileURLWithPath: "/fixture.mov"), displayName: "fixture.mov",
                timelineStartFrame: cursor, timelineEndFrame: cursor + range.count,
                timelineStart: Double(cursor * 1001) / 60000, timelineEnd: Double((cursor + range.count) * 1001) / 60000,
                sourceFrameCount: range.count, sourceDuration: Double(range.count * 1001) / 60000,
                sourceStartFrame: range.lowerBound, sourceEndFrame: range.upperBound,
                sourceMediaFrameCount: 76074, fps: 60000.0 / 1001, sourceSize: CGSize(width: 320, height: 180)
            )
        }
        XCTAssertEqual(clips.count, 133)
        XCTAssertEqual(cursor, 74944)
        let audio = NLEMultisourceCompositionBuilder.audioRuns(for: clips)
        let video = NLEMultisourceCompositionBuilder.videoRuns(for: clips)
        XCTAssertEqual(audio.count, 2)
        XCTAssertEqual(video.count, 2)
        XCTAssertEqual(audio.map(\.sourceStartFrame), [0, 43237])
        XCTAssertEqual(audio.map(\.sourceEndFrame), [42107, 76074])
        XCTAssertEqual(video.map(\.sourceStartFrame), audio.map(\.sourceStartFrame))
        XCTAssertEqual(video.map(\.sourceEndFrame), audio.map(\.sourceEndFrame))
        XCTAssertEqual(audio.map(\.timelineStartFrame), [0, 42107])
        XCTAssertEqual(audio.map(\.timelineEndFrame), [42107, 74944])
        XCTAssertEqual(video.map(\.timelineStartFrame), audio.map(\.timelineStartFrame))
        XCTAssertEqual(video.map(\.timelineEndFrame), audio.map(\.timelineEndFrame))
        XCTAssertEqual(Double(42107 * 1001) / 60000, 702.4851166666667, accuracy: 1e-9)
    }

    func testMissingReaderDurationUsesExactFractionalFrame() {
        let duration = BurnedSubtitleExportTimingTrace.videoDuration(.invalid, fps: 60_000.0 / 1_001)
        XCTAssertEqual(CMTimeCompare(duration, CMTime(value: 1_001, timescale: 60_000)), 0)
        let lastPTS = CMTime(value: 74_943 * 1_001, timescale: 60_000)
        XCTAssertEqual(CMTimeAdd(lastPTS, duration).seconds, 1_250.3157333333334, accuracy: 1e-9)
        XCTAssertEqual(BurnedSubtitleExportTimingTrace.videoDuration(.zero, fps: 60_000.0 / 1_001), duration)
        let supplied = CMTime(value: 2_002, timescale: 60_000)
        XCTAssertEqual(BurnedSubtitleExportTimingTrace.videoDuration(supplied, fps: 60_000.0 / 1_001), supplied)
    }

    func testTraceSeparatesRawDurationFromSubmittedAndEncodedTiming() throws {
        var pixelBuffer: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(nil, 16, 16, kCVPixelFormatType_32BGRA, nil, &pixelBuffer), kCVReturnSuccess)
        let image = try XCTUnwrap(pixelBuffer)
        var format: CMVideoFormatDescription?
        XCTAssertEqual(CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: image, formatDescriptionOut: &format), noErr)
        let description = try XCTUnwrap(format)
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        XCTAssertEqual(CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: image, formatDescription: description, sampleTiming: &timing, sampleBufferOut: &sample), noErr)
        let buffer = try XCTUnwrap(sample)
        let trace = BurnedSubtitleExportTimingTrace(tracks: [])
        trace.record("reader_video", sample: buffer)
        trace.record("encoder_submit", sample: buffer, duration: CMTime(value: 1001, timescale: 60000))
        trace.record("encoder_output", sample: buffer, formatHint: description)
        let document = try XCTUnwrap(JSONSerialization.jsonObject(with: trace.json()) as? [String: Any])
        let counts = try XCTUnwrap(document["counters"] as? [String: [String: Any]])
        XCTAssertEqual(counts["reader_video"]?["invalidDurations"] as? Int, 1)
        XCTAssertEqual(counts["encoder_submit"]?["invalidDurations"] as? Int, 0)
        XCTAssertEqual(counts["encoder_submit"]?["lastEnd"] as? Double ?? -1, 1001.0 / 60000, accuracy: 1e-12)
        XCTAssertNil(counts["reader_video"]?["lastEnd"])
        XCTAssertEqual(counts["encoder_output"]?["formatHintMismatches"] as? Int, 0)
        XCTAssertEqual(document["evidence"] as? String, "timestamps_only_not_content_sync")
    }

    func testShortDeletedBurnedContent() async throws { try await renderFixture("short", deleted: true, burned: true) }
    func testShortDeletedFlattenedContent() async throws { try await renderFixture("short", deleted: true, burned: false) }
    func testShortUncutBurnedContent() async throws { try await renderFixture("short", deleted: false, burned: true) }
    func test60FPSContent() async throws { try await renderFixture("60fps", deleted: true, burned: true) }
    func test2997FPSContent() async throws { try await renderFixture("2997fps", deleted: true, burned: true) }
    func test44100HzContent() async throws { try await renderFixture("44100hz", deleted: true, burned: true) }
    func testSilentContent() async throws { try await renderFixture("silent", deleted: true, burned: true) }
    func testLongDeletedBurnedContent() async throws { try await renderFixture("long", deleted: true, burned: true) }

    /// Explicit device-only full-project lane. Provision immutable sidecar copies
    /// in AVS920D001/real-project; the saved project is never opened for writing.
    @MainActor
    func testRealProjectFullExport() async throws {
        try await renderRealProject(fullProject: true)
    }

    /// Short, representative real-project export for checking burned subtitle style.
    @MainActor
    func testRealProjectSubtitleStylePreview() async throws {
        try await renderRealProject(fullProject: false)
    }

    @MainActor
    private func renderRealProject(fullProject: Bool) async throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Requires the owner's original Photos asset on iPad.")
        #else
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AVS920D001/real-project")
        let provenanceURL = try XCTUnwrap(Bundle.main.url(forResource: "TaptionBuildProvenance", withExtension: "plist"))
        try Data(contentsOf: provenanceURL).write(to: folder.appendingPathComponent("installed-provenance.plist"))
        let decoder = JSONDecoder()
        let clipsData = try Data(contentsOf: folder.appendingPathComponent("timeline-clips.frames.json"))
        let subtitleData = try Data(contentsOf: folder.appendingPathComponent("timeline-subtitles.frames.json"))
        let savedClips = try decoder.decode(AISSProjectTimelineFrameSidecarStore.ClipSidecar.self, from: clipsData)
        let savedSubtitles = try decoder.decode(AISSProjectTimelineFrameSidecarStore.SubtitleSidecar.self, from: subtitleData)
        // Current readback is generation 97; all 133 clip records are byte-for-
        // byte equivalent after JSON decoding to the generation-96 baseline.
        XCTAssertEqual(savedClips.saveGeneration, 97)
        XCTAssertEqual(savedSubtitles.saveGeneration, savedClips.saveGeneration)
        XCTAssertEqual(savedClips.records.count, 133)
        XCTAssertEqual(savedClips.totalFrames, 74944)
        let firstClip = try XCTUnwrap(savedClips.records.first)
        let reference = try XCTUnwrap(savedClips.records.first?.sourceRef)
        XCTAssertTrue(savedClips.records.allSatisfy { $0.sourceRef == reference })
        let identifier = try XCTUnwrap(reference.replacingOccurrences(of: "ph:///", with: "").removingPercentEncoding)
        let photo = try XCTUnwrap(PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject)
        let source: AVAsset = try await withCheckedThrowingContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.version = .original
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestAVAsset(forVideo: photo, options: options) { asset, _, info in
                if let asset { continuation.resume(returning: asset) }
                else { continuation.resume(throwing: info?[PHImageErrorKey] as? Error ?? NSError(domain: "AVS920D001.original", code: 1)) }
            }
        }
        let fps = savedClips.fps.framesPerSecond
        let clips = savedClips.records.map { record in
            AISSProjectMappedClip(
                id: record.id, timelineTrackID: record.trackID, timelineTrackOrder: record.trackOrder,
                order: record.order, kind: .video, sourceURL: URL(string: reference)!, displayName: record.displayName,
                timelineStartFrame: record.timelineStartFrame, timelineEndFrame: record.timelineEndFrame,
                timelineStart: Double(record.timelineStartFrame) / fps, timelineEnd: Double(record.timelineEndFrame) / fps,
                sourceFrameCount: record.sourceEndFrame - record.sourceStartFrame,
                sourceDuration: Double(record.sourceEndFrame - record.sourceStartFrame) / fps,
                sourceStartFrame: record.sourceStartFrame, sourceEndFrame: record.sourceEndFrame,
                sourceMediaFrameCount: record.sourceMediaFrameCount, fps: fps,
                sourceSize: CGSize(width: record.sourceWidth, height: record.sourceHeight)
            )
        }
        let subtitles = try savedSubtitles.records.filter { !$0.isGap }.map { record in
            SubtitleSegment(
                id: try XCTUnwrap(UUID(uuidString: record.id)),
                index: record.index,
                start: Double(record.startFrame) / fps,
                end: Double(record.endFrame) / fps,
                text: record.text,
                speaker: record.speaker,
                speakerLineAssignments: record.speakerLineAssignments,
                speakerAvatarLinePerformances: record.speakerAvatarLinePerformances,
                source: record.source
            )
        }
        let exportClips: [AISSProjectMappedClip]
        let exportSubtitles: [SubtitleSegment]
        let exportName: String
        if fullProject {
            exportClips = clips
            exportSubtitles = subtitles
            exportName = "full-project"
        } else {
            let firstSubtitle = try XCTUnwrap(subtitles.first)
            let clip = try XCTUnwrap(clips.first {
                $0.timelineStart <= firstSubtitle.start && firstSubtitle.start < $0.timelineEnd
            })
            let frameCount = clip.timelineEndFrame - clip.timelineStartFrame
            let duration = Double(frameCount) / fps
            exportClips = [AISSProjectMappedClip(
                id: clip.id,
                timelineTrackID: clip.timelineTrackID,
                timelineTrackType: clip.timelineTrackType,
                timelineTrackOrder: clip.timelineTrackOrder,
                order: 0,
                kind: clip.kind,
                sourceURL: clip.sourceURL,
                displayName: clip.displayName,
                timelineStartFrame: 0,
                timelineEndFrame: frameCount,
                timelineStart: 0,
                timelineEnd: duration,
                sourceFrameCount: clip.sourceFrameCount,
                sourceDuration: clip.sourceDuration,
                sourceStartFrame: clip.sourceStartFrame,
                sourceEndFrame: clip.sourceEndFrame,
                sourceStart: clip.sourceStart,
                sourceEnd: clip.sourceEnd,
                sourceMediaFrameCount: clip.sourceMediaFrameCount,
                sourceMediaDuration: clip.sourceMediaDuration,
                fps: fps,
                sourceSize: clip.sourceSize,
                sourceInstanceID: clip.sourceInstanceID
            )]
            exportSubtitles = try subtitles.compactMap { subtitle in
                let start = max(subtitle.start, clip.timelineStart)
                let end = min(subtitle.end, clip.timelineEnd)
                guard end > start else { return nil }
                return SubtitleSegment(
                    id: subtitle.id,
                    index: subtitle.index,
                    start: start - clip.timelineStart,
                    end: end - clip.timelineStart,
                    text: subtitle.text,
                    speaker: subtitle.speaker,
                    speakerLineAssignments: subtitle.speakerLineAssignments,
                    speakerAvatarLinePerformances: subtitle.speakerAvatarLinePerformances,
                    source: subtitle.source
                )
            }
            XCTAssertFalse(exportSubtitles.isEmpty)
            exportName = "style-preview"
        }
        let settingsData = try Data(contentsOf: folder.appendingPathComponent("project-settings.json"))
        let settingsObject = try XCTUnwrap(JSONSerialization.jsonObject(with: settingsData) as? [String: Any])
        let styleObject = try XCTUnwrap(settingsObject["subtitle_style"])
        let settings = try decoder.decode(SubtitleStyleSettings.self, from: JSONSerialization.data(withJSONObject: styleObject))
        let canvasObject = try XCTUnwrap(settingsObject["video_canvas_display_settings"])
        let canvasSettings = try decoder.decode(VideoCanvasDisplaySettings.self, from: JSONSerialization.data(withJSONObject: canvasObject))
        // Production scales burned subtitle geometry against the active preview
        // width. Omitting it silently falls back to the 3840px canonical canvas.
        let activeScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        let window = try XCTUnwrap(
            activeScene?.windows.first(where: \.isKeyWindow) ?? activeScene?.windows.first,
            "Real-project export must use the same active preview surface as production."
        )
        let sourceSize = CGSize(
            width: firstClip.sourceWidth,
            height: firstClip.sourceHeight
        )
        let presentationReferenceWidth = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: window.bounds,
            settings: canvasSettings
        ).width
        XCTAssertTrue(presentationReferenceWidth.isFinite && presentationReferenceWidth > 0)
        print("AVS920D001 real-project subtitle reference width \(presentationReferenceWidth)")
        print("AVS920D001 real-project export mode=\(exportName) clips=\(exportClips.count) subtitles=\(exportSubtitles.count)")
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(clips: exportClips, transitions: [], assetForClip: { _ in source }, timelineFPS: fps)
        let result = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
            source: .runtimeAsset(.init(sourceID: identifier, displayName: "AVS920D001-real-project-\(exportName)", asset: product.composition,
                                       videoComposition: product.videoComposition, audioMix: product.audioMix, qualitySourceAssets: [source])),
            subtitles: exportSubtitles, settings: settings, outputFormat: .mov, fallbackBaseName: "AVS920D001-real-project-\(exportName)", fps: fps,
            canvasSettings: canvasSettings, presentationReferenceWidth: presentationReferenceWidth,
            reportProgress: { print("AVS920D001 real-project export \($0)") }
        )
        XCTAssertEqual(result.1.canvasSettings, canvasSettings)
        XCTAssertEqual(try XCTUnwrap(result.1.presentationReferenceWidth), presentationReferenceWidth, accuracy: 0.01)
        let saved = folder.appendingPathComponent("export-\(exportName)-\(UUID().uuidString).mov")
        try FileManager.default.moveItem(at: result.0, to: saved)
        try result.1.timingTraceJSON.write(to: saved.appendingPathExtension("timing.json"), atomically: true, encoding: .utf8)
        XCTAssertTrue(result.1.hardwareEncoderUsed)
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("timeline-clips.frames.json")), clipsData)
        print("AVS920D001 real-project output \(saved.path)")
        var exportedPhotoID: String?
        try await PHPhotoLibrary.shared().performChanges {
            exportedPhotoID = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: saved)?
                .placeholderForCreatedAsset?.localIdentifier
        }
        let photoID = try XCTUnwrap(exportedPhotoID)
        XCTAssertNotNil(PHAsset.fetchAssets(withLocalIdentifiers: [photoID], options: nil).firstObject)
        try photoID.write(to: saved.appendingPathExtension("photos-id.txt"), atomically: true, encoding: .utf8)
        print("AVS920D001 real-project Photos asset \(photoID)")
        // Export completion is not a content-sync or Photos-playback verdict.
        #endif
    }

    @MainActor
    private func renderFixture(_ name: String, deleted: Bool, burned: Bool) async throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Hardware encode requires physical iPad; this skip is not content-sync proof.")
        #else
        executionTimeAllowance = name == "long" ? 600 : 180
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AVS920D001/\(name)")
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: folder.appendingPathComponent("manifest.json")))
        let sourceURL = folder.appendingPathComponent("source.mov")
        let source = AVURLAsset(url: sourceURL)
        let rate = manifest.fps.split(separator: "/").compactMap { Int($0) }
        let numerator = rate[0], denominator = rate.count == 2 ? rate[1] : 1
        let fps = Double(numerator) / Double(denominator)
        let ranges = deleted
            ? (manifest.clip_ranges?.map { $0[0]..<$0[1] } ?? [0..<manifest.delete[0], manifest.delete[1]..<manifest.source_frames])
            : [0..<manifest.source_frames]
        var cursor = 0
        let clips = ranges.enumerated().map { index, range -> AISSProjectMappedClip in
            defer { cursor += range.count }
            return AISSProjectMappedClip(
                id: "avs_\(index)", timelineTrackID: "video_track_0", timelineTrackOrder: 0,
                order: index, kind: .video, sourceURL: sourceURL, displayName: "source.mov",
                timelineStartFrame: cursor, timelineEndFrame: cursor + range.count,
                timelineStart: Double(cursor * denominator) / Double(numerator),
                timelineEnd: Double((cursor + range.count) * denominator) / Double(numerator),
                sourceFrameCount: range.count, sourceDuration: Double(range.count * denominator) / Double(numerator),
                sourceStartFrame: range.lowerBound, sourceEndFrame: range.upperBound,
                sourceMediaFrameCount: manifest.source_frames, fps: fps, sourceSize: CGSize(width: 320, height: 180)
            )
        }
        print("AVS920D001 \(name): building composition")
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: clips, transitions: [], assetForClip: { _ in source }, timelineFPS: fps
        )
        // Keep the regression on the actual renderer path. Separate native
        // Reader experiments and their content measurements are in Reports.
        let runtime = BurnedSubtitleVideoExportSource.runtimeAsset(BurnedSubtitleVideoExportRuntimeAsset(
            sourceID: "AVS920D001", displayName: "fixture.mov", asset: product.composition,
            videoComposition: product.videoComposition, audioMix: product.audioMix, qualitySourceAssets: [source]
        ))
        print("AVS920D001 \(name): starting hardware export")
        let result: (URL, BurnedSubtitleVideoExportPlan)
        if burned {
            result = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
                source: runtime,
                subtitles: [SubtitleSegment(index: 1, start: 0, end: Double(cursor) / fps, text: "AV sync")],
                settings: .desktopDefault, outputFormat: .mov, fallbackBaseName: "AVS920D001", fps: fps,
                reportProgress: { print("AVS920D001 hardware progress \($0)") }
            )
        } else {
            result = try await BurnedSubtitleVideoExportRenderer.prepareAndRenderFlattenedVideo(
                source: runtime, outputFormat: .mov, fallbackBaseName: "AVS920D001", fps: fps
            )
        }
        print("AVS920D001 \(name): hardware export finished")
        let prefix = "\(deleted ? "deleted" : "uncut")-\(burned ? "burned" : "flat")"
        let saved = folder.appendingPathComponent("\(prefix)-\(UUID().uuidString).mov")
        try FileManager.default.copyItem(at: result.0, to: saved)
        try result.1.timingTraceJSON.write(to: saved.appendingPathExtension("timing.json"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: result.0.deletingLastPathComponent()) }
        XCTAssertTrue(result.1.hardwareEncoderUsed)
        if deleted { XCTAssertEqual(result.1.audioRoute, "reencode_lpcm") }
        try await assertContent(AVURLAsset(url: saved), manifest: manifest, ranges: ranges, numerator: numerator, denominator: denominator)
        #endif
    }

    func testContentDetectorRejectsMalformedFiles() async throws {
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AVS920D001")
        let manifestURL = root.appendingPathComponent("short/manifest.json")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: manifestURL.path),
                          "Stage AVS920D001/short and negative-controls fixtures in Documents first")
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifestURL))
        let ranges = [0..<manifest.delete[0], manifest.delete[1]..<manifest.source_frames]
        try await assertContent(AVURLAsset(url: root.appendingPathComponent("short/reference.mov")), manifest: manifest, ranges: ranges, numerator: 60000, denominator: 1001)
        for name in ["audio-delay-2frames", "video-60fps-speed-error", "deletion-boundary-plus-1frame"] {
            do {
                try await assertContent(AVURLAsset(url: root.appendingPathComponent("negative-controls/\(name).mov")), manifest: manifest, ranges: ranges, numerator: 60000, denominator: 1001)
                XCTFail("Content detector accepted malformed file: \(name)")
            } catch let mismatch as ContentMismatch {
                switch (name, mismatch) {
                case ("audio-delay-2frames", .audioTiming),
                     ("video-60fps-speed-error", .videoTiming),
                     ("deletion-boundary-plus-1frame", .videoFrame): break
                default: XCTFail("Wrong rejection for \(name): \(mismatch)")
                }
            }
        }
    }

    private enum ContentMismatch: Error {
        case videoFrame(index: Int, actual: Int, expected: Int)
        case videoCount(actual: Int, expected: Int)
        case videoTiming(index: Int, actual: Double, expected: Double)
        case audioCount(actual: Int, expected: Int)
        case audioTiming(maximum: Double, span: Double)
    }

    private struct Manifest: Decodable {
        let fps: String
        let sample_rate: Int
        let source_frames: Int
        let delete: [Int]
        let clip_ranges: [[Int]]?
        let events: [Event]
        struct Event: Decodable { let frame: Int }
    }

    @concurrent
    private func assertContent(_ asset: AVAsset, manifest: Manifest, ranges: [Range<Int>], numerator: Int, denominator: Int) async throws {
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let video = try XCTUnwrap(videoTracks.first)
        let reader = try AVAssetReader(asset: asset)
        defer { reader.cancelReading() }
        let output = AVAssetReaderTrackOutput(track: video, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        let expected = ranges.flatMap { Array($0) }
        var index = 0
        while let sample = autoreleasepool(invoking: { output.copyNextSampleBuffer() }) {
            try autoreleasepool {
                let buffer = try XCTUnwrap(CMSampleBufferGetImageBuffer(sample))
                CVPixelBufferLockBaseAddress(buffer, .readOnly)
                defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
                let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
                let base = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
                let row = CVPixelBufferGetBytesPerRow(buffer)
                let levels = (0..<22).map { cell in Int(base[(20 * height / 180) * row + ((22 + cell * 12) * width / 320) * 4]) }
                let threshold = (levels[0] + levels[1]) / 2
                let decoded = (0..<20).reduce(0) { $0 | ((levels[$1 + 2] > threshold ? 1 : 0) << $1) }
                guard index < expected.count else { throw ContentMismatch.videoCount(actual: index + 1, expected: expected.count) }
                guard decoded == expected[index] else { throw ContentMismatch.videoFrame(index: index, actual: decoded, expected: expected[index]) }
                let target = Double(index * denominator) / Double(numerator)
                let actual = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                guard actual.isFinite, abs(actual - target) <= 1e-5 else { throw ContentMismatch.videoTiming(index: index, actual: actual, expected: target) }
                index += 1
                if index % 1_000 == 0 { print("AVS920D001 decoding video frame \(index)") }
            }
        }
        XCTAssertEqual(reader.status, .completed, reader.error?.localizedDescription ?? "")
        guard index == expected.count else { throw ContentMismatch.videoCount(actual: index, expected: expected.count) }
        print("AVS920D001 content: decoded \(index) video frames; reading audio")
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let audio = try XCTUnwrap(audioTracks.first)
        let audioRange = try await audio.load(.timeRange)
        let audioReader = try AVAssetReader(asset: asset)
        defer { audioReader.cancelReading() }
        let audioSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false, AVNumberOfChannelsKey: 1, AVSampleRateKey: manifest.sample_rate
        ]
        let audioOutput = AVAssetReaderTrackOutput(track: audio, outputSettings: audioSettings)
        audioReader.add(audioOutput)
        XCTAssertTrue(audioReader.startReading())
        var onsets: [Double] = []
        var audioEnd = 0.0
        var nextAllowed = -Double.infinity
        while let sample = autoreleasepool(invoking: { audioOutput.copyNextSampleBuffer() }) {
            try autoreleasepool {
                let block = try XCTUnwrap(CMSampleBufferGetDataBuffer(sample))
                var pcm = [Int16](repeating: 0, count: CMBlockBufferGetDataLength(block) / 2)
                let status = pcm.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }
                XCTAssertEqual(status, kCMBlockBufferNoErr)
                let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                audioEnd = max(audioEnd, pts + Double(pcm.count) / Double(manifest.sample_rate))
                for (i, value) in pcm.enumerated() where abs(Int(value)) > 4_000 {
                    let time = pts + Double(i) / Double(manifest.sample_rate)
                    if time >= nextAllowed { onsets.append(time); nextAllowed = time + 0.02 }
                }
            }
        }
        print("AVS920D001 content: decoded audio through \(audioEnd), pulses \(onsets.count)")
        XCTAssertEqual(audioReader.status, .completed, audioReader.error?.localizedDescription ?? "")
        let expectedEnd = Double(expected.count * denominator) / Double(numerator)
        XCTAssertEqual(min(audioEnd, audioRange.end.seconds), expectedEnd, accuracy: max(Double(denominator) / Double(numerator) + 1 / Double(manifest.sample_rate), 1024.0 / Double(manifest.sample_rate)), "Valid audio extent after container/composition end trim")
        let positions = Dictionary(uniqueKeysWithValues: expected.enumerated().map { ($0.element, $0.offset) })
        let targets = manifest.events.compactMap { positions[$0.frame] }.map { Double($0 * denominator) / Double(numerator) }
        guard onsets.count == targets.count else { throw ContentMismatch.audioCount(actual: onsets.count, expected: targets.count) }
        if targets.isEmpty { return }
        let offsets = zip(onsets, targets).map { $0 - $1 }
        let frame = Double(denominator) / Double(numerator)
        let evidence = try JSONSerialization.data(withJSONObject: [
            "asset_type": String(describing: type(of: asset)), "sample_rate": manifest.sample_rate,
            "expected_events": targets, "decoded_events": onsets, "offsets": offsets
        ], options: [.sortedKeys])
        let attachment = XCTAttachment(data: evidence, uniformTypeIdentifier: "public.json")
        attachment.name = "AVS920D001 audio content measurements"
        attachment.lifetime = .keepAlways
        add(attachment)
        let maximum = offsets.map(abs).max() ?? .infinity
        let span = (offsets.max() ?? .infinity) - (offsets.min() ?? 0)
        guard maximum <= frame + 1 / Double(manifest.sample_rate), span <= frame else {
            throw ContentMismatch.audioTiming(maximum: maximum, span: span)
        }
    }
}
