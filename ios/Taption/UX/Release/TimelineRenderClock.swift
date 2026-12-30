import AVFoundation
import Combine
import CoreMedia
import Foundation
import QuartzCore
import UIKit
import TaptionCoreEngine

/// Input-frame marker preview routed beside the display clock without changing
/// the document snapshot. The ruler publishes the already-snapped project
/// frame and the retained clip marker consumes that exact value synchronously.
nonisolated enum TimelineMarkerPreviewUpdate: Equatable, Sendable {
    case changed(markerID: String, frame: Int)
    case committed(markerID: String, frame: Int)
    case cancelled(markerID: String)

    var markerID: String {
        switch self {
        case let .changed(markerID, _),
             let .committed(markerID, _),
             let .cancelled(markerID):
            return markerID
        }
    }
}

/// Display-linked render clock for an engine-backed timeline surface. The
/// shared overlay owns the sole playhead clock; retained segment and viewport
/// translation surfaces consume that same sampled frame without mounting a
/// second display link.
/// One scene-scoped CADisplayLink drives every active clock. Each clock samples
/// its player's item timebase READ-ONLY (`CMTimebaseGetTime`; the source-FPS
/// AVPlayer periodic observer stays the model-bookkeeping owner per
/// NLE_GOAL_PROTOCOL) plus its latest viewport transform, and hands consumers a
/// POD `TimelineFrameInput` — no Combine publish or SwiftUI invalidation on the
/// hot path.
///
/// The playhead host uses this only behind `AISS_NLE_RENDER_SPINE`; the explicit
/// regression fallback retains the SwiftUI presentation path.
nonisolated enum TimelineRenderClockHealthLogPolicy {
    static func shouldLog(
        tickCount: UInt64,
        isRenderSpineEnabled: Bool,
        isInteractionActive: Bool,
        isIdleTransition: Bool = false
    ) -> Bool {
        guard isRenderSpineEnabled, !isInteractionActive else { return false }
        return isIdleTransition
            || tickCount == 1
            || tickCount.isMultiple(of: 60)
    }
}

/// Display-link lifecycle state reported as `idle_state` on
/// `timeline_render_clock_health`. Build 658 field data could prove a clock
/// was still ticking at 120Hz with `is_playing=true` long after
/// `video_playback_toggled(is_playing=false)`, but not whether any clock had
/// actually parked its link — every record looked the same. These three states
/// separate "link mounted", "a caller settled it" and "the watchdog had to
/// withdraw a playing claim nobody withdrew".
nonisolated enum TimelineRenderClockIdleState: String {
    /// A display link is mounted and the playback anchor lease is fresh.
    case playing
    /// No display link: a caller settled the clock (stop, scrub, geometry).
    case settled
    /// No display link: the playback-anchor lease expired and the clock
    /// withdrew the stale `isPlaying` claim itself.
    case stalePlaybackAnchor = "stale_playback_anchor"
}

/// Watchdog for a playing claim that is never withdrawn.
///
/// `TimelineRenderClock` only ever withdraws its shared-refresh lease when a
/// caller hands it `isPlaying: false`. The only production callers that hand it
/// `isPlaying: true` sit inside `onReceive(playTimePublisher)`
/// (`TimelineViewportCanvas`, `TimelinePlayheadOverlayComponents`), and
/// `publishLivePlaybackPosition` stops sending the moment playback stops — so
/// a canvas with no `isActuallyPlaying` transition hook keeps the last value it
/// ever saw (`true`) forever. Build 658 field data: after
/// `video_playback_toggled(is_playing=false)` at 17:31:26.939, one clock logged
/// `is_playing=true` with `tick_count` +60 every 500ms (120Hz) until the
/// session ended, burning main-actor time on an idle editor. Worse, no
/// production caller ever calls `attach(player:)`, so `currentSampledTime()`
/// keeps *extrapolating* from `anchorUptime` — a stale playing claim also
/// advances the project frame it hands consumers.
///
/// The playing state is therefore modelled as a lease the model-rate position
/// publisher must renew. Threshold derivation:
/// - `publishLivePlaybackPosition` sends once per changed project frame, so a
///   live playback lease is renewed at source FPS (33.3ms at 30fps).
/// - `missedPublishTolerance` = 8 consecutive missed publishes, an order of
///   magnitude past ordinary scheduling jitter and 8x the 100ms
///   `stallGapThresholdMs` freeze bar, so a real hitch can never idle a
///   genuinely playing clock.
/// - `minimumLeaseMs` floors that for high-FPS sources, and the per-FPS term
///   expands it for slow sources (1fps source -> 8s lease) so the gate stays
///   fail-closed: when the publish cadence cannot be proven stale, the clock
///   keeps running exactly as before.
/// - 663 lowered the floor from 500ms to 250ms. The watchdog is the *backstop*
///   (the stop edge itself is event-driven, see `syncSpinePlaybackStop`), but
///   it still has to land inside the 500ms stop-to-idle budget on its own:
///   `max(250, 8/fps) + one 8.3ms display tick` is 258ms at 60fps, 275ms at
///   30fps and 341ms at 24fps. The 500ms floor could not meet that budget by
///   construction.
/// - Lowering the floor is only safe because of `msSinceLastTick`: a main-actor
///   stall starves the position publisher and the display link *together*, so a
///   tick that arrives with a gap past the 100ms freeze bar proves the
///   publisher never had a turn. 663 field data: after the stop the main actor
///   went silent for ~770ms, and the first tick to run again carried the whole
///   gap. Idling is deferred one tick in that case — the next tick (~8ms) has a
///   fresh gap and either idles the clock or finds the lease renewed by a
///   publish that finally got its turn. Without this, a playback hitch longer
///   than the lease (the same session recorded `max_tick_gap_ms` 171.3) would
///   idle a genuinely playing clock.
/// - Expiry is not destructive either way: resuming playback re-renews the
///   lease and remounts the link on the same run-loop turn (`start()`), and a
///   scrub never claims `isPlaying`, so it can never be gated by this.
nonisolated enum TimelineRenderClockPlaybackLeasePolicy {
    static let minimumLeaseMs: Double = 250
    static let missedPublishTolerance: Double = 8

    /// A tick gap past this proves the main actor was starved, so the position
    /// publisher was starved with it. Deliberately the same already-derived
    /// "user-visible freeze" bar the health gate uses rather than a second
    /// magic number.
    static var starvedTickGapThresholdMs: Double {
        TimelineRenderClockHealthGatePolicy.stallGapThresholdMs
    }

    static func leaseMs(fps: Double) -> Double {
        let normalizedFPS = (fps.isFinite && fps > 0) ? fps : 30
        let publishIntervalMs = 1_000.0 / normalizedFPS
        return max(minimumLeaseMs, publishIntervalMs * missedPublishTolerance)
    }

    /// Worst-case wall-clock budget from the last publish to the parked link,
    /// on a main actor that is not starved. Named so the stop-to-idle contract
    /// can be asserted instead of re-derived by hand.
    static func worstCaseIdleLatencyMs(fps: Double, displayFPS: Int) -> Double {
        leaseMs(fps: fps) + 1_000.0 / Double(max(1, displayFPS))
    }

    static func shouldIdleStalePlayback(
        isPlaying: Bool,
        msSincePlaybackAnchor: Double,
        msSinceLastTick: Double,
        fps: Double
    ) -> Bool {
        guard isPlaying else { return false }
        // Fail closed: an unusable measurement keeps the existing exact path.
        guard msSincePlaybackAnchor.isFinite,
              msSincePlaybackAnchor >= 0 else {
            return false
        }
        guard msSincePlaybackAnchor > leaseMs(fps: fps) else { return false }
        // A starved tick cannot distinguish "playback stopped" from "the
        // publisher never got a turn". Defer to the next tick, which runs on a
        // free main actor ~8ms later.
        guard msSinceLastTick.isFinite,
              msSinceLastTick >= 0,
              msSinceLastTick <= starvedTickGapThresholdMs else {
            return false
        }
        return true
    }
}

