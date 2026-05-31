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

struct TimelineTrackpadView: View {
    private static let trackpadFitPinchThreshold = 0.12

    let videoState: VideoPresentationState
    let totalFrames: Int
    let followsPlaybackCentered: Bool
    let viewportWidthOverride: CGFloat?
    var showsBorder = true
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let interactionState: TouchWidgetPopupInteractionState
    let forcePlayheadMovementMode: Bool
    let onTouchShouldDismissEditing: () -> Bool
    let onTrackpadFocusFrameChanged: (Int, Bool) -> Void
    let onTrackpadDoubleTap: () -> Void
    let onPlayheadDragFrame: (Int, Bool) -> Void
    let onPlayheadMovementModeChanged: (Bool) -> Void
    let onUserNavigationStarted: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @State private var touchPoints: [TimelineTrackpadTouchPoint] = []
    @State private var isPlayheadMovementModeActive = false
    @State private var lastNotifiedFocusFrame: Int?
    @State private var focusSettleAnimationToken = UUID()

    var body: some View {
        GeometryReader { proxy in
            let touchSurfaceWidth = max(1, proxy.size.width)
            let viewportWidth = max(1, viewportWidthOverride ?? touchSurfaceWidth)
            let layout = TimelineViewportLayout.make(
                viewportWidth: viewportWidth,
                currentFrame: videoState.currentFrame,
                totalFrames: max(totalFrames, 1),
                zoomState: zoomState,
                viewportState: viewportState,
                followsPlaybackCentered: followsPlaybackCentered
            )

            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(editorInterfaceSettings.palette.touchWidgetBase)
                TimelineTrackpadDotPatternView()
                TimelineTrackpadTouchSurface(
                    touchPoints: $touchPoints,
                    accessibilityLabel: AppUIStrings.timelineTrackpadTitle,
                    accessibilityValue: interactionState.trackpadAccessibilityValue(
                        baseHint: trackpadAccessibilityHint
                    ),
                    onTouchShouldDismissEditing: onTouchShouldDismissEditing,
                    onPanBegan: {
                        beginPan(layout: layout)
                    },
                    onPanChanged: { translationX in
                        updatePan(
                            translationX: translationX,
                            touchSurfaceWidth: touchSurfaceWidth,
                            layout: layout
                        )
                    },
                    onPanEnded: { translationX in
                        finishPan(
                            translationX: translationX,
                            touchSurfaceWidth: touchSurfaceWidth,
                            layout: layout
                        )
                    },
                    onDoubleTap: {
                        onTrackpadDoubleTap()
                    },
                    onPinchBegan: {
                        beginPinch()
                    },
                    onPinchChanged: { magnification in
                        updatePinch(magnification, layout: layout)
                    },
                    onPinchEnded: { magnification in
                        finishPinch(magnification, layout: layout)
                    },
                    onPlayheadDragBegan: {
                        beginPlayheadDrag()
                    },
                    onPlayheadDragChanged: { location in
                        updatePlayheadDrag(
                            at: location,
                            touchSurfaceWidth: touchSurfaceWidth,
                            layout: layout
                        )
                    },
                    onPlayheadDragEnded: { location in
                        finishPlayheadDrag(
                            at: location,
                            touchSurfaceWidth: touchSurfaceWidth,
                            layout: layout
                        )
                    },
                    onPlayheadMovementModeChanged: { isActive in
                        isPlayheadMovementModeActive = isActive
                        onPlayheadMovementModeChanged(isActive)
                    }
                )
                .allowsHitTesting(interactionState.allowsTrackpadGestures)
                touchPointLayer
            }
            .overlay {
                if showsBorder {
                    Rectangle()
                        .stroke(editorInterfaceSettings.palette.touchWidgetBorder, lineWidth: 1)
                }
            }
        }
        .onChange(of: interactionState) { _, nextState in
            if !nextState.allowsTrackpadGestures {
                cancelFocusSettleAnimation()
                touchPoints = []
                isPlayheadMovementModeActive = false
                lastNotifiedFocusFrame = nil
                onPlayheadMovementModeChanged(false)
            }
        }
    }

    private var trackpadAccessibilityHint: String {
        effectivePlayheadMovementMode
            ? AppUIStrings.timelineTrackpadPlayheadLockedHint
            : AppUIStrings.timelineTrackpadHint
    }

    private var effectivePlayheadMovementMode: Bool {
        forcePlayheadMovementMode || isPlayheadMovementModeActive
    }

    private var touchPointLayer: some View {
        ForEach(touchPoints) { point in
            Circle()
                .fill(Color.cyan.opacity(0.22))
                .overlay(Circle().stroke(Color.cyan.opacity(0.9), lineWidth: 1))
                .frame(width: 30, height: 30)
                .position(point.position)
                .allowsHitTesting(false)
        }
    }

    private func beginPan(layout: TimelineViewportLayout) {
        cancelFocusSettleAnimation()
        onUserNavigationStarted()
        viewportState.releasePlaybackFollow()
        lastNotifiedFocusFrame = nil
        guard !zoomState.isFitToView else {
            viewportState.resetToFit()
            return
        }
        // 삭제 금지: the first drag step must continue from the exact timeline
        // offset the user can already see above the touch widget. Re-deriving this
        // from stale viewport state breaks playback-centered starts and causes the
        // playhead to jump on the first move.
        viewportState.beginPan(resolvedContentOffsetX: layout.contentOffsetX)
    }

    private func updatePan(
        translationX: CGFloat,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout
    ) {
        guard !zoomState.isFitToView else {
            viewportState.resetToFit()
            return
        }
        let logicalTranslation = TimelineTrackpadPanDirection.logicalTranslation(
            forTouchTranslation: translationX,
            touchWidth: touchSurfaceWidth,
            viewportWidth: layout.viewportWidth
        )
        let resolvedTranslation = TimelineTrackpadPanDirection.viewportTranslation(
            forTouchTranslation: logicalTranslation,
            isInverted: editorInterfaceSettings.invertsTrackpadDirection
        )
        viewportState.updatePan(
            translationX: resolvedTranslation,
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth,
            playheadContentX: layout.playheadContentX
        )
        notifyTrackpadFocusFrameChanged(
            panTranslationX: resolvedTranslation,
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth
        )
    }

    private func finishPan(
        translationX: CGFloat,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout
    ) {
        guard !zoomState.isFitToView else {
            viewportState.resetToFit()
            return
        }
        let logicalTranslation = TimelineTrackpadPanDirection.logicalTranslation(
            forTouchTranslation: translationX,
            touchWidth: touchSurfaceWidth,
            viewportWidth: layout.viewportWidth
        )
        let resolvedTranslation = TimelineTrackpadPanDirection.viewportTranslation(
            forTouchTranslation: logicalTranslation,
            isInverted: editorInterfaceSettings.invertsTrackpadDirection
        )
        let settleStartFrame = lastNotifiedFocusFrame ?? videoState.currentFrame
        let finalFocusFrame = TimelineTrackpadCompletionPolicy.finalFocusFrame(
            lastNotifiedFocusFrame: lastNotifiedFocusFrame,
            viewportState: viewportState,
            panTranslationX: resolvedTranslation,
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth,
            totalFrames: totalFrames
        )
        viewportState.endPan(
            translationX: resolvedTranslation,
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth,
            playheadContentX: layout.playheadContentX
        )
        // 삭제 금지: 터치 위젯 pan completion must keep the same focus frame that
        // the user was already seeing during drag, otherwise lifting the finger at
        // an edge re-snaps the playhead and no longer matches global canvas drag UX.
        lastNotifiedFocusFrame = finalFocusFrame
        settleTrackpadFocusFrame(from: settleStartFrame, to: finalFocusFrame)
    }

    private func beginPinch() {
        cancelFocusSettleAnimation()
        onUserNavigationStarted()
        viewportState.releasePlaybackFollow()
        zoomState.beginPinch()
    }

    private func updatePinch(_ magnification: CGFloat, layout: TimelineViewportLayout) {
        zoomState.updateDetailedPinch(magnification: magnification)
        alignViewportToPlayhead(layout: layout)
    }

    private func finishPinch(_ magnification: CGFloat, layout: TimelineViewportLayout) {
        zoomState.endDetailedPinch(
            magnification: magnification,
            fitThreshold: Self.trackpadFitPinchThreshold
        )
        alignViewportToPlayhead(layout: layout)
    }

    private func beginPlayheadDrag() {
        cancelFocusSettleAnimation()
        onUserNavigationStarted()
        viewportState.releasePlaybackFollow()
    }

    private func updatePlayheadDrag(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout
    ) {
        scrubPlayhead(
            at: location,
            touchSurfaceWidth: touchSurfaceWidth,
            finished: false,
            layout: layout
        )
    }

    private func finishPlayheadDrag(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout
    ) {
        scrubPlayhead(
            at: location,
            touchSurfaceWidth: touchSurfaceWidth,
            finished: true,
            layout: layout
        )
    }

    private func scrubPlayhead(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat,
        finished: Bool,
        layout: TimelineViewportLayout
    ) {
        let resolvedTotalFrames = max(totalFrames, 1)
        let targetX = TimelineTrackpadPanDirection.viewportX(
            forTouchX: location.x,
            touchWidth: touchSurfaceWidth,
            viewportWidth: layout.viewportWidth,
            isInverted: editorInterfaceSettings.invertsTrackpadDirection
        )
        let targetFrame = layout.frame(atViewportX: targetX, totalFrames: resolvedTotalFrames)
        // CORE UX FEATURE: when the playhead turns purple, subtitle segments must stay fixed
        // and only the playhead may move inside the visible viewport. 삭제 금지 - centering the
        // viewport here makes the whole subtitle track slide during playhead drag.
        onPlayheadDragFrame(targetFrame, finished)
    }

    private func alignViewportToPlayhead(layout: TimelineViewportLayout) {
        guard !zoomState.isFitToView else {
            viewportState.resetToFit()
            return
        }
        viewportState.centerOnScaledContentX(
            viewportWidth: layout.viewportWidth,
            oldContentWidth: layout.contentWidth,
            newContentWidth: zoomState.contentWidth(fitting: layout.viewportWidth),
            contentX: layout.playheadContentX,
            contentScreenX: layout.playheadScreenX
        )
    }

    private func notifyTrackpadFocusFrameChanged(
        panTranslationX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) {
        let resolvedTotalFrames = max(totalFrames, 1)
        let targetFrame = viewportState.trackpadFocusFrame(
            panTranslationX: panTranslationX,
            viewportWidth: max(1, viewportWidth),
            contentWidth: contentWidth,
            totalFrames: resolvedTotalFrames
        )
        guard lastNotifiedFocusFrame != targetFrame else { return }
        lastNotifiedFocusFrame = targetFrame
        onTrackpadFocusFrameChanged(targetFrame, false)
    }

    private func settleTrackpadFocusFrame(from startFrame: Int, to targetFrame: Int) {
        let frames = TimelineTrackpadCompletionPolicy.focusSettleFrames(
            from: startFrame,
            to: targetFrame,
            totalFrames: totalFrames
        )
        guard frames.count > 1 else {
            cancelFocusSettleAnimation()
            onTrackpadFocusFrameChanged(targetFrame, true)
            return
        }

        let token = UUID()
        focusSettleAnimationToken = token
        let stepDuration = TimelineTrackpadCompletionPolicy.focusSettleDuration / Double(frames.count)
        for (index, frame) in frames.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + stepDuration * Double(index + 1)) {
                guard focusSettleAnimationToken == token else { return }
                let isFinalFrame = index == frames.count - 1
                onTrackpadFocusFrameChanged(frame, isFinalFrame)
            }
        }
    }

    private func cancelFocusSettleAnimation() {
        focusSettleAnimationToken = UUID()
    }

}

