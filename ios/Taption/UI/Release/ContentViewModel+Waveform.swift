import Foundation
import Combine
import AVFoundation
import Photos
import os

/// Main-actor mirror of the last `nle_waveform_decode_counts` field set emitted at
/// the waveform-visible milestone. The production diagnostic writes to the
/// app-wide automation log (which accumulates across relaunches); this mirror lets
/// a DEBUG beta device-test plan re-emit the exact same real decoder-boundary
/// evidence into its own per-launch proof log. Reset per media-load session.
@MainActor
final class NLEWaveformDecodeCountsMirror {
    static let shared = NLEWaveformDecodeCountsMirror()
    var lastFields: [String: AutomationLogValue]?
    /// The media-load-session generation that produced `lastFields`, so a beta
    /// device-test plan can prove the decode-boundary evidence belongs to THIS
    /// load generation (never a stale prior load) before it completes.
    var lastGeneration: Int?
    /// The waveform request id that produced `lastFields`. The (generation,
    /// requestID) pair — not the generation alone — identifies the exact production
    /// request, so a beta device-test plan can prove the decode-boundary evidence
    /// and the waveform terminal describe the SAME request within a generation
    /// (never an earlier source/placeholder/composition/retry request cross-assembled
    /// with a later one).
    var lastRequestID: UUID?
    func reset() {
        lastFields = nil
        lastGeneration = nil
        lastRequestID = nil
    }
}

/// Main-actor mirror of the real production `waveform_loaded` terminals, one entry
/// per completed load generation. Unlike the decode-counts mirror (which keeps only
/// the last field set), this preserves the ordered list of terminals so a DEBUG
/// beta device-test plan can prove, from the actual production apply site, that the
/// initial project-open load and a later real project-switch load are two DISTINCT
/// terminals — never a single synthesized proof-only marker. Each terminal carries
/// the media-load-session generation that produced it so the plan can correlate a
/// specific load to its terminal instead of counting markers.
@MainActor
final class NLEWaveformTerminalMirror {
    struct Terminal {
        let generation: Int
        /// The waveform request id that produced this terminal. The exact
        /// (generation, requestID) pair identifies the production request, so the
        /// plan correlates a terminal to its decode-boundary counts by both — never
        /// by generation alone (multiple source/placeholder/composition/retry
        /// requests can share one generation).
        let requestID: UUID
        let peakCount: Int
        let state: String
        let cacheSource: String
    }
    static let shared = NLEWaveformTerminalMirror()
    private(set) var terminals: [Terminal] = []
    func record(generation: Int, requestID: UUID, peakCount: Int, state: String, cacheSource: String) {
        terminals.append(
            Terminal(generation: generation, requestID: requestID, peakCount: peakCount, state: state, cacheSource: cacheSource)
        )
        // Bounded ring so normal app usage cannot grow this without limit; the
        // beta plan only ever inspects the two terminals of its own session pair.
        if terminals.count > 32 {
            terminals.removeFirst(terminals.count - 32)
        }
    }
    func reset() { terminals.removeAll() }
}

/// Pure, side-effect-free decision for the project-open waveform A/B plan's
/// completion. The production terminal for a load generation is reached only when
/// BOTH the real `waveform_loaded` terminal (matched by generation) and its paired
/// decoder-boundary counts (same generation) are present. The waveform-visible UI
/// milestone — which a warm cached preview reaches early — is intentionally NOT part
/// of this predicate, so the plan waits for the production terminal and never
/// completes at the preview. Extracted so the ordering can be unit-tested against a
/// simulated cached-preview → visible → terminal timeline without a device.
enum ProjectOpenWaveformABTerminalGate {
    /// Identity of one mirrored production terminal: its media-load generation and
    /// the waveform request id that produced it.
    struct TerminalIdentity: Equatable {
        let generation: Int
        let requestID: UUID
    }

    /// The production terminal for a load generation is reached only when the paired
    /// decoder-boundary counts are present for THIS generation AND a real
    /// `waveform_loaded` terminal exists whose EXACT (generation, requestID) pair
    /// equals the decode counts' (generation, requestID). Correlating by generation
    /// alone would let an earlier source/placeholder/composition/retry terminal be
    /// cross-assembled with a later request's decode counts inside the same
    /// generation; requiring the exact request id closes that.
    static func productionTerminalReached(
        requiredGeneration: Int,
        terminals: [TerminalIdentity],
        decodeCountsGeneration: Int?,
        decodeCountsRequestID: UUID?,
        decodeCountsPresent: Bool
    ) -> Bool {
        guard decodeCountsPresent,
              decodeCountsGeneration == requiredGeneration,
              let requestID = decodeCountsRequestID else {
            return false
        }
        return terminals.contains {
            $0.generation == requiredGeneration && $0.requestID == requestID
        }
    }
}

/// Off-main-actor outcome of the NLE composition waveform source-reuse task, so
/// all validation / synthesis crosses back to the main actor as a single
/// `Sendable` value the publisher switches on (C3).
nonisolated enum NLESourceReuseOutcome: Sendable {
    case synthesized(NLECompositionWaveformSynthesizer.Synthesis)
    /// The source peaks were neither resident nor obtainable from an in-flight
    /// extraction (a true miss or an empty / no-audio source) — decode instead.
    case missingSource(wasInFlight: Bool)
    /// Synthesis was rejected for a precise reason (overlap, missing, degenerate,
    /// multi-instance, conservative-buckets) — decode instead.
    case rejected(String)
    /// The reuse was cancelled (project switch / supersede) before or during the
    /// off-main source await or synthesis (F2/F7). It neither publishes nor
    /// schedules a decode; it only claims its single terminal.
    case cancelled(phase: String)
}

/// Identity + kind of the task currently occupying `waveformLoadTask` (F1). The
/// ownership-transfer path keys off `kind` so it can only ever hand a genuine
/// primary raw-source extraction to the composition reuse waiter.
nonisolated enum NLEWaveformTaskKind: String, Equatable, Sendable {
    /// A decode of the primary source media itself (its peaks are what the
    /// composition reuse synthesizes from). The only kind eligible for transfer.
    case primarySource
    /// A decode of the assembled multisource *composition* audio (e.g. the
    /// full-decode fallback a reuse miss/rejection scheduled). Never transferable
    /// as source peaks — doing so would corrupt trim/reorder/gap mapping.
    case composition
    /// A decode of a plain file-URL source.
    case file
    /// Any other waveform decode with no reuse-relevant identity.
    case other
}

/// Provenance snapshot stored alongside `waveformLoadTask` so ownership transfer
/// validates the *actual* source/cache identity of the in-flight decode instead
/// of adopting whatever task happens to be in the slot.
nonisolated struct NLEWaveformTaskProvenance: Equatable, Sendable {
    let requestID: UUID
    let sourceID: String
    let cacheKey: String?
    let kind: NLEWaveformTaskKind
}

/// Per-attempt terminal token for a source-reuse generation (P1-3). One latch is
/// created when a reuse arms, stored in `nleSourceReuseTerminalLatches` and
/// captured by that generation's own task. `claim()` returns `true` exactly once;
/// because the running task holds a strong reference to its latch, the terminal
/// state cannot be pruned/evicted before the task acknowledges — so a very late
/// completion recognizes its own already-claimed terminal instead of minting a
/// fresh one. Main-actor confined (only touched from `@MainActor` reuse helpers).
@MainActor final class NLEReuseTerminalLatch {
    private(set) var isClaimed = false

    /// Claims the single terminal for this attempt. `true` the first time only.
    func claim() -> Bool {
        guard !isClaimed else { return false }
        isClaimed = true
        return true
    }
}

/// Per-attempt monotonic timing state for a source-reuse generation (P1-1). One
/// state is created when a reuse arms (owning the reuse-start uptime), stored in
/// `nleSourceReuseTimingStates` and *captured by that generation's own task*. The
/// task stamps each stage boundary (source-await start/elapsed, synthesis
/// start/elapsed) off the main actor as it progresses; a synchronous
/// cancel/supersede winner reads the live snapshot on the main actor and logs the
/// real `source_await_elapsed_ms`, `synthesis_elapsed_ms` (with an explicit
/// `*_stage_started` flag and 0 when a stage never began) and
/// `end_to_end_elapsed_ms` instead of dropping timing. Lock-guarded and
/// `@unchecked Sendable` so the off-main task writer and the main-actor reader
/// never race — no extra main-actor hop per stage. The winner claims the single
/// terminal, so the later finalizer never double-logs.
final class NLEReuseTimingState: @unchecked Sendable {
    private let lock = NSLock()
    /// Monotonic reuse-start baseline (never mutated after init).
    let startedUptime: TimeInterval
    private var storedSourceAwaitStartedUptime: TimeInterval?
    private var storedSourceAwaitElapsedMilliseconds: Int?
    private var storedSynthesisStartedUptime: TimeInterval?
    private var storedSynthesisElapsedMilliseconds: Int?

    init(startedUptime: TimeInterval) {
        self.startedUptime = startedUptime
    }

    func markSourceAwaitStarted(_ uptime: TimeInterval) {
        lock.lock(); storedSourceAwaitStartedUptime = uptime; lock.unlock()
    }
    func markSourceAwaitElapsed(_ milliseconds: Int) {
        lock.lock(); storedSourceAwaitElapsedMilliseconds = milliseconds; lock.unlock()
    }
    func markSynthesisStarted(_ uptime: TimeInterval) {
        lock.lock(); storedSynthesisStartedUptime = uptime; lock.unlock()
    }
    func markSynthesisElapsed(_ milliseconds: Int) {
        lock.lock(); storedSynthesisElapsedMilliseconds = milliseconds; lock.unlock()
    }

    /// Immutable snapshot of the current stage timing for the synchronous winner.
    func snapshot() -> NLEReuseTimingSnapshot {
        lock.lock(); defer { lock.unlock() }
        return NLEReuseTimingSnapshot(
            startedUptime: startedUptime,
            sourceAwaitStartedUptime: storedSourceAwaitStartedUptime,
            sourceAwaitElapsedMilliseconds: storedSourceAwaitElapsedMilliseconds,
            synthesisStartedUptime: storedSynthesisStartedUptime,
            synthesisElapsedMilliseconds: storedSynthesisElapsedMilliseconds
        )
    }
}

/// Immutable snapshot of a reuse attempt's raw stage timing (P1-1). Pure input to
/// `ContentViewModel.nleReuseSynchronousTiming` so the synchronous-winner field
/// computation is unit-testable without a live model or a real clock.
nonisolated struct NLEReuseTimingSnapshot: Equatable, Sendable {
    let startedUptime: TimeInterval
    let sourceAwaitStartedUptime: TimeInterval?
    let sourceAwaitElapsedMilliseconds: Int?
    let synthesisStartedUptime: TimeInterval?
    let synthesisElapsedMilliseconds: Int?
}

/// Terminal timing a synchronous cancel/supersede winner logs (P1-1). A finished
/// stage reports its recorded elapsed; an in-progress stage reports the live
/// `now − stageStart`; an unstarted stage reports `0` with `stageStarted == false`.
/// Every field is nonnegative and each stage elapsed is `≤ endToEnd` (ordered),
/// because each stage began at/after the reuse start and cannot outlast it.
nonisolated struct NLEReuseSynchronousTiming: Equatable, Sendable {
    let endToEndElapsedMilliseconds: Int
    let sourceAwaitElapsedMilliseconds: Int
    let sourceAwaitStageStarted: Bool
    let synthesisElapsedMilliseconds: Int
    let synthesisStageStarted: Bool
}

struct WaveformProgressApplicationState: Equatable {
    // Relaxed with WaveformProgressPublishPolicy: partial waveforms apply
    // early and often so the track fills in visibly instead of appearing
    // only when extraction completes.
    // Matches WaveformProgressPublishPolicy (24 publishes / >=0.5s spacing):
    // an apply cap below the publish cap burned full low-res cache builds on
    // publishes the main actor then dropped, and the equal 500ms spacing lost
    // boundary races.
    static let maximumProgressLogCount = WaveformProgressPublishPolicy.maximumPublishCount
    static let minimumElapsedDeltaMilliseconds = 400

    private(set) var requestID: UUID?
    private(set) var loggedProgressCount = 0
    private(set) var lastLoggedElapsedMilliseconds = -2_000

    mutating func reset(for requestID: UUID? = nil) {
        self.requestID = requestID
        loggedProgressCount = 0
        lastLoggedElapsedMilliseconds = -Self.minimumElapsedDeltaMilliseconds
    }

    mutating func shouldRecordProgress(requestID incomingRequestID: UUID, elapsedMilliseconds: Int) -> Bool {
        if requestID != incomingRequestID {
            reset(for: incomingRequestID)
        }
        guard loggedProgressCount < Self.maximumProgressLogCount else {
            return false
        }
        let elapsed = max(0, elapsedMilliseconds)
        guard loggedProgressCount == 0 ||
                elapsed - lastLoggedElapsedMilliseconds >= Self.minimumElapsedDeltaMilliseconds else {
            return false
        }
        loggedProgressCount += 1
        lastLoggedElapsedMilliseconds = elapsed
        return true
    }
}

// MARK: - Extension
extension ContentViewModel {
        func handleContinuedAnalysisExpiration() {
            if whisperUserRecognitionTask != nil {
                stopWhisperRecognition()
            }
            cancelBackgroundCutBoundaryDetection(reason: "continued_processing_expired")
            cancelWaveformLoad(resetState: false)
            logAutomation(
                "continued_analysis_runtime_cancelled_after_expiration",
                fields: ["status": .string("cancelled")]
            )
        }

        func reloadWaveformSpeechRegionsForCurrentMedia() {
            reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
        }

        func reloadWaveformSpeechRegionsForCurrentMedia(reason: WaveformSpeechRegionReloadReason) {
            waveformSpeechRanges = []
            waveformSpeechRegionSession.cancel(resetRequestID: true)
            waveformSpeechRegionLoadState = .idle
            resetWaveformSpeechRegionDisplayProgress()
            logAutomation(
                "waveform_speech_region_manual_required",
                fields: [
                    "reason": .string("\(reason)"),
                    "status": .string("idle_until_explicit_vad")
                ]
            )
        }

