import Foundation

/// Which recognition engine produced a window sample.
nonisolated enum STTWindowAccuracyProbeEngine: String, Codable, Equatable, Sendable {
    case whisper
    case apple
}

/// The smallest cue shape the probe needs. Deliberately independent of
/// `SubtitleSegment` / `WhisperRecognitionDraftRow` / `AppleSpeechTranscriptionChunk`
/// so both engines can feed it without the probe reaching into either model, and
/// so the statistics stay pure and testable.
nonisolated struct STTWindowAccuracyProbeCue: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval
    let text: String
    let confidence: Double?

    init(
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        confidence: Double? = nil
    ) {
        let safeStart = start.isFinite ? start : 0
        let safeEnd = end.isFinite ? max(safeStart, end) : safeStart
        self.start = safeStart
        self.end = safeEnd
        self.text = text
        self.confidence = confidence.flatMap { $0.isFinite ? min(1, max(0, $0)) : nil }
    }

    var midpoint: TimeInterval {
        start + (end - start) / 2
    }

    /// Case/whitespace/punctuation-insensitive identity used for duplicate and
    /// drop matching. Recognizers re-emit the same utterance with different
    /// spacing or trailing punctuation across a window boundary, and those are
    /// the duplicates the owner asked to count.
    var normalizedText: String {
        let folded = text
            .lowercased()
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        let scalars = folded.unicodeScalars.filter {
            !CharacterSet.punctuationCharacters.contains($0)
                && !CharacterSet.symbols.contains($0)
        }
        return String(String.UnicodeScalarView(scalars))
            .split(whereSeparator: { $0 == " " || $0 == "\t" })
            .joined(separator: " ")
    }

    func overlaps(_ other: STTWindowAccuracyProbeCue) -> Bool {
        start < other.end && other.start < end
    }

    func intersects(start rangeStart: TimeInterval, end rangeEnd: TimeInterval) -> Bool {
        start < rangeEnd && rangeStart < end
    }
}

/// Where a probe window came from.
///
/// This distinction is load-bearing. Whisper plans its own recognition windows,
/// so its samples describe real decode boundaries. The Apple path has no
/// app-controlled windows at all — `SpeechTranscriber` does its own long-form
/// segmentation internally and only hands back `result.range` — so its baseline
/// samples are bucketed onto a fixed analysis grid instead. Reading a
/// `measurement_grid` sample as if it described a decode boundary would be a
/// false conclusion, so the source is recorded on every record.
nonisolated enum STTWindowAccuracyProbeWindowSource: String, Codable, Equatable, Sendable {
    /// The engine actually decoded this range as one window.
    case engineWindow = "engine_window"
    /// The app sliced the engine's continuous output into equal buckets purely
    /// to locate errors along the timeline.
    case measurementGrid = "measurement_grid"
}

/// One recognition window, in media time.
nonisolated struct STTWindowAccuracyProbeWindow: Equatable, Sendable {
    let index: Int
    let start: TimeInterval
    let end: TimeInterval
    /// Acoustic overlap this window shares with its neighbours (the hysteresis
    /// band). `0` when the engine emits abutting windows.
    let overlapSeconds: TimeInterval

    init(
        index: Int,
        start: TimeInterval,
        end: TimeInterval,
        overlapSeconds: TimeInterval
    ) {
        self.index = max(0, index)
        let safeStart = start.isFinite ? max(0, start) : 0
        let safeEnd = end.isFinite ? max(safeStart, end) : safeStart
        self.start = safeStart
        self.end = safeEnd
        self.overlapSeconds = overlapSeconds.isFinite ? max(0, overlapSeconds) : 0
    }

    var duration: TimeInterval {
        max(0, end - start)
    }
}

nonisolated struct STTWindowAccuracyProbeCounts: Equatable, Sendable {
    let producedCueCount: Int
    let mergedCueCount: Int
    let droppedCueCount: Int
    let duplicateCueCount: Int
    let boundaryCueCount: Int
    let hallucinationFilteredCount: Int
    let meanConfidence: Double
    let confidenceSampleCount: Int
    let lowConfidenceCueCount: Int
    let boundaryToleranceSeconds: TimeInterval
}

