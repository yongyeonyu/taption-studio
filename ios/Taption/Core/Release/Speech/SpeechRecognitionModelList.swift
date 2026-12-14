import Foundation

// STTUNI1213 (owner 2026-12-13, "이대로 구현"): the Auto Caption popup shows ONE
// model list in two groups.
//
// - On this device: Apple Speech, the Whisper models, and the two Cohere
//   Transcribe checkpoints. A Cohere row behaves like a Whisper row: download,
//   progress, installed, delete, tap to take STT1/STT2.
// - Cloud: Deepgram, ElevenLabs Scribe, Cartesia Ink. A cloud row can be
//   picked only when its key is saved in Settings and the connection was
//   checked; otherwise it is shown locked.
//
// The slot rule is unchanged (`SpeechRecognitionModelSlotOrderPolicy`): first
// pick is STT1, second is STT2. This file owns what the list contains, which
// group a model belongs to, whether a Cohere or cloud model is ready, and which
// engine a run uses when one of them holds STT1. It introduces no model,
// runtime or dependency: Cohere and the cloud providers already ship.

/// The two groups of the Auto Caption model list, in display order.
nonisolated enum SpeechRecognitionModelGroup: String, CaseIterable, Equatable, Sendable {
    case onDevice = "on_device"
    case cloud
}

/// A cloud engine row. Deepgram goes through FINALiER's relay and holds no
/// user key; the other two use the user's own key (`CloudSTTProvider`).
nonisolated enum SpeechRecognitionCloudEngine: String, CaseIterable, Equatable, Hashable, Sendable {
    case deepgram
    case elevenLabsScribe = "elevenlabs_scribe"
    case cartesiaInk = "cartesia_ink"

    /// Service name; never localized.
    var serviceName: String {
        switch self {
        case .deepgram: return STTEngineRoute.deepgram.displayName
        case .elevenLabsScribe: return CloudSTTProvider.elevenLabsScribe.serviceName
        case .cartesiaInk: return CloudSTTProvider.cartesiaInk.serviceName
        }
    }

    /// The user-key provider behind the row, or `nil` for the relay engine.
    var userKeyProvider: CloudSTTProvider? {
        switch self {
        case .deepgram: return nil
        case .elevenLabsScribe: return .elevenLabsScribe
        case .cartesiaInk: return .cartesiaInk
        }
    }

    var modelID: WhisperRecognitionModelID {
        switch self {
        case .deepgram: return .deepgram
        case .elevenLabsScribe: return .elevenLabsScribe
        case .cartesiaInk: return .cartesiaInk
        }
    }
}

/// Which runtime family a list entry belongs to.
nonisolated enum SpeechRecognitionEngineKind: Equatable, Sendable {
    /// Apple Speech: managed by the OS, nothing to download here.
    case systemManaged
    /// A WhisperKit model folder this app downloads.
    case whisperKit
    /// An optional on-device Cohere checkpoint with its own pinned installer.
    case cohere(CohereTranscribeModelID)
    case cloud(SpeechRecognitionCloudEngine)
}

extension WhisperRecognitionModelID {
    nonisolated var engineKind: SpeechRecognitionEngineKind {
        switch self {
        case .appleSpeechTranscriber:
            return .systemManaged
        case .smallMultilingual, .mediumMultilingual, .largeMultilingual, .largeV3TurboSTT2:
            return .whisperKit
        case .cohereTranscribe2Nano:
            return .cohere(.transcribe2Nano)
        case .cohereTranscribe2:
            return .cohere(.transcribe2)
        case .deepgram:
            return .cloud(.deepgram)
        case .elevenLabsScribe:
            return .cloud(.elevenLabsScribe)
        case .cartesiaInk:
            return .cloud(.cartesiaInk)
        }
    }

    nonisolated var listGroup: SpeechRecognitionModelGroup {
        if case .cloud = engineKind { return .cloud }
        return .onDevice
    }

    /// True only for the models whose files the Whisper menu downloads,
    /// restores and deletes.
    nonisolated var usesWhisperKitModelFolder: Bool {
        engineKind == .whisperKit
    }

    /// Cohere checkpoints and cloud engines: listed and slotted like every
    /// other model, but run through their own engine path.
    nonisolated var isOptionalEngine: Bool {
        switch engineKind {
        case .cohere, .cloud: return true
        case .systemManaged, .whisperKit: return false
        }
    }

