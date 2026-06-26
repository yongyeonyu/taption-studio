import Foundation
@preconcurrency import WhisperKit

actor WhisperKitRecognitionRuntime {
    private let store: WhisperRecognitionModelStore

    init(store: WhisperRecognitionModelStore = WhisperRecognitionModelStore()) {
        self.store = store
    }

    func downloadSmallModel(downloadBase: URL) async throws -> WhisperRecognitionModelRecord {
        let descriptor = WhisperRecognitionModelCatalog.firstProofModel
        guard descriptor.id == .smallMultilingual else {
            throw WhisperKitRecognitionRuntimeError.unsupportedModel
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
            wordTimestamps: true,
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

    private func makeDraftPackets(
        from results: [TranscriptionResult],
        sourceLabel _: String
    ) -> [RecognitionDraftSubtitlePacket] {
        let jobID = UUID()
        let windowID = UUID()
        return results
            .flatMap(\.segments)
            .enumerated()
            .map { offset, segment in
                RecognitionDraftSubtitlePacket(
                    id: UUID(),
                    jobID: jobID,
                    windowID: windowID,
                    start: TimeInterval(segment.start),
                    end: TimeInterval(segment.end),
                    text: segment.text,
                    isStable: true,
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
}
