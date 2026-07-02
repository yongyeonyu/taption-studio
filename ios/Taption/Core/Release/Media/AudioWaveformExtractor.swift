@preconcurrency import AVFoundation
import Foundation

enum AudioWaveformExtractor {
    struct ExtractionPolicy: Equatable, Sendable {
        let pointsPerSecond: Int
        let frameStride: Int
    }

    private static let progressPublishInterval: TimeInterval = 0.35

    static func load(
        from url: URL,
        progressHandler: (@Sendable (WaveformPeakResult) -> Void)? = nil
    ) async -> WaveformPeakResult {
        let asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        return await load(from: asset, progressHandler: progressHandler)
    }

    static func load(
        from asset: AVAsset,
        progressHandler: (@Sendable (WaveformPeakResult) -> Void)? = nil
    ) async -> WaveformPeakResult {
        do {
            let extractionPolicy = currentExtractionPolicy()
            let duration = max(try await asset.load(.duration).seconds, 0)
            let audioTracks = try await asset.loadTracks(withMediaType: .audio)
            guard let track = audioTracks.first, duration > 0 else {
                return WaveformPeakResult(waveform: [], duration: duration)
            }
            return try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let result = try readPeaks(
                            from: asset,
                            track: track,
                            duration: duration,
                            extractionPolicy: extractionPolicy,
                            progressHandler: progressHandler
                        )
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } catch {
            return WaveformPeakResult(waveform: [], duration: 0)
        }
    }

    private static func readPeaks(
        from asset: AVAsset,
        track: AVAssetTrack,
        duration: TimeInterval,
        extractionPolicy: ExtractionPolicy,
        progressHandler: (@Sendable (WaveformPeakResult) -> Void)?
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

        let points = max(1, Int(duration * Double(extractionPolicy.pointsPerSecond)))
        var peaks = Array(repeating: Float(0), count: points)
        var sampleIndex = 0
        var lastProgressPublishUptime: TimeInterval?

        while reader.status == .reading, !Task.isCancelled, let sampleBuffer = output.copyNextSampleBuffer() {
            autoreleasepool {
                appendPeaks(
                    from: sampleBuffer,
                    into: &peaks,
                    sampleIndex: &sampleIndex,
                    extractionPolicy: extractionPolicy
                )
            }
            publishProgressIfNeeded(
                peaks: peaks,
                duration: duration,
                sampleIndex: sampleIndex,
                lastProgressPublishUptime: &lastProgressPublishUptime,
                progressHandler: progressHandler
            )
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

    private static func publishProgressIfNeeded(
        peaks: [Float],
        duration: TimeInterval,
        sampleIndex: Int,
        lastProgressPublishUptime: inout TimeInterval?,
        progressHandler: (@Sendable (WaveformPeakResult) -> Void)?
    ) {
        guard let progressHandler, sampleIndex > 0 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let lastProgressPublishUptime,
           now - lastProgressPublishUptime < progressPublishInterval {
            return
        }
        lastProgressPublishUptime = now
        progressHandler(WaveformPeakResult(waveform: peaks, duration: duration))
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
        extractionPolicy: ExtractionPolicy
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
        let resolvedSamplesPerPoint = Self.samplesPerPoint(
            sampleRate: sampleRate(for: sampleBuffer),
            pointsPerSecond: extractionPolicy.pointsPerSecond
        )

        rawPointer.withMemoryRebound(to: Int16.self, capacity: totalLength / MemoryLayout<Int16>.size) { samples in
            let bufferPointer = UnsafeBufferPointer(start: samples, count: totalLength / MemoryLayout<Int16>.size)
            appendLinearPCMSamples(
                bufferPointer,
                channelCount: channelCount,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: resolvedSamplesPerPoint,
                frameStride: extractionPolicy.frameStride
            )
        }
    }

    static func appendLinearPCMSamples(
        _ samples: UnsafeBufferPointer<Int16>,
        channelCount: Int,
        into peaks: inout [Float],
        sampleIndex: inout Int,
        samplesPerPoint: Int,
        frameStride: Int = 1
    ) {
        let resolvedChannelCount = max(1, channelCount)
        let frameCount = samples.count / resolvedChannelCount
        guard frameCount > 0 else { return }
        let resolvedFrameStride = max(1, frameStride)

        var currentPeakIndex = sampleIndex / samplesPerPoint
        var framesInCurrentPoint = sampleIndex % samplesPerPoint

        var frameIndex = 0
        while frameIndex < frameCount {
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

            framesInCurrentPoint += resolvedFrameStride
            if framesInCurrentPoint >= samplesPerPoint {
                framesInCurrentPoint %= samplesPerPoint
                currentPeakIndex += 1
            }
            sampleIndex += resolvedFrameStride
            frameIndex += resolvedFrameStride
        }
    }

    static func samplesPerPoint(
        sampleRate: Double,
        pointsPerSecond: Int = WaveformPeaks.pointsPerSecond
    ) -> Int {
        let resolvedSampleRate = sampleRate.isFinite && sampleRate > 0
            ? sampleRate
            : Double(WaveformPeaks.sampleRate)
        let resolvedPointsPerSecond = max(1, pointsPerSecond)
        return max(1, Int((resolvedSampleRate / Double(resolvedPointsPerSecond)).rounded()))
    }

    static func currentExtractionPolicy() -> ExtractionPolicy {
        currentExtractionPolicy(profile: DeviceResourceManager.currentProfile())
    }

    nonisolated static func currentExtractionPolicy(
        profile: DeviceResourceProfile
    ) -> ExtractionPolicy {
        ExtractionPolicy(
            pointsPerSecond: max(24, profile.waveformExtractionPointsPerSecond),
            frameStride: max(1, profile.waveformExtractionFrameStride)
        )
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
