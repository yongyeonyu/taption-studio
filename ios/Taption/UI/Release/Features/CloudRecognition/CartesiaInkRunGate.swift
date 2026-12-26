import Foundation
import TaptionSpeechRuntimeKit

/// What the send prompt shows before audio leaves the device (FNR1207A01).
nonisolated struct CartesiaInkSendPrompt: Identifiable, Equatable, Sendable {
    let id = UUID()
    let audioDurationSeconds: TimeInterval
    let needsProjectConsent: Bool
    /// ELB1209A01: the provider the audio would go to.
    var provider: CloudSTTProvider = .cartesiaInk

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    /// Whole minutes, at least one, for the prompt text.
    var roundedMinutes: Int {
        max(1, Int((audioDurationSeconds / 60).rounded()))
    }
}

/// One confirmed cloud run. It is valid for the combined run it was bound to
/// and for nothing else.
struct CartesiaInkArmedRun {
    let id = UUID()
    /// ELB1209A01: the provider the user confirmed for this run.
    var provider: CloudSTTProvider = .cartesiaInk
    /// STTUNI1213: confirmed for the tab's own start, which has no combined
    /// run to wait for; the fallback waits for the failed request to end.
    var isTabOnlyStart = false
    /// Starts the same combined run again; used for the on-device fallback.
    let restart: @MainActor () -> Void
}

/// Owner of the opt-in cloud recognition state at run time: the key, the
/// engine choice, project consent, and the single armed run. On-device
/// recognition is what happens whenever anything here is missing.
@MainActor
final class CartesiaInkRunGate {
    /// Cartesia's stores, as before ELB1209A01.
    let selection: CartesiaInkSelectionStore
    let credentials: any CartesiaInkCredentialStoring
    private let runtime: CartesiaInkRecognitionRuntime
    /// ELB1209A01: every provider's choice and key, Cartesia included.
    let selections: [CloudSTTProvider: CartesiaInkSelectionStore]
    let credentialStores: [CloudSTTProvider: any CartesiaInkCredentialStoring]
    private let elevenLabsRuntime: ElevenLabsScribeRecognitionRuntime

    private var armedRun: CartesiaInkArmedRun?
    private var armedGeneration: UUID?
    private(set) var pendingStart: (@MainActor () -> Void)?
    private(set) var pendingProjectID: UUID?
    /// STTUNI1213: the held start is the tab's own start, not a combined run.
    private(set) var pendingStartIsTabOnly = false
    /// CARTPR1223: false for direct video sessions without a `.finalier` package,
    /// so session confirmations never persist ephemeral IDs to `projectConsent.v1`.
    private(set) var pendingPersistsProjectConsent = false
    /// STTUNI1213: whether the provider accepted the key.
    let connections: CloudSTTConnectionStore

    init(
        selection: CartesiaInkSelectionStore = CartesiaInkSelectionStore(),
        credentials: any CartesiaInkCredentialStoring = CartesiaInkKeychainCredentialStore(),
        runtime: CartesiaInkRecognitionRuntime = CartesiaInkRecognitionRuntime(),
        elevenLabsSelection: CartesiaInkSelectionStore = CartesiaInkSelectionStore(provider: .elevenLabsScribe),
        elevenLabsCredentials: any CartesiaInkCredentialStoring =
            CartesiaInkKeychainCredentialStore(provider: .elevenLabsScribe),
        elevenLabsRuntime: ElevenLabsScribeRecognitionRuntime = ElevenLabsScribeRecognitionRuntime(),
        connections: CloudSTTConnectionStore = CloudSTTConnectionStore()
    ) {
        self.connections = connections
        self.selection = selection
        self.credentials = credentials
        self.runtime = runtime
        self.selections = [.cartesiaInk: selection, .elevenLabsScribe: elevenLabsSelection]
        self.credentialStores = [.cartesiaInk: credentials, .elevenLabsScribe: elevenLabsCredentials]
        self.elevenLabsRuntime = elevenLabsRuntime
    }

    /// The provider the user chose, if any.
    var selectedProvider: CloudSTTProvider? {
        CloudSTTProviderSelection.selectedProvider(stores: selections)
    }

