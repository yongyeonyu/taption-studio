@preconcurrency import AVFoundation
import Accelerate
import Foundation

nonisolated enum WaveformParallelDecodeResponsivenessPolicy {
    static let reservedInteractiveCoreCount = 2
    static let maximumWorkerCount = 8
    static let minimumParallelDuration: TimeInterval = 20
    static let minimumChunkDuration: TimeInterval = 10
    // Probe every decoded buffer. Touch ownership can begin between any two
    // buffers, so a stride larger than one lets background decode run past the
    // 4.167 ms input-work budget before it notices the interaction gate.
    static let interactionProbeBufferStride = 1
    static let cooperativeYieldBufferStride = 8
    static let cooperativeYieldSeconds: TimeInterval = 0.001

    static func workerCount(
        duration: TimeInterval,
        activeProcessorCount: Int,
        adaptiveWorkerCount: Int
    ) -> Int {
        guard duration >= minimumParallelDuration else { return 1 }
        let availableWorkers = max(
            1,
            activeProcessorCount - reservedInteractiveCoreCount
        )
        let durationBound = max(1, Int(duration / minimumChunkDuration))
        return max(
            1,
            min(
                max(1, adaptiveWorkerCount),
                min(availableWorkers, min(durationBound, maximumWorkerCount))
            )
        )
    }

    /// Cold-decode QoS boost (`AISS_WAVEFORM_DECODE_QOS_BOOST=0` restores the
    /// old `.utility` mapping). Default on. `.utility` threads are scheduled on
    /// efficiency cores on Apple silicon, which made the one-time full-source
    /// decode of a long clip crawl even while the editor was idle. The combined
    /// waveform+VAD extractor already decodes at `.userInitiated`; this aligns
    /// the plain waveform cold decode with it. Interaction protection is
    /// unchanged: the governor's worker budget still reserves interactive
    /// cores, and every decode loop still pauses through
    /// `BackgroundAnalysisInteractionGate` while the user interacts.
    static let isColdDecodeQoSBoostEnabled: Bool = {
        guard let raw = getenv("AISS_WAVEFORM_DECODE_QOS_BOOST") else { return true }
        switch String(cString: raw).lowercased() {
        case "0", "false", "no", "off":
            return false
        default:
            return true
        }
    }()

    static func queueQoS(
        for taskPriority: TaskPriority,
        coldDecodeBoostEnabled: Bool = isColdDecodeQoSBoostEnabled
    ) -> DispatchQoS.QoSClass {
        if taskPriority == .background { return .background }
        return coldDecodeBoostEnabled ? .userInitiated : .utility
    }

    static func queueQoSLabel(
        for taskPriority: TaskPriority,
        coldDecodeBoostEnabled: Bool = isColdDecodeQoSBoostEnabled
    ) -> String {
        if taskPriority == .background { return "background" }
        return coldDecodeBoostEnabled ? "user_initiated" : "utility"
    }
}

/// Contract 13/14: the extracted waveform must be exactly as long as the video,
/// on the same integer frame grid the timeline uses for `totalFrames`.
///
/// `FrameTimeQuantizer.seconds(from:)` is a *validated CMTime extraction*, not a
/// quantizer — it is `CMTimeGetSeconds` plus finiteness guards and takes no FPS —
/// so an asset duration read through it is a real-valued second count. Snapping
/// it to the frame grid here makes the peak grid, the parallel chunk boundaries
/// and the returned duration all describe exactly `frameCount` frames, which in
/// turn turns `AudioVideoAbsoluteFrameMapper.normalizing` into an identity
/// instead of a trailing truncate/zero-pad.
///
/// Fail-closed on a missing rate: with no source FPS there is no frame grid to
/// land on, so the exact unquantized duration is preserved and the skip is
/// recorded. Substituting a default rate (30) would silently misalign 60 fps and
/// NTSC sources, which is worse than staying unquantized.
nonisolated enum SourceDurationQuantization {
    struct Resolution: Equatable, Sendable {
        let duration: TimeInterval
        let rawDuration: TimeInterval
        let frameCount: Int
        let isFrameAligned: Bool

        var deltaSeconds: TimeInterval {
            duration - rawDuration
        }
    }

    /// Pure resolution, no logging — the unit under test.
    static func frameAlignedDuration(
        rawDuration: TimeInterval,
        framesPerSecondHint: Double?
    ) -> Resolution {
        let normalizedRawDuration = rawDuration.isFinite ? max(0, rawDuration) : 0
        guard let fps = framesPerSecondHint,
              fps.isFinite,
              fps > 0,
              normalizedRawDuration > 0 else {
            return Resolution(
                duration: normalizedRawDuration,
                rawDuration: normalizedRawDuration,
                frameCount: 0,
                isFrameAligned: false
            )
        }
        // Same rounding the timeline uses for `videoState.totalFrames`
        // (`FrameClockSync.frameCount` == nearest), so the snapped length and
        // `totalFrames` can never disagree by a frame.
        let frameCount = FrameClockSync.frameCount(
            duration: normalizedRawDuration,
            fps: fps
        )
        let snapped = FrameClockSync.time(for: frameCount, fps: fps)
        guard frameCount > 0, snapped.isFinite, snapped > 0 else {
            return Resolution(
                duration: normalizedRawDuration,
                rawDuration: normalizedRawDuration,
                frameCount: max(0, frameCount),
                isFrameAligned: false
            )
        }
        return Resolution(
            duration: snapped,
            rawDuration: normalizedRawDuration,
            frameCount: frameCount,
            isFrameAligned: true
        )
    }

    /// Resolution plus the one-per-extraction diagnostic. Only the fail-closed
    /// (unquantized) outcome is logged, so a healthy load adds no log traffic.
    static func resolve(
        rawDuration: TimeInterval,
        framesPerSecondHint: Double?,
        reason: String
    ) -> Resolution {
        let resolution = frameAlignedDuration(
            rawDuration: rawDuration,
            framesPerSecondHint: framesPerSecondHint
        )
        if !resolution.isFrameAligned, resolution.rawDuration > 0 {
            AutomationLogger.shared.log(
                "waveform_duration_quantization_skipped",
                fields: [
                    "reason": .string(reason),
                    "raw_duration": .double(resolution.rawDuration),
                    "fps_hint": .double(framesPerSecondHint ?? 0),
                    "has_fps_hint": .bool(framesPerSecondHint != nil),
                    "status": .string("fail_closed_unquantized")
                ]
            )
        }
        return resolution
    }
}

enum AudioWaveformExtractor {
    struct ExtractionPolicy: Equatable, Sendable {
        let pointsPerSecond: Int
        let frameStride: Int
    }

    struct PriorityFrameWindow: Equatable, Sendable {
        let startFrame: Int
        let endFrame: Int
        let framesPerSecond: Double

        var timeRange: CMTimeRange {
            CMTimeRange(
                start: FrameClockSync.cmTime(
                    for: startFrame,
                    fps: framesPerSecond
                ),
                end: FrameClockSync.cmTime(
                    for: endFrame,
                    fps: framesPerSecond
                )
            )
        }
    }

    static func priorityFrameWindow(
        centerFrame: Int,
        totalFrames: Int,
        framesPerSecond: Double,
        windowFrameCount: Int
    ) -> PriorityFrameWindow? {
        let resolvedTotalFrames = max(0, totalFrames)
        guard resolvedTotalFrames > 0 else { return nil }
        let resolvedWindowFrameCount = min(
            resolvedTotalFrames,
            max(1, windowFrameCount)
        )
        let resolvedCenterFrame = FrameClockSync.clampedFrame(
            centerFrame,
            totalFrames: resolvedTotalFrames
        )
        var startFrame = max(
            0,
            resolvedCenterFrame - (resolvedWindowFrameCount / 2)
        )
        var endFrame = min(
            resolvedTotalFrames,
            startFrame + resolvedWindowFrameCount
        )
        if endFrame - startFrame < resolvedWindowFrameCount {
            startFrame = max(0, endFrame - resolvedWindowFrameCount)
        }
        endFrame = min(resolvedTotalFrames, startFrame + resolvedWindowFrameCount)
        guard endFrame > startFrame else { return nil }
        return PriorityFrameWindow(
            startFrame: startFrame,
            endFrame: endFrame,
            framesPerSecond: FrameClockSync.normalizeFPS(framesPerSecond)
        )
    }