/// Gap-based health gate for `timeline_render_clock_health`. Before this
/// existed, `status` was unconditionally `"ok"` — build 654 field data
/// logged 995/995 events as `ok` even though one session's
/// `max_tick_gap_ms` reached `10765.3` (1292x the 120Hz `8.333ms` expected
/// interval), so the metric could never catch a real regression.
///
/// Threshold derivation:
/// - Reference cadences: 120Hz expected tick interval `8.333ms`; 240Hz
///   synchronous-work budget `4.167ms`; display-presentation p95 target
///   `8.333ms` (`AGENTS.md` product contract / `ACTION_ITEMS.md` measured
///   gate).
/// - The existing per-tick "late" bar (`expectedTickIntervalMs * 1.5` ≈
///   `12.5ms`) already flags ordinary scheduling jitter; the measured
///   `late_tick` ratio (0.26%, 23972/9390614) sits just past that
///   fine-grained bar and is expected noise, not itself a `status` failure.
/// - `stallGapThresholdMs` gates on a coarser, session-level signal instead:
///   ~12 consecutively-missed 120Hz frames (~24 missed 240Hz sync windows,
///   ~8x the per-tick late bar) is unambiguously a user-visible freeze, yet
///   two orders of magnitude below the multi-second gaps a background/
///   foreground cycle produces (measured p95/max `10765.3ms`, 916 sessions
///   over 1000ms). 100ms also matches the classic HCI "perceptible delay"
///   threshold, independent of this codebase.
/// - Background/foreground transitions are excluded structurally (see
///   `TimelineRenderClock.noteBackgroundTransition()`), not guessed from
///   gap magnitude, so this threshold only has to answer "is this a real
///   foreground stall" — it does not also have to distinguish backgrounding
///   by duration.
nonisolated enum TimelineRenderClockHealthGatePolicy {
    static let stallGapThresholdMs: Double = 100

    static func status(
        maxTickGapMs: Double,
        hadBackgroundTransition: Bool
    ) -> String {
        if maxTickGapMs > stallGapThresholdMs {
            return "stall_gap_exceeded"
        }
        if hadBackgroundTransition {
            return "backgrounded"
        }
        return "ok"
    }
}

#if DEBUG
/// DEBUG-only pairing ledger for the clock's background-notification observer.
///
/// 667 field evidence: `timeline_render_clock_health` reported `instance_id`
/// values spanning 1...4563 across a ~2h session while only 27 instances ever
/// logged a tick (20 of those exactly once), in bursts such as 4014-4020 and
/// 4527-4533. Every one of those constructions also registered and tore down a
/// `didEnterBackgroundNotification` observer. Counting registration in `init`
/// and removal in `deinit` is what makes "no observer outlives its clock"
/// assertable instead of inferred.
///
/// `nonisolated(unsafe)`: `deinit` is not actor-isolated, so the removal side
/// cannot touch main-actor state. Every production construction and teardown
/// happens on the main actor, and the whole ledger is compiled out of release
/// builds — it must never be read by product code.
nonisolated enum TimelineRenderClockInstrumentation {
    nonisolated(unsafe) private(set) static var backgroundObserverRegistrationCount: UInt64 = 0
    nonisolated(unsafe) private(set) static var backgroundObserverRemovalCount: UInt64 = 0

    static func noteBackgroundObserverRegistered() {
        backgroundObserverRegistrationCount &+= 1
    }

    static func noteBackgroundObserverRemoved() {
        backgroundObserverRemovalCount &+= 1
    }
}
#endif

/// Paused render work is versioned and consumed once. A repeated document
/// generation is not a second visual mutation, while unversioned dirtiness
/// covers geometry, time-anchor and retained-host configuration changes that
/// do not advance the document version.
nonisolated struct TimelineRenderClockDirtyGenerationState: Equatable, Sendable {
    private(set) var pendingGeneration: UInt64?
    private(set) var lastSettledGeneration: UInt64?
    private(set) var hasUnversionedDirty = false

    var needsSettlement: Bool {
        pendingGeneration != nil || hasUnversionedDirty
    }

    @discardableResult
    mutating func markDirty(generation: UInt64) -> Bool {
        guard generation != pendingGeneration else { return false }
        guard pendingGeneration != nil || generation != lastSettledGeneration else {
            return false
        }
        pendingGeneration = generation
        return true
    }

    mutating func markUnversionedDirty() {
        hasUnversionedDirty = true
    }

    mutating func didSettle() {
        if let pendingGeneration {
            lastSettledGeneration = pendingGeneration
        }
        pendingGeneration = nil
        hasUnversionedDirty = false
    }

    mutating func discardPendingWork() {
        pendingGeneration = nil
        hasUnversionedDirty = false
    }
}

/// One display-link driver per UI scene. Timeline canvases keep independent
/// clocks and frame anchors, but their playback leases share this coordinator
/// instead of each mounting an otherwise identical `CADisplayLink`.
///
/// Canvas construction may happen before a window is attached. The default
/// resolver therefore uses the foreground key-window scene when one exists and
/// falls back to `.mainScreen` only during headless/test construction. The
/// scene identifier and coordinator remain injectable for deterministic tests.
nonisolated struct SceneDisplayRefreshTick: Equatable, Sendable {
    let timestamp: CFTimeInterval
    let targetTimestamp: CFTimeInterval
    let duration: CFTimeInterval
    let sampleUptime: TimeInterval
    let hasExplicitSampleUptime: Bool

    init(
        timestamp: CFTimeInterval,
        targetTimestamp: CFTimeInterval,
        duration: CFTimeInterval,
        sampleUptime: TimeInterval = ProcessInfo.processInfo.systemUptime,
        hasExplicitSampleUptime: Bool = false
    ) {
        self.timestamp = timestamp
        self.targetTimestamp = targetTimestamp
        self.duration = duration
        self.sampleUptime = sampleUptime
        self.hasExplicitSampleUptime = hasExplicitSampleUptime
    }
}

nonisolated enum SceneDisplayRefreshLeaseReason: String, Sendable {
    case timelineRenderClock
    case videoPlaybackTimeMailbox
    case legacyTimelinePlayback
    case timelineDragPreview
    case timelineDragEdgeAutoScroll

    /// Deterministic phase order inside one shared `CADisplayLink` tick:
    /// AVPlayer time mailbox drains strictly before any render clock samples.
    var dispatchPriority: Int {
        switch self {
        case .videoPlaybackTimeMailbox: return 0
        case .timelineDragPreview: return 1
        case .timelineDragEdgeAutoScroll: return 2
        case .timelineRenderClock: return 3
        case .legacyTimelinePlayback: return 4
        }
    }
}

@MainActor
protocol SceneDisplayRefreshClient: AnyObject {
    func sceneDisplayRefreshDidTick(_ tick: SceneDisplayRefreshTick)
}

@MainActor
final class SceneDisplayRefreshCoordinator {
    nonisolated struct SceneID: Hashable, Sendable {
        let rawValue: String

        static let mainScreen = SceneID(rawValue: "main-screen")

        @MainActor
        static var current: SceneID {
            let windowScenes = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
            let foregroundScenes = windowScenes.filter {
                $0.activationState == .foregroundActive
                    || $0.activationState == .foregroundInactive
            }
            let scene = foregroundScenes.first(where: { candidate in
                candidate.windows.contains { $0.isKeyWindow }
            }) ?? foregroundScenes.first ?? windowScenes.first
            guard let scene else { return .mainScreen }
            return SceneID(rawValue: scene.session.persistentIdentifier)
        }
    }

    private final class WeakClient {
        weak var client: (any SceneDisplayRefreshClient)?
        var reason: SceneDisplayRefreshLeaseReason
        let registrationOrder: UInt64
        var isActive = true

        init(
            _ client: any SceneDisplayRefreshClient,
            reason: SceneDisplayRefreshLeaseReason,
            registrationOrder: UInt64
        ) {
            self.client = client
            self.reason = reason
            self.registrationOrder = registrationOrder
        }
    }

    private struct SharedPlaybackAnchorKey: Equatable {
        let fallbackTimeMicros: Int64
        let isPlaying: Bool
    }

    /// Maximum window within which multiple canvases receiving the same
    /// `playTimePublisher` broadcast lock onto the identical `anchorUptime`.
    private static let sharedAnchorCoalesceWindow: TimeInterval = 0.05

    let sceneID: SceneID
    private var displayLink: CADisplayLink?
    private var clients: [ObjectIdentifier: WeakClient] = [:]
    private var pendingClients: [ObjectIdentifier: WeakClient] = [:]
    private var orderedClientBoxes: [WeakClient] = []
    private var isClientOrderDirty = false
    private var nextRegistrationOrder: UInt64 = 0
    private var isDispatchingTick = false
    private var needsPruning = false
    private var lastSharedPlaybackAnchorKey: SharedPlaybackAnchorKey?
    private var lastSharedPlaybackAnchorUptime: TimeInterval = 0
    private(set) var displayLinkMountCount: UInt64 = 0

    var isDisplayLinkActive: Bool { displayLink != nil }

    var activeClientCount: Int {
        let activeClients = clients.values.reduce(into: 0) { count, client in
            if client.isActive, client.client != nil { count += 1 }
        }
        let activePendingClients = pendingClients.values.reduce(into: 0) {
            count, client in
            if client.isActive, client.client != nil { count += 1 }
        }
        return activeClients + activePendingClients
    }

    init(sceneID: SceneID) {
        self.sceneID = sceneID
    }

    deinit {
        displayLink?.invalidate()
    }

