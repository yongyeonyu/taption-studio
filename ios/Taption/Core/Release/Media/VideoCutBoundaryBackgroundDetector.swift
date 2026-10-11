import AVFoundation
import CoreGraphics
import Foundation

nonisolated struct VideoCutBoundaryDetectionSample: Equatable, Sendable {
    let frame: Int
    let luma: Double
    let edge: Double
    let lumaHistogram: [Double]
    /// Low-res row-major luma grid (spatialSignatureSide × side) kept so the
    /// detector can measure a SPATIAL frame difference between two samples — the
    /// practical form of "dense optical flow breaks down at a hard cut". Histograms
    /// and mean luma miss cuts between two shots that share a brightness/color
    /// profile but are spatially unrelated (e.g. a night dashboard vs a lit face);
    /// the spatial grid catches those.
    let spatialSignature: [Double]

    /// Side length of the square spatial signature grid.
    static let spatialSignatureSide = 8

    init(
        frame: Int,
        luma: Double,
        edge: Double,
        lumaHistogram: [Double],
        spatialSignature: [Double] = []
    ) {
        self.frame = frame
        self.luma = luma
        self.edge = edge
        self.lumaHistogram = lumaHistogram
        self.spatialSignature = spatialSignature
    }
}

nonisolated struct VideoCutBoundaryDetectionResult: Equatable, Sendable {
    let frames: [Int]
    let sampleCount: Int
    let verificationSampleCount: Int
    let verificationResults: [VideoCutBoundaryVerificationResult]
    let durationSeconds: TimeInterval

    var confirmedFrames: [Int] {
        verificationResults.compactMap { result in
            // Audio-confirmed boundaries are real cuts (rescued from the visual
            // veto), so they become confirmed cut frames downstream.
            (result.status == .confirmed || result.status == .audioConfirmed) ? result.frame : nil
        }
    }

    var refinePendingFrames: [Int] {
        verificationResults.compactMap { result in
            result.status == .refinePending ? result.frame : nil
        }
    }

    var rejectedResults: [VideoCutBoundaryVerificationResult] {
        verificationResults.filter { $0.status == .rejected }
    }
}

nonisolated struct VideoCutBoundaryVerificationResult: Equatable, Sendable {
    enum Status: String, Sendable {
        case refinePending = "refine_pending"
        case confirmed
        /// Rescued by audio: a same-shot boundary the visual veto rejected but
        /// that lands on a speech-region edge (a pause / real edit cut).
        case audioConfirmed = "audio_confirmed"
        case rejected
    }

    enum RejectionReason: String, Sendable {
        case cameraMotionVeto = "camera_motion_veto"
        case sameSceneVeto = "same_scene_veto"
        case fadeVeto = "fade_veto"
        case insufficientVisualDelta = "insufficient_visual_delta"
        case transientIlluminationVeto = "transient_illumination_veto"
    }

    let frame: Int
    let provisionalFrame: Int
    let timelineSeconds: Double
    let status: Status
    let rejectionReason: RejectionReason?
}

nonisolated enum VideoCutBoundaryDetectionPolicy {
    /// `sensitivityScale` shifts the acceptance thresholds for the "클립 분석"
    /// precision slider: < 1 accepts weaker transitions (catches cuts that were
    /// missed), > 1 demands stronger ones (rejects false positives). 1.0 is the
    /// tuned default (precision 0).
    static func detectedFrames(
        from samples: [VideoCutBoundaryDetectionSample],
        totalFrames: Int,
        minimumDistanceFrames: Int,
        sensitivityScale: Double = 1.0
    ) -> [Int] {
        guard samples.count >= 2, totalFrames > 1 else { return [] }
        let scale = max(0.2, sensitivityScale)
        let ordered = samples.sorted { $0.frame < $1.frame }
        let transitions = zip(ordered, ordered.dropFirst()).map { previous, current in
            let histogramDelta = histogramDistance(previous.lumaHistogram, current.lumaHistogram)
            let lumaDelta = abs(current.luma - previous.luma)
            let edgeDelta = abs(current.edge - previous.edge)
            // Spatial frame difference (mean absolute luma difference of the low-res
            // grids). This is the discriminative signal for cuts between two shots
            // with similar global stats but unrelated layout — the case histograms
            // miss. Weighted high; also its own gate below.
            let spatialDelta = meanAbsoluteDifference(previous.spatialSignature, current.spatialSignature)
            return (
                frame: min(max(1, current.frame), max(1, totalFrames - 1)),
                score: spatialDelta * 0.45 + histogramDelta * 0.35 + lumaDelta * 0.12 + edgeDelta * 0.08,
                histogramDelta: histogramDelta,
                lumaDelta: lumaDelta,
                edgeDelta: edgeDelta,
                spatialDelta: spatialDelta
            )
        }

        guard !transitions.isEmpty else { return [] }
        let mean = transitions.map(\.score).reduce(0, +) / Double(transitions.count)
        let variance = transitions
            .map { pow($0.score - mean, 2) }
            .reduce(0, +) / Double(transitions.count)
        let standardDeviation = sqrt(variance)
        let adaptiveThreshold = max(0.18, mean + min(0.16, max(0.05, standardDeviation * 0.6))) * scale

        var result: [Int] = []
        for transition in transitions.sorted(by: { $0.score > $1.score }) {
            guard transition.score >= adaptiveThreshold else { continue }
            guard (transition.histogramDelta >= 0.14 * scale && transition.lumaDelta >= 0.12 * scale)
                || transition.lumaDelta >= 0.18 * scale
                || transition.edgeDelta >= 0.20 * scale
                // A strong spatial rearrangement alone confirms a cut even when the
                // brightness/color profile barely moves (owner: missed dashboard→face).
                || transition.spatialDelta >= 0.16 * scale else {
                continue
            }
            guard !result.contains(where: { abs($0 - transition.frame) < minimumDistanceFrames }) else {
                continue
            }
            result.append(transition.frame)
        }
        return result.sorted()
    }

    /// Mean absolute difference between two equal-length luma grids in 0…1. Empty
    /// or mismatched grids return 0 (no signal), so samples without a spatial
    /// signature simply fall back to the histogram/luma/edge features.
    static func meanAbsoluteDifference(_ lhs: [Double], _ rhs: [Double]) -> Double {
        let count = min(lhs.count, rhs.count)
        guard count > 0 else { return 0 }
        var total = 0.0
        for index in 0..<count {
            total += abs(lhs[index] - rhs[index])
        }
        return total / Double(count)
    }

    /// Given frame-adjacent samples densely covering a small window, return the
    /// exact frame where the largest visual discontinuity occurs. The coarse scan
    /// only locates a cut to within its (multi-second) sample step, so the standalone
    /// "클립 분석" (clip analysis) refines each provisional boundary to 1-frame
    /// precision by frame-stepping the window and picking the peak transition.
    ///
    /// Returns nil when the window has no clear discontinuity (fewer than two
    /// samples, or the peak score is negligible), so the caller can keep the
    /// provisional frame rather than snap to noise.
    static func refinedCutFrame(
        from fineSamples: [VideoCutBoundaryDetectionSample],
        minimumTransitionScore: Double = 0.08
    ) -> Int? {
        let ordered = fineSamples.sorted { $0.frame < $1.frame }
        guard ordered.count >= 2 else { return nil }
        var bestFrame: Int?
        var bestScore = 0.0
        for (previous, current) in zip(ordered, ordered.dropFirst()) {
            // A gap between samples means a decode dropout; skip it rather than
            // attribute the accumulated delta to a single frame boundary.
            guard current.frame - previous.frame <= 2 else { continue }
            let histogramDelta = histogramDistance(previous.lumaHistogram, current.lumaHistogram)
            let lumaDelta = abs(current.luma - previous.luma)
            let edgeDelta = abs(current.edge - previous.edge)
            let spatialDelta = meanAbsoluteDifference(previous.spatialSignature, current.spatialSignature)
            let score = spatialDelta * 0.45 + histogramDelta * 0.35 + lumaDelta * 0.12 + edgeDelta * 0.08
            if score > bestScore {
                bestScore = score
                bestFrame = current.frame
            }
        }
        guard bestScore >= minimumTransitionScore else { return nil }
        return bestFrame
    }

    private static func histogramDistance(_ lhs: [Double], _ rhs: [Double]) -> Double {
        let count = min(lhs.count, rhs.count)
        guard count > 0 else { return 0 }
        let distance = zip(lhs.prefix(count), rhs.prefix(count))
            .map { abs($0 - $1) }
            .reduce(0, +)
        return distance * 0.5
    }
}

