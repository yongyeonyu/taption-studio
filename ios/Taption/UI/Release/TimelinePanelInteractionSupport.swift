import AVFoundation
import Combine
import SwiftUI
import QuartzCore
import UIKit

struct SubtitleSegmentsPanelLayoutMetrics: Equatable {
    static let trackpadToolTopInset: CGFloat = 5
    /// EMOCNV1209 / EMOSEG1213: the emoticon segment row directly under the
    /// subtitle segments is one touch target tall.
    static let emoticonCanvasRowHeight: CGFloat = 44
    /// EMOSEG1213: the read-only emoticon lane inside the global canvas box.
    static let emoticonOverviewLaneRowHeight: CGFloat = 10
    /// The row and the lane take their height from the touch widget, and only
    /// while the touch widget keeps at least this much.
    static let minimumTrackpadHeightBelowEmoticonCanvas: CGFloat = 120

    let trackHeight: CGFloat
    let trackToGlobalCanvasSpacing: CGFloat
    let globalCanvasHeight: CGFloat
    /// The emoticon segment row under the subtitle segments; 0 when the row
    /// is not shown.
    var emoticonCanvasHeight: CGFloat = 0
    /// The emoticon lane at the bottom of the global canvas box; 0 exactly
    /// when the row is not shown.
    var emoticonOverviewLaneHeight: CGFloat = 0
    let trackpadHeight: CGFloat
    let playbackTransportLaneHeight: CGFloat

    var touchWidgetHeight: CGFloat {
        max(0, trackpadHeight - playbackTransportLaneHeight)
    }

    /// Height of the global canvas box, its emoticon lane included.
    var globalCanvasBoxHeight: CGFloat {
        globalCanvasHeight + emoticonOverviewLaneHeight
    }

    var keyboardLiftVisibleHeight: CGFloat {
        trackHeight + emoticonCanvasHeight + trackToGlobalCanvasSpacing + globalCanvasBoxHeight
    }

    var landscapeEditingControlColumnHeight: CGFloat {
        keyboardLiftVisibleHeight + trackpadHeight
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
        let heightBelowGlobalCanvas = max(
            0,
            panelHeight - trackHeight - trackToGlobalCanvasSpacing - globalCanvasHeight
        )
        let showsEmoticonRow = heightBelowGlobalCanvas
            >= emoticonCanvasRowHeight + emoticonOverviewLaneRowHeight
            + minimumTrackpadHeightBelowEmoticonCanvas
        let emoticonCanvasHeight = showsEmoticonRow ? emoticonCanvasRowHeight : 0
        let emoticonOverviewLaneHeight = showsEmoticonRow ? emoticonOverviewLaneRowHeight : 0
        let trackpadHeight = heightBelowGlobalCanvas - emoticonCanvasHeight - emoticonOverviewLaneHeight
        let playbackTransportLaneHeight = reservesPlaybackTransportLane && isPlaybackWidgetAtTop
            ? min(TimelineTrackpadSurfaceLayout.phoneTopPlaybackTransportLaneHeight, trackpadHeight)
            : 0

        return SubtitleSegmentsPanelLayoutMetrics(
            trackHeight: trackHeight,
            trackToGlobalCanvasSpacing: trackToGlobalCanvasSpacing,
            globalCanvasHeight: globalCanvasHeight,
            emoticonCanvasHeight: emoticonCanvasHeight,
            emoticonOverviewLaneHeight: emoticonOverviewLaneHeight,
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
final class TimelineDragPreviewClock:
    ObservableObject,
    SceneDisplayRefreshClient
{
    private var refreshCoordinator: SceneDisplayRefreshCoordinator?
    private var hasRefreshLease = false
    private var pendingBoundaryFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    private var displayFPS = PlaybackRefreshClock.fallbackDisplayFPS
    private var lastRefreshTargetTimestamp: CFTimeInterval = 0
    private var isInteractionActive = false
    private var onBoundaryFrameRanges: (([UUID: SubtitleBoundaryFrameRange]) -> Void)?

    init(refreshCoordinator: SceneDisplayRefreshCoordinator? = nil) {
        self.refreshCoordinator = refreshCoordinator
    }

    func configure(
        displayFPS: Int,
        onBoundaryFrameRanges: @escaping ([UUID: SubtitleBoundaryFrameRange]) -> Void
    ) {
        self.displayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        self.onBoundaryFrameRanges = onBoundaryFrameRanges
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
        releaseRefreshLease()
        pendingBoundaryFrameRanges = nil
        isInteractionActive = false
    }

    private func startIfNeeded() {
        guard !hasRefreshLease else { return }
        let coordinator = refreshCoordinator
            ?? SceneDisplayRefreshCoordinatorRegistry.shared.coordinator(
                for: .current
            )
        refreshCoordinator = coordinator
        coordinator.acquireContinuousLease(
            reason: .timelineDragPreview,
            client: self
        )
        hasRefreshLease = true
    }

    private func stopIfIdle() {
        guard !isInteractionActive,
              pendingBoundaryFrameRanges == nil else { return }
        releaseRefreshLease()
    }

    private func releaseRefreshLease() {
        guard hasRefreshLease else { return }
        refreshCoordinator?.releaseLease(self)
        hasRefreshLease = false
        lastRefreshTargetTimestamp = 0
    }

    func sceneDisplayRefreshDidTick(_ tick: SceneDisplayRefreshTick) {
        let minimumInterval = 1.0 / Double(max(1, displayFPS))
        if lastRefreshTargetTimestamp > 0,
           tick.targetTimestamp - lastRefreshTargetTimestamp
                < minimumInterval * 0.9 {
            return
        }
        lastRefreshTargetTimestamp = tick.targetTimestamp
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
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            if gestureRecognizer is UIPanGestureRecognizer {
                return onPanBegan != nil || onPanChanged != nil || onPanEnded != nil
            }
            return true
        }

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

/// SwiftUI resets a gesture's `@GestureState` both when the finger lifts and
/// when the system cancels the touch (Control Center, app switch, incoming
/// call, a competing gesture), but it runs `.onEnded` only for the lift. A
/// reset that still finds the view holding drag state is therefore the one
/// reliable interruption signal for the plain-SwiftUI timeline handles.
///
/// Without it the handle kept its in-flight state: the next touch continued
/// the cancelled drag (stale start point, start layout or touch offset) and its
/// release committed against the cancelled one — a tap could move or delete a
/// ruler marker or cut boundary, the playhead handle jumped back toward where
/// the interrupted scrub began, and a boundary drag skipped its session begin.
nonisolated enum TimelineHandleGestureInterruptionPolicy {
    /// `wasLive -> !isLive` is delivered after `.onEnded` on a normal lift,
    /// which has already cleared the drag state, so only a cancellation can
    /// reach this with `holdsDragState == true`.
    static func isInterruption(
        wasLive: Bool,
        isLive: Bool,
        holdsDragState: Bool
    ) -> Bool {
        wasLive && !isLive && holdsDragState
    }

    enum PlayheadHandleRecovery: Equatable {
        case none
        /// The scrub ends where its last input frame already presented every
        /// surface, so the model commits that exact frame once.
        case finishScrub(frame: Int?)
        /// A cancelled slice never commits a split or delete.
        case discardSlice
    }

    static func playheadHandleRecovery(
        intent: PlayheadHandleDragIntentDecision,
        lastScrubFrame: Int?
    ) -> PlayheadHandleRecovery {
        switch intent {
        case .pending:
            return .none
        case .playheadDrag:
            return .finishScrub(frame: lastScrubFrame)
        case .slice:
            return .discardSlice
        }
    }
}
