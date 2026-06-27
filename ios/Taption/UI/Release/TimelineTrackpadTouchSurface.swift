import SwiftUI
import UIKit

struct TimelineTrackpadTouchPoint: Identifiable, Equatable {
    let id: Int
    let position: CGPoint
}

enum TimelineTrackpadPanDirection {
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
        return isInverted ? resolvedViewportWidth - clampedTouchX : clampedTouchX
    }

    static func logicalTranslation(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        translationX * viewportScale(touchWidth: touchWidth, viewportWidth: viewportWidth)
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
            "preserves_keyboard": .bool(preservesKeyboard)
        ]
        if let latencyKind {
            fields["latency_kind"] = .string(latencyKind)
        }
        return fields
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
    let onTwoFingerSliceTriggered: () -> Void
    let onTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void
    let onPinchBegan: () -> Void
    let onPinchChanged: (CGFloat) -> Void
    let onPinchEnded: (CGFloat) -> Void
    let onPlayheadDragBegan: (CGPoint) -> Void
    let onPlayheadDragChanged: (CGPoint) -> Void
    let onPlayheadDragEnded: (CGPoint) -> Void
    let onPlayheadMovementModeChanged: (Bool) -> Void
    let forcesPlayheadMovementMode: Bool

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
        view.onTwoFingerSliceTriggered = onTwoFingerSliceTriggered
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
    var onTwoFingerSliceTriggered: () -> Void = {}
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
    }

    private func configureView() {
        backgroundColor = .clear
        isOpaque = false
        isExclusiveTouch = false
        isMultipleTouchEnabled = true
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
        for touch in touches {
            activeTouches[touch] = touch.location(in: self)
        }
        refreshTouchPoints()
        if activeTouches.count >= 2 {
            handleTwoFingerMove()
        } else if activeTouches.count == 1 {
            handleSingleFingerMove()
        }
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
            ensureSingleFingerPendingMode()
        }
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
        pinchStartDistance = max(1, currentTouchDistance())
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
        pinchStartDistance = max(1, currentTouchDistance())
        twoFingerStartCentroid = currentTouchCentroid()
        twoFingerLatestCentroid = twoFingerStartCentroid
        resetTwoFingerSliceVisualOffset()
        lastPinchMagnification = 1
        didEmitPlayheadDragChange = false
        logTouchMode("two_finger_pending")
    }

    private func beginTwoFingerSliceFromPending() {
        guard mode == .twoFingerPending else { return }
        finishCurrentMode()
        mode = .twoFingerSlice
        setPlayheadMovementModeActive(false)
        logTouchMode("two_finger_slice", flush: true)
        emitTwoFingerSliceVisualOffset()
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
        lastPanTranslationX = resolvedPanTranslationX()
        lastPanLocation = currentSingleTouchPoint() ?? lastPanLocation
        logTouchMode("pan")
        onPanBegan(lastPanLocation)
        logFirstPreviewLatencyIfNeeded(kind: "pan_initial")
        onPanChanged(lastPanTranslationX, lastPanLocation)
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
        }
    }

    private func handleSingleFingerMove() {
        switch mode {
        case .pan:
            let translation = resolvedPanTranslationX()
            lastPanTranslationX = translation
            lastPanLocation = currentSingleTouchPoint() ?? lastPanLocation
            logFirstPreviewLatencyIfNeeded(kind: "pan_changed")
            onPanChanged(translation, lastPanLocation)
        case .singleFingerPlayheadDrag:
            guard let point = currentSingleTouchPoint() else { return }
            lastPlayheadDragLocation = point
            didEmitPlayheadDragChange = true
            logFirstPreviewLatencyIfNeeded(kind: "playhead_drag_changed")
            onPlayheadDragChanged(point)
        case .singleFingerPending:
            guard let startPoint = currentSingleTouchStartPoint(),
                  let point = currentSingleTouchPoint() else {
                return
            }
            if forcesPlayheadMovementMode {
                beginPlayheadDragFromSingleFingerPending(at: startPoint, emitCurrentLocation: false)
                lastPlayheadDragLocation = point
                didEmitPlayheadDragChange = true
                logFirstPreviewLatencyIfNeeded(kind: "forced_playhead_drag_changed")
                onPlayheadDragChanged(point)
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
            let magnification = currentPinchMagnification()
            lastPinchMagnification = magnification
            logFirstPreviewLatencyIfNeeded(kind: "pinch_changed")
            onPinchChanged(magnification)
        case .twoFingerSlice:
            twoFingerLatestCentroid = currentTouchCentroid()
            emitTwoFingerSliceVisualOffset()
        case .twoFingerPending:
            twoFingerLatestCentroid = currentTouchCentroid()
            let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
                startCentroid: twoFingerStartCentroid,
                currentCentroid: twoFingerLatestCentroid,
                startDistance: pinchStartDistance,
                currentDistance: currentTouchDistance(),
                allowsSlice: allowsTwoFingerSlice
            )
            switch decision {
            case .pending:
                break
            case .slice:
                beginTwoFingerSliceFromPending()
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
        finishCurrentMode()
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
            finishTouchLatencySequence()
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
            && location.distance(to: lastSingleTapLocation) <= Self.doubleTapMaximumDistance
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
            guard currentSingleFingerTravelDistance() < 6 else { return }
        default:
            return
        }
        lastSingleTapTimestamp = CACurrentMediaTime()
        lastSingleTapLocation = location
    }

    private func finishCurrentMode() {
        switch mode {
        case .pan:
            onPanEnded(lastPanTranslationX, currentSingleTouchPoint() ?? lastPanLocation)
            panTranslationCarryoverX = 0
        case .singleFingerPlayheadDrag:
            if didEmitPlayheadDragChange {
                onPlayheadDragEnded(lastPlayheadDragLocation)
            }
            setPlayheadMovementModeActive(false)
        case .pinch:
            onPinchEnded(lastPinchMagnification)
            setPlayheadMovementModeActive(false)
        case .twoFingerSlice:
            let translation = CGSize(
                width: twoFingerLatestCentroid.x - twoFingerStartCentroid.x,
                height: twoFingerLatestCentroid.y - twoFingerStartCentroid.y
            )
            if SubtitleSegmentSliceGesture.isCommittedPlayheadSlice(
                translation: translation,
                startY: twoFingerStartCentroid.y,
                currentY: twoFingerLatestCentroid.y,
                segmentTopY: twoFingerStartCentroid.y
            ) || SubtitleSegmentSliceGesture.isCommittedPlayheadDeleteSlice(translation: translation) {
                onTwoFingerSliceTriggered()
            }
            resetTwoFingerSliceVisualOffset()
            setPlayheadMovementModeActive(false)
        case .singleFingerPending:
            cancelSingleFingerPlayheadHoldLock()
            setPlayheadMovementModeActive(false)
        case .twoFingerPending, .none:
            resetTwoFingerSliceVisualOffset()
            setPlayheadMovementModeActive(false)
        }
    }

    private func emitTwoFingerSliceVisualOffset() {
        logFirstPreviewLatencyIfNeeded(kind: "two_finger_slice_visual_offset")
        onTwoFingerSliceVisualOffsetChanged(
            TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
                startCentroid: twoFingerStartCentroid,
                currentCentroid: twoFingerLatestCentroid
            )
        )
    }

    private func resetTwoFingerSliceVisualOffset() {
        onTwoFingerSliceVisualOffsetChanged(0)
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

    private func currentPinchMagnification() -> CGFloat {
        max(0.05, currentTouchDistance() / max(1, pinchStartDistance))
    }

    private func currentTouchDistance() -> CGFloat {
        let points = Array(activeTouches.values.prefix(2))
        guard points.count == 2 else { return 1 }
        return hypot(points[0].x - points[1].x, points[0].y - points[1].y)
    }

    private func currentTouchCentroid() -> CGPoint {
        let points = Array(activeTouches.values.prefix(2))
        guard points.count == 2 else { return .zero }
        return CGPoint(x: (points[0].x + points[1].x) / 2, y: (points[0].y + points[1].y) / 2)
    }

    private func currentSingleTouchPoint() -> CGPoint? {
        activeTouches.values.first
    }

    private func currentSingleTouchStartPoint() -> CGPoint? {
        guard let touch = activeTouches.keys.first else { return nil }
        return startTouchPoints[touch]
    }

    private func currentSingleFingerTravelDistance() -> CGFloat {
        guard let start = currentSingleTouchStartPoint(),
              let current = currentSingleTouchPoint() else {
            return 0
        }
        return start.distance(to: current)
    }

    private func refreshTouchPoints(immediate: Bool = false) {
        let points = activeTouches.map { touch, point in
            TimelineTrackpadTouchPoint(id: ObjectIdentifier(touch).hashValue, position: point)
        }
        .sorted { $0.id < $1.id }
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
        onTouchPointsChanged(pendingTouchPoints)
    }

    private func beginTouchLatencySequence() {
        touchLatencySequenceID += 1
        touchSequenceBeganUptime = CACurrentMediaTime()
        didLogFirstModeLockLatency = false
        didLogFirstPreviewLatency = false
    }

    private func finishTouchLatencySequence() {
        touchSequenceBeganUptime = nil
        didLogFirstModeLockLatency = false
        didLogFirstPreviewLatency = false
    }

    private func logTouchInput(
        phase: String,
        touches: Set<UITouch>,
        event: UIEvent?,
        flush: Bool = false
    ) {
        let location = diagnosticTouchLocation()
        let fields = TimelineTrackpadLatencyDiagnostic.fields(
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
            preservesKeyboard: preservesKeyboardOnTouch
        )
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad",
            fields: fields,
            flush: flush
        )
    }

    private func logTouchMode(_ modeName: String, flush: Bool = false) {
        let location = diagnosticTouchLocation()
        let fields = TimelineTrackpadLatencyDiagnostic.fields(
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
            preservesKeyboard: preservesKeyboardOnTouch
        )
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
        logTouchLatency(kind: "first_mode_lock", modeName: modeName)
    }

    private func logFirstPreviewLatencyIfNeeded(kind: String) {
        guard !didLogFirstPreviewLatency else { return }
        didLogFirstPreviewLatency = true
        logTouchLatency(kind: "first_preview_\(kind)", modeName: String(describing: mode))
    }

    private func logTouchLatency(kind: String, modeName: String) {
        let location = diagnosticTouchLocation()
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad_latency",
            fields: TimelineTrackpadLatencyDiagnostic.fields(
                sequenceID: touchLatencySequenceID,
                beganUptime: touchSequenceBeganUptime,
                now: CACurrentMediaTime(),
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
                latencyKind: kind
            ),
            flush: false
        )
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
    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }
}
