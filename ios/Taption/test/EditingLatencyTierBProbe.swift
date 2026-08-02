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

/// One observed state of the target presentation surface.
///
/// The probe deliberately does not manufacture this value from its own input
/// sequence or from CADisplayLink. A retained/Metal owner supplies the
/// generation it actually applied/presented; `presentedUptime` is populated
/// only by presentation paths with an exact compositor timestamp (for example
/// `MTLDrawable.presentedTime`).
nonisolated struct EditingLatencyPresentedGenerationObservation: Equatable, Sendable {
    let source: String
    let generation: UInt64
    /// Generation minted by the product input transaction that caused this
    /// target-surface state. Unlike the probe's local sequence, this value is
    /// captured from the shipping input action and therefore cannot be
    /// satisfied by unrelated playback/display activity.
    let inputPublicationGeneration: UInt64?
    let presentedUptime: TimeInterval?

    init(
        source: String,
        generation: UInt64,
        inputPublicationGeneration: UInt64? = nil,
        presentedUptime: TimeInterval? = nil
    ) {
        self.source = source
        self.generation = generation
        self.inputPublicationGeneration = inputPublicationGeneration
        self.presentedUptime = presentedUptime
    }
}

nonisolated enum EditingLatencyPresentedGenerationPolicy {
    static func acknowledges(
        baseline: EditingLatencyPresentedGenerationObservation?,
        observed: EditingLatencyPresentedGenerationObservation?,
        inputStartedUptime: TimeInterval,
        lastAcknowledgedGeneration: UInt64?,
        expectedInputPublicationGeneration: UInt64?
    ) -> Bool {
        guard let baseline,
              let observed,
              let expectedInputPublicationGeneration,
              let baselineInputPublicationGeneration =
                baseline.inputPublicationGeneration,
              !baseline.source.isEmpty,
              observed.source == baseline.source,
              observed.generation > baseline.generation,
              expectedInputPublicationGeneration
                > baselineInputPublicationGeneration,
              observed.inputPublicationGeneration
                == expectedInputPublicationGeneration,
              lastAcknowledgedGeneration.map({ observed.generation > $0 }) ?? true else {
            return false
        }
        if let presentedUptime = observed.presentedUptime {
            return presentedUptime.isFinite
                && presentedUptime >= inputStartedUptime
        }
        return true
    }
}

