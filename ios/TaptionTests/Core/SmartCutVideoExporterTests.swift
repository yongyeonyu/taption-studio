import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import Testing
@testable import Taption

/// LLC929F253: smart-cut export end to end on a generated H.264 fixture whose
/// frame index is encoded as a flat gray level, plus the timeline mapping.
@Suite(.serialized)
struct SmartCutVideoExporterTests {
    private static let fps: Int32 = 30
    private static let frameCount = 90
    private static let keyframeInterval = 10

    /// Gray level of source frame `index`; 8 levels apart within any 30 frames.
    private static func gray(_ index: Int) -> UInt8 {
        UInt8((index % 30) * 8 + 8)
    }

    @Test func exportCopiesWholeGOPsReencodesCutsAndKeepsEveryFrameInOrder() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SmartCutVideoExporterTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("source.mov")
        try await Self.writeFixture(to: sourceURL)
        let asset = AVURLAsset(url: sourceURL)

        func time(_ frame: Int) -> CMTime { CMTime(value: CMTimeValue(frame), timescale: Self.fps) }
        // Clip A = source frames 15..<52 (cut inside GOPs on both ends),
        // clip B = source frames 5..<25 placed after it (reordered source).
        let segments = [
            SmartCutVideoSegment(asset: asset, sourceStart: time(15), sourceEnd: time(52),
                                 outputStart: time(0), outputEnd: time(37)),
            SmartCutVideoSegment(asset: asset, sourceStart: time(5), sourceEnd: time(25),
                                 outputStart: time(37), outputEnd: time(57))
        ]
        let outputURL = directory.appendingPathComponent("out.mov")
        let diagnostics = try await SmartCutVideoExporter.export(
            request: SmartCutVideoExportRequest(
                segments: segments,
                cues: [
                    SmartCutSubtitleCue(start: time(3), end: time(20), text: "첫 자막"),
                    SmartCutSubtitleCue(start: time(40), end: time(50), text: "Second")
                ],
                subtitleLanguageCode: "und",
                outputURL: outputURL
            ),
            reportProgress: { _ in }
        )

        #expect(diagnostics.copiedFrameCount > 0)
        #expect(diagnostics.reencodedFrameCount > 0)
        #expect(diagnostics.copiedFrameCount + diagnostics.reencodedFrameCount == 57)
        #expect(diagnostics.subtitleSampleCount == 2)

        let output = AVURLAsset(url: outputURL)
        let subtitleTracks = try await output.loadTracks(withMediaType: .subtitle)
        #expect(subtitleTracks.count == 1)

