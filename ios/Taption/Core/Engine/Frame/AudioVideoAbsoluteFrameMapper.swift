@preconcurrency import AVFoundation
import CoreMedia
import Foundation

/// Records where the whole-source presentation scan actually ran.
///
/// The scan's executor *is* the 667 defect: `resolve` is `nonisolated async`,
/// this module compiles with `SWIFT_APPROACHABLE_CONCURRENCY = YES`
/// (`nonisolated(nonsending)` defaults), and every production caller is a
/// default-`MainActor` enum — so the scan silently inherited the main actor and
/// blocked it for 12.1 s on a 29-minute Photos source. Isolation inference is
/// invisible at the call site, so it is asserted from a test instead of assumed.
///
/// Cost is one lock pair per media load (the scan runs once per `resolve`), not
/// per sample buffer, per frame or per render.
nonisolated final class AudioVideoPresentationScanExecutorRecorder: @unchecked Sendable {
    nonisolated struct Observation: Equatable, Sendable {
        var lastScanRanOnMainThread: Bool?
        var scanCount = 0
    }

    static let shared = AudioVideoPresentationScanExecutorRecorder()

    private let lock = NSLock()
    private var current = Observation()

    func record(isMainThread: Bool) {
        lock.lock()
        current.lastScanRanOnMainThread = isMainThread
        current.scanCount += 1
        lock.unlock()
    }

    func reset() {
        lock.lock()
        current = Observation()
        lock.unlock()
    }

    var observation: Observation {
        lock.lock()
        defer { lock.unlock() }
        return current
    }
}

/// Carries structured-concurrency cancellation across the dispatch hop that
/// takes the presentation scan off the caller's actor. `Task.isCancelled` reads
/// `false` on a plain dispatch queue, so without this a cancelled waveform load
/// would keep scanning the whole source.
nonisolated final class PresentationScanCancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