/// Physical interaction acceptance follows the public validation contract:
/// p95 must fit one display interval, input-associated over-budget count must
/// stay zero and any individual outlier must remain below the explicit stall
/// gate. Raw display-link intervals remain a separate diagnostic because an
/// interval that began before input must not be charged to that input.
nonisolated enum EditingLatencyPresentationAcceptancePolicy {
    static func passes(
        p95Milliseconds: Double,
        maximumMilliseconds: Double,
        displayFrameBudgetMilliseconds: Double,
        stallBudgetMilliseconds: Double,
        timeoutCount: Int,
        overBudgetCount: Int = 0,
        generationMatched: Bool = true
    ) -> Bool {
        p95Milliseconds.isFinite
            && maximumMilliseconds.isFinite
            && p95Milliseconds <= displayFrameBudgetMilliseconds
            && maximumMilliseconds <= stallBudgetMilliseconds
            && timeoutCount == 0
            && overBudgetCount == 0
            && generationMatched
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
    /// Monotonic input IDs assigned at the input callback boundary.
    let issuedInputGenerationCount: Int
    /// Inputs whose target presentation provider advanced beyond the baseline
    /// captured before that input. CADisplayLink cadence alone cannot increment
    /// this count, and `stop()` never fabricates an acknowledgement.
    let displayBoundaryAcknowledgedGenerationCount: Int
    let displayBoundaryGenerationMismatchCount: Int
    let presentationGenerationUnavailableCount: Int
    let inputBoundGenerationUnavailableCount: Int
    let presentationGenerationSource: String

    var unacknowledgedGenerationCount: Int {
        max(0, issuedInputGenerationCount - displayBoundaryAcknowledgedGenerationCount)
    }

    var displayBoundaryGenerationMatched: Bool {
        issuedInputGenerationCount > 0
            && displayBoundaryAcknowledgedGenerationCount == issuedInputGenerationCount
            && displayBoundaryGenerationMismatchCount == 0
            && presentationGenerationUnavailableCount == 0
            && inputBoundGenerationUnavailableCount == 0
    }

    var inputPresentationOverBudgetCount: Int {
        return inputLatencySamplesMilliseconds.filter {
            $0.isFinite
                && $0 > InteractionFrameBudgetPolicy.visiblePresentationMilliseconds
        }.count
    }

    func passesVisiblePresentation(expectedInputCount: Int) -> Bool {
        expectedInputCount > 0
            && inputLatency.sampleCount == expectedInputCount
            && issuedInputGenerationCount == expectedInputCount
            && EditingLatencyPresentationAcceptancePolicy.passes(
                p95Milliseconds: inputLatency.p95Milliseconds,
                maximumMilliseconds: inputLatency.maximumMilliseconds,
                displayFrameBudgetMilliseconds:
                    InteractionFrameBudgetPolicy.visiblePresentationMilliseconds,
                stallBudgetMilliseconds: InteractionFrameBudgetPolicy.stallMilliseconds,
                timeoutCount: inputTimeoutCount,
                overBudgetCount: inputPresentationOverBudgetCount,
                generationMatched: displayBoundaryGenerationMatched
            )
    }

    var refreshHeld: Bool {
        maximumFramesPerSecond
                >= InteractionFrameBudgetPolicy.visiblePresentationRefreshHz
            && passesVisiblePresentation(
                expectedInputCount: issuedInputGenerationCount
            )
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
        let generation: Int
        let startedUptime: TimeInterval
        let previousDisplayCommitUptime: TimeInterval
        let signpostState: OSSignpostIntervalState
        let baselinePresentation: EditingLatencyPresentedGenerationObservation?
        var expectedInputPublicationGeneration: UInt64?
    }

    private struct InputCommitWaiter {
        let expectedSampleCount: Int
        let continuation: CheckedContinuation<Bool, Never>
        let timeoutTimer: Timer
    }

    private let caseID: String
    private let maximumFramesPerSecond: Int
    private let presentationGenerationProvider:
        @MainActor () -> EditingLatencyPresentedGenerationObservation?
    private var displayLink: CADisplayLink?
    private var frameTiming = PlaybackVSyncFrameTimingAccumulator(sampleLimit: 65_536)
    private var pendingInputs: [PendingInput] = []
    private var inputLatencySamplesMS: [Double] = []
    private var inputStartedAfterPreviousDisplaySamplesMS: [Double] = []
    private var inputResolvedDisplayIntervalSamplesMS: [Double] = []
    private var lastDisplayCommitUptime: TimeInterval?
    private var inputTimeoutCount = 0
    private var issuedInputGenerationCount = 0
    private var displayBoundaryAcknowledgedGenerationCount = 0
    private var displayBoundaryGenerationMismatchCount = 0
    private var presentationGenerationUnavailableCount = 0
    private var inputBoundGenerationUnavailableCount = 0
    private var presentationGenerationSources: Set<String> = []
    private var lastAcknowledgedPresentationGenerationBySource: [String: UInt64] = [:]
    private var acknowledgedInputGenerations: Set<Int> = []
    private var presentationMismatchInputGenerations: Set<Int> = []
    private var inputCommitWaiters: [UUID: InputCommitWaiter] = [:]

    convenience init(caseID: String, maximumFramesPerSecond: Int) {
        self.init(
            caseID: caseID,
            maximumFramesPerSecond: maximumFramesPerSecond,
            presentationGenerationProvider: { nil }
        )
    }

    init(
        caseID: String,
        maximumFramesPerSecond: Int,
        presentationGenerationProvider: @escaping @MainActor ()
            -> EditingLatencyPresentedGenerationObservation?
    ) {
        self.caseID = caseID
        self.maximumFramesPerSecond = max(1, maximumFramesPerSecond)
        self.presentationGenerationProvider = presentationGenerationProvider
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
        issuedInputGenerationCount += 1
        let baselinePresentation = presentationGenerationProvider()
        if let baselinePresentation {
            presentationGenerationSources.insert(baselinePresentation.source)
        } else {
            presentationGenerationUnavailableCount += 1
        }
        pendingInputs.append(PendingInput(
            generation: issuedInputGenerationCount,
            startedUptime: startedUptime,
            previousDisplayCommitUptime: lastDisplayCommitUptime ?? startedUptime,
            signpostState: state,
            baselinePresentation: baselinePresentation,
            expectedInputPublicationGeneration: nil
        ))
        return issuedInputGenerationCount
    }

    /// Binds the probe-local input ID to the generation minted by the shipping
    /// input action. The caller invokes this immediately after that action.
    /// A target that did not advance beyond the pre-input baseline remains
    /// deliberately unbound and cannot be acknowledged by later playback.
    @discardableResult
    func bindInputToPresentationGeneration(
        inputGeneration: Int,
        targetInputPublicationGeneration: UInt64
    ) -> Bool {
        guard let index = pendingInputs.firstIndex(where: {
            $0.generation == inputGeneration
        }),
        let baselineGeneration = pendingInputs[index]
            .baselinePresentation?.inputPublicationGeneration,
        targetInputPublicationGeneration > baselineGeneration else {
            return false
        }
        pendingInputs[index].expectedInputPublicationGeneration =
            targetInputPublicationGeneration
        return true
    }

    func waitForInputCommit(
        expectedSampleCount: Int,
        timeoutSeconds: TimeInterval =
            InteractionFrameBudgetPolicy.stallMilliseconds / 1_000
    ) async -> Bool {
        if acknowledgedInputGenerations.contains(expectedSampleCount) {
            return true
        }
        // Without a baseline there is no way to prove that a later observed
        // generation advanced *after this input*. Fail closed immediately
        // rather than waiting for CADisplayLink and mistaking cadence for proof.
        if pendingInputs.first(where: {
            $0.generation == expectedSampleCount
        })?.baselinePresentation == nil {
            discardPendingInput(generation: expectedSampleCount)
            return false
        }
        if pendingInputs.first(where: {
            $0.generation == expectedSampleCount
        })?.expectedInputPublicationGeneration == nil {
            inputBoundGenerationUnavailableCount += 1
            discardPendingInput(generation: expectedSampleCount)
            return false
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
        discardPendingInputsWithoutPresentationAcknowledgement()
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
            inputTimeoutCount: inputTimeoutCount,
            issuedInputGenerationCount: issuedInputGenerationCount,
            displayBoundaryAcknowledgedGenerationCount:
                displayBoundaryAcknowledgedGenerationCount,
            displayBoundaryGenerationMismatchCount:
                displayBoundaryGenerationMismatchCount,
            presentationGenerationUnavailableCount:
                presentationGenerationUnavailableCount,
            inputBoundGenerationUnavailableCount:
                inputBoundGenerationUnavailableCount,
            presentationGenerationSource:
                presentationGenerationSources.sorted().joined(separator: ",")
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
        resolvePendingInputs(
            at: resolvedUptime,
            observedPresentation: presentationGenerationProvider()
        )
        lastDisplayCommitUptime = resolvedUptime
    }

    private func resolvePendingInputs(
        at displayBoundaryUptime: TimeInterval,
        observedPresentation: EditingLatencyPresentedGenerationObservation?
    ) {
        guard !pendingInputs.isEmpty else { return }
        var resolvedIndex: Int?
        for (index, pending) in pendingInputs.enumerated() {
            guard let baseline = pending.baselinePresentation else { continue }
            let sourceMismatched = observedPresentation.map {
                $0.source != baseline.source || $0.generation < baseline.generation
            } ?? false
            if sourceMismatched,
               presentationMismatchInputGenerations.insert(pending.generation).inserted {
                displayBoundaryGenerationMismatchCount += 1
            }
            guard EditingLatencyPresentedGenerationPolicy.acknowledges(
                baseline: baseline,
                observed: observedPresentation,
                inputStartedUptime: pending.startedUptime,
                lastAcknowledgedGeneration:
                    lastAcknowledgedPresentationGenerationBySource[baseline.source],
                expectedInputPublicationGeneration:
                    pending.expectedInputPublicationGeneration
            ), let observedPresentation else {
                continue
            }
            PerfSignpost.editingLatencySignposter.endInterval(
                PerfSignpost.EditingLatencyPhase.inputToCommit.signpostName,
                pending.signpostState
            )
            lastAcknowledgedPresentationGenerationBySource[baseline.source] =
                observedPresentation.generation
            acknowledgedInputGenerations.insert(pending.generation)
            displayBoundaryAcknowledgedGenerationCount += 1
            let resolvedUptime = observedPresentation.presentedUptime
                ?? displayBoundaryUptime
            inputLatencySamplesMS.append(
                max(0, resolvedUptime - pending.startedUptime) * 1_000
            )
            inputStartedAfterPreviousDisplaySamplesMS.append(
                max(
                    0,
                    pending.startedUptime - pending.previousDisplayCommitUptime
                ) * 1_000
            )
            inputResolvedDisplayIntervalSamplesMS.append(
                max(
                    0,
                    resolvedUptime - pending.previousDisplayCommitUptime
                ) * 1_000
            )
            resolvedIndex = index
            // One observed surface generation can prove only one pending input.
            // A single display frame must never acknowledge a queue of inputs.
            break
        }
        if let resolvedIndex {
            pendingInputs.remove(at: resolvedIndex)
        }
        resolveInputCommitWaiters(forceFailure: false)
    }

    #if DEBUG
    func resolvePresentationBoundaryForTesting(
        at uptime: TimeInterval,
        observation: EditingLatencyPresentedGenerationObservation?
    ) {
        resolvePendingInputs(
            at: uptime,
            observedPresentation: observation
        )
    }
    #endif

    private func discardPendingInputsWithoutPresentationAcknowledgement() {
        guard !pendingInputs.isEmpty else { return }
        for pending in pendingInputs {
            PerfSignpost.editingLatencySignposter.endInterval(
                PerfSignpost.EditingLatencyPhase.inputToCommit.signpostName,
                pending.signpostState
            )
        }
        pendingInputs.removeAll(keepingCapacity: true)
    }

    private func discardPendingInput(generation: Int) {
        guard let index = pendingInputs.firstIndex(where: {
            $0.generation == generation
        }) else { return }
        let pending = pendingInputs.remove(at: index)
        PerfSignpost.editingLatencySignposter.endInterval(
            PerfSignpost.EditingLatencyPhase.inputToCommit.signpostName,
            pending.signpostState
        )
    }

    private func timeoutInputCommitWaiter(_ token: UUID) {
        guard let waiter = inputCommitWaiters.removeValue(forKey: token) else {
            return
        }
        inputTimeoutCount += 1
        waiter.timeoutTimer.invalidate()
        discardPendingInput(generation: waiter.expectedSampleCount)
        waiter.continuation.resume(returning: false)
    }

    @objc private func inputCommitTimeoutTimerDidFire(_ timer: Timer) {
        guard let token = timer.userInfo as? UUID else { return }
        timeoutInputCommitWaiter(token)
    }

    private func resolveInputCommitWaiters(forceFailure: Bool) {
        let readyTokens = inputCommitWaiters.compactMap { token, waiter in
            forceFailure
                || acknowledgedInputGenerations.contains(
                    waiter.expectedSampleCount
                )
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