private struct TimelineTrackpadDotPatternView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        GeometryReader { proxy in
            let excludedRects = TimelineTrackpadDotPattern.defaultExcludedRects(for: proxy.size)

            Canvas(rendersAsynchronously: true) { context, size in
                let dotColor = editorInterfaceSettings.palette.trackpadDot
                let dotPath = TimelineTrackpadDotPattern.dotPath(
                    in: size,
                    excludedRects: excludedRects
                )
                context.fill(Path(dotPath), with: .color(dotColor))
            }
            .allowsHitTesting(false)
        }
    }
}

private struct TimelineTrackpadTouchSurface: UIViewRepresentable {
    @Binding var touchPoints: [TimelineTrackpadTouchPoint]
    let accessibilityLabel: String
    let accessibilityValue: String
    let onTouchShouldDismissEditing: () -> Bool
    let onPanBegan: () -> Void
    let onPanChanged: (CGFloat) -> Void
    let onPanEnded: (CGFloat) -> Void
    let onDoubleTap: () -> Void
    let onPinchBegan: () -> Void
    let onPinchChanged: (CGFloat) -> Void
    let onPinchEnded: (CGFloat) -> Void
    let onPlayheadDragBegan: () -> Void
    let onPlayheadDragChanged: (CGPoint) -> Void
    let onPlayheadDragEnded: (CGPoint) -> Void
    let onPlayheadMovementModeChanged: (Bool) -> Void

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
        view.onTouchShouldDismissEditing = onTouchShouldDismissEditing
        view.onPanBegan = onPanBegan
        view.onPanChanged = onPanChanged
        view.onPanEnded = onPanEnded
        view.onDoubleTap = onDoubleTap
        view.onPinchBegan = onPinchBegan
        view.onPinchChanged = onPinchChanged
        view.onPinchEnded = onPinchEnded
        view.onPlayheadDragBegan = onPlayheadDragBegan
        view.onPlayheadDragChanged = onPlayheadDragChanged
        view.onPlayheadDragEnded = onPlayheadDragEnded
        view.onPlayheadMovementModeChanged = onPlayheadMovementModeChanged
    }

    private func updateAccessibility(on view: TimelineTrackpadUIView) {
        view.isAccessibilityElement = true
        view.accessibilityLabel = accessibilityLabel
        view.accessibilityValue = accessibilityValue
        view.accessibilityIdentifier = "trackpad.timeline"
    }
}

