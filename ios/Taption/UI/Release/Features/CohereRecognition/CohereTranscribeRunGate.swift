import Foundation

/// One Auto Caption run that will use the Cohere engine (CTR1208A03). It is
/// valid for the combined run it was bound to and for nothing else.
struct CohereTranscribeArmedRun {
    let id = UUID()
    let modelID: CohereTranscribeModelID
    /// STTUNI1213: armed by the tab's own start, which has no combined run to
    /// wait for; the fallback waits for the failed request to end instead.
    var isTabOnlyStart = false
    /// Starts the same combined run again; used for the default-engine fallback.
    let restart: @MainActor () -> Void
}

/// Owner of the Cohere engine's run-time state: the user's choice, whether
/// the chosen checkpoint can start on this device right now, and the single
/// armed run. The default engine is what runs whenever anything here is
/// missing.
@MainActor
final class CohereTranscribeRunGate {
    typealias DecoderLoader = @Sendable (
        _ modelID: CohereTranscribeModelID,
        _ verifiedDirectory: URL
    ) async throws -> any CohereTranscribeWindowDecoding
    typealias AvailabilityProvider = @Sendable (CohereTranscribeModelID) -> CohereTranscribeDeviceAvailability

    typealias InstallStateProvider = @Sendable (CohereTranscribeModelID) -> WhisperRecognitionModelInstallState
    /// The installed directory, only when every pinned file's digest matches.
    typealias VerifiedDirectoryProvider = @Sendable (CohereTranscribeModelID) -> URL?

    let selection: CohereTranscribeSelectionStore
    private let availability: AvailabilityProvider
    private let installState: InstallStateProvider
    private let verifiedDirectory: VerifiedDirectoryProvider
    private let loadDecoder: DecoderLoader

    private var armedRun: CohereTranscribeArmedRun?
    private var armedGeneration: UUID?
    private var skipsNextArm = false
    private var completionNotice: String?

    init(
        selection: CohereTranscribeSelectionStore = CohereTranscribeSelectionStore(),
        availability: @escaping AvailabilityProvider = { CohereTranscribeDevicePolicy.currentAvailability(for: $0) },
        installState: @escaping InstallStateProvider = { CohereTranscribeModelInstaller.installState(for: $0) },
        verifiedDirectory: @escaping VerifiedDirectoryProvider = {
            CohereTranscribeModelInstaller.verifiedArtifactDirectory(for: $0)
        },
        loadDecoder: @escaping DecoderLoader = CohereTranscribeRunGate.fluidAudioDecoderLoader
    ) {
        self.selection = selection
        self.availability = availability
        self.installState = installState
        self.verifiedDirectory = verifiedDirectory
        self.loadDecoder = loadDecoder
    }

    nonisolated static let fluidAudioDecoderLoader: DecoderLoader = { modelID, directory in
        try await FluidAudioCohereWindowDecoder.load(modelID: modelID, verifiedDirectory: directory)
    }

    func readiness(for modelID: CohereTranscribeModelID) -> CohereTranscribeReadiness {
        guard let descriptor = CohereTranscribeEngineCatalog.descriptor(for: modelID) else {
            return .unavailable(.artifactsNotPinned)
        }
        return CohereTranscribeStartPolicy.readiness(
            for: descriptor,
            availability: availability(modelID),
            installState: installState(modelID)
        )
    }

    /// The chosen checkpoint, only when it can start now.
    func startableModelID() -> CohereTranscribeModelID? {
        guard let modelID = selection.selectedModelID, readiness(for: modelID).canStart else {
            return nil
        }
        return modelID
    }

    /// Called as a combined run starts. Arms the run when the user's chosen
    /// checkpoint can start; otherwise leaves the default engine in place.
    func arm(restart: @escaping @MainActor () -> Void) {
        arm(pickedModelID: selection.selectedModelID, restart: restart)
    }

