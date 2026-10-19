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

/// Which owner is presenting the visible waveform pixels right now.
nonisolated enum WaveformSurfaceRenderer: String, Sendable {
    /// The persistent Metal scene owns the visible pixels.
    case metal
    /// The Metal layer is hidden and the retained Canvas page IS the visible
    /// waveform (`TimelineWaveformInteractionFallbackPolicy`).
    case fallbackCanvas = "fallback"
    /// Neither owner can be presenting a waveform. This is the value that makes
    /// the owner's "사라짐" symptom observable in a log instead of only in a
    /// screen recording.
    case none
}

/// Exact visible owner used by the reconstructible waveform-frame trace.
///
/// `WaveformSurfaceRenderer.fallbackCanvas` predates the retained-host split and
/// cannot distinguish the interaction page from the pre-Metal legacy Canvas.
/// Keep that compatibility field, but make the new trace name the pixels that
/// were actually visible.
nonisolated enum WaveformPresentedPixelSurface: String, Sendable {
    case metalScene = "metal_scene"
    case retainedSwiftUIPage = "retained_swiftui_page"
    case legacyCanvas = "legacy_canvas"
    case none

    static func resolve(
        renderer: WaveformSurfaceRenderer,
        rendererReason: String
    ) -> WaveformPresentedPixelSurface {
        switch renderer {
        case .metal:
            return .metalScene
        case .fallbackCanvas:
            return [
                "interaction_gate",
                "retained_page_shipping_owner"
            ].contains(rendererReason)
                ? .retainedSwiftUIPage
                : .legacyCanvas
        case .none:
            return .none
        }
    }
}

/// One content-window decision made by either retained-page refill tracker.
/// `ownerID` is the tracker's existing `settleHoldOwnerKey`, so the device log
/// can prove whether `WaveformPanelView` and
/// `TimelineRetainedContentTranslationHost` sampled the same stream or two
/// independently advancing streams.
nonisolated struct WaveformContentPagePresentationTrace: Equatable, Sendable {
    var ownerRole = "unknown"
    var ownerID = "unknown"
    var refillDirection = "unknown"
    var contentWidth: CGFloat = .nan
    var originX: CGFloat = .nan
    var width: CGFloat = .nan
    var rasterGeneration: UInt64 = 0
    var totalFrames = 1

    var isValid: Bool {
        contentWidth.isFinite && contentWidth > 0
            && originX.isFinite
            && width.isFinite && width > 0
            && totalFrames > 0
    }
}

/// Final retained-host placement after the stale-page transform, pinch scale,
/// default layer anchor correction and device-pixel translation snap have all
/// composed. These are the values that reach `CALayer`, not policy inputs.
nonisolated struct WaveformRetainedHostPresentationTrace: Equatable, Sendable {
    var ownerRole = "waveform_panel"
    var ownerID = "unknown"
    var trackerOwnerRole = "timeline_retained_content_host"
    var trackerOwnerID = "unknown"
    var refillDirection = "unknown"
    var projectFrame = -1
    var presentationGeneration: UInt64 = 0
    var totalFrames = 1
    var viewportWidth: CGFloat = .nan
    var pageContentWidth: CGFloat = .nan
    var pageOriginX: CGFloat = .nan
    var pageWidth: CGFloat = .nan
    var pageRasterGeneration: UInt64 = 0
    var liveContentWidth: CGFloat = .nan
    var liveContentOffsetX: CGFloat = .nan
    var liveGeometryGeneration: UInt64 = 0
    var resolvedScaleX: CGFloat = 1
    var resolvedTranslationX: CGFloat = 0
    var effectiveContentTranslationX: CGFloat = 0
    var anchorPointX: CGFloat = 0.5
    var anchorPointY: CGFloat = 0.5
    var layerPositionX: CGFloat = .nan
    var layerBoundsOriginX: CGFloat = .nan
    var layerBoundsWidth: CGFloat = .nan
    var route = "unknown"
    var pinchScaleX: CGFloat = 1
    var staleTransformScaleX: CGFloat = 1
    var staleTransformTranslationX: CGFloat = 0
    var usesStaleTransform = false

    var isValid: Bool {
        projectFrame >= 0 && totalFrames > 0
            && viewportWidth.isFinite && viewportWidth > 0
            && pageContentWidth.isFinite && pageContentWidth > 0
            && pageOriginX.isFinite
            && pageWidth.isFinite && pageWidth > 0
            && liveContentWidth.isFinite && liveContentWidth > 0
            && liveContentOffsetX.isFinite
            && resolvedScaleX.isFinite && resolvedScaleX > 0
            && resolvedTranslationX.isFinite
            && effectiveContentTranslationX.isFinite
    }
}

/// Geometry encoded into one Metal drawable. The trace is committed only from
/// the drawable-presented handler on device (completion on Simulator), so a
/// submitted frame is never mislabeled as a visible one.
nonisolated struct WaveformMetalPresentationTrace: Equatable, Sendable {
    var ownerRole = "waveform_metal_scene"
    var ownerID = "unknown"
    var projectFrame = -1
    var presentationGeneration: UInt64 = 0
    var totalFrames = 1
    /// Canonical packet value consumed by every non-Metal timeline lane.
    var logicalContentOffsetX: CGFloat = .nan
    /// Shader value after the bounded one-refresh interaction correction.
    var contentOffsetX: CGFloat = .nan
    var contentWidth: CGFloat = .nan
    var viewportWidth: CGFloat = .nan
    var anchorPointX: CGFloat = 0.5
    var anchorPointY: CGFloat = 0.5
    var drawPlanLevelIndex = -1
    var drawPlanFirstPeakIndex = -1
    var drawPlanPeakCount = 0
    var drawPlanDecimation = 0
    var drawableWidth = 0
    var drawableHeight = 0

    var isValid: Bool {
        projectFrame >= 0 && totalFrames > 0
            && contentOffsetX.isFinite
            && contentWidth.isFinite && contentWidth > 0
            && viewportWidth.isFinite && viewportWidth > 0
    }
}

nonisolated struct WaveformPresentedFrameSpan: Equatable, Sendable {
    static let unavailable = WaveformPresentedFrameSpan(start: -1, end: -1)

    let start: Int
    let end: Int

    var isAvailable: Bool { start >= 0 && end >= start }
}

/// One reconstructible sample of the pixels the owner could see.
nonisolated struct WaveformPresentedFrameSnapshot: Equatable, Sendable {
    var sampleReason = "initial"
    var sampleSource = "unknown"
    var presentationPhase = "unknown"
    var pixelSurface = WaveformPresentedPixelSurface.none
    var surfaceReason = "initial"
    var gestureSequence: UInt64 = 0
    var isGestureActive = false
    var isPinchActive = false

    var ownerRole = "unknown"
    var ownerID = "unknown"
    var trackerOwnerRole = "unknown"
    var trackerOwnerID = "unknown"
    var refillDirection = "unknown"
    var route = "unknown"
    var projectFrame = -1
    var presentationGeneration: UInt64 = 0
    var totalFrames = 1
    var viewportWidth: CGFloat = .nan

    var pageContentWidth: CGFloat = .nan
    var pagePointsPerFrame: CGFloat = .nan
    var pageOriginX: CGFloat = .nan
    var pageWidth: CGFloat = .nan
    var pageRasterGeneration: UInt64 = 0
    var liveContentWidth: CGFloat = .nan
    var livePointsPerFrame: CGFloat = .nan
    var liveOriginX: CGFloat = .nan
    var liveContentOffsetX: CGFloat = .nan
    var liveGeometryGeneration: UInt64 = 0

    var resolvedScaleX: CGFloat = 1
    var resolvedTranslationX: CGFloat = 0
    var effectiveContentTranslationX: CGFloat = 0
    var anchorPointX: CGFloat = 0.5
    var anchorPointY: CGFloat = 0.5
    var layerPositionX: CGFloat = .nan
    var layerBoundsOriginX: CGFloat = .nan
    var layerBoundsWidth: CGFloat = .nan
    var pinchScaleX: CGFloat = 1
    var staleTransformScaleX: CGFloat = 1
    var staleTransformTranslationX: CGFloat = 0
    var usesStaleTransform = false

    var visibleFrameSpan = WaveformPresentedFrameSpan.unavailable
    var presentedFrameSpan = WaveformPresentedFrameSpan.unavailable
    var rasterFrameSpan = WaveformPresentedFrameSpan.unavailable
    var pageViewportCoverageRatio: Double = 0

    var contentTrackerOwnerID = "unknown"
    var contentRefillDirection = "unknown"
    var contentLiveRefillDirection = "unknown"
    var contentPageContentWidth: CGFloat = .nan
    var contentPagePointsPerFrame: CGFloat = .nan
    var contentPageOriginX: CGFloat = .nan
    var contentPageWidth: CGFloat = .nan
    var contentPageRasterGeneration: UInt64 = 0
    var contentLiveContentWidth: CGFloat = .nan
    var contentLivePointsPerFrame: CGFloat = .nan
    var contentLiveOriginX: CGFloat = .nan
    var contentLiveWidth: CGFloat = .nan
    var contentLiveRasterGeneration: UInt64 = 0

    var hostTrackerOwnerID = "unknown"
    var hostRefillDirection = "unknown"
    var hostPageOriginX: CGFloat = .nan
    var hostPageWidth: CGFloat = .nan
    var hostPageRasterGeneration: UInt64 = 0
    var trackerComparisonAvailable = false
    var trackerDirectionMatches = false
    var trackerOriginDeltaX: CGFloat = .nan
    var trackerWidthDeltaX: CGFloat = .nan

    var metalDrawPlanLevelIndex = -1
    var metalDrawPlanFirstPeakIndex = -1
    var metalDrawPlanPeakCount = 0
    var metalDrawPlanDecimation = 0
    var metalDrawableWidth = 0
    var metalDrawableHeight = 0
    var metalVisibleAtSubmission = false
    var metalLogicalContentOffsetX: CGFloat = .nan
    var metalPresentationCorrectionX: CGFloat = 0
}

