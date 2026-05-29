import AVFoundation
import Foundation

enum AudioWaveformExtractor {
    static func load(from url: URL) async -> WaveformPeakResult {
        let asset = AVURLAsset(url: url)
        return await load(from: asset)
    }

    static func load(from asset: AVAsset) async -> WaveformPeakResult {
        do {
            let duration = max(try await asset.load(.duration).seconds, 0)
            let audioTracks = try await asset.loadTracks(withMediaType: .audio)
            guard let track = audioTracks.first, duration > 0 else {
                return WaveformPeakResult(waveform: [], duration: duration)
            }
            return try readPeaks(from: asset, track: track, duration: duration)
        } catch {
            return WaveformPeakResult(waveform: [], duration: 0)
        }
    }

    private static func readPeaks(
        from asset: AVAsset,
        track: AVAssetTrack,
        duration: TimeInterval
    ) throws -> WaveformPeakResult {
        let reader = try AVAssetReader(asset: asset)
        var exceptionMessage: NSString?
        guard let output = AISSAssetReaderOutputFactory.trackOutput(
            for: track,
            outputSettings: pcmOutputSettings(),
            exceptionMessage: &exceptionMessage
        ) else {
            return WaveformPeakResult(waveform: [], duration: duration)
        }
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            return WaveformPeakResult(waveform: [], duration: duration)
        }

        reader.add(output)
        guard reader.startReading() else {
            return WaveformPeakResult(waveform: [], duration: duration)
        }

        let points = max(1, Int(duration * Double(WaveformPeaks.pointsPerSecond)))
        let samplesPerPoint = max(1, WaveformPeaks.sampleRate / WaveformPeaks.pointsPerSecond)
        var peaks = Array(repeating: Float(0), count: points)
        var sampleIndex = 0

        while reader.status == .reading, !Task.isCancelled, let sampleBuffer = output.copyNextSampleBuffer() {
            appendPeaks(from: sampleBuffer, into: &peaks, sampleIndex: &sampleIndex, samplesPerPoint: samplesPerPoint)
        }
        if Task.isCancelled {
            reader.cancelReading()
            return WaveformPeakResult(waveform: [], duration: duration)
        }

        guard reader.status == .completed || reader.status == .reading else {
            return WaveformPeakResult(waveform: WaveformPeaks.normalize(peaks), duration: duration)
        }
        return WaveformPeakResult(waveform: WaveformPeaks.normalize(peaks), duration: duration)
    }

    static func pcmOutputSettings() -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
    }

    private static func appendPeaks(
        from sampleBuffer: CMSampleBuffer,
        into peaks: inout [Float],
        sampleIndex: inout Int,
        samplesPerPoint: Int
    ) {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        let byteLength = CMBlockBufferGetDataLength(blockBuffer)
        guard byteLength >= MemoryLayout<Int16>.size else { return }
        let channelCount = max(1, channelCount(for: sampleBuffer))

        var data = Data(count: byteLength)
        data.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress else { return }
            _ = CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: byteLength, destination: baseAddress)
        }

        data.withUnsafeBytes { rawBuffer in
            let samples = rawBuffer.bindMemory(to: Int16.self)
            appendLinearPCMSamples(
                samples,
                channelCount: channelCount,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: samplesPerPoint
            )
        }
    }

    static func appendLinearPCMSamples(
        _ samples: UnsafeBufferPointer<Int16>,
        channelCount: Int,
        into peaks: inout [Float],
        sampleIndex: inout Int,
        samplesPerPoint: Int
    ) {
        let resolvedChannelCount = max(1, channelCount)
        let frameCount = samples.count / resolvedChannelCount
        guard frameCount > 0 else { return }

        for frameIndex in 0..<frameCount {
            let baseIndex = frameIndex * resolvedChannelCount
            var peakValue: Float = 0
            for channelOffset in 0..<resolvedChannelCount {
                let sample = samples[baseIndex + channelOffset]
                let normalized = abs(Float(sample) / Float(Int16.max))
                if normalized.isFinite {
                    peakValue = max(peakValue, normalized)
                }
            }
            let peakIndex = sampleIndex / samplesPerPoint
            guard peakIndex < peaks.count else { break }
            peaks[peakIndex] = max(peaks[peakIndex], peakValue)
            sampleIndex += 1
        }
    }

    private static func channelCount(for sampleBuffer: CMSampleBuffer) -> Int {
        guard
            let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
            let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)
        else {
            return 1
        }
        return max(1, Int(streamDescription.pointee.mChannelsPerFrame))
    }
}
