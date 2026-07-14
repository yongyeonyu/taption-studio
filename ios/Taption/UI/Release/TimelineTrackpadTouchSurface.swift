import SwiftUI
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
    static let fitToViewNavigationSensitivityMultiplier: CGFloat = 1.5

    static func navigationSensitivityMultiplier(isFitToView: Bool) -> CGFloat {
        isFitToView ? fitToViewNavigationSensitivityMultiplier : 1
    }

    static func viewportTranslation(
        forTouchTranslation translationX: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        let naturalTranslation = -translationX
        return isInverted ? -naturalTranslation : naturalTranslation
    }

    static func viewportX(
        forTouchX touchX: CGFloat,
        viewportWidth: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        let resolvedViewportWidth = max(0, viewportWidth)
        let clampedTouchX = max(0, min(resolvedViewportWidth, touchX))
        return clampedTouchX
    }

    static func logicalTranslation(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        translationX * viewportScale(touchWidth: touchWidth, viewportWidth: viewportWidth)
    }

    static func viewportDelta(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        let scaledTranslation = logicalTranslation(
            forTouchTranslation: translationX,
            touchWidth: touchWidth,
            viewportWidth: viewportWidth
        )
        return isInverted ? -scaledTranslation : scaledTranslation
    }

    static func navigationFractionDelta(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        sensitivity: CGFloat
    ) -> CGFloat {
        (translationX / max(1, touchWidth)) * sensitivity
    }

    static func detailPlayheadFrame(
        anchorFrame: Int,
        viewportTranslationX: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int,
        sensitivity: CGFloat
    ) -> Int {
        let resolvedTotalFrames = max(totalFrames, 1)
        let frameDelta = CGFloat(resolvedTotalFrames)
            * (viewportTranslationX / max(1, contentWidth))
            * sensitivity
        return FrameClockSync.clampedFrame(
            anchorFrame + Int(frameDelta.rounded()),
            totalFrames: resolvedTotalFrames
        )
    }

    static func viewportX(
        forTouchX touchX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        let scaledTouchX = max(0, min(max(1, touchWidth), touchX))
            * viewportScale(touchWidth: touchWidth, viewportWidth: viewportWidth)
        return viewportX(
            forTouchX: scaledTouchX,
            viewportWidth: viewportWidth,
            isInverted: isInverted
        )
    }

    private static func viewportScale(touchWidth: CGFloat, viewportWidth: CGFloat) -> CGFloat {
        max(1, viewportWidth) / max(1, touchWidth)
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
    private var gestureIntentLockMilliseconds: Double?
    private var firstPreviewMilliseconds: Double?
    private var visualLatencyValues: [Double] = []
    private var lastVisualCallbackCompletedUptime: CFTimeInterval?
    private var maxVisualCallbackGapMilliseconds: Double?
    private var twoFingerPendingUptime: CFTimeInterval?
    private var firstMoveUptime: CFTimeInterval?
    private var lastMoveUptime: CFTimeInterval?
    private var gestureIntentLockUptime: CFTimeInterval?
    private var firstPreviewUptime: CFTimeInterval?
    private var twoFingerDecisionSampleCount = 0
    private var firstTwoFingerDecisionTrace: TimelineTrackpadTwoFingerDecisionTrace?
    private var lockedTwoFingerDecisionTrace: TimelineTrackpadTwoFingerDecisionTrace?
    private var pinchScaleCrossingUptimes: [Int: CFTimeInterval] = [:]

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
        guard let moveBeganUptime else { return }
        visualLatencyValues.append(max(0, (callbackCompletedUptime - moveBeganUptime) * 1_000))
    }

    mutating func recordModelCommit(mode: String) {
        latestMode = mode
        modelCommitCount += 1
    }

    mutating func recordSwiftUIPublish() {
        swiftUIPublishCount += 1
    }

    mutating func recordGestureIntentLock(lockedUptime: CFTimeInterval) {
        guard gestureIntentLockMilliseconds == nil else { return }
        gestureIntentLockMilliseconds = max(0, (lockedUptime - beganUptime) * 1_000)
        gestureIntentLockUptime = lockedUptime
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
        touchWindowKind: String = "unknown"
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
            "touch_sample_rate_hz": .double(sampleRate),
            "touch_sample_count": .int(touchSampleCount),
            "touch_move_event_count": .int(moveEventCount),
            "gesture_intent_lock_ms": .double(gestureIntentLockMilliseconds ?? -1),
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
            "model_commit_count_source": .string("trackpad_visual_callbacks"),
            "snap_lookup_count": .int(0),
            "snap_candidate_lookup_count": .int(0),
            "snap_candidate_lookup_ms": .double(0),
            "snap_lookup_count_source": .string("trackpad_touch_surface_no_snap_lookup"),
            "render_packet_rebuild_count": .int(0),
            "render_packet_rebuild_count_source": .string("not_observed_by_touch_surface"),
            "swiftui_publish_count_per_drag": .int(swiftUIPublishCount),
            "swiftui_publish_count_source": .string("trackpad_touch_point_state_updates"),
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

    private func intervalMilliseconds(
        from start: CFTimeInterval?,
        to end: CFTimeInterval?
    ) -> Double {
        guard let start, let end, end >= start else { return -1 }
        let milliseconds = max(0, (end - start) * 1_000)
        return (milliseconds * 100).rounded() / 100
    }
}

struct TimelineTrackpadTouchSurface: UIViewRepresentable {
    @Binding var touchPoints: [TimelineTrackpadTouchPoint]
    let accessibilityLabel: String
    let accessibilityValue: String
    let editorInterfaceSettings: EditorInterfaceSettings
    let preservesKeyboardOnTouch: Bool
    let onKeyboardPreservingTouchBegan: () -> Void
    let onKeyboardPreservingTouchEnded: () -> Void
    let onTouchShouldDismissEditing: () -> Bool
    let onPanBegan: (CGPoint) -> Void
    let onPanChanged: (CGFloat, CGPoint) -> Void
    let onPanEnded: (CGFloat, CGPoint) -> Void
    let onDoubleTap: (CGPoint) -> Void
    let allowsTwoFingerSlice: Bool
    let isPlaying: Bool
    let onTwoFingerSliceTriggered: () -> Void
    let onTwoFingerTapTriggered: () -> Void
    let onTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void
    let onPinchBegan: () -> Void
    let onPinchChanged: (CGFloat) -> Void
    let onPinchEnded: (CGFloat) -> Void
    let onPlayheadDragBegan: (CGPoint) -> Void
    let onPlayheadDragChanged: (CGPoint) -> Void
    let onPlayheadDragEnded: (CGPoint) -> Void
    let onPlayheadMovementModeChanged: (Bool) -> Void
    let forcesPlayheadMovementMode: Bool
    let automationTwoFingerSliceReplayToken: Int

    func makeUIView(context: Context) -> TimelineTrackpadUIView {
        let view = TimelineTrackpadUIView()
        view.isMultipleTouchEnabled = true
        updateCallbacks(on: view)
        updateAccessibility(on: view)
        return view
    }

    func updateUIView(_ uiView: TimelineTrackpadUIView, context: Context) {
        updateCallbacks(on: uiView)
        updateAccessibility(on: uiView)
        uiView.performAutomationTwoFingerSliceReplayIfNeeded(token: automationTwoFingerSliceReplayToken)
    }