nonisolated enum WaveformPresentedFrameTelemetryPolicy {
    static let eventName = "waveform_presented_frame"
    /// Five points per second plots sustained drift while staying far below the
    /// 120 Hz presentation cadence. Discrete surface/page/tracker changes emit
    /// immediately and do not wait for this cadence.
    static let interactionSampleInterval: TimeInterval = 0.2
    /// One gesture gets its own bounded budget, reset on the exact begin edge.
    /// At the normal cadence this covers 48 seconds plus discrete changes.
    static let gestureRecordCap = 240
    /// A separate process cap prevents unbounded logs without allowing one
    /// early reproduction to blind every later gesture in the same session.
    static let sessionRecordCap = 2_400

    struct StateIdentity: Equatable, Sendable {
        let pixelSurface: WaveformPresentedPixelSurface
        let surfaceReason: String
        let isGestureActive: Bool
        let isPinchActive: Bool
        let retainedPageRasterGeneration: UInt64
        let liveGeometryGeneration: UInt64
        let contentPageRasterGeneration: UInt64
        let contentLiveRasterGeneration: UInt64
        let contentTrackerOwnerID: String
        let contentRefillDirection: String
        let hostTrackerOwnerID: String
        let hostRefillDirection: String
        let route: String
        let usesStaleTransform: Bool
        let metalDrawPlanLevelIndex: Int
        let metalDrawPlanDecimation: Int
    }

    static func stateIdentity(
        _ snapshot: WaveformPresentedFrameSnapshot
    ) -> StateIdentity {
        let isMetal = snapshot.pixelSurface == .metalScene
        return StateIdentity(
            pixelSurface: snapshot.pixelSurface,
            surfaceReason: snapshot.surfaceReason,
            isGestureActive: snapshot.isGestureActive,
            isPinchActive: snapshot.isPinchActive,
            // A Metal generation advances for every drawable and is therefore
            // cadence data, not a discrete state transition.
            retainedPageRasterGeneration:
                isMetal ? 0 : snapshot.pageRasterGeneration,
            liveGeometryGeneration:
                isMetal ? 0 : snapshot.liveGeometryGeneration,
            contentPageRasterGeneration:
                snapshot.contentPageRasterGeneration,
            contentLiveRasterGeneration:
                snapshot.contentLiveRasterGeneration,
            contentTrackerOwnerID: snapshot.contentTrackerOwnerID,
            contentRefillDirection: snapshot.contentRefillDirection,
            hostTrackerOwnerID: snapshot.hostTrackerOwnerID,
            hostRefillDirection: snapshot.hostRefillDirection,
            route: snapshot.route,
            usesStaleTransform: snapshot.usesStaleTransform,
            metalDrawPlanLevelIndex: snapshot.metalDrawPlanLevelIndex,
            metalDrawPlanDecimation: snapshot.metalDrawPlanDecimation
        )
    }

    static func shouldEmit(
        previousIdentity: StateIdentity?,
        candidate: WaveformPresentedFrameSnapshot,
        now: TimeInterval,
        lastEmittedAt: TimeInterval,
        allowsCadence: Bool = true
    ) -> Bool {
        let identity = stateIdentity(candidate)
        guard let previousIdentity else { return true }
        if previousIdentity != identity { return true }
        guard allowsCadence else { return false }
        guard candidate.isGestureActive else { return false }
        guard now.isFinite, lastEmittedAt.isFinite else { return true }
        return now - lastEmittedAt >= interactionSampleInterval
    }

    static func pointsPerFrame(
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> CGFloat {
        TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        ).pointsPerFrame
    }

    static func visibleOriginX(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        guard contentOffsetX.isFinite,
              contentWidth.isFinite, contentWidth > 0,
              viewportWidth.isFinite, viewportWidth > 0 else {
            return 0
        }
        return min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
    }

    static func visibleFrameSpan(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        totalFrames: Int
    ) -> WaveformPresentedFrameSpan {
        guard contentOffsetX.isFinite,
              contentWidth.isFinite, contentWidth > 0,
              viewportWidth.isFinite, viewportWidth > 0,
              totalFrames > 0 else {
            return .unavailable
        }
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        // Intersect the physical viewport with the timeline's actual screen
        // interval. At frame zero the playhead is centered and the left half
        // of the viewport is intentionally outside the project; at the final
        // frame the same is true on the right. Adding a full viewport width to
        // a clamped origin falsely labeled those out-of-domain halves as
        // visible waveform frames.
        let firstContentX = max(0, -contentOffsetX)
        let lastContentX = min(
            contentWidth,
            viewportWidth - contentOffsetX
        )
        guard lastContentX >= firstContentX else { return .unavailable }
        return WaveformPresentedFrameSpan(
            start: transform.contentFrame(
                atContentX: firstContentX,
                rounding: .down
            ),
            end: transform.contentFrame(
                atContentX: lastContentX,
                rounding: .up
            )
        )
    }

    /// Frames that the transformed retained host actually places inside the
    /// viewport. `effectiveContentTranslationX` is the post-anchor screen
    /// translation, so this inverse includes `.offset(-originX)`, page clip,
    /// stale scale and the final layer transform without re-deriving any of
    /// them from policy inputs.
    static func presentedFrameSpan(
        pageContentWidth: CGFloat,
        pageOriginX: CGFloat,
        pageWidth: CGFloat,
        totalFrames: Int,
        viewportWidth: CGFloat,
        resolvedScaleX: CGFloat,
        effectiveContentTranslationX: CGFloat
    ) -> WaveformPresentedFrameSpan {
        guard pageContentWidth.isFinite, pageContentWidth > 0,
              pageOriginX.isFinite,
              pageWidth.isFinite, pageWidth > 0,
              totalFrames > 0,
              viewportWidth.isFinite, viewportWidth > 0,
              resolvedScaleX.isFinite, resolvedScaleX > 0,
              effectiveContentTranslationX.isFinite else {
            return .unavailable
        }
        let firstLocalX = (0 - effectiveContentTranslationX) / resolvedScaleX
        let lastLocalX =
            (viewportWidth - effectiveContentTranslationX) / resolvedScaleX
        let visibleLocalStart = max(0, min(firstLocalX, lastLocalX))
        let visibleLocalEnd = min(
            pageWidth,
            max(firstLocalX, lastLocalX)
        )
        guard visibleLocalEnd >= visibleLocalStart else {
            return .unavailable
        }
        let transform = TimelineFrameXTransform(
            contentWidth: pageContentWidth,
            totalFrames: totalFrames
        )
        return WaveformPresentedFrameSpan(
            start: transform.contentFrame(
                atContentX: pageOriginX + visibleLocalStart,
                rounding: .down
            ),
            end: transform.contentFrame(
                atContentX: pageOriginX + visibleLocalEnd,
                rounding: .up
            )
        )
    }

    static func rasterFrameSpan(
        contentPage: WaveformContentPagePresentationTrace
    ) -> WaveformPresentedFrameSpan {
        guard contentPage.isValid else { return .unavailable }
        let transform = TimelineFrameXTransform(
            contentWidth: contentPage.contentWidth,
            totalFrames: contentPage.totalFrames
        )
        return WaveformPresentedFrameSpan(
            start: transform.contentFrame(
                atContentX: contentPage.originX,
                rounding: .down
            ),
            end: transform.contentFrame(
                atContentX: contentPage.originX + contentPage.width,
                rounding: .up
            )
        )
    }

    static func pageViewportCoverageRatio(
        pageWidth: CGFloat,
        viewportWidth: CGFloat,
        resolvedScaleX: CGFloat,
        effectiveContentTranslationX: CGFloat,
        liveContentOffsetX: CGFloat,
        liveContentWidth: CGFloat
    ) -> Double {
        guard pageWidth.isFinite, pageWidth > 0,
              viewportWidth.isFinite, viewportWidth > 0,
              resolvedScaleX.isFinite, resolvedScaleX > 0,
              effectiveContentTranslationX.isFinite,
              liveContentOffsetX.isFinite,
              liveContentWidth.isFinite, liveContentWidth > 0 else {
            return 0
        }
        // At frame zero (and at the project end) the fixed-center playhead
        // deliberately leaves part of the physical viewport outside the
        // timeline domain. That area has no waveform pixels to cover. Measure
        // the presented page against only the canonical content interval that
        // should be visible on screen, otherwise a perfectly covered start or
        // end frame is falsely reported as 50% blank.
        let requiredStart = max(0, liveContentOffsetX)
        let requiredEnd = min(
            viewportWidth,
            liveContentOffsetX + liveContentWidth
        )
        let requiredWidth = max(0, requiredEnd - requiredStart)
        guard requiredWidth > 0 else { return 1 }
        let firstScreenX = effectiveContentTranslationX
        let lastScreenX = effectiveContentTranslationX
            + resolvedScaleX * pageWidth
        let screenStart = min(firstScreenX, lastScreenX)
        let screenEnd = max(firstScreenX, lastScreenX)
        let covered = max(
            0,
            min(requiredEnd, screenEnd) - max(requiredStart, screenStart)
        )
        return Double(min(1, covered / requiredWidth))
    }

    static func fields(
        _ snapshot: WaveformPresentedFrameSnapshot
    ) -> [String: AutomationLogValue] {
        func number(_ value: CGFloat) -> AutomationLogValue {
            .double(value.isFinite ? Double(value) : -1)
        }
        func generation(_ value: UInt64) -> AutomationLogValue {
            .int(Int(clamping: value))
        }
        let visible = snapshot.visibleFrameSpan
        let presented = snapshot.presentedFrameSpan
        let raster = snapshot.rasterFrameSpan
        let startDelta = visible.isAvailable && presented.isAvailable
            ? presented.start - visible.start
            : -1
        let endDelta = visible.isAvailable && presented.isAvailable
            ? presented.end - visible.end
            : -1
        return [
            "sample_reason": .string(snapshot.sampleReason),
            "sample_source": .string(snapshot.sampleSource),
            "presentation_phase": .string(snapshot.presentationPhase),
            "pixel_surface": .string(snapshot.pixelSurface.rawValue),
            "surface_reason": .string(snapshot.surfaceReason),
            "gesture_sequence": generation(snapshot.gestureSequence),
            "gesture_active": .bool(snapshot.isGestureActive),
            "pinch_active": .bool(snapshot.isPinchActive),
            "owner_role": .string(snapshot.ownerRole),
            "owner_id": .string(snapshot.ownerID),
            "tracker_owner_role": .string(snapshot.trackerOwnerRole),
            "tracker_owner_id": .string(snapshot.trackerOwnerID),
            "refill_direction": .string(snapshot.refillDirection),
            "route": .string(snapshot.route),
            "project_frame": .int(snapshot.projectFrame),
            "presentation_generation": generation(
                snapshot.presentationGeneration
            ),
            "total_frames": .int(snapshot.totalFrames),
            "viewport_width": number(snapshot.viewportWidth),
            "page_content_width": number(snapshot.pageContentWidth),
            "page_points_per_frame": number(snapshot.pagePointsPerFrame),
            "page_origin_x": number(snapshot.pageOriginX),
            "page_width": number(snapshot.pageWidth),
            "page_raster_generation": generation(
                snapshot.pageRasterGeneration
            ),
            "live_content_width": number(snapshot.liveContentWidth),
            "live_points_per_frame": number(snapshot.livePointsPerFrame),
            "live_origin_x": number(snapshot.liveOriginX),
            "live_content_offset_x": number(snapshot.liveContentOffsetX),
            "live_geometry_generation": generation(
                snapshot.liveGeometryGeneration
            ),
            "resolved_scale_x": number(snapshot.resolvedScaleX),
            "resolved_translation_x": number(
                snapshot.resolvedTranslationX
            ),
            "effective_content_translation_x": number(
                snapshot.effectiveContentTranslationX
            ),
            "anchor_point": .string(
                String(
                    format: "%.4f,%.4f",
                    Double(snapshot.anchorPointX),
                    Double(snapshot.anchorPointY)
                )
            ),
            "anchor_point_x": number(snapshot.anchorPointX),
            "anchor_point_y": number(snapshot.anchorPointY),
            "layer_position_x": number(snapshot.layerPositionX),
            "layer_bounds_origin_x": number(snapshot.layerBoundsOriginX),
            "layer_bounds_width": number(snapshot.layerBoundsWidth),
            "pinch_scale_x": number(snapshot.pinchScaleX),
            "stale_transform_scale_x": number(
                snapshot.staleTransformScaleX
            ),
            "stale_transform_translation_x": number(
                snapshot.staleTransformTranslationX
            ),
            "uses_stale_transform": .bool(snapshot.usesStaleTransform),
            "visible_frame_start": .int(visible.start),
            "visible_frame_end": .int(visible.end),
            "presented_frame_start": .int(presented.start),
            "presented_frame_end": .int(presented.end),
            "raster_frame_start": .int(raster.start),
            "raster_frame_end": .int(raster.end),
            "frame_start_delta": .int(startDelta),
            "frame_end_delta": .int(endDelta),
            "page_viewport_coverage_ratio": .double(
                snapshot.pageViewportCoverageRatio
            ),
            "content_tracker_owner_id": .string(
                snapshot.contentTrackerOwnerID
            ),
            "content_refill_direction": .string(
                snapshot.contentRefillDirection
            ),
            "content_live_refill_direction": .string(
                snapshot.contentLiveRefillDirection
            ),
            "content_page_content_width": number(
                snapshot.contentPageContentWidth
            ),
            "content_page_points_per_frame": number(
                snapshot.contentPagePointsPerFrame
            ),
            "content_page_origin_x": number(snapshot.contentPageOriginX),
            "content_page_width": number(snapshot.contentPageWidth),
            "content_page_raster_generation": generation(
                snapshot.contentPageRasterGeneration
            ),
            "content_live_content_width": number(
                snapshot.contentLiveContentWidth
            ),
            "content_live_points_per_frame": number(
                snapshot.contentLivePointsPerFrame
            ),
            "content_live_origin_x": number(snapshot.contentLiveOriginX),
            "content_live_width": number(snapshot.contentLiveWidth),
            "content_live_raster_generation": generation(
                snapshot.contentLiveRasterGeneration
            ),
            "host_tracker_owner_id": .string(
                snapshot.hostTrackerOwnerID
            ),
            "host_refill_direction": .string(
                snapshot.hostRefillDirection
            ),
            "host_page_origin_x": number(snapshot.hostPageOriginX),
            "host_page_width": number(snapshot.hostPageWidth),
            "host_page_raster_generation": generation(
                snapshot.hostPageRasterGeneration
            ),
            "tracker_comparison_available": .bool(
                snapshot.trackerComparisonAvailable
            ),
            "tracker_direction_matches": .bool(
                snapshot.trackerDirectionMatches
            ),
            "tracker_origin_delta_x": number(snapshot.trackerOriginDeltaX),
            "tracker_width_delta_x": number(snapshot.trackerWidthDeltaX),
            "metal_draw_plan_level_index": .int(
                snapshot.metalDrawPlanLevelIndex
            ),
            "metal_draw_plan_first_peak_index": .int(
                snapshot.metalDrawPlanFirstPeakIndex
            ),
            "metal_draw_plan_peak_count": .int(
                snapshot.metalDrawPlanPeakCount
            ),
            "metal_draw_plan_decimation": .int(
                snapshot.metalDrawPlanDecimation
            ),
            "metal_drawable_width": .int(snapshot.metalDrawableWidth),
            "metal_drawable_height": .int(snapshot.metalDrawableHeight),
            "metal_logical_content_offset_x": number(
                snapshot.metalLogicalContentOffsetX
            ),
            "metal_presentation_correction_x": number(
                snapshot.metalPresentationCorrectionX
            ),
            "metal_visible_at_submission": .bool(
                snapshot.metalVisibleAtSubmission
            )
        ]
    }
}

/// Joins the two refill trackers, the retained host's final affine and the
/// device-acknowledged Metal geometry into one bounded event. Updates on the
/// hot path only copy value types under one lock; dictionaries and formatted
/// strings are created only for rows that pass the state/cadence/cap gates.
nonisolated enum WaveformPresentedFrameDiagnosticPolicy {
    static func shouldAssemble(
        allowsDiagnosticEmission: Bool,
        isInteractionActive: Bool
    ) -> Bool {
        allowsDiagnosticEmission && !isInteractionActive
    }
}

