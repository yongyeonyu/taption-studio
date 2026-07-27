#if DEBUG
import Foundation
import os
import QuartzCore
import UIKit

nonisolated enum EditingLatencyMatrixCatalog {
    static let caseIDs = [
        "A1", "A2", "A3", "A4",
        "B1", "B2", "B3", "B4", "B5",
        "C1", "C2", "C3", "C4",
        "D1", "D2", "D3", "D4",
        "E1", "E2", "E3", "E4", "E5", "E6", "E7", "E8", "E9",
        "F1", "F2", "F3", "F4", "F5",
        "G1", "G2",
        "I1", "I2", "I3", "I4",
        "H1", "H2"
    ]
}

nonisolated struct EditingLatencyCounterSnapshot: Equatable, Sendable {
    let bodyEvalCount: Int
    let bodyEvalCountsBySurface: [String: Int]
    let mainHopCount: Int
    let allocatedMainHopCount: Int

    static let empty = EditingLatencyCounterSnapshot(
        bodyEvalCount: 0,
        bodyEvalCountsBySurface: [:],
        mainHopCount: 0,
        allocatedMainHopCount: 0
    )

    var topBodyEvalSurface: String {
        bodyEvalCountsBySurface.max { lhs, rhs in
            if lhs.value == rhs.value { return lhs.key > rhs.key }
            return lhs.value < rhs.value
        }?.key ?? "none"
    }

    var bodyEvalCountsSummary: String {
        let entries = bodyEvalCountsBySurface.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }
        guard !entries.isEmpty else { return "none" }
        return entries
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: ",")
    }

    func delta(since baseline: EditingLatencyCounterSnapshot) -> EditingLatencyCounterSnapshot {
        let surfaces = Set(bodyEvalCountsBySurface.keys)
            .union(baseline.bodyEvalCountsBySurface.keys)
        let bodyEvalDelta = Dictionary(
            uniqueKeysWithValues: surfaces.compactMap { surface in
                let count = max(
                    0,
                    bodyEvalCountsBySurface[surface, default: 0]
                        - baseline.bodyEvalCountsBySurface[surface, default: 0]
                )
                return count > 0 ? (surface, count) : nil
            }
        )
        return EditingLatencyCounterSnapshot(
            bodyEvalCount: bodyEvalDelta.values.reduce(0, +),
            bodyEvalCountsBySurface: bodyEvalDelta,
            mainHopCount: max(0, mainHopCount - baseline.mainHopCount),
            allocatedMainHopCount: max(
                0,
                allocatedMainHopCount - baseline.allocatedMainHopCount
            )
        )
    }
}

nonisolated struct EditingLatencyCounterAccumulator: Equatable, Sendable {
    private(set) var bodyEvalCountsBySurface: [String: Int] = [:]
    private(set) var mainHopCount = 0
    private(set) var allocatedMainHopCount = 0

    mutating func recordReactiveBodyEval(surface: String) {
        bodyEvalCountsBySurface[surface, default: 0] += 1
    }

    mutating func recordMainHop(allocated: Bool) {
        mainHopCount += 1
        if allocated { allocatedMainHopCount += 1 }
    }

    var snapshot: EditingLatencyCounterSnapshot {
        EditingLatencyCounterSnapshot(
            bodyEvalCount: bodyEvalCountsBySurface.values.reduce(0, +),
            bodyEvalCountsBySurface: bodyEvalCountsBySurface,
            mainHopCount: mainHopCount,
            allocatedMainHopCount: allocatedMainHopCount
        )
    }
}

nonisolated final class EditingLatencyInstrumentation: @unchecked Sendable {
    static let shared = EditingLatencyInstrumentation()

    private let lock = NSLock()
    private var activeCaseID: String?
    private var accumulator = EditingLatencyCounterAccumulator()

    func beginCase(_ caseID: String) {
        lock.lock()
        activeCaseID = caseID
        accumulator = EditingLatencyCounterAccumulator()
        lock.unlock()
    }

    func recordReactiveBodyEval(surface: String) {
        lock.lock()
        if activeCaseID != nil {
            accumulator.recordReactiveBodyEval(surface: surface)
        }
        lock.unlock()
    }

    func recordMainHop(allocated: Bool) {
        lock.lock()
        if activeCaseID != nil {
            accumulator.recordMainHop(allocated: allocated)
        }
        lock.unlock()
    }

    func endCase(_ caseID: String) -> EditingLatencyCounterSnapshot {
        lock.lock()
        defer { lock.unlock() }
        guard activeCaseID == caseID else { return .empty }
        let snapshot = accumulator.snapshot
        activeCaseID = nil
        accumulator = EditingLatencyCounterAccumulator()
        return snapshot
    }

    func snapshot(caseID: String) -> EditingLatencyCounterSnapshot {
        lock.lock()
        defer { lock.unlock() }
        guard activeCaseID == caseID else { return .empty }
        return accumulator.snapshot
    }
}

