@preconcurrency import AVFoundation
import Foundation

/// Immutable concurrency boundary for Photos/player assets that do not have a
/// stable file URL. Create it synchronously on the asset's owner, then pass the
/// box to the analyzer. The decoder confines the wrapped AVAsset and its reader
/// to one analysis task; callers must not mutate an AVMutableAsset concurrently.
public final class CutAnalysisAssetSource: @unchecked Sendable {
    let asset: AVAsset
    public let metadata: CutAnalysisSourceMetadata?

    public init(asset: AVAsset, metadata: CutAnalysisSourceMetadata) {
        self.asset = asset
        self.metadata = metadata
    }

    init(asset: AVAsset, metadata: CutAnalysisSourceMetadata?) {
        self.asset = asset
        self.metadata = metadata
    }
}

public struct TaptionCutAnalyzer: Sendable {
    public let profile: CutAnalysisProfile
    public let resourcePolicy: CutAnalysisResourcePolicy
    let engineOptions: CutAnalysisEngineOptions

    @_spi(Tuning)
    public init(
        profileURL: URL?,
        resourcePolicy: CutAnalysisResourcePolicy = .mobileDefault,
        engineOptions: CutAnalysisEngineOptions
    ) throws {
        profile = if let profileURL {
            try CutAnalysisProfile.load(from: profileURL)
        } else {
            try CutAnalysisProfile.bundled()
        }
        self.resourcePolicy = resourcePolicy
        self.engineOptions = engineOptions
    }

    @_spi(Tuning)
    public init(
        profile: CutAnalysisProfile,
        resourcePolicy: CutAnalysisResourcePolicy = .mobileDefault
    ) throws {
        try profile.validate()
        self.profile = profile
        self.resourcePolicy = resourcePolicy
        engineOptions = .shipping
    }

    public init(
        resourcePolicy: CutAnalysisResourcePolicy = .mobileDefault
    ) throws {
        profile = try CutAnalysisProfile.bundled()
        self.resourcePolicy = resourcePolicy
        engineOptions = .shipping
    }

    @_spi(Tuning)
    public init(
        profileURL: URL? = nil,
        resourcePolicy: CutAnalysisResourcePolicy = .mobileDefault
    ) throws {
        profile = if let profileURL {
            try CutAnalysisProfile.load(from: profileURL)
        } else {
            try CutAnalysisProfile.bundled()
        }
        self.resourcePolicy = resourcePolicy
        engineOptions = .shipping
    }

    public func prepare(
        videoURL: URL,
        progress: CutAnalysisProgressHandler? = nil,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) async throws -> CutAnalysisFeatureCache {
        try await prepare(
            source: CutAnalysisAssetSource(asset: AVURLAsset(url: videoURL), metadata: nil),
            preparedLevel: nil,
            progress: progress,
            cancellationToken: cancellationToken
        )
    }

    @_spi(Tuning)
    public func prepare(
        videoURL: URL,
        level: CutAnalysisLevel,
        progress: CutAnalysisProgressHandler? = nil,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) async throws -> CutAnalysisFeatureCache {
        try await prepare(
            source: CutAnalysisAssetSource(asset: AVURLAsset(url: videoURL), metadata: nil),
            preparedLevel: level,
            progress: progress,
            cancellationToken: cancellationToken
        )
    }

    public func prepare(
        source: CutAnalysisAssetSource,
        progress: CutAnalysisProgressHandler? = nil,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) async throws -> CutAnalysisFeatureCache {
        try await CutAnalysisFeatureDecoder.decode(
            source: source,
            resourcePolicy: resourcePolicy,
            preparedLevel: nil,
            engineOptions: engineOptions,
            progress: progress,
            cancellationToken: cancellationToken
        )
    }

    @_spi(Tuning)
    public func prepare(
        source: CutAnalysisAssetSource,
        level: CutAnalysisLevel,
        progress: CutAnalysisProgressHandler? = nil,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) async throws -> CutAnalysisFeatureCache {
        try await prepare(
            source: source,
            preparedLevel: level,
            progress: progress,
            cancellationToken: cancellationToken
        )
    }

