import AVFoundation
import CoreMedia
import CoreVideo
import CryptoKit
import Foundation
import Testing
@testable import Taption

/// SMC015F: packet-exact Smart Cut timing. The fixture is a QuickTime/iPhone
/// style 600-tick H.264 track approximating 29.97 fps, cut on the exact
/// 30000/1001 timeline. Every measured time is compared as an exact rational
/// (`CMTimeCompare`), never as Double seconds. Self-contained: it depends only
/// on the exporter types, so the same file also runs in the host package under
/// `ios/Reports/SMC015F/host-tests` against the pre-fix exporter, where it must fail.
@Suite(.serialized)
struct SmartCutPacketTimingTests {
    private static let frameCount = 120
    private static let sampleRate: Int32 = 48_000

    /// Timeline frame `frame` on the exact 29.97 grid.
    private static func gridTime(_ frame: Int) -> CMTime {
        CMTime(value: Int64(frame) * 1001, timescale: 30_000)
    }

    /// Source frame `index` on the 600-tick media grid (round half up).
    private static func sourceTime(_ index: Int) -> CMTime {
        CMTime(value: (Int64(index) * 1001 * 600 * 2 + 30_000) / 60_000, timescale: 600)
    }

    struct Expectation {
        var videoTimes: [CMTime]
        /// Source frame index for each output frame (presentation order).
        var sourceIndices: [Int]
        var outputEnd: CMTime
        var audioStart: CMTime
        var audioSampleCount: Int64
        var subtitleEdges: [CMTime]
    }

    struct Measurement {
        var videoTimes: [CMTime] = []
        var videoPayloadDigests: [String] = []
        var videoEnd: CMTime = .invalid
        var audioStart: CMTime = .invalid
        var audioEnd: CMTime = .invalid
        var audioSampleCount: Int64 = 0
        var subtitleEdges: [CMTime] = []
    }

    @Test func coarseSourceTimescaleCutKeepsExactRationalTimingSubtitlesAndMetadata() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SmartCutPacket-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("iphone600.mov")
        try await Self.writeFixture(to: sourceURL)
        let asset = AVURLAsset(url: sourceURL)
        let source = try await Self.measure(asset)
        #expect(source.videoTimes.count == Self.frameCount)

        // Reordered cuts whose output starts (24 and 48 frames) are not on the
        // 600-tick grid. The last range ends inside a GOP (re-encoded tail).
        let ranges = [37..<61, 5..<29, 70..<89]
        var segments: [SmartCutVideoSegment] = []
        var expected = Expectation(videoTimes: [], sourceIndices: [], outputEnd: .zero,
                                   audioStart: .zero, audioSampleCount: 0, subtitleEdges: [])
        var cursor = 0
        for range in ranges {
            segments.append(SmartCutVideoSegment(
                asset: asset,
                sourceStart: Self.gridTime(range.lowerBound), sourceEnd: Self.gridTime(range.upperBound),
                outputStart: Self.gridTime(cursor), outputEnd: Self.gridTime(cursor + range.count)))
            for index in range {
                expected.videoTimes.append(Self.gridTime(cursor) + Self.sourceTime(index) - Self.sourceTime(range.lowerBound))
                expected.sourceIndices.append(index)
            }
            cursor += range.count
        }
        expected.outputEnd = Self.gridTime(cursor)
        expected.audioSampleCount = (Int64(cursor) * 1001 * Int64(Self.sampleRate) * 2 + 30_000) / 60_000
        let cues = [
            SmartCutSubtitleCue(start: Self.gridTime(3), end: Self.gridTime(20), text: "첫 자막"),
            SmartCutSubtitleCue(start: Self.gridTime(41), end: Self.gridTime(50), text: "Second")
        ]
        expected.subtitleEdges = [.zero, Self.gridTime(3), Self.gridTime(20), Self.gridTime(41),
                                  Self.gridTime(50), expected.outputEnd]

        let outputURL = directory.appendingPathComponent("cut.mov")
        let diagnostics = try await SmartCutVideoExporter.export(request: .init(
            segments: segments, cues: cues, subtitleLanguageCode: "und", outputURL: outputURL
        ), reportProgress: { _ in })
        #expect(diagnostics.copiedFrameCount > 0)
        #expect(diagnostics.reencodedFrameCount > 0)
        #expect(diagnostics.fallbackReasons.allSatisfy { !$0.hasSuffix("timescale_rounded") })