nonisolated enum VideoCutBoundaryVerificationPolicy {
    /// The sequential reader supplies presentation-ordered samples. Locate the
    /// same inclusive verification window without rescanning the complete video
    /// for each nominated boundary. Keep duplicate/sparse source frames intact.
    static func nearbySamples(
        in ordered: [VideoCutBoundaryDetectionSample],
        around frame: Int,
        radiusFrames: Int = 2
    ) -> [VideoCutBoundaryDetectionSample] {
        guard radiusFrames >= 0, !ordered.isEmpty else { return [] }
        let lowerFrame = frame < Int.min + radiusFrames ? Int.min : frame - radiusFrames
        let upperFrame = frame > Int.max - radiusFrames ? Int.max : frame + radiusFrames
        var lower = 0
        var upper = ordered.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if ordered[middle].frame < lowerFrame { lower = middle + 1 }
            else { upper = middle }
        }
        let start = lower
        upper = ordered.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if ordered[middle].frame <= upperFrame { lower = middle + 1 }
            else { upper = middle }
        }
        return Array(ordered[start..<lower])
    }

    /// Review only an already nominated motion boundary. Keep an isolated small
    /// edit even when its absolute visual delta is below the recovery threshold;
    /// reject same-scene motion only with complete, consecutive source samples.
    static func reviewMotionBoundary(
        frame: Int,
        samples: [VideoCutBoundaryDetectionSample],
        sourceFPS: Double,
        totalFrames: Int
    ) -> VideoCutBoundaryVerificationResult {
        let pending = VideoCutBoundaryVerificationResult(
            frame: frame, provisionalFrame: frame,
            timelineSeconds: FrameTimeQuantizer.time(for: frame, fps: sourceFPS),
            status: .refinePending, rejectionReason: nil
        )
        guard frame >= 2, frame + 2 < totalFrames else { return pending }
        let range = (frame - 2)...(frame + 2)
        let local = samples.filter { range.contains($0.frame) }.sorted { $0.frame < $1.frame }
        guard local.map(\.frame) == Array(range),
              local.allSatisfy({ $0.spatialSignature.count == 64
                  && $0.spatialSignature.allSatisfy(\.isFinite) }) else { return pending }
        let visual = verify(
            provisionalFrame: frame, samples: local, sourceFPS: sourceFPS,
            totalFrames: totalFrames, searchRadiusFrames: 0
        )
        if visual.rejectionReason == .sameSceneVeto,
           temporallyIsolatedCutFrame(
            samples: local, around: frame, radius: 0, minimumScore: 0
           ) == nil {
            return visual
        }
        return VideoCutBoundaryVerificationResult(
            frame: frame, provisionalFrame: frame, timelineSeconds: pending.timelineSeconds,
            status: .confirmed, rejectionReason: nil
        )
    }

    static func verify(
        provisionalFrame: Int,
        samples: [VideoCutBoundaryDetectionSample],
        sourceFPS: Double,
        totalFrames: Int,
        searchRadiusFrames: Int = 2,
        speechRanges: [WaveformSpeechRange] = [],
        audioConfirmRadiusFrames: Int? = nil,
        recoverySeedFrame: Int? = nil
    ) -> VideoCutBoundaryVerificationResult {
        let clampedFrame = min(max(1, provisionalFrame), max(1, totalFrames - 1))
        let fps = FrameTimeQuantizer.normalizeFPS(sourceFPS)
        let pending = VideoCutBoundaryVerificationResult(
            frame: clampedFrame,
            provisionalFrame: clampedFrame,
            timelineSeconds: FrameTimeQuantizer.time(for: clampedFrame, fps: fps),
            status: .refinePending,
            rejectionReason: nil
        )

        guard samples.count >= 2, totalFrames > 1 else { return pending }
        let ordered = samples.sorted { $0.frame < $1.frame }
        let transitions = zip(ordered, ordered.dropFirst()).map { previous, current in
            (
                previous: previous,
                current: current,
                histogramDelta: histogramDistance(previous.lumaHistogram, current.lumaHistogram),
                lumaDelta: abs(current.luma - previous.luma),
                edgeDelta: abs(current.edge - previous.edge)
            )
        }
        guard let transition = transitions
            .filter({ abs($0.current.frame - clampedFrame) <= max(0, searchRadiusFrames) })
            .max(by: { lhs, rhs in
                let lhsScore = transitionScore(lhs)
                let rhsScore = transitionScore(rhs)
                if abs(lhsScore - rhsScore) > 0.000_001 {
                    return lhsScore < rhsScore
                }
                let lhsDistance = abs(lhs.current.frame - clampedFrame)
                let rhsDistance = abs(rhs.current.frame - clampedFrame)
                if lhsDistance != rhsDistance {
                    return lhsDistance > rhsDistance
                }
                return lhs.current.frame > rhs.current.frame
            })
        else {
            return pending
        }

        let resolvedFrame = min(max(1, transition.current.frame), max(1, totalFrames - 1))
        let timelineSeconds = FrameTimeQuantizer.time(for: resolvedFrame, fps: fps)
        let baseResult = { (
            _ status: VideoCutBoundaryVerificationResult.Status,
            _ reason: VideoCutBoundaryVerificationResult.RejectionReason?
        ) in
            VideoCutBoundaryVerificationResult(
                frame: resolvedFrame,
                provisionalFrame: clampedFrame,
                timelineSeconds: timelineSeconds,
                status: status,
                rejectionReason: reason
            )
        }

        if isTransientIllumination(samples: ordered, around: resolvedFrame) {
            return baseResult(.rejected, .transientIlluminationVeto)
        }
        if isGradualFade(samples: ordered, around: resolvedFrame) {
            // A monotonic luma ramp is either an in-scene exposure/lighting fade
            // (spatial layout unchanged → veto as before) or a cross-scene
            // dissolve (layout morphs while brightness ramps → a real edit
            // point). Emit the dissolve's midpoint as the confirmed cut instead
            // of dropping it (research Track B: gradual-transition midpoint).
            if let midpointFrame = dissolveMidpointFrame(
                samples: ordered,
                around: resolvedFrame,
                totalFrames: totalFrames
            ) {
                return VideoCutBoundaryVerificationResult(
                    frame: midpointFrame,
                    provisionalFrame: clampedFrame,
                    timelineSeconds: FrameTimeQuantizer.time(for: midpointFrame, fps: fps),
                    status: .confirmed,
                    rejectionReason: nil
                )
            }
            return baseResult(.rejected, .fadeVeto)
        }
        if transition.edgeDelta >= 0.18,
           transition.histogramDelta < 0.12,
           transition.lumaDelta < 0.12 {
            return baseResult(.rejected, .cameraMotionVeto)
        }
        if let temporalFrame = temporallyIsolatedCutFrame(
            samples: ordered, around: clampedFrame, radius: searchRadiusFrames
        ) {
            return VideoCutBoundaryVerificationResult(
                frame: temporalFrame,
                provisionalFrame: clampedFrame,
                timelineSeconds: FrameTimeQuantizer.time(for: temporalFrame, fps: fps),
                status: .confirmed,
                rejectionReason: nil
            )
        }
        if transition.histogramDelta < 0.10,
           transition.lumaDelta < 0.10 {
            // Same-shot visually, but a real edit cut on a talking-head clip lands
            // on an audio pause. Rescue it when a speech edge is nearby.
            let audioRadius = audioConfirmRadiusFrames ?? max(
                4,
                FrameTimeQuantizer.frame(for: 0.15, fps: fps, mode: .nearest)
            )
            let audio = VideoCutBoundaryAudioConfirmationPolicy.confirm(
                provisionalFrame: resolvedFrame,
                speechRanges: speechRanges,
                fps: fps,
                radiusFrames: audioRadius
            )
            if audio.decision == .audioConfirmed {
                let confirmedFrame = min(max(1, audio.frame), max(1, totalFrames - 1))
                return VideoCutBoundaryVerificationResult(
                    frame: confirmedFrame,
                    provisionalFrame: clampedFrame,
                    timelineSeconds: FrameTimeQuantizer.time(for: confirmedFrame, fps: fps),
                    status: .audioConfirmed,
                    rejectionReason: nil
                )
            }
            return baseResult(.rejected, .sameSceneVeto)
        }
        if isConfirmedHardCut(transition) {
            return baseResult(.confirmed, nil)
        }
        if let recoverySeedFrame,
           abs(resolvedFrame - recoverySeedFrame) <= max(1, searchRadiusFrames),
           transitionScore(transition) >= 0.08 {
            // A sealed-runtime hard peak may be color-discriminative while the
            // legacy luma verifier lands just below its hard-cut rails. Only a
            // prequalified recovery seed can use this path, and fade, motion and
            // same-scene vetoes above remain final.
            return baseResult(.confirmed, nil)
        }
        return baseResult(.rejected, .insufficientVisualDelta)
    }

    /// A one-frame exposure pulse returns to the same spatial image. Its entry
    /// and exit can both exceed the hard-cut threshold, so this veto must also
    /// precede the hard-cut and recovery-seed fallbacks. Mixed spatial changes
    /// (including an inserted different shot) are not illumination evidence.
    private static func isTransientIllumination(
        samples: [VideoCutBoundaryDetectionSample], around frame: Int
    ) -> Bool {
        guard samples.count >= 3 else { return false }
        for index in 1..<(samples.count - 1) {
            let before = samples[index - 1], pulse = samples[index], after = samples[index + 1]
            guard pulse.frame - before.frame == 1, after.frame - pulse.frame == 1,
                  frame == pulse.frame || frame == after.frame,
                  before.spatialSignature.count >= 4,
                  before.spatialSignature.count == pulse.spatialSignature.count,
                  before.spatialSignature.count == after.spatialSignature.count else { continue }
            let differences = zip(before.spatialSignature, pulse.spatialSignature).map { $1 - $0 }
            let totalChange = differences.reduce(0) { $0 + abs($1) }
            let peak = totalChange / Double(differences.count)
            guard peak >= 0.05,
                  abs(differences.reduce(0, +)) >= totalChange * 0.9 else { continue }
            let returnChange = VideoCutBoundaryDetectionPolicy.meanAbsoluteDifference(
                before.spatialSignature, after.spatialSignature
            )
            if returnChange <= peak * 0.2 { return true }
        }
        return false
    }

    /// A cut changes between two locally stable shots. Requiring close source
    /// samples on both sides rejects sampled flashes and sustained motion,
    /// while admitting spatial edits with matching global brightness/color.
    private static func temporallyIsolatedCutFrame(
        samples: [VideoCutBoundaryDetectionSample], around frame: Int, radius: Int,
        minimumScore: Double = 0.09
    ) -> Int? {
        guard samples.count >= 4 else { return nil }
        func difference(_ lhs: VideoCutBoundaryDetectionSample, _ rhs: VideoCutBoundaryDetectionSample) -> Double {
            VideoCutBoundaryDetectionPolicy.meanAbsoluteDifference(lhs.spatialSignature, rhs.spatialSignature) * 0.45
                + histogramDistance(lhs.lumaHistogram, rhs.lumaHistogram) * 0.35
                + abs(lhs.luma - rhs.luma) * 0.20
        }
        var bestFrame: Int?
        var bestScore = 0.0
        for index in 1..<(samples.count - 2) {
            let before = samples[index - 1]
            let left = samples[index]
            let right = samples[index + 1]
            let after = samples[index + 2]
            guard (1...2).contains(left.frame - before.frame),
                  (1...2).contains(right.frame - left.frame),
                  (1...2).contains(after.frame - right.frame),
                  abs(right.frame - frame) <= max(0, radius) else { continue }
            if abs(left.edge - right.edge) >= 0.18,
               histogramDistance(left.lumaHistogram, right.lumaHistogram) < 0.12,
               abs(left.luma - right.luma) < 0.12 { continue }
            let peak = difference(left, right)
            let neighboringChange = max(difference(before, left), difference(right, after))
            guard peak >= minimumScore,
                  peak > neighboringChange * 3,
                  difference(before, after) >= peak * 0.75,
                  peak > bestScore else { continue }
            bestFrame = right.frame
            bestScore = peak
        }
        return bestFrame
    }

    private static func transitionScore(
        _ transition: (
            previous: VideoCutBoundaryDetectionSample,
            current: VideoCutBoundaryDetectionSample,
            histogramDelta: Double,
            lumaDelta: Double,
            edgeDelta: Double
        )
    ) -> Double {
        transition.histogramDelta * 0.70 + transition.lumaDelta * 0.20 + transition.edgeDelta * 0.10
    }

    private static func isConfirmedHardCut(
        _ transition: (
            previous: VideoCutBoundaryDetectionSample,
            current: VideoCutBoundaryDetectionSample,
            histogramDelta: Double,
            lumaDelta: Double,
            edgeDelta: Double
        )
    ) -> Bool {
        (transition.histogramDelta >= 0.22 && transition.lumaDelta >= 0.18)
            || transition.lumaDelta >= 0.32
            || (transition.histogramDelta >= 0.30 && transition.edgeDelta >= 0.08)
    }

    /// Distinguishes a cross-scene dissolve from an in-scene lighting fade
    /// inside a gradual luma ramp: a dissolve rearranges the spatial layout
    /// between the ramp's endpoints, a lighting fade keeps it. Returns the
    /// ramp's luma-midpoint frame (the conventional cut placement for gradual
    /// transitions) when the endpoint spatial signatures diverge, nil when the
    /// layout is static or the samples carry no spatial signature.
    private static func dissolveMidpointFrame(
        samples: [VideoCutBoundaryDetectionSample],
        around frame: Int,
        totalFrames: Int,
        minimumEndpointSpatialDelta: Double = 0.14
    ) -> Int? {
        let window = samples.filter { abs($0.frame - frame) <= 2 }
        guard window.count >= 4,
              let first = window.first,
              let last = window.last,
              !first.spatialSignature.isEmpty,
              !last.spatialSignature.isEmpty else {
            return nil
        }
        let endpointSpatialDelta = VideoCutBoundaryDetectionPolicy.meanAbsoluteDifference(
            first.spatialSignature,
            last.spatialSignature
        )
        guard endpointSpatialDelta >= minimumEndpointSpatialDelta else { return nil }
        let midLuma = (first.luma + last.luma) / 2
        let midpoint = window.min(by: { abs($0.luma - midLuma) < abs($1.luma - midLuma) })?.frame ?? frame
        return min(max(1, midpoint), max(1, totalFrames - 1))
    }

    private static func isGradualFade(
        samples: [VideoCutBoundaryDetectionSample],
        around frame: Int
    ) -> Bool {
        let window = samples.filter { abs($0.frame - frame) <= 2 }
        guard window.count >= 4 else { return false }
        let deltas = zip(window, window.dropFirst()).map { current, next in
            abs(next.luma - current.luma)
        }
        guard let maxDelta = deltas.max(), maxDelta <= 0.18 else { return false }
        let ascending = zip(window, window.dropFirst()).allSatisfy { current, next in
            next.luma >= current.luma
        }
        let descending = zip(window, window.dropFirst()).allSatisfy { current, next in
            next.luma <= current.luma
        }
        guard ascending || descending else { return false }
        let totalLumaDelta = abs((window.last?.luma ?? 0) - (window.first?.luma ?? 0))
        return totalLumaDelta >= 0.22
    }

    private static func histogramDistance(_ lhs: [Double], _ rhs: [Double]) -> Double {
        let count = min(lhs.count, rhs.count)
        guard count > 0 else { return 0 }
        let distance = zip(lhs.prefix(count), rhs.prefix(count))
            .map { abs($0 - $1) }
            .reduce(0, +)
        return distance * 0.5
    }
}

