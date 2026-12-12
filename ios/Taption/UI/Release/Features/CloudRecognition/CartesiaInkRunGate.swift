import Foundation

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

    init(
        selection: CartesiaInkSelectionStore = CartesiaInkSelectionStore(),
        credentials: any CartesiaInkCredentialStoring = CartesiaInkKeychainCredentialStore(),
        runtime: CartesiaInkRecognitionRuntime = CartesiaInkRecognitionRuntime(),
        elevenLabsSelection: CartesiaInkSelectionStore = CartesiaInkSelectionStore(provider: .elevenLabsScribe),
        elevenLabsCredentials: any CartesiaInkCredentialStoring =
            CartesiaInkKeychainCredentialStore(provider: .elevenLabsScribe),
        elevenLabsRuntime: ElevenLabsScribeRecognitionRuntime = ElevenLabsScribeRecognitionRuntime()
    ) {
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
        // The key is read only once a provider is selected, so an install that
        // never chose one does not touch the Keychain.
        guard let provider = selectedProvider,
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

    func holdStart(_ start: @escaping @MainActor () -> Void, projectID: UUID) {
        pendingStart = start
        pendingProjectID = projectID
    }

    func takePendingStart() -> (start: (@MainActor () -> Void)?, projectID: UUID?) {
        defer { pendingStart = nil; pendingProjectID = nil }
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
        provider: CloudSTTProvider = .cartesiaInk
    ) async throws -> AppleSpeechTranscriberRecognitionOutput {
        let started = ProcessInfo.processInfo.systemUptime
        let key = credentialStores[provider]?.readKey()
        guard key != nil else { throw CartesiaInkRecognitionError.missingKey }
        try await Task.detached(priority: .userInitiated) {
            try CartesiaInkAudioPackager.writeWAV(from: extractedAudioURL, to: wavURL)
        }.value
        let output: CartesiaInkRecognitionOutput
        switch provider {
        case .cartesiaInk:
            output = try await runtime.transcribe(
                audioURL: wavURL, localeIdentifier: localeIdentifier, apiKey: key
            )
        case .elevenLabsScribe:
            output = try await elevenLabsRuntime.transcribe(
                audioURL: wavURL, localeIdentifier: localeIdentifier, apiKey: key
            )
        }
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
        return AppleSpeechTranscriberRecognitionOutput(
            chunks: chunks,
            resolvedLocaleIdentifier: locale,
            assetStatusBeforeRecognition: "cloud",
            installedAssetsDuringRecognition: false,
            elapsed: elapsed,
            producedChunkCount: chunks.count,
            analyzedDurationSeconds: output.reportedDuration ?? mediaDurationSeconds,
            confidenceAttributeRequested: false
        )
    }
}

extension ContentViewModel {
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
        let projectID = loadedAISSProjectURL.map(FinalierProjectPaths.projectID(for:))
        guard plansAutoCaption,
              let projectID,
              case let .askBeforeSending(needsConsent) = cartesiaInkRunGate.route(
                  projectID: projectID, sendConfirmed: false
              ) else {
            cartesiaInkRunGate.disarm()
            start()
            return
        }
        cartesiaInkRunGate.holdStart(start, projectID: projectID)
        cartesiaInkSendPrompt = CartesiaInkSendPrompt(
            audioDurationSeconds: max(0, videoState.duration),
            needsProjectConsent: needsConsent,
            provider: cartesiaInkRunGate.selectedProvider ?? .cartesiaInk
        )
    }

    /// "Send": records the project's consent and starts the run with the
    /// cloud engine armed for it.
    func confirmCartesiaInkSend() {
        let promptedProvider = cartesiaInkSendPrompt?.provider
        cartesiaInkSendPrompt = nil
        let pending = cartesiaInkRunGate.takePendingStart()
        guard let start = pending.start, let projectID = pending.projectID else { return }
        // The consent and the armed run belong to the provider the prompt
        // named; if the choice changed meanwhile, nothing is sent.
        guard let provider = cartesiaInkRunGate.selectedProvider, provider == promptedProvider else {
            start()
            return
        }
        cartesiaInkRunGate.selections[provider]?.setConsent(true, projectID: projectID)
        guard cartesiaInkRunGate.route(projectID: projectID, sendConfirmed: true) == .cloud else {
            start()
            return
        }
        cartesiaInkRunGate.arm(CartesiaInkArmedRun(provider: provider, restart: start))
        start()
        cartesiaInkRunGate.bindArmedRun(toGeneration: combinedAutoCaptionMenuRunGenerationID)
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
        Task { @MainActor [weak self] in
            for _ in 0 ..< 100 {
                guard let self else { return }
                if self.combinedAutoCaptionMenuRunTask == nil, !self.autoCaptionMenuRunState.isRunning { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard let self, self.combinedAutoCaptionMenuRunTask == nil,
                  !self.autoCaptionMenuRunState.isRunning else { return }
            self.cartesiaInkRunGate.disarm()
            run.restart()
            self.statusMessage = notice
        }
    }
}
