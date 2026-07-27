import AVFoundation
import Foundation
import Testing
@testable import Taption

struct VideoPreviewProxyCacheTests {
    @Test func policyUsesTierTargetsAndSkipsAlreadySmallMedia() throws {
        let lowPlan = try #require(VideoPreviewProxyPolicy.plan(
            sourceResolution: CGSize(width: 3840, height: 2160),
            maximumResolution: CGSize(width: 960, height: 540)
        ))
        #expect(lowPlan.maximumResolution == CGSize(width: 960, height: 540))
        #expect(lowPlan.exportPresetName == AVAssetExportPreset960x540)

        let mediumPlan = try #require(VideoPreviewProxyPolicy.plan(
            sourceResolution: CGSize(width: 3840, height: 2160),
            maximumResolution: CGSize(width: 1280, height: 720)
        ))
        #expect(mediumPlan.maximumResolution == CGSize(width: 1280, height: 720))
        #expect(mediumPlan.exportPresetName == AVAssetExportPreset1280x720)

        #expect(VideoPreviewProxyPolicy.plan(
            sourceResolution: CGSize(width: 1280, height: 720),
            maximumResolution: CGSize(width: 1280, height: 720)
        ) == nil)
        #expect(VideoPreviewProxyPolicy.plan(
            sourceResolution: CGSize(width: 3840, height: 2160),
            maximumResolution: .zero
        ) == nil)
    }

    @Test func cacheReusesMatchingSourceAndInvalidatesChangedSource() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("source.mov")
        let generated = root.appendingPathComponent("proxy.mp4")
        try Data(repeating: 1, count: 100).write(to: source)
        try Data(repeating: 2, count: 50).write(to: generated)
        let plan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 960, height: 540),
            exportPresetName: AVAssetExportPreset960x540
        )

        let cached = try VideoPreviewProxyCache.store(
            generatedURL: generated,
            sourceURL: source,
            sourceDuration: 10,
            plan: plan,
            cachesDirectoryURL: caches
        )
        #expect(cached.lastPathComponent == "source_proxy_960x540.mp4")
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: source,
            sourceDuration: 10,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .hit(cached))

        try Data(repeating: 3, count: 101).write(to: source)
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: source,
            sourceDuration: 10,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.staleSource))
    }

    @Test func cacheSeparatesTargetResolutionAndEvictsLeastRecentEntry() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let plan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 960, height: 540),
            exportPresetName: AVAssetExportPreset960x540
        )
        var sources: [URL] = []
        for index in 0..<3 {
            let source = root.appendingPathComponent("source-\(index).mov")
            let generated = root.appendingPathComponent("proxy-\(index).mp4")
            try Data(repeating: UInt8(index + 1), count: 64).write(to: source)
            try Data(repeating: UInt8(index + 2), count: 40).write(to: generated)
            _ = try VideoPreviewProxyCache.store(
                generatedURL: generated,
                sourceURL: source,
                sourceDuration: 5,
                plan: plan,
                now: Date(timeIntervalSince1970: TimeInterval(1_700_000_000 + index)),
                maximumEntryCount: 2,
                maximumByteCount: 10_000,
                cachesDirectoryURL: caches
            )
            sources.append(source)
        }
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: sources[0],
            sourceDuration: 5,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
        let otherPlan = VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 1280, height: 720),
            exportPresetName: AVAssetExportPreset1280x720
        )
        #expect(VideoPreviewProxyCache.lookup(
            sourceURL: sources[1],
            sourceDuration: 5,
            plan: otherPlan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
    }

    @Test func nleSeekPreviewPolicyBoundsResolutionAndGOPDuration() throws {
        let landscape = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 60
            )
        )
        #expect(landscape.renderSize == CGSize(width: 960, height: 540))
        #expect(landscape.keyFrameInterval == 12)
        #expect(landscape.averageBitRate >= 2_000_000)
        #expect(landscape.averageBitRate <= 5_000_000)

        let portrait = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1080, height: 1920),
                fps: 30
            )
        )
        #expect(portrait.renderSize == CGSize(width: 540, height: 960))
        #expect(portrait.keyFrameInterval == 6)
    }

    @Test func nleSeekPreviewCompositionAspectFitsRotatedAndLetterboxMedia()
        throws
    {
        let portraitTransform = CGAffineTransform(
            a: 0,
            b: 1,
            c: -1,
            d: 0,
            tx: 1_080,
            ty: 0
        )
        let portrait = try #require(
            NLESeekOptimizedPreviewVideoComposition.aspectFitTransform(
                naturalSize: CGSize(width: 1_920, height: 1_080),
                preferredTransform: portraitTransform,
                renderSize: CGSize(width: 540, height: 960)
            )
        )
        let portraitRect = CGRect(
            origin: .zero,
            size: CGSize(width: 1_920, height: 1_080)
        ).applying(portrait).standardized
        #expect(abs(portraitRect.minX) < 0.001)
        #expect(abs(portraitRect.minY) < 0.001)
        #expect(abs(portraitRect.width - 540) < 0.001)
        #expect(abs(portraitRect.height - 960) < 0.001)

        let letterbox = try #require(
            NLESeekOptimizedPreviewVideoComposition.aspectFitTransform(
                naturalSize: CGSize(width: 1_920, height: 1_080),
                preferredTransform: .identity,
                renderSize: CGSize(width: 960, height: 960)
            )
        )
        let letterboxRect = CGRect(
            origin: .zero,
            size: CGSize(width: 1_920, height: 1_080)
        ).applying(letterbox).standardized
        #expect(abs(letterboxRect.minX) < 0.001)
        #expect(abs(letterboxRect.minY - 210) < 0.001)
        #expect(abs(letterboxRect.width - 960) < 0.001)
        #expect(abs(letterboxRect.height - 540) < 0.001)
    }

    @Test func nleSeekPreviewCacheRequiresExactSourceIdentity() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let generated = root.appendingPathComponent("nle-proxy.mp4")
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        try Data(repeating: 4, count: 128).write(to: generated)
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 60
            )
        )
        let cached = try NLESeekOptimizedPreviewCache.store(
            generatedURL: generated,
            sourceKey: "ph:///source-a",
            sourceFPS: 60,
            sourceTotalFrames: 101_557,
            plan: plan,
            cachesDirectoryURL: caches
        )
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "ph:///source-a",
            sourceFPS: 60,
            sourceTotalFrames: 101_557,
            plan: plan,
            cachesDirectoryURL: caches
        ) == cached)
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "ph:///source-a",
            sourceFPS: 60,
            sourceTotalFrames: 101_558,
            plan: plan,
            cachesDirectoryURL: caches
        ) == nil)
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "ph:///source-b",
            sourceFPS: 60,
            sourceTotalFrames: 101_557,
            plan: plan,
            cachesDirectoryURL: caches
        ) == nil)
    }

    @Test func nleSeekPreviewFileIdentityChangesWithSourceRevision() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        let source = root.appendingPathComponent("source.mp4")
        try Data(repeating: 1, count: 128).write(to: source)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 100)],
            ofItemAtPath: source.path
        )
        let first = try #require(
            NLESeekOptimizedPreviewSourceIdentity.fileCacheKey(
                baseKey: "source-key",
                sourceURL: source,
                sourceDuration: 2
            )
        )

        try Data(repeating: 2, count: 128).write(to: source)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 101)],
            ofItemAtPath: source.path
        )
        let second = try #require(
            NLESeekOptimizedPreviewSourceIdentity.fileCacheKey(
                baseKey: "source-key",
                sourceURL: source,
                sourceDuration: 2
            )
        )
        #expect(first != second)
        #expect(first.contains("bytes=128"))
        #expect(second.contains("mtime_us=101000000"))
    }

    @Test func nleSeekPreviewCacheRemovesPartialAndCorruptEntries() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let generated = root.appendingPathComponent("generated.mp4")
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        try Data(repeating: 7, count: 128).write(to: generated)
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 60
            )
        )

        let partial = try NLESeekOptimizedPreviewCache.store(
            generatedURL: generated,
            sourceKey: "partial",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        )
        let partialDirectory = partial.deletingLastPathComponent()
        try FileManager.default.removeItem(
            at: partialDirectory.appendingPathComponent("metadata.json")
        )
        #expect(NLESeekOptimizedPreviewCache.lookupResult(
            sourceKey: "partial",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
        #expect(!FileManager.default.fileExists(atPath: partialDirectory.path))

        let corrupt = try NLESeekOptimizedPreviewCache.store(
            generatedURL: generated,
            sourceKey: "corrupt",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        )
        let corruptDirectory = corrupt.deletingLastPathComponent()
        try Data("not-json".utf8).write(
            to: corruptDirectory.appendingPathComponent("metadata.json")
        )
        #expect(NLESeekOptimizedPreviewCache.lookupResult(
            sourceKey: "corrupt",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.unreadableMetadata))
        #expect(!FileManager.default.fileExists(atPath: corruptDirectory.path))

        let corruptOutput = try NLESeekOptimizedPreviewCache.store(
            generatedURL: generated,
            sourceKey: "corrupt-output",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        )
        try Data(repeating: 8, count: 64).write(to: corruptOutput)
        let corruptOutputDirectory =
            corruptOutput.deletingLastPathComponent()
        #expect(NLESeekOptimizedPreviewCache.lookupResult(
            sourceKey: "corrupt-output",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.corruptOutput))
        #expect(
            !FileManager.default.fileExists(
                atPath: corruptOutputDirectory.path
            )
        )
    }

    @Test func nleSeekPreviewCacheEvictsOldEntriesAndRejectsOversizeOutput()
        throws
    {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 1920, height: 1080),
                fps: 60
            )
        )
        for index in 0..<3 {
            let generated = root.appendingPathComponent(
                "generated-\(index).mp4"
            )
            try Data(repeating: UInt8(index + 1), count: 80).write(
                to: generated
            )
            let cached = try NLESeekOptimizedPreviewCache.store(
                generatedURL: generated,
                sourceKey: "source-\(index)",
                sourceFPS: 60,
                sourceTotalFrames: 120,
                plan: plan,
                maximumEntryCount: 2,
                maximumByteCount: 10_000,
                cachesDirectoryURL: caches
            )
            try FileManager.default.setAttributes(
                [
                    .modificationDate:
                        Date(timeIntervalSince1970: TimeInterval(100 + index))
                ],
                ofItemAtPath: cached.deletingLastPathComponent().path
            )
        }
        #expect(NLESeekOptimizedPreviewCache.lookupResult(
            sourceKey: "source-0",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) == .miss(.missingEntry))
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "source-1",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) != nil)
        #expect(NLESeekOptimizedPreviewCache.lookup(
            sourceKey: "source-2",
            sourceFPS: 60,
            sourceTotalFrames: 120,
            plan: plan,
            cachesDirectoryURL: caches
        ) != nil)

        let oversized = root.appendingPathComponent("oversized.mp4")
        try Data(repeating: 9, count: 101).write(to: oversized)
        #expect(throws: CocoaError.self) {
            _ = try NLESeekOptimizedPreviewCache.store(
                generatedURL: oversized,
                sourceKey: "oversized",
                sourceFPS: 60,
                sourceTotalFrames: 120,
                plan: plan,
                maximumByteCount: 100,
                cachesDirectoryURL: caches
            )
        }
    }

    @Test func nleSeekPreviewTemporaryOutputRemovesCancelledPartialFile()
        async throws
    {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            let _: URL = try await NLESeekOptimizedPreviewTemporaryOutput
                .withFile(directoryURL: root) { temporaryURL in
                    try Data(repeating: 3, count: 256).write(
                        to: temporaryURL
                    )
                    throw CancellationError()
                }
            Issue.record("Expected cancellation.")
        } catch is CancellationError {
            // Expected.
        }
        let leftovers = (
            try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: nil
            )
        ) ?? []
        #expect(leftovers.isEmpty)
    }

    @Test func nleSeekPreviewEncodesPlayableExactFrameAudioVideoArtifact()
        async throws
    {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let videoURL = root.appendingPathComponent("source.mp4")
        let audioURL = root.appendingPathComponent("source.caf")
        try await makeTinyNLEVideo(
            at: videoURL,
            width: 160,
            height: 90,
            frameRate: 30,
            frameCount: 30
        )
        try makeNLESeekPreviewAudio(
            at: audioURL,
            duration: 1
        )
        let source = try await makeNLESeekPreviewAudioVideoComposition(
            videoURL: videoURL,
            audioURL: audioURL
        )
        let plan = try #require(
            NLESeekOptimizedPreviewPolicy.plan(
                sourceSize: CGSize(width: 160, height: 90),
                fps: 30
            )
        )
        let artifact = try await NLESeekOptimizedPreviewService
            .generateArtifactAndStore(
                asset: source,
                sourceKey: "integration-source",
                sourceFPS: 30,
                sourceTotalFrames: 30,
                plan: plan,
                cachesDirectoryURL:
                    root.appendingPathComponent("Caches", isDirectory: true),
                temporaryDirectoryURL:
                    root.appendingPathComponent("Temporary", isDirectory: true)
            )
        #expect(artifact.videoSampleCount == 30)
        #expect(artifact.audioSampleCount > 0)
        #expect(artifact.byteCount > 0)
        #expect(FileManager.default.fileExists(atPath: artifact.url.path))

        let outputAsset = AVURLAsset(url: artifact.url)
        let duration = try await outputAsset.load(.duration)
        let videoTracks = try await outputAsset.loadTracks(
            withMediaType: .video
        )
        let audioTracks = try await outputAsset.loadTracks(
            withMediaType: .audio
        )
        let videoTrack = try #require(videoTracks.first)
        let audioTrack = try #require(audioTracks.first)
        let naturalSize = try await videoTrack.load(.naturalSize)
        let nominalFPS = try await videoTrack.load(.nominalFrameRate)
        #expect(abs(duration.seconds - 1) < 0.04)
        #expect(naturalSize == plan.renderSize)
        #expect(abs(Double(nominalFPS) - 30) < 0.1)

        let compressed = try readNLESeekPreviewCompressedVideo(
            asset: outputAsset,
            track: videoTrack
        )
        #expect(compressed.sampleCount == 30)
        #expect(compressed.decodeOrderMatchesPresentation)
        #expect(compressed.syncSampleIndexes.first == 0)
        for pair in zip(
            compressed.syncSampleIndexes,
            compressed.syncSampleIndexes.dropFirst()
        ) {
            #expect(pair.1 - pair.0 <= plan.keyFrameInterval)
        }
        #expect(try readFirstNLESeekPreviewDecodedSample(
            asset: outputAsset,
            track: videoTrack,
            outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String:
                    kCVPixelFormatType_32BGRA
            ]
        ))
        #expect(try readFirstNLESeekPreviewDecodedSample(
            asset: outputAsset,
            track: audioTrack,
            outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM]
        ))
    }

    private struct CompressedVideoEvidence {
        let sampleCount: Int
        let syncSampleIndexes: [Int]
        let decodeOrderMatchesPresentation: Bool
    }

    private func makeNLESeekPreviewAudio(
        at url: URL,
        duration: TimeInterval
    ) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let sampleRate = 48_000.0
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate,
            channels: 1
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let frameCount = AVAudioFrameCount(
            max(1, Int(duration * sampleRate))
        )
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        buffer.frameLength = frameCount
        if let samples = buffer.floatChannelData?[0] {
            for frame in 0..<Int(frameCount) {
                samples[frame] = Float(
                    sin(2 * Double.pi * 440 * Double(frame) / sampleRate)
                        * 0.05
                )
            }
        }
        try file.write(from: buffer)
    }

    private func makeNLESeekPreviewAudioVideoComposition(
        videoURL: URL,
        audioURL: URL
    ) async throws -> AVMutableComposition {
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        let videoTrack = try #require(
            try await videoAsset.loadTracks(withMediaType: .video).first
        )
        let audioTrack = try #require(
            try await audioAsset.loadTracks(withMediaType: .audio).first
        )
        let duration = try await videoAsset.load(.duration)
        let timeRange = CMTimeRange(start: .zero, duration: duration)
        let composition = AVMutableComposition()
        let compositionVideoTrack = try #require(
            composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        )
        try compositionVideoTrack.insertTimeRange(
            timeRange,
            of: videoTrack,
            at: .zero
        )
        compositionVideoTrack.preferredTransform = try await videoTrack.load(
            .preferredTransform
        )
        let compositionAudioTrack = try #require(
            composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        )
        try compositionAudioTrack.insertTimeRange(
            timeRange,
            of: audioTrack,
            at: .zero
        )
        return composition
    }

    private func readNLESeekPreviewCompressedVideo(
        asset: AVAsset,
        track: AVAssetTrack
    ) throws -> CompressedVideoEvidence {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: nil
        )
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            throw CocoaError(.fileReadUnknown)
        }
        reader.add(output)
        guard reader.startReading() else {
            throw reader.error ?? CocoaError(.fileReadUnknown)
        }
        var sampleCount = 0
        var syncSampleIndexes: [Int] = []
        var decodeOrderMatchesPresentation = true
        while let sample = output.copyNextSampleBuffer() {
            let presentation = CMSampleBufferGetPresentationTimeStamp(sample)
            let duration = CMSampleBufferGetDuration(sample)
            guard presentation.isValid,
                  duration.isValid,
                  duration > .zero else {
                continue
            }
            let attachments = CMSampleBufferGetSampleAttachmentsArray(
                sample,
                createIfNecessary: false
            ) as? [[CFString: Any]]
            let isNotSync =
                attachments?.first?[kCMSampleAttachmentKey_NotSync]
                    as? Bool
                ?? false
            if !isNotSync {
                syncSampleIndexes.append(sampleCount)
            }
            let decode = CMSampleBufferGetDecodeTimeStamp(sample)
            if decode.isValid,
               abs(decode.seconds - presentation.seconds) > 0.000_001 {
                decodeOrderMatchesPresentation = false
            }
            sampleCount += 1
        }
        guard reader.status == .completed else {
            throw reader.error ?? CocoaError(.fileReadUnknown)
        }
        return CompressedVideoEvidence(
            sampleCount: sampleCount,
            syncSampleIndexes: syncSampleIndexes,
            decodeOrderMatchesPresentation: decodeOrderMatchesPresentation
        )
    }

    private func readFirstNLESeekPreviewDecodedSample(
        asset: AVAsset,
        track: AVAssetTrack,
        outputSettings: [String: Any]
    ) throws -> Bool {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: outputSettings
        )
        guard reader.canAdd(output) else {
            throw CocoaError(.fileReadUnknown)
        }
        reader.add(output)
        guard reader.startReading() else {
            throw reader.error ?? CocoaError(.fileReadUnknown)
        }
        return output.copyNextSampleBuffer() != nil
    }
}