nonisolated final class WaveformPresentedFrameTelemetryLedger: @unchecked
    Sendable {
    static let shared = WaveformPresentedFrameTelemetryLedger()

    private let lock = NSLock()
    private var pixelSurface = WaveformPresentedPixelSurface.none
    private var surfaceReason = "initial"
    private var currentContentPage = WaveformContentPagePresentationTrace()
    private var placedContentPage = WaveformContentPagePresentationTrace()
    private var retainedHost = WaveformRetainedHostPresentationTrace()
    private var metalFrame = WaveformMetalPresentationTrace()
    private var metalPresentationPhase = "unknown"
    private var metalVisibleAtSubmission = false
    private var isGestureActive = false
    private var isPinchActive = false
    private var gestureSequence: UInt64 = 0
    private var lastEmittedIdentity:
        WaveformPresentedFrameTelemetryPolicy.StateIdentity?
    private var lastEmittedAt: TimeInterval = 0
    private var emittedCount = 0
    private var currentGestureEmittedCount = 0
    private var lastSnapshot: WaveformPresentedFrameSnapshot?

    init() {}

    var snapshot: WaveformPresentedFrameSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return lastSnapshot
    }

    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return min(
            emittedCount,
            WaveformPresentedFrameTelemetryPolicy.sessionRecordCap
        )
    }

    func recordPixelSurface(
        _ surface: WaveformPresentedPixelSurface,
        reason: String,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        pixelSurface = surface
        surfaceReason = reason
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: "pixel_surface_changed",
            source: "surface_owner",
            phase: "owner_state",
            allowsCadence: false
        )
        lock.unlock()
        emit(pending)
    }

    func recordContentPage(
        _ page: WaveformContentPagePresentationTrace,
        presentationHeld: Bool,
        pinchActive: Bool,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        currentContentPage = page
        if !placedContentPage.isValid || !presentationHeld {
            placedContentPage = page
        }
        updateGestureStateLocked(
            active: presentationHeld,
            pinchActive: pinchActive
        )
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: "content_page_state_changed",
            source: page.ownerRole,
            phase: "retained_content_resolved",
            allowsCadence: false
        )
        lock.unlock()
        emit(pending)
    }

    func recordRetainedHostPresentation(
        _ trace: WaveformRetainedHostPresentationTrace,
        presentationHeld: Bool,
        pinchActive: Bool,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        retainedHost = trace
        updateGestureStateLocked(
            active: presentationHeld,
            pinchActive: pinchActive
        )
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: "retained_host_presented",
            source: trace.ownerRole,
            phase: "calayer_transform_applied",
            allowsCadence: pixelSurface != .metalScene
        )
        lock.unlock()
        emit(pending)
    }

    func recordMetalPresented(
        _ trace: WaveformMetalPresentationTrace,
        presentationPhase: String,
        visibleAtSubmission: Bool,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        metalFrame = trace
        metalPresentationPhase = presentationPhase
        metalVisibleAtSubmission = visibleAtSubmission
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: "metal_frame_presented",
            source: trace.ownerRole,
            phase: presentationPhase,
            allowsCadence: pixelSurface == .metalScene
        )
        lock.unlock()
        emit(pending)
    }

    func recordGestureState(
        active: Bool,
        pinchActive: Bool,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        let wasActive = isGestureActive
        updateGestureStateLocked(active: active, pinchActive: pinchActive)
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let trigger: String
        if active && !wasActive {
            trigger = "gesture_begin"
        } else if !active && wasActive {
            trigger = "gesture_end"
        } else {
            trigger = "gesture_cadence"
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: trigger,
            source: pinchActive ? "pinch_coordinator" : "interaction_gate",
            phase: "gesture_state",
            allowsCadence: false
        )
        lock.unlock()
        emit(pending)
    }

    private func updateGestureStateLocked(
        active: Bool,
        pinchActive: Bool
    ) {
        if active && !isGestureActive {
            gestureSequence &+= 1
            currentGestureEmittedCount = 0
            lastEmittedIdentity = nil
            lastEmittedAt = 0
        }
        isGestureActive = active
        isPinchActive = pinchActive
    }

    private func preparedEmissionLocked(
        now: TimeInterval,
        trigger: String,
        source: String,
        phase: String,
        allowsCadence: Bool
    ) -> WaveformPresentedFrameSnapshot? {
        // The cap bounds hot-path work as well as file size. Once exhausted,
        // skip the geometry join and identity construction entirely; otherwise
        // a long editing session would keep paying for a log that can no longer
        // emit.
        guard emittedCount
                < WaveformPresentedFrameTelemetryPolicy.sessionRecordCap else {
            return nil
        }
        if isGestureActive,
           currentGestureEmittedCount
                >= WaveformPresentedFrameTelemetryPolicy.gestureRecordCap {
            return nil
        }
        guard var candidate = composedSnapshotLocked(
            source: source,
            phase: phase
        ) else {
            return nil
        }
        let identity = WaveformPresentedFrameTelemetryPolicy.stateIdentity(
            candidate
        )
        guard WaveformPresentedFrameTelemetryPolicy.shouldEmit(
            previousIdentity: lastEmittedIdentity,
            candidate: candidate,
            now: now,
            lastEmittedAt: lastEmittedAt,
            allowsCadence: allowsCadence
        ) else {
            return nil
        }
        candidate.sampleReason = lastEmittedIdentity == identity
            ? "cadence"
            : trigger
        lastEmittedIdentity = identity
        lastEmittedAt = now
        lastSnapshot = candidate
        emittedCount += 1
        if isGestureActive {
            currentGestureEmittedCount += 1
        }
        return candidate
    }

    private func composedSnapshotLocked(
        source: String,
        phase: String
    ) -> WaveformPresentedFrameSnapshot? {
        var result = WaveformPresentedFrameSnapshot()
        result.sampleSource = source
        result.presentationPhase = phase
        result.pixelSurface = pixelSurface
        result.surfaceReason = surfaceReason
        result.gestureSequence = gestureSequence
        result.isGestureActive = isGestureActive
        result.isPinchActive = isPinchActive

        switch pixelSurface {
        case .metalScene:
            guard metalFrame.isValid else { return nil }
            let presentedOriginX = WaveformPresentedFrameTelemetryPolicy.visibleOriginX(
                contentOffsetX: metalFrame.contentOffsetX,
                contentWidth: metalFrame.contentWidth,
                viewportWidth: metalFrame.viewportWidth
            )
            let logicalOriginX = WaveformPresentedFrameTelemetryPolicy.visibleOriginX(
                contentOffsetX: metalFrame.logicalContentOffsetX,
                contentWidth: metalFrame.contentWidth,
                viewportWidth: metalFrame.viewportWidth
            )
            result.ownerRole = metalFrame.ownerRole
            result.ownerID = metalFrame.ownerID
            result.trackerOwnerRole = "metal_shader_uniforms"
            result.trackerOwnerID = metalFrame.ownerID
            result.refillDirection = "not_applicable"
            result.route = "metal_shader_uniforms"
            result.projectFrame = metalFrame.projectFrame
            result.presentationGeneration =
                metalFrame.presentationGeneration
            result.totalFrames = metalFrame.totalFrames
            result.viewportWidth = metalFrame.viewportWidth
            result.pageContentWidth = metalFrame.contentWidth
            result.pagePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: metalFrame.contentWidth,
                    totalFrames: metalFrame.totalFrames
                )
            result.pageOriginX = presentedOriginX
            result.pageWidth = metalFrame.viewportWidth
            result.pageRasterGeneration =
                metalFrame.presentationGeneration
            result.liveContentWidth = metalFrame.contentWidth
            result.livePointsPerFrame = result.pagePointsPerFrame
            result.liveOriginX = logicalOriginX
            result.liveContentOffsetX = metalFrame.logicalContentOffsetX
            result.liveGeometryGeneration =
                metalFrame.presentationGeneration
            result.resolvedScaleX = 1
            result.resolvedTranslationX = 0
            result.effectiveContentTranslationX = 0
            result.anchorPointX = metalFrame.anchorPointX
            result.anchorPointY = metalFrame.anchorPointY
            result.visibleFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.visibleFrameSpan(
                    contentOffsetX: metalFrame.logicalContentOffsetX,
                    contentWidth: metalFrame.contentWidth,
                    viewportWidth: metalFrame.viewportWidth,
                    totalFrames: metalFrame.totalFrames
                )
            result.presentedFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.visibleFrameSpan(
                    contentOffsetX: metalFrame.contentOffsetX,
                    contentWidth: metalFrame.contentWidth,
                    viewportWidth: metalFrame.viewportWidth,
                    totalFrames: metalFrame.totalFrames
                )
            result.pageViewportCoverageRatio = 1
            result.metalDrawPlanLevelIndex =
                metalFrame.drawPlanLevelIndex
            result.metalDrawPlanFirstPeakIndex =
                metalFrame.drawPlanFirstPeakIndex
            result.metalDrawPlanPeakCount = metalFrame.drawPlanPeakCount
            result.metalDrawPlanDecimation = metalFrame.drawPlanDecimation
            result.metalDrawableWidth = metalFrame.drawableWidth
            result.metalDrawableHeight = metalFrame.drawableHeight
            result.metalLogicalContentOffsetX =
                metalFrame.logicalContentOffsetX
            result.metalPresentationCorrectionX =
                metalFrame.logicalContentOffsetX.isFinite
                    ? metalFrame.contentOffsetX
                        - metalFrame.logicalContentOffsetX
                    : 0
            result.metalVisibleAtSubmission = metalVisibleAtSubmission
            result.presentationPhase = metalPresentationPhase
        case .retainedSwiftUIPage, .legacyCanvas, .none:
            guard retainedHost.isValid else { return nil }
            result.ownerRole = retainedHost.ownerRole
            result.ownerID = retainedHost.ownerID
            result.trackerOwnerRole = retainedHost.trackerOwnerRole
            result.trackerOwnerID = retainedHost.trackerOwnerID
            result.refillDirection = retainedHost.refillDirection
            result.route = retainedHost.route
            result.projectFrame = retainedHost.projectFrame
            result.presentationGeneration =
                retainedHost.presentationGeneration
            result.totalFrames = retainedHost.totalFrames
            result.viewportWidth = retainedHost.viewportWidth
            result.pageContentWidth = retainedHost.pageContentWidth
            result.pagePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: retainedHost.pageContentWidth,
                    totalFrames: retainedHost.totalFrames
                )
            result.pageOriginX = retainedHost.pageOriginX
            result.pageWidth = retainedHost.pageWidth
            result.pageRasterGeneration =
                retainedHost.pageRasterGeneration
            result.liveContentWidth = retainedHost.liveContentWidth
            result.livePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: retainedHost.liveContentWidth,
                    totalFrames: retainedHost.totalFrames
                )
            result.liveOriginX =
                WaveformPresentedFrameTelemetryPolicy.visibleOriginX(
                    contentOffsetX: retainedHost.liveContentOffsetX,
                    contentWidth: retainedHost.liveContentWidth,
                    viewportWidth: retainedHost.viewportWidth
                )
            result.liveContentOffsetX = retainedHost.liveContentOffsetX
            result.liveGeometryGeneration =
                retainedHost.liveGeometryGeneration
            result.resolvedScaleX = retainedHost.resolvedScaleX
            result.resolvedTranslationX =
                retainedHost.resolvedTranslationX
            result.effectiveContentTranslationX =
                retainedHost.effectiveContentTranslationX
            result.anchorPointX = retainedHost.anchorPointX
            result.anchorPointY = retainedHost.anchorPointY
            result.layerPositionX = retainedHost.layerPositionX
            result.layerBoundsOriginX = retainedHost.layerBoundsOriginX
            result.layerBoundsWidth = retainedHost.layerBoundsWidth
            result.pinchScaleX = retainedHost.pinchScaleX
            result.staleTransformScaleX =
                retainedHost.staleTransformScaleX
            result.staleTransformTranslationX =
                retainedHost.staleTransformTranslationX
            result.usesStaleTransform = retainedHost.usesStaleTransform
            result.visibleFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.visibleFrameSpan(
                    contentOffsetX: retainedHost.liveContentOffsetX,
                    contentWidth: retainedHost.liveContentWidth,
                    viewportWidth: retainedHost.viewportWidth,
                    totalFrames: retainedHost.totalFrames
                )
            result.presentedFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.presentedFrameSpan(
                    pageContentWidth: retainedHost.pageContentWidth,
                    pageOriginX: retainedHost.pageOriginX,
                    pageWidth: retainedHost.pageWidth,
                    totalFrames: retainedHost.totalFrames,
                    viewportWidth: retainedHost.viewportWidth,
                    resolvedScaleX: retainedHost.resolvedScaleX,
                    effectiveContentTranslationX:
                        retainedHost.effectiveContentTranslationX
                )
            result.pageViewportCoverageRatio =
                WaveformPresentedFrameTelemetryPolicy
                    .pageViewportCoverageRatio(
                        pageWidth: retainedHost.pageWidth,
                        viewportWidth: retainedHost.viewportWidth,
                        resolvedScaleX: retainedHost.resolvedScaleX,
                        effectiveContentTranslationX:
                            retainedHost.effectiveContentTranslationX,
                        liveContentOffsetX:
                            retainedHost.liveContentOffsetX,
                        liveContentWidth:
                            retainedHost.liveContentWidth
                    )
        }

        let placed = placedContentPage
        let current = currentContentPage
        if placed.isValid {
            result.contentTrackerOwnerID = placed.ownerID
            result.contentRefillDirection = placed.refillDirection
            result.contentPageContentWidth = placed.contentWidth
            result.contentPagePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: placed.contentWidth,
                    totalFrames: placed.totalFrames
                )
            result.contentPageOriginX = placed.originX
            result.contentPageWidth = placed.width
            result.contentPageRasterGeneration = placed.rasterGeneration
            result.rasterFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.rasterFrameSpan(
                    contentPage: placed
                )
        }
        if current.isValid {
            if !placed.isValid {
                result.contentTrackerOwnerID = current.ownerID
                result.contentRefillDirection = current.refillDirection
            }
            result.contentLiveRefillDirection = current.refillDirection
            result.contentLiveContentWidth = current.contentWidth
            result.contentLivePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: current.contentWidth,
                    totalFrames: current.totalFrames
                )
            result.contentLiveOriginX = current.originX
            result.contentLiveWidth = current.width
            result.contentLiveRasterGeneration = current.rasterGeneration
        }
        if retainedHost.isValid {
            result.hostTrackerOwnerID = retainedHost.trackerOwnerID
            result.hostRefillDirection = retainedHost.refillDirection
            result.hostPageOriginX = retainedHost.pageOriginX
            result.hostPageWidth = retainedHost.pageWidth
            result.hostPageRasterGeneration =
                retainedHost.pageRasterGeneration
        }
        // Compare the two owners that actually place the pixels on screen.
        // `current` may already describe the next asynchronously prepared
        // window while present-until-replaced deliberately keeps `placed`
        // visible. Comparing that plan to the old host reports a large false
        // drift even though the displayed page and host are identical.
        result.trackerComparisonAvailable = placed.isValid
            && retainedHost.isValid
        if result.trackerComparisonAvailable {
            result.trackerDirectionMatches = placed.refillDirection
                == retainedHost.refillDirection
            result.trackerOriginDeltaX = placed.originX
                - retainedHost.pageOriginX
            result.trackerWidthDeltaX = placed.width
                - retainedHost.pageWidth
        }
        if !result.rasterFrameSpan.isAvailable,
           result.pixelSurface == .metalScene {
            result.rasterFrameSpan = result.visibleFrameSpan
        }
        return result
    }

    private func emit(_ snapshot: WaveformPresentedFrameSnapshot?) {
        guard let snapshot else { return }
        AutomationLogger.shared.log(
            WaveformPresentedFrameTelemetryPolicy.eventName,
            fields: WaveformPresentedFrameTelemetryPolicy.fields(snapshot)
        )
    }
}

/// One joint record of the waveform lane's live state.
///
/// Owner request (2026-08-04, "웨이브폼의 상태를 로그로 확인하게 추가"): a single
/// drag session's device log must answer three questions without a recording.
///
/// 1. Did the waveform ever show nothing? -> `renderer == .none`, or
///    `uncoveredViewportRatio > 0` (the retained page does not cover the
///    visible viewport).
/// 2. Did the placement move without the raster that belongs to it? ->
///    `placedStale`.
/// 3. Which way was the refill biased when it happened? -> `refillDirection`
///    with `residentViewportCount`.
///
/// Deliberately one record: reading the renderer, the page and the direction
/// from three separate rows cannot be joined, because all three move between
/// reads. Value type, no allocation on the sampling path — only the emit path
/// (change-gated and capped) builds a field dictionary.
nonisolated struct WaveformSurfaceStateSnapshot: Equatable, Sendable {
    var renderer: WaveformSurfaceRenderer = .none
    /// Why the state last changed: a hand-off cause, or a
    /// `TimelineWaveformGPUSceneRenderExitReason.logName` on an exit.
    var reason = "initial"
    var windowOriginX: CGFloat = .nan
    var windowWidth: CGFloat = .nan
    var residentViewportCount: CGFloat = .nan
    var refillDirection = "unknown"
    /// Generation and canonical frame interval of the immutable packet shared
    /// by the ruler, waveform, subtitle raster and subtitle materialization.
    var retainedPageGeneration: UInt64 = 0
    var retainedFrameLower = -1
    var retainedFrameUpper = -1
    /// Generation of the retained waveform page this lane most recently BUILT.
    /// Every distinct page is a full Canvas re-raster: `DetailedWaveformView`
    /// keys its Canvas on the window's own render signature.
    var rasterGeneration: UInt64 = 0
    /// Candidate raster generation last acknowledged by the retained host
    /// after it accepted and installed the matching immutable page packet.
    var placedGeneration: UInt64 = 0
    /// Immutable packet identity the retained host actually installed. These
    /// fields deliberately stay on the prior packet while an active pinch
    /// rejects a candidate update; drag refills and pressure contractions
    /// advance them because those updates are allowed to install.
    var hasInstalledRetainedPage = false
    var installedRetainedPageGeneration: UInt64 = 0
    var installedRetainedFrameLower = -1
    var installedRetainedFrameUpper = -1
    var projectFrame = -1
    var contentOffsetX: CGFloat = .nan
    var viewportWidth: CGFloat = .nan
    var contentWidth: CGFloat = .nan
    /// Fraction of the visible viewport the retained page does not cover.
    /// `0` when the page fully contains the viewport.
    var uncoveredViewportRatio: Double = 0
    var isInteractionActive = false

    /// The atomicity violation: a page was re-placed while the visible raster
    /// could not follow it.
    var placedStale: Bool {
        guard rasterGeneration > 0 else { return false }
        return placedGeneration != rasterGeneration
            || !hasInstalledRetainedPage
            || installedRetainedPageGeneration != retainedPageGeneration
            || installedRetainedFrameLower != retainedFrameLower
            || installedRetainedFrameUpper != retainedFrameUpper
    }

    /// Everything that must force a record regardless of the sampling rate.
    /// The window origin is NOT in here: it moves continuously with the scroll,
    /// so it is reported as a value and sampled, never used as a trigger.
    var emitIdentity: String {
        [
            renderer.rawValue,
            reason,
            refillDirection,
            String(retainedPageGeneration),
            String(retainedFrameLower),
            String(retainedFrameUpper),
            String(rasterGeneration),
            String(placedGeneration),
            hasInstalledRetainedPage ? "installed" : "not_installed",
            String(installedRetainedPageGeneration),
            String(installedRetainedFrameLower),
            String(installedRetainedFrameUpper),
            uncoveredViewportRatio > 0 ? "uncovered" : "covered",
            residentViewportCount.isFinite
                ? String(format: "%.0f", Double(residentViewportCount))
                : "nan"
        ].joined(separator: "|")
    }
}

nonisolated enum WaveformSurfaceStatePolicy {
    /// Hard per-process cap. The record is change-gated and sampled, and this
    /// guarantees that a regression in either gate still cannot turn an input
    /// stream into per-frame logging.
    static let sessionRecordCap = 400
    /// While a gesture is active the state is sampled at most this often, so a
    /// 120 Hz drag contributes about one row per second.
    static let interactionSampleInterval: TimeInterval = 1

    static let eventName = "waveform_surface_state"

    static func directionName(
        _ direction: SubtitleSegmentMaterializationDirection?
    ) -> String {
        switch direction {
        case .towardLaterFrames: "later"
        case .towardEarlierFrames: "earlier"
        case .stationary: "stationary"
        case nil: "unknown"
        }
    }

    /// Fraction of the visible viewport that the retained page does not cover.
    ///
    /// Pure geometry, in the same content-space terms both window owners use.
    /// `0` means the visible viewport is fully inside the page; `1` means the
    /// page has left the viewport entirely, which is a blank lane.
    static func uncoveredViewportRatio(
        windowOriginX: CGFloat,
        windowWidth: CGFloat,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) -> Double {
        WaveformRetainedPagePlan.uncoveredViewportRatio(
            window: WaveformRetainedPageWindow(
                originX: windowOriginX,
                width: windowWidth
            ),
            contentOffsetX: contentOffsetX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth
        )
    }

    /// Emit on any observable state change, otherwise at most once per
    /// `interactionSampleInterval` while a gesture is in flight, and never on a
    /// repeated idle sample.
    static func shouldEmit(
        previous: WaveformSurfaceStateSnapshot?,
        candidate: WaveformSurfaceStateSnapshot,
        now: TimeInterval,
        lastEmittedAt: TimeInterval
    ) -> Bool {
        guard let previous else { return true }
        if previous.emitIdentity != candidate.emitIdentity { return true }
        guard candidate.isInteractionActive else { return false }
        guard now.isFinite, lastEmittedAt.isFinite else { return true }
        return now - lastEmittedAt >= interactionSampleInterval
    }

    static func fields(
        _ snapshot: WaveformSurfaceStateSnapshot
    ) -> [String: AutomationLogValue] {
        func number(_ value: CGFloat) -> AutomationLogValue {
            .double(value.isFinite ? Double(value) : -1)
        }
        return [
            "renderer": .string(snapshot.renderer.rawValue),
            "reason": .string(snapshot.reason),
            "window_origin_x": number(snapshot.windowOriginX),
            "window_width": number(snapshot.windowWidth),
            "resident_viewport_count": number(snapshot.residentViewportCount),
            "refill_direction": .string(snapshot.refillDirection),
            "retained_page_generation": .int(
                Int(clamping: snapshot.retainedPageGeneration)
            ),
            "retained_frame_lower": .int(snapshot.retainedFrameLower),
            "retained_frame_upper": .int(snapshot.retainedFrameUpper),
            "raster_generation": .int(Int(clamping: snapshot.rasterGeneration)),
            "placed_generation": .int(Int(clamping: snapshot.placedGeneration)),
            "placed_stale": .bool(snapshot.placedStale),
            "installed_retained_page_valid": .bool(
                snapshot.hasInstalledRetainedPage
            ),
            "installed_retained_page_generation": .int(
                Int(clamping: snapshot.installedRetainedPageGeneration)
            ),
            "installed_retained_frame_lower": .int(
                snapshot.installedRetainedFrameLower
            ),
            "installed_retained_frame_upper": .int(
                snapshot.installedRetainedFrameUpper
            ),
            "uncovered_viewport_ratio": .double(snapshot.uncoveredViewportRatio),
            "interaction_active": .bool(snapshot.isInteractionActive),
            "project_frame": .int(snapshot.projectFrame),
            "content_offset_x": number(snapshot.contentOffsetX),
            "viewport_width": number(snapshot.viewportWidth),
            "content_width": number(snapshot.contentWidth)
        ]
    }
}