    static func load(
        from url: URL,
        framesPerSecondHint: Double? = nil,
        extractionPolicyOverride: ExtractionPolicy? = nil,
        priorityFrameWindow: PriorityFrameWindow? = nil,
        progressHandler: (@Sendable (WaveformPeakResult) -> Void)? = nil,
        progressFractionHandler: (@Sendable (Double) -> Void)? = nil
    ) async -> WaveformPeakResult {
        let asset = CameraProxyVideoAsset.make(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        return await load(
            from: asset,
            framesPerSecondHint: framesPerSecondHint,
            extractionPolicyOverride: extractionPolicyOverride,
            priorityFrameWindow: priorityFrameWindow,
            progressHandler: progressHandler,
            progressFractionHandler: progressFractionHandler
        )
    }

    static func load(
        from asset: AVAsset,
        framesPerSecondHint: Double? = nil,
        extractionPolicyOverride: ExtractionPolicy? = nil,
        priorityFrameWindow: PriorityFrameWindow? = nil,
        progressHandler: (@Sendable (WaveformPeakResult) -> Void)? = nil,
        progressFractionHandler: (@Sendable (Double) -> Void)? = nil
    ) async -> WaveformPeakResult {
        // 666 measurement only. The owner reported the screen "actually freezing"
        // for tens of seconds on project open while every existing waveform
        // timing field reported sub-millisecond main-actor cost. Nothing here
        // changes what is decoded or produced; these two probes report whether
        // the main actor could run anything at all during the load, and during
        // the frame-mapper resolve specifically, so the next physical-device log
        // can attribute the freeze instead of leaving it unexplained.
        let loadProbe = MainActorAvailabilityProbe()
        loadProbe.arm()
        defer {
            AutomationLogger.shared.log(
                "waveform_source_extraction_main_actor_probe",
                fields: MainActorAvailabilityProbe.summaryFields(
                    loadProbe.disarm(),
                    prefix: "extraction"
                ).merging(["status": .string("ok")]) { current, _ in current }
            )
        }
        do {
            let extractionPolicy = extractionPolicyOverride ?? currentExtractionPolicy()
            let quantization = SourceDurationQuantization.resolve(
                rawDuration: FrameTimeQuantizer.seconds(
                    from: try await asset.load(.duration)
                ),
                framesPerSecondHint: framesPerSecondHint,
                reason: "waveform"
            )
            let duration = quantization.duration
            let audioTracks = try await asset.loadTracks(withMediaType: .audio)
            guard let track = audioTracks.first, duration > 0 else {
                return WaveformPeakResult(waveform: [], duration: duration)
            }
            let timelineMapper = await resolveTimelineMapperWithMainActorProbe(
                asset: asset,
                track: track,
                duration: duration,
                framesPerSecondHint: framesPerSecondHint
            )
            let normalizedProgressHandler: (@Sendable (WaveformPeakResult) -> Void)? =
                progressHandler.map { handler in
                    { waveform in
                        handler(
                            timelineMapper.normalizing(
                                waveform,
                                pointsPerSecond: extractionPolicy.pointsPerSecond
                            )
                        )
                    }
                }
            let resourceBudget = AdaptiveResourceGovernor.shared.currentBudget
            let backgroundDecodeWorkerLimit = max(
                1,
                resourceBudget.analysisWorkerCount
            )
            let backgroundDecodeQoS =
                WaveformParallelDecodeResponsivenessPolicy.queueQoS(
                    for: resourceBudget.analysisTaskPriority
                )
            let result = try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: backgroundDecodeQoS).async {
                    do {
                        let result = try readPeaks(
                            from: asset,
                            tracks: audioTracks,
                            duration: duration,
                            extractionPolicy: extractionPolicy,
                            priorityFrameWindow: priorityFrameWindow,
                            progressHandler: normalizedProgressHandler,
                            progressFractionHandler: progressFractionHandler,
                            maximumParallelWorkerCount: backgroundDecodeWorkerLimit
                        )
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
            return timelineMapper.normalizing(
                result,
                pointsPerSecond: extractionPolicy.pointsPerSecond
            )
        } catch {
            return WaveformPeakResult(waveform: [], duration: 0)
        }
    }

    /// Measurement-only wrapper around the frame-mapper resolve. The resolve
    /// itself is unchanged, so the returned mapper — and therefore every peak
    /// position it normalizes — is bit-identical to the unwrapped call.
    ///
    /// `AudioVideoAbsoluteFrameMapper.resolve` is a `nonisolated async` member of
    /// a `nonisolated` struct, and it calls a fully synchronous
    /// `observedPresentationRange` that reads *every* audio sample buffer of the
    /// source through an `AVAssetReader`. Whether that whole-file scan runs on
    /// the main thread depends on whether a `nonisolated async` callee inherits
    /// this main-actor-isolated caller, which the row proves per run
    /// (`inherited_executor_is_main_thread`) instead of assuming.
    private static func resolveTimelineMapperWithMainActorProbe(
        asset: AVAsset,
        track: AVAssetTrack,
        duration: TimeInterval,
        framesPerSecondHint: Double?
    ) async -> AudioVideoAbsoluteFrameMapper {
        let probe = MainActorAvailabilityProbe()
        probe.arm()
        let startedAt = ProcessInfo.processInfo.systemUptime
        let inheritedExecutorIsMainThread = await MainActorInheritedExecutorProbe.executorIsMainThread()
        let mapper = await AudioVideoAbsoluteFrameMapper.resolve(
            for: asset,
            audioTrack: track,
            durationHint: duration,
            framesPerSecondHint: framesPerSecondHint
        )
        let elapsedMilliseconds = max(0, (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000)
        var fields = MainActorAvailabilityProbe.summaryFields(
            probe.disarm(),
            prefix: "frame_mapper"
        )
        fields["elapsed_ms"] = .double((elapsedMilliseconds * 100).rounded() / 100)
        fields["duration_sec"] = .double((duration * 100).rounded() / 100)
        fields["inherited_executor_is_main_thread"] = .bool(inheritedExecutorIsMainThread)
        fields["status"] = .string("ok")
        AutomationLogger.shared.log("waveform_source_frame_mapper_resolved", fields: fields)
        return mapper
    }

    private static func readPeaks(
        from asset: AVAsset,
        tracks: [AVAssetTrack],
        duration: TimeInterval,
        extractionPolicy: ExtractionPolicy,
        priorityFrameWindow: PriorityFrameWindow?,
        progressHandler: (@Sendable (WaveformPeakResult) -> Void)?,
        progressFractionHandler: (@Sendable (Double) -> Void)?,
        maximumParallelWorkerCount: Int
    ) throws -> WaveformPeakResult {
        // Read native PCM timestamps. AVAssetReader sample-rate conversion
        // introduces filter latency that can move a short waveform event by
        // one video frame. Peak density is reduced afterward by the exact
        // rational sample-index mapper, so native decode preserves alignment
        // without retaining native-rate waveform data.
        if let priorityFrameWindow {
            switch try readPeaks(
                from: asset,
                tracks: tracks,
                duration: duration,
                extractionPolicy: extractionPolicy,
                outputSettings: pcmOutputSettings(),
                readerTimeRange: priorityFrameWindow.timeRange,
                progressHandler: nil,
                progressFractionHandler: nil
            ) {
            case .completed(let priorityResult), .failed(let priorityResult):
                guard !Task.isCancelled else {
                    return WaveformPeakResult(waveform: [], duration: duration)
                }
                if !priorityResult.waveform.isEmpty {
                    progressHandler?(priorityResult)
                }
            case .cancelled:
                return WaveformPeakResult(waveform: [], duration: duration)
            }
        }

        // Cold full decode with no progressive/priority consumer: fan the decode
        // across cores. AAC decode is single-threaded per reader and dominates the
        // ~40s cold load on a long clip; N independent readers over disjoint time
        // ranges cut that to ~N×. The result is identical to the serial pass —
        // peaks are PTS-anchored to absolute timeline positions and merged with
        // max(), which is order-independent, so chunk boundaries and overlaps are
        // harmless.
        if progressHandler == nil {
            let chunkCount = parallelDecodeChunkCount(
                duration: duration,
                maximumWorkerCount: maximumParallelWorkerCount
            )
            if chunkCount > 1,
               let parallel = readPeaksParallel(
                   from: asset,
                   tracks: tracks,
                   duration: duration,
                   extractionPolicy: extractionPolicy,
                   chunkCount: chunkCount,
                   progressFractionHandler: progressFractionHandler
               ) {
                switch parallel {
                case .completed(let result):
                    return result
                case .cancelled:
                    return WaveformPeakResult(waveform: [], duration: duration)
                case .failed(let partial):
                    return partial
                }
            }
        }
        switch try readPeaks(
            from: asset,
            tracks: tracks,
            duration: duration,
            extractionPolicy: extractionPolicy,
            outputSettings: pcmOutputSettings(),
            readerTimeRange: nil,
            progressHandler: progressHandler,
            progressFractionHandler: progressFractionHandler
        ) {
        case .completed(let result):
            return result
        case .cancelled:
            return WaveformPeakResult(waveform: [], duration: duration)
        case .failed(let partial):
            return partial
        }
    }

    /// Chunk count for the parallel cold decode. Each chunk carries at least
    /// ~10s of audio (reader setup + merge overhead is not worth splitting finer),
    /// capped by the core count and a small ceiling so we never spin up an
    /// unbounded number of concurrent AVAssetReaders.
    private static func parallelDecodeChunkCount(
        duration: TimeInterval,
        maximumWorkerCount: Int
    ) -> Int {
        guard duration >= 20 else { return 1 }
        if let forced = parallelDecodeChunkCountOverrideForTesting {
            return max(1, forced)
        }
        guard isParallelDecodeEnabled else { return 1 }
        return WaveformParallelDecodeResponsivenessPolicy.workerCount(
            duration: duration,
            activeProcessorCount: ProcessInfo.processInfo.activeProcessorCount,
            adaptiveWorkerCount: maximumWorkerCount
        )
    }

    /// Test-only hook: forces the cold-decode chunk count so the serial pass
    /// (1) and the parallel pass (>1) can be compared for identical output in
    /// one process, independent of the environment kill switch and core count.
    nonisolated(unsafe) static var parallelDecodeChunkCountOverrideForTesting: Int?

    /// A/B kill switch for the parallel cold decode (`AISS_WAVEFORM_PARALLEL_DECODE=0`
    /// forces the serial pass). Default on. Lets a device run compare the
    /// `waveform_loaded elapsed_ms` of serial vs parallel without a rebuild, in
    /// case the platform AAC decoder serializes concurrent readers.
    private static let isParallelDecodeEnabled: Bool = {
        guard let raw = getenv("AISS_WAVEFORM_PARALLEL_DECODE") else { return true }
        switch String(cString: raw).lowercased() {
        case "0", "false", "no", "off":
            return false
        default:
            return true
        }
    }()

    /// Decode the audio in `chunkCount` disjoint time ranges concurrently and
    /// merge with element-wise max(). Returns nil to signal the caller to fall
    /// back to the serial pass (setup failure on any chunk). Cancellation yields
    /// `.cancelled`.
    private static func readPeaksParallel(
        from asset: AVAsset,
        tracks: [AVAssetTrack],
        duration: TimeInterval,
        extractionPolicy: ExtractionPolicy,
        chunkCount: Int,
        progressFractionHandler: (@Sendable (Double) -> Void)?
    ) -> PeakReadOutcome? {
        let points = waveformPointCount(
            duration: duration,
            pointsPerSecond: extractionPolicy.pointsPerSecond
        )
        guard points > 0, chunkCount > 1, duration > 0 else { return nil }
        let chunkSeconds = duration / Double(chunkCount)
        // A small tail overlap guarantees the peak bucket straddling a chunk
        // boundary is fully covered by the earlier chunk; max() merge makes the
        // overlap free.
        let overlapSeconds = 0.05
        let progressAggregator = progressFractionHandler.map {
            WaveformParallelDecodeProgressAggregator(
                totalDuration: duration,
                handler: $0
            )
        }
        // Buffer reuse (owner item "…and I/O throughput"): the pass used to hold
        // one full-length `[Float]` per chunk alive until a single merge at the
        // end, so peak allocation scaled with `chunkCount`. Each worker now
        // borrows a full-length buffer from a pool, merges it into ONE
        // preallocated output as soon as its chunk completes and returns the
        // buffer, so live allocation scales with actual concurrency instead.
        //
        // The peak math is unchanged: element-wise max() is commutative,
        // associative and idempotent, so folding chunk-by-chunk produces the
        // identical array. A returned buffer is never cleared on purpose — its
        // residue is exactly the values already folded into `merged`, and
        // max()-ing them again cannot change `merged`.
        let lock = NSLock()
        var merged = Array(repeating: Float(0), count: points)
        var reusableBuffers: [[Float]] = []
        var mergedChunkCount = 0
        var sawFailure = false
        DispatchQueue.concurrentPerform(iterations: chunkCount) { index in
            if Task.isCancelled { return }
            let startSeconds = Double(index) * chunkSeconds
            let rawEndSeconds = (index == chunkCount - 1)
                ? duration
                : Double(index + 1) * chunkSeconds
            let endSeconds = min(duration, rawEndSeconds + overlapSeconds)
            let range = CMTimeRange(
                start: CMTime(seconds: startSeconds, preferredTimescale: 600),
                duration: CMTime(
                    seconds: max(0, endSeconds - startSeconds),
                    preferredTimescale: 600
                )
            )
            lock.lock()
            var chunkPeaks = reusableBuffers.popLast()
                ?? Array(repeating: Float(0), count: points)
            lock.unlock()
            guard decodeRawChunkPeaks(
                from: asset,
                tracks: tracks,
                points: points,
                extractionPolicy: extractionPolicy,
                readerTimeRange: range,
                progressAggregator: progressAggregator,
                into: &chunkPeaks
            ) else {
                // A failed chunk may have written a partial prefix that was
                // never merged, so its buffer is dropped rather than pooled.
                lock.lock()
                sawFailure = true
                lock.unlock()
                return
            }
            lock.lock()
            for peakIndex in 0..<points where chunkPeaks[peakIndex] > merged[peakIndex] {
                merged[peakIndex] = chunkPeaks[peakIndex]
            }
            mergedChunkCount += 1
            reusableBuffers.append(chunkPeaks)
            lock.unlock()
        }
        if Task.isCancelled { return .cancelled }
        guard !sawFailure, mergedChunkCount > 0 else { return nil }
        return .completed(
            WaveformPeakResult(waveform: WaveformPeaks.normalize(merged), duration: duration)
        )
    }

    /// Decode one time-range chunk into a caller-owned, full-length, RAW
    /// (un-normalized) peaks buffer. Every decoded buffer is PTS-anchored (see
    /// appendPeaks), so the chunk writes to its absolute timeline peak indices
    /// and the rest are left untouched, ready for max() merge. Returns false on
    /// reader setup/decode failure, in which case `peaks` may hold a partial
    /// prefix and must not be merged.
    private static func decodeRawChunkPeaks(
        from asset: AVAsset,
        tracks: [AVAssetTrack],
        points: Int,
        extractionPolicy: ExtractionPolicy,
        readerTimeRange: CMTimeRange,
        progressAggregator: WaveformParallelDecodeProgressAggregator? = nil,
        into peaks: inout [Float]
    ) -> Bool {
        guard peaks.count == points else { return false }
        guard let reader = try? AVAssetReader(asset: asset) else { return false }
        let chunkStartSeconds: Double
        if readerTimeRange.start.isValid,
           readerTimeRange.duration.isValid,
           FrameTimeQuantizer.seconds(from: readerTimeRange.duration) > 0 {
            reader.timeRange = readerTimeRange
            chunkStartSeconds = max(0, FrameTimeQuantizer.seconds(from: readerTimeRange.start))
        } else {
            chunkStartSeconds = 0
        }
        guard let output = audioReaderOutput(
            asset: asset,
            tracks: tracks,
            outputSettings: pcmOutputSettings()
        ) else {
            return false
        }
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return false }
        reader.add(output)
        guard reader.startReading() else { return false }
        var sampleIndex = 0
        var processedBufferCount = 0
        var coveredChunkSeconds: Double = 0
        while reader.status == .reading,
              !Task.isCancelled,
              let sampleBuffer = output.copyNextSampleBuffer() {
            processedBufferCount += 1
            yieldBackgroundWaveformDecodeIfNeeded(
                processedBufferCount: processedBufferCount
            )
            _ = autoreleasepool {
                appendPeaks(
                    from: sampleBuffer,
                    into: &peaks,
                    sampleIndex: &sampleIndex,
                    extractionPolicy: extractionPolicy
                )
            }
            if let progressAggregator {
                let nextCovered = max(
                    coveredChunkSeconds,
                    decodedTimelineEndSeconds(
                        of: sampleBuffer,
                        accumulatedFallback: chunkStartSeconds + coveredChunkSeconds
                    ) - chunkStartSeconds
                )
                if nextCovered > coveredChunkSeconds {
                    progressAggregator.addDecodedSeconds(nextCovered - coveredChunkSeconds)
                    coveredChunkSeconds = nextCovered
                }
            }
        }
        if Task.isCancelled {
            reader.cancelReading()
            return false
        }
        guard reader.status == .completed || reader.status == .reading else { return false }
        return true
    }

    private enum PeakReadOutcome {
        case completed(WaveformPeakResult)
        case cancelled
        /// Reader refused the settings before decode, or failed mid-decode;
        /// carries whatever prefix was decoded (possibly empty).
        case failed(partial: WaveformPeakResult)
    }

    private static func readPeaks(
        from asset: AVAsset,
        tracks: [AVAssetTrack],
        duration: TimeInterval,
        extractionPolicy: ExtractionPolicy,
        outputSettings: [String: Any],
        readerTimeRange: CMTimeRange?,
        progressHandler: (@Sendable (WaveformPeakResult) -> Void)?,
        progressFractionHandler: (@Sendable (Double) -> Void)? = nil
    ) throws -> PeakReadOutcome {
        let reader = try AVAssetReader(asset: asset)
        if let readerTimeRange,
           readerTimeRange.start.isValid,
           readerTimeRange.duration.isValid,
           FrameTimeQuantizer.seconds(from: readerTimeRange.duration) > 0 {
            reader.timeRange = readerTimeRange
        }
        guard let output = audioReaderOutput(
            asset: asset,
            tracks: tracks,
            outputSettings: outputSettings
        ) else {
            return .failed(partial: WaveformPeakResult(waveform: [], duration: duration))
        }
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            return .failed(partial: WaveformPeakResult(waveform: [], duration: duration))
        }

        reader.add(output)
        guard reader.startReading() else {
            return .failed(partial: WaveformPeakResult(waveform: [], duration: duration))
        }

        let points = waveformPointCount(
            duration: duration,
            pointsPerSecond: extractionPolicy.pointsPerSecond
        )
        var peaks = Array(repeating: Float(0), count: points)
        var sampleIndex = 0
        var progressPublishState = WaveformProgressPublishState(
            startUptime: ProcessInfo.processInfo.systemUptime
        )
        var fractionPublishState = WaveformFractionPublishState()
        var coveredSeconds: Double = 0
        var processedBufferCount = 0

        while reader.status == .reading, !Task.isCancelled, let sampleBuffer = output.copyNextSampleBuffer() {
            processedBufferCount += 1
            yieldBackgroundWaveformDecodeIfNeeded(
                processedBufferCount: processedBufferCount
            )
            let samplesPerPoint = autoreleasepool {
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
                totalPeakCount: points,
                completedPeakCount: samplesPerPoint.map { sampleIndex / max(1, $0) } ?? 0,
                sampleIndex: sampleIndex,
                progressPublishState: &progressPublishState,
                progressHandler: progressHandler
            )
            if let progressFractionHandler {
                coveredSeconds = decodedTimelineEndSeconds(
                    of: sampleBuffer,
                    accumulatedFallback: coveredSeconds
                )
                let fraction = WaveformFractionPublishPolicy.displayFraction(
                    coveredSeconds: coveredSeconds,
                    totalDuration: duration
                )
                if WaveformFractionPublishPolicy.shouldPublish(
                    fraction: fraction,
                    now: ProcessInfo.processInfo.systemUptime,
                    state: &fractionPublishState
                ) {
                    progressFractionHandler(fraction)
                }
            }
        }
        if Task.isCancelled {
            reader.cancelReading()
            return .cancelled
        }

        guard reader.status == .completed || reader.status == .reading else {
            return .failed(
                partial: WaveformPeakResult(waveform: WaveformPeaks.normalize(peaks), duration: duration)
            )
        }
        return .completed(WaveformPeakResult(waveform: WaveformPeaks.normalize(peaks), duration: duration))
    }

    private static func yieldBackgroundWaveformDecodeIfNeeded(
        processedBufferCount: Int
    ) {
        if processedBufferCount.isMultiple(
            of: WaveformParallelDecodeResponsivenessPolicy.interactionProbeBufferStride
        ) {
            BackgroundAnalysisInteractionGate.shared
                .pauseBackgroundThreadUntilInteractionEnds()
        }
        if processedBufferCount.isMultiple(
            of: WaveformParallelDecodeResponsivenessPolicy.cooperativeYieldBufferStride
        ) {
            Thread.sleep(
                forTimeInterval:
                    WaveformParallelDecodeResponsivenessPolicy.cooperativeYieldSeconds
            )
        }
    }

    private static func publishProgressIfNeeded(
        peaks: [Float],
        duration: TimeInterval,
        totalPeakCount: Int,
        completedPeakCount: Int,
        sampleIndex: Int,
        progressPublishState: inout WaveformProgressPublishState,
        progressHandler: (@Sendable (WaveformPeakResult) -> Void)?
    ) {
        guard let progressHandler, sampleIndex > 0 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard WaveformProgressPublishPolicy.shouldPublish(
            totalPeakCount: totalPeakCount,
            completedPeakCount: completedPeakCount,
            now: now,
            state: &progressPublishState
        ) else {
            return
        }
        progressHandler(WaveformPeakResult(waveform: peaks, duration: duration))
    }

    /// A multisource composition with a transition or a filler puts every
    /// other clip's audio on a second lane track, so read the mix of all of
    /// them or that clip's range draws flat (same rule as the recognition and
    /// diarization extractors). A plain media file keeps its first track: an
    /// extra track there may be a commentary or spatial-audio stream.
    static func audioReaderOutput(
        asset: AVAsset,
        tracks: [AVAssetTrack],
        outputSettings: [String: Any]
    ) -> AVAssetReaderOutput? {
        guard let track = tracks.first else { return nil }
        if asset is AVComposition, tracks.count > 1 {
            return AVAssetReaderAudioMixOutput(
                audioTracks: tracks,
                audioSettings: outputSettings
            )
        }
        var exceptionMessage: NSString?
        return AISSAssetReaderOutputFactory.trackOutput(
            for: track,
            outputSettings: outputSettings,
            exceptionMessage: &exceptionMessage
        )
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
    ) -> Int? {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return nil }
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

        guard status == noErr, let rawPointer = dataPointer, totalLength >= MemoryLayout<Int16>.size else {
            return nil
        }
        let channelCount = max(1, channelCount(for: sampleBuffer))
        let resolvedSampleRate = sampleRate(for: sampleBuffer)
        let resolvedSamplesPerPoint = Self.samplesPerPoint(
            sampleRate: resolvedSampleRate,
            pointsPerSecond: extractionPolicy.pointsPerSecond
        )
        // AVAssetReader does not guarantee that empty composition ranges are
        // emitted as zero-filled PCM buffers. Advancing only by decoded sample
        // count therefore collapses timeline gaps and makes the waveform finish
        // before the video. Anchor every decoded buffer to its media PTS so the
        // preallocated zero peaks remain in their real timeline positions.
        sampleIndex = timelineSampleIndex(
            presentationTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer),
            sampleRate: resolvedSampleRate,
            fallback: sampleIndex
        )