    func route(projectID: UUID?, sendConfirmed: Bool) -> CartesiaInkRoutePolicy.Route {
        route(projectID: projectID, sendConfirmed: sendConfirmed, provider: selectedProvider)
    }

    /// STTUNI1213: the route for one named provider. The Auto Caption list's
    /// STT1 pick names it when STT1 is a cloud model; otherwise it is the
    /// provider chosen in Settings. `nil` runs on the device.
    func route(
        projectID: UUID?,
        sendConfirmed: Bool,
        provider: CloudSTTProvider?
    ) -> CartesiaInkRoutePolicy.Route {
        // The key is read only once a provider is selected, so an install that
        // never chose one does not touch the Keychain.
        guard let provider,
              let store = selections[provider],
              let keys = credentialStores[provider] else {
            return .onDevice(.notSelected)
        }
        return CartesiaInkRoutePolicy.route(
            isSelected: true,
            hasKey: keys.hasKey,
            projectID: projectID,
            hasProjectConsent: projectID.map(store.isConsentGranted(projectID:)) ?? false,
            sendConfirmed: sendConfirmed
        )
    }

    func holdStart(
        _ start: @escaping @MainActor () -> Void,
        projectID: UUID,
        isTabOnlyStart: Bool = false,
        persistsProjectConsent: Bool = true
    ) {
        pendingStart = start
        pendingProjectID = projectID
        pendingStartIsTabOnly = isTabOnlyStart
        pendingPersistsProjectConsent = persistsProjectConsent
    }

    func takePendingStart() -> (start: (@MainActor () -> Void)?, projectID: UUID?) {
        defer {
            pendingStart = nil
            pendingProjectID = nil
            pendingStartIsTabOnly = false
            pendingPersistsProjectConsent = false
        }
        return (pendingStart, pendingProjectID)
    }

