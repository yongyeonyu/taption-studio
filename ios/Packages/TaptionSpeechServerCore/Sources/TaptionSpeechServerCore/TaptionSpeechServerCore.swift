import Foundation
import TaptionCoreEngine

public struct TaptionSpeechServerRequest: Codable, Equatable, Sendable {
    public let jobID: String
    public let mediaURL: URL
    public let durationSeconds: Double
    public let sourceFPS: Double
    public let requestedLanguage: String?
    public let modelID: String
    public let preprocessingMode: String
    public let windowStrategyID: String

    public init(
        jobID: String,
        mediaURL: URL,
        durationSeconds: Double,
        sourceFPS: Double,
        requestedLanguage: String? = nil,
        modelID: String,
        preprocessingMode: String,
        windowStrategyID: String
    ) {
        self.jobID = jobID
        self.mediaURL = mediaURL
        self.durationSeconds = durationSeconds
        self.sourceFPS = sourceFPS
        self.requestedLanguage = requestedLanguage
        self.modelID = modelID
        self.preprocessingMode = preprocessingMode
        self.windowStrategyID = windowStrategyID
    }

    public func validated() throws -> Self {
        guard !jobID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !mediaURL.path.isEmpty,
              durationSeconds.isFinite,
              durationSeconds > 0,
              sourceFPS.isFinite,
              sourceFPS > 0,
              !modelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !preprocessingMode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !windowStrategyID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw TaptionSpeechServerError.invalidRequest
        }
        return self
    }
}

public struct TaptionSpeechServerVADResult: Codable, Equatable, Sendable {
    public let speechRanges: [TaptionSpeechServerTimeRange]
    public let provenance: TaptionSpeechAnalysisProvenance

    public init(
        speechRanges: [TaptionSpeechServerTimeRange],
        provenance: TaptionSpeechAnalysisProvenance
    ) {
        self.speechRanges = speechRanges
        self.provenance = provenance
    }
}

public struct TaptionSpeechServerRecognitionResult: Codable, Equatable, Sendable {
    public let drafts: [TaptionSpeechServerCue]
    public let provenance: TaptionSpeechAnalysisProvenance

    public init(
        drafts: [TaptionSpeechServerCue],
        provenance: TaptionSpeechAnalysisProvenance
    ) {
        self.drafts = drafts
        self.provenance = provenance
    }
}

public struct TaptionSpeechServerTimeRange: Codable, Equatable, Sendable {
    public let startSeconds: Double
    public let endSeconds: Double

    public init(startSeconds: Double, endSeconds: Double) {
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
    }
}

public struct TaptionSpeechServerCue: Codable, Equatable, Sendable {
    public let stableID: String
    public let startFrame: Int
    public let endFrameExclusive: Int
    public let text: String
    public let speakerID: String?

    public init(
        stableID: String,
        startFrame: Int,
        endFrameExclusive: Int,
        text: String,
        speakerID: String? = nil
    ) {
        self.stableID = stableID
        self.startFrame = max(0, startFrame)
        self.endFrameExclusive = max(self.startFrame + 1, endFrameExclusive)
        self.text = text
        self.speakerID = speakerID
    }

    /// Creates the server DTO using Studio's shared frame quantizer.
    public init(
        stableID: String,
        startSeconds: Double,
        endSeconds: Double,
        fps: Double,
        text: String,
        speakerID: String? = nil
    ) throws {
        guard let interval = SubtitleCueFrameSchedule.interval(
            startSeconds: startSeconds,
            endSeconds: endSeconds,
            fps: fps
        ) else {
            throw TaptionSpeechServerError.invalidCueTiming
        }
        self.init(
            stableID: stableID,
            startFrame: interval.startFrame,
            endFrameExclusive: interval.endFrameExclusive,
            text: text,
            speakerID: speakerID
        )
    }
}

public struct TaptionSpeechAnalysisComponent: Codable, Equatable, Sendable {
    public let role: String
    public let engineID: String
    public let engineVersion: String
    public let modelID: String?
    public let modelVersion: String?
    public let artifactSHA256: String?
    public let codeLicense: String?
    public let modelLicense: String?
    public let source: String?

    public init(
        role: String,
        engineID: String,
        engineVersion: String,
        modelID: String? = nil,
        modelVersion: String? = nil,
        artifactSHA256: String? = nil,
        codeLicense: String? = nil,
        modelLicense: String? = nil,
        source: String? = nil
    ) {
        self.role = role
        self.engineID = engineID
        self.engineVersion = engineVersion
        self.modelID = modelID
        self.modelVersion = modelVersion
        self.artifactSHA256 = artifactSHA256
        self.codeLicense = codeLicense
        self.modelLicense = modelLicense
        self.source = source
    }
}

public struct TaptionSpeechAnalysisParameter: Codable, Equatable, Sendable {
    public let key: String
    public let value: String

    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}

public struct TaptionSpeechAnalysisProvenance: Codable, Equatable, Sendable {
    public static let schema = "taption.speech_analysis_provenance.v1"