    nonisolated var cohereModelID: CohereTranscribeModelID? {
        if case let .cohere(id) = engineKind { return id }
        return nil
    }

    nonisolated var cloudEngine: SpeechRecognitionCloudEngine? {
        if case let .cloud(engine) = engineKind { return engine }
        return nil
    }

    nonisolated init(cohereModelID: CohereTranscribeModelID) {
        switch cohereModelID {
        case .transcribe2Nano: self = .cohereTranscribe2Nano
        case .transcribe2: self = .cohereTranscribe2
        }
    }
}

/// What the Auto Caption list contains, in display order.
nonisolated enum SpeechRecognitionModelList {
    /// On-device rows that are not WhisperKit catalog descriptors.
    static let optionalOnDeviceModelIDs: [WhisperRecognitionModelID] = [
        .cohereTranscribe2Nano,
        .cohereTranscribe2
    ]

    static let cloudModelIDs: [WhisperRecognitionModelID] = [
        .deepgram,
        .elevenLabsScribe,
        .cartesiaInk
    ]

    static func modelIDs(in group: SpeechRecognitionModelGroup) -> [WhisperRecognitionModelID] {
        switch group {
        case .onDevice:
            return WhisperRecognitionModelCatalog.unifiedDescriptors.map(\.id) + optionalOnDeviceModelIDs
        case .cloud:
            return cloudModelIDs
        }
    }

    /// Every row of the list, group by group.
    static var allModelIDs: [WhisperRecognitionModelID] {
        SpeechRecognitionModelGroup.allCases.flatMap(modelIDs(in:))
    }

    /// English source of a group header.
    static func groupTitle(_ group: SpeechRecognitionModelGroup) -> String {
        switch group {
        case .onDevice: return AppUIStrings.sttModelGroupOnDeviceTitle
        case .cloud: return AppUIStrings.sttModelGroupCloudTitle
        }
    }

    /// English source of a model's name. Service and model names are not
    /// translated; the Cohere names are catalog entries with the same text.
    static func displayName(for modelID: WhisperRecognitionModelID) -> String {
        switch modelID.engineKind {
        case .systemManaged, .whisperKit:
            return WhisperRecognitionModelCatalog.descriptor(for: modelID)?.displayName
                ?? modelID.rawValue
        case let .cohere(id):
            return CohereTranscribeEngineCatalog.descriptor(for: id)?.displayName ?? modelID.rawValue
        case let .cloud(engine):
            return engine.serviceName
        }
    }
}

/// Readiness of the Cohere checkpoints and the cloud engines, measured by the
/// caller and passed in, the way `appleSpeechStatus` already is. Keeping it a
/// value makes the list's rules testable without a device, a model on disk or
/// a key.
nonisolated struct SpeechRecognitionOptionalEngineStatus: Equatable, Sendable {
    /// Checkpoints whose pinned files are all present.
    var installedCohereModelIDs: Set<CohereTranscribeModelID>
    /// The device gate per checkpoint. A missing entry fails closed.
    var cohereAvailability: [CohereTranscribeModelID: CohereTranscribeDeviceAvailability]
    /// Cloud engines whose key is saved and whose connection was checked
    /// (Deepgram: the relay is configured in this build).
    var connectedCloudEngines: Set<SpeechRecognitionCloudEngine>

    init(
        installedCohereModelIDs: Set<CohereTranscribeModelID> = [],
        cohereAvailability: [CohereTranscribeModelID: CohereTranscribeDeviceAvailability] = [:],
        connectedCloudEngines: Set<SpeechRecognitionCloudEngine> = []
    ) {
        self.installedCohereModelIDs = installedCohereModelIDs
        self.cohereAvailability = cohereAvailability
        self.connectedCloudEngines = connectedCloudEngines
    }

    /// The device this app is running on, right now. File sizes and app
    /// preferences only: the Keychain is not read.
    static var current: SpeechRecognitionOptionalEngineStatus {
        current(connections: CloudSTTConnectionStore())
    }

    static func current(
        connections: CloudSTTConnectionStore,
        processInfo: ProcessInfo = .processInfo,
        deepgramAvailable: Bool = STTEngineRelayConfiguration.isDeepgramAvailable
    ) -> SpeechRecognitionOptionalEngineStatus {
        var availability: [CohereTranscribeModelID: CohereTranscribeDeviceAvailability] = [:]
        var installed: Set<CohereTranscribeModelID> = []
        for id in CohereTranscribeModelID.allCases {
            availability[id] = CohereTranscribeDevicePolicy.currentAvailability(
                for: id,
                processInfo: processInfo
            )
            if CohereTranscribeModelInstaller.installState(for: id) == .installed {
                installed.insert(id)
            }
        }
        var connected: Set<SpeechRecognitionCloudEngine> = []
        for engine in SpeechRecognitionCloudEngine.allCases {
            if let provider = engine.userKeyProvider {
                if connections.isVerified(provider) { connected.insert(engine) }
            } else if deepgramAvailable {
                connected.insert(engine)
            }
        }
        return SpeechRecognitionOptionalEngineStatus(
            installedCohereModelIDs: installed,
            cohereAvailability: availability,
            connectedCloudEngines: connected
        )
    }

    func cohereAvailability(for id: CohereTranscribeModelID) -> CohereTranscribeDeviceAvailability {
        cohereAvailability[id] ?? .artifactsNotPinned
    }

    /// Whether an optional engine can drive a lane now: a Cohere checkpoint
    /// this device may run and has installed, or a connected cloud engine.
    /// `false` for Apple Speech and the Whisper models, which are answered by
    /// the menu state.
    func isReady(_ modelID: WhisperRecognitionModelID) -> Bool {
        switch modelID.engineKind {
        case .systemManaged, .whisperKit:
            return false
        case let .cohere(id):
            return cohereAvailability(for: id).isAvailable && installedCohereModelIDs.contains(id)
        case let .cloud(engine):
            return connectedCloudEngines.contains(engine)
        }
    }

    /// The optional engines that are ready, as list model IDs.
    var readyModelIDs: Set<WhisperRecognitionModelID> {
        Set(
            (SpeechRecognitionModelList.optionalOnDeviceModelIDs + SpeechRecognitionModelList.cloudModelIDs)
                .filter(isReady)
        )
    }
}

