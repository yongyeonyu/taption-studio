import Combine
import SwiftUI

enum TimelinePresentationLayoutMode: Equatable, Sendable {
    case embedded
    case landscapeEditing
}

struct TimelineModeTransitionPresentationPacket {
    let transitionGeneration: UInt64
    let previousMode: TimelinePresentationLayoutMode
    let currentMode: TimelinePresentationLayoutMode
    let normalViewportWidth: CGFloat
    let editingViewportWidth: CGFloat
    let resolvedViewportWidth: CGFloat
    let zoomState: TimelineZoomState
    let viewportState: TimelineViewportState
}

/// Slice-6 NLE interaction-state owner.
///
/// The editor root used to own `TimelineZoomState`/`TimelineViewportState`
/// as value-type `@State`, so every pan/pinch gesture tick invalidated the
/// entire editor body. Following the NLE owner-separation direction (media
/// session / playback clock / render surface / touch preview / document
/// commit / text focus / diagnostics as separate owners), this reference-type
/// store owns the timeline
/// interaction-preview state: gesture ticks publish through the store and
/// re-evaluate only the timeline surfaces that observe it (via
/// `TimelineInteractionReader`), while the editor root reads fresh values
/// non-reactively at event time.
@MainActor
final class TimelineInteractionStateStore: ObservableObject {
    @Published private var committedZoomState = TimelineZoomState()
    @Published private var committedViewportState = TimelineViewportState()
    /// One gesture owner shared by the timeline surface and transport hold
    /// controls, so either input route previews and commits the same session.
    let subtitleGestureManager = SubtitleFrameTrackGestureManager()

    /// A branch transition is resolved before the incoming SwiftUI subtree is
    /// constructed. These overrides are deliberately non-published: the body
    /// that creates them immediately reads the packet through the existing
    /// bindings, then the adjacent mode-change callback commits it once.
    private var preparedModeTransitionPacket:
        TimelineModeTransitionPresentationPacket?
    private var lastPreparedLayoutMode: TimelinePresentationLayoutMode?
    private var lastNormalViewportWidth: CGFloat?
    private var lastLandscapeEditingViewportWidth: CGFloat?
    private struct NormalFrameLayoutCacheKey: Equatable {
        let containerSize: CGSize
        let topReservedHeight: CGFloat
        let layoutPreference: EditorWidgetLayoutPreference?
        let sourceAspectRatio: CGFloat?
    }
    private var cachedNormalFrameLayoutKey: NormalFrameLayoutCacheKey?
    private var cachedNormalFrameLayout: EditorPadLandscapeLayout?
    private struct LandscapeEditingFrameLayoutCacheKey: Equatable {
        let containerSize: CGSize
        let topReservedHeight: CGFloat
        let keyboardHeight: CGFloat
        let videoStartX: CGFloat?
        let timelineStackBottomY: CGFloat?
        let sourceAspectRatio: CGFloat?
        let timelineStackHeights:
            LandscapeEditingTimelineStackHeightPolicy.Heights?
        let controlColumnOnLeading: Bool
    }
    private var cachedLandscapeEditingFrameLayoutKey:
        LandscapeEditingFrameLayoutCacheKey?
    #if DEBUG
    private var normalFrameLayoutBuildCount = 0
    private var landscapeEditingFrameLayoutBuildCount = 0
    #endif
    /// Both mode geometries stay in memory while the opposite branch is on
    /// screen. Normal width is cached above; this is the complete absolute edit
    /// frame set. Pencil entry consumes it only after UIKit reports a keyboard,
    /// then refreshes it with that exact measured height.
    private var cachedLandscapeEditingFrameLayout: EditorFrameLayout?
    private var cachedLandscapeEditingKeyboardHeight: CGFloat?

    var zoomState: TimelineZoomState {
        get { preparedModeTransitionPacket?.zoomState ?? committedZoomState }
        set {
            preparedModeTransitionPacket = nil
            committedZoomState = newValue
        }
    }

    var viewportState: TimelineViewportState {
        get {
            preparedModeTransitionPacket?.viewportState
                ?? committedViewportState
        }
        set {
            preparedModeTransitionPacket = nil
            committedViewportState = newValue
        }
    }

