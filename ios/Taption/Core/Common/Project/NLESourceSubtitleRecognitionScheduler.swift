import Foundation

/// Background source-caption recognition scheduler.
///
/// Implements the owner's two decisions for automatic captions on the source
/// structure:
/// - **소스 전체 대상, 보이는 곳 먼저**: every source's `visibleRanges` (what the
///   current cut actually shows and has not been transcribed) is recognized
///   before any `remainderRanges` anywhere, so the editor fills in where the
///   user is looking and the rest of the media follows.
/// - **앱 사용 중 유휴시간에**: work proceeds only through the injected pacing
///   seam. The production pacing waits on `BackgroundAnalysisInteractionGate`
///   (yielding immediately when a touch arrives) and backs off while
///   `AdaptiveResourceGovernor` reports a stressed budget (thermal, low power,
///   memory, backgrounded), which is the same 발열·배터리 policy every other
///   analysis lane obeys.
///
/// Recognition is chunked so progress is durable: each completed chunk is
/// merged into the resident store under the file-priority rule and handed to
/// the persist seam, which writes the partial-coverage asset. A killed or
/// interrupted pass therefore resumes exactly past the persisted coverage —
/// chunks the domain already recognizes are skipped, never re-transcribed.
nonisolated enum NLESourceSubtitleRecognitionPass: String, Sendable {
    case visible
    case remainder
}

/// One source's recognition backlog, taken from
/// `NLESourceSubtitleProjection.PendingRecognition`.
nonisolated struct NLESourceSubtitleRecognitionJob: Equatable, Sendable {
    let sourceKey: String
    let sourceFPS: Double
    let mediaFrameCount: Int
    let visibleRanges: [Range<Int>]
    let remainderRanges: [Range<Int>]

    init?(pending: NLESourceSubtitleProjection.PendingRecognition) {
        guard !pending.isEmpty, pending.mediaFrameCount > 0, !pending.sourceKey.isEmpty else {
            return nil
        }
        sourceKey = pending.sourceKey
        sourceFPS = pending.sourceFPS
        mediaFrameCount = pending.mediaFrameCount
        visibleRanges = pending.visibleRanges
        remainderRanges = pending.remainderRanges
    }

    init(
        sourceKey: String,
        sourceFPS: Double,
        mediaFrameCount: Int,
        visibleRanges: [Range<Int>],
        remainderRanges: [Range<Int>]
    ) {
        self.sourceKey = sourceKey
        self.sourceFPS = sourceFPS
        self.mediaFrameCount = mediaFrameCount
        self.visibleRanges = visibleRanges
        self.remainderRanges = remainderRanges
    }
}

/// One bounded unit of recognition work.
nonisolated struct NLESourceSubtitleRecognitionChunk: Equatable, Sendable {
    let sourceKey: String
    let sourceFPS: Double
    let mediaFrameCount: Int
    let pass: NLESourceSubtitleRecognitionPass
    let frameRange: Range<Int>
}

/// Recognizes ONE source frame range into raw caption entries (source frames,
/// `.automaticRecognition` origin). The production adapter runs the WhisperKit
/// range path; tests inject a deterministic fake.
nonisolated protocol NLESourceSubtitleRangeRecognizing: Sendable {
    func recognizeEntries(
        sourceKey: String,
        sourceFPS: Double,
        frameRange: Range<Int>
    ) async throws -> [NLESourceSubtitleEntry]
}

