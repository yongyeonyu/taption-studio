import SwiftUI
import TaptionCoreEngine
import UIKit

enum TimelineTrackpadAutomationProofContext {
    private static let twoFingerSliceReplayKey = "taption.timelineTrackpad.twoFingerSliceReplay.active"
    private static let physicalUITouchCallbackKey = "taption.timelineTrackpad.physicalUITouchCallback.active"

    static var isTwoFingerSliceReplayActive: Bool {
        get {
            Thread.current.threadDictionary[twoFingerSliceReplayKey] as? Bool == true
        }
        set {
            if newValue {
                Thread.current.threadDictionary[twoFingerSliceReplayKey] = true
            } else {
                Thread.current.threadDictionary.removeObject(forKey: twoFingerSliceReplayKey)
            }
        }
    }

    static var isPhysicalUITouchCallbackActive: Bool {
        get {
            Thread.current.threadDictionary[physicalUITouchCallbackKey] as? Bool == true
        }
        set {
            if newValue {
                Thread.current.threadDictionary[physicalUITouchCallbackKey] = true
            } else {
                Thread.current.threadDictionary.removeObject(forKey: physicalUITouchCallbackKey)
            }
        }
    }

    static func withPhysicalUITouchCallback(_ body: () -> Void) {
        let wasActive = isPhysicalUITouchCallbackActive
        isPhysicalUITouchCallbackActive = true
        defer { isPhysicalUITouchCallbackActive = wasActive }
        body()
    }
}

struct TimelineTrackpadTouchPoint: Identifiable, Equatable {
    let id: Int
    let position: CGPoint
}

/// One real UIKit sample from the digitizer. Coalesced samples are consumed in
/// timestamp order; predicted samples never enter this collection and remain a
/// presentation-only hint.
nonisolated struct TimelineTrackpadMeasuredTouchSample: Equatable, Sendable {
    let timestamp: TimeInterval
    let location: CGPoint
}

nonisolated enum TimelineTrackpadMeasuredTouchPolicy {
    static func chronological(
        _ samples: [TimelineTrackpadMeasuredTouchSample]
    ) -> [TimelineTrackpadMeasuredTouchSample] {
        samples.enumerated()
            .filter { $0.element.timestamp.isFinite }
            .sorted { lhs, rhs in
                if lhs.element.timestamp == rhs.element.timestamp {
                    return lhs.offset < rhs.offset
                }
                return lhs.element.timestamp < rhs.element.timestamp
            }
            .map(\.element)
    }
}

/// Predicted UIKit locations may lead the visual preview by roughly one display
/// frame. They never replace the actual terminal touch used by commit/cancel.
enum TimelineTrackpadPredictedTouchPolicy {
    static func previewPoint(
        actual: CGPoint,
        coalesced: CGPoint?,
        predicted: CGPoint?
    ) -> CGPoint {
        predicted ?? coalesced ?? actual
    }
}

enum TimelineTrackpadPanDirection {
    static let fitToViewNavigationSensitivityMultiplier =
        TouchWidgetTrackpadPanPolicy.fitToViewNavigationSensitivityMultiplier

    static func navigationSensitivityMultiplier(isFitToView: Bool) -> CGFloat {
        TouchWidgetTrackpadPanPolicy.navigationSensitivityMultiplier(
            isFitToView: isFitToView
        )
    }

    static func viewportTranslation(
        forTouchTranslation translationX: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        TouchWidgetTrackpadPanPolicy.viewportTranslation(
            forTouchTranslation: translationX,
            isInverted: isInverted
        )
    }

    static func viewportX(
        forTouchX touchX: CGFloat,
        viewportWidth: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        _ = isInverted
        return TouchWidgetTrackpadPanPolicy.viewportX(
            forTouchX: touchX,
            viewportWidth: viewportWidth
        )
    }

    static func logicalTranslation(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        TouchWidgetTrackpadPanPolicy.logicalTranslation(
            forTouchTranslation: translationX,
            touchWidth: touchWidth,
            viewportWidth: viewportWidth
        )
    }

