import Foundation
import TaptionFileSupportKit
import TaptionSpeechRuntimeKit

nonisolated struct WhisperKitRecognitionPreparationResult: Equatable, Sendable {
    let elapsed: TimeInterval
    let cacheHit: Bool
    var joinedInFlight: Bool = false
    var recognitionWaitElapsed: TimeInterval? = nil
    var checksumElapsed: TimeInterval? = nil
    var recognitionSource: String? = nil

    var costFields: [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "model_prepare_joined_in_flight": .bool(joinedInFlight)
        ]
        if let recognitionWaitElapsed {
            fields["recognition_prepare_wait_elapsed_sec"] = .double(recognitionWaitElapsed)
        }
        if let checksumElapsed {
            fields["model_checksum_elapsed_sec"] = .double(checksumElapsed)
        }
        if let recognitionSource {
            fields["recognition_prepare_source"] = .string(recognitionSource)
        }
        return fields
    }
}

private struct WhisperRecognitionProgressiveWindowAudio {
    let window: WhisperRecognitionProgressiveWindow
    let windowStartedAt: TimeInterval
    let audioResult: WhisperRecognitionAudioExtractionResult
    let extractionElapsed: TimeInterval
}

private struct WhisperRecognitionSTT2PreparedRangeAudio {
    let range: WhisperRecognitionSTT2RecheckRange
    let windowID: UUID
    let audioResult: WhisperRecognitionAudioExtractionResult
}

nonisolated struct WhisperRecognitionSTT2TranscriptionOutput: Equatable, Sendable {
    let rows: [WhisperRecognitionDraftRow]
    let wordTimings: [SubtitleWordTiming]
    let elapsed: TimeInterval
    let preparedRangeCount: Int
    let speechAnalysisProvenances: [SpeechAnalysisProvenance]
}

nonisolated struct WhisperKitRecognitionComputePolicy: Equatable, Sendable {
    let melCompute: String
    let audioEncoderCompute: String
    let textDecoderCompute: String
}

nonisolated enum WhisperKitRecognitionComputeMode: Equatable, Sendable {
    /// Auto Caption is registered as continued processing before model load and
    /// may enter the background in the middle of a Core ML window. Model compute
    /// units cannot be changed safely after the window starts, so the shipping
    /// runtime must avoid GPU work for the entire recognition session unless a
    /// future provisioning profile explicitly adds Background GPU Access.
    case continuedAnalysisSafe

    var policy: WhisperKitRecognitionComputePolicy {
        switch self {
        case .continuedAnalysisSafe:
            return WhisperKitRecognitionComputePolicy(
                melCompute: "cpu_and_neural_engine",
                audioEncoderCompute: "cpu_and_neural_engine",
                textDecoderCompute: "cpu_and_neural_engine"
            )
        }
    }

}

