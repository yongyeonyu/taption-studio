@preconcurrency import AVFoundation
import Foundation
import os
@_spi(Tuning) import TaptionCutAnalysisKit

/// App-owned bounded use of the immutable cut runtime. The context is wider
/// than its 36-frame dissolve, 20-frame motion and 15-frame local-state windows.
/// Multiples of 64 preserve the runtime's source-frame flow nomination cadence.
nonisolated struct VideoCutAnalysisWindow: Equatable, Sendable {
    let ownedFrames: Range<Int>
    let decodedFrames: Range<Int>

    static let contentFrameCount = 4_096
    static let contextFrameCount = 256
    // VAD islands keep the sealed runtime's 36/20/15-frame lookaround while
    // avoiding repeated 256-frame decode on both sides of short speech gaps.
    static let speechInspectionContextFrameCount = 64

    static func contextFrames(for inspection: VideoCutAnalysisInspectionPlan) -> Int {
        inspection.skippedFrameCount > 0
            ? speechInspectionContextFrameCount : contextFrameCount
    }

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
        let regions: [Range<Int>]
        let windowOffsets: [Int]
        let inspectedFrameCount: Int
        var startIndex: Int { 0 }
        var endIndex: Int { windowOffsets.last ?? 0 }
        subscript(position: Int) -> VideoCutAnalysisWindow {
            precondition(indices.contains(position))
            var low = 0
            var high = regions.count
            while low + 1 < high {
                let mid = (low + high) / 2
                if windowOffsets[mid] <= position { low = mid } else { high = mid }
            }
            let region = regions[low]
            let gridIndex = region.lowerBound / contentFrames + position - windowOffsets[low]
            let gridStart = gridIndex * contentFrames
            let start = Swift.max(region.lowerBound, gridStart)
            let end = Swift.min(region.upperBound, gridStart + Swift.min(contentFrames, totalFrames - gridStart))
            return VideoCutAnalysisWindow(
                ownedFrames: start..<end,
                decodedFrames: (Swift.max(0, start - contextFrames) / 64 * 64)..<(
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
        contextFrames: Int = contextFrameCount,
        inspection: VideoCutAnalysisInspectionPlan? = nil
    ) throws -> Plan {
        guard totalFrames > 1,
              contentFrames > 0, contentFrames.isMultiple(of: 64),
              contextFrames >= 64, contextFrames.isMultiple(of: 64),
              contextFrames <= 1_024,
              contentFrames <= CutAnalysisResourcePolicy.mobileDefault.maximumCachedFrames
                - 2 * contextFrames else {
            throw CutAnalysisError.decodeFailed("invalid bounded cut-analysis window plan")
        }
        let regions = inspection?.ranges ?? [0..<totalFrames]
        guard inspection == nil || inspection?.totalFrames == totalFrames,
              !regions.isEmpty,
              regions.allSatisfy({ !$0.isEmpty && $0.lowerBound >= 0 && $0.upperBound <= totalFrames }),
              zip(regions, regions.dropFirst()).allSatisfy({ $0.0.upperBound <= $0.1.lowerBound }) else {
            throw CutAnalysisError.decodeFailed("invalid cut inspection coverage")
        }
        var offsets = [0]
        for range in regions {
            let count = (range.upperBound - 1) / contentFrames - range.lowerBound / contentFrames + 1
            offsets.append(offsets.last! + count)
        }
        return Plan(
            totalFrames: totalFrames, contentFrames: contentFrames, contextFrames: contextFrames,
            regions: regions, windowOffsets: offsets,
            inspectedFrameCount: regions.reduce(0) { $0 + $1.count }
        )
    }

    func sourceFrame(forLocalFrame frame: Int) -> Int? {
        guard frame > 0, frame < decodedFrames.count else { return nil }
        let sourceFrame = decodedFrames.lowerBound + frame
        return ownedFrames.contains(sourceFrame) ? sourceFrame : nil
    }

    func executionUnit(
        startingAt frame: Int, contentFrames: Int, totalFrames: Int, contextFrames: Int
    ) -> VideoCutAnalysisWindow {
        precondition(ownedFrames.contains(frame) && contentFrames > 0)
        let end = frame + min(contentFrames, ownedFrames.upperBound - frame)
        return VideoCutAnalysisWindow(
            ownedFrames: frame..<end,
            decodedFrames: (max(0, frame - contextFrames) / 64 * 64)..<(
                end + min(contextFrames, totalFrames - end)
            )
        )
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

    private struct Unit {
        let window: VideoCutAnalysisWindow
        let requestedPriority: TaskPriority
        var wallSeconds: TimeInterval = 0
    }

    /// Overall progress across units that run side by side: every started
    /// unit contributes its owned frames times its own fraction.
    private final class UnitProgress: Sendable {
        private let inspectedFrames: Int
        private let frames = OSAllocatedUnfairLock(initialState: [Int: Double]())

        init(inspectedFrames: Int) { self.inspectedFrames = inspectedFrames }

        func update(sequence: Int, ownedFrames: Int, fraction: Double) -> Double {
            frames.withLock {
                $0[sequence] = max($0[sequence] ?? 0, Double(ownedFrames) * fraction)
                return $0.values.reduce(0, +) / Double(max(1, inspectedFrames))
            }
        }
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
        inspection: VideoCutAnalysisInspectionPlan? = nil,
        priorityProvider: (@Sendable () -> TaskPriority)? = nil,
        concurrentUnitsProvider: (@Sendable () -> Int)? = nil,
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
            contextFrames: contextFrames, inspection: inspection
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

        var completedWindowCount = 0
        var windowIndex = windows.startIndex
        var pendingOwnedStart: Int?
        // Units start in source order and may run side by side; their results
        // are consumed strictly in that order, so cuts, seeds and costs are
        // published exactly as a one-at-a-time run publishes them.
        let unitProgress = UnitProgress(inspectedFrames: windows.inspectedFrameCount)
        var units: [Int: Unit] = [:]
        var ready: [Int: WindowOutput] = [:]
        var nextSequence = 0
        var nextToConsume = 0
        try await withThrowingTaskGroup(of: (Int, WindowOutput, TimeInterval).self) { group in
            while true {
                while windowIndex < windows.endIndex {
                    try checkCancellation(cancellationToken)
                    let inFlight = nextSequence - nextToConsume - ready.count
                    if inFlight > 0 {
                        let limit = concurrentUnitsProvider?() ?? (
                            priorityProvider != nil || contentFrames > VideoCutAnalysisWindow.contentFrameCount
                                ? 1
                                : pacesForInteractionAndHeat
                                    ? VideoCutAnalysisExecutionPolicy.currentConcurrentUnits
                                    : VideoCutAnalysisExecutionPolicy.concurrentUnits(
                                        priority: .userInitiated
                                    )
                        )
                        // Finished units waiting for an earlier one still hold
                        // their compact results only; count running units.
                        if inFlight >= max(1, limit) { break }
                    }
                    if pacesForInteractionAndHeat {
                        try await BackgroundAnalysisCheckpointPolicy.checkpoint()
                        if priorityProvider == nil {
                            try await VideoCutAnalysisExecutionPolicy.waitForInteractionExitHold()
                        }
                    }
                    let requestedPriority = priorityProvider?()
                        ?? (pacesForInteractionAndHeat
                            ? VideoCutAnalysisExecutionPolicy.currentPriority : Task.currentPriority)
                    let unitFrames = pacesForInteractionAndHeat || priorityProvider != nil
                        ? VideoCutAnalysisExecutionPolicy.contentFrames(
                            configuredFrames: contentFrames, priority: requestedPriority
                        ) : contentFrames
                    let plannedWindow = windows[windowIndex]
                    let window = plannedWindow.executionUnit(
                        startingAt: pendingOwnedStart ?? plannedWindow.ownedFrames.lowerBound,
                        contentFrames: unitFrames, totalFrames: metadata.totalFrames,
                        contextFrames: contextFrames
                    )
                    if window.ownedFrames.upperBound == plannedWindow.ownedFrames.upperBound {
                        windowIndex += 1
                        pendingOwnedStart = nil
                    } else {
                        pendingOwnedStart = window.ownedFrames.upperBound
                    }
                    let sequence = nextSequence
                    nextSequence += 1
                    units[sequence] = Unit(window: window, requestedPriority: requestedPriority)
                    group.addTask {
                        let started = ProcessInfo.processInfo.systemUptime
                        let output = try await retryingAfterBackgroundInterruption(
                            cancellationToken: cancellationToken
                        ) {
                          try await VideoCutAnalysisWorkExecutor.run(
                            priority: requestedPriority, cancellationToken: cancellationToken
                          ) {
                            try await analyzeWindow(
                                window, track: track, transform: transform,
                                sourceOrigin: sourceOrigin,
                                metadata: metadata, analyzer: analyzer, level: level,
                                levelQualified: levelQualified,
                                pacesForInteractionAndHeat: pacesForInteractionAndHeat,
                                cancellationToken: cancellationToken,
                                progress: { localProgress in
                                    let overallFraction = unitProgress.update(
                                        sequence: sequence,
                                        ownedFrames: window.ownedFrames.count,
                                        fraction: VideoClipAnalysisProgressMapper.overallFraction(
                                            for: localProgress
                                        )
                                    )
                                    progress?(localProgress, overallFraction)
                                }
                            )
                          }
                        }
                        return (sequence, output, ProcessInfo.processInfo.systemUptime - started)
                    }
                }
                guard let (finished, finishedOutput, finishedWall) = try await group.next() else {
                    break
                }
                ready[finished] = finishedOutput
                units[finished]?.wallSeconds = finishedWall
                while let output = ready.removeValue(forKey: nextToConsume),
                      let unit = units.removeValue(forKey: nextToConsume) {
                    nextToConsume += 1
                    let window = unit.window
                    try checkCancellation(cancellationToken)
                    let local = output.result
                    guard local.totalFrames == window.decodedFrames.count,
                          local.decodedFrameCount == window.decodedFrames.count,
                          abs(local.sourceFPS - metadata.sourceFPS) < 0.000_001 else {
                        throw CutAnalysisError.decodeFailed(
                            "incomplete or mismatched cut-analysis window"
                        )
                    }
                    windowMeasured?(WindowCost(
                        sequence: completedWindowCount + 1, window: window,
                        wallSeconds: unit.wallSeconds,
                        result: local,
                        diagnosticsSeconds: output.diagnosticsEnded - output.diagnosticsStarted,
                        preparedRSSBytes: output.preparedRSSBytes,
                        thermalState: output.thermalState,
                        requestedPriority: unit.requestedPriority,
                        actualPriority: output.actualPriority
                    ))
                    // Half-open ownership publishes each source boundary exactly once.
                    // Keep adjacent exact cuts; proximity alone is not duplication.
                    for boundary in local.boundaries {
                        guard let frame = window.sourceFrame(forLocalFrame: boundary.frame) else {
                            continue
                        }
                        guard frame < metadata.totalFrames,
                              boundaries.last.map({ $0.frame < frame }) ?? true else {
                            throw CutAnalysisError.decodeFailed(
                                "unordered cut-analysis window result"
                            )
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
                    completedWindowCount += 1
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
            }
        }
        try checkCancellation(cancellationToken)
        let result = CutAnalysisResult(
            level: level, sourceFPS: metadata.sourceFPS, totalFrames: metadata.totalFrames,
            decodedFrameCount: windows.inspectedFrameCount,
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
            windowCount: completedWindowCount,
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

    /// Decoder and GPU work can fail when the app leaves the foreground in the
    /// middle of a window (iPhone 18 Pro Max, 2026-11-16: `decode_failed` one
    /// second after backgrounding). A unit publishes nothing until the ordered
    /// consume loop, so rerunning the same window is safe. Retry only when the
    /// app left the foreground during the attempt, wait for it to return, and
    /// give up after two retries so damaged media still fails (REL1116ALL).
    static func retryingAfterBackgroundInterruption<Output: Sendable>(
        cancellationToken: CutAnalysisCancellationToken,
        foreground: AppForegroundState = .shared,
        maximumRetries: Int = 2,
        attempt: () async throws -> Output
    ) async throws -> Output {
        var retries = 0
        while true {
            // Expired finite background time pauses, never cancels: hold the
            // unit until the foreground returns, then run it (REL1116ALL).
            try await foreground.waitWhileAnalysisPaused {
                try checkCancellation(cancellationToken)
            }
            let generation = foreground.generation
            do {
                return try await attempt()
            } catch let error as CutAnalysisError {
                guard retries < maximumRetries,
                      isBackgroundInterruptible(error),
                      !cancellationToken.isCancelled,
                      foreground.generation != generation || !foreground.isActive else {
                    throw error
                }
                if !foreground.isAnalysisPausedUntilActive {
                    retries += 1
                }
                try await foreground.waitUntilActive {
                    try checkCancellation(cancellationToken)
                }
            }
        }
    }

    static func isBackgroundInterruptible(_ error: CutAnalysisError) -> Bool {
        switch error {
        case .decodeFailed, .cannotStartReader, .cannotCreateReader, .backgroundCPUOvercommitted:
            return true
        default:
            return false
        }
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
        let composition = try boundedAsset(
            window, track: track, transform: transform, sourceOrigin: sourceOrigin,
            fps: metadata.sourceFPS
        )
        let source = CutAnalysisAssetSource(
            asset: composition,
            metadata: CutAnalysisSourceMetadata(
                sourceFPS: metadata.sourceFPS,
                totalFrames: window.decodedFrames.count,
                durationSeconds: Double(window.decodedFrames.count) / metadata.sourceFPS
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

    /// The app's extra verifier must honor the same coverage as the sealed
    /// pass. In particular, +5 must not fall back to its whole-movie scan.
    @concurrent
    static func recover(
        in asset: AVAsset, fps: Double, totalFrames: Int, duration: TimeInterval,
        precisionStep: Int, inspection: VideoCutAnalysisInspectionPlan,
        cancellationToken: CutAnalysisCancellationToken,
        recoverySeedFrames: [Int], speechRanges: [WaveformSpeechRange],
        taskPriority: TaskPriority,
        contextFrames: Int = VideoCutAnalysisWindow.contextFrameCount,
        onProgress: (@Sendable (Double) -> Void)? = nil,
        onResolvedBoundary: (@Sendable (Int, Int) async -> Void)? = nil
    ) async throws -> VideoCutBoundaryDetectionResult {
        try checkCancellation(cancellationToken)
        guard inspection.skippedFrameCount > 0 else {
            return await VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts(
                in: asset, fps: fps, totalFrames: totalFrames, duration: duration,
                precisionStep: precisionStep, recoverySeedFrames: recoverySeedFrames,
                speechRanges: speechRanges, taskPriority: taskPriority,
                onProgress: onProgress, onResolvedBoundary: onResolvedBoundary
            )
        }
        let started = ProcessInfo.processInfo.systemUptime
        let windows = try VideoCutAnalysisWindow.plan(
            totalFrames: totalFrames, contextFrames: contextFrames, inspection: inspection
        )
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw CutAnalysisError.missingVideoTrack
        }
        let transform = try await track.load(.preferredTransform)
        let origin = try firstPresentationTime(asset: asset, track: track)
        var frames: [Int] = []
        var verifications: [VideoCutBoundaryVerificationResult] = []
        var samples = 0
        var verificationSamples = 0
        var completed = 0
        for window in windows {
            try checkCancellation(cancellationToken)
            let offset = window.decodedFrames.lowerBound
            let localDuration = Double(window.decodedFrames.count) / fps
            let localSpeech = speechRanges.compactMap { range -> WaveformSpeechRange? in
                let start = max(0, range.start - Double(offset) / fps)
                let end = min(localDuration, range.end - Double(offset) / fps)
                return start < end ? WaveformSpeechRange(start: start, end: end) : nil
            }
            let localSeeds = recoverySeedFrames.filter(window.ownedFrames.contains).map { $0 - offset }
            let completedCount = completed
            let result = try await VideoCutAnalysisWorkExecutor.run(
                priority: VideoCutAnalysisExecutionPolicy.currentPriority,
                cancellationToken: cancellationToken
            ) {
                let localAsset = try boundedAsset(
                    window, track: track, transform: transform, sourceOrigin: origin, fps: fps
                )
                return await VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts(
                    in: localAsset, fps: fps, totalFrames: window.decodedFrames.count,
                    duration: localDuration, precisionStep: precisionStep,
                    recoverySeedFrames: localSeeds, speechRanges: localSpeech,
                    taskPriority: Task.currentPriority,
                    onProgress: { fraction in
                        onProgress?((Double(completedCount) + Double(window.ownedFrames.count) * fraction)
                            / Double(windows.inspectedFrameCount))
                    }
                )
            }
            try checkCancellation(cancellationToken)
            for localFrame in result.frames {
                guard let frame = window.sourceFrame(forLocalFrame: localFrame) else { continue }
                frames.append(frame)
                await onResolvedBoundary?(frame, frames.count - 1)
                try checkCancellation(cancellationToken)
            }
            for result in result.verificationResults {
                guard let frame = window.sourceFrame(forLocalFrame: result.frame) else { continue }
                verifications.append(VideoCutBoundaryVerificationResult(
                    frame: frame, provisionalFrame: result.provisionalFrame + offset,
                    timelineSeconds: Double(frame) / fps, status: result.status,
                    rejectionReason: result.rejectionReason
                ))
            }
            samples += result.sampleCount
            verificationSamples += result.verificationSampleCount
            completed += window.ownedFrames.count
        }
        return VideoCutBoundaryDetectionResult(
            frames: frames, sampleCount: samples, verificationSampleCount: verificationSamples,
            verificationResults: verifications,
            durationSeconds: ProcessInfo.processInfo.systemUptime - started
        )
    }

    private static func boundedAsset(
        _ window: VideoCutAnalysisWindow, track: AVAssetTrack,
        transform: CGAffineTransform, sourceOrigin: CMTime, fps: Double
    ) throws -> AVMutableComposition {
        let start = sourceOrigin + (try VideoCutAnalysisWindow.time(
            frame: window.decodedFrames.lowerBound, fps: fps
        ))
        let end = sourceOrigin + (try VideoCutAnalysisWindow.time(
            frame: window.decodedFrames.upperBound, fps: fps
        ))
        // A 600-tick track can place the next frame just before the rational
        // end (e.g. NTSC frame 320), so a composition ending there emits it.
        // The half-frame boundary matches the decoder's nearest-frame rule:
        // keep every requested frame, exclude the first frame of the next range.
        let halfFrame = CMTimeMultiplyByRatio(
            try VideoCutAnalysisWindow.time(frame: 1, fps: fps),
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
        return composition
    }
}