    static func viewportDelta(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        TouchWidgetTrackpadPanPolicy.viewportDelta(
            forTouchTranslation: translationX,
            touchWidth: touchWidth,
            viewportWidth: viewportWidth,
            isInverted: isInverted
        )
    }

    static func navigationFractionDelta(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        sensitivity: CGFloat
    ) -> CGFloat {
        TouchWidgetTrackpadPanPolicy.navigationFractionDelta(
            forTouchTranslation: translationX,
            touchWidth: touchWidth,
            sensitivity: sensitivity
        )
    }

    static func detailPlayheadFrame(
        anchorFrame: Int,
        viewportTranslationX: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int,
        sensitivity: CGFloat
    ) -> Int {
        TouchWidgetTrackpadPanPolicy.detailPlayheadFrame(
            anchorFrame: anchorFrame,
            viewportTranslationX: viewportTranslationX,
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            sensitivity: sensitivity
        )
    }

    static func viewportX(
        forTouchX touchX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        _ = isInverted
        return TouchWidgetTrackpadPanPolicy.viewportX(
            forTouchX: touchX,
            touchWidth: touchWidth,
            viewportWidth: viewportWidth
        )
    }
}

nonisolated enum TimelineTrackpadLatencyDiagnostic {
    static func elapsedMilliseconds(
        beganUptime: CFTimeInterval?,
        now: CFTimeInterval
    ) -> Double {
        guard let beganUptime else { return -1 }
        return max(0, (now - beganUptime) * 1_000)
    }

    static func fields(
        sequenceID: Int,
        beganUptime: CFTimeInterval?,
        now: CFTimeInterval,
        phase: String,
        touchCount: Int,
        changedTouchCount: Int,
        coalescedTouchCount: Int,
        predictedTouchCount: Int,
        mode: String,
        inputKind: String,
        screenMode: String,
        location: CGPoint,
        allowsTwoFingerSlice: Bool,
        preservesKeyboard: Bool,
        isPlaying: Bool = false,
        touchWindowKind: String = "unknown",
        latencyKind: String? = nil
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "touch_sequence_id": .int(sequenceID),
            "phase": .string(phase),
            "screen": .string("editor"),
            "screen_mode": .string(screenMode),
            "input_kind": .string(inputKind),
            "touch_count": .int(touchCount),
            "changed_touch_count": .int(changedTouchCount),
            "coalesced_touch_count": .int(coalescedTouchCount),
            "predicted_touch_count": .int(predictedTouchCount),
            "mode": .string(mode),
            "touch_down_elapsed_ms": .double(elapsedMilliseconds(beganUptime: beganUptime, now: now)),
            "x": .double(Double(location.x)),
            "y": .double(Double(location.y)),
            "allows_two_finger_slice": .bool(allowsTwoFingerSlice),
            "is_text_editing": .bool(preservesKeyboard),
            "preserves_keyboard": .bool(preservesKeyboard),
            "is_playing": .bool(isPlaying),
            "touch_window_kind": .string(touchWindowKind)
        ]
        if let latencyKind {
            fields["latency_kind"] = .string(latencyKind)
        }
        return fields
    }
}

/// Per-drag snap lookup counters for the clip-trim boundary magnet (owner
/// 2026-07-25 "컷 길이 조정 자석 스냅"). The lookups run in
/// `NLEClipStripView`'s SwiftUI trim gesture while the trackpad touch surface
/// owns the `input_touch_trackpad_drag_summary` row, so this shared MainActor
/// accumulator bridges the two: the trim drag records each ghost snap lookup
/// here, and the surface folds the totals into the summary it already emits
/// (whose `snap_lookup_count` was previously hardcoded to 0 with source
/// `trackpad_touch_surface_no_snap_lookup`). Reset at both the surface's
/// touch-sequence begin and the trim gesture's touch-down — whichever fires
/// first — so a later scrub-only sequence can never report a stale trim drag.
@MainActor
final class NLEClipTrimSnapLookupDiagnostics {
    static let shared = NLEClipTrimSnapLookupDiagnostics()

