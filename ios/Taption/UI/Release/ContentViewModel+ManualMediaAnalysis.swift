import Foundation
import AVFoundation
@_spi(Tuning) import TaptionCutAnalysisKit
import TaptionSpeechPolicy

nonisolated enum VideoClipAnalysisRunIntent: String, Sendable {
    case standaloneManual = "standalone_manual"
    case combinedExplicitStage = "combined_explicit_stage"
    case combinedAfterSilence = "combined_after_silence"
    case automaticConcurrent = "automatic_concurrent"
    case deviceValidation = "device_validation"
    case editedQueueReanalysis = "edited_queue_reanalysis"

    var prefersMaximumPerformance: Bool {
        self == .automaticConcurrent
    }

    var resetsExistingSplits: Bool {
        self != .automaticConcurrent && self != .editedQueueReanalysis
            && self != .combinedAfterSilence
    }

    var usesLevelQualifiedSealedRuntime: Bool {
        self == .automaticConcurrent
    }

    /// Device validation exists to time the sealed runtime itself, so it must
    /// not be paced: a wait inserted for the user's benefit would be measured
    /// as runtime work and would quietly corrupt every timing comparison taken
    /// from it.
    var pacesForInteractionAndHeat: Bool {
        self != .deviceValidation
    }
}

nonisolated enum VideoClipAnalysisFeaturePlanPolicy {
    static func usesLevelQualifiedCache(
        intent: VideoClipAnalysisRunIntent,
        rawPrecisionStep: Int
    ) -> Bool {
        // CUT015E: every product step except the most sensitive one prepares
        // only its own engine level (cold level-qualified results matched the
        // all-level cache frame for frame). The top step keeps the all-level
        // cache because its recovery diagnostics need it.
        intent.usesLevelQualifiedSealedRuntime
            || ClipAnalysisSettingsStore.displayStep(forRawPrecision: rawPrecisionStep)
                < (ClipAnalysisSettingsStore.selectablePrecisionSteps.last ?? 0)
    }
}