    /// Coalesces `anchorUptime` across sibling `TimelineRenderClock`s that
    /// receive the same `playTimePublisher` frame within one broadcast window.
    func resolvedSharedAnchorUptime(
        resolvedFallbackTime: TimeInterval,
        isPlaying: Bool,
        now: TimeInterval
    ) -> TimeInterval {
        guard isPlaying else {
            lastSharedPlaybackAnchorKey = nil
            return now
        }
        let key = SharedPlaybackAnchorKey(
            fallbackTimeMicros: Int64((resolvedFallbackTime * 1_000_000).rounded()),
            isPlaying: isPlaying
        )
        if lastSharedPlaybackAnchorKey == key,
           now >= lastSharedPlaybackAnchorUptime,
           now - lastSharedPlaybackAnchorUptime <= Self.sharedAnchorCoalesceWindow {
            return lastSharedPlaybackAnchorUptime
        }
        lastSharedPlaybackAnchorKey = key
        lastSharedPlaybackAnchorUptime = now
        return now
    }

    func acquireContinuousLease(
        reason: SceneDisplayRefreshLeaseReason,
        client: any SceneDisplayRefreshClient
    ) {
        let id = ObjectIdentifier(client)
        if let existing = clients[id] ?? pendingClients[id] {
            // An address can be reused after a weak client deallocates but
            // before the next display callback prunes its box.
            existing.client = client
            if existing.reason != reason {
                existing.reason = reason
                isClientOrderDirty = true
            }
            existing.isActive = true
        } else {
            nextRegistrationOrder &+= 1
            let box = WeakClient(
                client,
                reason: reason,
                registrationOrder: nextRegistrationOrder
            )
            if isDispatchingTick {
                pendingClients[id] = box
            } else {
                clients[id] = box
                isClientOrderDirty = true
            }
        }
        mountDisplayLinkIfNeeded()
    }

    func releaseLease(_ client: any SceneDisplayRefreshClient) {
        let id = ObjectIdentifier(client)
        clients[id]?.isActive = false
        pendingClients[id] = nil
        needsPruning = true
        guard !isDispatchingTick else { return }
        pruneClientsAndParkIfEmpty()
    }

    func hasLease(for client: any SceneDisplayRefreshClient) -> Bool {
        let id = ObjectIdentifier(client)
        if let client = clients[id] ?? pendingClients[id] {
            return client.isActive && client.client != nil
        }
        return false
    }

    private func rebuildOrderedClientBoxesIfNeeded() {
        guard isClientOrderDirty else { return }
        orderedClientBoxes = clients.values.sorted { lhs, rhs in
            if lhs.reason.dispatchPriority != rhs.reason.dispatchPriority {
                return lhs.reason.dispatchPriority < rhs.reason.dispatchPriority
            }
            return lhs.registrationOrder < rhs.registrationOrder
        }
        isClientOrderDirty = false
    }

    fileprivate func displayLinkDidTick(_ tick: SceneDisplayRefreshTick) {
        rebuildOrderedClientBoxesIfNeeded()
        isDispatchingTick = true
        var renderClockWaveTick: SceneDisplayRefreshTick?
        for client in orderedClientBoxes where client.isActive {
            guard let target = client.client else {
                client.isActive = false
                needsPruning = true
                continue
            }
            let effectiveTick: SceneDisplayRefreshTick
            if client.reason == .timelineRenderClock {
                if let renderClockWaveTick {
                    effectiveTick = renderClockWaveTick
                } else {
                    let waveSampleUptime = tick.hasExplicitSampleUptime
                        ? tick.sampleUptime
                        : ProcessInfo.processInfo.systemUptime
                    let wave = SceneDisplayRefreshTick(
                        timestamp: tick.timestamp,
                        targetTimestamp: tick.targetTimestamp,
                        duration: tick.duration,
                        sampleUptime: waveSampleUptime,
                        hasExplicitSampleUptime: tick.hasExplicitSampleUptime
                    )
                    renderClockWaveTick = wave
                    effectiveTick = wave
                }
            } else {
                effectiveTick = tick
            }
            target.sceneDisplayRefreshDidTick(effectiveTick)
        }
        isDispatchingTick = false

        if !pendingClients.isEmpty {
            for (id, client) in pendingClients where client.isActive {
                clients[id] = client
            }
            pendingClients.removeAll(keepingCapacity: true)
            isClientOrderDirty = true
        }
        if needsPruning || !hasActiveClient {
            pruneClientsAndParkIfEmpty()
        }
    }

#if DEBUG
    /// Exercises one shared coordinator callback without waiting for a real
    /// run-loop turn.
    func displayLinkTickForTesting(
        timestamp: CFTimeInterval = CACurrentMediaTime(),
        targetTimestamp: CFTimeInterval? = nil,
        duration: CFTimeInterval = 1.0 / 120.0,
        sampleUptime: TimeInterval? = nil
    ) {
        displayLinkDidTick(
            SceneDisplayRefreshTick(
                timestamp: timestamp,
                targetTimestamp: targetTimestamp ?? timestamp + duration,
                duration: duration,
                sampleUptime: sampleUptime ?? ProcessInfo.processInfo.systemUptime,
                hasExplicitSampleUptime: sampleUptime != nil
            )
        )
    }
#endif

    private var hasActiveClient: Bool {
        clients.values.contains { $0.isActive && $0.client != nil }
            || pendingClients.values.contains { $0.isActive && $0.client != nil }
    }

    private func mountDisplayLinkIfNeeded() {
        guard displayLink == nil, hasActiveClient else { return }
        let link = CADisplayLink(
            target: SceneDisplayRefreshCoordinatorTargetProxy(target: self),
            selector: #selector(
                SceneDisplayRefreshCoordinatorTargetProxy.displayLinkDidTick(_:)
            )
        )
        let displayFPS = PlaybackRefreshClock.supportedDisplayFPS()
        let maxFPS = Float(displayFPS)
        let minFPS = Float(
            PlaybackRefreshClock.preferredFrameRateMinimum(
                forDisplayFPS: displayFPS
            )
        )
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: minFPS,
            maximum: maxFPS,
            preferred: maxFPS
        )
        link.add(to: .main, forMode: .common)
        displayLink = link
        displayLinkMountCount &+= 1
    }

    private func pruneClientsAndParkIfEmpty() {
        if needsPruning {
            let previousCount = clients.count
            clients = clients.filter { _, client in
                client.isActive && client.client != nil
            }
            if clients.count != previousCount {
                isClientOrderDirty = true
            }
            needsPruning = false
        }
        guard !hasActiveClient else { return }
        displayLink?.invalidate()
        displayLink = nil
    }
}

@MainActor
private final class SceneDisplayRefreshCoordinatorTargetProxy: NSObject {
    weak var target: SceneDisplayRefreshCoordinator?

    init(target: SceneDisplayRefreshCoordinator) {
        self.target = target
    }

    @objc func displayLinkDidTick(_ displayLink: CADisplayLink) {
        target?.displayLinkDidTick(
            SceneDisplayRefreshTick(
                timestamp: displayLink.timestamp,
                targetTimestamp: displayLink.targetTimestamp,
                duration: displayLink.duration
            )
        )
    }
}

@MainActor
final class SceneDisplayRefreshCoordinatorRegistry {
    static let shared = SceneDisplayRefreshCoordinatorRegistry()

    private var coordinators:
        [SceneDisplayRefreshCoordinator.SceneID: SceneDisplayRefreshCoordinator] = [:]

    func coordinator(
        for sceneID: SceneDisplayRefreshCoordinator.SceneID
    ) -> SceneDisplayRefreshCoordinator {
        if let coordinator = coordinators[sceneID] {
            return coordinator
        }
        let coordinator = SceneDisplayRefreshCoordinator(sceneID: sceneID)
        coordinators[sceneID] = coordinator
        return coordinator
    }
}

/// Retained holder so a SwiftUI surface constructs its clock exactly once.
///
/// IMPORTANT!! `@State private var clock = TimelineRenderClock()` evaluates
/// `TimelineRenderClock()` every time SwiftUI re-creates the view STRUCT, not
/// once per view lifecycle. SwiftUI keeps the first value and discards the rest,
/// but the construction cost — including a `NotificationCenter` observer
/// registration and its matching `deinit` removal — is paid on every parent
/// redraw. That is the measured source of the 667 instance-ID burn rate.
/// `@StateObject` takes its initial value as an `@autoclosure`, so the clock is
/// built once, when SwiftUI installs the storage, and never again for that view
/// identity.
///
/// IMPORTANT!! This type MUST NEVER gain an `@Published` property or call
/// `objectWillChange.send()`. The whole retained render spine exists because a
/// published value lands in a *later* SwiftUI view-update pass (see
/// `TimelineLiveSurfacePresentationPolicy.gpuResidentBaseSurfaceRoles`); ticks
/// mutate CALayers directly and must never round-trip through a view update.
/// The `ObservableObject` conformance here is storage plumbing for
/// `@StateObject` only — this object never publishes anything, so no view is
/// ever invalidated by it.
///
/// One store per view keeps the existing ownership contract intact: every
/// canvas still owns its own `TimelineRenderClock`, and `instanceID` still
/// names which clock produced a lane's project frame.
@MainActor
final class TimelineRenderClockStore: ObservableObject {
    let clock: TimelineRenderClock

