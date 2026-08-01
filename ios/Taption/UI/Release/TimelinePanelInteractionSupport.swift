import AVFoundation
import Combine
import SwiftUI
import QuartzCore
import UIKit

struct SubtitleSegmentsPanelLayoutMetrics: Equatable {
    static let trackpadToolTopInset: CGFloat = 5

    let trackHeight: CGFloat
    let trackToGlobalCanvasSpacing: CGFloat
    let globalCanvasHeight: CGFloat
    let trackpadHeight: CGFloat
    let playbackTransportLaneHeight: CGFloat

    var touchWidgetHeight: CGFloat {
        max(0, trackpadHeight - playbackTransportLaneHeight)
    }

    var keyboardLiftVisibleHeight: CGFloat {
        trackHeight + trackToGlobalCanvasSpacing + globalCanvasHeight
    }

    var landscapeEditingControlColumnHeight: CGFloat {
        trackHeight + trackToGlobalCanvasSpacing + globalCanvasHeight + trackpadHeight
    }

    var landscapeKeyboardLiftVisibleHeight: CGFloat {
        landscapeEditingControlColumnHeight
    }

    static func resolve(
        for height: CGFloat,
        trackHeightOverride: CGFloat? = nil,
        isPlaybackWidgetAtTop: Bool = false,
        reservesPlaybackTransportLane: Bool = false,
        globalCanvasHeightScale: CGFloat = 1
    ) -> SubtitleSegmentsPanelLayoutMetrics {
        let panelHeight = height
        let resolvedGlobalCanvasHeightScale = max(0.1, globalCanvasHeightScale)
        let trackToGlobalCanvasSpacing = min(
            EditorWaveformLayoutMetrics.subtitleTrackBottomSpacing,
            max(0, panelHeight - 2)
        )
        let baseDesiredGlobalHeight = min(44, max(30, panelHeight * 0.10))
        let desiredGlobalHeight = max(
            24,
            baseDesiredGlobalHeight - trackToGlobalCanvasSpacing
        ) * resolvedGlobalCanvasHeightScale
        let maximumTrackHeight = max(1, panelHeight - trackToGlobalCanvasSpacing - 1)
        let trackHeight = min(
            trackHeightOverride ?? min(max(82, panelHeight * 0.25), max(1, panelHeight - desiredGlobalHeight)),
            maximumTrackHeight
        )
        let globalCanvasHeight = min(
            desiredGlobalHeight,
            max(1, panelHeight - trackHeight - trackToGlobalCanvasSpacing)
        )
        let trackpadHeight = max(
            0,
            panelHeight - trackHeight - trackToGlobalCanvasSpacing - globalCanvasHeight
        )
        let playbackTransportLaneHeight = reservesPlaybackTransportLane && isPlaybackWidgetAtTop
            ? min(TimelineTrackpadSurfaceLayout.phoneTopPlaybackTransportLaneHeight, trackpadHeight)
            : 0

        return SubtitleSegmentsPanelLayoutMetrics(
            trackHeight: trackHeight,
            trackToGlobalCanvasSpacing: trackToGlobalCanvasSpacing,
            globalCanvasHeight: globalCanvasHeight,
            trackpadHeight: trackpadHeight,
            playbackTransportLaneHeight: playbackTransportLaneHeight
        )
    }

    static func timelineStackOnly(
        for height: CGFloat,
        trackHeightOverride: CGFloat
    ) -> SubtitleSegmentsPanelLayoutMetrics {
        let panelHeight = max(1, height)
        let trackToGlobalCanvasSpacing = min(
            EditorWaveformLayoutMetrics.subtitleTrackBottomSpacing,
            max(0, panelHeight - 2)
        )
        let trackHeight = min(
            max(1, trackHeightOverride),
            max(1, panelHeight - trackToGlobalCanvasSpacing - 1)
        )
        return SubtitleSegmentsPanelLayoutMetrics(
            trackHeight: trackHeight,
            trackToGlobalCanvasSpacing: trackToGlobalCanvasSpacing,
            globalCanvasHeight: max(1, panelHeight - trackHeight - trackToGlobalCanvasSpacing),
            trackpadHeight: 0,
            playbackTransportLaneHeight: 0
        )
    }
}

