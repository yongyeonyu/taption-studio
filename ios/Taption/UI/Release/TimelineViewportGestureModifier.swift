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
    @GestureState private var isPinchGestureActive = false
    @GestureState private var isPanGestureActive = false

    @ViewBuilder
    func body(content: Content) -> some View {
        let base = content
            .contentShape(Rectangle())
            .accessibilityValue("Timeline zoom \(Int((zoomState.scale * 100).rounded())) percent")
            .onChange(of: isPinchGestureActive) { _, isActive in
                if !isActive {
                    schedulePinchCancelRecovery()
                }
            }
            .onChange(of: isPanGestureActive) { _, isActive in
                if !isActive {
                    schedulePanCancelRecovery()
                }
            }
            .onDisappear {
                cancelPinchIfNeeded()
                cancelPanIfNeeded()
            }
        if allowsPan, allowsPinch {
            base.simultaneousGesture(pinchGesture)
                .gesture(panGesture)
        } else if allowsPan {
            base.gesture(panGesture)
        } else if allowsPinch {
            base.simultaneousGesture(pinchGesture)
        } else {
            base
        }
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
                if !hasActivePan {
                    onUserNavigationStarted()
                    viewportState.releasePlaybackFollow()
                    guard !zoomState.isFitToView else {
                        viewportState.resetToFit()
                        hasActivePan = true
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
                    return
                }
                viewportState.updatePan(
                    translationX: value.translation.width,
                    viewportWidth: viewportWidth,
                    contentWidth: contentWidth,
                    playheadContentX: playheadContentX
                )
            }
            .onEnded { value in
                guard hasActivePan else {
                    return
                }
                viewportState.endPan(
                    translationX: value.translation.width,
                    viewportWidth: viewportWidth,
                    contentWidth: contentWidth,
                    playheadContentX: playheadContentX
                )
                hasActivePan = false
            }
    }

    private func schedulePinchCancelRecovery() {
        DispatchQueue.main.async {
            cancelPinchIfNeeded()
        }
    }

    private func schedulePanCancelRecovery() {
        DispatchQueue.main.async {
            cancelPanIfNeeded()
        }
    }

    private func cancelPinchIfNeeded() {
        guard isPinching else { return }
        zoomState.cancelPinch()
        isPinching = false
    }

    private func cancelPanIfNeeded() {
        guard hasActivePan else { return }
        viewportState.cancelPan()
        hasActivePan = false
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