    init(
        sceneID: SceneDisplayRefreshCoordinator.SceneID? = nil,
        refreshCoordinator: SceneDisplayRefreshCoordinator? = nil
    ) {
        clock = TimelineRenderClock(
            sceneID: sceneID,
            refreshCoordinator: refreshCoordinator
        )
    }
}

@MainActor
final class TimelineRenderClock: SceneDisplayRefreshClient {
    var trimClock = NLETrimClock.identity
    var usesExpandedTrimFrames = false
    /// Consumer callback; must be allocation-free and cheap (layer transform
    /// mutation class of work only).
    typealias FrameConsumer = (TimelineSnapshot, TimelineFrameInput) -> Void
    typealias MarkerPreviewConsumer = (TimelineMarkerPreviewUpdate) -> Void
    /// Stable per-session identity so a lane record can name the clock that
    /// produced its project frame. Build 660 field records could prove that
    /// `waveform_panel`/`waveform_clip_overlay` were frozen but not that they
    /// were driven by a *different* clock instance from `subtitle_frame_track`;
    /// every canvas owns its own `TimelineRenderClock`, so that distinction is
    /// the first thing a lane divergence has to answer.
    private static var nextInstanceID: UInt64 = 0
    let instanceID: UInt64

#if DEBUG
    /// Clocks constructed in this process so far. `instanceID` is handed out
    /// from the same counter, so this is exactly "how many times did anything
    /// run `TimelineRenderClock()`" — the quantity 667 could only observe
    /// indirectly, through the gaps between logged `instance_id` values.
    static var instanceCreationCountForTesting: UInt64 { nextInstanceID }
#endif
    typealias SceneConsumer = (
        TimelineSceneSnapshot,
        TimelinePresentationPacket
    ) -> Void

    private let refreshCoordinator: SceneDisplayRefreshCoordinator
    private(set) var refreshSceneID: SceneDisplayRefreshCoordinator.SceneID
    private weak var player: AVPlayer?
    private var snapshot: TimelineSnapshot = .empty
    private var sceneSnapshot: TimelineSceneSnapshot = .empty
    private var contentOffsetX: CGFloat = 0
    private var contentWidth: CGFloat = 0
    private var viewportWidth: CGFloat = 0
    private var isPlaying = false
    private var fallbackTime: TimeInterval = 0
    /// Whether any caller has installed a paused/live playhead time on this
    /// clock yet. Attach-time seeding is allowed exactly once; after that the
    /// time anchor belongs to the live position publisher and a reconfiguring
    /// surface must not rewind it (see `seedViewport`).
    private(set) var hasTimeAnchor = false
    private var anchorUptime: TimeInterval = 0
    private var consumer: FrameConsumer?
    private var consumerOwnerID: ObjectIdentifier?
    private var segmentSurfaceConsumer: FrameConsumer?
    private var segmentSurfaceConsumerOwnerID: ObjectIdentifier?
    private var segmentSurfaceConsumerOwnerRole = "none"
    private var segmentSurfaceConsumerWiringGeneration: UInt64 = 0
    /// Direct retained-marker input route. It is deliberately not a display
    /// link consumer: drag input applies the visible frame before the callback
    /// returns, while playback/pinch projection remains clock-driven.
    private var markerPreviewConsumer: MarkerPreviewConsumer?
    private var markerPreviewConsumerOwnerID: ObjectIdentifier?
    /// A canvas may own more than one independently materialized retained
    /// page (for example waveform/ruler plus clip chrome). Every page must
    /// consume the exact same sampled project frame before the display tick
    /// completes; replacing a single slot would freeze whichever page
    /// registered first.
    private var contentTranslationConsumers:
        [ObjectIdentifier: FrameConsumer] = [:]
    private var sceneConsumers: [ObjectIdentifier: SceneConsumer] = [:]
    /// Generation of the `TimelinePresentationPacket` this clock published most
    /// recently.
    ///
    /// IMPORTANT!! Owner contract 8: the whole app's time is one frame-based
    /// variable and every surface must be able to name the shared value it
    /// consumed. `TimelinePresentationPacket` carries that identity, but only
    /// the Metal scene consumer receives the packet — the retained ruler,
    /// waveform, clip and subtitle lanes receive the POD `TimelineFrameInput`
    /// built inside the SAME `tickOnce()` and had no way to name the generation
    /// they consumed. That is why `presented_generation` existed for exactly one
    /// surface and every other lane was fail-open on generation identity.
    ///
    /// Reading it during a consumer callback is exact: `tickOnce()` increments
    /// this and builds the packet BEFORE the first consumer runs, so a lane that
    /// stamps its record with this value stamps the generation it is being
    /// driven by. Reporting only — it must never enter `isSynchronized`, which
    /// stays a frame/translation contract.
    private(set) var presentationGeneration: UInt64 = 0
    private(set) var tickCount: UInt64 = 0

    // Retained-path clock health telemetry. This clock only runs behind
    // AISS_NLE_RENDER_SPINE (default on). Keep active-interaction work to
    // scalar math; dictionary construction and log dispatch happen only while
    // the editor is idle.
    private let displayFPS = PlaybackRefreshClock.supportedDisplayFPS()
    private var lastTickUptime: TimeInterval = 0
    private(set) var lateTickCount: UInt64 = 0
    private(set) var maxTickGapMs: Double = 0
    // The OS suspends CADisplayLink firing while backgrounded without ever
    // calling this clock's own pause(), so without tracking this the first
    // tick after returning to foreground would compute its gap against a
    // stale pre-background `lastTickUptime` — exactly the 10-second-order
    // gaps the field data shows. `noteBackgroundTransition()` excludes that
    // tick the same way the manual pause/resume path already does.
    private(set) var backgroundTransitionCount: UInt64 = 0
    private var backgroundTransitionSinceLastLog = false
    private var backgroundTransitionObserver: NSObjectProtocol?

    /// Uptime of the last renewal of the playing claim (see
    /// `TimelineRenderClockPlaybackLeasePolicy`). Renewed by `start()`, which
    /// every `isPlaying: true` entry point funnels through, so no future
    /// caller can mount the link without also renewing the lease.
    private var playbackLeaseUptime: TimeInterval = 0
    private var didIdleStalePlayback = false
    private var dirtyGenerationState = TimelineRenderClockDirtyGenerationState()

    /// Whether this clock currently owns a lease on its scene's shared display
    /// link. Another clock in the same scene may keep the physical link mounted
    /// after this clock parks; that does not make this clock active.
    var isDisplayLinkActive: Bool {
        refreshCoordinator.hasLease(for: self)
    }

    /// Playback ownership is distinct from a mounted refresh lease. Paused
    /// dirty settlement also mounts a one-shot lease, but must not block a
    /// newly materialized surface from adopting its committed zoom geometry.
    var hasActivePlaybackClaim: Bool { isPlaying }

    var pendingDirtyGeneration: UInt64? {
        dirtyGenerationState.pendingGeneration
    }

    var lastSettledDirtyGeneration: UInt64? {
        dirtyGenerationState.lastSettledGeneration
    }

    #if DEBUG
    /// D-3 diagnostics: the content offset a tick WOULD publish right now.
    ///
    /// Read-only and off every tick path — the sole caller is the retained
    /// lane residency probe's accessibility read, which only happens under an
    /// attached accessibility client (XCUI/VoiceOver). It exists so the live
    /// offset can be captured in the SAME call as the probe's measured screen
    /// frame; sampling it from a separate row would not be joinable.
    var diagnosticSampledContentOffsetX: CGFloat {
        contentOffsetXForSampledTime(currentSampledTime())
    }
    #endif

    var idleState: TimelineRenderClockIdleState {
        if isPlaying, isDisplayLinkActive { return .playing }
        return didIdleStalePlayback ? .stalePlaybackAnchor : .settled
    }

    private var expectedTickIntervalMs: Double {
        1_000.0 / Double(max(1, displayFPS))
    }

#if DEBUG
    /// Number of forced idle-transition health records this clock actually
    /// emitted. 663 could not tell "the stop edge worked silently" from "the
    /// stop edge never ran", so the emission itself is what tests assert.
    private(set) var idleTransitionRecordCount: UInt64 = 0

    private var uptimeProviderOverride: (() -> TimeInterval)?

    func setUptimeProviderForTesting(_ provider: (() -> TimeInterval)?) {
        uptimeProviderOverride = provider
    }