struct AccessibilitySentinel: View {
    let label: String
    var value: String?
    let identifier: String

    var body: some View {
        Text(label)
            .font(.system(size: 1, weight: .regular))
            .foregroundStyle(Color.white.opacity(0.01))
            .lineLimit(1)
            .frame(width: 1, height: 1)
            .clipped()
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value ?? "")
            .accessibilityIdentifier(identifier)
    }
}


@MainActor
private final class TimelineDragPreviewClockTargetProxy: NSObject {
    weak var target: TimelineDragPreviewClock?

    init(target: TimelineDragPreviewClock) {
        self.target = target
    }

    @objc func displayLinkDidTick() {
        target?.displayLinkDidTick()
    }
}

@MainActor
final class TimelineDragPreviewClock: ObservableObject {
    private var displayLink: CADisplayLink?
    private var pendingBoundaryFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    private var displayFPS = PlaybackRefreshClock.fallbackDisplayFPS
    private var isInteractionActive = false
    private var onBoundaryFrameRanges: (([UUID: SubtitleBoundaryFrameRange]) -> Void)?

    deinit {
        displayLink?.invalidate()
    }

    func configure(
        displayFPS: Int,
        onBoundaryFrameRanges: @escaping ([UUID: SubtitleBoundaryFrameRange]) -> Void
    ) {
        self.displayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        self.onBoundaryFrameRanges = onBoundaryFrameRanges
        updateDisplayLinkFrameRate()
    }

    func beginInteraction() {
        isInteractionActive = true
        startIfNeeded()
    }

    func endInteraction() {
        isInteractionActive = false
        stopIfIdle()
    }

    func scheduleBoundaryFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard pendingBoundaryFrameRanges != ranges else { return }
        pendingBoundaryFrameRanges = ranges
        startIfNeeded()
    }

    func clearBoundaryFrameRanges() {
        pendingBoundaryFrameRanges = nil
        stopIfIdle()
    }

    /// Publishes the terminal input sample synchronously before a release
    /// commit. The view then keeps that exact preview until the committed
    /// subtitle revision replaces it, avoiding a one-frame flash of old data.
    func flushBoundaryFrameRanges() {
        guard let ranges = pendingBoundaryFrameRanges else { return }
        pendingBoundaryFrameRanges = nil
        onBoundaryFrameRanges?(ranges)
        stopIfIdle()
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        pendingBoundaryFrameRanges = nil
        isInteractionActive = false
    }

    private func startIfNeeded() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(
            target: TimelineDragPreviewClockTargetProxy(target: self),
            selector: #selector(TimelineDragPreviewClockTargetProxy.displayLinkDidTick)
        )
        if #available(iOS 15.0, *) {
            let resolvedDisplayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
            let fps = Float(resolvedDisplayFPS)
            link.preferredFrameRateRange = CAFrameRateRange(
                minimum: Float(PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: resolvedDisplayFPS)),
                maximum: fps,
                preferred: fps
            )
        } else {
            link.preferredFramesPerSecond = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func updateDisplayLinkFrameRate() {
        guard let displayLink else { return }
        if #available(iOS 15.0, *) {
            let resolvedDisplayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
            let fps = Float(resolvedDisplayFPS)
            displayLink.preferredFrameRateRange = CAFrameRateRange(
                minimum: Float(PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: resolvedDisplayFPS)),
                maximum: fps,
                preferred: fps
            )
        } else {
            displayLink.preferredFramesPerSecond = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        }
    }

    private func stopIfIdle() {
        guard !isInteractionActive,
              pendingBoundaryFrameRanges == nil else { return }
        displayLink?.invalidate()
        displayLink = nil
    }

    fileprivate func displayLinkDidTick() {
        if let ranges = pendingBoundaryFrameRanges {
            pendingBoundaryFrameRanges = nil
            onBoundaryFrameRanges?(ranges)
        }
        stopIfIdle()
    }
}