    private var pendingZoomScalePropagation: Task<Void, Never>?
    private var pendingViewportOffsetPropagation: Task<Void, Never>?

    /// Binding facade so protected consumers (`TimelineViewportCanvas`,
    /// timeline contexts) keep their `Binding<...>` signatures unchanged.
    var zoomStateBinding: Binding<TimelineZoomState> {
        Binding(
            get: { self.zoomState },
            set: { self.zoomState = $0 }
        )
    }

    var viewportStateBinding: Binding<TimelineViewportState> {
        Binding(
            get: { self.viewportState },
            set: { self.viewportState = $0 }
        )
    }

    /// Keeps the normal-mode absolute frame plan resident while edit mode is
    /// visible. Returning from edit mode therefore reuses the same immutable
    /// layout value instead of rebuilding it during the keyboard-dismiss turn.
    func prepareNormalFrameLayout(
        containerSize: CGSize,
        topReservedHeight: CGFloat,
        layoutPreference: EditorWidgetLayoutPreference?,
        sourceAspectRatio: CGFloat?
    ) -> EditorPadLandscapeLayout? {
        let key = NormalFrameLayoutCacheKey(
            containerSize: containerSize,
            topReservedHeight: topReservedHeight,
            layoutPreference: layoutPreference,
            sourceAspectRatio: sourceAspectRatio
        )
        if key == cachedNormalFrameLayoutKey {
            return cachedNormalFrameLayout
        }
        let prepared = EditorWidgetLayoutBuilder.padLandscapeLayout(
            for: containerSize,
            topReservedHeight: topReservedHeight,
            layoutPreference: layoutPreference,
            sourceAspectRatio: sourceAspectRatio
        )
        cachedNormalFrameLayoutKey = key
        cachedNormalFrameLayout = prepared
        #if DEBUG
        normalFrameLayoutBuildCount += 1
        #endif
        return prepared
    }

    func landscapeEditingKeyboardHeightForPreparation(
        containerSize: CGSize,
        topReservedHeight: CGFloat,
        liveKeyboardHeight: CGFloat
    ) -> CGFloat {
        let minimum = EditorKeyboardLayoutPolicy
            .presentedSoftwareKeyboardMinimumHeight
        if liveKeyboardHeight > minimum {
            return liveKeyboardHeight
        }
        if let cachedLandscapeEditingKeyboardHeight {
            return cachedLandscapeEditingKeyboardHeight
        }
        let maximumEstimatedHeight = max(
            minimum + 1,
            containerSize.height - topReservedHeight - 180
        )
        return min(
            maximumEstimatedHeight,
            max(minimum + 1, containerSize.height * 0.44)
        )
    }

    /// Prepares the edit-mode UI frame on every settled root layout, including
    /// normal mode. With no live keyboard yet, reuse the last measured height or
    /// a bounded iPad/iPhone estimate; once UIKit measures the keyboard, replace
    /// the cache synchronously with exact geometry.
    func prepareLandscapeEditingFrameLayout(
        containerSize: CGSize,
        topReservedHeight: CGFloat,
        liveKeyboardHeight: CGFloat,
        videoStartX: CGFloat?,
        timelineStackBottomY: CGFloat?,
        sourceAspectRatio: CGFloat?,
        timelineStackHeights: LandscapeEditingTimelineStackHeightPolicy.Heights?,
        controlColumnOnLeading: Bool
    ) -> EditorFrameLayout? {
        guard containerSize.width > 1,
              containerSize.height > topReservedHeight + 1 else {
            return cachedLandscapeEditingFrameLayout
        }
        let minimum = EditorKeyboardLayoutPolicy.presentedSoftwareKeyboardMinimumHeight
        let hasLiveKeyboard = liveKeyboardHeight > minimum
        let resolvedKeyboardHeight = landscapeEditingKeyboardHeightForPreparation(
            containerSize: containerSize,
            topReservedHeight: topReservedHeight,
            liveKeyboardHeight: liveKeyboardHeight
        )
        let key = LandscapeEditingFrameLayoutCacheKey(
            containerSize: containerSize,
            topReservedHeight: topReservedHeight,
            keyboardHeight: resolvedKeyboardHeight,
            videoStartX: videoStartX,
            timelineStackBottomY: timelineStackBottomY,
            sourceAspectRatio: sourceAspectRatio,
            timelineStackHeights: timelineStackHeights,
            controlColumnOnLeading: controlColumnOnLeading
        )
        if key == cachedLandscapeEditingFrameLayoutKey,
           let cachedLandscapeEditingFrameLayout {
            return cachedLandscapeEditingFrameLayout
        }
        guard let prepared = EditorFrameLayout.landscapeEditing(
            containerSize: containerSize,
            topReservedHeight: topReservedHeight,
            keyboardHeight: resolvedKeyboardHeight,
            videoStartX: videoStartX,
            timelineStackBottomY: timelineStackBottomY,
            sourceAspectRatio: sourceAspectRatio,
            timelineStackHeights: timelineStackHeights,
            controlColumnOnLeading: controlColumnOnLeading
        ) else {
            return cachedLandscapeEditingFrameLayout
        }
        cachedLandscapeEditingFrameLayoutKey = key
        cachedLandscapeEditingFrameLayout = prepared
        #if DEBUG
        landscapeEditingFrameLayoutBuildCount += 1
        #endif
        if hasLiveKeyboard {
            cachedLandscapeEditingKeyboardHeight = liveKeyboardHeight
        }
        return prepared
    }

