import AVFoundation
import CoreGraphics
import Foundation

/// Builds the tutorial's follow-along sample video on the device: the narration
/// is spoken by the system speech synthesizer and laid over solid colour shots,
/// one shot per sentence, so Auto Caption, cut analysis and export all have real
/// input. Nothing is bundled; the result is cached per narration language.
enum HelpTutorialSampleMedia {
    enum BuildError: Error {
        case noVoice
        case synthesisFailed
        case videoWriteFailed
        case exportFailed
    }

    static let lineKeys = (1...6).map { "help.tutorial.sample.line\($0)" }
    nonisolated static let videoSize = CGSize(width: 640, height: 360)
    static let framesPerSecond: Int32 = 30
    static let pauseAfterLine: TimeInterval = 0.6
    /// One colour per sentence; the hard change marks a shot boundary.
    static let shotColors: [(CGFloat, CGFloat, CGFloat)] = [
        (0.80, 0.24, 0.30), (0.24, 0.70, 0.45), (0.25, 0.45, 0.85),
        (0.90, 0.65, 0.20), (0.55, 0.35, 0.80), (0.20, 0.65, 0.75)
    ]

    /// Narration is authored only in English and Korean; every other language
    /// narrates in English.
    static func narrationLanguage(for language: HelpLanguage) -> HelpLanguage {
        language == .korean ? .korean : .english
    }

    static func voiceIdentifier(for narration: HelpLanguage) -> String {
        narration == .korean ? "ko-KR" : "en-US"
    }

    static func outputURL(for narration: HelpLanguage) throws -> URL {
        let directory = try FileManager.default.url(
            for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("HelpTutorialSample", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = narration == .korean ? "taption-tutorial-sample-ko" : "taption-tutorial-sample-en"
        return directory.appendingPathComponent(name).appendingPathExtension("mp4")
    }

    /// Returns the cached sample, building it first when it does not exist.
    static func prepare(for language: HelpLanguage) async throws -> URL {
        let narration = narrationLanguage(for: language)
        let output = try outputURL(for: narration)
        if FileManager.default.fileExists(atPath: output.path) { return output }

        let localization = AppUILocalization(language: narration)
        let lines = lineKeys.map { localization.text(key: $0, source: "") }
            .filter { !$0.isEmpty }
        guard let voice = AVSpeechSynthesisVoice(language: voiceIdentifier(for: narration)) else {
            throw BuildError.noVoice
        }

        let work = output.deletingLastPathComponent()
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let audioURL = work.appendingPathComponent("narration.caf")
        let durations = try await synthesize(lines: lines, voice: voice, to: audioURL)
        let videoURL = work.appendingPathComponent("shots.mp4")
        try await writeShots(durations: durations, to: videoURL)
        let staged = work.appendingPathComponent("sample.mp4")
        try await mux(videoURL: videoURL, audioURL: audioURL, to: staged)
        try? FileManager.default.removeItem(at: output)
        try FileManager.default.moveItem(at: staged, to: output)
        return output
    }

    // MARK: Narration

    /// Speaks every line into one audio file and returns each line's duration
    /// including its trailing pause.
    private static func synthesize(
        lines: [String],
        voice: AVSpeechSynthesisVoice,
        to url: URL
    ) async throws -> [TimeInterval] {
        let synthesizer = AVSpeechSynthesizer()
        var file: AVAudioFile?
        var durations: [TimeInterval] = []
        for line in lines {
            let utterance = AVSpeechUtterance(string: line)
            utterance.voice = voice
            let buffers = await speechBuffers(for: utterance, synthesizer: synthesizer)
            guard let format = buffers.first?.format else { throw BuildError.synthesisFailed }
            if file == nil {
                file = try AVAudioFile(forWriting: url, settings: format.settings,
                                       commonFormat: format.commonFormat,
                                       interleaved: format.isInterleaved)
            }
            guard let file else { throw BuildError.synthesisFailed }
            var frames: AVAudioFramePosition = 0
            for buffer in buffers {
                try file.write(from: buffer)
                frames += AVAudioFramePosition(buffer.frameLength)
            }
            let pauseFrames = AVAudioFrameCount(pauseAfterLine * format.sampleRate)
            if let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: pauseFrames) {
                silence.frameLength = pauseFrames
                try file.write(from: silence)
                frames += AVAudioFramePosition(pauseFrames)
            }
            durations.append(Double(frames) / format.sampleRate)
        }
        return durations
    }

    /// The synthesizer calls back on its own queue; the box serializes the
    /// collected buffers and resumes exactly once on the terminal empty buffer.
    private final class SpeechBufferBox: @unchecked Sendable {
        private let lock = NSLock()
        private var buffers: [AVAudioPCMBuffer] = []
        private var continuation: CheckedContinuation<[AVAudioPCMBuffer], Never>?

        init(continuation: CheckedContinuation<[AVAudioPCMBuffer], Never>) {
            self.continuation = continuation
        }

        func receive(_ buffer: AVAudioBuffer) {
            lock.lock()
            defer { lock.unlock() }
            guard let continuation else { return }
            if let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength > 0 {
                buffers.append(pcm)
            } else {
                self.continuation = nil
                continuation.resume(returning: buffers)
            }
        }
    }

    private nonisolated static func speechBuffers(
        for utterance: AVSpeechUtterance,
        synthesizer: AVSpeechSynthesizer
    ) async -> [AVAudioPCMBuffer] {
        await withCheckedContinuation { continuation in
            let box = SpeechBufferBox(continuation: continuation)
            synthesizer.write(utterance) { @Sendable buffer in
                box.receive(buffer)
            }
        }
    }

    // MARK: Picture

    private static func writeShots(durations: [TimeInterval], to url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(videoSize.width),
            AVVideoHeightKey: Int(videoSize.height)
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(videoSize.width),
                kCVPixelBufferHeightKey as String: Int(videoSize.height)
            ]
        )
        guard writer.canAdd(input) else { throw BuildError.videoWriteFailed }
        writer.add(input)
        guard writer.startWriting() else { throw BuildError.videoWriteFailed }
        writer.startSession(atSourceTime: .zero)

