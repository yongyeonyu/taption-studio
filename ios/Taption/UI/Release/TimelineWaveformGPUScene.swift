import Foundation
import Metal
import QuartzCore
import SwiftUI
import TaptionCoreEngine
import UIKit

/// Launch-frozen diagnostic escape hatch for the persistent waveform scene.
///
/// Shipping presentation is the retained high-resolution page. It is moved by
/// the same synchronous CALayer transaction as the subtitle lane and stays the
/// pixel owner before, during and after a gesture. Metal remains opt-in for
/// comparison captures, but an asynchronous drawable cannot own shipping
/// position while the exact-zero synchronization contract is in force.
nonisolated enum TimelineWaveformGPUScenePolicy {
    nonisolated static let defaultIsEnabled = false

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_TIMELINE_GPU_SCENE") else {
            return defaultIsEnabled && MTLCreateSystemDefaultDevice() != nil
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return MTLCreateSystemDefaultDevice() != nil
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled && MTLCreateSystemDefaultDevice() != nil
        }
    }()
}

/// One color-opacity contract for both the retained Canvas used during an
/// interaction and the Metal surface shown after it settles. The previous
/// peak-dependent alpha curves sampled different LOD columns on those two
/// surfaces, which made the waveform flash brighter while dragging and darker
/// on release even though the project frame was unchanged.
nonisolated enum TimelineWaveformVisualStylePolicy {
    static func opacity(
        isPlayheadClip: Bool,
        whiteModeEnabled: Bool
    ) -> Double {
        // The playhead must not select a brighter waveform lane. Both the
        // retained Canvas and Metal scene consume this exact value, so a drag
        // cannot brighten the waveform and dim it again on release.
        _ = isPlayheadClip
        return whiteModeEnabled ? 0.68 : 0.75
    }

    /// Shader lanes are `(inactive base, inactive peak, active base, active
    /// peak)`. Zero peak coefficients guarantee that renderer/LOD handoff
    /// never changes a waveform column's apparent color.
    static func metalAlphaCurve(whiteModeEnabled: Bool) -> SIMD4<Float> {
        SIMD4<Float>(
            Float(opacity(isPlayheadClip: false, whiteModeEnabled: whiteModeEnabled)),
            0,
            Float(opacity(isPlayheadClip: true, whiteModeEnabled: whiteModeEnabled)),
            0
        )
    }
}

/// Presentation contract for the retained Metal waveform layer.
///
/// `AISS_METAL_PRESENT_MODE` selects the contract at launch so both candidates
/// can be A/B measured on one physical device without a rebuild.
///
/// - `transaction` (mode A): `presentsWithTransaction = true` with the
///   Apple-documented order `commit()` -> `waitUntilScheduled()` ->
///   `drawable.present()`. Metal content is meant to land in the same Core
///   Animation transaction as the ruler/clip/subtitle layers. Measured on
///   device this cost 5.9-14.8 ms of MAIN-THREAD `nextDrawable()` wait per
///   submission and still presented up to 689 ms late, so it is no longer the
///   default. Selectable with `AISS_METAL_PRESENT_MODE=a` for re-measurement.
/// - `immediate` (mode B, default): `presentsWithTransaction = false` with
///   `MTLCommandBuffer.present(_:)`. Presentation is asynchronous to the Core
///   Animation transaction, so the waveform may land a display frame apart from
///   the other lanes; `presented_latency_ms` and the packet `generation` stay
///   instrumented so that divergence is observable instead of assumed away.
nonisolated enum TimelineWaveformGPUScenePresentMode: String, CaseIterable, Sendable {
    case transaction
    case immediate

    var presentsWithTransaction: Bool {
        self == .transaction
    }
}

nonisolated enum TimelineWaveformGPUScenePresentModePolicy {
    /// Mode B is the default because mode A failed its own published gate on
    /// device.
    ///
    /// Mode A shipped in build 656 and was measured over 177
    /// `timeline_gpu_waveform_drawable_stall` records in one session:
    /// `drawable_wait_ms` p50 5.94 / p95 11.42 / max 14.78 against the
    /// `interactionBudgetMilliseconds` ceiling of 4.167, with
    /// `schedule_wait_ms` at 0, `drawable_nil_count` at 0 and
    /// `in_flight_frames` at 0 for every record. The pool was never exhausted
    /// and the queue was never behind; `nextDrawable()` itself blocks the MAIN
    /// THREAD because `presentsWithTransaction = true` holds each drawable
    /// until the Core Animation transaction commits. That wait runs at the head
    /// of `TimelineRenderClock.tickOnce()`, ahead of the playhead, clip-vector
    /// and retained-page consumers, so it delays every other lane in the same
    /// tick. `presented_latency_ms` still reached p95 309.8 / max 689.4 ms, so
    /// the transaction coupling did not buy same-frame delivery either.
    ///
    /// The published fallback criterion for this A/B was
    /// `drawable_wait_max_ms < 4.167`; mode A missed it by 1.4x at p50 and 3.5x
    /// at max, so mode B is now the default. Mode A remains selectable with
    /// `AISS_METAL_PRESENT_MODE=a` for re-measurement.
    ///
    /// Mode B's risk is that the waveform can present a display frame apart
    /// from the CA lanes. That is not assumed away: `presented_latency_ms` and
    /// the packet `generation` stay instrumented on the same threshold record,
    /// so a latency above one 120 Hz frame or a generation mismatch is visible
    /// in the field log rather than silent.
    static let defaultMode: TimelineWaveformGPUScenePresentMode = .immediate

    /// Pure parse so the A/B switch is provable without a device.
    static func mode(
        forRawValue rawValue: String?
    ) -> TimelineWaveformGPUScenePresentMode {
        guard let rawValue else { return defaultMode }
        switch rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() {
        case "a", "transaction", "ca", "sync":
            return .transaction
        case "b", "immediate", "async", "commandbuffer", "command_buffer":
            return .immediate
        default:
            return defaultMode
        }
    }

    static let resolved: TimelineWaveformGPUScenePresentMode = {
        guard let rawValue = getenv("AISS_METAL_PRESENT_MODE") else {
            return defaultMode
        }
        return mode(forRawValue: String(cString: rawValue))
    }()
}