    func arm(_ run: CartesiaInkArmedRun) {
        armedRun = run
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

    /// Returns the armed run only inside the combined run it was confirmed
    /// for, and clears it either way: no later run can inherit a confirmation.
    func consumeArmedRun(currentGeneration: UUID?) -> CartesiaInkArmedRun? {
        defer { disarm() }
        guard let armedRun, let armedGeneration, armedGeneration == currentGeneration else { return nil }
        return armedRun
    }

    /// Repackages the extracted audio as WAV and sends it. The key is read
    /// here, used for this request and not kept.
    func transcribe(
        extractedAudioURL: URL,
        wavURL: URL,
        localeIdentifier: String,
        mediaDurationSeconds: TimeInterval,
        provider: CloudSTTProvider = .cartesiaInk,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        cutBoundaryTimes: [TimeInterval] = [],
        onProgress: CloudSTTProgressHandler? = nil
    ) async throws -> AppleSpeechTranscriberRecognitionOutput {
        let started = ProcessInfo.processInfo.systemUptime
        let key = credentialStores[provider]?.readKey()
        guard key != nil else {
            // STTUNI1213: without a key the engine is not connected.
            connections.setVerified(false, provider: provider)
            throw CartesiaInkRecognitionError.missingKey
        }
        let segments = LongFormSTTSegmentPlanner.segments(
            duration: mediaDurationSeconds,
            vadSpeechRanges: vadSpeechRanges,
            cutBoundaryTimes: cutBoundaryTimes,
            maximumSegmentDuration: 300,
            minimumSegmentDuration: 30.0
        )
        let output: CartesiaInkRecognitionOutput
        do {
            if segments.count <= 1 {
                onProgress?(CloudSTTProgressUpdate(
                    phase: .preparingWAV,
                    fraction: CloudSTTProgressCurve.wavStart
                ))
                try await Task.detached(priority: .userInitiated) {
                    try CartesiaInkAudioPackager.writeWAV(
                        from: extractedAudioURL,
                        to: wavURL,
                        onProgress: { ratio in
                            onProgress?(CloudSTTProgressUpdate(
                                phase: .preparingWAV,
                                fraction: CloudSTTProgressCurve.wavFraction(ratio)
                            ))
                        }
                    )
                }.value
                switch provider {
                case .cartesiaInk:
                    output = try await runtime.transcribe(
                        audioURL: wavURL,
                        localeIdentifier: localeIdentifier,
                        apiKey: key,
                        onProgress: onProgress
                    )
                case .elevenLabsScribe:
                    output = try await elevenLabsRuntime.transcribe(
                        audioURL: wavURL,
                        localeIdentifier: localeIdentifier,
                        apiKey: key,
                        onProgress: onProgress
                    )
                }
            } else {
                let sliceDir = wavURL.deletingLastPathComponent()
                    .appendingPathComponent("cloud-slices-\(UUID().uuidString)", isDirectory: true)
                try? FileManager.default.createDirectory(at: sliceDir, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: sliceDir) }
                let extractor = WhisperRecognitionMediaAudioExtractor()
                var mergedChunks: [CartesiaInkChunk] = []
                var mergedWords: [CartesiaInkWord] = []
                var resolvedLanguage: String?
                let segmentCount = Double(segments.count)
                for (index, segment) in segments.enumerated() {
                    try Task.checkCancellation()
                    let segBase = Double(index) / segmentCount
                    let segSpan = 1.0 / segmentCount
                    let segProgress: CloudSTTProgressHandler? = onProgress.map { handler in
                        { update in
                            handler(CloudSTTProgressUpdate(
                                phase: update.phase,
                                fraction: segBase + segSpan * update.fraction,
                                bytesSent: update.bytesSent,
                                totalBytes: update.totalBytes,
                                elapsedSeconds: update.elapsedSeconds
                            ))
                        }
                    }
                    let slice = try await extractor.extractAudio(
                        request: WhisperRecognitionAudioExtractionRequest(
                            sourceMediaURL: extractedAudioURL,
                            outputDirectory: sliceDir,
                            maximumDuration: segment.duration,
                            startTime: segment.start,
                            preprocessingMode: .filterOff
                        )
                    )
                    let segWAV = sliceDir.appendingPathComponent("seg-\(index).\(provider.temporaryAudioExtension)")
                    defer {
                        for url in slice.temporaryAudioURLs {
                            try? FileManager.default.removeItem(at: url)
                        }
                        try? FileManager.default.removeItem(at: segWAV)
                    }
                    try await Task.detached(priority: .userInitiated) {
                        try CartesiaInkAudioPackager.writeWAV(
                            from: slice.audioURL,
                            to: segWAV,
                            onProgress: { ratio in
                                segProgress?(CloudSTTProgressUpdate(
                                    phase: .preparingWAV,
                                    fraction: CloudSTTProgressCurve.wavFraction(ratio)
                                ))
                            }
                        )
                    }.value
                    let segOutput: CartesiaInkRecognitionOutput
                    switch provider {
                    case .cartesiaInk:
                        segOutput = try await runtime.transcribe(
                            audioURL: segWAV,
                            localeIdentifier: localeIdentifier,
                            apiKey: key,
                            onProgress: segProgress
                        )
                    case .elevenLabsScribe:
                        segOutput = try await elevenLabsRuntime.transcribe(
                            audioURL: segWAV,
                            localeIdentifier: localeIdentifier,
                            apiKey: key,
                            onProgress: segProgress
                        )
                    }
                    if resolvedLanguage == nil { resolvedLanguage = segOutput.languageCode }
                    let offset = slice.sourceStartTime
                    mergedChunks.append(contentsOf: segOutput.chunks.compactMap { chunk in
                        let start = min(max(segment.start, offset + chunk.startTime), segment.end)
                        let end = min(max(start, offset + chunk.endTime), segment.end)
                        guard end > start else { return nil }
                        return CartesiaInkChunk(startTime: start, endTime: end, text: chunk.text)
                    })
                    mergedWords.append(contentsOf: segOutput.words.compactMap { word in
                        let start = min(max(segment.start, offset + word.start), segment.end)
                        let end = min(max(start, offset + word.end), segment.end)
                        guard end >= start else { return nil }
                        return CartesiaInkWord(word: word.word, start: start, end: end)
                    })
                }
                output = CartesiaInkRecognitionOutput(
                    chunks: mergedChunks,
                    wordCount: mergedWords.count,
                    languageCode: resolvedLanguage,
                    reportedDuration: mediaDurationSeconds,
                    words: mergedWords
                )
            }
        } catch CartesiaInkRecognitionError.unauthorized {
            // The provider refused the key: the Auto Caption list shows the
            // engine locked again until the connection is checked in Settings.
            connections.setVerified(false, provider: provider)
            throw CartesiaInkRecognitionError.unauthorized
        }
        // A send the provider accepted is the strongest connection check.
        connections.setVerified(true, provider: provider)
        return Self.recognitionOutput(
            from: output,
            requestedLocaleIdentifier: localeIdentifier,
            mediaDurationSeconds: mediaDurationSeconds,
            elapsed: ProcessInfo.processInfo.systemUptime - started,
            backend: provider.backend
        )
    }

