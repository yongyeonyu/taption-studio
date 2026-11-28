import Combine
import SwiftUI
import TaptionCoreEngine
import UIKit

nonisolated enum TimelineEngineProfileLogPolicy {
    static func shouldLog(
        sampleCount: UInt64,
        isInteractionActive: Bool
    ) -> Bool {
        guard !isInteractionActive else { return false }
        return sampleCount == 1 || sampleCount.isMultiple(of: 60)
    }
}

/// Whether a retained page that is already current still has to be re-placed.
///
/// The materialization identity answers "is the CONTENT stale?" with frames,
/// selection and document version. It deliberately carries no geometry:
/// ordinary navigation moves the offset on every body pass, and
/// re-materializing the page per pass would defeat the retained page entirely.
/// The price of that decision is the hole this policy closes — a playhead that
/// moves under a page whose content did not change re-materializes nothing, so
/// the layer keeps the translation of the PREVIOUS offset while every hit test
/// is already computed from the new one.
///
/// DEX-177 measured it on iPad. Hiding the clip at the head moves the playhead
/// 59 -> 0, so `TimelineViewportLayout.contentOffsetX` moves
/// `590 - 59/236 * 1180 = 295` to `590` (the playhead is pinned to the viewport
/// centre, so the offset is `viewportWidth / 2 - playheadContentX`). No frame,
/// selection or document version changed, so this page was never re-placed and
/// kept the offset of the frame it had been placed for, while
/// `nleClipInteractionScrubExclusionRects` was recomputed for the new one.
///
/// This is a real hole and it is closed here. It is NOT, however, what made the
/// hidden-clip chip unreachable in that run: the pixels were in the right place
/// (the strip publishes `offset=590 content=1180`, the screenshot puts the
/// playhead, the clip edge and the chip together at 590, and the residency probe
/// reports `probe_screen_min_x=590` from `UIView.convert(bounds, to: nil)` in the
/// same session). What was 306 pt away was the strip's *accessibility* frame
/// (`XCUIElement.frame` `(284, 420.5, 1191x58)`, chip at 287, over blank canvas),
/// so a finger could press the chip and the accessibility tree could not.
/// Settling here, `UIAccessibility.post(.layoutChanged)` and a hosted layout pass
/// were each tried against that and none of them moved the frame; the fix is
/// `TimelineRetainedSettledPlacementPolicy`. Keep this rule on its own merits —
/// a page must sit where the layout says — and do not read it as the fix for
/// the unreachable chip.
nonisolated enum TimelineRetainedRestingOffsetRefreshPolicy {
    /// The tolerance `TimelineRetainedContentHostingController.apply` already
    /// skips a translation inside, so this policy can never ask for a
    /// placement that `apply` would refuse.
    static let tolerance: CGFloat = 0.000_1

    static func shouldRefresh(
        restingContentOffsetX: CGFloat,
        appliedContentOffsetX: CGFloat,
        isLiveTranslationActive: Bool,
        isPinchPresentationActive: Bool
    ) -> Bool {
        guard restingContentOffsetX.isFinite else { return false }
        // A live transform (drag, scrub, playback) IS this page's current
        // translation and belongs to the render clock. Settling in the middle
        // of one is the "release-persisted viewport overwrote a physical drag"
        // defect this path already documents at the materialized branch.
        guard !isLiveTranslationActive, !isPinchPresentationActive else {
            return false
        }
        // `.nan` is a page that was never placed, so the first update has to
        // place it. `apply` accepts that case for the same reason.
        guard appliedContentOffsetX.isFinite else { return true }
        return abs(appliedContentOffsetX - restingContentOffsetX) > tolerance
    }
}

/// How a retained page that has come to rest is put where the layout says.
///
/// DEX-177 measured why the hosting view's own transform cannot be the resting
/// placement: on the iPad (A16) simulator, after a head hide moved the page
/// from offset 295 to 590, every element inside the page kept an accessibility
/// frame at 287 while its pixels were at 582. The same probe view answered 590
/// once it computed `accessibilityFrame` itself with
/// `UIAccessibility.convertToScreenCoordinates(bounds, in:)`, and there was
/// exactly one element per identifier, so the frame was neither a stale copy
/// nor a wrong layout: the hosted graph's default frames do not follow a
/// transform set on the hosting view. VoiceOver, Switch Control and XCUITest
/// therefore pressed blank canvas 306 pt left of a chip a finger could press.
///
/// A settled page with no stretch is placed by its viewport's `bounds.origin`
/// instead — the way a scroll view moves hosted content, which those frames do
/// follow. Live ticks and every scaled presentation (pinch, stale zoom) keep
/// the layer transform: they are mid-gesture, per-vsync and already proven.
nonisolated enum TimelineRetainedSettledPlacementPolicy {
    static func placesByViewportBounds(
        route: TimelineLiveSurfacePresentationPolicy.TransformRoute,
        scaleX: CGFloat
    ) -> Bool {
        route == .settledUIView && scaleX == 1
    }
}

/// Narrow observable scalar for the retained viewport translation path.
///
/// This object is owned and observed only by `TimelineContentTranslationView`;
/// a render-clock tick therefore updates one transform modifier instead of
/// invalidating `TimelineViewportCanvas` and rebuilding all segment views.
@MainActor
final class TimelineContentTranslationDriver: ObservableObject {
    @Published private(set) var contentOffsetX: CGFloat
    #if DEBUG
    private var diagnosticSampleCount: UInt64 = 0
    private var diagnosticAppliedFrame: Int = -1
    private var diagnosticRequestedOffsetX: CGFloat = 0
    private var diagnosticReverseDirectionCount: UInt64 = 0
    private var diagnosticLiveTickCallCount: UInt64 = 0
    private var diagnosticLiveTransformCount: UInt64 = 0
    private var diagnosticSettleTransformCount: UInt64 = 0
    private var diagnosticUnchangedOffsetSkipCount: UInt64 = 0
    private var diagnosticIsApplyingLiveTick = false
    private var diagnosticAppliedInputPresentationGeneration: UInt64 = 0
    #endif

    init(contentOffsetX: CGFloat) {
        self.contentOffsetX = contentOffsetX.isFinite ? contentOffsetX : 0
    }

    func apply(_ frameInput: TimelineFrameInput) {
        guard frameInput.contentOffsetX.isFinite else { return }
        #if DEBUG
        diagnosticLiveTickCallCount &+= 1
        diagnosticAppliedFrame = frameInput.playheadFrame
        diagnosticRequestedOffsetX = frameInput.contentOffsetX
        diagnosticIsApplyingLiveTick = true
        defer { diagnosticIsApplyingLiveTick = false }
        #endif
        setContentOffsetX(frameInput.contentOffsetX)
    }

    func settle(at contentOffsetX: CGFloat) {
        setContentOffsetX(contentOffsetX)
    }

    private func setContentOffsetX(_ contentOffsetX: CGFloat) {
        guard contentOffsetX.isFinite,
              abs(contentOffsetX - self.contentOffsetX) > 0.000_1 else {
            #if DEBUG
            diagnosticUnchangedOffsetSkipCount &+= 1
            #endif
            return
        }
        #if DEBUG
        if contentOffsetX > self.contentOffsetX + 0.5 {
            diagnosticReverseDirectionCount &+= 1
        }
        diagnosticSampleCount &+= 1
        diagnosticAppliedInputPresentationGeneration =
            TimelineInputFramePresentationTransaction.shared
                .activeGeneration
            ?? TimelineInputFramePresentationTransaction.shared.generation
        if diagnosticIsApplyingLiveTick {
            diagnosticLiveTransformCount &+= 1
        } else {
            diagnosticSettleTransformCount &+= 1
        }
        #endif
        self.contentOffsetX = contentOffsetX
    }
}

#if DEBUG
extension TimelineContentTranslationDriver: TimelineRetainedContentPresentationSource {
    var retainedContentPresentationSnapshot: TimelineRetainedContentPresentationSnapshot {
        TimelineRetainedContentPresentationSnapshot(
            sampleCount: diagnosticSampleCount,
            appliedFrame: diagnosticAppliedFrame,
            appliedOffsetX: contentOffsetX,
            requestedOffsetX: diagnosticRequestedOffsetX,
            layerOffsetX: contentOffsetX,
            reverseDirectionCount: diagnosticReverseDirectionCount,
            layerMismatchCount: 0,
            appliedInputPresentationGeneration:
                diagnosticAppliedInputPresentationGeneration,
            liveTickCallCount: diagnosticLiveTickCallCount,
            liveTransformCount: diagnosticLiveTransformCount,
            settleTransformCount: diagnosticSettleTransformCount,
            unchangedOffsetSkipCount: diagnosticUnchangedOffsetSkipCount
        )
    }
}
#endif

nonisolated struct TimelineRetainedContentLayerWindow: Equatable, Sendable {
    static let unit = TimelineRetainedContentLayerWindow(originX: 0, width: 1)

    let originX: CGFloat
    let width: CGFloat
}

