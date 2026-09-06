import Foundation
import AVFoundation
@_spi(Tuning) import TaptionCutAnalysisKit
import TaptionSpeechPolicy

nonisolated enum VideoClipAnalysisRunIntent: String, Sendable {
    case standaloneManual = "standalone_manual"
    case combinedExplicitStage = "combined_explicit_stage"
    case automaticConcurrent = "automatic_concurrent"
    case deviceValidation = "device_validation"

    var prefersMaximumPerformance: Bool {
        self == .automaticConcurrent
    }

    var resetsExistingSplits: Bool {
        self != .automaticConcurrent
    }

    var usesSealedRuntime: Bool {
        self != .automaticConcurrent
    }
}

nonisolated enum VideoClipAnalysisZeroCandidateRecoveryPolicy {
    static func shouldRun(
        candidateCount: Int,
        decodedFrameCount: Int,
        totalFrames: Int,
        unexplainedTransitionPeakCount: Int = 0
    ) -> Bool {
        guard totalFrames > 1,
              decodedFrameCount >= Int((Double(totalFrames) * 0.95).rounded(.up)) else {
            return false
        }
        return candidateCount == 0 || unexplainedTransitionPeakCount > 0
    }

    /// A partial sealed result can still leave a transition peak unexplained.
    /// This is an evidence gate for the existing precise detector, not a second
    /// acceptance threshold: continuous motion remains subject to the detector's
    /// normal verification and rejection rules.
    static func unexplainedTransitionPeakFrames(
        detectedFrames: [Int],
        diagnostics: [CutAnalysisTransitionDiagnostic],
        totalFrames: Int
    ) -> [Int] {
        guard totalFrames > 1 else { return [] }
        let accepted = detectedFrames.filter { $0 > 0 && $0 < totalFrames }
        let ordered = diagnostics.sorted { $0.frame < $1.frame }
        guard ordered.count >= 3 else { return [] }

        func score(_ diagnostic: CutAnalysisTransitionDiagnostic) -> Double {
            max(
                diagnostic.hard,
                diagnostic.structural,
                diagnostic.localChange,
                diagnostic.persistentChange,
                diagnostic.edgeFlowImpulseScore,
                diagnostic.edgeFlowRegionalImpulseScore
            )
        }

        var peaks: [Int] = []
        for index in ordered.indices.dropFirst().dropLast() {
            let diagnostic = ordered[index]
            let value = score(diagnostic)
            guard qualifiesForPreciseRecovery(
                    hardScore: diagnostic.hard,
                    strongestOtherScore: max(
                        diagnostic.structural,
                        diagnostic.localChange,
                        diagnostic.persistentChange,
                        diagnostic.edgeFlowImpulseScore,
                        diagnostic.edgeFlowRegionalImpulseScore
                    )
                  ),
                  value >= score(ordered[index - 1]),
                  value >= score(ordered[index + 1]),
                  shouldRecoverTransitionPeak(
                      at: diagnostic.frame,
                      detectedFrames: accepted,
                      totalFrames: totalFrames
                  ) else {
                continue
            }
            peaks.append(min(max(1, diagnostic.frame), totalFrames - 1))
        }
        return Array(Set(peaks)).sorted()
    }

    static func shouldRecoverTransitionPeak(
        at frame: Int,
        detectedFrames: [Int],
        totalFrames: Int
    ) -> Bool {
        guard frame > 0, frame < totalFrames else { return false }
        // An adjacent sealed result is not exact evidence. Let the frame-step
        // verifier decide whether an 89/91 provisional boundary belongs at 90;
        // an already exact frame needs no second pass.
        return !detectedFrames.contains(frame)
    }

    static func reconciledConfirmedFrames(
        detectedFrames: [Int],
        recoveredFrames: [Int],
        totalFrames: Int,
        replacementRadius: Int = 2
    ) -> [Int] {
        let validRange = 1..<max(1, totalFrames)
        var reconciled = detectedFrames.filter(validRange.contains)
        for recoveredFrame in recoveredFrames.filter(validRange.contains) {
            reconciled.removeAll {
                abs($0 - recoveredFrame) <= max(0, replacementRadius)
            }
            reconciled.append(recoveredFrame)
        }
        return Array(Set(reconciled)).sorted()
    }

    static func qualifiesForPreciseRecovery(
        hardScore: Double,
        strongestOtherScore: Double
    ) -> Bool {
        hardScore >= 0.35 || strongestOtherScore >= 0.55
    }
}

private nonisolated struct VideoClipAnalysisZeroCandidateDiagnostics: Sendable {
    let transitionMetricCount: Int
    let evaluatedFlowCount: Int
    let topologyEvidenceCount: Int
    let trajectoryEvidenceCount: Int
    let lowTextureEvidenceCount: Int
    let maximumHardScore: Double
    let maximumStructuralScore: Double
    let maximumFlowImpulseScore: Double
    let maximumTopologyScore: Double
    let maximumTrajectoryScore: Double

    init(_ diagnostics: [CutAnalysisTransitionDiagnostic]) {
        transitionMetricCount = diagnostics.count
        evaluatedFlowCount = diagnostics.filter {
            $0.edgeFlowSupport > 0
                || $0.edgeFlowRegionalSupport > 0
                || $0.edgeFlowSpatialTileCoverage > 0
        }.count
        topologyEvidenceCount = diagnostics.filter {
            $0.edgeFlowRegionalTopologySupport > 0
                || $0.edgeFlowRegionalTopologyTurnover > 0
        }.count
        trajectoryEvidenceCount = diagnostics.filter {
            $0.edgeFlowEffectiveTrajectoryImpulseScore > 0
                || $0.edgeFlowTrajectoryConsensusScore > 0
        }.count
        lowTextureEvidenceCount = diagnostics.filter {
            $0.lowTexturePersistentAppearance > 0
                || $0.lowTexturePersistentArea > 0
        }.count
        maximumHardScore = diagnostics.lazy.map(\.hard).max() ?? 0
        maximumStructuralScore = diagnostics.lazy.map(\.structural).max() ?? 0
        maximumFlowImpulseScore = diagnostics.lazy.map(\.edgeFlowImpulseScore).max() ?? 0
        maximumTopologyScore = diagnostics.lazy.map {
            max(
                $0.edgeFlowRegionalTopologySupport,
                $0.edgeFlowRegionalTopologyTurnover
            )
        }.max() ?? 0
        maximumTrajectoryScore = diagnostics.lazy.map(
            \.edgeFlowEffectiveTrajectoryImpulseScore
        ).max() ?? 0
    }
}

private nonisolated struct VideoClipAnalysisTiming: Sendable {
    let analyzerResultUptime: TimeInterval
    let diagnosticsStartedUptime: TimeInterval
    let diagnosticsEndedUptime: TimeInterval
    let recoveryStartedUptime: TimeInterval
    let recoveryEndedUptime: TimeInterval
}

nonisolated enum VideoClipAnalysisProgressMapper {
    static func overallFraction(for progress: CutAnalysisProgress) -> Double {
        let localFraction = progress.fractionCompleted
        switch progress.stage {
        case .preparing:
            return 0
        case .decoding:
            return 0.02 + (0.63 * localFraction)
        case .hardCuts:
            return 0.65 + (0.04 * localFraction)
        case .structuralCuts:
            return 0.69 + (0.04 * localFraction)
        case .localChanges:
            return 0.73 + (0.04 * localFraction)
        case .motionJumps:
            return 0.77 + (0.04 * localFraction)
        case .faceCandidates:
            return 0.81 + (0.04 * localFraction)
        case .gradualTransitions:
            return 0.85 + (0.09 * localFraction)
        case .refining:
            return 0.94 + (0.05 * localFraction)
        case .complete:
            return 1
        @unknown default:
            return 0
        }
    }
}

nonisolated enum VideoClipAnalysisDisplayStage: String, Equatable, Sendable {
    case preparing
    case decoding
    case analyzing
    case refining
    case complete
}

/// App-owned presentation detail for a cut-analysis run. The sealed runtime
/// remains the source of progress units; this type only turns those units into
/// a stable, privacy-safe status row and a deliberately ranged ETA.
nonisolated struct VideoClipAnalysisProgressDetail: Equatable, Sendable {
    let stage: VideoClipAnalysisDisplayStage
    let precisionStep: Int
    let overallFraction: Double
    let completedUnits: Int
    let totalUnits: Int
    let totalFrames: Int
    let elapsedSeconds: TimeInterval
    let estimatedRemainingLowerSeconds: TimeInterval?
    let estimatedRemainingUpperSeconds: TimeInterval?

    var hasEstimatedRemainingRange: Bool {
        estimatedRemainingLowerSeconds != nil
            && estimatedRemainingUpperSeconds != nil
    }
}