/// Resolves the host time used for display-grid telemetry. A drawable's
/// `presentedTime` is the compositor's actual presentation timestamp and must
/// win over the later callback wake-up; callback time is only a fallback for
/// SDK/device paths that report no usable presented timestamp.
nonisolated enum TimelineWaveformGPUScenePresentedTimePolicy {
    static func resolvedHostTime(
        drawablePresentedTime: TimeInterval,
        callbackHostTime: TimeInterval
    ) -> TimeInterval {
        guard drawablePresentedTime.isFinite,
              drawablePresentedTime > 0 else {
            return callbackHostTime
        }
        return drawablePresentedTime
    }
}

/// Non-blocking backpressure for the drawable pool.
///
/// `CAMetalLayer.nextDrawable()` blocks its caller once every drawable in the
/// pool is checked out. This scene renders on the main actor, so that block is a
/// whole-app freeze bounded only by `allowsNextDrawableTimeout` (~1 s).
/// Submissions are therefore capped one below the pool size and a denied input
/// frame is coalesced into the next completion instead of waiting.
nonisolated enum TimelineWaveformGPUSceneSubmissionPolicy {
    static let maximumDrawableCount = 3

    /// How many of the pool's drawables a caller can actually hold before
    /// `nextDrawable()` blocks. It is one below the pool size, because the
    /// drawable the display is currently scanning out cannot be recycled until
    /// the next frame replaces it — and `addPresentedHandler` fires when a
    /// frame becomes visible, which is the beginning of that scanout, not the
    /// end.
    ///
    /// Build 666 field evidence, sessions `D0A78DE5` (default arm) and
    /// `66E3B566` (present-b arm), 22 records carrying `drawable_wait_ms`
    /// across both. The records separate perfectly on the count read *after*
    /// acquisition, which is one higher than the count the gate saw:
    ///
    /// | gate saw | after acquire | n  | `drawable_wait_ms` |
    /// | -------- | ------------- | -- | ------------------ |
    /// | 0        | 1             | 2  | 0.293 - 0.315      |
    /// | 1        | 2             | 3  | 0.006 - 0.015      |
    /// | 2        | 3             | 17 | 1.586 - 7.009      |
    ///
    /// Zero exceptions in either direction. The pool is 3 (`maximumDrawableCount`
    /// is assigned to the layer), so a gate bounded by 3 admits the acquisition
    /// that takes the last nominally free slot — and that slot is the one still
    /// on screen. The block is therefore not a missing gate or a bypassed one;
    /// it is this bound being one too high.
    static var usableDrawableCount: Int {
        max(1, maximumDrawableCount - 1)
    }

    static var maximumInFlightFrameCount: Int {
        max(1, maximumDrawableCount - 1)
    }

    static func admitsSubmission(inFlightFrameCount: Int) -> Bool {
        inFlightFrameCount < maximumInFlightFrameCount
    }

    /// A drawable returns to the layer's pool when the display server
    /// *presents* it, not when the GPU finishes drawing into it. The GPU
    /// in-flight count alone therefore reopens the gate long before the pool
    /// has actually recovered.
    ///
    /// Build 665 field evidence, session `DCAC50D2` /
    /// `interaction_project_drag_100_waveform_settled`: the six
    /// `timeline_gpu_waveform_drawable_stall` records inside that drag carry
    /// `completed_latency_ms` 0.45-1.47 together with `presented_latency_ms`
    /// 21.6-26.4 and `in_flight_frames` 0 / `in_flight_frames_max` 1. The
    /// completion gate was wide open while three drawables were still checked
    /// out, so the next synchronous input frame called `nextDrawable()` on an
    /// empty pool and blocked the main actor: `drawable_wait_ms` 5.06-6.46 with
    /// `drawable_wait_max_ms` 14.02-14.13, against a `request_wall_p95_ms` of
    /// 14.31 / `request_wall_max_ms` 14.61 for the same drag. The identical
    /// 50 % drags logged no stall at all (`drawable_wait_ms` 0.0084,
    /// `request_wall_p95_ms` 0.52).
    ///
    /// `checkedOutDrawableCount` is acquired-minus-presented-minus-discarded.
    /// The bound is `usableDrawableCount`, not the pool size. Build 665 shipped
    /// the pool size here on the reasoning that "one drawable is still free" is
    /// the condition under which `nextDrawable()` returns without waiting;
    /// build 666 measured that reasoning and it is false — see the table on
    /// `usableDrawableCount`, where every acquisition made with one nominally
    /// free slot blocked for 1.6-7.0 ms and every acquisition made with two
    /// blocked for 0.006-0.015 ms.
    ///
    /// The cost of the tighter bound is bounded and known: at most two
    /// drawables stay outstanding, so sustained submission throughput is
    /// `2 / presented_latency`. At the 666 measurement of 16.9-19.1 ms that is
    /// 105-118 frames per second against a 120 Hz display, so the waveform can
    /// owe the screen a frame under sustained no-dedup input. It never owes
    /// more than one: the denied packet is replayed from the presentation
    /// acknowledgement, which arrives at the display's own rate. Blocking
    /// instead does not put the waveform on screen any earlier and holds the
    /// main actor, and with it every other lane of the same input frame.
    ///
    /// `isPresentAcknowledgementObserved` fails the gate open: the iOS
    /// Simulator SDK does not declare `MTLDrawable.addPresentedHandler`, so a
    /// target that never acknowledges presentation keeps the previous
    /// completion-gated behavior instead of silently ceasing to submit.
    static func admitsSubmission(
        inFlightFrameCount: Int,
        checkedOutDrawableCount: Int,
        isPresentAcknowledgementObserved: Bool
    ) -> Bool {
        guard admitsSubmission(inFlightFrameCount: inFlightFrameCount) else {
            return false
        }
        guard isPresentAcknowledgementObserved else { return true }
        return checkedOutDrawableCount < usableDrawableCount
    }
}