    private func updateCallbacks(on view: TimelineTrackpadUIView) {
        view.onTouchPointsChanged = { points in
            touchPoints = points
        }
        view.preservesKeyboardOnTouch = preservesKeyboardOnTouch
        view.onKeyboardPreservingTouchBegan = onKeyboardPreservingTouchBegan
        view.onKeyboardPreservingTouchEnded = onKeyboardPreservingTouchEnded
        view.onTouchShouldDismissEditing = onTouchShouldDismissEditing
        view.onPanBegan = onPanBegan
        view.onPanChanged = onPanChanged
        view.onPanEnded = onPanEnded
        view.onDoubleTap = onDoubleTap
        view.allowsTwoFingerSlice = allowsTwoFingerSlice
        view.isPlaying = isPlaying
        view.onTwoFingerSliceTriggered = onTwoFingerSliceTriggered
        view.onTwoFingerTapTriggered = onTwoFingerTapTriggered
        view.onTwoFingerSliceVisualOffsetChanged = onTwoFingerSliceVisualOffsetChanged
        view.onPinchBegan = onPinchBegan
        view.onPinchChanged = onPinchChanged
        view.onPinchEnded = onPinchEnded
        view.onPlayheadDragBegan = onPlayheadDragBegan
        view.onPlayheadDragChanged = onPlayheadDragChanged
        view.onPlayheadDragEnded = onPlayheadDragEnded
        view.onPlayheadMovementModeChanged = onPlayheadMovementModeChanged
        view.forcesPlayheadMovementMode = forcesPlayheadMovementMode
    }

    private func updateAccessibility(on view: TimelineTrackpadUIView) {
        view.isAccessibilityElement = true
        view.accessibilityLabel = accessibilityLabel
        view.accessibilityValue = accessibilityValue
        view.accessibilityIdentifier = "trackpad.timeline"
    }
}

final class TimelineTrackpadUIView: UIView {
    private static var doubleTapInterval: CFTimeInterval { TimelineTrackpadGesturePolicy.doubleTapInterval }
    private static var doubleTapMaximumDistance: CGFloat { TimelineTrackpadGesturePolicy.doubleTapMaximumDistance }
    private static let physicalUITouchEventSource = "ui_touch"
    private static let physicalUITouchEventPath = "physical_uikit_callback"

    enum SuppressedTouchSequence {
        case none
        case doubleTap
        case editingDismiss
    }

    enum InteractionMode {
        case none
        case singleFingerPending
        case pan
        case twoFingerPending
        case twoFingerSlice
        case singleFingerPlayheadDrag
        case pinch
    }

    private struct TwoFingerTouchSample {
        let centroid: CGPoint
        let distance: CGFloat
    }

    var onTouchPointsChanged: ([TimelineTrackpadTouchPoint]) -> Void = { _ in }
    var preservesKeyboardOnTouch = false
    var onKeyboardPreservingTouchBegan: () -> Void = {}
    var onKeyboardPreservingTouchEnded: () -> Void = {}
    var onTouchShouldDismissEditing: () -> Bool = { false }
    var onPanBegan: (CGPoint) -> Void = { _ in }
    var onPanChanged: (CGFloat, CGPoint) -> Void = { _, _ in }
    var onPanEnded: (CGFloat, CGPoint) -> Void = { _, _ in }
    var onDoubleTap: (CGPoint) -> Void = { _ in }
    var allowsTwoFingerSlice = true
    var isPlaying = false
    var onTwoFingerSliceTriggered: () -> Void = {}
    var onTwoFingerTapTriggered: () -> Void = {}
    var onTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void = { _ in }
    var onPinchBegan: () -> Void = {}
    var onPinchChanged: (CGFloat) -> Void = { _ in }
    var onPinchEnded: (CGFloat) -> Void = { _ in }
    var onPlayheadDragBegan: (CGPoint) -> Void = { _ in }
    var onPlayheadDragChanged: (CGPoint) -> Void = { _ in }
    var onPlayheadDragEnded: (CGPoint) -> Void = { _ in }
    var onPlayheadMovementModeChanged: (Bool) -> Void = { _ in }
    var forcesPlayheadMovementMode = false