/// Bounded, change-gated joint emitter for `waveform_surface_state`.
///
/// Two owners write into it — the Metal scene (renderer/hand-off reason) and
/// the retained lane that resolves the page (window, direction, capacity,
/// coverage) — so one row carries a state both of them agree on at one instant.
///
/// `nonisolated` with one uncontended lock, exactly like
/// `TimelineStaticSurfaceRebuildKeyTracker`: the retained lane writes from a
/// SwiftUI body and the scene writes from its main-actor presentation path.
nonisolated final class WaveformSurfaceStateLedger: @unchecked Sendable {
    private struct InstalledRetainedPagePacket: Equatable {
        let generation: UInt64
        let frameLower: Int
        let frameUpper: Int
    }

    static let shared = WaveformSurfaceStateLedger(
        presentationLedger: .shared
    )

    private let lock = NSLock()
    private let presentationLedger: WaveformPresentedFrameTelemetryLedger?
    private var current = WaveformSurfaceStateSnapshot()
    private var lastEmitted: WaveformSurfaceStateSnapshot?
    private var lastEmittedAt: TimeInterval = 0
    private var emittedCount = 0
    private var lastPageOriginX: CGFloat = .nan
    private var lastPageWidth: CGFloat = .nan
    private var lastRetainedPageGeneration: UInt64 = 0
    private var lastRetainedFrameLower = -1
    private var lastRetainedFrameUpper = -1
    /// Every mounted waveform host owns its last accepted immutable packet.
    /// The public snapshot remains the most recently sampled scene, while this
    /// map prevents another Scene's candidate/ack pair from erasing the fact
    /// that an older packet is still installed in its original live host.
    private var installedRetainedPagesByHostID:
        [String: InstalledRetainedPagePacket] = [:]

    init(
        presentationLedger: WaveformPresentedFrameTelemetryLedger? = nil
    ) {
        self.presentationLedger = presentationLedger
    }

    var snapshot: WaveformSurfaceStateSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    /// Rows actually written to the log, i.e. after the change gate, the
    /// sampling gate and the per-session cap.
    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return min(emittedCount, WaveformSurfaceStatePolicy.sessionRecordCap)
    }

    /// Metal / fallback / none transitions, with the cause.
    func recordRenderer(
        _ renderer: WaveformSurfaceRenderer,
        reason: String,
        projectFrame: Int? = nil,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        lock.lock()
        current.renderer = renderer
        current.reason = reason
        if let projectFrame {
            current.projectFrame = projectFrame
        }
        let pending = preparedEmissionLocked(now: now)
        lock.unlock()
        emit(pending)
        presentationLedger?.recordPixelSurface(
            WaveformPresentedPixelSurface.resolve(
                renderer: renderer,
                rendererReason: reason
            ),
            reason: reason,
            now: now
        )
    }

    /// The retained ruler/waveform page this lane just resolved. This records a
    /// candidate only; the generic retained host separately acknowledges the
    /// exact packet it actually installs.
    func recordRetainedPage(
        originX: CGFloat,
        width: CGFloat,
        residentViewportCount: CGFloat,
        direction: SubtitleSegmentMaterializationDirection?,
        retainedPageGeneration: UInt64 = 0,
        retainedFrameRange: ClosedRange<Int>? = nil,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        isInteractionActive: Bool,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        lock.lock()
        let frameLower = retainedFrameRange?.lowerBound ?? -1
        let frameUpper = retainedFrameRange?.upperBound ?? -1
        let pageChanged =
            lastPageOriginX != originX
            || lastPageWidth != width
            || lastRetainedPageGeneration != retainedPageGeneration
            || lastRetainedFrameLower != frameLower
            || lastRetainedFrameUpper != frameUpper
        lastPageOriginX = originX
        lastPageWidth = width
        lastRetainedPageGeneration = retainedPageGeneration
        lastRetainedFrameLower = frameLower
        lastRetainedFrameUpper = frameUpper
        if pageChanged {
            current.rasterGeneration &+= 1
        }
        current.windowOriginX = originX
        current.windowWidth = width
        current.residentViewportCount = residentViewportCount
        current.refillDirection = WaveformSurfaceStatePolicy
            .directionName(direction)
        current.retainedPageGeneration = retainedPageGeneration
        current.retainedFrameLower = frameLower
        current.retainedFrameUpper = frameUpper
        _ = restoreCurrentCandidateInstallationLocked()
        current.contentOffsetX = contentOffsetX
        current.viewportWidth = viewportWidth
        current.contentWidth = contentWidth
        current.isInteractionActive = isInteractionActive
        current.uncoveredViewportRatio = WaveformSurfaceStatePolicy
            .uncoveredViewportRatio(
                windowOriginX: originX,
                windowWidth: width,
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            )
        if pageChanged {
            current.reason = isInteractionActive
                ? "page_resolved_during_interaction"
                : "page_resolved"
        }
        let pending = preparedEmissionLocked(now: now)
        lock.unlock()
        emit(pending)
    }

    /// Actual retained-host installation acknowledgement. A stale or delayed
    /// host may report an older packet after a newer candidate was resolved;
    /// preserve that installed identity but never mark the candidate placed
    /// unless generation and exact frame interval both match.
    func recordInstalledRetainedPage(
        hostID: String,
        retainedPageGeneration: UInt64,
        retainedFrameRange: ClosedRange<Int>,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        lock.lock()
        let installedPacket = InstalledRetainedPagePacket(
            generation: retainedPageGeneration,
            frameLower: retainedFrameRange.lowerBound,
            frameUpper: retainedFrameRange.upperBound
        )
        installedRetainedPagesByHostID[hostID] = installedPacket
        let previousInstalledGeneration =
            current.installedRetainedPageGeneration
        let previousInstalledFrameLower =
            current.installedRetainedFrameLower
        let previousInstalledFrameUpper =
            current.installedRetainedFrameUpper
        let previouslyInstalled = current.hasInstalledRetainedPage
        let candidateMatches =
            current.retainedPageGeneration == retainedPageGeneration
            && current.retainedFrameLower == retainedFrameRange.lowerBound
            && current.retainedFrameUpper == retainedFrameRange.upperBound
        let installationChanged =
            !previouslyInstalled
            || previousInstalledGeneration != retainedPageGeneration
            || previousInstalledFrameLower != retainedFrameRange.lowerBound
            || previousInstalledFrameUpper != retainedFrameRange.upperBound
        let wasPlacedStale = current.placedStale
        let currentCandidateHasLiveHost =
            restoreCurrentCandidateInstallationLocked()
        if candidateMatches {
            if installationChanged || wasPlacedStale {
                current.reason = "retained_page_installed"
            }
        } else if !currentCandidateHasLiveHost, installationChanged {
            setCurrentInstalledPacketLocked(installedPacket)
            current.reason = "retained_page_install_mismatch"
        }
        let pending = preparedEmissionLocked(now: now)
        lock.unlock()
        emit(pending)
    }

    /// Removes only the packet owned by the dismantled host. If that packet is
    /// the current candidate, no historical installation may keep the row
    /// falsely placed after the UIViewController has left the hierarchy.
    func removeInstalledRetainedPage(
        hostID: String,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        lock.lock()
        guard let removedPacket = installedRetainedPagesByHostID.removeValue(
            forKey: hostID
        ) else {
            lock.unlock()
            return
        }
        if !restoreCurrentCandidateInstallationLocked(),
           current.hasInstalledRetainedPage,
           currentInstalledPacketLocked() == removedPacket,
           !installedRetainedPagesByHostID.values.contains(removedPacket) {
            current.hasInstalledRetainedPage = false
            current.installedRetainedPageGeneration = 0
            current.installedRetainedFrameLower = -1
            current.installedRetainedFrameUpper = -1
            current.reason = "retained_page_host_removed"
        }
        let pending = preparedEmissionLocked(now: now)
        lock.unlock()
        emit(pending)
    }

    private func currentInstalledPacketLocked()
        -> InstalledRetainedPagePacket {
        InstalledRetainedPagePacket(
            generation: current.installedRetainedPageGeneration,
            frameLower: current.installedRetainedFrameLower,
            frameUpper: current.installedRetainedFrameUpper
        )
    }

    private func currentCandidatePacketLocked()
        -> InstalledRetainedPagePacket {
        InstalledRetainedPagePacket(
            generation: current.retainedPageGeneration,
            frameLower: current.retainedFrameLower,
            frameUpper: current.retainedFrameUpper
        )
    }

    private func setCurrentInstalledPacketLocked(
        _ packet: InstalledRetainedPagePacket
    ) {
        current.hasInstalledRetainedPage = true
        current.installedRetainedPageGeneration = packet.generation
        current.installedRetainedFrameLower = packet.frameLower
        current.installedRetainedFrameUpper = packet.frameUpper
    }

    /// A delayed callback from another Scene must not replace the installed
    /// truth for the candidate currently represented by this joint row.
    @discardableResult
    private func restoreCurrentCandidateInstallationLocked() -> Bool {
        let candidatePacket = currentCandidatePacketLocked()
        guard installedRetainedPagesByHostID.values.contains(
            candidatePacket
        ) else {
            return false
        }
        setCurrentInstalledPacketLocked(candidatePacket)
        current.placedGeneration = current.rasterGeneration
        return true
    }

    private func preparedEmissionLocked(
        now: TimeInterval
    ) -> (WaveformSurfaceStateSnapshot, [String: AutomationLogValue])? {
        guard WaveformSurfaceStatePolicy.shouldEmit(
            previous: lastEmitted,
            candidate: current,
            now: now,
            lastEmittedAt: lastEmittedAt
        ) else {
            return nil
        }
        lastEmitted = current
        lastEmittedAt = now
        emittedCount += 1
        guard emittedCount <= WaveformSurfaceStatePolicy.sessionRecordCap else {
            return nil
        }
        return (current, WaveformSurfaceStatePolicy.fields(current))
    }

    private func emit(
        _ pending: (WaveformSurfaceStateSnapshot, [String: AutomationLogValue])?
    ) {
        guard let pending else { return }
        AutomationLogger.shared.log(
            WaveformSurfaceStatePolicy.eventName,
            fields: pending.1
        )
    }
}

/// Production seam invoked only after the retained host accepts a page root.
/// Updates acknowledge after their disabled-actions transaction commits; the
/// initial mount acknowledges after its first accepted configure + settle.
/// The generic host renders several lanes, so only the waveform role may
/// mutate waveform installation diagnostics.
nonisolated enum WaveformRetainedPageInstallationTelemetry {
    static let waveformSurfaceRole = "waveform_panel"

    static func acknowledgeIfWaveformSurface(
        surfaceRole: String,
        hostID: String,
        installationPermitted: Bool,
        configurationAccepted: Bool,
        retainedPageGeneration: UInt64,
        retainedFrameRange: ClosedRange<Int>,
        ledger: WaveformSurfaceStateLedger = .shared,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        guard !hostID.isEmpty,
              installationPermitted,
              configurationAccepted,
              surfaceRole == waveformSurfaceRole else {
            return
        }
        ledger.recordInstalledRetainedPage(
            hostID: hostID,
            retainedPageGeneration: retainedPageGeneration,
            retainedFrameRange: retainedFrameRange,
            now: now
        )
    }

    static func removeIfWaveformSurface(
        surfaceRole: String,
        hostID: String,
        ledger: WaveformSurfaceStateLedger = .shared,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        guard !hostID.isEmpty, surfaceRole == waveformSurfaceRole else {
            return
        }
        ledger.removeInstalledRetainedPage(hostID: hostID, now: now)
    }
}

@MainActor
struct TimelineWaveformGPUSceneHostView: UIViewRepresentable {
    let renderClock: TimelineRenderClock
    let configuration: TimelineWaveformGPUSceneConfiguration
    let initialScene: TimelineSceneSnapshot
    let initialFrameInput: TimelineFrameInput
    let onReadinessChanged: (Bool) -> Void

    func makeUIView(context: Context) -> TimelineWaveformGPUSceneUIView {
        let view = TimelineWaveformGPUSceneUIView()
        view.isUserInteractionEnabled = false
        view.onReadinessChanged = onReadinessChanged
        view.configure(configuration)
        view.seed(
            scene: initialScene,
            frameInput: initialFrameInput
        )
        TimelinePinchSurfaceCoordinator.shared.registerGeometrySurface(view)
        renderClock.setSceneConsumer(owner: view) { [weak view] scene, packet in
            view?.apply(scene: scene, packet: packet)
        }
        view.onDismantle = { [renderClock, weak view] in
            guard let view else { return }
            view.dismantle()
            TimelinePinchSurfaceCoordinator.shared
                .unregisterGeometrySurface(view)
            renderClock.removeSceneConsumer(owner: view)
        }
        renderClock.updateSceneSnapshot(initialScene)
        // A brand-new canvas clock has no time at all, so the first mounting
        // surface may install one. If an anchor already exists this degrades to
        // geometry only — see `updateUIView`.
        renderClock.seedViewport(
            contentOffsetX: initialFrameInput.contentOffsetX,
            contentWidth: initialFrameInput.contentWidth,
            viewportWidth: initialFrameInput.viewportWidth,
            fallbackTime: initialFrameInput.playheadTime,
            // The seed's time and frame are the same two-domain pair the live
            // bus carries, so the seed installs the exact frame as well.
            fallbackFrame: initialFrameInput.playheadFrame,
            isPlaying: initialFrameInput.isPlaying
        )
        renderClock.requestSettlingTick()
        TimelineWaveformGPUSceneUIView.noteHostMounted()
        return view
    }

    func updateUIView(
        _ view: TimelineWaveformGPUSceneUIView,
        context: Context
    ) {
        view.onReadinessChanged = onReadinessChanged
        view.configure(configuration)
        renderClock.updateSceneSnapshot(initialScene)
        // IMPORTANT!! `initialFrameInput.playheadTime` is the canvas's
        // *committed* model time (`videoState.currentTime`), which by design
        // does not advance during a preview-only drag. This representable is
        // mounted only on the waveform canvas, so writing that time back into
        // the shared canvas clock rewound `waveform_panel`,
        // `waveform_clip_overlay`, this Metal surface and the clip vector
        // surface to the pre-drag frame after every live publish — build 660
        // field records show both waveform lanes pinned to 47983 and then to 0
        // for two whole drags while `subtitle_frame_track` and `video_preview`
        // tracked the gesture, re-synchronizing only at release. Geometry is
        // the only thing this surface owns; the time anchor belongs to the live
        // position publisher. The geometry update ticks the clock once, so the
        // Metal surface repaints at the clock's current live frame instead of
        // being seeded with the stale committed one.
        let presentedFromClock = renderClock.updateViewportGeometry(
            contentOffsetX: initialFrameInput.contentOffsetX,
            contentWidth: initialFrameInput.contentWidth,
            viewportWidth: initialFrameInput.viewportWidth,
            isPlaying: initialFrameInput.isPlaying
        )
        // Fail closed: if this clock has no consumers attached (nothing can
        // repaint the surface from the live frame), fall back to the previous
        // exact behavior and seed the committed frame rather than leaving the
        // Metal layer on older contents.
        if !presentedFromClock {
            view.seed(
                scene: initialScene,
                frameInput: initialFrameInput
            )
        }
    }

