import Foundation
import Metal
import QuartzCore
import SwiftUI
import TaptionCoreEngine
import UIKit

/// One joint record of the waveform lane's live state.
///
/// Owner request (2026-08-04, "웨이브폼의 상태를 로그로 확인하게 추가"): a single
/// drag session's device log must answer three questions without a recording.
///
/// 1. Did the waveform ever show nothing? -> `renderer == .none`, or
///    `uncoveredViewportRatio > 0` (the retained page does not cover the
///    visible viewport).
/// 2. Did the placement move without the raster that belongs to it? ->
///    `placedStale`.
/// 3. Which way was the refill biased when it happened? -> `refillDirection`
///    with `residentViewportCount`.
///
/// Deliberately one record: reading the renderer, the page and the direction
/// from three separate rows cannot be joined, because all three move between
/// reads. Value type, no allocation on the sampling path — only the emit path
/// (change-gated and capped) builds a field dictionary.
nonisolated struct WaveformSurfaceStateSnapshot: Equatable, Sendable {
    var renderer: WaveformSurfaceRenderer = .none
    /// Why the state last changed: a hand-off cause, or a
    /// `TimelineWaveformGPUSceneRenderExitReason.logName` on an exit.
    var reason = "initial"
    var windowOriginX: CGFloat = .nan
    var windowWidth: CGFloat = .nan
    var residentViewportCount: CGFloat = .nan
    var refillDirection = "unknown"
    /// Generation and canonical frame interval of the immutable packet shared
    /// by the ruler, waveform, subtitle raster and subtitle materialization.
    var retainedPageGeneration: UInt64 = 0
    var retainedFrameLower = -1
    var retainedFrameUpper = -1
    /// Generation of the retained waveform page this lane most recently BUILT.
    /// Every distinct page is a full Canvas re-raster: `DetailedWaveformView`
    /// keys its Canvas on the window's own render signature.
    var rasterGeneration: UInt64 = 0
    /// Candidate raster generation last acknowledged by the retained host
    /// after it accepted and installed the matching immutable page packet.
    var placedGeneration: UInt64 = 0
    /// Immutable packet identity the retained host actually installed. These
    /// fields deliberately stay on the prior packet while an active pinch
    /// rejects a candidate update; drag refills and pressure contractions
    /// advance them because those updates are allowed to install.
    var hasInstalledRetainedPage = false
    var installedRetainedPageGeneration: UInt64 = 0
    var installedRetainedFrameLower = -1
    var installedRetainedFrameUpper = -1
    var projectFrame = -1
    var contentOffsetX: CGFloat = .nan
    var viewportWidth: CGFloat = .nan
    var contentWidth: CGFloat = .nan
    /// Fraction of the visible viewport the retained page does not cover.
    /// `0` when the page fully contains the viewport.
    var uncoveredViewportRatio: Double = 0
    var isInteractionActive = false

    /// The atomicity violation: a page was re-placed while the visible raster
    /// could not follow it.
    var placedStale: Bool {
        guard rasterGeneration > 0 else { return false }
        return placedGeneration != rasterGeneration
            || !hasInstalledRetainedPage
            || installedRetainedPageGeneration != retainedPageGeneration
            || installedRetainedFrameLower != retainedFrameLower
            || installedRetainedFrameUpper != retainedFrameUpper
    }

    /// Everything that must force a record regardless of the sampling rate.
    /// The window origin is NOT in here: it moves continuously with the scroll,
    /// so it is reported as a value and sampled, never used as a trigger.
    var emitIdentity: String {
        [
            renderer.rawValue,
            reason,
            refillDirection,
            String(retainedPageGeneration),
            String(retainedFrameLower),
            String(retainedFrameUpper),
            String(rasterGeneration),
            String(placedGeneration),
            hasInstalledRetainedPage ? "installed" : "not_installed",
            String(installedRetainedPageGeneration),
            String(installedRetainedFrameLower),
            String(installedRetainedFrameUpper),
            uncoveredViewportRatio > 0 ? "uncovered" : "covered",
            residentViewportCount.isFinite
                ? String(format: "%.0f", Double(residentViewportCount))
                : "nan"
        ].joined(separator: "|")
    }
}