actor WhisperKitRecognitionRuntime {
    nonisolated static let modelInstallInfoFilename = "taption-model-install.json"

    private let store: WhisperRecognitionModelStore
    private let decoder: SpeechRuntimeDecoder
    private let modelLifecycle: SpeechRuntimeWhisperModelLifecycle
    private var activityObservation: WhisperRecognitionRuntimeActivityObservation?

    func observeActivity(_ observation: WhisperRecognitionRuntimeActivityObservation) {
        activityObservation = observation
    }

    func removeActivityObservation(id: UUID) {
        if activityObservation?.id == id { activityObservation = nil }
    }

    func capturedActivityReporter() -> (@Sendable (WhisperRecognitionRuntimeActivity) -> Void)? {
        activityObservation?.receive
    }

    nonisolated static let recognitionComputeMode =
        WhisperKitRecognitionComputeMode.continuedAnalysisSafe
    nonisolated static let recognitionComputePolicy = recognitionComputeMode.policy

    init(
        store: WhisperRecognitionModelStore = WhisperRecognitionModelStore(),
        decoder: SpeechRuntimeDecoder = .shared,
        modelLifecycle: SpeechRuntimeWhisperModelLifecycle? = nil
    ) {
        self.store = store
        self.decoder = decoder
        self.modelLifecycle = modelLifecycle ?? SpeechRuntimeWhisperModelLifecycle(
            containerURL: Self.defaultModelLifecycleContainerURL(),
            downloader: { descriptor, downloadBase in
                try await SpeechRuntimeDecoder.downloadModel(
                    variant: descriptor.runtimeVariant,
                    downloadBase: downloadBase,
                    repository: descriptor.modelRepository,
                    revision: descriptor.revision
                )
            }
        )
    }

    private nonisolated static func defaultModelLifecycleContainerURL() -> URL {
        TaptionFileSystemRootLocator.url(
            for: .applicationSupportThenTemporary,
            appendingPathComponents: ["WhisperModels", "Menu"],
            fileManager: .default
        )
    }

    func downloadSmallModel(downloadBase: URL) async throws -> WhisperRecognitionModelRecord {
        try await downloadModel(.smallMultilingual, downloadBase: downloadBase)
    }

    func downloadModel(
        _ modelID: WhisperRecognitionModelID,
        downloadBase: URL
    ) async throws -> WhisperRecognitionModelRecord {
        try await downloadModel(
            modelID,
            downloadBase: downloadBase,
            allowsUnsupportedRuntimeVariantForProof: false
        )
    }

    func downloadModelForProgressiveProof(
        _ modelID: WhisperRecognitionModelID,
        downloadBase: URL
    ) async throws -> WhisperRecognitionModelRecord {
        try await downloadModel(
            modelID,
            downloadBase: downloadBase,
            allowsUnsupportedRuntimeVariantForProof: true
        )
    }

    private func downloadModel(
        _ modelID: WhisperRecognitionModelID,
        downloadBase: URL,
        allowsUnsupportedRuntimeVariantForProof: Bool
    ) async throws -> WhisperRecognitionModelRecord {
        guard let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID),
              let runtimeModelID = modelID.speechRuntimeID else {
            throw WhisperKitRecognitionRuntimeError.unsupportedModel
        }
        guard descriptor.isRuntimeDownloadSupported || allowsUnsupportedRuntimeVariantForProof else {
            throw WhisperKitRecognitionRuntimeError.unsupportedRuntimeVariant(descriptor.runtimeVariant)
        }
        await store.markDownloading(descriptor.id)
        let artifact: SpeechRuntimeModelArtifactReadback
        do {
            artifact = try await modelLifecycle.downloadAndVerify(
                runtimeModelID,
                downloadBase: downloadBase,
                allowsUnsupportedRuntimeVariantForProof:
                    allowsUnsupportedRuntimeVariantForProof,
                excludingRelativePaths: [Self.modelInstallInfoFilename]
            )
        } catch let error as SpeechRuntimeWhisperModelLifecycleError {
            if case let .artifactManifestMissing(runtimeVariant) = error {
                throw WhisperKitRecognitionRuntimeError.artifactManifestMissing(
                    runtimeVariant
                )
            }
            if case let .artifactIntegrityMismatch(
                expectedChecksum,
                actualChecksum,
                expectedByteCount,
                actualByteCount
            ) = error {
                throw WhisperKitRecognitionRuntimeError.artifactIntegrityMismatch(
                    runtimeVariant: descriptor.runtimeVariant,
                    expectedChecksum: expectedChecksum ?? "",
                    actualChecksum: actualChecksum,
                    expectedByteCount: expectedByteCount ?? 0,
                    actualByteCount: actualByteCount
                )
            }
            if case .cancelled = error {
                throw CancellationError()
            }
            throw error
        }
        let modelFolder = artifact.localURL
        let cachedInstallInfo = Self.reusableInstallInfo(
            descriptor: descriptor,
            modelFolder: modelFolder
        )
        let installInfo = Self.modelInstallInfo(
            descriptor: descriptor,
            modelFolder: modelFolder,
            checksum: artifact.checksum,
            installedVersion: cachedInstallInfo?.installedVersion,
            installedAtISO8601: cachedInstallInfo?.installedAtISO8601
        )
        Self.writeInstallInfo(installInfo, modelFolder: modelFolder)
        await store.markInstalled(
            descriptor.id,
            localURL: modelFolder,
            checksum: artifact.checksum,
            checksumSource: artifact.checksumSource
        )
        return await store.record(for: descriptor.id)
    }

    nonisolated static func reusableInstallInfoChecksum(
        descriptor: WhisperRecognitionModelDescriptor,
        modelFolder: URL
    ) -> String? {
        reusableInstallInfo(descriptor: descriptor, modelFolder: modelFolder)?.checksum
    }

    nonisolated static func writeInstallInfoForDownloadedModel(
        descriptor: WhisperRecognitionModelDescriptor,
        modelFolder: URL,
        checksum: String
    ) -> WhisperRecognitionModelInstallInfo {
        let installInfo = modelInstallInfo(
            descriptor: descriptor,
            modelFolder: modelFolder,
            checksum: checksum
        )
        writeInstallInfo(installInfo, modelFolder: modelFolder)
        return installInfo
    }

    private nonisolated static func reusableInstallInfo(
        descriptor: WhisperRecognitionModelDescriptor,
        modelFolder: URL
    ) -> WhisperRecognitionModelInstallInfo? {
        let infoURL = modelFolder.appendingPathComponent(modelInstallInfoFilename, isDirectory: false)
        guard let data = try? Data(contentsOf: infoURL),
              let installInfo = try? JSONDecoder().decode(WhisperRecognitionModelInstallInfo.self, from: data),
              !installInfo.checksum.isEmpty,
              installInfo.modelID == descriptor.id,
              installInfo.runtimeVariant == descriptor.runtimeVariant,
              installInfo.modelRepository == descriptor.modelRepository,
              installInfo.availableVersion == descriptor.availableVersion,
              installInfo.checksumAlgorithm == nil
                || installInfo.checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm,
              installInfo.checksumSource == nil
                || installInfo.checksumSource == WhisperRecognitionModelChecksumSource.artifactDigest,
              installInfo.installedByteCount == nil
                || (installInfo.installedByteCount ?? 0) > 0,
              installInfo.localPathTail == modelFolder.lastPathComponent else {
            return nil
        }
        return installInfo
    }

    private nonisolated static func modelInstallInfo(
        descriptor: WhisperRecognitionModelDescriptor,
        modelFolder: URL,
        checksum: String,
        installedVersion: String? = nil,
        installedAtISO8601: String? = nil
    ) -> WhisperRecognitionModelInstallInfo {
        let installedByteCount = try? WhisperRecognitionModelChecksum.byteCount(
            for: modelFolder,
            excludingRelativePaths: [modelInstallInfoFilename]
        )
        return WhisperRecognitionModelInstallInfo(
            modelID: descriptor.id,
            runtimeVariant: descriptor.runtimeVariant,
            modelRepository: descriptor.modelRepository,
            installedVersion: installedVersion ?? descriptor.availableVersion,
            availableVersion: descriptor.availableVersion,
            checksum: checksum,
            checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
            checksumSource: WhisperRecognitionModelChecksumSource.artifactDigest,
            installedByteCount: installedByteCount.flatMap { $0 > 0 ? $0 : nil },
            installedAtISO8601: installedAtISO8601 ?? ISO8601DateFormatter().string(from: Date()),
            localPathTail: modelFolder.lastPathComponent,
            localPathCategory: WhisperRecognitionModelLocalPathCategory.category(for: modelFolder)
        )
    }

    private nonisolated static func writeInstallInfo(
        _ installInfo: WhisperRecognitionModelInstallInfo,
        modelFolder: URL
    ) {
        let infoURL = modelFolder.appendingPathComponent(modelInstallInfoFilename, isDirectory: false)
        guard let data = try? JSONEncoder().encode(installInfo) else { return }
        try? FileManager.default.createDirectory(at: modelFolder, withIntermediateDirectories: true)
        try? data.write(to: infoURL, options: [.atomic])
    }

    func clearCachedModel(at modelFolder: URL?) async {
        await decoder.clearCachedModel(at: modelFolder)
    }

    func releaseCachedModelForMemoryPressure(stage: String) async -> Bool {
        let normalizedStage = WhisperRecognitionResourceGovernorState.normalizedMemoryPressureStage(stage)
        return await decoder.releaseCachedModelForMemoryPressure(stage: normalizedStage)
    }

    func deleteSmallModelArtifact(_ record: WhisperRecognitionModelRecord) async throws {
        guard let runtimeModelID = record.modelID.speechRuntimeID else { return }
        try await modelLifecycle.deleteArtifact(
            runtimeModelID,
            at: record.localURL
        )
        await clearCachedModel(at: record.localURL)
        await store.delete(.smallMultilingual)
    }

    func loadSmallModel(from modelFolder: URL) async throws -> WhisperKitRecognitionPreparationResult {
        try await prepareSmallModel(from: modelFolder)
    }

    func prepareSmallModel(from modelFolder: URL,
                           activityReporter: (@Sendable (WhisperRecognitionRuntimeActivity) -> Void)? = nil) async throws -> WhisperKitRecognitionPreparationResult {
        try await BackgroundAnalysisCheckpointPolicy.checkpoint()
        let reportActivity = activityReporter ?? capturedActivityReporter()
        reportActivity?(.init(operation: .loadingModel))
        let result = try await decoder.prepareModel(from: modelFolder)
        try await BackgroundAnalysisCheckpointPolicy.checkpoint()
        return WhisperKitRecognitionPreparationResult(
            elapsed: result.elapsed,
            cacheHit: result.cacheHit,
            joinedInFlight: result.joinedInFlight
        )
    }

    func transcribeSmallModelAudio(
        audioURL: URL,
        modelFolder: URL,
        localeIdentifier: String,
        sourceLabel: String = "WhisperKit Small",
        performanceProfile: WhisperRecognitionPerformanceProfile = .balancedFirstProof
    ) async throws -> WhisperRecognitionTranscriptionOutput {
        let languageCode = localeIdentifier.split(separator: "-").first.map(String.init)
        let supportsWordTimestamps = try await decoder.supportsWordTimestamps(
            modelFolder: modelFolder
        )
        let options = SpeechRuntimeDecodingOptions(
            languageCode: languageCode,
            workerCount: performanceProfile.transcriptionWorkerCount,
            wordTimestamps: Self.wordTimestampsEnabled(
                policy: SubtitleTimingPolicyGate.production,
                decoderSupportsWordTimestamps: supportsWordTimestamps
            )
        )
        try await BackgroundAnalysisCheckpointPolicy.checkpoint()
        let results = try await decoder.transcribe(
            audioURLs: [audioURL],
            modelFolder: modelFolder,
            options: options
        )
        let transcriptionResults = try results.map { try $0.get() }
        let packets = Self.draftPackets(
            fromDecodedSegments: transcriptionResults.flatMap(\.segments).map(Self.decodedSegment),
            jobID: UUID(),
            windowID: UUID(),
            timeOffset: 0,
            isStable: true
        )
        return WhisperRecognitionTranscriptionOutput(
            sourceLabel: sourceLabel,
            draftPackets: packets,
            resolvedLocaleIdentifier: localeIdentifier,
            realTimeFactor: transcriptionResults.last?.timings?.realTimeFactor
        )
    }

    func transcribeSmallModelMediaProgressively(
        mediaURL: URL,
        modelFolder: URL,
        scratchDirectory: URL,
        duration: TimeInterval,
        windowDuration: TimeInterval,
        localeIdentifier: String,
        decoderLanguageCode: String?,
        vocabularyPrompt: String? = nil,
        modelID: WhisperRecognitionModelID = .smallMultilingual,
        sourceLabel _: String = "WhisperKit Small Progressive",
        performanceProfile: WhisperRecognitionPerformanceProfile = .balancedFirstProof,
        windowStrategy: WhisperRecognitionWindowStrategyID = .defaultStrategy,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        vadAnalysisStatus: String = "unknown",
        vadAnalysisProvenance: SpeechAnalysisProvenance? = nil,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault,
        vadElapsed: TimeInterval = 0,
        cachedClipAudioResult: WhisperRecognitionAudioExtractionResult? = nil,
        cachedClipAudioElapsed: TimeInterval = 0,
        usesLanguagePackagingPolicy: Bool = true,
        usesLearnedDLTiming: Bool = true,
        usesWordVADRefinement: Bool = true,
        subtitlePolicyProvenance: SpeechAnalysisProvenance? = nil,
        // S2 ③ — the timeline frame rate the produced cue edges must land on.
        // `nil` disables frame quantization outright instead of substituting a
        // default rate (A-1: "기본값 30fps 대체 금지"). Everything else in the
        // S2/S3 stage still runs.
        timelineFramesPerSecond: Double? = nil,
        resumeStartTime: TimeInterval? = nil,
        cutBoundaryTimes: [TimeInterval] = [],
        maximumDecodeWindowDuration: TimeInterval? = 60,
        resourceGovernorStateProvider: (@MainActor @Sendable () -> WhisperRecognitionResourceGovernorState)? = nil
    ) -> AsyncThrowingStream<WhisperRecognitionProgressiveSnapshotPacket, Error> {
        let reportActivity = capturedActivityReporter()
        return AsyncThrowingStream { continuation in
            let task = Task {
                let jobID = UUID()
                let costMeter = WhisperRecognitionCostMeter(jobID: jobID, sourceDuration: duration)
                var terminalStatus = "failed"
                defer { costMeter.finish(status: terminalStatus) }
                do {
                    reportActivity?(.init(operation: .loadingModel))
                    let vocabularyPromptTokens = try await self.decoder.promptTokens(
                        from: vocabularyPrompt,
                        modelFolder: modelFolder
                    )
                    let plan = WhisperRecognitionProgressivePlanner.plan(
                        jobID: jobID,
                        duration: duration,
                        windowDuration: windowDuration,
                        performanceProfile: performanceProfile,
                        windowStrategy: windowStrategy,
                        vadSpeechRanges: vadSpeechRanges,
                        vadWindowPolicy: vadWindowPolicy,
                        cutBoundaryTimes: cutBoundaryTimes,
                        maximumDecodeWindowDuration: maximumDecodeWindowDuration
                    )
                    var coordinator = WhisperRecognitionProgressiveDraftCoordinator()
                    var progressController = WhisperRecognitionProgressController()
                    let extractor = WhisperRecognitionMediaAudioExtractor()
                    let timingPolicy = usesWordVADRefinement
                        ? SubtitleTimingPolicyGate.production
                        : .disabled
                    let decoderSupportsWordTimestamps = try await self.decoder.supportsWordTimestamps(
                        modelFolder: modelFolder
                    )
                    let decoderIsMultilingual = try await self.decoder.isModelMultilingual(
                        modelFolder: modelFolder
                    )
                    let usesWordTimestamps = Self.wordTimestampsEnabled(
                        policy: timingPolicy,
                        decoderSupportsWordTimestamps: decoderSupportsWordTimestamps
                    )
                    let clipAudioResult: WhisperRecognitionAudioExtractionResult
                    let clipAudioCacheElapsed: TimeInterval
                    let ownsClipAudioResult: Bool
                    if let cachedClipAudioResult {
                        clipAudioResult = cachedClipAudioResult
                        clipAudioCacheElapsed = max(0, cachedClipAudioElapsed)
                        ownsClipAudioResult = false
                    } else {
                        let clipAudioCacheStartedAt = ProcessInfo.processInfo.systemUptime
                        reportActivity?(.init(operation: .preparingAudio))
                        defer {
                            costMeter.record(.clipAudioPreparation,
                                elapsed: ProcessInfo.processInfo.systemUptime - clipAudioCacheStartedAt)
                        }
                        clipAudioResult = try await extractor.extractAudio(
                            request: WhisperRecognitionAudioExtractionRequest(
                                sourceMediaURL: mediaURL,
                                outputDirectory: scratchDirectory,
                                maximumDuration: duration > 0 ? duration : nil,
                                startTime: 0,
                                preprocessingMode: preprocessingMode
                            )
                        )
                        clipAudioCacheElapsed = ProcessInfo.processInfo.systemUptime - clipAudioCacheStartedAt
                        ownsClipAudioResult = true
                    }
                    let recognitionAudioURL = clipAudioResult.audioURL
                    let recognitionAudioPreprocessingMetrics = clipAudioResult.preprocessingMetrics
                    defer {
                        if ownsClipAudioResult {
                            removeTemporaryRecognitionAudio(clipAudioResult)
                        }
                    }

                    let detectedLanguageCode: String?
                    if decoderLanguageCode == nil,
                       let range = WhisperRecognitionLanguageResolver.detectionRange(
                        duration: duration, speechRanges: vadSpeechRanges
                       ) {
                        var sample: WhisperRecognitionAudioExtractionResult?
                        defer { if let sample { removeTemporaryRecognitionAudio(sample) } }
                        do {
                            let detectionStartedAt = ProcessInfo.processInfo.systemUptime
                            defer {
                                costMeter.record(.languageDetection,
                                    elapsed: ProcessInfo.processInfo.systemUptime - detectionStartedAt)
                            }
                            if range.start > 0 {
                                sample = try await extractor.extractAudio(request: WhisperRecognitionAudioExtractionRequest(
                                    sourceMediaURL: recognitionAudioURL, outputDirectory: scratchDirectory,
                                    maximumDuration: range.duration, startTime: range.start, preprocessingMode: .filterOff))
                            }
                            reportActivity?(.init(operation: .detectingLanguage, range: range))
                            let detection = try await self.decoder.detectLanguage(
                                audioURL: sample?.audioURL ?? recognitionAudioURL, modelFolder: modelFolder)
                            try Task.checkCancellation()
                            let pinnedLanguage = WhisperRecognitionLanguageResolver.pinnableDetectedLanguage(
                                detectedCode: detection.languageCode, probabilities: detection.probabilities,
                                hintLocaleIdentifier: localeIdentifier)
                            detectedLanguageCode = pinnedLanguage
                            AutomationLogger.shared.log("whisper_automatic_language_detected", fields: [
                                "job_id": .string(jobID.uuidString), "language": .string(detection.languageCode),
                                "pinned_language": .string(pinnedLanguage),
                                "confidence": .double(Double(detection.probabilities[detection.languageCode] ?? 0)),
                                "sample_start": .double(range.start),
                                "selection": .string("vad_speech"),
                                "system_hint": .string(localeIdentifier)])
                        } catch {
                            try Task.checkCancellation()
                            if error is CancellationError { throw error }
                            detectedLanguageCode = nil
                            AutomationLogger.shared.log("whisper_automatic_language_detection_failed", fields: [
                                "job_id": .string(jobID.uuidString), "error": .string(error.localizedDescription),
                                "fallback": .string("decoder_automatic"), "system_hint": .string(localeIdentifier)])
                        }
                    } else {
                        detectedLanguageCode = nil
                        if decoderLanguageCode == nil {
                            AutomationLogger.shared.log("whisper_automatic_language_detection_deferred", fields: [
                                "job_id": .string(jobID.uuidString),
                                "reason": .string("missing_speech_evidence"),
                                "fallback": .string("decoder_automatic_per_window"),
                                "system_hint": .string(localeIdentifier)])
                        }
                    }
                    let detectedLocaleIdentifier = WhisperRecognitionLanguageResolver
                        .detectedLanguageIdentifier(for: detectedLanguageCode)
                    let runtimeLocaleIdentifier = detectedLocaleIdentifier ?? localeIdentifier
                    let languageCode = decoderLanguageCode ?? detectedLanguageCode
                    let learnedLanguageIsResolved = decoderLanguageCode != nil
                        || detectedLocaleIdentifier != nil
                    let packagingProfile = WhisperSubtitlePackagingProfile.autoCaptionProfile(
                        forLanguageTag: runtimeLocaleIdentifier,
                        usesLoRA: usesLanguagePackagingPolicy && learnedLanguageIsResolved
                    )
                    let dlTimingProfile = usesLearnedDLTiming && learnedLanguageIsResolved
                        ? SubtitleDLTimingProfile.forLanguageTag(runtimeLocaleIdentifier)
                        : nil
                    let wordBoundaryProvenance = WhisperRecognitionModelCatalog
                        .descriptor(for: modelID)
                        .map { descriptor in
                            SpeechAnalysisKnownArtifacts.whisperWordBoundaries(
                                descriptor: descriptor,
                                installInfo: Self.reusableInstallInfo(
                                    descriptor: descriptor,
                                    modelFolder: modelFolder
                                ),
                                languageTag: runtimeLocaleIdentifier,
                                sourceFPS: timelineFramesPerSecond,
                                wordTimestampsEnabled: usesWordTimestamps,
                                alignmentHeadsAvailable: decoderSupportsWordTimestamps
                            )
                        }
                    let baseTimingContext = SubtitleTimingRefinementContext(
                        policy: timingPolicy,
                        languageTag: runtimeLocaleIdentifier,
                        // Learned DL values are reserved for the single final
                        // document pass. This pre-publish context only carries
                        // Whisper word timestamps and VAD speech edges.
                        dlTimingProfile: nil,
                        speechEdges: SubtitleSpeechEdgeTable(speechRanges: vadSpeechRanges),
                        framesPerSecond: timelineFramesPerSecond,
                        jobID: jobID,
                        wordTimestampsSupported: decoderSupportsWordTimestamps,
                        wordBoundaryProvenance: usesWordTimestamps
                            ? wordBoundaryProvenance
                            : nil
                    )
                    let baseSpeechAnalysisProvenances = SpeechAnalysisProvenance.normalized(
                        [
                            usesWordTimestamps ? wordBoundaryProvenance : nil,
                            vadAnalysisProvenance,
                            subtitlePolicyProvenance
                        ].compactMap { $0 }
                    )

                    if plan.usesAggregatedDecodeContext {
                        try await self.streamAggregatedDecodeWindows(
                            plan: plan,
                            extractor: extractor,
                            modelFolder: modelFolder,
                            recognitionAudioURL: recognitionAudioURL,
                            scratchDirectory: scratchDirectory,
                            duration: duration,
                            jobID: jobID,
                            languageCode: languageCode,
                            localeIdentifier: runtimeLocaleIdentifier,
                            detectedLocaleIdentifier: detectedLocaleIdentifier,
                            packagingProfile: packagingProfile,
                            baseTimingContext: baseTimingContext,
                            finalDLTimingProfile: dlTimingProfile,
                            usesWordTimestamps: usesWordTimestamps,
                            decoderIsMultilingual: decoderIsMultilingual,
                            vocabularyPromptTokens: vocabularyPromptTokens,
                            vadSpeechRanges: vadSpeechRanges,
                            vadAnalysisStatus: vadAnalysisStatus,
                            speechAnalysisProvenances: baseSpeechAnalysisProvenances,
                            modelID: modelID,
                            performanceProfile: performanceProfile,
                            clipAudioCacheElapsed: clipAudioCacheElapsed,
                            vadElapsed: vadElapsed,
                            audioPreprocessingMetrics: recognitionAudioPreprocessingMetrics,
                            resourceGovernorStateProvider: resourceGovernorStateProvider,
                            reportActivity: reportActivity,
                            costMeter: costMeter,
                            resumeStartTime: resumeStartTime,
                            continuation: continuation
                        )
                        terminalStatus = "completed"
                        continuation.finish()
                        return
                    }

                    var windowIndex = 0
                    if let resumeStartTime, resumeStartTime > 0 {
                        while windowIndex < plan.windows.count,
                              plan.windows[windowIndex].timeRange.end <= resumeStartTime {
                            windowIndex += 1
                        }
                    }
                    while windowIndex < plan.windows.count {
                        try await costMeter.checkpoint()
                        let batchGovernorState = await resourceGovernorStateProvider?() ?? .idle
                        let batchGovernorDecision = WhisperRecognitionResourceGovernor.governedProfile(
                            baseProfile: performanceProfile,
                            modelID: modelID,
                            state: batchGovernorState
                        )
                        let batchWindowCount = Self.progressiveBatchWindowCount(
                            startingAt: windowIndex,
                            plan: plan,
                            performanceProfile: batchGovernorDecision.profile
                        )
                        if batchWindowCount > 1 {
                            let batchEndIndex = min(plan.windows.count, windowIndex + batchWindowCount)
                            let batchWindows = Array(plan.windows[windowIndex..<batchEndIndex])
                            var batchAudio: [WhisperRecognitionProgressiveWindowAudio] = []
                            do {
                                for window in batchWindows {
                                    let windowStartedAt = ProcessInfo.processInfo.systemUptime
                                    _ = coordinator.startWindow(window, jobID: jobID)
                                    let extractionStartedAt = ProcessInfo.processInfo.systemUptime
                                    let audioResult = try await extractor.extractAudio(
                                        request: WhisperRecognitionAudioExtractionRequest(
                                            sourceMediaURL: recognitionAudioURL,
                                            outputDirectory: scratchDirectory,
                                            maximumDuration: window.timeRange.duration,
                                            startTime: window.timeRange.start,
                                            preprocessingMode: .filterOff
                                        )
                                    )
                                    let extractionElapsed = ProcessInfo.processInfo.systemUptime - extractionStartedAt
                                    costMeter.record(.windowExtraction, elapsed: extractionElapsed)
                                    batchAudio.append(WhisperRecognitionProgressiveWindowAudio(
                                        window: window,
                                        windowStartedAt: windowStartedAt,
                                        audioResult: audioResult,
                                        extractionElapsed: extractionElapsed
                                    ))
                                }
                            } catch {
                                batchAudio.forEach { removeTemporaryRecognitionAudio($0.audioResult) }
                                throw error
                            }
                            defer {
                                batchAudio.forEach { removeTemporaryRecognitionAudio($0.audioResult) }
                            }

                            let governorState = batchGovernorState
                            let governorDecision = batchGovernorDecision
                            let options = Self.progressiveDecodingOptions(
                                languageCode: languageCode,
                                workerCount: governorDecision.profile.transcriptionWorkerCount,
                                promptTokens: vocabularyPromptTokens,
                                wordTimestamps: usesWordTimestamps,
                                timestampRulesSampleBegin: Self.timestampRulesSampleBegin(
                                    promptTokenCount: vocabularyPromptTokens?.count ?? 0,
                                    isMultilingual: decoderIsMultilingual
                                )
                            )
                            let transcriptionStartedAt = ProcessInfo.processInfo.systemUptime
                            try await costMeter.checkpoint()
                            if let first = batchAudio.first, let last = batchAudio.last {
                                reportActivity?(.init(operation: .recognizing,
                                    range: .init(start: first.window.timeRange.start, end: last.window.timeRange.end)))
                            }
                            let results = try await self.transcribeMeasured(
                                audioURLs: batchAudio.map { $0.audioResult.audioURL },
                                modelFolder: modelFolder, options: options,
                                costMeter: costMeter,
                                inputAudioSeconds: batchAudio.reduce(0) { $0 + $1.window.timeRange.duration }
                            )
                            let batchTranscriptionElapsed = ProcessInfo.processInfo.systemUptime - transcriptionStartedAt
                            try Task.checkCancellation()

                            for (batchIndex, item) in batchAudio.enumerated() {
                                reportActivity?(.init(operation: .processingCaptions, range: item.window.timeRange))
                                let transcriptionResult = try results[batchIndex].get()
                                let decodedSegments = transcriptionResult.segments.map(Self.decodedSegment)
                                let packagingStartedAt = ProcessInfo.processInfo.systemUptime
                                let packets = Self.draftPackets(
                                    fromDecodedSegments: decodedSegments,
                                    jobID: jobID,
                                    windowID: item.window.id,
                                    timeOffset: item.audioResult.sourceStartTime,
                                    isStable: false
                                )
                                let windowTiming = baseTimingContext
                                    .scoped(
                                        jobID: jobID,
                                        windowID: item.window.id,
                                        windowRange: item.window.timeRange
                                    )
                                    .withWordTimings(
                                        Self.subtitleWordTimings(
                                            fromDecodedSegments: decodedSegments,
                                            timeOffset: item.audioResult.sourceStartTime
                                        ),
                                        elapsed: transcriptionResult.timings?.wordTimestampsElapsed,
                                        alignmentRuns: transcriptionResult.timings?.timestampAlignmentRunCount,
                                        supported: decoderSupportsWordTimestamps
                                    )
                                let packagedWindow = WhisperSubtitlePackagingPolicy.packagedDrafts(
                                    from: packets,
                                    profile: packagingProfile,
                                    extendsForReadability: false,
                                    bridgesShortGapsBeforeFinalization: false,
                                    timing: windowTiming
                                )
                                SubtitleTimingPolicyProbe.record(
                                    metrics: packagedWindow.metrics,
                                    context: windowTiming
                                )
                                coordinator.applyWordTimings(windowTiming.wordTimings)
                                for packet in packagedWindow.packets {
                                    _ = coordinator.applyDraftPacket(packet)
                                }
                                let snapshot = coordinator.completeWindow(item.window, jobID: jobID)
                                let packagingElapsed = ProcessInfo.processInfo.systemUptime - packagingStartedAt
                                costMeter.record(.packaging, elapsed: packagingElapsed)
                                costMeter.completeWindow(item.window.id)
                                let isFinal = item.window.sequence == plan.windows.count
                                let progress = progressController.update(
                                    stage: isFinal ? .packaging : .recognizing,
                                    completedDuration: item.window.timeRange.end,
                                    totalDuration: duration,
                                    assemblySucceeded: isFinal
                                )
                                continuation.yield(WhisperRecognitionProgressiveSnapshotPacket(
                                    jobID: jobID,
                                    windowID: item.window.id,
                                    windowRange: item.window.timeRange,
                                    snapshot: snapshot,
                                    progress: progress,
                                    sequence: item.window.sequence,
                                    isFinal: isFinal,
                                    windowStrategyID: plan.windowStrategyID,
                                    vadWindowPolicy: plan.vadWindowPolicy,
                                    plannedWindowCount: plan.windows.count,
                                    effectiveWindowDuration: plan.effectiveWindowDuration,
                                    resolvedLocaleIdentifier: runtimeLocaleIdentifier,
                                    detectedLocaleIdentifier: detectedLocaleIdentifier,
                                    dlTimingProfile: dlTimingProfile,
                                    vadSpeechRanges: vadSpeechRanges,
                                    vadAnalysisStatus: vadAnalysisStatus,
                                    speechAnalysisProvenances: baseSpeechAnalysisProvenances,
                                    audioPreprocessingMetrics: recognitionAudioPreprocessingMetrics,
                                    runtimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics(
                                        audioExtractionElapsed: item.extractionElapsed,
                                        audioExtractionRoute: item.audioResult.extractionRoute,
                                        audioExtractionAttemptCount: item.audioResult.extractionAttemptCount,
                                        audioExtractionRecoveredFailure: item.audioResult.recoveredFailure,
                                        clipAudioCacheElapsed: clipAudioCacheElapsed,
                                        usesClipAudioCache: true,
                                        vadElapsed: vadElapsed,
                                        transcriptionElapsed: batchTranscriptionElapsed,
                                        packagingElapsed: packagingElapsed,
                                        windowElapsed: ProcessInfo.processInfo.systemUptime - item.windowStartedAt,
                                        batchWindowCount: batchAudio.count,
                                        whisperAudioLoadingElapsed: transcriptionResult.timings?.audioLoadingElapsed,
                                        whisperLogmelElapsed: transcriptionResult.timings?.logmelElapsed,
                                        whisperEncodingElapsed: transcriptionResult.timings?.encodingElapsed,
                                        whisperDecodingLoopElapsed: transcriptionResult.timings?.decodingLoopElapsed,
                                        whisperDecodingWindowingElapsed: transcriptionResult.timings?.decodingWindowingElapsed,
                                        whisperFullPipelineElapsed: transcriptionResult.timings?.fullPipelineElapsed,
                                        whisperRealTimeFactor: transcriptionResult.timings?.realTimeFactor,
                                        whisperEncodingRunCount: transcriptionResult.timings?.encodingRunCount,
                                        whisperDecodingLoopCount: transcriptionResult.timings?.decodingLoopCount,
                                        whisperDecodingFallbackCount: transcriptionResult.timings?.decodingFallbackCount,
                                        whisperInputAudioSeconds: transcriptionResult.timings?.inputAudioSeconds,
                                        decodeWindowDuration: item.window.timeRange.duration,
                                        decodeOverlapDuration: plan.decodeOverlapDuration,
                                        decodeWindowSequence: item.window.sequence,
                                        promptContextCharacterCount: 0,
                                        promptTokenCount: vocabularyPromptTokens?.count ?? 0,
                                        resourceGovernorPolicyID: governorDecision.policyID,
                                        resourceGovernorThrottled: governorDecision.isThrottled,
                                        resourceGovernorWorkerCount: governorDecision.profile.transcriptionWorkerCount,
                                        resourceGovernorPublishMinimumInterval: governorDecision.profile.stagePublishMinimumInterval,
                                        resourceGovernorPlaybackActive: governorState.playbackActive,
                                        resourceGovernorEditActive: governorState.editActive,
                                        resourceGovernorMemoryPressureStage: governorState.memoryPressureStage
                                    )
                                ))
                            }
                            try await Self.yieldToPlaybackLaneIfNeeded(governorState)
                            windowIndex = batchEndIndex
                            continue
                        }

                        let window = plan.windows[windowIndex]
                        try await costMeter.checkpoint()
                        let windowStartedAt = ProcessInfo.processInfo.systemUptime
                        _ = coordinator.startWindow(window, jobID: jobID)
                        let extractionStartedAt = ProcessInfo.processInfo.systemUptime
                        reportActivity?(.init(operation: .preparingAudio, range: window.timeRange))
                        let audioResult = try await extractor.extractAudio(
                            request: WhisperRecognitionAudioExtractionRequest(
                                sourceMediaURL: recognitionAudioURL,
                                outputDirectory: scratchDirectory,
                                maximumDuration: window.timeRange.duration,
                                startTime: window.timeRange.start,
                                preprocessingMode: .filterOff
                            )
                        )
                        let extractionElapsed = ProcessInfo.processInfo.systemUptime - extractionStartedAt
                        costMeter.record(.windowExtraction, elapsed: extractionElapsed)
                        defer {
                            removeTemporaryRecognitionAudio(audioResult)
                        }
                        let governorState = await resourceGovernorStateProvider?() ?? .idle
                        let governorDecision = WhisperRecognitionResourceGovernor.governedProfile(
                            baseProfile: performanceProfile,
                            modelID: modelID,
                            state: governorState
                        )
                        let options = Self.progressiveDecodingOptions(
                            languageCode: languageCode,
                            workerCount: governorDecision.profile.transcriptionWorkerCount,
                            promptTokens: vocabularyPromptTokens,
                            wordTimestamps: usesWordTimestamps,
                            timestampRulesSampleBegin: Self.timestampRulesSampleBegin(
                                promptTokenCount: vocabularyPromptTokens?.count ?? 0,
                                isMultilingual: decoderIsMultilingual
                            )
                        )
                        let transcriptionStartedAt = ProcessInfo.processInfo.systemUptime
                        try await costMeter.checkpoint()
                        reportActivity?(.init(operation: .recognizing, range: window.timeRange))
                        let results = try await self.transcribeMeasured(
                            audioURLs: [audioResult.audioURL],
                            modelFolder: modelFolder, options: options,
                            costMeter: costMeter, inputAudioSeconds: window.timeRange.duration
                        )
                        let transcriptionElapsed = ProcessInfo.processInfo.systemUptime - transcriptionStartedAt
                        reportActivity?(.init(operation: .processingCaptions, range: window.timeRange))
                        try Task.checkCancellation()
                        let transcriptionResults = try results.map { try $0.get() }
                        let decodedSegments = transcriptionResults.flatMap(\.segments).map(Self.decodedSegment)
                        let packagingStartedAt = ProcessInfo.processInfo.systemUptime
                        let packets = Self.draftPackets(
                            fromDecodedSegments: decodedSegments,
                            jobID: jobID,
                            windowID: window.id,
                            timeOffset: audioResult.sourceStartTime,
                            isStable: false
                        )
                        let windowTiming = baseTimingContext
                            .scoped(
                                jobID: jobID,
                                windowID: window.id,
                                windowRange: window.timeRange
                            )
                            .withWordTimings(
                                Self.subtitleWordTimings(
                                    fromDecodedSegments: decodedSegments,
                                    timeOffset: audioResult.sourceStartTime
                                ),
                                elapsed: transcriptionResults.last?.timings?.wordTimestampsElapsed,
                                alignmentRuns: transcriptionResults.last?.timings?.timestampAlignmentRunCount,
                                supported: decoderSupportsWordTimestamps
                            )
                        let packagedWindow = WhisperSubtitlePackagingPolicy.packagedDrafts(
                            from: packets,
                            profile: packagingProfile,
                            extendsForReadability: false,
                            bridgesShortGapsBeforeFinalization: false,
                            timing: windowTiming
                        )
                        SubtitleTimingPolicyProbe.record(
                            metrics: packagedWindow.metrics,
                            context: windowTiming
                        )
                        coordinator.applyWordTimings(windowTiming.wordTimings)
                        for packet in packagedWindow.packets {
                            _ = coordinator.applyDraftPacket(packet)
                        }
                        let snapshot = coordinator.completeWindow(window, jobID: jobID)
                        let packagingElapsed = ProcessInfo.processInfo.systemUptime - packagingStartedAt
                        costMeter.record(.packaging, elapsed: packagingElapsed)
                        costMeter.completeWindow(window.id)
                        let windowElapsed = ProcessInfo.processInfo.systemUptime - windowStartedAt
                        let isFinal = window.sequence == plan.windows.count
                        let progress = progressController.update(
                            stage: isFinal ? .packaging : .recognizing,
                            completedDuration: window.timeRange.end,
                            totalDuration: duration,
                            assemblySucceeded: isFinal
                        )
                        continuation.yield(WhisperRecognitionProgressiveSnapshotPacket(
                            jobID: jobID,
                            windowID: window.id,
                            windowRange: window.timeRange,
                            snapshot: snapshot,
                            progress: progress,
                            sequence: window.sequence,
                            isFinal: isFinal,
                            windowStrategyID: plan.windowStrategyID,
                            vadWindowPolicy: plan.vadWindowPolicy,
                            plannedWindowCount: plan.windows.count,
                            effectiveWindowDuration: plan.effectiveWindowDuration,
                            resolvedLocaleIdentifier: runtimeLocaleIdentifier,
                            detectedLocaleIdentifier: detectedLocaleIdentifier,
                            dlTimingProfile: dlTimingProfile,
                            vadSpeechRanges: vadSpeechRanges,
                            vadAnalysisStatus: vadAnalysisStatus,
                            speechAnalysisProvenances: baseSpeechAnalysisProvenances,
                            audioPreprocessingMetrics: recognitionAudioPreprocessingMetrics,
                            runtimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics(
                                audioExtractionElapsed: extractionElapsed,
                                audioExtractionRoute: audioResult.extractionRoute,
                                audioExtractionAttemptCount: audioResult.extractionAttemptCount,
                                audioExtractionRecoveredFailure: audioResult.recoveredFailure,
                                clipAudioCacheElapsed: clipAudioCacheElapsed,
                                usesClipAudioCache: true,
                                vadElapsed: vadElapsed,
                                transcriptionElapsed: transcriptionElapsed,
                                packagingElapsed: packagingElapsed,
                                windowElapsed: windowElapsed,
                                batchWindowCount: 1,
                                whisperAudioLoadingElapsed: transcriptionResults.last?.timings?.audioLoadingElapsed,
                                whisperLogmelElapsed: transcriptionResults.last?.timings?.logmelElapsed,
                                whisperEncodingElapsed: transcriptionResults.last?.timings?.encodingElapsed,
                                whisperDecodingLoopElapsed: transcriptionResults.last?.timings?.decodingLoopElapsed,
                                whisperDecodingWindowingElapsed: transcriptionResults.last?.timings?.decodingWindowingElapsed,
                                whisperFullPipelineElapsed: transcriptionResults.last?.timings?.fullPipelineElapsed,
                                whisperRealTimeFactor: transcriptionResults.last?.timings?.realTimeFactor,
                                whisperEncodingRunCount: transcriptionResults.last?.timings?.encodingRunCount,
                                whisperDecodingLoopCount: transcriptionResults.last?.timings?.decodingLoopCount,
                                whisperDecodingFallbackCount: transcriptionResults.last?.timings?.decodingFallbackCount,
                                whisperInputAudioSeconds: transcriptionResults.last?.timings?.inputAudioSeconds,
                                decodeWindowDuration: window.timeRange.duration,
                                decodeOverlapDuration: plan.decodeOverlapDuration,
                                decodeWindowSequence: window.sequence,
                                promptContextCharacterCount: 0,
                                promptTokenCount: vocabularyPromptTokens?.count ?? 0,
                                resourceGovernorPolicyID: governorDecision.policyID,
                                resourceGovernorThrottled: governorDecision.isThrottled,
                                resourceGovernorWorkerCount: governorDecision.profile.transcriptionWorkerCount,
                                resourceGovernorPublishMinimumInterval: governorDecision.profile.stagePublishMinimumInterval,
                                resourceGovernorPlaybackActive: governorState.playbackActive,
                                resourceGovernorEditActive: governorState.editActive,
                                resourceGovernorMemoryPressureStage: governorState.memoryPressureStage
                            )
                        ))
                        try await Self.yieldToPlaybackLaneIfNeeded(governorState)
                        windowIndex += 1
                    }
                    terminalStatus = "completed"
                    continuation.finish()
                } catch {
                    terminalStatus = error is CancellationError || Task.isCancelled ? "cancelled" : "failed"
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    /// Aggregated decode path — the fix for long-form context starvation.
    ///
    /// The publish cadence is unchanged: the same publish windows the adaptive
    /// planner produces are still completed and yielded one at a time, so live
    /// subtitles keep appearing while recognition runs. What changes is that a
    /// run of consecutive publish windows is handed to the decoder as **one**
    /// acoustic window (`decodeRange`), widened by a hysteresis band, instead of
    /// one short slice per publish window.
    ///
    /// Why that matters: WhisperKit slides its own 30s receptive field across
    /// whatever audio it is given and advances its seek point to the end of the
    /// last complete segment (`TranscribeTask.run`). Handing it an 8s slice made
    /// every sentence boundary a hard cut into silence-padded audio with no
    /// continuation; handing it 180s restores six full receptive fields and lets
    /// its own segment seeking place the internal boundaries.
    ///
    /// Partial results still stream out inside a long decode:
    /// `WhisperKit.segmentDiscoveryCallback` fires once per internal decoder
    /// window, which is how a publish window can complete long before the whole
    /// decode window returns.
    private func streamAggregatedDecodeWindows(
        plan: WhisperRecognitionProgressivePlan,
        extractor: WhisperRecognitionMediaAudioExtractor,
        modelFolder: URL,
        recognitionAudioURL: URL,
        scratchDirectory: URL,
        duration: TimeInterval,
        jobID: UUID,
        languageCode: String?,
        localeIdentifier: String,
        detectedLocaleIdentifier: String?,
        packagingProfile: WhisperSubtitlePackagingProfile,
        baseTimingContext: SubtitleTimingRefinementContext,
        finalDLTimingProfile: SubtitleDLTimingProfile?,
        usesWordTimestamps: Bool,
        decoderIsMultilingual: Bool,
        vocabularyPromptTokens: [Int]?,
        vadSpeechRanges: [RecognitionTimeRange],
        vadAnalysisStatus: String,
        speechAnalysisProvenances: [SpeechAnalysisProvenance],
        modelID: WhisperRecognitionModelID,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        clipAudioCacheElapsed: TimeInterval,
        vadElapsed: TimeInterval,
        audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?,
        resourceGovernorStateProvider: (@MainActor @Sendable () -> WhisperRecognitionResourceGovernorState)?,
        reportActivity: (@Sendable (WhisperRecognitionRuntimeActivity) -> Void)?,
        costMeter: WhisperRecognitionCostMeter,
        resumeStartTime: TimeInterval? = nil,
        continuation: AsyncThrowingStream<WhisperRecognitionProgressiveSnapshotPacket, Error>.Continuation
    ) async throws {
        let publisher = WhisperRecognitionAggregatedDecodePublisher(
            jobID: jobID,
            plan: plan,
            packagingProfile: packagingProfile,
            baseTimingContext: baseTimingContext,
            finalDLTimingProfile: finalDLTimingProfile,
            vadSpeechRanges: vadSpeechRanges,
            vadAnalysisStatus: vadAnalysisStatus,
            speechAnalysisProvenances: speechAnalysisProvenances,
            localeIdentifier: localeIdentifier,
            detectedLocaleIdentifier: detectedLocaleIdentifier,
            mediaDuration: duration,
            clipAudioCacheElapsed: clipAudioCacheElapsed,
            vadElapsed: vadElapsed,
            audioPreprocessingMetrics: audioPreprocessingMetrics,
            costMeter: costMeter,
            continuation: continuation
        )
        // `<|startofprev|>` conditioning is its own opt-in: 660 proved the
        // prompt, not the aggregation, is what empties the decode.
        let carriesPromptContext = WhisperRecognitionWindowStrategyID.productionCarriesPromptContext
        var carriedContextText: String?
        for (index, decodeWindow) in plan.decodeWindows.enumerated() {
            if let resumeStartTime,
               resumeStartTime > 0,
               decodeWindow.decodeRange.end <= resumeStartTime {
                continue
            }
            try await costMeter.checkpoint()
            let isFinalDecodeWindow = index == plan.decodeWindows.count - 1
            // The resource governor is sampled once per decode window instead of
            // once per publish window. Worker count is inert here (a single
            // audio path never batches), so the observable difference is only
            // how often the playback lane yield below runs.
            let governorState = await resourceGovernorStateProvider?() ?? .idle
            let governorDecision = WhisperRecognitionResourceGovernor.governedProfile(
                baseProfile: performanceProfile,
                modelID: modelID,
                state: governorState
            )

            let windowStartedAt = ProcessInfo.processInfo.systemUptime
            let extractionStartedAt = ProcessInfo.processInfo.systemUptime
            reportActivity?(.init(operation: .preparingAudio, range: decodeWindow.decodeRange))
            let audioResult = try await extractor.extractAudio(
                request: WhisperRecognitionAudioExtractionRequest(
                    sourceMediaURL: recognitionAudioURL,
                    outputDirectory: scratchDirectory,
                    maximumDuration: decodeWindow.decodeRange.duration,
                    startTime: decodeWindow.decodeRange.start,
                    preprocessingMode: .filterOff
                )
            )
            let extractionElapsed = ProcessInfo.processInfo.systemUptime - extractionStartedAt
            costMeter.record(.windowExtraction, elapsed: extractionElapsed)
            defer { removeTemporaryRecognitionAudio(audioResult) }

            let contextTokens = try await decoder.promptTokens(
                from: carriedContextText,
                modelFolder: modelFolder
            ) ?? []
            let promptTokens = WhisperRecognitionPromptContextPolicy.combinedPromptTokens(
                contextTokens: contextTokens,
                vocabularyTokens: vocabularyPromptTokens ?? []
            )
            publisher.beginDecodeWindow(
                decodeWindow,
                isFinalDecodeWindow: isFinalDecodeWindow,
                startedAt: windowStartedAt,
                extractionElapsed: extractionElapsed,
                audioStartTime: audioResult.sourceStartTime,
                audioExtractionRoute: audioResult.extractionRoute,
                audioExtractionAttemptCount: audioResult.extractionAttemptCount,
                audioExtractionRecoveredFailure: audioResult.recoveredFailure,
                governorState: governorState,
                governorDecision: governorDecision,
                promptContextCharacterCount: carriedContextText?.count ?? 0,
                promptTokenCount: promptTokens.count
            )

            let timestampRulesSampleBegin = Self.timestampRulesSampleBegin(
                promptTokenCount: promptTokens.count,
                isMultilingual: decoderIsMultilingual
            )
            let filterActive = timestampRulesSampleBegin != nil
            let transcriptionStartedAt = ProcessInfo.processInfo.systemUptime
            reportActivity?(.init(operation: .recognizing, range: decodeWindow.decodeRange))
            var decoded = try await decodeOnce(
                audioURL: audioResult.audioURL,
                modelFolder: modelFolder,
                languageCode: languageCode,
                workerCount: governorDecision.profile.transcriptionWorkerCount,
                promptTokens: promptTokens.isEmpty ? nil : promptTokens,
                wordTimestamps: usesWordTimestamps,
                timestampRulesSampleBegin: timestampRulesSampleBegin,
                costMeter: costMeter, inputAudioSeconds: decodeWindow.decodeRange.duration,
                onSegments: { [weak publisher] segments in
                    publisher?.ingestDiscoveredSegments(segments.map(Self.decodedSegment))
                }
            )
            try Task.checkCancellation()

            // Fail-open: an all-empty prompted decode is the 660 signature, and
            // the unprompted configuration is the one this same device run
            // proved decodes correctly. Costs a second decode only when the
            // window produced nothing usable anyway.
            var promptRetryUsed = false
            if WhisperRecognitionAggregatedDecodePolicy.shouldRetryWithoutPrompt(
                decodedSegmentCount: decoded.segments.count,
                emptyDecodedSegmentCount: decoded.segments.filter { !$0.hasText }.count,
                hasPromptTokens: !promptTokens.isEmpty
            ) {
                promptRetryUsed = true
                publisher.rewindDecodeWindowForPromptRetry()
                decoded = try await decodeOnce(
                    audioURL: audioResult.audioURL,
                    modelFolder: modelFolder,
                    languageCode: languageCode,
                    workerCount: governorDecision.profile.transcriptionWorkerCount,
                    promptTokens: nil,
                    wordTimestamps: usesWordTimestamps,
                    timestampRulesSampleBegin: nil,
                    costMeter: costMeter, inputAudioSeconds: decodeWindow.decodeRange.duration,
                    onSegments: { [weak publisher] segments in
                        publisher?.ingestDiscoveredSegments(segments.map(Self.decodedSegment))
                    }
                )
                try Task.checkCancellation()
            }

            let transcriptionElapsed = ProcessInfo.processInfo.systemUptime - transcriptionStartedAt
            reportActivity?(.init(operation: .processingCaptions, range: decodeWindow.decodeRange))
            let summary = publisher.finishDecodeWindow(
                segments: decoded.segments,
                timings: decoded.timings,
                transcriptionElapsed: transcriptionElapsed,
                timestampRulesFilterActive: filterActive && !promptRetryUsed,
                promptRetryUsed: promptRetryUsed
            )
            WhisperAggregatedDecodeWindowProbe.shared.record(
                jobID: jobID,
                modelID: modelID.rawValue,
                windowStrategy: plan.windowStrategyID.rawValue,
                sample: summary
            )

            carriedContextText = carriesPromptContext
                ? publisher.contextTextForNextDecodeWindow(
                    through: decodeWindow.publishRange.end,
                    language: languageCode,
                    vadSpeechRanges: vadSpeechRanges
                )
                : nil
            try await Self.yieldToPlaybackLaneIfNeeded(governorState)
        }
    }

    private struct DecodedWindowResult {
        let segments: [WhisperRecognitionDecodedSegment]
        let timings: WhisperRecognitionDecodeTimings?
    }

    private func decodeOnce(
        audioURL: URL,
        modelFolder: URL,
        languageCode: String?,
        workerCount: Int,
        promptTokens: [Int]?,
        wordTimestamps: Bool,
        timestampRulesSampleBegin: Int?,
        costMeter: WhisperRecognitionCostMeter,
        inputAudioSeconds: TimeInterval,
        onSegments: (@Sendable ([SpeechRuntimeDecodedSegment]) -> Void)? = nil
    ) async throws -> DecodedWindowResult {
        let options = Self.progressiveDecodingOptions(
            languageCode: languageCode,
            workerCount: workerCount,
            promptTokens: promptTokens,
            wordTimestamps: wordTimestamps,
            timestampRulesSampleBegin: timestampRulesSampleBegin
        )
        try await costMeter.checkpoint()
        let results = try await transcribeMeasured(
            audioURLs: [audioURL],
            modelFolder: modelFolder, options: options,
            costMeter: costMeter, inputAudioSeconds: inputAudioSeconds,
            onSegments: onSegments
        )
        let transcriptionResults = try results.map { try $0.get() }
        return DecodedWindowResult(
            segments: transcriptionResults.flatMap(\.segments).map(Self.decodedSegment),
            timings: transcriptionResults.last?.timings.map(Self.decodeTimings)
        )
    }

    /// Account once per decoder call, including failed/cancelled calls and
    /// prompt retries, irrespective of how many snapshots the call publishes.
    private func transcribeMeasured(
        audioURLs: [URL], modelFolder: URL, options: SpeechRuntimeDecodingOptions,
        costMeter: WhisperRecognitionCostMeter, inputAudioSeconds: TimeInterval,
        onSegments: (@Sendable ([SpeechRuntimeDecodedSegment]) -> Void)? = nil
    ) async throws -> [Result<SpeechRuntimeDecodeResult, SpeechRuntimeDecoderFailure>] {
        let started = ProcessInfo.processInfo.systemUptime
        defer {
            costMeter.record(.transcription, elapsed: ProcessInfo.processInfo.systemUptime - started,
                             inputAudioSeconds: inputAudioSeconds)
        }
        return try await decoder.transcribe(
            audioURLs: audioURLs, modelFolder: modelFolder, options: options, onSegments: onSegments
        )
    }

    /// Runs STT2 only for the bounded ranges selected after STT1 has finished.
    /// The caller keeps STT1 visible and publishes the assembled result once.
    func transcribeSelectiveSTT2Ranges(
        sourceAudioURL: URL,
        modelFolder: URL,
        scratchDirectory: URL,
        ranges: [WhisperRecognitionSTT2RecheckRange],
        localeIdentifier: String,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        modelID: WhisperRecognitionModelID = .largeV3TurboSTT2,
        timelineFramesPerSecond: Double? = nil,
        usesLanguagePackagingPolicy: Bool = true,
        usesLearnedDLTiming: Bool = true,
        usesWordVADRefinement: Bool = true,
        subtitlePolicyProvenance: SpeechAnalysisProvenance? = nil
    ) async throws -> WhisperRecognitionSTT2TranscriptionOutput {
        guard !ranges.isEmpty else {
            return WhisperRecognitionSTT2TranscriptionOutput(
                rows: [],
                wordTimings: [],
                elapsed: 0,
                preparedRangeCount: 0,
                speechAnalysisProvenances: []
            )
        }
        let started = ProcessInfo.processInfo.systemUptime
        let extractor = WhisperRecognitionMediaAudioExtractor()
        let jobID = UUID()
        var prepared: [WhisperRecognitionSTT2PreparedRangeAudio] = []
        do {
            for range in ranges {
                try Task.checkCancellation()
                let audioResult = try await extractor.extractAudio(
                    request: WhisperRecognitionAudioExtractionRequest(
                        sourceMediaURL: sourceAudioURL,
                        outputDirectory: scratchDirectory,
                        maximumDuration: range.duration,
                        startTime: range.start,
                        preprocessingMode: .filterOff
                    )
                )
                prepared.append(
                    WhisperRecognitionSTT2PreparedRangeAudio(
                        range: range,
                        windowID: UUID(),
                        audioResult: audioResult
                    )
                )
            }
        } catch {
            prepared.forEach { removeTemporaryRecognitionAudio($0.audioResult) }
            throw error
        }
        defer {
            prepared.forEach { removeTemporaryRecognitionAudio($0.audioResult) }
        }

        let languageCode = localeIdentifier.split(separator: "-").first.map(String.init)
        let timingPolicy = usesWordVADRefinement
            ? SubtitleTimingPolicyGate.production
            : .disabled
        let packagingProfile = WhisperSubtitlePackagingProfile.autoCaptionProfile(
            forLanguageTag: localeIdentifier,
            usesLoRA: usesLanguagePackagingPolicy
        )
        let decoderSupportsWordTimestamps = try await decoder.supportsWordTimestamps(
            modelFolder: modelFolder
        )
        let usesWordTimestamps = Self.wordTimestampsEnabled(
            policy: timingPolicy,
            decoderSupportsWordTimestamps: decoderSupportsWordTimestamps
        )
        let wordBoundaryProvenance = WhisperRecognitionModelCatalog
            .descriptor(for: modelID)
            .map { descriptor in
                SpeechAnalysisKnownArtifacts.whisperWordBoundaries(
                    descriptor: descriptor,
                    installInfo: Self.reusableInstallInfo(
                        descriptor: descriptor,
                        modelFolder: modelFolder
                    ),
                    languageTag: localeIdentifier,
                    sourceFPS: timelineFramesPerSecond,
                    wordTimestampsEnabled: usesWordTimestamps,
                    alignmentHeadsAvailable: decoderSupportsWordTimestamps
                )
            }
        let options = Self.progressiveDecodingOptions(
            languageCode: languageCode,
            workerCount: min(2, performanceProfile.transcriptionWorkerCount),
            wordTimestamps: usesWordTimestamps
        )
        try await BackgroundAnalysisCheckpointPolicy.checkpoint()
        let results = try await decoder.transcribe(
            audioURLs: prepared.map { $0.audioResult.audioURL },
            modelFolder: modelFolder,
            options: options
        )
        try Task.checkCancellation()
        var rows: [WhisperRecognitionDraftRow] = []
        var wordTimings: [SubtitleWordTiming] = []
        for (preparedRange, result) in zip(prepared, results) {
            let transcriptionResult = try result.get()
            let decodedSegments = transcriptionResult.segments.map(Self.decodedSegment)
            let rawPackets = Self.draftPackets(
                fromDecodedSegments: decodedSegments,
                jobID: jobID,
                windowID: preparedRange.windowID,
                timeOffset: preparedRange.audioResult.sourceStartTime,
                isStable: true
            )
            let rangeTiming = SubtitleTimingRefinementContext(
                policy: timingPolicy,
                languageTag: localeIdentifier,
                // Selective STT2 rows receive the learned payload only after
                // STT1/STT2 assembly, in the common final publish pipeline.
                dlTimingProfile: nil,
                framesPerSecond: timelineFramesPerSecond,
                jobID: jobID,
                windowID: preparedRange.windowID,
                windowRange: RecognitionTimeRange(
                    start: preparedRange.range.start,
                    end: preparedRange.range.end
                ),
                wordTimestampsSupported: decoderSupportsWordTimestamps,
                wordBoundaryProvenance: usesWordTimestamps
                    ? wordBoundaryProvenance
                    : nil
            )
            .withWordTimings(
                Self.subtitleWordTimings(
                    fromDecodedSegments: decodedSegments,
                    timeOffset: preparedRange.audioResult.sourceStartTime
                ),
                elapsed: transcriptionResult.timings?.wordTimestampsElapsed,
                alignmentRuns: transcriptionResult.timings?.timestampAlignmentRunCount,
                supported: decoderSupportsWordTimestamps
            )
            let packagedRange = WhisperSubtitlePackagingPolicy.packagedDrafts(
                from: rawPackets,
                profile: packagingProfile,
                extendsForReadability: false,
                bridgesShortGapsBeforeFinalization: false,
                timing: rangeTiming
            )
            SubtitleTimingPolicyProbe.record(
                metrics: packagedRange.metrics,
                context: rangeTiming
            )
            wordTimings.append(contentsOf: rangeTiming.wordTimings)
            rows.append(contentsOf: packagedRange.packets.map { packet in
                WhisperRecognitionDraftRow(
                    id: packet.id,
                    start: packet.start,
                    end: packet.end,
                    text: packet.text,
                    speakerID: packet.speakerID,
                    confidence: packet.confidence,
                    state: .stableDraft,
                    sourceWindowID: packet.windowID
                )
            })
        }
        rows.sort {
            if $0.start != $1.start { return $0.start < $1.start }
            if $0.end != $1.end { return $0.end < $1.end }
            return $0.id.uuidString < $1.id.uuidString
        }
        return WhisperRecognitionSTT2TranscriptionOutput(
            rows: rows,
            wordTimings: wordTimings.sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.text < rhs.text
            },
            elapsed: max(0, ProcessInfo.processInfo.systemUptime - started),
            preparedRangeCount: prepared.count,
            speechAnalysisProvenances: SpeechAnalysisProvenance.normalized(
                [
                    usesWordTimestamps ? wordBoundaryProvenance : nil,
                    subtitlePolicyProvenance
                ].compactMap { $0 }
            )
        )
    }

    /// R6 — re-recognize a single user-requested range. Thin wrapper over
    /// `transcribeSelectiveSTT2Ranges` for the user-driven partial re-recognition
    /// engine shared with phase2 (playhead-knob "re-recognize from here" and the
    /// row long-press "re-recognize"). Being user-initiated and public, it bypasses
    /// the internal selective-STT2 execution gate; the caller supplies the model to
    /// run. Returns the fresh rows for the range (absolute time), to be spliced in
    /// by `WhisperRecognitionPartialReRecognitionAssemblyPolicy`.
    func reRecognizeRange(
        sourceAudioURL: URL,
        modelFolder: URL,
        scratchDirectory: URL,
        range: ClosedRange<TimeInterval>,
        localeIdentifier: String,
        performanceProfile: WhisperRecognitionPerformanceProfile = .balancedFirstProof
    ) async throws -> [WhisperRecognitionDraftRow] {
        let recheckRange = WhisperRecognitionSTT2RecheckRange(
            start: range.lowerBound,
            end: range.upperBound,
            reasons: [.lowConfidence],
            sourceRowIDs: [],
            primaryConfidence: nil
        )
        let output = try await transcribeSelectiveSTT2Ranges(
            sourceAudioURL: sourceAudioURL,
            modelFolder: modelFolder,
            scratchDirectory: scratchDirectory,
            ranges: [recheckRange],
            localeIdentifier: localeIdentifier,
            performanceProfile: performanceProfile
        )
        return output.rows
    }

    private nonisolated static func progressiveDecodingOptions(
        languageCode: String?,
        workerCount: Int,
        promptTokens: [Int]? = nil,
        wordTimestamps: Bool = false,
        timestampRulesSampleBegin: Int? = nil
    ) -> SpeechRuntimeDecodingOptions {
        // A `<|startofprev|>` prompt must not be allowed to trip WhisperKit's
        // first-token stop condition; see
        // `WhisperRecognitionPromptContextPolicy.firstTokenLogProbThreshold`
        // for the 658 device evidence behind this.
        let hasPromptTokens = !(promptTokens ?? []).isEmpty
        return SpeechRuntimeDecodingOptions(
            languageCode: languageCode,
            workerCount: workerCount,
            promptTokens: promptTokens,
            wordTimestamps: wordTimestamps,
            firstTokenLogProbabilityThreshold: WhisperRecognitionPromptContextPolicy
                .firstTokenLogProbThreshold(hasPromptTokens: hasPromptTokens),
            timestampRulesSampleBegin: timestampRulesSampleBegin
        )
    }

    /// S2 ① — whether DTW word timestamps may be requested for this decode.
    ///
    /// Two independent conditions, both required:
    ///   • the subtitle timing policy asks for them
    ///     (`AISS_SUBTITLE_TIMING_POLICY=0` turns this off), and
    ///   • the loaded CoreML text decoder actually publishes
    ///     `alignment_heads_weights`. WhisperKit computes word timings from
    ///     `decodingResult.cache?.alignmentWeights`; a model converted without
    ///     alignment heads simply never fills that in, so asking for word
    ///     timestamps there costs a flag and yields nothing.
    ///
    /// Fail-closed: an unknown decoder reports `false` and the pipeline falls
    /// back to segment timings and VAD edges.
    nonisolated static func wordTimestampsEnabled(
        policy: SubtitleTimingPolicy,
        decoderSupportsWordTimestamps: Bool
    ) -> Bool {
        policy.requestsWordTimestamps && decoderSupportsWordTimestamps
    }

    nonisolated static func subtitleWordTimings(
        fromDecodedSegments segments: [WhisperRecognitionDecodedSegment],
        timeOffset: TimeInterval
    ) -> [SubtitleWordTiming] {
        segments.flatMap { segment in
            segment.wordTimings.map { word in
                SubtitleWordTiming(
                    text: word.text,
                    tokenIDs: word.tokenIDs,
                    provenanceStrategyID: word.provenanceStrategyID,
                    start: timeOffset + word.start,
                    end: timeOffset + word.end,
                    probability: word.probability
                )
            }
        }
    }

    nonisolated static func decodedSegment(
        _ segment: SpeechRuntimeDecodedSegment
    ) -> WhisperRecognitionDecodedSegment {
        WhisperRecognitionDecodedSegment(
            start: segment.start,
            end: segment.end,
            text: segment.text,
            averageLogProbability: segment.averageLogProbability,
            noSpeechProbability: segment.noSpeechProbability,
            wordTimings: segment.wordTimings.map { word in
                SubtitleWordTiming(
                    text: word.text,
                    tokenIDs: word.tokenIDs,
                    start: word.start,
                    end: word.end,
                    probability: word.probability
                )
            },
            wordTokenCount: segment.wordTokenCount
        )
    }

    nonisolated static func decodeTimings(
        _ timings: SpeechRuntimeDecodeTimings
    ) -> WhisperRecognitionDecodeTimings {
        WhisperRecognitionDecodeTimings(
            audioLoadingElapsed: timings.audioLoadingElapsed,
            logmelElapsed: timings.logmelElapsed,
            encodingElapsed: timings.encodingElapsed,
            decodingLoopElapsed: timings.decodingLoopElapsed,
            decodingWindowingElapsed: timings.decodingWindowingElapsed,
            wordTimestampsElapsed: timings.wordTimestampsElapsed,
            fullPipelineElapsed: timings.fullPipelineElapsed,
            realTimeFactor: timings.realTimeFactor,
            encodingRunCount: timings.encodingRunCount,
            decodingLoopCount: timings.decodingLoopCount,
            decodingFallbackCount: timings.decodingFallbackCount,
            timestampAlignmentRunCount: timings.timestampAlignmentRunCount,
            inputAudioSeconds: timings.inputAudioSeconds
        )
    }

    /// `TranscriptionTimings` keeps its run counters as `Double`. Non-finite and
    /// negative values are dropped rather than logged raw.
    nonisolated static func decodeCounter(_ value: Double?) -> Int? {
        guard let value, value.isFinite, value >= 0 else { return nil }
        return Int(value)
    }

    private nonisolated static func timestampRulesSampleBegin(
        promptTokenCount: Int,
        isMultilingual: Bool
    ) -> Int? {
        guard WhisperRecognitionPromptContextPolicy.timestampRulesFilterSelfDisables(
            promptTokenCount: promptTokenCount,
            isMultilingual: isMultilingual
        ) else {
            return nil
        }
        return WhisperRecognitionPromptContextPolicy.timestampRulesSampleBegin(
            promptTokenCount: promptTokenCount,
            isMultilingual: isMultilingual
        )
    }

    /// WhisperKit-free projection of `progressiveDecodingOptions`, read straight
    /// off the real options object so a focused test can pin the decoder wiring
    /// without linking WhisperKit into the test target.
    nonisolated static func progressiveDecodingOptionAudit(
        languageCode: String?,
        workerCount: Int,
        promptTokens: [Int]? = nil,
        wordTimestamps: Bool = false
    ) -> WhisperRecognitionDecodingOptionAudit {
        let options = progressiveDecodingOptions(
            languageCode: languageCode,
            workerCount: workerCount,
            promptTokens: promptTokens,
            wordTimestamps: wordTimestamps
        )
        let audit = SpeechRuntimeDecoder.decodingOptionAudit(options)
        return WhisperRecognitionDecodingOptionAudit(
            usePrefillPrompt: audit.usePrefillPrompt,
            promptTokenCount: audit.promptTokenCount,
            firstTokenLogProbThreshold: audit.firstTokenLogProbabilityThreshold,
            logProbThreshold: audit.logProbabilityThreshold,
            compressionRatioThreshold: audit.compressionRatioThreshold,
            noSpeechThreshold: audit.noSpeechThreshold,
            concurrentWorkerCount: audit.workerCount,
            withoutTimestamps: audit.withoutTimestamps,
            wordTimestamps: audit.wordTimestamps
        )
    }

    private nonisolated static func progressiveBatchWindowCount(
        startingAt index: Int,
        plan: WhisperRecognitionProgressivePlan,
        performanceProfile: WhisperRecognitionPerformanceProfile
    ) -> Int {
        guard index >= 1,
              performanceProfile.batchesDraftSubtitlePublishes,
              plan.windowStrategyID == .adaptiveWindow else {
            return 1
        }
        let remainingWindowCount = plan.windows.count - index
        guard remainingWindowCount > 1 else {
            return 1
        }
        if plan.windows.count <= 3 {
            return remainingWindowCount
        }
        switch performanceProfile.deviceTier {
        case .high:
            return min(4, remainingWindowCount)
        case .medium:
            return min(2, remainingWindowCount)
        case .low:
            return 1
        }
    }

    private nonisolated static func yieldToPlaybackLaneIfNeeded(
        _ governorState: WhisperRecognitionResourceGovernorState
    ) async throws {
        guard governorState.playbackActive else { return }
        let delay: UInt64
        switch governorState.memoryPressureStage {
        case "critical":
            delay = 250_000_000
        case "warning":
            delay = 180_000_000
        default:
            delay = 120_000_000
        }
        try await Task.sleep(nanoseconds: delay)
    }

    private nonisolated func removeTemporaryRecognitionAudio(
        _ result: WhisperRecognitionAudioExtractionResult,
        fileManager: FileManager = .default
    ) {
        for url in result.temporaryAudioURLs where fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }

    nonisolated static func draftPackets(
        fromDecodedSegments segments: [WhisperRecognitionDecodedSegment],
        jobID: UUID,
        windowID: UUID,
        timeOffset: TimeInterval,
        isStable: Bool,
        sequenceOffset: Int = 0
    ) -> [RecognitionDraftSubtitlePacket] {
        segments
            .enumerated()
            .map { offset, segment in
                RecognitionDraftSubtitlePacket(
                    id: UUID(),
                    jobID: jobID,
                    windowID: windowID,
                    start: timeOffset + segment.start,
                    end: timeOffset + segment.end,
                    text: segment.text,
                    confidence: segmentConfidence(
                        averageLogProbability: segment.averageLogProbability,
                        noSpeechProbability: segment.noSpeechProbability
                    ),
                    isStable: isStable,
                    sequence: sequenceOffset + offset + 1
                )
            }
    }

    private nonisolated static func segmentConfidence(
        averageLogProbability: Double,
        noSpeechProbability: Double
    ) -> Double {
        let tokenConfidence = exp(min(0, averageLogProbability))
        let speechConfidence = 1 - min(1, max(0, noSpeechProbability))
        return min(1, max(0, tokenConfidence * speechConfidence))
    }
}

/// Turns one long decode window into the same stream of per-publish-window
/// snapshots the short-slice path emitted.
///
/// Everything that mutates the draft timeline happens here under one lock,
/// because WhisperKit's `segmentDiscoveryCallback` fires on the decoder's own
/// thread while the owning task is suspended inside `transcribeWithResults`.
/// The lock is held only for bookkeeping; `continuation.yield` runs outside it.
final class WhisperRecognitionAggregatedDecodePublisher: @unchecked Sendable {
    private let costMeter: WhisperRecognitionCostMeter?
    private struct DecodeWindowContext {
        let decodeWindow: WhisperRecognitionDecodeWindow
        let isFinalDecodeWindow: Bool
        let startedAt: TimeInterval
        let extractionElapsed: TimeInterval
        let audioStartTime: TimeInterval
        let audioExtractionRoute: WhisperRecognitionAudioExtractionRoute
        let audioExtractionAttemptCount: Int
        let audioExtractionRecoveredFailure: WhisperRecognitionAudioExtractionFailure?
        let governorState: WhisperRecognitionResourceGovernorState
        let governorDecision: WhisperRecognitionResourceGovernorDecision
        let promptContextCharacterCount: Int
        let promptTokenCount: Int
        var didIngestFromCallback = false
        /// Per-decode-window ingest accounting. These are **cumulative within
        /// one decode window** — the same running totals are repeated on every
        /// publish of that window, so summing them across publishes double
        /// counts. `whisper_aggregated_decode_window_completed` carries the one
        /// authoritative copy; the snapshot fields keep the `_cumulative`
        /// suffix to say so.
        var decodedSegmentCount = 0
        var emptyDecodedSegmentCount = 0
        var discardedOverlapCueCount = 0
        var firstSegmentWordTokenCount = 0
        var publishedRowCount = 0
    }

    private struct PendingPublish {
        let window: WhisperRecognitionProgressiveWindow
        let snapshot: WhisperRecognitionDraftTimelineSnapshot
        let progress: WhisperRecognitionProgressState
        let transcriptionElapsed: TimeInterval
        let packagingElapsed: TimeInterval
        let timings: WhisperRecognitionDecodeTimings?
        let context: DecodeWindowContext
    }

    private let lock = NSLock()
    private let jobID: UUID
    private let plan: WhisperRecognitionProgressivePlan
    private let packagingProfile: WhisperSubtitlePackagingProfile
    private let baseTimingContext: SubtitleTimingRefinementContext
    private let finalDLTimingProfile: SubtitleDLTimingProfile?
    private let vadSpeechRanges: [RecognitionTimeRange]
    private let vadAnalysisStatus: String
    private let speechAnalysisProvenances: [SpeechAnalysisProvenance]
    private let localeIdentifier: String
    private let detectedLocaleIdentifier: String?
    private let mediaDuration: TimeInterval
    private let clipAudioCacheElapsed: TimeInterval
    private let vadElapsed: TimeInterval
    private let audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
    private let continuation: AsyncThrowingStream<WhisperRecognitionProgressiveSnapshotPacket, Error>.Continuation

    private var coordinator = WhisperRecognitionProgressiveDraftCoordinator()
    private var progressController = WhisperRecognitionProgressController()
    private var completedWindowIDs: Set<UUID> = []
    private var context: DecodeWindowContext?
    private var sequenceOffset = 0
    private var decodedThrough: TimeInterval = 0

    init(
        jobID: UUID,
        plan: WhisperRecognitionProgressivePlan,
        packagingProfile: WhisperSubtitlePackagingProfile,
        baseTimingContext: SubtitleTimingRefinementContext = .inactive,
        finalDLTimingProfile: SubtitleDLTimingProfile? = nil,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        vadAnalysisStatus: String = "unknown",
        speechAnalysisProvenances: [SpeechAnalysisProvenance] = [],
        localeIdentifier: String,
        detectedLocaleIdentifier: String? = nil,
        mediaDuration: TimeInterval,
        clipAudioCacheElapsed: TimeInterval,
        vadElapsed: TimeInterval,
        audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?,
        costMeter: WhisperRecognitionCostMeter? = nil,
        continuation: AsyncThrowingStream<WhisperRecognitionProgressiveSnapshotPacket, Error>.Continuation
    ) {
        self.jobID = jobID
        self.plan = plan
        self.packagingProfile = packagingProfile
        self.baseTimingContext = baseTimingContext
        self.finalDLTimingProfile = finalDLTimingProfile
        self.vadSpeechRanges = vadSpeechRanges
        self.vadAnalysisStatus = vadAnalysisStatus
        self.speechAnalysisProvenances = SpeechAnalysisProvenance.normalized(
            speechAnalysisProvenances
        )
        self.localeIdentifier = localeIdentifier
        self.detectedLocaleIdentifier = detectedLocaleIdentifier
        self.mediaDuration = mediaDuration
        self.clipAudioCacheElapsed = clipAudioCacheElapsed
        self.vadElapsed = vadElapsed
        self.audioPreprocessingMetrics = audioPreprocessingMetrics
        self.continuation = continuation
        self.costMeter = costMeter
    }

    func beginDecodeWindow(
        _ decodeWindow: WhisperRecognitionDecodeWindow,
        isFinalDecodeWindow: Bool,
        startedAt: TimeInterval,
        extractionElapsed: TimeInterval,
        audioStartTime: TimeInterval? = nil,
        audioExtractionRoute: WhisperRecognitionAudioExtractionRoute = .assetReaderWriter,
        audioExtractionAttemptCount: Int = 1,
        audioExtractionRecoveredFailure: WhisperRecognitionAudioExtractionFailure? = nil,
        governorState: WhisperRecognitionResourceGovernorState,
        governorDecision: WhisperRecognitionResourceGovernorDecision,
        promptContextCharacterCount: Int,
        promptTokenCount: Int
    ) {
        lock.lock()
        context = DecodeWindowContext(
            decodeWindow: decodeWindow,
            isFinalDecodeWindow: isFinalDecodeWindow,
            startedAt: startedAt,
            extractionElapsed: extractionElapsed,
            audioStartTime: audioStartTime ?? decodeWindow.decodeRange.start,
            audioExtractionRoute: audioExtractionRoute,
            audioExtractionAttemptCount: audioExtractionAttemptCount,
            audioExtractionRecoveredFailure: audioExtractionRecoveredFailure,
            governorState: governorState,
            governorDecision: governorDecision,
            promptContextCharacterCount: promptContextCharacterCount,
            promptTokenCount: promptTokenCount
        )
        for window in decodeWindow.publishWindows {
            _ = coordinator.startWindow(window, jobID: jobID)
        }
        lock.unlock()
    }

    /// Called by WhisperKit once per internal decoder window, on the decoder's
    /// thread. This is what keeps live subtitles flowing inside a long decode.
    func ingestDiscoveredSegments(_ segments: [WhisperRecognitionDecodedSegment]) {
        lock.lock()
        context?.didIngestFromCallback = true
        let publishes = ingestLocked(segments: segments, transcriptionElapsed: nil, timings: nil)
        lock.unlock()
        emit(publishes)
    }

    /// Undoes everything the first pass of a decode window did, so the window
    /// can be decoded again without a prompt.
    ///
    /// Only ever called after `shouldRetryWithoutPrompt`, i.e. when every
    /// segment the first pass produced had empty text — so no rows were applied
    /// and nothing visible is being taken back. What has to be undone is the
    /// bookkeeping the empty segments still advanced: completed publish window
    /// ids, `decodedThrough` and the callback flag.
    func rewindDecodeWindowForPromptRetry() {
        lock.lock()
        defer { lock.unlock() }
        guard var context else { return }
        for window in context.decodeWindow.publishWindows {
            completedWindowIDs.remove(window.id)
            _ = coordinator.startWindow(window, jobID: jobID)
        }
        decodedThrough = min(decodedThrough, context.decodeWindow.publishRange.start)
        context.didIngestFromCallback = false
        context.decodedSegmentCount = 0
        context.emptyDecodedSegmentCount = 0
        context.discardedOverlapCueCount = 0
        context.firstSegmentWordTokenCount = 0
        context.publishedRowCount = 0
        self.context = context
    }

    @discardableResult
    func finishDecodeWindow(
        segments: [WhisperRecognitionDecodedSegment],
        timings: WhisperRecognitionDecodeTimings?,
        transcriptionElapsed: TimeInterval,
        timestampRulesFilterActive: Bool = false,
        promptRetryUsed: Bool = false
    ) -> WhisperAggregatedDecodeWindowSample {
        lock.lock()
        var publishes: [PendingPublish] = []
        // Fail-safe: if the framework ever stops calling the discovery callback,
        // the returned result still carries every segment, so nothing is lost.
        if context?.didIngestFromCallback != true {
            publishes = ingestLocked(
                segments: segments,
                transcriptionElapsed: transcriptionElapsed,
                timings: timings
            )
        }
        publishes.append(contentsOf: completeRemainingWindowsLocked(
            transcriptionElapsed: transcriptionElapsed,
            timings: timings
        ))
        let sample = decodeWindowSampleLocked(
            timings: timings,
            transcriptionElapsed: transcriptionElapsed,
            timestampRulesFilterActive: timestampRulesFilterActive,
            promptRetryUsed: promptRetryUsed
        )
        lock.unlock()
        emit(publishes)
        return sample
    }

    private func decodeWindowSampleLocked(
        timings: WhisperRecognitionDecodeTimings?,
        transcriptionElapsed: TimeInterval,
        timestampRulesFilterActive: Bool,
        promptRetryUsed: Bool
    ) -> WhisperAggregatedDecodeWindowSample {
        guard let context else {
            return WhisperAggregatedDecodeWindowSample(
                decodeWindowSequence: 0,
                decodeWindowStart: 0,
                decodeWindowEnd: 0,
                publishWindowCount: 0,
                promptTokenCount: 0,
                promptContextCharacterCount: 0,
                timestampRulesFilterActive: timestampRulesFilterActive,
                promptRetryUsed: promptRetryUsed,
                decodedSegmentCount: 0,
                emptyDecodedSegmentCount: 0,
                discardedOverlapCueCount: 0,
                firstSegmentWordTokenCount: 0,
                publishedRowCount: 0,
                transcriptionElapsed: transcriptionElapsed
            )
        }
        return WhisperAggregatedDecodeWindowSample(
            decodeWindowSequence: context.decodeWindow.sequence,
            decodeWindowStart: context.decodeWindow.decodeRange.start,
            decodeWindowEnd: context.decodeWindow.decodeRange.end,
            publishWindowCount: context.decodeWindow.publishWindows.count,
            promptTokenCount: context.promptTokenCount,
            promptContextCharacterCount: context.promptContextCharacterCount,
            timestampRulesFilterActive: timestampRulesFilterActive,
            promptRetryUsed: promptRetryUsed,
            decodedSegmentCount: context.decodedSegmentCount,
            emptyDecodedSegmentCount: context.emptyDecodedSegmentCount,
            discardedOverlapCueCount: context.discardedOverlapCueCount,
            firstSegmentWordTokenCount: context.firstSegmentWordTokenCount,
            publishedRowCount: context.publishedRowCount,
            transcriptionElapsed: transcriptionElapsed,
            whisperEncodingRunCount: timings?.encodingRunCount,
            whisperDecodingLoopCount: timings?.decodingLoopCount,
            whisperDecodingFallbackCount: timings?.decodingFallbackCount,
            whisperInputAudioSeconds: timings?.inputAudioSeconds
        )
    }

    /// The trailing transcript to condition the next decode window on, taken
    /// only from rows this publisher has already accepted.
    func contextTextForNextDecodeWindow(
        through: TimeInterval,
        language: String?,
        vadSpeechRanges: [RecognitionTimeRange]
    ) -> String? {
        lock.lock()
        let rows = coordinator.timeline.rows
        lock.unlock()
        return WhisperRecognitionPromptContextPolicy.contextText(
            rows: rows,
            through: through,
            language: language,
            vadSpeechRanges: vadSpeechRanges
        )
    }

    private func ingestLocked(
        segments: [WhisperRecognitionDecodedSegment],
        transcriptionElapsed: TimeInterval?,
        timings: WhisperRecognitionDecodeTimings?
    ) -> [PendingPublish] {
        guard var context, !segments.isEmpty else { return [] }
        let packagingStartedAt = ProcessInfo.processInfo.systemUptime
        // A fresh window id per ingested batch. `applyDraftPacket` replaces rows
        // that share a source window id and overlap in time, which is the right
        // rule for re-decoding a window but would delete an earlier batch's last
        // row if a readability extension made it overlap the next batch.
        let batchWindowID = UUID()
        let packets = WhisperKitRecognitionRuntime.draftPackets(
            fromDecodedSegments: segments,
            jobID: jobID,
            windowID: batchWindowID,
            timeOffset: context.audioStartTime,
            isStable: false,
            sequenceOffset: sequenceOffset
        )
        sequenceOffset += packets.count
        let ownership = WhisperRecognitionAggregatedDecodePolicy.ownership(
            of: packets,
            decodeWindow: context.decodeWindow,
            isFinalDecodeWindow: context.isFinalDecodeWindow
        )
        let batchTiming = baseTimingContext
            .scoped(
                jobID: jobID,
                windowID: batchWindowID,
                windowRange: context.decodeWindow.publishRange
            )
            .withWordTimings(
                WhisperKitRecognitionRuntime.subtitleWordTimings(
                    fromDecodedSegments: segments,
                    timeOffset: context.audioStartTime
                ),
                elapsed: timings?.wordTimestampsElapsed,
                alignmentRuns: timings?.timestampAlignmentRunCount,
                supported: baseTimingContext.wordTimestampsSupported
            )
        let packagedBatch = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: ownership.owned,
            profile: packagingProfile,
            extendsForReadability: false,
            bridgesShortGapsBeforeFinalization: false,
            timing: batchTiming
        )
        SubtitleTimingPolicyProbe.record(
            metrics: packagedBatch.metrics,
            context: batchTiming
        )
        coordinator.applyWordTimings(
            batchTiming.wordTimings.filter {
                let midpoint = ($0.start + $0.end) / 2
                return context.decodeWindow.publishRange.start <= midpoint
                    && midpoint < context.decodeWindow.publishRange.end
            }
        )
        for packet in packagedBatch.packets {
            _ = coordinator.applyDraftPacket(packet)
        }
        if let reached = ownership.decodedThrough {
            decodedThrough = max(decodedThrough, reached)
        }
        // Diagnostic accounting only — never gates publishing.
        if context.decodedSegmentCount == 0, let first = segments.first {
            context.firstSegmentWordTokenCount = first.wordTokenCount
        }
        context.decodedSegmentCount += segments.count
        context.emptyDecodedSegmentCount += segments.filter { !$0.hasText }.count
        context.discardedOverlapCueCount += ownership.discardedOverlapCueCount
        context.publishedRowCount += packagedBatch.packets.count
        self.context = context
        let packagingElapsed = ProcessInfo.processInfo.systemUptime - packagingStartedAt
        costMeter?.record(.packaging, elapsed: packagingElapsed)

        // Only publish windows the decoder has demonstrably passed may be
        // completed: completing one stabilizes its rows and advances
        // `generatedThrough`, which drops any still-recognizing row behind it.
        let completable = WhisperRecognitionAggregatedDecodePolicy.completablePublishWindows(
            in: context.decodeWindow,
            decodedThrough: min(decodedThrough, context.decodeWindow.publishRange.end),
            completedWindowIDs: completedWindowIDs
        )
        return completeLocked(
            windows: completable,
            transcriptionElapsed: transcriptionElapsed
                ?? (ProcessInfo.processInfo.systemUptime - context.startedAt),
            packagingElapsed: packagingElapsed,
            timings: timings
        )
    }

    private func completeRemainingWindowsLocked(
        transcriptionElapsed: TimeInterval,
        timings: WhisperRecognitionDecodeTimings?
    ) -> [PendingPublish] {
        guard let context else { return [] }
        decodedThrough = max(decodedThrough, context.decodeWindow.publishRange.end)
        let remaining = context.decodeWindow.publishWindows.filter {
            !completedWindowIDs.contains($0.id)
        }
        return completeLocked(
            windows: remaining,
            transcriptionElapsed: transcriptionElapsed,
            packagingElapsed: 0,
            timings: timings
        )
    }

    private func completeLocked(
        windows: [WhisperRecognitionProgressiveWindow],
        transcriptionElapsed: TimeInterval,
        packagingElapsed: TimeInterval,
        timings: WhisperRecognitionDecodeTimings?
    ) -> [PendingPublish] {
        guard let context, !windows.isEmpty else { return [] }
        let started = ProcessInfo.processInfo.systemUptime
        defer { costMeter?.record(.packaging, elapsed: ProcessInfo.processInfo.systemUptime - started) }
        var publishes: [PendingPublish] = []
        publishes.reserveCapacity(windows.count)
        for window in windows {
            completedWindowIDs.insert(window.id)
            costMeter?.completeWindow(window.id)
            let snapshot = coordinator.completeWindow(window, jobID: jobID)
            let isFinal = window.sequence == plan.windows.count
            let progress = progressController.update(
                stage: isFinal ? .packaging : .recognizing,
                completedDuration: window.timeRange.end,
                totalDuration: mediaDuration,
                assemblySucceeded: isFinal
            )
            publishes.append(
                PendingPublish(
                    window: window,
                    snapshot: snapshot,
                    progress: progress,
                    transcriptionElapsed: transcriptionElapsed,
                    packagingElapsed: packagingElapsed,
                    timings: timings,
                    context: context
                )
            )
        }
        return publishes
    }

    private func emit(_ publishes: [PendingPublish]) {
        for publish in publishes {
            let context = publish.context
            continuation.yield(
                WhisperRecognitionProgressiveSnapshotPacket(
                    jobID: jobID,
                    windowID: publish.window.id,
                    windowRange: publish.window.timeRange,
                    snapshot: publish.snapshot,
                    progress: publish.progress,
                    sequence: publish.window.sequence,
                    isFinal: publish.window.sequence == plan.windows.count,
                    windowStrategyID: plan.windowStrategyID,
                    vadWindowPolicy: plan.vadWindowPolicy,
                    plannedWindowCount: plan.windows.count,
                    effectiveWindowDuration: plan.effectiveWindowDuration,
                    resolvedLocaleIdentifier: localeIdentifier,
                    detectedLocaleIdentifier: detectedLocaleIdentifier,
                    dlTimingProfile: finalDLTimingProfile,
                    vadSpeechRanges: vadSpeechRanges,
                    vadAnalysisStatus: vadAnalysisStatus,
                    speechAnalysisProvenances: speechAnalysisProvenances,
                    audioPreprocessingMetrics: audioPreprocessingMetrics,
                    runtimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics(
                        audioExtractionElapsed: context.extractionElapsed,
                        audioExtractionRoute: context.audioExtractionRoute,
                        audioExtractionAttemptCount: context.audioExtractionAttemptCount,
                        audioExtractionRecoveredFailure: context.audioExtractionRecoveredFailure,
                        clipAudioCacheElapsed: clipAudioCacheElapsed,
                        usesClipAudioCache: true,
                        vadElapsed: vadElapsed,
                        transcriptionElapsed: publish.transcriptionElapsed,
                        packagingElapsed: publish.packagingElapsed,
                        windowElapsed: ProcessInfo.processInfo.systemUptime - context.startedAt,
                        batchWindowCount: context.decodeWindow.publishWindows.count,
                        whisperAudioLoadingElapsed: publish.timings?.audioLoadingElapsed,
                        whisperLogmelElapsed: publish.timings?.logmelElapsed,
                        whisperEncodingElapsed: publish.timings?.encodingElapsed,
                        whisperDecodingLoopElapsed: publish.timings?.decodingLoopElapsed,
                        whisperDecodingWindowingElapsed: publish.timings?.decodingWindowingElapsed,
                        whisperFullPipelineElapsed: publish.timings?.fullPipelineElapsed,
                        whisperRealTimeFactor: publish.timings?.realTimeFactor,
                        whisperEncodingRunCount: publish.timings?.encodingRunCount,
                        whisperDecodingLoopCount: publish.timings?.decodingLoopCount,
                        whisperDecodingFallbackCount: publish.timings?.decodingFallbackCount,
                        whisperInputAudioSeconds: publish.timings?.inputAudioSeconds,
                        decodedSegmentCount: context.decodedSegmentCount,
                        emptyDecodedSegmentCount: context.emptyDecodedSegmentCount,
                        discardedOverlapCueCount: context.discardedOverlapCueCount,
                        decodeWindowDuration: context.decodeWindow.decodeRange.duration,
                        decodeOverlapDuration: plan.decodeOverlapDuration,
                        decodeWindowSequence: context.decodeWindow.sequence,
                        promptContextCharacterCount: context.promptContextCharacterCount,
                        promptTokenCount: context.promptTokenCount,
                        resourceGovernorPolicyID: context.governorDecision.policyID,
                        resourceGovernorThrottled: context.governorDecision.isThrottled,
                        resourceGovernorWorkerCount: context.governorDecision.profile.transcriptionWorkerCount,
                        resourceGovernorPublishMinimumInterval: context.governorDecision.profile.stagePublishMinimumInterval,
                        resourceGovernorPlaybackActive: context.governorState.playbackActive,
                        resourceGovernorEditActive: context.governorState.editActive,
                        resourceGovernorMemoryPressureStage: context.governorState.memoryPressureStage
                    )
                )
            )
        }
    }
}

nonisolated struct WhisperRecognitionTranscriptionOutput: Equatable, Sendable {
    let sourceLabel: String
    let draftPackets: [RecognitionDraftSubtitlePacket]
    let resolvedLocaleIdentifier: String
    let realTimeFactor: Double?

    func finalizedSegments(
        timing: SubtitleTimingRefinementContext? = nil,
        usesLoRA: Bool = false,
        usesDL: Bool = false
    ) -> [SubtitleSegment] {
        var controller = WhisperRecognitionDraftTimelineController()
        let learnedPolicy = LearnedSubtitlePolicyResolution.resolve(
            languageTag: resolvedLocaleIdentifier,
            requestedLoRA: usesLoRA,
            requestedDL: usesDL
        )
        let resolvedTiming = timing ?? SubtitleTimingRefinementContext(
            policy: SubtitleTimingPolicyGate.production,
            languageTag: resolvedLocaleIdentifier,
            dlTimingProfile: learnedPolicy.dlTimingProfile
        )
        for packet in WhisperSubtitlePackagingPolicy.sanitizedDrafts(
            from: draftPackets,
            profile: learnedPolicy.packagingProfile,
            extendsForReadability: false,
            timing: resolvedTiming
        ) {
            _ = controller.applyDraftPacket(packet)
        }
        return controller.finalizedSegments(sourceLabel: sourceLabel)
    }
}

nonisolated enum WhisperKitRecognitionRuntimeError: Error, Equatable, Sendable {
    case unsupportedModel
    case unsupportedRuntimeVariant(String)
    case artifactManifestMissing(String)
    case artifactIntegrityMismatch(
        runtimeVariant: String,
        expectedChecksum: String,
        actualChecksum: String,
        expectedByteCount: Int,
        actualByteCount: Int
    )
}