    static func dismantleUIView(
        _ view: TimelineWaveformGPUSceneUIView,
        coordinator: ()
    ) {
        view.onDismantle?()
        // IMPORTANT!! Do not hand the lane back to "not ready" while a
        // SUCCESSOR host is already mounted. SwiftUI creates the replacement
        // before dismantling the outgoing representable, so publishing `false`
        // here demoted a host that was already presenting and re-armed the
        // legacy path for no reason. Only the last host leaving publishes the
        // loss.
        if TimelineWaveformGPUSceneUIView.noteHostDismantled() {
            view.notifyReadiness(false)
        }
    }
}

@MainActor
final class TimelineWaveformGPUSceneUIView: UIView,
    TimelinePinchGeometrySurfaceParticipant {
    private struct ResidentLevel {
        let decimation: Int
        let peakCount: Int
        let buffer: MTLBuffer
    }

    private struct WaveformUniforms {
        var viewportTransform: SIMD4<Float>
        var sourceGeometry: SIMD4<Float>
        var response: SIMD4<Float>
        var clipRange: SIMD4<Float>
        var inactiveColor: SIMD4<Float>
        var activeColor: SIMD4<Float>
        var alphaCurve: SIMD4<Float>
        var drawRange: SIMD4<UInt32>
    }

    private struct SpeechUniforms {
        var viewportTransform: SIMD4<Float>
        var verticalAndMode: SIMD4<Float>
        var color: SIMD4<Float>
    }

    override class var layerClass: AnyClass {
        CAMetalLayer.self
    }

    private var metalLayer: CAMetalLayer {
        layer as! CAMetalLayer
    }

    private let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private let waveformPipeline: MTLRenderPipelineState?
    private let speechPipeline: MTLRenderPipelineState?
    private lazy var drawableAcquirer =
        TimelineWaveformGPUSceneDrawableAcquirer(layer: metalLayer)
    private var isDrawableAcquisitionPending = false
    private var lastUnavailableDrawableRetryGeneration: UInt64?
    private let bufferQueue = DispatchQueue(
        label: "com.taption.timeline-waveform-gpu-buffer",
        qos: .userInitiated
    )
    private var configuration:
        TimelineWaveformGPUSceneConfiguration?
    private var residentLevels: [ResidentLevel] = []
    private var residentWaveformCache: WaveformLowResolutionCache?
    private var speechRangeBuffer: MTLBuffer?
    private var speechRangeCount = 0
    #if DEBUG
    var preparedSpeechRangeCountForTests: Int { speechRangeCount }
    var speechBufferPreparationGenerationForTests: UInt64 { pendingBufferGeneration }
    var isSpeechOverlayVisibleForTests: Bool {
        configuration?.showsSpeechRanges == true && speechRangeCount > 0
    }
    var canPrepareSpeechRangesForTests: Bool {
        speechPipeline != nil && commandQueue != nil && device != nil
    }
    #endif
    private var preparedWaveformRevision: UInt64?
    private var preparingWaveformRevision: UInt64?
    private var preparedMetalCacheByteLimit: Int?
    private var preparingMetalCacheByteLimit: Int?
    private var presentedWaveformRevision: UInt64?
    private var pendingPresentedWaveformRevision: UInt64?
    private var pendingBufferGeneration: UInt64 = 0
    private var lastScene: TimelineSceneSnapshot?
    private var lastPacket: TimelinePresentationPacket?
    /// The most recent geometry-only packet while two fingers remain down.
    ///
    /// `lastPacket` is deliberately the committed render-clock packet.  A
    /// drawable can become available asynchronously after one or more pinch
    /// callbacks, though, and replaying `lastPacket` there redraws the
    /// pre-pinch width until release commits `zoomState`.  Keep the newest
    /// transient packet separately so every deferred drawable submission uses
    /// the geometry that was visible when the input callback returned.
    private var latestPinchPresentation: (
        scene: TimelineSceneSnapshot,
        packet: TimelinePresentationPacket
    )?
    private var isReady = false
    private var isReadinessSubmissionPending = false
    private var submittedFrameCount: UInt64 = 0
    private var lastSubmittedGeneration: UInt64 = 0
    private let presentMode = TimelineWaveformGPUScenePresentModePolicy.resolved
    private let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
    private let presentationOwnerID = UUID().uuidString
    private var configurationGeneration: UInt64 = 0
    private var lastSubmittedKey: TimelineWaveformGPUSceneSubmissionKey?
    private var lastThresholdLogTime: CFTimeInterval = 0
    private var suppressedThresholdSampleCount: UInt64 = 0
    private var metalLayerVisibleSince: CFTimeInterval = 0
    private var isPinchActive = false
    private var pinchBaseContentWidth: CGFloat?
    private var activeScaleX: CGFloat = 1
    private var activeProjectFrame = -1
    /// During a paused non-pinch interaction, the retained Canvas underneath
    /// this layer is the visible waveform. It shares the exact Core Animation
    /// transaction used by the ruler, clip and subtitle lanes, while this
    /// immediate-present Metal layer cannot.
    private var isInteractionFallbackActive = false
    /// One record per hand-off in the measurement arm, so the kill-switch lane
    /// cannot turn a gesture into per-frame logging.
    private var interactionFallbackReportedStaleRetainedPage = false
    private var interactionFallbackBeganAt: CFTimeInterval?
    private var pendingInteractionFallbackExitGeneration: UInt64?
    private var pendingInteractionFallbackExitProjectFrame: Int?
    private var interactionFallbackExitTask: Task<Void, Never>?
    private(set) var lastVisiblePeakCount = 0
    var onReadinessChanged: ((Bool) -> Void)?
    var onDismantle: (() -> Void)?

    override init(frame: CGRect) {
        let resolvedDevice = MTLCreateSystemDefaultDevice()
        device = resolvedDevice
        commandQueue = resolvedDevice?.makeCommandQueue()
        if let resolvedDevice,
           let library = resolvedDevice.makeDefaultLibrary(),
           let fragment = library.makeFunction(
                name: "timelineGPUColorFragment"
           ) {
            waveformPipeline = Self.makePipeline(
                device: resolvedDevice,
                vertex: library.makeFunction(
                    name: "timelineGPUWaveformVertex"
                ),
                fragment: fragment
            )
            speechPipeline = Self.makePipeline(
                device: resolvedDevice,
                vertex: library.makeFunction(
                    name: "timelineGPUSpeechRangeVertex"
                ),
                fragment: fragment
            )
        } else {
            waveformPipeline = nil
            speechPipeline = nil
        }
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = true
        layer.masksToBounds = true
        metalLayer.device = resolvedDevice
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.maximumDrawableCount =
            TimelineWaveformGPUSceneSubmissionPolicy.maximumDrawableCount
        // Fail-closed: a starved pool must return nil to an instrumented caller
        // instead of blocking the main actor forever.
        metalLayer.allowsNextDrawableTimeout = true
        // IMPORTANT!! The presentation contract and the present call site are
        // one decision. `presentsWithTransaction` is therefore driven by the
        // same mode that selects `drawable.present()` vs
        // `MTLCommandBuffer.present(_:)` in `render(scene:packet:)`; the two
        // must never be mixed (Apple: the command-buffer convenience method
        // bypasses the Core Animation transaction handshake).
        metalLayer.presentsWithTransaction = presentMode.presentsWithTransaction
        metalLayer.isOpaque = true
        metalLayer.isHidden = true
        metalLayer.actions = [
            "bounds": NSNull(),
            "contents": NSNull(),
            "contentsScale": NSNull(),
            "drawableSize": NSNull(),
            "position": NSNull(),
            "transform": NSNull()
        ]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = max(
            1,
            configuration?.displayScale ?? window?.screen.scale ?? 1
        )
        metalLayer.contentsScale = scale
        let size = CGSize(
            width: max(1, bounds.width * scale),
            height: max(1, bounds.height * scale)
        )
        if metalLayer.drawableSize != size {
            metalLayer.drawableSize = size
        }
        renderLastPresentation()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // A window/scene change can invalidate the presented drawable contents,
        // so the next render must redraw even when every packet value matches.
        lastSubmittedKey = nil
        renderLastPresentation()
    }

    func configure(
        _ configuration: TimelineWaveformGPUSceneConfiguration
    ) {
        let metalCacheByteLimit =
            AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .metalWaveform
            )
        let waveformChanged =
            preparedWaveformRevision != configuration.waveformRevision
        let cacheBudgetChanged =
            preparedMetalCacheByteLimit != metalCacheByteLimit
        let visualChanged = self.configuration != configuration
        let speechChanged = visualChanged
            && self.configuration?.speechRanges != configuration.speechRanges
        self.configuration = configuration
        if visualChanged || waveformChanged || cacheBudgetChanged {
            // Any accepted configuration change invalidates the duplicate
            // submission key, so dedup can never hold a stale surface.
            configurationGeneration &+= 1
        }
        guard waveformPipeline != nil,
              speechPipeline != nil,
              commandQueue != nil,
              device != nil else {
            notifyReadiness(false)
            return
        }
        if waveformChanged || cacheBudgetChanged || speechChanged {
            if speechChanged || preparingWaveformRevision
                != configuration.waveformRevision
                || preparingMetalCacheByteLimit != metalCacheByteLimit {
                // IMPORTANT!! Keep the previously presented Metal drawable on
                // screen while the replacement resident buffers are prepared.
                // Only the first-ever GPU frame uses the legacy Canvas. A
                // waveform/content revision must never blank or demote the
                // already-proven GPU surface before its successor completes.
                prepareResidentBuffers(
                    configuration,
                    byteLimit: metalCacheByteLimit
                )
            }
        } else if visualChanged {
            renderLastPresentation()
        }
    }

    func seed(
        scene: TimelineSceneSnapshot,
        frameInput: TimelineFrameInput
    ) {
        let packet = TimelinePresentationPacket(
            generation: lastSubmittedGeneration &+ 1,
            scene: scene,
            frameInput: frameInput
        )
        lastScene = scene
        lastPacket = packet
        guard !isPinchActive else { return }
        present(scene: scene, packet: packet)
    }

    func apply(
        scene: TimelineSceneSnapshot,
        packet: TimelinePresentationPacket
    ) {
        lastScene = scene
        lastPacket = packet
        if isPinchActive {
            if packet.isPlaying {
                TimelinePinchSurfaceCoordinator.shared
                    .applyPlaybackProjectFrame(packet.projectFrame)
            }
            return
        }
        present(scene: scene, packet: packet)
    }

    func dismantle() {
        interactionFallbackExitTask?.cancel()
        interactionFallbackExitTask = nil
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
    }

    /// Live `TimelineWaveformGPUSceneHostView` count and the total number of
    /// hosts this process has mounted.
    ///
    /// Build-36 evidence made this the first thing to measure: every one of the
    /// 23 surface swaps in session `A028F4BB-…` was `legacy_to_gpu`, and that
    /// mode is reachable only from a host that had never presented — so the
    /// waveform lane was being REMOUNTED 23 times, each remount paying a full
    /// resident-buffer prepare before its first pixel. The counter is what turns
    /// "the waveform disappeared" into a countable event.
    private static var liveHostCount = 0
    private static var mountedHostCount: UInt64 = 0

    static func noteHostMounted() {
        liveHostCount += 1
        mountedHostCount &+= 1
        logHostLifecycle(phase: "mounted")
    }

    /// Returns `true` when the host that just left was the LAST one, i.e. when
    /// the lane genuinely lost its Metal surface.
    @discardableResult
    static func noteHostDismantled() -> Bool {
        liveHostCount = max(0, liveHostCount - 1)
        logHostLifecycle(phase: "dismantled")
        return liveHostCount == 0
    }

    private static func logHostLifecycle(phase: String) {
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_host_lifecycle",
            fields: [
                "phase": .string(phase),
                "live_host_count": .int(liveHostCount),
                "mounted_host_count": .int(Int(clamping: mountedHostCount))
            ]
        )
    }

    func notifyReadiness(_ ready: Bool) {
        guard ready != isReady else { return }
        isReady = ready
        // IMPORTANT!! Losing the Metal surface is a HAND-OFF, not a blank. The
        // retained Canvas page stays resident underneath for exactly this
        // window (`TimelineWaveformGPUScenePlan.shouldKeepLegacyWaveformResident`
        // is unconditional while peaks exist), so the presenting owner here is
        // the fallback Canvas — `.none` is reserved for the state where neither
        // owner can paint, which is what the owner sees as "웨이브폼 사라짐".
        //
        // Build-36 evidence: all 23 `timeline_gpu_waveform_surface_swap` rows in
        // session `A028F4BB-…` are `legacy_to_gpu`, i.e. 23 FRESH hosts, each
        // preceded by a `gpu_scene_not_ready` row that reported renderer=none
        // for 0.5-1.5 s even though the Canvas was resident the whole time.
        let canPresentRetainedCanvas =
            !(configuration?.cache.isEmpty ?? true)
        WaveformSurfaceStateLedger.shared.recordRenderer(
            ready
                ? .metal
                : (canPresentRetainedCanvas ? .fallbackCanvas : .none),
            reason: ready ? "gpu_scene_ready" : "gpu_scene_not_ready",
            projectFrame: lastPacket?.projectFrame
        )
        onReadinessChanged?(ready)
    }

    var timelinePinchGeometrySurfaceRole: String {
        "waveform_metal_geometry"
    }

    var timelinePinchVisibleNodeCount: Int {
        lastVisiblePeakCount
    }

    var timelinePinchFixedTextNodeCount: Int { 0 }
    var timelinePinchFixedArrowNodeCount: Int { 0 }
    var timelinePinchFixedDeleteNodeCount: Int { 0 }

    var timelinePinchGeometryProjectFrame: Int {
        activeProjectFrame
    }

    var timelinePinchGeometryScaleX: CGFloat {
        activeScaleX
    }

    func beginTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        if !isPinchActive {
            WaveformPresentedFrameTelemetryLedger.shared.recordGestureState(
                active: true,
                pinchActive: true
            )
            pinchBaseContentWidth = lastPacket?.contentWidth
            latestPinchPresentation = nil
            restoreMetalForPinchIfNeeded()
        }
        isPinchActive = true
        applyTimelinePinchGeometry(
            scaleX: scaleX,
            projectFrame: projectFrame
        )
    }

    func applyTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        activeScaleX =
            TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        activeProjectFrame = max(0, projectFrame)
        guard let scene = lastScene,
              let packet = lastPacket else {
            return
        }
        let contentWidth = max(
            packet.viewportWidth,
            (pinchBaseContentWidth ?? packet.contentWidth) * activeScaleX
        )
        // IMPORTANT!! The pinch owns this geometry: it just replaced
        // `contentWidth`, and no clock tick sampled an offset for that width.
        // It therefore projects the offset for the pinch's own project frame
        // instead of handing the previous width's offset to the packet and
        // relying on the initializer to re-derive one. The packet now adopts
        // the offset it is given (owner contract 8, one offset per tick), so
        // that reliance would have pinned the surface to the pre-zoom offset.
        // This is the same projection the initializer used to perform, so the
        // published pinch offset is unchanged pixel for pixel.
        let contentOffsetX =
            TimelinePresentationPacket.fixedCenterContentOffsetX(
                frame: activeProjectFrame,
                contentWidth: contentWidth,
                totalFrames: scene.totalFrames,
                viewportWidth: packet.viewportWidth
            )
        let frameInput = TimelineFrameInput(
            playheadTime: packet.playheadTime,
            playheadFrame: activeProjectFrame,
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: packet.viewportWidth,
            isPlaying: packet.isPlaying
        )
        let pinchPacket = TimelinePresentationPacket(
            generation: packet.generation,
            scene: scene,
            frameInput: frameInput
        )
        latestPinchPresentation = (scene: scene, packet: pinchPacket)
        render(scene: scene, packet: pinchPacket)
    }

    func finishTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        applyTimelinePinchGeometry(
            scaleX: scaleX,
            projectFrame: projectFrame
        )
    }

    func resetTimelinePinchGeometry() {
        isPinchActive = false
        latestPinchPresentation = nil
        pinchBaseContentWidth = nil
        activeScaleX = 1
        activeProjectFrame = -1
        WaveformPresentedFrameTelemetryLedger.shared.recordGestureState(
            active: WaveformRetainedPageSettleHold
                .isRetainedPageHoldActive(),
            pinchActive: false
        )
        // IMPORTANT!! The resident waveform never disappears at release.
        // The latest settled packet replaces the pinch transform in place.
        renderLastPresentation()
    }

    private func prepareResidentBuffers(
        _ configuration: TimelineWaveformGPUSceneConfiguration,
        byteLimit: Int
    ) {
        guard let device else { return }
        pendingBufferGeneration &+= 1
        let generation = pendingBufferGeneration
        let levels = configuration.cache.levels
        let speechFractions = Self.normalizedSpeechFractions(
            configuration.speechRanges,
            duration: configuration.cache.descriptor.duration
        )
        let revision = configuration.waveformRevision
        preparingWaveformRevision = revision
        preparingMetalCacheByteLimit = byteLimit
        bufferQueue.async { [weak self] in
            var remainingBytes = max(0, byteLimit)
            let speechBuffer: MTLBuffer? = speechFractions.isEmpty
                ? nil
                : speechFractions.withUnsafeBytes { bytes in
                    guard bytes.count <= remainingBytes,
                          let baseAddress = bytes.baseAddress,
                          let buffer = device.makeBuffer(
                            bytes: baseAddress,
                            length: bytes.count,
                            options: .storageModeShared
                          ),
                          buffer.allocatedSize <= remainingBytes else {
                        return nil
                    }
                    remainingBytes -= buffer.allocatedSize
                    return buffer
                }
            let hasCompleteSpeechSurface =
                speechFractions.isEmpty || speechBuffer != nil
            let selectedIndices = hasCompleteSpeechSurface
                ? AdaptiveCacheByteAllocationPolicy.retainedLODIndices(
                    byteCounts: levels.map {
                        $0.peaks.count * MemoryLayout<Float>.stride
                    },
                    byteLimit: remainingBytes
                )
                : []
            var residentPairs: [(
                index: Int,
                level: WaveformCacheLevel,
                resident: ResidentLevel
            )] = []
            residentPairs.reserveCapacity(selectedIndices.count)
            // Allocate coarse levels first so alignment overhead can never
            // strand the cache without a drawable waveform LOD.
            for index in selectedIndices.reversed() {
                let level = levels[index]
                guard !level.peaks.isEmpty,
                      let buffer = device.makeBuffer(
                        bytes: level.peaks,
                        length:
                            level.peaks.count
                            * MemoryLayout<Float>.stride,
                        options: .storageModeShared
                      ),
                      buffer.allocatedSize <= remainingBytes else {
                    continue
                }
                remainingBytes -= buffer.allocatedSize
                buffer.label =
                    "Timeline waveform d\(max(1, level.decimation))"
                residentPairs.append((
                    index: index,
                    level: level,
                    resident: ResidentLevel(
                        decimation: max(1, level.decimation),
                        peakCount: level.peakCount,
                        buffer: buffer
                    )
                ))
            }
            residentPairs.sort { $0.index < $1.index }
            let residentLevels = residentPairs.map(\.resident)
            let residentCacheLevels = residentPairs.map(\.level)
            let residentWaveformCache = WaveformLowResolutionCache(
                descriptor: configuration.cache.descriptor,
                levels: residentCacheLevels
            )
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      self.pendingBufferGeneration == generation,
                      self.configuration?.waveformRevision == revision else {
                    return
                }
                let currentByteLimit = AdaptiveCacheByteAllocationPolicy
                    .currentByteLimit(for: .metalWaveform)
                guard currentByteLimit == byteLimit else {
                    // The adaptive budget moved while these buffers were being
                    // prepared. Dropping them silently would leave the surface
                    // unprepared until some unrelated `configure`, so prepare
                    // again at the limit that is current now.
                    if let configuration = self.configuration {
                        self.prepareResidentBuffers(
                            configuration,
                            byteLimit: currentByteLimit
                        )
                    }
                    return
                }
                self.residentLevels = residentLevels
                self.residentWaveformCache = residentWaveformCache
                self.speechRangeBuffer = speechBuffer
                self.speechRangeCount = hasCompleteSpeechSurface
                    ? speechFractions.count
                    : 0
                self.preparedWaveformRevision = revision
                self.preparingWaveformRevision = nil
                self.preparedMetalCacheByteLimit = byteLimit
                self.preparingMetalCacheByteLimit = nil
                // New resident buffers always redraw, even when every packet
                // value is unchanged.
                self.lastSubmittedKey = nil
                if residentLevels.isEmpty {
                    self.setMetalLayerHidden(true)
                    self.notifyReadiness(false)
                }
                self.renderLastPresentation()
            }
        }
    }

    @discardableResult
    private func renderLastPresentation()
        -> TimelineWaveformGPUSceneRenderExitReason? {
        guard let lastScene, let lastPacket else { return nil }
        if isPinchActive {
            if let latestPinchPresentation {
                return render(
                    scene: latestPinchPresentation.scene,
                    packet: latestPinchPresentation.packet
                )
            }
            applyTimelinePinchGeometry(
                scaleX: activeScaleX,
                projectFrame: activeProjectFrame >= 0
                    ? activeProjectFrame
                    : lastPacket.projectFrame
            )
            return nil
        }
        return present(scene: lastScene, packet: lastPacket)
    }

    /// A drawable acquisition completes off the input callback.  During a
    /// pinch its completion must render the most recent transient geometry,
    /// not the last committed zoom packet; otherwise every coalesced sample
    /// appears frozen until gesture release.
    private func latestPresentationForDrawableAcquisition()
        -> (scene: TimelineSceneSnapshot, packet: TimelinePresentationPacket)? {
        if isPinchActive, let latestPinchPresentation {
            return latestPinchPresentation
        }
        guard let lastScene, let lastPacket else { return nil }
        return (scene: lastScene, packet: lastPacket)
    }

    /// Chooses the visible presentation owner before entering the Metal draw.
    ///
    /// The interaction gate remains active through the terminal touch callback,
    /// so the final packet can arrive before `touchesEnded` clears the gate.
    /// `armInteractionFallbackExitCheck()` waits for that exact lifecycle edge
    /// and replays `lastPacket`; no release publish or guessed delay is needed.
    @discardableResult
    private func present(
        scene: TimelineSceneSnapshot,
        packet: TimelinePresentationPacket
    ) -> TimelineWaveformGPUSceneRenderExitReason? {
        // Measured unconditionally so the kill-switch arm still records WHY a
        // hand-off was unsafe instead of only whether it happened.
        let retainedPageIsCurrent =
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    WaveformSurfaceStateLedger.shared.snapshot,
                    presentedContentWidth: packet.contentWidth
                )
        let presentsRetainedCanvas =
            TimelineWaveformInteractionFallbackPolicy
                .presentsRetainedCanvas(
                    isInteractionActive:
                        BackgroundAnalysisInteractionGate.shared
                            .isInteractionActive,
                    isPinchActive: isPinchActive,
                    isGPUSceneReady: isReady,
                    cacheIsEmpty: configuration?.cache.isEmpty ?? true,
                    retainedPagePresentsCurrentGeometry:
                        TimelineWaveformInteractionFallbackPolicy
                            .keepsProvenSurfaceUntilReplaced
                            ? retainedPageIsCurrent
                            : true,
                    allowsRendererChange:
                        TimelineWaveformInteractionFallbackPolicy
                            .resolvedAllowsRendererChange
                )
        if presentsRetainedCanvas {
            beginInteractionFallback(
                packet: packet,
                retainedPageIsCurrent: retainedPageIsCurrent
            )
            return nil
        }
        // IMPORTANT!! Present-until-replaced. A hand-off that is already in
        // flight keeps the Metal layer hidden until a drawable acknowledgement
        // arrives, and none is coming while the gesture continues. If the
        // retained page loses the pixels for this geometry inside that window
        // — a mid-gesture page replacement, a capacity change, or a zoom the
        // page has not been rebuilt for — the lane has NO owner at all. The
        // hidden layer still holds the last complete waveform frame, so it is
        // restored on that exact edge instead of at some later gesture.
        resolveInteractionFallbackForRetainedPage(
            retainedPageIsCurrent: retainedPageIsCurrent,
            packet: packet
        )
        if isInteractionFallbackActive {
            pendingInteractionFallbackExitGeneration = packet.generation
            pendingInteractionFallbackExitProjectFrame = packet.projectFrame
        }
        return render(scene: scene, packet: packet)
    }

    private func presentationContentOffsetX(
        for packet: TimelinePresentationPacket
    ) -> CGFloat {
        // Diagnostic Metal consumes the same canonical packet as every other
        // lane. Drawable latency may delay pixels, but it may never move them.
        packet.contentOffsetX.isFinite ? packet.contentOffsetX : 0
    }

    private func beginInteractionFallback(
        packet: TimelinePresentationPacket,
        retainedPageIsCurrent: Bool
    ) {
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        if !isInteractionFallbackActive {
            isInteractionFallbackActive = true
            interactionFallbackBeganAt = CACurrentMediaTime()
            interactionFallbackReportedStaleRetainedPage = false
            setMetalLayerHidden(true)
            WaveformSurfaceStateLedger.shared.recordRenderer(
                .fallbackCanvas,
                reason: "interaction_gate",
                projectFrame: packet.projectFrame
            )
            AutomationLogger.shared.log(
                "timeline_gpu_waveform_interaction_fallback",
                fields: [
                    "generation": .int(
                        Int(clamping: packet.generation)
                    ),
                    "project_frame": .int(packet.projectFrame),
                    "retained_page_current": .bool(retainedPageIsCurrent),
                    "status": .string("retained_canvas_presented")
                ]
            )
        }
        armInteractionFallbackExitCheck()
    }

    /// The present-until-replaced edge inside a live hand-off.
    ///
    /// With the gate enabled the proven Metal surface comes back the moment the
    /// retained page stops being able to present this geometry. With
    /// `AISS_WAVEFORM_PRESENT_UNTIL_REPLACED=0` the shipping behavior is kept
    /// and the same edge is recorded once per hand-off, which is the
    /// measurement arm for the owner's blank.
    private func resolveInteractionFallbackForRetainedPage(
        retainedPageIsCurrent: Bool,
        packet: TimelinePresentationPacket
    ) {
        guard isInteractionFallbackActive,
              !retainedPageIsCurrent,
              !isPinchActive else {
            return
        }
        let now = CACurrentMediaTime()
        let hiddenMilliseconds =
            interactionFallbackBeganAt.map { (now - $0) * 1_000 } ?? 0
        guard TimelineWaveformInteractionFallbackPolicy
            .keepsProvenSurfaceUntilReplaced else {
            guard !interactionFallbackReportedStaleRetainedPage else { return }
            interactionFallbackReportedStaleRetainedPage = true
            AutomationLogger.shared.log(
                "timeline_gpu_waveform_interaction_fallback",
                fields: [
                    "fallback_duration_ms": .double(hiddenMilliseconds),
                    "project_frame": .int(packet.projectFrame),
                    "retained_page_current": .bool(false),
                    "status": .string("retained_page_not_current_while_hidden")
                ]
            )
            return
        }
        interactionFallbackExitTask?.cancel()
        interactionFallbackExitTask = nil
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        isInteractionFallbackActive = false
        interactionFallbackBeganAt = nil
        interactionFallbackReportedStaleRetainedPage = false
        setMetalLayerHidden(false)
        metalLayerVisibleSince = now
        WaveformSurfaceStateLedger.shared.recordRenderer(
            .metal,
            reason: "retained_page_not_current",
            projectFrame: packet.projectFrame
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_interaction_fallback",
            fields: [
                "fallback_duration_ms": .double(hiddenMilliseconds),
                "project_frame": .int(packet.projectFrame),
                "retained_page_current": .bool(false),
                "status": .string("metal_restored_retained_page_not_current")
            ]
        )
    }

    private func armInteractionFallbackExitCheck() {
        guard interactionFallbackExitTask == nil else { return }
        interactionFallbackExitTask = Task { @MainActor [weak self] in
            await BackgroundAnalysisInteractionGate.shared
                .waitUntilInteractionEnds()
            guard !Task.isCancelled, let self else { return }
            self.interactionFallbackExitTask = nil
            let exitReason = self.renderLastPresentation()
            self.restoreMetalIfInteractionFallbackIsStranded(
                exitReason: exitReason
            )
        }
    }

    /// Fail-closed end of the hand-off.
    ///
    /// The gesture is over and this exit will not be replayed, so no drawable
    /// acknowledgement is coming and `finishInteractionFallbackIfPossible` can
    /// never run. The hidden `metalLayer` still holds the last complete
    /// waveform frame, so restoring it is strictly better than leaving the lane
    /// with no GPU pixels at all for an unbounded time. This is the exact
    /// gesture-end edge, not a timer or a later unrelated event.
    private func restoreMetalIfInteractionFallbackIsStranded(
        exitReason: TimelineWaveformGPUSceneRenderExitReason?
    ) {
        guard isInteractionFallbackActive,
              let exitReason,
              !exitReason.replaysLatestPresentation,
              !BackgroundAnalysisInteractionGate.shared.isInteractionActive,
              !isPinchActive else {
            return
        }
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        isInteractionFallbackActive = false
        let now = CACurrentMediaTime()
        let fallbackDurationMilliseconds =
            interactionFallbackBeganAt.map { (now - $0) * 1_000 } ?? 0
        interactionFallbackBeganAt = nil
        setMetalLayerHidden(false)
        metalLayerVisibleSince = now
        WaveformSurfaceStateLedger.shared.recordRenderer(
            .metal,
            reason: "stranded_exit:\(exitReason.logName)",
            projectFrame: lastPacket?.projectFrame
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_interaction_fallback",
            fields: [
                "exit_reason": .string(exitReason.logName),
                "fallback_duration_ms": .double(
                    fallbackDurationMilliseconds
                ),
                "project_frame": .int(lastPacket?.projectFrame ?? 0),
                "status": .string("metal_restored_after_stranded_exit")
            ]
        )
    }

    private func finishInteractionFallbackIfPossible(
        presentedGeneration: UInt64,
        presentedProjectFrame: Int
    ) {
        guard isInteractionFallbackActive,
              pendingInteractionFallbackExitGeneration
                == presentedGeneration,
              pendingInteractionFallbackExitProjectFrame
                == presentedProjectFrame,
              lastPacket?.generation == presentedGeneration,
              !BackgroundAnalysisInteractionGate.shared
                .isInteractionActive,
              !isPinchActive else {
            return
        }
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        isInteractionFallbackActive = false
        let now = CACurrentMediaTime()
        let fallbackDurationMilliseconds =
            interactionFallbackBeganAt.map { (now - $0) * 1_000 } ?? 0
        interactionFallbackBeganAt = nil
        setMetalLayerHidden(false)
        metalLayerVisibleSince = now
        WaveformSurfaceStateLedger.shared.recordRenderer(
            .metal,
            reason: "latest_drawable_presented",
            projectFrame: presentedProjectFrame
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_interaction_fallback",
            fields: [
                "fallback_duration_ms": .double(
                    fallbackDurationMilliseconds
                ),
                "generation": .int(
                    Int(clamping: presentedGeneration)
                ),
                "project_frame": .int(presentedProjectFrame),
                "status": .string("latest_metal_drawable_presented")
            ]
        )
    }

    /// A two-finger zoom must keep the vector Metal geometry path. If its first
    /// contact follows a non-pinch interaction before that interaction's final
    /// drawable acknowledgement, do not leave the raster Canvas exposed and
    /// scaled by the pinch coordinator.
    private func restoreMetalForPinchIfNeeded() {
        guard isInteractionFallbackActive else { return }
        interactionFallbackExitTask?.cancel()
        interactionFallbackExitTask = nil
        pendingInteractionFallbackExitGeneration = nil
        pendingInteractionFallbackExitProjectFrame = nil
        isInteractionFallbackActive = false
        interactionFallbackBeganAt = nil
        setMetalLayerHidden(false)
        metalLayerVisibleSince = CACurrentMediaTime()
        WaveformSurfaceStateLedger.shared.recordRenderer(
            .metal,
            reason: "pinch",
            projectFrame: lastPacket?.projectFrame
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_interaction_fallback",
            fields: [
                "project_frame": .int(lastPacket?.projectFrame ?? 0),
                "status": .string("metal_restored_for_pinch")
            ]
        )
    }

    private func setMetalLayerHidden(_ hidden: Bool) {
        guard metalLayer.isHidden != hidden else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer.isHidden = hidden
        CATransaction.commit()
    }

    @discardableResult
    private func render(
        scene: TimelineSceneSnapshot,
        packet: TimelinePresentationPacket,
        acquiredDrawable initialAcquiredDrawable:
            TimelineWaveformGPUSceneDrawableAcquirer.Result? = nil
    ) -> TimelineWaveformGPUSceneRenderExitReason? {
        let renderBeganAt = CACurrentMediaTime()
        _ = telemetry.beginRender()
        var acquiredDrawable = initialAcquiredDrawable
        defer {
            if acquiredDrawable?.drawable != nil {
                // State can change while the display server is supplying the
                // drawable. Any newly-invalid or duplicate request returns its
                // slot explicitly instead of shrinking the pool.
                telemetry.recordDrawableDiscarded()
            }
        }
        guard let configuration else {
            telemetry.recordExit(.notConfigured)
            return .notConfigured
        }
        guard let commandQueue,
              let waveformPipeline,
              let speechPipeline else {
            telemetry.recordExit(.pipelineUnavailable)
            return .pipelineUnavailable
        }
        guard preparedWaveformRevision == configuration.waveformRevision else {
            telemetry.recordExit(.waveformNotResident)
            return .waveformNotResident
        }
        guard !residentLevels.isEmpty else {
            telemetry.recordExit(.residentLevelsEmpty)
            return .residentLevelsEmpty
        }
        guard bounds.width > 0, bounds.height > 0 else {
            telemetry.recordExit(.zeroBounds)
            return .zeroBounds
        }
        let presentationContentOffsetX = presentationContentOffsetX(
            for: packet
        )
        guard let residentWaveformCache,
              let drawPlan = TimelineWaveformGPUScenePlan.drawPlan(
            cache: residentWaveformCache,
            contentOffsetX: presentationContentOffsetX,
            contentWidth: packet.contentWidth,
            viewportWidth: packet.viewportWidth,
            displayScale: configuration.displayScale
        ) else {
            telemetry.recordExit(.drawPlanUnavailable)
            return .drawPlanUnavailable
        }
        guard residentLevels.indices.contains(drawPlan.levelIndex) else {
            telemetry.recordExit(.residentLevelOutOfRange)
            return .residentLevelOutOfRange
        }
        let drawableSize: CGSize
        if let texture = acquiredDrawable?.drawable?.texture {
            drawableSize = CGSize(width: texture.width, height: texture.height)
        } else {
            drawableSize = metalLayer.drawableSize
        }
        let submissionKey = TimelineWaveformGPUSceneSubmissionKey(
            configurationGeneration: configurationGeneration,
            waveformRevision: configuration.waveformRevision,
            documentVersion: packet.documentVersion,
            projectFrame: packet.projectFrame,
            totalFrames: packet.totalFrames,
            contentOffsetX: presentationContentOffsetX,
            contentWidth: packet.contentWidth,
            viewportWidth: packet.viewportWidth,
            drawableWidth: Self.pixelExtent(drawableSize.width),
            drawableHeight: Self.pixelExtent(drawableSize.height),
            drawPlan: drawPlan
        )
        guard submissionKey != lastSubmittedKey else {
            // Identical pixels: layout, configuration and resident-buffer
            // callbacks re-enter this path many times per input frame.
            telemetry.recordExit(.duplicateSubmission)
            // IMPORTANT!! `metalLayer` ALREADY holds exactly these pixels, so
            // an active interaction fallback has nothing left to wait for.
            // Without this, every gesture that ends on the packet it started
            // from (a tap, a micro-drag, a segment drag that lands back on the
            // same project frame) leaves the layer hidden with no drawable
            // acknowledgement ever coming, and the waveform lane stays blank
            // until some later input happens to differ.
            finishInteractionFallbackIfPossible(
                presentedGeneration: packet.generation,
                presentedProjectFrame: packet.projectFrame
            )
            return .duplicateSubmission
        }
        if acquiredDrawable == nil, isDrawableAcquisitionPending {
            // Exactly one render-thread acquisition is allowed at a time. Its
            // completion selects the newest retained presentation, so every
            // intervening input is coalesced without blocking or publishing a
            // stale packet.
            telemetry.recordExit(.drawableAcquisitionPending)
            return .drawableAcquisitionPending
        }
        if acquiredDrawable == nil,
           let denial = telemetry.submissionDenialReason() {
            // IMPORTANT!! Never wait on the drawable pool from a main-actor
            // input callback. The newest packet is replayed from the next
            // completion (GPU queue) or presentation acknowledgement (drawable
            // pool) instead, so the surface still converges without a
            // release-only update. Blocking here would not put the waveform on
            // screen any earlier — the pool is empty precisely because the
            // display has not retired a frame yet — it would only hold the main
            // actor, and with it every other lane of the same input frame.
            switch denial {
            case .inFlightBackpressure:
                telemetry.recordExit(.inFlightBackpressure)
                return .inFlightBackpressure
            default:
                telemetry.recordExit(.presentedDrawableBackpressure)
                return .presentedDrawableBackpressure
            }
        }
        guard acquiredDrawable != nil else {
            isDrawableAcquisitionPending = true
            drawableAcquirer.acquire { [weak self] result in
                guard let self else { return }
                self.isDrawableAcquisitionPending = false
                self.telemetry.recordDrawableWait(
                    milliseconds: result.waitMilliseconds,
                    acquired: result.drawable != nil
                )
                self.emitDrawableStallIfNeeded(
                    drawableWaitMilliseconds: result.waitMilliseconds,
                    didAcquireDrawable: result.drawable != nil,
                    packet: packet
                )
                guard result.drawable != nil else {
                    self.telemetry.recordExit(.drawableUnavailable)
                    // The pending acquisition promised a replay, and a nil
                    // result would otherwise deliver none: a paused waveform
                    // keeps its stale packet until the next input. Retry once
                    // per presentation generation so a persistently empty
                    // pool cannot spin.
                    if let latest = self.latestPresentationForDrawableAcquisition(),
                       self.lastUnavailableDrawableRetryGeneration
                        != latest.packet.generation {
                        self.lastUnavailableDrawableRetryGeneration =
                            latest.packet.generation
                        self.render(
                            scene: latest.scene,
                            packet: latest.packet
                        )
                    }
                    return
                }
                guard let latestPresentation = self
                    .latestPresentationForDrawableAcquisition() else {
                    self.telemetry.recordDrawableDiscarded()
                    return
                }
                self.render(
                    scene: latestPresentation.scene,
                    packet: latestPresentation.packet,
                    acquiredDrawable: result
                )
            }
            // A replay is owed from the acquisition completion above.
            return .drawableAcquisitionPending
        }
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            telemetry.recordExit(.commandBufferUnavailable)
            return .commandBufferUnavailable
        }
        let drawableWaitMilliseconds =
            acquiredDrawable?.waitMilliseconds ?? 0
        guard let drawable = acquiredDrawable?.drawable else {
            telemetry.recordExit(.drawableUnavailable)
            return .drawableUnavailable
        }
        let metalPresentationTrace = WaveformMetalPresentationTrace(
            ownerRole: "waveform_metal_scene",
            ownerID: presentationOwnerID,
            projectFrame: packet.projectFrame,
            presentationGeneration: packet.generation,
            totalFrames: packet.totalFrames,
            logicalContentOffsetX: packet.contentOffsetX,
            contentOffsetX: presentationContentOffsetX,
            contentWidth: packet.contentWidth,
            viewportWidth: packet.viewportWidth,
            anchorPointX: metalLayer.anchorPoint.x,
            anchorPointY: metalLayer.anchorPoint.y,
            drawPlanLevelIndex: drawPlan.levelIndex,
            drawPlanFirstPeakIndex: drawPlan.firstPeakIndex,
            drawPlanPeakCount: drawPlan.peakCount,
            drawPlanDecimation: drawPlan.decimation,
            drawableWidth: drawable.texture.width,
            drawableHeight: drawable.texture.height
        )
        let metalVisibleAtSubmission = !metalLayer.isHidden
        // Ownership moves into the command-buffer presentation path. The
        // deferred discard above now applies only to early exits.
        acquiredDrawable = nil
        let begin = CACurrentMediaTime()
        let residentLevel = residentLevels[drawPlan.levelIndex]
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = drawable.texture
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor =
            configuration.backgroundColor.metalClearColor
        guard let encoder = commandBuffer.makeRenderCommandEncoder(
            descriptor: descriptor
        ) else {
            // Return the acquired drawable to the pool on this exit too: the
            // command buffer is committed empty and the last strong reference
            // is dropped as the frame unwinds.
            commandBuffer.commit()
            telemetry.recordDrawableDiscarded()
            telemetry.recordExit(.encoderUnavailable)
            return .encoderUnavailable
        }
        encoder.label = "Timeline waveform persistent scene"

        let viewportWidth = Float(max(1, bounds.width))
        let viewportHeight = Float(max(1, bounds.height))
        let displayScale = Float(max(1, configuration.displayScale))
        if configuration.showsSpeechRanges,
           let speechRangeBuffer, speechRangeCount > 0 {
            encoder.setRenderPipelineState(speechPipeline)
            encoder.setVertexBuffer(
                speechRangeBuffer,
                offset: 0,
                index: 0
            )
            for (mode, color) in [
                (Float(0), configuration.speechFillColor.metalRGBA),
                (Float(1), configuration.speechStrokeColor.metalRGBA),
                (Float(2), configuration.speechStrokeColor.metalRGBA),
                (Float(3), configuration.speechStrokeColor.metalRGBA),
                (Float(4), configuration.speechStrokeColor.metalRGBA)
            ] {
                var uniforms = SpeechUniforms(
                    viewportTransform: SIMD4<Float>(
                        viewportWidth,
                        viewportHeight,
                        Float(presentationContentOffsetX),
                        Float(packet.contentWidth)
                    ),
                    verticalAndMode: SIMD4<Float>(
                        Float(
                            DetailedWaveformLayout.verticalInsetRatio
                        ),
                        displayScale,
                        mode,
                        0
                    ),
                    color: color
                )
                encoder.setVertexBytes(
                    &uniforms,
                    length: MemoryLayout<SpeechUniforms>.stride,
                    index: 1
                )
                encoder.drawPrimitives(
                    type: .triangle,
                    vertexStart: 0,
                    vertexCount: 6,
                    instanceCount: speechRangeCount
                )
            }
        }

        let clipRange =
            configuration.followsPlayheadClipHighlightDuringPlayback
            ? TimelineWaveformGPUScenePlan.activeClipNormalizedRange(
                clips: scene.timeline.clips,
                projectFrame: packet.projectFrame,
                totalFrames: packet.totalFrames
            )
            : nil
        let clipLower = clipRange?.lowerBound ?? 0
        let clipUpper = clipRange?.upperBound ?? 0
        var waveformUniforms = WaveformUniforms(
            viewportTransform: SIMD4<Float>(
                viewportWidth,
                viewportHeight,
                Float(presentationContentOffsetX),
                Float(packet.contentWidth)
            ),
            sourceGeometry: SIMD4<Float>(
                Float(configuration.cache.descriptor.sourcePeakCount),
                Float(packet.totalFrames),
                displayScale,
                Float(configuration.waveformColumnWidthMultiplier)
            ),
            response: SIMD4<Float>(
                Float(configuration.waveformFloor),
                Float(configuration.waveformHeightScale),
                Float(DetailedWaveformLayout.verticalInsetRatio),
                configuration.whiteModeEnabled ? 1 : 0
            ),
            clipRange: SIMD4<Float>(
                clipLower,
                clipUpper,
                clipRange == nil ? 0 : 1,
                0
            ),
            inactiveColor:
                configuration.inactiveWaveformColor.metalRGBA,
            activeColor: configuration.activeWaveformColor.metalRGBA,
            alphaCurve: TimelineWaveformVisualStylePolicy.metalAlphaCurve(
                whiteModeEnabled: configuration.whiteModeEnabled
            ),
            drawRange: SIMD4<UInt32>(
                UInt32(clamping: drawPlan.firstPeakIndex),
                UInt32(clamping: drawPlan.decimation),
                UInt32(clamping: residentLevel.peakCount),
                0
            )
        )
        encoder.setRenderPipelineState(waveformPipeline)
        encoder.setVertexBuffer(
            residentLevel.buffer,
            offset: 0,
            index: 0
        )
        encoder.setVertexBytes(
            &waveformUniforms,
            length: MemoryLayout<WaveformUniforms>.stride,
            index: 1
        )
        encoder.drawPrimitives(
            type: .triangle,
            vertexStart: 0,
            vertexCount: 6,
            instanceCount: drawPlan.peakCount
        )
        encoder.endEncoding()
        let encodeEndedAt = CACurrentMediaTime()
        let readinessRevision = configuration.waveformRevision
        let needsPresentedRevisionCommit =
            presentedWaveformRevision != readinessRevision
            && pendingPresentedWaveformRevision != readinessRevision
        if needsPresentedRevisionCommit {
            pendingPresentedWaveformRevision = readinessRevision
            isReadinessSubmissionPending = true
        }
        let readinessCommitRevision: UInt64? =
            needsPresentedRevisionCommit ? readinessRevision : nil
        let interactionFallbackExitGeneration =
            pendingInteractionFallbackExitGeneration == packet.generation
                ? packet.generation
                : nil
        let interactionFallbackExitProjectFrame =
            interactionFallbackExitGeneration == nil
                ? nil
                : packet.projectFrame
        #if !targetEnvironment(simulator)
        // The iOS Simulator SDK does not declare this MTLDrawable member, so
        // presentation acknowledgement is a physical-device measurement.
        let presentedGeneration = packet.generation
        drawable.addPresentedHandler { [
            telemetry,
            weak self,
            metalPresentationTrace,
            metalVisibleAtSubmission
        ] presented in
            // The pool slot comes back here, not in the completed handler, so
            // this is where a frame denied by drawable backpressure is replayed.
            //
            // `presentedTime` is the display's own timestamp on the same base
            // as `CACurrentMediaTime()`; the callback wake-up is not, so the
            // grid must be read from the drawable rather than from `now`.
            let presentedTime = presented.presentedTime
            let callbackHostTime = CACurrentMediaTime()
            let presentedHostTime =
                TimelineWaveformGPUScenePresentedTimePolicy
                    .resolvedHostTime(
                        drawablePresentedTime: presentedTime,
                        callbackHostTime: callbackHostTime
                    )
            let needsCoalescedPresentation = telemetry.recordPresented(
                latencyMilliseconds:
                    max(0, presentedHostTime - encodeEndedAt) * 1_000,
                generation: presentedGeneration,
                presentedHostTime: presentedHostTime,
                encodeEndedHostTime: encodeEndedAt
            )
            WaveformPresentedFrameTelemetryLedger.shared
                .recordMetalPresented(
                    metalPresentationTrace,
                    presentationPhase: "drawable_presented_ack",
                    visibleAtSubmission: metalVisibleAtSubmission,
                    now: presentedHostTime
                )
            guard needsCoalescedPresentation
                    || interactionFallbackExitGeneration != nil else {
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let interactionFallbackExitGeneration,
                   let interactionFallbackExitProjectFrame {
                    self.finishInteractionFallbackIfPossible(
                        presentedGeneration:
                            interactionFallbackExitGeneration,
                        presentedProjectFrame:
                            interactionFallbackExitProjectFrame
                    )
                }
                if needsCoalescedPresentation {
                    self.renderLastPresentation()
                }
            }
        }
        #endif
        commandBuffer.addScheduledHandler { [telemetry] _ in
            telemetry.recordScheduled(
                latencyMilliseconds:
                    (CACurrentMediaTime() - encodeEndedAt) * 1_000
            )
        }
        commandBuffer.addCompletedHandler { [
            telemetry,
            weak self,
            metalPresentationTrace,
            metalVisibleAtSubmission
        ] completed in
            let didComplete = completed.status == .completed
            let needsCoalescedPresentation = telemetry.recordCompleted(
                latencyMilliseconds:
                    (CACurrentMediaTime() - encodeEndedAt) * 1_000,
                didComplete: didComplete
            )
            #if targetEnvironment(simulator)
            if didComplete {
                WaveformPresentedFrameTelemetryLedger.shared
                    .recordMetalPresented(
                        metalPresentationTrace,
                        presentationPhase: "simulator_command_completed",
                        visibleAtSubmission: metalVisibleAtSubmission
                    )
            }
            #endif
            guard needsCoalescedPresentation
                || readinessCommitRevision != nil else {
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let readinessCommitRevision {
                    self.finishReadinessCommit(
                        revision: readinessCommitRevision,
                        didComplete: didComplete,
                        packet: packet
                    )
                }
                #if targetEnvironment(simulator)
                if didComplete,
                   let interactionFallbackExitGeneration,
                   let interactionFallbackExitProjectFrame {
                    // The Simulator SDK exposes no drawable presented handler.
                    // Completion is sufficient for simulator-only visual
                    // continuity; physical devices always wait for the actual
                    // display acknowledgement above.
                    self.finishInteractionFallbackIfPossible(
                        presentedGeneration:
                            interactionFallbackExitGeneration,
                        presentedProjectFrame:
                            interactionFallbackExitProjectFrame
                    )
                }
                #endif
                if needsCoalescedPresentation {
                    self.renderLastPresentation()
                }
            }
        }
        let inFlightFrameCount = telemetry.recordSubmission(
            generation: packet.generation
        )
        var scheduleWaitMilliseconds = 0.0
        switch presentMode {
        case .transaction:
            // Apple-documented order for `presentsWithTransaction = true`:
            // commit, wait until the queue schedules the buffer, then present
            // the drawable inside the current Core Animation transaction so the
            // waveform lands in the same frame as every other timeline lane.
            commandBuffer.commit()
            let scheduleWaitBeganAt = CACurrentMediaTime()
            commandBuffer.waitUntilScheduled()
            scheduleWaitMilliseconds =
                (CACurrentMediaTime() - scheduleWaitBeganAt) * 1_000
            telemetry.recordScheduleWait(
                milliseconds: scheduleWaitMilliseconds
            )
            drawable.present()
            telemetry.recordPresentRequested()
        case .immediate:
            // A/B arm only. Presentation is asynchronous to the Core Animation
            // transaction, so `presented_latency_ms` must be compared against
            // the packet generation to prove same-frame delivery.
            commandBuffer.present(drawable)
            commandBuffer.commit()
            telemetry.recordPresentRequested()
        }

        lastSubmittedGeneration = packet.generation
        lastSubmittedKey = submissionKey
        lastVisiblePeakCount = drawPlan.peakCount
        submittedFrameCount &+= 1
        emitRenderSampleIfNeeded(
            packet: packet,
            drawPlan: drawPlan,
            waveformRevision: readinessRevision,
            drawableWaitMilliseconds: drawableWaitMilliseconds,
            scheduleWaitMilliseconds: scheduleWaitMilliseconds,
            encodeSubmitMilliseconds:
                (CACurrentMediaTime() - begin) * 1_000,
            renderTotalMilliseconds:
                (CACurrentMediaTime() - renderBeganAt) * 1_000,
            inFlightFrameCount: inFlightFrameCount,
            drawableSize: drawableSize,
            presentationContentOffsetX: presentationContentOffsetX
        )
        return nil
    }

    /// Main-actor tail of the atomic legacy -> GPU (and GPU -> GPU) swap.
    private func finishReadinessCommit(
        revision: UInt64,
        didComplete: Bool,
        packet: TimelinePresentationPacket
    ) {
        isReadinessSubmissionPending = false
        if pendingPresentedWaveformRevision == revision {
            pendingPresentedWaveformRevision = nil
        }
        guard didComplete,
              configuration?.waveformRevision == revision,
              preparedWaveformRevision == revision else {
            return
        }
        let replacedRevision = presentedWaveformRevision
        presentedWaveformRevision = revision
        let wasHidden = metalLayer.isHidden
        metalLayer.isHidden = false
        let now = CACurrentMediaTime()
        if wasHidden {
            metalLayerVisibleSince = now
        }
        notifyReadiness(true)
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_surface_swap",
            fields: [
                // `waveformRevision` is a 64-bit FNV-1a fingerprint, so the
                // previous `Int(clamping:)` saturated roughly half of all
                // revisions to Int64.max (9223372036854775807). That value was
                // never a sentinel; it was lost identity. Hex keeps all 64 bits.
                "previous_waveform_revision": .string(
                    Self.revisionToken(replacedRevision)
                ),
                "presented_waveform_revision": .string(
                    Self.revisionToken(revision)
                ),
                "project_frame": .int(packet.projectFrame),
                "total_frames": .int(packet.totalFrames),
                "content_width": .double(Double(packet.contentWidth)),
                "swap_mode": .string(
                    replacedRevision == nil
                        ? "legacy_to_gpu"
                        : "gpu_to_gpu_atomic"
                ),
                "metal_layer_was_hidden": .bool(wasHidden),
                "monotonic_time_s": .double(now),
                "present_mode": .string(presentMode.rawValue),
                "status": .string("presented")
            ]
        )
        guard wasHidden else { return }
        var fields = renderTelemetryFields()
        fields["metal_layer_hidden"] = .bool(false)
        fields["monotonic_time_s"] = .double(now)
        fields["presented_waveform_revision"] = .string(
            Self.revisionToken(revision)
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_layer_visibility",
            fields: fields
        )
    }

    /// Full 64-bit revision identity. `AutomationLogValue.int` is `Int`, which
    /// silently saturates UInt64 fingerprints, so revisions are logged as hex.
    private static func revisionToken(_ revision: UInt64?) -> String {
        TimelineWaveformGPUSceneRevisionToken.text(revision)
    }

    /// Non-trapping pixel extent for drawable sizes used in identity and logs.
    private static func pixelExtent(_ value: CGFloat) -> Int {
        guard value.isFinite else { return 0 }
        return Int(max(0, min(value.rounded(), 1_000_000)))
    }

    /// Shared drawable-lifetime counters. Emitted only on sampled, threshold or
    /// one-shot events so the diagnostics never enter the per-frame budget.
    private func renderTelemetryFields()
        -> [String: AutomationLogValue] {
        let snapshot = telemetry.snapshot()
        var fields: [String: AutomationLogValue] = [
            "present_mode": .string(presentMode.rawValue),
            "presents_with_transaction": .bool(
                presentMode.presentsWithTransaction
            ),
            "render_entry_count": .int(
                Int(clamping: snapshot.renderEntryCount)
            ),
            "submitted_frame_count": .int(
                Int(clamping: snapshot.submittedFrameCount)
            ),
            "drawable_acquired_count": .int(
                Int(clamping: snapshot.drawableAcquiredCount)
            ),
            "drawable_nil_count": .int(
                Int(clamping: snapshot.drawableNilCount)
            ),
            "drawable_discarded_count": .int(
                Int(clamping: snapshot.drawableDiscardedCount)
            ),
            "drawable_present_requested_count": .int(
                Int(clamping: snapshot.drawablePresentRequestedCount)
            ),
            "drawable_present_acknowledged_count": .int(
                Int(clamping: snapshot.drawablePresentAcknowledgedCount)
            ),
            "unreturned_drawable_count": .int(
                snapshot.unreturnedDrawableCount
            ),
            // Drawables still checked out of the pool. This is the quantity
            // that decides whether `nextDrawable()` blocks; `in_flight_frames`
            // only reports the GPU queue and reads 0 while the pool is empty.
            "checked_out_drawable_count": .int(
                snapshot.checkedOutDrawableCount
            ),
            // The pool size and the bound the gate actually applies. They are
            // not the same number, and reporting only the pool size is what
            // made the 666 records read as "the pool had a free slot" when the
            // free slot was the one on screen.
            "checked_out_drawable_limit": .int(
                TimelineWaveformGPUSceneSubmissionPolicy
                    .maximumDrawableCount
            ),
            "checked_out_drawable_admit_limit": .int(
                TimelineWaveformGPUSceneSubmissionPolicy
                    .usableDrawableCount
            ),
            "present_acknowledgement_observed": .bool(
                snapshot.isPresentAcknowledgementObserved
            ),
            "scheduled_count": .int(Int(clamping: snapshot.scheduledCount)),
            "completed_count": .int(Int(clamping: snapshot.completedCount)),
            "failed_completion_count": .int(
                Int(clamping: snapshot.failedCompletionCount)
            ),
            "in_flight_frames": .int(snapshot.inFlightFrameCount),
            "in_flight_frames_max": .int(
                snapshot.maximumObservedInFlightFrameCount
            ),
            "in_flight_frames_limit": .int(
                TimelineWaveformGPUSceneSubmissionPolicy
                    .maximumInFlightFrameCount
            ),
            "coalesced_render_request_count": .int(
                Int(clamping: snapshot.coalescedRenderRequestCount)
            ),
            "drawable_wait_max_ms": .double(
                snapshot.drawableWaitMaximumMilliseconds
            ),
            "schedule_wait_max_ms": .double(
                snapshot.scheduleWaitMaximumMilliseconds
            ),
            "scheduled_latency_ms": .double(
                snapshot.lastScheduledLatencyMilliseconds
            ),
            "completed_latency_ms": .double(
                snapshot.lastCompletedLatencyMilliseconds
            ),
            "presented_latency_ms": .double(
                snapshot.lastPresentedLatencyMilliseconds
            ),
            // Display-grid readings. `presented_step_min_ms` is the observed
            // refresh period, `presented_step_ms` says whether this layer
            // reached consecutive refreshes, and `presented_submit_phase_ms`
            // says how deep into the period the encode finished. Device-only:
            // all three stay 0 without `addPresentedHandler`.
            "presented_step_ms": .double(
                snapshot.lastPresentedStepMilliseconds
            ),
            "presented_step_min_ms": .double(
                snapshot.minimumPresentedStepMilliseconds
            ),
            "presented_submit_phase_ms": .double(
                snapshot.lastPresentedSubmitPhaseMilliseconds
            ),
            // The visible-surface acknowledgement, packet-stamped. Device-only:
            // `presented_generation` stays 0 on the simulator. A lag above 1
            // means the screen is showing an older presentation packet than the
            // one the model just published.
            "submitted_generation": .int(
                Int(clamping: snapshot.lastSubmittedGeneration)
            ),
            "presented_generation": .int(
                Int(clamping: snapshot.lastPresentedGeneration)
            ),
            "presented_generation_lag": .int(
                Int(clamping: snapshot.presentedGenerationLag)
            ),
            "presented_generation_lag_max": .int(
                Int(clamping: snapshot.maximumPresentedGenerationLag)
            ),
            "suppressed_sample_count": .int(
                Int(clamping: suppressedThresholdSampleCount)
            ),
            "seconds_since_layer_visible": .double(
                metalLayerVisibleSince > 0
                    ? CACurrentMediaTime() - metalLayerVisibleSince
                    : -1
            )
        ]
        for reason in TimelineWaveformGPUSceneRenderExitReason.allCases {
            let count = snapshot.exitCount(reason)
            guard count > 0 else { continue }
            fields["exit_\(reason.logName)_count"] = .int(count)
        }
        return fields
    }

    private func emitDrawableStallIfNeeded(
        drawableWaitMilliseconds: Double,
        didAcquireDrawable: Bool,
        packet: TimelinePresentationPacket
    ) {
        let isStall = !didAcquireDrawable
            || drawableWaitMilliseconds
                > TimelineWaveformGPUSceneRenderSampling
                    .interactionBudgetMilliseconds
        guard isStall else { return }
        let now = CACurrentMediaTime()
        guard TimelineWaveformGPUSceneRenderSampling.allowsThresholdLog(
            now: now,
            lastThresholdLogTime: lastThresholdLogTime
        ) else {
            suppressedThresholdSampleCount &+= 1
            return
        }
        lastThresholdLogTime = now
        var fields = renderTelemetryFields()
        fields["drawable_wait_ms"] = .double(drawableWaitMilliseconds)
        fields["did_acquire_drawable"] = .bool(didAcquireDrawable)
        fields["project_frame"] = .int(packet.projectFrame)
        fields["generation"] = .int(Int(clamping: packet.generation))
        fields["frame_budget_ms"] = .double(
            TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds
        )
        fields["blocks_main_actor"] = .bool(false)
        fields["status"] = .string(
            didAcquireDrawable
                ? "slow_drawable_off_main"
                : "drawable_unavailable_off_main"
        )
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_drawable_stall",
            fields: fields
        )
    }

    private func emitRenderSampleIfNeeded(
        packet: TimelinePresentationPacket,
        drawPlan: TimelineWaveformGPUSceneDrawPlan,
        waveformRevision: UInt64,
        drawableWaitMilliseconds: Double,
        scheduleWaitMilliseconds: Double,
        encodeSubmitMilliseconds: Double,
        renderTotalMilliseconds: Double,
        inFlightFrameCount: Int,
        drawableSize: CGSize,
        presentationContentOffsetX: CGFloat
    ) {
        let isPeriodicSample = TimelineWaveformGPUSceneRenderSampling
            .isPeriodicSample(submittedFrameCount: submittedFrameCount)
        let exceedsBudget = TimelineWaveformGPUSceneRenderSampling
            .exceedsBudget(
                drawableWaitMilliseconds: drawableWaitMilliseconds,
                scheduleWaitMilliseconds: scheduleWaitMilliseconds,
                renderTotalMilliseconds: renderTotalMilliseconds
            )
        let now = CACurrentMediaTime()
        var isThresholdSample = false
        if !isPeriodicSample, exceedsBudget {
            guard TimelineWaveformGPUSceneRenderSampling.allowsThresholdLog(
                now: now,
                lastThresholdLogTime: lastThresholdLogTime
            ) else {
                suppressedThresholdSampleCount &+= 1
                return
            }
            isThresholdSample = true
        }
        guard isPeriodicSample || isThresholdSample else { return }
        if isThresholdSample {
            lastThresholdLogTime = now
        }
        var fields = renderTelemetryFields()
        fields["generation"] = .int(Int(clamping: packet.generation))
        fields["project_frame"] = .int(packet.projectFrame)
        fields["visible_peak_count"] = .int(drawPlan.peakCount)
        fields["decimation"] = .int(drawPlan.decimation)
        fields["waveform_revision"] = .string(
            Self.revisionToken(waveformRevision)
        )
        fields["drawable_wait_ms"] = .double(drawableWaitMilliseconds)
        fields["schedule_wait_ms"] = .double(scheduleWaitMilliseconds)
        fields["encode_submit_ms"] = .double(encodeSubmitMilliseconds)
        fields["render_total_ms"] = .double(renderTotalMilliseconds)
        fields["in_flight_frames_at_submit"] = .int(inFlightFrameCount)
        fields["content_width"] = .double(Double(packet.contentWidth))
        fields["logical_content_offset_x"] = .double(
            Double(packet.contentOffsetX)
        )
        fields["presentation_content_offset_x"] = .double(
            Double(presentationContentOffsetX)
        )
        fields["presentation_offset_correction_x"] = .double(
            Double(presentationContentOffsetX - packet.contentOffsetX)
        )
        fields["drawable_width"] = .int(Self.pixelExtent(drawableSize.width))
        fields["drawable_height"] = .int(Self.pixelExtent(drawableSize.height))
        fields["frame_budget_ms"] = .double(
            TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds
        )
        fields["sample_reason"] = .string(
            isThresholdSample ? "over_budget" : "periodic"
        )
        fields["status"] = .string("submitted")
        AutomationLogger.shared.log(
            "timeline_gpu_waveform_budget",
            fields: fields
        )
    }

    private static func makePipeline(
        device: MTLDevice,
        vertex: MTLFunction?,
        fragment: MTLFunction
    ) -> MTLRenderPipelineState? {
        guard let vertex else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor =
            .sourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[0].destinationRGBBlendFactor =
            .oneMinusSourceAlpha
        descriptor.colorAttachments[0].destinationAlphaBlendFactor =
            .oneMinusSourceAlpha
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func normalizedSpeechFractions(
        _ ranges: [WaveformSpeechRange],
        duration: TimeInterval
    ) -> [SIMD2<Float>] {
        guard duration.isFinite, duration > 0 else { return [] }
        return ranges.compactMap { range in
            let start = min(1, max(0, range.start / duration))
            let end = min(1, max(start, range.end / duration))
            guard end > start else { return nil }
            return SIMD2<Float>(Float(start), Float(end))
        }
    }
}

private extension UIColor {
    var metalRGBA: SIMD4<Float> {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard getRed(
            &red,
            green: &green,
            blue: &blue,
            alpha: &alpha
        ) else {
            return SIMD4<Float>(0, 0, 0, 0)
        }
        return SIMD4<Float>(
            Float(red),
            Float(green),
            Float(blue),
            Float(alpha)
        )
    }

    var metalClearColor: MTLClearColor {
        let color = metalRGBA
        return MTLClearColor(
            red: Double(color.x),
            green: Double(color.y),
            blue: Double(color.z),
            alpha: Double(color.w)
        )
    }
}