/// Pure derivation of the per-window accuracy counters. No I/O, no clock, no
/// isolation — every number here is a deterministic function of its inputs so
/// the diagnosis rules ("boundary defect" vs "context drift") rest on something
/// that can be unit-tested rather than eyeballed in a log.
///
/// Diagnosis contract (owner):
///   • `dropped` / `duplicate` concentrated in `boundary_cue_count`
///     → window-boundary defect. Longer windows help.
///   • `mean_confidence` trending down as `window_index` rises
///     → context drift. Shorter windows or a context reset help.
/// The two point in opposite directions, so both must be measured before any
/// window length is changed.
nonisolated enum STTWindowAccuracyProbeStatistics {
    /// A boundary band of zero width would make `boundary_cue_count` a constant
    /// zero for engines that emit abutting windows (Whisper does today), which
    /// would silently kill half the diagnosis. The band is therefore at least
    /// this wide and always reported as `boundary_tolerance_sec`.
    static let minimumBoundaryToleranceSeconds: TimeInterval = 0.5

    static func boundaryTolerance(overlapSeconds: TimeInterval) -> TimeInterval {
        max(minimumBoundaryToleranceSeconds, overlapSeconds.isFinite ? max(0, overlapSeconds) : 0)
    }

    /// Analysis grid for engines that do not expose recognition windows.
    ///
    /// Defaults to the Whisper window length so an Apple sample and a Whisper
    /// sample at the same `window_index` cover the same stretch of media and can
    /// be compared directly. Every window it returns is abutting
    /// (`overlapSeconds == 0`) because a grid has no acoustic overlap.
    static func measurementGrid(
        mediaDuration: TimeInterval,
        bucketDuration: TimeInterval = WhisperRecognitionWindowStrategyID.defaultStrategy.defaultWindowDuration
    ) -> [STTWindowAccuracyProbeWindow] {
        let duration = mediaDuration.isFinite ? max(0, mediaDuration) : 0
        let bucket = bucketDuration.isFinite && bucketDuration > 0 ? bucketDuration : 180
        guard duration > 0 else {
            return [STTWindowAccuracyProbeWindow(index: 0, start: 0, end: 0, overlapSeconds: 0)]
        }
        var windows: [STTWindowAccuracyProbeWindow] = []
        var index = 0
        var start: TimeInterval = 0
        while start < duration {
            let end = min(duration, start + bucket)
            windows.append(
                STTWindowAccuracyProbeWindow(
                    index: index,
                    start: start,
                    end: end,
                    overlapSeconds: 0
                )
            )
            index += 1
            start = end
        }
        return windows
    }

    /// Cues that intersect a window, so each cue is attributed to every bucket it
    /// actually spans instead of being silently lost at a bucket edge.
    static func cues(
        _ cues: [STTWindowAccuracyProbeCue],
        intersecting window: STTWindowAccuracyProbeWindow
    ) -> [STTWindowAccuracyProbeCue] {
        cues.filter { cue in
            // Zero-length windows (empty media) still need to collect the cue
            // that starts exactly at the origin.
            if window.end <= window.start {
                return cue.start <= window.start && cue.end >= window.start
            }
            return cue.intersects(start: window.start, end: window.end)
        }
    }

    static func counts(
        window: STTWindowAccuracyProbeWindow,
        producedCues: [STTWindowAccuracyProbeCue],
        mergedCues: [STTWindowAccuracyProbeCue],
        hallucinationFilteredCount: Int = 0,
        lowConfidenceThreshold: Double = SubtitleConfidenceHighlightPolicy.lowConfidenceThreshold
    ) -> STTWindowAccuracyProbeCounts {
        let tolerance = boundaryTolerance(overlapSeconds: window.overlapSeconds)

        // Text index over the merged cues so duplicate/drop matching stays linear
        // in practice instead of quadratic, and every cue's normalized form is
        // folded exactly once. The probe runs once per published window, but a
        // window can hold hundreds of cues and this runs on the same actor that
        // publishes subtitles, so the constant factor matters.
        let mergedKeys = mergedCues.map(\.normalizedText)
        var mergedByText: [String: [Int]] = [:]
        mergedByText.reserveCapacity(mergedCues.count)
        for (offset, key) in mergedKeys.enumerated() {
            mergedByText[key, default: []].append(offset)
        }

        // Duplicates: a merged cue that repeats an earlier merged cue over the
        // same stretch of audio. This is exactly what a failed overlap merge
        // leaves behind.
        var duplicateCueCount = 0
        for (offset, cue) in mergedCues.enumerated() {
            guard let siblings = mergedByText[mergedKeys[offset]] else { continue }
            let isDuplicate = siblings.contains { earlier in
                earlier < offset && mergedCues[earlier].overlaps(cue)
            }
            if isDuplicate {
                duplicateCueCount += 1
            }
        }

        // Drops: a cue the recognizer produced for this window that never
        // reached the canonical timeline.
        var droppedCueCount = 0
        for cue in producedCues {
            let survived = (mergedByText[cue.normalizedText] ?? []).contains { offset in
                mergedCues[offset].overlaps(cue)
            }
            if !survived {
                droppedCueCount += 1
            }
        }

        // Boundary band = leading and trailing edges of this window, widened by
        // the hysteresis overlap.
        var boundaryCueCount = 0
        for cue in mergedCues {
            let touchesLeadingEdge = cue.intersects(
                start: window.start - tolerance,
                end: window.start + tolerance
            )
            let touchesTrailingEdge = cue.intersects(
                start: window.end - tolerance,
                end: window.end + tolerance
            )
            if touchesLeadingEdge || touchesTrailingEdge {
                boundaryCueCount += 1
            }
        }

        let confidences = mergedCues.compactMap(\.confidence)
        let meanConfidence = confidences.isEmpty
            ? 0
            : confidences.reduce(0, +) / Double(confidences.count)
        let lowConfidenceCueCount = confidences.filter { $0 <= lowConfidenceThreshold }.count

        return STTWindowAccuracyProbeCounts(
            producedCueCount: producedCues.count,
            mergedCueCount: mergedCues.count,
            droppedCueCount: droppedCueCount,
            duplicateCueCount: duplicateCueCount,
            boundaryCueCount: boundaryCueCount,
            hallucinationFilteredCount: max(0, hallucinationFilteredCount),
            meanConfidence: meanConfidence,
            confidenceSampleCount: confidences.count,
            lowConfidenceCueCount: lowConfidenceCueCount,
            boundaryToleranceSeconds: tolerance
        )
    }
}

