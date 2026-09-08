import Foundation
import Combine

nonisolated enum AudioEnhancementRequestedEngineID: String, CaseIterable, Codable, Hashable, Sendable {
    case webRTCAudioProcessing = "webrtc-audio-processing"
    case taptionClearVoice = "taption-clear-voice"

    var runtimeID: AudioEnhancementEngineID {
        switch self {
        case .webRTCAudioProcessing:
            return .webRTCAudioProcessing
        case .taptionClearVoice:
            return .taptionClearVoice
        }
    }

    init(runtimeID: AudioEnhancementEngineID) {
        switch runtimeID {
        case .webRTCAudioProcessing:
            self = .webRTCAudioProcessing
        case .taptionClearVoice:
            self = .taptionClearVoice
        }
    }
}

nonisolated struct AudioEnhancementFeatureRun: Equatable, Sendable {
    let generationID: UUID
    let requestedEngine: AudioEnhancementRequestedEngineID
}

nonisolated enum AudioEnhancementFeaturePhase: Equatable, Sendable {
    case idle
    case running(AudioEnhancementFeatureRun)
    case ready(AudioEnhancementFeatureRun, derivativeID: String)
    case applied(AudioEnhancementFeatureRun, derivativeID: String)
    case cancelled(AudioEnhancementFeatureRun)
}

nonisolated enum AudioEnhancementComparison: String, CaseIterable, Sendable {
    case original
    case enhanced
}

nonisolated struct AudioEnhancementFeatureState: Equatable, Sendable {
    var pipeline = AudioEnhancementPipelineSettings()
    var comparison: AudioEnhancementComparison = .original
    var isEnabled = false
    var requestedEngine: AudioEnhancementRequestedEngineID = .webRTCAudioProcessing
    var phase: AudioEnhancementFeaturePhase = .idle
    var activeDerivativeID: String?
    var resultMetadata: AudioEnhancementDerivativeMetadata? = nil

    var resultMatchesPipeline: Bool {
        resultMetadata?.settings.pipeline.map { $0 == pipeline } ?? true
    }
}

nonisolated enum AudioEnhancementFeatureError: Error, Equatable {
    case engineUnavailable(AudioEnhancementRequestedEngineID)
    case invalidTransition
    case staleGeneration
    case invalidDerivativeID
}

@MainActor
final class AudioEnhancementFeatureCoordinator: ObservableObject {
    @Published private(set) var state: AudioEnhancementFeatureState
    private let availableEngines: Set<AudioEnhancementRequestedEngineID>
    private let preferences: UserDefaults?
    private static let pipelineKey = "audioEnhancement.pipeline.v1"

    init(
        state: AudioEnhancementFeatureState = .init(),
        preferences: UserDefaults? = nil,
        availableEngines: Set<AudioEnhancementRequestedEngineID> = [
            .webRTCAudioProcessing,
            .taptionClearVoice
        ]
    ) {
        self.state = state
        self.availableEngines = availableEngines
        self.preferences = preferences
        if let data = preferences?.data(forKey: Self.pipelineKey),
           let pipeline = try? JSONDecoder().decode(AudioEnhancementPipelineSettings.self, from: data) {
            self.state.pipeline = pipeline
        }
    }

    func setPipeline(_ pipeline: AudioEnhancementPipelineSettings) {
        guard pipeline.isValid else { return }
        if case .running = state.phase { return }
        state.pipeline = pipeline
        if let data = try? JSONEncoder().encode(pipeline) {
            preferences?.set(data, forKey: Self.pipelineKey)
        }
    }

    func selectEngine(_ engine: AudioEnhancementRequestedEngineID) {
        state.requestedEngine = engine
    }

    func setComparison(_ comparison: AudioEnhancementComparison) {
        state.comparison = comparison
    }

