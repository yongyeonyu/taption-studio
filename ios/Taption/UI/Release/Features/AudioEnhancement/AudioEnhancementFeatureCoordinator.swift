import Foundation

nonisolated enum AudioEnhancementRequestedEngineID: String, CaseIterable, Codable, Hashable, Sendable {
    case webRTCAudioProcessing = "webrtc-audio-processing"
    case taptionClearVoice = "taption-clear-voice"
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

nonisolated struct AudioEnhancementFeatureState: Equatable, Sendable {
    var isEnabled = false
    var requestedEngine: AudioEnhancementRequestedEngineID = .webRTCAudioProcessing
    var phase: AudioEnhancementFeaturePhase = .idle
    var activeDerivativeID: String?
}

nonisolated enum AudioEnhancementFeatureError: Error, Equatable {
    case engineUnavailable(AudioEnhancementRequestedEngineID)
    case invalidTransition
    case staleGeneration
    case invalidDerivativeID
}

@MainActor
final class AudioEnhancementFeatureCoordinator {
    private(set) var state: AudioEnhancementFeatureState
    private let availableEngines: Set<AudioEnhancementRequestedEngineID>

    init(
        state: AudioEnhancementFeatureState = .init(),
        availableEngines: Set<AudioEnhancementRequestedEngineID> = [.webRTCAudioProcessing]
    ) {
        self.state = state
        self.availableEngines = availableEngines
    }

    func selectEngine(_ engine: AudioEnhancementRequestedEngineID) {
        state.requestedEngine = engine
    }

    @discardableResult
    func beginRun() throws -> AudioEnhancementFeatureRun {
        let requestedEngine = state.requestedEngine
        guard availableEngines.contains(requestedEngine) else {
            throw AudioEnhancementFeatureError.engineUnavailable(requestedEngine)
        }

        let run = AudioEnhancementFeatureRun(
            generationID: UUID(),
            requestedEngine: requestedEngine
        )
        state.phase = .running(run)
        return run
    }

    func finishRun(_ run: AudioEnhancementFeatureRun, derivativeID: String) throws {
        guard !derivativeID.isEmpty else {
            throw AudioEnhancementFeatureError.invalidDerivativeID
        }
        guard case .running(let currentRun) = state.phase else {
            throw AudioEnhancementFeatureError.staleGeneration
        }
        guard currentRun == run else {
            throw AudioEnhancementFeatureError.staleGeneration
        }
        state.phase = .ready(run, derivativeID: derivativeID)
    }

    func apply(generationID: UUID) throws {
        guard case .ready(let run, let derivativeID) = state.phase else {
            throw AudioEnhancementFeatureError.invalidTransition
        }
        guard run.generationID == generationID else {
            throw AudioEnhancementFeatureError.staleGeneration
        }
        state.activeDerivativeID = derivativeID
        state.isEnabled = true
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
        state.isEnabled = false
    }
}
