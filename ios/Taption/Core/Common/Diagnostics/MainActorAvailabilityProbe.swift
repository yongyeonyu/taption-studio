import Foundation
import QuartzCore

/// Everything one armed window observed about main-actor availability.
///
/// `isProven` is the fail-closed gate: a window that never completed a probe
/// hop reports `unproven` instead of "0 ms, all good".
nonisolated struct MainActorAvailabilityObservation: Equatable, Sendable {
    /// Probe hops whose latency was measured (completed or pending-at-disarm).
    var sampleCount = 0
    /// Worst observed "how long until the main actor could run an empty job".
    var maxUnavailableMilliseconds = 0.0
    /// Sum of every sample, so a window of many medium stalls is distinguishable
    /// from one long block.
    var totalUnavailableMilliseconds = 0.0
    /// Samples at or above `MainActorAvailabilityPolicy.unavailableThresholdMS`.
    var unavailableSampleCount = 0
    /// True when the worst sample came from a hop that had not returned yet when
    /// the window closed — i.e. the main actor was still blocked at disarm.
    var maxCameFromPendingHop = false

    var isProven: Bool { sampleCount > 0 }
}

/// Pure classification rules, provable without a run loop.
nonisolated enum MainActorAvailabilityPolicy {
    /// One 120 Hz frame is 8.3 ms; a hop that waits four frames is already a
    /// visible hitch, and anything above it is what a user calls "frozen".
    static let unavailableThresholdMS = 33.0
    /// Default probe cadence. 10 Hz is enough to notice a stall, and a long
    /// block is still measured exactly (issue time -> release time) rather than
    /// quantized to the cadence.
    static let defaultIntervalMilliseconds = 100.0
    /// A probe that is never disarmed (cancelled load, thrown error) stops on
    /// its own instead of hopping for the life of the process.
    static let maximumArmedSeconds = 180.0

    static func isUnavailable(latencyMilliseconds: Double) -> Bool {
        latencyMilliseconds.isFinite && latencyMilliseconds >= unavailableThresholdMS
    }
}

/// Pure accumulator so the aggregation is testable without concurrency.
nonisolated struct MainActorAvailabilityAccumulator: Equatable, Sendable {
    private(set) var observation = MainActorAvailabilityObservation()

    mutating func record(latencyMilliseconds: Double, fromPendingHop: Bool = false) {
        guard latencyMilliseconds.isFinite, latencyMilliseconds >= 0 else { return }
        observation.sampleCount += 1
        observation.totalUnavailableMilliseconds += latencyMilliseconds
        if MainActorAvailabilityPolicy.isUnavailable(latencyMilliseconds: latencyMilliseconds) {
            observation.unavailableSampleCount += 1
        }
        guard latencyMilliseconds > observation.maxUnavailableMilliseconds else { return }
        observation.maxUnavailableMilliseconds = latencyMilliseconds
        observation.maxCameFromPendingHop = fromPendingHop
    }
}

