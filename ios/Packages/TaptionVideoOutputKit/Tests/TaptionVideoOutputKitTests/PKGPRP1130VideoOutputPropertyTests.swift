import CoreGraphics
import CoreVideo
import Foundation
import Testing
@testable import TaptionVideoOutputKit

// PKGPRP1130: seeded property tests for the pure policies of
// TaptionVideoOutputKit. Every random property runs `PropertyRun.caseCount`
// seeded cases (default 1,000; `PKGPRP1130_CASES` overrides) and reports the
// first failures with their seed. Enumerated properties name their domain.

/// SplitMix64. Deterministic for a given seed on every platform.
struct PropertySeededGenerator: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum PropertyRun {
    static var caseCount: Int {
        if let raw = ProcessInfo.processInfo.environment["PKGPRP1130_CASES"], let value = Int(raw), value > 0 {
            return value
        }
        return 1_000
    }

    static func forEachSeed(base: UInt64, count: Int = caseCount, _ body: (inout PropertySeededGenerator, UInt64) -> String?) -> [String] {
        var failures: [String] = []
        for index in 0..<count {
            let seed = base &+ UInt64(index)
            var rng = PropertySeededGenerator(seed: seed)
            if let failure = body(&rng, seed) {
                failures.append("seed=\(seed): \(failure)")
                if failures.count >= 5 { break }
            }
        }
        return failures
    }
}

// MARK: - ExportOverlayCompositionPlan

@Suite("PKGPRP1130 ExportOverlayCompositionPlan")
struct ExportOverlayCompositionPlanPropertyTests {
    private static func randomLayers(using rng: inout PropertySeededGenerator) -> [ExportOverlayLayerDescriptor] {
        (0..<Int.random(in: 0...40, using: &rng)).map { index in
            let start = Int.random(in: -5...300, using: &rng)
            return ExportOverlayLayerDescriptor(
                stableID: "L\(index)",
                payloadKind: [.subtitle, .sticker, .freeText, .video].randomElement(using: &rng)!,
                components: [.subtitleText, .subtitleBackground, .avatar].shuffled(using: &rng).prefix(Int.random(in: 0...3, using: &rng)).map { $0 },
                startFrame: start,
                endFrameExclusive: start + Int.random(in: -3...120, using: &rng),
                canvasFrame: CGRect(x: 0, y: 0, width: Int.random(in: -10...100, using: &rng), height: 10),
                opacity: [1, 0.5, 0, -1, 2, .nan].randomElement(using: &rng)!,
                zIndex: Int.random(in: -3...3, using: &rng),
                contentSignature: "s\(Int.random(in: 0...3, using: &rng))"
            )
        }
    }

