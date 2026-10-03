import AVFoundation
import CoreMedia
import Foundation
import Testing
@testable import Taption

struct CollectionCutCompositionBuilderTests {
    private static var supportsPhysicalEncoderGate: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        true
        #endif
    }
    @Test func reorderedCutsPreserveExactAudioVideoRangesWithoutScaling() async throws {
        let directory = temporaryNLEVideoURL(filename: "collection.mov").deletingLastPathComponent()
        let videoURL = directory.appendingPathComponent("video.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        let audioURL = directory.appendingPathComponent("audio.wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 96000))
        buffer.frameLength = 96000
        let samples = try #require(buffer.floatChannelData)[0]
        for i in 0..<96000 { samples[i] = Float(sin(Double(i) * 0.01)) * 0.2 }
        do {
            let writer = try AVAudioFile(forWriting: audioURL, settings: format.settings)
            try writer.write(from: buffer)
        }
        let source = AVMutableComposition()
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        defer { withExtendedLifetime((videoAsset, audioAsset)) {} }
        let sourceVideo = try #require(try await videoAsset.loadTracks(withMediaType: .video).first)
        let sourceAudio = try #require(try await audioAsset.loadTracks(withMediaType: .audio).first)
        print("collection_fixture_loaded video=\(try await sourceVideo.load(.timeRange)) audio=\(try await sourceAudio.load(.timeRange))")
        let video = try #require(source.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid))
        let audio = try #require(source.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid))
        let fullRange = CMTimeRange(start: .zero, duration: CMTime(value: 2, timescale: 1))
        try video.insertTimeRange(fullRange, of: sourceVideo, at: .zero)
        print("collection_fixture_video_inserted")
        try audio.insertTimeRange(fullRange, of: sourceAudio, at: .zero)
        print("collection_fixture_audio_inserted")
        let segments = [
            SmartCutVideoSegment(asset: source, sourceStart: CMTime(value: 1, timescale: 1),
                sourceEnd: CMTime(value: 3, timescale: 2), outputStart: .zero,
                outputEnd: CMTime(value: 1, timescale: 2)),
            SmartCutVideoSegment(asset: source, sourceStart: CMTime(value: 1, timescale: 4),
                sourceEnd: CMTime(value: 13, timescale: 20), outputStart: CMTime(value: 1, timescale: 2),
                outputEnd: CMTime(value: 9, timescale: 10))
        ]
        let result = try await CollectionCutCompositionBuilder.build(
            segments: segments, renderSize: CGSize(width: 320, height: 180), fps: 29.97, displayName: "collection"
        )
        print("collection_composition_built")
        let duration = try await result.asset.load(.duration)
        #expect(CMTimeCompare(duration, CMTime(value: 9, timescale: 10)) == 0)
        let outputAudio = try #require(try await result.asset.loadTracks(withMediaType: .audio).first)
        let mappings = try await outputAudio.load(.segments).filter { !$0.isEmpty }.map(\.timeMapping)
        #expect(mappings.count == 2)
        for (index, mapping) in mappings.enumerated() {
            #expect(CMTimeCompare(mapping.source.duration, mapping.target.duration) == 0)
            #expect(CMTimeCompare(mapping.target.start, segments[index].outputStart) == 0)
        }
        #expect(result.videoComposition?.renderSize == CGSize(width: 320, height: 180))
        #expect(result.qualitySourceAssets.count == 2)
    }

    @Test(.enabled(if: supportsPhysicalEncoderGate, "Requires physical hardware encoder confirmation"))
    func reencodedCollectionWritesReservedMOVWithRequestedSize() async throws {
        let url = temporaryNLEVideoURL(filename: "collection-render-source.mov")
        try await makeTinyNLEVideo(at: url, frameCount: 60)
        let directory = url.deletingLastPathComponent()
        let asset = AVURLAsset(url: url)
        let segments = [SmartCutVideoSegment(asset: asset,
            sourceStart: CMTime(value: 1, timescale: 2), sourceEnd: CMTime(value: 1, timescale: 1),
            outputStart: .zero, outputEnd: CMTime(value: 1, timescale: 2))]
        let exported = try await CollectionCutVideoExporter.export(
            segments: segments, cues: [], strategy: .reencode, baseName: "interview",
            directory: directory, renderSize: CGSize(width: 320, height: 180), fps: 30,
            nameStore: SmartCutExportNameStore(storeURL: directory.appendingPathComponent("names.json"))
        )
        print("collection_exported \(exported.outputURL.path)")
        #expect(exported.outputURL.lastPathComponent == "interview_cut_01.mov")
        let rendered = AVURLAsset(url: exported.outputURL)
        let renderedVideo = try #require(try await rendered.loadTracks(withMediaType: .video).first)
        #expect(try await renderedVideo.load(.naturalSize) == CGSize(width: 320, height: 180))
        #expect(abs(CMTimeGetSeconds(try await rendered.load(.duration)) - 0.5) < 0.000001)
    }

    @Test func rejectsGapAndTimeScalingInsteadOfSilentlyChangingSync() async throws {
        let asset = AVMutableComposition()
        for outputStart in [CMTime(value: 1, timescale: 10), .zero] {
            let bad = SmartCutVideoSegment(asset: asset, sourceStart: .zero,
                sourceEnd: CMTime(value: 1, timescale: 1), outputStart: outputStart,
                outputEnd: CMTime(value: 2, timescale: 1))
            do {
                _ = try await CollectionCutCompositionBuilder.build(segments: [bad],
                    renderSize: CGSize(width: 320, height: 180), fps: 30, displayName: "invalid")
                Issue.record("Gap or scaled source must be rejected")
            } catch let error as SmartCutVideoExportError {
                #expect(error == .incompatibleSources("collection_time_mapping"))
            }
        }
    }
}