/// The idle-time seam. `waitBeforeChunk` suspends until the chunk may proceed
/// and reports whether it had to yield to the user at least once (for the
/// interruption log trail).
nonisolated struct NLESourceSubtitleRecognitionPacing: Sendable {
    let waitBeforeChunk: @Sendable (NLESourceSubtitleRecognitionPass) async -> Bool

    /// No waiting — unit tests drive order and interruption explicitly.
    static let immediate = NLESourceSubtitleRecognitionPacing { _ in false }

    /// Production policy:
    /// - visible pass: proceed as soon as no editing interaction is in flight
    ///   (fill what the user is looking at quickly, but never fight a gesture);
    /// - remainder pass: require a continuous idle window AND a non-stressed
    ///   governor budget, re-checking after every back-off so a touch or a
    ///   thermal/low-power/背景 transition parks the pass immediately.
    static func production(
        gate: BackgroundAnalysisInteractionGate = .shared,
        governor: AdaptiveResourceGovernor = .shared,
        remainderIdleNanoseconds: UInt64 = 1_500_000_000,
        stressBackoffNanoseconds: UInt64 = 2_000_000_000
    ) -> NLESourceSubtitleRecognitionPacing {
        NLESourceSubtitleRecognitionPacing { pass in
            var didYield = gate.isInteractionActive
            switch pass {
            case .visible:
                await gate.waitUntilInteractionEnds()
            case .remainder:
                await gate.waitUntilInteractionHasBeenIdle(
                    forNanoseconds: remainderIdleNanoseconds
                )
                while !Task.isCancelled,
                      governor.currentBudget.analysisTaskPriority == .background {
                    didYield = true
                    try? await Task.sleep(nanoseconds: stressBackoffNanoseconds)
                    await gate.waitUntilInteractionHasBeenIdle(
                        forNanoseconds: remainderIdleNanoseconds
                    )
                }
            }
            return didYield
        }
    }
}

/// Pure chunk planner: all visible chunks (job order) first, then all
/// remainder chunks. Deterministic, so tests can pin the order and a resumed
/// run re-plans the identical sequence and skips what coverage already owns.
nonisolated enum NLESourceSubtitleRecognitionPlanner {
    static let defaultChunkDuration: TimeInterval = 30

    static func chunkFrameCount(sourceFPS: Double, chunkDuration: TimeInterval) -> Int {
        let fps = FrameClockSync.normalizeFPS(sourceFPS)
        let duration = chunkDuration.isFinite && chunkDuration > 0
            ? chunkDuration
            : defaultChunkDuration
        return max(1, Int((fps * duration).rounded()))
    }

    static func chunks(
        for jobs: [NLESourceSubtitleRecognitionJob],
        chunkDuration: TimeInterval = defaultChunkDuration
    ) -> [NLESourceSubtitleRecognitionChunk] {
        var visible: [NLESourceSubtitleRecognitionChunk] = []
        var remainder: [NLESourceSubtitleRecognitionChunk] = []
        for job in jobs {
            let chunkFrames = chunkFrameCount(
                sourceFPS: job.sourceFPS,
                chunkDuration: chunkDuration
            )
            visible.append(contentsOf: split(
                ranges: job.visibleRanges,
                job: job,
                pass: .visible,
                chunkFrames: chunkFrames
            ))
            remainder.append(contentsOf: split(
                ranges: job.remainderRanges,
                job: job,
                pass: .remainder,
                chunkFrames: chunkFrames
            ))
        }
        return visible + remainder
    }

    private static func split(
        ranges: [Range<Int>],
        job: NLESourceSubtitleRecognitionJob,
        pass: NLESourceSubtitleRecognitionPass,
        chunkFrames: Int
    ) -> [NLESourceSubtitleRecognitionChunk] {
        var chunks: [NLESourceSubtitleRecognitionChunk] = []
        for range in NLESourceSubtitleDomain.merged(ranges, limit: job.mediaFrameCount) {
            var lower = range.lowerBound
            while lower < range.upperBound {
                let upper = min(lower + chunkFrames, range.upperBound)
                chunks.append(
                    NLESourceSubtitleRecognitionChunk(
                        sourceKey: job.sourceKey,
                        sourceFPS: job.sourceFPS,
                        mediaFrameCount: job.mediaFrameCount,
                        pass: pass,
                        frameRange: lower..<upper
                    )
                )
                lower = upper
            }
        }
        return chunks
    }
}

/// The scheduler engine. `@MainActor` because it owns the resident-store
/// merge; the recognition itself and every wait suspend off the actor.
@MainActor
enum NLESourceSubtitleRecognitionScheduler {
    struct Summary: Equatable, Sendable {
        var plannedChunkCount = 0
        var completedChunkCount = 0
        var skippedChunkCount = 0
        var failedChunkCount = 0
        var yieldedChunkCount = 0
        var adoptedEntryCount = 0
        var recognizedFrameCount = 0
        var wasCancelled = false