    func tickForTesting() {
        tickOnce()
    }

    /// Exercises the exact path `CADisplayLink` drives, so the stale-playback
    /// watchdog can be reproduced deterministically without a live run loop.
    func displayLinkTickForTesting() {
        displayLinkDidTick()
    }

    /// Exercises the exact path `didEnterBackgroundNotification` drives, so
    /// tests can reproduce a background/foreground cycle deterministically.
    func simulateBackgroundTransitionForTesting() {
        noteBackgroundTransition()
    }
#endif

    init(
        sceneID: SceneDisplayRefreshCoordinator.SceneID? = nil,
        refreshCoordinator: SceneDisplayRefreshCoordinator? = nil
    ) {
        Self.nextInstanceID &+= 1
        instanceID = Self.nextInstanceID
        let resolvedCoordinator = refreshCoordinator
            ?? SceneDisplayRefreshCoordinatorRegistry.shared.coordinator(
                for: sceneID ?? .current
            )
        self.refreshCoordinator = resolvedCoordinator
        refreshSceneID = resolvedCoordinator.sceneID
        backgroundTransitionObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.noteBackgroundTransition()
            }
        }
#if DEBUG
        TimelineRenderClockInstrumentation.noteBackgroundObserverRegistered()
#endif
    }

    deinit {
        if let backgroundTransitionObserver {
            NotificationCenter.default.removeObserver(backgroundTransitionObserver)
#if DEBUG
            TimelineRenderClockInstrumentation.noteBackgroundObserverRemoved()
#endif
        }
    }

    // MARK: - Wiring

    func attach(player: AVPlayer?) {
        self.player = player
        dirtyGenerationState.markUnversionedDirty()
        schedulePausedDirtySettlementIfNeeded()
    }

    func setConsumer(_ consumer: FrameConsumer?) {
        consumerOwnerID = nil
        self.consumer = consumer
        if consumer == nil {
            stopIfNoConsumers()
        } else {
            consumerDidAttach()
        }
    }

    func setConsumer(owner: AnyObject, _ consumer: @escaping FrameConsumer) {
        consumerOwnerID = ObjectIdentifier(owner)
        self.consumer = consumer
        consumerDidAttach()
    }

    func removeConsumer(owner: AnyObject) {
        guard consumerOwnerID == ObjectIdentifier(owner) else { return }
        consumerOwnerID = nil
        consumer = nil
        stopIfNoConsumers()
    }

    /// Slice-2 spine: second consumer slot for the retained segment
    /// surface host, which mounts BELOW the SwiftUI content while the
    /// playhead host stays above it. Same per-vsync contract as
    /// `setConsumer`.
    func setSegmentSurfaceConsumer(_ consumer: FrameConsumer?) {
        let previousOwnerID = segmentSurfaceConsumerOwnerID
        let previousRole = segmentSurfaceConsumerOwnerRole
        segmentSurfaceConsumerOwnerID = nil
        self.segmentSurfaceConsumer = consumer
        segmentSurfaceConsumerOwnerRole = consumer == nil
            ? "none"
            : "legacy_unowned"
        segmentSurfaceConsumerWiringGeneration &+= 1
        recordSegmentSurfaceConsumerWiring(
            action: consumer == nil ? "unregistered" : "registered",
            previousOwnerID: previousOwnerID,
            previousRole: previousRole,
            requestedOwnerID: nil,
            requestedRole: segmentSurfaceConsumerOwnerRole,
            removalOwnerID: nil
        )
        if consumer == nil {
            stopIfNoConsumers()
        } else {
            consumerDidAttach()
        }
    }

    func setSegmentSurfaceConsumer(
        owner: AnyObject,
        role: String = "unspecified",
        _ consumer: @escaping FrameConsumer
    ) {
        let requestedOwnerID = ObjectIdentifier(owner)
        let previousOwnerID = segmentSurfaceConsumerOwnerID
        let previousRole = segmentSurfaceConsumerOwnerRole
        let action: String
        if previousOwnerID == nil {
            action = "registered"
        } else if previousOwnerID == requestedOwnerID {
            action = "updated"
        } else {
            action = "replaced"
        }
        segmentSurfaceConsumerOwnerID = requestedOwnerID
        segmentSurfaceConsumerOwnerRole = role
        segmentSurfaceConsumer = consumer
        segmentSurfaceConsumerWiringGeneration &+= 1
        recordSegmentSurfaceConsumerWiring(
            action: action,
            previousOwnerID: previousOwnerID,
            previousRole: previousRole,
            requestedOwnerID: requestedOwnerID,
            requestedRole: role,
            removalOwnerID: nil
        )
        consumerDidAttach()
    }

    func removeSegmentSurfaceConsumer(owner: AnyObject) {
        let removalOwnerID = ObjectIdentifier(owner)
        let previousOwnerID = segmentSurfaceConsumerOwnerID
        let previousRole = segmentSurfaceConsumerOwnerRole
        guard previousOwnerID == removalOwnerID else {
            segmentSurfaceConsumerWiringGeneration &+= 1
            recordSegmentSurfaceConsumerWiring(
                action: "remove_ignored",
                previousOwnerID: previousOwnerID,
                previousRole: previousRole,
                requestedOwnerID: previousOwnerID,
                requestedRole: previousRole,
                removalOwnerID: removalOwnerID
            )
            return
        }
        segmentSurfaceConsumerOwnerID = nil
        segmentSurfaceConsumer = nil
        segmentSurfaceConsumerOwnerRole = "none"
        segmentSurfaceConsumerWiringGeneration &+= 1
        recordSegmentSurfaceConsumerWiring(
            action: "unregistered",
            previousOwnerID: previousOwnerID,
            previousRole: previousRole,
            requestedOwnerID: nil,
            requestedRole: "none",
            removalOwnerID: removalOwnerID
        )
        stopIfNoConsumers()
    }

    private func recordSegmentSurfaceConsumerWiring(
        action: String,
        previousOwnerID: ObjectIdentifier?,
        previousRole: String,
        requestedOwnerID: ObjectIdentifier?,
        requestedRole: String,
        removalOwnerID: ObjectIdentifier?
    ) {
        AutomationLogger.shared.log(
            "timeline_render_clock_segment_consumer_wiring",
            fields: [
                "clock_instance_id": .string(String(instanceID)),
                "wiring_generation": .string(
                    String(segmentSurfaceConsumerWiringGeneration)
                ),
                "action": .string(action),
                "previous_owner_id": .string(
                    previousOwnerID.map { String(describing: $0) } ?? "none"
                ),
                "previous_owner_role": .string(previousRole),
                "current_owner_id": .string(
                    requestedOwnerID.map { String(describing: $0) } ?? "none"
                ),
                "current_owner_role": .string(requestedRole),
                "removal_owner_id": .string(
                    removalOwnerID.map { String(describing: $0) } ?? "none"
                ),
                "consumer_present": .bool(segmentSurfaceConsumer != nil),
                "owner_replaced": .bool(action == "replaced"),
                "remove_ignored": .bool(action == "remove_ignored"),
                "snapshot_document_version": .string(
                    String(snapshot.documentVersion)
                ),
                "content_offset_x": .double(Double(contentOffsetX)),
                "content_width": .double(Double(contentWidth)),
                "viewport_width": .double(Double(viewportWidth)),
                "presentation_generation": .string(
                    String(presentationGeneration)
                ),
                "tick_count": .string(String(tickCount)),
                "display_link_active": .bool(isDisplayLinkActive),
                "status": .string(
                    action == "remove_ignored" || action == "replaced"
                        ? "attention"
                        : "recorded"
                )
            ]
        )
    }

    func setMarkerPreviewConsumer(
        owner: AnyObject,
        _ consumer: @escaping MarkerPreviewConsumer
    ) {
        markerPreviewConsumerOwnerID = ObjectIdentifier(owner)
        markerPreviewConsumer = consumer
    }

    func removeMarkerPreviewConsumer(owner: AnyObject) {
        guard markerPreviewConsumerOwnerID == ObjectIdentifier(owner) else {
            return
        }
        markerPreviewConsumerOwnerID = nil
        markerPreviewConsumer = nil
    }

    /// Synchronous by contract: no display-link tick, SwiftUI invalidation or
    /// document mutation is allowed between the ruler input and clip marker.
    func publishMarkerPreview(_ update: TimelineMarkerPreviewUpdate) {
        markerPreviewConsumer?(update)
    }

    /// Retained viewport-content transform. The consumer must only publish the
    /// sampled scalar offset to the narrow SwiftUI translation wrapper; it must
    /// never rebuild segment geometry or mutate the document per display tick.
    func setContentTranslationConsumer(
        owner: AnyObject,
        _ consumer: @escaping FrameConsumer
    ) {
        contentTranslationConsumers[ObjectIdentifier(owner)] = consumer
        consumerDidAttach()
    }

    /// A retained SwiftUI host can be replaced before its old controller's
    /// dismantle callback arrives. Removal is owner-scoped so late teardown
    /// cannot clear either the replacement or a sibling retained page.
    func removeContentTranslationConsumer(owner: AnyObject) {
        contentTranslationConsumers[ObjectIdentifier(owner)] = nil
        stopIfNoConsumers()
    }

    /// One on-demand tick when a consumer attaches or reconfigures so retained
    /// surfaces settle immediately instead of waiting for the next display-link
    /// or model-driven update.
    func requestSettlingTick() {
        dirtyGenerationState.markUnversionedDirty()
        settleDirtyIfNeeded()
    }

    func updateSnapshot(_ snapshot: TimelineSnapshot) {
        guard self.snapshot.documentVersion != snapshot.documentVersion
                || self.snapshot.totalFrames != snapshot.totalFrames
                || self.snapshot.fps != snapshot.fps else {
            return
        }
        self.snapshot = snapshot
        sceneSnapshot = TimelineSceneSnapshot(
            timeline: snapshot,
            waveformRevision: sceneSnapshot.waveformRevision,
            styleRevision: sceneSnapshot.styleRevision
        )
        markChangedSnapshotDirty(generation: snapshot.documentVersion)
    }

    func updateSceneSnapshot(
        _ sceneSnapshot: TimelineSceneSnapshot,
        dirtyGeneration: UInt64? = nil
    ) {
        guard self.sceneSnapshot.documentVersion != sceneSnapshot.documentVersion
                || self.sceneSnapshot.waveformRevision
                    != sceneSnapshot.waveformRevision
                || self.sceneSnapshot.styleRevision != sceneSnapshot.styleRevision
                || self.sceneSnapshot.totalFrames != sceneSnapshot.totalFrames
                || self.sceneSnapshot.fps != sceneSnapshot.fps else {
            return
        }
        self.sceneSnapshot = sceneSnapshot
        snapshot = sceneSnapshot.timeline
        markChangedSnapshotDirty(
            generation: dirtyGeneration ?? sceneSnapshot.documentVersion
        )
    }

    /// Marks a paused presentation generation dirty without scheduling
    /// asynchronous work. The caller's next direct viewport/settling input
    /// consumes it synchronously; repeated marks for the same settled or
    /// pending generation are coalesced.
    @discardableResult
    func markDirty(generation: UInt64) -> Bool {
        let didMark = dirtyGenerationState.markDirty(generation: generation)
        if didMark {
            schedulePausedDirtySettlementIfNeeded()
        }
        return didMark
    }

    func setSceneConsumer(
        owner: AnyObject,
        _ consumer: @escaping SceneConsumer
    ) {
        sceneConsumers[ObjectIdentifier(owner)] = consumer
        consumerDidAttach()
    }

    func removeSceneConsumer(owner: AnyObject) {
        sceneConsumers[ObjectIdentifier(owner)] = nil
        stopIfNoConsumers()
    }

    /// Viewport transform + fallback (paused) playhead time from the model;
    /// called at model rate, not per vsync.
    ///
    /// IMPORTANT!! `fallbackTime` is this clock's ONLY paused time source (see
    /// `currentSampledTime()`), so every caller is declaring "this is the live
    /// project time now". A surface that only knows the last *committed* model
    /// time must call `updateViewportGeometry` instead; writing a committed
    /// time here during a preview-only drag rewinds every lane this clock
    /// drives back to the pre-drag frame until release.
    ///
    /// `fallbackFrame` is the caller's exact project frame for that same
    /// position. It is optional and defaults to the existing time-derived
    /// behavior, but a caller that knows the input frame must pass it: the
    /// editable timeline may extend past the media, and there the published time
    /// is clamped to the last decodable frame while the frame is not (see
    /// `TimelineRetainedLaneFrameAnchorPolicy`). Both the presented frame and
    /// the fixed-center translation are derived from this one anchor, so they
    /// can never disagree with each other.
    func updateViewport(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        fallbackTime: TimeInterval,
        fallbackFrame: Int? = nil,
        isPlaying: Bool
    ) {
        let resolvedFallbackTime =
            TimelineRetainedLaneFrameAnchorPolicy.anchorTime(
                fallbackTime: fallbackTime,
                fallbackFrame: fallbackFrame,
                fps: snapshot.fps,
                isPlaying: isPlaying
            )
        let presentationChanged =
            self.contentOffsetX != contentOffsetX
            || self.contentWidth != contentWidth
            || self.viewportWidth != viewportWidth
            || self.fallbackTime != resolvedFallbackTime
            || self.isPlaying != isPlaying
            || !hasTimeAnchor
        let withdrewPlayingClaim = withdrawsPlayingClaim(to: isPlaying)
        self.contentOffsetX = contentOffsetX
        self.contentWidth = contentWidth
        self.viewportWidth = viewportWidth
        // Same `snapshot.fps` `tickOnce()` converts back with, so an exact
        // frame anchor round-trips to itself regardless of the media rate.
        self.fallbackTime = resolvedFallbackTime
        self.hasTimeAnchor = true
        let anchorNow = currentUptime()
        self.anchorUptime = refreshCoordinator.resolvedSharedAnchorUptime(
            resolvedFallbackTime: resolvedFallbackTime,
            isPlaying: isPlaying,
            now: anchorNow
        )
        self.isPlaying = isPlaying
        if presentationChanged {
            dirtyGenerationState.markUnversionedDirty()
        }
        if isPlaying {
            start()
        } else {
            // An explicit caller settle owns the idle label from here on.
            didIdleStalePlayback = false
            // A dirty input settles synchronously on this call. Repeating an
            // identical paused state does no work and keeps the link parked.
            settleDirtyIfNeeded(isIdleTransition: withdrewPlayingClaim)
        }
    }

    /// Whether this update is the playing -> not-playing edge.
    ///
    /// 663 field data: the two clocks whose stop edge worked produced no health
    /// record at all (a caller-driven settle only logs when its tick happens to
    /// land on the 60-tick cadence), so the only post-stop record in the whole
    /// session came from the slow watchdog path and the stop-to-idle latency
    /// read as 808ms. Only the edge is forced — a scrub is already
    /// not-playing, so no scrub input can turn this into per-input logging.
    private func withdrawsPlayingClaim(to isPlayingNow: Bool) -> Bool {
        isPlaying && !isPlayingNow
    }

    /// Zoom/layout geometry only, with the live time anchor left untouched.
    ///
    /// IMPORTANT!! Retained surfaces reconfigure (zoom width, resident window,
    /// style/waveform revision) inside the same SwiftUI update pass that a live
    /// drag publish just ran. Those reconfigurations know the geometry but only
    /// the *committed* playhead time, because a preview-only gesture
    /// deliberately does not commit the model per input. This entry point lets
    /// them refresh geometry and re-present without ever moving the shared
    /// project frame, then ticks once so the surface repaints at the clock's
    /// current (live) frame rather than at a stale seeded one.
    ///
    /// `isPlaying` is deliberately still accepted: the display-link lifecycle
    /// belongs to the clock, not to the time anchor, and the callers that used
    /// to reach `updateViewport` here also owned that start/pause. Keeping it
    /// makes the only behavioral difference from the old path the one this fix
    /// is about — the time.
    ///
    /// Returns whether at least one consumer can receive this state. A dirty
    /// update is delivered before this call returns; an identical clean update
    /// returns true without manufacturing an idle tick. Callers can therefore
    /// fail closed only when this clock really has no retained consumer.
    @discardableResult
    func updateViewportGeometry(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        isPlaying: Bool
    ) -> Bool {
        let presentationChanged =
            self.contentOffsetX != contentOffsetX
            || self.contentWidth != contentWidth
            || self.viewportWidth != viewportWidth
            || self.isPlaying != isPlaying
        let withdrewPlayingClaim = withdrawsPlayingClaim(to: isPlaying)
        self.contentOffsetX = contentOffsetX
        self.contentWidth = contentWidth
        self.viewportWidth = viewportWidth
        self.isPlaying = isPlaying
        if presentationChanged {
            dirtyGenerationState.markUnversionedDirty()
        }
        guard !isPlaying else {
            start()
            return hasConsumers
        }
        didIdleStalePlayback = false
        let delivered = settleDirtyIfNeeded(
            isIdleTransition: withdrewPlayingClaim
        )
        return delivered || hasConsumers
    }

    /// Attach-time seed. A brand-new clock has no time at all, so the first
    /// surface to mount may install one; once an anchor exists this degrades to
    /// a geometry-only update so a surface remounting mid-gesture cannot rewind
    /// the lanes it shares the clock with. Returns whether the time was seeded.
    @discardableResult
    func seedViewport(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        fallbackTime: TimeInterval,
        fallbackFrame: Int? = nil,
        isPlaying: Bool
    ) -> Bool {
        guard !hasTimeAnchor else {
            updateViewportGeometry(
                contentOffsetX: contentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                isPlaying: isPlaying
            )
            return false
        }
        updateViewport(
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            fallbackTime: fallbackTime,
            fallbackFrame: fallbackFrame,
            isPlaying: isPlaying
        )
        return true
    }

    private var hasConsumers: Bool {
        consumer != nil
            || segmentSurfaceConsumer != nil
            || !contentTranslationConsumers.isEmpty
            || !sceneConsumers.isEmpty
    }

    private func consumerDidAttach() {
        dirtyGenerationState.markUnversionedDirty()
        if isPlaying {
            start()
        } else {
            schedulePausedDirtySettlementIfNeeded()
        }
    }

    /// Last-consumer teardown withdraws this clock's shared-refresh lease even
    /// if a lifecycle caller forgot to send a separate playback stop edge.
    private func stopIfNoConsumers() {
        guard !hasConsumers else { return }
        pause()
        isPlaying = false
        playbackLeaseUptime = 0
        lastTickUptime = 0
        didIdleStalePlayback = false
        dirtyGenerationState.discardPendingWork()
    }

    private func markChangedSnapshotDirty(generation: UInt64) {
        if !markDirty(generation: generation) {
            // Waveform/style/extent truth can change without advancing the
            // document generation. Preserve that visible mutation through the
            // unversioned lane while still coalescing a byte-identical scene.
            dirtyGenerationState.markUnversionedDirty()
            schedulePausedDirtySettlementIfNeeded()
        }
    }

    /// Model/style/progress changes can arrive without another touch or SwiftUI
    /// geometry callback. Mount one shared scene tick for those paused changes;
    /// `displayLinkDidTick()` releases this one-shot lease immediately after the
    /// retained consumers apply the generation. A synchronous input callback
    /// can still settle first, in which case `pause()` cancels this pending tick.
    private func schedulePausedDirtySettlementIfNeeded() {
        guard !isPlaying,
              hasConsumers,
              dirtyGenerationState.needsSettlement else {
            return
        }
        refreshCoordinator.acquireContinuousLease(
            reason: .timelineRenderClock,
            client: self
        )
    }

    @discardableResult
    private func settleDirtyIfNeeded(
        isIdleTransition: Bool = false
    ) -> Bool {
        guard dirtyGenerationState.needsSettlement else {
            if !isPlaying { pause() }
            return false
        }
        let delivered = tickOnce(isIdleTransition: isIdleTransition)
        if !isPlaying { pause() }
        return delivered
    }

    // MARK: - Clock

    private func start() {
        // Every `isPlaying: true` entry point reaches the link through here,
        // so this is the one place the playing claim is renewed. Renewing
        // before the mounted-link guard keeps a still-running clock's lease
        // fresh on every model publish.
        playbackLeaseUptime = currentUptime()
        didIdleStalePlayback = false
        guard hasConsumers else {
            pause()
            return
        }
        guard !refreshCoordinator.hasLease(for: self) else { return }
        // Fresh timing anchor so the paused gap does not register as a late
        // tick when playback resumes.
        lastTickUptime = 0
        refreshCoordinator.acquireContinuousLease(
            reason: .timelineRenderClock,
            client: self
        )
    }

    private func pause() {
        refreshCoordinator.releaseLease(self)
    }

    fileprivate func displayLinkDidTick(sampleUptime: TimeInterval? = nil) {
        let resolvedNow = sampleUptime ?? currentUptime()
        if isPlaying, playbackLeaseUptime <= 0 {
            // Background sentinel (see `noteBackgroundTransition`): the OS
            // suspended this link and the position publisher together, so the
            // suspended span is re-anchored on the first foreground tick
            // instead of being charged to the lease. Exactly one tick is
            // excluded; if the publisher then stays silent past the lease the
            // claim is genuinely stale.
            playbackLeaseUptime = resolvedNow
        }
        // IMPORTANT!! The watchdog gates only the *display-link* lifecycle. It
        // never suppresses a tick a caller asked for: `requestSettlingTick()`,
        // the paused settle tick and every scrub input still reach consumers
        // through `tickOnce()` untouched, and a scrub never claims `isPlaying`
        // so it can never be idled by this path.
        guard !shouldIdleStalePlaybackAnchor(now: resolvedNow) else {
            idleStalePlaybackAnchor(now: resolvedNow)
            return
        }
        tickOnce(sampleUptime: resolvedNow)
        if !isPlaying {
            // Paused dirtiness owns exactly one scene tick. Static canvases do
            // not keep a display link alive after their final settle frame.
            pause()
        }
    }

    func sceneDisplayRefreshDidTick(_ tick: SceneDisplayRefreshTick) {
        displayLinkDidTick(sampleUptime: resolvedTickUptime(for: tick))
    }

    private func resolvedTickUptime(for tick: SceneDisplayRefreshTick?) -> TimeInterval {
        if let tick, tick.hasExplicitSampleUptime {
            return tick.sampleUptime
        }
#if DEBUG
        if let uptimeProviderOverride {
            return uptimeProviderOverride()
        }
#endif
        if let tick {
            return tick.sampleUptime
        }
        return ProcessInfo.processInfo.systemUptime
    }

    private func shouldIdleStalePlaybackAnchor(now: TimeInterval) -> Bool {
        // Fail closed: an unanchored lease keeps the existing exact path.
        guard playbackLeaseUptime > 0 else { return false }
        return TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
            isPlaying: isPlaying,
            msSincePlaybackAnchor: (now - playbackLeaseUptime) * 1_000.0,
            // No previous tick to measure against is treated as unmeasurable,
            // which defers exactly like a starved tick.
            msSinceLastTick: lastTickUptime > 0
                ? (now - lastTickUptime) * 1_000.0
                : .infinity,
            fps: snapshot.fps
        )
    }

    /// Withdraws a playing claim the position publisher stopped renewing.
    ///
    /// The time anchor is deliberately left on the last value the model
    /// published: `currentSampledTime()` then returns exactly what a normal
    /// `updateViewport(..., isPlaying: false)` stop would have delivered,
    /// instead of the wall-clock extrapolation this clock had been running
    /// past the real stop position. One settle tick presents that frame before
    /// the link is parked, so consumers end on a non-playing frame rather than
    /// on whatever the last extrapolated tick showed.
    private func idleStalePlaybackAnchor(now: TimeInterval) {
        isPlaying = false
        didIdleStalePlayback = true
        dirtyGenerationState.markUnversionedDirty()
        // The idle span is not a foreground stall, same exclusion the manual
        // pause/resume and background paths already use.
        lastTickUptime = 0
        tickOnce(isIdleTransition: true, sampleUptime: now)
        pause()
    }

    // IMPORTANT!! 절대 계약: 이 샘플 프레임은 재생/드래그 가시 상태의
    // 단일 진실이다.
    // 중앙 플레이헤드는 고정한 채 동일 frameInput으로 타임라인 콘텐츠,
    // 세그먼트 표면과 자막/클립 translation을 모두 갱신한다. 어느 consumer도
    // 재생 중 정지시키거나 release-only로 지연하는 최적화는 허용하지 않는다.
    @discardableResult
    private func tickOnce(
        isIdleTransition: Bool = false,
        sampleUptime: TimeInterval? = nil
    ) -> Bool {
        guard hasConsumers else { return false }
        let resolvedNow = sampleUptime ?? currentUptime()
        let time = currentSampledTime(now: resolvedNow)
        let frame = FrameClockSync.clampedFrame(
            FrameClockSync.frame(for: time, fps: snapshot.fps, mode: .nearest),
            totalFrames: max(1, snapshot.totalFrames)
        )
        tickCount &+= 1
        if isPlaying {
            recordTickHealth(now: resolvedNow)
        }
        let sampledContentOffsetX = contentOffsetXForSampledTime(time)
        let frameInput = TimelineFrameInput(
            playheadTime: time,
            playheadFrame: usesExpandedTrimFrames ? trimClock.visual(frame) : frame,
            contentOffsetX: sampledContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            isPlaying: isPlaying,
            trimClock: usesExpandedTrimFrames ? .identity : trimClock
        )
        presentationGeneration &+= 1
        let presentationPacket = TimelinePresentationPacket(
            generation: presentationGeneration,
            scene: sceneSnapshot,
            frameInput: frameInput
        )
        // IMPORTANT!! The scene packet is created exactly once per sampled
        // frame. Every GPU/CA surface consumes the same generation before any
        // legacy compatibility consumer is allowed to observe the tick.
        for sceneConsumer in sceneConsumers.values {
            sceneConsumer(sceneSnapshot, presentationPacket)
        }
        consumer?(snapshot, frameInput)
        segmentSurfaceConsumer?(snapshot, frameInput)
        // IMPORTANT!! All retained pages receive the same POD input within
        // this display callback. No page is release-only or one frame late.
        for contentTranslationConsumer in
            contentTranslationConsumers.values {
            contentTranslationConsumer(snapshot, frameInput)
        }
        dirtyGenerationState.didSettle()
        logClockHealthIfNeeded(isIdleTransition: isIdleTransition)
        return true
    }

    private func contentOffsetXForSampledTime(_ time: TimeInterval) -> CGFloat {
        // Owner P0-1 (devices 00.00.26-28, sessions 962536F5/C506C1A1): an
        // unanchored clock samples time 0, and deriving the fixed-center
        // offset from it fabricates contentOffsetX == +viewportWidth/2 —
        // every settling tick then overwrites the correctly seeded geometry
        // and paints the document's INTRO subtitles over the current window.
        // A gesture-in-flight mount hits this permanently, because the
        // interaction path deliberately updates geometry without installing
        // a time anchor. Until the live position publisher anchors this
        // clock, the seeded stored offset IS the truth — deliver it as-is.
        guard hasTimeAnchor else {
            return contentOffsetX
        }
        guard FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        ) else {
            return contentOffsetX
        }
        let resolvedContentWidth = max(1, contentWidth)
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedTotalFrames = max(1, snapshot.totalFrames)
        let fps = FrameTimeQuantizer.normalizeFPS(snapshot.fps)
        if !trimClock.isIdentity {
            let total = usesExpandedTrimFrames ? resolvedTotalFrames : resolvedTotalFrames + trimClock.omittedCount
            let position = trimClock.visualPosition(max(0, time * fps))
            return FixedCenterPlayheadScrollPolicy.playheadX(viewportWidth: resolvedViewportWidth)
                - CGFloat(min(Double(total), position) / Double(total)) * resolvedContentWidth
        }
        let duration = FrameTimeQuantizer.time(for: resolvedTotalFrames, fps: fps)
        guard duration.isFinite, duration > 0 else {
            return FixedCenterPlayheadScrollPolicy.playheadX(viewportWidth: resolvedViewportWidth)
        }
        let clampedTime = FixedCenterPlayheadScrollPolicy.clampedTime(time, duration: duration)
        return FixedCenterPlayheadScrollPolicy.contentOffsetX(
            time: clampedTime,
            pointsPerSecond: Double(resolvedContentWidth) / duration,
            viewportWidth: resolvedViewportWidth
        )
    }

    private func recordTickHealth(now: TimeInterval? = nil) {
        let now = now ?? currentUptime()
        defer { lastTickUptime = now }
        guard lastTickUptime > 0 else { return }
        let gapMs = (now - lastTickUptime) * 1_000.0
        guard gapMs.isFinite, gapMs >= 0 else { return }
        if gapMs > maxTickGapMs {
            maxTickGapMs = gapMs
        }
        if gapMs > expectedTickIntervalMs * 1.5 {
            lateTickCount &+= 1
        }
    }

    /// Mirrors the "fresh anchor" comment in `start()`: zeroing
    /// `lastTickUptime` makes `recordTickHealth()`'s `guard lastTickUptime >
    /// 0` skip computing a gap for the next tick, so the background/
    /// foreground span itself never inflates `maxTickGapMs` or
    /// `lateTickCount`. Counted and surfaced separately via
    /// `background_transition_count` instead of being silently dropped.
    private func noteBackgroundTransition() {
        lastTickUptime = 0
        // The OS suspends the link while backgrounded, so the position
        // publisher cannot renew the lease across that span either. Zeroing
        // the anchor makes the first foreground tick re-anchor it (same
        // sentinel idiom as `lastTickUptime` above) instead of charging the
        // suspended span to the lease and idling a clock whose playback
        // genuinely continued.
        playbackLeaseUptime = 0
        backgroundTransitionCount &+= 1
        backgroundTransitionSinceLastLog = true
    }

    private func logClockHealthIfNeeded(isIdleTransition: Bool = false) {
        guard TimelineRenderClockHealthLogPolicy.shouldLog(
            tickCount: tickCount,
            isRenderSpineEnabled: TimelineRenderSpinePolicy.isEnabled,
            isInteractionActive: BackgroundAnalysisInteractionGate.shared.isInteractionActive,
            isIdleTransition: isIdleTransition
        ) else {
            return
        }
        let status = TimelineRenderClockHealthGatePolicy.status(
            maxTickGapMs: maxTickGapMs,
            hadBackgroundTransition: backgroundTransitionSinceLastLog
        )
#if DEBUG
        if isIdleTransition {
            idleTransitionRecordCount &+= 1
        }
#endif
        AutomationLogger.shared.log(
            "timeline_render_clock_health",
            fields: [
                "tick_count": .int(Self.clampedInt(tickCount)),
                "late_tick_count": .int(Self.clampedInt(lateTickCount)),
                "max_tick_gap_ms": .double(maxTickGapMs),
                "expected_tick_interval_ms": .double(expectedTickIntervalMs),
                "is_playing": .bool(isPlaying),
                // 658 could see "a clock is still running" but not which one
                // or whether any clock had parked its link. These two fields
                // answer both from the next device log alone.
                "instance_id": .int(Self.clampedInt(instanceID)),
                "idle_state": .string(idleState.rawValue),
                "display_fps": .int(displayFPS),
                "background_transition_count": .int(Self.clampedInt(backgroundTransitionCount)),
                "status": .string(status)
            ]
        )
        backgroundTransitionSinceLastLog = false
    }

    private static func clampedInt(_ value: UInt64) -> Int {
        value > UInt64(Int.max) ? Int.max : Int(value)
    }

    private func currentUptime() -> TimeInterval {
#if DEBUG
        if let uptimeProviderOverride {
            return uptimeProviderOverride()
        }
#endif
        return ProcessInfo.processInfo.systemUptime
    }

    /// Read-only inter-frame time. Preferred source is the item timebase
    /// (`CMTimebaseGetTime` — interpolates between source-FPS observer
    /// callbacks without touching the observer). When no player is attached
    /// (facade integration slice), the last anchor time is extrapolated by
    /// wall-clock uptime while playing — the same technique the legacy
    /// render clock uses.
    private func currentSampledTime(now: TimeInterval? = nil) -> TimeInterval {
        guard isPlaying else {
            return fallbackTime
        }
        if let timebase = player?.currentItem?.timebase {
            let time = CMTimebaseGetTime(timebase)
            if time.isNumeric {
                return FrameTimeQuantizer.seconds(from: time)
            }
        }
        let elapsed = (now ?? currentUptime()) - anchorUptime
        return fallbackTime + max(0, elapsed)
    }
}