nonisolated enum WaveformSurfaceStatePolicy {
    /// Hard per-process cap. The record is change-gated and sampled, and this
    /// guarantees that a regression in either gate still cannot turn an input
    /// stream into per-frame logging.
    static let sessionRecordCap = 400
    /// While a gesture is active the state is sampled at most this often, so a
    /// 120 Hz drag contributes about one row per second.
    static let interactionSampleInterval: TimeInterval = 1

    static let eventName = "waveform_surface_state"

    static func directionName(
        _ direction: SubtitleSegmentMaterializationDirection?
    ) -> String {
        switch direction {
        case .towardLaterFrames: "later"
        case .towardEarlierFrames: "earlier"
        case .stationary: "stationary"
        case nil: "unknown"
        }
    }

    /// Fraction of the visible viewport that the retained page does not cover.
    ///
    /// Pure geometry, in the same content-space terms both window owners use.
    /// `0` means the visible viewport is fully inside the page; `1` means the
    /// page has left the viewport entirely, which is a blank lane.
    static func uncoveredViewportRatio(
        windowOriginX: CGFloat,
        windowWidth: CGFloat,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) -> Double {
        WaveformRetainedPagePlan.uncoveredViewportRatio(
            window: WaveformRetainedPageWindow(
                originX: windowOriginX,
                width: windowWidth
            ),
            contentOffsetX: contentOffsetX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth
        )
    }

    /// Emit on any observable state change, otherwise at most once per
    /// `interactionSampleInterval` while a gesture is in flight, and never on a
    /// repeated idle sample.
    static func shouldEmit(
        previous: WaveformSurfaceStateSnapshot?,
        candidate: WaveformSurfaceStateSnapshot,
        now: TimeInterval,
        lastEmittedAt: TimeInterval
    ) -> Bool {
        guard let previous else { return true }
        if previous.emitIdentity != candidate.emitIdentity { return true }
        guard candidate.isInteractionActive else { return false }
        guard now.isFinite, lastEmittedAt.isFinite else { return true }
        return now - lastEmittedAt >= interactionSampleInterval
    }

    static func fields(
        _ snapshot: WaveformSurfaceStateSnapshot
    ) -> [String: AutomationLogValue] {
        func number(_ value: CGFloat) -> AutomationLogValue {
            .double(value.isFinite ? Double(value) : -1)
        }
        return [
            "renderer": .string(snapshot.renderer.rawValue),
            "reason": .string(snapshot.reason),
            "window_origin_x": number(snapshot.windowOriginX),
            "window_width": number(snapshot.windowWidth),
            "resident_viewport_count": number(snapshot.residentViewportCount),
            "refill_direction": .string(snapshot.refillDirection),
            "retained_page_generation": .int(
                Int(clamping: snapshot.retainedPageGeneration)
            ),
            "retained_frame_lower": .int(snapshot.retainedFrameLower),
            "retained_frame_upper": .int(snapshot.retainedFrameUpper),
            "raster_generation": .int(Int(clamping: snapshot.rasterGeneration)),
            "placed_generation": .int(Int(clamping: snapshot.placedGeneration)),
            "placed_stale": .bool(snapshot.placedStale),
            "installed_retained_page_valid": .bool(
                snapshot.hasInstalledRetainedPage
            ),
            "installed_retained_page_generation": .int(
                Int(clamping: snapshot.installedRetainedPageGeneration)
            ),
            "installed_retained_frame_lower": .int(
                snapshot.installedRetainedFrameLower
            ),
            "installed_retained_frame_upper": .int(
                snapshot.installedRetainedFrameUpper
            ),
            "uncovered_viewport_ratio": .double(snapshot.uncoveredViewportRatio),
            "interaction_active": .bool(snapshot.isInteractionActive),
            "project_frame": .int(snapshot.projectFrame),
            "content_offset_x": number(snapshot.contentOffsetX),
            "viewport_width": number(snapshot.viewportWidth),
            "content_width": number(snapshot.contentWidth)
        ]
    }
}