        func startManualWaveformSpeechRegionDetection(reason: WaveformSpeechRegionReloadReason = .settingsChange) {
            waveformSpeechRanges = []
            guard editorInterfaceSettings.waveformVADEnabled else {
                waveformSpeechRegionSession.cancel(resetRequestID: true)
                waveformSpeechRegionLoadState = .idle
                resetWaveformSpeechRegionDisplayProgress()
                return
            }

            ContinuedAnalysisTaskCoordinator.shared.begin(
                components: [.vad, .videoCutAnalysis]
            )

            if let runtimeOverrides = loadedMediaRuntimeOverrides,
               runtimeOverrides.prefersPlayerAssetWaveformReload,
               let asset = player?.currentItem?.asset,
               let sourceID = runtimeOverrides.waveformSourceID {
                let requestID = waveformSpeechRegionSession.beginRequest()
                waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
                startManualVADCutBoundaryDetectionIfPossible(
                    asset: asset,
                    sourceName: sourceID,
                    requestID: requestID,
                    reason: reason
                )
                scheduleWaveformSpeechRegionLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: runtimeOverrides.waveformCacheKey,
                    requestID: requestID,
                    reason: reason
                )
                return
            }

            if let selectedVideoURL {
                let requestID = waveformSpeechRegionSession.beginRequest()
                waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
                startManualVADCutBoundaryDetectionIfPossible(
                    asset: AVURLAsset(url: selectedVideoURL),
                    sourceName: AutomationLogger.pathTail(selectedVideoURL),
                    requestID: requestID,
                    reason: reason
                )
                scheduleWaveformSpeechRegionLoad(
                    from: selectedVideoURL,
                    requestID: requestID,
                    reason: reason
                )
                return
            }

            guard let asset = player?.currentItem?.asset else {
                waveformSpeechRegionSession.cancel(resetRequestID: true)
                ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
                ContinuedAnalysisTaskCoordinator.shared.finish(.videoCutAnalysis, success: false)
                return
            }