    /// Cloud chunks in the shape the chunk-to-subtitle path already takes, so
    /// timing refinement and packaging downstream are untouched.
    nonisolated static func recognitionOutput(
        from output: CartesiaInkRecognitionOutput,
        requestedLocaleIdentifier: String,
        mediaDurationSeconds: TimeInterval,
        elapsed: TimeInterval,
        backend: AppleSpeechAutoCaptionBackend = .cartesiaInk
    ) -> AppleSpeechTranscriberRecognitionOutput {
        let locale = output.languageCode ?? requestedLocaleIdentifier
        let chunks = output.chunks.map {
            AppleSpeechTranscriptionChunk(
                startTime: $0.startTime,
                endTime: $0.endTime,
                text: $0.text,
                isFinal: true,
                confidence: nil,
                speaker: nil,
                backend: backend,
                localeIdentifier: locale
            )
        }
        let wordTimings = output.words.compactMap { word -> SubtitleWordTiming? in
            guard word.start.isFinite, word.end.isFinite, word.end >= word.start else { return nil }
            let text = word.word.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return SubtitleWordTiming(
                text: " " + text,
                start: word.start,
                end: word.end,
                probability: 1.0
            )
        }
        return AppleSpeechTranscriberRecognitionOutput(
            chunks: chunks,
            resolvedLocaleIdentifier: locale,
            assetStatusBeforeRecognition: "cloud",
            installedAssetsDuringRecognition: false,
            elapsed: elapsed,
            producedChunkCount: chunks.count,
            analyzedDurationSeconds: output.reportedDuration ?? mediaDurationSeconds,
            confidenceAttributeRequested: false,
            wordTimings: wordTimings
        )
    }
}

extension ContentViewModel {
    /// CARTPR1223: persistent project ID for `.finalier` packages, or an
    /// ephemeral session ID (`metadataRequestID`) when a video is opened directly
    /// so the user still gets the send prompt instead of a silent on-device fallback.
    var autoCaptionCloudConsentScope: (id: UUID, persistsConsent: Bool)? {
        if let projectURL = loadedAISSProjectURL {
            return (FinalierProjectPaths.projectID(for: projectURL), true)
        }
        if selectedVideoURL != nil || currentWhisperMenuRecognitionSource() != nil {
            return (metadataRequestID, false)
        }
        return nil
    }

    private func recordCloudRouteSkipped(
        provider: CloudSTTProvider,
        reason: String
    ) {
        logAutomation("cartesia_ink_route_skipped", fields: [
            "provider": .string(provider.rawValue),
            "reason": .string(reason),
            "has_persistent_project": .bool(loadedAISSProjectURL != nil),
            "status": .string("on_device")
        ])
        if reason == CartesiaInkRoutePolicy.OnDeviceReason.keyRequired.rawValue {
            statusMessage = provider.copy.fallbackMissingKey
        }
    }

