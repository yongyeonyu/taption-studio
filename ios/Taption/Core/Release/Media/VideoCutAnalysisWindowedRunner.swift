@preconcurrency import AVFoundation
import Foundation
import TaptionCoreEngine
@_spi(Tuning) import TaptionCutAnalysisKit

/// App-owned bounded use of the immutable cut runtime. The context is wider
/// than its 36-frame dissolve, 20-frame motion and 15-frame local-state windows.
/// Multiples of 64 preserve the runtime's source-frame flow nomination cadence.
nonisolated struct VideoCutAnalysisWindow: Equatable, Sendable {
    let ownedFrames: Range<Int>
    let decodedFrames: Range<Int>

    static let contentFrameCount = 4_096
    static let contextFrameCount = 256

    /// Explicit A/B lane only; shipping behavior stays on the validated bound.
    static func configuredContentFrames(environment: [String: String]) -> Int {
        environment["AISS_CUT_WINDOW_FRAMES"] == "8192" ? 8_192 : contentFrameCount
    }

    /// Keep planning bounded too: source duration must not allocate an array of
    /// windows before the first cancellable decode can start.
    struct Plan: RandomAccessCollection, Sendable {
        let totalFrames: Int
        let contentFrames: Int
        let contextFrames: Int
        var startIndex: Int { 0 }
        var endIndex: Int { (totalFrames - 1) / contentFrames + 1 }
        subscript(position: Int) -> VideoCutAnalysisWindow {
            precondition(indices.contains(position))
            let start = position * contentFrames
            let end = start + Swift.min(contentFrames, totalFrames - start)
            return VideoCutAnalysisWindow(
                ownedFrames: start..<end,
                decodedFrames: Swift.max(0, start - contextFrames)..<(
                    end + Swift.min(contextFrames, totalFrames - end)
                )
            )
        }
    }

    static func requiresWindowing(
        totalFrames: Int,
        environment: [String: String] = [:]
    ) -> Bool {
        // Retain an explicit, bounded baseline lane for A/B measurement. Long
        // media must never bypass the sealed runtime's allocation limit.
        if totalFrames > CutAnalysisResourcePolicy.mobileDefault.maximumCachedFrames {
            return true
        }
        return totalFrames > contentFrameCount
            && environment["AISS_CUT_WINDOW_MODE"] != "whole_cache"
    }

    static func plan(
        totalFrames: Int,
        contentFrames: Int = contentFrameCount,
        contextFrames: Int = contextFrameCount
    ) throws -> Plan {
        guard totalFrames > 1,
              contentFrames > 0, contentFrames.isMultiple(of: 64),
              contextFrames >= 64, contextFrames.isMultiple(of: 64),
              contextFrames <= 1_024,
              contentFrames <= CutAnalysisResourcePolicy.mobileDefault.maximumCachedFrames
                - 2 * contextFrames else {
            throw CutAnalysisError.decodeFailed("invalid bounded cut-analysis window plan")
        }
        return Plan(totalFrames: totalFrames, contentFrames: contentFrames, contextFrames: contextFrames)
    }

    func sourceFrame(forLocalFrame frame: Int) -> Int? {
        guard frame > 0, frame < decodedFrames.count else { return nil }
        let sourceFrame = decodedFrames.lowerBound + frame
        return ownedFrames.contains(sourceFrame) ? sourceFrame : nil
    }

    static func time(frame: Int, fps: Double) throws -> CMTime {
        guard frame >= 0, fps.isFinite, fps >= 1, fps <= 240 else {
            throw CutAnalysisError.decodeFailed("invalid source frame time")
        }
        let rate = FrameTimeQuantizer.rate(for: fps)
        let (value, overflow) = Int64(frame).multipliedReportingOverflow(
            by: Int64(rate.denominator)
        )
        guard !overflow else {
            throw CutAnalysisError.decodeFailed("source frame time overflow")
        }
        return CMTime(value: value, timescale: rate.numerator)
    }
}