nonisolated enum VideoClipAnalysisPreciseRecoveryPolicy {
    static func mayRebuildProgressiveSplits(
        intent: VideoClipAnalysisRunIntent,
        baselineVideoClipCount: Int?,
        baselineCutBoundaryCount: Int?,
        baselineCandidateCount: Int?
    ) -> Bool {
        guard let baselineVideoClipCount, baselineVideoClipCount > 0,
              let baselineCutBoundaryCount,
              let baselineCandidateCount else { return false }
        return intent.resetsExistingSplits
            || (baselineVideoClipCount == 1
                && baselineCutBoundaryCount == 0
                && baselineCandidateCount == 0)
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

nonisolated struct VideoClipAnalysisZeroCandidateDiagnostics: Sendable {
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

    init(combining summaries: [Self]) {
        transitionMetricCount = summaries.reduce(0) { $0 + $1.transitionMetricCount }
        evaluatedFlowCount = summaries.reduce(0) { $0 + $1.evaluatedFlowCount }
        topologyEvidenceCount = summaries.reduce(0) { $0 + $1.topologyEvidenceCount }
        trajectoryEvidenceCount = summaries.reduce(0) { $0 + $1.trajectoryEvidenceCount }
        lowTextureEvidenceCount = summaries.reduce(0) { $0 + $1.lowTextureEvidenceCount }
        maximumHardScore = summaries.map(\.maximumHardScore).max() ?? 0
        maximumStructuralScore = summaries.map(\.maximumStructuralScore).max() ?? 0
        maximumFlowImpulseScore = summaries.map(\.maximumFlowImpulseScore).max() ?? 0
        maximumTopologyScore = summaries.map(\.maximumTopologyScore).max() ?? 0
        maximumTrajectoryScore = summaries.map(\.maximumTrajectoryScore).max() ?? 0
    }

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
    case recovering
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
    // Presentation can advance elapsed time without inventing engine progress.
    let observedUptime: TimeInterval = ProcessInfo.processInfo.systemUptime

    func currentElapsedSeconds(uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> TimeInterval {
        elapsedSeconds + max(0, uptime - observedUptime)
    }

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
        maximumOverallFraction: Double = 1,
        overallFraction: Double? = nil
    ) -> VideoClipAnalysisProgressDetail {
        makeDetail(
            stage: progress.stage == .complete && maximumOverallFraction < 1
                ? .refining : displayStage(for: progress.stage),
            precisionStep: precisionStep,
            overallFraction: min(
                maximumOverallFraction,
                max(
                    minimumOverallFraction,
                    overallFraction ?? VideoClipAnalysisProgressMapper.overallFraction(for: progress)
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

    static func recoveryDetail(
        overallFraction: Double,
        precisionStep: Int,
        totalFrames: Int,
        elapsedSeconds: TimeInterval
    ) -> VideoClipAnalysisProgressDetail {
        makeDetail(
            stage: .recovering, precisionStep: precisionStep,
            overallFraction: overallFraction, completedUnits: 0, totalUnits: 0,
            totalFrames: totalFrames, elapsedSeconds: elapsedSeconds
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

        /// The expired legacy assertion ended the coordinator session, so a run
        /// that resumes on foreground would otherwise be unprotected when the
        /// app backgrounds again. Take a fresh lease once the scene is active.
        func renewVideoCutContinuedAnalysisAfterForegroundReturn() {
            guard cutBoundaryDetectionTask != nil else { return }
            let requestID = cutBoundaryDetectionRequestID
            Task { @MainActor [weak self] in
                try? await AppForegroundState.shared.waitUntilActive {
                    if self == nil || Task.isCancelled { throw CancellationError() }
                }
                guard let self,
                      self.cutBoundaryDetectionTask != nil,
                      self.cutBoundaryDetectionRequestID == requestID else { return }
                self.beginVideoCutContinuedAnalysis()
                self.updateVideoCutContinuedAnalysis(progress: self.clipAnalysisProgress ?? 0)
                self.logAutomation(
                    "clip_analysis_background_lease_renewed",
                    fields: ["status": .string("renewed")]
                )
            }
        }

        func handleContinuedAnalysisExpiration() {
            clearCombinedAutoCaptionMenuRunSummary(reason: "continued_processing_expired")
            if whisperUserRecognitionTask != nil {
                stopWhisperRecognition()
            }
            switch VideoCutAnalysisExpirationResponse.resolve(
                legacyBackgroundTimeExpired: ContinuedAnalysisTaskCoordinator.shared
                    .hasExpiredLegacyBackgroundTime
            ) {
            case .pauseUntilForeground:
                AppForegroundState.shared.pauseAnalysisUntilActive()
                renewVideoCutContinuedAnalysisAfterForegroundReturn()
                logAutomation(
                    "clip_analysis_paused_after_expiration",
                    fields: [
                        "route": .string("legacy_finite_background_time"),
                        "status": .string("paused")
                    ]
                )
            case .cancel:
                cancelBackgroundCutBoundaryDetection(reason: "continued_processing_expired")
            }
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
            transcriptStore.removeProvenances(forPurposes: ["vad_silence_boundaries"])
            waveformVADProjectAssetResolvedCacheKey = nil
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

        func startManualWaveformSpeechRegionDetection(
            reason: WaveformSpeechRegionReloadReason = .settingsChange,
            allowsDisplayOnlyRun: Bool = false
        ) {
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
            if analysisResumeCoordinator.activeResumeVADStartTime == nil {
                waveformSpeechRanges = []
            }
            guard editorInterfaceSettings.waveformVADEnabled || allowsDisplayOnlyRun else {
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
                return (CameraProxyVideoAsset.make(url: selectedVideoURL), AutomationLogger.pathTail(selectedVideoURL))
            }
            if let asset = player?.currentItem?.asset {
                return (asset, selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName)
            }
            return nil
        }

        /// User-requested "클립 분석" (clip analysis): frame-precise video-cut
        /// detection. With completed VAD, negative display tiers inspect speech
        /// edges, 0 also inspects each speech midpoint, and positive tiers inspect
        /// every frame. The persisted engine level remains on its original scale.
        /// A required intent prevents a new
        /// automatic caller from silently changing its resource plan.
        /// Standalone and explicit stages keep the reusable all-level cache;
        /// concurrent Auto Caption uses the measured-equivalent single-level
        /// sealed cache so it overlaps recognition with less work.
        @discardableResult
        func startVideoClipAnalysisDetection(
            intent: VideoClipAnalysisRunIntent,
            restartActiveScan: Bool = false,
            precisionStepOverride: Int? = nil,
            powerRoute: AutoCaptionPowerRoute? = nil
        ) -> Bool {
            let detectionSource = "clip_analysis_precise_detection"
            let analysisRunID = UUID()
            let cutWindowContentFrames = VideoCutAnalysisWindow.configuredContentFrames(
                environment: ProcessInfo.processInfo.environment
            )
            let windowEnvironment = ProcessInfo.processInfo.environment
            let sourceRevision = metadataRequestID.uuidString
            let requestedRoute = intent.rawValue
            let requestedPrecisionStep = clipAnalysisPrecisionStep
            // Any stored or requested engine level runs as its product step.
            let precisionStep = ClipAnalysisSettingsStore.productPrecisionStep(
                forRawPrecision: precisionStepOverride ?? requestedPrecisionStep
            )
            let displayPrecisionStep = ClipAnalysisSettingsStore.displayStep(
                forRawPrecision: precisionStep
            )
            let resolvedPowerRoute = powerRoute ?? AutoCaptionPowerDeviceSnapshot.currentRoute()
            let powerAuthorization = AutoCaptionPowerRunPolicy.authorization(
                route: resolvedPowerRoute,
                requestedCutPrecisionStep: precisionStep
            )
            let usesLevelQualifiedCache = VideoClipAnalysisFeaturePlanPolicy
                .usesLevelQualifiedCache(intent: intent, rawPrecisionStep: precisionStep)
            let effectiveRoute = usesLevelQualifiedCache
                ? "sealed_runtime_single_level"
                : "sealed_runtime_all_levels"
            let prefersMaximumPerformance = intent.prefersMaximumPerformance
            let resetsExistingSplits = intent.resetsExistingSplits
            let thermalState = ProcessInfo.processInfo.thermalState
            let memoryStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            // Heat follows the THM018 ladder: only `.critical` withholds the
            // maximum-performance lane.
            let allowsMaximumPerformance = prefersMaximumPerformance
                && ThermalWorkloadPolicy.admitsNewOptionalWork(thermalState)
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
                    "display_precision_step": .int(displayPrecisionStep),
                    "power_route": .string(resolvedPowerRoute.rawValue),
                    "lifecycle": .string("requested")
                ]
            )
            if powerAuthorization.warnsBatteryModeForCutAnalysis && !isBatchCaptionQueueWorker {
                EditorStatusEventCenter.post(AppUIStrings.cutAnalysisContinuingOnBatteryMessage)
                logAutomation(
                    "clip_analysis_battery_notice",
                    fields: [
                        "source": .string(detectionSource),
                        "run_id": .string(analysisRunID.uuidString),
                        "requested_route": .string(requestedRoute),
                        "effective_route": .string(effectiveRoute),
                        "source_revision": .string(sourceRevision),
                        "power_route": .string(resolvedPowerRoute.rawValue),
                        "status": .string("continuing_on_battery")
                    ]
                )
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
            reportCutAnalysisStarted(requestID: analysisRunID)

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
            let speechRanges = waveformSpeechRanges
            let hasCompletedVAD: Bool
            if case .loaded(_, let rangeCount, _) = waveformSpeechRegionLoadState {
                hasCompletedVAD = rangeCount == speechRanges.count && rangeCount > 0
            } else {
                hasCompletedVAD = false
            }
            let baseInspection = VideoCutAnalysisInspectionPolicy.plan(
                totalFrames: totalFrames, fps: fps, precisionStep: precisionStep,
                speechRanges: speechRanges, hasCompletedVAD: hasCompletedVAD
            )
            let resumeCutStartFrame = analysisResumeCoordinator.consumeCutResumeStartFrame()
            let inspection = resumeCutStartFrame.map {
                baseInspection.scoped(startingAtFrame: $0)
            } ?? baseInspection
            let cutWindowContextFrames = VideoCutAnalysisWindow.contextFrames(for: inspection)
            let usesWindowedAnalysis = inspection.skippedFrameCount > 0
                || VideoCutAnalysisWindow.requiresWindowing(
                    totalFrames: totalFrames, environment: windowEnvironment
                )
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
                    "requested_window_mode": .string(windowEnvironment["AISS_CUT_WINDOW_MODE"] ?? "automatic"),
                    "effective_window_mode": .string(usesWindowedAnalysis ? "bounded" : "whole_cache"),
                    "vad_inspection_applied": .bool(inspection.skippedFrameCount > 0),
                    "vad_completed": .bool(hasCompletedVAD),
                    "inspection_frame_count": .int(inspection.inspectedFrameCount),
                    "vad_skipped_frame_count": .int(inspection.skippedFrameCount),
                    "vad_edge_margin_sec": .double(
                        VideoCutAnalysisInspectionPolicy.edgeMarginSeconds(
                            forRawPrecision: precisionStep
                        ) ?? 0
                    ),
                    "vad_midpoint_inspected": .bool(
                        inspection.skippedFrameCount > 0 && displayPrecisionStep == 0
                    ),
                    "fps": .double(fps),
                    "duration_sec": .double(duration),
                    "did_reset_existing_splits": .bool(didResetSplits),
                    "precision_step": .int(precisionStep),
                    "requested_precision_step": .int(requestedPrecisionStep),
                    "effective_precision_step": .int(precisionStep),
                    "display_precision_step": .int(displayPrecisionStep),
                    "power_route": .string(resolvedPowerRoute.rawValue),
                    "run_intent": .string(intent.rawValue),
                    "analysis_engine": .string("taption_cut_analysis_kit_v1_3"),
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
            let owner = WeakCutAnalysisOwner(self)
            let cancellationToken = CutAnalysisCancellationToken()
            // iOS forbids GPU work in the background: a run that starts there
            // must request CPU-only Vision from its first frame.
            cancellationToken.setPrefersBackgroundSafeCompute(
                AppForegroundState.shared.isBackground
            )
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
                                    maximumOverallFraction: 0.9,
                                    overallFraction: monotonicFraction
                                )
                            self.updateVideoCutContinuedAnalysis(
                                progress: monotonicFraction
                            )
                            self.reportCutAnalysisProgress(
                                requestID: detectionRequestID,
                                fraction: monotonicFraction,
                                detectedCutCount: max(0, self.nleTimelineClips.count - 1)
                            )
                        }
                    }
                    let motionReview = VideoCutMotionBoundaryReview(
                        sourceFPS: fps, totalFrames: totalFrames
                    ) { frame in
                        await VideoCutBoundaryBackgroundDetector.motionVerificationSamples(
                            in: asset, frame: frame, fps: fps, totalFrames: totalFrames,
                            duration: duration,
                            taskPriority: VideoCutAnalysisExecutionPolicy.currentPriority
                        )
                    }
                    let publishBoundary: CutBoundaryResolvedHandler = { boundary, boundaryIndex in
                        if boundary.kind == .motionJump {
                            let started = ProcessInfo.processInfo.systemUptime
                            let review = await motionReview.review(frame: boundary.frame)
                            AutomationLogger.shared.log("clip_analysis_motion_review", fields: [
                                "run_id": .string(analysisRunID.uuidString),
                                "timeline_frame": .int(boundary.frame),
                                "decision": .string(review.status == .rejected ? "rejected" : "kept"),
                                "verification_status": .string(review.status.rawValue),
                                "reason": .string(review.rejectionReason?.rawValue ?? ""),
                                "elapsed_ms": .double(
                                    (ProcessInfo.processInfo.systemUptime - started) * 1_000
                                )
                            ])
                            guard review.status != .rejected else { return }
                        }
                        await MainActor.run {
                            guard let self = owner.value,
                                  !Task.isCancelled,
                                  self.cutBoundaryDetectionRequestID == detectionRequestID,
                                  self.metadataRequestID == mediaRequestID,
                                  self.progressiveClipAnalysisAcceptsResults(
                                      requestedTotalFrames: totalFrames
                                  ),
                                  boundary.frame > 0,
                                  boundary.frame < totalFrames,
                                  let frame = self.progressiveClipAnalysisTimelineFrame(
                                      forAnalysisFrame: boundary.frame
                                  )
                            else { return }
                            if let candidateFrame = self
                                .drawnCutCandidateFrame(forTimelineFrame: frame) {
                                self.timelineCutBoundaryCandidates =
                                    self.timelineCutBoundaryCandidates.merging(
                                        [
                                            TimelineCutBoundaryCandidate(
                                                frame: candidateFrame,
                                                kind: .exact,
                                                origin: .analysis
                                            )
                                        ],
                                        totalFrames: totalFrames
                                    )
                            }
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
                    }
                    let (result, zeroCandidateDiagnostics, unexplainedTransitionPeakFrames, timing) = try await withTaskCancellationHandler {
                        if usesWindowedAnalysis {
                            await MainActor.run {
                                guard let self = owner.value,
                                      self.cutBoundaryDetectionRequestID == detectionRequestID,
                                      self.metadataRequestID == mediaRequestID else { return }
                                self.logAutomation("clip_analysis_windowed_started", fields: [
                                    "run_id": .string(analysisRunID.uuidString),
                                    "total_frames": .int(totalFrames),
                                    "content_frames": .int(cutWindowContentFrames),
                                    "window_policy": .string(cutWindowContentFrames == 8_192
                                        ? "experimental_8192" : "default_4096"),
                                    "context_frames": .int(cutWindowContextFrames),
                                    "priority_resample_policy": .string("pressured_units_max_2048"),
                                    "status": .string("started")
                                ])
                            }
                            let windowed = try await VideoCutAnalysisWindowedRunner.analyze(
                                asset: asset,
                                metadata: CutAnalysisSourceMetadata(
                                    sourceFPS: fps, totalFrames: totalFrames,
                                    durationSeconds: duration
                                ),
                                level: level,
                                levelQualified: usesLevelQualifiedCache,
                                pacesForInteractionAndHeat: intent.pacesForInteractionAndHeat,
                                cancellationToken: cancellationToken,
                                contentFrames: cutWindowContentFrames,
                                contextFrames: cutWindowContextFrames,
                                inspection: inspection,
                                progress: { localProgress, overallFraction in
                                    Task { @MainActor in
                                        guard let self = owner.value,
                                              self.cutBoundaryDetectionRequestID == detectionRequestID,
                                              self.metadataRequestID == mediaRequestID else { return }
                                        let fraction = max(self.clipAnalysisProgress ?? 0,
                                                           min(0.9, overallFraction * 0.9))
                                        self.clipAnalysisProgress = fraction
                                        self.clipAnalysisProgressDetail =
                                            VideoClipAnalysisProgressEstimator.detail(
                                                for: localProgress,
                                                precisionStep: precisionStep,
                                                totalFrames: totalFrames,
                                                elapsedSeconds: ProcessInfo.processInfo.systemUptime
                                                    - analysisStartedAt,
                                                minimumOverallFraction: fraction,
                                                maximumOverallFraction: 0.9,
                                                overallFraction: fraction
                                            )
                                        self.updateVideoCutContinuedAnalysis(progress: fraction)
                                        self.reportCutAnalysisProgress(
                                            requestID: detectionRequestID,
                                            fraction: fraction,
                                            detectedCutCount: max(0, self.nleTimelineClips.count - 1)
                                        )
                                    }
                                },
                                windowMeasured: { cost in
                                    AutomationLogger.shared.log("clip_analysis_window_cost", fields: [
                                        "run_id": .string(analysisRunID.uuidString),
                                        "sequence": .int(cost.sequence),
                                        "content_frames": .int(cutWindowContentFrames),
                                        "owned_frames": .int(cost.window.ownedFrames.count),
                                        "priority_resample_policy": .string("pressured_units_max_2048"),
                                        "owned_start_frame": .int(cost.window.ownedFrames.lowerBound),
                                        "owned_end_frame_exclusive": .int(cost.window.ownedFrames.upperBound),
                                        "decoded_frames": .int(cost.result.decodedFrameCount),
                                        "wall_sec": .double(cost.wallSeconds),
                                        "decode_sec": .double(cost.result.decodeSeconds),
                                        "feature_sec": .double(cost.result.featureExtractionSeconds),
                                        "analysis_sec": .double(cost.result.analysisSeconds),
                                        "diagnostics_sec": .double(cost.diagnosticsSeconds),
                                        "phase_times_additive": .bool(false),
                                        "prepared_rss_sample_bytes": .int(cost.preparedRSSBytes),
                                        "thermal_state": .int(cost.thermalState),
                                        "requested_task_priority": .string(
                                            BackgroundMediaExecutionPolicy.priorityLabel(cost.requestedPriority)
                                        ),
                                        "actual_task_priority": .string(
                                            BackgroundMediaExecutionPolicy.priorityLabel(cost.actualPriority)
                                        ),
                                        "status": .string("completed")
                                    ])
                                },
                                boundaryResolved: publishBoundary
                            )
                            let ready = ProcessInfo.processInfo.systemUptime
                            await MainActor.run {
                                guard let self = owner.value,
                                      self.cutBoundaryDetectionRequestID == detectionRequestID,
                                      self.metadataRequestID == mediaRequestID else { return }
                                self.logAutomation("clip_analysis_windowed_completed", fields: [
                                    "run_id": .string(analysisRunID.uuidString),
                                    "window_count": .int(windowed.windowCount),
                                    "content_frames": .int(cutWindowContentFrames),
                                    "maximum_window_frames": .int(windowed.maximumDecodedWindowFrames),
                                    "decoded_frames_including_context": .int(windowed.decodedFramesIncludingContext),
                                    "inspection_frame_count": .int(inspection.inspectedFrameCount),
                                    "vad_skipped_frame_count": .int(inspection.skippedFrameCount),
                                    "diagnostics_active_ms": .double(windowed.diagnosticsActiveSeconds * 1_000),
                                    "boundary_count": .int(windowed.result.boundaries.count),
                                    "status": .string("completed")
                                ])
                            }
                            return (
                                windowed.result, windowed.diagnostics, windowed.recoverySeedFrames,
                                VideoClipAnalysisTiming(
                                    analyzerResultUptime: ready,
                                    diagnosticsStartedUptime: windowed.diagnosticsStartedUptime,
                                    diagnosticsEndedUptime: windowed.diagnosticsEndedUptime,
                                    recoveryStartedUptime: ready, recoveryEndedUptime: ready
                                )
                            )
                        }
                        if intent.pacesForInteractionAndHeat {
                            // Cold decode is the single most expensive phase.
                            // Starting it inside a live gesture competes with
                            // the 120 Hz render path and adds heat exactly when
                            // editing needs the headroom.
                            try await BackgroundAnalysisCheckpointPolicy.checkpoint()
                        }
                        try await AppForegroundState.shared.waitWhileAnalysisPaused {
                            if cancellationToken.isCancelled || Task.isCancelled {
                                throw CutAnalysisError.cancelled
                            }
                        }
                        let cache = try await VideoCutAnalysisWorkExecutor.run(
                            priority: VideoCutAnalysisExecutionPolicy.currentPriority,
                            cancellationToken: cancellationToken
                        ) {
                            if usesLevelQualifiedCache {
                                return try await analyzer.prepare(
                                    source: source,
                                    level: level,
                                    progress: publishProgress,
                                    cancellationToken: cancellationToken
                                )
                            }
                            return try await analyzer.prepare(
                                source: source, progress: publishProgress,
                                cancellationToken: cancellationToken
                            )
                        }
                        if intent.pacesForInteractionAndHeat {
                            try await BackgroundAnalysisCheckpointPolicy.checkpoint()
                        }
                        try await AppForegroundState.shared.waitWhileAnalysisPaused {
                            if cancellationToken.isCancelled || Task.isCancelled {
                                throw CutAnalysisError.cancelled
                            }
                        }
                        let result = try await VideoCutAnalysisWorkExecutor.run(
                            priority: VideoCutAnalysisExecutionPolicy.currentPriority,
                            cancellationToken: cancellationToken
                        ) {
                            try await analyzer.analyze(
                                prepared: cache, level: level, progress: publishProgress,
                                boundaryResolved: publishBoundary,
                                cancellationToken: cancellationToken
                            )
                        }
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
                                self.reportCutAnalysisProgress(
                                    requestID: detectionRequestID,
                                    fraction: diagnosticFraction,
                                    detectedCutCount: max(0, self.nleTimelineClips.count - 1)
                                )
                            }
                        }
                        let diagnosticsStartedUptime = ProcessInfo.processInfo.systemUptime
                        let diagnostics: [CutAnalysisTransitionDiagnostic]
                        if usesLevelQualifiedCache {
                            diagnostics = []
                            await MainActor.run {
                                guard let self = owner.value,
                                      self.cutBoundaryDetectionRequestID == detectionRequestID,
                                      self.metadataRequestID == mediaRequestID else { return }
                                self.logAutomation(
                                    "clip_analysis_diagnostics_skipped",
                                    fields: [
                                        "run_id": .string(analysisRunID.uuidString),
                                        "request_id": .string(detectionRequestID.uuidString),
                                        "mode": .string("single_level_sealed_runtime"),
                                        "status": .string("not_needed")
                                    ]
                                )
                            }
                        } else {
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
                            // The reusable all-level cache admits the recovery
                            // diagnostics route. Keep its synchronous CPU work
                            // off the main actor.
                            if intent.pacesForInteractionAndHeat {
                                try await BackgroundAnalysisCheckpointPolicy.checkpoint()
                            }
                            diagnostics = try await VideoCutAnalysisWorkExecutor.run(
                                priority: VideoCutAnalysisExecutionPolicy.currentPriority,
                                cancellationToken: cancellationToken
                            ) {
                                try analyzer.transitionDiagnostics(
                                    prepared: cache,
                                    includesGradualTransitions: false,
                                    cancellationToken: cancellationToken
                                )
                            }
                        }
                        let diagnosticsEndedUptime = ProcessInfo.processInfo.systemUptime
                        if !usesLevelQualifiedCache {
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
                        }
                        let recoveryStartedUptime = diagnosticsEndedUptime
                        let recoveryEndedUptime = diagnosticsEndedUptime
                        return (
                            result,
                            VideoClipAnalysisZeroCandidateDiagnostics(diagnostics),
                            VideoClipAnalysisZeroCandidateRecoveryPolicy.unexplainedTransitionPeakFrames(
                                detectedFrames: result.detectedFrames,
                                diagnostics: diagnostics,
                                totalFrames: totalFrames
                            ),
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
                    let acceptedRuntimeFrames = await motionReview.acceptedFrames(result.detectedFrames)
                    let rejectedMotionFrames = Set(result.detectedFrames).subtracting(acceptedRuntimeFrames)
                    let zeroCandidateRecovery: VideoCutBoundaryDetectionResult?
                    var recoveryStartedUptime = timing.recoveryStartedUptime
                    var recoveryEndedUptime = timing.recoveryEndedUptime
                    if !usesLevelQualifiedCache,
                       VideoClipAnalysisZeroCandidateRecoveryPolicy.shouldRun(
                        candidateCount: result.candidateCount,
                        decodedFrameCount: result.decodedFrameCount,
                        totalFrames: inspection.inspectedFrameCount,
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
                        // Zero nominations still rescan the whole source. With
                        // nominated cuts, only the unexplained peaks need the
                        // precise detector.
                        let seedInspection = result.candidateCount > 0
                            && inspection.skippedFrameCount == 0
                            ? VideoCutAnalysisInspectionPolicy.recoverySeedPlan(
                                totalFrames: totalFrames,
                                seedFrames: unexplainedTransitionPeakFrames
                            ) : nil
                        zeroCandidateRecovery = try await VideoCutAnalysisWindowedRunner
                            .recover(
                                in: asset,
                                fps: fps,
                                totalFrames: totalFrames,
                                duration: duration,
                                precisionStep: precisionStep,
                                inspection: seedInspection ?? inspection,
                                cancellationToken: cancellationToken,
                                recoverySeedFrames: unexplainedTransitionPeakFrames,
                                speechRanges: speechRanges,
                                taskPriority: analysisPriority,
                                contextFrames: seedInspection == nil
                                    ? VideoCutAnalysisWindow.contextFrameCount
                                    : VideoCutAnalysisInspectionPolicy.recoverySeedContextFrames,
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
                                            VideoClipAnalysisProgressEstimator.recoveryDetail(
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
                                        self.reportCutAnalysisProgress(
                                            requestID: detectionRequestID,
                                            fraction: monotonicFraction,
                                            detectedCutCount: max(0, self.nleTimelineClips.count - 1)
                                        )
                                    }
                                },
                                onResolvedBoundary: { analysisFrame, boundaryIndex in
                                    guard !rejectedMotionFrames.contains(analysisFrame) else {
                                        return
                                    }
                                    await MainActor.run {
                                        guard let self = owner.value,
                                              !Task.isCancelled,
                                              self.cutBoundaryDetectionRequestID
                                                == detectionRequestID,
                                              self.metadataRequestID == mediaRequestID,
                                              self.progressiveClipAnalysisAcceptsResults(
                                                  requestedTotalFrames: totalFrames
                                              ),
                                              let frame = self.progressiveClipAnalysisTimelineFrame(
                                                  forAnalysisFrame: analysisFrame
                                              ) else {
                                            return
                                        }
                                        if let candidateFrame = self
                                            .drawnCutCandidateFrame(
                                                forTimelineFrame: frame
                                            ) {
                                            self.timelineCutBoundaryCandidates =
                                                self.timelineCutBoundaryCandidates.merging(
                                                    [
                                                        TimelineCutBoundaryCandidate(
                                                            frame: candidateFrame,
                                                            kind: .exact,
                                                            origin: .analysis
                                                        )
                                                    ],
                                                    totalFrames: totalFrames
                                                )
                                        }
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
                              self.progressiveClipAnalysisAcceptsResults(
                                  requestedTotalFrames: totalFrames
                              ) else {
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
                        let recoveredFrames = (zeroCandidateRecovery?.frames ?? [])
                            .filter { !rejectedMotionFrames.contains($0) }
                        let confirmedFrames =
                            VideoClipAnalysisZeroCandidateRecoveryPolicy
                                .reconciledConfirmedFrames(
                                    detectedFrames: acceptedRuntimeFrames,
                                    recoveredFrames: recoveredFrames,
                                    totalFrames: totalFrames
                                )
                        let provisionalUnion = Array(
                            Set(acceptedRuntimeFrames + recoveredFrames)
                        ).filter { $0 > 0 && $0 < totalFrames }.sorted()
                        if confirmedFrames != provisionalUnion {
                            let confirmedFrameSet = Set(confirmedFrames)
                            guard self.reconcileProgressiveClipAnalysisCutsForPreciseRecovery(
                                intent: intent,
                                supersededAnalysisFrames: provisionalUnion.filter {
                                    !confirmedFrameSet.contains($0)
                                }
                            ) else {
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
                        // Confirmed frames are on the timeline the run started
                        // from; place them on the timeline as the user left it.
                        let placedConfirmedFrames = confirmedFrames.compactMap {
                            self.progressiveClipAnalysisTimelineFrame(forAnalysisFrame: $0)
                        }
                        let verifiedCandidates = placedConfirmedFrames.compactMap {
                            self.drawnCutCandidateFrame(forTimelineFrame: $0)
                        }.map {
                            TimelineCutBoundaryCandidate(
                                frame: $0,
                                kind: .exact,
                                origin: .analysis
                            )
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
                            placedConfirmedFrames,
                            defersExpensiveMediaRefresh: true,
                            allowsSubtitleAutoSnap: !preservesFinalConcurrentSubtitleEdits
                                && !self.autoCaptionDefersCutAlignmentUntilBothComplete
                        )
                        self.progressiveClipAnalysisExpectedSubtitleRevision =
                            self.subtitleSourceRevision
                        self.completeProgressiveClipAnalysisEditBatch(
                            focusFrame: placedConfirmedFrames.last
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
                                        rejectedMotionFrames.contains(boundary.frame)
                                            ? "rejected_same_scene_motion"
                                            : confirmedFrames.contains(boundary.frame)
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
                        if intent == .automaticConcurrent {
                            self.analysisResumeCoordinator.markConcurrentCutAnalysisCompleted()
                            self.persistPeriodicAnalysisCheckpoint()
                        } else if !self.autoCaptionMenuRunState.isRunning {
                            self.clearActiveAnalysisResumeCheckpoint(reason: "cut_analysis_completed")
                        }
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
                                "app_motion_rejected_frame_count": .int(rejectedMotionFrames.count),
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
                        if !failure.detail.isEmpty {
                            fields["error_detail"] = .string(failure.detail)
                        }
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
    /// Error class only (kit reason before any colon, or NSError domain#code),
    /// so field failures can be told apart without logging paths or content.
    private(set) var detail = ""

    init(error: Error, taskIsCancelled: Bool) {
        self.init(classifying: error, taskIsCancelled: taskIsCancelled)
        detail = Self.detail(for: error)
    }

    private static func detail(for error: Error) -> String {
        if case let .decodeFailed(reason) = error as? CutAnalysisError {
            let head = reason.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
            return "decode_failed:" + String(head.prefix(60))
        }
        if error is CutAnalysisError || error is CancellationError { return "" }
        let nsError = error as NSError
        return "\(nsError.domain)#\(nsError.code)"
    }

    private init(classifying error: Error, taskIsCancelled: Bool) {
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