    /// The one entry the Auto Caption menu uses to start a combined run. When
    /// the user chose the cloud engine and has a key, it asks first; in every
    /// other case it starts the run exactly as before.
    func startCombinedAutoCaptionRunThroughCloudGate(start: @escaping @MainActor () -> Void) {
        let plansAutoCaption = AutoCaptionMenuRunStage.plan(
            for: editorInterfaceSettings,
            translationEnabled: subtitleTranslationState.isEnabled
        ).contains(.autoCaption)
        // CTR1208A03: every path below starts the run through this wrapper,
        // so the user's optional on-device engine is armed for it.
        let start = cohereTranscribeArmingStart(start, plansAutoCaption: plansAutoCaption)
        // STTUNI1213: a cloud model in STT1 names the provider for this run;
        // with Apple Speech or a Whisper model in STT1 the Settings choice
        // does, as before. The send prompt and project consent are unchanged.
        let provider = autoCaptionCloudProviderForRun
        guard plansAutoCaption, let provider else {
            cartesiaInkRunGate.disarm()
            start()
            return
        }
        guard let scope = autoCaptionCloudConsentScope else {
            recordCloudRouteSkipped(provider: provider, reason: CartesiaInkRoutePolicy.OnDeviceReason.noProject.rawValue)
            cartesiaInkRunGate.disarm()
            start()
            return
        }
        let decision = cartesiaInkRunGate.route(
            projectID: scope.id, sendConfirmed: false, provider: provider
        )
        guard case let .askBeforeSending(needsConsent) = decision else {
            if case let .onDevice(reason) = decision {
                recordCloudRouteSkipped(provider: provider, reason: reason.rawValue)
            }
            cartesiaInkRunGate.disarm()
            start()
            return
        }
        cartesiaInkRunGate.holdStart(
            start,
            projectID: scope.id,
            persistsProjectConsent: scope.persistsConsent
        )
        cartesiaInkSendPrompt = CartesiaInkSendPrompt(
            audioDurationSeconds: max(0, videoState.duration),
            needsProjectConsent: needsConsent,
            provider: provider
        )
    }

    /// The user-key cloud provider a run started now would use, if any.
    var autoCaptionCloudProviderForRun: CloudSTTProvider? {
        switch SpeechRecognitionSTT1EngineRoute.route(
            forSTT1: whisperRecognitionMenuState.stt1ModelID
        ) {
        case let .userKeyCloud(provider):
            return provider
        case .settingsDecide:
            return cartesiaInkRunGate.selectedProvider
        case .cohere, .deepgramRelay:
            return nil
        }
    }

    /// STTUNI1213: the Auto Caption tab's own start (this function only).
    /// With Apple Speech, a Whisper model or Deepgram in STT1 it starts
    /// exactly as before. With a Cohere checkpoint or a user-key cloud engine
    /// in STT1 the pick decides the engine, so the run is armed for it the way
    /// the combined start arms one: same readiness check, same send prompt and
    /// project consent, same fallback.
    ///
    /// - Parameter begin: starts the selected engine's recognition; the
    ///   caller in `ContentViewModel+STTEngineRouting.swift` supplies it.
    func startTabOnlyAutoCaptionRecognition(
        begin: @escaping @MainActor () -> Void
    ) {
        tabOnlySTTEngineRunGenerationID = nil
        switch SpeechRecognitionSTT1EngineRoute.route(
            forSTT1: whisperRecognitionMenuState.stt1ModelID
        ) {
        case .settingsDecide, .deepgramRelay:
            begin()
        case let .cohere(modelID):
            cartesiaInkRunGate.disarm()
            // The fallback after a failed Cohere run comes back through this
            // function, so the gate's skip-once is consumed by `arm` and the
            // restarted run uses the on-device model.
            cohereTranscribeRunGate.arm(
                pickedModelID: modelID,
                isTabOnlyStart: true,
                restart: { [weak self] in
                    self?.startTabOnlyAutoCaptionRecognition(begin: begin)
                }
            )
            let generation = UUID()
            tabOnlySTTEngineRunGenerationID = generation
            cohereTranscribeRunGate.bindArmedRun(toGeneration: generation)
            begin()
        case let .userKeyCloud(provider):
            cohereTranscribeRunGate.disarm()
            guard let scope = autoCaptionCloudConsentScope else {
                recordCloudRouteSkipped(provider: provider, reason: CartesiaInkRoutePolicy.OnDeviceReason.noProject.rawValue)
                cartesiaInkRunGate.disarm()
                begin()
                return
            }
            let decision = cartesiaInkRunGate.route(
                projectID: scope.id, sendConfirmed: false, provider: provider
            )
            guard case let .askBeforeSending(needsConsent) = decision else {
                if case let .onDevice(reason) = decision {
                    recordCloudRouteSkipped(provider: provider, reason: reason.rawValue)
                }
                cartesiaInkRunGate.disarm()
                begin()
                return
            }
            cartesiaInkRunGate.holdStart(
                begin,
                projectID: scope.id,
                isTabOnlyStart: true,
                persistsProjectConsent: scope.persistsConsent
            )
            cartesiaInkSendPrompt = CartesiaInkSendPrompt(
                audioDurationSeconds: max(0, videoState.duration),
                needsProjectConsent: needsConsent,
                provider: provider
            )
        }
    }