nonisolated enum VideoClipAnalysisProgressEstimator {
    static let minimumElapsedSecondsForETA: TimeInterval = 3
    static let minimumOverallFractionForETA = 0.03

    static func initial(
        precisionStep: Int,
        totalFrames: Int
    ) -> VideoClipAnalysisProgressDetail {
        makeDetail(
            stage: .preparing,
            precisionStep: precisionStep,
            overallFraction: 0,
            completedUnits: 0,
            totalUnits: 0,
            totalFrames: totalFrames,
            elapsedSeconds: 0
        )
    }

    static func detail(
        for progress: CutAnalysisProgress,
        precisionStep: Int,
        totalFrames: Int,
        elapsedSeconds: TimeInterval,
        minimumOverallFraction: Double,
        maximumOverallFraction: Double = 1
    ) -> VideoClipAnalysisProgressDetail {
        makeDetail(
            stage: displayStage(for: progress.stage),
            precisionStep: precisionStep,
            overallFraction: min(
                maximumOverallFraction,
                max(
                    minimumOverallFraction,
                    VideoClipAnalysisProgressMapper.overallFraction(for: progress)
                )
            ),
            completedUnits: progress.completedUnits,
            totalUnits: progress.totalUnits,
            totalFrames: totalFrames,
            elapsedSeconds: elapsedSeconds
        )
    }

    static func legacyDetail(
        overallFraction: Double,
        precisionStep: Int,
        totalFrames: Int,
        elapsedSeconds: TimeInterval
    ) -> VideoClipAnalysisProgressDetail {
        let fraction = min(1, max(0, overallFraction))
        let stage: VideoClipAnalysisDisplayStage
        switch fraction {
        case 0:
            stage = .preparing
        case ..<0.95:
            stage = .analyzing
        case ..<1:
            stage = .refining
        default:
            stage = .complete
        }
        return makeDetail(
            stage: stage,
            precisionStep: precisionStep,
            overallFraction: fraction,
            completedUnits: 0,
            totalUnits: 0,
            totalFrames: totalFrames,
            elapsedSeconds: elapsedSeconds
        )
    }

    private static func makeDetail(
        stage: VideoClipAnalysisDisplayStage,
        precisionStep: Int,
        overallFraction: Double,
        completedUnits: Int,
        totalUnits: Int,
        totalFrames: Int,
        elapsedSeconds: TimeInterval
    ) -> VideoClipAnalysisProgressDetail {
        let fraction = min(1, max(0, overallFraction))
        let elapsed = max(0, elapsedSeconds)
        let remainingRange = estimatedRemainingRange(
            overallFraction: fraction,
            elapsedSeconds: elapsed
        )
        return VideoClipAnalysisProgressDetail(
            stage: stage,
            precisionStep: precisionStep,
            overallFraction: fraction,
            completedUnits: max(0, completedUnits),
            totalUnits: max(0, totalUnits),
            totalFrames: max(0, totalFrames),
            elapsedSeconds: elapsed,
            estimatedRemainingLowerSeconds: remainingRange?.lowerBound,
            estimatedRemainingUpperSeconds: remainingRange?.upperBound
        )
    }

    private static func estimatedRemainingRange(
        overallFraction: Double,
        elapsedSeconds: TimeInterval
    ) -> ClosedRange<TimeInterval>? {
        guard elapsedSeconds >= minimumElapsedSecondsForETA,
              overallFraction >= minimumOverallFractionForETA,
              overallFraction < 0.995 else { return nil }
        let pointEstimate = elapsedSeconds * (1 - overallFraction) / overallFraction
        guard pointEstimate.isFinite, pointEstimate > 0 else { return nil }
        let lower = max(1, pointEstimate * 0.80)
        let upper = max(lower, pointEstimate * 1.25)
        return lower...upper
    }

    private static func displayStage(
        for stage: CutAnalysisProgressStage
    ) -> VideoClipAnalysisDisplayStage {
        switch stage {
        case .preparing:
            return .preparing
        case .decoding:
            return .decoding
        case .hardCuts, .structuralCuts, .localChanges, .motionJumps,
             .faceCandidates, .gradualTransitions:
            return .analyzing
        case .refining:
            return .refining
        case .complete:
            return .complete
        @unknown default:
            return .analyzing
        }
    }
}

extension ContentViewModel {
        func beginVideoCutContinuedAnalysis() {
            finishVideoCutContinuedAnalysis(success: false)
            videoCutAnalysisContinuedAnalysisLease =
                ContinuedAnalysisTaskCoordinator.shared.begin(
                    components: [.videoCutAnalysis]
                )
        }

        func updateVideoCutContinuedAnalysis(progress: Double) {
            guard let lease = videoCutAnalysisContinuedAnalysisLease else { return }
            ContinuedAnalysisTaskCoordinator.shared.update(
                .videoCutAnalysis,
                progress: progress,
                lease: lease
            )
        }

        func finishVideoCutContinuedAnalysis(success: Bool) {
            guard let lease = videoCutAnalysisContinuedAnalysisLease else { return }
            ContinuedAnalysisTaskCoordinator.shared.finish(
                .videoCutAnalysis,
                success: success,
                lease: lease
            )
            videoCutAnalysisContinuedAnalysisLease = nil
        }

        func beginWaveformVADContinuedAnalysis() {
            finishWaveformVADContinuedAnalysis(success: false)
            waveformSpeechRegionSession.replaceContinuedAnalysisLease(
                ContinuedAnalysisTaskCoordinator.shared.begin(components: [.vad])
            )
        }

        func updateWaveformVADContinuedAnalysis(progress: Double) {
            guard let lease = waveformSpeechRegionSession.continuedAnalysisLease else {
                return
            }
            ContinuedAnalysisTaskCoordinator.shared.update(
                .vad,
                progress: progress,
                lease: lease
            )
        }

        func finishWaveformVADContinuedAnalysis(success: Bool) {
            guard let lease = waveformSpeechRegionSession.continuedAnalysisLease else {
                return
            }
            ContinuedAnalysisTaskCoordinator.shared.finish(
                .vad,
                success: success,
                lease: lease
            )
            waveformSpeechRegionSession.replaceContinuedAnalysisLease(nil)
        }

        func handleContinuedAnalysisExpiration() {
            clearCombinedAutoCaptionMenuRunSummary(reason: "continued_processing_expired")
            if whisperUserRecognitionTask != nil {
                stopWhisperRecognition()
            }
            cancelBackgroundCutBoundaryDetection(reason: "continued_processing_expired")
            cancelSpeakerDiarization(reason: "continued_processing_expired")
            cancelWaveformLoad(resetState: false)
            logAutomation(
                "continued_analysis_runtime_cancelled_after_expiration",
                fields: ["status": .string("cancelled")]
            )
            ContinuedAnalysisTaskCoordinator.shared
                .cancelSessionAfterExpiredBackgroundContinuation()
        }

        func reloadWaveformSpeechRegionsForCurrentMedia(reason: WaveformSpeechRegionReloadReason) {
            waveformSpeechRanges = []
            waveformSpeechRegionSession.cancel(resetRequestID: true)
            finishWaveformVADContinuedAnalysis(success: false)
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
            guard selectedVideoURL != nil || player?.currentItem?.asset != nil else {
                statusMessage = AppUIStrings.waveformVADNeedsVideoMessage
                EditorStatusEventCenter.post(AppUIStrings.waveformVADNeedsVideoMessage)
                logAutomation(
                    "waveform_speech_region_manual_start_rejected",
                    fields: [
                        "status": .string("validation_failed"),
                        "reason": .string("missing_media")
                    ]
                )
                return
            }
            waveformSpeechRanges = []
            guard editorInterfaceSettings.waveformVADEnabled else {
                waveformSpeechRegionSession.cancel(resetRequestID: true)
                finishWaveformVADContinuedAnalysis(success: false)
                waveformSpeechRegionLoadState = .idle
                resetWaveformSpeechRegionDisplayProgress()
                return
            }

            beginWaveformVADContinuedAnalysis()

            if let runtimeOverrides = loadedMediaRuntimeOverrides,
               runtimeOverrides.prefersPlayerAssetWaveformReload,
               let asset = player?.currentItem?.asset,
               let sourceID = runtimeOverrides.waveformSourceID {
                let requestID = waveformSpeechRegionSession.beginRequest()
                waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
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
                scheduleWaveformSpeechRegionLoad(
                    from: selectedVideoURL,
                    requestID: requestID,
                    reason: reason
                )
                return
            }

            guard let asset = player?.currentItem?.asset else {
                waveformSpeechRegionSession.cancel(resetRequestID: true)
                finishWaveformVADContinuedAnalysis(success: false)
                return
            }

            let requestID = waveformSpeechRegionSession.beginRequest()
            waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.0)
            let sourceID = selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName
            scheduleWaveformSpeechRegionLoad(
                from: asset,
                sourceID: sourceID,
                cacheKey: selectedPhotoLibraryVideoIdentifier,
                requestID: requestID,
                reason: reason
            )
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

