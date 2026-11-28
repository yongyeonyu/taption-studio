@preconcurrency import AVFoundation
import Foundation
import TaptionSpeechRuntimeKit
import Testing
@testable import Taption

/// REVFIX1128 #4: a multisource composition with a transition puts every
/// other clip's audio on a second track (lane 1). Recognition and speaker
/// diarization read only `tracks.first`, so clip 2's range came back silent
/// and got no captions or speaker.
struct MultiTrackSpeechAudioTests {
    /// Clip A's tone on track 1 in [0, 1) s, clip B's tone on track 2 in [1, 2) s.
    private static func twoLaneComposition(in directory: URL) async throws -> AVMutableComposition {
        let tone = directory.appendingPathComponent("tone.caf")
        try writeTone(to: tone, seconds: 1)
        let asset = AVURLAsset(url: tone)
        let source = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let composition = AVMutableComposition()
        let laneA = try #require(composition.addMutableTrack(
            withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid))
        let laneB = try #require(composition.addMutableTrack(
            withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid))
        let second = CMTime(value: 16_000, timescale: 16_000)
        try laneA.insertTimeRange(CMTimeRange(start: .zero, duration: second), of: source, at: .zero)
        try laneB.insertTimeRange(CMTimeRange(start: .zero, duration: second), of: source, at: second)
        return composition
    }

    private static func writeTone(to url: URL, seconds: Int) throws {
        let format = try #require(AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false))
        let file = try AVAudioFile(
            forWriting: url,
            settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000,
                       AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                       AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false],
            commonFormat: .pcmFormatFloat32, interleaved: false)
        let count = AVAudioFrameCount(16_000 * seconds)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
        buffer.frameLength = count
        for index in 0..<Int(count) {
            buffer.floatChannelData![0][index] = 0.3 * Float(sin(2 * Double.pi * 440 * Double(index) / 16_000))
        }
        try file.write(from: buffer)
    }

    private static func rms(_ samples: ArraySlice<Float>) -> Double {
        guard !samples.isEmpty else { return 0 }
        return sqrt(samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(samples.count))
    }

    private static func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("REVFIX1128-4-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func recognitionAudioKeepsTheSecondLaneOfATransitionComposition() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let composition = try await Self.twoLaneComposition(in: directory)
        let output = directory.appendingPathComponent("out", isDirectory: true)
        let result = try await WhisperRecognitionMediaAudioExtractor().extractAudio(
            request: WhisperRecognitionAudioAssetExtractionRequest(
                sourceAsset: composition,
                sourceMediaURL: directory.appendingPathComponent("composition.mov"),
                outputDirectory: output,
                maximumDuration: nil,
                preprocessingMode: .filterOff
            )
        )
        let file = try AVAudioFile(forReading: result.rawAudioURL)
        let buffer = try #require(AVAudioPCMBuffer(
            pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let samples = Array(UnsafeBufferPointer(
            start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        #expect(samples.count >= 31_000)
        // Inside clip B, away from the edges.
        let clipB = samples[min(samples.count, 18_000)..<min(samples.count, 30_000)]
        #expect(Self.rms(clipB) > 0.05, "clip B on the second track came back silent")
        let clipA = samples[2_000..<14_000]
        #expect(Self.rms(clipA) > 0.05)
    }

    @Test func diarizationAudioKeepsTheSecondLaneOfATransitionComposition() async throws {
        let directory = try Self.directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let composition = try await Self.twoLaneComposition(in: directory)
        let audio = try await SpeakerDiarizationAudioExtractor.load(from: composition, durationHint: 2)
        let floats = audio.samples.map { Float($0) / Float(Int16.max) }
        #expect(floats.count >= 31_000)
        let clipB = floats[min(floats.count, 18_000)..<min(floats.count, 30_000)]
        #expect(Self.rms(clipB) > 0.05, "clip B on the second track came back silent")
    }
}