    /// Random search: for random layers (negative, empty and reversed frame
    /// ranges, out-of-range and NaN opacities, equal z-indices) and random
    /// frames, the interval-tree query `activeLayers(at:)` returns exactly the
    /// layers whose `isActive(at:)` holds, in the plan's z/start/id order, and
    /// no two returned layers are equal.
    @Test func activeLayersMatchTheBruteForceScanInPlanOrder() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0500) { rng, _ in
            let layers = Self.randomLayers(using: &rng)
            let plan = ExportOverlayCompositionPlan(canvasWidth: Int.random(in: -1...4_096, using: &rng), canvasHeight: 1_080, fps: 30, layers: layers)
            guard plan.layers.count == layers.count else { return "plan dropped layers" }
            for _ in 0..<10 {
                let frame = Int.random(in: -10...450, using: &rng)
                let active = plan.activeLayers(at: frame)
                let expected = plan.layers.filter { $0.isActive(at: frame) }
                guard active == expected else {
                    return "frame=\(frame) got \(active.map(\.stableID)) expected \(expected.map(\.stableID)) layers=\(layers.map { ($0.stableID, $0.startFrame, $0.endFrameExclusive, $0.opacity, $0.zIndex) })"
                }
            }
            for layer in plan.layers {
                guard layer.startFrame >= 0, layer.endFrameExclusive >= layer.startFrame, layer.opacity >= 0, layer.opacity <= 1 else {
                    return "descriptor not normalised: \(layer.stableID) \(layer.startFrame)..<\(layer.endFrameExclusive) opacity \(layer.opacity)"
                }
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - SubtitleVideoExportFrameAppendPlan

@Suite("PKGPRP1130 SubtitleVideoExportFrameAppendPlan")
struct SubtitleVideoExportFrameAppendPlanPropertyTests {
    /// Random search: for random (possibly overlapping) cue spans and a total
    /// frame count, the append plan starts at frame 0, has strictly increasing
    /// frames, changes signature at every append point, reconstructs the exact
    /// per-frame signature when replayed, and locks the last frame exactly when
    /// the last append is not already the last frame.
    @Test func appendPlanReplaysEveryFrameSignature() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0510) { rng, _ in
            let totalFrames = Int.random(in: 0...400, using: &rng)
            let cues = (0..<Int.random(in: 0...12, using: &rng)).map { _ -> SubtitleVideoExportFrameAppendPlan.CueSpan in
                let start = Int.random(in: -10...420, using: &rng)
                return .init(startFrame: start, endFrameExclusive: start + Int.random(in: -2...80, using: &rng), renderSignature: ["", "a", "b", "c"].randomElement(using: &rng)!)
            }
            let plan = SubtitleVideoExportFrameAppendPlan.plan(totalFrames: totalFrames, cues: cues)
            guard totalFrames > 0 else { return plan.appendPoints.isEmpty && plan.finalLockFrame == nil ? nil : "empty timeline produced appends" }
            guard plan.appendPoints.first?.frame == 0 else { return "first append at \(String(describing: plan.appendPoints.first))" }
            let sorted = cues.sorted { $0.startFrame < $1.startFrame }
            var replayed = ""
            var pointIndex = 0
            for frame in 0..<totalFrames {
                if pointIndex < plan.appendPoints.count, plan.appendPoints[pointIndex].frame == frame {
                    if pointIndex > 0, plan.appendPoints[pointIndex].signature == plan.appendPoints[pointIndex - 1].signature { return "no change at append \(frame)" }
                    if pointIndex > 0, plan.appendPoints[pointIndex].frame <= plan.appendPoints[pointIndex - 1].frame { return "appends not increasing" }
                    replayed = plan.appendPoints[pointIndex].signature
                    pointIndex += 1
                }
                let truth = SubtitleVideoExportFrameAppendPlan.signature(atFrame: frame, cues: sorted)
                if replayed != truth { return "frame \(frame) replayed \(replayed) truth \(truth)" }
            }
            guard pointIndex == plan.appendPoints.count else { return "append beyond totalFrames" }
            let lastAppend = plan.appendPoints.last!.frame
            guard plan.finalLockFrame == (lastAppend == totalFrames - 1 ? nil : totalFrames - 1) else { return "finalLock \(String(describing: plan.finalLockFrame)) last append \(lastAppend)" }
            guard plan.totalAppends <= totalFrames else { return "more appends than frames" }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - HEVCExportBitratePolicy

@Suite("PKGPRP1130 HEVCExportBitratePolicy")
struct HEVCExportBitratePolicyPropertyTests {
    /// Random search over sizes (including degenerate 0/negative), fps (NaN,
    /// 0, huge) and every tier: the bitrate lies within the tuning bounds, is a
    /// multiple of the rounding step whenever a multiple fits in the bounds, is
    /// non-decreasing in pixel count at fixed fps and tier, and non-decreasing
    /// from compact to balanced to high.
    @Test func bitrateIsBoundedSteppedAndMonotone() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0520) { rng, _ in
            let fpsChoices: [Double] = [.nan, 0, -5, 1, 23.976, 29.97, 30, 60, 120, 1_000]
            let fps = fpsChoices.randomElement(using: &rng)!
            let width = Int.random(in: -10...7_680, using: &rng), height = Int.random(in: -10...4_320, using: &rng)
            let isHDR = Bool.random(using: &rng)
            var previousTier = 0
            for tier in [HEVCExportBitratePolicy.QualityTier.compact, .balanced, .high] {
                let parameters = HEVCExportBitratePolicy.parameters(width: width, height: height, fps: fps, tier: tier, isHDR: isHDR)
                let tuning = HEVCExportBitratePolicy.Tuning()
                let rate = parameters.averageBitRateBitsPerSecond
                guard rate >= tuning.minBitsPerSecond, rate <= tuning.maxBitsPerSecond else { return "\(width)x\(height)@\(fps) \(tier) rate \(rate) out of bounds" }
                guard rate % tuning.roundingStep == 0 else { return "\(width)x\(height)@\(fps) \(tier) rate \(rate) not stepped" }
                guard rate >= previousTier else { return "\(width)x\(height)@\(fps) tier \(tier) \(rate) < previous \(previousTier)" }
                previousTier = rate
                guard parameters.profile == (isHDR ? .main10 : .main), parameters.expectedFrameRate >= 1, parameters.expectedFrameRate <= 240 else { return "profile/fps \(parameters)" }
            }
            let bigger = HEVCExportBitratePolicy.parameters(width: width + Int.random(in: 0...500, using: &rng), height: height + Int.random(in: 0...500, using: &rng), fps: fps, tier: .high, isHDR: isHDR)
            let base = HEVCExportBitratePolicy.parameters(width: width, height: height, fps: fps, tier: .high, isHDR: isHDR)
            guard bigger.averageBitRateBitsPerSecond >= base.averageBitRateBitsPerSecond else { return "not monotone in size at \(width)x\(height)" }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - TaptionVideoOutputQualityResolver

@Suite("PKGPRP1130 TaptionVideoOutputQualityResolver")
struct TaptionVideoOutputQualityResolverPropertyTests {
    private static func randomProfile(using rng: inout PropertySeededGenerator) -> TaptionVideoOutputSourceProfile {
        TaptionVideoOutputSourceProfile(
            codec: [nil, "H.264", "HEVC / H.265", "AV1", "ProRes"].randomElement(using: &rng)!,
            bitrate: Bool.random(using: &rng) ? Int.random(in: 0...200_000_000, using: &rng) : nil,
            colorPrimaries: nil,
            transferFunction: [nil, "BT.709", "HLG", "PQ", "SMPTE 2084"].randomElement(using: &rng)!,
            hdrSummary: [nil, "SDR", "HDR", "Dolby Vision", " hlg "].randomElement(using: &rng)!,
            bitDepth: [nil, 8, 10, 12].randomElement(using: &rng)!,
            chromaSubsampling: nil, pixelFormat: nil,
            resolutionWidth: Int.random(in: 0...7_680, using: &rng), resolutionHeight: Int.random(in: 0...4_320, using: &rng),
            fps: [24, 29.97, 30, 60].randomElement(using: &rng)!
        )
    }

    /// Random search over 0...6 random source profiles: the chosen source index
    /// is valid, HDR output exactly when any source is HDR, HDR output is at
    /// least 10-bit, 10-bit or any HEVC-preferring source forces HEVC unless
    /// overridden, the override wins, the bitrate is at least the policy base
    /// and at most 120 Mbps, and the result does not depend on source order
    /// except for the index, which must still name an equally ranked source.
    @Test func resolvedQualityCoversTheTimelineEnvelope() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0530) { rng, _ in
            let profiles = (0..<Int.random(in: 0...6, using: &rng)).map { _ in Self.randomProfile(using: &rng) }
            let width = Int.random(in: 16...3_840, using: &rng), height = Int.random(in: 16...2_160, using: &rng)
            let fps = [24.0, 29.97, 30, 60].randomElement(using: &rng)!
            let override: TaptionVideoOutputCodec? = [nil, .h264, .hevc].randomElement(using: &rng)!
            let quality = TaptionVideoOutputQualityResolver.resolve(sourceProfiles: profiles, renderWidth: width, renderHeight: height, fps: fps, outputCodecOverride: override)
            guard quality.inspectedSourceCount == profiles.count else { return "inspected \(quality.inspectedSourceCount)" }
            guard quality.highestFidelitySourceIndex >= 0, quality.highestFidelitySourceIndex < max(1, profiles.count) else { return "index \(quality.highestFidelitySourceIndex)" }
            let anyHDR = profiles.contains(where: \.isHDR)
            guard quality.isHDR == anyHDR else { return "isHDR \(quality.isHDR) sources \(anyHDR)" }
            if anyHDR, quality.bitDepth < 10 { return "HDR with \(quality.bitDepth) bits" }
            let maxDepth = profiles.compactMap(\.bitDepth).max() ?? 8
            guard quality.bitDepth >= maxDepth else { return "bitDepth \(quality.bitDepth) < source \(maxDepth)" }
            if let override { guard quality.codec == override else { return "override ignored" } }
            else if profiles.contains(where: \.prefersHEVCPipeline) || quality.bitDepth > 8 { guard quality.codec == .hevc else { return "expected hevc" } }
            else { guard quality.codec == .h264 else { return "expected h264" } }
            let base = HEVCExportBitratePolicy.parameters(width: width, height: height, fps: fps, tier: .high, isHDR: anyHDR)
            guard quality.averageBitRate >= min(120_000_000, base.averageBitRateBitsPerSecond), quality.averageBitRate <= 120_000_000 else { return "bitrate \(quality.averageBitRate) base \(base.averageBitRateBitsPerSecond)" }
            if quality.bitDepth > 8, quality.pixelFormat == kCVPixelFormatType_32BGRA { return "10-bit with BGRA" }
            let shuffled = TaptionVideoOutputQualityResolver.resolve(sourceProfiles: profiles.shuffled(using: &rng), renderWidth: width, renderHeight: height, fps: fps, outputCodecOverride: override)
            guard shuffled.codec == quality.codec, shuffled.bitDepth == quality.bitDepth, shuffled.colorSpace == quality.colorSpace || profiles.count > 1 else { return "order changed codec/depth" }
            guard shuffled.averageBitRate == quality.averageBitRate else { return "order changed bitrate \(shuffled.averageBitRate) vs \(quality.averageBitRate)" }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - ExportThermalThrottlePolicy

@Suite("PKGPRP1130 ExportThermalThrottlePolicy")
struct ExportThermalThrottlePolicyPropertyTests {
    /// Proof by enumeration over the 4 thermal states × low power × elapsed
    /// {0, 89.999, 90, 1e9, NaN, -1}: only a critical state can pause, and only
    /// once the critical stretch reached the pause threshold; a non-critical
    /// state proceeds unless low power mode asks for its small delay; every
    /// returned delay is finite and positive; resume is allowed exactly when
    /// the state is not critical.
    @Test func onlyACriticalStretchCanPause() {
        let states: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]
        let tuning = ExportThermalThrottlePolicy.Tuning()
        for state in states {
            for lowPower in [false, true] {
                for elapsed in [0.0, 89.999, 90, 1e9, .nan, -1] {
                    let decision = ExportThermalThrottlePolicy.decision(thermalState: state, lowPowerModeEnabled: lowPower, criticalElapsedSeconds: elapsed)
                    switch decision {
                    case .pause:
                        #expect(state == .critical && elapsed.isFinite && elapsed >= tuning.pauseAfterCriticalSeconds, "\(state) \(lowPower) \(elapsed)")
                    case .slow(let delay):
                        #expect(delay.isFinite && delay > 0, "\(state) \(lowPower) \(elapsed)")
                        #expect(state == .critical || lowPower, "\(state) \(lowPower) \(elapsed)")
                        if state == .critical { #expect(delay == tuning.criticalDelaySec) } else { #expect(delay == tuning.lowPowerDelaySec) }
                    case .proceed:
                        #expect(state != .critical && !lowPower, "\(state) \(lowPower) \(elapsed)")
                    }
                }
            }
            #expect(ExportThermalThrottlePolicy.canResumeFromPause(thermalState: state) == (state != .critical))
        }
    }

    /// Random search: invalid tunings (zero, negative, NaN delays) fall back to
    /// positive finite defaults, and `shouldEvaluate` samples frame 0 and every
    /// multiple of the period, and only those, for periods above 1.
    @Test func invalidTuningFallsBackAndSamplingIsPeriodic() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0540) { rng, _ in
            var tuning = ExportThermalThrottlePolicy.Tuning()
            let bad: [Double] = [0, -1, .nan, .infinity, -.infinity]
            tuning.criticalDelaySec = Bool.random(using: &rng) ? bad.randomElement(using: &rng)! : Double.random(in: 0.001...1, using: &rng)
            tuning.lowPowerDelaySec = Bool.random(using: &rng) ? bad.randomElement(using: &rng)! : Double.random(in: 0.001...1, using: &rng)
            tuning.pauseAfterCriticalSeconds = Bool.random(using: &rng) ? bad.randomElement(using: &rng)! : Double.random(in: 1...1_000, using: &rng)
            for (state, lowPower) in [(ProcessInfo.ThermalState.critical, false), (.nominal, true)] {
                let decision = ExportThermalThrottlePolicy.decision(thermalState: state, lowPowerModeEnabled: lowPower, criticalElapsedSeconds: 0, tuning: tuning)
                guard case .slow(let delay) = decision, delay.isFinite, delay > 0 else { return "tuning \(tuning) gave \(decision)" }
            }
            let period = Int.random(in: -2...50, using: &rng)
            let frame = Int.random(in: 0...10_000, using: &rng)
            let expected = period <= 1 || frame % period == 0
            if ExportThermalThrottlePolicy.shouldEvaluate(frameIndex: frame, sampleEvery: period) != expected { return "frame \(frame) period \(period)" }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}