    #if DEBUG
    var normalFrameLayoutBuildCountForTesting: Int {
        normalFrameLayoutBuildCount
    }

    var cachedLandscapeEditingFrameLayoutForTesting: EditorFrameLayout? {
        cachedLandscapeEditingFrameLayout
    }

    var landscapeEditingFrameLayoutBuildCountForTesting: Int {
        landscapeEditingFrameLayoutBuildCount
    }
    #endif

    /// Resolves the first incoming host's logical width and centered offset
    /// before that host is built. Waiting for SwiftUI's `onChange` effect made
    /// the new branch seed once with the old viewport geometry and redraw on
    /// the next reconciliation, which looked like overlapping subtitle widths.
    @discardableResult
    func prepareModeTransitionPresentationIfNeeded(
        transitionGeneration: UInt64,
        layoutMode: TimelinePresentationLayoutMode,
        normalViewportWidth: CGFloat,
        landscapeEditingViewportWidth: CGFloat?,
        playheadFrame: Int,
        totalFrames: Int
    ) -> TimelineModeTransitionPresentationPacket? {
        if normalViewportWidth.isFinite, normalViewportWidth > 1 {
            lastNormalViewportWidth = normalViewportWidth
        }
        if let landscapeEditingViewportWidth,
           landscapeEditingViewportWidth.isFinite,
           landscapeEditingViewportWidth > 1 {
            lastLandscapeEditingViewportWidth =
                landscapeEditingViewportWidth
        }

        guard let previousMode = lastPreparedLayoutMode else {
            lastPreparedLayoutMode = layoutMode
            return nil
        }
        guard previousMode != layoutMode else {
            return preparedModeTransitionPacket
        }
        lastPreparedLayoutMode = layoutMode

        guard let normalWidth = lastNormalViewportWidth,
              let editingWidth = lastLandscapeEditingViewportWidth else {
            preparedModeTransitionPacket = nil
            return nil
        }
        let resolvedViewportWidth = layoutMode == .landscapeEditing
            ? editingWidth
            : normalWidth

        var preparedZoomState = committedZoomState
        preparedZoomState.preserveLogicalPresentationWidth(
            viewportWidth: normalWidth
        )
        let contentWidth = preparedZoomState.contentWidth(
            fitting: resolvedViewportWidth
        )
        var preparedViewportState = committedViewportState
        preparedViewportState.centerOnFrame(
            playheadFrame,
            totalFrames: max(totalFrames, 1),
            viewportWidth: resolvedViewportWidth,
            contentWidth: contentWidth
        )
        let packet = TimelineModeTransitionPresentationPacket(
            transitionGeneration: transitionGeneration,
            previousMode: previousMode,
            currentMode: layoutMode,
            normalViewportWidth: normalWidth,
            editingViewportWidth: editingWidth,
            resolvedViewportWidth: resolvedViewportWidth,
            zoomState: preparedZoomState,
            viewportState: preparedViewportState
        )
        preparedModeTransitionPacket = packet
        return packet
    }