/// One sampled retained-page placement shared by every layer in a timeline
/// canvas. The direction tracker and capacity governor are sampled once by
/// `TimelineViewportCanvas`; the waveform pixels and their UIKit translation
/// host consume this same immutable value.
nonisolated struct TimelineRetainedContentLayerResolution: Equatable, Sendable {
    let window: TimelineRetainedContentLayerWindow
    /// Canonical frame extent the page was materialized against. Keeping it
    /// beside the window prevents a render clock that still holds pre-media
    /// state from relabeling current page pixels as a one-frame timeline on
    /// the first gesture sample.
    let totalFrames: Int
    let residentViewportCount: CGFloat
    let refillDirection: SubtitleSegmentMaterializationDirection
    let refillTrackerOwnerID: String
    /// One monotonic identity for this complete packet. Every lane receives
    /// the same value instead of inventing its own raster/materialization
    /// generation from a separately sampled capacity.
    let generation: UInt64
    /// Canonical frame interval covered by `window`, derived once with the
    /// same frame-to-X transform as the canvas.
    let frameRange: ClosedRange<Int>

    init(
        window: TimelineRetainedContentLayerWindow,
        totalFrames: Int,
        residentViewportCount: CGFloat,
        refillDirection: SubtitleSegmentMaterializationDirection,
        refillTrackerOwnerID: String,
        generation: UInt64 = 0,
        frameRange: ClosedRange<Int>? = nil
    ) {
        let resolvedTotalFrames = max(1, totalFrames)
        self.window = window
        self.totalFrames = resolvedTotalFrames
        self.residentViewportCount = residentViewportCount
        self.refillDirection = refillDirection
        self.refillTrackerOwnerID = refillTrackerOwnerID
        self.generation = generation
        self.frameRange = frameRange ?? 0...resolvedTotalFrames
    }
}

/// Stable generation owner for the one retained-page packet shared by every
/// timeline canvas for the same media scope. A newly resolved packet publishes
/// one coalesced next-turn invalidation so sibling canvases cannot keep hosting
/// an older generation. Publication is deferred out of the resolving body pass
/// to avoid SwiftUI's state-during-update violation.
@MainActor
final class TimelineRetainedPageResolutionOwner: ObservableObject {
    private struct ScopeState {
        let resolution: TimelineRetainedContentLayerResolution
        let contentWidth: CGFloat
        let viewportWidth: CGFloat
        let writerConsumerID: String
    }

    private static let maximumScopeCount = 4
    /// The waveform installation ledger is process-wide, so packet generations
    /// must also be process-unique. Per-owner counters let two Scene sessions
    /// produce the same generation and frame range, allowing one host's late
    /// acknowledgement to validate another session's candidate.
    private static var processGeneration: UInt64 = 0
    /// A sibling canvas may be one input callback behind the canvas that
    /// resolved the shared page. Keep a small final strip before allowing that
    /// follower to take ownership; using the normal 0.25-viewport refill strip
    /// here lets two phase-shifted canvases repeatedly recenter the same page.
    private static let followerRefreshSafetyViewportCount: CGFloat = 0.05
    private let residentViewportCountProvider: @MainActor () -> CGFloat
    private let ownerID = UUID().uuidString
    @Published private(set) var publishedGeneration: UInt64 = 0
    private var scopeStates: [String: ScopeState] = [:]
    private var scopeAccessOrder: [String] = []
    private var mountedConsumerIDs: Set<String> = []
    private var consumerScopeIDs: [String: String] = [:]
    private var generation: UInt64 = 0
    private var publicationScheduled = false

    init(
        residentViewportCountProvider: @escaping @MainActor () -> CGFloat = {
            AdaptiveRetainedPageCapacityPolicy.currentResidentViewportCount()
        }
    ) {
        self.residentViewportCountProvider = residentViewportCountProvider
    }

    func resolve(
        scopeID: String,
        consumerID: String = "default",
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        totalFrames: Int,
        refillDirection: SubtitleSegmentMaterializationDirection = .stationary
    ) -> TimelineRetainedContentLayerResolution {
        let resolvedScopeID = scopeID.isEmpty ? "unknown" : scopeID
        let resolvedConsumerID = consumerID.isEmpty ? "unknown" : consumerID
        let previousScopeID = consumerScopeIDs.updateValue(
            resolvedScopeID,
            forKey: resolvedConsumerID
        )
        if mountedConsumerIDs.contains(resolvedConsumerID),
           let previousScopeID,
           previousScopeID != resolvedScopeID,
           scopeStates[previousScopeID]?.writerConsumerID
                == resolvedConsumerID {
            // The mounted writer moved to another media scope. Wake any lane
            // still displaying the old scope so it can take ownership using
            // the ordinary safety boundary rather than inheriting the relaxed
            // follower runway from a writer that is no longer there.
            schedulePublication()
        }
        let resolvedTotalFrames = max(1, totalFrames)
        let residentViewportCount = residentViewportCountProvider()
        if let state = scopeStates[resolvedScopeID],
           state.resolution.totalFrames == resolvedTotalFrames,
           abs(state.resolution.residentViewportCount - residentViewportCount)
                <= 0.000_1,
           abs(state.contentWidth - contentWidth) <= 0.000_1,
           abs(state.viewportWidth - viewportWidth) <= 0.000_1 {
            let existingWindow = WaveformRetainedPageWindow(
                originX: state.resolution.window.originX,
                width: state.resolution.window.width
            )
            let writerCanReuse = WaveformRetainedPagePlan.canReuseWindow(
                existingWindow,
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            )
            let writerIsActive =
                mountedConsumerIDs.contains(state.writerConsumerID)
                && consumerScopeIDs[state.writerConsumerID]
                    == resolvedScopeID
            let followerCanReconcile =
                writerIsActive
                &&
                state.writerConsumerID != resolvedConsumerID
                && WaveformRetainedPagePlan.canReuseWindow(
                    existingWindow,
                    contentOffsetX: contentOffsetX,
                    viewportWidth: viewportWidth,
                    contentWidth: contentWidth,
                    refreshSafetyViewportCount:
                        Self.followerRefreshSafetyViewportCount
                )
            if writerCanReuse {
                if !writerIsActive {
                    scopeStates[resolvedScopeID] = ScopeState(
                        resolution: state.resolution,
                        contentWidth: state.contentWidth,
                        viewportWidth: state.viewportWidth,
                        writerConsumerID: resolvedConsumerID
                    )
                }
                touchScope(resolvedScopeID)
                return state.resolution
            }
            if followerCanReconcile {
                touchScope(resolvedScopeID)
                return state.resolution
            }
        }

        let window = TimelineRetainedContentLayerGeometry.residentWindow(
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            residentViewportCount: residentViewportCount,
            direction: refillDirection
        )
        let frameRange = TimelineRetainedContentLayerGeometry.frameRange(
            for: window,
            contentWidth: contentWidth,
            totalFrames: resolvedTotalFrames
        )
        Self.processGeneration &+= 1
        generation = Self.processGeneration
        let resolution = TimelineRetainedContentLayerResolution(
            window: window,
            totalFrames: resolvedTotalFrames,
            residentViewportCount: residentViewportCount,
            refillDirection: refillDirection,
            refillTrackerOwnerID: ownerID,
            generation: generation,
            frameRange: frameRange
        )
        scopeStates[resolvedScopeID] = ScopeState(
            resolution: resolution,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            writerConsumerID: resolvedConsumerID
        )
        touchScope(resolvedScopeID)
        while scopeAccessOrder.count > Self.maximumScopeCount {
            scopeStates.removeValue(forKey: scopeAccessOrder.removeFirst())
        }
        schedulePublication()
        return resolution
    }

    func registerConsumer(_ consumerID: String) {
        let resolvedConsumerID = consumerID.isEmpty ? "unknown" : consumerID
        guard mountedConsumerIDs.insert(resolvedConsumerID).inserted else {
            return
        }
        if let scopeID = consumerScopeIDs[resolvedConsumerID],
           scopeStates[scopeID]?.writerConsumerID == resolvedConsumerID {
            schedulePublication()
        }
    }

    func unregisterConsumer(_ consumerID: String) {
        let resolvedConsumerID = consumerID.isEmpty ? "unknown" : consumerID
        let wasMounted = mountedConsumerIDs.remove(resolvedConsumerID) != nil
        consumerScopeIDs.removeValue(forKey: resolvedConsumerID)
        guard wasMounted else {
            return
        }
        if scopeStates.values.contains(where: {
            $0.writerConsumerID == resolvedConsumerID
        }) {
            // Wake any surviving sibling immediately. Its next resolve either
            // adopts the still-safe page as the writer or recenters at the
            // ordinary 0.25-viewport boundary; it must never inherit the
            // vanished writer's relaxed follower runway until later input.
            schedulePublication()
        }
    }

    private func schedulePublication() {
        guard !publicationScheduled else { return }
        publicationScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.publicationScheduled = false
            self.publishedGeneration = self.generation
        }
    }

    private func touchScope(_ scopeID: String) {
        scopeAccessOrder.removeAll { $0 == scopeID }
        scopeAccessOrder.append(scopeID)
    }
}

/// Session-scoped owner lookup. `playTimePublisher` is created once by one
/// editor session and shared by all of its lanes, while every Scene owns a
/// different publisher. Weak keys prevent a closed Scene from leaving packet
/// state resident in the process.
@MainActor
final class TimelineRetainedPageResolutionOwnerRegistry {
    private final class Entry {
        weak var sessionToken: AnyObject?
        let owner: TimelineRetainedPageResolutionOwner

        init(
            sessionToken: AnyObject,
            owner: TimelineRetainedPageResolutionOwner
        ) {
            self.sessionToken = sessionToken
            self.owner = owner
        }
    }

    static let shared = TimelineRetainedPageResolutionOwnerRegistry()
    private var entries: [ObjectIdentifier: Entry] = [:]

    func owner(for sessionToken: AnyObject) -> TimelineRetainedPageResolutionOwner {
        entries = entries.filter { $0.value.sessionToken != nil }
        let identifier = ObjectIdentifier(sessionToken)
        if let existing = entries[identifier],
           existing.sessionToken === sessionToken {
            return existing.owner
        }
        let owner = TimelineRetainedPageResolutionOwner()
        entries[identifier] = Entry(
            sessionToken: sessionToken,
            owner: owner
        )
        return owner
    }
}