        let expected = Array(15..<52) + Array(5..<25)
        let decoded = try await Self.decodedGrayLevels(of: output)
        #expect(decoded.count == expected.count)
        for (offset, sourceIndex) in expected.enumerated() where offset < decoded.count {
            let difference = abs(Int(decoded[offset]) - Int(Self.gray(sourceIndex)))
            #expect(difference <= 3, "output frame \(offset) should be source frame \(sourceIndex), got level \(decoded[offset]) (expected \(Self.gray(sourceIndex)))")
        }
    }

    @Test func audioFormatsAreCompatibleByRateAndChannelCountNotLayoutBytes() {
        let a = SmartCutAudioFormat(sampleRate: 48_000, channelCount: 6, channelLayout: Data([1, 2, 3]))
        let b = SmartCutAudioFormat(sampleRate: 48_000, channelCount: 6, channelLayout: Data([9, 9, 9]))
        #expect(a == b)
        // Discriminating controls: rate and channel count still decide.
        #expect(a != SmartCutAudioFormat(sampleRate: 44_100, channelCount: 6, channelLayout: Data([1, 2, 3])))
        #expect(a != SmartCutAudioFormat(sampleRate: 48_000, channelCount: 8, channelLayout: Data([1, 2, 3])))
    }

    @Test func timelineBuilderMapsHardCutsAndRejectsGaps() throws {
        func clip(
            _ id: String,
            order: Int,
            timeline: Range<Int>,
            source: Range<Int>,
            fps: Double = 30
        ) -> AISSProjectMappedClip {
            AISSProjectMappedClip(
                id: id,
                order: order,
                kind: .video,
                sourceURL: URL(fileURLWithPath: "/tmp/source.mov"),
                displayName: "source.mov",
                timelineStartFrame: timeline.lowerBound,
                timelineEndFrame: timeline.upperBound,
                timelineStart: Double(timeline.lowerBound) / 30,
                timelineEnd: Double(timeline.upperBound) / 30,
                sourceFrameCount: source.count,
                sourceDuration: Double(source.count) / fps,
                sourceStartFrame: source.lowerBound,
                sourceEndFrame: source.upperBound,
                sourceStart: Double(source.lowerBound) / fps,
                sourceEnd: Double(source.upperBound) / fps,
                sourceMediaFrameCount: 900,
                sourceMediaDuration: 30,
                fps: fps,
                sourceSize: nil,
                sourceInstanceID: "instance"
            )
        }
        let ranges = try SmartCutTimelineRequestBuilder.clipRanges(clips: [
            clip("b", order: 1, timeline: 30..<50, source: 100..<120),
            clip("a", order: 0, timeline: 0..<30, source: 200..<230)
        ], timelineFPS: 30)
        #expect(ranges.map(\.clipID) == ["a", "b"])
        #expect(ranges[1].sourceStart == SmartCutTimelineRequestBuilder.time(frame: 100, fps: 30))
        #expect(ranges[1].outputStart == SmartCutTimelineRequestBuilder.time(frame: 30, fps: 30))

        #expect(throws: SmartCutTimelineRequestBuilder.Rejection.gapOrOverlap(clipID: "b")) {
            try SmartCutTimelineRequestBuilder.clipRanges(clips: [
                clip("a", order: 0, timeline: 0..<30, source: 0..<30),
                clip("b", order: 1, timeline: 31..<50, source: 40..<59)
            ], timelineFPS: 30)
        }

        let cues = SmartCutTimelineRequestBuilder.cues(
            subtitles: [
                SubtitleSegment(index: 1, start: 0, end: 1, text: " 안녕 "),
                SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true),
                SubtitleSegment(index: 3, start: 2, end: 3, text: "   ")
            ],
            fps: 30
        )
        #expect(cues.map(\.text) == ["안녕"])
        #expect(SmartCutTimelineRequestBuilder.outputFilename(baseName: "AUDI_A6.mov") == "AUDI_A6_cut_01.mov")
    }

    @Test func timelineBuilderSeparatesTimelineAndSourceRatesAndRejectsRetiming() throws {
        func clip(_ id: String, timeline: Range<Int>, source: Range<Int>, fps: Double) -> AISSProjectMappedClip {
            AISSProjectMappedClip(
                id: id,
                order: timeline.lowerBound,
                kind: .video,
                sourceURL: URL(fileURLWithPath: "/tmp/\(id).mov"),
                displayName: "\(id).mov",
                timelineStartFrame: timeline.lowerBound,
                timelineEndFrame: timeline.upperBound,
                timelineStart: Double(timeline.lowerBound) / 30,
                timelineEnd: Double(timeline.upperBound) / 30,
                sourceFrameCount: source.count,
                sourceDuration: Double(source.count) / fps,
                sourceStartFrame: source.lowerBound,
                sourceEndFrame: source.upperBound,
                sourceStart: Double(source.lowerBound) / fps,
                sourceEnd: Double(source.upperBound) / fps,
                sourceMediaFrameCount: 900,
                sourceMediaDuration: 30,
                fps: fps,
                sourceSize: nil,
                sourceInstanceID: id
            )
        }

        let ranges = try SmartCutTimelineRequestBuilder.clipRanges(clips: [
            clip("source30", timeline: 0..<30, source: 0..<30, fps: 30),
            clip("source60", timeline: 30..<60, source: 60..<120, fps: 60)
        ], timelineFPS: 30)
        #expect(CMTimeCompare(ranges[1].sourceStart, SmartCutTimelineRequestBuilder.time(frame: 60, fps: 60)) == 0)
        #expect(CMTimeCompare(ranges[1].sourceEnd, SmartCutTimelineRequestBuilder.time(frame: 120, fps: 60)) == 0)
        #expect(CMTimeCompare(ranges[1].outputStart, SmartCutTimelineRequestBuilder.time(frame: 30, fps: 30)) == 0)
        #expect(CMTimeCompare(ranges[1].outputEnd, SmartCutTimelineRequestBuilder.time(frame: 60, fps: 30)) == 0)
        #expect(CMTimeCompare(ranges[0].outputEnd, ranges[1].outputStart) == 0)

        #expect(throws: SmartCutTimelineRequestBuilder.Rejection.unsupportedClip(clipID: "speed-change")) {
            try SmartCutTimelineRequestBuilder.clipRanges(clips: [
                clip("speed-change", timeline: 0..<30, source: 60..<105, fps: 60)
            ], timelineFPS: 30)
        }
        #expect(throws: SmartCutTimelineRequestBuilder.Rejection.unsupportedClip(clipID: "bad-source-rate")) {
            try SmartCutTimelineRequestBuilder.clipRanges(clips: [
                clip("bad-source-rate", timeline: 0..<30, source: 0..<30, fps: .infinity)
            ], timelineFPS: 30)
        }
        #expect(throws: SmartCutTimelineRequestBuilder.Rejection.unsupportedClip(clipID: "bad-timeline-rate")) {
            try SmartCutTimelineRequestBuilder.clipRanges(clips: [
                clip("bad-timeline-rate", timeline: 0..<30, source: 0..<30, fps: 30)
            ], timelineFPS: 0)
        }
        #expect(throws: SmartCutTimelineRequestBuilder.Rejection.unsupportedClip(clipID: "huge-source-rate")) {
            try SmartCutTimelineRequestBuilder.clipRanges(clips: [
                clip("huge-source-rate", timeline: 0..<30, source: 0..<30, fps: .greatestFiniteMagnitude)
            ], timelineFPS: 30)
        }
        #expect(throws: SmartCutTimelineRequestBuilder.Rejection.unsupportedClip(clipID: "huge-timeline-rate")) {
            try SmartCutTimelineRequestBuilder.clipRanges(clips: [
                clip("huge-timeline-rate", timeline: 0..<30, source: 0..<30, fps: 30)
            ], timelineFPS: .greatestFiniteMagnitude)
        }
    }

    @Test func compressedEditMappingPreservesPresentationTimeAndRejectsSpeedChanges() throws {
        let duration = CMTime(value: 3003, timescale: 1000)
        let mapping = CMTimeMapping(source: CMTimeRange(start: CMTime(value: 2, timescale: 30), duration: duration),
                                    target: CMTimeRange(start: .zero, duration: duration))
        #expect(try SmartCutSourceCatalog.compressedTimeOffset(mappings: [mapping]) == CMTime(value: -2, timescale: 30))
        let delayed = CMTimeMapping(source: CMTimeRange(start: .zero, duration: duration),
                                    target: CMTimeRange(start: CMTime(value: 1, timescale: 2), duration: duration))
        #expect(try SmartCutSourceCatalog.compressedTimeOffset(mappings: [delayed]) == CMTime(value: 1, timescale: 2))
        let spedUp = CMTimeMapping(source: mapping.source,
                                   target: CMTimeRange(start: .zero, duration: CMTimeMultiplyByRatio(duration, multiplier: 1, divisor: 2)))
        #expect(throws: SmartCutVideoExportError.incompatibleSources("compressed_edit_mapping")) {
            try SmartCutSourceCatalog.compressedTimeOffset(mappings: [spedUp])
        }
    }

    @Test func outputNamesPersistAndNeverOverwriteAnExistingExport() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SmartCutNames-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sentinelURL = directory.appendingPathComponent("AUDI_A6_cut_01.mov")
        let sentinel = Data("existing result".utf8)
        try sentinel.write(to: sentinelURL)
        let storeURL = directory.appendingPathComponent("names.json")
        let owner = SmartCutExportNameStore(storeURL: storeURL)
        #expect(try await owner.reserveOutputURL(baseName: "AUDI_A6.mov", directory: directory).lastPathComponent == "AUDI_A6_cut_02.mov")
        #expect(try await owner.reserveOutputURL(baseName: "audi_a6.LRF", directory: directory).lastPathComponent == "audi_a6_cut_03.mov")
        let reopened = SmartCutExportNameStore(storeURL: storeURL)
        #expect(try await reopened.reserveOutputURL(baseName: "AUDI_A6.mp4", directory: directory).lastPathComponent == "AUDI_A6_cut_04.mov")
        async let first = reopened.reserveOutputURL(baseName: "AUDI_A6.mov", directory: directory)
        async let second = reopened.reserveOutputURL(baseName: "AUDI_A6.mov", directory: directory)
        let reserved = try await [first, second]
        #expect(Set(reserved.map(\.lastPathComponent)) == ["AUDI_A6_cut_05.mov", "AUDI_A6_cut_06.mov"])
        #expect(try Data(contentsOf: sentinelURL) == sentinel)
        #expect(SmartCutTimelineRequestBuilder.outputFilename(baseName: "a/b\\c\n.mov") == "a_b_c__cut_01.mov")
        #expect(SmartCutTimelineRequestBuilder.outputFilename(baseName: "   ") == "FINALiER_cut_01.mov")
        #expect(SmartCutTimelineRequestBuilder.outputFilename(baseName: String(repeating: "한", count: 200)+".mov").utf8.count <= 240)

        let sourceURL = directory.appendingPathComponent("source.mov")
        try await Self.writeFixture(to: sourceURL)
        let original = try Data(contentsOf: sourceURL)
        let asset = AVURLAsset(url: sourceURL)
        let end = CMTime(value: 90, timescale: 30)
        do {
            _ = try await SmartCutVideoExporter.export(request: .init(
                segments: [.init(asset: asset, sourceStart: .zero, sourceEnd: end, outputStart: .zero, outputEnd: end)],
                cues: [], subtitleLanguageCode: "und", outputURL: sourceURL), reportProgress: { _ in })
            Issue.record("An existing source/output file must be rejected")
        } catch {
            #expect(error as? SmartCutVideoExportError == .writerFailed("output already exists"))
        }
        #expect(try Data(contentsOf: sourceURL) == original)
    }

    @Test func exportPreservesSixChannelAudioAndItsLayout() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SmartCut51-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("surround.mov")
        try await Self.writeFixture(to: sourceURL, audioSampleRate: 48_000, audioChannels: 6)
        let asset = AVURLAsset(url: sourceURL)
        let outputURL = directory.appendingPathComponent("out.mov")
        let diagnostics = try await SmartCutVideoExporter.export(request: .init(
            segments: [.init(asset: asset, sourceStart: Self.syncTime(10), sourceEnd: Self.syncTime(40),
                             outputStart: .zero, outputEnd: Self.syncTime(30))],
            cues: [], subtitleLanguageCode: "und", outputURL: outputURL), reportProgress: { _ in })
        #expect(diagnostics.hasAudio)

        let output = AVURLAsset(url: outputURL)
        let track = try #require(try await output.loadTracks(withMediaType: .audio).first)
        let description = try #require(try await track.load(.formatDescriptions).first)
        let basic = try #require(CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee)
        #expect(basic.mChannelsPerFrame == 6)
        var layoutSize = 0
        let layout = try #require(CMAudioFormatDescriptionGetChannelLayout(description, sizeOut: &layoutSize))
        #expect(layout.pointee.mChannelLayoutTag == kAudioChannelLayoutTag_MPEG_5_1_A)

        // The six interleaved channels carry the source samples, not a downmix.
        func decode(_ asset: AVAsset, from startSample: Int) async throws -> [Float32] {
            let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
            let reader = try AVAssetReader(asset: asset)
            defer { reader.cancelReading() }
            let out = AVAssetReaderTrackOutput(track: track, outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 6,
                AVChannelLayoutKey: Self.layoutData(tag: kAudioChannelLayoutTag_MPEG_5_1_A),
                AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false
            ])
            reader.add(out)
            #expect(reader.startReading())
            var values: [Float32] = []
            while let buffer = out.copyNextSampleBuffer() {
                guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
                var data = Data(count: CMBlockBufferGetDataLength(block))
                _ = data.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }
                values.append(contentsOf: data.withUnsafeBytes { Array($0.bindMemory(to: Float32.self)) })
            }
            return Array(values.dropFirst(startSample * 6))
        }
        let sourceStart = Self.sample(frame: 10, rate: 48_000)
        let expected = Array(try await decode(asset, from: sourceStart).prefix(48_000 * 6))
        let actual = Array(try await decode(output, from: 0).prefix(48_000 * 6))
        #expect(actual.count == expected.count && actual.count > 0)
        #expect(zip(actual, expected).allSatisfy { $0 == $1 })
        // Discriminating control: channel 1 differs from channel 0 by design.
        #expect(actual[0] != actual[1])
    }

    @Test func exportKeepsBFrameOrderAndLosslessAudioAcrossReorderedCuts() async throws {
        for sampleRate: Int32 in [48_000, 44_100] {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SmartCutSync-\(UUID())")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let sourceURL = directory.appendingPathComponent("bframes.mov")
            try await Self.writeFixture(to: sourceURL, audioSampleRate: sampleRate, reordered: true)
            let asset = AVURLAsset(url: sourceURL)
            // Short clips around GOP boundaries and reordered source ranges
            // expose a one-sample drift that a duration-only check can miss.
            let ranges = [15..<76, 5..<29, 60..<89, 1..<2, 29..<30, 40..<69]
            var cursor = 0
            var expectedAudio: [Float32] = []
            let sourceAudio = try await Self.decodedPCM(of: asset, sampleRate: sampleRate)
            let segments = ranges.map { range in
                let start = Self.sample(frame: range.lowerBound, rate: sampleRate)
                let count = Self.sample(frame: cursor + range.count, rate: sampleRate) - Self.sample(frame: cursor, rate: sampleRate)
                expectedAudio.append(contentsOf: sourceAudio[start..<start+count])
                let segment = SmartCutVideoSegment(asset: asset,
                    sourceStart: Self.syncTime(range.lowerBound), sourceEnd: Self.syncTime(range.upperBound),
                    outputStart: Self.syncTime(cursor), outputEnd: Self.syncTime(cursor + range.count))
                cursor += range.count
                return segment
            }
            let outputURL = directory.appendingPathComponent("out.mov")
            let diagnostics = try await SmartCutVideoExporter.export(request: .init(
                segments: segments, cues: [], subtitleLanguageCode: "und", outputURL: outputURL), reportProgress: { _ in })
            #expect(diagnostics.hasAudio)
            #expect(diagnostics.copiedFrameCount > 0)
            let output = AVURLAsset(url: outputURL)
            let expectedFrames = ranges.flatMap { Array($0) }
            let decoded = try await Self.decodedGrayLevels(of: output)
            #expect(decoded.count == expectedFrames.count)
            for (offset, frame) in expectedFrames.enumerated() where offset < decoded.count {
                #expect(abs(Int(decoded[offset]) - Int(Self.gray(frame))) <= 3, "B-frame cut \(sampleRate) Hz frame \(offset)")
            }
            let timeline = try await Self.decodedPCMTimeline(of: output, sampleRate: sampleRate)
            let actual = timeline.values
            #expect(timeline.firstSample == 0)
            #expect(timeline.discontinuities.isEmpty, "PCM output must have no missing or repeated samples at cuts")
            #expect(timeline.lastSampleEnd == Int64(expectedAudio.count))
            #expect(actual.count == expectedAudio.count)
            let mismatches = zip(actual, expectedAudio).enumerated().filter { $0.element.0 != $0.element.1 }
            if let first = mismatches.first {
                let a = max(0, first.offset - 3), b = min(actual.count, first.offset + 6)
                print("SMARTCUT PCM", sampleRate, "mismatchCount", mismatches.count,
                      "first", first.offset, "actual", Array(actual[a..<b]),
                      "expected", Array(expectedAudio[a..<b]),
                      "maximumError", mismatches.map { abs($0.element.0 - $0.element.1) }.max() ?? 0)
            }
            #expect(zip(actual, expectedAudio).allSatisfy { $0 == $1 }, "PCM samples must not receive another lossy encode or a sample shift")

            let gapURL = directory.appendingPathComponent("gap.mov")
            let invalidSegments = [
                SmartCutVideoSegment(asset: asset, sourceStart: Self.syncTime(5), sourceEnd: Self.syncTime(20),
                                     outputStart: .zero, outputEnd: Self.syncTime(15)),
                SmartCutVideoSegment(asset: asset, sourceStart: Self.syncTime(30), sourceEnd: Self.syncTime(45),
                                     outputStart: Self.syncTime(16), outputEnd: Self.syncTime(31))
            ]
            do {
                _ = try await SmartCutVideoExporter.export(request: .init(
                    segments: invalidSegments, cues: [], subtitleLanguageCode: "und", outputURL: gapURL
                ), reportProgress: { _ in })
                Issue.record("A timeline gap must not silently shift the audio")
            } catch {
                #expect(error as? SmartCutVideoExportError == .incompatibleSources("timeline_gap_or_overlap"))
            }
            #expect(!FileManager.default.fileExists(atPath: gapURL.path))

            let retimedURL = directory.appendingPathComponent("retimed.mov")
            do {
                _ = try await SmartCutVideoExporter.export(request: .init(
                    segments: [SmartCutVideoSegment(
                        asset: asset, sourceStart: Self.syncTime(5), sourceEnd: Self.syncTime(20),
                        outputStart: .zero, outputEnd: Self.syncTime(16)
                    )], cues: [], subtitleLanguageCode: "und", outputURL: retimedURL
                ), reportProgress: { _ in })
                Issue.record("An unsupported speed change must not trim audio against unretimed video")
            } catch {
                #expect(error as? SmartCutVideoExportError == .incompatibleSources("source_output_duration_mismatch"))
            }
            #expect(!FileManager.default.fileExists(atPath: retimedURL.path))
        }
    }

    @Test func exportKeepsAACSpeechSampleAlignedAcrossCuts() async throws {
        let bundle = Bundle(for: SmartCutFixtureBundleToken.self)
        let sourceURL = try #require(
            bundle.url(forResource: "burned_export_sample_30s", withExtension: "mp4", subdirectory: "Fixtures/BurnedExport")
                ?? bundle.url(forResource: "burned_export_sample_30s", withExtension: "mp4")
        )
        let asset = AVURLAsset(url: sourceURL)
        let sampleRate: Int32 = 22_050
        let sourceRanges = [2..<3, 10..<11, 27..<28]
        let segments = sourceRanges.enumerated().map { index, seconds in
            SmartCutVideoSegment(
                asset: asset,
                sourceStart: CMTime(seconds: Double(seconds.lowerBound), preferredTimescale: 600),
                sourceEnd: CMTime(seconds: Double(seconds.upperBound), preferredTimescale: 600),
                outputStart: CMTime(seconds: Double(index), preferredTimescale: 600),
                outputEnd: CMTime(seconds: Double(index + 1), preferredTimescale: 600)
            )
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SmartCutAAC-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let outputURL = directory.appendingPathComponent("cut.mov")
        let diagnostics = try await SmartCutVideoExporter.export(request: .init(
            segments: segments, cues: [], subtitleLanguageCode: "und", outputURL: outputURL
        ), reportProgress: { _ in })
        #expect(diagnostics.hasAudio)
        let timeline = try await Self.decodedPCMTimeline(of: AVURLAsset(url: outputURL), sampleRate: sampleRate)
        #expect(try await Self.decodedGrayLevels(of: AVURLAsset(url: outputURL)).count == 90)
        #expect(timeline.firstSample == 0)
        #expect(timeline.lastSampleEnd == 3 * Int64(sampleRate))
        #expect(timeline.discontinuities.isEmpty)
        #expect(timeline.values.count == 3 * Int(sampleRate))
        // Independent FFmpeg 9.0.2 reference: decode the fixture with
        // aresample=async=1:first_pts=0 so its three missing AAC packets
        // retain their real timeline positions. Comparing against a flat
        // AVAssetReader array would hide those timestamp gaps.
        let probePositions = [1_024, 2_048, 4_096, 8_192, 12_000, 16_000, 20_000]
        let reference: [[Float32]] = [
            [-0.01927025, 0.14683898, -0.17043012, 0.10981060, -0.08269372, -0.11230196, 0.36612785],
            [0.00006915, 0.32343423, -0.03670148, -0.05706484, 0.31582996, 0.05585296, -0.17717150],
            [0.00089854, -0.02572150, -0.10223760, -0.08416461, -0.04314152, -0.04043439, -0.30432647]
        ]
        for cut in sourceRanges.indices {
            for (probe, expected) in zip(probePositions, reference[cut]) {
                let actual = timeline.values[cut * Int(sampleRate) + probe]
                #expect(abs(actual - expected) < 0.002, "AAC cut \(cut + 1) drifted at sample \(probe)")
            }
        }
    }

    @Test(.tags(.timingSensitive)) func exportKeepsTimelineWhenMiddleClipHasNoAudioTrack() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SmartCutSilent-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let spokenURL = directory.appendingPathComponent("spoken.mov")
        let silentURL = directory.appendingPathComponent("silent.mov")
        try await Self.writeFixture(to: spokenURL, audioSampleRate: 48_000, reordered: true)
        try await Self.writeFixture(to: silentURL, reordered: true, fractionalFrameRate: true)
        let spoken = AVURLAsset(url: spokenURL)
        let silent = AVURLAsset(url: silentURL)
        let ranges = [(spoken, 5..<20), (silent, 15..<30), (spoken, 40..<55)]
        let segments = ranges.enumerated().map { index, part in
            SmartCutVideoSegment(asset: part.0,
                sourceStart: Self.syncTime(part.1.lowerBound), sourceEnd: Self.syncTime(part.1.upperBound),
                outputStart: Self.syncTime(index * 15), outputEnd: Self.syncTime((index + 1) * 15))
        }
        let outputURL = directory.appendingPathComponent("out.mov")
        let diagnostics = try await SmartCutVideoExporter.export(request: .init(
            segments: segments, cues: [], subtitleLanguageCode: "und", outputURL: outputURL
        ), reportProgress: { _ in })
        #expect(diagnostics.hasAudio)
        let output = AVURLAsset(url: outputURL)
        let sourcePCM = try await Self.decodedPCM(of: spoken, sampleRate: 48_000)
        let count = Self.sample(frame: 15, rate: 48_000)
        let expected = Array(sourcePCM[Self.sample(frame: 5, rate: 48_000)..<Self.sample(frame: 5, rate: 48_000) + count])
            + Array(repeating: Float32.zero, count: count)
            + Array(sourcePCM[Self.sample(frame: 40, rate: 48_000)..<Self.sample(frame: 40, rate: 48_000) + count])
        let timeline = try await Self.decodedPCMTimeline(of: output, sampleRate: 48_000)
        #expect(timeline.firstSample == 0)
        #expect(timeline.discontinuities.isEmpty)
        #expect(timeline.values.count == expected.count)
        #expect(timeline.values == expected, "A silent clip must occupy its exact sample window")
        let frames = try await Self.decodedGrayLevels(of: output)
        let expectedFrames = ranges.flatMap { Array($0.1) }
        #expect(frames.count == expectedFrames.count)
        for (offset, sourceFrame) in expectedFrames.enumerated() where offset < frames.count {
            #expect(abs(Int(frames[offset]) - Int(Self.gray(sourceFrame))) <= 3)
        }
    }

    /// The call site builds segments from `zip(ranges, resolvedAssets)` and never
    /// checks the result, so "the timeline had nothing left" arrives here as an
    /// empty request. `export` already reported that as `.noSegments`; this pins
    /// it, and pins the catalog's own contract — `reference` indexes `sources[0]`,
    /// so `load` must reject an empty list instead of trapping.
    @Test func anEmptyRequestIsReportedInsteadOfTrapping() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SmartCutEmpty-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let outputURL = directory.appendingPathComponent("empty.mov")

        do {
            _ = try await SmartCutVideoExporter.export(request: .init(
                segments: [], cues: [], subtitleLanguageCode: "und", outputURL: outputURL
            ), reportProgress: { _ in })
            Issue.record("An export with no segments must be rejected")
        } catch {
            #expect(error as? SmartCutVideoExportError == .noSegments)
        }
        #expect(!FileManager.default.fileExists(atPath: outputURL.path))

        // The catalog is what would trap, so pin its contract directly. `load` is
        // the only way to build one, which is what makes the guard sufficient.
        do {
            _ = try await SmartCutSourceCatalog.load([])
            Issue.record("A source catalog needs at least one asset")
        } catch {
            #expect(error as? SmartCutVideoExportError == .incompatibleSources("no_segments"))
        }
    }

    private static func syncTime(_ frame: Int) -> CMTime {
        CMTime(value: Int64(frame) * 1001, timescale: 30_000)
    }

    private static func sample(frame: Int, rate: Int32) -> Int {
        Int((Int64(frame) * 1001 * Int64(rate) * 2 + 30_000) / 60_000)
    }

    // MARK: - Fixture

    private static func writeFixture(
        to url: URL,
        audioSampleRate: Int32? = nil,
        reordered: Bool = false,
        fractionalFrameRate: Bool = false,
        audioChannels: Int = 1
    ) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let useFractionalRate = audioSampleRate != nil || fractionalFrameRate
        writer.movieTimeScale = audioSampleRate == 44_100 ? 4_410_000 : 240_000
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 160,
            AVVideoHeightKey: 96,
            AVVideoCompressionPropertiesKey: [
                AVVideoMaxKeyFrameIntervalKey: keyframeInterval,
                AVVideoAllowFrameReorderingKey: reordered,
                AVVideoAverageBitRateKey: 2_000_000
            ]
        ])
        input.expectsMediaDataInRealTime = false
        input.mediaTimeScale = useFractionalRate ? 30_000 : fps
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 160,
                kCVPixelBufferHeightKey as String: 96
            ]
        )
        writer.add(input)
        let audioInput = audioSampleRate.map { rate in
            var settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate,
                AVNumberOfChannelsKey: audioChannels, AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
                AVLinearPCMIsBigEndianKey: false
            ]
            if audioChannels > 2 { settings[AVChannelLayoutKey] = Self.layoutData(tag: kAudioChannelLayoutTag_MPEG_5_1_A) }
            return AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
        }
        if let audioInput { writer.add(audioInput) }
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        var index = 0
        var audioFrame = audioInput == nil ? frameCount : 0
        var stalledSince: TimeInterval?
        while index < frameCount || audioFrame < frameCount {
            if writer.status == .failed {
                throw NSError(domain: "SmartCutFixture", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: writer.error?.localizedDescription ?? "fixture writer failed"])
            }
            if let audioInput, let rate = audioSampleRate, audioFrame < frameCount,
               audioInput.isReadyForMoreMediaData,
               index >= frameCount || !input.isReadyForMoreMediaData || audioFrame < index {
                let start = sample(frame: audioFrame, rate: rate), end = sample(frame: audioFrame + 1, rate: rate)
                let values = (start..<end).flatMap { i in
                    (0..<audioChannels).map { ch in Float32((i % 16381) - 8190 + ch * 100) / 65536 }
                }
                #expect(audioInput.append(try pcmBuffer(values: values, start: start, rate: rate, channels: audioChannels)))
                audioFrame += 1
                if audioFrame == frameCount { audioInput.markAsFinished() }
                stalledSince = nil
                continue
            }
            guard index < frameCount, input.isReadyForMoreMediaData else {
                let now = ProcessInfo.processInfo.systemUptime
                let start = stalledSince ?? now
                stalledSince = start
                guard now - start < 15 else {
                    throw NSError(domain: "SmartCutFixture", code: 2, userInfo: [NSLocalizedDescriptionKey:
                        "fixture writer stalled: video \(index)/\(frameCount), audio \(audioFrame)/\(frameCount)"])
                }
                try await Task.sleep(nanoseconds: 1_000_000)
                continue
            }
            stalledSince = nil
            let pool = try #require(adaptor.pixelBufferPool)
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            let pixelBuffer = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixelBuffer, [])
            let base = CVPixelBufferGetBaseAddress(pixelBuffer)!
            memset(base, Int32(gray(index)), CVPixelBufferGetBytesPerRow(pixelBuffer) * 96)
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
            #expect(adaptor.append(
                pixelBuffer,
                withPresentationTime: useFractionalRate ? syncTime(index) : CMTime(value: CMTimeValue(index), timescale: fps)
            ))
            index += 1
            if index == frameCount { input.markAsFinished() }
        }
        await writer.finishWriting()
        #expect(writer.status == .completed)
    }

    private static func layoutData(tag: AudioChannelLayoutTag) -> Data {
        var layout = AudioChannelLayout()
        layout.mChannelLayoutTag = tag
        return withUnsafeBytes(of: &layout) { Data($0.prefix(MemoryLayout<AudioChannelLayout>.size)) }
    }

    private static func pcmBuffer(values: [Float32], start: Int, rate: Int32, channels: Int = 1) throws -> CMSampleBuffer {
        var asbd = AudioStreamBasicDescription(mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: UInt32(4 * channels),
            mFramesPerPacket: 1, mBytesPerFrame: UInt32(4 * channels), mChannelsPerFrame: UInt32(channels),
            mBitsPerChannel: 32, mReserved: 0)
        var format: CMAudioFormatDescription?
        let layout = channels > 2 ? layoutData(tag: kAudioChannelLayoutTag_MPEG_5_1_A) : Data()
        layout.withUnsafeBytes { raw in
            #expect(CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &asbd,
                layoutSize: layout.count,
                layout: layout.isEmpty ? nil : raw.baseAddress?.assumingMemoryBound(to: AudioChannelLayout.self),
                magicCookieSize: 0, magicCookie: nil, extensions: nil,
                formatDescriptionOut: &format) == noErr)
        }
        var block: CMBlockBuffer?
        let bytes = values.count * 4
        #expect(CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil,
            blockLength: bytes, blockAllocator: kCFAllocatorDefault, customBlockSource: nil,
            offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr)
        let readyBlock = try #require(block)
        values.withUnsafeBytes { raw in
            #expect(CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: readyBlock,
                offsetIntoDestination: 0, dataLength: bytes) == noErr)
        }
        var result: CMSampleBuffer?
        #expect(CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault,
            dataBuffer: readyBlock, formatDescription: try #require(format), sampleCount: values.count / channels,
            presentationTimeStamp: CMTime(value: Int64(start), timescale: rate),
            packetDescriptions: nil, sampleBufferOut: &result) == noErr)
        return try #require(result)
    }

    private static func decodedPCM(of asset: AVAsset, sampleRate: Int32) async throws -> [Float32] {
        try await decodedPCMTimeline(of: asset, sampleRate: sampleRate).values
    }

    private static func decodedPCMTimeline(
        of asset: AVAsset,
        sampleRate: Int32
    ) async throws -> (values: [Float32], firstSample: Int64?, lastSampleEnd: Int64, discontinuities: [Int64]) {
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let reader = try AVAssetReader(asset: asset)
        defer { reader.cancelReading() }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false
        ])
        reader.add(output)
        #expect(reader.startReading())
        var values: [Float32] = []
        var firstSample: Int64?
        var expectedNextSample: Int64?
        var discontinuities: [Int64] = []
        while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
            let sampleStart = CMSampleBufferGetPresentationTimeStamp(sample)
                .convertScale(sampleRate, method: .roundHalfAwayFromZero).value
            if firstSample == nil { firstSample = sampleStart }
            if let expectedNextSample, sampleStart != expectedNextSample {
                discontinuities.append(sampleStart - expectedNextSample)
            }
            var chunk = [Float32](repeating: 0, count: CMSampleBufferGetNumSamples(sample))
            let count = chunk.count * 4
            let result = chunk.withUnsafeMutableBytes { raw in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: count, destination: raw.baseAddress!)
            }
            #expect(result == noErr)
            values.append(contentsOf: chunk)
            expectedNextSample = sampleStart + Int64(chunk.count)
        }
        #expect(reader.status == .completed)
        return (values, firstSample, expectedNextSample ?? 0, discontinuities)
    }

    /// Center-pixel green channel of every decoded frame, in presentation order.
    private static func decodedGrayLevels(of asset: AVAsset) async throws -> [UInt8] {
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        defer { reader.cancelReading() }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        reader.add(output)
        #expect(reader.startReading())
        var levels: [UInt8] = []
        while let sample = output.copyNextSampleBuffer() {
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
            let rowBytes = CVPixelBufferGetBytesPerRow(pixelBuffer)
            let base = CVPixelBufferGetBaseAddress(pixelBuffer)!.assumingMemoryBound(to: UInt8.self)
            let offset = (CVPixelBufferGetHeight(pixelBuffer) / 2) * rowBytes
                + (CVPixelBufferGetWidth(pixelBuffer) / 2) * 4
            levels.append(base[offset + 1])
            CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly)
        }
        #expect(reader.status == .completed)
        return levels
    }
}

private final class SmartCutFixtureBundleToken: NSObject {}