/// Threshold-gated diagnostics selection. Normal frames stay silent so the
/// instrumentation can never consume the synchronous input budget it measures.
nonisolated enum TimelineWaveformGPUSceneRenderSampling {
    /// One synchronous input step at the 240 Hz work target.
    static let interactionBudgetMilliseconds = 1_000.0 / 240.0
    /// One 120 Hz display frame: the input-to-visible ceiling.
    static let presentationBudgetMilliseconds = 1_000.0 / 120.0
    static let periodicSampleInterval: UInt64 = 240
    static let minimumThresholdLogIntervalSeconds = 0.25

    static func isPeriodicSample(submittedFrameCount: UInt64) -> Bool {
        submittedFrameCount == 1
            || (submittedFrameCount > 0
                && submittedFrameCount.isMultiple(of: periodicSampleInterval))
    }

    static func exceedsBudget(
        drawableWaitMilliseconds: Double,
        scheduleWaitMilliseconds: Double,
        renderTotalMilliseconds: Double
    ) -> Bool {
        drawableWaitMilliseconds > interactionBudgetMilliseconds
            || scheduleWaitMilliseconds > interactionBudgetMilliseconds
            || renderTotalMilliseconds > presentationBudgetMilliseconds
    }

    static func allowsThresholdLog(
        now: CFTimeInterval,
        lastThresholdLogTime: CFTimeInterval
    ) -> Bool {
        lastThresholdLogTime <= 0
            || now - lastThresholdLogTime >= minimumThresholdLogIntervalSeconds
    }
}