        let output = AVURLAsset(url: outputURL)
        // The remux must carry the source track's language tag. Measured before
        // the fix: a source tagged "ko" came back untagged on both tracks.
        let outputVideoTag = try await output.loadTracks(withMediaType: .video).first?.extendedLanguageTag
        let outputAudioTag = try await output.loadTracks(withMediaType: .audio).first?.extendedLanguageTag
        #expect(outputVideoTag == "ko", "video track lost its language tag")
        #expect(outputAudioTag == "ko", "audio track lost its language tag")
        let measured = try await Self.measure(output)
        let problems = Self.compare(measured, expected, source: source,
                                    copiedFrameCount: diagnostics.copiedFrameCount)
        #expect(problems.isEmpty, "\(problems)")

        // Discriminating controls. The verifier's claim is worth only what it
        // rejects, so each control corrupts the measurement by the smallest
        // step the check that owns that quantity can see, and the reported
        // reason must be that check — a control that trips an unrelated check
        // would say nothing about the one it is named for.
        func rejects(_ altered: Measurement, because fragment: String) -> Bool {
            Self.compare(altered, expected, source: source, copiedFrameCount: diagnostics.copiedFrameCount)
                .contains { $0.contains(fragment) }
        }
        // One media tick. The pre-fix exporter's timescale-600 rounding is a
        // multiple of this step, so this control bounds that class from below;
        // the real pre-fix exports are in ios/Reports/SMC015F/controls.json.
        let midIndex = measured.videoTimes.count / 2
        var videoTick = measured
        videoTick.videoTimes[midIndex] = videoTick.videoTimes[midIndex] + CMTime(value: 1, timescale: 30_000)
        #expect(rejects(videoTick, because: "frame \(midIndex) at"), "one media tick went unnoticed")
        // The same rounding class applied to the presented end, which is where
        // the pre-fix exports actually failed. Guarded so the control cannot
        // quietly become a no-op if the fixture length changes.
        var roundedEnd = measured
        roundedEnd.videoEnd = CMTime(
            value: CMTimeConvertScale(measured.videoEnd, timescale: 600, method: .roundHalfAwayFromZero).value,
            timescale: 600)
        #expect(CMTimeCompare(roundedEnd.videoEnd, measured.videoEnd) != 0, "the 600-grid control rounds to nothing")
        #expect(rejects(roundedEnd, because: "video end"), "a 600-grid rounded end went unnoticed")
        // The audio grid here is one PCM sample at 48 kHz: 48 samples is 1 ms
        // and one 29.97 video frame is 1602 samples (1001/30000 s * 48000 =
        // 1601.6). The BOKKI handoff asks for 1 ms and one frame; this verifier
        // resolves two orders of magnitude finer, so all three are checked.
        for (samples, name) in [(1, "one sample"), (48, "1 ms"), (1_602, "one video frame")] {
            var shifted = measured
            shifted.audioStart = CMTime(value: Int64(samples), timescale: Self.sampleRate)
            #expect(rejects(shifted, because: "A/V start offset"), "audio moved by \(name) went unnoticed")
        }
        var subtitleTick = measured
        subtitleTick.subtitleEdges[1] = subtitleTick.subtitleEdges[1] + CMTime(value: 1, timescale: 30_000)
        #expect(rejects(subtitleTick, because: "subtitle edges"), "a subtitle edge one tick late went unnoticed")
        // A payload control only means something once the unmodified case has
        // shown the digests come from real bytes: `copied` must have equalled
        // the planned count, which the assertion above requires.
        let firstCopy = try #require(measured.videoPayloadDigests.firstIndex { source.videoPayloadDigests.contains($0) })
        var corrupted = measured
        corrupted.videoPayloadDigests[firstCopy] = String(repeating: "0", count: 64)
        #expect(rejects(corrupted, because: "byte-identical packets"), "a corrupted copied packet went unnoticed")