nonisolated enum TimelineRetainedPageUpdatePolicy {
    static func permitsInstall(
        pinchInputIsActive: Bool,
        currentResidentViewportCount: CGFloat,
        candidateResidentViewportCount: CGFloat
    ) -> Bool {
        !pinchInputIsActive || shouldInstallWhilePinching(
            currentResidentViewportCount: currentResidentViewportCount,
            candidateResidentViewportCount: candidateResidentViewportCount
        )
    }

    static func shouldInstallWhilePinching(
        currentResidentViewportCount: CGFloat,
        candidateResidentViewportCount: CGFloat
    ) -> Bool {
        candidateResidentViewportCount
            < currentResidentViewportCount - 0.000_1
    }
}

nonisolated enum TimelineRetainedContentLayerGeometry {
    /// Baseline geometry. Capacity above it is owned by
    /// `AdaptiveRetainedPageCapacityPolicy`, and the pad scales with capacity so
    /// the retained content layer stays centered on the visible viewport.
    static let residentPaddingViewportCount: CGFloat = 1.5
    static let residentViewportCount: CGFloat =
        AdaptiveRetainedPageCapacityPolicy.minimumResidentViewportCount

    static func visualOffsetX(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        guard contentOffsetX.isFinite,
              contentWidth.isFinite,
              viewportWidth.isFinite else {
            return 0
        }
        let centerInset = max(0, viewportWidth) / 2
        let minimum = min(
            centerInset,
            centerInset - max(0, contentWidth)
        )
        return min(centerInset, max(minimum, contentOffsetX))
    }

    /// Placement AND clip of the retained content layer.
    ///
    /// `direction`/`recentCenterFrameDelta` are the same live refill signal the
    /// waveform pixel window consumes, and the split is read from the SAME
    /// `WaveformRetainedPageRefillDirectionPolicy.refillWindow` table — this
    /// geometry must not fork it. Before that the layer was rasterised with a
    /// direction-biased pixel window but still CLIPPED with the symmetric pad,
    /// so leading runway beyond the symmetric clip was drawn and then thrown
    /// away.
    ///
    /// `direction == nil` with a zero delta resolves to `.stationary`, whose
    /// trailing pad is exactly `AdaptiveRetainedPageCapacityPolicy
    /// .trailingPaddingViewportCount(residentViewportCount:)` — the shipping
    /// symmetric geometry, unchanged for every idle/unknown caller.
    ///
    /// Containment is structural, not empirical: the split always satisfies
    /// `0 <= trailing <= count - 1`, which is exactly the condition under which
    /// `[originX, originX + width]` contains
    /// `[visibleOriginX, visibleOriginX + viewportWidth]` for every capacity,
    /// so no direction — including an instant reversal — can blank the viewport.
    static func residentWindow(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        residentViewportCount resolvedResidentViewportCount: CGFloat =
            AdaptiveRetainedPageCapacityPolicy.currentResidentViewportCount(),
        direction: SubtitleSegmentMaterializationDirection? = nil,
        recentCenterFrameDelta: Int = 0
    ) -> TimelineRetainedContentLayerWindow {
        let residentPageCount = AdaptiveRetainedPageCapacityPolicy.clamped(
            resolvedResidentViewportCount
        )
        let refillWindow = WaveformRetainedPageRefillDirectionPolicy
            .refillWindow(
                direction: direction,
                residentViewportCount: residentPageCount,
                recentCenterFrameDelta: recentCenterFrameDelta
            )
        // Package-owned placement, shared with the waveform pixel window. This
        // lane only adds its own degenerate fallback and its one-point floor.
        guard let window = WaveformRetainedPagePlan.residentWindow(
            contentOffsetX: contentOffsetX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            residentViewportCount: residentPageCount,
            trailingViewportCount: refillWindow.trailingViewportCount
        ) else {
            return .unit
        }
        return TimelineRetainedContentLayerWindow(
            originX: window.originX,
            width: max(1, window.width)
        )
    }

    static func frameRange(
        for window: TimelineRetainedContentLayerWindow,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> ClosedRange<Int> {
        let resolvedTotalFrames = max(1, totalFrames)
        guard window.originX.isFinite,
              window.width.isFinite,
              window.width > 0,
              contentWidth.isFinite,
              contentWidth > 0 else {
            return 0...resolvedTotalFrames
        }
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: resolvedTotalFrames
        )
        let lower = transform.contentFrame(
            atContentX: window.originX,
            rounding: .down
        )
        let upper = transform.contentFrame(
            atContentX: window.originX + window.width,
            rounding: .up
        )
        return min(lower, upper)...max(lower, upper)
    }

    static func hostTranslationX(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        residentWindow: TimelineRetainedContentLayerWindow
    ) -> CGFloat {
        let canonicalOffsetX = visualOffsetX(
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        )
        return WaveformRetainedPagePlan.exactPresentation(
            window: WaveformRetainedPageWindow(
                originX: residentWindow.originX,
                width: residentWindow.width
            ),
            contentOffsetX: canonicalOffsetX
        ).hostTranslationX
    }

    static func logicalContentOffsetX(
        hostTranslationX: CGFloat,
        residentWindow: TimelineRetainedContentLayerWindow
    ) -> CGFloat {
        guard hostTranslationX.isFinite,
              residentWindow.originX.isFinite else {
            return 0
        }
        return hostTranslationX - residentWindow.originX
    }
}

/// Keeps the interactive SwiftUI timeline content intact while isolating the
/// per-vsync work to one horizontal transform. This is the content counterpart
/// of the retained playhead layer: the playhead stays centered and the ruler,
/// waveform, clip and subtitle content all consume the same sampled offset.
struct TimelineContentTranslationView<Content: View>: View {
    let renderClock: TimelineRenderClock
    let restingContentOffsetX: CGFloat
    let isLiveTranslationActive: Bool
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let surfaceRole: String
    let materializationIdentity: TimelineLiveSurfaceMaterializationIdentity
    let retainedPageResolution: TimelineRetainedContentLayerResolution
    let content: Content

    @StateObject private var driver: TimelineContentTranslationDriver

    init(
        renderClock: TimelineRenderClock,
        restingContentOffsetX: CGFloat,
        isLiveTranslationActive: Bool,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        surfaceRole: String,
        materializationIdentity: TimelineLiveSurfaceMaterializationIdentity,
        retainedPageResolution: TimelineRetainedContentLayerResolution,
        @ViewBuilder content: () -> Content
    ) {
        self.renderClock = renderClock
        self.restingContentOffsetX = restingContentOffsetX
        self.isLiveTranslationActive = isLiveTranslationActive
        self.contentWidth = contentWidth
        self.viewportWidth = viewportWidth
        self.surfaceRole = surfaceRole
        self.materializationIdentity = materializationIdentity
        self.retainedPageResolution = retainedPageResolution
        self.content = content()
        _driver = StateObject(
            wrappedValue: TimelineContentTranslationDriver(
                contentOffsetX: restingContentOffsetX
            )
        )
    }

    var body: some View {
        let effectiveLiveTranslationActive =
            TimelineLiveSurfacePresentationPolicy.isLive(
                declaredLive: isLiveTranslationActive,
                physicalInteractionGateActive:
                    BackgroundAnalysisInteractionGate.shared.isInteractionActive
            )
        if TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            surfaceRole: surfaceRole
        ) {
            TimelineRetainedContentTranslationHost(
                renderClock: renderClock,
                restingContentOffsetX: restingContentOffsetX,
                isLiveTranslationActive: effectiveLiveTranslationActive,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                surfaceRole: surfaceRole,
                materializationIdentity: materializationIdentity,
                retainedPageResolution: retainedPageResolution,
                content: content
            )
            .frame(width: viewportWidth)
            .frame(maxHeight: .infinity, alignment: .topLeading)
        } else {
            content
                .offset(x: driver.contentOffsetX)
                .onAppear {
                    driver.settle(at: restingContentOffsetX)
                    #if DEBUG
                    TimelineRetainedContentPresentationProbe.shared.register(
                        surfaceRole: surfaceRole,
                        source: driver
                    )
                    #endif
                    renderClock.setContentTranslationConsumer(owner: driver) { [weak driver] _, frameInput in
                        driver?.apply(frameInput)
                    }
                    renderClock.requestSettlingTick()
                }
                .onChange(of: restingContentOffsetX) { _, newOffsetX in
                    guard !effectiveLiveTranslationActive else { return }
                    driver.settle(at: newOffsetX)
                }
                .onDisappear {
                    #if DEBUG
                    TimelineRetainedContentPresentationProbe.shared.unregister(
                        surfaceRole: surfaceRole,
                        source: driver
                    )
                    #endif
                    renderClock.removeContentTranslationConsumer(owner: driver)
                }
        }
    }
}

private struct TimelineRetainedContentTranslationHost<Content: View>: UIViewControllerRepresentable {
    let renderClock: TimelineRenderClock
    let restingContentOffsetX: CGFloat
    let isLiveTranslationActive: Bool
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let surfaceRole: String
    let materializationIdentity: TimelineLiveSurfaceMaterializationIdentity
    let retainedPageResolution: TimelineRetainedContentLayerResolution
    let content: Content

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    // TYPEFX1128: the hosted page does not inherit SwiftUI's environment, so
    // the segment typewriter badge needs the typing-effect selection here.
    @Environment(\.subtitleTypingEffect) private var subtitleTypingEffect