/// Bounded, change-gated joint emitter for `waveform_surface_state`.
///
/// Two owners write into it — the Metal scene (renderer/hand-off reason) and
/// the retained lane that resolves the page (window, direction, capacity,
/// coverage) — so one row carries a state both of them agree on at one instant.
///
/// `nonisolated` with one uncontended lock, exactly like
/// `TimelineStaticSurfaceRebuildKeyTracker`: the retained lane writes from a
/// SwiftUI body and the scene writes from its main-actor presentation path.
nonisolated final class WaveformSurfaceStateLedger: @unchecked Sendable {
    private struct InstalledRetainedPagePacket: Equatable {
        let generation: UInt64
        let frameLower: Int
        let frameUpper: Int
    }

    static let shared = WaveformSurfaceStateLedger(
        presentationLedger: .shared
    )

    private let lock = NSLock()
    private let presentationLedger: WaveformPresentedFrameTelemetryLedger?
    private var current = WaveformSurfaceStateSnapshot()
    private var lastEmitted: WaveformSurfaceStateSnapshot?
    private var lastEmittedAt: TimeInterval = 0
    private var emittedCount = 0
    private var lastPageOriginX: CGFloat = .nan
    private var lastPageWidth: CGFloat = .nan
    private var lastRetainedPageGeneration: UInt64 = 0
    private var lastRetainedFrameLower = -1
    private var lastRetainedFrameUpper = -1
    /// Every mounted waveform host owns its last accepted immutable packet.
    /// The public snapshot remains the most recently sampled scene, while this
    /// map prevents another Scene's candidate/ack pair from erasing the fact
    /// that an older packet is still installed in its original live host.
    private var installedRetainedPagesByHostID:
        [String: InstalledRetainedPagePacket] = [:]

    init(
        presentationLedger: WaveformPresentedFrameTelemetryLedger? = nil
    ) {
        self.presentationLedger = presentationLedger
    }

    var snapshot: WaveformSurfaceStateSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    /// Rows actually written to the log, i.e. after the change gate, the
    /// sampling gate and the per-session cap.
    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return min(emittedCount, WaveformSurfaceStatePolicy.sessionRecordCap)
    }

    /// Metal / fallback / none transitions, with the cause.
    func recordRenderer(
        _ renderer: WaveformSurfaceRenderer,
        reason: String,
        projectFrame: Int? = nil,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        lock.lock()
        current.renderer = renderer
        current.reason = reason
        if let projectFrame {
            current.projectFrame = projectFrame
        }
        let pending = preparedEmissionLocked(now: now)
        lock.unlock()
        emit(pending)
        presentationLedger?.recordPixelSurface(
            WaveformPresentedPixelSurface.resolve(
                renderer: renderer,
                rendererReason: reason
            ),
            reason: reason,
            now: now
        )
    }

    /// The retained ruler/waveform page this lane just resolved. This records a
    /// candidate only; the generic retained host separately acknowledges the
    /// exact packet it actually installs.
    func recordRetainedPage(
        originX: CGFloat,
        width: CGFloat,
        residentViewportCount: CGFloat,
        direction: SubtitleSegmentMaterializationDirection?,
        retainedPageGeneration: UInt64 = 0,
        retainedFrameRange: ClosedRange<Int>? = nil,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        isInteractionActive: Bool,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        lock.lock()
        let frameLower = retainedFrameRange?.lowerBound ?? -1
        let frameUpper = retainedFrameRange?.upperBound ?? -1
        let pageChanged =
            lastPageOriginX != originX
            || lastPageWidth != width
            || lastRetainedPageGeneration != retainedPageGeneration
            || lastRetainedFrameLower != frameLower
            || lastRetainedFrameUpper != frameUpper
        lastPageOriginX = originX
        lastPageWidth = width
        lastRetainedPageGeneration = retainedPageGeneration
        lastRetainedFrameLower = frameLower
        lastRetainedFrameUpper = frameUpper
        if pageChanged {
            current.rasterGeneration &+= 1
        }
        current.windowOriginX = originX
        current.windowWidth = width
        current.residentViewportCount = residentViewportCount
        current.refillDirection = WaveformSurfaceStatePolicy
            .directionName(direction)
        current.retainedPageGeneration = retainedPageGeneration
        current.retainedFrameLower = frameLower
        current.retainedFrameUpper = frameUpper
        _ = restoreCurrentCandidateInstallationLocked()
        current.contentOffsetX = contentOffsetX
        current.viewportWidth = viewportWidth
        current.contentWidth = contentWidth
        current.isInteractionActive = isInteractionActive
        current.uncoveredViewportRatio = WaveformSurfaceStatePolicy
            .uncoveredViewportRatio(
                windowOriginX: originX,
                windowWidth: width,
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            )
        if pageChanged {
            current.reason = isInteractionActive
                ? "page_resolved_during_interaction"
                : "page_resolved"
        }
        let pending = preparedEmissionLocked(now: now)
        lock.unlock()
        emit(pending)
    }

    /// Actual retained-host installation acknowledgement. A stale or delayed
    /// host may report an older packet after a newer candidate was resolved;
    /// preserve that installed identity but never mark the candidate placed
    /// unless generation and exact frame interval both match.
    func recordInstalledRetainedPage(
        hostID: String,
        retainedPageGeneration: UInt64,
        retainedFrameRange: ClosedRange<Int>,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        lock.lock()
        let installedPacket = InstalledRetainedPagePacket(
            generation: retainedPageGeneration,
            frameLower: retainedFrameRange.lowerBound,
            frameUpper: retainedFrameRange.upperBound
        )
        installedRetainedPagesByHostID[hostID] = installedPacket
        let previousInstalledGeneration =
            current.installedRetainedPageGeneration
        let previousInstalledFrameLower =
            current.installedRetainedFrameLower
        let previousInstalledFrameUpper =
            current.installedRetainedFrameUpper
        let previouslyInstalled = current.hasInstalledRetainedPage
        let candidateMatches =
            current.retainedPageGeneration == retainedPageGeneration
            && current.retainedFrameLower == retainedFrameRange.lowerBound
            && current.retainedFrameUpper == retainedFrameRange.upperBound
        let installationChanged =
            !previouslyInstalled
            || previousInstalledGeneration != retainedPageGeneration
            || previousInstalledFrameLower != retainedFrameRange.lowerBound
            || previousInstalledFrameUpper != retainedFrameRange.upperBound
        let wasPlacedStale = current.placedStale
        let currentCandidateHasLiveHost =
            restoreCurrentCandidateInstallationLocked()
        if candidateMatches {
            if installationChanged || wasPlacedStale {
                current.reason = "retained_page_installed"
            }
        } else if !currentCandidateHasLiveHost, installationChanged {
            setCurrentInstalledPacketLocked(installedPacket)
            current.reason = "retained_page_install_mismatch"
        }
        let pending = preparedEmissionLocked(now: now)
        lock.unlock()
        emit(pending)
    }

    /// Removes only the packet owned by the dismantled host. If that packet is
    /// the current candidate, no historical installation may keep the row
    /// falsely placed after the UIViewController has left the hierarchy.
    func removeInstalledRetainedPage(
        hostID: String,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        lock.lock()
        guard let removedPacket = installedRetainedPagesByHostID.removeValue(
            forKey: hostID
        ) else {
            lock.unlock()
            return
        }
        if !restoreCurrentCandidateInstallationLocked(),
           current.hasInstalledRetainedPage,
           currentInstalledPacketLocked() == removedPacket,
           !installedRetainedPagesByHostID.values.contains(removedPacket) {
            current.hasInstalledRetainedPage = false
            current.installedRetainedPageGeneration = 0
            current.installedRetainedFrameLower = -1
            current.installedRetainedFrameUpper = -1
            current.reason = "retained_page_host_removed"
        }
        let pending = preparedEmissionLocked(now: now)
        lock.unlock()
        emit(pending)
    }

    private func currentInstalledPacketLocked()
        -> InstalledRetainedPagePacket {
        InstalledRetainedPagePacket(
            generation: current.installedRetainedPageGeneration,
            frameLower: current.installedRetainedFrameLower,
            frameUpper: current.installedRetainedFrameUpper
        )
    }

    private func currentCandidatePacketLocked()
        -> InstalledRetainedPagePacket {
        InstalledRetainedPagePacket(
            generation: current.retainedPageGeneration,
            frameLower: current.retainedFrameLower,
            frameUpper: current.retainedFrameUpper
        )
    }

    private func setCurrentInstalledPacketLocked(
        _ packet: InstalledRetainedPagePacket
    ) {
        current.hasInstalledRetainedPage = true
        current.installedRetainedPageGeneration = packet.generation
        current.installedRetainedFrameLower = packet.frameLower
        current.installedRetainedFrameUpper = packet.frameUpper
    }

    /// A delayed callback from another Scene must not replace the installed
    /// truth for the candidate currently represented by this joint row.
    @discardableResult
    private func restoreCurrentCandidateInstallationLocked() -> Bool {
        let candidatePacket = currentCandidatePacketLocked()
        guard installedRetainedPagesByHostID.values.contains(
            candidatePacket
        ) else {
            return false
        }
        setCurrentInstalledPacketLocked(candidatePacket)
        current.placedGeneration = current.rasterGeneration
        return true
    }

    private func preparedEmissionLocked(
        now: TimeInterval
    ) -> (WaveformSurfaceStateSnapshot, [String: AutomationLogValue])? {
        guard WaveformSurfaceStatePolicy.shouldEmit(
            previous: lastEmitted,
            candidate: current,
            now: now,
            lastEmittedAt: lastEmittedAt
        ) else {
            return nil
        }
        lastEmitted = current
        lastEmittedAt = now
        emittedCount += 1
        guard emittedCount <= WaveformSurfaceStatePolicy.sessionRecordCap else {
            return nil
        }
        return (current, WaveformSurfaceStatePolicy.fields(current))
    }

    private func emit(
        _ pending: (WaveformSurfaceStateSnapshot, [String: AutomationLogValue])?
    ) {
        guard let pending else { return }
        AutomationLogger.shared.log(
            WaveformSurfaceStatePolicy.eventName,
            fields: pending.1
        )
    }
}