        var frameIndex: Int64 = 0
        var shotEnd: TimeInterval = 0
        for (shot, duration) in durations.enumerated() {
            shotEnd += duration
            let lastFrame = Int64((shotEnd * Double(framesPerSecond)).rounded())
            guard let buffer = solidBuffer(color: shotColors[shot % shotColors.count], pool: adaptor.pixelBufferPool) else {
                throw BuildError.videoWriteFailed
            }
            while frameIndex < lastFrame {
                while !input.isReadyForMoreMediaData {
                    try await Task.sleep(nanoseconds: 2_000_000)
                }
                let time = CMTime(value: frameIndex, timescale: framesPerSecond)
                guard adaptor.append(buffer, withPresentationTime: time) else {
                    throw BuildError.videoWriteFailed
                }
                frameIndex += 1
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw BuildError.videoWriteFailed }
    }

    private nonisolated static func solidBuffer(
        color: (CGFloat, CGFloat, CGFloat),
        pool: CVPixelBufferPool?
    ) -> CVPixelBuffer? {
        guard let pool else { return nil }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: CVPixelBufferGetWidth(buffer),
            height: CVPixelBufferGetHeight(buffer),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.setFillColor(red: color.0, green: color.1, blue: color.2, alpha: 1)
        context.fill(CGRect(origin: .zero, size: videoSize))
        return buffer
    }

    // MARK: Mux

    private static func mux(videoURL: URL, audioURL: URL, to url: URL) async throws {
        let video = AVURLAsset(url: videoURL)
        let audio = AVURLAsset(url: audioURL)
        let composition = AVMutableComposition()
        guard let videoTrack = try await video.loadTracks(withMediaType: .video).first,
              let audioTrack = try await audio.loadTracks(withMediaType: .audio).first,
              let compositionVideo = composition.addMutableTrack(
                  withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let compositionAudio = composition.addMutableTrack(
                  withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw BuildError.exportFailed }
        let videoDuration = try await video.load(.duration)
        let audioDuration = try await audio.load(.duration)
        let duration = CMTimeMinimum(videoDuration, audioDuration)
        try compositionVideo.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: videoTrack, at: .zero)
        try compositionAudio.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: audioTrack, at: .zero)
        guard let export = AVAssetExportSession(
            asset: composition, presetName: AVAssetExportPresetHighestQuality
        ) else { throw BuildError.exportFailed }
        try await export.export(to: url, as: .mp4)
    }
}