/// Acquires CAMetalLayer drawables away from the main actor.
///
/// `nextDrawable()` is allowed to wait for the display server even when the
/// telemetry gate sees no drawable checked out. Physical iPad records measured
/// that wait at 23-288 ms, so calling it from `render(scene:packet:)` froze
/// every timeline lane despite the encode itself staying below one millisecond.
/// CAMetalLayer supports drawable acquisition from a render thread; this
/// single-flight queue keeps the wait entirely outside the input callback and
/// returns the newest retained packet to the main actor once a drawable exists.
nonisolated final class TimelineWaveformGPUSceneDrawableAcquirer: @unchecked
    Sendable {
    struct Result: @unchecked Sendable {
        let drawable: CAMetalDrawable?
        let waitMilliseconds: Double
    }

    private let layer: CAMetalLayer
    private let queue = DispatchQueue(
        label: "com.taption.timeline-waveform-drawable",
        qos: .userInteractive
    )

    init(layer: CAMetalLayer) {
        self.layer = layer
    }

    func acquire(
        completion: @escaping @MainActor @Sendable (Result) -> Void
    ) {
        queue.async { [self] in
            let beganAt = CACurrentMediaTime()
            let drawable = layer.nextDrawable()
            let result = Result(
                drawable: drawable,
                waitMilliseconds: (CACurrentMediaTime() - beganAt) * 1_000
            )
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }
}

/// Every way `render(scene:packet:)` can return without submitting. Counting
/// them separately is what makes the difference between "the renderer is idle"
/// and "the renderer is blocked" visible in the log.
nonisolated enum TimelineWaveformGPUSceneRenderExitReason: Int, CaseIterable,
    Sendable {
    case notConfigured
    case pipelineUnavailable
    case waveformNotResident
    case residentLevelsEmpty
    case zeroBounds
    case drawPlanUnavailable
    case residentLevelOutOfRange
    case duplicateSubmission
    case drawableAcquisitionPending
    case inFlightBackpressure
    case presentedDrawableBackpressure
    case commandBufferUnavailable
    case drawableUnavailable
    case encoderUnavailable

    var logName: String {
        switch self {
        case .notConfigured: return "not_configured"
        case .pipelineUnavailable: return "pipeline_unavailable"
        case .waveformNotResident: return "waveform_not_resident"
        case .residentLevelsEmpty: return "resident_levels_empty"
        case .zeroBounds: return "zero_bounds"
        case .drawPlanUnavailable: return "draw_plan_unavailable"
        case .residentLevelOutOfRange: return "resident_level_out_of_range"
        case .duplicateSubmission: return "duplicate_submission"
        case .drawableAcquisitionPending:
            return "drawable_acquisition_pending"
        case .inFlightBackpressure: return "in_flight_backpressure"
        case .presentedDrawableBackpressure:
            return "presented_drawable_backpressure"
        case .commandBufferUnavailable: return "command_buffer_unavailable"
        case .drawableUnavailable: return "drawable_unavailable"
        case .encoderUnavailable: return "encoder_unavailable"
        }
    }

    /// Whether this exit leaves a replay owing, i.e. the newest packet is
    /// already scheduled to be rendered again from a GPU completion, a drawable
    /// acquisition or a presentation acknowledgement.
    ///
    /// IMPORTANT!! The interaction fallback hides `metalLayer` and hands the
    /// visible waveform to the resident Canvas until a NEW drawable is
    /// acknowledged. Every exit below that is NOT replayable therefore strands
    /// that hidden layer: nothing else will present, so the hand-off never
    /// completes. Build 30 field records show exactly that, with fallbacks that
    /// outlive their gesture by seconds — 7379.1 ms at 05:20:46.599Z and
    /// 3523.8 ms at 05:21:25.315Z, both far longer than any drag.
    var replaysLatestPresentation: Bool {
        switch self {
        case .drawableAcquisitionPending,
             .inFlightBackpressure,
             .presentedDrawableBackpressure:
            return true
        default:
            return false
        }
    }
}

/// Lossless log identity for the 64-bit waveform fingerprint.
///
/// `AutomationLogValue.int` carries an `Int`, so `Int(clamping:)` saturated
/// every fingerprint above `Int64.max` to `9223372036854775807`. That value was
/// never a sentinel — it was a destroyed identity that made two different
/// waveform revisions look identical in the log.
nonisolated enum TimelineWaveformGPUSceneRevisionToken {
    static let absentToken = "none"

    static func text(_ revision: UInt64?) -> String {
        guard let revision else { return absentToken }
        return String(format: "%016llx", revision)
    }
}

/// Identity of one submitted Metal frame. Two renders with the same key produce
/// the identical image, so the later one is dropped instead of consuming a
/// drawable. `configurationGeneration` increases on every accepted
/// configuration change, which keeps the dedup fail-closed against style,
/// color, layout and cache edits that are not otherwise part of the key.
nonisolated struct TimelineWaveformGPUSceneSubmissionKey: Equatable, Sendable {
    let configurationGeneration: UInt64
    let waveformRevision: UInt64
    let documentVersion: UInt64
    let projectFrame: Int
    let totalFrames: Int
    let contentOffsetX: CGFloat
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let drawableWidth: Int
    let drawableHeight: Int
    let drawPlan: TimelineWaveformGPUSceneDrawPlan
}

/// Lock-guarded render-lifetime counters shared between the main actor and the
/// Metal scheduled/completed/presented callbacks.
///
/// The shipped scene only counted successful submissions, so a renderer blocked
/// inside `nextDrawable()` looked identical to an idle renderer. Every stage of
/// the drawable lifetime is counted here instead.
nonisolated final class TimelineWaveformGPUSceneRenderTelemetry: @unchecked
    Sendable {
    struct Snapshot: Sendable {
        var renderEntryCount: UInt64 = 0
        var submittedFrameCount: UInt64 = 0
        var drawableAcquiredCount: UInt64 = 0
        var drawableNilCount: UInt64 = 0
        var drawableDiscardedCount: UInt64 = 0
        var drawablePresentRequestedCount: UInt64 = 0
        /// Device-only: the iOS Simulator SDK does not declare
        /// `MTLDrawable.addPresentedHandler`, so acknowledgement is proved on
        /// physical hardware and stays 0 in simulator runs.
        var drawablePresentAcknowledgedCount: UInt64 = 0
        var scheduledCount: UInt64 = 0
        var completedCount: UInt64 = 0
        var failedCompletionCount: UInt64 = 0
        var inFlightFrameCount: Int = 0
        var maximumObservedInFlightFrameCount: Int = 0
        var coalescedRenderRequestCount: UInt64 = 0
        var drawableWaitMaximumMilliseconds: Double = 0
        var scheduleWaitMaximumMilliseconds: Double = 0
        var lastScheduledLatencyMilliseconds: Double = 0
        var lastCompletedLatencyMilliseconds: Double = 0
        var lastPresentedLatencyMilliseconds: Double = 0
        /// Display-grid readings taken from `MTLDrawable.presentedTime`, which
        /// shares the `CACurrentMediaTime()` base.
        ///
        /// `presented_latency_ms` alone cannot separate "the compositor took
        /// longer" from "we handed the frame over after the render server's
        /// deadline, so it waited a whole refresh". These three do:
        /// `presentedStepMinimum` converges on the true refresh period,
        /// `presentedStep` says whether this layer presented on consecutive
        /// refreshes, and `submitPhase` says how far into the period the encode
        /// finished. A latency that grows by exactly one `presentedStepMinimum`
        /// while `submitPhase` grows by the same amount is a missed deadline; a
        /// latency that grows while `submitPhase` does not is compositor cost.
        var lastPresentedHostTime: Double = 0
        var lastPresentedStepMilliseconds: Double = 0
        var minimumPresentedStepMilliseconds: Double = 0
        var lastPresentedSubmitPhaseMilliseconds: Double = 0
        /// Packet generation last handed to the queue, and the newest packet
        /// generation the display server acknowledged. Their difference is the
        /// only honest "is the visible surface on the model's packet" reading
        /// this scene can produce; `lastPresentedGeneration` stays 0 in
        /// simulator runs because the presented handler is device-only.
        var lastSubmittedGeneration: UInt64 = 0
        var lastPresentedGeneration: UInt64 = 0
        var maximumPresentedGenerationLag: Int64 = 0

        /// The number of display packets that have been submitted since the
        /// last packet acknowledged by the display server.  This is a live
        /// lag reading, unlike `maximumPresentedGenerationLag`, which is only
        /// a session diagnostic.  A display tick can publish several packets
        /// while a drawable is queued, so the current value is the honest
        /// amount of motion the next Metal frame must cover.
        var presentedGenerationLag: Int64 {
            guard lastSubmittedGeneration > 0,
                  lastPresentedGeneration > 0 else {
                return 0
            }
            return max(
                0,
                Int64(clamping: lastSubmittedGeneration)
                    - Int64(clamping: lastPresentedGeneration)
            )
        }
        var exitCounts: [Int] = Array(
            repeating: 0,
            count: TimelineWaveformGPUSceneRenderExitReason.allCases.count
        )

        /// Drawables taken from the pool that were never handed to a
        /// presentation path and never explicitly discarded. Anything above 0
        /// is a stranded drawable, which permanently shrinks the pool.
        var unreturnedDrawableCount: Int {
            Int(
                clamping: Int64(drawableAcquiredCount)
                    - Int64(drawablePresentRequestedCount)
                    - Int64(drawableDiscardedCount)
            )
        }

        /// Drawables taken from the pool whose presentation the display server
        /// has not acknowledged yet. This — not the GPU in-flight count — is
        /// what decides whether `nextDrawable()` has a free slot to hand back.
        var checkedOutDrawableCount: Int {
            max(
                0,
                Int(
                    clamping: Int64(drawableAcquiredCount)
                        - Int64(drawablePresentAcknowledgedCount)
                        - Int64(drawableDiscardedCount)
                )
            )
        }

        /// Whether this target ever delivers `addPresentedHandler`. The
        /// Simulator SDK does not declare it, so presentation-based
        /// backpressure must stay disarmed there instead of starving the
        /// surface.
        var isPresentAcknowledgementObserved: Bool {
            drawablePresentAcknowledgedCount > 0
        }

        func exitCount(
            _ reason: TimelineWaveformGPUSceneRenderExitReason
        ) -> Int {
            guard exitCounts.indices.contains(reason.rawValue) else { return 0 }
            return exitCounts[reason.rawValue]
        }
    }

    private let lock = NSLock()
    private var state = Snapshot()
    private var hasPendingCoalescedPresentation = false

    func beginRender() -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        state.renderEntryCount &+= 1
        return state.renderEntryCount
    }

    func recordExit(_ reason: TimelineWaveformGPUSceneRenderExitReason) {
        lock.lock()
        defer { lock.unlock() }
        if state.exitCounts.indices.contains(reason.rawValue) {
            state.exitCounts[reason.rawValue] += 1
        }
        if reason == .inFlightBackpressure
            || reason == .presentedDrawableBackpressure {
            hasPendingCoalescedPresentation = true
        }
    }

    func admitsSubmission() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return Self.admitsSubmission(state)
    }

    /// The denial reason, so a backpressured frame is distinguishable in the
    /// field log from a frame the GPU queue itself refused. `nil` means admit.
    func submissionDenialReason()
        -> TimelineWaveformGPUSceneRenderExitReason? {
        lock.lock()
        defer { lock.unlock() }
        guard TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
            inFlightFrameCount: state.inFlightFrameCount
        ) else {
            return .inFlightBackpressure
        }
        guard Self.admitsSubmission(state) else {
            return .presentedDrawableBackpressure
        }
        return nil
    }

    private static func admitsSubmission(_ state: Snapshot) -> Bool {
        TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
            inFlightFrameCount: state.inFlightFrameCount,
            checkedOutDrawableCount: state.checkedOutDrawableCount,
            isPresentAcknowledgementObserved:
                state.isPresentAcknowledgementObserved
        )
    }

    func recordDrawableWait(milliseconds: Double, acquired: Bool) {
        lock.lock()
        defer { lock.unlock() }
        state.drawableWaitMaximumMilliseconds = max(
            state.drawableWaitMaximumMilliseconds,
            milliseconds
        )
        if acquired {
            state.drawableAcquiredCount &+= 1
        } else {
            state.drawableNilCount &+= 1
        }
    }

    func recordDrawableDiscarded() {
        lock.lock()
        defer { lock.unlock() }
        state.drawableDiscardedCount &+= 1
    }

    func recordScheduleWait(milliseconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        state.scheduleWaitMaximumMilliseconds = max(
            state.scheduleWaitMaximumMilliseconds,
            milliseconds
        )
    }

    func recordSubmission(generation: UInt64 = 0) -> Int {
        lock.lock()
        defer { lock.unlock() }
        state.submittedFrameCount &+= 1
        if generation > 0 {
            state.lastSubmittedGeneration = generation
        }
        state.inFlightFrameCount += 1
        state.maximumObservedInFlightFrameCount = max(
            state.maximumObservedInFlightFrameCount,
            state.inFlightFrameCount
        )
        return state.inFlightFrameCount
    }

    func recordScheduled(latencyMilliseconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        state.scheduledCount &+= 1
        state.lastScheduledLatencyMilliseconds = latencyMilliseconds
    }

    /// Main-actor call site: the drawable has been handed to a presentation
    /// path, so it is no longer stranded outside the pool.
    func recordPresentRequested() {
        lock.lock()
        defer { lock.unlock() }
        state.drawablePresentRequestedCount &+= 1
    }

    /// `generation` is the `TimelinePresentationPacket` generation this
    /// drawable carried. Without it the acknowledgement proved only that *a*
    /// frame reached the screen, never that the frame the model published was
    /// the frame the screen showed — which is exactly the build 653 playback
    /// gate's question.
    ///
    /// Returns `true` when a backpressured input frame still owes the screen a
    /// presentation and this acknowledgement is what freed the pool slot, so
    /// the caller replays the newest retained packet. Without this the drawable
    /// gate would have no way to reopen: the GPU completion that used to drive
    /// the replay fires ~20 ms before the drawable comes back.
    @discardableResult
    func recordPresented(
        latencyMilliseconds: Double,
        generation: UInt64 = 0,
        presentedHostTime: Double = 0,
        encodeEndedHostTime: Double = 0
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        state.drawablePresentAcknowledgedCount &+= 1
        state.lastPresentedLatencyMilliseconds = latencyMilliseconds
        state.lastPresentedGeneration = generation
        // Read the previous acknowledgement before overwriting it: the display
        // grid is only observable as the difference between two of them.
        if presentedHostTime.isFinite, presentedHostTime > 0 {
            let previousPresentedHostTime = state.lastPresentedHostTime
            if previousPresentedHostTime > 0 {
                let stepMilliseconds =
                    (presentedHostTime - previousPresentedHostTime) * 1_000
                if stepMilliseconds > 0 {
                    state.lastPresentedStepMilliseconds = stepMilliseconds
                    state.minimumPresentedStepMilliseconds =
                        state.minimumPresentedStepMilliseconds > 0
                        ? min(
                            state.minimumPresentedStepMilliseconds,
                            stepMilliseconds
                        )
                        : stepMilliseconds
                }
                if encodeEndedHostTime.isFinite, encodeEndedHostTime > 0 {
                    state.lastPresentedSubmitPhaseMilliseconds =
                        (encodeEndedHostTime - previousPresentedHostTime)
                        * 1_000
                }
            }
            state.lastPresentedHostTime = presentedHostTime
        }
        let lag = state.submittedFrameCount > 0
            ? Int64(state.lastSubmittedGeneration) - Int64(generation)
            : 0
        state.maximumPresentedGenerationLag = max(
            state.maximumPresentedGenerationLag,
            max(0, lag)
        )
        guard hasPendingCoalescedPresentation,
              Self.admitsSubmission(state) else {
            return false
        }
        hasPendingCoalescedPresentation = false
        state.coalescedRenderRequestCount &+= 1
        return true
    }

    /// Returns `true` when a backpressured input frame still owes the screen a
    /// presentation, so the caller replays the newest retained packet.
    func recordCompleted(
        latencyMilliseconds: Double,
        didComplete: Bool
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        state.completedCount &+= 1
        if !didComplete {
            state.failedCompletionCount &+= 1
        }
        state.lastCompletedLatencyMilliseconds = latencyMilliseconds
        state.inFlightFrameCount = max(0, state.inFlightFrameCount - 1)
        guard hasPendingCoalescedPresentation,
              Self.admitsSubmission(state) else {
            return false
        }
        hasPendingCoalescedPresentation = false
        state.coalescedRenderRequestCount &+= 1
        return true
    }

    func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return state
    }
}