/// Maps the actual decoded audio presentation range onto the video's absolute
/// frame domain. Waveform peaks and VAD ranges must use this same transform so
/// they cannot drift apart or finish before the final video frame.
nonisolated struct AudioVideoAbsoluteFrameMapper: Equatable, Sendable {
    /// Every waveform/VAD cache payload is the output of `normalizing`, so the
    /// payload's meaning changes whenever this transform does. `v2` entries were
    /// written while an unresolvable frame rate was silently replaced by 30 fps:
    /// their peak arrays carry a zero-padded synthetic tail and their speech
    /// edges are floored/ceiled onto a grid the source never declared. Restoring
    /// one reintroduces exactly the defect the fail-closed branch removes, so
    /// `v3` retires them and those sources decode once more.
    ///
    /// Scope is deliberately limited to the caches that store normalized output
    /// (peak disk cache, speech-region disk/memory, combined disk/memory, and
    /// the project-bundled VAD asset that is a copy of a combined entry). The
    /// project-bundled peak assets, timeline frame sidecars and the FCPXML asset
    /// manifest carry their own schemas and are intentionally left valid.
    static let cacheSchemaComponent = "absolute_video_frame_v3"

    let sourceStart: TimeInterval
    let sourceEnd: TimeInterval
    let totalVideoFrames: Int64
    let framesPerSecond: Double
    /// A-1 fail-closed: `false` when the source declared no usable frame rate.
    ///
    /// The mapper's inputs are raw `FrameTimeQuantizer.seconds(from:)` readings —
    /// a validated `CMTimeGetSeconds`, not a quantizer. Landing them on a
    /// substituted 30 fps grid silently misplaces every 60 fps and NTSC edge and
    /// contradicts `SourceDurationQuantization`, which keeps the exact source
    /// seconds in the same situation. With no grid, every frame-domain
    /// projection here becomes an identity on the source seconds instead.
    let isFrameGridResolved: Bool

    init(
        sourceStart: TimeInterval,
        sourceEnd: TimeInterval,
        totalVideoFrames: Int64,
        framesPerSecond: Double
    ) {
        self.init(
            sourceStart: sourceStart,
            sourceEnd: sourceEnd,
            totalVideoFrames: totalVideoFrames,
            resolvedFramesPerSecond: framesPerSecond.isFinite && framesPerSecond > 0
                ? framesPerSecond
                : nil
        )
    }

    init(
        sourceStart: TimeInterval,
        sourceEnd: TimeInterval,
        totalVideoFrames: Int64,
        resolvedFramesPerSecond: Double?
    ) {
        let gridResolved = resolvedFramesPerSecond != nil
        // Placeholder for the unresolved branch's tolerance arithmetic only. No
        // frame boundary is ever placed with it: every projection consults
        // `isFrameGridResolved` first.
        let workingFPS = resolvedFramesPerSecond ?? FrameTimeQuantizer.defaultFPS
        let resolvedFrameCount = gridResolved ? max(0, totalVideoFrames) : 0
        let fallbackSourceEnd = FrameTimeQuantizer.time(
            for: Int(clamping: resolvedFrameCount),
            fps: workingFPS
        )
        let resolvedSourceStart = sourceStart.isFinite ? sourceStart : 0
        let candidateSourceEnd = sourceEnd.isFinite ? sourceEnd : fallbackSourceEnd

        self.sourceStart = resolvedSourceStart
        self.sourceEnd = candidateSourceEnd > resolvedSourceStart
            ? candidateSourceEnd
            : resolvedSourceStart + max(fallbackSourceEnd, 1 / workingFPS)
        self.totalVideoFrames = resolvedFrameCount
        self.framesPerSecond = workingFPS
        self.isFrameGridResolved = gridResolved
    }

    var sourceDuration: TimeInterval {
        max(0, sourceEnd - sourceStart)
    }

    var videoDuration: TimeInterval {
        guard isFrameGridResolved else { return sourceDuration }
        return FrameTimeQuantizer.time(
            for: Int(clamping: totalVideoFrames),
            fps: framesPerSecond
        )
    }

    func targetFrame(
        forSourceTime sourceTime: TimeInterval,
        rounding: FrameRoundingMode = .nearest
    ) -> Int64 {
        guard isFrameGridResolved, totalVideoFrames > 0 else { return 0 }
        let finiteSourceTime = sourceTime.isFinite ? sourceTime : sourceStart
        return Int64(
            FrameTimeQuantizer.clampedFrame(
                FrameTimeQuantizer.frame(
                    for: max(0, finiteSourceTime),
                    fps: framesPerSecond,
                    mode: rounding
                ),
                totalFrames: Int(clamping: totalVideoFrames)
            )
        )
    }

    func targetTime(
        forSourceTime sourceTime: TimeInterval,
        rounding: FrameRoundingMode = .nearest
    ) -> TimeInterval {
        guard isFrameGridResolved else {
            // No grid: the source instant is authoritative and stays exact.
            let finiteSourceTime = sourceTime.isFinite ? sourceTime : sourceStart
            return max(0, finiteSourceTime)
        }
        return FrameTimeQuantizer.time(
            for: Int(
                targetFrame(
                    forSourceTime: sourceTime,
                    rounding: rounding
                )
            ),
            fps: framesPerSecond
        )
    }

    func normalizing(
        _ result: WaveformPeakResult,
        pointsPerSecond: Int? = nil
    ) -> WaveformPeakResult {
        guard isFrameGridResolved else {
            // No grid to land on: resampling the peaks here would describe a
            // rate the source never declared, and zero-pad a synthetic tail.
            return WaveformPeakResult(
                waveform: result.waveform,
                duration: result.duration
            )
        }
        let targetDuration = videoDuration
        guard targetDuration > 0 else {
            return WaveformPeakResult(waveform: result.waveform, duration: result.duration)
        }
        guard !result.waveform.isEmpty, result.duration.isFinite, result.duration > 0 else {
            return WaveformPeakResult(waveform: result.waveform, duration: targetDuration)
        }

        let input = result.waveform
        let inputDuration = result.duration
        let resolvedPointsPerSecond = pointsPerSecond.map {
            Double(max(1, $0))
        } ?? (Double(input.count) / inputDuration)
        let rawTargetCount = targetDuration * resolvedPointsPerSecond
        let targetCountEpsilon = max(
            0.000_000_001,
            abs(rawTargetCount) * 0.000_000_000_001
        )
        let targetCount = max(
            1,
            Int((rawTargetCount - targetCountEpsilon).rounded(.up))
        )
        let durationTolerance = FrameTimeQuantizer.time(
            for: 1,
            fps: framesPerSecond
        ) / 1_000
        if targetCount == input.count,
           abs(targetDuration - inputDuration) <= durationTolerance {
            return WaveformPeakResult(waveform: input, duration: targetDuration)
        }

        var output = Array(repeating: Float(0), count: targetCount)
        let copyCount = min(input.count, output.count)
        if copyCount > 0 {
            output.replaceSubrange(0..<copyCount, with: input.prefix(copyCount))
        }

        return WaveformPeakResult(waveform: output, duration: targetDuration)
    }

    func normalizing(
        _ result: AudioSpeechRegionExtractionResult
    ) -> AudioSpeechRegionExtractionResult {
        guard isFrameGridResolved else {
            // No grid: keep the detector's own edges rather than flooring and
            // ceiling them onto a substituted rate. Ordering/merging is still
            // applied so the postcondition callers rely on holds.
            return AudioSpeechRegionExtractionResult(
                speechRanges: merge(result.speechRanges),
                duration: result.duration,
                detectorLabel: result.detectorLabel,
                detectorSource: result.detectorSource,
                provenance: result.provenance,
                failureDescription: result.failureDescription
            )
        }
        let mappedRanges = result.speechRanges.compactMap { range -> WaveformSpeechRange? in
            let start = targetTime(forSourceTime: range.start, rounding: .floor)
            let end = targetTime(forSourceTime: range.end, rounding: .ceil)
            guard end > start else { return nil }
            return WaveformSpeechRange(
                start: max(0, min(videoDuration, start)),
                end: max(0, min(videoDuration, end))
            )
        }

        return AudioSpeechRegionExtractionResult(
            speechRanges: merge(mappedRanges),
            duration: videoDuration,
            detectorLabel: result.detectorLabel,
            detectorSource: result.detectorSource,
            provenance: result.provenance,
            failureDescription: result.failureDescription
        )
    }

    func normalizing(
        _ result: AudioWaveformSpeechExtractionResult,
        waveformPointsPerSecond: Int? = nil
    ) -> AudioWaveformSpeechExtractionResult {
        AudioWaveformSpeechExtractionResult(
            waveform: normalizing(
                result.waveform,
                pointsPerSecond: waveformPointsPerSecond
            ),
            speech: normalizing(result.speech)
        )
    }

    static func resolve(
        for asset: AVAsset,
        audioTrack: AVAssetTrack,
        durationHint: TimeInterval,
        framesPerSecondHint: Double? = nil
    ) async -> AudioVideoAbsoluteFrameMapper {
        let assetDuration = (try? await asset.load(.duration))
            .map { FrameTimeQuantizer.seconds(from: $0) }
            ?? 0
        let targetDuration = durationHint.isFinite && durationHint > 0
            ? durationHint
            : max(0, assetDuration)
        let framesPerSecond = await resolvedFrameRate(
            for: asset,
            hint: framesPerSecondHint
        )
        let totalFrames: Int64
        if let framesPerSecond, targetDuration > 0 {
            totalFrames = Int64(
                max(
                    1,
                    FrameTimeQuantizer.frameCount(
                        duration: targetDuration,
                        fps: framesPerSecond
                    )
                )
            )
        } else {
            totalFrames = 0
        }

        let trackTimeRange = try? await audioTrack.load(.timeRange)
        let fallbackStart = trackTimeRange.map {
            FrameTimeQuantizer.seconds(from: $0.start)
        } ?? 0
        let fallbackEnd = trackTimeRange.map {
            FrameTimeQuantizer.seconds(from: $0.end)
        } ?? targetDuration
        let observedRange = await observedPresentationRangeOffCallerExecutor(
            asset: asset,
            track: audioTrack
        )

        return AudioVideoAbsoluteFrameMapper(
            sourceStart: observedRange?.start ?? fallbackStart,
            sourceEnd: observedRange?.end ?? fallbackEnd,
            totalVideoFrames: totalFrames,
            resolvedFramesPerSecond: framesPerSecond
        )
    }

    /// A-1 fail-closed: `nil` rather than a substituted default. An audio-only
    /// source, or a video track whose `minFrameDuration` and `nominalFrameRate`
    /// are both unusable, genuinely has no frame grid — reporting 30 fps there
    /// invents boundaries the media never had.
    private static func resolvedFrameRate(
        for asset: AVAsset,
        hint: Double?
    ) async -> Double? {
        if let hint, hint.isFinite, hint > 0 {
            return hint
        }
        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first else {
            return nil
        }
        if let minimumFrameDuration = try? await videoTrack.load(.minFrameDuration),
           minimumFrameDuration.isValid,
           FrameTimeQuantizer.seconds(from: minimumFrameDuration) > 0 {
            let resolved = FrameTimeQuantizer.framesPerSecond(
                forFrameDuration: minimumFrameDuration,
                fallback: 0
            )
            if resolved.isFinite, resolved > 0 {
                return resolved
            }
        }
        if let nominalFrameRate = try? await videoTrack.load(.nominalFrameRate) {
            let resolved = Double(nominalFrameRate)
            if resolved.isFinite, resolved > 0 {
                return resolved
            }
        }
        return nil
    }

    /// Runs the whole-source scan on a real background executor, whatever the
    /// caller's isolation is.
    ///
    /// `resolve` is `nonisolated async` and this module compiles with
    /// `SWIFT_APPROACHABLE_CONCURRENCY = YES` (`NonisolatedNonsendingByDefault`),
    /// so `resolve` *inherits* its caller's actor. Every production caller —
    /// `AudioWaveformExtractor.load`, `AudioWaveformSpeechExtractor.load`,
    /// `AudioSpeechRegionExtractor.detectSpeechRanges` — is a member of a
    /// default-`MainActor` enum, so this synchronous whole-file `AVAssetReader`
    /// scan ran on the main thread: build 667 measured one contiguous 12.1 s
    /// main-actor block inside a single 24.7 s waveform extraction, which is the
    /// "frozen for the first tens of seconds" the owner reported.
    ///
    /// An explicit dispatch is used rather than relying on any isolation
    /// annotation, so the placement cannot silently regress when a caller's
    /// isolation changes, and so the QoS stays `.userInitiated` instead of
    /// inheriting the loader's `.utility` (which schedules on efficiency cores
    /// and would trade a freeze for a slower cold load).
    ///
    /// Correctness is unchanged: same function, same asset, same track, same
    /// order. Only the executor differs. Task cancellation is forwarded through
    /// an explicit flag because `Task.isCancelled` reads false on a plain
    /// dispatch queue, which would otherwise make a cancelled load scan the
    /// whole source anyway.
    private static func observedPresentationRangeOffCallerExecutor(
        asset: AVAsset,
        track: AVAssetTrack
    ) async -> (start: TimeInterval, end: TimeInterval)? {
        let cancellation = PresentationScanCancellationFlag()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(
                        returning: observedPresentationRange(
                            asset: asset,
                            track: track,
                            isCancelled: { cancellation.isCancelled }
                        )
                    )
                }
            }
        } onCancel: {
            cancellation.cancel()
        }
    }

    private static func observedPresentationRange(
        asset: AVAsset,
        track: AVAssetTrack,
        isCancelled: @escaping () -> Bool = { Task.isCancelled }
    ) -> (start: TimeInterval, end: TimeInterval)? {
        AudioVideoPresentationScanExecutorRecorder.shared.record(
            isMainThread: Thread.isMainThread
        )
        guard let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        guard reader.startReading() else { return nil }

        var firstPresentationTime: TimeInterval?
        var lastPresentationEnd: TimeInterval?

        while reader.status == .reading,
              !isCancelled(),
              let sampleBuffer = output.copyNextSampleBuffer() {
            autoreleasepool {
                let presentationTime = FrameTimeQuantizer.seconds(
                    from: CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                )
                guard presentationTime.isFinite else { return }
                let sampleDuration = resolvedDuration(of: sampleBuffer)
                let presentationEnd = presentationTime + max(0, sampleDuration)
                if firstPresentationTime == nil {
                    firstPresentationTime = presentationTime
                }
                lastPresentationEnd = max(
                    lastPresentationEnd ?? presentationEnd,
                    presentationEnd
                )
            }
        }

        if isCancelled() {
            reader.cancelReading()
            return nil
        }
        guard let start = firstPresentationTime,
              let end = lastPresentationEnd,
              end > start else {
            return nil
        }
        return (start, end)
    }

    private static func resolvedDuration(of sampleBuffer: CMSampleBuffer) -> TimeInterval {
        let bufferDuration = FrameTimeQuantizer.seconds(
            from: CMSampleBufferGetDuration(sampleBuffer)
        )
        if bufferDuration.isFinite, bufferDuration > 0 {
            return bufferDuration
        }
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(
                formatDescription
              ) else {
            return 0
        }
        let sampleRate = streamDescription.pointee.mSampleRate
        guard sampleRate.isFinite, sampleRate > 0 else { return 0 }
        return Double(CMSampleBufferGetNumSamples(sampleBuffer)) / sampleRate
    }

    private func merge(_ ranges: [WaveformSpeechRange]) -> [WaveformSpeechRange] {
        let sorted = ranges
            .filter { $0.end > $0.start }
            .sorted {
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.end < $1.end
            }
        guard var current = sorted.first else { return [] }
        var merged: [WaveformSpeechRange] = []
        merged.reserveCapacity(sorted.count)

        for range in sorted.dropFirst() {
            if range.start <= current.end {
                current = WaveformSpeechRange(
                    start: current.start,
                    end: max(current.end, range.end)
                )
            } else {
                merged.append(current)
                current = range
            }
        }
        merged.append(current)
        return merged
    }
}
