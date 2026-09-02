import AVFoundation
import Foundation
@_spi(Tuning) import TaptionCutAnalysisKit

/// Compile-only external-client fixture for the frozen XCFramework contract.
/// The seal script typechecks this file against each binary slice, never the
/// local package module or a test-only import. The app-owned tuning SPI is
/// compiled here because the shipping adapter consumes its diagnostics.
func verifyTaptionCutAnalysisKitBinaryConsumer(videoURL: URL) async throws {
    let level = try CutAnalysisLevel(validating: 0)
    let profile = try CutAnalysisProfile.bundled()
    let resourcePolicy = CutAnalysisResourcePolicy(maximumCachedFrames: 3_000)
    let analyzer = try TaptionCutAnalyzer(resourcePolicy: resourcePolicy)
    let cancellationToken = CutAnalysisCancellationToken()
    let metadata = CutAnalysisSourceMetadata(
        sourceFPS: 30,
        totalFrames: 300,
        durationSeconds: 10
    )
    let source = CutAnalysisAssetSource(
        asset: AVURLAsset(url: videoURL),
        metadata: metadata
    )

    let prepared = try await analyzer.prepare(
        source: source,
        cancellationToken: cancellationToken
    )
    let result = try await analyzer.analyze(
        prepared: prepared,
        level: level,
        progress: { progress in
            _ = progress.stage
            _ = progress.fractionCompleted
        },
        boundaryResolved: { boundary, index in
            _ = boundary.frame
            _ = boundary.timeSeconds
            _ = boundary.kind
            _ = boundary.score
            _ = boundary.minimumLevel
            _ = index
        },
        cancellationToken: cancellationToken
    )
    let diagnostics = try analyzer.transitionDiagnostics(
        prepared: prepared,
        includesGradualTransitions: false,
        cancellationToken: cancellationToken
    )

    _ = CutAnalysisLevel.allowedRange
    _ = CutAnalysisLevel.allCases
    _ = CutBoundaryKind.allCases
    _ = CutDetectorKind.allCases
    _ = profile.profile(for: level)
    _ = result.level
    _ = result.sourceFPS
    _ = result.totalFrames
    _ = result.boundaries
    _ = result.detectedFrames
    _ = result.decodeSeconds
    _ = result.featureExtractionSeconds
    _ = result.candidateSeconds
    _ = result.refinementSeconds
    _ = result.verificationSeconds
    _ = result.analysisSeconds
    _ = result.totalSeconds
    _ = diagnostics.count
}