private final class TimelineTrackpadUIView: UIView {
    private static let doubleTapInterval: CFTimeInterval = 0.35
    private static let doubleTapMaximumDistance: CGFloat = 24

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
        case singleFingerPlayheadDrag
        case pinch
    }

    var onTouchPointsChanged: ([TimelineTrackpadTouchPoint]) -> Void = { _ in }
    var onTouchShouldDismissEditing: () -> Bool = { false }
    var onPanBegan: () -> Void = {}
    var onPanChanged: (CGFloat) -> Void = { _ in }
    var onPanEnded: (CGFloat) -> Void = { _ in }
    var onDoubleTap: () -> Void = {}
    var onPinchBegan: () -> Void = {}
    var onPinchChanged: (CGFloat) -> Void = { _ in }
    var onPinchEnded: (CGFloat) -> Void = { _ in }
    var onPlayheadDragBegan: () -> Void = {}
    var onPlayheadDragChanged: (CGPoint) -> Void = { _ in }
    var onPlayheadDragEnded: (CGPoint) -> Void = { _ in }
    var onPlayheadMovementModeChanged: (Bool) -> Void = { _ in }

    private var activeTouches: [UITouch: CGPoint] = [:]
    private var startTouchPoints: [UITouch: CGPoint] = [:]
    private var mode: InteractionMode = .none
    private var lastPanTranslationX: CGFloat = 0
    private var panTranslationCarryoverX: CGFloat = 0
    private var pinchStartDistance: CGFloat = 1
    private var lastPinchMagnification: CGFloat = 1
    private var twoFingerStartCentroid: CGPoint = .zero
    private var singleFingerStartTimestamp: CFTimeInterval = 0
    private var singleFingerPlayheadHoldWorkItem: DispatchWorkItem?
    private var lastPlayheadDragLocation: CGPoint = .zero
    private var didEmitPlayheadDragChange = false
    private var isPlayheadMovementModeActive = false
    private var lastSingleTapTimestamp: CFTimeInterval = 0
    private var lastSingleTapLocation: CGPoint = .zero
    private var lastMultiTouchInteractionTimestamp: CFTimeInterval?
    private var suppressedTouchSequence: SuppressedTouchSequence = .none

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureView()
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
        refreshTouchPoints()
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
        finishEndedTouches(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishEndedTouches(touches)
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
        panTranslationCarryoverX = 0
        lastPlayheadDragLocation = currentSingleTouchPoint() ?? .zero
        didEmitPlayheadDragChange = false
    }

    private func ensurePanMode() {
        guard mode != .pan else { return }
        finishCurrentMode()
        cancelSingleFingerPlayheadHoldLock()
        mode = .pan
        resetStartPoints()
        lastPanTranslationX = 0
        panTranslationCarryoverX = 0
        onPanBegan()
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
        lastPinchMagnification = 1
        didEmitPlayheadDragChange = false
    }

    private func beginPinchFromPending() {
        guard mode == .twoFingerPending else {
            ensurePinchMode()
            return
        }
        mode = .pinch
        EditorMultiFingerUndoRedoGestureSuppression.suppressUndoForCurrentPinchSession()
        lastPinchMagnification = currentPinchMagnification()
        onPinchBegan()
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
        onPanBegan()
        onPanChanged(lastPanTranslationX)
    }

    private func beginPlayheadDragFromSingleFingerPending(at point: CGPoint, emitCurrentLocation: Bool) {
        guard mode == .singleFingerPending else { return }
        cancelSingleFingerPlayheadHoldLock()
        mode = .singleFingerPlayheadDrag
        lastPlayheadDragLocation = point
        didEmitPlayheadDragChange = false
        setPlayheadMovementModeActive(true)
        onPlayheadDragBegan()
        if emitCurrentLocation {
            didEmitPlayheadDragChange = true
            onPlayheadDragChanged(point)
        }
    }

    private func handleSingleFingerMove() {
        switch mode {
        case .pan:
            let translation = resolvedPanTranslationX()
            lastPanTranslationX = translation
            onPanChanged(translation)
        case .singleFingerPlayheadDrag:
            guard let point = currentSingleTouchPoint() else { return }
            lastPlayheadDragLocation = point
            didEmitPlayheadDragChange = true
            onPlayheadDragChanged(point)
        case .singleFingerPending:
            guard let startPoint = currentSingleTouchStartPoint(),
                  let point = currentSingleTouchPoint() else {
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
        case .twoFingerPending, .pinch, .none:
            ensureSingleFingerPendingMode()
            handleSingleFingerMove()
        }
    }

    private func handleTwoFingerMove() {
        switch mode {
        case .pinch:
            let magnification = currentPinchMagnification()
            lastPinchMagnification = magnification
            onPinchChanged(magnification)
        case .twoFingerPending:
            let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
                startCentroid: twoFingerStartCentroid,
                currentCentroid: currentTouchCentroid(),
                startDistance: pinchStartDistance,
                currentDistance: currentTouchDistance()
            )
            switch decision {
            case .pending:
                break
            case .pinch:
                beginPinchFromPending()
            }
        case .singleFingerPending, .singleFingerPlayheadDrag, .pan, .none:
            ensureTwoFingerPendingMode()
            handleTwoFingerMove()
        }
    }

    private func finishEndedTouches(_ touches: Set<UITouch>) {
        let now = CACurrentMediaTime()
        markMultiTouchInteractionTimestampIfNeeded(now: now)
        if handleSystemDoubleTap(touches, currentTime: now) {
            return
        }
        if suppressedTouchSequence != .none {
            finishSuppressedTap(touches)
            return
        }
        updateSingleTapCandidateIfNeeded()
        finishCurrentMode()
        for touch in touches {
            activeTouches.removeValue(forKey: touch)
            startTouchPoints.removeValue(forKey: touch)
        }
        refreshTouchPoints()
        if activeTouches.isEmpty {
            mode = .none
            lastPanTranslationX = 0
            lastPinchMagnification = 1
            setPlayheadMovementModeActive(false)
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
            onDoubleTap()
        }
        return isDoubleTap
    }

    private func finishSuppressedTap(_ touches: Set<UITouch>) {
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
        onDoubleTap()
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
            onPanEnded(lastPanTranslationX)
            panTranslationCarryoverX = 0
        case .singleFingerPlayheadDrag:
            if didEmitPlayheadDragChange {
                onPlayheadDragEnded(lastPlayheadDragLocation)
            }
            setPlayheadMovementModeActive(false)
        case .pinch:
            onPinchEnded(lastPinchMagnification)
            setPlayheadMovementModeActive(false)
        case .singleFingerPending:
            cancelSingleFingerPlayheadHoldLock()
            setPlayheadMovementModeActive(false)
        case .twoFingerPending, .none:
            setPlayheadMovementModeActive(false)
            break
        }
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

    private func refreshTouchPoints() {
        let points = activeTouches.map { touch, point in
            TimelineTrackpadTouchPoint(id: ObjectIdentifier(touch).hashValue, position: point)
        }
        .sorted { $0.id < $1.id }
        onTouchPointsChanged(points)
    }
}

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }
}