    public func analyze(
        prepared cache: CutAnalysisFeatureCache,
        level: CutAnalysisLevel,
        progress: CutAnalysisProgressHandler? = nil,
        boundaryResolved: CutBoundaryResolvedHandler? = nil,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) async throws -> CutAnalysisResult {
        try await analyze(
            prepared: cache,
            level: level,
            progress: progress,
            boundaryResolved: boundaryResolved,
            cancellationToken: cancellationToken,
            tuningTelemetry: nil
        )
    }

    private func analyze(
        prepared cache: CutAnalysisFeatureCache,
        level: CutAnalysisLevel,
        progress: CutAnalysisProgressHandler?,
        boundaryResolved: CutBoundaryResolvedHandler?,
        cancellationToken: CutAnalysisCancellationToken,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector?
    ) async throws -> CutAnalysisResult {
        try cancellationToken.throwIfCancelled()
        if let preparedLevel = cache.preparedLevel, preparedLevel != level {
            throw CutAnalysisError.insufficientFeatureCache(
                preparedLevel: preparedLevel.rawValue,
                requestedLevel: level.rawValue
            )
        }
        let started = ProcessInfo.processInfo.systemUptime
        let detection = try await CutBoundaryDetector.detect(
            cache: cache,
            level: level,
            profile: profile,
            progress: progress,
            boundaryResolved: boundaryResolved,
            cancellationToken: cancellationToken,
            tuningTelemetry: tuningTelemetry
        )
        try cancellationToken.throwIfCancelled()
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        progress?(
            CutAnalysisProgress(
                stage: .complete,
                completedUnits: detection.boundaries.count,
                totalUnits: detection.boundaries.count
            )
        )
        return CutAnalysisResult(
            level: level,
            sourceFPS: cache.sourceFPS,
            totalFrames: cache.totalFrames,
            decodedFrameCount: cache.decodedFrameCount,
            candidateCount: detection.candidateCount,
            verifiedCount: detection.boundaries.count,
            rejectedCount: max(0, detection.candidateCount - detection.boundaries.count),
            boundaries: detection.boundaries,
            decodeSeconds: cache.decodeSeconds,
            featureExtractionSeconds: cache.featureExtractionSeconds,
            candidateSeconds: detection.candidateSeconds,
            refinementSeconds: detection.refinementSeconds,
            verificationSeconds: detection.verificationSeconds,
            analysisSeconds: elapsed
        )
    }

    @_spi(Tuning)
    public func analyzeWithTuningTelemetry(
        videoURL: URL,
        level: CutAnalysisLevel,
        progress: CutAnalysisProgressHandler? = nil,
        boundaryResolved: CutBoundaryResolvedHandler? = nil,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) async throws -> CutAnalysisTuningRun {
        let started = ProcessInfo.processInfo.systemUptime
        let tuningTelemetry = CutAnalysisTuningTelemetryCollector(
            startedUptime: started
        )
        let cache = try await prepare(
            source: CutAnalysisAssetSource(asset: AVURLAsset(url: videoURL), metadata: nil),
            preparedLevel: level,
            progress: progress,
            cancellationToken: cancellationToken,
            tuningTelemetry: tuningTelemetry
        )
        let result = try await analyze(
            prepared: cache,
            level: level,
            progress: progress,
            boundaryResolved: boundaryResolved ?? { _, _ in },
            cancellationToken: cancellationToken,
            tuningTelemetry: tuningTelemetry
        )
        return CutAnalysisTuningRun(
            result: result,
            telemetry: tuningTelemetry.snapshot(
                cacheBytes: cache.estimatedCacheBytes,
                totalWallSeconds: ProcessInfo.processInfo.systemUptime - started
            )
        )
    }

