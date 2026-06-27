import Foundation
@preconcurrency import WhisperKit

actor WhisperKitRecognitionRuntime {
    private let store: WhisperRecognitionModelStore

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
        guard let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID) else {
            throw WhisperKitRecognitionRuntimeError.unsupportedModel
        }
        guard descriptor.isRuntimeDownloadSupported else {
            throw WhisperKitRecognitionRuntimeError.unsupportedRuntimeVariant(descriptor.runtimeVariant)
        }
        await store.markDownloading(descriptor.id)
        let modelFolder = try await WhisperKit.download(
            variant: descriptor.runtimeVariant,
            downloadBase: downloadBase,
            useBackgroundSession: false,
            from: descriptor.modelRepository
        )
        let checksum = try WhisperRecognitionModelChecksum.digest(for: modelFolder)
        await store.markInstalled(
            descriptor.id,
            localURL: modelFolder,
            checksum: checksum
        )
        return await store.record(for: descriptor.id)
    }

    func deleteSmallModelRecord() async {
        await store.delete(.smallMultilingual)
    }

    func deleteSmallModelArtifact(_ record: WhisperRecognitionModelRecord) async throws {
        if let localURL = record.localURL,
           FileManager.default.fileExists(atPath: localURL.path) {
            try FileManager.default.removeItem(at: localURL)
        }
        await store.delete(.smallMultilingual)
    }

    func loadSmallModel(from modelFolder: URL) async throws -> WhisperKit {
        try await makeWhisperKit(modelFolder: modelFolder)
    }

    func transcribeSmallModelAudio(
        audioURL: URL,
        modelFolder: URL,
        localeIdentifier: String,
        sourceLabel: String = "WhisperKit Small",
        performanceProfile: WhisperRecognitionPerformanceProfile = .balancedFirstProof
    ) async throws -> WhisperRecognitionTranscriptionOutput {
        let whisperKit = try await makeWhisperKit(modelFolder: modelFolder)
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
        sourceLabel _: String = "WhisperKit Small Progressive",
        performanceProfile: WhisperRecognitionPerformanceProfile = .balancedFirstProof,
        windowStrategy: WhisperRecognitionWindowStrategyID = .defaultStrategy
    ) -> AsyncThrowingStream<WhisperRecognitionProgressiveSnapshotPacket, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let whisperKit = try await self.makeWhisperKit(modelFolder: modelFolder)
                    let jobID = UUID()
                    let plan = WhisperRecognitionProgressivePlanner.plan(
                        jobID: jobID,
                        duration: duration,
                        windowDuration: windowDuration,
                        performanceProfile: performanceProfile,
                        windowStrategy: windowStrategy
                    )
                    var coordinator = WhisperRecognitionProgressiveDraftCoordinator()
                    var progressController = WhisperRecognitionProgressController()
                    let extractor = WhisperRecognitionMediaAudioExtractor()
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

                    for window in plan.windows {
                        try Task.checkCancellation()
                        _ = coordinator.startWindow(window, jobID: jobID)
                        let audioResult = try await extractor.extractAudio(
                            request: WhisperRecognitionAudioExtractionRequest(
                                sourceMediaURL: mediaURL,
                                outputDirectory: scratchDirectory,
                                maximumDuration: window.timeRange.duration,
                                startTime: window.timeRange.start
                            )
                        )
                        defer {
                            removeTemporaryRecognitionAudio(audioResult)
                        }
                        let results = await whisperKit.transcribeWithResults(
                            audioPaths: [audioResult.audioURL.path],
                            decodeOptions: options
                        )
                        try Task.checkCancellation()
                        let transcriptionResults = try results.flatMap { try $0.get() }
                        let packets = makeDraftPackets(
                            from: transcriptionResults,
                            sourceLabel: "",
                            jobID: jobID,
                            windowID: window.id,
                            timeOffset: window.timeRange.start,
                            isStable: false
                        )
                        for packet in WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: packets) {
                            _ = coordinator.applyDraftPacket(packet)
                        }
                        let snapshot = coordinator.completeWindow(window, jobID: jobID)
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
                            plannedWindowCount: plan.windows.count,
                            effectiveWindowDuration: plan.effectiveWindowDuration,
                            audioPreprocessingMetrics: audioResult.preprocessingMetrics
                        ))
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

    private func makeWhisperKit(modelFolder: URL) async throws -> WhisperKit {
        let config = WhisperKitConfig(
            modelFolder: modelFolder.path,
            computeOptions: ModelComputeOptions(),
            verbose: false,
            logLevel: .error,
            prewarm: false,
            load: true,
            download: false,
            useBackgroundDownloadSession: false
        )
        return try await WhisperKit(config)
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
                    isStable: isStable,
                    sequence: offset + 1
                )
            }
    }
}

nonisolated struct WhisperRecognitionTranscriptionOutput: Equatable, Sendable {
    let sourceLabel: String
    let draftPackets: [RecognitionDraftSubtitlePacket]
    let realTimeFactor: Double?

    func finalizedSegments() -> [SubtitleSegment] {
        var controller = WhisperRecognitionDraftTimelineController()
        for packet in WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: draftPackets) {
            _ = controller.applyDraftPacket(packet)
        }
        return controller.finalizedSegments(sourceLabel: sourceLabel)
    }
}

nonisolated enum WhisperKitRecognitionRuntimeError: Error, Equatable, Sendable {
    case unsupportedModel
    case unsupportedRuntimeVariant(String)
}