nonisolated enum VideoCutAnalysisWindowedRunner {
    struct WindowCost: Sendable {
        let sequence: Int
        let window: VideoCutAnalysisWindow
        let wallSeconds: TimeInterval
        let result: CutAnalysisResult
        let diagnosticsSeconds: TimeInterval
        // One point sample with the feature cache alive, not the process peak.
        let preparedRSSBytes: Int
        let thermalState: Int
        let requestedPriority: TaskPriority
        let actualPriority: TaskPriority
    }

    struct Output: Sendable {
        let result: CutAnalysisResult
        let diagnostics: VideoClipAnalysisZeroCandidateDiagnostics
        let recoverySeedFrames: [Int]
        let windowCount: Int
        let maximumDecodedWindowFrames: Int
        let decodedFramesIncludingContext: Int
        let diagnosticsStartedUptime: TimeInterval
        let diagnosticsEndedUptime: TimeInterval
        let diagnosticsActiveSeconds: TimeInterval
    }

    // One cache lives only inside analyzeWindow. Returning compact results
    // releases frame features and optical-flow history before the next decode.
    private struct WindowOutput: Sendable {
        let result: CutAnalysisResult
        let diagnostics: VideoClipAnalysisZeroCandidateDiagnostics
        let recoverySeedFrames: [Int]
        let diagnosticsStarted: TimeInterval
        let diagnosticsEnded: TimeInterval
        let preparedRSSBytes: Int
        let thermalState: Int
        let actualPriority: TaskPriority
    }

    @concurrent
    static func analyze(
        asset: AVAsset,
        metadata: CutAnalysisSourceMetadata,
        level: CutAnalysisLevel,
        levelQualified: Bool,
        pacesForInteractionAndHeat: Bool,
        cancellationToken: CutAnalysisCancellationToken,
        contentFrames: Int = VideoCutAnalysisWindow.contentFrameCount,
        contextFrames: Int = VideoCutAnalysisWindow.contextFrameCount,
        priorityProvider: (@Sendable () -> TaskPriority)? = nil,
        progress: (@Sendable (CutAnalysisProgress, Double) -> Void)? = nil,
        windowMeasured: (@Sendable (WindowCost) -> Void)? = nil,
        boundaryResolved: CutBoundaryResolvedHandler? = nil
    ) async throws -> Output {
        try checkCancellation(cancellationToken)
        guard metadata.durationSeconds.isFinite, metadata.durationSeconds > 0 else {
            throw CutAnalysisError.decodeFailed("invalid source duration")
        }
        let windows = try VideoCutAnalysisWindow.plan(
            totalFrames: metadata.totalFrames,
            contentFrames: contentFrames,
            contextFrames: contextFrames
        )
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard let track = tracks.first else { throw CutAnalysisError.missingVideoTrack }
        let transform = try await track.load(.preferredTransform)
        // Match the sealed decoder's original first-PTS-relative frame clock,
        // including tracks whose first visible sample is not at asset time zero.
        let sourceOrigin = try firstPresentationTime(asset: asset, track: track)
        let analyzer = try TaptionCutAnalyzer()
        var boundaries: [CutBoundary] = []
        var diagnosticsSummary = VideoClipAnalysisZeroCandidateDiagnostics([])
        var seeds: [Int] = []
        var decodedFrames = 0
        var maximumWindowFrames = 0
        var candidates = 0
        var decodeSeconds = 0.0
        var featureSeconds = 0.0
        var candidateSeconds = 0.0
        var refinementSeconds = 0.0
        var verificationSeconds = 0.0
        var analysisSeconds = 0.0
        var diagnosticsStarted: TimeInterval?
        var diagnosticsEnded = 0.0
        var diagnosticsActiveSeconds = 0.0

        for (index, window) in windows.enumerated() {
            try checkCancellation(cancellationToken)
            if pacesForInteractionAndHeat {
                try await BackgroundAnalysisCheckpointPolicy.checkpoint()
            }
            let requestedPriority = priorityProvider?()
                ?? (pacesForInteractionAndHeat
                    ? VideoCutAnalysisExecutionPolicy.currentPriority : Task.currentPriority)
            let windowStarted = ProcessInfo.processInfo.systemUptime
            let output = try await VideoCutAnalysisWorkExecutor.run(
                priority: requestedPriority, cancellationToken: cancellationToken
            ) {
                try await analyzeWindow(
                    window, track: track, transform: transform, sourceOrigin: sourceOrigin,
                    metadata: metadata, analyzer: analyzer, level: level,
                    levelQualified: levelQualified,
                    pacesForInteractionAndHeat: pacesForInteractionAndHeat,
                    cancellationToken: cancellationToken,
                    progress: { localProgress in
                        let localFraction = VideoClipAnalysisProgressMapper.overallFraction(
                            for: localProgress
                        )
                        let overallFraction = (Double(window.ownedFrames.lowerBound)
                            + Double(window.ownedFrames.count) * localFraction)
                            / Double(metadata.totalFrames)
                        progress?(localProgress, overallFraction)
                    }
                )
            }
            try checkCancellation(cancellationToken)
            let local = output.result
            guard local.totalFrames == window.decodedFrames.count,
                  local.decodedFrameCount == window.decodedFrames.count,
                  abs(local.sourceFPS - metadata.sourceFPS) < 0.000_001 else {
                throw CutAnalysisError.decodeFailed("incomplete or mismatched cut-analysis window")
            }
            windowMeasured?(WindowCost(
                sequence: index + 1, window: window,
                wallSeconds: ProcessInfo.processInfo.systemUptime - windowStarted,
                result: local,
                diagnosticsSeconds: output.diagnosticsEnded - output.diagnosticsStarted,
                preparedRSSBytes: output.preparedRSSBytes, thermalState: output.thermalState,
                requestedPriority: requestedPriority, actualPriority: output.actualPriority
            ))
            // Half-open ownership publishes each source boundary exactly once.
            // Keep adjacent exact cuts; proximity alone is not duplication.
            for boundary in local.boundaries {
                guard let frame = window.sourceFrame(forLocalFrame: boundary.frame) else {
                    continue
                }
                guard frame < metadata.totalFrames,
                      boundaries.last.map({ $0.frame < frame }) ?? true else {
                    throw CutAnalysisError.decodeFailed("unordered cut-analysis window result")
                }
                let mapped = CutBoundary(
                    frame: frame,
                    timeSeconds: Double(frame) / metadata.sourceFPS,
                    kind: boundary.kind,
                    score: boundary.score,
                    minimumLevel: boundary.minimumLevel
                )
                boundaries.append(mapped)
                try checkCancellation(cancellationToken)
                await boundaryResolved?(mapped, boundaries.count - 1)
            }
            diagnosticsSummary = VideoClipAnalysisZeroCandidateDiagnostics(
                combining: [diagnosticsSummary, output.diagnostics]
            )
            seeds.append(contentsOf: output.recoverySeedFrames)
            decodedFrames += local.decodedFrameCount
            maximumWindowFrames = max(maximumWindowFrames, local.decodedFrameCount)
            candidates += local.candidateCount
            decodeSeconds += local.decodeSeconds
            featureSeconds += local.featureExtractionSeconds
            candidateSeconds += local.candidateSeconds
            refinementSeconds += local.refinementSeconds
            verificationSeconds += local.verificationSeconds
            analysisSeconds += local.analysisSeconds
            diagnosticsStarted = diagnosticsStarted ?? output.diagnosticsStarted
            diagnosticsEnded = output.diagnosticsEnded
            diagnosticsActiveSeconds += output.diagnosticsEnded - output.diagnosticsStarted
        }
        try checkCancellation(cancellationToken)
        let result = CutAnalysisResult(
            level: level, sourceFPS: metadata.sourceFPS, totalFrames: metadata.totalFrames,
            decodedFrameCount: metadata.totalFrames,
            candidateCount: candidates, verifiedCount: boundaries.count,
            rejectedCount: max(0, candidates - boundaries.count), boundaries: boundaries,
            decodeSeconds: decodeSeconds, featureExtractionSeconds: featureSeconds,
            candidateSeconds: candidateSeconds, refinementSeconds: refinementSeconds,
            verificationSeconds: verificationSeconds, analysisSeconds: analysisSeconds
        )
        return Output(
            result: result,
            diagnostics: diagnosticsSummary,
            recoverySeedFrames: Array(Set(seeds)).sorted(),
            windowCount: windows.count,
            maximumDecodedWindowFrames: maximumWindowFrames,
            decodedFramesIncludingContext: decodedFrames,
            diagnosticsStartedUptime: diagnosticsStarted ?? diagnosticsEnded,
            diagnosticsEndedUptime: diagnosticsEnded,
            diagnosticsActiveSeconds: diagnosticsActiveSeconds
        )
    }

    private static func checkCancellation(_ token: CutAnalysisCancellationToken) throws {
        if token.isCancelled || Task.isCancelled { throw CutAnalysisError.cancelled }
    }

    static func firstPresentationTime(asset: AVAsset, track: AVAssetTrack) throws -> CMTime {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            throw CutAnalysisError.cannotCreateReader("source clock probe rejected")
        }
        reader.add(output)
        guard reader.startReading() else { throw CutAnalysisError.cannotStartReader }
        defer { reader.cancelReading() }
        guard let sample = output.copyNextSampleBuffer() else {
            throw CutAnalysisError.decodeFailed("source clock probe returned no frame")
        }
        let time = CMSampleBufferGetPresentationTimeStamp(sample)
        guard time.isNumeric else {
            throw CutAnalysisError.decodeFailed("source clock probe returned an invalid timestamp")
        }
        return time
    }

    private static func analyzeWindow(
        _ window: VideoCutAnalysisWindow,
        track: AVAssetTrack,
        transform: CGAffineTransform,
        sourceOrigin: CMTime,
        metadata: CutAnalysisSourceMetadata,
        analyzer: TaptionCutAnalyzer,
        level: CutAnalysisLevel,
        levelQualified: Bool,
        pacesForInteractionAndHeat: Bool,
        cancellationToken: CutAnalysisCancellationToken,
        progress: CutAnalysisProgressHandler?
    ) async throws -> WindowOutput {
        let actualPriority = Task.currentPriority
        if pacesForInteractionAndHeat {
            try await BackgroundAnalysisCheckpointPolicy.checkpoint()
        }
        try checkCancellation(cancellationToken)
        let start = sourceOrigin + (try VideoCutAnalysisWindow.time(
            frame: window.decodedFrames.lowerBound, fps: metadata.sourceFPS
        ))
        let end = sourceOrigin + (try VideoCutAnalysisWindow.time(
            frame: window.decodedFrames.upperBound, fps: metadata.sourceFPS
        ))
        // A 600-tick track can place the next frame just before the rational
        // end (e.g. NTSC frame 320), so a composition ending there emits it.
        // The half-frame boundary matches the decoder's nearest-frame rule:
        // keep every requested frame, exclude the first frame of the next range.
        let halfFrame = CMTimeMultiplyByRatio(
            try VideoCutAnalysisWindow.time(frame: 1, fps: metadata.sourceFPS),
            multiplier: 1, divisor: 2
        )
        let composition = AVMutableComposition()
        guard let video = composition.addMutableTrack(
            withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { throw CutAnalysisError.cannotCreateReader("cannot create bounded video track") }
        try video.insertTimeRange(
            CMTimeRange(start: start, end: end - halfFrame), of: track, at: .zero
        )
        video.preferredTransform = transform
        let source = CutAnalysisAssetSource(
            asset: composition,
            metadata: CutAnalysisSourceMetadata(
                sourceFPS: metadata.sourceFPS,
                totalFrames: window.decodedFrames.count,
                durationSeconds: CMTimeGetSeconds(end - start)
            )
        )
        let cache: CutAnalysisFeatureCache
        if levelQualified {
            cache = try await analyzer.prepare(
                source: source, level: level, progress: progress,
                cancellationToken: cancellationToken
            )
        } else {
            cache = try await analyzer.prepare(
                source: source, progress: progress, cancellationToken: cancellationToken
            )
        }
        let preparedRSSBytes = PlaybackResourceSampler.memoryOnlySample().processRSSBytes
        let thermalState = ProcessInfo.processInfo.thermalState.rawValue
        if pacesForInteractionAndHeat {
            try await BackgroundAnalysisCheckpointPolicy.checkpoint()
        }
        let result = try await analyzer.analyze(
            prepared: cache, level: level, progress: progress,
            cancellationToken: cancellationToken
        )
        if pacesForInteractionAndHeat {
            try await BackgroundAnalysisCheckpointPolicy.checkpoint()
        }
        let diagnosticsStarted = ProcessInfo.processInfo.systemUptime
        let diagnostics = levelQualified ? [] : try analyzer.transitionDiagnostics(
            prepared: cache, includesGradualTransitions: false,
            cancellationToken: cancellationToken
        )
        let seeds = VideoClipAnalysisZeroCandidateRecoveryPolicy.unexplainedTransitionPeakFrames(
            detectedFrames: result.detectedFrames, diagnostics: diagnostics,
            totalFrames: result.totalFrames
        ).compactMap { window.sourceFrame(forLocalFrame: $0) }
        let ownedDiagnostics = diagnostics.filter {
            window.sourceFrame(forLocalFrame: $0.frame) != nil
        }
        return WindowOutput(
            result: result,
            diagnostics: VideoClipAnalysisZeroCandidateDiagnostics(ownedDiagnostics),
            recoverySeedFrames: seeds,
            diagnosticsStarted: diagnosticsStarted,
            diagnosticsEnded: ProcessInfo.processInfo.systemUptime,
            preparedRSSBytes: preparedRSSBytes, thermalState: thermalState,
            actualPriority: actualPriority
        )
    }
}