    /// Publishes the already-presented packet without recomputing geometry.
    /// The incoming host and the durable interaction state therefore cross the
    /// mode boundary with the exact same values.
    @discardableResult
    func commitPreparedModeTransitionPresentation(
        transitionGeneration: UInt64
    ) -> TimelineModeTransitionPresentationPacket? {
        guard let packet = preparedModeTransitionPacket,
              packet.transitionGeneration == transitionGeneration else {
            return nil
        }
        preparedModeTransitionPacket = nil
        committedZoomState = packet.zoomState
        committedViewportState = packet.viewportState
        return packet
    }

    func zoomToScale(_ scale: Double, probeSource: String = "unspecified") {
        zoomState.zoomToScale(scale, probeSource: probeSource)
    }

    func restoreWorkspace(zoomScale: Double, viewportContentOffsetX: Double) {
        zoomState.zoomToScale(zoomScale, probeSource: "restore_workspace")
        // A pending debounced publish still carries the pre-restore offset;
        // firing it after this write would re-drive the store to the stale
        // value and restart the restore-vs-recenter ping-pong.
        pendingViewportOffsetPropagation?.cancel()
        pendingViewportOffsetPropagation = nil
        viewportState = TimelineViewportState(
            contentOffsetX: CGFloat(viewportContentOffsetX.isFinite ? viewportContentOffsetX : 0),
            holdsRestoredOffset: true
        )
    }

    /// Accepts a new authoritative view-model value, such as an asynchronously
    /// restored project workspace scale. A SwiftUI `onReceive` subscription can
    /// schedule the store's pre-restore scale before the adjacent `onChange`
    /// delivers this value. Cancel that obsolete publish before applying the
    /// model value, otherwise the two callbacks can keep re-driving each other.
    func synchronizePublishedZoomScale(
        _ scale: Double,
        probeSource: String = "model_sync.published_zoom_scale"
    ) {
        pendingZoomScalePropagation?.cancel()
        pendingZoomScalePropagation = nil
        let resolvedScale = TimelineZoomState.canonicalDisplayScale(scale)
        guard zoomState.scale != resolvedScale else { return }
        zoomState.zoomToScale(resolvedScale, probeSource: probeSource)
    }

    func restoreViewportContentOffsetX(_ value: Double) {
        guard value.isFinite else { return }
        let offset = CGFloat(value)
        guard abs(viewportState.contentOffsetX - offset) > 0.5 else { return }
        // Same stale-publish hazard as restoreWorkspace: drop any queued
        // pre-restore offset before adopting the model value.
        pendingViewportOffsetPropagation?.cancel()
        pendingViewportOffsetPropagation = nil
        viewportState = TimelineViewportState(contentOffsetX: offset, holdsRestoredOffset: true)
    }

    /// Preformed distinct publisher so `onReceive` call sites stay trivially
    /// type-checkable inside large SwiftUI bodies.
    var zoomStateDistinctPublisher: AnyPublisher<TimelineZoomState, Never> {
        $committedZoomState.removeDuplicates().eraseToAnyPublisher()
    }

    var viewportStateDistinctPublisher: AnyPublisher<TimelineViewportState, Never> {
        $committedViewportState.removeDuplicates().eraseToAnyPublisher()
    }

