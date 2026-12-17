import Foundation
import Testing
@testable import Taption

/// STTUNI1213 (owner 2026-12-13): the Auto Caption list shows the Cohere
/// checkpoints beside the Whisper models and the cloud engines in their own
/// group. These tests state the list's rules without a device, a model on disk
/// or a key: every input the rules read is passed in.
@MainActor
struct SpeechRecognitionModelListTests {
    private typealias Row = SpeechRecognitionOptionalModelRow
    private typealias Status = SpeechRecognitionOptionalEngineStatus

    @Test func cartesiaRecheckKeepsCleanTextAndRejectsUnrelatedOrRepeatedCandidates() {
        let original = "오늘 날씨가 정말 정말 정말 좋습니다"
        #expect(CartesiaWhisperReview.suspect(original))
        #expect(!CartesiaWhisperReview.suspect("오늘 날씨가 정말 좋습니다"))
        #expect(CartesiaWhisperReview.accepts(original, "오늘 날씨가 정말 좋습니다"))
        #expect(!CartesiaWhisperReview.accepts(original, "다른 내용입니다"))
        #expect(!CartesiaWhisperReview.accepts(original, original))
    }

    private static let gibibyte: UInt64 = 1024 * 1024 * 1024

    /// The device gate as the catalog decides it for a device of this size.
    private static func cohereAvailability(
        physicalMemoryBytes: UInt64
    ) throws -> [CohereTranscribeModelID: CohereTranscribeDeviceAvailability] {
        var availability: [CohereTranscribeModelID: CohereTranscribeDeviceAvailability] = [:]
        for id in CohereTranscribeModelID.allCases {
            let descriptor = try #require(CohereTranscribeEngineCatalog.descriptor(for: id))
            availability[id] = CohereTranscribeDevicePolicy.availability(
                for: descriptor,
                osMajorVersion: 26,
                physicalMemoryBytes: physicalMemoryBytes
            )
        }
        return availability
    }