    func makeUIViewController(context: Context) -> TimelineRetainedContentHostingController<Content> {
        let resolution = retainedPageResolution
        let controller = TimelineRetainedContentHostingController(
            rootView: hostedRoot(residentWindow: resolution.window)
        )
        controller.renderClock = renderClock
        controller.surfaceRole = surfaceRole
        TimelinePinchSurfaceCoordinator.shared.registerSurface(controller)
        // A-2 readout: a mounted lane that never records is the defect. A lane
        // that is simply not mounted (single-clip projects never mount the clip
        // overlay page) must not read as one.
        TimelineRetainedLaneFrameSyncLedger.shared
            .registerMountedLane(role: surfaceRole)
        #if DEBUG
        controller.diagnosticSurfaceRole = surfaceRole
        TimelineRetainedContentPresentationProbe.shared.register(
            surfaceRole: surfaceRole,
            source: controller
        )
        #endif
        controller.loadViewIfNeeded()
        // Install the frame identity before configuration can trigger layout
        // and emit a retained-host telemetry row. The inverse order produced
        // a mixed row whose host geometry said `total_frames=1` while the
        // content page already carried the real project frame count.
        controller.didMaterialize(identity: materializationIdentity)
        let configurationResult = controller.configure(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            residentWindow: resolution.window,
            totalFrames: resolution.totalFrames,
            refillDirection: resolution.refillDirection,
            refillTrackerOwnerID: resolution.refillTrackerOwnerID,
            retainedPageGeneration: resolution.generation,
            residentViewportCount: resolution.residentViewportCount
        )
        controller.settle(contentOffsetX: restingContentOffsetX)
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: surfaceRole,
                hostID: controller.retainedInstallationTelemetryHostID,
                installationPermitted: true,
                configurationAccepted: configurationResult.accepted,
                retainedPageGeneration: resolution.generation,
                retainedFrameRange: resolution.frameRange
            )
        renderClock.setContentTranslationConsumer(owner: controller) { [weak controller] snapshot, frameInput in
            controller?.applyLive(snapshot: snapshot, frameInput: frameInput)
        }
        settlingTickOnMaterializedGeometry()
        return controller
    }

    func updateUIViewController(
        _ controller: TimelineRetainedContentHostingController<Content>,
        context: Context
    ) {
        // IMPORTANT!! Ordinary input movement stays a direct CALayer
        // translation. A changed materialization identity is not ordinary
        // movement: it is an initial anchor, subtitle/clip/selection boundary,
        // edit-content change, or committed release. Refreshing that identity
        // immediately is required so the fast retained path never leaves text,
        // highlight, ruler, waveform, or segments on an older project frame.
        let effectiveLiveTranslationActive =
            TimelineLiveSurfacePresentationPolicy.isLive(
                declaredLive: isLiveTranslationActive,
                physicalInteractionGateActive:
                    BackgroundAnalysisInteractionGate.shared.isInteractionActive
            )
        // IMPORTANT!! A back-to-back pinch can start before the previous
        // release's SwiftUI update reaches this representable. Do not install
        // that stale committed page underneath the new live transform. The
        // coordinator preserves the existing GPU base until the newest
        // gesture releases, then exactly one current-width page materializes.
        let pinchInputIsActive = TimelinePinchSurfaceCoordinator.shared
            .isAcceptingPinchInput
        let permitsRetainedPageInstall =
            TimelineRetainedPageUpdatePolicy.permitsInstall(
                pinchInputIsActive: pinchInputIsActive,
                currentResidentViewportCount:
                    controller.retainedResidentViewportCount,
                candidateResidentViewportCount:
                    retainedPageResolution.residentViewportCount
            )
        guard permitsRetainedPageInstall else {
            return
        }
        let requiresPinchCommitMaterialization =
            controller.requiresTimelinePinchCommitMaterialization(
                candidateContentWidth: contentWidth,
                displayScale: displayScale
            )
        let ordinarilyRefreshesMaterializedContent =
            TimelineLiveSurfacePresentationPolicy
            .shouldRefreshMaterializedContent(
                isLiveTranslationActive: effectiveLiveTranslationActive,
                currentIdentity: materializationIdentity,
                materializedIdentity: controller.materializedIdentity
            )
        let requiresRetainedPageRefresh =
            controller.retainedPageGeneration
                != retainedPageResolution.generation
        guard ordinarilyRefreshesMaterializedContent
                || requiresPinchCommitMaterialization
                || requiresRetainedPageRefresh else {
            // Nothing on the page changed — but where the page SITS may have.
            // This is the only branch that keeps a current page, so it is also
            // the only place a moved playhead can be noticed without changing
            // the materialization identity. See
            // `TimelineRetainedRestingOffsetRefreshPolicy` for the measurement
            // that makes this mandatory rather than an optimisation.
            if TimelineRetainedRestingOffsetRefreshPolicy.shouldRefresh(
                restingContentOffsetX: restingContentOffsetX,
                appliedContentOffsetX: controller.appliedRestingOffsetX,
                isLiveTranslationActive: effectiveLiveTranslationActive,
                isPinchPresentationActive:
                    TimelinePinchSurfaceCoordinator.shared
                        .isPinchPresentationActive
            ) {
                controller.settle(contentOffsetX: restingContentOffsetX)
            }
            return
        }
        let resolution = retainedPageResolution
        // IMPORTANT!! Re-materialization replaces the hosted root view and can
        // change the drawn primitive set: `allowsTimelineEditing` is a ZOOM
        // THRESHOLD (`totalDuration / detailWindowDuration`, 211.577 in the
        // build 656 field session), and crossing it swaps segment chrome and
        // turns `SegmentTimelineReadOnlyVisualGroupingPolicy` on or off, which
        // coalesces or un-coalesces adjacent blocks. Outside an explicit
        // transaction Core Animation attaches its default 0.25 s implicit
        // animation to that swap, which is the shrink-then-grow the owner saw
        // "at a strange zoom ratio". All six `reason=render_quality` rebuilds in
        // that session landed 60-460 ms after their pinch had already
        // committed, so the swap has to be instantaneous, not merely early.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        controller.updateRootView(
            hostedRoot(residentWindow: resolution.window)
        )
        // As in initial mounting, page layout may synchronously publish its
        // final layer placement. Give that row the new frame identity first.
        controller.didMaterialize(identity: materializationIdentity)
        let configurationResult = controller.configure(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            residentWindow: resolution.window,
            totalFrames: resolution.totalFrames,
            refillDirection: resolution.refillDirection,
            refillTrackerOwnerID: resolution.refillTrackerOwnerID,
            retainedPageGeneration: resolution.generation,
            residentViewportCount: resolution.residentViewportCount
        )
        let zoomGeometryChanged = configurationResult.zoomGeometryChanged
        if requiresPinchCommitMaterialization {
            // Commit is the one allowed layout/materialization after a
            // transform-only gesture. Anchor the newly crisp page to the exact
            // same frame before removing the transient scale.
            controller.completeTimelinePinchCommitMaterialization()
            CATransaction.commit()
            WaveformRetainedPageInstallationTelemetry
                .acknowledgeIfWaveformSurface(
                    surfaceRole: surfaceRole,
                    hostID: controller.retainedInstallationTelemetryHostID,
                    installationPermitted: permitsRetainedPageInstall,
                    configurationAccepted: configurationResult.accepted,
                    retainedPageGeneration: resolution.generation,
                    retainedFrameRange: resolution.frameRange
                )
            settlingTickOnMaterializedGeometry()
            return
        }
        CATransaction.commit()
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: surfaceRole,
                hostID: controller.retainedInstallationTelemetryHostID,
                installationPermitted: permitsRetainedPageInstall,
                configurationAccepted: configurationResult.accepted,
                retainedPageGeneration: resolution.generation,
                retainedFrameRange: resolution.frameRange
            )
        // IMPORTANT!! Never overwrite a physical drag's live CALayer offset
        // with the release-persisted SwiftUI viewport. Build 634 device input
        // logs showed target 48100/48213 while both visible lanes were reset to
        // the unchanged 48097 offset. Refresh changed text/highlight content,
        // then immediately reapply the render clock's exact current frame.
        if effectiveLiveTranslationActive {
            settlingTickOnMaterializedGeometry()
        } else {
            // The settled page below is translated correctly by this update, but
            // the clock would still project the OUTGOING zoom width on its next
            // tick from any other source. Hand it the committed width once per
            // actual zoom change — never per navigation update, whose resident
            // window moves without the zoom moving.
            if zoomGeometryChanged {
                settlingTickOnMaterializedGeometry()
            }
            controller.settle(contentOffsetX: restingContentOffsetX)
        }
    }

    /// Ticks this page's clock on the geometry the page was just materialized
    /// with, instead of on whatever zoom geometry the clock still happens to
    /// hold.
    ///
    /// IMPORTANT!! `contentOffsetXForSampledTime` derives the whole fixed-center
    /// translation from the CLOCK's `contentWidth`, so a tick taken on a stale
    /// width translates a freshly materialized page by the previous zoom step.
    /// Every canvas owns its own clock, and only the waveform canvas has a
    /// per-update geometry writer (`TimelineWaveformGPUSceneHostView
    /// .updateUIView` -> `updateViewportGeometry`); the subtitle canvas's clock
    /// otherwise learns a new width only from the next position publish. Build
    /// 665 field records (`interaction-project-default`, session
    /// `DCAC50D2-D3F5-42BD-974F-0001AD55A564`) are exactly that gap: six paused
    /// records where every lane agreed on the project frame and only
    /// `subtitle_frame_track` carried a translation belonging to the OUTGOING
    /// content width — 05:17:17.334 `subtitle_frame_track=-46636.16` (94,639 pt
    /// wide) against `waveform_panel=waveform_clip_overlay=0.01` (1,366 pt),
    /// and 05:17:27.088 the same shape one zoom step later. Each stale sample
    /// was recorded 23-317 ms AFTER both lanes' own
    /// `timeline_frame_x_cache_rebuild` had adopted the new width within 5-9 ms
    /// of each other, so it is a stale tick, not a pre-zoom sample.
    ///
    /// GEOMETRY ONLY, and PAUSED ONLY. The time anchor stays owned by the live
    /// position publisher, so this can never rewind the shared project frame
    /// during a preview-only gesture. `contentOffsetX` is inert here
    /// (`FixedCenterPlayheadScrollPolicy.usesFixedCenter` is true for every real
    /// timeline, so the tick recomputes the offset from the time anchor); it is
    /// passed for completeness only.
    ///
    /// IMPORTANT!! An active playback claim means the position publisher owns
    /// this clock, and while it plays the publisher rewrites its geometry on every
    /// model publish — a second writer here is redundant, and 666 proved it is
    /// not harmless. `interaction_project_playback_retained_subtitle_sync` in
    /// both present modes (`D0A78DE5-…` and the `present-b` lane, identical
    /// values) reported the SAME 207 live ticks as 665 while
    /// `unchanged_offset_skip_count` fell 2 -> 0, `live_transform_count` rose
    /// 205 -> 207 and `transform_reverse_count` rose 0 -> 1, with
    /// `transform_offset_delta_px` unchanged (106.99 -> 106.97). The two ticks
    /// 665 skipped as byte-identical were re-materialization settling ticks; a
    /// geometry write in front of them made them differ, and one moved the page
    /// BACKWARDS past the +0.5 pt reverse threshold. Playback translation
    /// monotonicity is a contract, so the redundant writer is removed rather
    /// than the counter relaxed. Zoom cannot change without a canvas body
    /// update, and that same update runs the publisher's geometry write.
    private func settlingTickOnMaterializedGeometry() {
        guard !renderClock.hasActivePlaybackClaim else {
            // Exactly the pre-665 playback path: one tick, no geometry writer.
            renderClock.requestSettlingTick()
            return
        }
        // A paused geometry write already delivers exactly one tick, so this
        // path keeps the same tick count it always had.
        renderClock.updateViewportGeometry(
            contentOffsetX: restingContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            isPlaying: false
        )
    }

    static func dismantleUIViewController(
        _ controller: TimelineRetainedContentHostingController<Content>,
        coordinator: ()
    ) {
        WaveformRetainedPageInstallationTelemetry.removeIfWaveformSurface(
            surfaceRole: controller.surfaceRole,
            hostID: controller.retainedInstallationTelemetryHostID
        )
        TimelinePinchSurfaceCoordinator.shared.unregisterSurface(controller)
        TimelineRetainedLaneFrameSyncLedger.shared
            .unregisterMountedLane(role: controller.surfaceRole)
        #if DEBUG
        TimelineRetainedContentPresentationProbe.shared.unregister(
            surfaceRole: controller.diagnosticSurfaceRole,
            source: controller
        )
        #endif
        controller.renderClock?.removeContentTranslationConsumer(owner: controller)
        controller.renderClock = nil
    }

    private func hostedRoot(
        residentWindow: TimelineRetainedContentLayerWindow
    ) -> TimelineRetainedContentRoot<Content> {
        TimelineRetainedContentRoot(
            content: content,
            residentWindow: residentWindow,
            appUILocalization: appUILocalization,
            editorInterfaceSettings: editorInterfaceSettings,
            displayScale: displayScale,
            colorScheme: colorScheme,
            locale: locale,
            layoutDirection: layoutDirection,
            dynamicTypeSize: dynamicTypeSize,
            subtitleTypingEffect: subtitleTypingEffect
        )
    }
}