/// The decode-side facts for one probe record. Defaults describe the pre-
/// aggregation behaviour (decode == publish, no overlap, no carried context),
/// so an engine that has not adopted the aggregated path reports the truth
/// without needing to know about it.
nonisolated struct STTWindowAccuracyProbeDecodeContext: Equatable, Sendable {
    let decodeWindowSeconds: TimeInterval
    let decodeOverlapSeconds: TimeInterval
    let decodeWindowIndex: Int
    let promptContextCharacterCount: Int
    let promptTokenCount: Int

    static let unaggregated = STTWindowAccuracyProbeDecodeContext()

    init(
        decodeWindowSeconds: TimeInterval = 0,
        decodeOverlapSeconds: TimeInterval = 0,
        decodeWindowIndex: Int = 0,
        promptContextCharacterCount: Int = 0,
        promptTokenCount: Int = 0
    ) {
        self.decodeWindowSeconds = decodeWindowSeconds.isFinite ? max(0, decodeWindowSeconds) : 0
        self.decodeOverlapSeconds = decodeOverlapSeconds.isFinite ? max(0, decodeOverlapSeconds) : 0
        self.decodeWindowIndex = max(0, decodeWindowIndex)
        self.promptContextCharacterCount = max(0, promptContextCharacterCount)
        self.promptTokenCount = max(0, promptTokenCount)
    }
}

/// One `stt_window_accuracy_probe` record.
nonisolated struct STTWindowAccuracyProbeSample: Equatable, Sendable {
    let engine: STTWindowAccuracyProbeEngine
    let modelID: String
    let windowStrategy: String
    let windowSource: STTWindowAccuracyProbeWindowSource
    let windowDurationSeconds: TimeInterval
    let vadWindowPolicy: String
    let plannedWindowCount: Int
    let window: STTWindowAccuracyProbeWindow
    let counts: STTWindowAccuracyProbeCounts
    let mediaDurationSeconds: TimeInterval
    let lowConfidenceThreshold: Double
    /// Decode context vs publish cadence, recorded separately.
    ///
    /// The 2026-07-28 device probe could not tell these apart: every record
    /// showed an 8s window and there was no field saying whether 8s was the
    /// decoder's receptive input or merely how often subtitles were published.
    /// `decode_window_sec` is the acoustic length actually fed to the decoder
    /// (hysteresis bands included), `publish_window_sec` is this window's own
    /// length, and a run where they differ is the aggregated path working.
    let decodeContext: STTWindowAccuracyProbeDecodeContext
    /// `0` for the record emitted when the window is published. A post-pass that
    /// removes cues from an already-published window re-emits the same window
    /// with the next revision, so analysis takes the highest revision per
    /// `(job_id, window_index)` pair.
    let revision: Int
    let reason: String

    var automationFields: [String: AutomationLogValue] {
        [
            "engine": .string(engine.rawValue),
            "model_id": .string(modelID),
            "window_strategy": .string(windowStrategy),
            "window_source": .string(windowSource.rawValue),
            "window_duration_sec": .double(windowDurationSeconds),
            "vad_window_policy": .string(vadWindowPolicy),
            "planned_window_count": .int(plannedWindowCount),
            "window_index": .int(window.index),
            "window_start_sec": .double(window.start),
            "window_end_sec": .double(window.end),
            "overlap_sec": .double(window.overlapSeconds),
            "publish_window_sec": .double(window.duration),
            "decode_window_sec": .double(decodeContext.decodeWindowSeconds),
            "decode_overlap_sec": .double(decodeContext.decodeOverlapSeconds),
            "decode_window_index": .int(decodeContext.decodeWindowIndex),
            "prompt_context_char_count": .int(decodeContext.promptContextCharacterCount),
            "prompt_token_count": .int(decodeContext.promptTokenCount),
            "produced_cue_count": .int(counts.producedCueCount),
            "merged_cue_count": .int(counts.mergedCueCount),
            "dropped_cue_count": .int(counts.droppedCueCount),
            "duplicate_cue_count": .int(counts.duplicateCueCount),
            "boundary_cue_count": .int(counts.boundaryCueCount),
            "boundary_tolerance_sec": .double(counts.boundaryToleranceSeconds),
            "hallucination_filtered_count": .int(counts.hallucinationFilteredCount),
            "mean_confidence": .double(counts.meanConfidence),
            "confidence_sample_count": .int(counts.confidenceSampleCount),
            "low_confidence_cue_count": .int(counts.lowConfidenceCueCount),
            "low_confidence_threshold": .double(lowConfidenceThreshold),
            "media_duration_sec": .double(mediaDurationSeconds),
            "probe_revision": .int(revision),
            "probe_reason": .string(reason),
            "status": .string("ok")
        ]
    }
}