    private static func row(
        _ modelID: WhisperRecognitionModelID,
        state: WhisperRecognitionMenuState = WhisperRecognitionMenuState(modelSelectionOrder: []),
        status: Status,
        progress: [CohereTranscribeModelID: Double] = [:]
    ) throws -> Row {
        try #require(Row.row(
            for: modelID,
            state: state,
            optionalEngines: status,
            cohereDownloadProgress: progress
        ))
    }

    // MARK: - Groups

    @Test func cohereRowsSitWithTheOnDeviceModelsAndCloudEnginesInTheirOwnGroup() {
        #expect(SpeechRecognitionModelList.modelIDs(in: .onDevice) == [
            .appleSpeechTranscriber,
            .smallMultilingual,
            .mediumMultilingual,
            .largeMultilingual,
            .largeV3TurboSTT2,
            .cohereTranscribe2Nano,
            .cohereTranscribe2
        ])
        #expect(SpeechRecognitionModelList.modelIDs(in: .cloud) == [
            .deepgram,
            .elevenLabsScribe,
            .cartesiaInk
        ])
        for modelID in SpeechRecognitionModelList.modelIDs(in: .onDevice) {
            #expect(modelID.listGroup == .onDevice)
        }
        for modelID in SpeechRecognitionModelList.modelIDs(in: .cloud) {
            #expect(modelID.listGroup == .cloud)
        }
        #expect(SpeechRecognitionModelList.displayName(for: .cohereTranscribe2Nano) == "Cohere Transcribe 2.0 Nano")
        #expect(SpeechRecognitionModelList.displayName(for: .cohereTranscribe2) == "Cohere Transcribe 2.0")
        #expect(SpeechRecognitionModelList.displayName(for: .deepgram) == "Deepgram")
        #expect(SpeechRecognitionModelList.displayName(for: .elevenLabsScribe) == "ElevenLabs Scribe")
        #expect(SpeechRecognitionModelList.displayName(for: .cartesiaInk) == "Cartesia Ink")
        #expect(SpeechRecognitionModelList.groupTitle(.onDevice) == "On this device")
        #expect(SpeechRecognitionModelList.groupTitle(.cloud) == "Cloud")
    }

    /// A saved selection is decoded by raw value, so the values that shipped
    /// may never move, and the Cohere ones stay equal to the installer's IDs.
    @Test func persistedRawValuesOfExistingModelsAreUnchanged() {
        #expect(WhisperRecognitionModelID.appleSpeechTranscriber.rawValue == "apple_speech_transcriber")
        #expect(WhisperRecognitionModelID.smallMultilingual.rawValue == "small_multilingual")
        #expect(WhisperRecognitionModelID.mediumMultilingual.rawValue == "medium_multilingual")
        #expect(WhisperRecognitionModelID.largeMultilingual.rawValue == "large_multilingual")
        #expect(WhisperRecognitionModelID.largeV3TurboSTT2.rawValue == "large_v3_turbo_stt2")
        for id in CohereTranscribeModelID.allCases {
            #expect(WhisperRecognitionModelID(cohereModelID: id).rawValue == id.rawValue)
            #expect(WhisperRecognitionModelID(cohereModelID: id).cohereModelID == id)
        }
    }

    // MARK: - Cloud rows

    @Test func anUnconnectedCloudRowIsLockedAndCannotBePicked() throws {
        let status = Status(connectedCloudEngines: [])
        let empty = WhisperRecognitionMenuState(modelSelectionOrder: [])
        for modelID in SpeechRecognitionModelList.cloudModelIDs {
            let row = try Self.row(modelID, status: status)
            #expect(row.group == .cloud)
            #expect(row.isLocked)
            #expect(!row.isReady)
            #expect(!row.isSelectionEnabled)
            #expect(row.detail == .connectInSettings)
            #expect(row.status == nil)
            #expect(!row.canDownload)
            #expect(!row.canDelete)
            #expect(!WhisperRecognitionMenuPresentation.isModelSelectionEnabled(
                modelID,
                state: empty,
                appleSpeechStatus: .available,
                optionalEngines: status
            ))
        }
        #expect(STTRecognitionPopupView.optionalModelRowSubtitle(
            for: try Self.row(.cartesiaInk, status: status),
            localization: AppUILocalization(language: .english)
        ) == "Connect in Settings to use")
    }

    @Test func connectedCloudRowsTakeSTT1ThenSTT2InPickOrder() throws {
        let status = Status(connectedCloudEngines: [.elevenLabsScribe, .cartesiaInk])
        var state = WhisperRecognitionMenuState(modelSelectionOrder: [])

        // Deepgram is not connected here, so it stays out of the lanes.
        #expect(try !Self.row(.deepgram, state: state, status: status).isSelectionEnabled)

        for modelID in [WhisperRecognitionModelID.elevenLabsScribe, .cartesiaInk] {
            let row = try Self.row(modelID, state: state, status: status)
            #expect(!row.isLocked)
            #expect(row.isSelectionEnabled)
            #expect(row.status == .connected)
            guard case let .updated(selection) = SpeechRecognitionModelSlotOrderPolicy.toggling(
                modelID,
                in: state.modelSlotSelection
            ) else {
                Issue.record("a connected cloud engine must take the next free lane")
                return
            }
            state = WhisperRecognitionMenuState(modelSelectionOrder: selection.orderedModelIDs)
        }
        #expect(state.stt1ModelID == .elevenLabsScribe)
        #expect(state.stt2ModelID == .cartesiaInk)
        #expect(try Self.row(.elevenLabsScribe, state: state, status: status).slot == .stt1)
        #expect(try Self.row(.cartesiaInk, state: state, status: status).slot == .stt2)

        // A connected STT1 can start; the same pick after the connection is
        // lost cannot, and stays tappable only so it can be released.
        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(
            state, appleSpeechStatus: .available, optionalEngines: status
        ))
        let disconnected = Status(connectedCloudEngines: [])
        #expect(!WhisperRecognitionMenuPresentation.canStartRecognition(
            state, appleSpeechStatus: .available, optionalEngines: disconnected
        ))
        let lost = try Self.row(.elevenLabsScribe, state: state, status: disconnected)
        #expect(lost.isLocked)
        #expect(lost.isSelectionEnabled)
    }

    @Test func aCloudEngineIsConnectedOnlyAfterItsConnectionWasVerified() throws {
        let suite = "STTUNI1213.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let connections = CloudSTTConnectionStore(defaults: defaults)

        var status = Status.current(connections: connections, deepgramAvailable: false)
        #expect(status.connectedCloudEngines.isEmpty)

        connections.setVerified(true, provider: .elevenLabsScribe)
        status = Status.current(connections: connections, deepgramAvailable: false)
        #expect(status.connectedCloudEngines == [.elevenLabsScribe])
        #expect(status.isReady(.elevenLabsScribe))
        #expect(!status.isReady(.cartesiaInk))
        #expect(!status.isReady(.deepgram))

        // Deepgram holds no user key: the relay in the build is its connection.
        status = Status.current(connections: connections, deepgramAvailable: true)
        #expect(status.isReady(.deepgram))

        connections.setVerified(false, provider: .elevenLabsScribe)
        status = Status.current(connections: connections, deepgramAvailable: false)
        #expect(status.connectedCloudEngines.isEmpty)
    }

    @Test func theConnectionCheckSendsOnlyTheKeyAndReadsTheProvidersAnswer() async {
        let cartesia = CloudSTTConnectionCheck.request(provider: .cartesiaInk, apiKey: "test-key")
        #expect(cartesia.httpMethod == "GET")
        #expect(cartesia.url?.host == "api.cartesia.ai")
        #expect(cartesia.value(forHTTPHeaderField: "X-API-Key") == "test-key")
        #expect(cartesia.httpBody == nil)
        let elevenLabs = CloudSTTConnectionCheck.request(provider: .elevenLabsScribe, apiKey: "test-key")
        #expect(elevenLabs.httpMethod == "GET")
        #expect(elevenLabs.url?.host == "api.elevenlabs.io")
        #expect(elevenLabs.value(forHTTPHeaderField: "xi-api-key") == "test-key")
        #expect(elevenLabs.httpBody == nil)

        #expect(CloudSTTConnectionCheck.outcome(status: 200, body: Data()) == .connected)
        #expect(CloudSTTConnectionCheck.outcome(status: 401, body: Data("invalid_api_key".utf8)) == .keyRejected)
        #expect(CloudSTTConnectionCheck.outcome(status: 403, body: Data()) == .keyRejected)
        #expect(CloudSTTConnectionCheck.outcome(status: 401, body: Data("missing_permissions".utf8)) == .connected)
        #expect(CloudSTTConnectionCheck.outcome(status: 500, body: Data()) == .unreachable)
        #expect(CloudSTTConnectionCheck.outcome(status: 429, body: Data()) == .unreachable)

        let offline = await CloudSTTConnectionCheck.run(
            provider: .cartesiaInk,
            apiKey: "test-key",
            transport: { _ in throw URLError(.notConnectedToInternet) }
        )
        #expect(offline == .unreachable)
        let refused = await CloudSTTConnectionCheck.run(
            provider: .elevenLabsScribe,
            apiKey: "test-key",
            transport: { request in
                let response = HTTPURLResponse(
                    url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil
                )!
                return (Data(), response)
            }
        )
        #expect(refused == .keyRejected)
    }

    // MARK: - Cohere rows

    @Test func theLargeCohereCheckpointIsRefusedOnASixGigabyteDevice() throws {
        // A 6 GB device reports a little under 6 GiB.
        let sixGigabyte = Status(
            installedCohereModelIDs: [],
            cohereAvailability: try Self.cohereAvailability(physicalMemoryBytes: 6 * Self.gibibyte - 300_000_000)
        )
        let refused = try Self.row(.cohereTranscribe2, status: sixGigabyte)
        #expect(refused.group == .onDevice)
        #expect(!refused.canDownload)
        #expect(!refused.isSelectionEnabled)
        #expect(!refused.isReady)
        #expect(refused.detail == .unavailable(.insufficientMemory(nominalGigabytes: 8)))
        #expect(refused.status == .unavailable)
        let reason = STTRecognitionPopupView.optionalModelRowSubtitle(
            for: refused,
            localization: AppUILocalization(language: .english)
        )
        #expect(reason.contains("8 GB"))

        // Files copied onto a refused device still do not make it runnable.
        let copied = Status(
            installedCohereModelIDs: [.transcribe2],
            cohereAvailability: sixGigabyte.cohereAvailability
        )
        #expect(!copied.isReady(.cohereTranscribe2))
        #expect(try !Self.row(.cohereTranscribe2, status: copied).isSelectionEnabled)

        // The Nano checkpoint has no memory gate on the same device.
        let nano = try Self.row(.cohereTranscribe2Nano, status: sixGigabyte)
        #expect(nano.canDownload)
        #expect(nano.status == nil)

        // An 8 GB device may download the large checkpoint.
        let eightGigabyte = Status(
            cohereAvailability: try Self.cohereAvailability(physicalMemoryBytes: 8 * Self.gibibyte - 400_000_000)
        )
        #expect(try Self.row(.cohereTranscribe2, status: eightGigabyte).canDownload)
    }

    @Test func aCohereRowFollowsItsDownloadFromMissingToDownloadingToInstalled() throws {
        let availability = try Self.cohereAvailability(physicalMemoryBytes: 16 * Self.gibibyte)
        let missingStatus = Status(installedCohereModelIDs: [], cohereAvailability: availability)
        let installedStatus = Status(installedCohereModelIDs: [.transcribe2Nano], cohereAvailability: availability)

        let missing = try Self.row(.cohereTranscribe2Nano, status: missingStatus)
        #expect(missing.canDownload)
        #expect(!missing.isInstalled)
        #expect(!missing.isDownloading)
        #expect(!missing.isSelectionEnabled)
        #expect(missing.detail == .downloadSize(byteCount: 529_794_507))
        #expect(STTRecognitionPopupInteractionPolicy.modelRowActions(
            isInstalled: missing.isInstalled, isDownloading: missing.isDownloading, hasUpdate: false
        ) == [.download])

        let downloading = try Self.row(
            .cohereTranscribe2Nano,
            status: missingStatus,
            progress: [.transcribe2Nano: 0.4]
        )
        #expect(downloading.isDownloading)
        #expect(downloading.downloadProgress == 0.4)
        #expect(!downloading.isInstalled)
        #expect(!downloading.isSelectionEnabled)
        #expect(STTRecognitionPopupInteractionPolicy.modelRowActions(
            isInstalled: downloading.isInstalled, isDownloading: downloading.isDownloading, hasUpdate: false
        ) == [.cancel])
        // The other checkpoint's row is not the one downloading.
        #expect(try !Self.row(.cohereTranscribe2, status: missingStatus, progress: [.transcribe2Nano: 0.4]).isDownloading)

        let installed = try Self.row(.cohereTranscribe2Nano, status: installedStatus)
        #expect(installed.isInstalled)
        #expect(installed.isReady)
        #expect(installed.status == .downloaded)
        #expect(installed.canDelete)
        #expect(installed.isSelectionEnabled)
        #expect(STTRecognitionPopupInteractionPolicy.modelRowActions(
            isInstalled: installed.isInstalled, isDownloading: installed.isDownloading, hasUpdate: false
        ) == [.delete])

        // Installed means it can hold STT1 and start; missing means it cannot.
        let picked = WhisperRecognitionMenuState(modelSelectionOrder: [.cohereTranscribe2Nano])
        #expect(STTRecognitionPopupInteractionPolicy.startTap(
            state: picked, appleSpeechStatus: .available, optionalEngines: installedStatus
        ) == .startRecognition)
        #expect(STTRecognitionPopupInteractionPolicy.startTap(
            state: picked, appleSpeechStatus: .available, optionalEngines: missingStatus
        ) == .promptSTT1Download)
        #expect(try Self.row(.cohereTranscribe2Nano, state: picked, status: installedStatus).slot == .stt1)
    }

    // MARK: - Lanes and engines

    @Test func aPickThatIsNoLongerReadyLosesSTT1AndAReadyOneKeepsIt() {
        let ready = SpeechRecognitionInstalledModelResolution.resolving(
            order: [.cohereTranscribe2Nano, .smallMultilingual],
            installedModelIDs: [.smallMultilingual, .cohereTranscribe2Nano],
            appleSpeechEnabled: true
        )
        #expect(!ready.didChange)
        #expect(ready.stt1 == .cohereTranscribe2Nano)

        let gone = SpeechRecognitionInstalledModelResolution.resolving(
            order: [.cartesiaInk, .smallMultilingual],
            installedModelIDs: [.smallMultilingual],
            appleSpeechEnabled: true
        )
        #expect(gone.removedModelIDs == [.cartesiaInk])
        #expect(gone.orderedModelIDs == [.appleSpeechTranscriber, .smallMultilingual])
    }

    @Test func onlyCartesiaCanUseALocalWhisperSecondPassAmongOptionalEngines() {
        typealias Capability = SpeechRecognitionEngineLaneCapability
        for optional in SpeechRecognitionModelList.optionalOnDeviceModelIDs + SpeechRecognitionModelList.cloudModelIDs {
            let reason = Capability.stt2Unavailability(
                stt1ModelID: optional, stt2ModelID: .largeV3TurboSTT2
            )
            if optional == .cartesiaInk {
                #expect(reason == nil)
                #expect(Capability.stt2Unavailability(
                    stt1ModelID: optional, stt2ModelID: .appleSpeechTranscriber
                ) != nil)
            } else {
                #expect(reason == .optionalEngineSTT1RunsWithoutPostPass)
            }
            #expect(Capability.stt2Unavailability(
                stt1ModelID: .smallMultilingual, stt2ModelID: optional
            ) == .optionalEngineHasNoPostPass)
            // No second pick, nothing blocked.
            #expect(Capability.stt2Unavailability(stt1ModelID: optional, stt2ModelID: nil) == nil)
            // Assignment itself stays unrestricted.
            #expect(Capability.canAssign(optional, to: .stt2))
        }
        // Apple Speech behind STT1 keeps its own reason, and a Whisper pair runs.
        #expect(Capability.stt2Unavailability(
            stt1ModelID: .appleSpeechTranscriber, stt2ModelID: .cohereTranscribe2Nano
        ) == .systemManagedSTT1RunsWithoutPostPass)
        #expect(Capability.stt2Unavailability(
            stt1ModelID: .smallMultilingual, stt2ModelID: .largeV3TurboSTT2
        ) == nil)
        let blocked = WhisperRecognitionMenuState(modelSelectionOrder: [.smallMultilingual, .deepgram])
        #expect(WhisperRecognitionMenuPresentation.stt2LaneNoticeText(state: blocked)
            == AppUIStrings.autoCaptionSTT2OptionalEngineUnsupportedNotice)
    }

    @Test func theSTT1PickDecidesTheEngineAndSettingsDecideOtherwise() {
        typealias Route = SpeechRecognitionSTT1EngineRoute
        #expect(Route.route(forSTT1: nil) == .settingsDecide)
        #expect(Route.route(forSTT1: .appleSpeechTranscriber) == .settingsDecide)
        #expect(Route.route(forSTT1: .mediumMultilingual) == .settingsDecide)
        #expect(Route.route(forSTT1: .cohereTranscribe2Nano) == .cohere(.transcribe2Nano))
        #expect(Route.route(forSTT1: .cohereTranscribe2) == .cohere(.transcribe2))
        #expect(Route.route(forSTT1: .elevenLabsScribe) == .userKeyCloud(.elevenLabsScribe))
        #expect(Route.route(forSTT1: .cartesiaInk) == .userKeyCloud(.cartesiaInk))
        #expect(Route.route(forSTT1: .deepgram) == .deepgramRelay)

        // Settings are untouched while Apple Speech or Whisper holds STT1.
        for settings in EditorInterfaceSettings.SpeechRecognitionEngine.allCases {
            #expect(Route.settingsDecide.effectivePreference(settings: settings) == settings)
            // A Deepgram pick runs Deepgram whatever Settings says.
            #expect(Route.deepgramRelay.effectivePreference(settings: settings) == .deepgram)
        }
        // A Settings pin to Deepgram does not take the run from a Cohere or
        // user-key cloud pick.
        #expect(Route.cohere(.transcribe2Nano).effectivePreference(settings: .deepgram) == .auto)
        #expect(Route.userKeyCloud(.cartesiaInk).effectivePreference(settings: .deepgram) == .auto)
        #expect(Route.cohere(.transcribe2Nano).effectivePreference(settings: .whisper) == .whisper)

        let deepgramPlan = STTEngineRoutingPolicy.plan(
            preference: Route.deepgramRelay.effectivePreference(settings: .whisper),
            deepgramAvailable: true
        )
        #expect(deepgramPlan.primary == .deepgram)
        let coherePlan = STTEngineRoutingPolicy.plan(
            preference: Route.cohere(.transcribe2Nano).effectivePreference(settings: .deepgram),
            deepgramAvailable: true
        )
        #expect(coherePlan.primary == .whisper)
    }

    @Test func aRunThatMustStayOnTheDeviceUsesTheUsersOnDevicePickOrTheLaunchDefault() {
        typealias Resolution = SpeechRecognitionInstalledModelResolution
        // The user's own second pick, when it can run on the device.
        #expect(Resolution.onDeviceExecutionModelID(
            order: [.cartesiaInk, .mediumMultilingual],
            installedModelIDs: [.smallMultilingual, .mediumMultilingual, .largeMultilingual],
            appleSpeechEnabled: true
        ) == .mediumMultilingual)
        // Otherwise the best downloaded Whisper model.
        #expect(Resolution.onDeviceExecutionModelID(
            order: [.cohereTranscribe2Nano],
            installedModelIDs: [.smallMultilingual, .mediumMultilingual],
            appleSpeechEnabled: true
        ) == .mediumMultilingual)
        // A second cloud pick is not an on-device model.
        #expect(Resolution.onDeviceExecutionModelID(
            order: [.cartesiaInk, .elevenLabsScribe],
            installedModelIDs: [],
            appleSpeechEnabled: true
        ) == .appleSpeechTranscriber)
        // Nothing on the device can run.
        #expect(Resolution.onDeviceExecutionModelID(
            order: [.deepgram],
            installedModelIDs: [],
            appleSpeechEnabled: false
        ) == nil)
    }

    @Test func aCohereRunIsArmedFromTheSTT1PickNotFromTheOldStoredChoice() throws {
        let suite = "STTUNI1213.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CohereTranscribeSelectionStore(defaults: defaults)
        // A choice left behind by the removed section.
        store.selectedModelID = .transcribe2Nano
        let gate = CohereTranscribeRunGate(
            selection: store,
            availability: { _ in .available },
            installState: { $0 == .transcribe2Nano ? .installed : .missing },
            verifiedDirectory: { _ in nil }
        )
        let generation = UUID()

        // STT1 is not a Cohere model: nothing is armed, whatever is stored.
        gate.arm(pickedModelID: WhisperRecognitionModelID.smallMultilingual.cohereModelID, restart: {})
        gate.bindArmedRun(toGeneration: generation)
        #expect(!gate.hasArmedRun(forGeneration: generation))

        // STT1 is the installed checkpoint: the run is armed for it.
        gate.arm(pickedModelID: WhisperRecognitionModelID.cohereTranscribe2Nano.cohereModelID, restart: {})
        gate.bindArmedRun(toGeneration: generation)
        #expect(gate.consumeArmedRun(currentGeneration: generation)?.modelID == .transcribe2Nano)

        // STT1 is a checkpoint that is not installed: the default engine runs.
        gate.arm(pickedModelID: WhisperRecognitionModelID.cohereTranscribe2.cohereModelID, restart: {})
        gate.bindArmedRun(toGeneration: generation)
        #expect(!gate.hasArmedRun(forGeneration: generation))
    }

    @Test func aCloudRunIsRoutedToTheProviderTheSTT1PickNames() throws {
        let suite = "STTUNI1213.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let gate = CartesiaInkRunGate(
            selection: CartesiaInkSelectionStore(defaults: defaults),
            credentials: StubCredentials(key: nil),
            elevenLabsSelection: CartesiaInkSelectionStore(defaults: defaults, provider: .elevenLabsScribe),
            elevenLabsCredentials: StubCredentials(key: "test-key"),
            connections: CloudSTTConnectionStore(defaults: defaults)
        )
        let project = UUID()
        // Nothing is switched on in Settings, so Settings alone runs on the device.
        #expect(gate.route(projectID: project, sendConfirmed: false) == .onDevice(.notSelected))
        // The pick names ElevenLabs: the send is asked first, then goes there.
        #expect(gate.route(projectID: project, sendConfirmed: false, provider: .elevenLabsScribe)
            == .askBeforeSending(needsProjectConsent: true))
        #expect(gate.route(projectID: project, sendConfirmed: true, provider: .elevenLabsScribe) == .cloud)
        // A picked provider without a key still runs on the device.
        #expect(gate.route(projectID: project, sendConfirmed: true, provider: .cartesiaInk)
            == .onDevice(.keyRequired))
        #expect(gate.route(projectID: project, sendConfirmed: true, provider: nil) == .onDevice(.notSelected))
    }
}

private struct StubCredentials: CartesiaInkCredentialStoring {
    let key: String?
    func readKey() -> String? { key }
    func saveKey(_ key: String) throws {}
    func deleteKey() throws {}
}