    public let schemaVersion: String
    public let purpose: String
    public let strategyID: String
    public let strategyVersion: String
    public let generatedByCommitSHA: String
    public let timingDomain: String
    public let sourceFPS: Double?
    public let components: [TaptionSpeechAnalysisComponent]
    public let parameters: [TaptionSpeechAnalysisParameter]

    public init(
        purpose: String,
        strategyID: String,
        strategyVersion: String,
        generatedByCommitSHA: String,
        timingDomain: String,
        sourceFPS: Double? = nil,
        components: [TaptionSpeechAnalysisComponent],
        parameters: [TaptionSpeechAnalysisParameter] = []
    ) {
        self.schemaVersion = Self.schema
        self.purpose = purpose
        self.strategyID = strategyID
        self.strategyVersion = strategyVersion
        self.generatedByCommitSHA = generatedByCommitSHA
        self.timingDomain = timingDomain
        self.sourceFPS = sourceFPS
        self.components = components.sorted { $0.role < $1.role }
        self.parameters = parameters.sorted { $0.key < $1.key }
    }

    public var cacheKeyComponent: String {
        let componentKey = components.map {
            [$0.role, $0.engineID, $0.engineVersion, $0.modelID ?? "", $0.modelVersion ?? "", $0.artifactSHA256 ?? ""].joined(separator: ":")
        }.joined(separator: "|")
        let parameterKey = parameters.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
        return [schemaVersion, purpose, strategyID, strategyVersion, generatedByCommitSHA, timingDomain, componentKey, parameterKey].joined(separator: "|")
    }

    public func validated() throws -> Self {
        guard schemaVersion == Self.schema,
              !purpose.isEmpty,
              !strategyID.isEmpty,
              !strategyVersion.isEmpty,
              !generatedByCommitSHA.isEmpty,
              !timingDomain.isEmpty,
              !components.isEmpty
        else {
            throw TaptionSpeechServerError.invalidProvenance
        }
        return self
    }
}

public enum TaptionSpeechServerStage: String, Codable, Equatable, Sendable {
    case vad
    case whisper
    case packagingAndRefinement
    case completed
}

public struct TaptionSpeechServerProgress: Equatable, Sendable {
    public let stage: TaptionSpeechServerStage
    public let fraction: Double

    public init(stage: TaptionSpeechServerStage, fraction: Double) {
        self.stage = stage
        self.fraction = min(max(fraction, 0), 1)
    }
}

public struct TaptionSpeechServerResult: Codable, Equatable, Sendable {
    public let cues: [TaptionSpeechServerCue]
    public let provenances: [TaptionSpeechAnalysisProvenance]

    public init(
        cues: [TaptionSpeechServerCue],
        provenances: [TaptionSpeechAnalysisProvenance]
    ) {
        self.cues = cues
        self.provenances = provenances
    }
}

public protocol TaptionSpeechServerRouteAdapter: Sendable {
    func runVAD(request: TaptionSpeechServerRequest) async throws -> TaptionSpeechServerVADResult
    func runWhisper(
        request: TaptionSpeechServerRequest,
        vad: TaptionSpeechServerVADResult
    ) async throws -> TaptionSpeechServerRecognitionResult
    func packageAndRefine(
        request: TaptionSpeechServerRequest,
        vad: TaptionSpeechServerVADResult,
        recognition: TaptionSpeechServerRecognitionResult
    ) async throws -> TaptionSpeechServerResult
}

public actor TaptionSpeechServerPipeline {
    private let route: any TaptionSpeechServerRouteAdapter

    public init(route: any TaptionSpeechServerRouteAdapter) {
        self.route = route
    }

    public func run(
        request: TaptionSpeechServerRequest,
        progress: (@Sendable (TaptionSpeechServerProgress) -> Void)? = nil
    ) async throws -> TaptionSpeechServerResult {
        let request = try request.validated()
        try Task.checkCancellation()

        progress?(TaptionSpeechServerProgress(stage: .vad, fraction: 0))
        let vad = try await route.runVAD(request: request)
        _ = try vad.provenance.validated()
        progress?(TaptionSpeechServerProgress(stage: .vad, fraction: 1))
        try Task.checkCancellation()

        progress?(TaptionSpeechServerProgress(stage: .whisper, fraction: 0))
        let recognition = try await route.runWhisper(request: request, vad: vad)
        _ = try recognition.provenance.validated()
        progress?(TaptionSpeechServerProgress(stage: .whisper, fraction: 1))
        try Task.checkCancellation()

        progress?(TaptionSpeechServerProgress(stage: .packagingAndRefinement, fraction: 0))
        let result = try await route.packageAndRefine(request: request, vad: vad, recognition: recognition)
        guard !result.cues.isEmpty else { throw TaptionSpeechServerError.emptyOutput }
        for provenance in result.provenances {
            _ = try provenance.validated()
        }
        progress?(TaptionSpeechServerProgress(stage: .packagingAndRefinement, fraction: 1))
        progress?(TaptionSpeechServerProgress(stage: .completed, fraction: 1))
        return result
    }
}

public enum TaptionSpeechServerError: Error, Equatable, Sendable {
    case invalidRequest
    case invalidCueTiming
    case invalidProvenance
    case emptyOutput
    case runtimeAdapterUnavailable
}
