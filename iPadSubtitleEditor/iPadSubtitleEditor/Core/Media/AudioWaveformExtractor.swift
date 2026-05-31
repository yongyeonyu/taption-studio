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
        var peaks = Array(repeating: Float(0), count: points)
        var sampleIndex = 0

        while reader.status == .reading, !Task.isCancelled, let sampleBuffer = output.copyNextSampleBuffer() {
            appendPeaks(from: sampleBuffer, into: &peaks, sampleIndex: &sampleIndex)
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
        sampleIndex: inout Int
    ) {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        var length = 0
        var totalLength = 0
        var dataPointer: UnsafeMutablePointer<CChar>? = nil

        let status = CMBlockBufferGetDataPointer(
            blockBuffer,
            atOffset: 0,
            lengthAtOffsetOut: &length,
            totalLengthOut: &totalLength,
            dataPointerOut: &dataPointer
        )

        guard status == noErr, let rawPointer = dataPointer, totalLength >= MemoryLayout<Int16>.size else { return }
        let channelCount = max(1, channelCount(for: sampleBuffer))
        let resolvedSamplesPerPoint = Self.samplesPerPoint(sampleRate: sampleRate(for: sampleBuffer))

        rawPointer.withMemoryRebound(to: Int16.self, capacity: totalLength / MemoryLayout<Int16>.size) { samples in
            let bufferPointer = UnsafeBufferPointer(start: samples, count: totalLength / MemoryLayout<Int16>.size)
            appendLinearPCMSamples(
                bufferPointer,
                channelCount: channelCount,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: resolvedSamplesPerPoint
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

        var currentPeakIndex = sampleIndex / samplesPerPoint
        var framesInCurrentPoint = sampleIndex % samplesPerPoint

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

            guard currentPeakIndex < peaks.count else { break }
            peaks[currentPeakIndex] = max(peaks[currentPeakIndex], peakValue)

            framesInCurrentPoint += 1
            if framesInCurrentPoint >= samplesPerPoint {
                framesInCurrentPoint = 0
                currentPeakIndex += 1
            }
            sampleIndex += 1
        }
    }

    static func samplesPerPoint(sampleRate: Double) -> Int {
        let resolvedSampleRate = sampleRate.isFinite && sampleRate > 0
            ? sampleRate
            : Double(WaveformPeaks.sampleRate)
        return max(1, Int((resolvedSampleRate / Double(WaveformPeaks.pointsPerSecond)).rounded()))
    }

    private static func sampleRate(for sampleBuffer: CMSampleBuffer) -> Double {
        guard
            let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
            let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)
        else {
            return Double(WaveformPeaks.sampleRate)
        }
        return streamDescription.pointee.mSampleRate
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
