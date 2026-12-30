import Combine
import SwiftUI
import UIKit
import QuartzCore
import TaptionCoreEngine

private struct TimelineTrimClockKey: EnvironmentKey {
    static let defaultValue = NLETrimClock.identity
}

private struct TimelineTrimPeaksKey: EnvironmentKey {
    static let defaultValue: @MainActor @Sendable (String) -> [Float] = { _ in [] }
}

extension EnvironmentValues {
    var nleTrimClock: NLETrimClock {
        get { self[TimelineTrimClockKey.self] }
        set { self[TimelineTrimClockKey.self] = newValue }
    }
    var nleTrimPeaks: @MainActor @Sendable (String) -> [Float] {
        get { self[TimelineTrimPeaksKey.self] }
        set { self[TimelineTrimPeaksKey.self] = newValue }
    }
}

private struct ClipEditPresentationCoordinatorKey: EnvironmentKey {
    static let defaultValue: SubtitleTimelineCommittedPresentationCoordinator? = nil
}

extension EnvironmentValues {
    var clipEditPresentationCoordinator: SubtitleTimelineCommittedPresentationCoordinator? {
        get { self[ClipEditPresentationCoordinatorKey.self] }
        set { self[ClipEditPresentationCoordinatorKey.self] = newValue }
    }
}

/// The one scalar frame ↔ content-space mapping shared by every timeline lane.
///
/// The mapping is linear and therefore needs only two scales. It never
/// materializes a per-frame coordinate table, and scroll offset remains a
/// separate viewport concern so panning cannot invalidate it.
nonisolated struct TimelineFrameXTransform: Equatable, Sendable {
    private let packaged: TaptionCoreEngine.PackagedTimelineFrameXTransform
    private let clock: NLETrimClock

    let contentWidth: CGFloat
    let totalFrames: Int

    init(contentWidth: CGFloat, totalFrames: Int, clock: NLETrimClock = .identity) {
        self.clock = clock
        packaged = .init(
            contentWidth: contentWidth,
            totalFrames: totalFrames + clock.omittedCount
        )
        self.contentWidth = packaged.contentWidth
        self.totalFrames = max(1, totalFrames)
    }

    var pointsPerFrame: CGFloat { packaged.pointsPerFrame }

    func contentX(forFrame frame: Int) -> CGFloat {
        packaged.contentX(forFrame: clock.visual(frame))
    }

    func contentX(forFrame frame: Double) -> CGFloat {
        packaged.contentX(forFrame: clock.visualPosition(frame))
    }

    func endX(forFrame frame: Int) -> CGFloat {
        packaged.contentX(forFrame: clock.visual(frame, end: true))
    }

    func normalizedPosition(forFrame frame: Int) -> Double {
        packaged.normalizedPosition(forFrame: clock.visual(frame))
    }

    func unclampedContentX(forFrame frame: Int) -> CGFloat {
        packaged.unclampedContentX(forFrame: clock.visual(frame))
    }

    func contentFrame(
        atContentX contentX: CGFloat,
        rounding rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero
    ) -> Int {
        clock.media(packaged.contentFrame(atContentX: contentX, rounding: rule))
    }

    func viewportFrame(
        atViewportX viewportX: CGFloat,
        contentOffsetX: CGFloat,
        rounding rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero
    ) -> Int {
        clock.media(packaged.viewportFrame(
            atViewportX: viewportX,
            contentOffsetX: contentOffsetX,
            rounding: rule
        ))
    }

    func contentDelta(forFrameDelta frameDelta: Int) -> CGFloat {
        packaged.contentDelta(forFrameDelta: frameDelta)
    }

    func frameDelta(forContentDelta contentDelta: CGFloat) -> CGFloat {
        packaged.frameDelta(forContentDelta: contentDelta)
    }
}

struct TimelineFrameXCoordinateCache: Sendable {
    struct Signature: Equatable, Sendable {
        let contentWidthMillis: Int64
        let totalFrames: Int
        let displayScaleMillis: Int64

        init(contentWidth: CGFloat, totalFrames: Int, displayScale: CGFloat) {
            let safeContentWidth = contentWidth.isFinite ? contentWidth : 0
            let safeDisplayScale = displayScale.isFinite ? displayScale : 0
            contentWidthMillis = Int64((Double(safeContentWidth) * 1_000).rounded())
            self.totalFrames = max(1, totalFrames)
            displayScaleMillis = Int64((Double(max(0, safeDisplayScale)) * 1_000).rounded())
        }
    }

    let signature: Signature
    private let transform: TimelineFrameXTransform

    init(contentWidth: CGFloat, totalFrames: Int, displayScale: CGFloat = 0) {
        let resolvedTotalFrames = max(1, totalFrames)
        let safeContentWidth = max(1, contentWidth.isFinite ? contentWidth : 1)
        let safeDisplayScale = displayScale.isFinite ? max(0, displayScale) : 0
        signature = Signature(
            contentWidth: safeContentWidth,
            totalFrames: resolvedTotalFrames,
            displayScale: safeDisplayScale
        )
        // The frame → content-X mapping is exactly linear
        // (`contentWidth * frame / totalFrames`), so it is stored as two scalars
        // and evaluated analytically in O(1) rather than materializing an
        // O(totalFrames) coordinate table. This keeps every cache rebuild cheap
        // even when a zoom/pan changes `contentWidth` on a full-timeline (0%
        // zoom) viewport, where the old table was rebuilt in full per change.
        transform = TimelineFrameXTransform(
            contentWidth: safeContentWidth,
            totalFrames: resolvedTotalFrames
        )
    }

    var coordinateCount: Int {
        transform.totalFrames + 1
    }

    func matches(contentWidth: CGFloat, totalFrames: Int, displayScale: CGFloat = 0) -> Bool {
        signature == Signature(
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            displayScale: displayScale
        )
    }

    func contentX(forFrame frame: Int) -> CGFloat {
        transform.contentX(forFrame: frame)
    }

    func contentFrame(atContentX contentX: CGFloat) -> Int {
        transform.contentFrame(atContentX: contentX)
    }

    func viewportFrame(atViewportX viewportX: CGFloat, contentOffsetX: CGFloat) -> Int {
        transform.viewportFrame(
            atViewportX: viewportX,
            contentOffsetX: contentOffsetX
        )
    }

    func matchesTimeline(contentWidth: CGFloat, totalFrames: Int) -> Bool {
        let candidate = Signature(
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            displayScale: 0
        )
        return signature.contentWidthMillis == candidate.contentWidthMillis
            && signature.totalFrames == candidate.totalFrames
    }

    func contentX(forFrame frame: Double) -> CGFloat {
        transform.contentX(forFrame: frame)
    }

    func screenX(forFrame frame: Int, contentOffsetX: CGFloat, displayScale: CGFloat = 0) -> CGFloat {
        let rawX = contentX(forFrame: frame) + contentOffsetX
        return Self.pixelAligned(rawX, displayScale: displayScale)
    }

    func screenX(forFrame frame: Double, contentOffsetX: CGFloat, displayScale: CGFloat = 0) -> CGFloat {
        let rawX = contentX(forFrame: frame) + contentOffsetX
        return Self.pixelAligned(rawX, displayScale: displayScale)
    }

    private static func pixelAligned(_ value: CGFloat, displayScale: CGFloat) -> CGFloat {
        guard displayScale.isFinite, displayScale > 0 else { return value }
        return (value * displayScale).rounded() / displayScale
    }
}

struct TimelineFrameXCoordinateCacheStore: Sendable {
    private(set) var currentCache: TimelineFrameXCoordinateCache?
    private(set) var rebuildCount = 0

    mutating func resolve(
        contentWidth: CGFloat,
        totalFrames: Int,
        displayScale: CGFloat = 0
    ) -> TimelineFrameXCoordinateCache {
        if let currentCache,
           currentCache.matches(
               contentWidth: contentWidth,
               totalFrames: totalFrames,
               displayScale: displayScale
           ) {
            return currentCache
        }

        let nextCache = TimelineFrameXCoordinateCache(
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            displayScale: displayScale
        )
        currentCache = nextCache
        rebuildCount += 1
        return nextCache
    }

    mutating func invalidate() {
        currentCache = nil
    }
}

nonisolated enum TimelineFrameXCoordinateCachePolicy {
    static func shouldResolveCache(viewportWidth: CGFloat, totalFrames: Int) -> Bool {
        viewportWidth.isFinite && viewportWidth > 1 && totalFrames > 1
    }
}

nonisolated enum TimelineFrameXCacheDiagnosticPolicy {
    static let minimumInterval: TimeInterval = 0.25

    static func shouldLog(
        lastUptime: TimeInterval?,
        now: TimeInterval,
        isFirstRender: Bool,
        changesProjectTruth: Bool
    ) -> Bool {
        if isFirstRender || changesProjectTruth {
            return true
        }
        guard now.isFinite else { return false }
        guard let lastUptime, lastUptime.isFinite else { return true }
        return now - lastUptime >= minimumInterval
    }
}

@MainActor
final class TimelineFrameXCoordinateCacheOwner: ObservableObject {
    private var store = TimelineFrameXCoordinateCacheStore()
    private static var probeGeneration = 0
    private var lastProbeUptime: TimeInterval?

    // Monotonic across surfaces so interleaving between them is readable.
    private static func nextProbeGeneration() -> Int {
        probeGeneration += 1
        return probeGeneration
    }

    func resolve(
        contentWidth: CGFloat,
        totalFrames: Int,
        displayScale: CGFloat = 0,
        isPlaying: Bool = false,
        surfaceRole: String,
        // Width-oscillation probe: contentWidth is always
        // zoomState.contentWidth(fitting: viewportWidth), so an oscillating
        // result must come from an oscillating input. Carry the inputs so a
        // single session separates a bad viewport measurement from a bad zoom
        // scale from a clamp.
        widthSource: String = "unspecified",
        fittingViewportWidth: CGFloat = -1,
        zoomScale: Double = -1,
        isFitToView: Bool? = nil
    ) -> TimelineFrameXCoordinateCache {
        let previousSignature = store.currentCache?.signature
        let previousRebuildCount = store.rebuildCount
        let cache = store.resolve(
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            displayScale: displayScale
        )
        if store.rebuildCount != previousRebuildCount {
            let reason = previousRebuildCount == 0 ? "first_render" : "signature_changed"
            guard isPlaying || reason != "first_render" else {
                return cache
            }
            let now = ProcessInfo.processInfo.systemUptime
            guard TimelineFrameXCacheDiagnosticPolicy.shouldLog(
                lastUptime: lastProbeUptime,
                now: now,
                isFirstRender: reason == "first_render",
                changesProjectTruth:
                    previousSignature?.totalFrames != cache.signature.totalFrames
            ) else {
                return cache
            }
            lastProbeUptime = now
            let mappingChangeAxis = Self.mappingChangeAxis(
                previous: previousSignature,
                current: cache.signature
            )
            AutomationLogger.shared.log(
                "timeline_frame_x_cache_rebuild",
                fields: [
                    "content_width": .double(Self.round2(Double(contentWidth))),
                    "total_frames": .int(max(1, totalFrames)),
                    "display_scale": .double(Self.round2(Double(displayScale))),
                    "rebuild_count": .int(store.rebuildCount),
                    "is_playing": .bool(isPlaying),
                    "reason": .string(reason),
                    // Which frame→content-x mapping input changed. The mapping
                    // (content_width * frame / total_frames) is independent of
                    // the scroll/content offset, so a rebuild is never caused by
                    // scrolling — this attributes each one to a genuine zoom
                    // (content_width), a project change (total_frames), or a
                    // display-scale change.
                    "mapping_change_axis": .string(mappingChangeAxis),
                    "surface_role": .string(surfaceRole),
                    "probe_width_source": .string(widthSource),
                    "probe_fitting_viewport_width": .double(Self.round2(Double(fittingViewportWidth))),
                    "probe_zoom_scale": .double(Self.round2(zoomScale)),
                    "probe_is_fit_to_view": .string(isFitToView.map { $0 ? "true" : "false" } ?? "unknown"),
                    "probe_generation": .int(Self.nextProbeGeneration())
                ]
            )
        }
        return cache
    }

    private static func mappingChangeAxis(
        previous: TimelineFrameXCoordinateCache.Signature?,
        current: TimelineFrameXCoordinateCache.Signature
    ) -> String {
        guard let previous else { return "first_render" }
        var axes: [String] = []
        if previous.contentWidthMillis != current.contentWidthMillis { axes.append("content_width") }
        if previous.totalFrames != current.totalFrames { axes.append("total_frames") }
        if previous.displayScaleMillis != current.displayScaleMillis { axes.append("display_scale") }
        return axes.isEmpty ? "none" : axes.joined(separator: "+")
    }

    var rebuildCount: Int {
        store.rebuildCount
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

struct TimelineViewportFrameGeometry: Equatable, Sendable {
    let contentWidth: CGFloat
    let contentOffsetX: CGFloat
    let totalFrames: Int
    private let transform: TimelineFrameXTransform

    init(contentWidth: CGFloat, contentOffsetX: CGFloat, totalFrames: Int, clock: NLETrimClock = .identity) {
        self.contentWidth = contentWidth
        self.contentOffsetX = contentOffsetX
        self.totalFrames = max(1, totalFrames)
        transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: self.totalFrames, clock: clock
        )
    }

    func xPosition(frame: Int) -> CGFloat {
        transform.contentX(forFrame: frame)
    }

    func endX(frame: Int) -> CGFloat {
        transform.endX(forFrame: frame)
    }

    func viewportX(frame: Int) -> CGFloat {
        xPosition(frame: frame) + contentOffsetX
    }

    func frame(atViewportX viewportX: CGFloat) -> Int {
        transform.viewportFrame(
            atViewportX: viewportX,
            contentOffsetX: contentOffsetX
        )
    }
}

struct TimelineViewportLayout: Equatable, Sendable {
    var trimClock = NLETrimClock.identity
    let viewportWidth: CGFloat
    let contentWidth: CGFloat
    let contentOffsetX: CGFloat
    let playheadContentX: CGFloat
    let playheadScreenX: CGFloat
    let isPlayheadVisible: Bool
    let retainedPageResolution: TimelineRetainedContentLayerResolution?
    private let frameXCache: TimelineFrameXCoordinateCache?

    init(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        contentOffsetX: CGFloat,
        playheadContentX: CGFloat,
        playheadScreenX: CGFloat,
        isPlayheadVisible: Bool,
        retainedPageResolution: TimelineRetainedContentLayerResolution? = nil,
        frameXCache: TimelineFrameXCoordinateCache? = nil
    ) {
        self.viewportWidth = viewportWidth
        self.contentWidth = contentWidth
        self.contentOffsetX = contentOffsetX
        self.playheadContentX = playheadContentX
        self.playheadScreenX = playheadScreenX
        self.isPlayheadVisible = isPlayheadVisible
        self.retainedPageResolution = retainedPageResolution
        self.frameXCache = frameXCache
    }

    static func == (lhs: TimelineViewportLayout, rhs: TimelineViewportLayout) -> Bool {
        lhs.trimClock == rhs.trimClock && lhs.viewportWidth == rhs.viewportWidth
            && lhs.contentWidth == rhs.contentWidth
            && lhs.contentOffsetX == rhs.contentOffsetX
            && lhs.playheadContentX == rhs.playheadContentX
            && lhs.playheadScreenX == rhs.playheadScreenX
            && lhs.isPlayheadVisible == rhs.isPlayheadVisible
            && lhs.retainedPageResolution == rhs.retainedPageResolution
    }

    static func make(
        viewportWidth: CGFloat,
        currentFrame: Int,
        totalFrames: Int,
        zoomState: TimelineZoomState,
        displayScale: CGFloat = 0,
        frameXCache: TimelineFrameXCoordinateCache? = nil
    ) -> TimelineViewportLayout {
        make(
            viewportWidth: viewportWidth,
            playheadFrame: Double(currentFrame),
            totalFrames: totalFrames,
            zoomState: zoomState,
            displayScale: displayScale,
            frameXCache: frameXCache
        )
    }