/// Emits one `stt_window_accuracy_probe` record per recognition window, for both
/// the Whisper and Apple paths.
///
/// Cost contract: this is a window-scoped probe, never a frame-scoped or
/// buffer-scoped one. It runs once per published window (seconds apart), the
/// counting is linear in that window's cue count, and the record itself goes
/// through `AutomationLogger`, which already moves JSON encoding and file I/O
/// off the calling thread. Recognition throughput is not on this path.
nonisolated final class STTWindowAccuracyProbe: @unchecked Sendable {
    static let shared = STTWindowAccuracyProbe()
    static let event = "stt_window_accuracy_probe"

    /// Retained windows per job, so a post-pass can amend an already-published
    /// window. Bounded because a pathological VAD plan can produce very many
    /// windows and this state must never become a memory sink.
    private static let maximumRetainedWindowsPerJob = 512
    /// A cancelled or failed run never reaches its release point, so retained
    /// jobs are also capped and evicted oldest-first. Diagnostics must not be
    /// able to grow without bound.
    private static let maximumRetainedJobs = 8

    private struct RetainedWindow {
        var sample: STTWindowAccuracyProbeSample
        var producedCues: [STTWindowAccuracyProbeCue]
        var mergedCues: [STTWindowAccuracyProbeCue]
    }

    private let lock = NSLock()
    private var jobs: [UUID: [Int: RetainedWindow]] = [:]
    private var jobOrder: [UUID] = []
    private let emit: @Sendable (String, [String: AutomationLogValue]) -> Void

    init(
        emit: @escaping @Sendable (String, [String: AutomationLogValue]) -> Void = { event, fields in
            AutomationLogger.shared.log(event, fields: fields)
        }
    ) {
        self.emit = emit
    }

    @discardableResult
    func record(
        jobID: UUID,
        engine: STTWindowAccuracyProbeEngine,
        modelID: String,
        windowStrategy: String,
        windowSource: STTWindowAccuracyProbeWindowSource,
        windowDurationSeconds: TimeInterval,
        vadWindowPolicy: String,
        plannedWindowCount: Int,
        window: STTWindowAccuracyProbeWindow,
        producedCues: [STTWindowAccuracyProbeCue],
        mergedCues: [STTWindowAccuracyProbeCue],
        hallucinationFilteredCount: Int = 0,
        mediaDurationSeconds: TimeInterval,
        lowConfidenceThreshold: Double = SubtitleConfidenceHighlightPolicy.lowConfidenceThreshold,
        decodeContext: STTWindowAccuracyProbeDecodeContext = .unaggregated
    ) -> STTWindowAccuracyProbeSample {
        let counts = STTWindowAccuracyProbeStatistics.counts(
            window: window,
            producedCues: producedCues,
            mergedCues: mergedCues,
            hallucinationFilteredCount: hallucinationFilteredCount,
            lowConfidenceThreshold: lowConfidenceThreshold
        )

        lock.lock()
        let previousRevision = jobs[jobID]?[window.index]?.sample.revision
        let revision = previousRevision.map { $0 + 1 } ?? 0
        let sample = STTWindowAccuracyProbeSample(
            engine: engine,
            modelID: modelID,
            windowStrategy: windowStrategy,
            windowSource: windowSource,
            windowDurationSeconds: max(0, windowDurationSeconds),
            vadWindowPolicy: vadWindowPolicy,
            plannedWindowCount: max(0, plannedWindowCount),
            window: window,
            counts: counts,
            mediaDurationSeconds: max(0, mediaDurationSeconds),
            lowConfidenceThreshold: lowConfidenceThreshold,
            decodeContext: decodeContext,
            revision: revision,
            reason: revision == 0 ? "window_publish" : "window_republish"
        )
        var windows = jobs[jobID] ?? [:]
        if windows[window.index] == nil, windows.count >= Self.maximumRetainedWindowsPerJob {
            if let oldest = windows.keys.min() {
                windows.removeValue(forKey: oldest)
            }
        }
        windows[window.index] = RetainedWindow(
            sample: sample,
            producedCues: producedCues,
            mergedCues: mergedCues
        )
        if jobs[jobID] == nil {
            jobOrder.append(jobID)
            while jobOrder.count > Self.maximumRetainedJobs {
                let evicted = jobOrder.removeFirst()
                jobs.removeValue(forKey: evicted)
            }
        }
        jobs[jobID] = windows
        lock.unlock()

        var fields = sample.automationFields
        fields["job_id"] = .string(jobID.uuidString)
        emit(Self.event, fields)
        return sample
    }

    /// A post-pass (Whisper's R2 silence-hallucination filter) removed cues from
    /// windows that were already published. Re-emits one amended record for each
    /// affected window so the boundary/drift analysis sees the final truth.
    @discardableResult
    func noteHallucinationFiltered(
        jobID: UUID,
        droppedCues: [STTWindowAccuracyProbeCue]
    ) -> [STTWindowAccuracyProbeSample] {
        guard !droppedCues.isEmpty else { return [] }

        lock.lock()
        let windows = jobs[jobID] ?? [:]
        lock.unlock()
        guard !windows.isEmpty else { return [] }

        var amended: [STTWindowAccuracyProbeSample] = []
        for index in windows.keys.sorted() {
            guard let retained = windows[index] else { continue }
            let dropsInWindow = droppedCues.filter {
                $0.intersects(start: retained.sample.window.start, end: retained.sample.window.end)
            }
            guard !dropsInWindow.isEmpty else { continue }
            let survivingMerged = retained.mergedCues.filter { merged in
                !dropsInWindow.contains { dropped in
                    dropped.overlaps(merged) && dropped.normalizedText == merged.normalizedText
                }
            }
            amended.append(
                record(
                    jobID: jobID,
                    engine: retained.sample.engine,
                    modelID: retained.sample.modelID,
                    windowStrategy: retained.sample.windowStrategy,
                    windowSource: retained.sample.windowSource,
                    windowDurationSeconds: retained.sample.windowDurationSeconds,
                    vadWindowPolicy: retained.sample.vadWindowPolicy,
                    plannedWindowCount: retained.sample.plannedWindowCount,
                    window: retained.sample.window,
                    producedCues: retained.producedCues,
                    mergedCues: survivingMerged,
                    hallucinationFilteredCount: retained.sample.counts.hallucinationFilteredCount
                        + dropsInWindow.count,
                    mediaDurationSeconds: retained.sample.mediaDurationSeconds,
                    lowConfidenceThreshold: retained.sample.lowConfidenceThreshold,
                    decodeContext: retained.sample.decodeContext
                )
            )
        }
        return amended
    }

    /// End time of the nearest already-recorded window of this job that sits
    /// before `index`. Callers use it to measure the real acoustic overlap
    /// between consecutive windows instead of assuming one.
    func previousWindowEnd(jobID: UUID, before index: Int) -> TimeInterval? {
        lock.lock()
        defer { lock.unlock() }
        guard let windows = jobs[jobID] else { return nil }
        guard let previousIndex = windows.keys.filter({ $0 < index }).max() else { return nil }
        return windows[previousIndex]?.sample.window.end
    }

    /// Releases the retained windows for a finished/cancelled/failed job.
    func finish(jobID: UUID) {
        lock.lock()
        jobs.removeValue(forKey: jobID)
        jobOrder.removeAll { $0 == jobID }
        lock.unlock()
    }

    func reset() {
        lock.lock()
        jobs.removeAll()
        jobOrder.removeAll()
        lock.unlock()
    }
}