    /// Debounced zoom publish into the observable view model (moved here from
    /// editor-root `@State` so scheduling ticks never invalidate the root).
    /// The view-model copy only feeds persistence/autosave, so it coalesces
    /// to one publish 200ms after the gesture settles.
    func scheduleZoomScalePropagation(
        scale: Double,
        publishedScale: Double,
        onSettled: @escaping @MainActor (Double) -> Void
    ) {
        guard publishedScale != scale else { return }
        pendingZoomScalePropagation?.cancel()
        pendingZoomScalePropagation = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            pendingZoomScalePropagation = nil
            // Publish what the zoom is NOW, not what it was when this was
            // scheduled. EditorCanvasView feeds the published copy back into
            // this store, so republishing a 200ms-old scale re-drove the zoom
            // to a value the user had already left, which then scheduled the
            // opposite publish -- a self-sustaining 1 <-> 216.57 flip every
            // ~0.3s that survived 146s past the gesture that started it.
            let settledScale = zoomState.scale
            guard settledScale != publishedScale else { return }
            onSettled(settledScale)
        }
    }

    /// Flushes any pending debounced publish immediately (e.g. when the
    /// editor closes) so the final pinch scale is never lost to autosave.
    func flushZoomScalePropagation(
        publishedScale: Double,
        onSettled: @MainActor (Double) -> Void
    ) {
        guard pendingZoomScalePropagation != nil else { return }
        pendingZoomScalePropagation.map { $0.cancel() }
        pendingZoomScalePropagation = nil
        if publishedScale != zoomState.scale {
            onSettled(zoomState.scale)
        }
    }

    func scheduleViewportOffsetPropagation(
        offsetX: CGFloat,
        publishedOffsetX: Double,
        onSettled: @escaping @MainActor (Double) -> Void
    ) {
        let value = Double(offsetX)
        guard value.isFinite, abs(publishedOffsetX - value) > 0.5 else { return }
        pendingViewportOffsetPropagation?.cancel()
        pendingViewportOffsetPropagation = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            pendingViewportOffsetPropagation = nil
            // Publish where the viewport is NOW, not where it was when this
            // was scheduled — the exact hazard scheduleZoomScalePropagation
            // documents. The published copy feeds back into this store, so a
            // 200ms-old offset re-drove the viewport to a value already left
            // behind, which scheduled the opposite publish: the load-time
            // restored-offset vs playhead-recenter pair kept alternating
            // instead of settling (the post-load global-canvas box jitter).
            let settledValue = Double(viewportState.contentOffsetX)
            guard settledValue.isFinite, abs(publishedOffsetX - settledValue) > 0.5 else { return }
            onSettled(settledValue)
        }
    }

    func flushViewportOffsetPropagation(
        publishedOffsetX: Double,
        onSettled: @MainActor (Double) -> Void
    ) {
        guard pendingViewportOffsetPropagation != nil else { return }
        pendingViewportOffsetPropagation?.cancel()
        pendingViewportOffsetPropagation = nil
        let value = Double(viewportState.contentOffsetX)
        if value.isFinite, abs(publishedOffsetX - value) > 0.5 {
            onSettled(value)
        }
    }
}

/// Invalidation fence for timeline interaction surfaces: only this reader's
/// content re-evaluates when the interaction store publishes, keeping
/// per-gesture-tick invalidation out of the editor root body.
struct TimelineInteractionReader<Content: View>: View {
    @ObservedObject var store: TimelineInteractionStateStore
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
    }
}

/// Resets the distilled editing-gate reader when non-zoom inputs change.
/// Without this identity, its cached Bool can outlive a media-duration or
/// detail-window update even though both inputs affect `allowsTimelineEditing`.
nonisolated struct TimelineEditingGateDependencyKey: Hashable {
    let totalDuration: Double
    let detailWindowDuration: Double
}

/// Distills one Bool (the arrow/editing gate) out of the zoom publish stream
/// for widgets that consume nothing else from the interaction store. The
/// store is deliberately NOT observed: each zoom publish runs only the
/// `onReceive` comparison, and the wrapped content re-evaluates solely when
/// the gate actually flips (arrow-threshold crossing) — not per gesture tick.
struct TimelineEditingGateReader<Content: View>: View {
    let store: TimelineInteractionStateStore
    let resolveGate: (TimelineZoomState) -> Bool
    @ViewBuilder let content: (Bool) -> Content
    @State private var gate: Bool?

    var body: some View {
        content(gate ?? resolveGate(store.zoomState))
            .onReceive(store.zoomStateDistinctPublisher) { zoomState in
                let next = resolveGate(zoomState)
                if next != gate {
                    gate = next
                }
            }
    }
}

extension TimelineInteractionStateStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \TimelineInteractionStateStore.committedZoomState,
            \TimelineInteractionStateStore._committedZoomState,
            \TimelineInteractionStateStore.committedViewportState,
            \TimelineInteractionStateStore._committedViewportState
        ]
    }
}