    static func make(
        viewportWidth: CGFloat,
        playheadFrame: Double,
        totalFrames: Int,
        zoomState: TimelineZoomState,
        displayScale: CGFloat = 0,
        frameXCache: TimelineFrameXCoordinateCache? = nil
    ) -> TimelineViewportLayout {
        let trace = TimelineDragPerformanceTrace.begin("viewport_layout_make")
        defer {
            TimelineDragPerformanceTrace.end(
                trace,
                fields: [
                    "viewport_width": .double(Double(viewportWidth)),
                    "total_frames": .int(totalFrames),
                    "zoom_scale": .double(zoomState.scale)
                ]
            )
        }
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedTotalFrames = max(1, totalFrames)
        let contentWidth = zoomState.contentWidth(fitting: resolvedViewportWidth)
        let finiteFrame = playheadFrame.isFinite ? playheadFrame : 0
        let clampedFrame = min(max(0, finiteFrame), Double(resolvedTotalFrames))
        let matchingFrameXCache = frameXCache?.matches(
            contentWidth: contentWidth,
            totalFrames: resolvedTotalFrames,
            displayScale: displayScale
        ) == true ? frameXCache : nil
        let frameXTransform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: resolvedTotalFrames
        )
        let playheadContentX = matchingFrameXCache?.contentX(forFrame: clampedFrame)
            ?? frameXTransform.contentX(forFrame: clampedFrame)

        // Product invariant: every layout is derived from the retained project
        // frame and the one shared viewport-center X.
        let playheadScreenX = pixelAligned(
            FixedCenterPlayheadScrollPolicy.playheadX(viewportWidth: resolvedViewportWidth),
            displayScale: displayScale
        )
        return TimelineViewportLayout(
            viewportWidth: resolvedViewportWidth,
            contentWidth: contentWidth,
            contentOffsetX: pixelAligned(
                playheadScreenX - playheadContentX,
                displayScale: displayScale
            ),
            playheadContentX: playheadContentX,
            playheadScreenX: playheadScreenX,
            isPlayheadVisible: true,
            frameXCache: matchingFrameXCache
        )
    }

    static func pixelAligned(
        _ value: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        guard value.isFinite else { return 0 }
        let scale = max(0, displayScale)
        guard scale >= 1 else { return value }
        return (value * scale).rounded() / scale
    }

    func withRetainedPageResolution(
        _ resolution: TimelineRetainedContentLayerResolution
    ) -> TimelineViewportLayout {
        TimelineViewportLayout(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            playheadContentX: playheadContentX,
            playheadScreenX: playheadScreenX,
            isPlayheadVisible: isPlayheadVisible,
            retainedPageResolution: resolution,
            frameXCache: frameXCache
        )
    }

    func xPosition(frame: Int, totalFrames: Int) -> CGFloat {
        contentX(frame: frame, totalFrames: totalFrames)
    }

    func viewportX(frame: Int, totalFrames: Int) -> CGFloat {
        contentX(frame: frame, totalFrames: totalFrames) + contentOffsetX
    }

    func contentX(frame: Int, totalFrames: Int) -> CGFloat {
        let resolvedTotalFrames = max(1, totalFrames)
        if trimClock.isIdentity, let frameXCache,
           frameXCache.matchesTimeline(
            contentWidth: contentWidth,
            totalFrames: resolvedTotalFrames
           ) {
            return frameXCache.contentX(forFrame: frame)
        }
        return frameGeometry(totalFrames: totalFrames).xPosition(frame: frame)
    }

    func frame(atViewportX viewportX: CGFloat, totalFrames: Int) -> Int {
        let resolvedTotalFrames = max(1, totalFrames)
        if trimClock.isIdentity, let frameXCache,
           frameXCache.matchesTimeline(
            contentWidth: contentWidth,
            totalFrames: resolvedTotalFrames
           ) {
            return frameXCache.viewportFrame(
                atViewportX: viewportX,
                contentOffsetX: contentOffsetX
            )
        }
        return frameGeometry(totalFrames: totalFrames).frame(atViewportX: viewportX)
    }

    func frameGeometry(totalFrames: Int) -> TimelineViewportFrameGeometry {
        TimelineViewportFrameGeometry(
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            totalFrames: totalFrames, clock: trimClock
        )
    }

    func visibleTimeRange(duration: TimeInterval) -> ClosedRange<TimeInterval> {
        let safeDuration = max(0, duration)
        guard safeDuration > 0, contentWidth > 0 else {
            return 0...0
        }
        let visibleLeft = -contentOffsetX
        let visibleRight = visibleLeft + viewportWidth
        let start = safeDuration * Double(visibleLeft / contentWidth)
        let end = safeDuration * Double(visibleRight / contentWidth)
        return start...end
    }

    func visibleFrameRange(totalFrames: Int) -> ClosedRange<Int> {
        let resolvedTotalFrames = max(1, totalFrames)
        guard contentWidth > 0 else {
            return 0...resolvedTotalFrames
        }
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: resolvedTotalFrames, clock: trimClock
        )
        let visibleLeft = -contentOffsetX
        let visibleRight = visibleLeft + viewportWidth
        let lower = transform.contentFrame(
            atContentX: visibleLeft,
            rounding: .down
        )
        let upper = transform.contentFrame(
            atContentX: visibleRight,
            rounding: .up
        )
        return lower...upper
    }
}

enum TimelineViewportScrubPriority {
    case simultaneous
    case highPriority
}

private struct TimelineViewportContentInvalidationKey: Hashable {
    let base: AnyHashable
    let viewportWidthPixels: Int64
    let viewportHeightPixels: Int64
    let contentWidthPixels: Int64
    let totalFrames: Int

    init(
        base: AnyHashable,
        layout: TimelineViewportLayout,
        size: CGSize,
        totalFrames: Int,
        displayScale: CGFloat
    ) {
        self.base = base
        viewportWidthPixels = Self.quantized(size.width, displayScale: displayScale)
        viewportHeightPixels = Self.quantized(size.height, displayScale: displayScale)
        contentWidthPixels = Self.quantized(layout.contentWidth, displayScale: displayScale)
        self.totalFrames = max(1, totalFrames)
    }

    private static func quantized(_ value: CGFloat, displayScale: CGFloat) -> Int64 {
        guard value.isFinite else { return 0 }
        let resolvedScale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        return Int64((Double(value) * Double(resolvedScale)).rounded())
    }
}