private struct TimelineRetainedContentRoot<Content: View>: View {
    let content: Content
    let residentWindow: TimelineRetainedContentLayerWindow
    let appUILocalization: AppUILocalization
    let editorInterfaceSettings: EditorInterfaceSettings
    let displayScale: CGFloat
    let colorScheme: ColorScheme
    let locale: Locale
    let layoutDirection: LayoutDirection
    let dynamicTypeSize: DynamicTypeSize
    let subtitleTypingEffect: SubtitleTypingEffectSettings

    var body: some View {
        let pagePlacement = WaveformRetainedPagePlan.exactPresentation(
            window: WaveformRetainedPageWindow(
                originX: residentWindow.originX,
                width: residentWindow.width
            ),
            contentOffsetX: 0
        )
        content
            .offset(x: pagePlacement.pageLocalTranslationX)
            .frame(
                width: residentWindow.width,
                alignment: .topLeading
            )
            .clipped()
            .environment(\.appUILocalization, appUILocalization)
            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
            .environment(\.displayScale, displayScale)
            .environment(\.colorScheme, colorScheme)
            .environment(\.locale, locale)
            .environment(\.layoutDirection, layoutDirection)
            .environment(\.dynamicTypeSize, dynamicTypeSize)
            .environment(\.subtitleTypingEffect, subtitleTypingEffect)
    }
}

extension View {
    /// Converts only bounded, non-interactive timeline artwork into a retained
    /// Metal surface. Callers must keep selection, trim and gesture overlays
    /// outside this modifier so the absolute live-synchronization contract
    /// remains functional during drag and playback.
    @ViewBuilder
    func timelineResidentStaticDrawingGroupIfNeeded(_ isEnabled: Bool) -> some View {
        if isEnabled {
            drawingGroup(opaque: false, colorMode: .linear)
        } else {
            self
        }
    }
}

