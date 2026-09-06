import Foundation
import QuartzCore
import SwiftUI
import TaptionCoreEngine
import UIKit

enum TimelineTrackpadPlayheadHoldAction {
    case beginPlayheadDrag
    case consume
}

struct TimelineTrackpadTouchSurface: UIViewRepresentable {
    let accessibilityLabel: String
    let accessibilityValue: String
    let touchPointFillColor: UIColor
    let touchPointStrokeColor: UIColor
    let touchIndicatorsEnabled: Bool
    let isInteractionEnabled: Bool
    let preservesKeyboardOnTouch: Bool
    let onKeyboardPreservingTouchBegan: () -> Void
    let onKeyboardPreservingTouchEnded: () -> Void
    let onTouchShouldDismissEditing: () -> Bool
    let onPanBegan: (CGPoint) -> Void
    let onPanChanged: (CGFloat, CGPoint) -> Void
    let onPanEnded: (CGFloat, CGPoint) -> Void
    let onSingleTap: (CGPoint, TimelineTrackpadTapTiming) -> Void
    let onDoubleTap: (CGPoint, TimelineTrackpadTapTiming) -> Void
    /// A stationary one-finger hold enters precise slow search. Holding the
    /// second tap and dragging horizontally claims fast shuttle search.
    let allowsDoubleTapFastSearch: Bool
    var onShuttleBegan: (CGFloat) -> Void = { _ in }
    var onShuttleChanged: (CGFloat) -> Void = { _ in }
    var onShuttleEnded: () -> Void = {}
    var onFastSearchTailHoldChanged: (Bool) -> Void = { _ in }
    let allowsTwoFingerSlice: Bool
    let isPlaying: Bool
    let onTwoFingerSliceTriggered: () -> Void
    let onTwoFingerTapTriggered: () -> Void
    let onHistoryActionTriggered: (TimelineTrackpadHistoryAction) -> Bool
    let onTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void
    let onPinchBegan: () -> Void
    let onPinchChanged: (CGFloat) -> Void
    let onPinchEnded: (CGFloat) -> Void
    let onPlayheadHold: () -> TimelineTrackpadPlayheadHoldAction
    let onPlayheadDragBegan: (CGPoint) -> Void
    let onPlayheadDragChanged: (CGPoint) -> Void
    let onPlayheadDragEnded: (CGPoint) -> Void
    let onPlayheadMovementModeChanged: (Bool) -> Void
    let forcesPlayheadMovementMode: Bool
    /// See `TimelineTrackpadUIView.recognizesTapsWhilePlayheadMovementForced`.
    var recognizesTapsWhilePlayheadMovementForced = false
    let automationTwoFingerSliceReplayToken: Int

    func makeUIView(context: Context) -> TimelineTrackpadUIView {
        let view = TimelineTrackpadUIView()
        view.isMultipleTouchEnabled = true
        updateCallbacks(on: view)
        view.setInteractionEnabled(isInteractionEnabled)
        updateTouchIndicators(on: view)
        updateAccessibility(on: view)
        return view
    }

    func updateUIView(_ uiView: TimelineTrackpadUIView, context: Context) {
        // An enabled gesture must finish through the callbacks that owned its
        // begin. Consume that session before installing popup/disabled routes.
        uiView.setInteractionEnabled(isInteractionEnabled)
        updateCallbacks(on: uiView)
        updateTouchIndicators(on: uiView)
        updateAccessibility(on: uiView)
        uiView.performAutomationTwoFingerSliceReplayIfNeeded(token: automationTwoFingerSliceReplayToken)
    }

    private func updateCallbacks(on view: TimelineTrackpadUIView) {
        view.preservesKeyboardOnTouch = preservesKeyboardOnTouch
        view.onKeyboardPreservingTouchBegan = onKeyboardPreservingTouchBegan
        view.onKeyboardPreservingTouchEnded = onKeyboardPreservingTouchEnded
        view.onTouchShouldDismissEditing = onTouchShouldDismissEditing
        view.onPanBegan = onPanBegan
        view.onPanChanged = onPanChanged
        view.onPanEnded = onPanEnded
        view.onSingleTap = onSingleTap
        view.onDoubleTap = onDoubleTap
        view.allowsDoubleTapFastSearch = allowsDoubleTapFastSearch
        view.onShuttleBegan = onShuttleBegan
        view.onShuttleChanged = onShuttleChanged
        view.onShuttleEnded = onShuttleEnded
        view.onFastSearchTailHoldChanged = onFastSearchTailHoldChanged
        view.allowsTwoFingerSlice = allowsTwoFingerSlice
        view.isPlaying = isPlaying
        view.onTwoFingerSliceTriggered = onTwoFingerSliceTriggered
        view.onTwoFingerTapTriggered = onTwoFingerTapTriggered
        view.onHistoryActionTriggered = onHistoryActionTriggered
        view.onTwoFingerSliceVisualOffsetChanged = onTwoFingerSliceVisualOffsetChanged
        view.onPinchBegan = onPinchBegan
        view.onPinchChanged = onPinchChanged
        view.onPinchEnded = onPinchEnded
        view.onPlayheadHold = onPlayheadHold
        view.onPlayheadDragBegan = onPlayheadDragBegan
        view.onPlayheadDragChanged = onPlayheadDragChanged
        view.onPlayheadDragEnded = onPlayheadDragEnded
        view.onPlayheadMovementModeChanged = onPlayheadMovementModeChanged
        view.forcesPlayheadMovementMode = forcesPlayheadMovementMode
        view.recognizesTapsWhilePlayheadMovementForced =
            recognizesTapsWhilePlayheadMovementForced
    }

    private func updateTouchIndicators(on view: TimelineTrackpadUIView) {
        view.updateTouchIndicatorAppearance(
            fillColor: touchPointFillColor,
            strokeColor: touchPointStrokeColor
        )
        view.setTouchIndicatorsEnabled(touchIndicatorsEnabled)
    }

    private func updateAccessibility(on view: TimelineTrackpadUIView) {
        view.isAccessibilityElement = true
        view.accessibilityLabel = accessibilityLabel
        view.accessibilityValue = accessibilityValue
        view.accessibilityIdentifier = "trackpad.timeline"
    }
}

final class TimelineTrackpadUIView: UIView, UIGestureRecognizerDelegate {
    // The tap-decision window is asked per presentation
    // (`TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval`), so this
    // surface deliberately keeps no second name for it.
    /// XCUITest serializes two synthetic contact calls with roughly 0.4 s of
    /// driver overhead. Widen only that debug automation window; real builds
    /// and every unconfigured debug run keep the package's 0.35 s contract.
    private static let xcuiDoubleTapInterval: TimeInterval = {
        let shipped = TimelineTrackpadGesturePolicy.doubleTapInterval
        #if DEBUG
        guard let raw = ProcessInfo.processInfo.environment[
            "TAPTION_XCUI_TRACKPAD_DOUBLE_TAP_INTERVAL"
        ],
        let value = TimeInterval(raw),
        value.isFinite,
        value >= shipped,
        value <= 1 else {
            return shipped
        }
        return value
        #else
        return shipped
        #endif
    }()
    private static let physicalUITouchEventSource = "ui_touch"
    private static let physicalUITouchEventPath = "physical_uikit_callback"
    private static let touchIndicatorDiameter: CGFloat = 30

    typealias SuppressedTouchSequence = TouchWidgetTrackpadSuppressedSequence
    typealias InteractionMode = TouchWidgetTrackpadInteractionMode
    private typealias TwoFingerTouchSample = TouchWidgetTrackpadTwoFingerGeometry

    var preservesKeyboardOnTouch = false {
        didSet {
            let _ = logKeyboardLifecycleFunction()
            guard preservesKeyboardOnTouch != oldValue else { return }
            InteractionDiagnosticsLogger.shared.log(
                "input_touch_trackpad_surface_state",
                fields: [
                    "input_kind": .string("touch"),
                    "phase": .string("keyboard_preservation_changed"),
                    "trackpad_surface_lifecycle_id": .string(
                        diagnosticSurfaceLifecycleID.uuidString
                    ),
                    "touch_sequence_id": .int(touchLatencySequenceID),
                    "active_touch_count": .int(activeTouches.count),
                    "interaction_mode": .string(String(describing: mode)),
                    "preserves_keyboard_before": .bool(oldValue),
                    "preserves_keyboard_after": .bool(preservesKeyboardOnTouch),
                    "preserves_keyboard_at_sequence_begin": .bool(
                        touchSequencePreservesKeyboardAtBegan ?? oldValue
                    ),
                    "keyboard_preservation_changed_mid_sequence": .bool(
                        !activeTouches.isEmpty
                    ),
                    "is_keyboard_preserving_touch_active": .bool(
                        isKeyboardPreservingTouchActive
                    )
                ],
                flush: true
            )
        }
    }
    var onKeyboardPreservingTouchBegan: () -> Void = {}
    var onKeyboardPreservingTouchEnded: () -> Void = {}
    var onTouchShouldDismissEditing: () -> Bool = { false }
    var onPanBegan: (CGPoint) -> Void = { _ in }
    var onPanChanged: (CGFloat, CGPoint) -> Void = { _, _ in }
    var onPanEnded: (CGFloat, CGPoint) -> Void = { _, _ in }
    var onSingleTap: (CGPoint, TimelineTrackpadTapTiming) -> Void = { _, _ in }
    var onDoubleTap: (CGPoint, TimelineTrackpadTapTiming) -> Void = { _, _ in }
    var allowsDoubleTapFastSearch = true
    var onShuttleBegan: (CGFloat) -> Void = { _ in }
    var onShuttleChanged: (CGFloat) -> Void = { _ in }
    var onShuttleEnded: () -> Void = {}
    var onFastSearchTailHoldChanged: (Bool) -> Void = { _ in }
    var allowsTwoFingerSlice = true
    var isPlaying = false
    var onTwoFingerSliceTriggered: () -> Void = {}
    var onTwoFingerTapTriggered: () -> Void = {}
    var onHistoryActionTriggered: (TimelineTrackpadHistoryAction) -> Bool = { _ in false }
    var onTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void = { _ in }
    var onPinchBegan: () -> Void = {}
    var onPinchChanged: (CGFloat) -> Void = { _ in }
    var onPinchEnded: (CGFloat) -> Void = { _ in }
    var onPlayheadHold: () -> TimelineTrackpadPlayheadHoldAction = {
        .beginPlayheadDrag
    }
    var onPlayheadDragBegan: (CGPoint) -> Void = { _ in }
    var onPlayheadDragChanged: (CGPoint) -> Void = { _ in }
    var onPlayheadDragEnded: (CGPoint) -> Void = { _ in }
    var onPlayheadMovementModeChanged: (Bool) -> Void = { _ in }
    var forcesPlayheadMovementMode = false
    /// True while the active presentation or playback-search mode gives the
    /// pad's one-finger taps a meaning of their own. This includes split-dialog
    /// cancel/confirm and selected x0.5-mode exit/transport-I actions, so a
    /// forced precise scrub may still classify a stationary lift as a tap.
    var recognizesTapsWhilePlayheadMovementForced = false

