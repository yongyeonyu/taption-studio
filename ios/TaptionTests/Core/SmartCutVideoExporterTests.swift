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

    @Test func timelineBuilderMapsHardCutsAndRejectsGaps() throws {
        func clip(_ id: String, order: Int, timeline: Range<Int>, source: Range<Int>) -> AISSProjectMappedClip {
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
                sourceDuration: Double(source.count) / 30,
                sourceStartFrame: source.lowerBound,
                sourceEndFrame: source.upperBound,
                sourceStart: Double(source.lowerBound) / 30,
                sourceEnd: Double(source.upperBound) / 30,
                sourceMediaFrameCount: 900,
                sourceMediaDuration: 30,
                fps: 30,
                sourceSize: nil,
                sourceInstanceID: "instance"
            )
        }
        let ranges = try SmartCutTimelineRequestBuilder.clipRanges(clips: [
            clip("b", order: 1, timeline: 30..<50, source: 100..<120),
            clip("a", order: 0, timeline: 0..<30, source: 200..<230)
        ])
        #expect(ranges.map(\.clipID) == ["a", "b"])
        #expect(ranges[1].sourceStart == SmartCutTimelineRequestBuilder.time(frame: 100, fps: 30))
        #expect(ranges[1].outputStart == SmartCutTimelineRequestBuilder.time(frame: 30, fps: 30))

        #expect(throws: SmartCutTimelineRequestBuilder.Rejection.gapOrOverlap(clipID: "b")) {
            try SmartCutTimelineRequestBuilder.clipRanges(clips: [
                clip("a", order: 0, timeline: 0..<30, source: 0..<30),
                clip("b", order: 1, timeline: 31..<50, source: 40..<59)
            ])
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
        #expect(SmartCutTimelineRequestBuilder.outputFilename(baseName: "AUDI_A6.mov") == "AUDI_A6_cut.mov")
    }

    // MARK: - Fixture

    private static func writeFixture(to url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 160,
            AVVideoHeightKey: 96,
            AVVideoCompressionPropertiesKey: [
                AVVideoMaxKeyFrameIntervalKey: keyframeInterval,
                AVVideoAllowFrameReorderingKey: false,
                AVVideoAverageBitRateKey: 2_000_000
            ]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 160,
                kCVPixelBufferHeightKey as String: 96
            ]
        )
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for index in 0..<frameCount {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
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
                withPresentationTime: CMTime(value: CMTimeValue(index), timescale: fps)
            ))
        }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)
    }

    /// Center-pixel green channel of every decoded frame, in presentation order.
    private static func decodedGrayLevels(of asset: AVAsset) async throws -> [UInt8] {
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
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
