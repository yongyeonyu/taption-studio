@preconcurrency import AVFoundation
import CoreMedia
import Foundation

/// License-clean, fully on-device audio loading for speaker diarization.
///
/// This deliberately does not embed SpeechBrain/PyTorch/VoxCeleb code or model
/// weights. It reads 16 kHz mono PCM with AVFoundation, then the local acoustic
/// feature clusterer groups voices without a downloaded model.
nonisolated enum SpeakerDiarizationAudioExtractor {
    static let sampleRate = 16_000

    static func load(
        from asset: AVAsset,
        durationHint: TimeInterval,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> SpeakerDiarizationAudio {
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        guard let track = tracks.first else {
            throw SpeakerDiarizationError.noAudioTrack
        }
        let loadedDuration = max(
            durationHint,
            FrameTimeQuantizer.seconds(from: try await asset.load(.duration))
        )
        let reader = try AVAssetReader(asset: asset)
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1
        ]
        // REVFIX1128 #4: a transition composition carries clip audio on two
        // lane tracks; diarize their mix (see the recognition extractor).
        let output: AVAssetReaderOutput
        if asset is AVComposition, tracks.count > 1 {
            output = AVAssetReaderAudioMixOutput(
                audioTracks: tracks,
                audioSettings: outputSettings
            )
        } else {
            var exceptionMessage: NSString?
            guard let trackOutput = AISSAssetReaderOutputFactory.trackOutput(
                for: track,
                outputSettings: outputSettings,
                exceptionMessage: &exceptionMessage
            ) else {
                throw SpeakerDiarizationError.audioReaderUnavailable
            }
            output = trackOutput
        }
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            throw SpeakerDiarizationError.audioReaderUnavailable
        }
        reader.add(output)
        guard reader.startReading() else {
            throw SpeakerDiarizationError.audioReaderFailed(
                reader.error.map(String.init(reflecting:)) ?? ""
            )
        }

        let expectedSampleCount = max(0, Int((loadedDuration * Double(sampleRate)).rounded()))
        var timelineSamples: [Int16] = []
        timelineSamples.reserveCapacity(expectedSampleCount)
        var fallbackStartIndex = 0
        var processedBufferCount = 0
        var lastPublishedProgress = -1.0

        while reader.status == .reading,
              !Task.isCancelled,
              let sampleBuffer = output.copyNextSampleBuffer() {
            processedBufferCount += 1
            if processedBufferCount.isMultiple(of: 8) {
                await BackgroundAnalysisInteractionGate.shared.waitUntilInteractionEnds()
            }
            autoreleasepool {
                guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
                var length = 0
                var totalLength = 0
                var dataPointer: UnsafeMutablePointer<CChar>?
                let status = CMBlockBufferGetDataPointer(
                    blockBuffer,
                    atOffset: 0,
                    lengthAtOffsetOut: &length,
                    totalLengthOut: &totalLength,
                    dataPointerOut: &dataPointer
                )
                guard status == noErr,
                      let dataPointer,
                      totalLength >= MemoryLayout<Int16>.size else {
                    return
                }
                let startIndex = AudioWaveformExtractor.timelineSampleIndex(
                    presentationTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer),
                    sampleRate: Double(sampleRate),
                    fallback: fallbackStartIndex
                )
                dataPointer.withMemoryRebound(
                    to: Int16.self,
                    capacity: totalLength / MemoryLayout<Int16>.size
                ) { pointer in
                    let buffer = UnsafeBufferPointer(
                        start: pointer,
                        count: totalLength / MemoryLayout<Int16>.size
                    )
                    // The reader output contract above is already mono Int16.
                    // Copy it here instead of crossing a main-actor utility from
                    // this detached analysis task.
                    let mono = Array(buffer)
                    AudioWaveformExtractor.appendTimelineAlignedMonoSamples(
                        mono,
                        startingAt: startIndex,
                        into: &timelineSamples
                    )
                    fallbackStartIndex = startIndex + mono.count
                }
            }

            let progress = min(
                0.99,
                Double(timelineSamples.count) / Double(max(1, expectedSampleCount))
            )
            if progress - lastPublishedProgress >= 0.02 {
                lastPublishedProgress = progress
                onProgress?(progress)
            }
        }

        if Task.isCancelled {
            reader.cancelReading()
            throw SpeakerDiarizationError.cancelled
        }
        guard reader.status == .completed else {
            throw SpeakerDiarizationError.audioReaderFailed(
                reader.error.map(String.init(reflecting:)) ?? ""
            )
        }
        onProgress?(1)
        return SpeakerDiarizationAudio(
            samples: timelineSamples,
            sampleRate: sampleRate,
            duration: max(loadedDuration, Double(timelineSamples.count) / Double(sampleRate))
        )
    }
}