    @_spi(Tuning)
    public func analyzeWithTuningTelemetry(
        prepared cache: CutAnalysisFeatureCache,
        level: CutAnalysisLevel,
        progress: CutAnalysisProgressHandler? = nil,
        boundaryResolved: CutBoundaryResolvedHandler? = nil,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) async throws -> CutAnalysisTuningRun {
        let started = ProcessInfo.processInfo.systemUptime
        let tuningTelemetry = CutAnalysisTuningTelemetryCollector(
            startedUptime: started
        )
        let result = try await analyze(
            prepared: cache,
            level: level,
            progress: progress,
            boundaryResolved: boundaryResolved ?? { _, _ in },
            cancellationToken: cancellationToken,
            tuningTelemetry: tuningTelemetry
        )
        return CutAnalysisTuningRun(
            result: result,
            telemetry: tuningTelemetry.snapshot(
                cacheBytes: cache.estimatedCacheBytes,
                totalWallSeconds: ProcessInfo.processInfo.systemUptime - started
            )
        )
    }

    public func analyze(
        videoURL: URL,
        level: CutAnalysisLevel,
        progress: CutAnalysisProgressHandler? = nil,
        boundaryResolved: CutBoundaryResolvedHandler? = nil,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) async throws -> CutAnalysisResult {
        let cache = try await prepare(
            source: CutAnalysisAssetSource(asset: AVURLAsset(url: videoURL), metadata: nil),
            preparedLevel: level,
            progress: progress,
            cancellationToken: cancellationToken
        )
        return try await analyze(
            prepared: cache,
            level: level,
            progress: progress,
            boundaryResolved: boundaryResolved,
            cancellationToken: cancellationToken
        )
    }

    public func analyze(
        source: CutAnalysisAssetSource,
        level: CutAnalysisLevel,
        progress: CutAnalysisProgressHandler? = nil,
        boundaryResolved: CutBoundaryResolvedHandler? = nil,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) async throws -> CutAnalysisResult {
        let cache = try await prepare(
            source: source,
            preparedLevel: level,
            progress: progress,
            cancellationToken: cancellationToken
        )
        return try await analyze(
            prepared: cache,
            level: level,
            progress: progress,
            boundaryResolved: boundaryResolved,
            cancellationToken: cancellationToken
        )
    }

    @_spi(Tuning)
    public func transitionDiagnostics(
        prepared cache: CutAnalysisFeatureCache,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) throws -> [CutAnalysisTransitionDiagnostic] {
        try transitionDiagnostics(
            prepared: cache,
            includesGradualTransitions: true,
            cancellationToken: cancellationToken
        )
    }

    @_spi(Tuning)
    public func transitionDiagnostics(
        prepared cache: CutAnalysisFeatureCache,
        includesGradualTransitions: Bool,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) throws -> [CutAnalysisTransitionDiagnostic] {
        if let preparedLevel = cache.preparedLevel,
           preparedLevel.rawValue != 10 {
            throw CutAnalysisError.insufficientFeatureCache(
                preparedLevel: preparedLevel.rawValue,
                requestedLevel: 10
            )
        }
        return try CutBoundaryDetector.transitionDiagnostics(
            cache: cache,
            includesGradualTransitions: includesGradualTransitions,
            cancellationToken: cancellationToken
        )
    }

    @_spi(Tuning)
    public func incompleteTransitionDiagnosticsForEvaluation(
        prepared cache: CutAnalysisFeatureCache,
        includesGradualTransitions: Bool,
        cancellationToken: CutAnalysisCancellationToken = CutAnalysisCancellationToken()
    ) throws -> [CutAnalysisTransitionDiagnostic] {
        try CutBoundaryDetector.transitionDiagnostics(
            cache: cache,
            includesGradualTransitions: includesGradualTransitions,
            cancellationToken: cancellationToken
        )
    }

    private func prepare(
        source: CutAnalysisAssetSource,
        preparedLevel: CutAnalysisLevel?,
        progress: CutAnalysisProgressHandler?,
        cancellationToken: CutAnalysisCancellationToken,
        tuningTelemetry: CutAnalysisTuningTelemetryCollector? = nil
    ) async throws -> CutAnalysisFeatureCache {
        try await CutAnalysisFeatureDecoder.decode(
            source: source,
            resourcePolicy: resourcePolicy,
            preparedLevel: preparedLevel,
            engineOptions: engineOptions,
            progress: progress,
            cancellationToken: cancellationToken,
            tuningTelemetry: tuningTelemetry
        )
    }

}
