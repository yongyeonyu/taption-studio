import Foundation

/// Orchestrates a diarization pass: resolve the installed model, run the engine,
/// map turns onto subtitle segments (J2). Reusable by both the post-STT auto hook
/// and the manual "apply to existing subtitles" menu.
///
/// Non-fatal by design — every failure resolves to an `Outcome` the caller can
/// surface without disrupting editing. With the placeholder engine it returns
/// `.engineUnavailable`, so the feature is inert until FluidAudio is linked.
struct SpeakerDiarizationCoordinator: Sendable {
    let engine: SpeakerDiarizationEngine
    /// Storage root for installed models (injectable for tests).
    let baseURL: URL
    /// Descriptor resolver (injectable for tests; defaults to the catalog).
    let resolveDescriptor: @Sendable (DiarizationModelID) -> DiarizationModelDescriptor?

    init(
        engine: SpeakerDiarizationEngine = UnavailableSpeakerDiarizationEngine(),
        baseURL: URL? = nil,
        resolveDescriptor: @escaping @Sendable (DiarizationModelID) -> DiarizationModelDescriptor? = {
            DiarizationModelCatalog.descriptor(for: $0)
        }
    ) {
        self.engine = engine
        self.baseURL = baseURL ?? DiarizationModelStorage.baseURL(fileManager: .default)
        self.resolveDescriptor = resolveDescriptor
    }

    enum Outcome: Equatable, Sendable {
        case applied(segments: [SubtitleSegment], speakerCount: Int)
        case engineUnavailable
        case modelNotInstalled
        case noTurns
        case failed(String)
    }

    func diarize(
        segments: [SubtitleSegment],
        audioURL: URL,
        modelID: DiarizationModelID
    ) async -> Outcome {
        let modelDirectoryURL = DiarizationModelStorage.modelDirectoryURL(
            for: modelID,
            baseURL: baseURL
        )
        guard let descriptor = resolveDescriptor(modelID),
              DiarizationModelStorage.isCompleteModelDirectory(
                  modelDirectoryURL,
                  descriptor: descriptor,
                  fileManager: .default
              ) else {
            return .modelNotInstalled
        }

        do {
            let turns = try await engine.diarize(
                audioURL: audioURL,
                modelDirectoryURL: modelDirectoryURL
            )
            guard !turns.isEmpty else { return .noTurns }
            let updated = SpeakerDiarizationAssignmentMapper.assignSpeakers(
                to: segments,
                turns: turns
            )
            let speakerCount = Set(turns.map(\.speakerIndex)).count
            return .applied(segments: updated, speakerCount: speakerCount)
        } catch SpeakerDiarizationEngineError.engineUnavailable {
            return .engineUnavailable
        } catch {
            return .failed(String(describing: error))
        }
    }
}