    @discardableResult
    func beginRun(settings: AudioEnhancementSettings? = nil) throws -> AudioEnhancementFeatureRun {
        if let pipeline = settings?.pipeline {
            guard settings?.isValid == true else { throw AudioEnhancementFeatureError.invalidTransition }
            let engines = pipeline.enabledStages.map { AudioEnhancementRequestedEngineID(runtimeID: $0.engine) }
            guard !engines.isEmpty else { throw AudioEnhancementFeatureError.invalidTransition }
            for engine in engines where !availableEngines.contains(engine) {
                throw AudioEnhancementFeatureError.engineUnavailable(engine)
            }
            state.pipeline = pipeline
        }
        let requestedEngine = settings.map { AudioEnhancementRequestedEngineID(runtimeID: $0.engine) }
            ?? state.requestedEngine
        guard availableEngines.contains(requestedEngine) else {
            throw AudioEnhancementFeatureError.engineUnavailable(requestedEngine)
        }
        state.requestedEngine = requestedEngine

        let run = AudioEnhancementFeatureRun(
            generationID: UUID(),
            requestedEngine: requestedEngine
        )
        state.comparison = .original
        state.isEnabled = false
        state.activeDerivativeID = nil
        state.resultMetadata = nil
        state.phase = .running(run)
        return run
    }

    func finishRun(
        _ run: AudioEnhancementFeatureRun,
        derivativeID: String,
        metadata: AudioEnhancementDerivativeMetadata? = nil
    ) throws {
        guard !derivativeID.isEmpty else {
            throw AudioEnhancementFeatureError.invalidDerivativeID
        }
        guard case .running(let currentRun) = state.phase else {
            throw AudioEnhancementFeatureError.staleGeneration
        }
        guard currentRun == run else {
            throw AudioEnhancementFeatureError.staleGeneration
        }
        state.resultMetadata = metadata
        state.phase = .ready(run, derivativeID: derivativeID)
    }

    func apply(generationID: UUID) throws {
        guard state.resultMatchesPipeline else { throw AudioEnhancementFeatureError.invalidTransition }
        guard case .ready(let run, let derivativeID) = state.phase else {
            throw AudioEnhancementFeatureError.invalidTransition
        }
        guard run.generationID == generationID else {
            throw AudioEnhancementFeatureError.staleGeneration
        }
        state.activeDerivativeID = derivativeID
        state.isEnabled = true
        state.comparison = .enhanced
        state.phase = .applied(run, derivativeID: derivativeID)
    }

    func cancel(generationID: UUID) throws {
        guard case .running(let run) = state.phase else {
            throw AudioEnhancementFeatureError.invalidTransition
        }
        guard run.generationID == generationID else {
            throw AudioEnhancementFeatureError.staleGeneration
        }
        state.phase = .cancelled(run)
    }

    func bypass() {
        state.comparison = .original
        state.isEnabled = false
        state.activeDerivativeID = nil
        state.resultMetadata = nil
        state.phase = .idle
    }

    /// Clears the runtime selection when a persisted derivative cannot be
    /// composed for playback. The project manifest remains untouched; this
    /// only prevents stale enabled state from leaking into the next route.
    func clearPlaybackSelection() {
        state.comparison = .original
        state.isEnabled = false
        state.activeDerivativeID = nil
        state.resultMetadata = nil
        state.phase = .idle
    }

    /// Hydrates the presentation state from a validated project manifest when
    /// an already-applied derivative is reopened. Reopen never starts a new
    /// processing run; it only reflects the persisted active selection.
    func restorePersistedSelection(
        engine: AudioEnhancementRequestedEngineID,
        selection: AudioEnhancementAssetStore.Selection,
        derivativeID: String?,
        metadata: AudioEnhancementDerivativeMetadata? = nil
    ) {
        state.requestedEngine = engine
        state.activeDerivativeID = selection == .enhanced ? derivativeID : nil
        state.resultMetadata = selection == .enhanced ? metadata : nil
        state.isEnabled = selection == .enhanced && derivativeID?.isEmpty == false
        state.comparison = state.isEnabled ? .enhanced : .original
        guard state.isEnabled, let derivativeID else {
            state.phase = .idle
            return
        }
        let run = AudioEnhancementFeatureRun(
            generationID: UUID(),
            requestedEngine: engine
        )
        state.phase = .applied(run, derivativeID: derivativeID)
    }
}