/// Everything one Cohere or cloud row shows, decided without a view.
nonisolated struct SpeechRecognitionOptionalModelRow: Equatable, Sendable {
    /// The second line of the row.
    enum Detail: Equatable, Sendable {
        /// Download size of a Cohere checkpoint, in bytes.
        case downloadSize(byteCount: Int)
        /// Why this device may not use the checkpoint.
        case unavailable(CohereTranscribeDeviceAvailability)
        /// A cloud engine without a saved, checked key.
        case connectInSettings
        case none
    }

    /// The short status at the trailing edge.
    enum Status: Equatable, Sendable {
        case downloaded
        case unavailable
        case connected
    }

    let modelID: WhisperRecognitionModelID
    let group: SpeechRecognitionModelGroup
    /// Can drive a lane now: installed on a device that may run it (Cohere)
    /// or connected (cloud).
    let isReady: Bool
    /// The checkpoint's files are on this device. Always false for cloud.
    let isInstalled: Bool
    let slot: SpeechRecognitionModelSlot?
    /// Whether tapping the row may take or release a lane.
    let isSelectionEnabled: Bool
    let canDownload: Bool
    let canDelete: Bool
    let isDownloading: Bool
    /// 0...1 while this row's checkpoint downloads.
    let downloadProgress: Double?
    /// A cloud engine that is not connected: greyed, with a lock.
    let isLocked: Bool
    let detail: Detail
    let status: Status?

    /// - Parameter cohereDownloadProgress: progress of the checkpoints that are
    ///   downloading now; a checkpoint absent from it is not downloading.
    static func row(
        for modelID: WhisperRecognitionModelID,
        state: WhisperRecognitionMenuState,
        optionalEngines: SpeechRecognitionOptionalEngineStatus,
        cohereDownloadProgress: [CohereTranscribeModelID: Double] = [:]
    ) -> SpeechRecognitionOptionalModelRow? {
        let slot = state.slot(for: modelID)
        switch modelID.engineKind {
        case .systemManaged, .whisperKit:
            return nil
        case let .cohere(id):
            let availability = optionalEngines.cohereAvailability(for: id)
            let progress = cohereDownloadProgress[id]
            let isDownloading = progress != nil
            let isInstalled = optionalEngines.installedCohereModelIDs.contains(id) && !isDownloading
            let isReady = availability.isAvailable && isInstalled
            let byteCount = CohereTranscribeEngineCatalog.descriptor(for: id)?.expectedByteCount ?? 0
            return SpeechRecognitionOptionalModelRow(
                modelID: modelID,
                group: .onDevice,
                isReady: isReady,
                isInstalled: isInstalled,
                slot: slot,
                // A model that already holds a lane stays tappable so a pick
                // whose files are gone can still be released.
                isSelectionEnabled: isReady || slot != nil,
                // A refused device shows the reason and gets no download.
                canDownload: availability.isAvailable,
                // Files left on a refused device can still be removed.
                canDelete: true,
                isDownloading: isDownloading,
                downloadProgress: progress.map { min(1, max(0, $0)) },
                isLocked: false,
                detail: availability.isAvailable
                    ? .downloadSize(byteCount: byteCount)
                    : .unavailable(availability),
                status: availability.isAvailable ? (isInstalled ? .downloaded : nil) : .unavailable
            )
        case let .cloud(engine):
            let isConnected = optionalEngines.connectedCloudEngines.contains(engine)
            return SpeechRecognitionOptionalModelRow(
                modelID: modelID,
                group: .cloud,
                isReady: isConnected,
                isInstalled: false,
                slot: slot,
                isSelectionEnabled: isConnected || slot != nil,
                canDownload: false,
                canDelete: false,
                isDownloading: false,
                downloadProgress: nil,
                isLocked: !isConnected,
                detail: isConnected ? .none : .connectInSettings,
                status: isConnected ? .connected : nil
            )
        }
    }
}