@MainActor
private final class TimelinePlaybackRenderClock:
    ObservableObject,
    SceneDisplayRefreshClient
{
    @Published private var interpolatedTime: TimeInterval = 0

    private var refreshCoordinator: SceneDisplayRefreshCoordinator?
    private var hasRefreshLease = false
    private var availableDisplayFPS = PlaybackRefreshClock.fallbackDisplayFPS
    private var preferredDisplayFPS = PlaybackRefreshClock.fallbackDisplayFPS
    private var lastRefreshTargetTimestamp: CFTimeInterval = 0
    private var anchorTime: TimeInterval = 0
    private var anchorUptime: CFTimeInterval = 0
    private var duration: TimeInterval = 0
    private var fps: Double = 30
    private var hasAnchor = false
    private var lastSyncSignature: SyncSignature?
    private let maximumPredictionLead: TimeInterval = 0.25
    private var minimumPublishTimeDelta = TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta
    private var playbackTickSkipCount = 0
    private var playbackTickDispatchCount = 0
    private var playbackSourceSyncSkipCount = 0
    private var lastPlaybackTickBudgetLogUptime: TimeInterval = 0
    private var playbackVSyncFrameTiming = PlaybackVSyncFrameTimingAccumulator()
    private var diagnosticsSurfaceRole = "timeline_viewport_canvas"
    private var diagnosticsZoomScale: Double = 1
    private var diagnosticsViewportWidth: CGFloat = 0
    private var diagnosticsContentWidth: CGFloat = 0
    private var diagnosticsFollowsPlaybackCentered = false

    init(refreshCoordinator: SceneDisplayRefreshCoordinator? = nil) {
        self.refreshCoordinator = refreshCoordinator
    }

    private enum InterpolatedTimeUpdateSource: Equatable {
        case sync
        case displayLink
    }

    private struct SyncSignature: Equatable {
        let anchorTimeMicros: Int64
        let durationMicros: Int64
        let fpsMilliframe: Int64
        let totalFrames: Int
        let isPlaying: Bool

        init(anchorTime: TimeInterval, duration: TimeInterval, fps: Double, totalFrames: Int, isPlaying: Bool) {
            anchorTimeMicros = Int64((anchorTime * 1_000_000).rounded())
            durationMicros = Int64((duration * 1_000_000).rounded())
            fpsMilliframe = Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
            self.totalFrames = totalFrames
            self.isPlaying = isPlaying
        }

        func matchesPlaybackStructure(duration: TimeInterval, fps: Double, totalFrames: Int, isPlaying: Bool) -> Bool {
            durationMicros == Int64((duration * 1_000_000).rounded())
                && fpsMilliframe == Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
                && self.totalFrames == totalFrames
                && self.isPlaying == isPlaying
        }
    }

    func configure(
        displayFPS: Int,
        minimumPublishTimeDelta: TimeInterval = TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta,
        zoomScale: Double = 1,
        viewportWidth: CGFloat = 0,
        contentWidth: CGFloat = 0,
        followsPlaybackCentered: Bool = false,
        surfaceRole: String = "timeline_viewport_canvas"
    ) {
        availableDisplayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        diagnosticsZoomScale = zoomScale.isFinite ? zoomScale : 1
        diagnosticsViewportWidth = viewportWidth.isFinite ? viewportWidth : 0
        diagnosticsContentWidth = contentWidth.isFinite ? contentWidth : 0
        diagnosticsFollowsPlaybackCentered = followsPlaybackCentered
        diagnosticsSurfaceRole = surfaceRole
        if minimumPublishTimeDelta.isFinite, minimumPublishTimeDelta > 0 {
            self.minimumPublishTimeDelta = max(
                TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta,
                minimumPublishTimeDelta
            )
        }
        updatePreferredDisplayFPS()
    }

    func sync(videoState: VideoPresentationState, totalFrames: Int, isPlaying: Bool) {
        let resolvedFPS = FrameClockSync.normalizeFPS(videoState.normalizedFPS)
        let resolvedTotalFrames = max(1, totalFrames)
        let frameDuration = FrameClockSync.time(for: resolvedTotalFrames, fps: resolvedFPS)
        let resolvedDuration = max(0, max(videoState.duration, frameDuration))
        let resolvedAnchorTime = min(max(0, videoState.currentTime), resolvedDuration)
        let signature = SyncSignature(
            anchorTime: resolvedAnchorTime,
            duration: resolvedDuration,
            fps: resolvedFPS,
            totalFrames: resolvedTotalFrames,
            isPlaying: isPlaying
        )

        if hasAnchor,
           let lastSyncSignature,
           lastSyncSignature.matchesPlaybackStructure(
                duration: resolvedDuration,
                fps: resolvedFPS,
                totalFrames: resolvedTotalFrames,
                isPlaying: isPlaying
           ),
           TimelinePlaybackRenderClockPublishPolicy.shouldSkipPlaybackAnchorSync(
                previousAnchorTime: anchorTime,
                nextAnchorTime: resolvedAnchorTime,
                duration: resolvedDuration,
                minimumPublishTimeDelta: minimumPublishTimeDelta,
                isPlaying: isPlaying
           ) {
            playbackSourceSyncSkipCount += 1
            recordPlaybackTickCoalescingBudgetIfNeeded(
                now: ProcessInfo.processInfo.systemUptime,
                threshold: max(
                    TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta,
                    minimumPublishTimeDelta
                )
            )
            start()
            return
        }

        if hasAnchor, signature == lastSyncSignature {
            if isPlaying, resolvedTotalFrames > 0, resolvedDuration > 0 {
                start()
            } else {
                stopRefreshLease()
            }
            return
        }

        fps = resolvedFPS
        updatePreferredDisplayFPS()
        duration = resolvedDuration
        anchorTime = resolvedAnchorTime
        anchorUptime = CACurrentMediaTime()
        hasAnchor = true
        lastSyncSignature = signature
        updateInterpolatedTime(anchorTime, source: .sync, now: ProcessInfo.processInfo.systemUptime)

        if isPlaying, resolvedTotalFrames > 0, duration > 0 {
            start()
        } else {
            stopRefreshLease()
        }
    }

    func stop() {
        stopRefreshLease()
        hasAnchor = false
        lastSyncSignature = nil
    }

    func renderFrame(fallbackFrame: Int, totalFrames: Int, isPlaying: Bool) -> Double {
        let resolvedTotalFrames = max(1, totalFrames)
        guard isPlaying, hasAnchor else {
            return Double(FrameClockSync.clampedFrame(fallbackFrame, totalFrames: resolvedTotalFrames))
        }
        let frame = FrameTimeQuantizer.continuousFrameValue(
            for: interpolatedTime,
            fps: fps
        )
        guard frame.isFinite else {
            return Double(FrameClockSync.clampedFrame(fallbackFrame, totalFrames: resolvedTotalFrames))
        }
        return min(max(0, frame), Double(resolvedTotalFrames))
    }

    private func updatePreferredDisplayFPS() {
        let resolvedFPS = TimelinePlaybackRenderClockPublishPolicy.swiftUIContentPublishFPS(
            displayFPS: availableDisplayFPS,
            sourceFPS: fps
        )
        guard preferredDisplayFPS != resolvedFPS else { return }
        preferredDisplayFPS = resolvedFPS
    }

    private func start() {
        guard !hasRefreshLease else { return }
        let coordinator = refreshCoordinator
            ?? SceneDisplayRefreshCoordinatorRegistry.shared.coordinator(
                for: .current
            )
        refreshCoordinator = coordinator
        coordinator.acquireContinuousLease(
            reason: .legacyTimelinePlayback,
            client: self
        )
        hasRefreshLease = true
    }

    private func stopRefreshLease() {
        if hasRefreshLease {
            refreshCoordinator?.releaseLease(self)
            hasRefreshLease = false
        }
        lastRefreshTargetTimestamp = 0
        playbackVSyncFrameTiming.reset()
    }

    func sceneDisplayRefreshDidTick(_ tick: SceneDisplayRefreshTick) {
        let minimumInterval = 1.0 / Double(max(1, preferredDisplayFPS))
        if lastRefreshTargetTimestamp > 0,
           tick.targetTimestamp - lastRefreshTargetTimestamp
                < minimumInterval * 0.9 {
            return
        }
        lastRefreshTargetTimestamp = tick.targetTimestamp
        playbackVSyncFrameTiming.record(timestamp: tick.targetTimestamp)
        guard hasAnchor else { return }
        let elapsed = max(0, tick.targetTimestamp - anchorUptime)
        let boundedElapsed = min(elapsed, maximumPredictionLead)
        let nextTime = min(duration, anchorTime + boundedElapsed)
        updateInterpolatedTime(
            nextTime,
            source: .displayLink,
            now: ProcessInfo.processInfo.systemUptime
        )
    }

    private func updateInterpolatedTime(
        _ time: TimeInterval,
        source: InterpolatedTimeUpdateSource,
        now: TimeInterval
    ) {
        let clampedTime = min(max(0, time), duration)
        let threshold = max(TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta, minimumPublishTimeDelta)
        let shouldDispatch = abs(interpolatedTime - clampedTime) >= threshold ||
                clampedTime <= 0 ||
                clampedTime >= duration
        if source == .displayLink {
            if shouldDispatch {
                playbackTickDispatchCount += 1
            } else {
                playbackTickSkipCount += 1
            }
            recordPlaybackTickCoalescingBudgetIfNeeded(
                now: now,
                threshold: threshold
            )
        }
        guard shouldDispatch else { return }
        interpolatedTime = clampedTime
    }

    private func recordPlaybackTickCoalescingBudgetIfNeeded(
        now: TimeInterval,
        threshold: TimeInterval
    ) {
        guard now.isFinite else { return }
        guard playbackTickSkipCount > 0 || playbackTickDispatchCount > 0 || playbackSourceSyncSkipCount > 0 else { return }
        if lastPlaybackTickBudgetLogUptime > 0,
           now - lastPlaybackTickBudgetLogUptime < 1.0 {
            return
        }
        let sampleDuration = lastPlaybackTickBudgetLogUptime > 0
            ? max(0, now - lastPlaybackTickBudgetLogUptime)
            : 0
        lastPlaybackTickBudgetLogUptime = now
        let displayTickCount = max(0, playbackTickSkipCount + playbackTickDispatchCount)
        let displayTickRate = sampleDuration > 0
            ? Double(displayTickCount) / sampleDuration
            : Double(preferredDisplayFPS)
        let visualPublishRate = sampleDuration > 0
            ? Double(max(0, playbackTickDispatchCount)) / sampleDuration
            : 0
        let observedSkipRatio = displayTickCount > 0
            ? Double(max(0, playbackTickSkipCount)) / Double(displayTickCount)
            : 0
        let expectedSkipRatio = TimelinePlaybackRenderClockPublishPolicy.expectedDisplayTickSkipRatio(
            displayTickRateHz: displayTickRate,
            minimumPublishTimeDelta: threshold
        )
        let publishRateCeiling = TimelinePlaybackRenderClockPublishPolicy.visualPublishRateCeiling(
            displayFPS: preferredDisplayFPS,
            minimumPublishTimeDelta: threshold
        )
        let isExpectedDisplaySkip = TimelinePlaybackRenderClockPublishPolicy.isDisplayTickSkipExpected(
            observedSkipRatio: observedSkipRatio,
            displayTickRateHz: displayTickRate,
            minimumPublishTimeDelta: threshold
        )
        let c117OwnerCandidate = threshold < (1.0 / Double(max(1, preferredDisplayFPS)))
            ? "render_clock_high_zoom_publish"
            : "pixel_threshold_coalesced"
        let sourceFrameDelta = TimelinePlaybackRenderClockPublishPolicy.sourceFramePublishDelta(
            fps: fps
        )
        let isC118HighZoomBudgetActive = diagnosticsZoomScale > 1 &&
            threshold >= sourceFrameDelta &&
            sourceFrameDelta > TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta
        let c118OwnerCandidate = isC118HighZoomBudgetActive
            ? "high_zoom_render_clock_budgeted"
            : "not_active"
        let vsyncFrameTiming = playbackVSyncFrameTiming.consumeSnapshot(
            preferredDisplayFPS: preferredDisplayFPS
        )
        var fields: [String: AutomationLogValue] = [
            "surface_role": .string(diagnosticsSurfaceRole),
            "follows_playback_centered": .bool(diagnosticsFollowsPlaybackCentered),
            "is_playback_tick_coalescing_active": .bool(threshold > TimelinePlaybackRenderClockPublishPolicy.minimumTimeDelta),
            "timeline_playback_tick_skip_count": .int(max(0, playbackTickSkipCount + playbackSourceSyncSkipCount)),
            "timeline_playback_tick_dispatch_count": .int(max(0, playbackTickDispatchCount)),
            "timeline_playback_display_tick_skip_count": .int(max(0, playbackTickSkipCount)),
            "timeline_playback_display_tick_dispatch_count": .int(max(0, playbackTickDispatchCount)),
            "timeline_playback_source_sync_skip_count": .int(max(0, playbackSourceSyncSkipCount)),
            "minimum_publish_time_delta_sec": .double(threshold),
            "preferred_display_fps": .int(preferredDisplayFPS),
            "is_c112_tick_scheduler_evidence_active": .bool(true),
            "is_c112_display_tick_skip_expected_by_pixel_threshold": .bool(isExpectedDisplaySkip),
            "c112_tick_budget_sample_duration_ms": .double(sampleDuration * 1_000),
            "c112_display_link_tick_count": .int(displayTickCount),
            "c112_display_link_tick_rate_hz": .double(displayTickRate),
            "c112_visual_publish_rate_hz": .double(visualPublishRate),
            "c112_target_visual_publish_rate_hz": .double(publishRateCeiling),
            "c112_observed_tick_skip_ratio": .double(observedSkipRatio),
            "c112_expected_tick_skip_ratio": .double(expectedSkipRatio),
            "c112_display_tick_interval_ms": .double(1_000 / max(1, Double(preferredDisplayFPS))),
            "c112_publish_delta_target_ms": .double(threshold * 1_000),
            "is_c117_render_clock_surface_evidence_active": .bool(true),
            "c117_timeline_zoom_scale": .double(diagnosticsZoomScale),
            "c117_viewport_width": .double(Self.round2(Double(diagnosticsViewportWidth))),
            "c117_content_width": .double(Self.round2(Double(diagnosticsContentWidth))),
            "c117_render_clock_body_publish_count": .int(max(0, playbackTickDispatchCount)),
            "c117_render_clock_skipped_by_pixel_threshold_count": .int(max(0, playbackTickSkipCount)),
            "c117_render_clock_source_sync_skip_count": .int(max(0, playbackSourceSyncSkipCount)),
            "c117_render_clock_publish_rate_hz": .double(visualPublishRate),
            "c117_compositor_owner_candidate": .string(c117OwnerCandidate),
            "is_c118_high_zoom_render_clock_budget_active": .bool(isC118HighZoomBudgetActive),
            "c118_render_clock_min_publish_delta_ms": .double(threshold * 1_000),
            "c118_render_clock_source_frame_delta_ms": .double(sourceFrameDelta * 1_000),
            "c118_render_clock_target_publish_rate_hz": .double(
                TimelinePlaybackRenderClockPublishPolicy.visualPublishRateCeiling(
                    displayFPS: preferredDisplayFPS,
                    minimumPublishTimeDelta: threshold
                )
            ),
            "c118_render_clock_publish_rate_hz": .double(visualPublishRate),
            "c118_render_clock_owner_candidate": .string(c118OwnerCandidate),
            "status": .string("ok")
        ]
        fields.merge(vsyncFrameTiming.fields) { _, new in new }
        AutomationLogger.shared.log(
            "timeline_playback_tick_coalescing_budget",
            fields: fields
        )
        playbackTickSkipCount = 0
        playbackTickDispatchCount = 0
        playbackSourceSyncSkipCount = 0
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

/// Absolute lane-alignment contract.
///
/// Ruler/waveform/subtitle lanes may have different local SwiftUI containers,
/// but they must project timeline frames through the same viewport width. A
/// caller that owns the complete timeline stack supplies that canonical width;
/// local GeometryReader widths are only a fallback for standalone surfaces.
nonisolated enum TimelineLaneProjectionContract {
    static func resolvedViewportWidth(
        canonicalWidth: CGFloat?,
        localWidth: CGFloat
    ) -> CGFloat {
        if let canonicalWidth,
           canonicalWidth.isFinite,
           canonicalWidth > 0 {
            return max(1, canonicalWidth)
        }
        guard localWidth.isFinite else { return 1 }
        return max(1, localWidth)
    }

    @MainActor static func accessibilityValue(
        layout: TimelineViewportLayout,
        currentFrame: Int,
        totalFrames: Int
    ) -> String {
        let clampedCurrentFrame = FrameClockSync.clampedFrame(
            currentFrame,
            totalFrames: max(totalFrames, 1)
        )
        return [
            "viewport=\(format(layout.viewportWidth))",
            "content=\(format(layout.contentWidth))",
            "offset=\(format(layout.contentOffsetX))",
            "playhead=\(format(layout.playheadScreenX))",
            "frame0=\(format(layout.viewportX(frame: 0, totalFrames: totalFrames)))",
            "frameCurrent=\(format(layout.viewportX(frame: clampedCurrentFrame, totalFrames: totalFrames)))"
        ].joined(separator: ";")
    }

    private static func format(_ value: CGFloat) -> String {
        String(format: "%.3f", Double(value))
    }
}

struct TimelineViewportCanvas<Content: View>: View {
    let videoState: VideoPresentationState
    let totalFrames: Int
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let followsPlaybackCentered: Bool
    /// The ACTUAL player `isPlaying` (rev429). Playback-clock truth is derived
    /// from this, never from the historical `followsPlaybackCentered` flag —
    /// so the fixed-center timeline translates during playback in overview,
    /// fit-to-view, editable and read-only modes alike.
    let isActuallyPlaying: Bool
    let allowsPan: Bool
    let allowsPinch: Bool
    let showsPlayheadMarker: Bool
    let showsPlayheadLine: Bool
    let playheadLineEndY: CGFloat?
    let playheadLineOpacity: CGFloat
    let playheadVisualState: PlayheadVisualState
    let isPlayheadSnapped: Bool
    let scrubGesturePriority: TimelineViewportScrubPriority
    let scrubTouchExclusionRects: (TimelineViewportLayout, CGSize) -> [CGRect]
    /// WAVJMP1129: the live model frame a `.waveformDrag` scrub anchors on.
    let liveScrubAnchorFrame: (() -> Int)?
    /// A short, still touch on the scrub overlay: layout, location, frame.
    let onScrubSurfaceTap: ((TimelineViewportLayout, CGPoint, Int) -> Void)?
    /// A still touch held on the scrub overlay (BUG-014): layout, location, frame.
    let onScrubSurfaceHold: ((TimelineViewportLayout, CGPoint, Int) -> Void)?
    let selectionFocusFrame: Int?
    let selectionFocusToken: String?
    let selectionFollowBehavior: TimelineSelectionFollowBehavior
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: ((Int, Bool) -> Void)?
    let onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    let onPlayheadScrubActivityChanged: ((Bool) -> Void)?
    let onPlayheadLongPress: (() -> Void)?
    let scrubSurface: NLEDragSkimmingSurface
    let activeSubtitleText: String
    @Environment(\.nleTrimClock) private var trimClock
    let usesExpandedTrimFrames: Bool
    let diagnosticSurfaceRole: String
    let canonicalLaneViewportWidth: CGFloat?
    let contentInvalidationID: AnyHashable?
    /// The owning lane's content identity, forwarded verbatim into
    /// `TimelineLiveSurfaceMaterializationIdentity.ownerIdentity`.
    ///
    /// IMPORTANT!! This is the ONLY channel a lane has for "re-host the page
    /// even though the project frame did not move". The subtitle lane carries
    /// its live whole-move suppression set here
    /// (`SubtitleFrameTrackRetainedContentIdentity`), because a gesture that
    /// changes only which segments the retained node replaces moves no other
    /// identity member and would otherwise leave the hosted page frozen with
    /// pre-gesture props for the whole drag.
    let retainedContentIdentity: AnyHashable?
    let content: (TimelineViewportLayout, CGSize) -> Content
    /// A separately retained interactive page for artwork that must be hidden
    /// and replaced by frame-projected vector geometry during pinch. Keeping
    /// it out of the waveform/ruler page lets those base pixels remain visible.
    let retainedOverlaySurfaceRole: String?
    let retainedOverlayContentInvalidationID: AnyHashable?
    let retainedOverlayContent:
        ((TimelineViewportLayout, CGSize) -> AnyView)?
    /// Small stateful preview overlays (for example a trim ghost) must be able
    /// to redraw immediately without waiting for retained-page materialization.
    let foregroundContent:
        ((TimelineViewportLayout, CGSize) -> AnyView)?
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>?
    // Slice-2 spine (dark-flagged): document segments + version feeding the
    // engine snapshot, and the retained segment surface config for the host.
    let spineSegments: [TimelineSnapshot.Segment]
    let spineClips: [TimelineSnapshot.Clip]
    let spineDocumentVersion: UInt64
    let spineCommittedSubtitleRevision: Int?
    let spineCanonicalSubtitleRevision: Int?
    let spineHasTransientSubtitlePresentation: Bool
    /// False only when the low-zoom density presentation intentionally owns
    /// the subtitle lane. A committed document still remains canonical while
    /// the vector block scene stays empty at that zoom.
    let spineSubtitleBlocksPresented: Bool
    let committedSubtitlePresentationCoordinator:
        SubtitleTimelineCommittedPresentationCoordinator?
    let spineSegmentSurface: TimelineSegmentSurfaceLayerConfig?
    let spineClipSurface: TimelineClipSurfaceLayerConfig?
    /// Persistent Metal waveform presentation. It receives the same immutable
    /// scene + per-frame packet as every retained timeline surface.
    let spineWaveformSurface:
        TimelineWaveformGPUSceneConfiguration?
    let onWaveformGPUReadinessChanged: (Bool) -> Void

    @State private var isPlayheadScrubbing = false
    @State private var localPlayheadFrame: Double = 0
    @State private var contentWindowRefreshAnchorFrame: Int?
    /// Diagnostic only (PLHPRB1126): flags a deferred refresh that lands after
    /// a newer committed-frame write. A reference, so it never invalidates.
    @State private var deferredPlayheadWriteProbe = TimelineDeferredPlayheadWriteProbe()
    @StateObject private var playbackRenderClock = TimelinePlaybackRenderClock()
    // Slice-1 spine (owner-approved facade integration): the single engine
    // render clock drives the retained playhead layer when
    // AISS_NLE_RENDER_SPINE is on. The clock never publishes into SwiftUI;
    // ticks mutate the host's CALayer directly.
    //
    // IMPORTANT!! Held through `TimelineRenderClockStore` (an `@StateObject`
    // autoclosure) rather than `@State private var = TimelineRenderClock()`,
    // which re-ran the initializer — and its `NotificationCenter` observer
    // registration plus matching `deinit` removal — on every parent redraw.
    // The store never publishes, so no view update is added. One clock per
    // canvas lifecycle; the per-canvas ownership contract is unchanged.
    @StateObject private var spineRenderClockStore = TimelineRenderClockStore()
    private var spineRenderClock: TimelineRenderClock {
        spineRenderClockStore.clock
    }
    @StateObject private var frameXCacheOwner = TimelineFrameXCoordinateCacheOwner()
    /// The sole retained-page motion stream for this canvas. It arms the shared
    /// settle/capacity hold, while shipping page placement stays symmetric so
    /// a direction remembered from the previous gesture cannot drain the next
    /// gesture's reverse runway.
    @State private var retainedPageRefillDirectionTracker =
        WaveformRetainedPageRefillDirectionTracker()
    @State private var adaptiveRetainedPageCapacityGeneration = 0
    @State private var retainedPageResolutionConsumerID = UUID().uuidString
    @StateObject private var retainedPageResolutionOwner:
        TimelineRetainedPageResolutionOwner
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.clipEditPresentationCoordinator) private var clipEditPresentationCoordinator

    init(
        videoState: VideoPresentationState,
        totalFrames: Int? = nil,
        zoomState: Binding<TimelineZoomState>,
        viewportState: Binding<TimelineViewportState>,
        followsPlaybackCentered: Bool,
        isActuallyPlaying: Bool = false,
        allowsPan: Bool = true,
        allowsPinch: Bool = true,
        showsPlayheadMarker: Bool = true,
        showsPlayheadLine: Bool = true,
        playheadLineEndY: CGFloat? = nil,
        playheadLineOpacity: CGFloat = PlayheadVisualState.playheadLineOpacity,
        playheadVisualState: PlayheadVisualState = .normal,
        isPlayheadSnapped: Bool = false,
        scrubGesturePriority: TimelineViewportScrubPriority = .simultaneous,
        scrubTouchExclusionRects: @escaping (TimelineViewportLayout, CGSize) -> [CGRect] = { _, _ in [] },
        liveScrubAnchorFrame: (() -> Int)? = nil,
        onScrubSurfaceTap: ((TimelineViewportLayout, CGPoint, Int) -> Void)? = nil,
        onScrubSurfaceHold: ((TimelineViewportLayout, CGPoint, Int) -> Void)? = nil,
        selectionFocusFrame: Int? = nil,
        selectionFocusToken: String? = nil,
        selectionFollowBehavior: TimelineSelectionFollowBehavior = .center,
        onUserNavigationStarted: @escaping () -> Void = {},
        onScrubFrame: ((Int, Bool) -> Void)? = nil,
        onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)? = nil,
        onPlayheadScrubActivityChanged: ((Bool) -> Void)? = nil,
        onPlayheadLongPress: (() -> Void)? = nil,
        scrubSurface: NLEDragSkimmingSurface = .globalCanvasDrag,
        activeSubtitleText: String = "",
        diagnosticSurfaceRole: String = "timeline_viewport",
        usesExpandedTrimFrames: Bool = false,
        canonicalLaneViewportWidth: CGFloat? = nil,
        contentInvalidationID: AnyHashable? = nil,
        retainedContentIdentity: AnyHashable? = nil,
        retainedOverlaySurfaceRole: String? = nil,
        retainedOverlayContentInvalidationID: AnyHashable? = nil,
        retainedOverlayContent:
            ((TimelineViewportLayout, CGSize) -> AnyView)? = nil,
        foregroundContent:
            ((TimelineViewportLayout, CGSize) -> AnyView)? = nil,
        playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>? = nil,
        spineSegments: [TimelineSnapshot.Segment] = [],
        spineClips: [TimelineSnapshot.Clip] = [],
        spineDocumentVersion: UInt64 = 0,
        spineCommittedSubtitleRevision: Int? = nil,
        spineCanonicalSubtitleRevision: Int? = nil,
        spineHasTransientSubtitlePresentation: Bool = false,
        spineSubtitleBlocksPresented: Bool = true,
        committedSubtitlePresentationCoordinator:
            SubtitleTimelineCommittedPresentationCoordinator? = nil,
        spineSegmentSurface: TimelineSegmentSurfaceLayerConfig? = nil,
        spineClipSurface: TimelineClipSurfaceLayerConfig? = nil,
        spineWaveformSurface:
            TimelineWaveformGPUSceneConfiguration? = nil,
        onWaveformGPUReadinessChanged:
            @escaping (Bool) -> Void = { _ in },
        @ViewBuilder content: @escaping (TimelineViewportLayout, CGSize) -> Content
    ) {
        let retainedPageResolutionOwner = playTimePublisher.map {
            TimelineRetainedPageResolutionOwnerRegistry.shared.owner(
                for: $0
            )
        } ?? TimelineRetainedPageResolutionOwner()
        self._retainedPageResolutionOwner = StateObject(
            wrappedValue: retainedPageResolutionOwner
        )
        self.videoState = videoState
        // The retained subtitle/clip/waveform hosts are materialized during
        // this first body evaluation. Seed both local anchors now instead of
        // waiting for `onAppear`, otherwise a keyboard-driven remount briefly
        // builds the subtitle lane at frame 0 while the sibling retained lanes
        // already use the committed project frame.
        self._localPlayheadFrame = State(
            initialValue: Double(videoState.currentFrame)
        )
        self._contentWindowRefreshAnchorFrame = State(
            initialValue: videoState.currentFrame
        )
        self.totalFrames = max(totalFrames ?? videoState.totalFrames, 1)
        self._zoomState = zoomState
        self._viewportState = viewportState
        self.followsPlaybackCentered = followsPlaybackCentered
        self.isActuallyPlaying = isActuallyPlaying
        self.allowsPan = allowsPan
        self.allowsPinch = allowsPinch
        self.showsPlayheadMarker = showsPlayheadMarker
        self.showsPlayheadLine = showsPlayheadLine
        self.playheadLineEndY = playheadLineEndY
        self.playheadLineOpacity = playheadLineOpacity
        self.playheadVisualState = playheadVisualState
        self.isPlayheadSnapped = isPlayheadSnapped
        self.scrubGesturePriority = scrubGesturePriority
        self.scrubTouchExclusionRects = scrubTouchExclusionRects
        self.liveScrubAnchorFrame = liveScrubAnchorFrame
        self.onScrubSurfaceTap = onScrubSurfaceTap
        self.onScrubSurfaceHold = onScrubSurfaceHold
        self.selectionFocusFrame = selectionFocusFrame
        self.selectionFocusToken = selectionFocusToken
        self.selectionFollowBehavior = selectionFollowBehavior
        self.onUserNavigationStarted = onUserNavigationStarted
        self.onScrubFrame = onScrubFrame
        self.onScrubFrameWithLayout = onScrubFrameWithLayout
        self.onPlayheadScrubActivityChanged = onPlayheadScrubActivityChanged
        self.onPlayheadLongPress = onPlayheadLongPress
        self.scrubSurface = scrubSurface
        self.activeSubtitleText = activeSubtitleText
        self.usesExpandedTrimFrames = usesExpandedTrimFrames
        self.diagnosticSurfaceRole = diagnosticSurfaceRole
        self.canonicalLaneViewportWidth = canonicalLaneViewportWidth
        self.contentInvalidationID = contentInvalidationID
        self.retainedContentIdentity = retainedContentIdentity
        self.retainedOverlaySurfaceRole = retainedOverlaySurfaceRole
        self.retainedOverlayContentInvalidationID =
            retainedOverlayContentInvalidationID
        self.retainedOverlayContent = retainedOverlayContent
        self.foregroundContent = foregroundContent
        self.playTimePublisher = playTimePublisher
        self.spineSegments = spineSegments
        self.spineClips = spineClips
        self.spineDocumentVersion = spineDocumentVersion
        self.spineCommittedSubtitleRevision = spineCommittedSubtitleRevision
        self.spineCanonicalSubtitleRevision = spineCanonicalSubtitleRevision
        self.spineHasTransientSubtitlePresentation =
            spineHasTransientSubtitlePresentation
        self.spineSubtitleBlocksPresented = spineSubtitleBlocksPresented
        self.committedSubtitlePresentationCoordinator =
            committedSubtitlePresentationCoordinator
        self.spineSegmentSurface = spineSegmentSurface
        self.spineClipSurface = spineClipSurface
        self.spineWaveformSurface = spineWaveformSurface
        self.onWaveformGPUReadinessChanged =
            onWaveformGPUReadinessChanged
        self.content = content
    }

    /// Slice-2 spine: one place that assembles the engine snapshot from
    /// the document inputs this canvas was given.
    private func makeSpineSnapshot() -> TimelineSnapshot {
        TimelineSnapshot(
            documentVersion: spineDocumentVersion,
            totalFrames: max(1, totalFrames),
            fps: videoState.normalizedFPS,
            segments: spineSegments,
            clips: spineClips
        )
    }

    private func makeSpineSceneSnapshot() -> TimelineSceneSnapshot {
        TimelineSceneSnapshot(
            timeline: makeSpineSnapshot(),
            waveformRevision:
                spineWaveformSurface?.waveformRevision ?? 0,
            styleRevision:
                spineWaveformSurface?.styleRevision ?? 0
        )
    }

    /// Slice-1 spine playhead host plus the slice-2 idle re-sync hooks,
    /// extracted so the ZStack body stays type-checkable.
    private func spinePlayheadHost(
        layout: TimelineViewportLayout,
        size: CGSize,
        isRetainedTranslationActive: Bool
    ) -> some View {
        let playheadUIColor = UIColor(
            Color.playheadAccent(
                for: isPlayheadScrubbing ? .moving : playheadVisualState,
                whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
            )
        )
        return TimelineTrackHostView(
            renderClock: spineRenderClock,
            playheadColor: playheadUIColor,
            playheadTopY: 0,
            playheadHeight: playheadLineEndY ?? size.height,
            playheadOpacity: playheadLineOpacity
        )
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .onAppear {
            syncSpineIdleState(
                layout: layout,
                currentTime: videoState.currentTime,
                isRetainedTranslationActive: isRetainedTranslationActive
            )
        }
        .onChange(of: layout.contentOffsetX) { _, _ in
            syncSpineIdleState(
                layout: layout,
                currentTime: videoState.currentTime,
                isRetainedTranslationActive: isRetainedTranslationActive
            )
        }
        .onChange(of: layout.contentWidth) { _, _ in
            syncSpineIdleState(
                layout: layout,
                currentTime: videoState.currentTime,
                isRetainedTranslationActive: isRetainedTranslationActive
            )
        }
        .onChange(of: spineDocumentVersion) { _, _ in
            syncSpineIdleState(
                layout: layout,
                currentTime: videoState.currentTime,
                isRetainedTranslationActive: isRetainedTranslationActive
            )
        }
        .onChange(of: isActuallyPlaying) { _, isPlayingNow in
            syncSpinePlaybackStop(layout: layout, isPlayingNow: isPlayingNow)
        }
    }

    /// Pushes updated clip/subtitle snapshots into the spine clock when the
    /// canvas runs with `showsPlayheadLine: false` (all production lanes) without
    /// touching the clock's live time anchor.
    private func syncSpineIdleDocumentSnapshot(
        isRetainedTranslationActive: Bool
    ) {
        guard TimelineRenderSpinePolicy.isEnabled else { return }
        spineRenderClock.updateSceneSnapshot(
            makeSpineSceneSnapshot()
        )
        guard !isRetainedTranslationActive else { return }
        spineRenderClock.requestSettlingTick()
    }

    /// Withdraws the clock's playing claim the moment playback stops.
    ///
    /// The clock only parks its display link when a caller hands it
    /// `isPlaying: false`, and the only caller that ever hands it `true` is the
    /// `playTimePublisher` receive below — which stops emitting at the stop, so
    /// this canvas's clock kept the last value it saw. Build 658 field data:
    /// `timeline_render_clock_health` stayed `is_playing=true` with +60
    /// tick_count per 500ms (120Hz) after
    /// `video_playback_toggled(is_playing=false)`.
    ///
    /// Geometry-only on purpose: `videoState.currentTime` here is the
    /// *committed* model time, and writing it as the shared anchor is the exact
    /// rewind 661 removed. The clock's own settle tick presents its live frame,
    /// then parks the link.
    private func syncSpinePlaybackStop(
        layout: TimelineViewportLayout,
        isPlayingNow: Bool
    ) {
        guard TimelineRenderSpinePolicy.isEnabled, !isPlayingNow else { return }
        spineRenderClock.updateViewportGeometry(
            contentOffsetX: layout.contentOffsetX,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth,
            isPlaying: false
        )
    }

    /// Slice-2 spine: push the current document + viewport into the engine
    /// clock outside playback so the retained layers stay correct during
    /// idle scroll/zoom (the clock emits one settling tick when paused).
    /// Never called while interpolating playback — the playback receive
    /// path owns the clock then, and pausing it here would stall it.
    private func syncSpineIdleState(
        layout: TimelineViewportLayout,
        currentTime: TimeInterval,
        isRetainedTranslationActive: Bool
    ) {
        guard TimelineRenderSpinePolicy.isEnabled, !isRetainedTranslationActive else { return }
        spineRenderClock.updateSceneSnapshot(
            makeSpineSceneSnapshot()
        )
        // IMPORTANT!! `currentTime` here is the *committed* model time. While a
        // physical gesture is in flight the model is deliberately preview-only,
        // so that value is the pre-drag frame; writing it back would rewind
        // every lane this clock drives and leave them release-only. Geometry
        // still has to follow the gesture (zoom width, resident window), so the
        // interaction path updates geometry alone and lets the live position
        // publisher keep owning the time anchor.
        guard !BackgroundAnalysisInteractionGate.shared.isInteractionActive else {
            spineRenderClock.updateViewportGeometry(
                contentOffsetX: layout.contentOffsetX,
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth,
                isPlaying: false
            )
            return
        }
        spineRenderClock.updateViewport(
            contentOffsetX: layout.contentOffsetX,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth,
            fallbackTime: currentTime,
            // The committed time is clamped to the media end while the
            // committed frame is not, so the settled tail would otherwise
            // present `timelineTotalFrames - mediaTotalFrames` frames early.
            fallbackFrame: videoState.currentFrame,
            isPlaying: false
        )
    }

    var body: some View {
        let _ = adaptiveRetainedPageCapacityGeneration
        GeometryReader { proxy in
            let laneViewportWidth = TimelineLaneProjectionContract.resolvedViewportWidth(
                canonicalWidth: canonicalLaneViewportWidth,
                localWidth: proxy.size.width
            )
            let laneSize = CGSize(width: laneViewportWidth, height: proxy.size.height)
            let isInterpolatingPlayback = TimelineScrubPlayheadRoutePolicy.isInterpolatingPlayback(
                isActuallyPlaying: isActuallyPlaying,
                isScrubbing: isPlayheadScrubbing
            )
            let isRetainedScrubPlayheadActive =
                TimelineRenderSpinePolicy.isEnabled
                && TimelineRenderSpinePolicy.retainedPlayheadPresentationProven
                && (
                    isPlayheadScrubbing
                    || playheadVisualState == .moving
                )
            let isRetainedSpineClockActive =
                isInterpolatingPlayback || isRetainedScrubPlayheadActive
            let isRetainedContentTranslationActive =
                TimelineRetainedContentPresentationPolicy.isProven
                && TimelineLiveSurfacePresentationPolicy.isLive(
                    declaredLive: isRetainedSpineClockActive,
                    physicalInteractionGateActive:
                        BackgroundAnalysisInteractionGate.shared.isInteractionActive
                )
            #if DEBUG
            let _ = NLEReactiveBodyInstrumentationPolicy.logReactiveBodyEval(
                surface: "timelineViewportCanvas",
                playbackClockIsPlaying: isInterpolatingPlayback
            )
            #endif
            let legacyFallbackFrame =
                TimelinePlaybackContentLayoutFramePolicy.legacyFallbackFrame(
                    localMaterializationFrame: localPlayheadFrame,
                    committedFrame: videoState.currentFrame,
                    isActuallyPlaying: isActuallyPlaying,
                    isScrubbing: isPlayheadScrubbing,
                    isMovementVisualActive: playheadVisualState == .moving,
                    isInteractionActive:
                        BackgroundAnalysisInteractionGate.shared.isInteractionActive
                )
            let legacyRenderFrame = playbackRenderClock.renderFrame(
                fallbackFrame: legacyFallbackFrame,
                totalFrames: totalFrames,
                isPlaying: isInterpolatingPlayback
            )
            let mediaFrame = TimelinePlaybackContentLayoutFramePolicy.resolve(
                localMaterializationFrame: localPlayheadFrame,
                legacyInterpolatedFrame: legacyRenderFrame,
                isActuallyPlaying: isActuallyPlaying,
                isScrubbing: isPlayheadScrubbing,
                renderSpineEnabled: TimelineRenderSpinePolicy.isEnabled,
                retainedPlayheadPresentationProven: TimelineRenderSpinePolicy.retainedPlayheadPresentationProven,
                retainedContentPresentationProven:
                    TimelineRetainedContentPresentationPolicy.isProven
            )
            let visualFrame = trimClock.visualPosition(mediaFrame)
            let renderFrame = usesExpandedTrimFrames ? visualFrame : mediaFrame
            let visualTotal = usesExpandedTrimFrames ? totalFrames : totalFrames + trimClock.omittedCount
            let frameXCache: TimelineFrameXCoordinateCache? = TimelineFrameXCoordinateCachePolicy.shouldResolveCache(
                viewportWidth: laneViewportWidth,
                totalFrames: totalFrames
            )
                ? frameXCacheOwner.resolve(
                    contentWidth: zoomState.contentWidth(fitting: laneViewportWidth),
                    totalFrames: totalFrames,
                    displayScale: displayScale,
                    isPlaying: isInterpolatingPlayback,
                    surfaceRole: diagnosticSurfaceRole,
                    widthSource: canonicalLaneViewportWidth == nil
                        ? "viewport_canvas.geometry_proxy"
                        : "timeline_lane.canonical_width",
                    fittingViewportWidth: laneViewportWidth,
                    zoomScale: Double(zoomState.scale),
                    isFitToView: zoomState.isFitToView
                )
                : nil
            let baseLayout = TimelineViewportLayout.make(
                viewportWidth: laneViewportWidth,
                playheadFrame: visualFrame,
                totalFrames: visualTotal,
                zoomState: zoomState,
                displayScale: displayScale,
                frameXCache: frameXCache
            )
            // Physical build-54 evidence at 100% zoom: a page left biased
            // 8:1 after one drag had only one viewport of reverse runway. The
            // next 1.80-viewport drag held that raster in place and exposed
            // 79.6% uncovered waveform. Keep sampling the tracker because it
            // owns the shared interaction/settle capacity hold, but never use
            // a prediction from the previous gesture to place shipping pixels.
            // The package-owned symmetric split keeps the same 10-viewport
            // allocation while giving both directions 4.5 viewports.
            let retainedPageDirection:
                SubtitleSegmentMaterializationDirection = {
                    _ = retainedPageRefillDirectionTracker.direction(
                        contentOffsetX: baseLayout.contentOffsetX,
                        viewportWidth: baseLayout.viewportWidth,
                        contentWidth: baseLayout.contentWidth
                    )
                    return .stationary
                }()
            let retainedPageResolution =
                retainedPageResolutionOwner.resolve(
                scopeID: [
                    videoState.sourceName,
                    String(totalFrames),
                    String(videoState.normalizedFPS),
                    String(Int(videoState.resolution.width)),
                    String(Int(videoState.resolution.height))
                ].joined(separator: "|"),
                consumerID: retainedPageResolutionConsumerID,
                contentOffsetX: baseLayout.contentOffsetX,
                contentWidth: baseLayout.contentWidth,
                viewportWidth: baseLayout.viewportWidth,
                totalFrames: totalFrames,
                refillDirection: retainedPageDirection
            )
            let layout: TimelineViewportLayout = {
                var result = baseLayout.withRetainedPageResolution(retainedPageResolution)
                if !usesExpandedTrimFrames { result.trimClock = trimClock }
                return result
            }()
            let timelineLayers = ZStack(alignment: .topLeading) {
                if TimelineRenderSpinePolicy.isEnabled, let spineSegmentSurface {
                    // Persistent retained vector subtitle base. The host stays
                    // below the transparent SwiftUI interaction/editing page
                    // and owns segment fills, fixed-size CATextLayer glyphs,
                    // current-frame highlight and every fixed-size arrow at
                    // rest, during playback/drag and during pinch.
                    TimelineSegmentSurfaceHostView(
                        renderClock: spineRenderClock,
                        config: spineSegmentSurface,
                        initialSnapshot: makeSpineSnapshot(),
                        initialCommittedSubtitleRevision:
                            spineCommittedSubtitleRevision,
                        initialCanonicalSubtitleRevision:
                            spineCanonicalSubtitleRevision,
                        initialHasTransientSubtitlePresentation:
                            spineHasTransientSubtitlePresentation,
                        subtitleBlocksPresented:
                            spineSubtitleBlocksPresented,
                        committedSubtitlePresentationCoordinator:
                            committedSubtitlePresentationCoordinator,
                        initialFrameInput: TimelineFrameInput(
                            playheadTime: videoState.currentTime,
                            playheadFrame: FrameClockSync.clampedFrame(
                                Int(renderFrame.rounded()),
                                totalFrames: max(1, totalFrames)
                            ),
                            contentOffsetX: layout.contentOffsetX,
                            contentWidth: layout.contentWidth,
                            viewportWidth: layout.viewportWidth,
                            isPlaying: isInterpolatingPlayback,
                            trimClock: layout.trimClock
                        )
                    )
                    .frame(width: laneViewportWidth, height: proxy.size.height)
                    .allowsHitTesting(false)
                }
                if TimelineLiveSurfacePresentationPolicy.usesRetainedHost(
                    renderSpineEnabled: TimelineRenderSpinePolicy.isEnabled,
                    retainedContentPresentationProven:
                        TimelineRetainedContentPresentationPolicy.isProven
                ) {
                    TimelineContentTranslationView(
                        renderClock: spineRenderClock,
                        restingContentOffsetX: layout.contentOffsetX,
                        isLiveTranslationActive: isRetainedContentTranslationActive,
                        contentWidth: layout.contentWidth,
                        viewportWidth: layout.viewportWidth,
                        surfaceRole: diagnosticSurfaceRole,
                        materializationIdentity:
                            TimelineLiveSurfaceMaterializationIdentity(
                                materializationFrame:
                                    Int(renderFrame.rounded()),
                                committedFrame: videoState.currentFrame,
                                totalFrames: max(1, totalFrames),
                                ownerIdentity: retainedContentIdentity,
                                contentInvalidationID: contentInvalidationID,
                                activeSubtitleText: activeSubtitleText,
                                documentVersion: spineDocumentVersion
                            ),
                        retainedPageResolution: retainedPageResolution
                    ) {
                        invalidatingContent(layout: layout, size: laneSize)
                            .frame(width: layout.contentWidth, height: proxy.size.height)
                            .overlay(alignment: .topLeading) {
                                linkedLaneOverlay(layout)
                            }
                            // D-3: measurement only. Debug-only overlay, no
                            // layout participation, no render-path change.
                            .timelineRetainedLaneResidencyProbe(
                                role: diagnosticSurfaceRole,
                                probeContentX: layout.playheadContentX,
                                residentContentOffsetX: layout.contentOffsetX,
                                contentWidth: layout.contentWidth,
                                viewportWidth: layout.viewportWidth,
                                materializationIdentity:
                                    TimelineLiveSurfaceMaterializationIdentity(
                                        materializationFrame:
                                            Int(renderFrame.rounded()),
                                        committedFrame: videoState.currentFrame,
                                        totalFrames: max(1, totalFrames),
                                        ownerIdentity: retainedContentIdentity,
                                        contentInvalidationID:
                                            contentInvalidationID,
                                        activeSubtitleText: activeSubtitleText,
                                        documentVersion: spineDocumentVersion
                                    ),
                                renderClock: spineRenderClock
                            )
                    }
                } else {
                    invalidatingContent(layout: layout, size: laneSize)
                        .frame(width: layout.contentWidth, height: proxy.size.height)
                        .overlay(alignment: .topLeading) {
                            linkedLaneOverlay(layout)
                        }
                        .offset(x: layout.contentOffsetX)
                }

                if TimelineRenderSpinePolicy.isEnabled,
                   TimelineWaveformGPUScenePolicy.isEnabled,
                   let spineWaveformSurface {
                    // IMPORTANT!! The waveform is one persistent CAMetalLayer.
                    // Drag/playback/pinch only replace uniforms derived from
                    // the shared presentation packet; peak buffers survive
                    // every zoom frame. The legacy Canvas stays resident
                    // underneath so paused non-pinch interaction can use its
                    // transaction-synchronous retained translation.
                    TimelineWaveformGPUSceneHostView(
                        renderClock: spineRenderClock,
                        configuration: spineWaveformSurface,
                        initialScene: makeSpineSceneSnapshot(),
                        initialFrameInput: TimelineFrameInput(
                            playheadTime: videoState.currentTime,
                            playheadFrame: FrameClockSync.clampedFrame(
                                Int(renderFrame.rounded()),
                                totalFrames: max(1, totalFrames)
                            ),
                            contentOffsetX: layout.contentOffsetX,
                            contentWidth: layout.contentWidth,
                            viewportWidth: layout.viewportWidth,
                            isPlaying: isInterpolatingPlayback
                        ),
                        onReadinessChanged:
                            onWaveformGPUReadinessChanged
                    )
                    .frame(
                        width: laneViewportWidth,
                        height: max(1, spineWaveformSurface.height)
                    )
                    .offset(y: spineWaveformSurface.topY)
                    .allowsHitTesting(false)
                    .zIndex(1)
                }

                if let spineWaveformSurface {
                    TimelineClipEditWaveformHostView(
                        renderClock: spineRenderClock,
                        configuration: spineWaveformSurface,
                        settings: editorInterfaceSettings,
                        frameInput: TimelineFrameInput(
                            playheadTime: videoState.currentTime,
                            playheadFrame: FrameClockSync.clampedFrame(Int(renderFrame.rounded()),
                                                                      totalFrames: max(1, totalFrames)),
                            contentOffsetX: layout.contentOffsetX,
                            contentWidth: layout.contentWidth,
                            viewportWidth: layout.viewportWidth,
                            isPlaying: isInterpolatingPlayback
                        ),
                        coordinator: committedSubtitlePresentationCoordinator ?? clipEditPresentationCoordinator
                    )
                    .frame(width: laneViewportWidth, height: max(1, spineWaveformSurface.height))
                    .offset(y: spineWaveformSurface.topY)
                    .allowsHitTesting(false)
                    .zIndex(1.5)
                }

                if TimelineRenderSpinePolicy.isEnabled,
                   let spineClipSurface {
                    // IMPORTANT!! This host sits above the waveform/ruler base
                    // and below the interactive clip page. Pinch atomically
                    // hides that old clip page, then this GPU vector surface
                    // redraws clip bounds, filenames, arrows and cut-delete
                    // marks from the same exact project frame.
                    TimelineClipSurfaceHostView(
                        renderClock: spineRenderClock,
                        config: spineClipSurface,
                        initialSnapshot: makeSpineSnapshot(),
                        initialFrameInput: TimelineFrameInput(
                            playheadTime: videoState.currentTime,
                            playheadFrame: FrameClockSync.clampedFrame(
                                Int(renderFrame.rounded()),
                                totalFrames: max(1, totalFrames)
                            ),
                            contentOffsetX: layout.contentOffsetX,
                            contentWidth: layout.contentWidth,
                            viewportWidth: layout.viewportWidth,
                            isPlaying: isInterpolatingPlayback
                        ),
                        presentationCoordinator: committedSubtitlePresentationCoordinator ?? clipEditPresentationCoordinator
                    )
                    .frame(
                        width: laneViewportWidth,
                        height: proxy.size.height
                    )
                    .allowsHitTesting(false)
                    .zIndex(2)
                }

                if let retainedOverlaySurfaceRole,
                   retainedOverlayContent != nil {
                    if TimelineLiveSurfacePresentationPolicy.usesRetainedHost(
                        renderSpineEnabled: TimelineRenderSpinePolicy.isEnabled,
                        retainedContentPresentationProven:
                            TimelineRetainedContentPresentationPolicy.isProven
                    ) {
                        TimelineContentTranslationView(
                            renderClock: spineRenderClock,
                            restingContentOffsetX: layout.contentOffsetX,
                            isLiveTranslationActive:
                                isRetainedContentTranslationActive,
                            contentWidth: layout.contentWidth,
                            viewportWidth: layout.viewportWidth,
                            surfaceRole: retainedOverlaySurfaceRole,
                            materializationIdentity:
                                TimelineLiveSurfaceMaterializationIdentity(
                                    materializationFrame:
                                        Int(renderFrame.rounded()),
                                    committedFrame:
                                        videoState.currentFrame,
                                    totalFrames: max(1, totalFrames),
                                    ownerIdentity:
                                        retainedOverlayContentInvalidationID,
                                    contentInvalidationID:
                                        retainedOverlayContentInvalidationID,
                                    activeSubtitleText: "",
                                    documentVersion:
                                        spineDocumentVersion
                                ),
                            retainedPageResolution: retainedPageResolution
                        ) {
                            invalidatingRetainedOverlayContent(
                                layout: layout,
                                size: laneSize
                            )
                            .frame(
                                width: layout.contentWidth,
                                height: proxy.size.height
                            )
                            // D-3: measurement only (see the base lane mount).
                            .timelineRetainedLaneResidencyProbe(
                                role: retainedOverlaySurfaceRole,
                                probeContentX: layout.playheadContentX,
                                residentContentOffsetX: layout.contentOffsetX,
                                contentWidth: layout.contentWidth,
                                viewportWidth: layout.viewportWidth,
                                materializationIdentity:
                                    TimelineLiveSurfaceMaterializationIdentity(
                                        materializationFrame:
                                            Int(renderFrame.rounded()),
                                        committedFrame: videoState.currentFrame,
                                        totalFrames: max(1, totalFrames),
                                        ownerIdentity:
                                            retainedOverlayContentInvalidationID,
                                        contentInvalidationID:
                                            retainedOverlayContentInvalidationID,
                                        activeSubtitleText: "",
                                        documentVersion: spineDocumentVersion
                                    ),
                                renderClock: spineRenderClock
                            )
                        }
                        .zIndex(3)
                    } else {
                        invalidatingRetainedOverlayContent(
                            layout: layout,
                            size: laneSize
                        )
                        .frame(
                            width: layout.contentWidth,
                            height: proxy.size.height
                        )
                        .offset(x: layout.contentOffsetX)
                        .zIndex(3)
                    }
                }

                if let foregroundContent {
                    foregroundContent(layout, laneSize)
                        .frame(
                            width: layout.contentWidth,
                            height: proxy.size.height,
                            alignment: .topLeading
                        )
                        .offset(x: layout.contentOffsetX)
                        .zIndex(4)
                }

                if TimelineRenderSpinePolicy.isEnabled,
                   TimelineRenderSpinePolicy.retainedPlayheadPresentationProven {
                    // Engine path: retained CALayer playhead moved per vsync by
                    // the single spine render clock — no SwiftUI body work per
                    // tick. rev429: taken ONLY once the retained leaf's
                    // presentation position is executable-proofed moving on device
                    // (retainedPlayheadPresentationProven). Until then the proven
                    // SwiftUI playhead in the else branch stays the visible driver,
                    // so a non-moving CALayer can never leave the waveform/track
                    // with no visible playhead (waveform sets showsPlayheadMarker
                    // false and this branch drew showsLine false — a dead layer
                    // meant no playhead at all).
                    //
                    // Gate the host mount on `videoState.totalFrames > 0` so the
                    // retained playhead line is absent on the empty home state,
                    // matching the legacy overlay below. The engine snapshot
                    // forces `totalFrames` to `max(1, …)` (see makeSpineSnapshot),
                    // so the host's own `snapshot.totalFrames > 0` guard cannot
                    // hide it when no media is loaded — only this mount gate can.
                    if videoState.totalFrames > 0, showsPlayheadLine {
                        spinePlayheadHost(
                            layout: layout,
                            size: laneSize,
                            isRetainedTranslationActive: isRetainedSpineClockActive
                        )
                        .zIndex(100)
                    }
                    if videoState.totalFrames > 0, layout.isPlayheadVisible, showsPlayheadMarker {
                        TimelineViewportLocalizedPlayheadView(
                            xPosition: layout.playheadScreenX,
                            showsLine: false,
                            lineEndY: playheadLineEndY,
                            lineOpacity: playheadLineOpacity,
                            visualState: isPlayheadScrubbing ? .moving : playheadVisualState,
                            isPlayheadSnapped: isPlayheadSnapped,
                            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                        )
                        .zIndex(101)
                    }
                } else if videoState.totalFrames > 0, layout.isPlayheadVisible {
                    TimelineViewportLocalizedPlayheadView(
                        xPosition: layout.playheadScreenX,
                        showsLine: showsPlayheadLine,
                        lineEndY: playheadLineEndY,
                        lineOpacity: playheadLineOpacity,
                        visualState: isPlayheadScrubbing ? .moving : playheadVisualState,
                        isPlayheadSnapped: isPlayheadSnapped,
                        whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                    )
                    .zIndex(100)
                }
                #if DEBUG
                AccessibilitySentinel(
                    // Carry the projection in both label and value. SwiftUI may
                    // inherit a hosted slider's accessibility value onto this
                    // sentinel in normal mode; the label remains stable and
                    // keeps XCUI proof fail-closed instead of reading "zoom".
                    label: "\(diagnosticSurfaceRole) timeline projection | "
                        + TimelineLaneProjectionContract.accessibilityValue(
                            layout: layout,
                            currentFrame: Int(renderFrame.rounded()),
                            totalFrames: totalFrames
                        ),
                    value: TimelineLaneProjectionContract.accessibilityValue(
                        layout: layout,
                        currentFrame: Int(renderFrame.rounded()),
                        totalFrames: totalFrames
                    ),
                    identifier: "diagnostic.timeline_projection.\(diagnosticSurfaceRole)"
                )
                .allowsHitTesting(false)
                .zIndex(1_000)
                #endif
            }
            let interactiveSurface = timelineLayers
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("timeline.surface.\(diagnosticSurfaceRole)")
            .timelineViewportGestures(
                zoomState: $zoomState,
                viewportState: $viewportState,
                viewportWidth: laneViewportWidth,
                contentWidth: layout.contentWidth,
                playheadContentX: layout.playheadContentX,
                totalFrames: totalFrames,
                allowsPan: allowsPan,
                allowsPinch: allowsPinch,
                isPlaying: isActuallyPlaying,
                surfaceRole: diagnosticSurfaceRole,
                onUserNavigationStarted: onUserNavigationStarted,
                onPanFrameNavigation: (onScrubFrame == nil && onScrubFrameWithLayout == nil)
                    ? nil
                    : { frame, isFinal in
                        onScrubFrameWithLayout?(layout, frame, isFinal)
                        onScrubFrame?(frame, isFinal)
                    },
                onPanActivityChanged: { isPlayheadScrubbing = $0 }
            )
            .modifier(
                TimelineViewportScrubModifier(
                    layout: layout,
                    totalFrames: totalFrames,
                    priority: scrubGesturePriority,
                    onUserNavigationStarted: onUserNavigationStarted,
                    onScrubFrame: onScrubFrame,
                    onScrubFrameWithLayout: onScrubFrameWithLayout,
                    onScrubSelectionChanged: { isPlayheadScrubbing = $0 },
                    onPlayheadLongPress: onPlayheadLongPress,
                    scrubSurface: scrubSurface,
                    navigationZoomScale: zoomState.scale,
                    navigationIsFitToView: zoomState.isFitToView,
                    navigationHorizontalSensitivityMultiplier:
                        editorInterfaceSettings.trackpadHorizontalSensitivityMultiplier,
                    navigationIsInverted:
                        editorInterfaceSettings.invertsTrackpadDirection,
                    playheadScreenX: layout.playheadScreenX,
                    liveAnchorFrame: liveScrubAnchorFrame,
                    onSurfaceTap: onScrubSurfaceTap,
                    onSurfaceHold: onScrubSurfaceHold,
                    diagnosticSurfaceRole: diagnosticSurfaceRole,
                    touchExclusionRects: scrubTouchExclusionRects(layout, laneSize)
                )
            )
            let playbackSurface = interactiveSurface
            .onChange(of: isPlayheadScrubbing) { _, isActive in
                onPlayheadScrubActivityChanged?(isActive)
                syncLegacyPlaybackRenderClock(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    isPlaying: isActuallyPlaying && !isActive
                )
            }
            .onChange(of: videoState.currentTime) { _, _ in
                syncLegacyPlaybackRenderClock(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    isPlaying: isActuallyPlaying && !isPlayheadScrubbing
                )
            }
            .onChange(of: videoState.currentFrame) { _, _ in
                localPlayheadFrame = Double(videoState.currentFrame)
                deferredPlayheadWriteProbe.noteCommittedWrite()
                if TimelinePlaybackContentWindowRefreshPolicy
                    .shouldAdoptCommittedFrameAsAnchor(
                        isInteractionActive:
                            BackgroundAnalysisInteractionGate.shared.isInteractionActive
                    ),
                   contentWindowRefreshAnchorFrame != videoState.currentFrame {
                    contentWindowRefreshAnchorFrame = videoState.currentFrame
                }
                syncLegacyPlaybackRenderClock(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    isPlaying: isActuallyPlaying && !isPlayheadScrubbing
                )
                syncSpineIdleState(
                    layout: layout,
                    currentTime: videoState.currentTime,
                    isRetainedTranslationActive: isRetainedSpineClockActive
                )
                _ = syncSelectionFocusIfNeeded(layout)
            }
            .onChange(of: followsPlaybackCentered) { _, _ in
                // followsPlaybackCentered drives viewport centering only; the
                // render clock's playing truth comes from isActuallyPlaying.
                syncLegacyPlaybackRenderClock(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    isPlaying: isActuallyPlaying && !isPlayheadScrubbing
                )
                _ = syncSelectionFocusIfNeeded(layout)
            }
            .onChange(of: isActuallyPlaying) { _, _ in
                // rev429: actual playback start/stop re-anchors the interpolating
                // render clock so the playhead advances (or settles) immediately,
                // independent of centered-follow mode.
                syncLegacyPlaybackRenderClock(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    isPlaying: isActuallyPlaying && !isPlayheadScrubbing
                )
                // 663: the spine clock's stop edge must live in this
                // always-mounted chain, not on `spinePlayheadHost` — both
                // production canvases pass `showsPlayheadLine: false`, so that
                // host never mounts and its hook never ran, while
                // `onReceive(playTimePublisher)` right here kept handing the
                // same clock `isPlaying: true`.
                syncSpinePlaybackStop(
                    layout: layout,
                    isPlayingNow: isActuallyPlaying
                )
            }
            .onChange(of: selectionFocusToken) { _, _ in
                syncSelectionFocusIfNeeded(layout)
            }
            .onChange(of: selectionFocusFrame) { _, _ in
                syncSelectionFocusIfNeeded(layout)
            }
            .onChange(of: zoomState.scale) { _, _ in
                configurePlaybackRenderClock(viewportWidth: laneViewportWidth)
                if zoomState.isFitToView {
                    viewportState.resetToFit()
                } else {
                    _ = syncSelectionFocusIfNeeded(layout)
                }
            }
            let mountedSurface = playbackSurface
            .onChange(of: trimClock) { _, clock in
                spineRenderClock.trimClock = clock
                syncSpineIdleState(layout: layout, currentTime: videoState.currentTime,
                                   isRetainedTranslationActive: isRetainedSpineClockActive)
            }
            .onAppear {
                spineRenderClock.trimClock = trimClock
                spineRenderClock.usesExpandedTrimFrames = usesExpandedTrimFrames
                localPlayheadFrame = Double(videoState.currentFrame)
                contentWindowRefreshAnchorFrame = videoState.currentFrame
                deferredPlayheadWriteProbe.noteCommittedWrite()
                configurePlaybackRenderClock(viewportWidth: laneViewportWidth)
                syncLegacyPlaybackRenderClock(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    isPlaying: isActuallyPlaying && !isPlayheadScrubbing
                )
                syncSpineIdleState(
                    layout: layout,
                    currentTime: videoState.currentTime,
                    isRetainedTranslationActive: isRetainedSpineClockActive
                )
                _ = syncSelectionFocusIfNeeded(layout)
            }
            .onChange(of: laneViewportWidth) { _, newWidth in
                configurePlaybackRenderClock(viewportWidth: newWidth)
            }
            .onChange(of: videoState.normalizedFPS) { _, _ in
                configurePlaybackRenderClock(viewportWidth: laneViewportWidth)
            }
            .onChange(of: totalFrames) { _, _ in
                contentWindowRefreshAnchorFrame = videoState.currentFrame
                configurePlaybackRenderClock(viewportWidth: laneViewportWidth)
                syncSpineIdleState(
                    layout: layout,
                    currentTime: videoState.currentTime,
                    isRetainedTranslationActive: isRetainedSpineClockActive
                )
            }
            .onChange(of: videoState.sourceName) { _, newName in
                guard !newName.isEmpty else { return }
                syncLegacyPlaybackRenderClock(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    isPlaying: isActuallyPlaying && !isPlayheadScrubbing
                )
                // Async project metadata lands here during load — the last
                // automatic recenter of the load window. Consume the restored
                // hold so a later in-session media swap recenters normally.
                if viewportState.holdsRestoredOffset {
                    viewportState.holdsRestoredOffset = false
                    return
                }
                viewportState.centerOnFrame(
                    videoState.currentFrame,
                    totalFrames: totalFrames,
                    viewportWidth: layout.viewportWidth,
                    contentWidth: layout.contentWidth
                )
            }
            .onChange(of: spineDocumentVersion) { _, _ in
                syncSpineIdleDocumentSnapshot(
                    isRetainedTranslationActive: isRetainedSpineClockActive
                )
            }
            .onDisappear {
                playbackRenderClock.stop()
                spineRenderClock.setConsumer(nil)
                if isPlayheadScrubbing {
                    onPlayheadScrubActivityChanged?(false)
                }
            }
            mountedSurface.onReceive(playTimePublisher ?? PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>()) { timeInfo in
                let isInterpolatingPlayback = TimelineScrubPlayheadRoutePolicy.isInterpolatingPlayback(
                    isActuallyPlaying: isActuallyPlaying,
                    isScrubbing: isPlayheadScrubbing
                )
                // PR20 rev429: an intermediate scrub-preview publish commits the
                // frame into localPlayheadFrame (the proven SwiftUI body
                // invalidation) so the playhead moves visibly. The retained
                // CALayer leaf only *replaces* that proven path once its
                // presentation position is executable-proofed on device
                // (retainedPlayheadPresentationProven); until then the @State
                // commit stays the visible driver. The committed frame also lands
                // via onChange(of: videoState.currentFrame) on release.
                switch TimelineScrubPlayheadRoutePolicy.route(
                    renderSpineEnabled: TimelineRenderSpinePolicy.isEnabled,
                    isActuallyPlaying: isActuallyPlaying,
                    isScrubbing: isPlayheadScrubbing,
                    retainedPlayheadPresentationProven: TimelineRenderSpinePolicy.retainedPlayheadPresentationProven,
                    retainedContentPresentationProven:
                        TimelineRetainedContentPresentationPolicy.isProven
                ) {
                case .localStateCommit:
                    // IMPORTANT!! This single transient frame is the complete
                    // visible drag truth. It moves ruler, waveform, clips,
                    // subtitle blocks/text, editor, selection and preview
                    // together. Do not add a second per-input @State write for
                    // a performance cache: the committed-frame onChange below
                    // settles `contentWindowRefreshAnchorFrame` once on release.
                    //
                    // Owner P0-1 (device 00.00.26 (27), 09:12 KST): a player
                    // re-attachment during the edit-mode remount emits a
                    // time-zero tick while the project sits paused far from
                    // frame 0. Adopting it recenters every lane on frame 0
                    // (contentOffsetX == +viewportWidth/2) and paints the
                    // intro subtitles over the current window. A deliberate
                    // jump to the start still lands through the
                    // committed-frame onChange path below.
                    if timeInfo.currentFrame == 0,
                       !isInterpolatingPlayback,
                       videoState.currentFrame != 0 {
                        break
                    }
                    localPlayheadFrame = Double(timeInfo.currentFrame)
                case .retainedSpineLeaf:
                    if TimelinePlaybackContentWindowRefreshPolicy.shouldRefresh(
                        currentFrame: timeInfo.currentFrame,
                        anchorFrame: contentWindowRefreshAnchorFrame,
                        totalFrames: totalFrames,
                        contentWidth: layout.contentWidth,
                        viewportWidth: layout.viewportWidth,
                        isInteractionActive:
                            BackgroundAnalysisInteractionGate.shared.isInteractionActive
                    ) {
                        // The render clock continues owning the 120 Hz transform.
                        // Defer the bounded SwiftUI state write until after the
                        // publisher's current view-update transaction. A direct
                        // mutation here is rejected by SwiftUI as "Modifying
                        // state during view update", which left the initial
                        // subtitle/text window frozen while the retained
                        // transform moved it completely offscreen.
                        let refreshFrame = timeInfo.currentFrame
                        let probe = deferredPlayheadWriteProbe
                        let scheduledToken = probe.token
                        DispatchQueue.main.async {
                            if probe.isReordered(scheduledToken: scheduledToken, deferredFrame: refreshFrame,
                                                 currentLocalFrame: localPlayheadFrame) {
                                AutomationLogger.shared.log(
                                    "timeline_deferred_playhead_write_reordered",
                                    fields: [
                                        "deferred_frame": .int(refreshFrame),
                                        "committed_local_frame": .double(localPlayheadFrame),
                                        "anchor_frame": .int(contentWindowRefreshAnchorFrame ?? -1),
                                        "reordered_count": .int(probe.reorderedWriteCount)
                                    ]
                                )
                            }
                            localPlayheadFrame = Double(refreshFrame)
                            contentWindowRefreshAnchorFrame = refreshFrame
                        }
                    }
                }
                var updatedState = videoState
                updatedState.currentTime = timeInfo.currentTime
                updatedState.currentFrame = timeInfo.currentFrame
                if TimelineRenderSpinePolicy.isEnabled {
                    // Spine path: hand the anchor time + viewport transform
                    // to the single engine clock; it extrapolates between
                    // these model-rate anchors per vsync and mutates the
                    // retained playhead layer directly.
                    spineRenderClock.updateSceneSnapshot(
                        makeSpineSceneSnapshot()
                    )
                    spineRenderClock.updateViewport(
                        contentOffsetX: layout.contentOffsetX,
                        contentWidth: layout.contentWidth,
                        viewportWidth: layout.viewportWidth,
                        fallbackTime: timeInfo.currentTime,
                        // IMPORTANT!! The published pair is (media time, project
                        // frame) and past the media end those are two different
                        // positions. Every retained lane must consume the input
                        // frame the drag actually produced — the same frame this
                        // tick hands to the video preview's seek queue — instead
                        // of re-deriving one from the clamped time.
                        fallbackFrame: timeInfo.currentFrame,
                        isPlaying: isActuallyPlaying && !isPlayheadScrubbing
                    )
                }
                // The retained spine owns scrub and playback once device-proofed.
                // The legacy clock remains available behind the launch flag for
                // regression A/B, but no longer republishes a SwiftUI time value
                // on every playback display tick in the default path.
                if TimelineScrubPlayheadRoutePolicy
                    .shouldSyncLegacyPlaybackRenderClockForPositionPublish(
                    renderSpineEnabled: TimelineRenderSpinePolicy.isEnabled,
                    isActuallyPlaying: isActuallyPlaying,
                    isScrubbing: isPlayheadScrubbing,
                    retainedPlayheadPresentationProven: TimelineRenderSpinePolicy.retainedPlayheadPresentationProven,
                    retainedContentPresentationProven:
                        TimelineRetainedContentPresentationPolicy.isProven
                ) {
                    configurePlaybackRenderClock(viewportWidth: layout.viewportWidth)
                    let shouldStartRenderClock = !TimelineRenderPerformanceTuning.shouldDeferPlaybackRenderClockStart()
                    playbackRenderClock.sync(
                        videoState: updatedState,
                        totalFrames: totalFrames,
                        isPlaying: isInterpolatingPlayback && shouldStartRenderClock
                    )
                }
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: .taptionAdaptiveCacheBudgetDidChange
            )
        ) { _ in
            adaptiveRetainedPageCapacityGeneration &+= 1
        }
        .onAppear {
            retainedPageResolutionOwner.registerConsumer(
                retainedPageResolutionConsumerID
            )
        }
        .onDisappear {
            retainedPageResolutionOwner.unregisterConsumer(
                retainedPageResolutionConsumerID
            )
        }
    }

    @ViewBuilder
    private func linkedLaneOverlay(_ layout: TimelineViewportLayout) -> some View {
        if diagnosticSurfaceRole == "subtitle_frame_track" || diagnosticSurfaceRole == "emoticon_segment_row" {
            NLEClipLinkLane(layout: layout, frames: totalFrames, isDecor: diagnosticSurfaceRole == "emoticon_segment_row")
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func invalidatingContent(layout: TimelineViewportLayout, size: CGSize) -> some View {
        if let contentInvalidationID {
            let invalidationKey = TimelineViewportContentInvalidationKey(
                base: contentInvalidationID,
                layout: layout,
                size: size,
                totalFrames: totalFrames,
                displayScale: displayScale
            )
            content(layout, size)
                .id(invalidationKey)
                .environment(
                    \.timelineMarkerPreviewRenderClock,
                    spineRenderClock
                )
        } else {
            content(layout, size)
                .environment(
                    \.timelineMarkerPreviewRenderClock,
                    spineRenderClock
                )
        }
    }

    @ViewBuilder
    private func invalidatingRetainedOverlayContent(
        layout: TimelineViewportLayout,
        size: CGSize
    ) -> some View {
        if let retainedOverlayContent {
            if let retainedOverlayContentInvalidationID {
                let invalidationKey = TimelineViewportContentInvalidationKey(
                    base: retainedOverlayContentInvalidationID,
                    layout: layout,
                    size: size,
                    totalFrames: totalFrames,
                    displayScale: displayScale
                )
                retainedOverlayContent(layout, size)
                    .id(invalidationKey)
            } else {
                retainedOverlayContent(layout, size)
            }
        }
    }

    private func configurePlaybackRenderClock(viewportWidth: CGFloat) {
        let safeViewportWidth = max(1, viewportWidth)
        let contentWidth = zoomState.contentWidth(fitting: safeViewportWidth)
        let baseDisplayFPS = PlaybackRefreshClock.supportedDisplayFPS()
        playbackRenderClock.configure(
            displayFPS: TimelineRenderPerformanceTuning.playbackRenderClockDisplayFPS(
                baseDisplayFPS: baseDisplayFPS
            ),
            minimumPublishTimeDelta: TimelinePlaybackRenderClockPublishPolicy.minimumTimeDeltaForPixelChange(
                viewportWidth: safeViewportWidth,
                zoomState: zoomState,
                totalFrames: totalFrames,
                fps: videoState.normalizedFPS,
                displayScale: displayScale
            ),
            zoomScale: zoomState.scale,
            viewportWidth: safeViewportWidth,
            contentWidth: contentWidth,
            followsPlaybackCentered: followsPlaybackCentered,
            surfaceRole: "timeline_viewport_canvas"
        )
    }

    private func syncLegacyPlaybackRenderClock(
        videoState: VideoPresentationState,
        totalFrames: Int,
        isPlaying: Bool
    ) {
        guard TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: TimelineRenderSpinePolicy.isEnabled,
            isActuallyPlaying: isActuallyPlaying,
            isScrubbing: isPlayheadScrubbing,
            retainedPlayheadPresentationProven: TimelineRenderSpinePolicy.retainedPlayheadPresentationProven,
            retainedContentPresentationProven:
                TimelineRetainedContentPresentationPolicy.isProven
        ) else {
            playbackRenderClock.stop()
            return
        }
        playbackRenderClock.sync(
            videoState: videoState,
            totalFrames: totalFrames,
            isPlaying: isPlaying
        )
    }

    @discardableResult
    private func syncSelectionFocusIfNeeded(_ layout: TimelineViewportLayout) -> Bool {
        guard let selectionFocusFrame,
              selectionFocusToken != nil,
              !followsPlaybackCentered,
              !zoomState.isFitToView else {
            return false
        }
        let contentX = layout.xPosition(frame: selectionFocusFrame, totalFrames: totalFrames)
        switch selectionFollowBehavior {
        case .center:
            viewportState.centerOnContentX(
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth,
                contentX: contentX
            )
        case let .keepVisible(edgeInset):
            viewportState.revealContentRange(
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth,
                startContentX: contentX,
                endContentX: contentX,
                edgeInset: edgeInset
            )
        }
        return true
    }

}

private struct TimelineViewportLocalizedPlayheadView: View {
    let xPosition: CGFloat
    let showsLine: Bool
    let lineEndY: CGFloat?
    let lineOpacity: CGFloat
    let visualState: PlayheadVisualState
    let isPlayheadSnapped: Bool
    let whiteModeEnabled: Bool

    var body: some View {
        TimelineViewportPlayheadView(
            xPosition: xPosition,
            showsLine: showsLine,
            lineEndY: lineEndY,
            lineOpacity: lineOpacity,
            visualState: visualState,
            isPlayheadSnapped: isPlayheadSnapped,
            whiteModeEnabled: whiteModeEnabled
        )
    }
}

private struct TimelineViewportScrubModifier: ViewModifier {
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let priority: TimelineViewportScrubPriority
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: ((Int, Bool) -> Void)?
    let onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    let onScrubSelectionChanged: (Bool) -> Void
    let onPlayheadLongPress: (() -> Void)?
    let scrubSurface: NLEDragSkimmingSurface
    let navigationZoomScale: Double
    let navigationIsFitToView: Bool
    let navigationHorizontalSensitivityMultiplier: CGFloat
    let navigationIsInverted: Bool
    let playheadScreenX: CGFloat
    let liveAnchorFrame: (() -> Int)?
    let onSurfaceTap: ((TimelineViewportLayout, CGPoint, Int) -> Void)?
    let onSurfaceHold: ((TimelineViewportLayout, CGPoint, Int) -> Void)?
    let diagnosticSurfaceRole: String
    let touchExclusionRects: [CGRect]

    func body(content: Content) -> some View {
        if onScrubFrame != nil || onScrubFrameWithLayout != nil {
            switch priority {
            case .simultaneous:
                content.simultaneousGesture(scrubGesture(
                    onScrubFrame: onScrubFrame,
                    onScrubFrameWithLayout: onScrubFrameWithLayout
                ))
            case .highPriority:
                // Keep waveform/ruler scrubbing owned by the visible viewport surface
                // even when decorative subviews or UIKit-backed layers are present.
                content.overlay {
                    TimelineViewportScrubTouchOverlay(
                        layout: layout,
                        totalFrames: totalFrames,
                        playheadScreenX: playheadScreenX,
                        liveAnchorFrame: liveAnchorFrame,
                        onSurfaceTap: onSurfaceTap,
                        onSurfaceHold: onSurfaceHold,
                        onUserNavigationStarted: onUserNavigationStarted,
                        onScrubFrame: onScrubFrame,
                        onScrubFrameWithLayout: onScrubFrameWithLayout,
                        onScrubSelectionChanged: onScrubSelectionChanged,
                        onPlayheadLongPress: onPlayheadLongPress,
                        scrubSurface: scrubSurface,
                        navigationZoomScale: navigationZoomScale,
                        navigationIsFitToView: navigationIsFitToView,
                        navigationHorizontalSensitivityMultiplier:
                            navigationHorizontalSensitivityMultiplier,
                        navigationIsInverted: navigationIsInverted,
                        diagnosticSurfaceRole: diagnosticSurfaceRole,
                        touchExclusionRects: touchExclusionRects
                    )
                }
            }
        } else {
            content
        }
    }

    private func scrubGesture(
        onScrubFrame: ((Int, Bool) -> Void)?,
        onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    ) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
                onScrubSelectionChanged(true)
                onUserNavigationStarted()
                let targetFrame = NLEDragSkimmingPolicy.frame(
                    atViewportX: value.location.x,
                    layout: layout,
                    totalFrames: totalFrames,
                    surface: scrubSurface
                )
                onScrubFrameWithLayout?(layout, targetFrame, false)
                onScrubFrame?(targetFrame, false)
            }
            .onEnded { value in
                defer { PerformanceInteractionIntervalRecorder.shared.end(.scrub) }
                let targetFrame = NLEDragSkimmingPolicy.frame(
                    atViewportX: value.location.x,
                    layout: layout,
                    totalFrames: totalFrames,
                    surface: scrubSurface
                )
                onScrubFrameWithLayout?(layout, targetFrame, true)
                onScrubFrame?(targetFrame, true)
                onScrubSelectionChanged(false)
            }
    }
}