/// Content and style input prepared at model/UI cadence. Waveform and VAD
/// buffer changes rebuild resident data; showing or hiding an already prepared
/// VAD result only changes the draw configuration.
struct TimelineWaveformGPUSceneConfiguration: Equatable {
    let waveformRevision: UInt64
    let styleRevision: UInt64
    let cache: WaveformLowResolutionCache
    let speechRanges: [WaveformSpeechRange]
    let showsSpeechRanges: Bool
    let topY: CGFloat
    let height: CGFloat
    let displayScale: CGFloat
    let waveformFloor: Double
    let waveformHeightScale: Double
    let waveformColumnWidthMultiplier: Double
    let backgroundColor: UIColor
    let inactiveWaveformColor: UIColor
    let activeWaveformColor: UIColor
    let speechFillColor: UIColor
    let speechStrokeColor: UIColor
    let whiteModeEnabled: Bool
    let followsPlayheadClipHighlightDuringPlayback: Bool
}

nonisolated struct TimelineWaveformGPUSceneDrawPlan: Equatable, Sendable {
    let levelIndex: Int
    let firstPeakIndex: Int
    let peakCount: Int
    let decimation: Int
}

/// Pure, 64-bit CPU planning for the bounded GPU draw. The GPU receives only
/// viewport-relative values after exact frame-domain decisions are complete.
nonisolated enum TimelineWaveformGPUScenePlan {
    static func styleRevision(
        accentThemeRawValue: String,
        waveformFloor: Double,
        waveformHeightScale: Double,
        whiteModeEnabled: Bool
    ) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        func mix(_ value: UInt64) {
            hash ^= value
            hash &*= 0x100000001b3
        }
        for byte in accentThemeRawValue.utf8 {
            mix(UInt64(byte))
        }
        mix(waveformFloor.bitPattern)
        mix(waveformHeightScale.bitPattern)
        mix(whiteModeEnabled ? 1 : 0)
        return hash
    }

    static func drawPlan(
        cache: WaveformLowResolutionCache,
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        displayScale: CGFloat
    ) -> TimelineWaveformGPUSceneDrawPlan? {
        guard !cache.levels.isEmpty,
              cache.descriptor.sourcePeakCount > 0,
              contentOffsetX.isFinite,
              contentWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth > 0,
              viewportWidth > 0 else {
            return nil
        }
        let resolvedScale =
            displayScale.isFinite && displayScale > 0 ? displayScale : 1
        let visibleRatio = min(
            1,
            max(0.000_001, viewportWidth / contentWidth)
        )
        let visibleDuration =
            max(0.001, cache.descriptor.duration * Double(visibleRatio))
        let pixelWidth = max(
            1,
            Int((viewportWidth * resolvedScale).rounded(.up))
        )
        let selectedLevel = cache.level(
            forVisibleDuration: visibleDuration,
            pixelWidth: pixelWidth
        ) ?? cache.levels[0]
        let levelIndex = cache.levels.firstIndex {
            $0.decimation == selectedLevel.decimation
                && $0.peakCount == selectedLevel.peakCount
        } ?? 0
        let level = cache.levels[levelIndex]
        guard !level.peaks.isEmpty else { return nil }

        let normalizedStart = min(
            1,
            max(0, -contentOffsetX / contentWidth)
        )
        let normalizedEnd = min(
            1,
            max(
                normalizedStart,
                (viewportWidth - contentOffsetX) / contentWidth
            )
        )
        let sourcePeakCount = cache.descriptor.sourcePeakCount
        let decimation = max(1, level.decimation)
        let first = max(
            0,
            Int(
                floor(
                    Double(normalizedStart)
                        * Double(sourcePeakCount)
                        / Double(decimation)
                )
            ) - 2
        )
        let lastExclusive = min(
            level.peakCount,
            Int(
                ceil(
                    Double(normalizedEnd)
                        * Double(sourcePeakCount)
                        / Double(decimation)
                )
            ) + 3
        )
        guard lastExclusive > first else { return nil }
        return TimelineWaveformGPUSceneDrawPlan(
            levelIndex: levelIndex,
            firstPeakIndex: first,
            peakCount: lastExclusive - first,
            decimation: decimation
        )
    }

    static func activeClipNormalizedRange(
        clips: [TimelineSnapshot.Clip],
        projectFrame: Int,
        totalFrames: Int
    ) -> ClosedRange<Float>? {
        guard !clips.isEmpty, totalFrames > 0 else { return nil }
        var lowerBound = 0
        var upperBound = clips.count
        while lowerBound < upperBound {
            let middle = lowerBound + (upperBound - lowerBound) / 2
            let clip = clips[middle]
            if projectFrame < clip.startFrame {
                upperBound = middle
            } else if projectFrame >= clip.endFrame {
                lowerBound = middle + 1
            } else {
                let denominator = Float(totalFrames)
                let normalizedStart =
                    Float(max(0, clip.startFrame)) / denominator
                let normalizedEnd =
                    Float(min(totalFrames, clip.endFrame)) / denominator
                return normalizedStart...normalizedEnd
            }
        }
        return nil
    }

    static func shouldUseLegacyWaveform(
        isGPUSceneEnabled: Bool,
        isGPUSceneReady: Bool,
        cacheIsEmpty: Bool
    ) -> Bool {
        cacheIsEmpty || !isGPUSceneEnabled || !isGPUSceneReady
    }

    /// Keeps the proven retained Canvas resident underneath the opaque Metal
    /// layer after the first GPU frame is ready.
    ///
    /// `CAMetalLayer` immediate presentation is intentionally asynchronous to
    /// the Core Animation transaction that moves the ruler, clip and subtitle
    /// lanes. A fast paused drag can therefore show the Metal waveform one
    /// display frame behind even though every lane consumed the same packet.
    /// The retained Canvas costs no per-input rebuild: its four-viewport page
    /// is already translated by the shared render clock. Keeping it warm lets
    /// the Metal host hide only its own asynchronous pixels during a non-pinch
    /// interaction, then restore them after the latest drawable is confirmed
    /// presented.
    static func shouldKeepLegacyWaveformResident(
        isGPUSceneEnabled: Bool,
        isGPUSceneReady: Bool,
        cacheIsEmpty: Bool
    ) -> Bool {
        shouldUseLegacyWaveform(
            isGPUSceneEnabled: isGPUSceneEnabled,
            isGPUSceneReady: isGPUSceneReady,
            cacheIsEmpty: cacheIsEmpty
        ) || (
            isGPUSceneEnabled
                && isGPUSceneReady
                && !cacheIsEmpty
        )
    }
}