struct TimelineSegmentTapRecognizerOverlay: UIViewRepresentable {
    var onSingleTap: (CGFloat) -> Void
    var onDoubleTap: () -> Void
    var onDoubleTapAt: ((CGFloat) -> Void)? = nil
    var allowsHitAt: ((CGFloat) -> Bool)? = nil
    var onLongPressBegan: ((CGFloat) -> Void)? = nil
    var onLongPressChanged: ((CGFloat, CGFloat) -> Void)? = nil
    var onLongPressEnded: ((CGFloat, CGFloat) -> Void)? = nil
    var onLongPressCancelled: (() -> Void)? = nil
    var onPanBegan: ((CGFloat) -> Void)? = nil
    var onPanChanged: ((CGFloat) -> Void)? = nil
    var onPanEnded: ((CGFloat) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onSingleTap: onSingleTap,
            onDoubleTap: onDoubleTap,
            onDoubleTapAt: onDoubleTapAt,
            allowsHitAt: allowsHitAt,
            onLongPressBegan: onLongPressBegan,
            onLongPressChanged: onLongPressChanged,
            onLongPressEnded: onLongPressEnded,
            onLongPressCancelled: onLongPressCancelled,
            onPanBegan: onPanBegan,
            onPanChanged: onPanChanged,
            onPanEnded: onPanEnded
        )
    }

    func makeUIView(context: Context) -> UIView {
        let view = HitFilteredView(frame: .zero)
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        view.allowsHitAt = { point in
            context.coordinator.allowsHitAt?(point.x) ?? true
        }

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.delegate = context.coordinator
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = context.coordinator
        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = SubtitleSegmentLongPressMergeGesturePolicy.activationDuration
        longPress.allowableMovement = SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        longPress.delegate = context.coordinator
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        pan.delegate = context.coordinator
        // A moving finger fails the long press and becomes timeline
        // navigation. A stationary hold wins first and keeps the existing
        // subtitle-move gesture, so the two edits can never run together.
        pan.require(toFail: longPress)
        singleTap.require(toFail: doubleTap)
        singleTap.require(toFail: longPress)
        singleTap.require(toFail: pan)

        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        view.addGestureRecognizer(longPress)
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onDoubleTap = onDoubleTap
        context.coordinator.onDoubleTapAt = onDoubleTapAt
        context.coordinator.allowsHitAt = allowsHitAt
        context.coordinator.onLongPressBegan = onLongPressBegan
        context.coordinator.onLongPressChanged = onLongPressChanged
        context.coordinator.onLongPressEnded = onLongPressEnded
        context.coordinator.onLongPressCancelled = onLongPressCancelled
        context.coordinator.onPanBegan = onPanBegan
        context.coordinator.onPanChanged = onPanChanged
        context.coordinator.onPanEnded = onPanEnded
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onSingleTap: (CGFloat) -> Void
        var onDoubleTap: () -> Void
        var onDoubleTapAt: ((CGFloat) -> Void)?
        var allowsHitAt: ((CGFloat) -> Bool)?
        var onLongPressBegan: ((CGFloat) -> Void)?
        var onLongPressChanged: ((CGFloat, CGFloat) -> Void)?
        var onLongPressEnded: ((CGFloat, CGFloat) -> Void)?
        var onLongPressCancelled: (() -> Void)?
        var onPanBegan: ((CGFloat) -> Void)?
        var onPanChanged: ((CGFloat) -> Void)?
        var onPanEnded: ((CGFloat) -> Void)?
        private var longPressStartX: CGFloat?
        private var longPressStartWindowX: CGFloat?

        init(
            onSingleTap: @escaping (CGFloat) -> Void,
            onDoubleTap: @escaping () -> Void,
            onDoubleTapAt: ((CGFloat) -> Void)?,
            allowsHitAt: ((CGFloat) -> Bool)?,
            onLongPressBegan: ((CGFloat) -> Void)?,
            onLongPressChanged: ((CGFloat, CGFloat) -> Void)?,
            onLongPressEnded: ((CGFloat, CGFloat) -> Void)?,
            onLongPressCancelled: (() -> Void)?,
            onPanBegan: ((CGFloat) -> Void)?,
            onPanChanged: ((CGFloat) -> Void)?,
            onPanEnded: ((CGFloat) -> Void)?
        ) {
            self.onSingleTap = onSingleTap
            self.onDoubleTap = onDoubleTap
            self.onDoubleTapAt = onDoubleTapAt
            self.allowsHitAt = allowsHitAt
            self.onLongPressBegan = onLongPressBegan
            self.onLongPressChanged = onLongPressChanged
            self.onLongPressEnded = onLongPressEnded
            self.onLongPressCancelled = onLongPressCancelled
            self.onPanBegan = onPanBegan
            self.onPanChanged = onPanChanged
            self.onPanEnded = onPanEnded
        }

        // A palm arrives as `.direct`, byte-identical to a deliberate finger, so
        // touch type is the only thing separating them. The long press merges
        // segments and a resting palm satisfies both `minimumPressDuration` and
        // `allowableMovement` by doing nothing at all, so an unfiltered palm
        // destroys subtitle boundaries just by staying still.
        // Asked per touch rather than pinned via `allowedTouchTypes`, because the
        // policy can arm mid-session and a static array would not hear about it.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            {
                // Owner (07-18): navigation surface — never palm-gated;
                // noting keeps the editing-canvas window fresh.
                PencilInputPolicy.noteTouches([touch])
                return true
            }()
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            onSingleTap(location.x)
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            if let onDoubleTapAt {
                let location = recognizer.location(in: recognizer.view)
                onDoubleTapAt(location.x)
                return
            }
            onDoubleTap()
        }

        @objc func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            switch recognizer.state {
            case .began:
                longPressStartX = location.x
                longPressStartWindowX = recognizer.location(in: recognizer.view?.window).x
                onLongPressBegan?(location.x)
            case .changed:
                guard let longPressStartX else { return }
                onLongPressChanged?(
                    longPressStartX,
                    stableLongPressCurrentX(
                        for: recognizer,
                        fallbackLocationX: location.x
                    )
                )
            case .ended:
                guard let longPressStartX else {
                    onLongPressCancelled?()
                    return
                }
                onLongPressEnded?(
                    longPressStartX,
                    stableLongPressCurrentX(
                        for: recognizer,
                        fallbackLocationX: location.x
                    )
                )
                self.longPressStartX = nil
                longPressStartWindowX = nil
            case .cancelled, .failed:
                longPressStartX = nil
                longPressStartWindowX = nil
                onLongPressCancelled?()
            default:
                break
            }
        }

        private func stableLongPressCurrentX(
            for recognizer: UIGestureRecognizer,
            fallbackLocationX: CGFloat
        ) -> CGFloat {
            guard let longPressStartX,
                  let longPressStartWindowX else {
                return fallbackLocationX
            }
            let currentWindowX = recognizer.location(in: recognizer.view?.window).x
            return longPressStartX + currentWindowX - longPressStartWindowX
        }

        @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
            let locationX = recognizer.location(in: recognizer.view).x
            switch recognizer.state {
            case .began:
                onPanBegan?(locationX)
            case .changed:
                onPanChanged?(locationX)
            case .ended:
                onPanEnded?(locationX)
            case .cancelled, .failed:
                onPanEnded?(locationX)
            default:
                break
            }
        }
    }

    final class HitFilteredView: UIView {
        var allowsHitAt: ((CGPoint) -> Bool)?

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard super.point(inside: point, with: event) else { return false }
            return allowsHitAt?(point) ?? true
        }
    }
}
