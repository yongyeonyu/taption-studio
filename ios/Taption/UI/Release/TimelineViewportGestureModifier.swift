import SwiftUI
import UIKit

nonisolated enum TimelineViewportNavigationRecognizerPolicy {
    static let minimumPanTouches = 1
    // Two direct touches belong exclusively to pinch. Allowing the viewport
    // pan recognizer to keep both touches makes an inward pinch publish a
    // simultaneous scrub and can rematerialize the just-committed zoom from a
    // stale pre-pinch layout.
    static let maximumPanTouches = 1
    static func allowsHorizontalPan(velocity: CGPoint) -> Bool {
        abs(velocity.x) >= abs(velocity.y)
    }
}

nonisolated enum TimelineViewportDirectTouchOwnershipPolicy {
    static func becomesMultitouch(
        trackedTouchCount: Int,
        incomingTouchCount: Int
    ) -> Bool {
        max(0, trackedTouchCount) + max(0, incomingTouchCount) > 1
    }
}

struct TimelineViewportGestureModifier: ViewModifier {
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let viewportWidth: CGFloat
    let contentWidth: CGFloat
    let playheadContentX: CGFloat
    let totalFrames: Int
    let allowsPan: Bool
    let allowsPinch: Bool
    let isPlaying: Bool
    let surfaceRole: String
    let onUserNavigationStarted: () -> Void
    /// Fixed-center pan: the pan gesture is timeline navigation. Every input
    /// frame maps the accumulated translation to one exact project frame and
    /// the timeline translates beneath the center playhead; release commits the
    /// final frame once (`isFinal == true`).
    let onPanFrameNavigation: ((Int, Bool) -> Void)?
    let onPanActivityChanged: ((Bool) -> Void)?

    @State private var isPinching = false
    @State private var hasActivePan = false
    @State private var panAnchorFrame: Int?

    private var usesFixedCenterNavigation: Bool {
        onPanFrameNavigation != nil
            && FixedCenterPlayheadScrollPolicy.usesFixedCenter(
                contentWidth: contentWidth,
                viewportWidth: viewportWidth
            )
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .accessibilityValue(
                "Timeline zoom \(Int((zoomState.scale * 100).rounded())) percent "
                    + "offset \(Int(viewportState.contentOffsetX.rounded()))"
            )
            .background {
                TimelineViewportMultitouchLayer(
                    allowsPan: allowsPan,
                    allowsPinch: allowsPinch,
                    onPinch: handleUIKitPinch,
                    onPan: handleUIKitPan
                )
                .allowsHitTesting(false)
            }
    }

    /// System cancellation path: `.onEnded` never ran, so a stuck
    /// `isPinchInteractionActive` would freeze the static-surface
    /// movement fast path forever.
    private func cancelPinch() {
        guard isPinching else { return }
        PerformanceInteractionIntervalRecorder.shared.cancel(
            .pinch,
            source: surfaceRole
        )
        TimelinePinchSurfaceCoordinator.shared.cancel(sourceRole: surfaceRole)
        zoomState.cancelPinch()
        isPinching = false
    }

    private func cancelPan() {
        guard hasActivePan else { return }
        PerformanceInteractionIntervalRecorder.shared.cancel(
            .navigation,
            source: surfaceRole
        )
        if panAnchorFrame != nil {
            panAnchorFrame = nil
            onPanActivityChanged?(false)
        } else {
            viewportState.cancelPan()
        }
        hasActivePan = false
    }