    /// The run the engine gates bind to: the combined run's generation, or
    /// the token of a tab-only start.
    var sttEngineGateGenerationID: UUID? {
        combinedAutoCaptionMenuRunGenerationID ?? tabOnlySTTEngineRunGenerationID
    }

    /// "Send": records the project's consent and starts the run with the
    /// cloud engine armed for it.
    func confirmCartesiaInkSend() {
        let promptedProvider = cartesiaInkSendPrompt?.provider
        cartesiaInkSendPrompt = nil
        let isTabOnlyStart = cartesiaInkRunGate.pendingStartIsTabOnly
        let persistsConsent = cartesiaInkRunGate.pendingPersistsProjectConsent
        let pending = cartesiaInkRunGate.takePendingStart()
        guard let start = pending.start, let projectID = pending.projectID else { return }
        // The consent and the armed run belong to the provider the prompt
        // named; if the choice changed meanwhile, nothing is sent.
        guard let provider = autoCaptionCloudProviderForRun, provider == promptedProvider else {
            start()
            return
        }
        if persistsConsent {
            cartesiaInkRunGate.selections[provider]?.setConsent(true, projectID: projectID)
        }
        analysisResumeCoordinator.recordConfirmedCloudConsent(for: currentAnalysisResumeFingerprint)
        guard cartesiaInkRunGate.route(
            projectID: projectID, sendConfirmed: true, provider: provider
        ) == .cloud else {
            start()
            return
        }
        cartesiaInkRunGate.arm(CartesiaInkArmedRun(
            provider: provider, isTabOnlyStart: isTabOnlyStart, restart: start
        ))
        if isTabOnlyStart {
            // STTUNI1213: the tab's own start reads its armed run as it
            // starts, so the run is bound to a token before the start.
            let generation = UUID()
            tabOnlySTTEngineRunGenerationID = generation
            cartesiaInkRunGate.bindArmedRun(toGeneration: generation)
            start()
        } else {
            start()
            cartesiaInkRunGate.bindArmedRun(toGeneration: combinedAutoCaptionMenuRunGenerationID)
        }
        logAutomation("cartesia_ink_send_confirmed", fields: [
            "status": .string("armed"),
            "provider": .string(provider.rawValue)
        ])
    }

    /// "Use on-device": the ordinary run, nothing sent.
    func runOnDeviceInsteadOfCartesiaInk() {
        cartesiaInkSendPrompt = nil
        cartesiaInkRunGate.disarm()
        cartesiaInkRunGate.takePendingStart().start?()
    }

    func cancelCartesiaInkSendPrompt() {
        cartesiaInkSendPrompt = nil
        cartesiaInkRunGate.disarm()
        _ = cartesiaInkRunGate.takePendingStart()
    }

    /// After the failed cloud run has fully ended, starts the same run again.
    /// Nothing is armed now, so it runs on the device.
    func scheduleCartesiaInkOnDeviceFallback(_ run: CartesiaInkArmedRun, notice: String) {
        let originalProject = loadedAISSProjectURL
        let revision = metadataRequestID
        Task { @MainActor [weak self] in
            for _ in 0 ..< 100 {
                guard let self else { return }
                if self.combinedAutoCaptionMenuRunTask == nil, !self.autoCaptionMenuRunState.isRunning,
                   !run.isTabOnlyStart || self.whisperRecognitionRequestID == nil { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard let self, !Task.isCancelled,
                  self.loadedAISSProjectURL == originalProject, self.metadataRequestID == revision,
                  self.combinedAutoCaptionMenuRunTask == nil,
                  !self.autoCaptionMenuRunState.isRunning,
                  self.whisperRecognitionRequestID == nil else { return }
            self.cartesiaInkRunGate.disarm()
            run.restart()
            self.statusMessage = notice
        }
    }
}