    /// STTUNI1213 (owner 2026-12-13): the checkpoint comes from the Auto
    /// Caption list's STT1 pick. `nil` (STT1 is not a Cohere model) leaves the
    /// default engine in place, as does a pick that cannot start right now.
    func arm(
        pickedModelID: CohereTranscribeModelID?,
        isTabOnlyStart: Bool = false,
        restart: @escaping @MainActor () -> Void
    ) {
        completionNotice = nil
        if skipsNextArm {
            skipsNextArm = false
            disarm()
            return
        }
        guard let modelID = pickedModelID, readiness(for: modelID).canStart else {
            disarm()
            return
        }
        armedRun = CohereTranscribeArmedRun(
            modelID: modelID,
            isTabOnlyStart: isTabOnlyStart,
            restart: restart
        )
        armedGeneration = nil
    }

    /// Binds the armed run to the combined run that was just started.
    func bindArmedRun(toGeneration generation: UUID?) {
        guard armedRun != nil, let generation else { disarm(); return }
        armedGeneration = generation
    }

    func disarm() {
        armedRun = nil
        armedGeneration = nil
    }

    /// A line the finished run still has to show (sections that stopped early).
    func setCompletionNotice(_ notice: String) { completionNotice = notice }

    func takeCompletionNotice() -> String? {
        defer { completionNotice = nil }
        return completionNotice
    }

    /// The next combined run uses the default engine: set for the fallback
    /// that follows a failed Cohere run.
    func skipNextRun() {
        skipsNextArm = true
        disarm()
    }

    /// Whether the combined run with this generation will use Cohere. Does
    /// not consume the armed run.
    func hasArmedRun(forGeneration generation: UUID?) -> Bool {
        guard armedRun != nil, let armedGeneration else { return false }
        return armedGeneration == generation
    }

    /// Returns the armed run only inside the combined run it was armed for,
    /// and clears it either way.
    func consumeArmedRun(currentGeneration: UUID?) -> CohereTranscribeArmedRun? {
        defer { disarm() }
        guard let armedRun, let armedGeneration, armedGeneration == currentGeneration else { return nil }
        return armedRun
    }