struct TimelineViewportScrubTouchOverlay: UIViewRepresentable {
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let playheadScreenX: CGFloat
    let liveAnchorFrame: (() -> Int)?
    let onSurfaceTap: ((TimelineViewportLayout, CGPoint, Int) -> Void)?
    let onSurfaceHold: ((TimelineViewportLayout, CGPoint, Int) -> Void)?
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: ((Int, Bool) -> Void)?
    let onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    let onScrubSelectionChanged: (Bool) -> Void
    let onPlayheadLongPress: (() -> Void)?
    let scrubSurface: NLEDragSkimmingSurface
    let navigationZoomScale: Double
    let navigationIsFitToView: Bool
    let navigationHorizontalSensitivityMultiplier: CGFloat
    let navigationIsInverted: Bool
    let diagnosticSurfaceRole: String
    let touchExclusionRects: [CGRect]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.onTouchPhaseChanged = { phase, location in
            context.coordinator.handleTouch(
                phase: phase,
                location: location
            )
        }
        // A tap recognized elsewhere in the editor cancels this view's touch at
        // lift-off, so the ruler tap has its own recognizer (BUG-014).
        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.surfaceTapRecognized)
        )
        tap.cancelsTouchesInView = false
        tap.delaysTouchesEnded = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        // The ruler's own hold-to-delete sits under this overlay, so the hold
        // is recognized here too (BUG-014).
        let hold = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.surfaceHoldRecognized(_:))
        )
        hold.minimumPressDuration = TimelineRulerMarkerTapPolicy.maximumDuration
        hold.allowableMovement = TimelineRulerMarkerTapPolicy.maximumMovement
        hold.cancelsTouchesInView = false
        hold.delaysTouchesEnded = false
        hold.delegate = context.coordinator
        view.addGestureRecognizer(hold)
        return view
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        context.coordinator.layout = layout
        context.coordinator.totalFrames = totalFrames
        context.coordinator.playheadScreenX = playheadScreenX
        context.coordinator.liveAnchorFrame = liveAnchorFrame
        context.coordinator.onSurfaceTap = onSurfaceTap
        context.coordinator.onSurfaceHold = onSurfaceHold
        context.coordinator.onUserNavigationStarted = onUserNavigationStarted
        context.coordinator.onScrubFrame = onScrubFrame
        context.coordinator.onScrubFrameWithLayout = onScrubFrameWithLayout
        context.coordinator.onScrubSelectionChanged = onScrubSelectionChanged
        context.coordinator.onPlayheadLongPress = onPlayheadLongPress
        context.coordinator.scrubSurface = scrubSurface
        context.coordinator.navigationZoomScale = navigationZoomScale
        context.coordinator.navigationIsFitToView = navigationIsFitToView
        context.coordinator.navigationHorizontalSensitivityMultiplier =
            navigationHorizontalSensitivityMultiplier
        context.coordinator.navigationIsInverted = navigationIsInverted
        context.coordinator.diagnosticSurfaceRole = diagnosticSurfaceRole
        uiView.configureTrimDiagnostics(
            surfaceRole: diagnosticSurfaceRole,
            isEnabled: NLEClipTrimDiagnosticsPolicy.isEnabled(),
            touchExclusionRects: touchExclusionRects
        )
        let isEnabled = onScrubFrame != nil || onScrubFrameWithLayout != nil
        uiView.isUserInteractionEnabled = isEnabled
        uiView.backgroundColor = .clear
    }

    static func dismantleUIView(_ uiView: TouchView, coordinator: Coordinator) {
        coordinator.tearDown()
        uiView.onTouchPhaseChanged = nil
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private static let playheadLongPressDuration: TimeInterval = 0.5
        private static let playheadLongPressXTolerance: CGFloat = 26
        private static let playheadLongPressCancelDistance: CGFloat = 8

        var layout = TimelineViewportLayout(
            viewportWidth: 1,
            contentWidth: 1,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: true
        )
        var totalFrames = 1
        var playheadScreenX: CGFloat = 0
        var liveAnchorFrame: (() -> Int)?
        var onSurfaceTap: ((TimelineViewportLayout, CGPoint, Int) -> Void)?
        var onSurfaceHold: ((TimelineViewportLayout, CGPoint, Int) -> Void)?
        var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
        var onUserNavigationStarted: () -> Void = {}
        var onScrubFrame: ((Int, Bool) -> Void)?
        var onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
        var onScrubSelectionChanged: (Bool) -> Void = { _ in }
        var onPlayheadLongPress: (() -> Void)?
        var scrubSurface: NLEDragSkimmingSurface = .globalCanvasDrag
        var navigationZoomScale = TimelineZoomState.fitScale
        var navigationIsFitToView = true
        var navigationHorizontalSensitivityMultiplier: CGFloat = 1
        var navigationIsInverted = false
        var diagnosticSurfaceRole = "timeline_viewport"
        private var hasActiveTouch = false
        private var isScrubbing = false
        private var awaitingPlayheadLongPress = false
        private var didTriggerPlayheadLongPress = false
        private var longPressOrigin: CGPoint?
        private var longPressWorkItem: DispatchWorkItem?
        private var isAwaitingAxisArbitration = false
        private var arbitrationStartPoint: CGPoint?
        private var fixedCenterScrubAnchor: (frame: Int, x: CGFloat)?
        private var scrubOriginFrame: Int?
        private var dragStartPoint: CGPoint?
        private var dragSampleCount = 0
        /// Outlives a cancelled touch: the tap recognizer may fire after it.
        private var surfaceTouch: (
            location: CGPoint, anchorFrame: Int, startedUptime: TimeInterval, maximumMovement: CGFloat
        )?
        /// The touch the tap recognizer received and its touch-down event time.
        /// A busy main thread delivers a quick tap late; event times keep it a tap.
        private weak var tapTouch: UITouch?
        private var tapTouchBeganTimestamp: TimeInterval?

        func tearDown() {
            NLEClipBodyDragOwnership.shared.setCanvasTouchActive(false, owner: self)
            if hasActiveTouch {
                finishActiveScrubIfNeeded()
                onScrubSelectionChanged(false)
                PerformanceInteractionIntervalRecorder.shared.cancel(.scrub)
            }
            cancelPendingPlayheadLongPress()
            hasActiveTouch = false
            isScrubbing = false
            awaitingPlayheadLongPress = false
            didTriggerPlayheadLongPress = false
            longPressOrigin = nil
            isAwaitingAxisArbitration = false
            arbitrationStartPoint = nil
            fixedCenterScrubAnchor = nil
            scrubOriginFrame = nil
            onUserNavigationStarted = {}
            onScrubFrame = nil
            onScrubFrameWithLayout = nil
            onScrubSelectionChanged = { _ in }
            onPlayheadLongPress = nil
            onSurfaceTap = nil
            onSurfaceHold = nil
            scrubSurface = .globalCanvasDrag
            dragStartPoint = nil
            dragSampleCount = 0
        }

        func handleTouch(phase: TouchView.TouchPhase, location: CGPoint) {
            guard onScrubFrame != nil || onScrubFrameWithLayout != nil else {
                return
            }
            // WAVJMP1129: while this waveform scrub holds a touch, the clip
            // body pan under it yields, so one drag has one frame owner.
            defer {
                NLEClipBodyDragOwnership.shared.setCanvasTouchActive(
                    hasActiveTouch && scrubSurface == .waveformDrag,
                    owner: self
                )
            }
            switch phase {
            case .began:
                PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
                hasActiveTouch = true
                isScrubbing = false
                didTriggerPlayheadLongPress = false
                awaitingPlayheadLongPress = shouldStartPlayheadLongPress(at: location)
                longPressOrigin = location
                fixedCenterScrubAnchor = scrubAnchorIfNeeded(startLocation: location)
                scrubOriginFrame = fixedCenterScrubAnchor?.frame ?? FrameClockSync.clampedFrame(
                    layout.frame(atViewportX: playheadScreenX, totalFrames: totalFrames),
                    totalFrames: max(1, totalFrames)
                )
                dragStartPoint = location
                dragSampleCount = 1
                surfaceTouch = fixedCenterScrubAnchor.map {
                    (location, $0.frame, uptime(), 0)
                }
                let targetFrame = targetFrame(at: location)

                let touchOnPlayhead = abs(location.x - playheadScreenX) <= Self.playheadLongPressXTolerance
                if touchOnPlayhead {
                    isAwaitingAxisArbitration = true
                    arbitrationStartPoint = location
                } else {
                    isAwaitingAxisArbitration = false
                    arbitrationStartPoint = nil
                }

                onScrubSelectionChanged(true)
                if awaitingPlayheadLongPress && onPlayheadLongPress != nil {
                    schedulePlayheadLongPress()
                } else if !isAwaitingAxisArbitration {
                    beginScrub(targetFrame)
                }
            case .moved:
                guard hasActiveTouch else { return }
                dragSampleCount += 1
                noteMovement(to: location)
                let targetFrame = targetFrame(at: location)

                if isAwaitingAxisArbitration, let startPoint = arbitrationStartPoint {
                    let dx = location.x - startPoint.x
                    let dy = location.y - startPoint.y
                    let distance = hypot(dx, dy)
                    if distance >= TimelineTrackpadGesturePolicy.playheadAxisArbitrationThreshold {
                        if abs(dx) > abs(dy) * TimelineTrackpadGesturePolicy.playheadAxisDominanceRatio {
                            isAwaitingAxisArbitration = false
                            arbitrationStartPoint = nil
                            if awaitingPlayheadLongPress {
                                cancelPendingPlayheadLongPress()
                            }
                            beginScrub(targetFrame)
                        } else if dy > abs(dx) * TimelineTrackpadGesturePolicy.playheadAxisDominanceRatio {
                            isAwaitingAxisArbitration = false
                            arbitrationStartPoint = nil
                            cancelPendingPlayheadLongPress()
                        } else {
                            if abs(dx) > abs(dy) {
                                isAwaitingAxisArbitration = false
                                arbitrationStartPoint = nil
                                beginScrub(targetFrame)
                            } else {
                                isAwaitingAxisArbitration = false
                                arbitrationStartPoint = nil
                                cancelPendingPlayheadLongPress()
                            }
                        }
                    } else {
                        return
                    }
                }

                if awaitingPlayheadLongPress {
                    guard let origin = longPressOrigin else {
                        cancelPendingPlayheadLongPress()
                        beginScrub(targetFrame)
                        return
                    }
                    if abs(location.x - origin.x) <= Self.playheadLongPressCancelDistance {
                        return
                    }
                    cancelPendingPlayheadLongPress()
                    beginScrub(targetFrame)
                }
                if isScrubbing {
                    onScrubFrameWithLayout?(layout, targetFrame, false)
                    onScrubFrame?(targetFrame, false)
                }
            case .ended:
                guard hasActiveTouch else { return }
                defer { PerformanceInteractionIntervalRecorder.shared.end(.scrub) }
                dragSampleCount += 1
                noteMovement(to: location)
                let targetFrame = targetFrame(at: location)
                let wasTapped = isAwaitingAxisArbitration
                isAwaitingAxisArbitration = false
                arbitrationStartPoint = nil
                if awaitingPlayheadLongPress {
                    cancelPendingPlayheadLongPress()
                    if !didTriggerPlayheadLongPress {
                        onScrubFrameWithLayout?(layout, targetFrame, true)
                        onScrubFrame?(targetFrame, true)
                    }
                } else if isScrubbing {
                    onScrubFrameWithLayout?(layout, targetFrame, true)
                    onScrubFrame?(targetFrame, true)
                } else if wasTapped {
                    onScrubFrameWithLayout?(layout, targetFrame, true)
                    onScrubFrame?(targetFrame, true)
                }
                recordUpperNavigationDragSummary(
                    targetFrame: targetFrame,
                    location: location,
                    phase: "ended"
                )
                onScrubSelectionChanged(false)
                isScrubbing = false
                hasActiveTouch = false
                didTriggerPlayheadLongPress = false
                awaitingPlayheadLongPress = false
                longPressOrigin = nil
                fixedCenterScrubAnchor = nil
                scrubOriginFrame = nil
                dragStartPoint = nil
                dragSampleCount = 0
            case .cancelled:
                guard hasActiveTouch else { return }
                PerformanceInteractionIntervalRecorder.shared.cancel(.scrub)
                // Match the touch widget's cancellation contract: once a drag
                // has published a preview, cancellation still sends one
                // terminal sample so preview/coalescer/selection state cannot
                // remain armed after UIKit takes the gesture away.
                finishActiveScrubIfNeeded(at: location)
                recordUpperNavigationDragSummary(
                    targetFrame: targetFrame(at: location),
                    location: location,
                    phase: "cancelled"
                )
                isAwaitingAxisArbitration = false
                arbitrationStartPoint = nil
                onScrubSelectionChanged(false)
                hasActiveTouch = false
                cancelPendingPlayheadLongPress()
                isScrubbing = false
                didTriggerPlayheadLongPress = false
                awaitingPlayheadLongPress = false
                longPressOrigin = nil
                fixedCenterScrubAnchor = nil
                scrubOriginFrame = nil
                dragStartPoint = nil
                dragSampleCount = 0
            case .multitouchClaimed:
                surfaceTouch = nil
                guard hasActiveTouch else { return }
                PerformanceInteractionIntervalRecorder.shared.cancel(.scrub)
                if isScrubbing, let scrubOriginFrame {
                    onScrubFrameWithLayout?(layout, scrubOriginFrame, true)
                    onScrubFrame?(scrubOriginFrame, true)
                }
                isAwaitingAxisArbitration = false
                arbitrationStartPoint = nil
                onScrubSelectionChanged(false)
                hasActiveTouch = false
                cancelPendingPlayheadLongPress()
                isScrubbing = false
                didTriggerPlayheadLongPress = false
                awaitingPlayheadLongPress = false
                longPressOrigin = nil
                fixedCenterScrubAnchor = nil
                self.scrubOriginFrame = nil
                dragStartPoint = nil
                dragSampleCount = 0
            }
        }

        private func noteMovement(to location: CGPoint) {
            guard let touch = surfaceTouch else { return }
            surfaceTouch?.maximumMovement = max(
                touch.maximumMovement,
                hypot(location.x - touch.location.x, location.y - touch.location.y)
            )
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            if gestureRecognizer is UITapGestureRecognizer {
                tapTouch = touch
                tapTouchBeganTimestamp = touch.timestamp
            }
            return true
        }

        @objc func surfaceTapRecognized() {
            // At recognition the touch's timestamp is its lift-off event time.
            let eventElapsed = tapTouch.flatMap { touch in
                tapTouchBeganTimestamp.map { touch.timestamp - $0 }
            }
            tapTouch = nil
            tapTouchBeganTimestamp = nil
            reportSurfaceTap(eventElapsed: eventElapsed)
        }

        /// `eventElapsed` is touch-down to lift-off in event time; without it the
        /// processing clock is the fallback.
        func reportSurfaceTap(eventElapsed: TimeInterval?) {
            guard let touch = surfaceTouch else { return }
            surfaceTouch = nil
            guard TimelineRulerMarkerTapPolicy.isTap(
                    maximumObservedMovement: touch.maximumMovement,
                    elapsed: eventElapsed ?? (uptime() - touch.startedUptime)
                  ),
                  let frame = TimelineRulerMarkerTapPolicy.frame(
                    touchX: touch.location.x,
                    playheadScreenX: playheadScreenX,
                    anchorFrame: touch.anchorFrame,
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames
                  ) else { return }
            onSurfaceTap?(layout, touch.location, frame)
        }

        @objc func surfaceHoldRecognized(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began else { return }
            reportSurfaceHold()
        }

        /// Reports a still touch that outlived the tap window, once, while the
        /// finger is still down. The tap recognizer cannot fire after it.
        func reportSurfaceHold() {
            guard let touch = surfaceTouch,
                  touch.maximumMovement <= TimelineRulerMarkerTapPolicy.maximumMovement,
                  uptime() - touch.startedUptime >= TimelineRulerMarkerTapPolicy.maximumDuration,
                  let frame = TimelineRulerMarkerTapPolicy.frame(
                    touchX: touch.location.x,
                    playheadScreenX: playheadScreenX,
                    anchorFrame: touch.anchorFrame,
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames
                  ) else { return }
            surfaceTouch = nil
            onSurfaceHold?(layout, touch.location, frame)
        }

        private func finishActiveScrubIfNeeded(at location: CGPoint? = nil) {
            guard isScrubbing else { return }
            let targetFrame = location.map(targetFrame(at:))
                ?? FrameClockSync.clampedFrame(
                    fixedCenterScrubAnchor?.frame
                        ?? layout.frame(atViewportX: playheadScreenX, totalFrames: totalFrames),
                    totalFrames: max(1, totalFrames)
                )
            onScrubFrameWithLayout?(layout, targetFrame, true)
            onScrubFrame?(targetFrame, true)
        }

        private func schedulePlayheadLongPress() {
            let workItem = DispatchWorkItem { [weak self] in
                guard let self, let onPlayheadLongPress = self.onPlayheadLongPress else { return }
                guard self.awaitingPlayheadLongPress,
                      self.hasActiveTouch,
                      !self.didTriggerPlayheadLongPress else {
                    return
                }
                self.didTriggerPlayheadLongPress = true
                self.onScrubSelectionChanged(false)
                PerformanceInteractionIntervalRecorder.shared.cancel(.scrub)
                onPlayheadLongPress()
            }
            longPressWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.playheadLongPressDuration, execute: workItem)
        }

        private func cancelPendingPlayheadLongPress() {
            longPressWorkItem?.cancel()
            longPressWorkItem = nil
        }

        private func beginScrub(_ targetFrame: Int) {
            awaitingPlayheadLongPress = false
            isScrubbing = true
            onUserNavigationStarted()
            onScrubFrameWithLayout?(layout, targetFrame, false)
            onScrubFrame?(targetFrame, false)
        }

        private func scrubAnchorIfNeeded(
            startLocation: CGPoint
        ) -> (frame: Int, x: CGFloat)? {
            guard scrubSurface == .waveformDrag
                    || FixedCenterPlayheadScrollPolicy.usesFixedCenter(
                        contentWidth: layout.contentWidth,
                        viewportWidth: layout.viewportWidth
                    ) else {
                return nil
            }
            let layoutFrame = layout.frame(atViewportX: playheadScreenX, totalFrames: totalFrames)
            guard scrubSurface == .waveformDrag else {
                return (frame: layoutFrame, x: startLocation.x)
            }
            // WAVJMP1129: the layout is the one SwiftUI last handed this
            // coordinator and can trail a seek; anchor on the live frame.
            let liveFrame = liveAnchorFrame?()
            let anchorFrame = NLEClipBodyDragOwnershipPolicy.waveformScrubAnchorFrame(
                liveFrame: liveFrame,
                layoutFrame: layoutFrame,
                totalFrames: totalFrames
            )
            AutomationLogger.shared.log(
                "waveform_drag_scrub_anchor",
                fields: [
                    "anchor_frame": .int(anchorFrame),
                    "live_frame": .int(liveFrame ?? -1),
                    "layout_frame": .int(layoutFrame)
                ]
            )
            return (frame: anchorFrame, x: startLocation.x)
        }

        private func targetFrame(at location: CGPoint) -> Int {
            if let fixedCenterScrubAnchor {
                let translationX = location.x - fixedCenterScrubAnchor.x
                if scrubSurface == .waveformDrag {
                    return NLEDragSkimmingPolicy.touchWidgetNavigationFrame(
                        anchorFrame: fixedCenterScrubAnchor.frame,
                        touchTranslationX: translationX,
                        touchSurfaceWidth: layout.viewportWidth,
                        layout: layout,
                        totalFrames: totalFrames,
                        zoomScale: navigationZoomScale,
                        isFitToView: navigationIsFitToView,
                        horizontalSensitivityMultiplier:
                            navigationHorizontalSensitivityMultiplier,
                        isInverted: navigationIsInverted,
                        surface: .waveformDrag
                    )
                }
                let frameDelta = FixedCenterPlayheadScrollPolicy.scrubFrameDelta(
                        dragPointsX: translationX,
                        contentWidth: layout.contentWidth,
                        totalFrames: totalFrames
                    )
                return FrameClockSync.clampedFrame(
                    fixedCenterScrubAnchor.frame + frameDelta,
                    totalFrames: max(1, totalFrames)
                )
            }
            return NLEDragSkimmingPolicy.frame(
                atViewportX: location.x,
                layout: layout,
                totalFrames: totalFrames,
                surface: scrubSurface
            )
        }

        private func recordUpperNavigationDragSummary(
            targetFrame: Int,
            location: CGPoint,
            phase: String
        ) {
            guard scrubSurface == .waveformDrag,
                  let startPoint = dragStartPoint,
                  let anchorFrame = fixedCenterScrubAnchor?.frame else {
                return
            }
            AutomationLogger.shared.log(
                "timeline_upper_navigation_drag_summary",
                fields: [
                    "surface_role": .string(diagnosticSurfaceRole),
                    "recognizer_phase": .string(phase),
                    "recognizer_samples": .int(dragSampleCount),
                    "point_delta_x": .double(Double(location.x - startPoint.x)),
                    "point_delta_y": .double(Double(location.y - startPoint.y)),
                    "anchor_frame": .int(anchorFrame),
                    "target_frame": .int(targetFrame),
                    "target_frame_delta": .int(targetFrame - anchorFrame),
                    "callback_source": .string(
                        "scrubTrackpadPlayheadTimelineNavigation"
                    ),
                    "input_source": .string("waveform_panel"),
                    "uses_overview_seek_throttle": .bool(false)
                ]
            )
        }

        private func shouldStartPlayheadLongPress(at location: CGPoint) -> Bool {
            guard onPlayheadLongPress != nil else { return false }
            return abs(location.x - playheadScreenX) <= Self.playheadLongPressXTolerance
        }
    }

    final class TouchView: UIView {
        enum TouchPhase {
            case began
            case moved
            case ended
            case cancelled
            case multitouchClaimed
        }

        var onTouchPhaseChanged: ((TouchPhase, CGPoint) -> Void)?
        var touchExclusionRects: [CGRect] = []
        private var diagnosticSurfaceRole = ""
        private var trimDiagnosticsEnabled = false
        private var lastExclusionLayoutSignature = ""
        private var lastExcludedPoint = CGPoint(x: -.greatestFiniteMagnitude, y: -.greatestFiniteMagnitude)
        private var lastExcludedPointLogUptime: TimeInterval = 0
        private var suppressesScrubUntilAllTouchesEnd = false

        // The record of what `.began` forwarded, and the only thing the terminal
        // phases may consult. Admissibility is decided once, at `.began`: the
        // policy arms mid-gesture, so re-asking it here would let a touch we
        // already opened a scrub for report itself inadmissible on the way out,
        // and the downstream handler has no other way out of a drag.
        private var trackedTouches: Set<UITouch> = []

        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            backgroundColor = .clear
            isMultipleTouchEnabled = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func configureTrimDiagnostics(
            surfaceRole: String,
            isEnabled: Bool,
            touchExclusionRects: [CGRect]
        ) {
            diagnosticSurfaceRole = surfaceRole
            trimDiagnosticsEnabled = isEnabled
            self.touchExclusionRects = touchExclusionRects

            guard isEnabled else {
                lastExclusionLayoutSignature = ""
                return
            }
            let rectSignature = touchExclusionRects
                .map { "\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width)),\(Int($0.height))" }
                .joined(separator: ";")
            let layoutSignature = [
                surfaceRole,
                "\(Int(bounds.width))x\(Int(bounds.height))",
                rectSignature
            ].joined(separator: "|")
            guard layoutSignature != lastExclusionLayoutSignature else { return }
            lastExclusionLayoutSignature = layoutSignature
            AutomationLogger.shared.log(
                "nle_clip_trim_exclusion_layout",
                fields: [
                    "surface_role": .string(surfaceRole),
                    "bounds_w": .double(Double(bounds.width)),
                    "bounds_h": .double(Double(bounds.height)),
                    "exclusion_rect_count": .int(touchExclusionRects.count),
                    "exclusion_rects": .string(rectSignature),
                    "status": .string(touchExclusionRects.isEmpty ? "empty" : "ok")
                ]
            )
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard super.point(inside: point, with: event) else { return false }
            guard let matchingRect = touchExclusionRects.first(where: { $0.contains(point) }) else {
                return true
            }
            if trimDiagnosticsEnabled,
               event != nil,
               shouldLogExcludedPoint(point) {
                AutomationLogger.shared.log(
                    "nle_clip_trim_scrub_passthrough",
                    fields: [
                        "surface_role": .string(diagnosticSurfaceRole),
                        "touch_x": .double(Double(point.x)),
                        "touch_y": .double(Double(point.y)),
                        "matching_rect_x": .double(Double(matchingRect.minX)),
                        "matching_rect_y": .double(Double(matchingRect.minY)),
                        "matching_rect_w": .double(Double(matchingRect.width)),
                        "matching_rect_h": .double(Double(matchingRect.height)),
                        "exclusion_rect_count": .int(touchExclusionRects.count),
                        "status": .string("passed_through")
                    ]
                )
            }
            return false
        }

        private func shouldLogExcludedPoint(_ point: CGPoint) -> Bool {
            let now = ProcessInfo.processInfo.systemUptime
            let moved = hypot(point.x - lastExcludedPoint.x, point.y - lastExcludedPoint.y) >= 2
            let elapsed = now - lastExcludedPointLogUptime
            guard moved || elapsed >= 0.25 else { return false }
            lastExcludedPoint = point
            lastExcludedPointLogUptime = now
            return true
        }

        // Scrubbing is an editing surface, so a resting palm must never reach the
        // playhead while the Pencil is live. `Set` has no defined order, so an
        // unfiltered `first` lets a palm outrank the Pencil in the same event.
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            PencilInputPolicy.noteTouches(touches)
            let admitted = PencilInputPolicy.admissible(touches)
            guard let point = admitted.first?.location(in: self) else { return }
            if TimelineViewportDirectTouchOwnershipPolicy.becomesMultitouch(
                trackedTouchCount: trackedTouches.count,
                incomingTouchCount: admitted.count
            ) {
                trackedTouches.formUnion(admitted)
                if !suppressesScrubUntilAllTouchesEnd {
                    suppressesScrubUntilAllTouchesEnd = true
                    onTouchPhaseChanged?(.multitouchClaimed, point)
                }
                return
            }
            guard !suppressesScrubUntilAllTouchesEnd else {
                trackedTouches.formUnion(admitted)
                return
            }
            trackedTouches.formUnion(admitted)
            // DIAG (clip-trim scrub-capture): this overlay only reaches touchesBegan
            // for touches it CAPTURED for scrub — i.e. touches point(inside:) did NOT
            // exclude. Logging the captured point + the current exclusion rects tells
            // us, for a trim-arrow touch the owner reports as "scrubs instead of
            // trims", whether the rects were empty (guard failed) or present but
            // geometrically missing the arrow (which axis / how far). Once per
            // touch-down, low volume.
            AutomationLogger.shared.log(
                "nle_scrub_touch_captured_diag",
                fields: [
                    "touch_x": .double(Double(point.x)),
                    "touch_y": .double(Double(point.y)),
                    "bounds_w": .double(Double(bounds.width)),
                    "bounds_h": .double(Double(bounds.height)),
                    "surface_role": .string(diagnosticSurfaceRole),
                    "trim_diagnostics_enabled": .bool(trimDiagnosticsEnabled),
                    "exclusion_rect_count": .int(touchExclusionRects.count),
                    "exclusion_rects": .string(
                        touchExclusionRects
                            .map { "\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width)),\(Int($0.height))" }
                            .joined(separator: ";")
                    ),
                    "inside_any_exclusion": .bool(touchExclusionRects.contains { $0.contains(point) })
                ]
            )
            onTouchPhaseChanged?(.began, point)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard !suppressesScrubUntilAllTouchesEnd else { return }
            // Tracked-ness, not the policy, decides moves: admissibility was
            // decided once at .began. Re-asking here froze a finger scrub the
            // instant a Pencil touch elsewhere armed the policy mid-drag.
            guard let point = touches.first(where: { trackedTouches.contains($0) })?.location(in: self) else { return }
            onTouchPhaseChanged?(.moved, point)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            forwardTerminalPhase(.ended, for: touches)
        }

        // System cancellation (gesture takeover, incoming call, etc.) makes this
        // the delivery path for exactly the touches a naive filter would drop, so
        // it is the worst possible place to consult the policy.
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            forwardTerminalPhase(.cancelled, for: touches)
        }

        // A palm lifting or being cancelled mid-stroke must not end the scrub the
        // Pencil is still driving. Tracked-ness already encodes that: the palm was
        // refused at `.began`, so it is absent here and terminates nothing.
        private func forwardTerminalPhase(_ phase: TouchPhase, for touches: Set<UITouch>) {
            let terminating = touches.intersection(trackedTouches)
            guard !terminating.isEmpty else { return }
            trackedTouches.subtract(terminating)
            if suppressesScrubUntilAllTouchesEnd {
                if trackedTouches.isEmpty {
                    suppressesScrubUntilAllTouchesEnd = false
                }
                return
            }
            onTouchPhaseChanged?(phase, terminating.first?.location(in: self) ?? .zero)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                trackedTouches.removeAll()
                onTouchPhaseChanged?(.cancelled, .zero)
            }
        }
    }
}

// Decoupled TimelineViewportPlayheadView is now defined in TimelinePlayheadView.swift