    private func panTargetFrame(translationX: CGFloat, anchorFrame: Int) -> Int {
        let frameDelta = FixedCenterPlayheadScrollPolicy.scrubFrameDelta(
            dragPointsX: translationX,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        return FrameClockSync.clampedFrame(
            anchorFrame + frameDelta,
            totalFrames: max(1, totalFrames)
        )
    }

    private func panAnchorFrameForGestureStart() -> Int {
        let resolvedContentWidth = max(1, contentWidth)
        let frame = Int((playheadContentX / resolvedContentWidth * CGFloat(max(1, totalFrames))).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: max(1, totalFrames))
    }

    private func handleUIKitPinch(_ phase: UIGestureRecognizer.State, _ scale: CGFloat) {
        switch phase {
        case .began:
            PerformanceInteractionIntervalRecorder.shared.begin(
                .pinch,
                source: surfaceRole
            )
            let baseScale = zoomState.scale
            zoomState.beginPinch()
            viewportState.releasePlaybackFollow()
            isPinching = true
            // IMPORTANT!! Pinch is a visual navigation transform, not a seek.
            // Playback must keep advancing the shared project frame while the
            // ruler/waveform/clip/subtitle hosts zoom around the fixed center.
            if !isPlaying {
                onUserNavigationStarted()
            }
            TimelinePinchSurfaceCoordinator.shared.begin(
                sourceRole: surfaceRole,
                isPlaying: isPlaying,
                projectFrame: panAnchorFrameForGestureStart(),
                baseScale: baseScale
            )
        case .changed:
            if !isPinching { handleUIKitPinch(.began, 1) }
            let previewScale = zoomState.detailedPinchPreviewScale(
                magnification: scale
            )
            TimelinePinchSurfaceCoordinator.shared.update(
                sourceRole: surfaceRole,
                scaleX: pinchScaleX(for: previewScale),
                projectFrame: panAnchorFrameForGestureStart()
            )
        case .ended:
            guard isPinching else { return }
            defer {
                PerformanceInteractionIntervalRecorder.shared.end(
                    .pinch,
                    source: surfaceRole
                )
            }
            let targetScale = zoomState.detailedPinchEndScale(
                magnification: scale
            )
            TimelinePinchSurfaceCoordinator.shared.finish(
                sourceRole: surfaceRole,
                scaleX: pinchScaleX(for: targetScale),
                projectFrame: panAnchorFrameForGestureStart(),
                targetScale: targetScale
            )
            zoomState.endDetailedPinch(magnification: scale)
            alignViewportToPlayhead(oldContentWidth: contentWidth, playheadContentX: playheadContentX)
            isPinching = false
        case .cancelled, .failed:
            cancelPinch()
        default: break
        }
    }

    private func pinchScaleX(for targetScale: Double) -> CGFloat {
        let targetContentWidth = TimelineZoomState.contentWidth(
            forScale: targetScale,
            fitting: viewportWidth
        )
        let committedBaseContentWidth = TimelineZoomState.contentWidth(
            forScale: zoomState.scale,
            fitting: viewportWidth
        )
        // IMPORTANT!! Back-to-back gestures can arrive before the preceding
        // SwiftUI layout exposes its new `contentWidth`. The committed zoom
        // scalar is the stable base for composing the new retained transform.
        return targetContentWidth / max(1, committedBaseContentWidth)
    }

    private func handleUIKitPan(_ phase: UIGestureRecognizer.State, _ translation: CGPoint) {
        switch phase {
        case .began:
            PerformanceInteractionIntervalRecorder.shared.begin(
                .navigation,
                source: surfaceRole
            )
            onUserNavigationStarted(); viewportState.releasePlaybackFollow()
            if usesFixedCenterNavigation {
                panAnchorFrame = panAnchorFrameForGestureStart()
                onPanActivityChanged?(true)
            } else {
                let resolved = TimelineViewportState.resolvedContentOffset(
                    viewportWidth: viewportWidth, contentWidth: contentWidth,
                    requestedContentOffsetX: viewportState.contentOffsetX,
                    playheadContentX: playheadContentX, keepsPlayheadVisible: true
                )
                viewportState.beginPan(resolvedContentOffsetX: resolved)
            }
            hasActivePan = true
        case .changed:
            guard abs(translation.x) >= abs(translation.y) else { return }
            if !hasActivePan { handleUIKitPan(.began, .zero) }
            if let panAnchorFrame {
                onPanFrameNavigation?(
                    panTargetFrame(translationX: translation.x, anchorFrame: panAnchorFrame),
                    false
                )
            } else {
                viewportState.updatePan(
                    translationX: translation.x, viewportWidth: viewportWidth,
                    contentWidth: contentWidth, playheadContentX: playheadContentX
                )
            }
        case .ended:
            guard hasActivePan else { return }
            defer {
                PerformanceInteractionIntervalRecorder.shared.end(
                    .navigation,
                    source: surfaceRole
                )
            }
            if let panAnchorFrame {
                onPanFrameNavigation?(
                    panTargetFrame(translationX: translation.x, anchorFrame: panAnchorFrame),
                    true
                )
                self.panAnchorFrame = nil
                onPanActivityChanged?(false)
            } else {
                viewportState.endPan(
                    translationX: translation.x, viewportWidth: viewportWidth,
                    contentWidth: contentWidth, playheadContentX: playheadContentX
                )
            }
            hasActivePan = false
        case .cancelled, .failed:
            cancelPan()
        default: break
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

}

/// Window-level owner filtered to this viewport. Because it is installed above
/// every SwiftUI/UIKit child, ruler, clip and subtitle hit-testing cannot swallow
/// navigation. It never cancels child touches and recognizes alongside them.
struct TimelineViewportMultitouchLayer: UIViewRepresentable {
    let allowsPan: Bool
    let allowsPinch: Bool
    let onPinch: (UIGestureRecognizer.State, CGFloat) -> Void
    let onPan: (UIGestureRecognizer.State, CGPoint) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> HostView {
        let view = HostView(); view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator; return view
    }
    func updateUIView(_ view: HostView, context: Context) {
        context.coordinator.update(host: view, layer: self)
        context.coordinator.install(on: view.window)
    }
    static func dismantleUIView(_ view: HostView, coordinator: Coordinator) {
        coordinator.uninstall(); view.coordinator = nil
    }

    final class HostView: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() { super.didMoveToWindow(); coordinator?.install(on: window) }
    }
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var host: HostView?; weak var window: UIWindow?
        var pinch: UIPinchGestureRecognizer?; var pan: UIPanGestureRecognizer?
        var allowsPan = false; var allowsPinch = false
        var onPinch: (UIGestureRecognizer.State, CGFloat) -> Void = { _, _ in }
        var onPan: (UIGestureRecognizer.State, CGPoint) -> Void = { _, _ in }
        private var isPinchInFlight = false

        func update(host: HostView, layer: TimelineViewportMultitouchLayer) {
            self.host = host; allowsPan = layer.allowsPan; allowsPinch = layer.allowsPinch
            onPinch = layer.onPinch; onPan = layer.onPan
            pinch?.isEnabled = allowsPinch; pan?.isEnabled = allowsPan
        }
        func install(on window: UIWindow?) {
            guard self.window !== window else { return }; uninstall(); guard let window else { return }
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(didPinch(_:)))
            pinch.cancelsTouchesInView = false; pinch.delegate = self; pinch.isEnabled = allowsPinch
            let pan = UIPanGestureRecognizer(target: self, action: #selector(didPan(_:)))
            pan.minimumNumberOfTouches = TimelineViewportNavigationRecognizerPolicy.minimumPanTouches
            pan.maximumNumberOfTouches = TimelineViewportNavigationRecognizerPolicy.maximumPanTouches
            pan.cancelsTouchesInView = false; pan.delegate = self; pan.isEnabled = allowsPan
            window.addGestureRecognizer(pinch); window.addGestureRecognizer(pan)
            self.window = window; self.pinch = pinch; self.pan = pan
        }
        func uninstall() {
            // A removed recognizer is not relied on to report its own cancel.
            if isPinchInFlight { forwardPinch(.cancelled, scale: 1) }
            if let pinch { window?.removeGestureRecognizer(pinch) }
            if let pan { window?.removeGestureRecognizer(pan) }
            pinch = nil; pan = nil; window = nil
        }
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let host, host.bounds.contains(recognizer.location(in: host)) else { return false }
            if let window,
               VideoSurfaceControlExclusionRegistry.contains(recognizer.location(in: window), in: window, owner: host) {
                return false
            }
            if let pan = recognizer as? UIPanGestureRecognizer {
                return TimelineViewportNavigationRecognizerPolicy.allowsHorizontalPan(
                    velocity: pan.velocity(in: window)
                )
            }
            return true
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
        @objc func didPinch(_ recognizer: UIPinchGestureRecognizer) {
            forwardPinch(recognizer.state, scale: recognizer.scale)
        }
        func forwardPinch(_ state: UIGestureRecognizer.State, scale: CGFloat) {
            isPinchInFlight = state == .began || state == .changed
            onPinch(state, scale)
        }
        @objc func didPan(_ recognizer: UIPanGestureRecognizer) { onPan(recognizer.state, recognizer.translation(in: window)) }
    }
}

extension View {
    func timelineViewportGestures(
        zoomState: Binding<TimelineZoomState>,
        viewportState: Binding<TimelineViewportState>,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        playheadContentX: CGFloat,
        totalFrames: Int = 0,
        allowsPan: Bool = true,
        allowsPinch: Bool = true,
        isPlaying: Bool = false,
        surfaceRole: String = "timeline_viewport",
        onUserNavigationStarted: @escaping () -> Void,
        onPanFrameNavigation: ((Int, Bool) -> Void)? = nil,
        onPanActivityChanged: ((Bool) -> Void)? = nil
    ) -> some View {
        modifier(
            TimelineViewportGestureModifier(
                zoomState: zoomState,
                viewportState: viewportState,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                playheadContentX: playheadContentX,
                totalFrames: totalFrames,
                allowsPan: allowsPan,
                allowsPinch: allowsPinch,
                isPlaying: isPlaying,
                surfaceRole: surfaceRole,
                onUserNavigationStarted: onUserNavigationStarted,
                onPanFrameNavigation: onPanFrameNavigation,
                onPanActivityChanged: onPanActivityChanged
            )
        )
    }
}