    /// Verifies the installed files, loads the model and decodes the speech
    /// sections. The model is released when this returns.
    func transcribe(
        run: CohereTranscribeArmedRun,
        extractedAudioURL: URL,
        speechRanges: [RecognitionTimeRange],
        speechSectionsAreKnown: Bool,
        pinnedLocaleIdentifier: String?,
        resolvedLocaleIdentifier: String,
        mediaDurationSeconds: TimeInterval,
        cutBoundaryTimes: [TimeInterval] = [],
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> (output: AppleSpeechTranscriberRecognitionOutput, diagnostics: CohereTranscribeRunDiagnostics) {
        guard availability(run.modelID).isAvailable else {
            throw CohereTranscribeRecognitionError.deviceNotSupported
        }
        guard speechSectionsAreKnown else {
            throw CohereTranscribeRecognitionError.speechSectionsUnavailable
        }
        let started = ProcessInfo.processInfo.systemUptime
        let modelID = run.modelID
        let installState = self.installState
        let verifiedDirectory = self.verifiedDirectory
        let loadDecoder = self.loadDecoder
        let languageCode = CohereTranscribeRecognitionRuntime.languageCode(
            forLocaleIdentifier: pinnedLocaleIdentifier
        )
        let work = Task.detached(priority: .userInitiated) {
            guard installState(modelID) == .installed else {
                throw CohereTranscribeRecognitionError.modelNotInstalled
            }
            guard let directory = verifiedDirectory(modelID) else {
                throw CohereTranscribeRecognitionError.modelVerificationFailed
            }
            try Task.checkCancellation()
            let reader = try CohereTranscribeFileAudioReader(audioURL: extractedAudioURL)
            let decoder = try await loadDecoder(modelID, directory)
            try Task.checkCancellation()
            return try await CohereTranscribeRecognitionRuntime.transcribe(
                audio: reader,
                speechRanges: speechRanges,
                duration: mediaDurationSeconds,
                languageCode: languageCode,
                decoder: decoder,
                cutBoundaryTimes: cutBoundaryTimes,
                onProgress: onProgress
            )
        }
        let result = try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
        return (
            Self.recognitionOutput(
                from: result,
                localeIdentifier: pinnedLocaleIdentifier ?? resolvedLocaleIdentifier,
                mediaDurationSeconds: mediaDurationSeconds,
                elapsed: ProcessInfo.processInfo.systemUptime - started
            ),
            result.diagnostics
        )
    }

    /// Cohere chunks in the shape the chunk-to-subtitle path already takes
    /// for an engine without word timestamps, so timing refinement and
    /// packaging downstream are untouched.
    nonisolated static func recognitionOutput(
        from output: CohereTranscribeRecognitionOutput,
        localeIdentifier: String,
        mediaDurationSeconds: TimeInterval,
        elapsed: TimeInterval
    ) -> AppleSpeechTranscriberRecognitionOutput {
        let chunks = output.chunks.map {
            AppleSpeechTranscriptionChunk(
                startTime: $0.startTime,
                endTime: $0.endTime,
                text: $0.text,
                isFinal: true,
                confidence: nil,
                speaker: nil,
                backend: .cohereTranscribe,
                localeIdentifier: localeIdentifier
            )
        }
        return AppleSpeechTranscriberRecognitionOutput(
            chunks: chunks,
            resolvedLocaleIdentifier: localeIdentifier,
            assetStatusBeforeRecognition: "cohere_installed",
            installedAssetsDuringRecognition: false,
            elapsed: elapsed,
            producedChunkCount: chunks.count,
            analyzedDurationSeconds: mediaDurationSeconds,
            confidenceAttributeRequested: false
        )
    }
}

extension ContentViewModel {
    /// Wraps the Auto Caption menu's start so the chosen Cohere checkpoint is
    /// armed for the run it starts. Runs without an Auto Caption stage, queue
    /// runs and every other caller are never armed.
    func cohereTranscribeArmingStart(
        _ start: @escaping @MainActor () -> Void,
        plansAutoCaption: Bool
    ) -> @MainActor () -> Void {
        guard plansAutoCaption else {
            cohereTranscribeRunGate.disarm()
            return start
        }
        return { [weak self] in
            guard let self else { return }
            self.startCombinedRunArmingCohereTranscribe(start)
        }
    }

    private func startCombinedRunArmingCohereTranscribe(_ start: @escaping @MainActor () -> Void) {
        // STTUNI1213: the STT1 pick names the checkpoint. The earlier stored
        // choice (`CohereTranscribeSelectionStore`) had its own switch in the
        // section this list replaced; with that switch gone it is not read
        // here, so it can never arm a run the user cannot turn off.
        cohereTranscribeRunGate.arm(
            pickedModelID: whisperRecognitionMenuState.stt1ModelID?.cohereModelID,
            restart: { [weak self] in
                self?.startCombinedRunArmingCohereTranscribe(start)
            }
        )
        start()
        cohereTranscribeRunGate.bindArmedRun(toGeneration: combinedAutoCaptionMenuRunGenerationID)
    }

    /// After the failed Cohere run has fully ended, starts the same run again
    /// on the default engine.
    func scheduleCohereTranscribeDefaultEngineFallback(_ run: CohereTranscribeArmedRun, notice: String) {
        Task { @MainActor [weak self] in
            for _ in 0 ..< 100 {
                guard let self else { return }
                if self.combinedAutoCaptionMenuRunTask == nil, !self.autoCaptionMenuRunState.isRunning,
                   !run.isTabOnlyStart || self.whisperRecognitionRequestID == nil { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard let self, self.combinedAutoCaptionMenuRunTask == nil,
                  !self.autoCaptionMenuRunState.isRunning,
                  !run.isTabOnlyStart || self.whisperRecognitionRequestID == nil else { return }
            self.cohereTranscribeRunGate.skipNextRun()
            run.restart()
            self.statusMessage = notice
        }
    }
}
