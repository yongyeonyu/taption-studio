import AVFoundation
import Foundation
import SoundAnalysis

/// On-device sound event detection for bracketed sound descriptions
/// (`FEAT-028` Phase 3, ADR `BYOA1213P3` decision 5). Apple's built-in sound
/// classifier decides WHEN a laugh, applause, cheering or music happens; no
/// audio leaves the device and no external AI is asked about timing.
nonisolated enum SoundEventKind: String, CaseIterable, Codable, Equatable, Sendable {
    case laughter
    case applause
    case cheering
    case music

    /// Built-in classifier (`SNClassifierIdentifier.version1`) labels per kind.
    var classifierLabels: Set<String> {
        switch self {
        case .laughter: ["laughter", "giggling", "belly_laugh", "chuckle_chortle", "snicker", "baby_laughter"]
        case .applause: ["applause", "clapping"]
        case .cheering: ["cheering"]
        case .music: ["music"]
        }
    }

    static func kind(forClassifierLabel label: String) -> SoundEventKind? {
        allCases.first { $0.classifierLabels.contains(label) }
    }
}

nonisolated struct SoundEvent: Equatable, Sendable {
    let kind: SoundEventKind
    /// Timeline seconds (the analyzed asset's own time).
    let start: TimeInterval
    let end: TimeInterval
    /// Highest window confidence inside the event.
    let confidence: Double
}

/// One classifier window: the kinds it scored, with confidence.
nonisolated struct SoundClassificationWindow: Equatable, Sendable {
    let start: TimeInterval
    let duration: TimeInterval
    let confidences: [SoundEventKind: Double]
}

/// Pure merging of classifier windows into events. Overlapping or nearly
/// touching confident windows of one kind become one event; short blips are
/// dropped.
nonisolated enum SoundEventMerger {
    static let minimumConfidence = 0.6
    static let mergeGap: TimeInterval = 0.5
    static let minimumDuration: TimeInterval = 0.8

    static func events(
        from windows: [SoundClassificationWindow],
        minimumConfidence: Double = minimumConfidence,
        mergeGap: TimeInterval = mergeGap,
        minimumDuration: TimeInterval = minimumDuration
    ) -> [SoundEvent] {
        var events: [SoundEvent] = []
        for kind in SoundEventKind.allCases {
            var current: SoundEvent?
            let confident = windows
                .compactMap { window -> (SoundClassificationWindow, Double)? in
                    guard let value = window.confidences[kind], value >= minimumConfidence else { return nil }
                    return (window, value)
                }
                .sorted { $0.0.start < $1.0.start }
            for (window, value) in confident {
                let end = window.start + window.duration
                if let open = current, window.start <= open.end + mergeGap {
                    current = SoundEvent(kind: kind, start: open.start, end: max(open.end, end),
                                         confidence: max(open.confidence, value))
                } else {
                    if let open = current { events.append(open) }
                    current = SoundEvent(kind: kind, start: window.start, end: end, confidence: value)
                }
            }
            if let open = current { events.append(open) }
        }
        return events
            .filter { $0.end - $0.start >= minimumDuration }
            .sorted { $0.start != $1.start ? $0.start < $1.start : $0.kind.rawValue < $1.kind.rawValue }
    }
}

nonisolated enum SoundEventDetectionError: Error, Equatable, Sendable {
    case noAudioTrack
    case unreadable
    case classifierUnavailable
}

/// Streams the asset's audio through `SNAudioStreamAnalyzer` in small mono
/// buffers (bounded memory) and returns merged events. Runs off the main
/// actor; cancelling the calling task stops reading.
nonisolated enum SoundEventDetector {
    static let sampleRate: Double = 16_000
    static let bufferFrames: AVAudioFrameCount = 8_192

    /// Labels the built-in classifier knows; used to check the kind mapping.
    static func knownClassifierLabels() throws -> Set<String> {
        Set(try SNClassifySoundRequest(classifierIdentifier: .version1).knownClassifications)
    }

    static func detect(in asset: AVAsset) async throws -> [SoundEvent] {
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        guard !tracks.isEmpty else { throw SoundEventDetectionError.noAudioTrack }
        return try analyze(tracks: tracks, asset: asset)
    }

    private static func analyze(tracks: [AVAssetTrack], asset: AVAsset) throws -> [SoundEvent] {
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false
        ) else { throw SoundEventDetectionError.unreadable }
        let reader: AVAssetReader
        do { reader = try AVAssetReader(asset: asset) } catch { throw SoundEventDetectionError.unreadable }
        // Every audio track mixed, so a multi-clip composition is heard as
        // it plays.
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: true,
            AVLinearPCMIsBigEndianKey: false
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw SoundEventDetectionError.unreadable }
        reader.add(output)

        let request: SNClassifySoundRequest
        do {
            request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        } catch {
            throw SoundEventDetectionError.classifierUnavailable
        }
        let analyzer = SNAudioStreamAnalyzer(format: format)
        let observer = WindowCollector()
        do { try analyzer.add(request, withObserver: observer) } catch {
            throw SoundEventDetectionError.classifierUnavailable
        }
        guard reader.startReading() else { throw SoundEventDetectionError.unreadable }
        defer { reader.cancelReading() }

        var framePosition: AVAudioFramePosition = 0
        while let sample = output.copyNextSampleBuffer() {
            if Task.isCancelled { throw CancellationError() }
            guard let buffer = pcmBuffer(from: sample, format: format) else { continue }
            analyzer.analyze(buffer, atAudioFramePosition: framePosition)
            framePosition += AVAudioFramePosition(buffer.frameLength)
        }
        if reader.status == .failed { throw SoundEventDetectionError.unreadable }
        analyzer.completeAnalysis()
        return SoundEventMerger.events(from: observer.windows)
    }

    private static func pcmBuffer(from sample: CMSampleBuffer, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(CMSampleBufferGetNumSamples(sample))
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sample, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList
        )
        return status == noErr ? buffer : nil
    }
}

/// Collects classifier windows. The analyzer calls it synchronously from
/// `analyze`/`completeAnalysis` on the reading task.
private nonisolated final class WindowCollector: NSObject, SNResultsObserving, @unchecked Sendable {
    private let lock = NSLock()
    private var collected: [SoundClassificationWindow] = []

    var windows: [SoundClassificationWindow] { lock.withLock { collected } }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        var confidences: [SoundEventKind: Double] = [:]
        for classification in result.classifications {
            guard let kind = SoundEventKind.kind(forClassifierLabel: classification.identifier) else { continue }
            confidences[kind] = max(confidences[kind] ?? 0, classification.confidence)
        }
        guard !confidences.isEmpty else { return }
        let window = SoundClassificationWindow(
            start: result.timeRange.start.seconds,
            duration: result.timeRange.duration.seconds,
            confidences: confidences
        )
        lock.withLock { collected.append(window) }
    }
}
