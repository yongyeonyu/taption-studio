import SwiftUI

struct TimelineViewportGestureModifier: ViewModifier {
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let viewportWidth: CGFloat
    let contentWidth: CGFloat
    let playheadContentX: CGFloat
    let allowsPan: Bool
    let allowsPinch: Bool
    let onUserNavigationStarted: () -> Void

    @State private var isPinching = false
    @State private var hasActivePan = false
    // Mirrors the live pinch via `.updating`; SwiftUI resets @GestureState
    // automatically when the system CANCELS the gesture (a case
    // `.onEnded` never sees), so watching it flip false while `isPinching`
    // is still true is the cancellation signal that settles
    // `TimelineZoomState.isPinchInteractionActive`.
    @GestureState private var isPinchGestureActive = false
    @GestureState private var isPanGestureActive = false

    @ViewBuilder
    func body(content: Content) -> some View {
        let base = content
            .contentShape(Rectangle())
            .accessibilityValue("Timeline zoom \(Int((zoomState.scale * 100).rounded())) percent")
        if allowsPan, allowsPinch {
            base.simultaneousGesture(pinchGesture)
                .gesture(panGesture)
                .onChange(of: isPinchGestureActive) { _, active in
                    settlePinchIfCancelled(isGestureActive: active)
                }
                .onChange(of: isPanGestureActive) { _, active in
                    settlePanIfCancelled(isGestureActive: active)
                }
        } else if allowsPan {
            base.gesture(panGesture)
                .onChange(of: isPanGestureActive) { _, active in
                    settlePanIfCancelled(isGestureActive: active)
                }
        } else if allowsPinch {
            base.simultaneousGesture(pinchGesture)
                .onChange(of: isPinchGestureActive) { _, active in
                    settlePinchIfCancelled(isGestureActive: active)
                }
        } else {
            base
        }
    }

    /// System cancellation path: `.onEnded` never ran, so a stuck
    /// `isPinchInteractionActive` would freeze the static-surface
    /// movement fast path forever.
    private func settlePinchIfCancelled(isGestureActive: Bool) {
        guard !isGestureActive, isPinching else { return }
        zoomState.cancelPinch()
        isPinching = false
    }

    private func settlePanIfCancelled(isGestureActive: Bool) {
        guard !isGestureActive, hasActivePan else { return }
        viewportState.cancelPan()
        hasActivePan = false
    }

    private var pinchGesture: some Gesture {
        MagnificationGesture(minimumScaleDelta: 0.01)
            .updating($isPinchGestureActive) { _, state, _ in
                state = true
            }
            .onChanged { magnification in
                if !isPinching {
                    zoomState.beginPinch()
                    viewportState.releasePlaybackFollow()
                    isPinching = true
                    onUserNavigationStarted()
                }
                zoomState.updateDetailedPinch(magnification: magnification)
                alignViewportToPlayhead(
                    oldContentWidth: contentWidth,
                    playheadContentX: playheadContentX
                )
            }
            .onEnded { magnification in
                zoomState.endDetailedPinch(magnification: magnification)
                alignViewportToPlayhead(
                    oldContentWidth: contentWidth,
                    playheadContentX: playheadContentX
                )
                isPinching = false
            }
    }

    private func alignViewportToPlayhead(oldContentWidth: CGFloat, playheadContentX: CGFloat) {
        guard !zoomState.isFitToView else {
            viewportState.resetToFit()
            return
        }
        viewportState.centerOnScaledContentX(
            viewportWidth: viewportWidth,
            oldContentWidth: oldContentWidth,
            newContentWidth: zoomState.contentWidth(fitting: viewportWidth),
            contentX: playheadContentX
        )
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .local)
            .updating($isPanGestureActive) { _, state, _ in
                state = true
            }
            .onChanged { value in
                guard abs(value.translation.width) >= abs(value.translation.height) else {
                    return
                }
                let trace = TimelineDragPerformanceTrace.begin("swiftui_viewport_pan_changed")
                if !hasActivePan {
                    onUserNavigationStarted()
                    viewportState.releasePlaybackFollow()
                    guard !zoomState.isFitToView else {
                        viewportState.resetToFit()
                        hasActivePan = true
                        TimelineDragPerformanceTrace.end(trace)
                        return
                    }
                    let resolvedOffset = TimelineViewportState.resolvedContentOffset(
                        viewportWidth: viewportWidth,
                        contentWidth: contentWidth,
                        requestedContentOffsetX: viewportState.contentOffsetX,
                        playheadContentX: playheadContentX,
                        keepsPlayheadVisible: true
                    )
                    viewportState.beginPan(resolvedContentOffsetX: resolvedOffset)
                    hasActivePan = true
                }
                guard !zoomState.isFitToView else {
                    viewportState.resetToFit()
                    TimelineDragPerformanceTrace.end(trace)
                    return
                }
                viewportState.updatePan(
                    translationX: value.translation.width,
                    viewportWidth: viewportWidth,
                    contentWidth: contentWidth,
                    playheadContentX: playheadContentX
                )
                TimelineDragPerformanceTrace.end(
                    trace,
                    fields: [
                        "translation_x": .double(Double(value.translation.width)),
                        "content_offset_x": .double(Double(viewportState.contentOffsetX))
                    ]
                )
            }
            .onEnded { value in
                guard hasActivePan else {
                    return
                }
                let trace = TimelineDragPerformanceTrace.begin("swiftui_viewport_pan_ended")
                viewportState.endPan(
                    translationX: value.translation.width,
                    viewportWidth: viewportWidth,
                    contentWidth: contentWidth,
                    playheadContentX: playheadContentX
                )
                hasActivePan = false
                TimelineDragPerformanceTrace.end(trace)
            }
    }
}

extension View {
    func timelineViewportGestures(
        zoomState: Binding<TimelineZoomState>,
        viewportState: Binding<TimelineViewportState>,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        playheadContentX: CGFloat,
        allowsPan: Bool = true,
        allowsPinch: Bool = true,
        onUserNavigationStarted: @escaping () -> Void
    ) -> some View {
        modifier(
            TimelineViewportGestureModifier(
                zoomState: zoomState,
                viewportState: viewportState,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                playheadContentX: playheadContentX,
                allowsPan: allowsPan,
                allowsPinch: allowsPinch,
                onUserNavigationStarted: onUserNavigationStarted
            )
        )
    }
}
