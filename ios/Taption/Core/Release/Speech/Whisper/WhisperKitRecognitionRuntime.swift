import Foundation
import CoreML
@preconcurrency import WhisperKit

nonisolated struct WhisperKitRecognitionPreparationResult: Equatable, Sendable {
    let elapsed: TimeInterval
    let cacheHit: Bool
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
    let elapsed: TimeInterval
    let preparedRangeCount: Int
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

    func modelComputeOptions() -> ModelComputeOptions {
        switch self {
        case .continuedAnalysisSafe:
            return ModelComputeOptions(
                melCompute: .cpuAndNeuralEngine,
                audioEncoderCompute: .cpuAndNeuralEngine,
                textDecoderCompute: .cpuAndNeuralEngine
            )
        }
    }
}

actor WhisperKitRecognitionRuntime {
    nonisolated static let modelInstallInfoFilename = "taption-model-install.json"

    private let store: WhisperRecognitionModelStore
    private var cachedModelFolderPath: String?
    private var cachedWhisperKit: WhisperKit?

    nonisolated static let recognitionComputeMode =
        WhisperKitRecognitionComputeMode.continuedAnalysisSafe
    nonisolated static let recognitionComputePolicy = recognitionComputeMode.policy

    init(store: WhisperRecognitionModelStore = WhisperRecognitionModelStore()) {
        self.store = store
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
        guard let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID) else {
            throw WhisperKitRecognitionRuntimeError.unsupportedModel
        }
        guard descriptor.isRuntimeDownloadSupported || allowsUnsupportedRuntimeVariantForProof else {
            throw WhisperKitRecognitionRuntimeError.unsupportedRuntimeVariant(descriptor.runtimeVariant)
        }
        await store.markDownloading(descriptor.id)
        let modelFolder = try await WhisperKit.download(
            variant: descriptor.runtimeVariant,
            downloadBase: downloadBase,
            useBackgroundSession: false,
            from: descriptor.modelRepository
        )
        let cachedInstallInfo = Self.reusableInstallInfo(
            descriptor: descriptor,
            modelFolder: modelFolder
        )
        let checksumSource: String
        let checksum: String
        if let cachedInstallInfo, !descriptor.hasPinnedArtifactManifest {
            checksum = cachedInstallInfo.checksum
            checksumSource = WhisperRecognitionModelChecksumSource.cachedInstallInfo
        } else {
            checksum = try WhisperRecognitionModelChecksum.digest(
                for: modelFolder,
                excludingRelativePaths: [Self.modelInstallInfoFilename]
            )
            checksumSource = WhisperRecognitionModelChecksumSource.artifactDigest
        }
        let installedByteCount = try WhisperRecognitionModelChecksum.byteCount(
            for: modelFolder,
            excludingRelativePaths: [Self.modelInstallInfoFilename]
        )
        if descriptor.gate == .blockedUntilManifestProof {
            guard descriptor.hasPinnedArtifactManifest else {
                throw WhisperKitRecognitionRuntimeError.artifactManifestMissing(descriptor.runtimeVariant)
            }
            guard descriptor.pinnedArtifactMatches(
                checksum: checksum,
                byteCount: installedByteCount
            ) else {
                try? FileManager.default.removeItem(at: modelFolder)
                throw WhisperKitRecognitionRuntimeError.artifactIntegrityMismatch(
                    runtimeVariant: descriptor.runtimeVariant,
                    expectedChecksum: descriptor.checksum ?? "",
                    actualChecksum: checksum,
                    expectedByteCount: descriptor.expectedByteCount ?? 0,
                    actualByteCount: installedByteCount
                )
            }
        }
        let installInfo = Self.modelInstallInfo(
            descriptor: descriptor,
            modelFolder: modelFolder,
            checksum: checksum,
            installedVersion: cachedInstallInfo?.installedVersion,
            installedAtISO8601: cachedInstallInfo?.installedAtISO8601
        )
        Self.writeInstallInfo(installInfo, modelFolder: modelFolder)
        await store.markInstalled(
            descriptor.id,
            localURL: modelFolder,
            checksum: checksum,
            checksumSource: checksumSource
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

    func deleteSmallModelRecord() async {
        cachedModelFolderPath = nil
        cachedWhisperKit = nil
        await store.delete(.smallMultilingual)
    }

    func clearCachedModel(at modelFolder: URL?) {
        guard let modelFolder else {
            cachedModelFolderPath = nil
            cachedWhisperKit = nil
            return
        }
        if cachedModelFolderPath == modelFolder.standardizedFileURL.path {
            cachedModelFolderPath = nil
            cachedWhisperKit = nil
        }
    }

    func releaseCachedModelForMemoryPressure(stage: String) -> Bool {
        let normalizedStage = WhisperRecognitionResourceGovernorState.normalizedMemoryPressureStage(stage)
        guard normalizedStage == "warning" || normalizedStage == "critical" else {
            return false
        }
        guard cachedWhisperKit != nil || cachedModelFolderPath != nil else {
            return false
        }
        cachedModelFolderPath = nil
        cachedWhisperKit = nil
        return true
    }

    func deleteSmallModelArtifact(_ record: WhisperRecognitionModelRecord) async throws {
        if let localURL = record.localURL,
           FileManager.default.fileExists(atPath: localURL.path) {
            try FileManager.default.removeItem(at: localURL)
        }
        clearCachedModel(at: record.localURL)
        await store.delete(.smallMultilingual)
    }

    func loadSmallModel(from modelFolder: URL) async throws -> WhisperKit {
        try await whisperKit(for: modelFolder).kit
    }

    func prepareSmallModel(from modelFolder: URL) async throws -> WhisperKitRecognitionPreparationResult {
        let started = ProcessInfo.processInfo.systemUptime
        let result = try await whisperKit(for: modelFolder)
        return WhisperKitRecognitionPreparationResult(
            elapsed: ProcessInfo.processInfo.systemUptime - started,
            cacheHit: result.cacheHit
        )
    }

    func transcribeSmallModelAudio(
        audioURL: URL,
        modelFolder: URL,
        localeIdentifier: String,
        sourceLabel: String = "WhisperKit Small",
        performanceProfile: WhisperRecognitionPerformanceProfile = .balancedFirstProof
    ) async throws -> WhisperRecognitionTranscriptionOutput {
        let whisperKit = try await whisperKit(for: modelFolder).kit
        let languageCode = localeIdentifier.split(separator: "-").first.map(String.init)
        let options = DecodingOptions(
            task: .transcribe,
            language: languageCode,
            usePrefillPrompt: true,
            skipSpecialTokens: true,
            withoutTimestamps: false,
            wordTimestamps: false,
            concurrentWorkerCount: performanceProfile.transcriptionWorkerCount
        )
        let results = await whisperKit.transcribeWithResults(
            audioPaths: [audioURL.path],
            decodeOptions: options
        )
        let transcriptionResults = try results.flatMap { try $0.get() }
        let packets = makeDraftPackets(
            from: transcriptionResults,
            sourceLabel: sourceLabel
        )
        let timings = transcriptionResults.last?.timings
        return WhisperRecognitionTranscriptionOutput(
            sourceLabel: sourceLabel,
            draftPackets: packets,
            resolvedLocaleIdentifier: localeIdentifier,
            realTimeFactor: timings?.realTimeFactor
        )
    }

    func transcribeSmallModelMediaProgressively(
        mediaURL: URL,
        modelFolder: URL,
        scratchDirectory: URL,
        duration: TimeInterval,
        windowDuration: TimeInterval,
        localeIdentifier: String,
        vocabularyPrompt: String? = nil,
        modelID: WhisperRecognitionModelID = .smallMultilingual,
        sourceLabel _: String = "WhisperKit Small Progressive",
        performanceProfile: WhisperRecognitionPerformanceProfile = .balancedFirstProof,
        windowStrategy: WhisperRecognitionWindowStrategyID = .defaultStrategy,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault,
        vadElapsed: TimeInterval = 0,
        cachedClipAudioResult: WhisperRecognitionAudioExtractionResult? = nil,
        cachedClipAudioElapsed: TimeInterval = 0,
        resourceGovernorStateProvider: (@MainActor @Sendable () -> WhisperRecognitionResourceGovernorState)? = nil
    ) -> AsyncThrowingStream<WhisperRecognitionProgressiveSnapshotPacket, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let whisperKit = try await self.whisperKit(for: modelFolder).kit
                    let vocabularyPromptTokens = Self.vocabularyPromptTokens(
                        from: vocabularyPrompt,
                        tokenizer: whisperKit.tokenizer
                    )
                    let jobID = UUID()
                    let plan = WhisperRecognitionProgressivePlanner.plan(
                        jobID: jobID,
                        duration: duration,
                        windowDuration: windowDuration,
                        performanceProfile: performanceProfile,
                        windowStrategy: windowStrategy,
                        vadSpeechRanges: vadSpeechRanges,
                        vadWindowPolicy: vadWindowPolicy
                    )
                    var coordinator = WhisperRecognitionProgressiveDraftCoordinator()
                    var progressController = WhisperRecognitionProgressController()
                    let extractor = WhisperRecognitionMediaAudioExtractor()
                    let languageCode = localeIdentifier.split(separator: "-").first.map(String.init)
                    let packagingProfile = WhisperSubtitlePackagingProfile.forLanguageTag(localeIdentifier)
                    let clipAudioResult: WhisperRecognitionAudioExtractionResult
                    let clipAudioCacheElapsed: TimeInterval
                    let ownsClipAudioResult: Bool
                    if let cachedClipAudioResult {
                        clipAudioResult = cachedClipAudioResult
                        clipAudioCacheElapsed = max(0, cachedClipAudioElapsed)
                        ownsClipAudioResult = false
                    } else {
                        let clipAudioCacheStartedAt = ProcessInfo.processInfo.systemUptime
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

                    var windowIndex = 0
                    while windowIndex < plan.windows.count {
                        try Task.checkCancellation()
                        let batchGovernorState = await resourceGovernorStateProvider?() ?? .idle
                        let batchGovernorDecision = WhisperRecognitionResourceGovernor.governedProfile(
                            baseProfile: performanceProfile,
                            modelID: modelID,
                            playbackActive: batchGovernorState.playbackActive,
                            editActive: batchGovernorState.editActive,
                            memoryPressureStage: batchGovernorState.memoryPressureStage,
                            prefersMaximumPerformance: batchGovernorState.prefersMaximumPerformance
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
                                    batchAudio.append(WhisperRecognitionProgressiveWindowAudio(
                                        window: window,
                                        windowStartedAt: windowStartedAt,
                                        audioResult: audioResult,
                                        extractionElapsed: ProcessInfo.processInfo.systemUptime - extractionStartedAt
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
                                promptTokens: vocabularyPromptTokens
                            )
                            let transcriptionStartedAt = ProcessInfo.processInfo.systemUptime
                            let results = await whisperKit.transcribeWithResults(
                                audioPaths: batchAudio.map { $0.audioResult.audioURL.path },
                                decodeOptions: options
                            )
                            let batchTranscriptionElapsed = ProcessInfo.processInfo.systemUptime - transcriptionStartedAt
                            try Task.checkCancellation()

                            for (batchIndex, item) in batchAudio.enumerated() {
                                let transcriptionResults = try results[batchIndex].get()
                                let packagingStartedAt = ProcessInfo.processInfo.systemUptime
                                let packets = makeDraftPackets(
                                    from: transcriptionResults,
                                    sourceLabel: "",
                                    jobID: jobID,
                                    windowID: item.window.id,
                                    timeOffset: item.window.timeRange.start,
                                    isStable: false
                                )
                                for packet in WhisperSubtitlePackagingPolicy.sanitizedDrafts(
                                    from: packets,
                                    profile: packagingProfile
                                ) {
                                    _ = coordinator.applyDraftPacket(packet)
                                }
                                let snapshot = coordinator.completeWindow(item.window, jobID: jobID)
                                let packagingElapsed = ProcessInfo.processInfo.systemUptime - packagingStartedAt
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
                                    resolvedLocaleIdentifier: localeIdentifier,
                                    audioPreprocessingMetrics: recognitionAudioPreprocessingMetrics,
                                    runtimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics(
                                        audioExtractionElapsed: item.extractionElapsed,
                                        clipAudioCacheElapsed: clipAudioCacheElapsed,
                                        usesClipAudioCache: true,
                                        vadElapsed: vadElapsed,
                                        transcriptionElapsed: batchTranscriptionElapsed,
                                        packagingElapsed: packagingElapsed,
                                        windowElapsed: ProcessInfo.processInfo.systemUptime - item.windowStartedAt,
                                        batchWindowCount: batchAudio.count,
                                        whisperAudioLoadingElapsed: transcriptionResults.last?.timings.audioLoading,
                                        whisperLogmelElapsed: transcriptionResults.last?.timings.logmels,
                                        whisperEncodingElapsed: transcriptionResults.last?.timings.encoding,
                                        whisperDecodingLoopElapsed: transcriptionResults.last?.timings.decodingLoop,
                                        whisperDecodingWindowingElapsed: transcriptionResults.last?.timings.decodingWindowing,
                                        whisperFullPipelineElapsed: transcriptionResults.last?.timings.fullPipeline,
                                        whisperRealTimeFactor: transcriptionResults.last?.timings.realTimeFactor,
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
                        defer {
                            removeTemporaryRecognitionAudio(audioResult)
                        }
                        let governorState = await resourceGovernorStateProvider?() ?? .idle
                        let governorDecision = WhisperRecognitionResourceGovernor.governedProfile(
                            baseProfile: performanceProfile,
                            modelID: modelID,
                            playbackActive: governorState.playbackActive,
                            editActive: governorState.editActive,
                            memoryPressureStage: governorState.memoryPressureStage,
                            prefersMaximumPerformance: governorState.prefersMaximumPerformance
                        )
                        let options = Self.progressiveDecodingOptions(
                            languageCode: languageCode,
                            workerCount: governorDecision.profile.transcriptionWorkerCount,
                            promptTokens: vocabularyPromptTokens
                        )
                        let transcriptionStartedAt = ProcessInfo.processInfo.systemUptime
                        let results = await whisperKit.transcribeWithResults(
                            audioPaths: [audioResult.audioURL.path],
                            decodeOptions: options
                        )
                        let transcriptionElapsed = ProcessInfo.processInfo.systemUptime - transcriptionStartedAt
                        try Task.checkCancellation()
                        let transcriptionResults = try results.flatMap { try $0.get() }
                        let packagingStartedAt = ProcessInfo.processInfo.systemUptime
                        let packets = makeDraftPackets(
                            from: transcriptionResults,
                            sourceLabel: "",
                            jobID: jobID,
                            windowID: window.id,
                            timeOffset: window.timeRange.start,
                            isStable: false
                        )
                        for packet in WhisperSubtitlePackagingPolicy.sanitizedDrafts(
                            from: packets,
                            profile: packagingProfile
                        ) {
                            _ = coordinator.applyDraftPacket(packet)
                        }
                        let snapshot = coordinator.completeWindow(window, jobID: jobID)
                        let packagingElapsed = ProcessInfo.processInfo.systemUptime - packagingStartedAt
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
                            resolvedLocaleIdentifier: localeIdentifier,
                            audioPreprocessingMetrics: recognitionAudioPreprocessingMetrics,
                            runtimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics(
                                audioExtractionElapsed: extractionElapsed,
                                clipAudioCacheElapsed: clipAudioCacheElapsed,
                                usesClipAudioCache: true,
                                vadElapsed: vadElapsed,
                                transcriptionElapsed: transcriptionElapsed,
                                packagingElapsed: packagingElapsed,
                                windowElapsed: windowElapsed,
                                batchWindowCount: 1,
                                whisperAudioLoadingElapsed: transcriptionResults.last?.timings.audioLoading,
                                whisperLogmelElapsed: transcriptionResults.last?.timings.logmels,
                                whisperEncodingElapsed: transcriptionResults.last?.timings.encoding,
                                whisperDecodingLoopElapsed: transcriptionResults.last?.timings.decodingLoop,
                                whisperDecodingWindowingElapsed: transcriptionResults.last?.timings.decodingWindowing,
                                whisperFullPipelineElapsed: transcriptionResults.last?.timings.fullPipeline,
                                whisperRealTimeFactor: transcriptionResults.last?.timings.realTimeFactor,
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
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    /// Runs STT2 only for the bounded ranges selected after STT1 has finished.
    /// The caller keeps STT1 visible and publishes the assembled result once.
    func transcribeSelectiveSTT2Ranges(
        sourceAudioURL: URL,
        modelFolder: URL,
        scratchDirectory: URL,
        ranges: [WhisperRecognitionSTT2RecheckRange],
        localeIdentifier: String,
        performanceProfile: WhisperRecognitionPerformanceProfile
    ) async throws -> WhisperRecognitionSTT2TranscriptionOutput {
        guard !ranges.isEmpty else {
            return WhisperRecognitionSTT2TranscriptionOutput(
                rows: [],
                elapsed: 0,
                preparedRangeCount: 0
            )
        }
        let started = ProcessInfo.processInfo.systemUptime
        let whisperKit = try await whisperKit(for: modelFolder).kit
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
        let options = Self.progressiveDecodingOptions(
            languageCode: languageCode,
            workerCount: min(2, performanceProfile.transcriptionWorkerCount)
        )
        let results = await whisperKit.transcribeWithResults(
            audioPaths: prepared.map { $0.audioResult.audioURL.path },
            decodeOptions: options
        )
        try Task.checkCancellation()
        var rows: [WhisperRecognitionDraftRow] = []
        for (preparedRange, result) in zip(prepared, results) {
            let transcriptionResults = try result.get()
            let rawPackets = makeDraftPackets(
                from: transcriptionResults,
                sourceLabel: "STT2 Turbo",
                jobID: jobID,
                windowID: preparedRange.windowID,
                timeOffset: preparedRange.range.start,
                isStable: true
            )
            let packaged = WhisperSubtitlePackagingPolicy.sanitizedDrafts(
                from: rawPackets,
                profile: .forLanguageTag(localeIdentifier),
                extendsForReadability: false
            )
            rows.append(contentsOf: packaged.map { packet in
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
            elapsed: max(0, ProcessInfo.processInfo.systemUptime - started),
            preparedRangeCount: prepared.count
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
        promptTokens: [Int]? = nil
    ) -> DecodingOptions {
        DecodingOptions(
            task: .transcribe,
            language: languageCode,
            usePrefillPrompt: true,
            skipSpecialTokens: true,
            withoutTimestamps: false,
            wordTimestamps: false,
            promptTokens: promptTokens,
            concurrentWorkerCount: max(1, workerCount)
        )
    }

    /// R1 — turns the vocabulary-prompt string into `DecodingOptions.promptTokens`.
    /// Special tokens are stripped (WhisperKit prepends `<|startofprev|>` itself
    /// and trims to its own context budget). Returns nil when there is no prompt
    /// or no tokenizer, so decoding options are left untouched.
    private nonisolated static func vocabularyPromptTokens(
        from prompt: String?,
        tokenizer: WhisperTokenizer?
    ) -> [Int]? {
        guard let tokenizer,
              let prompt,
              !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let tokens = tokenizer.encode(text: " " + prompt)
            .filter { $0 < tokenizer.specialTokens.specialTokenBegin }
        return tokens.isEmpty ? nil : tokens
    }

    private func whisperKit(for modelFolder: URL) async throws -> (kit: WhisperKit, cacheHit: Bool) {
        let path = modelFolder.standardizedFileURL.path
        if cachedModelFolderPath == path,
           let cachedWhisperKit {
            return (cachedWhisperKit, true)
        }
        let kit = try await makeWhisperKit(modelFolder: modelFolder)
        cachedModelFolderPath = path
        cachedWhisperKit = kit
        return (kit, false)
    }

    private func makeWhisperKit(modelFolder: URL) async throws -> WhisperKit {
        let config = WhisperKitConfig(
            modelFolder: modelFolder.path,
            computeOptions: Self.recognitionComputeMode.modelComputeOptions(),
            verbose: false,
            logLevel: .error,
            prewarm: false,
            load: true,
            download: false,
            useBackgroundDownloadSession: false
        )
        return try await WhisperKit(config)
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

    private func makeDraftPackets(
        from results: [TranscriptionResult],
        sourceLabel _: String,
        jobID: UUID = UUID(),
        windowID: UUID = UUID(),
        timeOffset: TimeInterval = 0,
        isStable: Bool = true
    ) -> [RecognitionDraftSubtitlePacket] {
        return results
            .flatMap(\.segments)
            .enumerated()
            .map { offset, segment in
                RecognitionDraftSubtitlePacket(
                    id: UUID(),
                    jobID: jobID,
                    windowID: windowID,
                    start: timeOffset + TimeInterval(segment.start),
                    end: timeOffset + TimeInterval(segment.end),
                    text: segment.text,
                    confidence: Self.segmentConfidence(
                        averageLogProbability: Double(segment.avgLogprob),
                        noSpeechProbability: Double(segment.noSpeechProb)
                    ),
                    isStable: isStable,
                    sequence: offset + 1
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

nonisolated struct WhisperRecognitionTranscriptionOutput: Equatable, Sendable {
    let sourceLabel: String
    let draftPackets: [RecognitionDraftSubtitlePacket]
    let resolvedLocaleIdentifier: String
    let realTimeFactor: Double?

    func finalizedSegments() -> [SubtitleSegment] {
        var controller = WhisperRecognitionDraftTimelineController()
        for packet in WhisperSubtitlePackagingPolicy.sanitizedDrafts(
            from: draftPackets,
            profile: .forLanguageTag(resolvedLocaleIdentifier)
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