    private(set) var lookupCount = 0
    private(set) var snappedLookupCount = 0
    private(set) var maxCandidateCount = 0
    private(set) var totalMilliseconds: Double = 0

    var roundedTotalMilliseconds: Double {
        (totalMilliseconds * 100).rounded() / 100
    }

    var summarySource: String {
        lookupCount > 0
            ? "nle_clip_trim_boundary_snap_lookup"
            : "trackpad_touch_surface_no_snap_lookup"
    }

    func beginDrag() {
        lookupCount = 0
        snappedLookupCount = 0
        maxCandidateCount = 0
        totalMilliseconds = 0
    }

    func recordLookup(milliseconds: Double, candidateCount: Int, didSnap: Bool) {
        lookupCount += 1
        if didSnap {
            snappedLookupCount += 1
        }
        maxCandidateCount = max(maxCandidateCount, candidateCount)
        totalMilliseconds += max(0, milliseconds)
    }
}

nonisolated struct TimelineTrackpadDragSummaryDiagnostic: Equatable {
    let sequenceID: Int
    let beganUptime: CFTimeInterval
    var latestMode = "none"
    var moveEventCount = 0
    var changedTouchCount = 0
    var maxChangedTouchCount = 0
    var touchSampleCount = 0
    var coalescedTouchCount = 0
    var predictedTouchCount = 0
    var visualCallbackCount = 0
    var modelCommitCount = 0
    var swiftUIPublishCount = 0
    var touchIndicatorLayerUpdateCount = 0
    private var gestureIntentLockMilliseconds: Double?
    private var firstPreviewMilliseconds: Double?
    private var visualLatencyValues: [Double] = []
    private var lastVisualCallbackCompletedUptime: CFTimeInterval?
    private var maxVisualCallbackGapMilliseconds: Double?
    private var pendingReentryUptime: CFTimeInterval?
    private var pendingBlindWindowMilliseconds: Double?
    private var pendingReentryCount = 0
    private var twoFingerPendingUptime: CFTimeInterval?
    private var firstMoveUptime: CFTimeInterval?
    private var lastMoveUptime: CFTimeInterval?
    private var gestureIntentLockUptime: CFTimeInterval?
    private var firstPreviewUptime: CFTimeInterval?
    private var twoFingerDecisionSampleCount = 0
    private var firstTwoFingerDecisionTrace: TimelineTrackpadTwoFingerDecisionTrace?
    private var lockedTwoFingerDecisionTrace: TimelineTrackpadTwoFingerDecisionTrace?
    private var pinchScaleCrossingUptimes: [Int: CFTimeInterval] = [:]
    /// Wall and main-thread CPU cost of the single begin callback
    /// (`onPanBegan` or `onPinchBegan`) this gesture ran. See
    /// `emitMeasuredPanBegan` for what the pair decides.
    private var beginCallbackWallMilliseconds: Double?
    private var beginCallbackCPUMilliseconds: Double?

    init(sequenceID: Int, beganUptime: CFTimeInterval) {
        self.sequenceID = sequenceID
        self.beganUptime = beganUptime
    }

    mutating func recordMove(
        changedTouchCount: Int,
        coalescedTouchCount: Int,
        predictedTouchCount: Int,
        at uptime: CFTimeInterval
    ) {
        moveEventCount += 1
        self.changedTouchCount += changedTouchCount
        maxChangedTouchCount = max(maxChangedTouchCount, changedTouchCount)
        self.coalescedTouchCount += coalescedTouchCount
        self.predictedTouchCount += predictedTouchCount
        touchSampleCount += max(0, changedTouchCount) + max(0, coalescedTouchCount)
        if firstMoveUptime == nil {
            firstMoveUptime = uptime
        }
        lastMoveUptime = uptime
    }

    mutating func recordVisualCallback(
        mode: String,
        moveBeganUptime: CFTimeInterval?,
        callbackCompletedUptime: CFTimeInterval,
        countsAsModelCommit: Bool
    ) {
        latestMode = mode
        visualCallbackCount += 1
        if firstPreviewMilliseconds == nil {
            firstPreviewMilliseconds = max(0, (callbackCompletedUptime - beganUptime) * 1_000)
            firstPreviewUptime = callbackCompletedUptime
        }
        if countsAsModelCommit {
            modelCommitCount += 1
        }
        if let lastVisualCallbackCompletedUptime {
            let gap = max(0, (callbackCompletedUptime - lastVisualCallbackCompletedUptime) * 1_000)
            maxVisualCallbackGapMilliseconds = max(maxVisualCallbackGapMilliseconds ?? 0, gap)
        }
        lastVisualCallbackCompletedUptime = callbackCompletedUptime
        if let pendingReentryUptime {
            let blindMS = max(0, (callbackCompletedUptime - pendingReentryUptime) * 1_000)
            pendingBlindWindowMilliseconds = max(pendingBlindWindowMilliseconds ?? 0, blindMS)
            self.pendingReentryUptime = nil
        }
        guard let moveBeganUptime else { return }
        visualLatencyValues.append(max(0, (callbackCompletedUptime - moveBeganUptime) * 1_000))
    }

    /// A finger-count change dropped an already-locked sequence back into a
    /// pending mode. Until the intent re-locks, the surface emits nothing, so
    /// this window is screen-still time that `touch_visual_callback_gap_max_ms`
    /// reports but never explains.
    mutating func recordPendingReentry(at uptime: CFTimeInterval) {
        guard lastVisualCallbackCompletedUptime != nil else { return }
        pendingReentryCount += 1
        guard pendingReentryUptime == nil else { return }
        pendingReentryUptime = uptime
    }

    mutating func recordModelCommit(mode: String) {
        latestMode = mode
        modelCommitCount += 1
    }

    mutating func recordSwiftUIPublish() {
        swiftUIPublishCount += 1
    }

    mutating func recordTouchIndicatorLayerUpdate() {
        touchIndicatorLayerUpdateCount += 1
    }

    mutating func recordGestureIntentLock(lockedUptime: CFTimeInterval) {
        guard gestureIntentLockMilliseconds == nil else { return }
        gestureIntentLockMilliseconds = max(0, (lockedUptime - beganUptime) * 1_000)
        gestureIntentLockUptime = lockedUptime
    }

    /// Records the begin callback's paired wall/CPU cost. First begin wins: a
    /// sequence that drops back into a pending mode and re-locks must not
    /// restate a second begin over the measured first one, so the summary
    /// carries exactly one begin sample per gesture.
    mutating func recordBeginCallbackCost(
        wallMilliseconds: Double,
        cpuMilliseconds: Double
    ) {
        guard beginCallbackWallMilliseconds == nil,
              wallMilliseconds.isFinite,
              cpuMilliseconds.isFinite
        else { return }
        beginCallbackWallMilliseconds = max(0, wallMilliseconds)
        beginCallbackCPUMilliseconds = max(0, cpuMilliseconds)
    }

    /// Wall time the begin callback spent off-CPU. This difference is the only
    /// quantity that separates synchronous app work from main-thread
    /// starvation, so it is derived here rather than recomputed per reader.
    var beginCallbackDescheduledMilliseconds: Double? {
        guard let beginCallbackWallMilliseconds,
              let beginCallbackCPUMilliseconds
        else { return nil }
        return max(0, beginCallbackWallMilliseconds - beginCallbackCPUMilliseconds)
    }

    mutating func recordTwoFingerPending(at uptime: CFTimeInterval) {
        guard twoFingerPendingUptime == nil else { return }
        twoFingerPendingUptime = uptime
    }

    mutating func recordTwoFingerDecisionTrace(
        _ trace: TimelineTrackpadTwoFingerDecisionTrace,
        at uptime: CFTimeInterval
    ) {
        twoFingerDecisionSampleCount += 1
        if firstTwoFingerDecisionTrace == nil {
            firstTwoFingerDecisionTrace = trace
        }
        if trace.decision != .pending, lockedTwoFingerDecisionTrace == nil {
            lockedTwoFingerDecisionTrace = trace
        }
        guard trace.pinchDistanceMet,
              trace.pinchCentroidDominanceMet,
              trace.pinchVerticalDominanceMet else {
            return
        }
        for (key, threshold) in [
            (5, CGFloat(0.005)),
            (10, CGFloat(0.010)),
            (15, CGFloat(0.015)),
            (20, CGFloat(0.020))
        ]
        where trace.scaleDelta >= threshold && pinchScaleCrossingUptimes[key] == nil {
            pinchScaleCrossingUptimes[key] = uptime
        }
    }

    var shouldEmit: Bool {
        moveEventCount > 0 || visualCallbackCount > 0 || modelCommitCount > 0
    }

    func fields(
        endedUptime: CFTimeInterval,
        phase: String,
        touchCount: Int,
        mode: String,
        inputKind: String,
        screenMode: String,
        location: CGPoint,
        allowsTwoFingerSlice: Bool,
        preservesKeyboard: Bool,
        isPlaying: Bool = false,
        touchWindowKind: String = "unknown",
        snapLookupCount: Int = 0,
        snapCandidateLookupCount: Int = 0,
        snapCandidateLookupMilliseconds: Double = 0,
        snapLookupSource: String = "trackpad_touch_surface_no_snap_lookup"
    ) -> [String: AutomationLogValue] {
        let duration = max(0, endedUptime - beganUptime)
        let rawMoveDuration = max(0, (lastMoveUptime ?? endedUptime) - (firstMoveUptime ?? beganUptime))
        let fallbackMoveDuration = max(0, endedUptime - (firstMoveUptime ?? beganUptime))
        let moveDuration = rawMoveDuration > 0 ? rawMoveDuration : fallbackMoveDuration
        let sampleRate = moveDuration > 0 ? Double(touchSampleCount) / moveDuration : 0
        let maxMoveToVisual = visualLatencyValues.max() ?? -1
        let visualLatencyPercentiles = percentiles([50, 95])
        let firstPreview = firstPreviewMilliseconds ?? -1
        let touchDownToPending = intervalMilliseconds(from: beganUptime, to: twoFingerPendingUptime)
        let pendingToFirstMove = intervalMilliseconds(from: twoFingerPendingUptime, to: firstMoveUptime)
        let firstMoveToModeLock = intervalMilliseconds(from: firstMoveUptime, to: gestureIntentLockUptime)
        let pendingToModeLock = intervalMilliseconds(from: twoFingerPendingUptime, to: gestureIntentLockUptime)
        let modeLockToFirstPreview = intervalMilliseconds(from: gestureIntentLockUptime, to: firstPreviewUptime)
        let firstMoveToFirstPreview = intervalMilliseconds(from: firstMoveUptime, to: firstPreviewUptime)
        let firstTrace = firstTwoFingerDecisionTrace
        let lockedTrace = lockedTwoFingerDecisionTrace
        let beginCallbackWall = roundedMilliseconds(beginCallbackWallMilliseconds)
        let beginCallbackCPU = roundedMilliseconds(beginCallbackCPUMilliseconds)
        let beginCallbackDescheduled = roundedMilliseconds(beginCallbackDescheduledMilliseconds)
        let beginCallbackSource = beginCallbackWallMilliseconds == nil ? "not_observed" : "measured"
        return [
            "touch_sequence_id": .int(sequenceID),
            "phase": .string(phase),
            "screen": .string("editor"),
            "screen_mode": .string(screenMode),
            "input_kind": .string(inputKind),
            "touch_count": .int(touchCount),
            "mode": .string(mode),
            "drag_mode": .string(latestMode),
            "current_session_marker": .bool(true),
            "has_current_session_marker": .bool(true),
            "touch_down_elapsed_ms": .double(max(0, duration * 1_000)),
            "touch_down_to_first_preview_ms": .double(firstPreview),
            "touch_first_preview_latency_ms": .double(firstPreview),
            "touch_down_to_first_preview_source": .string(
                firstPreviewMilliseconds == nil ? "unobserved" : "first_visual_callback"
            ),
            "touch_move_to_visual_ms": .double(maxMoveToVisual),
            "touch_move_to_visual_max_ms": .double(maxMoveToVisual),
            "touch_move_to_visual_p50_ms": .double(visualLatencyPercentiles[50] ?? -1),
            "touch_move_to_visual_p95_ms": .double(visualLatencyPercentiles[95] ?? -1),
            "touch_visual_callback_gap_max_ms": .double(maxVisualCallbackGapMilliseconds ?? -1),
            "pending_visual_blind_window_max_ms": .double(pendingBlindWindowMilliseconds ?? -1),
            "pending_reentry_count": .int(pendingReentryCount),
            "pending_visual_blind_window_source": .string(
                pendingBlindWindowMilliseconds == nil
                    ? "no_mid_sequence_pending_reentry"
                    : "mid_sequence_pending_reentry"
            ),
            "touch_sample_rate_hz": .double(sampleRate),
            "touch_sample_count": .int(touchSampleCount),
            "touch_move_event_count": .int(moveEventCount),
            "gesture_intent_lock_ms": .double(gestureIntentLockMilliseconds ?? -1),
            // Pan and pinch share these four; `drag_mode`/`touch_window_kind`
            // in this same row already say which begin was measured.
            "pan_begin_callback_wall_ms": .double(beginCallbackWall),
            "pan_begin_callback_cpu_ms": .double(beginCallbackCPU),
            "pan_begin_callback_descheduled_ms": .double(beginCallbackDescheduled),
            "pan_begin_callback_source": .string(beginCallbackSource),
            "touch_down_to_two_finger_pending_ms": .double(touchDownToPending),
            "two_finger_pending_to_first_move_ms": .double(pendingToFirstMove),
            "two_finger_pending_to_mode_lock_ms": .double(pendingToModeLock),
            "first_move_to_mode_lock_ms": .double(firstMoveToModeLock),
            "mode_lock_to_first_preview_ms": .double(modeLockToFirstPreview),
            "first_move_to_first_preview_ms": .double(firstMoveToFirstPreview),
            "gesture_arbitration_wait_ms": .double(pendingToFirstMove),
            "gesture_classification_window_ms": .double(firstMoveToModeLock),
            "visual_callback_after_lock_ms": .double(modeLockToFirstPreview),
            "first_move_to_pinch_scale_0p5_ms": .double(
                intervalMilliseconds(from: firstMoveUptime, to: pinchScaleCrossingUptimes[5])
            ),
            "first_move_to_pinch_scale_1p0_ms": .double(
                intervalMilliseconds(from: firstMoveUptime, to: pinchScaleCrossingUptimes[10])
            ),
            "first_move_to_pinch_scale_1p5_ms": .double(
                intervalMilliseconds(from: firstMoveUptime, to: pinchScaleCrossingUptimes[15])
            ),
            "first_move_to_pinch_scale_2p0_ms": .double(
                intervalMilliseconds(from: firstMoveUptime, to: pinchScaleCrossingUptimes[20])
            ),
            "two_finger_decision_sample_count": .int(twoFingerDecisionSampleCount),
            "two_finger_first_decision": .string(firstTrace.map { String(describing: $0.decision) } ?? "unobserved"),
            "two_finger_first_translation_x": .double(Double(firstTrace?.translationX ?? 0)),
            "two_finger_first_translation_y": .double(Double(firstTrace?.translationY ?? 0)),
            "two_finger_first_distance_delta": .double(Double(firstTrace?.distanceDelta ?? 0)),
            "two_finger_first_scale_delta": .double(Double(firstTrace?.scaleDelta ?? 0)),
            "two_finger_first_pinch_scale_met": .bool(firstTrace?.pinchScaleMet ?? false),
            "two_finger_first_pinch_distance_met": .bool(firstTrace?.pinchDistanceMet ?? false),
            "two_finger_first_pinch_centroid_dominance_met": .bool(firstTrace?.pinchCentroidDominanceMet ?? false),
            "two_finger_first_pinch_vertical_dominance_met": .bool(firstTrace?.pinchVerticalDominanceMet ?? false),
            "two_finger_locked_decision": .string(lockedTrace.map { String(describing: $0.decision) } ?? "unobserved"),
            "two_finger_locked_translation_x": .double(Double(lockedTrace?.translationX ?? 0)),
            "two_finger_locked_translation_y": .double(Double(lockedTrace?.translationY ?? 0)),
            "two_finger_locked_distance_delta": .double(Double(lockedTrace?.distanceDelta ?? 0)),
            "two_finger_locked_scale_delta": .double(Double(lockedTrace?.scaleDelta ?? 0)),
            "two_finger_locked_pinch_scale_met": .bool(lockedTrace?.pinchScaleMet ?? false),
            "two_finger_locked_pinch_distance_met": .bool(lockedTrace?.pinchDistanceMet ?? false),
            "two_finger_locked_pinch_centroid_dominance_met": .bool(lockedTrace?.pinchCentroidDominanceMet ?? false),
            "two_finger_locked_pinch_vertical_dominance_met": .bool(lockedTrace?.pinchVerticalDominanceMet ?? false),
            "changed_touch_count": .int(changedTouchCount),
            "coalesced_touch_count": .int(coalescedTouchCount),
            "coalesced_touch_total": .int(coalescedTouchCount),
            "predicted_touch_count": .int(predictedTouchCount),
            "predicted_touch_total": .int(predictedTouchCount),
            "visual_callback_count_per_drag": .int(visualCallbackCount),
            "model_commit_count_per_drag": .int(modelCommitCount),
            "model_commit_count_source": .string("release_callbacks_only"),
            "snap_lookup_count": .int(snapLookupCount),
            "snap_candidate_lookup_count": .int(snapCandidateLookupCount),
            "snap_candidate_lookup_ms": .double(snapCandidateLookupMilliseconds),
            "snap_lookup_count_source": .string(snapLookupSource),
            "render_packet_rebuild_count": .int(0),
            "render_packet_rebuild_count_source": .string("not_observed_by_touch_surface"),
            "swiftui_publish_count_per_drag": .int(swiftUIPublishCount),
            "swiftui_publish_count_source": .string(
                swiftUIPublishCount == 0
                    ? "trackpad_touch_indicator_calayer"
                    : "trackpad_touch_point_state_updates"
            ),
            "touch_indicator_layer_update_count_per_drag": .int(
                touchIndicatorLayerUpdateCount
            ),
            "touch_indicator_layer_update_source": .string(
                "trackpad_touch_indicator_calayer"
            ),
            "x": .double(Double(location.x)),
            "y": .double(Double(location.y)),
            "allows_two_finger_slice": .bool(allowsTwoFingerSlice),
            "is_text_editing": .bool(preservesKeyboard),
            "preserves_keyboard": .bool(preservesKeyboard),
            "is_playing": .bool(isPlaying),
            "touch_window_kind": .string(touchWindowKind)
        ]
    }

    private func percentiles(_ targets: [Double]) -> [Double: Double] {
        guard !visualLatencyValues.isEmpty else { return [:] }
        let sorted = visualLatencyValues.sorted()
        if sorted.count == 1 {
            return Dictionary(uniqueKeysWithValues: targets.map { ($0, sorted[0]) })
        }
        return Dictionary(uniqueKeysWithValues: targets.map { target in
            let clamped = max(0, min(100, target))
            let rank = (clamped / 100) * Double(sorted.count - 1)
            let lower = Int(floor(rank))
            let upper = Int(ceil(rank))
            if lower == upper {
                return (target, sorted[lower])
            }
            let fraction = rank - Double(lower)
            return (target, sorted[lower] + (sorted[upper] - sorted[lower]) * fraction)
        })
    }

    /// An unobserved millisecond value reports `-1` like every other latency
    /// field in this row, so a missing sample can never read as "0 ms, instant".
    private func roundedMilliseconds(_ value: Double?) -> Double {
        guard let value else { return -1 }
        return (value * 100).rounded() / 100
    }

    private func intervalMilliseconds(
        from start: CFTimeInterval?,
        to end: CFTimeInterval?
    ) -> Double {
        guard let start, let end, end >= start else { return -1 }
        let milliseconds = max(0, (end - start) * 1_000)
        return (milliseconds * 100).rounded() / 100
    }
}