            let requestID = waveformSpeechRegionSession.beginRequest()
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            let sourceID = selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName
            startManualVADCutBoundaryDetectionIfPossible(
                asset: asset,
                sourceName: sourceID,
                requestID: requestID,
                reason: reason
            )
            scheduleWaveformSpeechRegionLoad(
                from: asset,
                sourceID: sourceID,
                cacheKey: selectedPhotoLibraryVideoIdentifier,
                requestID: requestID,
                reason: reason
            )
        }

        func startManualVADCutBoundaryDetectionIfPossible(
            asset: AVAsset?,
            sourceName: String,
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason
        ) {
            cancelBackgroundCutBoundaryDetection(reason: "manual_vad_scan_started")
            let detectionSource = "manual_vad_provisional_detection"
            let totalFrames = max(0, videoState.totalFrames)
            let duration = videoState.durationFrameTime
            guard let asset, totalFrames > 1, duration > 0 else {
                cutBoundaryDetectionLastStatus = "manual_vad_skipped"
                cutBoundaryDetectionLastSampleCount = 0
                logAutomation(
                    "cut_boundary_manual_vad_scan_skipped",
                    fields: [
                        "source": .string(detectionSource),
                        "source_name": .string(sourceName),
                        "reason": .string("\(reason)"),
                        "total_frames": .int(totalFrames),
                        "status": .string("missing_asset_or_empty_timeline")
                    ]
                )
                ContinuedAnalysisTaskCoordinator.shared.finish(.videoCutAnalysis, success: false)
                return
            }

            cutBoundaryDetectionLastStatus = "manual_vad_started"
            cutBoundaryDetectionLastSampleCount = 0
            let fps = videoState.normalizedFPS
            // Manual-VAD ran, so the speech regions are available: pass them so a
            // real cut on a pause survives the visual same-scene veto.
            let speechRanges = waveformSpeechRanges
            cutBoundaryDetectionTask = Task(
                priority: AdaptiveResourceGovernor.shared.currentBudget.analysisTaskPriority
            ) { [weak self] in
                await MainActor.run { [weak self] in
                    guard let self,
                          self.waveformSpeechRegionSession.matches(requestID)
                    else { return }
                    self.logAutomation(
                        "cut_boundary_manual_vad_scan_started",
                        fields: [
                            "source": .string(detectionSource),
                            "source_name": .string(sourceName),
                            "reason": .string("\(reason)"),
                            "total_frames": .int(totalFrames),
                            "fps": .double(fps),
                            "duration_sec": .double(duration)
                        ]
                    )
                }
                guard !Task.isCancelled else { return }
                let result = await VideoCutBoundaryBackgroundDetector.detect(
                    in: asset,
                    fps: fps,
                    totalFrames: totalFrames,
                    duration: duration,
                    speechRanges: speechRanges
                )
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    guard self.waveformSpeechRegionSession.matches(requestID),
                          self.videoState.totalFrames == totalFrames
                    else {
                        self.cutBoundaryDetectionLastStatus = "manual_vad_stale"
                        self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                        self.cutBoundaryDetectionTask = nil
                        self.logAutomation(
                            "cut_boundary_manual_vad_scan_stale",
                            fields: [
                                "source": .string(detectionSource),
                                "source_name": .string(sourceName),
                                "detected_frame_count": .int(result.frames.count),
                                "sample_count": .int(result.sampleCount),
                                "status": .string("stale_result_ignored")
                            ]
                        )
                        ContinuedAnalysisTaskCoordinator.shared.finish(
                            .videoCutAnalysis,
                            success: false
                        )
                        return
                    }

                    let previousExactCount = self.timelineCutBoundaryCandidates.exactCount
                    let previousExactFrames = self.timelineCutBoundaryCandidates.exactFrames
                    let confirmedFrames = result.confirmedFrames
                    let refinePendingFrames = result.refinePendingFrames
                    let rejectedResults = result.rejectedResults
                    for verification in result.verificationResults {
                        var fields: [String: AutomationLogValue] = [
                            "source": .string("manual_vad_precise_detection"),
                            "detector_stage": .string("follower"),
                            "source_name": .string(sourceName),
                            "status": .string(verification.status.rawValue),
                            "timeline_frame": .int(verification.frame),
                            "provisional_frame": .int(verification.provisionalFrame),
                            "timeline_sec": .double(verification.timelineSeconds),
                            "source_fps": .double(fps),
                            "total_frames": .int(totalFrames)
                        ]
                        if let rejectionReason = verification.rejectionReason {
                            fields["rejection_reason"] = .string(rejectionReason.rawValue)
                        }
                        self.logAutomation("cut_boundary_manual_vad_candidate_verified", fields: fields)
                    }
                    let verifiedCandidates = confirmedFrames.map {
                        TimelineCutBoundaryCandidate(frame: $0, kind: .exact)
                    } + refinePendingFrames.map {
                        TimelineCutBoundaryCandidate(frame: $0, kind: .detected)
                    }
                    let store = self.timelineCutBoundaryCandidates.merging(
                        verifiedCandidates,
                        totalFrames: totalFrames
                    )
                    let preservedExistingExactFrames = previousExactFrames.isSubset(of: store.exactFrames)
                    self.timelineCutBoundaryCandidates = store
                    self.refreshCutBoundaryUnsavedChanges()
                    // vad-auto-split-clips (owner "vad 진행시 클립 컷 경계 자동 생성"):
                    // split at every DETECTED cut boundary, not only the audio-
                    // confirmed ones. On same-scene / talking-head footage the visual
                    // same-scene veto rejects every detected cut (confirmed=0), so
                    // gating on confirmedFrames produced no splits at all. The owner
                    // wants the detected cuts as clip boundaries and can merge any
                    // unwanted one with clip-join. Frames already on a boundary are
                    // skipped, so a re-scan does not duplicate splits.
                    // auto-cut toggle (VAD 하단 "자동 컷 경계"): only split clips at
                    // detected cuts during a VAD run when the owner has opted in;
                    // otherwise VAD only produces speech regions.
                    let autoSplitFrames = result.frames.isEmpty ? confirmedFrames : result.frames
                    if self.autoCutBoundaryDuringVADEnabled, !autoSplitFrames.isEmpty {
                        self.autoSplitNLETimelineAtConfirmedCutBoundaries(autoSplitFrames)
                    }
                    let detectedFramesWereFound = !result.frames.isEmpty
                    let verifiedFramesWereMerged = !verifiedCandidates.isEmpty
                    let completionStatus: String
                    if !detectedFramesWereFound {
                        completionStatus = "empty_no_detected_cuts"
                    } else if verifiedFramesWereMerged {
                        completionStatus = "ok"
                    } else {
                        completionStatus = "rejected_no_confirmed_cuts"
                    }
                    self.cutBoundaryDetectionLastStatus = "manual_vad_\(completionStatus)"
                    self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                    self.logAutomation(
                        "cut_boundary_manual_vad_scan_completed",
                        fields: [
                            "source": .string(detectionSource),
                            "source_name": .string(sourceName),
                            "reason": .string("\(reason)"),
                            "detected_frame_count": .int(result.frames.count),
                            "confirmed_frame_count": .int(confirmedFrames.count),
                            "refine_pending_frame_count": .int(refinePendingFrames.count),
                            "rejected_frame_count": .int(rejectedResults.count),
                            "sample_count": .int(result.sampleCount),
                            "verification_sample_count": .int(result.verificationSampleCount),
                            "elapsed_sec": .double(result.durationSeconds),
                            "status": .string(completionStatus)
                        ]
                    )
                    self.logAutomation(
                        "cut_boundary_candidate_store_updated",
                        fields: [
                            "source": .string(detectionSource),
                            "status": .string(completionStatus),
                            "total_frames": .int(totalFrames),
                            "candidate_count": .int(store.count),
                            "cut_exact_candidate_count": .int(store.exactCount),
                            "cut_detected_candidate_count": .int(store.detectedCount),
                            "confirmed_frame_count": .int(confirmedFrames.count),
                            "refine_pending_frame_count": .int(refinePendingFrames.count),
                            "rejected_frame_count": .int(rejectedResults.count),
                            "sample_count": .int(result.sampleCount),
                            "verification_sample_count": .int(result.verificationSampleCount),
                            "preserved_existing_exact_candidates": .bool(store.exactCount >= previousExactCount),
                            "preserved_existing_exact_candidate_frames": .bool(preservedExistingExactFrames),
                            "immutable_candidate_array": .bool(true)
                        ]
                    )
                    self.cutBoundaryDetectionTask = nil
                    ContinuedAnalysisTaskCoordinator.shared.finish(
                        .videoCutAnalysis,
                        success: true
                    )
                }
            }
        }

        /// Resolves the primary source asset for analysis the same way manual VAD
        /// does (player-override → file URL → player item), returning it with a
        /// display name for logging.
        private func resolvedPrimaryAnalysisAsset() -> (asset: AVAsset, sourceName: String)? {
            if let runtimeOverrides = loadedMediaRuntimeOverrides,
               runtimeOverrides.prefersPlayerAssetWaveformReload,
               let asset = player?.currentItem?.asset,
               let sourceID = runtimeOverrides.waveformSourceID {
                return (asset, sourceID)
            }
            if let selectedVideoURL {
                return (AVURLAsset(url: selectedVideoURL), AutomationLogger.pathTail(selectedVideoURL))
            }
            if let asset = player?.currentItem?.asset {
                return (asset, selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName)
            }
            return nil
        }

        /// Standalone "클립 분석" (clip analysis): frame-precise video-cut detection
        /// decoupled from speech VAD (owner V1). Runs the precise detector, then
        /// splits the NLE timeline at every refined cut boundary.
        @discardableResult
        func startVideoClipAnalysisDetection(
            prefersMaximumPerformance: Bool = false,
            resetsExistingSplits: Bool = true
        ) -> Bool {
            let thermalState = ProcessInfo.processInfo.thermalState
            let memoryStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            let allowsMaximumPerformance = prefersMaximumPerformance
                && thermalState != .serious
                && thermalState != .critical
                && memoryStage.lowercased() != "critical"
            if cutBoundaryDetectionTask != nil,
               cutBoundaryDetectionLastStatus == "clip_analysis_started" {
                logAutomation(
                    "clip_analysis_scan_reused",
                    fields: [
                        "source": .string("clip_analysis_precise_detection"),
                        "performance_mode": .string(
                            allowsMaximumPerformance ? "concurrent_max" : "adaptive_safe"
                        ),
                        "status": .string("already_running")
                    ]
                )
                return true
            }
            cancelBackgroundCutBoundaryDetection(reason: "clip_analysis_started")
            // clip-analysis-fresh-rerun: re-running is a "detect from scratch" action,
            // so collapse any existing cut splits first. Otherwise every refined frame
            // already sits on a boundary and the min-distance guard skips them all —
            // a re-run appeared to do nothing (owner V-3: "재실행 해도 뭐 변화 없음").
            let didResetSplits = resetsExistingSplits
                ? resetNLETimelineToSingleClipForFreshVAD()
                : false
            let detectionSource = "clip_analysis_precise_detection"
            let totalFrames = max(0, videoState.totalFrames)
            let duration = videoState.durationFrameTime
            guard let resolved = resolvedPrimaryAnalysisAsset(), totalFrames > 1, duration > 0 else {
                cutBoundaryDetectionLastStatus = "clip_analysis_skipped"
                cutBoundaryDetectionLastSampleCount = 0
                logAutomation(
                    "clip_analysis_scan_skipped",
                    fields: [
                        "source": .string(detectionSource),
                        "total_frames": .int(totalFrames),
                        "status": .string("missing_asset_or_empty_timeline")
                    ]
                )
                return false
            }

            let asset = resolved.asset
            let sourceName = resolved.sourceName
            let fps = videoState.normalizedFPS
            let speechRanges = waveformSpeechRanges
            cutBoundaryDetectionLastStatus = "clip_analysis_started"
            cutBoundaryDetectionLastSampleCount = 0
            logAutomation(
                "clip_analysis_scan_started",
                fields: [
                    "source": .string(detectionSource),
                    "source_name": .string(sourceName),
                    "total_frames": .int(totalFrames),
                    "fps": .double(fps),
                    "duration_sec": .double(duration),
                    "did_reset_existing_splits": .bool(didResetSplits),
                    "precision_step": .int(clipAnalysisPrecisionStep),
                    "performance_mode": .string(
                        allowsMaximumPerformance ? "concurrent_max" : "adaptive_safe"
                    ),
                    "concurrent_auto_caption": .bool(prefersMaximumPerformance),
                    "thermal_state": .int(Int(thermalState.rawValue)),
                    "memory_pressure_stage": .string(memoryStage)
                ]
            )
            ContinuedAnalysisTaskCoordinator.shared.begin(components: [.videoCutAnalysis])
            clipAnalysisProgress = 0
            beginProgressiveClipAnalysisEditBatch()
            let precisionStep = clipAnalysisPrecisionStep
            let analysisPriority: TaskPriority = allowsMaximumPerformance
                ? .userInitiated
                : AdaptiveResourceGovernor.shared.currentBudget.analysisTaskPriority
            let initialClipCount = nleTimelineClips.count
            let owner = WeakCutAnalysisOwner(self)
            cutBoundaryDetectionTask = Task(
                priority: analysisPriority
            ) {
                guard !Task.isCancelled else { return }
                let result = await VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts(
                    in: asset,
                    fps: fps,
                    totalFrames: totalFrames,
                    duration: duration,
                    precisionStep: precisionStep,
                    speechRanges: speechRanges,
                    taskPriority: analysisPriority,
                    onProgress: { fraction in
                        Task { @MainActor in
                            owner.value?.clipAnalysisProgress = min(1, max(0, fraction))
                            ContinuedAnalysisTaskCoordinator.shared.update(
                                .videoCutAnalysis,
                                progress: fraction
                            )
                        }
                    },
                    onResolvedBoundary: { frame, boundaryIndex in
                        await MainActor.run {
                            guard let self = owner.value,
                                  !Task.isCancelled,
                                  self.videoState.totalFrames == totalFrames
                            else { return }
                            self.timelineCutBoundaryCandidates = self.timelineCutBoundaryCandidates.merging(
                                [TimelineCutBoundaryCandidate(frame: frame, kind: .exact)],
                                totalFrames: totalFrames
                            )
                            self.refreshCutBoundaryUnsavedChanges()
                            let boundaryApplication = self.applyProgressiveClipAnalysisBoundary(frame)
                            self.logAutomation(
                                "clip_analysis_boundary_applied_progressively",
                                fields: [
                                    "source": .string(detectionSource),
                                    "source_name": .string(sourceName),
                                    "boundary_index": .int(boundaryIndex),
                                    "timeline_frame": .int(frame),
                                    "timeline_sec": .double(
                                        FrameTimeQuantizer.time(for: frame, fps: fps)
                                    ),
                                    "split_applied": .bool(boundaryApplication.splitCount > 0),
                                    "clip_count_after": .int(self.nleTimelineClips.count),
                                    "subtitle_alignment_published": .bool(
                                        boundaryApplication.didPublishSubtitleAlignment
                                    ),
                                    "subtitle_source_revision_after": .int(
                                        boundaryApplication.subtitleSourceRevisionAfter
                                    ),
                                    "reconciled_existing_clip_boundary": .bool(
                                        boundaryApplication.reconciledExistingClipBoundary
                                    ),
                                    "status": .string("displayed")
                                ]
                            )
                        }
                    }
                )
                await MainActor.run {
                    guard let self = owner.value else { return }
                    self.clipAnalysisProgress = nil
                    guard self.videoState.totalFrames == totalFrames else {
                        self.cancelProgressiveClipAnalysisEditBatch(reason: "stale_video")
                        self.cutBoundaryDetectionLastStatus = "clip_analysis_stale"
                        self.cutBoundaryDetectionTask = nil
                        ContinuedAnalysisTaskCoordinator.shared.finish(
                            .videoCutAnalysis,
                            success: false
                        )
                        return
                    }
                    let refinedFrames = result.frames
                    let verifiedCandidates = refinedFrames.map {
                        TimelineCutBoundaryCandidate(frame: $0, kind: .exact)
                    }
                    self.timelineCutBoundaryCandidates = self.timelineCutBoundaryCandidates.merging(
                        verifiedCandidates,
                        totalFrames: totalFrames
                    )
                    self.refreshCutBoundaryUnsavedChanges()
                    // Progressive callbacks normally applied every split already;
                    // this final pass only reconciles a callback skipped by
                    // cancellation/stale-state timing and is duplicate-safe.
                    _ = self.autoSplitNLETimelineAtConfirmedCutBoundaries(
                        refinedFrames,
                        defersExpensiveMediaRefresh: true
                    )
                    self.completeProgressiveClipAnalysisEditBatch(
                        focusFrame: refinedFrames.last
                    )
                    let splitCount = max(0, self.nleTimelineClips.count - initialClipCount)
                    for (index, frame) in refinedFrames.enumerated() {
                        self.logAutomation(
                            "clip_analysis_boundary_detected",
                            fields: [
                                "source": .string(detectionSource),
                                "source_name": .string(sourceName),
                                "source_fps": .double(fps),
                                "precision_step": .int(precisionStep),
                                "boundary_index": .int(index),
                                "timeline_frame": .int(frame),
                                "timeline_sec": .double(
                                    FrameTimeQuantizer.time(for: frame, fps: fps)
                                ),
                                "status": .string("confirmed")
                            ]
                        )
                    }
                    let status = refinedFrames.isEmpty ? "empty_no_cuts" : "ok"
                    self.cutBoundaryDetectionLastStatus = "clip_analysis_\(status)"
                    self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                    self.logAutomation(
                        "clip_analysis_scan_completed",
                        fields: [
                            "source": .string(detectionSource),
                            "source_name": .string(sourceName),
                            "refined_frame_count": .int(refinedFrames.count),
                            "applied_split_count": .int(splitCount),
                            "coarse_sample_count": .int(result.sampleCount),
                            "fine_sample_count": .int(result.verificationSampleCount),
                            "elapsed_sec": .double(result.durationSeconds),
                            "status": .string(status)
                        ]
                    )
                    self.cutBoundaryDetectionTask = nil
                    ContinuedAnalysisTaskCoordinator.shared.finish(
                        .videoCutAnalysis,
                        success: true
                    )
                }
            }
            return true
        }

        func startWaveformLoad(from url: URL, requestID: UUID) {
            deferredWaveformStartTask?.cancel()
            let request = WaveformAsyncLoadRequest(
                requestID: requestID,
                url: url,
                sourceID: url.lastPathComponent,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                publishesProgress: false,
                refreshesCachedResult: true
            )
            logAutomation(
                "waveform_load_started",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            let task = waveformLoader(request)
            waveformLoadTask = task
            // F11 file-source identity: a plain file-URL open is the primary
            // single-source media (Files import / device harness stage). Adopt the
            // exact stable file cache identity WaveformAsyncLoader keys this decode
            // under (standardized path + size + mtime, then the shared memoization
            // namespace re-derived by the reuse consumer) as
            // `nlePrimarySourceWaveformCacheKey` and mark the in-flight task
            // `.primarySource`, so a later composition open can join this same
            // extraction instead of decoding the composition audio again. Reuse is
            // still fully gated by `isNLESourceReuseEnabled` (default OFF), so this
            // only changes behavior when the flag is explicitly on. A nil base
            // (non-file URL / unreadable) keeps the legacy nil-key/`.file`
            // provenance, and any non-primary key mismatch is still refused by the
            // ownership-transfer guard.
            let fileSourceCacheKey = WaveformAsyncLoader.fileCacheKeyBase(for: url)
            if let fileSourceCacheKey {
                nlePrimarySourceWaveformCacheKey = fileSourceCacheKey
                nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
                    requestID: requestID,
                    sourceID: url.lastPathComponent,
                    cacheKey: fileSourceCacheKey,
                    kind: .primarySource
                )
            } else {
                nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
                    requestID: requestID,
                    sourceID: url.lastPathComponent,
                    cacheKey: nil,
                    kind: .file
                )
            }
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    self?.applyWaveformLoadResult(result, filename: AutomationLogger.pathTail(url))
                }
            }
        }

        func startWaveformLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID
        ) {
            deferredWaveformStartTask?.cancel()
            // F1 provenance / F12 decode role share one identity decision: this
            // asset decode is the transferable *primary source* extraction only
            // when its cache key is exactly the current primary-source key; any
            // other keyed asset decode (a composition-audio fallback keyed on the
            // composition) is `.composition`, and an unkeyed asset is `.other`.
            let taskKind: NLEWaveformTaskKind = (cacheKey != nil
                && cacheKey == nlePrimarySourceWaveformCacheKey)
                ? .primarySource
                : (cacheKey == nil ? .other : .composition)
            let decodeRole: WaveformDecodeRole
            switch taskKind {
            case .primarySource: decodeRole = .source
            case .composition: decodeRole = .composition
            case .file, .other: decodeRole = .other
            }
            let request = WaveformAsyncAssetLoadRequest(
                requestID: requestID,
                asset: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                // A priority window performs a second decode pass solely to
                // publish a partial waveform. Project load presents only the
                // completed waveform, so one full pass is both faster and stable.
                priorityFrameWindow: nil,
                publishesProgress: false,
                refreshesCachedResult: true,
                decodeRole: decodeRole
            )
            logAutomation(
                "waveform_load_started",
                fields: [
                    "filename": .string(sourceID),
                    "source": .string("photo_library"),
                    "priority_start_frame": .int(-1),
                    "priority_end_frame": .int(-1),
                    "timeline_total_frames": .int(
                        max(videoState.totalFrames, nleTimelineTotalFrames)
                    ),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            let task = WaveformAsyncLoader.load(request: request)
            waveformLoadTask = task
            nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
                requestID: requestID,
                sourceID: sourceID,
                cacheKey: cacheKey,
                kind: taskKind
            )
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    self?.applyWaveformLoadResult(result, filename: sourceID)
                }
            }
        }

        func resolvedWaveformPriorityFrameWindow(
            minimumVisibleSeconds: TimeInterval = 8
        ) -> AudioWaveformExtractor.PriorityFrameWindow? {
            let totalFrames = max(videoState.totalFrames, nleTimelineTotalFrames)
            let fps = videoState.normalizedFPS
            let priorityDuration = max(
                minimumVisibleSeconds,
                editorInterfaceSettings.zoomWindowDurationSeconds * 2
            )
            let priorityFrameCount = FrameTimeQuantizer.frameCount(
                duration: priorityDuration,
                fps: fps
            )
            return AudioWaveformExtractor.priorityFrameWindow(
                centerFrame: videoState.currentFrame,
                totalFrames: totalFrames,
                framesPerSecond: fps,
                windowFrameCount: priorityFrameCount
            )
        }

        func applyWaveformLoadResult(_ result: WaveformAsyncLoadResult, filename: String) {
            let applyStartedUptime = ProcessInfo.processInfo.systemUptime
            let applySignpost = PerfSignpost.waveformSignposter.beginAnimationInterval(
                PerfSignpost.WaveformPhase.loadApply.signpostName
            )
            defer {
                PerfSignpost.waveformSignposter.endInterval(
                    PerfSignpost.WaveformPhase.loadApply.signpostName,
                    applySignpost
                )
            }
            guard waveformRequestID == result.requestID else {
                // Terminal diagnostic (C2): a waveform extraction whose request
                // was superseded (project/media switched, composition rebuilt)
                // returns here silently — leaving an orphaned extraction with no
                // terminal event in the log, and proving a stale publish was
                // suppressed (its peaks never reach the model).
                logAutomation(
                    "waveform_load_superseded",
                    fields: [
                        "filename": .string(filename),
                        "elapsed_ms": .int(result.elapsedMilliseconds),
                        "cancelled": .bool(result.isCancelled),
                        "peak_count": .int(result.waveform.waveform.count),
                        "cache_source": .string(result.cacheSource),
                        "status": .string("superseded_before_publish")
                    ]
                )
                return
            }
            waveformLoadTask = nil
            nleActiveWaveformTaskProvenance = nil
            waveformProgressApplicationState.reset(for: result.requestID)
            if result.isCancelled {
                waveformLoadState = .cancelled(requestID: result.requestID)
                logAutomation(
                    "waveform_load_cancelled",
                    fields: [
                        "filename": .string(filename),
                        "elapsed_ms": .int(result.elapsedMilliseconds),
                        "status": .string("cancelled")
                    ]
                )
                return
            }

            let resolvedWaveformPeaks = result.waveform.waveform
            let resolvedWaveformCache = result.cache.updatingDescriptor(
                duration: videoState.durationFrameTime > 0 ? videoState.durationFrameTime : result.cache.descriptor.duration,
                fps: videoState.fps,
                sourceID: result.cache.descriptor.sourceID
            )
            let resolvedWaveformLoadState: WaveformLoadState = resolvedWaveformPeaks.isEmpty
                ? .empty(requestID: result.requestID)
                : .loaded(
                    requestID: result.requestID,
                    peakCount: resolvedWaveformPeaks.count,
                    cacheLevelCount: resolvedWaveformCache.levels.count
                )
            waveformPresentationStore.replace(
                peaks: resolvedWaveformPeaks,
                cache: resolvedWaveformCache,
                loadState: resolvedWaveformLoadState
            )
            resumePendingCutBoundaryWaveformReadinessWaiter()
            let mainActorApplyElapsedMS = max(
                0,
                (ProcessInfo.processInfo.systemUptime - applyStartedUptime) * 1_000
            )
            WaveformTimelineCoverageDiagnostics.record(
                reason: "waveform_loaded",
                peaks: resolvedWaveformPeaks,
                cache: resolvedWaveformCache,
                totalFrames: videoState.totalFrames,
                fps: videoState.normalizedFPS,
                speechRanges: waveformSpeechRanges
            )
            logAutomation(
                "waveform_loaded",
                fields: [
                    "filename": .string(filename),
                    "peak_count": .int(waveformPeaks.count),
                    "source_peak_count": .int(result.waveform.waveform.count),
                    "cache_level_count": .int(waveformCache.levels.count),
                    "duration": .double(waveformCache.descriptor.duration),
                    "elapsed_ms": .int(result.elapsedMilliseconds),
                    "main_actor_apply_elapsed_ms": .double(
                        (mainActorApplyElapsedMS * 100).rounded() / 100
                    ),
                    "async": .bool(true),
                    "cache_hit": .bool(result.cacheHit),
                    "cache_source": .string(result.cacheSource),
                    "state": .string(waveformLoadState.accessibilityValue),
                    "status": .string(result.waveform.waveform.isEmpty ? "empty" : "ok")
                ]
            )
            // Mirror the real terminal (with the media-load-session generation that
            // produced it) so a beta device-test plan can carry the exact production
            // terminal per load generation rather than synthesizing a marker.
            NLEWaveformTerminalMirror.shared.record(
                generation: projectSwitchGeneration,
                requestID: result.requestID,
                peakCount: waveformPeaks.count,
                state: waveformLoadState.accessibilityValue,
                cacheSource: result.cacheSource
            )
            if waveformLoadState.usesFallbackTimeline {
                logAutomation(
                    "waveform_fallback_enabled",
                    fields: [
                        "filename": .string(filename),
                        "duration": .double(waveformCache.descriptor.duration),
                        "total_frames": .int(videoState.totalFrames),
                        "fps": .double(videoState.fps),
                        "status": .string("active")
                    ]
                )
            }
            logWaveformDecodeCounts(reason: "waveform_visible", filename: filename, result: result)
        }

        /// F12 run-scoped decode/reuse diagnostic at the waveform-visible
        /// milestone. Emits the process-scoped decode-execution counts (source vs
        /// composition, started/completed) captured at the real decoder boundary —
        /// so a device A/B proves, directly from the decoder, that reuse ON keeps
        /// the composition decode count at 0 while OFF decodes the composition
        /// once — plus the resolved reuse flag, the stable file/source cache
        /// identity hash, waveform point count / points-per-second, and clip /
        /// subtitle counts. Bounded (one event per completed load), never on a
        /// frame hot path.
        ///
        /// Beyond the raw decode counts it also reports, from actual production
        /// boundaries available at this apply site (never a test-runner intent):
        /// the raw / source / effective reuse flags, whether source-space reuse was
        /// applicable, the resolved reuse outcome and the completed load's cache
        /// source / hit, the source-wait / synthesis / end-to-end stage timing, and
        /// the source cache key length. These let the device A/B prove the reuse
        /// outcome and cost, not just the composition-decode-count contrast.
        func logWaveformDecodeCounts(
            reason: String,
            filename: String,
            result: WaveformAsyncLoadResult
        ) {
            let counters = WaveformDecodeCounters.shared
            let durationSeconds = waveformCache.descriptor.duration
            let pointCount = waveformPeaks.count
            let pointsPerSecond = durationSeconds > 0
                ? (Double(pointCount) / durationSeconds * 100).rounded() / 100
                : 0
            let sourceKey = nlePrimarySourceWaveformCacheKey
            let reuseFlag = NLECompositionWaveformSynthesizer.sourceReuseFlag
            let reuseEnabled = isNLESourceReuseEnabled
            let sourceApplicable = sourceKey != nil
            let compositionDecoded = counters.completed(.composition)
            let reuseOutcome: String
            if result.cacheSource == "nle_source_reuse" {
                reuseOutcome = "reused"
            } else if reuseEnabled && sourceApplicable {
                reuseOutcome = compositionDecoded > 0 ? "fallback" : "no_reuse"
            } else {
                reuseOutcome = "disabled"
            }
            let reuseTiming = NLEWaveformReuseTimingSnapshot.shared.current()
            let fields: [String: AutomationLogValue] = [
                    "reason": .string(reason),
                    "filename": .string(filename),
                    // Exact production-request identity so a beta device-test plan and
                    // the host analyzer can correlate THESE decode counts to the
                    // `waveform_loaded` terminal of the SAME (generation, requestID)
                    // pair — never generation alone.
                    "load_generation": .int(projectSwitchGeneration),
                    "waveform_request_id": .string(result.requestID.uuidString),
                    "reuse_enabled": .bool(reuseEnabled),
                    "reuse_flag_raw": .string(reuseFlag.rawValue ?? "absent"),
                    "reuse_flag_source": .string(reuseFlag.source.rawValue),
                    "reuse_source_applicable": .bool(sourceApplicable),
                    "reuse_outcome": .string(reuseOutcome),
                    "reuse_cache_source": .string(result.cacheSource),
                    "cache_hit": .bool(result.cacheHit),
                    "source_cache_key_present": .bool(sourceKey != nil),
                    "source_cache_key_length": .int(sourceKey?.count ?? 0),
                    "source_cache_identity_hash": .string(
                        sourceKey.map(Self.stableIdentityHash) ?? "none"
                    ),
                    "source_decode_started": .int(counters.started(.source)),
                    "source_decode_completed": .int(counters.completed(.source)),
                    "composition_decode_started": .int(counters.started(.composition)),
                    "composition_decode_completed": .int(compositionDecoded),
                    "other_decode_started": .int(counters.started(.other)),
                    "other_decode_completed": .int(counters.completed(.other)),
                    "clip_count": .int(nleTimelineClips.count),
                    "subtitle_count": .int(subtitles.count),
                    "waveform_point_count": .int(pointCount),
                    "waveform_points_per_second": .double(pointsPerSecond),
                    "source_wait_ms": .int(reuseTiming.sourceWaitMS),
                    "synthesis_ms": .int(reuseTiming.synthesisMS),
                    "end_to_end_ms": .int(result.elapsedMilliseconds),
                    "status": .string("emitted")
            ]
            logAutomation("nle_waveform_decode_counts", fields: fields)
            // Mirror the exact production event so a beta device-test proof log can
            // carry the same real decoder-boundary evidence without depending on the
            // app-wide automation log (which accumulates across relaunches). Stamp
            // the media-load generation so the plan can correlate these counts to the
            // waveform terminal of the SAME open (not a stale prior load).
            NLEWaveformDecodeCountsMirror.shared.lastFields = fields
            NLEWaveformDecodeCountsMirror.shared.lastGeneration = projectSwitchGeneration
            NLEWaveformDecodeCountsMirror.shared.lastRequestID = result.requestID
        }

        /// Stable, run-independent FNV-1a hash of a cache identity string so a
        /// device A/B can compare the file/source identity across the cold and
        /// warm launches of a pair (Swift's `hashValue` is per-process randomized
        /// and would differ every launch).
        nonisolated static func stableIdentityHash(_ value: String) -> String {
            var hash: UInt64 = 1_469_598_103_934_665_603
            for byte in value.utf8 {
                hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211
            }
            return String(hash, radix: 16)
        }

        func applyWaveformLoadProgress(
            requestID: UUID,
            waveform: WaveformPeakResult,
            preparedCache: WaveformLowResolutionCache? = nil,
            elapsedMilliseconds: Int
        ) {
            guard waveformRequestID == requestID,
                  waveformLoadState.isLoading,
                  !waveform.waveform.isEmpty,
                  waveformProgressApplicationState.shouldRecordProgress(
                    requestID: requestID,
                    elapsedMilliseconds: elapsedMilliseconds
                  ) else {
                return
            }
            if waveformPartialReadyUptime == nil {
                waveformPartialReadyUptime = ProcessInfo.processInfo.systemUptime
            }
            resumePendingCutBoundaryWaveformReadinessWaiter()
            logAutomation(
                "waveform_partial_loaded",
                fields: [
                    "filename": .string(videoState.sourceName),
                    "source": .string(videoState.sourceName),
                    "peak_count": .int(waveform.waveform.count),
                    "cache_level_count": .int(preparedCache?.levels.count ?? 0),
                    "duration": .double(waveform.duration),
                    "elapsed_ms": .int(max(0, elapsedMilliseconds)),
                    "state": .string(waveformLoadState.accessibilityValue),
                    "render_applied": .bool(false),
                    "cache_prepared_off_main": .bool(preparedCache != nil),
                    "status": .string("buffered_until_complete")
                ]
            )
        }

        func applyCachedWaveformPreview(
            requestID: UUID,
            waveform: WaveformPeakResult,
            cache: WaveformLowResolutionCache,
            elapsedMilliseconds: Int
        ) {
            guard waveformRequestID == requestID,
                  waveformLoadState.isLoading,
                  !waveform.waveform.isEmpty,
                  !cache.isEmpty else {
                return
            }
            let resolvedCache = cache.updatingDescriptor(
                duration: videoState.durationFrameTime > 0
                    ? videoState.durationFrameTime
                    : cache.descriptor.duration,
                fps: videoState.fps,
                sourceID: cache.descriptor.sourceID
            )
            waveformPresentationStore.replace(
                peaks: waveform.waveform,
                cache: resolvedCache,
                loadState: .loaded(
                    requestID: requestID,
                    peakCount: waveform.waveform.count,
                    cacheLevelCount: resolvedCache.levels.count
                )
            )
            logAutomation(
                "waveform_cached_preview_presented",
                fields: [
                    "filename": .string(videoState.sourceName),
                    "peak_count": .int(waveform.waveform.count),
                    "cache_level_count": .int(resolvedCache.levels.count),
                    "elapsed_ms": .int(max(0, elapsedMilliseconds)),
                    "background_refresh_active": .bool(true),
                    "status": .string("cache_presented")
                ]
            )
        }

        func startWaveformSpeechRegionLoad(from url: URL, requestID: UUID) {
            waveformSpeechRegionSession.clearDeferredStartTaskReference()
            let request = WaveformSpeechRegionLoadRequest(
                requestID: requestID,
                url: url,
                sourceID: url.lastPathComponent,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
                noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            )
            logAutomation(
                "waveform_speech_region_load_started",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "noise_suppression": .string(request.noiseSuppressionEnabled ? "webrtc_apm_moderate" : "off"),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            handleWaveformSpeechRegionLoadTask(
                speechRegionLoader(request),
                filename: AutomationLogger.pathTail(url)
            )
        }

        func startWaveformSpeechRegionLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID
        ) {
            waveformSpeechRegionSession.clearDeferredStartTaskReference()
            let request = WaveformSpeechRegionAssetLoadRequest(
                requestID: requestID,
                asset: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
                noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            )
            logAutomation(
                "waveform_speech_region_load_started",
                fields: [
                    "filename": .string(sourceID),
                    "source": .string("photo_library"),
                    "noise_suppression": .string(request.noiseSuppressionEnabled ? "webrtc_apm_moderate" : "off"),
                    "status": .string("loading"),
                    "async": .bool(true)
                ]
            )
            handleWaveformSpeechRegionLoadTask(
                speechRegionAssetLoader(request),
                filename: sourceID
            )
        }

        func startCombinedWaveformSpeechRegionLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            waveformRequestID: UUID,
            speechRegionRequestID: UUID
        ) {
            deferredWaveformStartTask?.cancel()
            waveformSpeechRegionSession.clearDeferredStartTaskReference()
            let request = WaveformSpeechRegionCombinedAssetLoadRequest(
                waveformRequestID: waveformRequestID,
                speechRegionRequestID: speechRegionRequestID,
                asset: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                durationHint: videoState.duration > 0 ? videoState.duration : nil,
                fps: videoState.fps,
                sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
                noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            )
            // Remember the exact resolved cache key so a later project save can
            // export this analysis as a project VAD asset (restored on open).
            waveformVADProjectAssetResolvedCacheKey =
                WaveformSpeechRegionCombinedAsyncLoader.resolvedCacheKey(for: request)
            // Ordering-safe restore chokepoint: seed the disk cache from the
            // project VAD asset (if any) BEFORE the combined loader consults it,
            // regardless of where the open flow set `loadedAISSProjectURL`.
            if let projectURL = loadedAISSProjectURL {
                AISSProjectVADAssetStore.restoreAsset(projectURL: projectURL)
            }
            let commonFields: [String: AutomationLogValue] = [
                "filename": .string(sourceID),
                "source": .string("nle_multisource_composition"),
                "load_mode": .string("combined_waveform_speech_region"),
                "cache_key": .string(cacheKey ?? ""),
                "cache_key_length": .int(cacheKey?.count ?? 0),
                "waveform_request_id": .string(waveformRequestID.uuidString),
                "speech_region_request_id": .string(speechRegionRequestID.uuidString),
                "noise_suppression": .string(request.noiseSuppressionEnabled ? "webrtc_apm_moderate" : "off"),
                "status": .string("loading"),
                "async": .bool(true)
            ]
            logAutomation("waveform_load_started", fields: commonFields)
            logAutomation("waveform_speech_region_load_started", fields: commonFields)
            let task = waveformSpeechRegionCombinedAssetLoader(request)
            waveformSpeechRegionCombinedLoadTask = task
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    self?.applyCombinedWaveformSpeechRegionLoadResult(result, filename: sourceID)
                }
            }
        }

        func handleWaveformSpeechRegionLoadTask(
            _ task: Task<WaveformSpeechRegionLoadResult, Never>,
            filename: String
        ) {
            waveformSpeechRegionSession.replaceLoadTask(task)
            Task { [weak self] in
                let result = await task.value
                await MainActor.run { [weak self] in
                    self?.applyWaveformSpeechRegionLoadResult(result, filename: filename)
                }
            }
        }

        func applyWaveformSpeechRegionLoadResult(_ result: WaveformSpeechRegionLoadResult, filename: String) {
            guard waveformSpeechRegionSession.finishRequest(result.requestID) else {
                return
            }
            if result.isCancelled {
                waveformSpeechRegionLoadState = .cancelled(requestID: result.requestID)
                resetWaveformSpeechRegionDisplayProgress()
                logAutomation(
                    "waveform_speech_region_load_cancelled",
                    fields: [
                        "filename": .string(filename),
                        "elapsed_ms": .int(result.elapsedMilliseconds),
                        "status": .string("cancelled")
                    ]
                )
                ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
                return
            }

            let rawRanges = result.extraction.speechRanges
            waveformSpeechRanges = snapAndMergeSpeechRanges(from: rawRanges, fps: videoState.normalizedFPS)
            waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
                ? .empty(requestID: result.requestID, detectorLabel: result.extraction.detectorLabel)
                : .loaded(
                    requestID: result.requestID,
                    rangeCount: waveformSpeechRanges.count,
                    detectorLabel: result.extraction.detectorLabel
                )
            finishWaveformSpeechRegionDisplayProgress(requestID: result.requestID)
            WaveformTimelineCoverageDiagnostics.record(
                reason: "vad_loaded",
                peaks: waveformPeaks,
                cache: waveformCache,
                totalFrames: videoState.totalFrames,
                fps: videoState.normalizedFPS,
                speechRanges: waveformSpeechRanges
            )
            logAutomation(
                "waveform_speech_region_loaded",
                fields: [
                    "filename": .string(filename),
                    "range_count": .int(waveformSpeechRanges.count),
                    "duration": .double(result.extraction.duration),
                    "elapsed_ms": .int(result.elapsedMilliseconds),
                    "detector_label": .string(result.extraction.detectorLabel),
                    "detector_source": .string(result.extraction.detectorSource),
                    "failure": .string(result.extraction.failureDescription ?? ""),
                    "cache_hit": .bool(result.cacheHit),
                    "cache_source": .string(result.cacheSource),
                    "state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                    "status": .string(waveformSpeechRanges.isEmpty ? "empty" : "ok")
                ]
            )
            ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: true)
        }

        func applyCombinedWaveformSpeechRegionLoadResult(
            _ result: WaveformSpeechRegionCombinedLoadResult,
            filename: String
        ) {
            let currentWaveform = waveformRequestID == result.waveform.requestID
            let currentSpeechRegion = waveformSpeechRegionSession.matches(result.speechRegion.requestID)
            guard currentWaveform || currentSpeechRegion else {
                waveformSpeechRegionCombinedLoadTask = nil
                logAutomation(
                    "waveform_load_superseded",
                    fields: [
                        "filename": .string(filename),
                        "source": .string("nle_multisource_composition"),
                        "waveform_elapsed_ms": .int(result.waveform.elapsedMilliseconds),
                        "peak_count": .int(result.waveform.waveform.waveform.count),
                        "cancelled": .bool(result.waveform.isCancelled || result.speechRegion.isCancelled),
                        "status": .string("superseded_before_publish")
                    ]
                )
                return
            }
            waveformSpeechRegionCombinedLoadTask = nil
            if currentWaveform {
                applyWaveformLoadResult(result.waveform, filename: filename)
            }
            if currentSpeechRegion {
                applyWaveformSpeechRegionLoadResult(result.speechRegion, filename: filename)
            }
            logAutomation(
                "nle_multisource_waveform_vad_combined_load_completed",
                fields: [
                    "filename": .string(filename),
                    "source": .string("nle_multisource_composition"),
                    "load_mode": .string("combined_waveform_speech_region"),
                    "waveform_request_id": .string(result.waveform.requestID.uuidString),
                    "speech_region_request_id": .string(result.speechRegion.requestID.uuidString),
                    "waveform_elapsed_ms": .int(result.waveform.elapsedMilliseconds),
                    "speech_region_elapsed_ms": .int(result.speechRegion.elapsedMilliseconds),
                    "peak_count": .int(result.waveform.waveform.waveform.count),
                    "range_count": .int(result.speechRegion.extraction.speechRanges.count),
                    "detector_source": .string(result.speechRegion.extraction.detectorSource),
                    "cache_hit": .bool(result.cacheHit),
                    "cache_source": .string(result.cacheSource),
                    "waveform_cache_hit": .bool(result.waveform.cacheHit),
                    "waveform_cache_source": .string(result.waveform.cacheSource),
                    "speech_region_cache_hit": .bool(result.speechRegion.cacheHit),
                    "speech_region_cache_source": .string(result.speechRegion.cacheSource),
                    "used_combined_reader": .bool(result.usedCombinedReader),
                    "cancelled_waveform": .bool(result.waveform.isCancelled),
                    "cancelled_speech_region": .bool(result.speechRegion.isCancelled),
                    "status": .string(result.waveform.isCancelled || result.speechRegion.isCancelled ? "cancelled" : "ok")
                ]
            )
        }

        func cancelWaveformLoad(resetState: Bool) {
            let cancelledSpeechRegionWork = waveformSpeechRegionSession.loadTask != nil
                || waveformSpeechRegionCombinedLoadTask != nil
            deferredWaveformStartTask?.cancel()
            deferredWaveformStartTask = nil
            waveformLoadTask?.cancel()
            waveformLoadTask = nil
            nleActiveWaveformTaskProvenance = nil
            waveformSpeechRegionCombinedLoadTask?.cancel()
            waveformSpeechRegionCombinedLoadTask = nil
            waveformProgressApplicationState.reset()
            waveformPartialReadyUptime = nil
            waveformSpeechRegionSession.cancel(resetRequestID: resetState)
            if cancelledSpeechRegionWork {
                ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
            }
            resetWaveformSpeechRegionDisplayProgress()
            if resetState {
                waveformLoadState = .idle
                waveformSpeechRegionLoadState = .idle
            }
        }

        func beginNLEMultisourceWaveformPlaceholder(reason: String, clipCount: Int) {
            // F1: before the placeholder resets presentation (which cancels the
            // in-flight waveform work), take over ownership of the *source*
            // extraction so it is NOT cancelled — the composition reuse path then
            // awaits/reads it and never re-decodes the same audio. No-op when
            // reuse is off / no primary source / no live source extraction, so the
            // legacy cancel+decode path is unchanged.
            transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: reason)
            cancelWaveformLoad(resetState: false)
            let requestID = UUID()
            waveformRequestID = requestID
            waveformProgressApplicationState.reset(for: requestID)
            waveformPartialReadyUptime = nil
            waveformPresentationStore.replace(
                peaks: [],
                cache: .empty,
                loadState: .loading(requestID: requestID)
            )
            resetWaveformSpeechRegionDisplayProgress()
            logAutomation(
                "nle_multisource_waveform_placeholder_started",
                fields: [
                    "reason": .string(reason),
                    "clip_count": .int(clipCount),
                    "waveform_request_id": .string(requestID.uuidString),
                    "timeline_total_frames": .int(max(videoState.totalFrames, nleTimelineTotalFrames)),
                    "status": .string("fallback_visible")
                ]
            )
        }

        func beginMediaLoadSession() -> MediaLoadSessionContext {
            projectSwitchGeneration &+= 1
            // C1: a project/media switch immediately cancels and terminally
            // diagnoses any in-flight composition build / player rebuild from the
            // outgoing project, releasing its task, pending playback and readiness
            // observation now — not lazily when the next rebuild happens to run.
            cancelInFlightNLEMultisourceComposition(
                reason: "media_load_session",
                superseding: "project_switch",
                supersedingGeneration: projectSwitchGeneration
            )
            // C1: a project switch also cancels and releases the owned
            // source-reuse task immediately (its captured project-switch
            // generation is now stale), so a previous project's source/reuse
            // work and its captured asset ref are dropped now, not lazily.
            cancelInFlightNLESourceReuse()
            // A new switch invalidates any prior primary source-peak key; it is
            // re-set only when a source with a known peak-cache key is attached.
            nlePrimarySourceWaveformCacheKey = nil
            // F12: run-scope the decode-execution counters to this open so the
            // waveform-visible diagnostic reports only this session's decodes even
            // when the process is reused (e.g. project switch without relaunch).
            WaveformDecodeCounters.shared.reset()
            // Same run-scoping for the reuse stage timing snapshot, so a fresh open
            // reports source-wait/synthesis 0 rather than a stale prior reuse.
            NLEWaveformReuseTimingSnapshot.shared.reset()
            NLEWaveformDecodeCountsMirror.shared.reset()
            let metadataRequestID = UUID()
            self.metadataRequestID = metadataRequestID
            metadataLoadTask?.cancel()
            cancelWaveformLoad(resetState: false)

            let waveformRequestID = UUID()
            self.waveformRequestID = waveformRequestID
            waveformProgressApplicationState.reset(for: waveformRequestID)
            waveformPartialReadyUptime = nil
            let speechRegionRequestID: UUID? = nil

            let priorWaveformPeakCount = waveformPeaks.count
            let priorWaveformCacheLevelCount = waveformCache.levels.count
            let priorSpeechRangeCount = waveformSpeechRanges.count
            waveformPresentationStore.replace(
                peaks: [],
                cache: .empty,
                loadState: .loading(requestID: waveformRequestID)
            )
            waveformSpeechRanges = []
            waveformSpeechRegionLoadState = .idle
            resetWaveformSpeechRegionDisplayProgress()
            if priorWaveformPeakCount > 0
                || priorWaveformCacheLevelCount > 0
                || priorSpeechRangeCount > 0 {
                logAutomation(
                    "project_open_waveform_surface_cleared",
                    fields: fieldsWithProjectOpenTrace([
                        "waveform_request_id": .string(waveformRequestID.uuidString),
                        "prior_waveform_peak_count": .int(priorWaveformPeakCount),
                        "prior_waveform_cache_level_count": .int(priorWaveformCacheLevelCount),
                        "prior_speech_range_count": .int(priorSpeechRangeCount),
                        "status": .string("hidden_until_complete")
                    ], context: currentProjectOpenTraceContext())
                )
            }

            markProjectOpenMediaAttachStartedIfNeeded(
                source: "media_load_session",
                requestID: metadataRequestID
            )
            return MediaLoadSessionContext(
                metadataRequestID: metadataRequestID,
                waveformRequestID: waveformRequestID,
                speechRegionRequestID: speechRegionRequestID
            )
        }

        func scheduleWaveformLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID
        ) {
            markProjectOpenMediaAttachReadyIfNeeded(
                source: "asset_waveform_schedule",
                requestID: metadataRequestID
            )
            scheduleDeferredWaveformStart(requestID: requestID) { [weak self] in
                self?.startWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: requestID
                )
            }
        }

        func scheduleWaveformSpeechRegionLoad(
            from asset: AVAsset,
            sourceID: String,
            cacheKey: String? = nil,
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason = .mediaOpen
        ) {
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            beginWaveformSpeechRegionDisplayProgress(requestID: requestID)
            scheduleDeferredWaveformSpeechRegionStart(requestID: requestID, reason: reason) { [weak self] in
                self?.startWaveformSpeechRegionLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: requestID
                )
            }
        }

        func scheduleWaveformLoad(from url: URL, requestID: UUID) {
            markProjectOpenMediaAttachReadyIfNeeded(
                source: "file_waveform_schedule",
                requestID: metadataRequestID
            )
            scheduleDeferredWaveformStart(requestID: requestID) { [weak self] in
                self?.startWaveformLoad(from: url, requestID: requestID)
            }
        }

        func scheduleDeferredWaveformStart(
            requestID: UUID,
            operation: @escaping @MainActor () -> Void
        ) {
            deferredWaveformStartTask?.cancel()
            let delay = VideoPreviewPerformancePolicy.deferredWaveformLoadDelayNanoseconds
            markProjectOpenWaveformDeferredStartedIfNeeded(
                requestID: requestID,
                delayNanoseconds: delay
            )
            if delay == 0 {
                operation()
                return
            }
            deferredWaveformStartTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: delay)
                await MainActor.run {
                    guard let self, self.waveformRequestID == requestID else { return }
                    operation()
                }
            }
        }

        func scheduleWaveformSpeechRegionLoad(
            from url: URL,
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason = .mediaOpen
        ) {
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            beginWaveformSpeechRegionDisplayProgress(requestID: requestID)
            scheduleDeferredWaveformSpeechRegionStart(requestID: requestID, reason: reason) { [weak self] in
                self?.startWaveformSpeechRegionLoad(from: url, requestID: requestID)
            }
        }

        func scheduleDeferredWaveformSpeechRegionStart(
            requestID: UUID,
            reason: WaveformSpeechRegionReloadReason,
            operation: @escaping @MainActor () -> Void
        ) {
            waveformSpeechRegionSession.replaceDeferredStartTask(nil)
            let delay: UInt64
            switch reason {
            case .mediaOpen:
                delay = VideoPreviewPerformancePolicy.deferredWaveformSpeechRegionLoadDelayNanoseconds
            case .settingsChange:
                delay = 80_000_000
            case .recognitionPreflight:
                delay = 0
            }
            if delay == 0 {
                operation()
                return
            }
            waveformSpeechRegionSession.replaceDeferredStartTask(Task { [weak self] in
                try? await Task.sleep(nanoseconds: delay)
                await MainActor.run {
                    guard let self, self.waveformSpeechRegionSession.matches(requestID) else { return }
                    operation()
                }
            })
        }

        func reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: String,
            cacheKey: String?,
            assetOverride: AVAsset? = nil,
            preservesExistingSpeechRanges: Bool = false,
            preservesExistingWaveform: Bool = false
        ) {
            guard let runtimeOverrides = loadedMediaRuntimeOverrides,
                  runtimeOverrides.prefersPlayerAssetWaveformReload,
                  let asset = assetOverride ?? player?.currentItem?.asset,
                  let sourceID = runtimeOverrides.waveformSourceID else {
                logAutomation(
                    "nle_multisource_waveform_reload_skipped",
                    fields: [
                        "reason": .string(reason),
                        "status": .string("missing_player_asset_or_runtime_override")
                    ]
                )
                return
            }

            // Same-source edits (clip split) do NOT change the audio at any timeline
            // position — the timeline duration and every sample stay byte-identical,
            // only a cut point is inserted. When peaks are already resident we reuse
            // them instead of dropping to `[]` and re-decoding the full asset (~11.5s
            // on a 28-min clip). Only splitNLEClip passes preservesExistingWaveform;
            // any topology change that alters audio (trim/ripple/reorder/multi-source
            // append) leaves it false and forces the full reload below.
            if preservesExistingWaveform,
               !waveformPresentationStore.state.peaks.isEmpty,
               case .loaded = waveformPresentationStore.state.loadState {
                // `loadedMediaRuntimeOverrides.waveformCacheKey` was already set to
                // the new composition key by the rebuild completion before this call,
                // so the resident peaks are correctly re-keyed — we just keep them.
                logAutomation(
                    "nle_multisource_waveform_reload_skipped",
                    fields: [
                        "reason": .string(reason),
                        "status": .string("reused_existing_peaks"),
                        "source_id": .string(sourceID),
                        "cache_key": .string(cacheKey ?? ""),
                        "peak_count": .int(waveformPresentationStore.state.peaks.count)
                    ]
                )
                return
            }

            let preservedSpeechRanges = waveformSpeechRanges
            cancelWaveformLoad(resetState: false)
            let waveformRequestID = UUID()
            self.waveformRequestID = waveformRequestID
            waveformProgressApplicationState.reset(for: waveformRequestID)
            waveformPartialReadyUptime = nil
            waveformPresentationStore.replace(
                peaks: [],
                cache: .empty,
                loadState: .loading(requestID: waveformRequestID)
            )
            let speechRegionRequestID: UUID? = nil
            if preservesExistingSpeechRanges {
                waveformSpeechRanges = preservedSpeechRanges
                waveformSpeechRegionLoadState = preservedSpeechRanges.isEmpty
                    ? .idle
                    : .loaded(
                        requestID: UUID(),
                        rangeCount: preservedSpeechRanges.count,
                        detectorLabel: "Reused VAD"
                    )
            } else {
                waveformSpeechRanges = []
                waveformSpeechRegionLoadState = speechRegionRequestID.map { .loading(requestID: $0, progress: 0.0) } ?? .idle
            }
            resetWaveformSpeechRegionDisplayProgress()

            logAutomation(
                "nle_multisource_waveform_reload_requested",
                fields: [
                    "reason": .string(reason),
                    "waveform_request_id": .string(waveformRequestID.uuidString),
                    "speech_region_request_id": .string(speechRegionRequestID?.uuidString ?? ""),
                    "source_id": .string(sourceID),
                    "cache_key": .string(cacheKey ?? ""),
                    "cache_key_length": .int(cacheKey?.count ?? 0),
                    "vad_enabled": .bool(speechRegionRequestID != nil),
                    "vad_reused": .bool(preservesExistingSpeechRanges),
                    "speech_range_count": .int(waveformSpeechRanges.count),
                    "load_mode": .string(
                        preservesExistingSpeechRanges
                            ? "waveform_only_preserving_speech_region"
                            : (speechRegionRequestID == nil ? "waveform_only" : "combined_waveform_speech_region")
                    ),
                    "status": .string("starting_on_composition")
                ]
            )
            if let speechRegionRequestID {
                waveformSpeechRegionLoadState = .loading(requestID: speechRegionRequestID, progress: 0.0)
                beginWaveformSpeechRegionDisplayProgress(requestID: speechRegionRequestID)
                scheduleDeferredWaveformStart(requestID: waveformRequestID) { [weak self] in
                    self?.startCombinedWaveformSpeechRegionLoad(
                        from: asset,
                        sourceID: sourceID,
                        cacheKey: cacheKey,
                        waveformRequestID: waveformRequestID,
                        speechRegionRequestID: speechRegionRequestID
                    )
                }
            } else {
                if attemptNLECompositionWaveformSourceReuse(
                    reason: reason,
                    sourceID: sourceID,
                    compositionCacheKey: cacheKey,
                    asset: asset,
                    waveformRequestID: waveformRequestID
                ) {
                    return
                }
                scheduleWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: waveformRequestID
                )
            }
        }

        /// Source-space reuse (C3/C4/C5, gated by `AISS_NLE_WAVEFORM_SOURCE_REUSE`,
        /// default off). When every video clip descends from one media instance
        /// whose raw source peaks are already resident, synthesize the timeline
        /// composition peaks from those source peaks (exact source→timeline frame
        /// mapping over cut/gap/trim/reorder) instead of decoding the full
        /// composition audio. Returns `true` once it owns `waveformRequestID` —
        /// it either publishes the synthesized peaks or falls back to the full
        /// decode itself. Returns `false` when reuse does not apply so the caller
        /// performs the normal decode. A different / missing source aborts
        /// synthesis, so wrong peaks can never reach the display.
        @discardableResult
        func attemptNLECompositionWaveformSourceReuse(
            reason: String,
            sourceID: String,
            compositionCacheKey: String?,
            asset: AVAsset,
            waveformRequestID: UUID
        ) -> Bool {
            // C5/C8 rollback gate: record the resolved feature-flag state once
            // per session — raw value, source (absent-default vs environment),
            // effective bool, and whether the raw value was invalid — so every
            // device A/B run shows exactly how the flag was interpreted. Default
            // is OFF; the reuse path stays fully inert until the flag is enabled,
            // and the 421 AISS_WAVEFORM_PARALLEL_DECODE flag + serial fallback
            // are untouched.
            if !nleSourceReuseFlagStateLogged {
                nleSourceReuseFlagStateLogged = true
                let flag = NLECompositionWaveformSynthesizer.sourceReuseFlag
                logAutomation(
                    "nle_multisource_waveform_source_reuse_flag",
                    fields: [
                        "flag": .string("AISS_NLE_WAVEFORM_SOURCE_REUSE"),
                        "raw": .string(flag.rawValue ?? "absent"),
                        "source": .string(flag.source.rawValue),
                        "effective": .bool(flag.effective),
                        "invalid_raw": .bool(flag.isInvalidRaw),
                        "status": .string(flag.statusDescription)
                    ]
                )
            }
            guard isNLESourceReuseEnabled,
                  let sourceKey = nlePrimarySourceWaveformCacheKey else {
                return false
            }
            // Cheap main-actor captures only. All heavy validation / filter /
            // Set / sort / synthesis run off the main actor below (C3).
            let clips = nleTimelineClips
            let timelineFPS = nleTimelinePrimaryFPS
            let timelineTotalFrames = max(videoState.totalFrames, nleTimelineTotalFrames)
            let capturedRequestID = waveformRequestID
            let capturedProjectSwitchGeneration = projectSwitchGeneration
            let durationHint = videoState.duration
            let videoFPS = videoState.fps
            // F1: the retained source extraction transferred out of the placeholder
            // for this exact source, if any, so reuse awaits *that* surviving decode
            // rather than racing the memoizer. Only when it decodes the same source.
            let adoptedRetainedExtraction =
                nleRetainedSourceExtractionCacheKey == sourceKey
                    && nleRetainedSourceExtractionTask != nil
            let retainedSourceExtractionTask: Task<WaveformAsyncLoadResult, Never>? =
                adoptedRetainedExtraction ? nleRetainedSourceExtractionTask : nil
            // P1-3 identity-checked release: capture the *generation* of the retained
            // extraction this attempt actually adopts, so its terminal releases only
            // that exact holder — never a newer global retained extraction that a
            // later transfer installed. `nil` when this attempt reads resident peaks
            // (it then owns no retained extraction to release).
            let capturedRetainedExtractionGeneration: Int? =
                adoptedRetainedExtraction ? nleRetainedSourceExtractionGeneration : nil

            // C1/F2: owned, generation-scoped task handle (never a bare Task).
            // Arming a new reuse first finalizes the previous active generation's
            // single terminal synchronously (no reliance on the old task's late
            // completion), then supersedes and cancels it. Project switch /
            // composition supersede finalize + cancel it via
            // cancelInFlightNLESourceReuse.
            if let previousGeneration = nleSourceReuseActiveGeneration,
               claimNLESourceReuseTerminal(previousGeneration) {
                // P1-1: the synchronous winner logs the superseded generation's real
                // monotonic stage timing from its live state, not a dropped 0.
                logAutomation(
                    "nle_multisource_waveform_source_reuse_superseded",
                    fields: nleSourceReuseSynchronousTimingFields(forGeneration: previousGeneration)
                        .merging([
                            "reason": .string(reason),
                            "source_cache_key": .string(sourceKey),
                            "reuse_generation": .int(previousGeneration),
                            "cancelled": .bool(true),
                            "status": .string("superseded_by_new_reuse")
                        ]) { _, new in new }
                )
                nleSourceReuseTimingStates[previousGeneration] = nil
            }
            nleSourceReuseGeneration &+= 1
            let reuseGeneration = nleSourceReuseGeneration
            nleSourceReuseActiveGeneration = reuseGeneration
            // P1-3: this attempt's own terminal token, stored in the live map and
            // captured by its task below — so the terminal survives until the task
            // acknowledges, whatever else arms in the meantime.
            let terminalLatch = NLEReuseTerminalLatch()
            nleSourceReuseTerminalLatches[reuseGeneration] = terminalLatch
            nleSourceReuseTask?.cancel()
            // F8: monotonic end-to-end timing baseline for this reuse attempt.
            let reuseStartedUptime = ProcessInfo.processInfo.systemUptime
            // P1-1: per-attempt timing state, stored in the live map and captured by
            // this attempt's task below. The task stamps each stage boundary as it
            // runs, so a synchronous cancel/supersede winner logs this attempt's real
            // monotonic stage timing instead of dropping it.
            let timingState = NLEReuseTimingState(startedUptime: reuseStartedUptime)
            nleSourceReuseTimingStates[reuseGeneration] = timingState
            nleSourceReuseTask = Task { [weak self] in
                // F2 cancel-before-start: a project switch / supersede between
                // arming this task and its first line still routes through the one
                // terminal finalizer — it never returns silently with zero
                // terminal.
                if Task.isCancelled {
                    await MainActor.run { [weak self] in
                        self?.completeNLESourceReuse(
                            generation: reuseGeneration, reason: reason,
                            sourceID: sourceID, sourceKey: sourceKey,
                            compositionCacheKey: compositionCacheKey, asset: asset,
                            capturedRequestID: capturedRequestID,
                            capturedProjectSwitchGeneration: capturedProjectSwitchGeneration,
                            durationHint: durationHint, videoFPS: videoFPS,
                            outcome: .cancelled(phase: "before_start"),
                            wasInFlight: false,
                            reuseElapsedMilliseconds: ContentViewModel.elapsedMilliseconds(since: reuseStartedUptime),
                            sourceAwaitElapsedMilliseconds: 0,
                            synthesisElapsedMilliseconds: 0,
                            terminalLatch: terminalLatch,
                            capturedRetainedExtractionGeneration: capturedRetainedExtractionGeneration
                        )
                    }
                    return
                }
                // F1/C2: await the retained source extraction (transferred out of
                // the placeholder, uncancelled) so the composition never re-decodes
                // the same audio — extraction count 1, composition decode 0. Fall
                // back to the shared resident/in-flight peaks when there is no
                // retained task (e.g. peaks already resident from a prior open).
                let sourceAwaitStartedUptime = ProcessInfo.processInfo.systemUptime
                timingState.markSourceAwaitStarted(sourceAwaitStartedUptime)
                var resolved: (peaks: WaveformPeakResult?, wasInFlight: Bool)
                if let retainedSourceExtractionTask {
                    let sourceResult = await retainedSourceExtractionTask.value
                    if !sourceResult.isCancelled, !sourceResult.waveform.waveform.isEmpty {
                        resolved = (sourceResult.waveform, true)
                    } else {
                        resolved = await WaveformAsyncLoader.residentOrInFlightSourcePeaks(
                            forCacheKey: sourceKey
                        )
                    }
                } else {
                    resolved = await WaveformAsyncLoader.residentOrInFlightSourcePeaks(
                        forCacheKey: sourceKey
                    )
                }
                let sourceAwaitElapsedMS = ContentViewModel.elapsedMilliseconds(since: sourceAwaitStartedUptime)
                timingState.markSourceAwaitElapsed(sourceAwaitElapsedMS)
                // F2 cancel-mid-source-await: routes through the same finalizer.
                if Task.isCancelled {
                    await MainActor.run { [weak self] in
                        self?.completeNLESourceReuse(
                            generation: reuseGeneration, reason: reason,
                            sourceID: sourceID, sourceKey: sourceKey,
                            compositionCacheKey: compositionCacheKey, asset: asset,
                            capturedRequestID: capturedRequestID,
                            capturedProjectSwitchGeneration: capturedProjectSwitchGeneration,
                            durationHint: durationHint, videoFPS: videoFPS,
                            outcome: .cancelled(phase: "source_await"),
                            wasInFlight: resolved.wasInFlight,
                            reuseElapsedMilliseconds: ContentViewModel.elapsedMilliseconds(since: reuseStartedUptime),
                            sourceAwaitElapsedMilliseconds: sourceAwaitElapsedMS,
                            synthesisElapsedMilliseconds: 0,
                            terminalLatch: terminalLatch,
                            capturedRetainedExtractionGeneration: capturedRetainedExtractionGeneration
                        )
                    }
                    return
                }
                // C3/C5/F7: validate single-instance + filter + Set + synthesize OFF
                // the main actor in an explicit child handle whose cancellation is
                // driven by this task's own cancellation (a bare `Task.detached`
                // would NOT inherit it). The synthesis loop polls that cancellation
                // on a bounded stride, so a project switch mid-synthesis stops the
                // long computation immediately instead of running to completion.
                let synthesisStartedUptime = ProcessInfo.processInfo.systemUptime
                timingState.markSynthesisStarted(synthesisStartedUptime)
                let synthesisChild = Task.detached { () -> NLESourceReuseOutcome in
                    let videoClips = clips.filter {
                        $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame
                    }
                    let sourceInstanceIDs = Set(videoClips.map { $0.sourceInstanceID })
                    // Only the single-media-instance case is safe to reuse from
                    // one resident source; multi-source/instance compositions
                    // decode.
                    guard !videoClips.isEmpty, sourceInstanceIDs.count == 1 else {
                        return .rejected("multi_instance_or_empty")
                    }
                    guard let residentSourcePeaks = resolved.peaks else {
                        // True miss (neither resident nor an in-flight decode) or
                        // an empty / no-audio source result: fall back to decode.
                        return .missingSource(wasInFlight: resolved.wasInFlight)
                    }
                    switch NLECompositionWaveformSynthesizer.synthesizeResult(
                        clips: clips,
                        timelineFPS: timelineFPS,
                        timelineTotalFrames: timelineTotalFrames,
                        isCancelled: { Task.isCancelled },
                        sourcePeaks: { _ in residentSourcePeaks }
                    ) {
                    case .success(let synthesis):
                        return .synthesized(synthesis)
                    case .failure(.cancelled):
                        return .cancelled(phase: "synthesis")
                    case .failure(let rejection):
                        return .rejected(rejection.rawValue)
                    }
                }
                let outcome = await withTaskCancellationHandler {
                    await synthesisChild.value
                } onCancel: {
                    synthesisChild.cancel()
                }
                let synthesisElapsedMS = ContentViewModel.elapsedMilliseconds(since: synthesisStartedUptime)
                timingState.markSynthesisElapsed(synthesisElapsedMS)
                // A supersede/switch that lands only after synthesis finished is
                // still a cancellation for terminal purposes.
                let finalOutcome: NLESourceReuseOutcome = Task.isCancelled
                    ? .cancelled(phase: "after_synthesis")
                    : outcome

                await MainActor.run { [weak self] in
                    self?.completeNLESourceReuse(
                        generation: reuseGeneration, reason: reason,
                        sourceID: sourceID, sourceKey: sourceKey,
                        compositionCacheKey: compositionCacheKey, asset: asset,
                        capturedRequestID: capturedRequestID,
                        capturedProjectSwitchGeneration: capturedProjectSwitchGeneration,
                        durationHint: durationHint, videoFPS: videoFPS,
                        outcome: finalOutcome, wasInFlight: resolved.wasInFlight,
                        reuseElapsedMilliseconds: ContentViewModel.elapsedMilliseconds(since: reuseStartedUptime),
                        sourceAwaitElapsedMilliseconds: sourceAwaitElapsedMS,
                        synthesisElapsedMilliseconds: synthesisElapsedMS,
                        terminalLatch: terminalLatch,
                        capturedRetainedExtractionGeneration: capturedRetainedExtractionGeneration
                    )
                }
            }
            return true
        }

        /// The single monotonic `TimeInterval` delta → milliseconds conversion for
        /// every reuse timing diagnostic (P2). One finite/nonnegative policy with
        /// explicit **nearest** rounding, replacing the scattered `Int(delta * 1000)`
        /// truncation that logged e.g. `100.02 − 100.0 = 0.02 s` as `19 ms` instead of
        /// `20 ms` (float `0.019999…` floored).
        ///
        /// Exact contract — the result never regresses as a **finite positive** delta
        /// grows (saturating monotonicity):
        /// - A non-finite delta (`NaN` / `±∞`) or a non-positive delta (clock ran
        ///   backwards / reversed args) clamps to `0`.
        /// - A finite positive delta whose millisecond product would leave `Int` range
        ///   saturates to `Int.max` — including the case where `delta * 1000` overflows
        ///   `Double` to `+∞` (e.g. `delta == Double.greatestFiniteMagnitude`). The
        ///   `Int.max` bound is checked **before** the multiply so a huge finite delta
        ///   saturates rather than regressing to `0`, and never traps the `Int()` cast.
        nonisolated static func monotonicElapsedMilliseconds(
            from startUptime: TimeInterval, to endUptime: TimeInterval
        ) -> Int {
            let delta = endUptime - startUptime
            guard delta.isFinite, delta > 0 else { return 0 }
            // Saturate before overflowing: any finite positive delta at or beyond the
            // largest one that still fits `Int` milliseconds — including one so large
            // that `delta * 1000` would round to `+∞` — reports `Int.max`. Bounding the
            // delta first keeps the policy monotonic (a larger finite elapsed can only
            // stay equal or grow, never drop to 0).
            guard delta < Double(Int.max) / 1000 else { return .max }
            let milliseconds = (delta * 1000).rounded()  // .toNearestOrAwayFromZero
            // The bound above keeps the product below `Double(Int.max)`, but rounding
            // can still land exactly on `Double(Int.max)` (2^63, not representable as
            // `Int`), so keep the final saturating guard before the cast.
            guard milliseconds < Double(Int.max) else { return .max }
            return Int(milliseconds)
        }

        /// Monotonic elapsed milliseconds since a `systemUptime` baseline, for the
        /// reuse timing diagnostics (F8). Nonisolated so the off-main task body can
        /// compute it without hopping to the main actor. Routes through the single
        /// rounded conversion so no caller truncates.
        nonisolated static func elapsedMilliseconds(since startUptime: TimeInterval) -> Int {
            monotonicElapsedMilliseconds(from: startUptime, to: ProcessInfo.processInfo.systemUptime)
        }

        /// Pure P1-1 seam: the real monotonic timing a synchronous cancel/supersede
        /// winner logs, from a reuse attempt's raw stage snapshot and the current
        /// uptime. A finished stage reports its recorded elapsed; an in-progress
        /// stage reports `now − stageStart`; an unstarted stage reports `0` with
        /// `stageStarted == false`. Every field is nonnegative and each stage is
        /// `≤ endToEnd` (each stage began at/after the reuse start), so the winner's
        /// terminal log carries ordered, real values rather than a dropped 0.
        nonisolated static func nleReuseSynchronousTiming(
            snapshot: NLEReuseTimingSnapshot,
            nowUptime: TimeInterval
        ) -> NLEReuseSynchronousTiming {
            let endToEnd = monotonicElapsedMilliseconds(from: snapshot.startedUptime, to: nowUptime)
            let sourceAwaitStarted = snapshot.sourceAwaitStartedUptime != nil
            let sourceAwaitMS: Int
            if let recorded = snapshot.sourceAwaitElapsedMilliseconds {
                sourceAwaitMS = max(0, recorded)
            } else if let started = snapshot.sourceAwaitStartedUptime {
                sourceAwaitMS = monotonicElapsedMilliseconds(from: started, to: nowUptime)
            } else {
                sourceAwaitMS = 0
            }
            let synthesisStarted = snapshot.synthesisStartedUptime != nil
            let synthesisMS: Int
            if let recorded = snapshot.synthesisElapsedMilliseconds {
                synthesisMS = max(0, recorded)
            } else if let started = snapshot.synthesisStartedUptime {
                synthesisMS = monotonicElapsedMilliseconds(from: started, to: nowUptime)
            } else {
                synthesisMS = 0
            }
            // Clamp each stage to the end-to-end envelope so an in-progress read
            // taken a hair after the baseline can never report a stage longer than
            // the whole attempt (keeps the ordered invariant the test asserts).
            return NLEReuseSynchronousTiming(
                endToEndElapsedMilliseconds: endToEnd,
                sourceAwaitElapsedMilliseconds: min(sourceAwaitMS, endToEnd),
                sourceAwaitStageStarted: sourceAwaitStarted,
                synthesisElapsedMilliseconds: min(synthesisMS, endToEnd),
                synthesisStageStarted: synthesisStarted
            )
        }

        /// The synchronous-winner timing log fields for `generation`, read from its
        /// live timing state (P1-1). Falls back to explicit zeros / unstarted flags
        /// when no state is registered (e.g. a generation that never armed), so the
        /// terminal log always carries the timing keys.
        func nleSourceReuseSynchronousTimingFields(
            forGeneration generation: Int
        ) -> [String: AutomationLogValue] {
            guard let state = nleSourceReuseTimingStates[generation] else {
                return [
                    "end_to_end_elapsed_ms": .int(0),
                    "source_await_elapsed_ms": .int(0),
                    "source_await_stage_started": .bool(false),
                    "synthesis_elapsed_ms": .int(0),
                    "synthesis_stage_started": .bool(false)
                ]
            }
            let timing = ContentViewModel.nleReuseSynchronousTiming(
                snapshot: state.snapshot(),
                nowUptime: ProcessInfo.processInfo.systemUptime
            )
            return [
                "end_to_end_elapsed_ms": .int(timing.endToEndElapsedMilliseconds),
                "source_await_elapsed_ms": .int(timing.sourceAwaitElapsedMilliseconds),
                "source_await_stage_started": .bool(timing.sourceAwaitStageStarted),
                "synthesis_elapsed_ms": .int(timing.synthesisElapsedMilliseconds),
                "synthesis_stage_started": .bool(timing.synthesisStageStarted)
            ]
        }

        /// Claims the single reuse terminal for `generation`, returning `true` only
        /// the first time (F2 / P1-3). Per-attempt latch ownership, never pruned by
        /// count: the arm site and the generation's own task pass `latch` (the
        /// attempt's own token, alive for as long as the task runs); a project
        /// switch / supersede claims by generation via the live map. A lookup miss
        /// on the no-latch path means the generation already finalized (its entry
        /// was removed) — its single terminal is spent, so it is *not* re-minted
        /// (which is exactly the double-terminal / wrong-release the old
        /// `suffix(8)` prune allowed a very late completion to trigger).
        @discardableResult
        func claimNLESourceReuseTerminal(
            _ generation: Int,
            latch: NLEReuseTerminalLatch? = nil
        ) -> Bool {
            if let latch {
                nleSourceReuseTerminalLatches[generation] = latch
                return latch.claim()
            }
            guard let existing = nleSourceReuseTerminalLatches[generation] else {
                return false
            }
            return existing.claim()
        }

        /// The single main-actor finalizer every reuse exit routes through (F2/F8).
        /// It claims the one terminal for `generation`; the winner publishes /
        /// falls back / logs the superseded-or-cancelled terminal and releases the
        /// retained extraction, while a late loser (already finalized by a
        /// supersede or project switch) only tidies its own handle and never
        /// double-publishes or double-releases.
        func completeNLESourceReuse(
            generation: Int,
            reason: String,
            sourceID: String,
            sourceKey: String,
            compositionCacheKey: String?,
            asset: AVAsset,
            capturedRequestID: UUID,
            capturedProjectSwitchGeneration: Int,
            durationHint: TimeInterval,
            videoFPS: Double,
            outcome: NLESourceReuseOutcome,
            wasInFlight: Bool,
            reuseElapsedMilliseconds: Int,
            sourceAwaitElapsedMilliseconds: Int,
            synthesisElapsedMilliseconds: Int,
            terminalLatch: NLEReuseTerminalLatch,
            capturedRetainedExtractionGeneration: Int?
        ) {
            let timingFields: [String: AutomationLogValue] = [
                "reuse_started_elapsed_ms": .int(reuseElapsedMilliseconds),
                "source_await_elapsed_ms": .int(sourceAwaitElapsedMilliseconds),
                "synthesis_elapsed_ms": .int(synthesisElapsedMilliseconds),
                "end_to_end_elapsed_ms": .int(reuseElapsedMilliseconds)
            ]
            // Capture this reuse's stage timing at the real completion boundary so
            // the run-scoped decode-counts diagnostic can report source-wait and
            // synthesis costs (reset per media-load session).
            NLEWaveformReuseTimingSnapshot.shared.record(
                sourceWaitMS: sourceAwaitElapsedMilliseconds,
                synthesisMS: synthesisElapsedMilliseconds,
                endToEndMS: reuseElapsedMilliseconds
            )
            guard claimNLESourceReuseTerminal(generation, latch: terminalLatch) else {
                // A supersede / project switch already emitted this generation's
                // one terminal and owns the retained-extraction lifecycle; only
                // drop our own stale handle and retire this attempt's spent latch.
                if nleSourceReuseGeneration == generation { nleSourceReuseTask = nil }
                if nleSourceReuseActiveGeneration == generation {
                    nleSourceReuseActiveGeneration = nil
                }
                nleSourceReuseTerminalLatches[generation] = nil
                nleSourceReuseTimingStates[generation] = nil
                return
            }
            let isStale = ContentViewModel.nleSourceReusePublishIsStale(
                cancelled: false,
                capturedReuseGeneration: generation,
                currentReuseGeneration: nleSourceReuseGeneration,
                capturedRequestID: capturedRequestID,
                currentRequestID: waveformRequestID,
                capturedProjectSwitchGeneration: capturedProjectSwitchGeneration,
                currentProjectSwitchGeneration: projectSwitchGeneration
            )
            defer {
                // F2 / P1-3: the winning terminal releases *only* the retained
                // extraction this attempt actually consumed — identity-checked by
                // generation + cache key — so a late completion never releases a
                // newer global retained extraction a subsequent transfer installed.
                // A reuse that read resident peaks owns no retained extraction and
                // releases nothing here. Then drop the live handle and retire the
                // attempt's latch for its generation.
                if let capturedRetainedExtractionGeneration,
                   nleRetainedSourceExtractionTask != nil,
                   nleRetainedSourceExtractionGeneration == capturedRetainedExtractionGeneration,
                   nleRetainedSourceExtractionCacheKey == sourceKey {
                    releaseRetainedNLESourceExtraction(status: "released_after_reuse_terminal")
                }
                if nleSourceReuseGeneration == generation { nleSourceReuseTask = nil }
                if nleSourceReuseActiveGeneration == generation {
                    nleSourceReuseActiveGeneration = nil
                }
                nleSourceReuseTerminalLatches[generation] = nil
                nleSourceReuseTimingStates[generation] = nil
            }

            if case .cancelled(let phase) = outcome {
                logAutomation(
                    "nle_multisource_waveform_source_reuse_superseded",
                    fields: timingFields.merging([
                        "reason": .string(reason),
                        "source_cache_key": .string(sourceKey),
                        "reuse_generation": .int(generation),
                        "cancelled": .bool(true),
                        "cancel_phase": .string(phase),
                        "status": .string("cancelled_before_publish")
                    ]) { _, new in new }
                )
                return
            }
            if isStale {
                logAutomation(
                    "nle_multisource_waveform_source_reuse_superseded",
                    fields: timingFields.merging([
                        "reason": .string(reason),
                        "source_cache_key": .string(sourceKey),
                        "reuse_generation": .int(generation),
                        "current_reuse_generation": .int(nleSourceReuseGeneration),
                        "project_switch_generation": .int(capturedProjectSwitchGeneration),
                        "current_project_switch_generation": .int(projectSwitchGeneration),
                        "cancelled": .bool(false),
                        "status": .string("superseded_before_publish")
                    ]) { _, new in new }
                )
                return
            }
            switch outcome {
            case .synthesized(let synthesis):
                let result = WaveformAsyncLoader.makeResult(
                    requestID: capturedRequestID,
                    sourceID: sourceID,
                    durationHint: durationHint > 0
                        ? durationHint
                        : synthesis.waveform.duration,
                    fps: videoFPS,
                    waveform: synthesis.waveform,
                    // F8: real end-to-end elapsed, never a hardcoded 0.
                    elapsedMilliseconds: reuseElapsedMilliseconds,
                    cacheHit: true,
                    cacheSource: "nle_source_reuse"
                )
                logAutomation(
                    "nle_multisource_waveform_source_reused",
                    fields: timingFields.merging([
                        "reason": .string(reason),
                        "source_cache_key": .string(sourceKey),
                        "source_awaited_in_flight": .bool(wasInFlight),
                        "reused_clip_count": .int(synthesis.reusedClipCount),
                        "gap_point_count": .int(synthesis.gapPointCount),
                        "peak_count": .int(synthesis.waveform.waveform.count),
                        "output_points_per_second": .int(synthesis.outputPointsPerSecond),
                        "sorted_clip_count": .int(synthesis.sortedClipCount),
                        "source_sample_reads": .int(synthesis.sourceSampleReads),
                        "last_audible_point_index": .int(synthesis.lastAudiblePointIndex),
                        "aligned_bucket_count": .int(synthesis.alignedBucketCount),
                        "conservative_bucket_count": .int(synthesis.conservativeBucketCount),
                        "conservative_ratio_per_mille": .int(
                            Self.nleSourceReuseConservativeRatioPerMille(
                                conservativeBucketCount: synthesis.conservativeBucketCount,
                                alignedBucketCount: synthesis.alignedBucketCount
                            )
                        ),
                        "synthesis_complexity_steps": .int(synthesis.complexitySteps),
                        "status": .string("synthesized_from_source")
                    ]) { _, new in new }
                )
                applyWaveformLoadResult(result, filename: sourceID)
            case .missingSource(let missWasInFlight):
                logNLESourceReuseFallback(
                    reason: reason,
                    sourceKey: sourceKey,
                    residentSourcePeaks: false,
                    wasInFlight: missWasInFlight,
                    rejection: "source_peaks_unavailable",
                    timingFields: timingFields
                )
                scheduleWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: compositionCacheKey,
                    requestID: capturedRequestID
                )
            case .rejected(let rejection):
                logNLESourceReuseFallback(
                    reason: reason,
                    sourceKey: sourceKey,
                    residentSourcePeaks: true,
                    wasInFlight: wasInFlight,
                    rejection: rejection,
                    timingFields: timingFields
                )
                scheduleWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: compositionCacheKey,
                    requestID: capturedRequestID
                )
            case .cancelled:
                break  // handled above
            }
        }

        /// Pure staleness seam for the owned source-reuse task's publish gate
        /// (C1). A reuse result must not publish (and instead emits its one
        /// `superseded` terminal) when the task was cancelled, a newer reuse
        /// superseded it (`reuseGeneration`), the waveform request moved on
        /// (`requestID`), or the project switched (`projectSwitchGeneration`).
        /// Extracted so "join during an A→B project switch" and supersede
        /// ownership are provable without a live ContentViewModel.
        nonisolated static func nleSourceReusePublishIsStale(
            cancelled: Bool,
            capturedReuseGeneration: Int,
            currentReuseGeneration: Int,
            capturedRequestID: UUID,
            currentRequestID: UUID,
            capturedProjectSwitchGeneration: Int,
            currentProjectSwitchGeneration: Int
        ) -> Bool {
            cancelled
                || capturedReuseGeneration != currentReuseGeneration
                || capturedRequestID != currentRequestID
                || capturedProjectSwitchGeneration != currentProjectSwitchGeneration
        }

        /// Conservative-fallback ratio, in per-mille (×1000), over the buckets
        /// that actually carried a source contribution. `conservative` buckets are
        /// the unaligned edge buckets whose max is an honest over-read; `aligned`
        /// buckets are exact. Pure so a fixture can assert the measured ratio.
        nonisolated static func nleSourceReuseConservativeRatioPerMille(
            conservativeBucketCount: Int,
            alignedBucketCount: Int
        ) -> Int {
            let total = max(0, conservativeBucketCount) + max(0, alignedBucketCount)
            guard total > 0 else { return 0 }
            return Int((Double(max(0, conservativeBucketCount)) / Double(total) * 1000).rounded())
        }

        /// Terminal fallback diagnostic for the reuse task: reuse did not apply
        /// (missing/mismatched source or a rejected synthesis) so the full
        /// composition decode runs instead.
        func logNLESourceReuseFallback(
            reason: String,
            sourceKey: String,
            residentSourcePeaks: Bool,
            wasInFlight: Bool,
            rejection: String,
            timingFields: [String: AutomationLogValue] = [:]
        ) {
            logAutomation(
                "nle_multisource_waveform_source_reuse_fallback",
                fields: timingFields.merging([
                    "reason": .string(reason),
                    "source_cache_key": .string(sourceKey),
                    "resident_source_peaks": .bool(residentSourcePeaks),
                    "source_awaited_in_flight": .bool(wasInFlight),
                    "rejection": .string(rejection),
                    "status": .string("decoding_composition")
                ]) { _, new in new }
            )
        }

        /// Cancels and releases the owned source-reuse task on a project switch
        /// or composition supersede (C1). The cancelled task emits its single
        /// `superseded` terminal when it lands; the handle is released here so no
        /// stale source/reuse work or captured asset ref lingers.
        func cancelInFlightNLESourceReuse() {
            // F2: synchronous main-actor finalization — claim and log the active
            // generation's single terminal NOW, rather than relying on the
            // detached task's late completion. The task is then cancelled (its
            // late completion recognizes the already-claimed terminal and only
            // tidies its handle), so no detached orphan lingers.
            if let generation = nleSourceReuseActiveGeneration,
               claimNLESourceReuseTerminal(generation) {
                // P1-1: log this generation's real monotonic stage timing (whatever
                // stage it had reached) so a synchronous project-switch/supersede
                // winner records source_await/synthesis/end_to_end instead of 0.
                logAutomation(
                    "nle_multisource_waveform_source_reuse_superseded",
                    fields: nleSourceReuseSynchronousTimingFields(forGeneration: generation)
                        .merging([
                            "reuse_generation": .int(generation),
                            "cancelled": .bool(true),
                            "status": .string("cancelled_project_switch_or_supersede")
                        ]) { _, new in new }
                )
                nleSourceReuseTimingStates[generation] = nil
            }
            nleSourceReuseTask?.cancel()
            nleSourceReuseTask = nil
            nleSourceReuseActiveGeneration = nil
            // A project switch / composition supersede also cancels and releases
            // the retained source extraction immediately (its captured asset ref
            // and waiter are dropped now, not lazily), claiming exactly one
            // terminal for its generation.
            releaseRetainedNLESourceExtraction(status: "cancelled_project_switch_or_supersede")
        }

        /// F1 ownership transfer: move the still-running *source* waveform
        /// extraction out of the presentation slot (`waveformLoadTask`) into a
        /// generation-scoped retained holder *without cancelling it*, so the
        /// placeholder's `cancelWaveformLoad` cannot kill the original source
        /// decode before any reuse waiter exists. The retained extraction runs to
        /// completion (storing its peaks in the shared cache) and the composition
        /// reuse path awaits/reads it — extraction stays 1, the composition never
        /// re-decodes. A no-op unless reuse is enabled, a primary source key is
        /// known, and a source extraction is actually in flight.
        func transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: String) {
            guard isNLESourceReuseEnabled,
                  let sourceKey = nlePrimarySourceWaveformCacheKey,
                  let sourceTask = waveformLoadTask,
                  // F1: only adopt the in-flight decode when its tracked provenance
                  // says it is the *primary raw-source* extraction for exactly this
                  // key and current request. A composition-audio fallback / file /
                  // other task in the slot (e.g. one a reuse miss just scheduled) is
                  // rejected here, so its peaks can never be transferred as raw
                  // source peaks and corrupt trim/reorder/gap mapping.
                  let provenance = nleActiveWaveformTaskProvenance,
                  provenance.kind == .primarySource,
                  provenance.cacheKey == sourceKey,
                  provenance.requestID == waveformRequestID else {
                if let provenance = nleActiveWaveformTaskProvenance,
                   provenance.kind != .primarySource,
                   nlePrimarySourceWaveformCacheKey != nil,
                   waveformLoadTask != nil {
                    // A live but non-source task was in the slot — record the
                    // refused transfer so a device A/B run proves the guard fired
                    // instead of silently adopting the wrong task.
                    logAutomation(
                        "nle_multisource_waveform_source_extraction_transfer_skipped",
                        fields: [
                            "reason": .string(reason),
                            "active_task_kind": .string(provenance.kind.rawValue),
                            "active_cache_key": .string(provenance.cacheKey ?? ""),
                            "primary_source_cache_key": .string(nlePrimarySourceWaveformCacheKey ?? ""),
                            "status": .string("not_primary_source_task")
                        ]
                    )
                }
                return
            }
            // Supersede any prior retained extraction first (exactly-one terminal).
            releaseRetainedNLESourceExtraction(status: "superseded_by_new_transfer")
            nleRetainedSourceExtractionGeneration &+= 1
            let generation = nleRetainedSourceExtractionGeneration
            nleRetainedSourceExtractionTask = sourceTask
            nleRetainedSourceExtractionCacheKey = sourceKey
            // Detach from the presentation slot so the placeholder's
            // cancelWaveformLoad leaves the transferred extraction untouched. The
            // provenance moves with it (the slot is now empty).
            waveformLoadTask = nil
            nleActiveWaveformTaskProvenance = nil
            logAutomation(
                "nle_multisource_waveform_source_extraction_ownership_transferred",
                fields: [
                    "reason": .string(reason),
                    "source_cache_key": .string(sourceKey),
                    "retained_generation": .int(generation),
                    "status": .string("retained_uncancelled_for_reuse")
                ]
            )
        }

        /// Cancels and releases the retained source extraction, dropping its task /
        /// waiter / captured asset ref immediately and emitting exactly one
        /// terminal diagnostic for its generation (F2). Idempotent and safe when
        /// nothing is retained.
        func releaseRetainedNLESourceExtraction(status: String) {
            guard let task = nleRetainedSourceExtractionTask else { return }
            let generation = nleRetainedSourceExtractionGeneration
            let sourceKey = nleRetainedSourceExtractionCacheKey
            task.cancel()
            nleRetainedSourceExtractionTask = nil
            nleRetainedSourceExtractionCacheKey = nil
            // Exactly-one terminal per generation. P1-3: never pruned — each
            // retained generation is released exactly once synchronously from a
            // main-actor helper (no late detached task reclaims it), so a stale
            // generation can never be re-released or re-logged.
            if nleRetainedSourceExtractionTerminalGenerations.insert(generation).inserted {
                logAutomation(
                    "nle_multisource_waveform_source_extraction_released",
                    fields: [
                        "source_cache_key": .string(sourceKey ?? ""),
                        "retained_generation": .int(generation),
                        "status": .string(status)
                    ]
                )
            }
        }

        func updateSpeechRegionLoadProgress(requestID: UUID, progress: Double) {
            guard case .loading(let currentRequestID, _) = waveformSpeechRegionLoadState,
                  currentRequestID == requestID else { return }
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: progress)
            ContinuedAnalysisTaskCoordinator.shared.update(.vad, progress: progress)
        }

        func beginWaveformSpeechRegionDisplayProgress(requestID: UUID) {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgress = 0
            waveformSpeechRegionDisplayProgressTask = Task { @MainActor [weak self] in
                guard let self else { return }
                var displayed = 0.0
                while !Task.isCancelled {
                    guard case .loading(let currentRequestID, let realProgress) = self.waveformSpeechRegionLoadState,
                          currentRequestID == requestID else {
                        return
                    }
                    let clampedRealProgress = min(0.95, max(0, realProgress))
                    let syntheticProgress = min(0.95, displayed + 0.008)
                    let targetProgress = max(0.02, clampedRealProgress, syntheticProgress)
                    let easedProgress = displayed + max(0.003, (targetProgress - displayed) * 0.32)
                    displayed = min(0.95, max(displayed, easedProgress))
                    self.waveformSpeechRegionDisplayProgress = displayed
                    try? await Task.sleep(nanoseconds: 80_000_000)
                }
            }
        }

        func finishWaveformSpeechRegionDisplayProgress(requestID: UUID) {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgressTask = Task { @MainActor [weak self] in
                guard let self else { return }
                let startProgress = min(1, max(0, self.waveformSpeechRegionDisplayProgress))
                for step in 1...6 {
                    guard !Task.isCancelled else { return }
                    let fraction = Double(step) / 6.0
                    self.waveformSpeechRegionDisplayProgress = startProgress + ((1 - startProgress) * fraction)
                    try? await Task.sleep(nanoseconds: 45_000_000)
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled else { return }
                self.waveformSpeechRegionDisplayProgress = 0
                self.waveformSpeechRegionDisplayProgressTask = nil
            }
        }

        func resetWaveformSpeechRegionDisplayProgress() {
            waveformSpeechRegionDisplayProgressTask?.cancel()
            waveformSpeechRegionDisplayProgressTask = nil
            waveformSpeechRegionDisplayProgress = 0
        }

        func snapAndMergeSpeechRanges(from rawRanges: [WaveformSpeechRange], fps: Double) -> [WaveformSpeechRange] {
            let normalizedFPS = FrameClockSync.normalizeFPS(fps)
            let snapped = rawRanges.map { range -> WaveformSpeechRange in
                let startFrame = FrameClockSync.frame(for: range.start, fps: normalizedFPS, mode: .nearest)
                let endFrame = max(startFrame + 1, FrameClockSync.frame(for: range.end, fps: normalizedFPS, mode: .nearest))
                return WaveformSpeechRange(
                    start: FrameClockSync.time(for: startFrame, fps: normalizedFPS),
                    end: FrameClockSync.time(for: endFrame, fps: normalizedFPS)
                )
            }

            let sorted = snapped.sorted { $0.start < $1.start }
            guard var current = sorted.first else {
                return []
            }

            var merged: [WaveformSpeechRange] = []
            merged.reserveCapacity(sorted.count)

            for range in sorted.dropFirst() {
                if range.start <= current.end {
                    current = WaveformSpeechRange(start: current.start, end: max(current.end, range.end))
                } else {
                    merged.append(current)
                    current = range
                }
            }
            merged.append(current)
            return merged
        }

        func snapSpeechRangesToFPS(_ fps: Double) {
            waveformSpeechRanges = snapAndMergeSpeechRanges(from: waveformSpeechRanges, fps: fps)
        }
}

/// Weak references are runtime-synchronized by Swift. This wrapper lets the
/// detached detector callbacks retain the reference container, not the model.
private nonisolated final class WeakCutAnalysisOwner: @unchecked Sendable {
    weak var value: ContentViewModel?

    init(_ value: ContentViewModel) {
        self.value = value
    }
}

extension ContentViewModel {
    /// Exports the current combined waveform+VAD analysis into the project's
    /// assets directory (`AISSProjectVADAssetStore`) so reopening the project
    /// skips re-analysis. No-op when no analysis has run for this source or the
    /// cache entry is missing/invalid.
    func saveWaveformVADProjectAssetIfPossible(projectURL: URL) {
        guard let key = waveformVADProjectAssetResolvedCacheKey else { return }
        let saved = AISSProjectVADAssetStore.saveAsset(
            resolvedCacheKey: key,
            projectURL: projectURL
        )
        logAutomation(
            "project_vad_asset_saved",
            fields: [
                "saved": .bool(saved),
                "project": .string(projectURL.lastPathComponent),
                "cache_key_length": .int(key.count),
                "status": .string(saved ? "ok" : "no_cache_entry")
            ]
        )
    }
}