@MainActor
private final class TimelineRetainedContentHostingController<Content: View>:
    UIViewController {
    private let contentController: UIHostingController<TimelineRetainedContentRoot<Content>>
    private let viewportView = UIView()
    weak var renderClock: TimelineRenderClock?
    private var contentWidth: CGFloat = 1
    private var viewportWidth: CGFloat = 1
    private var residentWindow: TimelineRetainedContentLayerWindow = .unit
    private var appliedContentOffsetX: CGFloat = .nan
    /// Content width the render clock is publishing offsets for RIGHT NOW.
    ///
    /// `contentWidth` above is the width this page was materialized (and
    /// rasterized) for; the two are the same value on every ordinary frame and
    /// differ exactly while a committed zoom has not reached this host yet.
    /// Sampled from the same `TimelineFrameInput` that carries the offset, so
    /// the pair can never come from two different geometries.
    private var presentedContentWidth: CGFloat = .nan
    /// A geometry change with an unchanged offset still has to be re-placed.
    private var requiresGeometryTransformRefresh = false
    private let presentationOwnerID = UUID().uuidString
    var retainedInstallationTelemetryHostID: String {
        presentationOwnerID
    }
    private var pageRasterGeneration: UInt64 = 1
    private var liveGeometryGeneration: UInt64 = 0
    private var refillDirection = "unknown"
    private var refillTrackerOwnerID = "unknown"
    private(set) var retainedPageGeneration: UInt64 = 0
    private(set) var retainedResidentViewportCount: CGFloat = 0
    var surfaceRole = ""
    private var timelinePinchBaseContentWidth: CGFloat?
    private var timelinePinchScaleX: CGFloat = 1
    private var timelinePinchRequestedScaleX: CGFloat = 1
    private var timelinePinchLastAppliedScaleX: CGFloat = 1
    private var timelinePinchExpectedCommittedContentWidth: CGFloat?
    private var timelinePinchCommittedProjectFrame: Int?
    private var timelinePinchCommitMaterializationReady = false
    private var lastPresentedProjectFrame = -1
    private var lastPresentedTotalFrames = 1
    private var transformRoute:
        TimelineLiveSurfacePresentationPolicy.TransformRoute = .settledUIView
    private(set) var materializedIdentity:
        TimelineLiveSurfaceMaterializationIdentity?
    #if DEBUG
    var diagnosticSurfaceRole = ""
    private var diagnosticSampleCount: UInt64 = 0
    private var diagnosticAppliedFrame: Int = -1
    private var diagnosticRequestedOffsetX: CGFloat = 0
    private var diagnosticReverseDirectionCount: UInt64 = 0
    private var diagnosticLayerMismatchCount: UInt64 = 0
    private var diagnosticLayerOffsetX: CGFloat = 0
    /// Build 653 playback measurement left one number unexplained: this lane
    /// applied 16 transforms in a 2.17 s playback window while the render
    /// clock's own health record reported 120 Hz ticking. `sampleCount` alone
    /// cannot say which link broke, so the three questions are separated:
    ///   - `liveTickCallCount`   — did the render clock reach this host at all?
    ///   - `liveTransformCount`  — did a tick change the presented translation?
    ///   - `settleTransformCount`— was the movement only SwiftUI settle work?
    /// A tick count near the display rate with a live transform count near zero
    /// means the sampled offset was constant (geometry/anchor defect); a tick
    /// count near the settle count means this host never received the playing
    /// clock at all.
    private var diagnosticLiveTickCallCount: UInt64 = 0
    private var diagnosticLiveTickPinchSuppressedCount: UInt64 = 0
    private var diagnosticLiveTransformCount: UInt64 = 0
    private var diagnosticSettleTransformCount: UInt64 = 0
    private var diagnosticUnchangedOffsetSkipCount: UInt64 = 0
    private var diagnosticAppliedInputPresentationGeneration: UInt64 = 0
    #endif

    init(rootView: TimelineRetainedContentRoot<Content>) {
        contentController = UIHostingController(rootView: rootView)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // Xcode 26.6 crashes in EarlyPerfInliner while synthesizing this generic
    // @MainActor controller's deallocating destructor. Keep only this cold
    // teardown function out of SIL performance passes; retained-surface
    // presentation and every live timeline interaction remain optimized.
    @_optimize(none)
    deinit {}

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.clipsToBounds = true
        view.layer.masksToBounds = true

        viewportView.backgroundColor = .clear
        viewportView.isOpaque = false
        viewportView.clipsToBounds = true
        viewportView.layer.masksToBounds = true
        viewportView.layer.actions = [
            "transform": NSNull(),
            "position": NSNull(),
            "bounds": NSNull()
        ]
        // Product pan/pinch/trim recognizers remain owned by the hosted
        // timeline content. This view is only a clipped presentation viewport
        // and must not arbitrate those gestures.
        view.addSubview(viewportView)

        addChild(contentController)
        let contentView = contentController.view!
        contentView.translatesAutoresizingMaskIntoConstraints = true
        contentView.backgroundColor = .clear
        contentView.isOpaque = false
        contentView.clipsToBounds = false
        contentView.layer.masksToBounds = false
        contentView.layer.actions = [
            "transform": NSNull(),
            "position": NSNull(),
            "bounds": NSNull(),
            "opacity": NSNull()
        ]
        viewportView.addSubview(contentView)
        contentController.didMove(toParent: self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let resolvedViewportWidth = max(1, view.bounds.width)
        viewportWidth = resolvedViewportWidth
        let resolvedHeight = max(1, view.bounds.height)
        let resolvedContentWidth = max(1, residentWindow.width)
        viewportView.frame = view.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentController.view.bounds = CGRect(
            x: 0,
            y: 0,
            width: resolvedContentWidth,
            height: resolvedHeight
        )
        contentController.view.center = CGPoint(
            x: resolvedContentWidth / 2,
            y: resolvedHeight / 2
        )
        CATransaction.commit()
        applyLayerTranslation(route: transformRoute)
    }

    func updateRootView(_ rootView: TimelineRetainedContentRoot<Content>) {
        contentController.rootView = rootView
        pageRasterGeneration &+= 1
    }

    /// Returns whether the ZOOM geometry (content or viewport width) changed,
    /// which is the only part of this configuration the render clock also has
    /// to be told about. The resident window moves with the resting offset on
    /// ordinary navigation, so it deliberately does not arm that write.
    @discardableResult
    func configure(
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        residentWindow: TimelineRetainedContentLayerWindow,
        totalFrames: Int,
        refillDirection: SubtitleSegmentMaterializationDirection,
        refillTrackerOwnerID: String,
        retainedPageGeneration: UInt64,
        residentViewportCount: CGFloat
    ) -> (accepted: Bool, zoomGeometryChanged: Bool) {
        guard contentWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth > 0,
              viewportWidth > 0,
              residentWindow.originX.isFinite,
              residentWindow.width.isFinite,
              residentWindow.width > 0 else {
            return (false, false)
        }
        let zoomGeometryChanged =
            abs(self.contentWidth - contentWidth) > 0.000_1
            || abs(self.viewportWidth - viewportWidth) > 0.000_1
        let geometryChanged =
            zoomGeometryChanged || self.residentWindow != residentWindow
        self.contentWidth = contentWidth
        self.viewportWidth = viewportWidth
        self.residentWindow = residentWindow
        lastPresentedTotalFrames = max(1, totalFrames)
        self.refillDirection = WaveformSurfaceStatePolicy.directionName(
            refillDirection
        )
        self.refillTrackerOwnerID = refillTrackerOwnerID
        self.retainedPageGeneration = retainedPageGeneration
        retainedResidentViewportCount = max(0, residentViewportCount)
        // The hosted root was just rebuilt for this width, so the page is
        // current by construction and the stale-content transform returns to
        // identity on the very next placement.
        presentedContentWidth = contentWidth
        requiresGeometryTransformRefresh =
            requiresGeometryTransformRefresh || geometryChanged
        if zoomGeometryChanged {
            liveGeometryGeneration &+= 1
        }
        if geometryChanged {
            view.setNeedsLayout()
        }
        return (true, zoomGeometryChanged)
    }

    func settle(contentOffsetX: CGFloat) {
        apply(
            contentOffsetX: contentOffsetX,
            route: .settledUIView
        )
    }

    /// The offset this page is currently translated to, in the same space the
    /// representable's `restingContentOffsetX` is expressed in.
    ///
    /// Exposed only so the representable can tell "already where the layout
    /// says" from "still where the previous layout put it" without asking for
    /// a placement that `apply` would skip anyway.
    var appliedRestingOffsetX: CGFloat {
        appliedContentOffsetX
    }

    func applyLive(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput
    ) {
        // The retained page resolution is the frame-extent authority for the
        // pixels currently on screen. The clock can briefly retain its
        // pre-media `.empty` snapshot when width and offset are unchanged;
        // accepting that here turned the first drag sample into a one-frame
        // projection. Scene refresh remains independent of page placement.
        _ = snapshot
        #if DEBUG
        diagnosticLiveTickCallCount &+= 1
        #endif
        // IMPORTANT!! While pinch is active the segment-surface consumer is
        // the canonical callback and fans one exact project frame to every
        // registered lane. Independently timed waveform/subtitle callbacks
        // must not overwrite that frame afterward.
        guard !TimelinePinchSurfaceCoordinator.shared
            .isPinchPresentationActive else {
            #if DEBUG
            diagnosticLiveTickPinchSuppressedCount &+= 1
            #endif
            return
        }
        lastPresentedProjectFrame = frameInput.playheadFrame
        #if DEBUG
        diagnosticAppliedFrame = frameInput.playheadFrame
        diagnosticRequestedOffsetX = frameInput.contentOffsetX
        #endif
        // IMPORTANT!! Sampled from the SAME `TimelineFrameInput` as the offset
        // below. The clock derives that offset from this width, so adopting it
        // here is what lets the page be anchored to the geometry the offset
        // actually belongs to instead of the one it was rasterized for.
        adoptPresentedContentWidth(frameInput.contentWidth)
        apply(
            contentOffsetX: frameInput.contentOffsetX,
            route: .liveCALayer
        )
        // One dictionary store on the hot path. The comparison itself is
        // deferred out of the tick so it can never enter the input budget it
        // measures.
        TimelineRetainedLaneFrameSyncLedger.shared.record(
            role: surfaceRole,
            projectFrame: frameInput.playheadFrame,
            contentOffsetX: frameInput.contentOffsetX,
            isPlaying: frameInput.isPlaying,
            clockInstanceID: renderClock?.instanceID ?? 0,
            // Read inside the driving tick: `tickOnce()` publishes the packet
            // generation before the first consumer runs, so this names the exact
            // shared value that produced `frameInput`.
            presentationGeneration: renderClock?.presentationGeneration ?? 0
        )
    }

    func didMaterialize(
        identity: TimelineLiveSurfaceMaterializationIdentity
    ) {
        materializedIdentity = identity
        lastPresentedTotalFrames = max(1, identity.totalFrames)
        if timelinePinchCommittedProjectFrame == nil {
            lastPresentedProjectFrame = min(
                max(0, identity.materializationFrame),
                lastPresentedTotalFrames
            )
        }
    }

    func requiresTimelinePinchCommitMaterialization(
        candidateContentWidth: CGFloat,
        displayScale: CGFloat
    ) -> Bool {
        guard let timelinePinchExpectedCommittedContentWidth else {
            return false
        }
        return TimelinePinchCommitMaterializationPolicy.matchesCommittedWidth(
            expectedContentWidth: timelinePinchExpectedCommittedContentWidth,
            candidateContentWidth: candidateContentWidth,
            displayScale: displayScale
        )
    }

    func completeTimelinePinchCommitMaterialization() {
        guard timelinePinchExpectedCommittedContentWidth != nil,
              let committedProjectFrame =
                  timelinePinchCommittedProjectFrame else {
            return
        }
        let resolvedProjectFrame = min(
            max(0, committedProjectFrame),
            max(1, lastPresentedTotalFrames)
        )
        lastPresentedProjectFrame = resolvedProjectFrame
        timelinePinchCommitMaterializationReady = true
        TimelinePinchSurfaceCoordinator.shared.retainedSurfaceDidMaterialize(self)
    }

    private func apply(
        contentOffsetX: CGFloat,
        route: TimelineLiveSurfacePresentationPolicy.TransformRoute
    ) {
        guard contentOffsetX.isFinite,
              !appliedContentOffsetX.isFinite
                || abs(contentOffsetX - appliedContentOffsetX) > 0.000_1
                || route != transformRoute
                || requiresGeometryTransformRefresh else {
            #if DEBUG
            diagnosticUnchangedOffsetSkipCount &+= 1
            #endif
            return
        }
        #if DEBUG
        if appliedContentOffsetX.isFinite,
           contentOffsetX > appliedContentOffsetX + 0.5 {
            diagnosticReverseDirectionCount &+= 1
        }
        switch route {
        case .liveCALayer:
            diagnosticLiveTransformCount &+= 1
        case .settledUIView:
            diagnosticSettleTransformCount &+= 1
        }
        #endif
        appliedContentOffsetX = contentOffsetX
        transformRoute = route
        applyLayerTranslation(route: route)
    }

    /// Adopts the geometry the render clock is currently publishing offsets
    /// for. Only a real change arms a re-placement, so an unchanged width costs
    /// one comparison on the tick path.
    private func adoptPresentedContentWidth(_ width: CGFloat) {
        guard width.isFinite, width > 0 else { return }
        guard !presentedContentWidth.isFinite
                || abs(presentedContentWidth - width) > 0.000_1 else {
            return
        }
        presentedContentWidth = width
        liveGeometryGeneration &+= 1
        requiresGeometryTransformRefresh = true
    }

    /// Placement of a page that is being presented under a geometry it was NOT
    /// rasterized for, or `nil` when the shipping placement is already correct.
    ///
    /// Owner build 39 ("웨이브폼 - 사라지지는 않으나 웨이브폼의 레졸루션이 달라지고
    /// 위치가 이동되서 보여지다가 릴리즈하면 원래 위치로 돌아옴"): present-until-
    /// replaced keeps this page visible through the first drag after a zoom, but
    /// the page still carried the OUTGOING `pointsPerFrame` and was anchored as
    /// if the outgoing content width were current, so the lane sat displaced
    /// beside a ruler and clip strip placed by the canonical mapping.
    ///
    /// Two deliberate exclusions, each preserving established behavior:
    ///
    /// 1. a page that HIDES instead of scaling during a geometry change
    ///    (`usesVectorPinchReplacement`: subtitle glyphs, clip filenames,
    ///    arrows and ✕ controls must stay fixed in screen space) keeps its
    ///    sibling GPU vector surface as the current-geometry owner;
    /// 2. anything inside the shared float tolerance, so ordinary frames are
    ///    byte-identical to the shipping placement.
    ///
    /// A pinch is NOT excluded, but it keeps its own fixed-center anchor: the
    /// coordinator re-centers this page on the shared project frame in the
    /// page's own geometry and its magnification composes multiplicatively with
    /// the ratio below, so a gesture that starts on an anchored stale page
    /// continues from the pixels already on screen instead of snapping.
    private func staleContentTransform(
        viewportWidth: CGFloat
    ) -> WaveformRetainedPageContentTransform? {
        guard !usesVectorPinchReplacement,
              presentedContentWidth.isFinite, presentedContentWidth > 0,
              contentWidth.isFinite, contentWidth > 0,
              abs(presentedContentWidth - contentWidth)
                > WaveformRetainedPagePlan.defaultContentWidthMatchTolerance
        else {
            return nil
        }
        let resolvedTotalFrames = max(1, lastPresentedTotalFrames)
        return WaveformRetainedPagePlan.staleContentTransform(
            pageGeometry: WaveformRetainedPageGeometry(
                originX: residentWindow.originX,
                contentWidth: contentWidth,
                totalFrames: resolvedTotalFrames
            ),
            currentGeometry: WaveformRetainedPageGeometry(
                contentWidth: presentedContentWidth,
                totalFrames: resolvedTotalFrames,
                // Same visible clamp the shipping placement applies, taken on
                // the width the offset belongs to.
                contentOffsetX:
                    TimelineRetainedContentLayerGeometry.visualOffsetX(
                        contentOffsetX: appliedContentOffsetX,
                        contentWidth: presentedContentWidth,
                        viewportWidth: viewportWidth
                    )
            )
        )
    }

    private func applyLayerTranslation(
        route: TimelineLiveSurfacePresentationPolicy.TransformRoute
    ) {
        guard isViewLoaded,
              appliedContentOffsetX.isFinite,
              viewportView.bounds.width > 0 else {
            return
        }
        requiresGeometryTransformRefresh = false
        let resolvedViewportWidth = max(1, viewportView.bounds.width)
        let residentWidth = max(1, contentController.view.bounds.width)
        let targetX = TimelineRetainedContentLayerGeometry.hostTranslationX(
            contentOffsetX: appliedContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: resolvedViewportWidth,
            residentWindow: residentWindow
        )
        let staleTransform = staleContentTransform(
            viewportWidth: resolvedViewportWidth
        )
        // Both factors are exactly `1` on an ordinary frame, so this is the
        // shipping scale bit for bit.
        let resolvedScaleX = TimelinePinchLayerTransformPolicy.clampedScaleX(
            timelinePinchScaleX * (staleTransform?.scaleX ?? 1)
        )
        // 671: the retained page's artwork is baked on the device pixel grid,
        // but THIS translation is what finally puts it on screen. A fractional
        // tx composites the whole baked page at a sub-pixel phase, which is
        // the "겹친 것처럼 뿌옇게" the owner still saw after the content-space
        // alignment landed. Snapped only while the page is displayed 1:1.
        let baseLayerTranslationX: CGFloat
        if let staleTransform, timelinePinchBaseContentWidth == nil {
            // The package already resolved where this page's first frame lands
            // under the canonical mapping, so the page origin IS the anchor.
            baseLayerTranslationX =
                TimelinePinchLayerTransformPolicy.layerTranslationX(
                    contentTranslationX: staleTransform.translationX,
                    residentWidth: residentWidth,
                    scaleX: resolvedScaleX
                )
        } else {
            // Pinch (and every unstretched frame): the shared center frame is
            // the anchor, exactly as it ships.
            baseLayerTranslationX =
                TimelinePinchLayerTransformPolicy.layerTranslationX(
                    baseTranslationX: targetX,
                    residentWidth: residentWidth,
                    viewportWidth: resolvedViewportWidth,
                    scaleX: resolvedScaleX
                )
        }
        let transformedTargetX =
            TimelinePinchLayerTransformPolicy.pixelSnappedTranslationX(
                baseLayerTranslationX,
                contentOriginX: residentWindow.originX,
                scaleX: resolvedScaleX,
                displayScale: viewportView.window?.screen.scale
                    ?? UIScreen.main.scale
            )
        let ownsTransaction = !TimelinePinchSurfaceCoordinator.shared
            .isApplyingCoordinatedLayerTransaction
        if ownsTransaction {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        let placesByViewportBounds =
            TimelineRetainedSettledPlacementPolicy.placesByViewportBounds(
                route: route,
                scaleX: resolvedScaleX
            )
        let transform = CGAffineTransform(
            a: resolvedScaleX,
            b: 0,
            c: 0,
            d: 1,
            tx: placesByViewportBounds ? 0 : transformedTargetX,
            ty: 0
        )
        // Same screen position either way: content x lands at
        // `x - bounds.origin.x`, exactly where `tx` would put it.
        let viewportBoundsOriginX =
            placesByViewportBounds ? -transformedTargetX : 0
        if viewportView.bounds.origin.x != viewportBoundsOriginX {
            viewportView.bounds.origin.x = viewportBoundsOriginX
        }
        switch route {
        case .settledUIView:
            // Return transform ownership to UIView while idle so future hit
            // testing starts from the same geometry the user sees.
            contentController.view.transform = transform
        case .liveCALayer:
            // The gesture is already captured by the outer timeline canvas.
            // Mutating only the backing layer avoids UIView geometry
            // propagation on each 120 Hz presentation tick.
            contentController.view.layer.setAffineTransform(transform)
        }
        if ownsTransaction {
            CATransaction.commit()
        }
        if surfaceRole == "waveform_panel" {
            let presentedLayer = contentController.view.layer
            let anchorLocalX = presentedLayer.bounds.origin.x
                + presentedLayer.anchorPoint.x * presentedLayer.bounds.width
            let effectiveContentTranslationX = presentedLayer.position.x
                + transformedTargetX
                - resolvedScaleX * anchorLocalX
            let routeName: String
            switch route {
            case .settledUIView:
                routeName = "settled_uiview"
            case .liveCALayer:
                routeName = "live_calayer"
            }
            let pinchActive = TimelinePinchSurfaceCoordinator.shared
                .isPinchPresentationActive
            WaveformPresentedFrameTelemetryLedger.shared
                .recordRetainedHostPresentation(
                    WaveformRetainedHostPresentationTrace(
                        ownerRole: surfaceRole,
                        ownerID: presentationOwnerID,
                        trackerOwnerRole:
                            "timeline_retained_content_host",
                        trackerOwnerID: refillTrackerOwnerID,
                        refillDirection: refillDirection,
                        projectFrame: lastPresentedProjectFrame,
                        presentationGeneration:
                            renderClock?.presentationGeneration ?? 0,
                        totalFrames: max(1, lastPresentedTotalFrames),
                        viewportWidth: resolvedViewportWidth,
                        pageContentWidth: contentWidth,
                        pageOriginX: residentWindow.originX,
                        pageWidth: residentWindow.width,
                        pageRasterGeneration: pageRasterGeneration,
                        liveContentWidth: presentedContentWidth.isFinite
                            ? presentedContentWidth
                            : contentWidth,
                        liveContentOffsetX: appliedContentOffsetX,
                        liveGeometryGeneration: liveGeometryGeneration,
                        resolvedScaleX: resolvedScaleX,
                        resolvedTranslationX: transformedTargetX,
                        effectiveContentTranslationX:
                            effectiveContentTranslationX,
                        anchorPointX: presentedLayer.anchorPoint.x,
                        anchorPointY: presentedLayer.anchorPoint.y,
                        layerPositionX: presentedLayer.position.x,
                        layerBoundsOriginX: presentedLayer.bounds.origin.x,
                        layerBoundsWidth: presentedLayer.bounds.width,
                        route: routeName,
                        pinchScaleX: timelinePinchScaleX,
                        staleTransformScaleX:
                            staleTransform?.scaleX ?? 1,
                        staleTransformTranslationX:
                            staleTransform?.translationX ?? 0,
                        usesStaleTransform: staleTransform != nil
                    ),
                    presentationHeld:
                        WaveformRetainedPageSettleHold
                            .isRetainedPageHoldActive()
                            || pinchActive,
                    pinchActive: pinchActive,
                    allowsDiagnosticEmission:
                        TimelineInputFramePresentationTransaction.shared
                            .activeGeneration == nil
                )
        }
        #if DEBUG
        diagnosticSampleCount &+= 1
        diagnosticAppliedInputPresentationGeneration =
            TimelineInputFramePresentationTransaction.shared
                .activeGeneration
            ?? TimelineInputFramePresentationTransaction.shared.generation
        diagnosticLayerOffsetX =
            TimelineRetainedContentLayerGeometry.logicalContentOffsetX(
                // The pinch affine's tx also contains the fixed-center anchor
                // correction. `targetX` remains the comparable logical
                // translation; the pinch coordinator separately proves the
                // applied scale on every registered surface.
                hostTranslationX: targetX,
                residentWindow: residentWindow
            )
        // Treat a sub-pixel round-off as the same presentation; the physical
        // snapshot pair separately proves actual pixel movement.
        let layerTolerance = 1 / max(
            1,
            viewportView.window?.screen.scale ?? UIScreen.main.scale
        )
        let expectedLogicalOffsetX =
            TimelineRetainedContentLayerGeometry.visualOffsetX(
                contentOffsetX: appliedContentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: resolvedViewportWidth
            )
        if abs(diagnosticLayerOffsetX - expectedLogicalOffsetX) > layerTolerance {
            diagnosticLayerMismatchCount &+= 1
        }
        #endif
    }
}

extension TimelineRetainedContentHostingController:
    TimelinePinchRetainedSurfaceParticipant {
    var timelinePinchSurfaceRole: String {
        surfaceRole
    }

    var timelinePinchPresentedProjectFrame: Int {
        lastPresentedProjectFrame
    }

    var timelinePinchAppliedScaleX: CGFloat {
        timelinePinchLastAppliedScaleX
    }

    var timelinePinchPreparedContentWidth: CGFloat {
        contentWidth
    }

    var timelinePinchPreparedTotalFrames: Int {
        lastPresentedTotalFrames
    }

    var timelinePinchIsCommitMaterializationReady: Bool {
        timelinePinchCommitMaterializationReady
    }

    func beginTimelinePinchPresentation() {
        if timelinePinchBaseContentWidth == nil {
            timelinePinchBaseContentWidth = contentWidth
            timelinePinchScaleX = 1
            timelinePinchRequestedScaleX = 1
            timelinePinchLastAppliedScaleX = 1
        } else {
            // A preceding release is still represented by this same retained
            // page. Preserve its composed transform so the next gesture starts
            // from the pixels already on screen instead of snapping backward.
            timelinePinchRequestedScaleX = timelinePinchScaleX
            timelinePinchLastAppliedScaleX = timelinePinchScaleX
        }
        timelinePinchExpectedCommittedContentWidth = nil
        timelinePinchCommittedProjectFrame = nil
        timelinePinchCommitMaterializationReady = false
        // IMPORTANT!! Subtitle and clip-chrome pages contain rasterized
        // SwiftUI glyphs and boundary controls. Scaling either page stretches
        // text/arrows and leaves the cut-delete control behind. Hide only the
        // page that has a sibling vector replacement; ruler/waveform remain
        // visible in their separate retained page.
        if usesVectorPinchReplacement {
            contentController.view.layer.opacity = 0
        }
        applyLayerTranslation(route: .liveCALayer)
    }

    func applyTimelinePinchPresentation(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        guard timelinePinchBaseContentWidth != nil else {
            beginTimelinePinchPresentation()
            return applyTimelinePinchPresentation(
                scaleX: scaleX,
                projectFrame: projectFrame
            )
        }
        let resolvedScaleX =
            TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        let resolvedProjectFrame = min(
            max(0, projectFrame),
            max(1, lastPresentedTotalFrames)
        )
        let frameTransform = TimelineFrameXTransform(
            contentWidth: max(1, contentWidth),
            totalFrames: max(1, lastPresentedTotalFrames)
        )
        // IMPORTANT!! This callback frame is the single truth for every lane.
        // Re-center each retained page from that exact integer before its GPU
        // zoom so independently timed render clocks cannot leave waveform and
        // subtitle geometry one project frame apart.
        appliedContentOffsetX =
            FixedCenterPlayheadScrollPolicy.playheadX(
                viewportWidth: max(1, viewportWidth)
            )
            - frameTransform.contentX(forFrame: resolvedProjectFrame)
        lastPresentedProjectFrame = resolvedProjectFrame
        timelinePinchRequestedScaleX = resolvedScaleX
        timelinePinchScaleX =
            usesVectorPinchReplacement ? 1 : resolvedScaleX
        timelinePinchLastAppliedScaleX = resolvedScaleX
        applyLayerTranslation(route: .liveCALayer)
    }

    func finishTimelinePinchPresentation(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        applyTimelinePinchPresentation(
            scaleX: scaleX,
            projectFrame: projectFrame
        )
        let baseContentWidth = timelinePinchBaseContentWidth ?? contentWidth
        timelinePinchExpectedCommittedContentWidth =
            TimelinePinchCommitMaterializationPolicy.expectedContentWidth(
                baseContentWidth: baseContentWidth,
                scaleX: timelinePinchRequestedScaleX
            )
        timelinePinchCommittedProjectFrame = max(0, projectFrame)
        timelinePinchCommitMaterializationReady = false
    }

    func commitTimelinePinchMaterializedPresentation() {
        guard timelinePinchCommitMaterializationReady,
              let committedProjectFrame =
                  timelinePinchCommittedProjectFrame else {
            return
        }
        let resolvedProjectFrame = min(
            max(0, committedProjectFrame),
            max(1, lastPresentedTotalFrames)
        )
        let frameTransform = TimelineFrameXTransform(
            contentWidth: max(1, contentWidth),
            totalFrames: max(1, lastPresentedTotalFrames)
        )
        timelinePinchScaleX = 1
        timelinePinchRequestedScaleX = 1
        timelinePinchLastAppliedScaleX = 1
        timelinePinchBaseContentWidth = nil
        timelinePinchExpectedCommittedContentWidth = nil
        appliedContentOffsetX =
            FixedCenterPlayheadScrollPolicy.playheadX(
                viewportWidth: max(1, viewportWidth)
            )
            - frameTransform.contentX(forFrame: resolvedProjectFrame)
        lastPresentedProjectFrame = resolvedProjectFrame
        applyLayerTranslation(route: transformRoute)
        restoreVectorReplacementPageVisibility()
        timelinePinchCommittedProjectFrame = nil
        timelinePinchCommitMaterializationReady = false
    }

    func cancelTimelinePinchPresentation() {
        timelinePinchScaleX = 1
        timelinePinchRequestedScaleX = 1
        timelinePinchLastAppliedScaleX = 1
        timelinePinchBaseContentWidth = nil
        timelinePinchExpectedCommittedContentWidth = nil
        timelinePinchCommittedProjectFrame = nil
        timelinePinchCommitMaterializationReady = false
        restoreVectorReplacementPageVisibility()
        applyLayerTranslation(route: transformRoute)
    }

    private var usesVectorPinchReplacement: Bool {
        if surfaceRole == "subtitle_frame_track" {
            return TimelineSegmentSurfaceLayerPolicy.isEnabled
        }
        return surfaceRole == "waveform_clip_overlay"
    }

    private func restoreVectorReplacementPageVisibility() {
        guard usesVectorPinchReplacement else { return }
        let ownsTransaction = !TimelinePinchSurfaceCoordinator.shared
            .isApplyingCoordinatedLayerTransaction
        if ownsTransaction {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        contentController.view.layer.opacity = 1
        if ownsTransaction {
            CATransaction.commit()
        }
    }
}

#if DEBUG
extension TimelineRetainedContentHostingController: TimelineRetainedContentPresentationSource {
    var retainedContentPresentationSnapshot: TimelineRetainedContentPresentationSnapshot {
        TimelineRetainedContentPresentationSnapshot(
            sampleCount: diagnosticSampleCount,
            appliedFrame: diagnosticAppliedFrame,
            appliedOffsetX: appliedContentOffsetX.isFinite ? appliedContentOffsetX : 0,
            requestedOffsetX: diagnosticRequestedOffsetX,
            layerOffsetX: diagnosticLayerOffsetX,
            reverseDirectionCount: diagnosticReverseDirectionCount,
            layerMismatchCount: diagnosticLayerMismatchCount,
            appliedInputPresentationGeneration:
                diagnosticAppliedInputPresentationGeneration,
            liveTickCallCount: diagnosticLiveTickCallCount,
            liveTransformCount: diagnosticLiveTransformCount,
            settleTransformCount: diagnosticSettleTransformCount,
            unchangedOffsetSkipCount: diagnosticUnchangedOffsetSkipCount,
            pinchSuppressedTickCount: diagnosticLiveTickPinchSuppressedCount
        )
    }
}
#endif

extension TimelineContentTranslationDriver {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \TimelineContentTranslationDriver.contentOffsetX,
            \TimelineContentTranslationDriver._contentOffsetX
        ]
    }
}

extension TimelineRetainedPageResolutionOwner {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \TimelineRetainedPageResolutionOwner.publishedGeneration,
            \TimelineRetainedPageResolutionOwner._publishedGeneration
        ]
    }
}