nonisolated struct EditingLatencyDistributionSummary: Equatable, Sendable {
    let sampleCount: Int
    let p50Milliseconds: Double
    let p95Milliseconds: Double
    let maximumMilliseconds: Double

    static func make(samplesMS: [Double]) -> EditingLatencyDistributionSummary {
        let sorted = samplesMS.filter { $0.isFinite && $0 >= 0 }.sorted()
        return EditingLatencyDistributionSummary(
            sampleCount: sorted.count,
            p50Milliseconds: percentile(sorted, fraction: 0.50),
            p95Milliseconds: percentile(sorted, fraction: 0.95),
            maximumMilliseconds: rounded(sorted.last ?? 0)
        )
    }

    private static func percentile(_ sorted: [Double], fraction: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let rank = Int(ceil(Double(sorted.count) * min(1, max(0, fraction)))) - 1
        return rounded(sorted[min(sorted.count - 1, max(0, rank))])
    }

    private static func rounded(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

nonisolated struct EditingLatencyTierCSummary: Equatable, Sendable {
    let sampleCount: Int
    let cpu: EditingLatencyDistributionSummary
    let rssStartBytes: Int
    let rssEndBytes: Int
    let rssPeakBytes: Int
    let thermalStart: String
    let thermalEnd: String
    let thermalWorst: String
}

/// `CADisplayLink.targetTimestamp` is the *next* display deadline. Using it as
/// the completion time adds one synthetic refresh interval to input latency.
/// The current callback's `timestamp` is the presentation boundary that can
/// contain the already-committed retained-layer mutation.
nonisolated enum EditingLatencyDisplayCommitTimestampPolicy {
    static func resolvedTimestamp(
        timestamp: TimeInterval,
        targetTimestamp: TimeInterval
    ) -> TimeInterval {
        if timestamp.isFinite, timestamp >= 0 {
            return timestamp
        }
        return targetTimestamp.isFinite && targetTimestamp >= 0
            ? targetTimestamp
            : 0
    }
}

nonisolated enum EditingLatencyTierBWarmupPolicy {
    static func requiresManualBaselineSeed(warmupSampleCount: Int) -> Bool {
        warmupSampleCount <= 0
    }
}

/// Physical interaction acceptance follows the public validation contract:
/// p95 must fit one display interval and any individual outlier must remain
/// below the explicit stall gate. Display-interval drops stay visible as a
/// separate diagnostic instead of silently turning a p95 pass into a
/// zero-drop requirement.
nonisolated enum EditingLatencyPresentationAcceptancePolicy {
    static func passes(
        p95Milliseconds: Double,
        maximumMilliseconds: Double,
        displayFrameBudgetMilliseconds: Double,
        stallBudgetMilliseconds: Double,
        timeoutCount: Int
    ) -> Bool {
        p95Milliseconds.isFinite
            && maximumMilliseconds.isFinite
            && p95Milliseconds <= displayFrameBudgetMilliseconds
            && maximumMilliseconds <= stallBudgetMilliseconds
            && timeoutCount == 0
    }
}

nonisolated struct EditingLatencyTierCAccumulator: Equatable, Sendable {
    private var cpuSamples: [Double] = []
    private var rssSamples: [Int] = []
    private var thermalSamples: [String] = []

    mutating func record(sample: PlaybackResourceSample, thermalState: String) {
        cpuSamples.append(max(0, sample.processCPUPercent))
        rssSamples.append(max(0, sample.processRSSBytes))
        thermalSamples.append(thermalState)
    }

    var summary: EditingLatencyTierCSummary {
        EditingLatencyTierCSummary(
            sampleCount: cpuSamples.count,
            cpu: .make(samplesMS: cpuSamples),
            rssStartBytes: rssSamples.first ?? 0,
            rssEndBytes: rssSamples.last ?? 0,
            rssPeakBytes: rssSamples.max() ?? 0,
            thermalStart: thermalSamples.first ?? "unknown",
            thermalEnd: thermalSamples.last ?? "unknown",
            thermalWorst: thermalSamples.max(by: { thermalRank($0) < thermalRank($1) }) ?? "unknown"
        )
    }

    private func thermalRank(_ state: String) -> Int {
        switch state {
        case "nominal": return 0
        case "fair": return 1
        case "serious": return 2
        case "critical": return 3
        default: return 4
        }
    }
}

struct EditingLatencyTierBResult {
    let inputLatency: EditingLatencyDistributionSummary
    let inputLatencySamplesMilliseconds: [Double]
    let inputStartedAfterPreviousDisplaySamplesMilliseconds: [Double]
    let inputResolvedDisplayIntervalSamplesMilliseconds: [Double]
    let frameTiming: PlaybackVSyncFrameTimingSnapshot
    let counters: EditingLatencyCounterSnapshot
    let maximumFramesPerSecond: Int
    let inputTimeoutCount: Int

    var inputPresentationOverBudgetCount: Int {
        let budgetMilliseconds = 1_000 / Double(max(1, maximumFramesPerSecond))
        return inputLatencySamplesMilliseconds.filter {
            $0.isFinite && $0 > budgetMilliseconds
        }.count
    }

    var refreshHeld: Bool {
        maximumFramesPerSecond >= 120
            && inputTimeoutCount == 0
            && inputPresentationOverBudgetCount == 0
    }

    func mainHopsPerTick(inputTickCount: Int) -> Double {
        guard inputTickCount > 0 else { return 0 }
        return Double(counters.mainHopCount) / Double(inputTickCount)
    }

    var allocatedMainHopRatio: Double {
        guard counters.mainHopCount > 0 else { return 0 }
        return Double(counters.allocatedMainHopCount) / Double(counters.mainHopCount)
    }
}

@MainActor
final class EditingLatencyTierBProbe: NSObject {
    private struct PendingInput {
        let startedUptime: TimeInterval
        let previousDisplayCommitUptime: TimeInterval
        let signpostState: OSSignpostIntervalState
    }

    private struct InputCommitWaiter {
        let expectedSampleCount: Int
        let continuation: CheckedContinuation<Bool, Never>
        let timeoutTimer: Timer
    }

    private let caseID: String
    private let maximumFramesPerSecond: Int
    private var displayLink: CADisplayLink?
    private var frameTiming = PlaybackVSyncFrameTimingAccumulator(sampleLimit: 65_536)
    private var pendingInputs: [PendingInput] = []
    private var inputLatencySamplesMS: [Double] = []
    private var inputStartedAfterPreviousDisplaySamplesMS: [Double] = []
    private var inputResolvedDisplayIntervalSamplesMS: [Double] = []
    private var lastDisplayCommitUptime: TimeInterval?
    private var inputTimeoutCount = 0
    private var inputCommitWaiters: [UUID: InputCommitWaiter] = [:]

    init(caseID: String, maximumFramesPerSecond: Int) {
        self.caseID = caseID
        self.maximumFramesPerSecond = max(1, maximumFramesPerSecond)
        super.init()
    }

    func start() async {
        EditingLatencyInstrumentation.shared.beginCase(caseID)
        let link = CADisplayLink(target: self, selector: #selector(displayLinkDidTick(_:)))
        if #available(iOS 15.0, *) {
            let target = Float(maximumFramesPerSecond)
            link.preferredFrameRateRange = CAFrameRateRange(
                minimum: target,
                maximum: target,
                preferred: target
            )
        } else {
            link.preferredFramesPerSecond = maximumFramesPerSecond
        }
        displayLink = link
        link.add(to: .main, forMode: .common)

        let deadline = ProcessInfo.processInfo.systemUptime + 0.25
        while frameTiming.snapshot(preferredDisplayFPS: maximumFramesPerSecond).sampleCount < 2,
              ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        let warmup = frameTiming.consumeSnapshot(
            preferredDisplayFPS: maximumFramesPerSecond
        )
        // A heavily rebuilding surface can consume the whole warm-up window
        // before CADisplayLink fires. Seed a fresh baseline explicitly so even
        // a one-input case measures its first reflected display interval. Once
        // a real interval exists, retain CADisplayLink's last timestamp; an
        // unconditional synthetic timestamp made the first measured interval
        // look like one dropped frame on otherwise healthy lanes.
        if EditingLatencyTierBWarmupPolicy.requiresManualBaselineSeed(
            warmupSampleCount: warmup.sampleCount
        ) {
            frameTiming.record(timestamp: CACurrentMediaTime())
        }
    }

    @discardableResult
    func recordInputEvent() -> Int {
        let state = PerfSignpost.editingLatencySignposter.beginAnimationInterval(
            PerfSignpost.EditingLatencyPhase.inputToCommit.signpostName
        )
        let startedUptime = ProcessInfo.processInfo.systemUptime
        pendingInputs.append(PendingInput(
            startedUptime: startedUptime,
            previousDisplayCommitUptime: lastDisplayCommitUptime ?? startedUptime,
            signpostState: state
        ))
        return inputLatencySamplesMS.count + pendingInputs.count
    }

    func waitForInputCommit(
        expectedSampleCount: Int,
        timeoutSeconds: TimeInterval = 0.25
    ) async -> Bool {
        guard inputLatencySamplesMS.count < expectedSampleCount else {
            return true
        }
        let token = UUID()
        let timeoutNanoseconds = UInt64(
            max(0.01, timeoutSeconds) * 1_000_000_000
        )
        return await withCheckedContinuation { continuation in
            let timeoutTimer = Timer(
                timeInterval: Double(timeoutNanoseconds) / 1_000_000_000,
                target: self,
                selector: #selector(inputCommitTimeoutTimerDidFire(_:)),
                userInfo: token,
                repeats: false
            )
            inputCommitWaiters[token] = InputCommitWaiter(
                expectedSampleCount: expectedSampleCount,
                continuation: continuation,
                timeoutTimer: timeoutTimer
            )
            RunLoop.main.add(timeoutTimer, forMode: .common)
        }
    }

    func counterSnapshot() -> EditingLatencyCounterSnapshot {
        EditingLatencyInstrumentation.shared.snapshot(caseID: caseID)
    }

    func stop() -> EditingLatencyTierBResult {
        displayLink?.invalidate()
        displayLink = nil
        resolvePendingInputs(at: ProcessInfo.processInfo.systemUptime)
        resolveInputCommitWaiters(forceFailure: true)
        return EditingLatencyTierBResult(
            inputLatency: .make(samplesMS: inputLatencySamplesMS),
            inputLatencySamplesMilliseconds: inputLatencySamplesMS,
            inputStartedAfterPreviousDisplaySamplesMilliseconds:
                inputStartedAfterPreviousDisplaySamplesMS,
            inputResolvedDisplayIntervalSamplesMilliseconds:
                inputResolvedDisplayIntervalSamplesMS,
            frameTiming: frameTiming.snapshot(preferredDisplayFPS: maximumFramesPerSecond),
            counters: EditingLatencyInstrumentation.shared.endCase(caseID),
            maximumFramesPerSecond: maximumFramesPerSecond,
            inputTimeoutCount: inputTimeoutCount
        )
    }

    @objc private func displayLinkDidTick(_ displayLink: CADisplayLink) {
        // Raw CADisplayLink cadence is diagnostic only. Whether a drag update
        // met the interaction budget comes from the event-to-next-presentation
        // samples below; a long interval that began before an input arrived
        // must not be charged to that input.
        frameTiming.record(timestamp: displayLink.targetTimestamp)
        let resolvedUptime =
            EditingLatencyDisplayCommitTimestampPolicy.resolvedTimestamp(
                timestamp: displayLink.timestamp,
                targetTimestamp: displayLink.targetTimestamp
            )
        resolvePendingInputs(at: resolvedUptime)
        lastDisplayCommitUptime = resolvedUptime
    }

    private func resolvePendingInputs(at uptime: TimeInterval) {
        guard !pendingInputs.isEmpty else { return }
        for pending in pendingInputs {
            PerfSignpost.editingLatencySignposter.endInterval(
                PerfSignpost.EditingLatencyPhase.inputToCommit.signpostName,
                pending.signpostState
            )
            inputLatencySamplesMS.append(max(0, uptime - pending.startedUptime) * 1_000)
            inputStartedAfterPreviousDisplaySamplesMS.append(
                max(
                    0,
                    pending.startedUptime - pending.previousDisplayCommitUptime
                ) * 1_000
            )
            inputResolvedDisplayIntervalSamplesMS.append(
                max(0, uptime - pending.previousDisplayCommitUptime) * 1_000
            )
        }
        pendingInputs.removeAll(keepingCapacity: true)
        resolveInputCommitWaiters(forceFailure: false)
    }

    private func timeoutInputCommitWaiter(_ token: UUID) {
        guard let waiter = inputCommitWaiters.removeValue(forKey: token) else {
            return
        }
        inputTimeoutCount += 1
        waiter.timeoutTimer.invalidate()
        waiter.continuation.resume(returning: false)
    }

    @objc private func inputCommitTimeoutTimerDidFire(_ timer: Timer) {
        guard let token = timer.userInfo as? UUID else { return }
        timeoutInputCommitWaiter(token)
    }

    private func resolveInputCommitWaiters(forceFailure: Bool) {
        let completedSampleCount = inputLatencySamplesMS.count
        let readyTokens = inputCommitWaiters.compactMap { token, waiter in
            forceFailure || completedSampleCount >= waiter.expectedSampleCount
                ? token
                : nil
        }
        for token in readyTokens {
            guard let waiter = inputCommitWaiters.removeValue(forKey: token) else {
                continue
            }
            waiter.timeoutTimer.invalidate()
            waiter.continuation.resume(returning: !forceFailure)
        }
    }
}
#endif