/// Production seam invoked only after the retained host accepts a page root.
/// Updates acknowledge after their disabled-actions transaction commits; the
/// initial mount acknowledges after its first accepted configure + settle.
/// The generic host renders several lanes, so only the waveform role may
/// mutate waveform installation diagnostics.
nonisolated enum WaveformRetainedPageInstallationTelemetry {
    static let waveformSurfaceRole = "waveform_panel"

    static func acknowledgeIfWaveformSurface(
        surfaceRole: String,
        hostID: String,
        installationPermitted: Bool,
        configurationAccepted: Bool,
        retainedPageGeneration: UInt64,
        retainedFrameRange: ClosedRange<Int>,
        ledger: WaveformSurfaceStateLedger = .shared,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        guard !hostID.isEmpty,
              installationPermitted,
              configurationAccepted,
              surfaceRole == waveformSurfaceRole else {
            return
        }
        ledger.recordInstalledRetainedPage(
            hostID: hostID,
            retainedPageGeneration: retainedPageGeneration,
            retainedFrameRange: retainedFrameRange,
            now: now
        )
    }

    static func removeIfWaveformSurface(
        surfaceRole: String,
        hostID: String,
        ledger: WaveformSurfaceStateLedger = .shared,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        guard !hostID.isEmpty, surfaceRole == waveformSurfaceRole else {
            return
        }
        ledger.removeInstalledRetainedPage(hostID: hostID, now: now)
    }
}