/// Measures how long the **main actor** stays unavailable while some other
/// executor does work.
///
/// Motivation (666 owner report): opening a long Photos-backed project froze the
/// screen for ~10 s, yet every existing timing field in the waveform path
/// reported sub-millisecond main-actor cost (`main_actor_apply_elapsed_ms 0.05`).
/// The existing `MainActorStallProbe` cannot see this: it is a run-loop observer
/// armed only inside a timeline gesture, so a block during project open produces
/// no row at all. This probe answers the one question that instrumentation
/// missed — "could the main actor run anything at all during this window?" —
/// from a *detached* task, which is the only place that can still observe while
/// the main thread is blocked.
///
/// Cost while armed: one empty main-actor hop every
/// `MainActorAvailabilityPolicy.defaultIntervalMilliseconds`. Nothing is
/// scheduled when the probe is disabled or disarmed, and no per-input-frame or
/// per-render work is added anywhere.
nonisolated final class MainActorAvailabilityProbe: @unchecked Sendable {
    /// Kill switch: `AISS_MAIN_ACTOR_AVAILABILITY_PROBE=0` disables arming, and
    /// every window then reports `unproven` rather than a fabricated zero.
    static let isEnabled: Bool = {
        guard let raw = getenv("AISS_MAIN_ACTOR_AVAILABILITY_PROBE") else { return true }
        switch String(cString: raw).lowercased() {
        case "0", "false", "no", "off":
            return false
        default:
            return true
        }
    }()

    private let lock = NSLock()
    private var accumulator = MainActorAvailabilityAccumulator()
    private var pendingIssuedUptime: CFTimeInterval?
    private var armedUntilUptime: CFTimeInterval = 0
    private var isArmed = false
    private var loopTask: Task<Void, Never>?

    init() {}

    deinit {
        loopTask?.cancel()
    }

    /// Starts one measurement window. Re-arming an already armed probe is a
    /// no-op so a retry cannot spawn a second loop.
    func arm(
        intervalMilliseconds: Double = MainActorAvailabilityPolicy.defaultIntervalMilliseconds,
        now: CFTimeInterval = CACurrentMediaTime()
    ) {
        guard Self.isEnabled else { return }
        lock.lock()
        guard !isArmed else {
            lock.unlock()
            return
        }
        accumulator = MainActorAvailabilityAccumulator()
        pendingIssuedUptime = nil
        armedUntilUptime = now + MainActorAvailabilityPolicy.maximumArmedSeconds
        isArmed = true
        lock.unlock()

        let interval = UInt64(max(1.0, intervalMilliseconds) * 1_000_000)
        loopTask = Task.detached(priority: .high) { [self] in
            await runLoop(intervalNanoseconds: interval)
        }
    }

    /// Closes the window and returns what it saw. A hop that is still waiting on
    /// the main actor is charged its elapsed time here, so a block that has not
    /// ended yet is reported instead of silently dropped.
    @discardableResult
    func disarm(now: CFTimeInterval = CACurrentMediaTime()) -> MainActorAvailabilityObservation {
        lock.lock()
        if isArmed, let issued = pendingIssuedUptime {
            accumulator.record(
                latencyMilliseconds: max(0, (now - issued) * 1_000),
                fromPendingHop: true
            )
        }
        pendingIssuedUptime = nil
        isArmed = false
        let observation = accumulator.observation
        lock.unlock()
        loopTask?.cancel()
        loopTask = nil
        return observation
    }

    /// Automation fields for one row. `prefix` lets one log row carry more than
    /// one window (for example the frame-mapper window and the whole load).
    func summaryFields(prefix: String) -> [String: AutomationLogValue] {
        lock.lock()
        let observation = accumulator.observation
        lock.unlock()
        return Self.summaryFields(observation, prefix: prefix)
    }

    static func summaryFields(
        _ observation: MainActorAvailabilityObservation,
        prefix: String
    ) -> [String: AutomationLogValue] {
        [
            "\(prefix)_main_actor_unavailable_max_ms":
                .double((observation.maxUnavailableMilliseconds * 100).rounded() / 100),
            "\(prefix)_main_actor_unavailable_total_ms":
                .double((observation.totalUnavailableMilliseconds * 100).rounded() / 100),
            "\(prefix)_main_actor_unavailable_sample_count":
                .int(observation.unavailableSampleCount),
            "\(prefix)_main_actor_probe_sample_count": .int(observation.sampleCount),
            "\(prefix)_main_actor_probe_pending_hop": .bool(observation.maxCameFromPendingHop),
            "\(prefix)_main_actor_probe_status":
                .string(observation.isProven ? "proven" : "unproven")
        ]
    }

    private func runLoop(intervalNanoseconds: UInt64) async {
        while true {
            let issuedAt = CACurrentMediaTime()
            guard beginHop(at: issuedAt) else { return }
            await MainActor.run {}
            guard completeHop(at: CACurrentMediaTime()) else { return }
            do {
                try await Task.sleep(nanoseconds: intervalNanoseconds)
            } catch {
                return
            }
        }
    }

    private func beginHop(at now: CFTimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isArmed, now < armedUntilUptime else { return false }
        pendingIssuedUptime = now
        return true
    }

    private func completeHop(at now: CFTimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        // Disarm already charged this hop; recording it again would double count.
        guard isArmed, let issued = pendingIssuedUptime else { return false }
        accumulator.record(latencyMilliseconds: max(0, (now - issued) * 1_000))
        pendingIssuedUptime = nil
        return true
    }
}

/// Reports the executor a `nonisolated async` callee actually runs on.
///
/// Declared with exactly the shape of `AudioVideoAbsoluteFrameMapper.resolve`
/// (a `nonisolated` value type with an unannotated `async` static member) so a
/// caller can prove, rather than assume, whether such a callee inherits the
/// caller's isolation. With `SWIFT_APPROACHABLE_CONCURRENCY = YES` the module
/// compiles under `nonisolated(nonsending)` defaults, which means a callee like
/// this stays on the caller's actor — so any *synchronous* work inside it runs
/// on the main thread when the caller is main-actor isolated.
nonisolated struct MainActorInheritedExecutorProbe {
    static func executorIsMainThread() async -> Bool {
        Thread.isMainThread
    }
}