/// Launch-frozen spine flag (slice-0a convention).
///
/// KPD-211 (owner P0): the legacy `@Published` render clock re-evaluates the
/// whole `TimelineViewportCanvas.body` (rebuilding the full segment tree) on
/// every vsync during playback. On a large project (owner: 41 clips / 1925
/// segments) that pegs the main actor — the playhead lurches/freezes and the
/// buttons go unresponsive while AVPlayer keeps playing off-main. The retained
/// CALayer spine moves the playhead via a layer transform with NO per-vsync
/// SwiftUI body work, which is exactly this fix, so it is now default-ON.
/// `AISS_NLE_RENDER_SPINE=0` still forces the legacy path for A/B on device.
nonisolated enum TimelineRenderSpinePolicy {
    nonisolated static let defaultIsEnabled = true

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_RENDER_SPINE") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }()

    /// PR20 rev429 (owner P0): the retained playhead CALayer leaf is allowed to
    /// be the *sole* visible playhead driver — the scrub/paused route may skip
    /// the proven SwiftUI `@State` body invalidation and the legacy render-clock
    /// sync — ONLY once its presentation position is executable-proofed moving on
    /// device (retained/leaf X advances over scrub ticks, playback advances
    /// monotonically, no blank-frame interval). Until that physical proof lands
    /// the retained leaf stayed behind an A/B flag. The 30-minute / 1,000-cue
    /// connected-iPad sweep proved monotonic scrub and playback geometry at all
    /// 44 zoom steps with exact release frames, so the retained leaf is now the
    /// default. `AISS_NLE_RETAINED_PLAYHEAD_PROVEN=0` preserves the legacy
    /// SwiftUI invalidation lane for regression comparison.
    nonisolated static let defaultRetainedPlayheadPresentationProven = true

    nonisolated static let retainedPlayheadPresentationProven: Bool = {
        guard let rawValue = getenv("AISS_NLE_RETAINED_PLAYHEAD_PROVEN") else {
            return defaultRetainedPlayheadPresentationProven
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultRetainedPlayheadPresentationProven
        }
    }()
}