/// Request-local decisions shared by progressive publication and final commit.
/// No project state or global cache is owned here.
actor VideoCutMotionBoundaryReview {
    typealias Samples = @Sendable (Int) async -> [VideoCutBoundaryDetectionSample]?
    private let sourceFPS: Double
    private let totalFrames: Int
    private let samples: Samples
    private var decisions: [Int: VideoCutBoundaryVerificationResult] = [:]

    init(sourceFPS: Double, totalFrames: Int, samples: @escaping Samples) {
        self.sourceFPS = sourceFPS
        self.totalFrames = totalFrames
        self.samples = samples
    }

    func review(frame: Int) async -> VideoCutBoundaryVerificationResult {
        if let existing = decisions[frame] { return existing }
        let captured = Task.isCancelled ? nil : await samples(frame)
        let result = VideoCutBoundaryVerificationPolicy.reviewMotionBoundary(
            frame: frame, samples: Task.isCancelled ? [] : captured ?? [],
            sourceFPS: sourceFPS, totalFrames: totalFrames
        )
        decisions[frame] = result
        return result
    }

    func acceptedFrames(_ frames: [Int]) -> [Int] {
        frames.filter { decisions[$0]?.status != .rejected }
    }
}

nonisolated enum VideoCutBoundaryBackgroundDetector {
    static let defaultMaximumSampleCount = 48

    @concurrent
    static func motionVerificationSamples(
        in asset: AVAsset, frame: Int, fps: Double, totalFrames: Int,
        duration: TimeInterval, taskPriority: TaskPriority? = nil
    ) async -> [VideoCutBoundaryDetectionSample]? {
        guard !Task.isCancelled, frame >= 2, frame + 2 < totalFrames,
              let track = try? await asset.loadTracks(withMediaType: .video).first,
              let origin = try? VideoCutAnalysisWindowedRunner.firstPresentationTime(
                asset: asset, track: track
              ) else { return nil }
        return await sequentialFrameSamples(
            from: asset, fps: fps, duration: duration,
            frameRange: (frame - 2)...(frame + 2), sourceOrigin: origin,
            taskPriority: taskPriority
        )
    }

    static func detect(
        in asset: AVAsset,
        fps: Double,
        totalFrames: Int,
        duration: TimeInterval,
        maximumSampleCount: Int = defaultMaximumSampleCount,
        speechRanges: [WaveformSpeechRange] = []
    ) async -> VideoCutBoundaryDetectionResult {
        let started = DiagnosticsClock.now()
        guard totalFrames > 1, duration > 0, maximumSampleCount >= 2 else {
            return VideoCutBoundaryDetectionResult(
                frames: [],
                sampleCount: 0,
                verificationSampleCount: 0,
                verificationResults: [],
                durationSeconds: 0
            )
        }

        let normalizedFPS = FrameTimeQuantizer.normalizeFPS(fps)
        let times = sampleTimes(duration: duration, maximumSampleCount: maximumSampleCount)
        let samples = await imageSamples(from: asset, times: times, fps: normalizedFPS)
        let minimumDistance = max(
            12,
            FrameTimeQuantizer.frame(for: 0.45, fps: normalizedFPS, mode: .nearest)
        )
        let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: samples,
            totalFrames: totalFrames,
            minimumDistanceFrames: minimumDistance
        )
        let verificationSamples = await exactFrameVerificationSamples(
            from: asset,
            provisionalFrames: frames,
            fps: normalizedFPS,
            totalFrames: totalFrames
        )
        let verificationResults = frames.map { frame in
            VideoCutBoundaryVerificationPolicy.verify(
                provisionalFrame: frame,
                samples: verificationSamples.filter { abs($0.frame - frame) <= 2 },
                sourceFPS: normalizedFPS,
                totalFrames: totalFrames,
                speechRanges: speechRanges
            )
        }
        return VideoCutBoundaryDetectionResult(
            frames: frames,
            sampleCount: samples.count,
            verificationSampleCount: verificationSamples.count,
            verificationResults: verificationResults,
            durationSeconds: DiagnosticsClock.elapsedSeconds(since: started)
        )
    }

    /// Standalone frame-precise video-cut detection for the "클립 분석" (clip
    /// analysis) menu, decoupled from speech VAD. It samples finely (default every
    /// ~0.35s so a provisional boundary is at most ~0.35s off) and then frame-steps
    /// a window around each provisional cut to snap it to the exact 1-frame boundary
    /// (owner V1: "1프레임 오차마저도 정밀하게 컷의 경계를 찾아서 분리").
    /// `precisionStep` is the owner's −10…+10 slider (0 = tuned default): higher
    /// samples finer, while lower is faster and coarser. Precision must never
    /// weaken the visual acceptance threshold; doing so turns ordinary camera
    /// motion into cuts exactly when the user asks for the most accurate result.
    /// `onProgress` reports 0…1 completion for the analysis progress bar.
    /// `onResolvedBoundary` fires as soon as one boundary's precision window is
    /// resolved, allowing the editor to display completed clip splits without
    /// waiting for the remaining candidates.
    static func detectPreciseClipCuts(
        in asset: AVAsset,
        fps: Double,
        totalFrames: Int,
        duration: TimeInterval,
        coarseSampleInterval: TimeInterval = 0.35,
        maximumCoarseSampleCount: Int = 4000,
        precisionStep: Int = 0,
        recoverySeedFrames: [Int] = [],
        speechRanges: [WaveformSpeechRange] = [],
        taskPriority: TaskPriority? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil,
        onResolvedBoundary: (@Sendable (_ frame: Int, _ boundaryIndex: Int) async -> Void)? = nil
    ) async -> VideoCutBoundaryDetectionResult {
        let started = DiagnosticsClock.now()
        let normalizedFPS = FrameTimeQuantizer.normalizeFPS(fps)
        guard totalFrames > 1, duration > 0, normalizedFPS > 0 else {
            onProgress?(1)
            return VideoCutBoundaryDetectionResult(
                frames: [], sampleCount: 0, verificationSampleCount: 0,
                verificationResults: [], durationSeconds: 0
            )
        }

        let step = Double(max(-10, min(10, precisionStep)))
        // Precision controls temporal sampling, not visual truth. The previous
        // +10 path multiplied every threshold by 0.2 and reduced NMS to 0.1 s;
        // the owner device run consequently promoted 726 boundaries from a
        // 326.6 s clip. Keep the tuned acceptance floor at high precision.
        let sensitivityScale = detectionSensitivityScale(precisionStep: precisionStep)
        let recoverySeedSet = Set(recoverySeedFrames.filter {
            $0 > 0 && $0 < totalFrames
        })
        // Speed contract (owner): -10 must be the FASTEST mode. Negative steps
        // widen the coarse interval steeply (at -10 ≈ 4.5x → ~1.6s spacing on the
        // seek path), while non-negative steps keep the fine spacing; >= +5 switches
        // to the sequential full scan where recall outranks elapsed time.
        let intervalScale = step >= 0
            ? max(0.5, 1.0 - step * 0.03)
            : (1.0 + (-step) * 0.35)

        // Sequential full scan: decode every frame in order at a tiny resolution via
        // AVAssetReader and detect transitions at 1-frame precision in ONE pass — no
        // sample cap, no seek storm, no coarse/fine gap for a cut to hide in
        // (research gap #2). Device measurement (DEX-102): full scan costs ~+45%
        // elapsed at +10 and ~3.2x at -10 vs the seek path, so it is the RECALL
        // price, not a free upgrade. Precision-threshold path selection: the full
        // scan runs only in recall-priority territory (high precision), while
        // default/low precision keeps the fast two-pass seek path.
        let prefersSequentialFullScan = precisionStep >= Self.sequentialScanMinimumPrecisionStep
        if prefersSequentialFullScan,
           let sequentialSamples = await sequentialFrameSamples(
            from: asset,
            fps: normalizedFPS,
            duration: duration,
            taskPriority: taskPriority,
            onProgress: onProgress.map { cb in { @Sendable fraction in cb(fraction * 0.95) } }
        ), sequentialSamples.count >= 2 {
            let minimumDistance = nonMaximumSuppressionFrames(fps: normalizedFPS, precisionStep: precisionStep)
            let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
                from: sequentialSamples,
                totalFrames: totalFrames,
                minimumDistanceFrames: minimumDistance,
                sensitivityScale: sensitivityScale
            )
            let verificationCandidates = Array(Set(frames).union(recoverySeedSet)).sorted()
            var confirmedFrames: [Int] = []
            var verificationResults: [VideoCutBoundaryVerificationResult] = []
            for frame in verificationCandidates {
                let verification = VideoCutBoundaryVerificationPolicy.verify(
                    provisionalFrame: frame,
                    samples: VideoCutBoundaryVerificationPolicy.nearbySamples(
                        in: sequentialSamples, around: frame
                    ),
                    sourceFPS: normalizedFPS,
                    totalFrames: totalFrames,
                    speechRanges: speechRanges,
                    recoverySeedFrame: recoverySeedSet.contains(frame) ? frame : nil
                )
                let isConfirmed = verification.status == .confirmed
                    || verification.status == .audioConfirmed
                if isConfirmed,
                   confirmedFrames.contains(where: {
                       abs($0 - verification.frame) < minimumDistance
                   }) {
                    continue
                }
                verificationResults.append(verification)
                if isConfirmed {
                    confirmedFrames.append(verification.frame)
                }
            }
            for (index, frame) in confirmedFrames.enumerated() {
                await onResolvedBoundary?(frame, index)
            }
            onProgress?(1)
            return VideoCutBoundaryDetectionResult(
                frames: confirmedFrames,
                sampleCount: sequentialSamples.count,
                verificationSampleCount: sequentialSamples.count,
                verificationResults: verificationResults,
                durationSeconds: DiagnosticsClock.elapsedSeconds(since: started)
            )
        }

        // Coarse pass: dense enough that the provisional error is under the sample
        // interval, keeping the frame-step refinement window small.
        let targetInterval = max(0.1, coarseSampleInterval * intervalScale)
        let coarseCount = min(maximumCoarseSampleCount, max(2, Int((duration / targetInterval).rounded(.up))))
        // effective-interval-honors-cap: on a long video the sample cap widens the
        // real spacing past the slider's target, so the provisional error grows too.
        // Derive the fine-refinement radius from the ACTUAL spacing (not the target),
        // otherwise a capped run silently refines too narrow a window and MISSES the
        // true boundary (owner: 긴 영상에서 슬라이더가 안 먹고 컷을 놓침).
        let effectiveInterval = duration / Double(coarseCount)
        let interval = max(targetInterval, effectiveInterval)
        let coarseTimes = (0..<coarseCount).map { index -> NSValue in
            let seconds = min(duration, (Double(index) + 0.5) * effectiveInterval)
            return NSValue(
                time: FrameTimeQuantizer.cmTime(
                    for: seconds,
                    fps: normalizedFPS,
                    mode: .nearest
                )
            )
        }
        // Coarse pass is ~60% of the work, fine pass ~40%.
        let coarseSamples = await imageSamples(
            from: asset, times: coarseTimes, fps: normalizedFPS,
            onProgress: onProgress.map { cb in { @Sendable fraction in cb(fraction * 0.6) } }
        )
        let minimumDistance = nonMaximumSuppressionFrames(fps: normalizedFPS, precisionStep: precisionStep)
        let provisionalFrames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: coarseSamples,
            totalFrames: totalFrames,
            minimumDistanceFrames: minimumDistance,
            sensitivityScale: sensitivityScale
        )
        let refinementCandidates = Array(Set(provisionalFrames).union(recoverySeedSet)).sorted()
        guard !refinementCandidates.isEmpty else {
            onProgress?(1)
            return VideoCutBoundaryDetectionResult(
                frames: [], sampleCount: coarseSamples.count, verificationSampleCount: 0,
                verificationResults: [], durationSeconds: DiagnosticsClock.elapsedSeconds(since: started)
            )
        }

        // Fine pass: frame-step a window spanning the coarse interval on each side of
        // every provisional boundary, then snap to the peak transition frame.
        let fineRadiusFrames = max(
            2,
            FrameTimeQuantizer.frame(
                for: interval,
                fps: normalizedFPS,
                mode: .nearest
            ) + 2
        )
        let clampedMaxFrame = max(1, totalFrames - 1)
        // Decode the union of fine windows in one ordered image sequence.
        // Resolve one candidate window at a time. Previously all fine samples
        // were collected before any split could be applied, so the timeline
        // stayed as one clip until analysis reached 100%. A completed window now
        // emits immediately while later windows continue decoding.
        var confirmedFrames: [Int] = []
        var verificationResults: [VideoCutBoundaryVerificationResult] = []
        var fineSamplesByFrame: [Int: VideoCutBoundaryDetectionSample] = [:]
        var exactImageSamplesByFrame: [Int: VideoCutBoundaryDetectionSample] = [:]
        let fineGenerator = AVAssetImageGenerator(asset: asset)
        fineGenerator.appliesPreferredTrackTransform = true
        fineGenerator.maximumSize = CGSize(width: 144, height: 81)
        fineGenerator.requestedTimeToleranceBefore = .zero
        fineGenerator.requestedTimeToleranceAfter = .zero
        defer { fineGenerator.cancelAllCGImageGeneration() }
        var pendingFrames = Set<Int>()
        for provisional in refinementCandidates {
            let center = min(max(1, provisional), clampedMaxFrame)
            let strideFrames = recoverySeedSet.contains(provisional) ? 1 : 2
            let firstFrame = max(0, center - fineRadiusFrames)
            pendingFrames.formUnion(
                stride(from: firstFrame,
                       through: min(clampedMaxFrame, center + fineRadiusFrames), by: strideFrames)
            )
        }
        let fineTimes = pendingFrames.sorted().map { FrameTimeQuantizer.cmTime(for: $0, fps: normalizedFPS) }
        var images = fineGenerator.images(for: fineTimes).makeAsyncIterator()
        let featureScratch = CutBoundaryImageFeatureScratch()
        let candidateCount = max(1, refinementCandidates.count)
        for (candidateIndex, provisional) in refinementCandidates.enumerated() {
            let center = min(max(1, provisional), clampedMaxFrame)
            let windowStartFrame = max(0, center - fineRadiusFrames)
            let windowEndFrame = min(clampedMaxFrame, center + fineRadiusFrames)
            let requiredFrames = windowStartFrame...windowEndFrame
            while requiredFrames.contains(where: { pendingFrames.contains($0) }),
                  !Task.isCancelled, let result = await images.next() {
                switch result {
                case let .success(requestedTime, image, actualTime):
                    pendingFrames.remove(FrameTimeQuantizer.frame(for: requestedTime, fps: normalizedFPS))
                    if let features = featureScratch.features(from: image) {
                        let frame = FrameTimeQuantizer.frame(
                            for: actualTime.isValid ? actualTime : requestedTime, fps: normalizedFPS
                        )
                        exactImageSamplesByFrame[frame] = VideoCutBoundaryDetectionSample(
                            frame: frame, luma: features.luma, edge: features.edge,
                            lumaHistogram: features.lumaHistogram, spatialSignature: features.spatial
                        )
                    }
                case let .failure(requestedTime, _):
                    pendingFrames.remove(FrameTimeQuantizer.frame(for: requestedTime, fps: normalizedFPS))
                }
            }
            if Task.isCancelled { break }
            onProgress?(0.6 + Double(candidateIndex + 1) / Double(candidateCount) * 0.4)
            // VFR may return a neighboring source frame for an exact time.
            // Keep actual PTS-derived frames rather than filtering by request parity.
            var window = (windowStartFrame...windowEndFrame).compactMap { exactImageSamplesByFrame[$0] }
            if window.count < 2,
               let decodedWindow = await sequentialFrameSamples(
                from: asset,
                fps: normalizedFPS,
                duration: duration,
                frameRange: windowStartFrame...windowEndFrame,
                taskPriority: taskPriority
               ) {
                window = decodedWindow
            }
            for sample in window {
                fineSamplesByFrame[sample.frame] = sample
            }
            let refined = VideoCutBoundaryDetectionPolicy.refinedCutFrame(from: window) ?? provisional
            let clamped = min(max(1, refined), clampedMaxFrame)
            let verificationFrames = max(0, clamped - 4)...min(clampedMaxFrame, clamped + 4)
            let exactWindow = verificationFrames.compactMap { exactImageSamplesByFrame[$0] }
            for sample in exactWindow { fineSamplesByFrame[sample.frame] = sample }
            let verification = VideoCutBoundaryVerificationPolicy.verify(
                provisionalFrame: clamped,
                samples: exactWindow.count >= 4
                    ? exactWindow
                    : window.filter { abs($0.frame - clamped) <= 2 },
                sourceFPS: normalizedFPS,
                totalFrames: totalFrames,
                speechRanges: speechRanges,
                recoverySeedFrame: recoverySeedSet.contains(provisional) ? provisional : nil
            )
            let isConfirmed = verification.status == .confirmed
                || verification.status == .audioConfirmed
            guard isConfirmed else {
                verificationResults.append(verification)
                continue
            }
            let confirmed = verification.frame
            if !confirmedFrames.contains(where: { abs($0 - confirmed) < minimumDistance }) {
                verificationResults.append(verification)
                confirmedFrames.append(confirmed)
                await onResolvedBoundary?(confirmed, confirmedFrames.count - 1)
            }
        }
        confirmedFrames.sort()
        let fineSamples = fineSamplesByFrame.values.sorted { $0.frame < $1.frame }
        onProgress?(1)
        return VideoCutBoundaryDetectionResult(
            frames: confirmedFrames,
            sampleCount: coarseSamples.count,
            verificationSampleCount: fineSamples.count,
            verificationResults: verificationResults,
            durationSeconds: DiagnosticsClock.elapsedSeconds(since: started)
        )
    }

    /// Precision threshold at/above which the sequential full scan runs (recall
    /// mode pays the measured ~1.5x elapsed for exhaustive coverage; below this the
    /// fast two-pass seek path is used). DEX-102 device measurement drove this.
    static let sequentialScanMinimumPrecisionStep = 5

    static func detectionSensitivityScale(precisionStep: Int) -> Double {
        let step = Double(max(-10, min(10, precisionStep)))
        return 1.0 + max(0, -step) * 0.04
    }

    /// Non-maximum-suppression distance (in frames) for cut detection, scaled by the
    /// precision slider: +10 may retain deliberate fast cuts down to 0.25 s,
    /// while the default keeps the conservative ~0.45 s spacing. The previous
    /// 0.1 s floor admitted one candidate per coarse sample in ordinary motion.
    /// Pure/testable.
    static func nonMaximumSuppressionFrames(fps: Double, precisionStep: Int) -> Int {
        let normalizedFPS = FrameTimeQuantizer.normalizeFPS(fps)
        let step = Double(max(-10, min(10, precisionStep)))
        let nmsSeconds = max(0.25, 0.45 - max(0, step) * 0.02)
        return max(
            3,
            FrameTimeQuantizer.frame(
                for: nmsSeconds,
                fps: normalizedFPS,
                mode: .nearest
            )
        )
    }

    private static func sampleTimes(duration: TimeInterval, maximumSampleCount: Int) -> [NSValue] {
        let count = min(maximumSampleCount, max(2, Int(duration.rounded(.up))))
        let step = duration / Double(count)
        return (0..<count).map { index in
            let seconds = min(duration, (Double(index) + 0.5) * step)
            return NSValue(
                time: FrameTimeQuantizer.cmTime(seconds: seconds, preferredTimescale: 600)
            )
        }
    }

    private static func exactFrameVerificationSamples(
        from asset: AVAsset,
        provisionalFrames: [Int],
        fps: Double,
        totalFrames: Int,
        searchRadiusFrames: Int = 2
    ) async -> [VideoCutBoundaryDetectionSample] {
        guard !provisionalFrames.isEmpty, totalFrames > 1 else { return [] }
        let clampedMaxFrame = max(0, totalFrames - 1)
        let frames = Set(provisionalFrames.flatMap { frame in
            let center = min(max(1, frame), clampedMaxFrame)
            return (center - searchRadiusFrames)...(center + searchRadiusFrames)
        }.map { min(max(0, $0), clampedMaxFrame) })
        let times = frames.sorted().map { frame in
            NSValue(time: FrameTimeQuantizer.cmTime(for: frame, fps: fps))
        }
        return await imageSamples(
            from: asset,
            times: times,
            fps: fps,
            requestedTimeToleranceBefore: .zero,
            requestedTimeToleranceAfter: .zero
        )
    }

    /// Sequential full-scan sampler: AVAssetReader decodes every video frame in
    /// presentation order, scaled at decode time to a tiny 32×18 buffer, and each
    /// frame becomes a detection sample. Hardware decode makes this far faster than
    /// per-frame seeking, and per-frame features at 576 px are trivially cheap.
    /// Returns nil when the reader cannot be constructed/started so callers can
    /// fall back to the seek-based path.
    private static func sequentialFrameSamples(
        from asset: AVAsset,
        fps: Double,
        duration: TimeInterval,
        frameRange: ClosedRange<Int>? = nil,
        sourceOrigin: CMTime = .zero,
        taskPriority: TaskPriority? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async -> [VideoCutBoundaryDetectionSample]? {
        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first else {
            return nil
        }
        let sendableAsset = asset
        let sendableTrack = videoTrack
        // Decode priority follows the adaptive budget: full-speed while the
        // editor is idle, backing off under interaction/thermal/memory stress.
        let decodePriority = taskPriority ?? AdaptiveResourceGovernor.shared.currentBudget.analysisTaskPriority
        let decodeTask = Task.detached(
            priority: decodePriority
        ) { () -> [VideoCutBoundaryDetectionSample]? in
            guard let reader = try? AVAssetReader(asset: sendableAsset) else { return nil }
            let output = AVAssetReaderTrackOutput(
                track: sendableTrack,
                outputSettings: [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                    kCVPixelBufferWidthKey as String: 32,
                    kCVPixelBufferHeightKey as String: 18
                ]
            )
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else { return nil }
            reader.add(output)
            let progressStartSeconds: Double
            let progressDurationSeconds: Double
            if let frameRange {
                let startFrame = max(0, frameRange.lowerBound)
                let endFrame = max(startFrame, frameRange.upperBound)
                let startTime = FrameTimeQuantizer.cmTime(for: startFrame, fps: fps)
                let endTime = FrameTimeQuantizer.cmTime(for: endFrame + 1, fps: fps)
                reader.timeRange = CMTimeRange(
                    start: sourceOrigin + startTime, end: sourceOrigin + endTime
                )
                progressStartSeconds = FrameTimeQuantizer.seconds(from: startTime)
                progressDurationSeconds = max(
                    0,
                    FrameTimeQuantizer.seconds(from: endTime) - progressStartSeconds
                )
            } else {
                progressStartSeconds = 0
                progressDurationSeconds = duration
            }
            guard reader.startReading() else { return nil }

            var samples: [VideoCutBoundaryDetectionSample] = []
            let estimatedSampleCount = frameRange.map {
                max(2, $0.upperBound - $0.lowerBound + 1)
            } ?? FrameTimeQuantizer.frameCount(
                    duration: duration,
                    fps: fps,
                    mode: .ceil
                ) + 16
            samples.reserveCapacity(estimatedSampleCount)
            var lastReportedProgressPercent = -1
            while !Task.isCancelled, let sampleBuffer = output.copyNextSampleBuffer() {
                guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { continue }
                let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer) - sourceOrigin
                let seconds = FrameTimeQuantizer.seconds(from: presentationTime)
                guard let features = features(fromPixelBuffer: pixelBuffer) else { continue }
                samples.append(
                    VideoCutBoundaryDetectionSample(
                        frame: FrameTimeQuantizer.frame(
                            for: presentationTime,
                            fps: fps,
                            mode: .nearest
                        ),
                        luma: features.luma,
                        edge: features.edge,
                        lumaHistogram: features.lumaHistogram,
                        spatialSignature: features.spatial
                    )
                )
                if progressDurationSeconds > 0, let onProgress {
                    let fraction = (seconds - progressStartSeconds) / progressDurationSeconds
                    let percent = Int(fraction * 100)
                    if percent > lastReportedProgressPercent {
                        lastReportedProgressPercent = percent
                        onProgress(min(1, max(0, fraction)))
                    }
                }
                if BackgroundAnalysisInteractionGate.shared.isInteractionActive
                    || samples.count.isMultiple(of: 16) {
                    await BackgroundAnalysisInteractionGate.shared
                        .waitUntilInteractionEnds()
                    await Task.yield()
                }
            }
            guard !Task.isCancelled else {
                reader.cancelReading()
                return nil
            }
            guard reader.status == .completed, samples.count >= 2 else {
                reader.cancelReading()
                return nil
            }
            // Presentation order is already ascending; keep one sample per frame.
            var lastFrame = Int.min
            var deduplicated: [VideoCutBoundaryDetectionSample] = []
            deduplicated.reserveCapacity(samples.count)
            for sample in samples where sample.frame != lastFrame {
                deduplicated.append(sample)
                lastFrame = sample.frame
            }
            return deduplicated
        }
        return await withTaskCancellationHandler {
            await decodeTask.value
        } onCancel: {
            decodeTask.cancel()
        }
    }

    /// Same features as `features(from:)` computed directly from a decode-scaled
    /// BGRA pixel buffer (no CGContext redraw needed).
    private static func features(
        fromPixelBuffer pixelBuffer: CVPixelBuffer
    ) -> (luma: Double, edge: Double, lumaHistogram: [Double], spatial: [Double])? {
        guard CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard width > 1, height > 0 else { return nil }
        let pixels = baseAddress.assumingMemoryBound(to: UInt8.self)

        var lumaValues = [Double](repeating: 0, count: width * height)
        var histogram = [Double](repeating: 0, count: 8)
        var lumaSum = 0.0
        for y in 0..<height {
            let row = y * bytesPerRow
            for x in 0..<width {
                let offset = row + x * 4
                // BGRA byte order.
                let blue = Double(pixels[offset]) / 255
                let green = Double(pixels[offset + 1]) / 255
                let red = Double(pixels[offset + 2]) / 255
                let luma = 0.2126 * red + 0.7152 * green + 0.0722 * blue
                lumaValues[y * width + x] = luma
                lumaSum += luma
                let bucket = min(histogram.count - 1, Int((luma * Double(histogram.count)).rounded(.down)))
                histogram[bucket] += 1
            }
        }
        let count = Double(width * height)
        histogram = histogram.map { $0 / count }
        let spatialAndEdge = spatialSignatureAndEdge(lumaValues: lumaValues, width: width, height: height)
        return (
            luma: lumaSum / count,
            edge: spatialAndEdge.edge,
            lumaHistogram: histogram,
            spatial: spatialAndEdge.spatial
        )
    }

    /// 2D edge energy (mean |∂x|+|∂y|, a Sobel-lite magnitude that responds to
    /// vertical AND horizontal structure — the old feature only measured horizontal
    /// gradients) plus an NxN block-averaged luma grid (the spatial signature used
    /// for frame-difference cut detection).
    private static func spatialSignatureAndEdge(
        lumaValues: [Double], width: Int, height: Int
    ) -> (edge: Double, spatial: [Double]) {
        var edgeSum = 0.0
        var edgeCount = 0
        if width > 1, height > 1 {
            for y in 1..<height {
                for x in 1..<width {
                    let index = y * width + x
                    let gx = abs(lumaValues[index] - lumaValues[index - 1])
                    let gy = abs(lumaValues[index] - lumaValues[index - width])
                    edgeSum += gx + gy
                    edgeCount += 1
                }
            }
        }
        let edge = edgeCount > 0 ? edgeSum / Double(edgeCount) : 0

        let side = VideoCutBoundaryDetectionSample.spatialSignatureSide
        var spatial = [Double](repeating: 0, count: side * side)
        guard width > 0, height > 0 else { return (edge, spatial) }
        for gy in 0..<side {
            let y0 = gy * height / side
            let y1 = max(y0 + 1, (gy + 1) * height / side)
            for gx in 0..<side {
                let x0 = gx * width / side
                let x1 = max(x0 + 1, (gx + 1) * width / side)
                var sum = 0.0
                var n = 0
                for yy in y0..<min(y1, height) {
                    let row = yy * width
                    for xx in x0..<min(x1, width) {
                        sum += lumaValues[row + xx]
                        n += 1
                    }
                }
                spatial[gy * side + gx] = n > 0 ? sum / Double(n) : 0
            }
        }
        return (edge, spatial)
    }

    private static func imageSamples(
        from asset: AVAsset,
        times: [NSValue],
        fps: Double,
        requestedTimeToleranceBefore: CMTime = FrameTimeQuantizer.cmTime(
            seconds: 0.08,
            preferredTimescale: 600
        ),
        requestedTimeToleranceAfter: CMTime = FrameTimeQuantizer.cmTime(
            seconds: 0.08,
            preferredTimescale: 600
        ),
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async -> [VideoCutBoundaryDetectionSample] {
        guard !times.isEmpty, !Task.isCancelled else {
            onProgress?(1)
            return []
        }
        return await withCheckedContinuation { continuation in
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 144, height: 81)
            generator.requestedTimeToleranceBefore = requestedTimeToleranceBefore
            generator.requestedTimeToleranceAfter = requestedTimeToleranceAfter

            let lock = NSLock()
            let total = max(1, times.count)
            var remaining = times.count
            var completed = 0
            var samples: [VideoCutBoundaryDetectionSample] = []
            samples.reserveCapacity(times.count)
            let featureScratch = CutBoundaryImageFeatureScratch()

            generator.generateCGImagesAsynchronously(forTimes: times) { requestedTime, image, actualTime, result, _ in
                autoreleasepool {
                    defer {
                        lock.lock()
                        remaining -= 1
                        completed += 1
                        let progressFraction = Double(completed) / Double(total)
                        let isFinished = remaining == 0
                        let resolved = isFinished ? samples.sorted { $0.frame < $1.frame } : []
                        lock.unlock()
                        onProgress?(progressFraction)
                        if isFinished {
                            continuation.resume(returning: resolved)
                        }
                    }

                    guard result == .succeeded,
                          let image,
                          let features = featureScratch.features(from: image)
                    else {
                        return
                    }
                    let time = actualTime.isValid ? actualTime : requestedTime
                    let frame = FrameTimeQuantizer.frame(
                        for: time,
                        fps: fps,
                        mode: .nearest
                    )
                    let sample = VideoCutBoundaryDetectionSample(
                        frame: frame,
                        luma: features.luma,
                        edge: features.edge,
                        lumaHistogram: features.lumaHistogram,
                        spatialSignature: features.spatial
                    )
                    lock.lock()
                    samples.append(sample)
                    lock.unlock()
                }
            }
        }
    }

    private final class CutBoundaryImageFeatureScratch: @unchecked Sendable {
        private let width = 32
        private let height = 18
        private let bytesPerPixel = 4
        private let bytesPerRow: Int
        private let data: UnsafeMutableRawPointer
        private var context: CGContext?
        private let lock = NSLock()

        init() {
            bytesPerRow = width * bytesPerPixel
            data = UnsafeMutableRawPointer.allocate(
                byteCount: bytesPerRow * height,
                alignment: MemoryLayout<UInt8>.alignment
            )
            data.initializeMemory(as: UInt8.self, repeating: 0, count: bytesPerRow * height)
            context = CGContext(
                data: data,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.interpolationQuality = .low
        }

        deinit {
            context = nil
            data.deallocate()
        }

        func features(from image: CGImage) -> (luma: Double, edge: Double, lumaHistogram: [Double], spatial: [Double])? {
            lock.lock()
            defer { lock.unlock() }
            guard let context else { return nil }
            context.clear(CGRect(x: 0, y: 0, width: width, height: height))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

            let pixels = data.assumingMemoryBound(to: UInt8.self)
            var lumaValues = [Double](repeating: 0, count: width * height)
            var histogram = [Double](repeating: 0, count: 8)
            var lumaSum = 0.0
            for index in 0..<(width * height) {
                let offset = index * bytesPerPixel
                let red = Double(pixels[offset]) / 255
                let green = Double(pixels[offset + 1]) / 255
                let blue = Double(pixels[offset + 2]) / 255
                let luma = 0.2126 * red + 0.7152 * green + 0.0722 * blue
                lumaValues[index] = luma
                lumaSum += luma
                let bucket = min(histogram.count - 1, Int((luma * Double(histogram.count)).rounded(.down)))
                histogram[bucket] += 1
            }

            let count = Double(width * height)
            histogram = histogram.map { $0 / count }
            let spatialAndEdge = spatialSignatureAndEdge(lumaValues: lumaValues, width: width, height: height)
            return (
                luma: lumaSum / count,
                edge: spatialAndEdge.edge,
                lumaHistogram: histogram,
                spatial: spatialAndEdge.spatial
            )
        }
    }
}