nonisolated enum TimelineWaveformInteractionFallbackPolicy {
    /// Shipping keeps the vector Metal pixels visible for pinch, pan, scrub and
    /// trim. The retained Canvas uses a different column rasterizer, so exposing
    /// it during a drag changes the apparent resolution even when both surfaces
    /// have identical frame geometry. The old hand-off remains available only
    /// as an explicit diagnostic A/B override.
    ///
    /// `retainedPagePresentsCurrentGeometry` is the present-until-replaced
    /// gate: the hand-off hides a surface that HAS pixels, so it may only
    /// happen toward a page that has them too. It defaults to `true` for
    /// diagnostic callers that cannot observe the retained page; the separate
    /// renderer-change gate remains disabled in shipping builds.
    static func presentsRetainedCanvas(
        isInteractionActive: Bool,
        isPinchActive: Bool,
        isGPUSceneReady: Bool,
        cacheIsEmpty: Bool,
        retainedPagePresentsCurrentGeometry: Bool = true,
        allowsRendererChange: Bool = defaultAllowsRendererChange
    ) -> Bool {
        allowsRendererChange
            && isInteractionActive
            && !isPinchActive
            && isGPUSceneReady
            && !cacheIsEmpty
            && retainedPagePresentsCurrentGeometry
    }

    /// A mounted diagnostic Metal scene must remain the same pixel owner for
    /// its entire run. Renderer hand-off was itself visible as a resolution and
    /// contrast change, even when both owners had the same frame geometry.
    static let defaultAllowsRendererChange = false

    static func allowsRendererChange(forRawValue rawValue: String?) -> Bool {
        guard let rawValue else { return defaultAllowsRendererChange }
        switch rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() {
        case "1", "canvas", "retained_canvas", "fallback":
            return true
        case "0", "metal", "gpu", "off", "false":
            return false
        default:
            return defaultAllowsRendererChange
        }
    }

    static let resolvedAllowsRendererChange: Bool = {
        guard let rawValue = getenv("AISS_WAVEFORM_INTERACTION_RENDERER") else {
            return defaultAllowsRendererChange
        }
        return allowsRendererChange(forRawValue: String(cString: rawValue))
    }()

    /// Float noise only. Both owners derive the content width from the same
    /// zoom state, so a real zoom step is orders of magnitude larger than this.
    nonisolated static let contentWidthMatchTolerance: CGFloat =
        WaveformRetainedPagePlan.defaultContentWidthMatchTolerance

    /// Whether the retained ruler/waveform page can present the geometry the
    /// Metal surface is presenting right now.
    ///
    /// Owner build 38 ("웨이브폼이 줌인아웃을 하고 드래그를 하면 처음에 사라졌다가
    /// 다시나옴"): a zoom changes the retained page's geometry, so the first drag
    /// after it either hands over to a page built for the OUTGOING content width
    /// or replaces the page mid-gesture. Device session
    /// `6563299C-B81B-414F-88FF-8386F92B0AE1` shows both shapes — e.g.
    /// `09:42:17.077 interaction_gate` (Metal hidden) followed 11 ms later by
    /// `09:42:17.088 page_replaced_during_interaction placed_stale=true`, with
    /// the Metal layer staying hidden for the next 845 ms. Hiding the proven
    /// surface for a page that is being re-rastered IS the blank.
    ///
    /// Pure function of the joint surface record the retained lane already
    /// writes, so it can never disagree with what the page reported.
    nonisolated static func retainedPagePresentsCurrentGeometry(
        _ snapshot: WaveformSurfaceStateSnapshot,
        presentedContentWidth: CGFloat,
        contentWidthMatchTolerance: CGFloat = contentWidthMatchTolerance
    ) -> Bool {
        WaveformRetainedPagePlan.presentsCurrentGeometry(
            pageWidth: snapshot.windowWidth,
            pageContentWidth: snapshot.contentWidth,
            presentedContentWidth: presentedContentWidth,
            // A page whose raster could not follow its placement has no pixels
            // for the position it now occupies.
            isRasterStale: snapshot.placedStale,
            // A page that does not cover the visible viewport cannot replace a
            // surface that does.
            uncoveredViewportRatio: snapshot.uncoveredViewportRatio,
            contentWidthMatchTolerance: contentWidthMatchTolerance
        )
    }

    /// Launch-frozen kill switch for the present-until-replaced gate.
    /// `AISS_WAVEFORM_PRESENT_UNTIL_REPLACED=0` restores the unconditional
    /// hand-off without a rebuild, which is also the measurement arm that
    /// reproduces the blank.
    nonisolated static let keepsProvenSurfaceUntilReplaced: Bool = {
        guard let rawValue = getenv("AISS_WAVEFORM_PRESENT_UNTIL_REPLACED") else {
            return true
        }
        switch String(cString: rawValue)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() {
        case "0", "false", "no", "off":
            return false
        default:
            return true
        }
    }()
}