/// Which engine a run uses, read from the STT1 pick.
///
/// Owner 2026-12-13: Settings stays as it is. When STT1 is a Whisper model or
/// Apple Speech, the Settings engine choice and the Settings cloud switches
/// decide as before. When STT1 is a Cohere or cloud model, the pick decides
/// for that run.
nonisolated enum SpeechRecognitionSTT1EngineRoute: Equatable, Sendable {
    /// Apple Speech or a Whisper model (or nothing): Settings decides.
    case settingsDecide
    /// The Cohere checkpoint rides the Apple-path run, armed by its run gate.
    case cohere(CohereTranscribeModelID)
    /// A user-key cloud provider: send prompt, then the armed cloud run.
    case userKeyCloud(CloudSTTProvider)
    /// Deepgram through the relay, with its own per-send confirmation.
    case deepgramRelay

    static func route(forSTT1 modelID: WhisperRecognitionModelID?) -> SpeechRecognitionSTT1EngineRoute {
        guard let modelID else { return .settingsDecide }
        switch modelID.engineKind {
        case .systemManaged, .whisperKit:
            return .settingsDecide
        case let .cohere(id):
            return .cohere(id)
        case let .cloud(engine):
            if let provider = engine.userKeyProvider { return .userKeyCloud(provider) }
            return .deepgramRelay
        }
    }

    /// The engine preference the run plan is built from. A Deepgram pick pins
    /// Deepgram for the run. A Cohere or user-key cloud pick starts through
    /// the on-device entry (that is where its armed run is consumed), so a
    /// Settings pin to Deepgram does not take the run away from the pick.
    func effectivePreference(
        settings: EditorInterfaceSettings.SpeechRecognitionEngine
    ) -> EditorInterfaceSettings.SpeechRecognitionEngine {
        switch self {
        case .settingsDecide:
            return settings
        case .deepgramRelay:
            return .deepgram
        case .cohere, .userKeyCloud:
            return settings == .deepgram ? .auto : settings
        }
    }
}

extension SpeechRecognitionInstalledModelResolution {
    /// The Apple Speech or Whisper model a run executes when it has to run on
    /// the device while STT1 holds a Cohere or cloud model: the send was
    /// declined, the engine failed and the run starts again, or the caller is
    /// one that never uses those engines.
    ///
    /// The user's own second pick comes first when it can run on the device;
    /// otherwise the launch default (best downloaded Whisper model, else
    /// Apple Speech). `nil` when nothing on the device can run.
    static func onDeviceExecutionModelID(
        order: [WhisperRecognitionModelID],
        installedModelIDs: Set<WhisperRecognitionModelID>,
        appleSpeechEnabled: Bool
    ) -> WhisperRecognitionModelID? {
        let picked = SpeechRecognitionModelSlotOrderPolicy.normalized(order).first { modelID in
            !modelID.isOptionalEngine && isReady(
                modelID,
                installedModelIDs: installedModelIDs,
                appleSpeechEnabled: appleSpeechEnabled
            )
        }
        return picked ?? launchDefaultOrder(
            installedModelIDs: installedModelIDs,
            appleSpeechEnabled: appleSpeechEnabled
        ).first
    }
}