        /// User-requested "클립 분석" (clip analysis): frame-precise video-cut
        /// detection decoupled from speech VAD. A required intent prevents a new
        /// automatic caller from silently adopting the sealed full-frame
        /// runtime. Standalone and explicit combined-menu stages use it;
        /// concurrent Auto Caption retains the existing app detector.
        @discardableResult
        func startVideoClipAnalysisDetection(
            intent: VideoClipAnalysisRunIntent,
            restartActiveScan: Bool = false,
            precisionStepOverride: Int? = nil,
            powerRoute: AutoCaptionPowerRoute? = nil
        ) -> Bool {
            let detectionSource = "clip_analysis_precise_detection"
            let analysisRunID = UUID()
            let sourceRevision = metadataRequestID.uuidString
            let requestedRoute = intent.rawValue
            let requestedPrecisionStep = clipAnalysisPrecisionStep
            let precisionStep = ClipAnalysisSettingsStore.clampedPrecisionStep(
                precisionStepOverride ?? requestedPrecisionStep
            )
            let resolvedPowerRoute = powerRoute ?? AutoCaptionPowerDeviceSnapshot.currentRoute()
            let powerAuthorization = AutoCaptionPowerRunPolicy.authorization(
                route: resolvedPowerRoute,
                requestedCutPrecisionStep: precisionStep
            )
            let effectiveRoute = intent.usesSealedRuntime
                ? "sealed_runtime"
                : "legacy_precise_detector"
            let prefersMaximumPerformance = intent.prefersMaximumPerformance
            let resetsExistingSplits = intent.resetsExistingSplits
            let thermalState = ProcessInfo.processInfo.thermalState
            let memoryStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            let allowsMaximumPerformance = prefersMaximumPerformance
                && thermalState != .serious
                && thermalState != .critical
                && memoryStage.lowercased() != "critical"
            let hadActiveScan = cutBoundaryDetectionTask != nil
                && cutBoundaryDetectionLastStatus == "clip_analysis_started"
            logAutomation(
                "clip_analysis_scan_requested",
                fields: [
                    "source": .string(detectionSource),
                    "run_id": .string(analysisRunID.uuidString),
                    "requested_route": .string(requestedRoute),
                    "effective_route": .string(effectiveRoute),
                    "source_revision": .string(sourceRevision),
                    "had_active_scan": .bool(hadActiveScan),
                    "restart_active_scan": .bool(restartActiveScan),
                    "requested_precision_step": .int(requestedPrecisionStep),
                    "effective_precision_step": .int(precisionStep),
                    "power_route": .string(resolvedPowerRoute.rawValue),
                    "lifecycle": .string("requested")
                ]
            )
            guard powerAuthorization.allowsCutAnalysis else {
                statusMessage = AppUIStrings.cutAnalysisExternalPowerRequiredMessage
                logAutomation(
                    "clip_analysis_scan_refused",
                    fields: [
                        "source": .string(detectionSource),
                        "run_id": .string(analysisRunID.uuidString),
                        "requested_route": .string(requestedRoute),
                        "effective_route": .string(effectiveRoute),
                        "source_revision": .string(sourceRevision),
                        "power_route": .string(resolvedPowerRoute.rawValue),
                        "reason": .string(
                            powerAuthorization.cutAnalysisBlockReason
                                ?? "external_power_required"
                        ),
                        "status": .string("not_started"),
                        "lifecycle": .string("refused")
                    ]
                )
                return false
            }
            if hadActiveScan && !restartActiveScan {
                logAutomation(
                    "clip_analysis_scan_reused",
                    fields: [
                        "source": .string(detectionSource),
                        "run_id": .string(analysisRunID.uuidString),
                        "requested_route": .string(requestedRoute),
                        "effective_route": .string(effectiveRoute),
                        "source_revision": .string(sourceRevision),
                        "status": .string("already_running"),
                        "lifecycle": .string("reused")
                    ]
                )
                return true
            }
            // A second explicit Auto Caption pass is a new source-analysis
            // request, even when the previous pass is still unwinding. Do not
            // reuse the old task: cancel it, replace its request token below,
            // and let stale callbacks fail their request/revision guards.
            cancelBackgroundCutBoundaryDetection(reason: "clip_analysis_started")
            let totalFrames = max(0, videoState.totalFrames)
            let duration = videoState.durationFrameTime
            guard let resolved = resolvedPrimaryAnalysisAsset(), totalFrames > 1, duration > 0 else {
                cutBoundaryDetectionLastStatus = "clip_analysis_skipped"
                cutBoundaryDetectionLastSampleCount = 0
                logAutomation(
                    "clip_analysis_scan_skipped",
                    fields: [
                        "source": .string(detectionSource),
                        "run_id": .string(analysisRunID.uuidString),
                        "requested_route": .string(requestedRoute),
                        "effective_route": .string(effectiveRoute),
                        "source_revision": .string(sourceRevision),
                        "total_frames": .int(totalFrames),
                        "status": .string("missing_asset_or_empty_timeline"),
                        "lifecycle": .string("skipped")
                    ]
                )
                return false
            }

            // Publish the new stage before timeline reset, logging, or runtime
            // preparation. The merged Auto Caption control can therefore swap
            // from the completed recognition bar to Cut Analysis in the same
            // main-actor turn that accepted the run.
            clipAnalysisProgress = 0
            clipAnalysisProgressDetail = VideoClipAnalysisProgressEstimator.initial(
                precisionStep: precisionStep,
                totalFrames: totalFrames
            )

            // clip-analysis-fresh-rerun: re-running is a "detect from scratch" action,
            // so collapse any existing cut splits first. Resolve the source before
            // mutating the timeline so a missing asset cannot erase valid splits.
            beginProgressiveClipAnalysisEditBatch()
            let didResetSplits = resetsExistingSplits
                ? resetNLETimelineToSingleClipForFreshVAD(defersEditCommit: true)
                : false
            let asset = resolved.asset
            let sourceName = resolved.sourceName
            let fps = videoState.normalizedFPS
            let mediaRequestID = metadataRequestID
            let detectionRequestID = analysisRunID
            cutBoundaryDetectionRequestID = detectionRequestID
            cutBoundaryDetectionLastTerminalRequestID = nil
            cutBoundaryDetectionLastStatus = "clip_analysis_started"
            cutBoundaryDetectionLastSampleCount = 0
            logAutomation(
                "clip_analysis_scan_started",
                fields: [
                    "source": .string(detectionSource),
                    "source_name": .string(sourceName),
                    "ground_truth_video_id": .string(
                        ProcessInfo.processInfo.environment[
                            "TAPTION_CUT_ANALYSIS_GROUND_TRUTH_VIDEO_ID"
                        ] ?? ""
                    ),
                    "run_id": .string(analysisRunID.uuidString),
                    "requested_route": .string(requestedRoute),
                    "effective_route": .string(effectiveRoute),
                    "source_revision": .string(sourceRevision),
                    "total_frames": .int(totalFrames),
                    "fps": .double(fps),
                    "duration_sec": .double(duration),
                    "did_reset_existing_splits": .bool(didResetSplits),
                    "precision_step": .int(precisionStep),
                    "requested_precision_step": .int(requestedPrecisionStep),
                    "effective_precision_step": .int(precisionStep),
                    "power_route": .string(resolvedPowerRoute.rawValue),
                    "run_intent": .string(intent.rawValue),
                    "analysis_engine": .string(
                        intent.usesSealedRuntime
                            ? "taption_cut_analysis_kit_v1_3"
                            : "legacy_precise_detector"
                    ),
                    "performance_mode": .string(
                        allowsMaximumPerformance ? "concurrent_max" : "adaptive_safe"
                    ),
                    "concurrent_auto_caption": .bool(prefersMaximumPerformance),
                    "thermal_state": .int(Int(thermalState.rawValue)),
                    "memory_pressure_stage": .string(memoryStage),
                    "lifecycle": .string("started")
                ]
            )
            let analysisStartedAt = ProcessInfo.processInfo.systemUptime
            beginVideoCutContinuedAnalysis()
            let analysisPriority: TaskPriority = allowsMaximumPerformance
                ? .userInitiated
                : AdaptiveResourceGovernor.shared.currentBudget.analysisTaskPriority
            let initialClipCount = nleTimelineClips.count
            let speechRanges = waveformSpeechRanges
            let owner = WeakCutAnalysisOwner(self)
            if !intent.usesSealedRuntime {
                cutBoundaryDetectionTask = Task(priority: analysisPriority) {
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
                                guard let self = owner.value,
                                      self.cutBoundaryDetectionRequestID == detectionRequestID,
                                      self.metadataRequestID == mediaRequestID else { return }
                                let normalizedFraction = min(1, max(0, fraction))
                                self.clipAnalysisProgress = normalizedFraction
                                self.clipAnalysisProgressDetail =
                                    VideoClipAnalysisProgressEstimator.legacyDetail(
                                        overallFraction: normalizedFraction,
                                        precisionStep: precisionStep,
                                        totalFrames: totalFrames,
                                        elapsedSeconds: ProcessInfo.processInfo.systemUptime
                                            - analysisStartedAt
                                    )
                                self.updateVideoCutContinuedAnalysis(progress: fraction)
                            }
                        },
                        onResolvedBoundary: { frame, boundaryIndex in
                            await MainActor.run {
                                guard let self = owner.value,
                                      !Task.isCancelled,
                                      self.cutBoundaryDetectionRequestID == detectionRequestID,
                                      self.metadataRequestID == mediaRequestID,
                                      self.videoState.totalFrames == totalFrames
                                else { return }
                                self.timelineCutBoundaryCandidates =
                                    self.timelineCutBoundaryCandidates.merging(
                                        [TimelineCutBoundaryCandidate(frame: frame, kind: .exact)],
                                        totalFrames: totalFrames
                                    )
                                self.refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
                                let boundaryApplication =
                                    self.applyProgressiveClipAnalysisBoundary(frame)
                                self.logAutomation(
                                    "clip_analysis_boundary_applied_progressively",
                                    fields: [
                                        "source": .string(detectionSource),
                                        "source_name": .string(sourceName),
                                        "analysis_engine": .string("legacy_precise_detector"),
                                        "run_intent": .string(intent.rawValue),
                                        "boundary_index": .int(boundaryIndex),
                                        "timeline_frame": .int(frame),
                                        "timeline_sec": .double(
                                            FrameTimeQuantizer.time(for: frame, fps: fps)
                                        ),
                                        "split_applied": .bool(
                                            boundaryApplication.splitCount > 0
                                        ),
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
                        guard let self = owner.value,
                              self.cutBoundaryDetectionRequestID == detectionRequestID else {
                            return
                        }
                        self.clipAnalysisProgress = nil
                        self.clipAnalysisProgressDetail = nil
                        guard !Task.isCancelled,
                              self.metadataRequestID == mediaRequestID,
                              self.videoState.totalFrames == totalFrames else {
                            self.cancelProgressiveClipAnalysisEditBatch(reason: "stale_video")
                            self.cutBoundaryDetectionLastStatus = "clip_analysis_stale"
                            self.cutBoundaryDetectionRequestID = nil
                            self.cutBoundaryDetectionTask = nil
                            self.finishVideoCutContinuedAnalysis(success: false)
                            return
                        }
                        let confirmedFrames = result.frames
                        self.timelineCutBoundaryCandidates =
                            self.timelineCutBoundaryCandidates.merging(
                                confirmedFrames.map {
                                    TimelineCutBoundaryCandidate(frame: $0, kind: .exact)
                                },
                                totalFrames: totalFrames
                            )
                        self.refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
                        let preservesConcurrentSubtitleEdits = self
                            .detectProgressiveClipAnalysisConcurrentSubtitleEdit()
                        _ = self.autoSplitNLETimelineAtConfirmedCutBoundaries(
                            confirmedFrames,
                            defersExpensiveMediaRefresh: true,
                            allowsSubtitleAutoSnap: !preservesConcurrentSubtitleEdits
                        )
                        self.progressiveClipAnalysisExpectedSubtitleRevision =
                            self.subtitleSourceRevision
                        self.completeProgressiveClipAnalysisEditBatch(
                            focusFrame: confirmedFrames.last
                        )
                        let finalCommitUptime = ProcessInfo.processInfo.systemUptime
                        self.logAutomation(
                            "clip_analysis_final_commit",
                            fields: [
                                "run_id": .string(analysisRunID.uuidString),
                                "request_id": .string(detectionRequestID.uuidString),
                                "uptime_ms": .double(finalCommitUptime * 1_000),
                                "status": .string("committed")
                            ]
                        )
                        let splitCount = max(0, self.nleTimelineClips.count - initialClipCount)
                        for (index, frame) in confirmedFrames.enumerated() {
                            self.logAutomation(
                                "clip_analysis_boundary_detected",
                                fields: [
                                    "source": .string(detectionSource),
                                    "source_name": .string(sourceName),
                                    "analysis_engine": .string("legacy_precise_detector"),
                                    "run_intent": .string(intent.rawValue),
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
                        let status = confirmedFrames.isEmpty ? "empty_no_cuts" : "ok"
                        self.cutBoundaryDetectionLastStatus = "clip_analysis_\(status)"
                        self.cutBoundaryDetectionLastTerminalRequestID = detectionRequestID
                        self.cutBoundaryDetectionLastSampleCount = result.sampleCount
                        let completionMessage = confirmedFrames.isEmpty
                            ? AppUIStrings.clipAnalysisNoCutsFoundMessage
                            : AppUIStrings.clipAnalysisCutsFoundMessage(
                                confirmedFrames.count
                            )
                        self.statusMessage = completionMessage
                        EditorStatusEventCenter.post(completionMessage)
                        self.logAutomation(
                            "clip_analysis_scan_completed",
                            fields: [
                                "source": .string(detectionSource),
                                "source_name": .string(sourceName),
                                "run_id": .string(analysisRunID.uuidString),
                                "requested_route": .string(requestedRoute),
                                "effective_route": .string(effectiveRoute),
                                "source_revision": .string(sourceRevision),
                                "analysis_engine": .string("legacy_precise_detector"),
                                "run_intent": .string(intent.rawValue),
                                "candidate_frame_count": .int(
                                    result.verificationResults.count
                                ),
                                "confirmed_frame_count": .int(confirmedFrames.count),
                                "rejected_frame_count": .int(result.rejectedResults.count),
                                "refine_pending_frame_count": .int(
                                    result.refinePendingFrames.count
                                ),
                                "refined_frame_count": .int(confirmedFrames.count),
                                "applied_split_count": .int(splitCount),
                                "coarse_sample_count": .int(result.sampleCount),
                                "fine_sample_count": .int(result.verificationSampleCount),
                                "elapsed_sec": .double(result.durationSeconds),
                                "status": .string(status),
                                "lifecycle": .string("completed")
                            ]
                        )
                        self.cutBoundaryDetectionRequestID = nil
                        self.cutBoundaryDetectionTask = nil
                        self.finishVideoCutContinuedAnalysis(success: true)
                    }
                }
                return true
            }
            let cancellationToken = CutAnalysisCancellationToken()
            cutAnalysisCancellationToken = cancellationToken
            cutBoundaryDetectionTask = Task(
                priority: analysisPriority
            ) {
                do {
                    let level = try CutAnalysisLevel(validating: precisionStep)
                    let source = CutAnalysisAssetSource(
                        asset: asset,
                        metadata: CutAnalysisSourceMetadata(
                            sourceFPS: fps,
                            totalFrames: totalFrames,
                            durationSeconds: duration
                        )
                    )
                    let analyzer = try TaptionCutAnalyzer()
                    let publishProgress: CutAnalysisProgressHandler = { progress in
                        let fraction = VideoClipAnalysisProgressMapper.overallFraction(
                            for: progress
                        ) * 0.9
                        Task { @MainActor in
                            guard let self = owner.value,
                                  self.cutBoundaryDetectionRequestID == detectionRequestID,
                                  self.metadataRequestID == mediaRequestID else { return }
                            let monotonicFraction = max(
                                self.clipAnalysisProgress ?? 0,
                                min(0.9, max(0, fraction))
                            )
                            self.clipAnalysisProgress = monotonicFraction
                            self.clipAnalysisProgressDetail =
                                VideoClipAnalysisProgressEstimator.detail(
                                    for: progress,
                                    precisionStep: precisionStep,
                                    totalFrames: totalFrames,
                                    elapsedSeconds: ProcessInfo.processInfo.systemUptime
                                        - analysisStartedAt,
                                    minimumOverallFraction: monotonicFraction,
                                    maximumOverallFraction: 0.9
                                )
                            self.updateVideoCutContinuedAnalysis(
                                progress: monotonicFraction
                            )
                        }
                    }
                    let (result, zeroCandidateDiagnostics, diagnostics, timing) = try await withTaskCancellationHandler {
                        let cache = try await analyzer.prepare(
                            source: source,
                            progress: publishProgress,
                            cancellationToken: cancellationToken
                        )
                        let result = try await analyzer.analyze(
                            prepared: cache,
                            level: level,
                            progress: publishProgress,
                            boundaryResolved: { boundary, boundaryIndex in
                                await MainActor.run {
                                    guard let self = owner.value,
                                          !Task.isCancelled,
                                          self.cutBoundaryDetectionRequestID == detectionRequestID,
                                          self.metadataRequestID == mediaRequestID,
                                          self.videoState.totalFrames == totalFrames,
                                          boundary.frame > 0,
                                          boundary.frame < totalFrames
                                    else { return }
                                    let frame = boundary.frame
                                    self.timelineCutBoundaryCandidates =
                                        self.timelineCutBoundaryCandidates.merging(
                                            [
                                                TimelineCutBoundaryCandidate(
                                                    frame: frame,
                                                    kind: .exact
                                                )
                                            ],
                                            totalFrames: totalFrames
                                        )
                                    self.refreshCutBoundaryUnsavedChanges(
                                        scheduleAutosave: false
                                    )
                                    let boundaryApplication =
                                        self.applyProgressiveClipAnalysisBoundary(frame)
                                    self.logAutomation(
                                        "clip_analysis_boundary_applied_progressively",
                                        fields: [
                                            "source": .string(detectionSource),
                                            "source_name": .string(sourceName),
                                            "analysis_engine": .string(
                                                "taption_cut_analysis_kit_v1_3"
                                            ),
                                            "run_intent": .string(intent.rawValue),
                                            "boundary_kind": .string(boundary.kind.rawValue),
                                            "boundary_score": .double(boundary.score),
                                            "boundary_index": .int(boundaryIndex),
                                            "timeline_frame": .int(frame),
                                            "timeline_sec": .double(boundary.timeSeconds),
                                            "split_applied": .bool(
                                                boundaryApplication.splitCount > 0
                                            ),
                                            "clip_count_after": .int(
                                                self.nleTimelineClips.count
                                            ),
                                            "subtitle_alignment_published": .bool(
                                                boundaryApplication.didPublishSubtitleAlignment
                                            ),
                                            "subtitle_source_revision_after": .int(
                                                boundaryApplication.subtitleSourceRevisionAfter
                                            ),
                                            "reconciled_existing_clip_boundary": .bool(
                                                boundaryApplication
                                                    .reconciledExistingClipBoundary
                                            ),
                                            "status": .string("displayed")
                                        ]
                                    )
                                }
                            },
                            cancellationToken: cancellationToken
                        )
                        let analyzerResultUptime = ProcessInfo.processInfo.systemUptime
                        await MainActor.run {
                            guard let self = owner.value,
                                  self.cutBoundaryDetectionRequestID == detectionRequestID,
                                  self.metadataRequestID == mediaRequestID else { return }
                            self.logAutomation(
                                "clip_analysis_analyzer_result_ready",
                                fields: [
                                    "run_id": .string(analysisRunID.uuidString),
                                    "request_id": .string(detectionRequestID.uuidString),
                                    "uptime_ms": .double(analyzerResultUptime * 1_000),
                                    "candidate_count": .int(result.candidateCount),
                                    "status": .string("ready")
                                ]
                            )
                        }
                        if result.candidateCount == 0 {
                            await MainActor.run {
                                guard let self = owner.value,
                                      self.cutBoundaryDetectionRequestID
                                        == detectionRequestID,
                                      self.metadataRequestID == mediaRequestID else {
                                    return
                                }
                                let diagnosticFraction = max(
                                    self.clipAnalysisProgress ?? 0,
                                    0.9
                                )
                                self.clipAnalysisProgress = diagnosticFraction
                                self.clipAnalysisProgressDetail =
                                    VideoClipAnalysisProgressEstimator.legacyDetail(
                                        overallFraction: diagnosticFraction,
                                        precisionStep: precisionStep,
                                        totalFrames: totalFrames,
                                        elapsedSeconds:
                                            ProcessInfo.processInfo.systemUptime
                                                - analysisStartedAt
                                    )
                                self.updateVideoCutContinuedAnalysis(
                                    progress: diagnosticFraction
                                )
                            }
                        }
                        let diagnosticsStartedUptime = ProcessInfo.processInfo.systemUptime
                        await MainActor.run {
                            guard let self = owner.value,
                                  self.cutBoundaryDetectionRequestID == detectionRequestID,
                                  self.metadataRequestID == mediaRequestID else { return }
                            self.logAutomation(
                                "clip_analysis_diagnostics_started",
                                fields: [
                                    "run_id": .string(analysisRunID.uuidString),
                                    "request_id": .string(detectionRequestID.uuidString),
                                    "uptime_ms": .double(diagnosticsStartedUptime * 1_000),
                                    "mode": .string("recovery_full_no_gradual_runtime_v1_3"),
                                    "includes_gradual_transitions": .bool(false),
                                    "status": .string("started")
                                ]
                            )
                        }
                        // The sealed 1.3 runtime admits the full-cache,
                        // gradual-disabled recovery route. Keep its synchronous
                        // CPU work off the main actor.
                        let diagnostics = try await Task.detached(
                            priority: analysisPriority
                        ) {
                            try analyzer.transitionDiagnostics(
                                prepared: cache,
                                includesGradualTransitions: false,
                                cancellationToken: cancellationToken
                            )
                        }.value
                        let diagnosticsEndedUptime = ProcessInfo.processInfo.systemUptime
                        await MainActor.run {
                            guard let self = owner.value,
                                  self.cutBoundaryDetectionRequestID == detectionRequestID,
                                  self.metadataRequestID == mediaRequestID else { return }
                            self.logAutomation(
                                "clip_analysis_diagnostics_ended",
                                fields: [
                                    "run_id": .string(analysisRunID.uuidString),
                                    "request_id": .string(detectionRequestID.uuidString),
                                    "uptime_ms": .double(diagnosticsEndedUptime * 1_000),
                                    "elapsed_ms": .double(
                                        max(0, diagnosticsEndedUptime - diagnosticsStartedUptime) * 1_000
                                    ),
                                    "mode": .string("recovery_full_no_gradual_runtime_v1_3"),
                                    "includes_gradual_transitions": .bool(false),
                                    "status": .string("completed")
                                ]
                            )
                        }
                        let recoveryStartedUptime = diagnosticsEndedUptime
                        let recoveryEndedUptime = diagnosticsEndedUptime
                        return (
                            result,
                            VideoClipAnalysisZeroCandidateDiagnostics(diagnostics),
                            diagnostics,
                            VideoClipAnalysisTiming(
                                analyzerResultUptime: analyzerResultUptime,
                                diagnosticsStartedUptime: diagnosticsStartedUptime,
                                diagnosticsEndedUptime: diagnosticsEndedUptime,
                                recoveryStartedUptime: recoveryStartedUptime,
                                recoveryEndedUptime: recoveryEndedUptime
                            )
                        )
                    } onCancel: {
                        cancellationToken.cancel()
                    }
                    try VideoClipAnalysisResultValidator.validate(
                        result,
                        requestedFPS: fps,
                        requestedTotalFrames: totalFrames
                    )
                    if result.candidateCount == 0 {
                        await MainActor.run {
                            guard let self = owner.value,
                                  self.cutBoundaryDetectionRequestID == detectionRequestID else {
                                return
                            }
                            self.logAutomation(
                                "clip_analysis_zero_candidate_diagnosed",
                                fields: [
                                    "source": .string(detectionSource),
                                    "source_name": .string(sourceName),
                                    "run_id": .string(analysisRunID.uuidString),
                                    "precision_step": .int(precisionStep),
                                    "decoded_frame_count": .int(result.decodedFrameCount),
                                    "total_frames": .int(result.totalFrames),
                                    "transition_metrics_count": .int(
                                        zeroCandidateDiagnostics.transitionMetricCount
                                    ),
                                    "evaluated_flow_count": .int(
                                        zeroCandidateDiagnostics.evaluatedFlowCount
                                    ),
                                    "topology_evidence_count": .int(
                                        zeroCandidateDiagnostics.topologyEvidenceCount
                                    ),
                                    "trajectory_evidence_count": .int(
                                        zeroCandidateDiagnostics.trajectoryEvidenceCount
                                    ),
                                    "low_texture_evidence_count": .int(
                                        zeroCandidateDiagnostics.lowTextureEvidenceCount
                                    ),
                                    "hard_score_max": .double(
                                        zeroCandidateDiagnostics.maximumHardScore
                                    ),
                                    "structural_score_max": .double(
                                        zeroCandidateDiagnostics.maximumStructuralScore
                                    ),
                                    "flow_impulse_score_max": .double(
                                        zeroCandidateDiagnostics.maximumFlowImpulseScore
                                    ),
                                    "topology_score_max": .double(
                                        zeroCandidateDiagnostics.maximumTopologyScore
                                    ),
                                    "trajectory_score_max": .double(
                                        zeroCandidateDiagnostics.maximumTrajectoryScore
                                    ),
                                    "status": .string("zero_nomination")
                                ]
                            )
                        }
                    }
                    let unexplainedTransitionPeakFrames =
                        VideoClipAnalysisZeroCandidateRecoveryPolicy.unexplainedTransitionPeakFrames(
                            detectedFrames: result.detectedFrames,
                            diagnostics: diagnostics,
                            totalFrames: totalFrames
                        )
                    let zeroCandidateRecovery: VideoCutBoundaryDetectionResult?
                    var recoveryStartedUptime = timing.recoveryStartedUptime
                    var recoveryEndedUptime = timing.recoveryEndedUptime
                    if VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRun(
                        candidateCount: result.candidateCount,
                        decodedFrameCount: result.decodedFrameCount,
                        totalFrames: result.totalFrames,
                        unexplainedTransitionPeakCount: unexplainedTransitionPeakFrames.count
                    ), !Task.isCancelled {
                        recoveryStartedUptime = ProcessInfo.processInfo.systemUptime
                        await MainActor.run {
                            guard let self = owner.value,
                                  self.cutBoundaryDetectionRequestID == detectionRequestID,
                                  self.metadataRequestID == mediaRequestID else { return }
                            self.logAutomation(
                                "clip_analysis_recovery_started",
                                fields: [
                                    "run_id": .string(analysisRunID.uuidString),
                                    "request_id": .string(detectionRequestID.uuidString),
                                    "uptime_ms": .double(recoveryStartedUptime * 1_000),
                                    "seed_count": .int(unexplainedTransitionPeakFrames.count),
                                    "status": .string("started")
                                ]
                            )
                        }
                        zeroCandidateRecovery = await VideoCutBoundaryBackgroundDetector
                            .detectPreciseClipCuts(
                                in: asset,
                                fps: fps,
                                totalFrames: totalFrames,
                                duration: duration,
                                precisionStep: precisionStep,
                                recoverySeedFrames: unexplainedTransitionPeakFrames,
                                speechRanges: speechRanges,
                                taskPriority: analysisPriority,
                                onProgress: { fraction in
                                    Task { @MainActor in
                                        guard let self = owner.value,
                                              self.cutBoundaryDetectionRequestID
                                                == detectionRequestID,
                                              self.metadataRequestID == mediaRequestID else {
                                            return
                                        }
                                        let overallFraction = 0.9
                                            + (0.1 * min(1, max(0, fraction)))
                                        let monotonicFraction = max(
                                            self.clipAnalysisProgress ?? 0,
                                            overallFraction
                                        )
                                        self.clipAnalysisProgress = monotonicFraction
                                        self.clipAnalysisProgressDetail =
                                            VideoClipAnalysisProgressEstimator.legacyDetail(
                                                overallFraction: monotonicFraction,
                                                precisionStep: precisionStep,
                                                totalFrames: totalFrames,
                                                elapsedSeconds:
                                                    ProcessInfo.processInfo.systemUptime
                                                        - analysisStartedAt
                                            )
                                        self.updateVideoCutContinuedAnalysis(
                                            progress: monotonicFraction
                                        )
                                    }
                                },
                                onResolvedBoundary: { frame, boundaryIndex in
                                    await MainActor.run {
                                        guard let self = owner.value,
                                              !Task.isCancelled,
                                              self.cutBoundaryDetectionRequestID
                                                == detectionRequestID,
                                              self.metadataRequestID == mediaRequestID,
                                              self.videoState.totalFrames == totalFrames else {
                                            return
                                        }
                                        self.timelineCutBoundaryCandidates =
                                            self.timelineCutBoundaryCandidates.merging(
                                                [
                                                    TimelineCutBoundaryCandidate(
                                                        frame: frame,
                                                        kind: .exact
                                                    )
                                                ],
                                                totalFrames: totalFrames
                                            )
                                        self.refreshCutBoundaryUnsavedChanges(
                                            scheduleAutosave: false
                                        )
                                        let application =
                                            self.applyProgressiveClipAnalysisBoundary(frame)
                                        self.logAutomation(
                                            "clip_analysis_boundary_applied_progressively",
                                            fields: [
                                                "source": .string(detectionSource),
                                                "source_name": .string(sourceName),
                                                "analysis_engine": .string(
                                                    "zero_nomination_recovery"
                                                ),
                                                "run_intent": .string(intent.rawValue),
                                                "boundary_index": .int(boundaryIndex),
                                                "timeline_frame": .int(frame),
                                                "timeline_sec": .double(
                                                    FrameTimeQuantizer.time(
                                                        for: frame,
                                                        fps: fps
                                                    )
                                                ),
                                                "split_applied": .bool(
                                                    application.splitCount > 0
                                                ),
                                                "status": .string("displayed")
                                            ]
                                        )
                                    }
                                }
                            )
                        recoveryEndedUptime = ProcessInfo.processInfo.systemUptime
                        await MainActor.run {
                            guard let self = owner.value,
                                  self.cutBoundaryDetectionRequestID == detectionRequestID,
                                  self.metadataRequestID == mediaRequestID else { return }
                            self.logAutomation(
                                "clip_analysis_recovery_ended",
                                fields: [
                                    "run_id": .string(analysisRunID.uuidString),
                                    "request_id": .string(detectionRequestID.uuidString),
                                    "uptime_ms": .double(recoveryEndedUptime * 1_000),
                                    "elapsed_ms": .double(
                                        max(0, recoveryEndedUptime - recoveryStartedUptime) * 1_000
                                    ),
                                    "status": .string("completed")
                                ]
                            )
                        }
                    } else {
                        zeroCandidateRecovery = nil
                        recoveryEndedUptime = recoveryStartedUptime
                    }
                    let runtimeIdentity = VideoClipAnalysisRuntimeIdentity.current
                    await MainActor.run {
                        guard let self = owner.value,
                              self.cutBoundaryDetectionRequestID == detectionRequestID else { return }
                        self.clipAnalysisProgress = nil
                        self.clipAnalysisProgressDetail = nil
                        guard !Task.isCancelled,
                              self.metadataRequestID == mediaRequestID,
                              self.videoState.totalFrames == totalFrames else {
                            self.cancelProgressiveClipAnalysisEditBatch(reason: "stale_video")
                            self.cutBoundaryDetectionLastStatus = "clip_analysis_stale"
                            self.cutBoundaryDetectionRequestID = nil
                            self.cutBoundaryDetectionTask = nil
                            if self.cutAnalysisCancellationToken === cancellationToken {
                                self.cutAnalysisCancellationToken = nil
                            }
                            self.finishVideoCutContinuedAnalysis(success: false)
                            return
                        }
                        let recoveredFrames = zeroCandidateRecovery?.frames ?? []
                        let confirmedFrames =
                            VideoClipAnalysisZeroCandidateRecoveryPolicy
                                .reconciledConfirmedFrames(
                                    detectedFrames: result.detectedFrames,
                                    recoveredFrames: recoveredFrames,
                                    totalFrames: totalFrames
                                )
                        let provisionalUnion = Array(
                            Set(result.detectedFrames + recoveredFrames)
                        ).filter { $0 > 0 && $0 < totalFrames }.sorted()
                        if confirmedFrames != provisionalUnion {
                            let preservesConcurrentSubtitleEdits = self
                                .detectProgressiveClipAnalysisConcurrentSubtitleEdit()
                            let subtitlesBeforeAnalysis = preservesConcurrentSubtitleEdits
                                ? self.subtitles
                                : self.progressiveClipAnalysisSubtitlesBefore ?? self.subtitles
                            let progressiveVideoClipCount = self.nleTimelineClips.filter {
                                $0.kind == .video || $0.timelineTrackType == "video"
                            }.count
                            let didResetProgressiveSplits = progressiveVideoClipCount <= 1
                                || self.resetNLETimelineToSingleClipForFreshVAD(
                                    defersEditCommit: true
                                )
                            guard didResetProgressiveSplits else {
                                self.cancelProgressiveClipAnalysisEditBatch(
                                    reason: "precise_recovery_reconciliation_failed"
                                )
                                self.cutBoundaryDetectionLastStatus = "clip_analysis_failed"
                                self.cutBoundaryDetectionRequestID = nil
                                self.cutBoundaryDetectionTask = nil
                                if self.cutAnalysisCancellationToken === cancellationToken {
                                    self.cutAnalysisCancellationToken = nil
                                }
                                self.finishVideoCutContinuedAnalysis(success: false)
                                return
                            }
                            if progressiveVideoClipCount <= 1 {
                                self.timelineCutBoundaryCandidates =
                                    TimelineCutBoundaryCandidateStore.projectMetadata(
                                        clips: self.nleTimelineClips,
                                        cutBoundaries: [],
                                        totalFrames: totalFrames
                                    )
                            }
                            self.subtitles = subtitlesBeforeAnalysis
                            self.progressiveClipAnalysisExpectedSubtitleRevision =
                                self.subtitleSourceRevision
                            self.logAutomation(
                                "clip_analysis_boundary_recovery_reconciled",
                                fields: [
                                    "provisional_frames": .string(
                                        provisionalUnion.map(String.init).joined(separator: ",")
                                    ),
                                    "confirmed_frames": .string(
                                        confirmedFrames.map(String.init).joined(separator: ",")
                                    ),
                                    "status": .string("replaced_local_frame_drift")
                                ]
                            )
                        }
                        let recoveryRoute = zeroCandidateRecovery == nil
                            ? "not_needed"
                            : result.detectedFrames.isEmpty
                                ? "zero_nomination_recovery"
                                : "unexplained_transition_peak_recovery"
                        let verifiedCandidates = confirmedFrames.map {
                            TimelineCutBoundaryCandidate(frame: $0, kind: .exact)
                        }
                        self.timelineCutBoundaryCandidates = self.timelineCutBoundaryCandidates.merging(
                            verifiedCandidates,
                            totalFrames: totalFrames
                        )
                        self.refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
                        // Progressive callbacks normally applied every split already;
                        // this final pass only reconciles a callback skipped by
                        // cancellation/stale-state timing and is duplicate-safe.
                        let preservesFinalConcurrentSubtitleEdits = self
                            .detectProgressiveClipAnalysisConcurrentSubtitleEdit()
                        _ = self.autoSplitNLETimelineAtConfirmedCutBoundaries(
                            confirmedFrames,
                            defersExpensiveMediaRefresh: true,
                            allowsSubtitleAutoSnap: !preservesFinalConcurrentSubtitleEdits
                        )
                        self.progressiveClipAnalysisExpectedSubtitleRevision =
                            self.subtitleSourceRevision
                        self.completeProgressiveClipAnalysisEditBatch(
                            focusFrame: confirmedFrames.last
                        )
                        let finalCommitUptime = ProcessInfo.processInfo.systemUptime
                        self.logAutomation(
                            "clip_analysis_final_commit",
                            fields: [
                                "run_id": .string(analysisRunID.uuidString),
                                "request_id": .string(detectionRequestID.uuidString),
                                "uptime_ms": .double(finalCommitUptime * 1_000),
                                "status": .string("committed")
                            ]
                        )
                        let splitCount = max(0, self.nleTimelineClips.count - initialClipCount)
                        for (index, boundary) in result.boundaries.enumerated() {
                            self.logAutomation(
                                "clip_analysis_boundary_detected",
                                fields: [
                                    "source": .string(detectionSource),
                                    "source_name": .string(sourceName),
                                    "run_id": .string(analysisRunID.uuidString),
                                    "requested_route": .string(requestedRoute),
                                    "effective_route": .string(effectiveRoute),
                                    "source_revision": .string(sourceRevision),
                                    "analysis_engine": .string("taption_cut_analysis_kit_v1_3"),
                                    "run_intent": .string(intent.rawValue),
                                    "source_fps": .double(result.sourceFPS),
                                    "precision_step": .int(result.level.rawValue),
                                    "boundary_index": .int(index),
                                    "boundary_kind": .string(boundary.kind.rawValue),
                                    "boundary_score": .double(boundary.score),
                                    "minimum_level": .int(boundary.minimumLevel.rawValue),
                                    "timeline_frame": .int(boundary.frame),
                                    "timeline_sec": .double(boundary.timeSeconds),
                                    "status": .string(
                                        confirmedFrames.contains(boundary.frame)
                                            ? "confirmed"
                                            : "superseded_by_precise_recovery"
                                    )
                                ]
                            )
                        }
                        for (index, frame) in recoveredFrames.enumerated() {
                            self.logAutomation(
                                "clip_analysis_boundary_detected",
                                fields: [
                                    "source": .string(detectionSource),
                                    "source_name": .string(sourceName),
                                    "run_id": .string(analysisRunID.uuidString),
                                    "requested_route": .string(requestedRoute),
                                    "effective_route": .string(effectiveRoute),
                                    "source_revision": .string(sourceRevision),
                                    "analysis_engine": .string(
                                        "precise_transition_peak_recovery"
                                    ),
                                    "run_intent": .string(intent.rawValue),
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
                        let status = confirmedFrames.isEmpty ? "empty_no_cuts" : "ok"
                        self.cutBoundaryDetectionLastStatus = "clip_analysis_\(status)"
                        self.cutBoundaryDetectionLastTerminalRequestID = detectionRequestID
                        self.cutBoundaryDetectionLastSampleCount = result.decodedFrameCount
                            + (zeroCandidateRecovery?.sampleCount ?? 0)
                        let completionMessage = confirmedFrames.isEmpty
                            ? AppUIStrings.clipAnalysisNoCutsFoundMessage
                            : AppUIStrings.clipAnalysisCutsFoundMessage(
                                confirmedFrames.count
                            )
                        self.statusMessage = completionMessage
                        EditorStatusEventCenter.post(completionMessage)
                        self.logAutomation(
                            "clip_analysis_scan_completed",
                            fields: [
                                "source": .string(detectionSource),
                                "source_name": .string(sourceName),
                                "analysis_engine": .string(
                                    zeroCandidateRecovery == nil
                                        ? "taption_cut_analysis_kit_v1_3"
                                        : "taption_cut_analysis_kit_v1_3+zero_nomination_recovery"
                                ),
                                "run_intent": .string(intent.rawValue),
                                "runtime_version": .string(runtimeIdentity.version),
                                "runtime_contract_tag": .string(runtimeIdentity.contractTag),
                                "runtime_source_revision": .string(
                                    runtimeIdentity.sourceRevision
                                ),
                                "precision_step": .int(result.level.rawValue),
                                "source_fps": .double(result.sourceFPS),
                                "total_frames": .int(result.totalFrames),
                                "candidate_frame_count": .int(
                                    result.candidateCount
                                        + (zeroCandidateRecovery?.verificationResults.count ?? 0)
                                ),
                                "sealed_candidate_frame_count": .int(result.candidateCount),
                                "recovery_candidate_frame_count": .int(
                                    zeroCandidateRecovery?.verificationResults.count ?? 0
                                ),
                                "candidate_recovery_route": .string(recoveryRoute),
                                "unexplained_transition_peak_count": .int(
                                    unexplainedTransitionPeakFrames.count
                                ),
                                "transition_metrics_count": .int(
                                    zeroCandidateDiagnostics.transitionMetricCount
                                ),
                                "evaluated_flow_count": .int(
                                    zeroCandidateDiagnostics.evaluatedFlowCount
                                ),
                                "topology_evidence_count": .int(
                                    zeroCandidateDiagnostics.topologyEvidenceCount
                                ),
                                "trajectory_evidence_count": .int(
                                    zeroCandidateDiagnostics.trajectoryEvidenceCount
                                ),
                                "low_texture_evidence_count": .int(
                                    zeroCandidateDiagnostics.lowTextureEvidenceCount
                                ),
                                "hard_score_max": .double(
                                    zeroCandidateDiagnostics.maximumHardScore
                                ),
                                "structural_score_max": .double(
                                    zeroCandidateDiagnostics.maximumStructuralScore
                                ),
                                "flow_impulse_score_max": .double(
                                    zeroCandidateDiagnostics.maximumFlowImpulseScore
                                ),
                                "topology_score_max": .double(
                                    zeroCandidateDiagnostics.maximumTopologyScore
                                ),
                                "trajectory_score_max": .double(
                                    zeroCandidateDiagnostics.maximumTrajectoryScore
                                ),
                                "confirmed_frame_count": .int(confirmedFrames.count),
                                "rejected_frame_count": .int(result.rejectedCount),
                                "refine_pending_frame_count": .int(0),
                                "refined_frame_count": .int(confirmedFrames.count),
                                "applied_split_count": .int(splitCount),
                                "decoded_frame_count": .int(
                                    result.decodedFrameCount
                                        + (zeroCandidateRecovery?.sampleCount ?? 0)
                                        + (zeroCandidateRecovery?.verificationSampleCount ?? 0)
                                ),
                                "decode_sec": .double(result.decodeSeconds),
                                "feature_extraction_sec": .double(result.featureExtractionSeconds),
                                "candidate_sec": .double(result.candidateSeconds),
                                "refinement_sec": .double(result.refinementSeconds),
                                "verification_sec": .double(result.verificationSeconds),
                                "elapsed_sec": .double(
                                    result.totalSeconds
                                        + (zeroCandidateRecovery?.durationSeconds ?? 0)
                                ),
                                "analyzer_result_uptime_ms": .double(timing.analyzerResultUptime * 1_000),
                                "diagnostics_started_uptime_ms": .double(timing.diagnosticsStartedUptime * 1_000),
                                "diagnostics_ended_uptime_ms": .double(timing.diagnosticsEndedUptime * 1_000),
                                "diagnostics_elapsed_ms": .double(
                                    max(0, timing.diagnosticsEndedUptime - timing.diagnosticsStartedUptime) * 1_000
                                ),
                                "recovery_started_uptime_ms": .double(recoveryStartedUptime * 1_000),
                                "recovery_ended_uptime_ms": .double(recoveryEndedUptime * 1_000),
                                "recovery_elapsed_ms": .double(
                                    max(0, recoveryEndedUptime - recoveryStartedUptime) * 1_000
                                ),
                                "final_commit_uptime_ms": .double(finalCommitUptime * 1_000),
                                "status": .string(status),
                                "lifecycle": .string("completed")
                            ]
                        )
                        let taskTerminalUptime = ProcessInfo.processInfo.systemUptime
                        self.logAutomation(
                            "clip_analysis_task_terminal",
                            fields: [
                                "run_id": .string(analysisRunID.uuidString),
                                "request_id": .string(detectionRequestID.uuidString),
                                "uptime_ms": .double(taskTerminalUptime * 1_000),
                                "status": .string("terminal")
                            ]
                        )
                        self.cutBoundaryDetectionRequestID = nil
                        self.cutBoundaryDetectionTask = nil
                        if self.cutAnalysisCancellationToken === cancellationToken {
                            self.cutAnalysisCancellationToken = nil
                        }
                        self.finishVideoCutContinuedAnalysis(success: true)
                    }
                } catch {
                    let failure = VideoClipAnalysisFailure(
                        error: error,
                        taskIsCancelled: Task.isCancelled
                    )
                    await MainActor.run {
                        guard let self = owner.value,
                              self.cutBoundaryDetectionRequestID == detectionRequestID else { return }
                        self.clipAnalysisProgress = nil
                        self.clipAnalysisProgressDetail = nil
                        self.cancelProgressiveClipAnalysisEditBatch(
                            reason: failure.isCancelled
                                ? "analysis_cancelled"
                                : failure.status
                        )
                        self.cutBoundaryDetectionLastStatus = "clip_analysis_\(failure.status)"
                        self.cutBoundaryDetectionLastSampleCount = 0
                        var fields: [String: AutomationLogValue] = [
                            "source": .string(detectionSource),
                            "source_name": .string(sourceName),
                            "run_id": .string(analysisRunID.uuidString),
                            "requested_route": .string(requestedRoute),
                            "effective_route": .string(effectiveRoute),
                            "source_revision": .string(sourceRevision),
                            "analysis_engine": .string("taption_cut_analysis_kit_v1_3"),
                            "run_intent": .string(intent.rawValue),
                            "precision_step": .int(precisionStep),
                            "error_code": .string(failure.errorCode),
                            "status": .string(failure.status),
                            "lifecycle": .string("failed")
                        ]
                        if let requiredFrames = failure.requiredFrames {
                            fields["required_frames"] = .int(requiredFrames)
                        }
                        if let maximumFrames = failure.maximumFrames {
                            fields["maximum_frames"] = .int(maximumFrames)
                        }
                        self.logAutomation(
                            "clip_analysis_scan_failed",
                            fields: fields
                        )
                        let failureMessage = AppUIStrings.clipAnalysisFailedMessage(
                            failure.errorCode
                        )
                        self.statusMessage = failureMessage
                        EditorStatusEventCenter.post(failureMessage)
                        self.cutBoundaryDetectionRequestID = nil
                        self.cutBoundaryDetectionTask = nil
                        if self.cutAnalysisCancellationToken === cancellationToken {
                            self.cutAnalysisCancellationToken = nil
                        }
                        self.finishVideoCutContinuedAnalysis(success: false)
                    }
                }
            }
            return true
    }

        func setVideoClipAnalysisBackgroundSafeComputePreferred(_ preferred: Bool) {
            guard let cutAnalysisCancellationToken else { return }
            cutAnalysisCancellationToken.setPrefersBackgroundSafeCompute(preferred)
            logAutomation(
                "clip_analysis_compute_route_changed",
                fields: [
                    "background_safe_compute_preferred": .bool(preferred),
                    "route": .string(preferred ? "vision_cpu_only" : "default"),
                    "status": .string("updated")
                ]
            )
        }
}

private nonisolated enum VideoClipAnalysisIntegrationError: Error, Sendable {
    case sourceMetadataMismatch
    case invalidBoundaryFrame
}

private nonisolated enum VideoClipAnalysisResultValidator {
    static func validate(
        _ result: CutAnalysisResult,
        requestedFPS: Double,
        requestedTotalFrames: Int
    ) throws {
        let tolerance = max(0.000_001, abs(requestedFPS) * 0.000_001)
        guard result.totalFrames == requestedTotalFrames,
              abs(result.sourceFPS - requestedFPS) <= tolerance else {
            throw VideoClipAnalysisIntegrationError.sourceMetadataMismatch
        }
        guard result.boundaries.allSatisfy({ boundary in
            boundary.frame > 0 && boundary.frame < requestedTotalFrames
        }) else {
            throw VideoClipAnalysisIntegrationError.invalidBoundaryFrame
        }
    }
}

nonisolated struct VideoClipAnalysisRuntimeIdentity: Sendable {
    let version: String
    let contractTag: String
    let sourceRevision: String

    static var current: Self {
        let identifier = "com.taption.cut-analysis-kit"
        let bundle = Bundle(identifier: identifier)
            ?? Bundle.allFrameworks.first { $0.bundleIdentifier == identifier }
        let info = bundle?.infoDictionary
        return Self(
            version: info?["TaptionCutAnalysisKitContractVersion"] as? String ?? "",
            contractTag: info?["TaptionCutAnalysisKitContractTag"] as? String ?? "",
            sourceRevision: info?["TaptionCutAnalysisKitSourceRevision"] as? String ?? ""
        )
    }
}

private nonisolated struct VideoClipAnalysisFailure: Sendable {
    let isCancelled: Bool
    let status: String
    let errorCode: String
    let requiredFrames: Int?
    let maximumFrames: Int?

    init(error: Error, taskIsCancelled: Bool) {
        if taskIsCancelled || error is CancellationError {
            self.init(isCancelled: true, status: "cancelled", errorCode: "cancelled")
            return
        }
        if let integrationError = error as? VideoClipAnalysisIntegrationError {
            switch integrationError {
            case .sourceMetadataMismatch:
                self.init(
                    isCancelled: false,
                    status: "failed",
                    errorCode: "source_metadata_mismatch"
                )
            case .invalidBoundaryFrame:
                self.init(
                    isCancelled: false,
                    status: "failed",
                    errorCode: "invalid_boundary_frame"
                )
            }
            return
        }
        guard let cutError = error as? CutAnalysisError else {
            self.init(isCancelled: false, status: "failed", errorCode: "unexpected")
            return
        }
        switch cutError {
        case .cancelled:
            self.init(isCancelled: true, status: "cancelled", errorCode: "cancelled")
        case .backgroundCPUOvercommitted:
            self.init(
                isCancelled: false,
                status: "failed",
                errorCode: "background_cpu_overcommitted"
            )
        case let .resourceLimitExceeded(requiredFrames, maximumFrames):
            self.init(
                isCancelled: false,
                status: "resource_limited",
                errorCode: "resource_limit_exceeded",
                requiredFrames: requiredFrames,
                maximumFrames: maximumFrames
            )
        case .invalidLevel:
            self.init(isCancelled: false, status: "failed", errorCode: "invalid_level")
        case .invalidProfile:
            self.init(isCancelled: false, status: "failed", errorCode: "invalid_profile")
        case .missingVideoTrack:
            self.init(isCancelled: false, status: "failed", errorCode: "missing_video_track")
        case .cannotCreateReader:
            self.init(isCancelled: false, status: "failed", errorCode: "cannot_create_reader")
        case .cannotStartReader:
            self.init(isCancelled: false, status: "failed", errorCode: "cannot_start_reader")
        case .unsupportedPixelBuffer:
            self.init(
                isCancelled: false,
                status: "failed",
                errorCode: "unsupported_pixel_buffer"
            )
        case .decodeFailed:
            self.init(isCancelled: false, status: "failed", errorCode: "decode_failed")
        case .insufficientFeatureCache:
            self.init(
                isCancelled: false,
                status: "failed",
                errorCode: "insufficient_feature_cache"
            )
        @unknown default:
            self.init(
                isCancelled: false,
                status: "failed",
                errorCode: "unexpected_cut_analysis_error"
            )
        }
    }

    private init(
        isCancelled: Bool,
        status: String,
        errorCode: String,
        requiredFrames: Int? = nil,
        maximumFrames: Int? = nil
    ) {
        self.isCancelled = isCancelled
        self.status = status
        self.errorCode = errorCode
        self.requiredFrames = requiredFrames
        self.maximumFrames = maximumFrames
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