    private var activeTouches: [UITouch: CGPoint] = [:]
    private var startTouchPoints: [UITouch: CGPoint] = [:]
    private var acceptsGestureInput = true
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
    private var playheadDragBeganFromStationaryHold = false
    private var isPlayheadMovementModeActive = false
    private var tapSequenceState = TouchWidgetTrackpadTapSequenceState()
    private var pendingSingleTapWorkItem: DispatchWorkItem?
    /// When the last one-finger contact that was NOT a tap ended — the handle
    /// scrub the owner just finished. A tap landing inside the policy's grace
    /// after this must not discard that adjustment.
    private var lastHandleScrubEndedTimestamp: CFTimeInterval = 0
    /// What the second tap measured when it latched. Published with the action
    /// on release so the route row can carry the same numbers.
    private var doubleTapTiming: TimelineTrackpadTapTiming?
    private var lastMultiTouchInteractionTimestamp: CFTimeInterval?
    private var lastTwoFingerTapTimestamp: CFTimeInterval = 0
    private var lastTwoFingerTapCentroid: CGPoint = .zero
    private var pendingTwoFingerUndoWorkItem: DispatchWorkItem?
    private var pendingTwoFingerUndoToken: UUID?
    private var maximumTouchCountInSequence = 0
    private var multiFingerTapStartSample: TwoFingerTouchSample?
    private var multiFingerTapLatestSample: TwoFingerTouchSample?
    private var multiFingerTapStartTimestamp: CFTimeInterval = 0
    private var multiFingerTapRemainsEligible = false
    private var multiFingerSequenceStartTouchPoints: [UITouch: CGPoint] = [:]
    private var multiFingerMaximumTouchTravelSquared: CGFloat = 0
    // A resting palm can arrive as several `.direct` touches. The package
    // sequence value latches that remainder outside pinch/slice arbitration.
    private var suppressedTouchSequence: SuppressedTouchSequence = .none
    /// After a committed pinch/slice loses one finger, the remaining physical
    /// contact is still part of that same multi-touch sequence. It must not be
    /// reinterpreted as a fresh pan or precise-scrub without a new touch-down.
    private var suppressesMultitouchRemainderUntilAllTouchesLift = false
    private var isKeyboardPreservingTouchActive = false
    private var lastPublishedTouchPoints: [TimelineTrackpadTouchPoint] = []
    private var touchIndicatorLayers: [CAShapeLayer] = []
    private var touchIndicatorFillColor = UIColor.clear
    private var touchIndicatorStrokeColor = UIColor.clear
    private var touchIndicatorsEnabled = true
    private var touchLatencySequenceID = 0
    private let diagnosticSurfaceLifecycleID = UUID()
    private var backgroundAnalysisInteractionGateSource: String {
        "timeline_trackpad.\(diagnosticSurfaceLifecycleID.uuidString)"
    }
    private var touchSequencePreservesKeyboardAtBegan: Bool?
    private var touchSequenceBeganUptime: CFTimeInterval?
    private var didLogFirstModeLockLatency = false
    private var didLogFirstPreviewLatency = false
    private var dragSummaryDiagnostic: TimelineTrackpadDragSummaryDiagnostic?
    /// True once this touch sequence has locked an intent and shown something.
    /// A later finger-count change is a continuation, not a fresh gesture.
    private var isContinuationOfLockedTouchSequence = false
    private var mainActorStallSnapshot: MainActorStallSnapshot?
    private var currentMoveBeganUptime: CFTimeInterval?
    private var projectedSingleFingerVisualPoint: CGPoint?
    private var measuredSingleFingerDecisionPoints: [CGPoint] = []
    private var projectedTwoFingerVisualSample: TwoFingerTouchSample?
    private var lastAutomationTwoFingerSliceReplayToken = 0
    /// The fast-search anchor is the second touch-down of a double tap.
    private var fastSearchTailState = TouchWidgetTrackpadFastSearchTailState()
    private var isFastSearchTailHoldPublished = false
    private lazy var completedDoubleTapRecognizer: UITapGestureRecognizer = {
        let recognizer = UITapGestureRecognizer(
            target: self,
            action: #selector(handleCompletedDoubleTapRecognizer(_:))
        )
        recognizer.numberOfTouchesRequired = 1
        recognizer.numberOfTapsRequired = 2
        recognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        recognizer.delegate = self
        return recognizer
    }()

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
        pendingSingleTapWorkItem?.cancel()
        pendingTwoFingerUndoWorkItem?.cancel()
        BackgroundAnalysisInteractionGate.shared.setActive(
            false,
            for: .scrub,
            source: backgroundAnalysisInteractionGateSource
        )
    }

    private func configureView() {
        backgroundColor = .clear
        isOpaque = false
        isExclusiveTouch = false
        isMultipleTouchEnabled = true
        addGestureRecognizer(completedDoubleTapRecognizer)
    }

    /// SwiftUI can remove hit testing while a contact is still down (for
    /// example when a popup opens). Consume the same package-owned terminal
    /// transition here so the persistent UIView cannot retain a suppressed
    /// double-tap tail after it becomes interactive again.
    func setInteractionEnabled(_ isEnabled: Bool) {
        guard acceptsGestureInput != isEnabled else { return }
        acceptsGestureInput = isEnabled
        completedDoubleTapRecognizer.isEnabled = isEnabled
        guard !isEnabled else { return }
        cancelActiveInteractionForDisabledSurface()
    }

    private func cancelActiveInteractionForDisabledSurface() {
        let hadActiveInteraction = !activeTouches.isEmpty
            || suppressedTouchSequence != .none
            || fastSearchTailState.isPending
            || mode != .none
            || singleFingerPlayheadHoldWorkItem != nil
            || pendingSingleTapWorkItem != nil
            || tapSequenceState.pendingSingleTap != nil
            || pendingTwoFingerUndoWorkItem != nil
            || pendingTwoFingerUndoToken != nil
            || lastTwoFingerTapTimestamp > 0
        guard hadActiveInteraction else { return }

        cancelSingleFingerPlayheadHoldLock()
        cancelPendingSingleTapCandidate()
        cancelPendingTwoFingerUndo()
        clearTwoFingerDoubleTapCandidate()
        finishCurrentMode()
        finishFastSearchTail(recognizesTap: false)

        activeTouches.removeAll(keepingCapacity: true)
        startTouchPoints.removeAll(keepingCapacity: true)
        refreshTouchPoints(immediate: true)
        BackgroundAnalysisInteractionGate.shared.setActive(
            false,
            for: .scrub,
            source: backgroundAnalysisInteractionGateSource
        )
        endKeyboardPreservingTouchIfNeeded()
        finishTouchLatencySequence(phase: "interaction_disabled")
        resetCurrentMultiFingerTapTracking()
        resetTwoFingerSliceVisualOffset()
        suppressesMultitouchRemainderUntilAllTouchesLift = false
        suppressedTouchSequence = .none
        doubleTapTiming = nil
        mode = .none
        lastPanTranslationX = 0
        lastPinchMagnification = 1
        panTranslationCarryoverX = 0
        setPlayheadMovementModeActive(false)
        logTouchMode("interaction_disabled", flush: true)
    }

    @objc private func handleCompletedDoubleTapRecognizer(
        _ recognizer: UITapGestureRecognizer
    ) {
        guard acceptsGestureInput,
              recognizer.state == .ended,
              suppressedTouchSequence == .none,
              !fastSearchTailState.isFastSearchActive,
              !forcesPlayheadMovementMode
                || TimelineTrackpadGesturePolicy.recognizesTapWhilePlayheadMovementForced(
                    forcesPlayheadMovementMode: true,
                    presentationClaimsTaps: recognizesTapsWhilePlayheadMovementForced,
                    travelDistanceSquared: 0
                ) else {
            return
        }
        let now = CACurrentMediaTime()
        guard TimelineTrackpadGesturePolicy.allowsDoubleTap(
            currentTime: now,
            lastMultiTouchInteractionTime: lastMultiTouchInteractionTimestamp
        ) else {
            return
        }
        let location = recognizer.location(in: self)
        guard !tapSequenceState.followsFastSearchCompletion(timestamp: now) else {
            return
        }
        cancelPendingSingleTapCandidate()
        emitCompletedDoubleTapAction(
            at: location,
            timing: TimelineTrackpadTapTiming(
                secondsSincePreviousTap: nil,
                secondsSinceScrubEnded: secondsSinceHandleScrubEnded(at: now),
                decisionWindow: TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
                    presentationClaimsTaps: recognizesTapsWhilePlayheadMovementForced,
                    shippedInterval: Self.xcuiDoubleTapInterval
                )
            ),
            timestamp: now
        )
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer === completedDoubleTapRecognizer
            || otherGestureRecognizer === completedDoubleTapRecognizer
    }

    private func emitCompletedDoubleTapAction(
        at location: CGPoint,
        timing: TimelineTrackpadTapTiming,
        timestamp: CFTimeInterval = CACurrentMediaTime()
    ) {
        guard !tapSequenceState.isDuplicateCompletedAction(
            timestamp: timestamp,
            location: location
        ) else {
            return
        }
        tapSequenceState.recordCompletedAction(
            timestamp: timestamp,
            location: location
        )
        TimelineTrackpadAutomationProofContext.withPhysicalUITouchCallback {
            onDoubleTap(location, timing)
        }
        logTouchMode("double_tap", flush: true)
    }

    func updateTouchIndicatorAppearance(fillColor: UIColor, strokeColor: UIColor) {
        guard !fillColor.isEqual(touchIndicatorFillColor)
                || !strokeColor.isEqual(touchIndicatorStrokeColor) else {
            return
        }
        touchIndicatorFillColor = fillColor
        touchIndicatorStrokeColor = strokeColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for indicatorLayer in touchIndicatorLayers {
            indicatorLayer.fillColor = fillColor.cgColor
            indicatorLayer.strokeColor = strokeColor.cgColor
        }
        CATransaction.commit()
    }

    func setTouchIndicatorsEnabled(_ isEnabled: Bool) {
        guard touchIndicatorsEnabled != isEnabled else { return }
        touchIndicatorsEnabled = isEnabled
        if !isEnabled {
            updateTouchIndicatorLayers([])
        }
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

        let visualOffset = TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
            startCentroid: startCentroid,
            currentCentroid: endCentroid
        )
        TimelineTrackpadAutomationProofContext.isTwoFingerSliceReplayActive = true
        onTwoFingerSliceVisualOffsetChanged(visualOffset)
        TimelineTrackpadAutomationProofContext.isTwoFingerSliceReplayActive = false
        diagnostic.recordVisualCallback(
            mode: "two_finger_slice",
            moveBeganUptime: moveUptime,
            callbackCompletedUptime: CACurrentMediaTime(),
            countsAsModelCommit: false
        )

        // The real gesture delivers its changed and ended phases on separate
        // event-loop turns. Keep the replay equivalent: the visual callback
        // mutates SwiftUI state, and the next turn receives the refreshed
        // commit closure instead of the pre-change value captured by this
        // representable update.
        let pendingDiagnostic = diagnostic
        DispatchQueue.main.async { [weak self, pendingDiagnostic] in
            guard let self else { return }
            var completedDiagnostic = pendingDiagnostic
            TimelineTrackpadAutomationProofContext.isTwoFingerSliceReplayActive = true
            self.onTwoFingerSliceTriggered()
            completedDiagnostic.recordModelCommit(mode: "two_finger_slice")
            self.onTwoFingerSliceVisualOffsetChanged(0)
            TimelineTrackpadAutomationProofContext.isTwoFingerSliceReplayActive = false

            var summaryFields = completedDiagnostic.fields(
                endedUptime: CACurrentMediaTime(),
                phase: "ended",
                touchCount: 2,
                mode: "two_finger_slice",
                inputKind: "multi_touch",
                screenMode: self.preservesKeyboardOnTouch ? "editor_text_editing" : "editor",
                location: endCentroid,
                allowsTwoFingerSlice: self.allowsTwoFingerSlice,
                preservesKeyboard: self.preservesKeyboardOnTouch,
                isPlaying: self.isPlaying,
                touchWindowKind: "two_finger_slice"
            )
            summaryFields["touch_replay_source"] = .string(replaySource)
            InteractionDiagnosticsLogger.shared.log(
                "input_touch_trackpad_drag_summary",
                fields: summaryFields,
                flush: true
            )
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard acceptsGestureInput else { return }
        let _ = logKeyboardLifecycleFunction()
        // The policy arms itself from real Pencil contact, so it has to see the
        // whole set — including the touches filtered out on the next line.
        PencilInputPolicy.noteTouches(touches)
        // Owner (07-18): the trackpad is a navigation surface — palm gating
        // here made the whole pad feel dead for the arming window. Fingers
        // are always admitted; the note above only keeps the window fresh
        // for the editing canvases.
        let editingTouches = touches
        guard !editingTouches.isEmpty else {
            // A rejected touch must never reach activeTouches/startTouchPoints:
            // every mode here branches on `count`, so one tracked palm contact is
            // already enough to read as a two-finger slice and cut the timeline.
            // Latch only when nothing admissible is in flight — a Pencil already
            // mid-drag owns suppressedTouchSequence and must keep moving.
            if activeTouches.isEmpty {
                suppressedTouchSequence = .palm
            }
            return
        }
        // The Pencil owns the sequence now; a palm that landed first cannot go on
        // suppressing it.
        if suppressedTouchSequence == .palm {
            suppressedTouchSequence = .none
        }
        let beginsNewTouchSequence = activeTouches.isEmpty
        if beginsNewTouchSequence {
            resetCurrentMultiFingerTapTracking()
        }
        for touch in editingTouches {
            let point = touch.location(in: self)
            activeTouches[touch] = point
            startTouchPoints[touch] = point
            multiFingerSequenceStartTouchPoints[touch] = point
        }
        recordMultiFingerTouchCountAndSampleIfNeeded()
        if beginsNewTouchSequence, !activeTouches.isEmpty {
            BackgroundAnalysisInteractionGate.shared.setActive(
                true,
                for: .scrub,
                source: backgroundAnalysisInteractionGateSource
            )
        }
        if activeTouches.count == editingTouches.count {
            beginTouchLatencySequence()
        }
        logTouchInput(phase: "began", touches: editingTouches, event: event)
        beginKeyboardPreservingTouchIfNeeded()
        refreshTouchPoints(immediate: true)
        guard !suppressesMultitouchRemainderUntilAllTouchesLift else {
            return
        }
        if suppressedTouchSequence == .doubleTap, activeTouches.count >= 2 {
            // A later finger takes priority over the held double-tap tail.
            // Finish fast search once, consume the pending tap action, then
            // immediately seed the ordinary two-finger pinch/slice arbiter.
            finishFastSearchTail(recognizesTap: false)
            cancelPendingSingleTapCandidate()
            cancelSingleFingerPlayheadHoldLock()
            doubleTapTiming = nil
            suppressedTouchSequence = .none
            mode = .none
            setPlayheadMovementModeActive(false)
            beginModeIfNeeded()
            return
        }
        guard suppressedTouchSequence == .none else {
            return
        }
        if onTouchShouldDismissEditing() {
            suppressedTouchSequence = .editingDismiss
            return
        }
        if handlePossibleDoubleTap(editingTouches) {
            return
        }
        beginModeIfNeeded()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !suppressesMultitouchRemainderUntilAllTouchesLift else {
            return
        }
        // PencilInputPolicy arms mid-gesture, so it cannot be re-asked here without
        // freezing a finger it admitted while dormant. Membership in activeTouches
        // is the durable record of what touchesBegan admitted, and a palm was never
        // written there — tracked-ness rejects its `.direct` moves on its own.
        let editingTouches = touches.filter { activeTouches[$0] != nil }
        guard !editingTouches.isEmpty else { return }
        if suppressedTouchSequence == .doubleTap {
            for touch in editingTouches {
                activeTouches[touch] = touch.location(in: self)
            }
            refreshTouchPoints()
            handleShuttleMove(editingTouches)
            return
        }
        guard suppressedTouchSequence == .none else { return }
        let moveBeganUptime = CACurrentMediaTime()
        currentMoveBeganUptime = moveBeganUptime
        recordDragMove(touches: editingTouches, event: event, at: moveBeganUptime)
        for touch in editingTouches {
            activeTouches[touch] = touch.location(in: self)
        }
        recordMultiFingerTapTravelAndSample()
        projectedSingleFingerVisualPoint = projectedSingleFingerPoint(for: editingTouches, event: event)
        projectedTwoFingerVisualSample = projectedTwoFingerSample(for: editingTouches, event: event)
        measuredSingleFingerDecisionPoints = measuredSingleFingerPoints(for: editingTouches, event: event)
        defer {
            projectedSingleFingerVisualPoint = nil
            projectedTwoFingerVisualSample = nil
            measuredSingleFingerDecisionPoints = []
        }
        refreshTouchPoints()
        if fastSearchTailState.isFastSearchActive {
            handleShuttleMove(editingTouches)
            currentMoveBeganUptime = nil
            return
        }
        if activeTouches.count >= 2 {
            handleTwoFingerMove()
        } else if activeTouches.count == 1 {
            handleSingleFingerMove()
        }
        currentMoveBeganUptime = nil
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let _ = logKeyboardLifecycleFunction()
        finishEndedTouches(
            touches,
            phase: "ended",
            recognizesTap: true,
            event: event
        )
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        let _ = logKeyboardLifecycleFunction()
        finishEndedTouches(
            touches,
            phase: "cancelled",
            recognizesTap: false,
            event: event
        )
    }

    private func beginModeIfNeeded() {
        if activeTouches.count >= 2 {
            ensureTwoFingerPendingMode()
        } else if activeTouches.count == 1 {
            if forcesPlayheadMovementMode && !recognizesTapsWhilePlayheadMovementForced {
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
        noteTouchSequencePendingReentry()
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
        emitMeasuredPanBegan(currentSingleTouchPoint() ?? lastPanLocation)
    }

    private func ensurePinchMode() {
        guard mode != .pinch else { return }
        finishCurrentMode()
        cancelSingleFingerPlayheadHoldLock()
        multiFingerTapRemainsEligible = false
        clearTwoFingerDoubleTapCandidate()
        mode = .pinch
        lastMultiTouchInteractionTimestamp = CACurrentMediaTime()
        TimelineTrackpadGestureSuppression.suppressHistoryForCurrentPinchSession()
        resetStartPoints()
        let sample = currentTwoFingerTouchSample()
        pinchStartDistance = max(1, sample.distance)
        lastPinchMagnification = 1
        logTouchMode("pinch")
        emitMeasuredPinchBegan()
    }

    private func ensureTwoFingerPendingMode() {
        guard mode != .twoFingerPending else { return }
        finishCurrentMode()
        TimelineTrackpadGestureSuppression
            .suppressHistoryForTrackpadMultiTouchSession()
        mode = .twoFingerPending
        lastMultiTouchInteractionTimestamp = CACurrentMediaTime()
        resetStartPoints()
        let sample = currentTwoFingerTouchSample()
        pinchStartDistance = max(1, sample.distance)
        twoFingerStartCentroid = sample.centroid
        twoFingerLatestCentroid = twoFingerStartCentroid
        twoFingerStartTimestamp = CACurrentMediaTime()
        dragSummaryDiagnostic?.recordTwoFingerPending(at: twoFingerStartTimestamp)
        resetTwoFingerSliceVisualOffset()
        lastPinchMagnification = 1
        didEmitPlayheadDragChange = false
        logTouchMode("two_finger_pending")
    }

    private func beginTwoFingerSliceFromPending(initialVisualCentroid: CGPoint? = nil) {
        guard mode == .twoFingerPending else { return }
        finishCurrentMode()
        multiFingerTapRemainsEligible = false
        clearTwoFingerDoubleTapCandidate()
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
        multiFingerTapRemainsEligible = false
        clearTwoFingerDoubleTapCandidate()
        mode = .pinch
        TimelineTrackpadGestureSuppression.suppressHistoryForCurrentPinchSession()
        lastPinchMagnification = currentPinchMagnification()
        logTouchMode("pinch")
        emitMeasuredPinchBegan()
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
        emitMeasuredPanBegan(lastPanLocation)
        logFirstPreviewLatencyIfNeeded(kind: "pan_initial")
        // Closes the "project open -> first real pan callback" window at the
        // exact moment the product is about to move the timeline, not when the
        // touch arrived and not when the harness returns.
        ProjectOpenFirstInputLatencyProbe.shared.recordFirstPanCallback()
        let trace = TimelineDragPerformanceTrace.begin("touch_surface_pan_initial_callback")
        onPanChanged(lastPanTranslationX, lastPanLocation)
        TimelineDragPerformanceTrace.end(trace)
        recordVisualDragCallback()
    }

    /// The begin callback owns navigation-state preparation before the first
    /// retained-surface preview. Build 23 proved this unmeasured interval could
    /// hide a 99.10 ms pause, so keep it inside the same stall attribution and
    /// drag trace used by changed callbacks.
    ///
    /// Portrait+editing begin callbacks then stalled 13-112 ms while landscape
    /// stayed clean, leaving two candidate causes that wall time alone cannot
    /// separate. The paired wall/CPU reads below decide it from one device log:
    /// - `cpu ≈ wall` -> the callback ran the whole time: synchronous app work.
    /// - `cpu ≈ 0` with `descheduled ≈ wall` -> main-thread starvation by
    ///   background workers (waveform extraction), not app work.
    ///
    /// `pan_begin_callback_wall_ms` now measures exactly the interval the
    /// `trackpad_pan_begin_callback` stall scope used to cover, and reports it
    /// on every gesture instead of only when that scope happened to win the
    /// worst pass. Re-opening a scope here would make the whole callback the
    /// widest scope of its pass forever, and `MainActorStallProbe` reports only
    /// the widest one — the `pan_begin_*` scopes inside `beginPan` could then
    /// never reach the log, which is the question this build has to answer.
    private func emitMeasuredPanBegan(_ location: CGPoint) {
        let trace = TimelineDragPerformanceTrace.begin(
            "touch_surface_pan_begin_callback"
        )
        measuringBeginCallbackCost {
            onPanBegan(location)
        }
        TimelineDragPerformanceTrace.end(trace)
    }

    /// Pinch's twin of `emitMeasuredPanBegan`: the same two candidate causes,
    /// the same four summary fields, the same decision rule.
    private func emitMeasuredPinchBegan() {
        let trace = TimelineDragPerformanceTrace.begin(
            "touch_surface_pinch_begin_callback"
        )
        measuringBeginCallbackCost {
            onPinchBegan()
        }
        TimelineDragPerformanceTrace.end(trace)
    }

    /// Four clock reads, at begin only. Nothing here runs on the 240 Hz move
    /// path. `CLOCK_THREAD_CPUTIME_ID` counts only this thread's on-CPU time,
    /// so `wall - cpu` is exactly the interval the main thread was not running.
    private func measuringBeginCallbackCost(_ body: () -> Void) {
        let wallStart = CACurrentMediaTime()
        let cpuStart = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        body()
        let cpuEnd = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        let wallEnd = CACurrentMediaTime()
        // A failed CPU-clock read returns 0. Reporting that as "0 ms of CPU"
        // would fabricate the starvation verdict, so leave the row
        // `not_observed` instead.
        guard cpuStart > 0, cpuEnd >= cpuStart else { return }
        dragSummaryDiagnostic?.recordBeginCallbackCost(
            wallMilliseconds: (wallEnd - wallStart) * 1_000,
            cpuMilliseconds: Double(cpuEnd - cpuStart) / 1_000_000
        )
    }

    private func beginPlayheadDragFromSingleFingerPending(
        at point: CGPoint,
        emitCurrentLocation: Bool,
        beganFromStationaryHold: Bool = false
    ) {
        guard mode == .singleFingerPending else { return }
        cancelSingleFingerPlayheadHoldLock()
        mode = .singleFingerPlayheadDrag
        playheadDragBeganFromStationaryHold = beganFromStationaryHold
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
            let trace = TimelineDragPerformanceTrace.begin("touch_surface_pan_changed_callback")
            onPanChanged(translation, lastPanLocation)
            TimelineDragPerformanceTrace.end(
                trace,
                fields: ["translation_x": .double(Double(translation))]
            )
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
            // Decide on the furthest MEASURED sample in this event (240 Hz
            // digitizer history), not just the last actual location. The
            // promotion below still anchors on `point`, so nothing moves
            // differently — only the lock lands one delivery interval sooner.
            let decisionPoint = TimelineTrackpadGesturePolicy.singleFingerDecisionPoint(
                startPoint: startPoint,
                actualPoint: point,
                coalescedPoints: measuredSingleFingerDecisionPoints
            )
            let decision = isContinuationOfLockedTouchSequence
                ? TimelineTrackpadGesturePolicy.singleFingerContinuationDecision(
                    startPoint: startPoint,
                    currentPoint: decisionPoint
                )
                : TimelineTrackpadGesturePolicy.singleFingerDecision(
                    startPoint: startPoint,
                    currentPoint: decisionPoint,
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

    private func finishEndedTouches(
        _ touches: Set<UITouch>,
        phase: String,
        recognizesTap: Bool,
        event: UIEvent?
    ) {
        // Teardown answers to tracked-ness, never to the policy. PencilInputPolicy
        // arms mid-gesture, so a finger admitted while dormant reports itself
        // inadmissible by the time it lifts; releasing only what the policy still
        // likes would strand that finger in activeTouches with its mode, keyboard
        // session and latency sequence open for the rest of the process. Whatever
        // touchesBegan admitted, this releases — cancelled included, since
        // System cancellation (gesture takeover, incoming call, etc.) routes the
        // most easily-mistaken touches through exactly this path.
        let editingTouches = touches.filter { activeTouches[$0] != nil }
        guard !editingTouches.isEmpty else {
            // Nothing tracked is lifting, so nothing here owns a mode, a latency
            // sequence or an entry to release — and the teardown below would end a
            // Pencil drag still on the glass. A swallowed palm only owes the latch
            // back, whether it ends or is cancelled.
            if suppressedTouchSequence == .palm {
                suppressedTouchSequence = .none
            }
            return
        }
        let now = CACurrentMediaTime()
        // Prediction is presentation-only. Commit/cancel always resolves from
        // UIKit's actual terminal touch locations.
        for touch in editingTouches {
            activeTouches[touch] = touch.location(in: self)
        }
        recordMultiFingerTapTravelAndSample()
        markMultiTouchInteractionTimestampIfNeeded(now: now)
        if suppressesMultitouchRemainderUntilAllTouchesLift {
            for touch in editingTouches {
                activeTouches.removeValue(forKey: touch)
                startTouchPoints.removeValue(forKey: touch)
            }
            refreshTouchPoints(immediate: true)
            logTouchInput(
                phase: phase,
                touches: editingTouches,
                event: event,
                flush: activeTouches.isEmpty
            )
            guard activeTouches.isEmpty else { return }
            suppressesMultitouchRemainderUntilAllTouchesLift = false
            BackgroundAnalysisInteractionGate.shared.setActive(
                false,
                for: .scrub,
                source: backgroundAnalysisInteractionGateSource
            )
            endKeyboardPreservingTouchIfNeeded()
            mode = .none
            lastPanTranslationX = 0
            lastPinchMagnification = 1
            setPlayheadMovementModeActive(false)
            finishTouchLatencySequence(phase: phase)
            resetCurrentMultiFingerTapTracking()
            logTouchMode("multitouch_remainder_released", flush: true)
            return
        }
        // A double tap recognized on the second touch-down is already latched
        // as a suppressed sequence. Tear it down before consulting UIKit's
        // terminal tapCount fallback, otherwise the same double tap can fire
        // once on touch-down and again on touch-up.
        if suppressedTouchSequence != .none {
            finishSuppressedTap(
                editingTouches,
                recognizesTap: recognizesTap,
                phase: phase
            )
            logTouchInput(phase: phase, touches: editingTouches, event: event, flush: true)
            return
        }
        if recognizesTap,
           handleSystemDoubleTap(
               editingTouches,
               currentTime: now,
               phase: phase
           ) {
            logTouchInput(phase: phase, touches: editingTouches, event: event, flush: true)
            return
        }
        if recognizesTap {
            updateSingleTapCandidateIfNeeded()
        } else if shouldPreserveCancelledSingleTapAsDoubleTapCandidate(
            phase: phase,
            timestamp: now
        ) {
            // UIKit can cancel the first short physical contact while its
            // double-tap recognizer is still waiting for the second contact.
            // Ordinary editing keeps only the pair candidate. A presentation
            // that explicitly owns one-finger taps delays its harmless cancel
            // action through the same window, so a second tap can still consume
            // the candidate and confirm instead.
            let candidateOnly = !recognizesTapsWhilePlayheadMovementForced
            updateSingleTapCandidateIfNeeded(candidateOnly: candidateOnly)
        } else {
            cancelPendingSingleTapCandidate()
        }
        // editingTouches is a subset of activeTouches by construction above, so the
        // counts alone settle whether the whole gesture is lifting.
        let endingAllActiveTouches = editingTouches.count >= activeTouches.count
        if recognizesTap, endingAllActiveTouches {
            finishMultiFingerTapIfNeeded()
        }
        let terminalMode = mode
        finishCurrentMode()
        for touch in editingTouches {
            activeTouches.removeValue(forKey: touch)
            startTouchPoints.removeValue(forKey: touch)
        }
        refreshTouchPoints(immediate: true)
        logTouchInput(phase: phase, touches: editingTouches, event: event, flush: activeTouches.isEmpty)
        if activeTouches.isEmpty {
            BackgroundAnalysisInteractionGate.shared.setActive(
                false,
                for: .scrub,
                source: backgroundAnalysisInteractionGateSource
            )
            endKeyboardPreservingTouchIfNeeded()
            mode = .none
            lastPanTranslationX = 0
            lastPinchMagnification = 1
            setPlayheadMovementModeActive(false)
            finishTouchLatencySequence(phase: phase)
            resetCurrentMultiFingerTapTracking()
            return
        }
        mode = .none
        if terminalMode == .pinch || terminalMode == .twoFingerSlice {
            suppressesMultitouchRemainderUntilAllTouchesLift = true
            cancelSingleFingerPlayheadHoldLock()
            setPlayheadMovementModeActive(false)
            logTouchMode("multitouch_remainder_suppressed", flush: true)
            return
        }
        beginModeIfNeeded()
    }

    private func handlePossibleDoubleTap(_ touches: Set<UITouch>) -> Bool {
        let now = CACurrentMediaTime()
        guard TimelineTrackpadGesturePolicy.allowsDoubleTap(
            currentTime: now,
            lastMultiTouchInteractionTime: lastMultiTouchInteractionTimestamp
        ) else {
            cancelPendingSingleTapCandidate()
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
        // The acceptance window is the same one the candidate was scheduled
        // with, so a presentation that widened it cannot have its 확인 eaten by
        // a narrower test here.
        let decisionWindow = TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
            presentationClaimsTaps: recognizesTapsWhilePlayheadMovementForced,
            shippedInterval: Self.xcuiDoubleTapInterval
        )
        let candidate = tapSequenceState.consumePendingDoubleTap(
            timestamp: now,
            location: location,
            decisionWindow: decisionWindow
        )
        suppressedTouchSequence = candidate == nil ? .none : .doubleTap
        if let candidate {
            doubleTapTiming = TimelineTrackpadTapTiming(
                secondsSincePreviousTap: max(0, now - candidate.timestamp),
                secondsSinceScrubEnded: secondsSinceHandleScrubEnded(at: now),
                decisionWindow: decisionWindow
            )
            pendingSingleTapWorkItem?.cancel()
            pendingSingleTapWorkItem = nil
            finishCurrentMode()
            // Latch the second tap. Presentation-scoped taps keep their own
            // action; the ordinary widget may give its held horizontal tail to
            // the package-owned fast-search shuttle.
            fastSearchTailState.begin(
                anchorX: allowsDoubleTapFastSearch ? location.x : nil,
                actionLocation: location
            )
            logTouchMode("double_tap_began", flush: true)
        }
        return candidate != nil
    }

    /// Horizontal updates while the second tap remains held. Small drift stays
    /// a tap; crossing the package dead zone starts fast search exactly once.
    private func handleShuttleMove(_ touches: Set<UITouch>) {
        guard allowsDoubleTapFastSearch else { return }
        // A second finger means the user is starting a different gesture; the
        // shuttle yields rather than fighting the two-finger arbitration.
        guard activeTouches.count <= 1,
              touches.count == 1,
              let touch = touches.first,
              activeTouches[touch] != nil else {
            finishFastSearchTail(recognizesTap: false)
            return
        }
        guard let displacement = fastSearchTailState.displacement(
            currentX: touch.location(in: self).x
        ) else {
            return
        }
        if !fastSearchTailState.isFastSearchActive {
            guard TouchWidgetTrackpadShuttlePolicy.isEngaged(
                displacement: displacement
            ) else {
                return
            }
            guard fastSearchTailState.engageFastSearch() else { return }
            // A completed pair remains a transport-I gesture and must never
            // flash the speed guide. Publish the guide only in the exact input
            // callback that crosses the package-owned 24pt shuttle dead zone.
            setFastSearchTailHoldPublished(true)
            logTouchMode("fast_search", flush: true)
            onShuttleBegan(displacement)
            return
        }
        onShuttleChanged(displacement)
    }

    /// Atomically consumes the held double-tap tail. The package transition
    /// guarantees that neither the fast-search end nor the released-pair
    /// action can be emitted twice across UIKit teardown paths.
    @discardableResult
    private func finishFastSearchTail(
        recognizesTap: Bool,
        timestamp: CFTimeInterval = CACurrentMediaTime()
    ) -> TouchWidgetTrackpadFastSearchTailCompletion {
        let completion = fastSearchTailState.finish(recognizesTap: recognizesTap)
        setFastSearchTailHoldPublished(false)
        if completion.didEngageFastSearch {
            tapSequenceState.recordFastSearchCompletion(timestamp: timestamp)
        }
        if completion.shouldEndFastSearch {
            onShuttleEnded()
        }
        return completion
    }

    private func setFastSearchTailHoldPublished(_ isHeld: Bool) {
        guard isFastSearchTailHoldPublished != isHeld else { return }
        isFastSearchTailHoldPublished = isHeld
        onFastSearchTailHoldChanged(isHeld)
    }

    private func finishSuppressedTap(
        _ touches: Set<UITouch>,
        recognizesTap: Bool,
        phase: String
    ) {
        let completion = finishFastSearchTail(
            recognizesTap: suppressedTouchSequence == .doubleTap && recognizesTap
        )
        let actionLocation = completion.actionLocation
        let actionTiming = doubleTapTiming ?? .notObserved
        doubleTapTiming = nil
        cancelPendingSingleTapCandidate()
        for touch in touches {
            activeTouches.removeValue(forKey: touch)
            startTouchPoints.removeValue(forKey: touch)
        }
        refreshTouchPoints(immediate: true)
        if activeTouches.isEmpty {
            BackgroundAnalysisInteractionGate.shared.setActive(
                false,
                for: .scrub,
                source: backgroundAnalysisInteractionGateSource
            )
            endKeyboardPreservingTouchIfNeeded()
            finishTouchLatencySequence(phase: phase)
            resetCurrentMultiFingerTapTracking()
        }
        cancelSingleFingerPlayheadHoldLock()
        suppressedTouchSequence = .none
        mode = .none
        lastPanTranslationX = 0
        lastPinchMagnification = 1
        setPlayheadMovementModeActive(false)
        if let actionLocation {
            emitCompletedDoubleTapAction(at: actionLocation, timing: actionTiming)
        }
    }

    private func handleSystemDoubleTap(
        _ touches: Set<UITouch>,
        currentTime: CFTimeInterval,
        phase: String
    ) -> Bool {
        guard TimelineTrackpadGesturePolicy.allowsDoubleTap(
            currentTime: currentTime,
            lastMultiTouchInteractionTime: lastMultiTouchInteractionTimestamp
        ) else {
            cancelPendingSingleTapCandidate()
            return false
        }
        guard let touch = touches.first,
              TouchWidgetTrackpadSystemDoubleTapPolicy.isEligible(
                  TouchWidgetTrackpadSystemDoubleTapContext(
                      changedTouchCount: touches.count,
                      tapCount: touch.tapCount,
                      activeTouchCount: activeTouches.count,
                      panTranslationX: lastPanTranslationX,
                      allowsCurrentMode:
                          mode == .pan
                          || mode == .none
                          || mode == .singleFingerPending
                  )
              ) else {
            return false
        }

        let location = touch.location(in: self)
        let previousTapTimestamp = tapSequenceState.pendingSingleTap?.timestamp
        let timing = TimelineTrackpadTapTiming(
            secondsSincePreviousTap: previousTapTimestamp.map {
                max(0, currentTime - $0)
            },
            secondsSinceScrubEnded: secondsSinceHandleScrubEnded(at: currentTime),
            decisionWindow: TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
                presentationClaimsTaps: recognizesTapsWhilePlayheadMovementForced,
                shippedInterval: Self.xcuiDoubleTapInterval
            )
        )
        finishFastSearchTail(recognizesTap: false)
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
        cancelPendingSingleTapCandidate()
        setPlayheadMovementModeActive(false)
        BackgroundAnalysisInteractionGate.shared.setActive(
            false,
            for: .scrub,
            source: backgroundAnalysisInteractionGateSource
        )
        endKeyboardPreservingTouchIfNeeded()
        finishTouchLatencySequence(phase: phase)
        resetCurrentMultiFingerTapTracking()
        emitCompletedDoubleTapAction(at: location, timing: timing)
        return true
    }

    private func markMultiTouchInteractionTimestampIfNeeded(now: CFTimeInterval) {
        guard mode == .pinch || mode == .twoFingerPending || activeTouches.count >= 2 else {
            return
        }
        lastMultiTouchInteractionTimestamp = now
    }

    private func shouldPreserveCancelledSingleTapAsDoubleTapCandidate(
        phase: String,
        timestamp: CFTimeInterval
    ) -> Bool {
        TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
            TouchWidgetTrackpadCancelledTapCandidateContext(
                terminalPhase: phase == "cancelled" ? .cancelled : .ended,
                hasSuppressedSequence: suppressedTouchSequence != .none,
                activeTouchCount: activeTouches.count,
                maximumTouchCount: maximumTouchCountInSequence,
                isSingleFingerPending: mode == .singleFingerPending,
                forcesMovementMode:
                    forcesPlayheadMovementMode
                    && !recognizesTapsWhilePlayheadMovementForced,
                isRecognizerAwaitingContinuation:
                    completedDoubleTapRecognizer.isEnabled
                    && completedDoubleTapRecognizer.state == .possible,
                isApplicationActive:
                    window != nil
                    && UIApplication.shared.applicationState == .active,
                timestamp: timestamp,
                touchBeganTimestamp: singleFingerStartTimestamp,
                travelDistanceSquared: currentSingleFingerTravelDistanceSquared()
            )
        )
    }

    private func updateSingleTapCandidateIfNeeded(candidateOnly: Bool = false) {
        guard activeTouches.count == 1, let location = activeTouches.values.first else { return }
        let tapTravelLimit = TimelineTrackpadGesturePolicy.singleFingerTapMaximumTravel
        let now = CACurrentMediaTime()
        if mode == .singleFingerPlayheadDrag,
           playheadDragBeganFromStationaryHold {
            // The hold already selected x0.5. Its release is the end of that
            // intent, never the separate single-tap command that exits x0.5.
            // Only a travelled hold starts the ordinary post-scrub grace; a
            // still hold must leave the next deliberate single-tap exit live.
            if currentSingleFingerTravelDistanceSquared()
                >= tapTravelLimit * tapTravelLimit {
                noteHandleScrubEnded(at: now)
            }
            return
        }
        let decision = TimelineTrackpadGesturePolicy.presentationTapDecision(
            presentationClaimsTaps: recognizesTapsWhilePlayheadMovementForced,
            contactDuration: max(0, now - singleFingerStartTimestamp),
            secondsSinceScrubEnded: secondsSinceHandleScrubEnded(at: singleFingerStartTimestamp)
        )
        switch mode {
        case .pan:
            guard abs(lastPanTranslationX) < tapTravelLimit else { return }
        case .singleFingerPending:
            guard currentSingleFingerTravelDistanceSquared()
                    < tapTravelLimit * tapTravelLimit else { return }
        case .singleFingerPlayheadDrag:
            // Forced precise-scrub mode locks on touch-DOWN, so a plain tap
            // inside 자막 분할 모드 never reaches `.singleFingerPending` and used to
            // be swallowed here. It is still a tap when the finger did not
            // travel, and the presentation that claims it decides that.
            guard TimelineTrackpadGesturePolicy.recognizesTapWhilePlayheadMovementForced(
                forcesPlayheadMovementMode: forcesPlayheadMovementMode,
                presentationClaimsTaps: recognizesTapsWhilePlayheadMovementForced,
                travelDistanceSquared: currentSingleFingerTravelDistanceSquared()
            ) else {
                noteHandleScrubEnded(at: now)
                return
            }
        default:
            return
        }
        // Owner (build 39, device): a 자막 분할 handle drag that ended back inside
        // the 6 pt radius still read as a tap and cancelled the dialog. A
        // contact held far past a tap is the scrub itself — it owns no action
        // and arms none, so 확인 stays a genuine double tap.
        guard decision != .notATap else {
            noteHandleScrubEnded(at: now)
            return
        }
        let previousTapTimestamp = tapSequenceState.pendingSingleTap?.timestamp
        let decisionWindow = TimelineTrackpadGesturePolicy.oneFingerTapDecisionInterval(
            presentationClaimsTaps: recognizesTapsWhilePlayheadMovementForced,
            shippedInterval: Self.xcuiDoubleTapInterval
        )
        cancelPendingSingleTapCandidate()
        guard let token = tapSequenceState.registerSingleTapCandidate(
            timestamp: now,
            location: location
        ) else {
            return
        }
        let timing = TimelineTrackpadTapTiming(
            secondsSincePreviousTap: previousTapTimestamp.map {
                max(0, singleFingerStartTimestamp - $0)
            },
            secondsSinceScrubEnded: secondsSinceHandleScrubEnded(at: singleFingerStartTimestamp),
            decisionWindow: decisionWindow
        )
        let deliversTapAction = !candidateOnly && decision == .tapAction
        let workItem = DispatchWorkItem { [weak self] in
            guard let self,
                  self.tapSequenceState.consumeSingleTapCandidate(token: token) != nil else {
                return
            }
            self.pendingSingleTapWorkItem = nil
            // The candidate must expire on schedule either way, so a much later
            // tap can never latch 확인. Only the ACTION is withheld while the
            // post-scrub grace is still running.
            guard deliversTapAction else { return }
            self.onSingleTap(location, timing)
        }
        pendingSingleTapWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + decisionWindow,
            execute: workItem
        )
    }

    private func cancelPendingSingleTapCandidate() {
        pendingSingleTapWorkItem?.cancel()
        pendingSingleTapWorkItem = nil
        tapSequenceState.cancelSingleTapCandidate()
    }

    /// A one-finger contact that ended without qualifying as a tap moved the
    /// 자막 분할 handle (or the precise scrub). The next tap measures its grace
    /// from here, so an accidental brush cannot discard that adjustment.
    private func noteHandleScrubEnded(at time: CFTimeInterval) {
        lastHandleScrubEndedTimestamp = time
    }

    private func secondsSinceHandleScrubEnded(at time: CFTimeInterval) -> TimeInterval? {
        guard lastHandleScrubEndedTimestamp > 0 else { return nil }
        return max(0, time - lastHandleScrubEndedTimestamp)
    }

    private func finishCurrentMode() {
        switch mode {
        case .pan:
            let actualTranslation = resolvedPanTranslationX()
            let actualLocation = currentSingleTouchPoint() ?? lastPanLocation
            lastPanTranslationX = actualTranslation
            lastPanLocation = actualLocation
            let trace = TimelineDragPerformanceTrace.begin("touch_surface_pan_ended_callback")
            onPanEnded(actualTranslation, actualLocation)
            TimelineDragPerformanceTrace.end(
                trace,
                fields: ["translation_x": .double(Double(actualTranslation))]
            )
            recordModelCommitCallback()
            panTranslationCarryoverX = 0
        case .singleFingerPlayheadDrag:
            if fastSearchTailState.isFastSearchActive {
                finishFastSearchTail(recognizesTap: false)
            } else if didEmitPlayheadDragChange {
                let actualLocation = currentSingleTouchPoint() ?? lastPlayheadDragLocation
                lastPlayheadDragLocation = actualLocation
                onPlayheadDragEnded(actualLocation)
                recordModelCommitCallback()
            }
            setPlayheadMovementModeActive(false)
            playheadDragBeganFromStationaryHold = false
        case .pinch:
            clearTwoFingerDoubleTapCandidate()
            let actualMagnification = currentPinchMagnification()
            lastPinchMagnification = actualMagnification
            onPinchEnded(actualMagnification)
            recordModelCommitCallback()
            setPlayheadMovementModeActive(false)
        case .twoFingerSlice:
            clearTwoFingerDoubleTapCandidate()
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
            resetTwoFingerSliceVisualOffset()
            setPlayheadMovementModeActive(false)
        case .none:
            resetTwoFingerSliceVisualOffset()
            setPlayheadMovementModeActive(false)
        }
    }

    private func finishMultiFingerTapIfNeeded() {
        guard multiFingerTapRemainsEligible,
              maximumTouchCountInSequence == 2 || maximumTouchCountInSequence == 3,
              let startSample = multiFingerTapStartSample,
              let latestSample = multiFingerTapLatestSample else {
            return
        }
        let now = CACurrentMediaTime()
        let elapsedTime = max(0, now - multiFingerTapStartTimestamp)
        let maximumTravel = TimelineTrackpadGesturePolicy.twoFingerTapMaximumCentroidTravel
        let isTap: Bool
        if maximumTouchCountInSequence == 2 {
            isTap = TimelineTrackpadGesturePolicy.isTwoFingerTap(
                startCentroid: startSample.centroid,
                currentCentroid: latestSample.centroid,
                startDistance: startSample.distance,
                currentDistance: latestSample.distance,
                elapsedTime: elapsedTime
            )
                && multiFingerMaximumTouchTravelSquared <= maximumTravel * maximumTravel
        } else {
            isTap = elapsedTime <= TimelineTrackpadGesturePolicy.twoFingerTapMaximumDuration
                && multiFingerMaximumTouchTravelSquared <= maximumTravel * maximumTravel
        }
        guard isTap else { return }

        let isSecondNearbyTwoFingerTap = maximumTouchCountInSequence == 2
            && TimelineTrackpadGesturePolicy.isDoubleTwoFingerTap(
                currentTime: now,
                lastTapTime: lastTwoFingerTapTimestamp,
                currentCentroid: latestSample.centroid,
                lastTapCentroid: lastTwoFingerTapCentroid
            )
        switch TimelineTrackpadGesturePolicy.multiFingerTapResolution(
            touchCount: maximumTouchCountInSequence,
            isSecondNearbyTwoFingerTap: isSecondNearbyTwoFingerTap,
            allowsBoundaryAlignment: allowsTwoFingerSlice
        ) {
        case .none:
            return
        case .scheduleUndo:
            // A non-matching second tap is a second undo, not a replacement for
            // the first. Preserve chronological action order before starting
            // this tap's double-tap discrimination window.
            performPendingTwoFingerUndoIfNeeded()
            lastTwoFingerTapTimestamp = now
            lastTwoFingerTapCentroid = latestSample.centroid
            scheduleTwoFingerUndo()
            logTouchMode("two_finger_undo_pending", flush: true)
        case .redo:
            performPendingTwoFingerUndoIfNeeded()
            clearTwoFingerDoubleTapCandidate()
            if performHistoryAction(.redo) {
                logTouchMode("three_finger_redo", flush: true)
            }
        case .alignNearestSubtitleBoundary:
            cancelPendingTwoFingerUndo()
            clearTwoFingerDoubleTapCandidate()
            TimelineTrackpadAutomationProofContext.withPhysicalUITouchCallback {
                onTwoFingerTapTriggered()
            }
            logTouchMode("two_finger_boundary_alignment", flush: true)
            recordModelCommitCallback()
        }
    }

    private func scheduleTwoFingerUndo() {
        let token = UUID()
        pendingTwoFingerUndoWorkItem?.cancel()
        pendingTwoFingerUndoToken = token
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.pendingTwoFingerUndoToken == token else { return }
            self.performPendingTwoFingerUndoIfNeeded()
        }
        pendingTwoFingerUndoWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + TimelineTrackpadGesturePolicy.doubleTapInterval,
            execute: workItem
        )
    }

    private func performPendingTwoFingerUndoIfNeeded() {
        guard pendingTwoFingerUndoToken != nil else { return }
        pendingTwoFingerUndoWorkItem?.cancel()
        pendingTwoFingerUndoWorkItem = nil
        pendingTwoFingerUndoToken = nil
        clearTwoFingerDoubleTapCandidate()
        if performHistoryAction(.undo) {
            logTouchMode("two_finger_undo", flush: true)
        }
    }

    private func cancelPendingTwoFingerUndo() {
        pendingTwoFingerUndoWorkItem?.cancel()
        pendingTwoFingerUndoWorkItem = nil
        pendingTwoFingerUndoToken = nil
    }

    @discardableResult
    private func performHistoryAction(_ action: TimelineTrackpadHistoryAction) -> Bool {
        var didMutate = false
        TimelineTrackpadAutomationProofContext.withPhysicalUITouchCallback {
            didMutate = onHistoryActionTriggered(action)
        }
        if didMutate {
            recordModelCommitCallback()
        }
        return didMutate
    }

    @discardableResult
    private func emitTwoFingerSliceVisualOffset(currentCentroid: CGPoint? = nil) -> CGFloat {
        logFirstPreviewLatencyIfNeeded(kind: "two_finger_slice_visual_offset")
        let rawOffset = TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
            startCentroid: twoFingerStartCentroid,
            currentCentroid: currentCentroid ?? twoFingerLatestCentroid
        )
        // Two-finger slicing is a direct input-frame path. The pure detent map
        // is O(1) and publishes split/delete preview immediately; it must not
        // wait on the 0.5 s playhead-handle dwell or a queued main-thread job.
        let visualOffset = SubtitleSegmentSliceGesture.detentedActionOffsetY(
            rawOffsetY: rawOffset
        )
        TimelineTrackpadAutomationProofContext.withPhysicalUITouchCallback {
            onTwoFingerSliceVisualOffsetChanged(visualOffset)
        }
        recordVisualDragCallback(countsAsModelCommit: false)
        return visualOffset
    }

    private func resetTwoFingerSliceVisualOffset() {
        TimelineTrackpadAutomationProofContext.withPhysicalUITouchCallback {
            onTwoFingerSliceVisualOffsetChanged(0)
        }
    }

    private func scheduleSingleFingerPlayheadHoldLock() {
        cancelSingleFingerPlayheadHoldLock()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self,
                  self.mode == .singleFingerPending,
                  self.activeTouches.count == 1,
                  let point = self.currentSingleTouchPoint(),
                  TimelineTrackpadGesturePolicy.shouldBeginLongPressSlowSearch(
                    elapsedTime: CACurrentMediaTime() - self.singleFingerStartTimestamp,
                    travelDistanceSquared: self.currentSingleFingerTravelDistanceSquared()
                  ) else {
                return
            }
            switch self.onPlayheadHold() {
            case .beginPlayheadDrag:
                self.beginPlayheadDragFromSingleFingerPending(
                    at: point,
                    emitCurrentLocation: true,
                    beganFromStationaryHold: true
                )
            case .consume:
                // The hold already changed the selected playback-search mode.
                // Suppress the rest of this contact so its release cannot also
                // become the x0.5 single-tap exit or transport double-tap.
                self.cancelSingleFingerPlayheadHoldLock()
                self.suppressedTouchSequence = .playbackSearchModeToggle
                self.mode = .none
                self.logTouchMode("playback_search_mode_toggle", flush: true)
            }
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

    private func clearTwoFingerDoubleTapCandidate() {
        lastTwoFingerTapTimestamp = 0
        lastTwoFingerTapCentroid = .zero
    }

    private func resetCurrentMultiFingerTapTracking() {
        maximumTouchCountInSequence = 0
        multiFingerTapStartSample = nil
        multiFingerTapLatestSample = nil
        multiFingerTapStartTimestamp = 0
        multiFingerTapRemainsEligible = false
        multiFingerSequenceStartTouchPoints.removeAll(keepingCapacity: true)
        multiFingerMaximumTouchTravelSquared = 0
    }

    private func recordMultiFingerTouchCountAndSampleIfNeeded() {
        maximumTouchCountInSequence = max(maximumTouchCountInSequence, activeTouches.count)
        guard activeTouches.count >= 2 else { return }
        let sample = currentTwoFingerTouchSample()
        if multiFingerTapStartSample == nil {
            multiFingerTapStartSample = sample
            multiFingerTapStartTimestamp = CACurrentMediaTime()
            multiFingerTapRemainsEligible = true
        }
        multiFingerTapLatestSample = sample
    }

    private func recordMultiFingerTapTravelAndSample() {
        for (touch, point) in activeTouches {
            guard let startPoint = multiFingerSequenceStartTouchPoints[touch] else { continue }
            multiFingerMaximumTouchTravelSquared = max(
                multiFingerMaximumTouchTravelSquared,
                startPoint.squaredDistance(to: point)
            )
        }
        guard activeTouches.count >= 2 else { return }
        multiFingerTapLatestSample = currentTwoFingerTouchSample()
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
        TouchWidgetTrackpadTouchGeometry.pinchMagnification(
            currentDistance: distance ?? currentTouchDistance(),
            startDistance: pinchStartDistance
        )
    }

    private func currentTouchDistance() -> CGFloat {
        currentTwoFingerTouchSample().distance
    }

    private func currentTouchCentroid() -> CGPoint {
        currentTwoFingerTouchSample().centroid
    }

    private func currentTwoFingerTouchSample() -> TwoFingerTouchSample {
        guard let points = firstTwoActiveTouchPoints(),
              let geometry = TouchWidgetTrackpadTouchGeometry.twoFingerGeometry(
                  first: points.0,
                  second: points.1
              ) else {
            return TwoFingerTouchSample(centroid: .zero, distance: 1)
        }
        return TwoFingerTouchSample(
            centroid: geometry.centroid,
            distance: geometry.distance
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
        guard let geometry = TouchWidgetTrackpadTouchGeometry.twoFingerGeometry(
            first: first,
            second: second
        ) else {
            return nil
        }
        return TwoFingerTouchSample(
            centroid: geometry.centroid,
            distance: geometry.distance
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

    /// Real (non-predicted) touch history for this event. Empty when UIKit gave
    /// no coalesced samples, which leaves the decision exactly where it was.
    private func measuredSingleFingerPoints(for touches: Set<UITouch>, event: UIEvent?) -> [CGPoint] {
        guard activeTouches.count == 1,
              let touch = touches.first,
              let coalesced = event?.coalescedTouches(for: touch),
              coalesced.count > 1
        else { return [] }
        return TimelineTrackpadMeasuredTouchPolicy.chronological(
            coalesced.map {
                TimelineTrackpadMeasuredTouchSample(
                    timestamp: $0.timestamp,
                    location: $0.location(in: self)
                )
            }
        ).map(\.location)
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

    private func refreshTouchPoints(immediate _: Bool = false) {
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
        lastPublishedTouchPoints = points
        dragSummaryDiagnostic?.recordTouchIndicatorLayerUpdate()
        updateTouchIndicatorLayers(points)
    }

    private func updateTouchIndicatorLayers(_ points: [TimelineTrackpadTouchPoint]) {
        let visiblePoints = touchIndicatorsEnabled ? points : []
        while touchIndicatorLayers.count < visiblePoints.count {
            let indicatorLayer = CAShapeLayer()
            let diameter = Self.touchIndicatorDiameter
            indicatorLayer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            indicatorLayer.path = UIBezierPath(
                ovalIn: CGRect(x: 0, y: 0, width: diameter, height: diameter)
            ).cgPath
            indicatorLayer.fillColor = touchIndicatorFillColor.cgColor
            indicatorLayer.strokeColor = touchIndicatorStrokeColor.cgColor
            indicatorLayer.lineWidth = 1
            indicatorLayer.zPosition = 1_000
            layer.addSublayer(indicatorLayer)
            touchIndicatorLayers.append(indicatorLayer)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, indicatorLayer) in touchIndicatorLayers.enumerated() {
            if index < visiblePoints.count {
                indicatorLayer.position = visiblePoints[index].position
                indicatorLayer.isHidden = false
            } else {
                indicatorLayer.isHidden = true
            }
        }
        CATransaction.commit()
    }

    private func beginTouchLatencySequence() {
        touchLatencySequenceID += 1
        touchSequencePreservesKeyboardAtBegan = preservesKeyboardOnTouch
        let beganUptime = CACurrentMediaTime()
        touchSequenceBeganUptime = beganUptime
        dragSummaryDiagnostic = TimelineTrackpadDragSummaryDiagnostic(
            sequenceID: touchLatencySequenceID,
            beganUptime: beganUptime
        )
        // Zero the clip-trim snap lookup counters for this sequence so a
        // scrub-only drag never inherits a previous trim drag's totals. A trim
        // gesture that owns part of this sequence re-zeros at its own
        // touch-down and then records into the same accumulator, which the
        // summary below reads back.
        NLEClipTrimSnapLookupDiagnostics.shared.beginDrag()
        didLogFirstModeLockLatency = false
        didLogFirstPreviewLatency = false
        isContinuationOfLockedTouchSequence = false
        // Owner 2026-07-25: the drag summary reported gaps up to 155 ms without
        // naming what held the main actor. Arm the run-loop probe for exactly
        // this gesture so the summary carries a measured attribution instead of
        // a suspicion.
        MainActorStallProbe.shared.begin(now: beganUptime)
        ProjectOpenFirstInputLatencyProbe.shared.recordTouchDown(now: beganUptime)
    }

    private func finishTouchLatencySequence(phase: String) {
        mainActorStallSnapshot = MainActorStallProbe.shared.end()
        logTouchDragSummaryIfNeeded(phase: phase)
        mainActorStallSnapshot = nil
        touchSequenceBeganUptime = nil
        dragSummaryDiagnostic = nil
        isContinuationOfLockedTouchSequence = false
        currentMoveBeganUptime = nil
        didLogFirstModeLockLatency = false
        didLogFirstPreviewLatency = false
        touchSequencePreservesKeyboardAtBegan = nil
    }

    private func recordDragMove(touches: Set<UITouch>, event: UIEvent?, at uptime: CFTimeInterval) {
        dragSummaryDiagnostic?.recordMove(
            changedTouchCount: touches.count,
            coalescedTouchCount: coalescedTouchCount(for: touches, event: event),
            predictedTouchCount: predictedTouchCount(for: touches, event: event),
            at: uptime
        )
    }

    /// A mid-sequence drop back into a pending mode is a window in which the
    /// surface emits no visual callback at all. Mark it so the summary can
    /// report how long the screen actually stood still, separately from
    /// main-thread busy time.
    private func noteTouchSequencePendingReentry() {
        guard dragSummaryDiagnostic != nil else { return }
        dragSummaryDiagnostic?.recordPendingReentry(at: CACurrentMediaTime())
    }

    private func recordVisualDragCallback(
        countsAsModelCommit: Bool = false,
        completedUptime: CFTimeInterval = CACurrentMediaTime()
    ) {
        isContinuationOfLockedTouchSequence = true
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
        // Deliberately NOT diagnosticInputKind(): analyze_nle_perceived_delay.py
        // requires input_kind == "touch" on this event and
        // analyze_device_timeline_log.py drops any drag summary outside
        // {touch, multi_touch}, so a "pencil" here would silently delete Pencil
        // drags from the perf gate. The per-touch events below carry the type.
        let summaryInputKind = summaryTouchCount >= 2
            || summaryTouchWindowKind == "two_finger_slice"
            || summaryTouchWindowKind == "pinch"
            ? "multi_touch"
            : "touch"
        // Clip-trim boundary snap lookups run in the SwiftUI trim gesture, not
        // in this surface; the shared accumulator (zeroed when this sequence
        // began) carries their per-drag totals into this summary row.
        let snapLookups = NLEClipTrimSnapLookupDiagnostics.shared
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
            touchWindowKind: summaryTouchWindowKind,
            snapLookupCount: snapLookups.lookupCount,
            snapCandidateLookupCount: snapLookups.maxCandidateCount,
            snapCandidateLookupMilliseconds: snapLookups.roundedTotalMilliseconds,
            snapLookupSource: snapLookups.summarySource
        )
        appendMainActorStallFields(to: &fields)
        // One-shot project-open responsiveness contract. Emitted on the first
        // drag that follows a project open and `-1 / already_reported`
        // afterwards, so a later drag can never restate a stale window.
        for (key, value) in ProjectOpenFirstInputLatencyProbe.shared.summaryFields() {
            fields[key] = value
        }
        markPhysicalUITouchSource(&fields)
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad_drag_summary",
            fields: fields,
            flush: true
        )
    }

    private func appendMainActorStallFields(to fields: inout [String: AutomationLogValue]) {
        let snapshot = mainActorStallSnapshot ?? MainActorStallSnapshot()
        fields["interaction_frame_budget_ms"] = .double(InteractionFrameBudgetPolicy.budgetMilliseconds())
        fields["interaction_frame_budget_target_hz"] = .int(InteractionFrameBudgetPolicy.targetRefreshHz)
        fields["interaction_frame_budget_source"] = .string(InteractionFrameBudgetPolicy.budgetSource())
        fields["display_frame_ms"] = .double(InteractionFrameBudgetPolicy.displayFrameMilliseconds())
        fields["main_thread_busy_max_ms"] = .double((snapshot.busyMaxMilliseconds * 100).rounded() / 100)
        fields["main_thread_busy_pass_count"] = .int(snapshot.passCount)
        fields["main_thread_busy_over_budget_count"] = .int(snapshot.overBudgetPassCount)
        fields["main_thread_stall_count"] = .int(snapshot.stallPassCount)
        fields["main_thread_busy_attribution"] = .string(snapshot.worstAttribution)
        fields["main_thread_busy_attributed_ms"] = .double((snapshot.worstScopeMilliseconds * 100).rounded() / 100)
        fields["main_thread_busy_unattributed_ms"] = .double(
            (snapshot.worstUnattributedMilliseconds * 100).rounded() / 100
        )
        fields["main_thread_idle_time_excluded"] = .bool(true)
        fields["main_thread_busy_source"] = .string(
            snapshot.hasObservation
                ? "main_run_loop_observed_busy_pass_only_v2"
                : "not_observed"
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
            inputKind: diagnosticInputKind(),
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
            inputKind: diagnosticInputKind(),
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
            inputKind: diagnosticInputKind(),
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
        fields["trackpad_surface_lifecycle_id"] = .string(
            diagnosticSurfaceLifecycleID.uuidString
        )
        fields["preserves_keyboard_at_sequence_begin"] = .bool(
            touchSequencePreservesKeyboardAtBegan ?? preservesKeyboardOnTouch
        )
        fields["preserves_keyboard_now"] = .bool(preservesKeyboardOnTouch)
        fields["keyboard_preservation_changed_during_sequence"] = .bool(
            touchSequencePreservesKeyboardAtBegan.map {
                $0 != preservesKeyboardOnTouch
            } ?? false
        )
        fields["is_keyboard_preserving_touch_active"] = .bool(
            isKeyboardPreservingTouchActive
        )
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

    /// `.pencil` is the one touch type this surface can tell apart — and it is
    /// exactly the one palm rejection turns on — so reporting it makes a rejected
    /// palm provable on-device: an armed session logs Pencil sequences and no
    /// `.direct` ones at all. Only `.pencil` is new; `.direct` keeps reporting
    /// "touch" and 2+ touches keep reporting "multi_touch", because both strings
    /// are already parsed by the log analyzers.
    private func diagnosticInputKind() -> String {
        if activeTouches.count >= 2 {
            return "multi_touch"
        }
        return activeTouches.keys.first?.type == .pencil ? "pencil" : "touch"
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
        let _ = logKeyboardLifecycleFunction()
        guard preservesKeyboardOnTouch, !isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = true
        onKeyboardPreservingTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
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