        // Capture provenance survives in the MOV; pairing identifiers do not.
        let metadata = try await output.load(.metadata)
        func value(_ identifier: AVMetadataIdentifier) -> String? {
            metadata.first { $0.identifier == identifier }?.stringValue
        }
        #expect(value(.quickTimeMetadataCreationDate) == "2026-10-01T09:30:00+0900")
        #expect(value(.quickTimeMetadataMake) == "Apple")
        #expect(value(.quickTimeMetadataModel) == "iPhone 18 Pro Max")
        #expect(value(.quickTimeMetadataContentIdentifier) == nil)
    }

    @Test func multiSourceCutCarriesNoAmbiguousCaptureMetadataAndReportsOmittedTracks() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SmartCutMeta-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let firstURL = directory.appendingPathComponent("a.mov")
        let secondURL = directory.appendingPathComponent("b.mov")
        try await Self.writeFixture(to: firstURL, extraAudioTrack: true)
        try await Self.writeFixture(to: secondURL)
        let first = AVURLAsset(url: firstURL), second = AVURLAsset(url: secondURL)
        let outputURL = directory.appendingPathComponent("cut.mov")
        let diagnostics = try await SmartCutVideoExporter.export(request: .init(segments: [
            SmartCutVideoSegment(asset: first, sourceStart: Self.gridTime(10), sourceEnd: Self.gridTime(40),
                                 outputStart: .zero, outputEnd: Self.gridTime(30)),
            SmartCutVideoSegment(asset: second, sourceStart: Self.gridTime(50), sourceEnd: Self.gridTime(70),
                                 outputStart: Self.gridTime(30), outputEnd: Self.gridTime(50))
        ], cues: [], subtitleLanguageCode: "und", outputURL: outputURL), reportProgress: { _ in })
        #expect(diagnostics.carriedMetadataIdentifiers.isEmpty)
        #expect(diagnostics.omittedSourceTracks == ["soun/lpcm"])
        #expect(try await AVURLAsset(url: outputURL).load(.metadata).isEmpty)
    }

    // MARK: - Exact comparison

    static func compare(
        _ measured: Measurement,
        _ expected: Expectation,
        source: Measurement,
        copiedFrameCount: Int
    ) -> [String] {
        var problems: [String] = []
        if measured.videoTimes.count != expected.videoTimes.count {
            problems.append("frames \(measured.videoTimes.count) != \(expected.videoTimes.count)")
        }
        for (index, (actual, wanted)) in zip(measured.videoTimes, expected.videoTimes).enumerated()
        where CMTimeCompare(actual, wanted) != 0 {
            problems.append("frame \(index) at \(actual.value)/\(actual.timescale) != \(wanted.value)/\(wanted.timescale)")
            break
        }
        var copied = 0
        for (index, digest) in measured.videoPayloadDigests.enumerated() where source.videoPayloadDigests.contains(digest) {
            copied += 1
            if index < expected.sourceIndices.count, source.videoPayloadDigests[expected.sourceIndices[index]] != digest {
                problems.append("frame \(index) carries another source packet")
            }
        }
        if copied != copiedFrameCount {
            problems.append("byte-identical packets \(copied) != planned copies \(copiedFrameCount)")
        }
        if CMTimeCompare(measured.videoEnd, expected.outputEnd) != 0 {
            problems.append("video end \(measured.videoEnd.value)/\(measured.videoEnd.timescale)")
        }
        if CMTimeCompare(measured.audioStart, expected.audioStart) != 0 {
            problems.append("A/V start offset \(measured.audioStart.value)/\(measured.audioStart.timescale)")
        }
        let sampleEnd = CMTime(value: expected.audioSampleCount, timescale: sampleRate)
        if measured.audioSampleCount != expected.audioSampleCount
            || (CMTimeCompare(measured.audioEnd, sampleEnd) != 0
                && CMTimeCompare(measured.audioEnd, CMTimeMinimum(sampleEnd, expected.outputEnd)) != 0) {
            problems.append("audio \(measured.audioSampleCount) samples ending \(measured.audioEnd.value)/\(measured.audioEnd.timescale)")
        }
        if measured.subtitleEdges.count != expected.subtitleEdges.count
            || zip(measured.subtitleEdges, expected.subtitleEdges).contains(where: { CMTimeCompare($0, $1) != 0 }) {
            problems.append("subtitle edges \(measured.subtitleEdges.map { "\($0.value)/\($0.timescale)" })")
        }
        return problems
    }

    // MARK: - Packet measurement (passthrough reader + edit list)

    /// Media time -> movie time through the edit list; `inclusiveEnd` also
    /// maps a sample end that coincides with an edit end.
    private static func mapped(_ time: CMTime, _ segments: [AVAssetTrackSegment], inclusiveEnd: Bool = false) -> CMTime? {
        for segment in segments where !segment.isEmpty {
            let mapping = segment.timeMapping
            let end = CMTimeCompare(time, mapping.source.end)
            if CMTimeCompare(time, mapping.source.start) >= 0, end < 0 || (inclusiveEnd && end == 0) {
                return mapping.target.start + time - mapping.source.start
            }
        }
        return nil
    }

    static func measure(_ asset: AVAsset) async throws -> Measurement {
        var result = Measurement()
        for track in try await asset.load(.tracks) {
            let segments = try await track.load(.segments)
            let presentedEnd = segments.last(where: { !$0.isEmpty })?.timeMapping.target.end ?? .invalid
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            output.alwaysCopiesSampleData = false
            reader.add(output)
            #expect(reader.startReading())
            var times: [CMTime] = []
            var digests: [String] = []
            while let buffer = output.copyNextSampleBuffer() {
                let count = CMSampleBufferGetNumSamples(buffer)
                guard count > 0 else { continue } // end-of-sample marker
                var needed = 0
                CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: 0, arrayToFill: nil, entriesNeededOut: &needed)
                var timing = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: max(needed, 1))
                CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: timing.count, arrayToFill: &timing, entriesNeededOut: &needed)
                switch track.mediaType {
                case .video:
                    #expect(count == 1)
                    times.append(timing[0].presentationTimeStamp)
                    if let block = CMSampleBufferGetDataBuffer(buffer) {
                        var data = Data(count: CMBlockBufferGetDataLength(block))
                        _ = data.withUnsafeMutableBytes {
                            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!)
                        }
                        digests.append(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
                    }
                case .audio:
                    if times.isEmpty { times.append(timing[0].presentationTimeStamp) }
                    result.audioSampleCount += Int64(count)
                case .subtitle, .text:
                    times.append(timing[0].presentationTimeStamp)
                    times.append(timing[0].presentationTimeStamp + timing[0].duration)
                default:
                    break
                }
            }
            #expect(reader.status == .completed)
            switch track.mediaType {
            case .video:
                // Presentation order; a frame outside every edit is not presented.
                let frames = zip(times, digests).compactMap { time, digest in
                    mapped(time, segments).map { ($0, digest) }
                }.sorted { CMTimeCompare($0.0, $1.0) < 0 }
                result.videoTimes = frames.map(\.0)
                result.videoPayloadDigests = frames.map(\.1)
                result.videoEnd = presentedEnd
            case .audio where result.audioStart == .invalid:
                // Unclamped: an edit that skips leading samples moves audio early.
                if let first = times.first, let segment = segments.first(where: { !$0.isEmpty }) {
                    result.audioStart = segment.timeMapping.target.start + first - segment.timeMapping.source.start
                }
                result.audioEnd = presentedEnd
            case .subtitle, .text:
                var edges: [CMTime] = []
                for time in times.compactMap({ mapped($0, segments, inclusiveEnd: true) }).sorted(by: { CMTimeCompare($0, $1) < 0 })
                where edges.last.map({ CMTimeCompare($0, time) != 0 }) ?? true {
                    edges.append(time)
                }
                result.subtitleEdges = edges
            default:
                break
            }
        }
        return result
    }

    // MARK: - Fixture

    private static func metadataItem(_ identifier: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.value = value as NSString
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        return item
    }

    /// 160x96 H.264, keyframe every 10 frames, no reordering (iPhone-like
    /// DTS = PTS), 600-tick media timescale, 48 kHz mono Float32 PCM and
    /// iPhone-style QuickTime `mdta` capture metadata.
    private static func writeFixture(to url: URL, extraAudioTrack: Bool = false) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.movieTimeScale = 600
        writer.metadata = [
            metadataItem(.quickTimeMetadataCreationDate, "2026-10-01T09:30:00+0900"),
            metadataItem(.quickTimeMetadataMake, "Apple"),
            metadataItem(.quickTimeMetadataModel, "iPhone 18 Pro Max"),
            metadataItem(.quickTimeMetadataContentIdentifier, "SMC015F-PAIR")
        ]
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 160, AVVideoHeightKey: 96,
            AVVideoCompressionPropertiesKey: [
                AVVideoMaxKeyFrameIntervalKey: 10, AVVideoAllowFrameReorderingKey: false,
                AVVideoAverageBitRateKey: 2_000_000
            ]
        ])
        video.expectsMediaDataInRealTime = false
        video.mediaTimeScale = 600
        // Tagged so the export can prove it carries the tag through: a pass-through
        // that never sets `extendedLanguageTag` writes an untagged track.
        video.extendedLanguageTag = "ko"
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 160, kCVPixelBufferHeightKey as String: 96
        ])
        writer.add(video)
        let pcm: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false
        ]
        var audioInputs = [AVAssetWriterInput(mediaType: .audio, outputSettings: pcm)]
        if extraAudioTrack { audioInputs.append(AVAssetWriterInput(mediaType: .audio, outputSettings: pcm)) }
        for input in audioInputs {
            input.expectsMediaDataInRealTime = false
            input.extendedLanguageTag = "ko"
            writer.add(input)
        }
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let totalSamples = (Int64(frameCount) * 1001 * Int64(sampleRate) * 2 + 30_000) / 60_000
        var frame = 0
        var audioCursor = [Int64](repeating: 0, count: audioInputs.count)
        var stalledSince: TimeInterval?
        while frame < frameCount || audioCursor.contains(where: { $0 < totalSamples }) {
            if writer.status == .failed {
                throw writer.error ?? NSError(domain: "SmartCutPacketFixture", code: 1)
            }
            var progressed = false
            for (index, input) in audioInputs.enumerated() where audioCursor[index] < totalSamples
                && input.isReadyForMoreMediaData
                // Feed audio while video waits on interleaving, and keep it
                // up to half a second ahead; otherwise the writer stalls.
                && (frame >= frameCount || !video.isReadyForMoreMediaData
                    || audioCursor[index] < CMTimeConvertScale(sourceTime(frame), timescale: sampleRate, method: .roundHalfAwayFromZero).value + Int64(sampleRate) / 2) {
                let count = min(4_800, totalSamples - audioCursor[index])
                let values = (audioCursor[index]..<audioCursor[index] + count).map { Float32(($0 % 9973) - 4986) / 65536 }
                #expect(input.append(try pcmBuffer(values: values, start: audioCursor[index])))
                audioCursor[index] += count
                if audioCursor[index] == totalSamples { input.markAsFinished() }
                progressed = true
            }
            if frame < frameCount, video.isReadyForMoreMediaData {
                let pool = try #require(adaptor.pixelBufferPool)
                var buffer: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                let pixels = try #require(buffer)
                CVPixelBufferLockBaseAddress(pixels, [])
                // Deterministic per-pixel noise, unique per frame. Flat or
                // simple frames encode to byte-identical packets, and a
                // re-encoded boundary frame can then reproduce a source packet
                // and pose as a copy, which hides a corrupted copy.
                let rowBytes = CVPixelBufferGetBytesPerRow(pixels)
                let base = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
                var state = UInt32(truncatingIfNeeded: frame &* 2_654_435_761) | 1
                for offset in 0..<(rowBytes * 96) {
                    state ^= state << 13; state ^= state >> 17; state ^= state << 5
                    base[offset] = UInt8(truncatingIfNeeded: state)
                }
                CVPixelBufferUnlockBaseAddress(pixels, [])
                #expect(adaptor.append(pixels, withPresentationTime: sourceTime(frame)))
                frame += 1
                if frame == frameCount { video.markAsFinished() }
                progressed = true
            }
            if progressed {
                stalledSince = nil
            } else {
                let now = ProcessInfo.processInfo.systemUptime
                stalledSince = stalledSince ?? now
                guard now - stalledSince! < 15 else { throw NSError(domain: "SmartCutPacketFixture", code: 2) }
                try await Task.sleep(nanoseconds: 1_000_000)
            }
        }
        await writer.finishWriting()
        #expect(writer.status == .completed)
    }

    private static func pcmBuffer(values: [Float32], start: Int64) throws -> CMSampleBuffer {
        var asbd = AudioStreamBasicDescription(mSampleRate: Double(sampleRate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 4,
            mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0)
        var format: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: 0, layout: nil,
            magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
        var block: CMBlockBuffer?
        let bytes = values.count * 4
        CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes,
            blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0, dataLength: bytes,
            flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        let ready = try #require(block)
        values.withUnsafeBytes {
            _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: ready, offsetIntoDestination: 0, dataLength: bytes)
        }
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault, dataBuffer: ready,
            formatDescription: try #require(format), sampleCount: values.count,
            presentationTimeStamp: CMTime(value: start, timescale: sampleRate),
            packetDescriptions: nil, sampleBufferOut: &sample)
        return try #require(sample)
    }
}