        var completionStatus: String {
            if wasCancelled { return "interrupted_resumable" }
            if plannedChunkCount == 0 { return "nothing_pending" }
            if failedChunkCount == 0 { return "ok" }
            return completedChunkCount > 0 || skippedChunkCount > 0
                ? "partial_failure" : "failed"
        }
    }

    /// Runs the planned chunks to completion, cancellation, or exhaustion.
    ///
    /// Per chunk: pacing wait → coverage skip check → recognize → file-priority
    /// merge into `store` → persist seam → progress log. A recognizer failure
    /// abandons that SOURCE's remaining chunks (its runtime is broken; retrying
    /// per chunk would burn battery) while other sources continue.
    @discardableResult
    static func run(
        jobs: [NLESourceSubtitleRecognitionJob],
        chunkDuration: TimeInterval = NLESourceSubtitleRecognitionPlanner.defaultChunkDuration,
        recognizer: any NLESourceSubtitleRangeRecognizing,
        pacing: NLESourceSubtitleRecognitionPacing,
        store: NLESourceSubtitleStore,
        isCurrent: @MainActor () -> Bool = { true },
        persist: @MainActor (String, NLESourceSubtitleDomain) -> Void,
        log: @MainActor (String, [String: AutomationLogValue]) -> Void
    ) async -> Summary {
        let chunks = NLESourceSubtitleRecognitionPlanner.chunks(
            for: jobs,
            chunkDuration: chunkDuration
        )
        var summary = Summary()
        summary.plannedChunkCount = chunks.count
        log(
            "source_subtitle_recognition_started",
            [
                "job_count": .int(jobs.count),
                "chunk_count": .int(chunks.count),
                "visible_frame_count": .int(jobs.reduce(0) { $0 + $1.visibleRanges.reduce(0) { $0 + $1.count } }),
                "remainder_frame_count": .int(jobs.reduce(0) { $0 + $1.remainderRanges.reduce(0) { $0 + $1.count } }),
                "chunk_duration_sec": .double(chunkDuration),
                "status": .string("started")
            ]
        )
        guard !chunks.isEmpty else {
            log(
                "source_subtitle_recognition_completed",
                summaryFields(summary, status: summary.completionStatus)
            )
            return summary
        }

        var failedSourceKeys: Set<String> = []
        for chunk in chunks {
            if Task.isCancelled || !isCurrent() {
                summary.wasCancelled = true
                log(
                    "source_subtitle_recognition_interrupted",
                    chunkFields(chunk).merging([
                        "completed_chunk_count": .int(summary.completedChunkCount),
                        "status": .string("cancelled_resumable")
                    ]) { _, new in new }
                )
                break
            }
            guard !failedSourceKeys.contains(chunk.sourceKey) else { continue }

            let didYield = await pacing.waitBeforeChunk(chunk.pass)
            if didYield {
                summary.yieldedChunkCount += 1
                log(
                    "source_subtitle_recognition_yielded",
                    chunkFields(chunk).merging([
                        "status": .string("resumed_after_interaction")
                    ]) { _, new in new }
                )
            }
            if Task.isCancelled || !isCurrent() {
                summary.wasCancelled = true
                log(
                    "source_subtitle_recognition_interrupted",
                    chunkFields(chunk).merging([
                        "completed_chunk_count": .int(summary.completedChunkCount),
                        "status": .string("cancelled_resumable")
                    ]) { _, new in new }
                )
                break
            }

            // Resume seam: coverage persisted by an earlier run (or filled by
            // the imported file) is never re-transcribed.
            if let resident = store.domain(for: chunk.sourceKey),
               resident.recognizes(chunk.frameRange) {
                summary.skippedChunkCount += 1
                log(
                    "source_subtitle_recognition_chunk_skipped",
                    chunkFields(chunk).merging([
                        "status": .string("already_recognized")
                    ]) { _, new in new }
                )
                continue
            }

            let entries: [NLESourceSubtitleEntry]
            do {
                entries = try await recognizer.recognizeEntries(
                    sourceKey: chunk.sourceKey,
                    sourceFPS: chunk.sourceFPS,
                    frameRange: chunk.frameRange
                )
            } catch is CancellationError {
                summary.wasCancelled = true
                log(
                    "source_subtitle_recognition_interrupted",
                    chunkFields(chunk).merging([
                        "completed_chunk_count": .int(summary.completedChunkCount),
                        "status": .string("cancelled_resumable")
                    ]) { _, new in new }
                )
                break
            } catch {
                summary.failedChunkCount += 1
                failedSourceKeys.insert(chunk.sourceKey)
                log(
                    "source_subtitle_recognition_chunk_failed",
                    chunkFields(chunk).merging([
                        "error": .string(String(describing: error)),
                        "status": .string("source_abandoned")
                    ]) { _, new in new }
                )
                continue
            }

            if Task.isCancelled || !isCurrent() {
                summary.wasCancelled = true
                log(
                    "source_subtitle_recognition_interrupted",
                    chunkFields(chunk).merging([
                        "completed_chunk_count": .int(summary.completedChunkCount),
                        "status": .string("cancelled_resumable")
                    ]) { _, new in new }
                )
                break
            }

            guard let incoming = NLESourceSubtitleIngest.automaticRecognitionDomain(
                entries: entries,
                recognizedRange: chunk.frameRange,
                fps: chunk.sourceFPS,
                mediaFrameCount: chunk.mediaFrameCount
            ) else {
                summary.failedChunkCount += 1
                log(
                    "source_subtitle_recognition_chunk_failed",
                    chunkFields(chunk).merging([
                        "error": .string("invalid_partial_domain"),
                        "status": .string("chunk_dropped")
                    ]) { _, new in new }
                )
                continue
            }

            let existing = store.domain(for: chunk.sourceKey)
            let (merged, outcome) = NLESourceSubtitleIngest.promotingAutomaticRecognition(
                existing: existing,
                incoming: incoming
            )
            let adopted: Int
            switch outcome {
            case .stored(let count):
                adopted = count
            case .extended(let addedEntryCount, _):
                adopted = addedEntryCount
            case .replaced(let count):
                adopted = count
            case .ignored:
                adopted = 0
            }
            if case .ignored = outcome {
                summary.skippedChunkCount += 1
            } else {
                // The pre-merged domain always covers every previously
                // recognized range, so the store's fail-closed promote installs
                // it verbatim.
                store.promote(merged, for: chunk.sourceKey)
                persist(chunk.sourceKey, merged)
                summary.completedChunkCount += 1
                summary.adoptedEntryCount += adopted
            }
            let residentAfter = store.domain(for: chunk.sourceKey)
            summary.recognizedFrameCount = max(
                summary.recognizedFrameCount,
                residentAfter?.recognizedFrameCount ?? 0
            )
            log(
                "source_subtitle_recognition_progress",
                chunkFields(chunk).merging([
                    "outcome": .string(outcome.label),
                    "adopted_entry_count": .int(adopted),
                    "recognized_frame_count": .int(residentAfter?.recognizedFrameCount ?? 0),
                    "media_frame_count": .int(chunk.mediaFrameCount),
                    "fully_recognized": .bool(residentAfter?.isFullyRecognized ?? false),
                    "status": .string("ok")
                ]) { _, new in new }
            )
        }

        log(
            "source_subtitle_recognition_completed",
            summaryFields(summary, status: summary.completionStatus)
        )
        return summary
    }

    private static func chunkFields(
        _ chunk: NLESourceSubtitleRecognitionChunk
    ) -> [String: AutomationLogValue] {
        [
            "source_digest": .string(
                AISSProjectSourceSubtitleAssetStore.digest(chunk.sourceKey)
            ),
            "pass": .string(chunk.pass.rawValue),
            "chunk_start_frame": .int(chunk.frameRange.lowerBound),
            "chunk_end_frame": .int(chunk.frameRange.upperBound)
        ]
    }

    private static func summaryFields(
        _ summary: Summary,
        status: String
    ) -> [String: AutomationLogValue] {
        [
            "planned_chunk_count": .int(summary.plannedChunkCount),
            "completed_chunk_count": .int(summary.completedChunkCount),
            "skipped_chunk_count": .int(summary.skippedChunkCount),
            "failed_chunk_count": .int(summary.failedChunkCount),
            "yielded_chunk_count": .int(summary.yieldedChunkCount),
            "adopted_entry_count": .int(summary.adoptedEntryCount),
            "recognized_frame_count": .int(summary.recognizedFrameCount),
            "cancelled": .bool(summary.wasCancelled),
            "status": .string(status)
        ]
    }
}