    private var activeTouches: [UITouch: CGPoint] = [:]
    private var startTouchPoints: [UITouch: CGPoint] = [:]
    private var mode: InteractionMode = .none
    private var lastPanTranslationX: CGFloat = 0
    private var lastPanLocation: CGPoint = .zero
    private var panTranslationCarryoverX: CGFloat = 0
    private var pinchStartDistance: CGFloat = 1
    private var lastPinchMagnification: CGFloat = 1
    private var twoFingerStartCentroid: CGPoint = .zero
    private var twoFingerLatestCentroid: CGPoint = .zero
    private var twoFingerStartTimestamp: CFTimeInterval = 0
    private var singleFingerStartTimestamp: CFTimeInterval = 0
    private var singleFingerPlayheadHoldWorkItem: DispatchWorkItem?
    private var lastPlayheadDragLocation: CGPoint = .zero
    private var didEmitPlayheadDragChange = false
    private var isPlayheadMovementModeActive = false
    private var lastSingleTapTimestamp: CFTimeInterval = 0
    private var lastSingleTapLocation: CGPoint = .zero
    private var lastMultiTouchInteractionTimestamp: CFTimeInterval?
    private var suppressedTouchSequence: SuppressedTouchSequence = .none
    private var isKeyboardPreservingTouchActive = false
    private var lastPublishedTouchPoints: [TimelineTrackpadTouchPoint] = []
    private var pendingTouchPoints: [TimelineTrackpadTouchPoint] = []
    private var hasPendingTouchPointPublish = false
    private var touchLatencySequenceID = 0
    private var touchSequenceBeganUptime: CFTimeInterval?
    private var didLogFirstModeLockLatency = false
    private var didLogFirstPreviewLatency = false
    private var dragSummaryDiagnostic: TimelineTrackpadDragSummaryDiagnostic?
    private var currentMoveBeganUptime: CFTimeInterval?
    private var projectedSingleFingerVisualPoint: CGPoint?
    private var projectedTwoFingerVisualSample: TwoFingerTouchSample?
    private var lastAutomationTwoFingerSliceReplayToken = 0
    private var twoFingerSliceTemporalDetentState = PlayheadSliceTemporalDetentState()
    private var twoFingerSliceTemporalPromotionWorkItem: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureView()
    }

    deinit {
        singleFingerPlayheadHoldWorkItem?.cancel()
        twoFingerSliceTemporalPromotionWorkItem?.cancel()
    }

    private func configureView() {
        backgroundColor = .clear
        isOpaque = false
        isExclusiveTouch = false
        isMultipleTouchEnabled = true
    }

    func performAutomationTwoFingerSliceReplayIfNeeded(token: Int) {
        guard token > 0, token != lastAutomationTwoFingerSliceReplayToken else { return }
        lastAutomationTwoFingerSliceReplayToken = token
        performAutomationTwoFingerSliceReplay()
    }

    private func performAutomationTwoFingerSliceReplay() {
        guard allowsTwoFingerSlice else {
            InteractionDiagnosticsLogger.shared.log(
                "input_touch_trackpad_replay",
                fields: [
                    "touch_replay_source": .string("xcui_internal_two_finger_slice_replay"),
                    "touch_replay_status": .string("blocked"),
                    "touch_replay_reason": .string("two_finger_slice_disabled"),
                    "touch_window_kind": .string("two_finger_slice"),
                    "allows_two_finger_slice": .bool(false)
                ],
                flush: true
            )
            return
        }

        let replaySource = "xcui_internal_two_finger_slice_replay"
        let beganUptime = CACurrentMediaTime()
        let startCentroid = CGPoint(x: max(1, bounds.midX), y: max(48, bounds.midY))
        let endCentroid = CGPoint(x: startCentroid.x, y: max(0, startCentroid.y - 42))
        let decisionTrace = TimelineTrackpadGesturePolicy.twoFingerDecisionTrace(
            startCentroid: startCentroid,
            currentCentroid: endCentroid,
            startDistance: 84,
            currentDistance: 84,
            allowsSlice: allowsTwoFingerSlice
        )
        guard decisionTrace.decision == .slice else {
            InteractionDiagnosticsLogger.shared.log(
                "input_touch_trackpad_replay",
                fields: [
                    "touch_replay_source": .string(replaySource),
                    "touch_replay_status": .string("blocked"),
                    "touch_replay_reason": .string("policy_not_slice"),
                    "touch_window_kind": .string("two_finger_slice"),
                    "allows_two_finger_slice": .bool(allowsTwoFingerSlice)
                ],
                flush: true
            )
            return
        }

        touchLatencySequenceID += 1
        let sequenceID = touchLatencySequenceID
        var diagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: sequenceID,
            beganUptime: beganUptime
        )
        diagnostic.recordTwoFingerPending(at: beganUptime)

        var beganFields = TimelineTrackpadLatencyDiagnostic.fields(
            sequenceID: sequenceID,
            beganUptime: beganUptime,
            now: beganUptime,
            phase: "began",
            touchCount: 2,
            changedTouchCount: 2,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            mode: "two_finger_pending",
            inputKind: "multi_touch",
            screenMode: preservesKeyboardOnTouch ? "editor_text_editing" : "editor",
            location: startCentroid,
            allowsTwoFingerSlice: allowsTwoFingerSlice,
            preservesKeyboard: preservesKeyboardOnTouch,
            isPlaying: isPlaying,
            touchWindowKind: "two_finger_slice"
        )
        beganFields["touch_replay_source"] = .string(replaySource)
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad",
            fields: beganFields,
            flush: false
        )

        var pendingFields = beganFields
        pendingFields["phase"] = .string("mode")
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad_mode",
            fields: pendingFields,
            flush: false
        )

        let moveUptime = CACurrentMediaTime()
        diagnostic.recordMove(
            changedTouchCount: 2,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            at: moveUptime
        )
        diagnostic.recordTwoFingerDecisionTrace(decisionTrace, at: moveUptime)
        diagnostic.recordGestureIntentLock(lockedUptime: moveUptime)

        var sliceModeFields = TimelineTrackpadLatencyDiagnostic.fields(
            sequenceID: sequenceID,
            beganUptime: beganUptime,
            now: moveUptime,
            phase: "mode",
            touchCount: 2,
            changedTouchCount: 0,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            mode: "two_finger_slice",
            inputKind: "multi_touch",
            screenMode: preservesKeyboardOnTouch ? "editor_text_editing" : "editor",
            location: endCentroid,
            allowsTwoFingerSlice: allowsTwoFingerSlice,
            preservesKeyboard: preservesKeyboardOnTouch,
            isPlaying: isPlaying,
            touchWindowKind: "two_finger_slice"
        )
        sliceModeFields["touch_replay_source"] = .string(replaySource)
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad_mode",
            fields: sliceModeFields,
            flush: true
        )

        TimelineTrackpadAutomationProofContext.isTwoFingerSliceReplayActive = true
        defer {
            TimelineTrackpadAutomationProofContext.isTwoFingerSliceReplayActive = false
        }

        let visualOffset = TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
            startCentroid: startCentroid,
            currentCentroid: endCentroid
        )
        onTwoFingerSliceVisualOffsetChanged(visualOffset)
        diagnostic.recordVisualCallback(
            mode: "two_finger_slice",
            moveBeganUptime: moveUptime,
            callbackCompletedUptime: CACurrentMediaTime(),
            countsAsModelCommit: false
        )

        onTwoFingerSliceTriggered()
        diagnostic.recordModelCommit(mode: "two_finger_slice")
        onTwoFingerSliceVisualOffsetChanged(0)

        var summaryFields = diagnostic.fields(
            endedUptime: CACurrentMediaTime(),
            phase: "ended",
            touchCount: 2,
            mode: "two_finger_slice",
            inputKind: "multi_touch",
            screenMode: preservesKeyboardOnTouch ? "editor_text_editing" : "editor",
            location: endCentroid,
            allowsTwoFingerSlice: allowsTwoFingerSlice,
            preservesKeyboard: preservesKeyboardOnTouch,
            isPlaying: isPlaying,
            touchWindowKind: "two_finger_slice"
        )
        summaryFields["touch_replay_source"] = .string(replaySource)
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad_drag_summary",
            fields: summaryFields,
            flush: true
        )
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let point = touch.location(in: self)
            activeTouches[touch] = point
            startTouchPoints[touch] = point
        }
        if activeTouches.count == touches.count {
            beginTouchLatencySequence()
        }
        logTouchInput(phase: "began", touches: touches, event: event)
        beginKeyboardPreservingTouchIfNeeded()
        refreshTouchPoints(immediate: true)
        guard suppressedTouchSequence == .none else {
            return
        }
        if onTouchShouldDismissEditing() {
            suppressedTouchSequence = .editingDismiss
            return
        }
        if handlePossibleDoubleTap(touches) {
            return
        }
        beginModeIfNeeded()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard suppressedTouchSequence == .none else { return }
        let moveBeganUptime = CACurrentMediaTime()
        currentMoveBeganUptime = moveBeganUptime
        recordDragMove(touches: touches, event: event, at: moveBeganUptime)
        for touch in touches {
            activeTouches[touch] = touch.location(in: self)
        }
        projectedSingleFingerVisualPoint = projectedSingleFingerPoint(for: touches, event: event)
        projectedTwoFingerVisualSample = projectedTwoFingerSample(for: touches, event: event)
        defer {
            projectedSingleFingerVisualPoint = nil
            projectedTwoFingerVisualSample = nil
        }
        refreshTouchPoints()
        if activeTouches.count >= 2 {
            handleTwoFingerMove()
        } else if activeTouches.count == 1 {
            handleSingleFingerMove()
        }
        currentMoveBeganUptime = nil
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishEndedTouches(touches, phase: "ended", event: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishEndedTouches(touches, phase: "cancelled", event: event)
    }

    private func beginModeIfNeeded() {
        if activeTouches.count >= 2 {
            ensureTwoFingerPendingMode()
        } else if activeTouches.count == 1 {
            if forcesPlayheadMovementMode {
                ensureForcedPlayheadDragMode()
                return
            }
            ensureSingleFingerPendingMode()
        }
    }

    private func ensureForcedPlayheadDragMode() {
        guard mode != .singleFingerPlayheadDrag else { return }
        let point = currentSingleTouchPoint() ?? .zero
        ensureSingleFingerPendingMode()
        beginPlayheadDragFromSingleFingerPending(at: point, emitCurrentLocation: true)
    }

    private func ensureSingleFingerPendingMode() {
        guard mode != .singleFingerPending else { return }
        finishCurrentMode()
        cancelSingleFingerPlayheadHoldLock()
        mode = .singleFingerPending
        resetStartPoints()
        singleFingerStartTimestamp = CACurrentMediaTime()
        lastPanTranslationX = 0
        lastPanLocation = currentSingleTouchPoint() ?? .zero
        panTranslationCarryoverX = 0
        lastPlayheadDragLocation = currentSingleTouchPoint() ?? .zero
        didEmitPlayheadDragChange = false
        logTouchMode("single_finger_pending")
        scheduleSingleFingerPlayheadHoldLock()
    }

    private func ensurePanMode() {
        guard mode != .pan else { return }
        finishCurrentMode()
        cancelSingleFingerPlayheadHoldLock()
        mode = .pan
        resetStartPoints()
        lastPanTranslationX = 0
        lastPanLocation = currentSingleTouchPoint() ?? .zero
        panTranslationCarryoverX = 0
        logTouchMode("pan")
        onPanBegan(currentSingleTouchPoint() ?? lastPanLocation)
    }

    private func ensurePinchMode() {
        guard mode != .pinch else { return }
        finishCurrentMode()
        cancelSingleFingerPlayheadHoldLock()
        mode = .pinch
        lastMultiTouchInteractionTimestamp = CACurrentMediaTime()
        EditorMultiFingerUndoRedoGestureSuppression.suppressUndoForCurrentPinchSession()
        resetStartPoints()
        let sample = currentTwoFingerTouchSample()
        pinchStartDistance = max(1, sample.distance)
        lastPinchMagnification = 1
        logTouchMode("pinch")
        onPinchBegan()
    }

    private func ensureTwoFingerPendingMode() {
        guard mode != .twoFingerPending else { return }
        finishCurrentMode()
        mode = .twoFingerPending
        lastMultiTouchInteractionTimestamp = CACurrentMediaTime()
        resetStartPoints()
        let sample = currentTwoFingerTouchSample()
        pinchStartDistance = max(1, sample.distance)
        twoFingerStartCentroid = sample.centroid
        twoFingerLatestCentroid = twoFingerStartCentroid
        twoFingerStartTimestamp = CACurrentMediaTime()
        dragSummaryDiagnostic?.recordTwoFingerPending(at: twoFingerStartTimestamp)
        twoFingerSliceTemporalDetentState.reset()
        resetTwoFingerSliceVisualOffset()
        lastPinchMagnification = 1
        didEmitPlayheadDragChange = false
        logTouchMode("two_finger_pending")
    }

    private func beginTwoFingerSliceFromPending(initialVisualCentroid: CGPoint? = nil) {
        guard mode == .twoFingerPending else { return }
        finishCurrentMode()
        mode = .twoFingerSlice
        setPlayheadMovementModeActive(false)
        logTouchMode("two_finger_slice", flush: true)
        emitTwoFingerSliceVisualOffset(currentCentroid: initialVisualCentroid)
    }

    private func beginPinchFromPending() {
        guard mode == .twoFingerPending else {
            ensurePinchMode()
            return
        }
        mode = .pinch
        EditorMultiFingerUndoRedoGestureSuppression.suppressUndoForCurrentPinchSession()
        lastPinchMagnification = currentPinchMagnification()
        logTouchMode("pinch")
        onPinchBegan()
        logFirstPreviewLatencyIfNeeded(kind: "pinch_initial")
        onPinchChanged(lastPinchMagnification)
        recordVisualDragCallback()
    }

    private func beginPanFromSingleFingerPending() {
        guard mode == .singleFingerPending else {
            ensurePanMode()
            return
        }
        cancelSingleFingerPlayheadHoldLock()
        mode = .pan
        // Keep only the overflow beyond the dead zone so drag starts immediately
        // without snapping backward on the next move event.
        panTranslationCarryoverX = TimelineTrackpadGesturePolicy.panTranslationWhenPromotingFromPending(
            pendingTranslationX: currentPanTranslationX()
        )
        resetStartPoints()
        lastPanTranslationX = resolvedPanVisualTranslationX()
        lastPanLocation = currentSingleFingerVisualPoint() ?? lastPanLocation
        logTouchMode("pan")
        onPanBegan(lastPanLocation)
        logFirstPreviewLatencyIfNeeded(kind: "pan_initial")
        onPanChanged(lastPanTranslationX, lastPanLocation)
        recordVisualDragCallback()
    }

    private func beginPlayheadDragFromSingleFingerPending(at point: CGPoint, emitCurrentLocation: Bool) {
        guard mode == .singleFingerPending else { return }
        cancelSingleFingerPlayheadHoldLock()
        mode = .singleFingerPlayheadDrag
        lastPlayheadDragLocation = point
        didEmitPlayheadDragChange = false
        setPlayheadMovementModeActive(true)
        logTouchMode("playhead_drag", flush: true)
        onPlayheadDragBegan(point)
        if emitCurrentLocation {
            didEmitPlayheadDragChange = true
            logFirstPreviewLatencyIfNeeded(kind: "playhead_drag_initial")
            onPlayheadDragChanged(point)
            recordVisualDragCallback()
        }
    }

    private func handleSingleFingerMove() {
        switch mode {
        case .pan:
            let translation = resolvedPanVisualTranslationX()
            lastPanTranslationX = translation
            lastPanLocation = currentSingleFingerVisualPoint() ?? lastPanLocation
            logFirstPreviewLatencyIfNeeded(kind: "pan_changed")
            onPanChanged(translation, lastPanLocation)
            recordVisualDragCallback()
        case .singleFingerPlayheadDrag:
            guard let point = currentSingleFingerVisualPoint() else { return }
            lastPlayheadDragLocation = point
            didEmitPlayheadDragChange = true
            logFirstPreviewLatencyIfNeeded(kind: "playhead_drag_changed")
            onPlayheadDragChanged(point)
            recordVisualDragCallback()
        case .singleFingerPending:
            guard let startPoint = currentSingleTouchStartPoint(),
                  let point = currentSingleTouchPoint() else {
                return
            }
            if forcesPlayheadMovementMode {
                beginPlayheadDragFromSingleFingerPending(at: startPoint, emitCurrentLocation: false)
                let previewPoint = currentSingleFingerVisualPoint() ?? point
                lastPlayheadDragLocation = previewPoint
                didEmitPlayheadDragChange = true
                logFirstPreviewLatencyIfNeeded(kind: "forced_playhead_drag_changed")
                onPlayheadDragChanged(previewPoint)
                recordVisualDragCallback()
                return
            }
            let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
                startPoint: startPoint,
                currentPoint: point,
                elapsedTime: CACurrentMediaTime() - singleFingerStartTimestamp
            )
            switch decision {
            case .pending:
                break
            case .pan:
                beginPanFromSingleFingerPending()
            case .playheadDrag:
                beginPlayheadDragFromSingleFingerPending(at: point, emitCurrentLocation: false)
            }
        case .twoFingerPending, .twoFingerSlice, .pinch, .none:
            ensureSingleFingerPendingMode()
            handleSingleFingerMove()
        }
    }

    private func handleTwoFingerMove() {
        switch mode {
        case .pinch:
            let sample = projectedTwoFingerVisualSample ?? currentTwoFingerTouchSample()
            let magnification = currentPinchMagnification(distance: sample.distance)
            lastPinchMagnification = magnification
            logFirstPreviewLatencyIfNeeded(kind: "pinch_changed")
            onPinchChanged(magnification)
            recordVisualDragCallback()
        case .twoFingerSlice:
            let sample = currentTwoFingerTouchSample()
            twoFingerLatestCentroid = sample.centroid
            emitTwoFingerSliceVisualOffset(currentCentroid: projectedTwoFingerVisualSample?.centroid)
        case .twoFingerPending:
            let sample = currentTwoFingerTouchSample()
            twoFingerLatestCentroid = sample.centroid
            let decisionTrace = TimelineTrackpadGesturePolicy.twoFingerDecisionTrace(
                startCentroid: twoFingerStartCentroid,
                currentCentroid: twoFingerLatestCentroid,
                startDistance: pinchStartDistance,
                currentDistance: sample.distance,
                allowsSlice: allowsTwoFingerSlice
            )
            dragSummaryDiagnostic?.recordTwoFingerDecisionTrace(
                decisionTrace,
                at: currentMoveBeganUptime ?? CACurrentMediaTime()
            )
            switch decisionTrace.decision {
            case .pending:
                break
            case .slice:
                beginTwoFingerSliceFromPending(initialVisualCentroid: projectedTwoFingerVisualSample?.centroid)
            case .pinch:
                resetTwoFingerSliceVisualOffset()
                beginPinchFromPending()
            }
        case .singleFingerPending, .singleFingerPlayheadDrag, .pan, .none:
            ensureTwoFingerPendingMode()
            handleTwoFingerMove()
        }
    }

    private func finishEndedTouches(_ touches: Set<UITouch>, phase: String, event: UIEvent?) {
        let now = CACurrentMediaTime()
        // Prediction is presentation-only. Commit/cancel always resolves from
        // UIKit's actual terminal touch locations.
        for touch in touches where activeTouches[touch] != nil {
            activeTouches[touch] = touch.location(in: self)
        }
        markMultiTouchInteractionTimestampIfNeeded(now: now)
        if handleSystemDoubleTap(touches, currentTime: now) {
            logTouchInput(phase: phase, touches: touches, event: event, flush: true)
            return
        }
        if suppressedTouchSequence != .none {
            finishSuppressedTap(touches)
            logTouchInput(phase: phase, touches: touches, event: event, flush: true)
            return
        }
        updateSingleTapCandidateIfNeeded()
        let endingAllActiveTouches = touches.allSatisfy { activeTouches[$0] != nil }
            && touches.count >= activeTouches.count
        finishCurrentMode(endingAllActiveTouches: endingAllActiveTouches)
        for touch in touches {
            activeTouches.removeValue(forKey: touch)
            startTouchPoints.removeValue(forKey: touch)
        }
        refreshTouchPoints(immediate: true)
        logTouchInput(phase: phase, touches: touches, event: event, flush: activeTouches.isEmpty)
        if activeTouches.isEmpty {
            endKeyboardPreservingTouchIfNeeded()
            mode = .none
            lastPanTranslationX = 0
            lastPinchMagnification = 1
            setPlayheadMovementModeActive(false)
            finishTouchLatencySequence(phase: phase)
            return
        }
        mode = .none
        beginModeIfNeeded()
    }

    private func handlePossibleDoubleTap(_ touches: Set<UITouch>) -> Bool {
        let now = CACurrentMediaTime()
        guard TimelineTrackpadGesturePolicy.allowsDoubleTap(
            currentTime: now,
            lastMultiTouchInteractionTime: lastMultiTouchInteractionTimestamp
        ) else {
            lastSingleTapTimestamp = 0
            lastSingleTapLocation = .zero
            suppressedTouchSequence = .none
            return false
        }
        guard activeTouches.count == 1,
              touches.count == 1,
              let touch = touches.first,
              mode != .twoFingerPending,
              mode != .singleFingerPlayheadDrag,
              mode != .pinch else {
            if suppressedTouchSequence == .doubleTap {
                suppressedTouchSequence = .none
            }
            return false
        }
        let location = touch.location(in: self)
        let isDoubleTap = lastSingleTapTimestamp > 0
            && (now - lastSingleTapTimestamp) <= Self.doubleTapInterval
            && location.squaredDistance(to: lastSingleTapLocation) <= Self.doubleTapMaximumDistance * Self.doubleTapMaximumDistance
        suppressedTouchSequence = isDoubleTap ? .doubleTap : .none
        if isDoubleTap {
            finishCurrentMode()
            lastSingleTapTimestamp = 0
            lastSingleTapLocation = .zero
            onDoubleTap(location)
            logTouchMode("double_tap", flush: true)
        }
        return isDoubleTap
    }

    private func finishSuppressedTap(_ touches: Set<UITouch>) {
        for touch in touches {
            activeTouches.removeValue(forKey: touch)
            startTouchPoints.removeValue(forKey: touch)
        }
        refreshTouchPoints(immediate: true)
        if activeTouches.isEmpty {
            endKeyboardPreservingTouchIfNeeded()
        }
        cancelSingleFingerPlayheadHoldLock()
        suppressedTouchSequence = .none
        mode = .none
        lastPanTranslationX = 0
        lastPinchMagnification = 1
        setPlayheadMovementModeActive(false)
    }

    private func handleSystemDoubleTap(_ touches: Set<UITouch>, currentTime: CFTimeInterval) -> Bool {
        guard TimelineTrackpadGesturePolicy.allowsDoubleTap(
            currentTime: currentTime,
            lastMultiTouchInteractionTime: lastMultiTouchInteractionTimestamp
        ) else {
            lastSingleTapTimestamp = 0
            lastSingleTapLocation = .zero
            return false
        }
        guard touches.count == 1,
              let touch = touches.first,
              touch.tapCount >= 2,
              activeTouches.count == 1,
              abs(lastPanTranslationX) < 6,
              mode == .pan || mode == .none || mode == .singleFingerPending else {
            return false
        }

        let location = touch.location(in: self)
        for touch in touches {
            activeTouches.removeValue(forKey: touch)
            startTouchPoints.removeValue(forKey: touch)
        }
        refreshTouchPoints()
        cancelSingleFingerPlayheadHoldLock()
        suppressedTouchSequence = .none
        mode = .none
        lastPanTranslationX = 0
        lastPinchMagnification = 1
        lastSingleTapTimestamp = 0
        lastSingleTapLocation = .zero
        setPlayheadMovementModeActive(false)
        onDoubleTap(location)
        return true
    }

    private func markMultiTouchInteractionTimestampIfNeeded(now: CFTimeInterval) {
        guard mode == .pinch || mode == .twoFingerPending || activeTouches.count >= 2 else {
            return
        }
        lastMultiTouchInteractionTimestamp = now
    }

    private func updateSingleTapCandidateIfNeeded() {
        guard activeTouches.count == 1, let location = activeTouches.values.first else { return }
        switch mode {
        case .pan:
            guard abs(lastPanTranslationX) < 6 else { return }
        case .singleFingerPending:
            guard currentSingleFingerTravelDistanceSquared() < 36 else { return }
        default:
            return
        }
        lastSingleTapTimestamp = CACurrentMediaTime()
        lastSingleTapLocation = location
    }

    private func finishCurrentMode(endingAllActiveTouches: Bool = true) {
        switch mode {
        case .pan:
            let actualTranslation = resolvedPanTranslationX()
            let actualLocation = currentSingleTouchPoint() ?? lastPanLocation
            lastPanTranslationX = actualTranslation
            lastPanLocation = actualLocation
            onPanEnded(actualTranslation, actualLocation)
            recordModelCommitCallback()
            panTranslationCarryoverX = 0
        case .singleFingerPlayheadDrag:
            if didEmitPlayheadDragChange {
                let actualLocation = currentSingleTouchPoint() ?? lastPlayheadDragLocation
                lastPlayheadDragLocation = actualLocation
                onPlayheadDragEnded(actualLocation)
                recordModelCommitCallback()
            }
            setPlayheadMovementModeActive(false)
        case .pinch:
            let actualMagnification = currentPinchMagnification()
            lastPinchMagnification = actualMagnification
            onPinchEnded(actualMagnification)
            recordModelCommitCallback()
            setPlayheadMovementModeActive(false)
        case .twoFingerSlice:
            twoFingerLatestCentroid = currentTwoFingerTouchSample().centroid
            let finalVisualOffset = emitTwoFingerSliceVisualOffset(
                currentCentroid: twoFingerLatestCentroid
            )
            if SubtitleSegmentSliceGesture.trackpadAction(offsetY: finalVisualOffset) != nil {
                TimelineTrackpadAutomationProofContext.withPhysicalUITouchCallback {
                    onTwoFingerSliceTriggered()
                }
                recordModelCommitCallback()
            }
            resetTwoFingerSliceVisualOffset()
            setPlayheadMovementModeActive(false)
        case .singleFingerPending:
            cancelSingleFingerPlayheadHoldLock()
            setPlayheadMovementModeActive(false)
        case .twoFingerPending:
            if endingAllActiveTouches {
                finishTwoFingerTapIfNeeded()
            }
            resetTwoFingerSliceVisualOffset()
            setPlayheadMovementModeActive(false)
        case .none:
            resetTwoFingerSliceVisualOffset()
            setPlayheadMovementModeActive(false)
        }
    }

    private func finishTwoFingerTapIfNeeded() {
        guard allowsTwoFingerSlice else { return }
        let sample = currentTwoFingerTouchSample()
        let elapsedTime = max(0, CACurrentMediaTime() - twoFingerStartTimestamp)
        guard TimelineTrackpadGesturePolicy.isTwoFingerTap(
            startCentroid: twoFingerStartCentroid,
            currentCentroid: sample.centroid,
            startDistance: pinchStartDistance,
            currentDistance: sample.distance,
            elapsedTime: elapsedTime
        ) else {
            return
        }
        TimelineTrackpadAutomationProofContext.withPhysicalUITouchCallback {
            onTwoFingerTapTriggered()
        }
        logTouchMode("two_finger_tap", flush: true)
        recordModelCommitCallback()
    }

    @discardableResult
    private func emitTwoFingerSliceVisualOffset(currentCentroid: CGPoint? = nil) -> CGFloat {
        logFirstPreviewLatencyIfNeeded(kind: "two_finger_slice_visual_offset")
        let rawOffset = TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
            startCentroid: twoFingerStartCentroid,
            currentCentroid: currentCentroid ?? twoFingerLatestCentroid
        )
        // Apply the split detent to the offset that drives BOTH the visual grip and
        // the committed action, so the drag genuinely catches at the split (~50%) and
        // delete only fires once the pull clearly passes the detent band.
        let splitOffset = rawOffset < 0
            ? -SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
            : SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        // First offset past this surface's finger-travel plateau (split + band
        // == delete threshold), so a 0.5 s hold escalates cleanly to delete.
        let deleteOffset = rawOffset < 0
            ? -SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold
            : SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold
        let temporallyResolvedOffset = twoFingerSliceTemporalDetentState.resolve(
            rawOffsetY: rawOffset,
            splitOffsetY: splitOffset,
            deleteOffsetY: deleteOffset,
            now: CACurrentMediaTime()
        )
        let visualOffset = SubtitleSegmentSliceGesture.detentedActionOffsetY(
            rawOffsetY: temporallyResolvedOffset
        )
        scheduleTwoFingerSliceTemporalPromotionIfNeeded(now: CACurrentMediaTime())
        TimelineTrackpadAutomationProofContext.withPhysicalUITouchCallback {
            onTwoFingerSliceVisualOffsetChanged(visualOffset)
        }
        recordVisualDragCallback(countsAsModelCommit: false)
        return visualOffset
    }

    private func resetTwoFingerSliceVisualOffset() {
        twoFingerSliceTemporalPromotionWorkItem?.cancel()
        twoFingerSliceTemporalPromotionWorkItem = nil
        twoFingerSliceTemporalDetentState.reset()
        TimelineTrackpadAutomationProofContext.withPhysicalUITouchCallback {
            onTwoFingerSliceVisualOffsetChanged(0)
        }
    }

    private func scheduleTwoFingerSliceTemporalPromotionIfNeeded(now: TimeInterval) {
        twoFingerSliceTemporalPromotionWorkItem?.cancel()
        twoFingerSliceTemporalPromotionWorkItem = nil
        guard let remaining = twoFingerSliceTemporalDetentState.activeDwellRemaining(at: now),
              remaining > 0 else {
            return
        }
        let workItem = DispatchWorkItem { [weak self] in
            guard let self,
                  self.mode == .twoFingerSlice else {
                return
            }
            self.emitTwoFingerSliceVisualOffset(currentCentroid: self.twoFingerLatestCentroid)
        }
        twoFingerSliceTemporalPromotionWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: workItem)
    }

    private func scheduleSingleFingerPlayheadHoldLock() {
        cancelSingleFingerPlayheadHoldLock()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self,
                  self.mode == .singleFingerPending,
                  self.activeTouches.count == 1,
                  let point = self.currentSingleTouchPoint() else {
                return
            }
            self.beginPlayheadDragFromSingleFingerPending(at: point, emitCurrentLocation: false)
        }
        singleFingerPlayheadHoldWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + TimelineTrackpadGesturePolicy.singleFingerPlayheadHoldDelay,
            execute: workItem
        )
    }

    private func cancelSingleFingerPlayheadHoldLock() {
        singleFingerPlayheadHoldWorkItem?.cancel()
        singleFingerPlayheadHoldWorkItem = nil
    }

    private func setPlayheadMovementModeActive(_ isActive: Bool) {
        guard isPlayheadMovementModeActive != isActive else { return }
        isPlayheadMovementModeActive = isActive
        onPlayheadMovementModeChanged(isActive)
    }

    private func resetStartPoints() {
        startTouchPoints = activeTouches
    }

    private func currentPanTranslationX() -> CGFloat {
        guard let touch = activeTouches.keys.first,
              let start = startTouchPoints[touch],
              let current = activeTouches[touch] else {
            return 0
        }
        return current.x - start.x
    }

    private func resolvedPanTranslationX() -> CGFloat {
        currentPanTranslationX() + panTranslationCarryoverX
    }

    private func resolvedPanVisualTranslationX() -> CGFloat {
        guard let start = currentSingleTouchStartPoint(),
              let current = currentSingleFingerVisualPoint() else {
            return resolvedPanTranslationX()
        }
        return (current.x - start.x) + panTranslationCarryoverX
    }

    private func currentPinchMagnification(distance: CGFloat? = nil) -> CGFloat {
        max(0.05, (distance ?? currentTouchDistance()) / max(1, pinchStartDistance))
    }

    private func currentTouchDistance() -> CGFloat {
        currentTwoFingerTouchSample().distance
    }

    private func currentTouchCentroid() -> CGPoint {
        guard let points = firstTwoActiveTouchPoints() else { return .zero }
        return CGPoint(x: (points.0.x + points.1.x) / 2, y: (points.0.y + points.1.y) / 2)
    }

    private func currentTwoFingerTouchSample() -> TwoFingerTouchSample {
        guard let points = firstTwoActiveTouchPoints() else {
            return TwoFingerTouchSample(centroid: .zero, distance: 1)
        }
        let dx = points.0.x - points.1.x
        let dy = points.0.y - points.1.y
        return TwoFingerTouchSample(
            centroid: CGPoint(x: (points.0.x + points.1.x) / 2, y: (points.0.y + points.1.y) / 2),
            distance: hypot(dx, dy)
        )
    }

    private func projectedTwoFingerSample(for touches: Set<UITouch>, event: UIEvent?) -> TwoFingerTouchSample? {
        guard activeTouches.count >= 2 else { return nil }
        var projectedTouches = activeTouches
        for touch in touches {
            if let predictedPoint = event?.predictedTouches(for: touch)?.last?.location(in: self) {
                projectedTouches[touch] = predictedPoint
            } else if let coalescedPoint = event?.coalescedTouches(for: touch)?.last?.location(in: self) {
                projectedTouches[touch] = coalescedPoint
            }
        }
        var iterator = projectedTouches.values.makeIterator()
        guard let first = iterator.next(),
              let second = iterator.next()
        else { return nil }
        let dx = first.x - second.x
        let dy = first.y - second.y
        return TwoFingerTouchSample(
            centroid: CGPoint(x: (first.x + second.x) / 2, y: (first.y + second.y) / 2),
            distance: hypot(dx, dy)
        )
    }

    private func projectedSingleFingerPoint(for touches: Set<UITouch>, event: UIEvent?) -> CGPoint? {
        guard activeTouches.count == 1,
              let touch = touches.first,
              let actualPoint = activeTouches[touch]
        else { return nil }
        return TimelineTrackpadPredictedTouchPolicy.previewPoint(
            actual: actualPoint,
            coalesced: event?.coalescedTouches(for: touch)?.last?.location(in: self),
            predicted: event?.predictedTouches(for: touch)?.last?.location(in: self)
        )
    }

    private func currentSingleTouchPoint() -> CGPoint? {
        activeTouches.values.first
    }

    private func currentSingleFingerVisualPoint() -> CGPoint? {
        projectedSingleFingerVisualPoint ?? currentSingleTouchPoint()
    }

    private func currentSingleTouchStartPoint() -> CGPoint? {
        guard let touch = activeTouches.keys.first else { return nil }
        return startTouchPoints[touch]
    }

    private func currentSingleFingerTravelDistanceSquared() -> CGFloat {
        guard let start = currentSingleTouchStartPoint(),
              let current = currentSingleTouchPoint() else {
            return 0
        }
        return start.squaredDistance(to: current)
    }

    private func refreshTouchPoints(immediate: Bool = false) {
        let points: [TimelineTrackpadTouchPoint]
        if activeTouches.count == 1, let activeTouch = activeTouches.first {
            points = [
                TimelineTrackpadTouchPoint(
                    id: ObjectIdentifier(activeTouch.key).hashValue,
                    position: currentSingleFingerVisualPoint() ?? activeTouch.value
                )
            ]
        } else if activeTouches.count == 2, let twoTouchPoints = twoTouchPointsForPublishing() {
            points = twoTouchPoints
        } else {
            points = activeTouches.map { touch, point in
                TimelineTrackpadTouchPoint(id: ObjectIdentifier(touch).hashValue, position: point)
            }
            .sorted { $0.id < $1.id }
        }
        guard points != lastPublishedTouchPoints else { return }
        pendingTouchPoints = points
        if immediate {
            hasPendingTouchPointPublish = false
            publishPendingTouchPoints()
            return
        }
        guard !hasPendingTouchPointPublish else { return }
        hasPendingTouchPointPublish = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.hasPendingTouchPointPublish = false
            self.publishPendingTouchPoints()
        }
    }

    private func publishPendingTouchPoints() {
        guard pendingTouchPoints != lastPublishedTouchPoints else { return }
        lastPublishedTouchPoints = pendingTouchPoints
        dragSummaryDiagnostic?.recordSwiftUIPublish()
        onTouchPointsChanged(pendingTouchPoints)
    }

    private func beginTouchLatencySequence() {
        touchLatencySequenceID += 1
        let beganUptime = CACurrentMediaTime()
        touchSequenceBeganUptime = beganUptime
        dragSummaryDiagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: touchLatencySequenceID,
            beganUptime: beganUptime
        )
        didLogFirstModeLockLatency = false
        didLogFirstPreviewLatency = false
    }

    private func finishTouchLatencySequence(phase: String) {
        logTouchDragSummaryIfNeeded(phase: phase)
        touchSequenceBeganUptime = nil
        dragSummaryDiagnostic = nil
        currentMoveBeganUptime = nil
        didLogFirstModeLockLatency = false
        didLogFirstPreviewLatency = false
    }

    private func recordDragMove(touches: Set<UITouch>, event: UIEvent?, at uptime: CFTimeInterval) {
        dragSummaryDiagnostic?.recordMove(
            changedTouchCount: touches.count,
            coalescedTouchCount: coalescedTouchCount(for: touches, event: event),
            predictedTouchCount: predictedTouchCount(for: touches, event: event),
            at: uptime
        )
    }

    private func recordVisualDragCallback(
        countsAsModelCommit: Bool = true,
        completedUptime: CFTimeInterval = CACurrentMediaTime()
    ) {
        dragSummaryDiagnostic?.recordVisualCallback(
            mode: String(describing: mode),
            moveBeganUptime: currentMoveBeganUptime,
            callbackCompletedUptime: completedUptime,
            countsAsModelCommit: countsAsModelCommit
        )
    }

    private func recordModelCommitCallback() {
        dragSummaryDiagnostic?.recordModelCommit(mode: String(describing: mode))
    }

    private func logTouchDragSummaryIfNeeded(phase: String) {
        guard let diagnostic = dragSummaryDiagnostic,
              diagnostic.shouldEmit
        else { return }
        let summaryMode = mode == .none ? diagnostic.latestMode : String(describing: mode)
        let summaryTouchWindowKind = touchWindowKind(for: summaryMode)
        let summaryTouchCount = activeTouches.isEmpty
            ? max(activeTouches.count, diagnostic.maxChangedTouchCount)
            : activeTouches.count
        let summaryInputKind = summaryTouchCount >= 2
            || summaryTouchWindowKind == "two_finger_slice"
            || summaryTouchWindowKind == "pinch"
            ? "multi_touch"
            : "touch"
        var fields = diagnostic.fields(
            endedUptime: CACurrentMediaTime(),
            phase: phase,
            touchCount: summaryTouchCount,
            mode: summaryMode,
            inputKind: summaryInputKind,
            screenMode: preservesKeyboardOnTouch ? "editor_text_editing" : "editor",
            location: diagnosticTouchLocation(),
            allowsTwoFingerSlice: allowsTwoFingerSlice,
            preservesKeyboard: preservesKeyboardOnTouch,
            isPlaying: isPlaying,
            touchWindowKind: summaryTouchWindowKind
        )
        markPhysicalUITouchSource(&fields)
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad_drag_summary",
            fields: fields,
            flush: true
        )
    }

    private func logTouchInput(
        phase: String,
        touches: Set<UITouch>,
        event: UIEvent?,
        flush: Bool = false
    ) {
        let location = diagnosticTouchLocation()
        var fields = TimelineTrackpadLatencyDiagnostic.fields(
            sequenceID: touchLatencySequenceID,
            beganUptime: touchSequenceBeganUptime,
            now: CACurrentMediaTime(),
            phase: phase,
            touchCount: activeTouches.count,
            changedTouchCount: touches.count,
            coalescedTouchCount: coalescedTouchCount(for: touches, event: event),
            predictedTouchCount: predictedTouchCount(for: touches, event: event),
            mode: String(describing: mode),
            inputKind: activeTouches.count >= 2 ? "multi_touch" : "touch",
            screenMode: preservesKeyboardOnTouch ? "editor_text_editing" : "editor",
            location: location,
            allowsTwoFingerSlice: allowsTwoFingerSlice,
            preservesKeyboard: preservesKeyboardOnTouch,
            isPlaying: isPlaying,
            touchWindowKind: touchWindowKind()
        )
        markPhysicalUITouchSource(&fields)
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad",
            fields: fields,
            flush: flush
        )
    }

    private func logTouchMode(_ modeName: String, flush: Bool = false) {
        let location = diagnosticTouchLocation()
        var fields = TimelineTrackpadLatencyDiagnostic.fields(
            sequenceID: touchLatencySequenceID,
            beganUptime: touchSequenceBeganUptime,
            now: CACurrentMediaTime(),
            phase: "mode",
            touchCount: activeTouches.count,
            changedTouchCount: 0,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            mode: modeName,
            inputKind: activeTouches.count >= 2 ? "multi_touch" : "touch",
            screenMode: preservesKeyboardOnTouch ? "editor_text_editing" : "editor",
            location: location,
            allowsTwoFingerSlice: allowsTwoFingerSlice,
            preservesKeyboard: preservesKeyboardOnTouch,
            isPlaying: isPlaying,
            touchWindowKind: touchWindowKind(for: modeName)
        )
        markPhysicalUITouchSource(&fields)
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad_mode",
            fields: fields,
            flush: flush
        )
        logFirstModeLockLatencyIfNeeded(modeName: modeName)
    }

    private func logFirstModeLockLatencyIfNeeded(modeName: String) {
        guard !didLogFirstModeLockLatency,
              !modeName.contains("pending")
        else { return }
        didLogFirstModeLockLatency = true
        let now = CACurrentMediaTime()
        dragSummaryDiagnostic?.recordGestureIntentLock(lockedUptime: now)
        logTouchLatency(kind: "first_mode_lock", modeName: modeName, now: now)
    }

    private func logFirstPreviewLatencyIfNeeded(kind: String) {
        guard !didLogFirstPreviewLatency else { return }
        didLogFirstPreviewLatency = true
        logTouchLatency(kind: "first_preview_\(kind)", modeName: String(describing: mode))
    }

    private func logTouchLatency(
        kind: String,
        modeName: String,
        now: CFTimeInterval = CACurrentMediaTime()
    ) {
        let location = diagnosticTouchLocation()
        var fields = TimelineTrackpadLatencyDiagnostic.fields(
            sequenceID: touchLatencySequenceID,
            beganUptime: touchSequenceBeganUptime,
            now: now,
            phase: "latency",
            touchCount: activeTouches.count,
            changedTouchCount: 0,
            coalescedTouchCount: 0,
            predictedTouchCount: 0,
            mode: modeName,
            inputKind: activeTouches.count >= 2 ? "multi_touch" : "touch",
            screenMode: preservesKeyboardOnTouch ? "editor_text_editing" : "editor",
            location: location,
            allowsTwoFingerSlice: allowsTwoFingerSlice,
            preservesKeyboard: preservesKeyboardOnTouch,
            isPlaying: isPlaying,
            touchWindowKind: touchWindowKind(for: modeName),
            latencyKind: kind
        )
        markPhysicalUITouchSource(&fields)
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad_latency",
            fields: fields,
            flush: false
        )
    }

    private func markPhysicalUITouchSource(_ fields: inout [String: AutomationLogValue]) {
        fields["touch_event_source"] = .string(Self.physicalUITouchEventSource)
        fields["touch_surface_event_path"] = .string(Self.physicalUITouchEventPath)
    }

    private func touchWindowKind(for modeName: String? = nil) -> String {
        let rawMode = modeName ?? String(describing: mode)
        let normalized = rawMode
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
        if normalized.contains("pinch") {
            return "pinch"
        }
        if normalized.contains("twofinger") && normalized.contains("slice") {
            return "two_finger_slice"
        }
        if normalized.contains("twofinger") && normalized.contains("tap") {
            return "two_finger_tap"
        }
        if normalized.contains("playhead") {
            return "playhead_drag"
        }
        return "trackpad_pan"
    }

    private func coalescedTouchCount(for touches: Set<UITouch>, event: UIEvent?) -> Int {
        touches.reduce(0) { count, touch in
            count + max(0, (event?.coalescedTouches(for: touch)?.count ?? 1) - 1)
        }
    }

    private func predictedTouchCount(for touches: Set<UITouch>, event: UIEvent?) -> Int {
        touches.reduce(0) { count, touch in
            count + (event?.predictedTouches(for: touch)?.count ?? 0)
        }
    }

    private func diagnosticTouchLocation() -> CGPoint {
        if activeTouches.count == 1, let point = currentSingleTouchPoint() {
            return point
        }
        if activeTouches.count >= 2 {
            return currentTouchCentroid()
        }
        return .zero
    }

    private func firstTwoActiveTouchPoints() -> (CGPoint, CGPoint)? {
        var iterator = activeTouches.values.makeIterator()
        guard let first = iterator.next(),
              let second = iterator.next()
        else { return nil }
        return (first, second)
    }

    private func twoTouchPointsForPublishing() -> [TimelineTrackpadTouchPoint]? {
        var iterator = activeTouches.makeIterator()
        guard let first = iterator.next(),
              let second = iterator.next()
        else { return nil }

        let firstPoint = TimelineTrackpadTouchPoint(
            id: ObjectIdentifier(first.key).hashValue,
            position: first.value
        )
        let secondPoint = TimelineTrackpadTouchPoint(
            id: ObjectIdentifier(second.key).hashValue,
            position: second.value
        )
        return firstPoint.id < secondPoint.id
            ? [firstPoint, secondPoint]
            : [secondPoint, firstPoint]
    }

    private func beginKeyboardPreservingTouchIfNeeded() {
        guard preservesKeyboardOnTouch, !isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = true
        onKeyboardPreservingTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        guard isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = false
        onKeyboardPreservingTouchEnded()
    }
}

private extension CGPoint {
    func squaredDistance(to other: CGPoint) -> CGFloat {
        let dx = x - other.x
        let dy = y - other.y
        return dx * dx + dy * dy
    }
}