        rawPointer.withMemoryRebound(to: Int16.self, capacity: totalLength / MemoryLayout<Int16>.size) { samples in
            let bufferPointer = UnsafeBufferPointer(start: samples, count: totalLength / MemoryLayout<Int16>.size)
            appendTimelineMappedLinearPCMSamples(
                bufferPointer,
                channelCount: channelCount,
                into: &peaks,
                sampleIndex: &sampleIndex,
                sampleRate: resolvedSampleRate,
                pointsPerSecond: extractionPolicy.pointsPerSecond,
                frameStride: extractionPolicy.frameStride
            )
        }
        return resolvedSamplesPerPoint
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
        var stridedSamples: [Int16] = []
        var floatSamples: [Float] = []

        var frameIndex = 0
        while frameIndex < frameCount {
            guard currentPeakIndex < peaks.count else { break }
            let framesUntilPointBoundary = max(1, samplesPerPoint - framesInCurrentPoint)
            let selectedFramesInPoint = min(
                selectedFrameCount(
                    remainingFrameCount: frameCount - frameIndex,
                    frameStride: resolvedFrameStride
                ),
                ceilDiv(framesUntilPointBoundary, resolvedFrameStride)
            )
            let peakValue = peakMagnitude(
                samples,
                frameIndex: frameIndex,
                selectedFrameCount: selectedFramesInPoint,
                channelCount: resolvedChannelCount,
                frameStride: resolvedFrameStride,
                stridedSamples: &stridedSamples,
                floatSamples: &floatSamples
            )
            peaks[currentPeakIndex] = max(peaks[currentPeakIndex], peakValue)

            let consumedFrameDistance = selectedFramesInPoint * resolvedFrameStride
            framesInCurrentPoint += consumedFrameDistance
            if framesInCurrentPoint >= samplesPerPoint {
                framesInCurrentPoint %= samplesPerPoint
                currentPeakIndex += 1
            }
            sampleIndex += consumedFrameDistance
            frameIndex += consumedFrameDistance
        }
    }

    /// Maps absolute PCM samples to peak buckets with an exact rational ratio.
    ///
    /// `16_000 / 96` is 166.666..., so rounding that bucket width to 167
    /// loses about 3.45 seconds over a 28-minute timeline. Keeping the
    /// numerator and denominator separate prevents cumulative waveform drift.
    static func appendTimelineMappedLinearPCMSamples(
        _ samples: UnsafeBufferPointer<Int16>,
        channelCount: Int,
        into peaks: inout [Float],
        sampleIndex: inout Int,
        sampleRate: Double,
        pointsPerSecond: Int,
        frameStride: Int = 1
    ) {
        let resolvedChannelCount = max(1, channelCount)
        let frameCount = samples.count / resolvedChannelCount
        guard frameCount > 0 else { return }

        let resolvedSampleRate = max(1, Int64(sampleRate.rounded()))
        let resolvedPointsPerSecond = Int64(max(1, pointsPerSecond))
        let resolvedFrameStride = max(1, frameStride)
        var frameOffset = 0
        // Hoisted out of the per-peak loop: peakMagnitude clears these with
        // removeAll(keepingCapacity: true), so reusing the same buffers across
        // every peak bucket avoids ~one heap alloc/grow per peak (hundreds of
        // thousands over a long track). The sibling appendLinearPCMSamples
        // already hoists them; the timeline-mapped hot path did not.
        var stridedSamples: [Int16] = []
        var floatSamples: [Float] = []

        while frameOffset < frameCount {
            let peakIndex = timelinePeakIndex(
                sampleIndex: sampleIndex,
                sampleRate: Double(resolvedSampleRate),
                pointsPerSecond: Int(resolvedPointsPerSecond)
            )
            guard peaks.indices.contains(peakIndex) else { break }

            let nextPeakNumerator = Int64(peakIndex + 1) * resolvedSampleRate
            let nextPeakBoundary = Int(
                (nextPeakNumerator + resolvedPointsPerSecond - 1)
                    / resolvedPointsPerSecond
            )
            let framesInPeak = min(
                frameCount - frameOffset,
                max(1, nextPeakBoundary - sampleIndex)
            )
            let selectedFrames = ceilDiv(framesInPeak, resolvedFrameStride)
            let peakValue = peakMagnitude(
                samples,
                frameIndex: frameOffset,
                selectedFrameCount: selectedFrames,
                channelCount: resolvedChannelCount,
                frameStride: resolvedFrameStride,
                stridedSamples: &stridedSamples,
                floatSamples: &floatSamples
            )
            peaks[peakIndex] = max(peaks[peakIndex], peakValue)
            sampleIndex += framesInPeak
            frameOffset += framesInPeak
        }
    }

    private static func peakMagnitude(
        _ samples: UnsafeBufferPointer<Int16>,
        frameIndex: Int,
        selectedFrameCount: Int,
        channelCount: Int,
        frameStride: Int,
        stridedSamples: inout [Int16],
        floatSamples: inout [Float]
    ) -> Float {
        guard selectedFrameCount > 0 else { return 0 }
        let resolvedChannelCount = max(1, channelCount)
        let resolvedFrameStride = max(1, frameStride)
        let baseIndex = frameIndex * resolvedChannelCount

        if resolvedFrameStride == 1 {
            return normalizedPeakMagnitude(
                samples.baseAddress?.advanced(by: baseIndex),
                sampleCount: selectedFrameCount * resolvedChannelCount,
                floatSamples: &floatSamples
            )
        }

        if resolvedChannelCount == 1 {
            return normalizedPeakMagnitude(
                samples.baseAddress?.advanced(by: baseIndex),
                sampleCount: selectedFrameCount,
                stride: resolvedFrameStride,
                floatSamples: &floatSamples
            )
        }

        stridedSamples.removeAll(keepingCapacity: true)
        stridedSamples.reserveCapacity(selectedFrameCount * resolvedChannelCount)
        for selectedFrameIndex in 0..<selectedFrameCount {
            let frameBaseIndex = baseIndex + (selectedFrameIndex * resolvedFrameStride * resolvedChannelCount)
            for channelOffset in 0..<resolvedChannelCount {
                stridedSamples.append(samples[frameBaseIndex + channelOffset])
            }
        }
        return stridedSamples.withUnsafeBufferPointer { selectedSamples in
            normalizedPeakMagnitude(
                selectedSamples.baseAddress,
                sampleCount: selectedSamples.count,
                floatSamples: &floatSamples
            )
        }
    }

    private static func normalizedPeakMagnitude(
        _ samples: UnsafePointer<Int16>?,
        sampleCount: Int,
        stride: Int = 1,
        floatSamples: inout [Float]
    ) -> Float {
        guard let samples, sampleCount > 0 else { return 0 }
        resizeScratch(&floatSamples, count: sampleCount)
        var peak = Float(0)
        floatSamples.withUnsafeMutableBufferPointer { convertedSamples in
            guard let convertedBaseAddress = convertedSamples.baseAddress else { return }
            vDSP_vflt16(
                samples,
                vDSP_Stride(max(1, stride)),
                convertedBaseAddress,
                1,
                vDSP_Length(sampleCount)
            )
            vDSP_maxmgv(
                convertedBaseAddress,
                1,
                &peak,
                vDSP_Length(sampleCount)
            )
        }
        // Scale once after the reduction instead of `vDSP_vsmul` over every
        // sample. Bit-exact with the previous per-sample scaling: Int16→Float
        // conversion and the magnitude max are exact, and IEEE multiplication
        // by the same positive `scale` constant is monotone non-decreasing on
        // the non-negative magnitudes, so max-then-scale equals scale-then-max.
        // Removes one full O(n) pass over the decoded PCM.
        let scale = Float(1) / Float(Int16.max)
        peak *= scale
        return peak.isFinite ? peak : 0
    }

    private static func resizeScratch(_ scratch: inout [Float], count: Int) {
        if scratch.count < count {
            scratch.append(contentsOf: repeatElement(0, count: count - scratch.count))
        } else if scratch.count > count {
            scratch.removeLast(scratch.count - count)
        }
    }

    private static func selectedFrameCount(
        remainingFrameCount: Int,
        frameStride: Int
    ) -> Int {
        guard remainingFrameCount > 0 else { return 0 }
        return ((remainingFrameCount - 1) / max(1, frameStride)) + 1
    }

    private static func ceilDiv(_ value: Int, _ divisor: Int) -> Int {
        guard value > 0 else { return 0 }
        return ((value - 1) / max(1, divisor)) + 1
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

    /// Pure grid sizing, `nonisolated` so the source-domain peak assembly
    /// (`NLEWaveformDerivedAssembly`) can share the exact same formula off
    /// MainActor instead of duplicating a load-bearing constant.
    nonisolated static func waveformPointCount(
        duration: TimeInterval,
        pointsPerSecond: Int
    ) -> Int {
        guard duration.isFinite, duration > 0 else { return 1 }
        let rawCount = duration * Double(max(1, pointsPerSecond))
        let epsilon = max(0.000_000_001, abs(rawCount) * 0.000_000_000_001)
        return max(1, Int((rawCount - epsilon).rounded(.up)))
    }

    static func timelinePeakIndex(
        sampleIndex: Int,
        sampleRate: Double,
        pointsPerSecond: Int
    ) -> Int {
        guard sampleIndex > 0,
              sampleRate.isFinite,
              sampleRate > 0 else {
            return 0
        }
        let resolvedSampleRate = max(1, Int64(sampleRate.rounded()))
        let resolvedPointsPerSecond = Int64(max(1, pointsPerSecond))
        let resolvedSampleIndex = Int64(max(0, sampleIndex))
        let (numerator, overflow) = resolvedSampleIndex.multipliedReportingOverflow(
            by: resolvedPointsPerSecond
        )
        guard !overflow else {
            return max(
                0,
                Int(
                    (Double(sampleIndex) * Double(resolvedPointsPerSecond)
                        / Double(resolvedSampleRate)).rounded(.down)
                )
            )
        }
        return max(0, Int(numerator / resolvedSampleRate))
    }

    /// Timeline position (seconds) covered once `sampleBuffer` is decoded.
    /// Valid presentation timestamps track the absolute timeline position so
    /// composition gaps advance the displayed progress instead of stalling it;
    /// invalid timestamps fall back to accumulating buffer durations.
    nonisolated static func decodedTimelineEndSeconds(
        of sampleBuffer: CMSampleBuffer,
        accumulatedFallback: Double
    ) -> Double {
        let bufferSeconds = max(
            0,
            FrameTimeQuantizer.seconds(from: CMSampleBufferGetDuration(sampleBuffer))
        )
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard presentationTime.isValid, presentationTime.isNumeric else {
            return accumulatedFallback + bufferSeconds
        }
        let endSeconds = FrameTimeQuantizer.seconds(from: presentationTime) + bufferSeconds
        guard endSeconds.isFinite else {
            return accumulatedFallback + bufferSeconds
        }
        return max(accumulatedFallback, endSeconds)
    }

    /// Converts an audio buffer's presentation timestamp into the absolute PCM
    /// frame index used by the waveform timeline. Invalid timestamps retain the
    /// sequential fallback for ordinary assets, while valid timestamps preserve
    /// gaps and edit-list discontinuities in compositions.
    nonisolated static func timelineSampleIndex(
        presentationTime: CMTime,
        sampleRate: Double,
        fallback: Int
    ) -> Int {
        guard presentationTime.isValid,
              presentationTime.isNumeric else {
            return max(0, fallback)
        }
        let seconds = FrameTimeQuantizer.seconds(from: presentationTime)
        guard sampleRate.isFinite,
              sampleRate > 0,
              seconds.isFinite else {
            return max(0, fallback)
        }
        return max(0, Int((max(0, seconds) * sampleRate).rounded()))
    }

    /// Appends mono PCM into absolute timeline space. Empty time ranges stay
    /// zero-filled, and timestamp rounding overlap is discarded rather than
    /// duplicating audio and shifting every later waveform point.
    nonisolated static func appendTimelineAlignedMonoSamples(
        _ samples: [Int16],
        startingAt startIndex: Int,
        into timelineSamples: inout [Int16]
    ) {
        guard !samples.isEmpty else { return }
        let startIndex = max(0, startIndex)
        if timelineSamples.count < startIndex {
            timelineSamples.append(
                contentsOf: repeatElement(0, count: startIndex - timelineSamples.count)
            )
        }
        let overlap = max(0, timelineSamples.count - startIndex)
        guard overlap < samples.count else { return }
        timelineSamples.append(contentsOf: samples.dropFirst(overlap))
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

nonisolated struct WaveformProgressPublishState: Equatable, Sendable {
    let startUptime: TimeInterval
    var lastPublishUptime: TimeInterval?
    var lastPublishedFraction: Double
    var publishCount: Int

    nonisolated init(
        startUptime: TimeInterval,
        lastPublishUptime: TimeInterval? = nil,
        lastPublishedFraction: Double = 0,
        publishCount: Int = 0
    ) {
        self.startUptime = max(0, startUptime)
        self.lastPublishUptime = lastPublishUptime
        self.lastPublishedFraction = min(1, max(0, lastPublishedFraction))
        self.publishCount = max(0, publishCount)
    }

    nonisolated mutating func recordPublish(now: TimeInterval, fraction: Double) {
        lastPublishUptime = max(0, now)
        lastPublishedFraction = min(1, max(lastPublishedFraction, fraction))
        publishCount += 1
    }
}

enum WaveformProgressPublishPolicy {
    // Owner: waveform loading FEELS slow — much of that was these throttles
    // (first paint gated 0.75s, then one update per 2s). The partial apply
    // is cheap (low-resolution cache path, main-actor apply is measured in
    // single-digit ms), so publish early and often instead.
    nonisolated static let firstPublishDelay: TimeInterval = 0.2
    nonisolated static let minimumInterval: TimeInterval = 0.5
    nonisolated static let minimumFractionDelta: Double = 0.05
    nonisolated static let nearCompletionFraction: Double = 0.985
    nonisolated static let maximumPublishCount = 24

    nonisolated static func shouldPublish(
        totalPeakCount: Int,
        completedPeakCount: Int,
        now: TimeInterval,
        state: inout WaveformProgressPublishState
    ) -> Bool {
        guard totalPeakCount > 0, completedPeakCount > 0 else { return false }
        let fraction = min(1, max(0, Double(completedPeakCount) / Double(totalPeakCount)))
        return shouldPublish(fraction: fraction, now: now, state: &state)
    }

    nonisolated static func shouldPublish(
        fraction: Double,
        now: TimeInterval,
        state: inout WaveformProgressPublishState
    ) -> Bool {
        guard state.publishCount < maximumPublishCount else { return false }
        let fraction = min(1, max(0, fraction))
        guard fraction > 0 else { return false }
        guard fraction < nearCompletionFraction else { return false }

        if let lastPublishUptime = state.lastPublishUptime {
            guard now - lastPublishUptime >= minimumInterval else { return false }
            guard fraction - state.lastPublishedFraction >= minimumFractionDelta else { return false }
        } else {
            guard now - state.startUptime >= firstPublishDelay || fraction >= minimumFractionDelta else {
                return false
            }
        }

        state.recordPublish(now: now, fraction: fraction)
        return true
    }
}

/// Throttle state for the lightweight numeric progress fraction that feeds the
/// "Loading waveform… NN%" placeholder. Deliberately separate from
/// `WaveformProgressPublishState`: fraction posts carry no peaks payload, so
/// they can publish far more often (about 1%/250ms) without flooding the main
/// actor, and they never count against the partial-waveform publish cap.
nonisolated struct WaveformFractionPublishState: Equatable, Sendable {
    var lastPublishUptime: TimeInterval?
    var lastPublishedFraction: Double = 0
}

nonisolated enum WaveformFractionPublishPolicy {
    nonisolated static let minimumInterval: TimeInterval = 0.25
    nonisolated static let minimumFractionDelta: Double = 0.01
    /// Display fractions stay below 1 — completion is announced by the loaded
    /// result apply, never by the progress stream (the chunk tail overlap in
    /// the parallel pass could otherwise report slightly past 100%).
    nonisolated static let maximumDisplayFraction: Double = 0.999

    nonisolated static func displayFraction(
        coveredSeconds: Double,
        totalDuration: TimeInterval
    ) -> Double {
        guard totalDuration > 0,
              totalDuration.isFinite,
              coveredSeconds.isFinite,
              coveredSeconds > 0 else {
            return 0
        }
        return min(maximumDisplayFraction, coveredSeconds / totalDuration)
    }

    nonisolated static func shouldPublish(
        fraction: Double,
        now: TimeInterval,
        state: inout WaveformFractionPublishState
    ) -> Bool {
        let fraction = min(1, max(0, fraction))
        guard fraction > 0 else { return false }
        guard fraction - state.lastPublishedFraction >= minimumFractionDelta else {
            return false
        }
        if let lastPublishUptime = state.lastPublishUptime,
           now - lastPublishUptime < minimumInterval {
            return false
        }
        state.lastPublishUptime = now
        state.lastPublishedFraction = fraction
        return true
    }
}

/// Merges per-chunk decode progress from the parallel cold pass into one
/// monotonic fraction stream. Chunks report covered timeline seconds as they
/// decode; the aggregator sums them, applies the same throttle as the serial
/// pass, and invokes the handler outside its lock.
final class WaveformParallelDecodeProgressAggregator: @unchecked Sendable {
    private let lock = NSLock()
    private let totalDuration: TimeInterval
    private let handler: @Sendable (Double) -> Void
    private var decodedSeconds: Double = 0
    private var publishState = WaveformFractionPublishState()

    init(totalDuration: TimeInterval, handler: @escaping @Sendable (Double) -> Void) {
        self.totalDuration = max(0, totalDuration)
        self.handler = handler
    }

    func addDecodedSeconds(_ seconds: Double) {
        guard seconds > 0, seconds.isFinite else { return }
        var publishedFraction: Double?
        lock.lock()
        decodedSeconds += seconds
        let fraction = WaveformFractionPublishPolicy.displayFraction(
            coveredSeconds: decodedSeconds,
            totalDuration: totalDuration
        )
        if WaveformFractionPublishPolicy.shouldPublish(
            fraction: fraction,
            now: ProcessInfo.processInfo.systemUptime,
            state: &publishState
        ) {
            publishedFraction = fraction
        }
        lock.unlock()
        if let publishedFraction {
            handler(publishedFraction)
        }
    }
}

nonisolated struct AudioWaveformSpeechExtractionResult: Equatable, Sendable {
    let waveform: WaveformPeakResult
    let speech: AudioSpeechRegionExtractionResult
}

enum AudioWaveformSpeechExtractor {
    private static let preferredSampleRate = 16_000

    static func load(
        from asset: AVAsset,
        framesPerSecondHint: Double? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = .default,
        noiseSuppressionEnabled: Bool = false,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault,
        waveformProgressHandler: (@Sendable (WaveformPeakResult) -> Void)? = nil,
        waveformProgressFractionHandler: (@Sendable (Double) -> Void)? = nil,
        speechProgressHandler: (@Sendable (Double) -> Void)? = nil
    ) async -> AudioWaveformSpeechExtractionResult {
        let fallback = AudioWaveformSpeechExtractionResult(
            waveform: WaveformPeakResult(waveform: [], duration: 0),
            speech: AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: 0,
                detectorLabel: AudioSpeechRegionExtractor.detectorLabel(
                    noiseSuppressionEnabled: noiseSuppressionEnabled
                ),
                detectorSource: AudioSpeechRegionExtractor.detectorSource(
                    noiseSuppressionEnabled: noiseSuppressionEnabled
                ),
                provenance: AudioSpeechRegionExtractor.provenance(
                    sensitivitySettings: sensitivitySettings,
                    noiseSuppressionEnabled: noiseSuppressionEnabled,
                    fusionStrategy: fusionStrategy,
                    sourceFPS: framesPerSecondHint
                ),
                failureDescription: "audio_waveform_speech_extraction_failed"
            )
        )

        do {
            let duration = SourceDurationQuantization.resolve(
                rawDuration: FrameTimeQuantizer.seconds(
                    from: try await asset.load(.duration)
                ),
                framesPerSecondHint: framesPerSecondHint,
                reason: "waveform_speech_combined"
            ).duration
            guard duration > 0 else {
                return AudioWaveformSpeechExtractionResult(
                    waveform: WaveformPeakResult(waveform: [], duration: duration),
                    speech: AudioSpeechRegionExtractionResult(
                        speechRanges: [],
                        duration: duration,
                        detectorLabel: fallback.speech.detectorLabel,
                        detectorSource: fallback.speech.detectorSource,
                        provenance: fallback.speech.provenance,
                        failureDescription: "invalid_media_duration"
                    )
                )
            }
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            guard let track = tracks.first else {
                return AudioWaveformSpeechExtractionResult(
                    waveform: WaveformPeakResult(waveform: [], duration: duration),
                    speech: AudioSpeechRegionExtractionResult(
                        speechRanges: [],
                        duration: duration,
                        detectorLabel: fallback.speech.detectorLabel,
                        detectorSource: fallback.speech.detectorSource,
                        provenance: fallback.speech.provenance,
                        failureDescription: "missing_audio_track"
                    )
                )
            }
            let timelineMapper = await AudioVideoAbsoluteFrameMapper.resolve(
                for: asset,
                audioTrack: track,
                durationHint: duration,
                framesPerSecondHint: framesPerSecondHint
            )
            let extractionPolicy = AudioWaveformExtractor.currentExtractionPolicy()
            let normalizedWaveformProgressHandler: (@Sendable (WaveformPeakResult) -> Void)? =
                waveformProgressHandler.map { handler in
                    { waveform in
                        handler(
                            timelineMapper.normalizing(
                                waveform,
                                pointsPerSecond: extractionPolicy.pointsPerSecond
                            )
                        )
                    }
                }
            let result = try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let result = try readWaveformAndSpeech(
                            from: asset,
                            tracks: tracks,
                            duration: duration,
                            extractionPolicy: extractionPolicy,
                            sensitivitySettings: sensitivitySettings.normalized,
                            noiseSuppressionEnabled: noiseSuppressionEnabled,
                            fusionStrategy: fusionStrategy,
                            waveformProgressHandler: normalizedWaveformProgressHandler,
                            waveformProgressFractionHandler: waveformProgressFractionHandler,
                            speechProgressHandler: speechProgressHandler
                        )
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
            let resolvedSourceFPS = timelineMapper.isFrameGridResolved
                ? timelineMapper.framesPerSecond
                : nil
            let sourcedResult = AudioWaveformSpeechExtractionResult(
                waveform: result.waveform,
                speech: result.speech.withProvenance(
                    result.speech.provenance.withSourceFPS(resolvedSourceFPS)
                )
            )
            return timelineMapper.normalizing(
                sourcedResult,
                waveformPointsPerSecond: extractionPolicy.pointsPerSecond
            )
        } catch {
            return fallback
        }
    }

    private static func readWaveformAndSpeech(
        from asset: AVAsset,
        tracks: [AVAssetTrack],
        duration: TimeInterval,
        extractionPolicy: AudioWaveformExtractor.ExtractionPolicy,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool,
        fusionStrategy: AudioSpeechRegionFusionStrategy,
        waveformProgressHandler: (@Sendable (WaveformPeakResult) -> Void)?,
        waveformProgressFractionHandler: (@Sendable (Double) -> Void)? = nil,
        speechProgressHandler: (@Sendable (Double) -> Void)?
    ) throws -> AudioWaveformSpeechExtractionResult {
        let reader = try AVAssetReader(asset: asset)
        guard let output = AudioWaveformExtractor.audioReaderOutput(
            asset: asset,
            tracks: tracks,
            outputSettings: pcmOutputSettings()
        ) else {
            return emptyResult(
                duration: duration,
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy,
                failureDescription: "asset_reader_output_unavailable"
            )
        }
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            return emptyResult(
                duration: duration,
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy,
                failureDescription: "asset_reader_output_rejected"
            )
        }

        reader.add(output)
        guard reader.startReading() else {
            return emptyResult(
                duration: duration,
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy,
                failureDescription: "asset_reader_start_failed"
            )
        }

        let points = AudioWaveformExtractor.waveformPointCount(
            duration: duration,
            pointsPerSecond: extractionPolicy.pointsPerSecond
        )
        var peaks = Array(repeating: Float(0), count: points)
        var waveformSampleIndex = 0
        var detectorSamples: [Int16] = []
        detectorSamples.reserveCapacity(max(0, Int(duration * Double(preferredSampleRate))))
        var detectorSampleRate = preferredSampleRate
        var processedSampleCount = 0
        var progressPublishState = WaveformProgressPublishState(
            startUptime: ProcessInfo.processInfo.systemUptime
        )
        var fractionPublishState = WaveformFractionPublishState()
        var coveredSeconds: Double = 0

        while reader.status == .reading,
              !Task.isCancelled,
              let sampleBuffer = output.copyNextSampleBuffer() {
            BackgroundAnalysisInteractionGate.shared
                .pauseBackgroundThreadUntilInteractionEnds()
            autoreleasepool {
                appendSampleBuffer(
                    sampleBuffer,
                    duration: duration,
                    extractionPolicy: extractionPolicy,
                    peaks: &peaks,
                    waveformSampleIndex: &waveformSampleIndex,
                    detectorSamples: &detectorSamples,
                    detectorSampleRate: &detectorSampleRate,
                    processedSampleCount: &processedSampleCount,
                    progressPublishState: &progressPublishState,
                    waveformProgressHandler: waveformProgressHandler,
                    speechProgressHandler: speechProgressHandler
                )
            }
            if let waveformProgressFractionHandler {
                coveredSeconds = AudioWaveformExtractor.decodedTimelineEndSeconds(
                    of: sampleBuffer,
                    accumulatedFallback: coveredSeconds
                )
                let fraction = WaveformFractionPublishPolicy.displayFraction(
                    coveredSeconds: coveredSeconds,
                    totalDuration: duration
                )
                if WaveformFractionPublishPolicy.shouldPublish(
                    fraction: fraction,
                    now: ProcessInfo.processInfo.systemUptime,
                    state: &fractionPublishState
                ) {
                    waveformProgressFractionHandler(fraction)
                }
            }
        }

        if Task.isCancelled {
            reader.cancelReading()
            return emptyResult(
                duration: duration,
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy,
                failureDescription: "cancelled"
            )
        }

        guard reader.status != .failed else {
            return emptyResult(
                duration: duration,
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy,
                failureDescription: "asset_reader_failed"
            )
        }

        BackgroundAnalysisInteractionGate.shared.pauseBackgroundThreadUntilInteractionEnds()
        let waveform = WaveformPeakResult(waveform: WaveformPeaks.normalize(peaks), duration: duration)
        let speech = speechResultForCombinedWaveform(
            fromMonoPCMInt16: detectorSamples,
            sampleRate: detectorSampleRate,
            durationLimit: duration,
            sensitivitySettings: sensitivitySettings,
            noiseSuppressionEnabled: noiseSuppressionEnabled,
            fusionStrategy: fusionStrategy
        )
        return AudioWaveformSpeechExtractionResult(waveform: waveform, speech: speech)
    }

    static func speechResultForCombinedWaveform(
        fromMonoPCMInt16 samples: [Int16],
        sampleRate: Int,
        durationLimit: TimeInterval,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool = false,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault,
        detectSpeechRanges: (
            [Int16],
            Int,
            TimeInterval,
            WaveformVADSensitivitySettings,
            Bool,
            AudioSpeechRegionFusionStrategy
        ) throws -> AudioSpeechRegionExtractionResult = { samples, sampleRate, durationLimit, sensitivitySettings, noiseSuppressionEnabled, fusionStrategy in
            try AudioSpeechRegionExtractor.detectSpeechRanges(
                fromMonoPCMInt16: samples,
                sampleRate: sampleRate,
                durationLimit: durationLimit,
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy
            )
        }
    ) -> AudioSpeechRegionExtractionResult {
        do {
            return try detectSpeechRanges(
                samples,
                sampleRate,
                durationLimit,
                sensitivitySettings,
                noiseSuppressionEnabled,
                fusionStrategy
            )
        } catch {
            return emptySpeechResult(
                duration: durationLimit,
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy,
                failureDescription: "vad_detector_failed"
            )
        }
    }

    private static func appendSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        duration: TimeInterval,
        extractionPolicy: AudioWaveformExtractor.ExtractionPolicy,
        peaks: inout [Float],
        waveformSampleIndex: inout Int,
        detectorSamples: inout [Int16],
        detectorSampleRate: inout Int,
        processedSampleCount: inout Int,
        progressPublishState: inout WaveformProgressPublishState,
        waveformProgressHandler: (@Sendable (WaveformPeakResult) -> Void)?,
        speechProgressHandler: (@Sendable (Double) -> Void)?
    ) {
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
              let rawPointer = dataPointer,
              totalLength >= MemoryLayout<Int16>.size else {
            return
        }

        let channelCount = max(1, channelCount(for: sampleBuffer))
        let sampleRate = max(1, Int(sampleRate(for: sampleBuffer).rounded()))
        detectorSampleRate = sampleRate
        let bufferStartSampleIndex = AudioWaveformExtractor.timelineSampleIndex(
            presentationTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer),
            sampleRate: Double(sampleRate),
            fallback: waveformSampleIndex
        )
        waveformSampleIndex = bufferStartSampleIndex

        rawPointer.withMemoryRebound(to: Int16.self, capacity: totalLength / MemoryLayout<Int16>.size) { samples in
            let bufferPointer = UnsafeBufferPointer(
                start: samples,
                count: totalLength / MemoryLayout<Int16>.size
            )
            AudioWaveformExtractor.appendTimelineMappedLinearPCMSamples(
                bufferPointer,
                channelCount: channelCount,
                into: &peaks,
                sampleIndex: &waveformSampleIndex,
                sampleRate: Double(sampleRate),
                pointsPerSecond: extractionPolicy.pointsPerSecond,
                frameStride: extractionPolicy.frameStride
            )
            let monoSamples = AudioSpeechRegionExtractor.downmixInterleavedInt16ToMono(
                bufferPointer,
                channelCount: channelCount
            )
            AudioWaveformExtractor.appendTimelineAlignedMonoSamples(
                monoSamples,
                startingAt: bufferStartSampleIndex,
                into: &detectorSamples
            )
            processedSampleCount = detectorSamples.count
        }

        publishProgressIfNeeded(
            peaks: peaks,
            duration: duration,
            totalPeakCount: peaks.count,
            completedPeakCount: AudioWaveformExtractor.timelinePeakIndex(
                sampleIndex: waveformSampleIndex,
                sampleRate: Double(sampleRate),
                pointsPerSecond: extractionPolicy.pointsPerSecond
            ),
            processedSampleCount: processedSampleCount,
            sampleRate: sampleRate,
            progressPublishState: &progressPublishState,
            waveformProgressHandler: waveformProgressHandler,
            speechProgressHandler: speechProgressHandler
        )
    }

    private static func publishProgressIfNeeded(
        peaks: [Float],
        duration: TimeInterval,
        totalPeakCount: Int,
        completedPeakCount: Int,
        processedSampleCount: Int,
        sampleRate: Int,
        progressPublishState: inout WaveformProgressPublishState,
        waveformProgressHandler: (@Sendable (WaveformPeakResult) -> Void)?,
        speechProgressHandler: (@Sendable (Double) -> Void)?
    ) {
        guard processedSampleCount > 0 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard WaveformProgressPublishPolicy.shouldPublish(
            totalPeakCount: totalPeakCount,
            completedPeakCount: completedPeakCount,
            now: now,
            state: &progressPublishState
        ) else {
            return
        }
        waveformProgressHandler?(WaveformPeakResult(waveform: peaks, duration: duration))
        let processedDuration = Double(processedSampleCount) / Double(max(1, sampleRate))
        speechProgressHandler?(min(0.99, max(0, processedDuration / max(duration, 0.001))))
    }

    private static func pcmOutputSettings() -> [String: Any] {
        var settings = AudioWaveformExtractor.pcmOutputSettings()
        settings[AVSampleRateKey] = preferredSampleRate
        settings[AVNumberOfChannelsKey] = 1
        return settings
    }

    private static func emptyResult(
        duration: TimeInterval,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool,
        fusionStrategy: AudioSpeechRegionFusionStrategy,
        failureDescription: String? = nil
    ) -> AudioWaveformSpeechExtractionResult {
        AudioWaveformSpeechExtractionResult(
            waveform: WaveformPeakResult(waveform: [], duration: duration),
            speech: emptySpeechResult(
                duration: duration,
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy,
                failureDescription: failureDescription
            )
        )
    }

    private static func emptySpeechResult(
        duration: TimeInterval,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool,
        fusionStrategy: AudioSpeechRegionFusionStrategy,
        failureDescription: String? = nil
    ) -> AudioSpeechRegionExtractionResult {
        AudioSpeechRegionExtractionResult(
            speechRanges: [],
            duration: duration,
            detectorLabel: AudioSpeechRegionExtractor.detectorLabel(
                noiseSuppressionEnabled: noiseSuppressionEnabled
            ),
            detectorSource: AudioSpeechRegionExtractor.detectorSource(
                noiseSuppressionEnabled: noiseSuppressionEnabled
            ),
            provenance: AudioSpeechRegionExtractor.provenance(
                sensitivitySettings: sensitivitySettings,
                noiseSuppressionEnabled: noiseSuppressionEnabled,
                fusionStrategy: fusionStrategy
            ),
            failureDescription: failureDescription
        )
    }

    private static func sampleRate(for sampleBuffer: CMSampleBuffer) -> Double {
        guard
            let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
            let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)
        else {
            return Double(preferredSampleRate)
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
