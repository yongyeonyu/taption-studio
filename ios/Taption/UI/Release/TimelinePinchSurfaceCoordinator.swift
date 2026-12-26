import Combine
import SwiftUI
import TaptionCoreEngine
import UIKit

#if DEBUG
struct TimelineRetainedContentPresentationSnapshot: Equatable {
    static let zero = TimelineRetainedContentPresentationSnapshot(
        sampleCount: 0,
        appliedFrame: -1,
        appliedOffsetX: 0,
        requestedOffsetX: 0,
        layerOffsetX: 0,
        reverseDirectionCount: 0,
        layerMismatchCount: 0,
        appliedInputPresentationGeneration: 0
    )

    let sampleCount: UInt64
    let appliedFrame: Int
    let appliedOffsetX: CGFloat
    let requestedOffsetX: CGFloat
    let layerOffsetX: CGFloat
    let reverseDirectionCount: UInt64
    let layerMismatchCount: UInt64
    /// Product input transaction generation stamped by the retained surface
    /// at the exact transform application site. Reading the global transaction
    /// later at a display boundary cannot prove that this surface consumed it.
    let appliedInputPresentationGeneration: UInt64
    /// Render-clock callbacks that reached this surface, whether or not they
    /// changed the presented translation. `sampleCount` counts applied layer
    /// transforms; these three separate "the clock never called us" from "the
    /// clock called us with an unchanged offset" from "only SwiftUI settle work
    /// moved the surface". Build 653's playback lane could not distinguish
    /// them.
    let liveTickCallCount: UInt64
    let liveTransformCount: UInt64
    let settleTransformCount: UInt64
    let unchangedOffsetSkipCount: UInt64
    let pinchSuppressedTickCount: UInt64

    init(
        sampleCount: UInt64,
        appliedFrame: Int,
        appliedOffsetX: CGFloat,
        requestedOffsetX: CGFloat,
        layerOffsetX: CGFloat,
        reverseDirectionCount: UInt64,
        layerMismatchCount: UInt64,
        appliedInputPresentationGeneration: UInt64 = 0,
        liveTickCallCount: UInt64 = 0,
        liveTransformCount: UInt64 = 0,
        settleTransformCount: UInt64 = 0,
        unchangedOffsetSkipCount: UInt64 = 0,
        pinchSuppressedTickCount: UInt64 = 0
    ) {
        self.sampleCount = sampleCount
        self.appliedFrame = appliedFrame
        self.appliedOffsetX = appliedOffsetX
        self.requestedOffsetX = requestedOffsetX
        self.layerOffsetX = layerOffsetX
        self.reverseDirectionCount = reverseDirectionCount
        self.layerMismatchCount = layerMismatchCount
        self.appliedInputPresentationGeneration =
            appliedInputPresentationGeneration
        self.liveTickCallCount = liveTickCallCount
        self.liveTransformCount = liveTransformCount
        self.settleTransformCount = settleTransformCount
        self.unchangedOffsetSkipCount = unchangedOffsetSkipCount
        self.pinchSuppressedTickCount = pinchSuppressedTickCount
    }
}
@MainActor
protocol TimelineRetainedContentPresentationSource: AnyObject {
    var retainedContentPresentationSnapshot: TimelineRetainedContentPresentationSnapshot { get }
}

/// Physical-debug proof seam for the active retained-content presentation
/// driver. The hot path keeps counters on the driver itself; the registry only
/// resolves a weak snapshot before/after a benchmark lane. Pixel movement is
/// proved separately by the paired physical-device snapshots.
@MainActor
final class TimelineRetainedContentPresentationProbe {
    static let shared = TimelineRetainedContentPresentationProbe()

    private struct Entry {
        let ownerID: ObjectIdentifier
        let snapshot: () -> TimelineRetainedContentPresentationSnapshot?
    }

    private var entriesBySurfaceRole: [String: Entry] = [:]

    func register(
        surfaceRole: String,
        source: any TimelineRetainedContentPresentationSource
    ) {
        entriesBySurfaceRole[surfaceRole] = Entry(
            ownerID: ObjectIdentifier(source),
            snapshot: { [weak source] in
                source?.retainedContentPresentationSnapshot
            }
        )
    }

    func unregister(
        surfaceRole: String,
        source: any TimelineRetainedContentPresentationSource
    ) {
        guard entriesBySurfaceRole[surfaceRole]?.ownerID == ObjectIdentifier(source) else {
            return
        }
        entriesBySurfaceRole[surfaceRole] = nil
    }

    func snapshot(surfaceRole: String) -> TimelineRetainedContentPresentationSnapshot {
        entriesBySurfaceRole[surfaceRole]?.snapshot() ?? .zero
    }
}
#endif

@MainActor
protocol TimelinePinchRetainedSurfaceParticipant: AnyObject {
    var timelinePinchSurfaceRole: String { get }
    var timelinePinchPresentedProjectFrame: Int { get }
    var timelinePinchAppliedScaleX: CGFloat { get }
    var timelinePinchPreparedContentWidth: CGFloat { get }
    var timelinePinchPreparedTotalFrames: Int { get }
    var timelinePinchIsCommitMaterializationReady: Bool { get }
    func beginTimelinePinchPresentation()
    func applyTimelinePinchPresentation(scaleX: CGFloat, projectFrame: Int)
    func finishTimelinePinchPresentation(scaleX: CGFloat, projectFrame: Int)
    func commitTimelinePinchMaterializedPresentation()
    func cancelTimelinePinchPresentation()
}

@MainActor
protocol TimelinePinchDynamicOverlayParticipant: AnyObject {
    var timelinePinchOverlayRole: String { get }
    func applyTimelinePinchOverlay(scaleX: CGFloat)
    func resetTimelinePinchOverlay()
}

@MainActor
protocol TimelinePinchGeometrySurfaceParticipant: AnyObject {
    var timelinePinchGeometrySurfaceRole: String { get }
    var timelinePinchVisibleNodeCount: Int { get }
    var timelinePinchFixedTextNodeCount: Int { get }
    var timelinePinchFixedArrowNodeCount: Int { get }
    var timelinePinchFixedDeleteNodeCount: Int { get }
    var timelinePinchGeometryProjectFrame: Int { get }
    var timelinePinchGeometryScaleX: CGFloat { get }
    func beginTimelinePinchGeometry(scaleX: CGFloat, projectFrame: Int)
    func applyTimelinePinchGeometry(scaleX: CGFloat, projectFrame: Int)
    func finishTimelinePinchGeometry(scaleX: CGFloat, projectFrame: Int)
    func resetTimelinePinchGeometry()
}

extension TimelinePinchGeometrySurfaceParticipant {
    var timelinePinchFixedDeleteNodeCount: Int { 0 }
}

/// One input-callback owner for every GPU-resident timeline page and lightweight
/// overlay. No SwiftUI/model publish occurs between begin and finish.
///
/// IMPORTANT!! Every pinch sample fans the same scale to ruler, waveform and
/// clip pages, frame-projects subtitle vector nodes, and updates dynamic
/// overlays in this single synchronous call. Playback keeps supplying the same
/// project frame through the render clock. Optimizations may not skip a
/// surface or defer it until release.
@MainActor
final class TimelinePinchSurfaceCoordinator {
    static let shared = TimelinePinchSurfaceCoordinator()

    private struct ApplyMeasurement {
        let totalMilliseconds: Double
        let retainedSurfaceMilliseconds: Double
        let geometrySurfaceMilliseconds: Double
        let dynamicOverlayMilliseconds: Double

        var coordinatorOverheadMilliseconds: Double {
            max(
                0,
                totalMilliseconds
                    - retainedSurfaceMilliseconds
                    - geometrySurfaceMilliseconds
                    - dynamicOverlayMilliseconds
            )
        }
    }

    private final class WeakSurface {
        weak var value: (any TimelinePinchRetainedSurfaceParticipant)?
        init(_ value: any TimelinePinchRetainedSurfaceParticipant) {
            self.value = value
        }
    }

    private final class WeakOverlay {
        weak var value: (any TimelinePinchDynamicOverlayParticipant)?
        init(_ value: any TimelinePinchDynamicOverlayParticipant) {
            self.value = value
        }
    }

    private final class WeakGeometrySurface {
        weak var value: (any TimelinePinchGeometrySurfaceParticipant)?
        init(_ value: any TimelinePinchGeometrySurfaceParticipant) {
            self.value = value
        }
    }

    private var surfaces: [ObjectIdentifier: WeakSurface] = [:]
    private var overlays: [ObjectIdentifier: WeakOverlay] = [:]
    private var geometrySurfaces: [ObjectIdentifier: WeakGeometrySurface] = [:]
    private var pendingCommittedSurfaceIDs = Set<ObjectIdentifier>()
    private var activeSourceRole: String?
    private var activeScaleX: CGFloat = 1
    private var interactionBaseScaleX: CGFloat = 1
    private var startScale: Double = 1
    private var targetScale: Double = 1
    private var startProjectFrame = 0
    private var latestProjectFrame = 0
    private var isPlaying = false
    private var updateSampleCount = 0
    private var overBudgetSampleCount = 0
    private var totalApplyMilliseconds = 0.0
    private var maximumApplyMilliseconds = 0.0
    private var playbackSyncSampleCount = 0
    private var playbackSyncOverBudgetSampleCount = 0
    private var playbackSyncTotalApplyMilliseconds = 0.0
    private var playbackSyncMaximumApplyMilliseconds = 0.0
    private var retainedSurfaceMaximumApplyMilliseconds = 0.0
    private var geometrySurfaceMaximumApplyMilliseconds = 0.0
    private var dynamicOverlayMaximumApplyMilliseconds = 0.0
    private var coordinatorOverheadMaximumApplyMilliseconds = 0.0
    private var finishUptime: TimeInterval?
    private var coordinatedLayerTransactionDepth = 0
    /// Invalidates a scheduled settle deadline whenever the session changes.
    private var settleSessionToken: UInt64 = 0

    var isPinchPresentationActive: Bool {
        activeSourceRole != nil
    }

    var isAcceptingPinchInput: Bool {
        activeSourceRole != nil && finishUptime == nil
    }

    /// Participants use this to avoid opening nested Core Animation
    /// transactions. One input callback owns exactly one disabled-actions
    /// transaction across every retained page, vector node and overlay.
    var isApplyingCoordinatedLayerTransaction: Bool {
        coordinatedLayerTransactionDepth > 0
    }

    func registerSurface(_ surface: any TimelinePinchRetainedSurfaceParticipant) {
        surfaces[ObjectIdentifier(surface)] = WeakSurface(surface)
    }

    func unregisterSurface(_ surface: any TimelinePinchRetainedSurfaceParticipant) {
        let identifier = ObjectIdentifier(surface)
        surfaces[identifier] = nil
        pendingCommittedSurfaceIDs.remove(identifier)
        settleFinishedPinchIfPossible()
    }

    func registerOverlay(_ overlay: any TimelinePinchDynamicOverlayParticipant) {
        overlays[ObjectIdentifier(overlay)] = WeakOverlay(overlay)
        if activeSourceRole != nil {
            performCoordinatedLayerTransaction {
                overlay.applyTimelinePinchOverlay(scaleX: activeScaleX)
            }
        }
    }

    func unregisterOverlay(_ overlay: any TimelinePinchDynamicOverlayParticipant) {
        overlays[ObjectIdentifier(overlay)] = nil
    }

    func registerGeometrySurface(
        _ surface: any TimelinePinchGeometrySurfaceParticipant
    ) {
        geometrySurfaces[ObjectIdentifier(surface)] = WeakGeometrySurface(surface)
        if activeSourceRole != nil {
            performCoordinatedLayerTransaction {
                surface.beginTimelinePinchGeometry(
                    scaleX: activeScaleX,
                    projectFrame: latestProjectFrame
                )
            }
        }
    }

    func unregisterGeometrySurface(
        _ surface: any TimelinePinchGeometrySurfaceParticipant
    ) {
        geometrySurfaces[ObjectIdentifier(surface)] = nil
    }

    func begin(
        sourceRole: String,
        isPlaying: Bool,
        projectFrame: Int,
        baseScale: Double
    ) {
        pruneReleasedParticipants()
        let handsOffPendingCommit =
            activeSourceRole != nil && finishUptime != nil
        guard activeSourceRole == nil || handsOffPendingCommit else { return }
        // A deadline scheduled for the gesture being superseded must not fire
        // against this one; it was scheduled from an earlier wall clock and
        // would force-settle a release that has barely started.
        settleSessionToken &+= 1
        if handsOffPendingCommit {
            let settleUptime = max(
                0,
                ProcessInfo.processInfo.systemUptime - (finishUptime ?? 0)
            )
            // IMPORTANT!! A new physical pinch may begin before SwiftUI has
            // materialized the prior release. Ignoring that begin freezes all
            // retained surfaces for the entire next gesture. Close the prior
            // measurement, retain its already-visible GPU presentation, and
            // synchronously hand it to the new input sequence.
            logFinishedPinch(
                settleUptime: settleUptime,
                completionReason: "superseded_by_next_pinch"
            )
            AutomationLogger.shared.log(
                "timeline_pinch_commit_handoff",
                fields: [
                    "previous_source_role": .string(activeSourceRole ?? "unknown"),
                    "next_source_role": .string(sourceRole),
                    "pending_materialization_count":
                        .int(pendingCommittedSurfaceIDs.count),
                    "preserved_scale_x": .double(Double(activeScaleX)),
                    "preserved_project_frame": .int(latestProjectFrame),
                    "status": .string("recovered")
                ]
            )
            pendingCommittedSurfaceIDs.removeAll(keepingCapacity: true)
            finishUptime = nil
        } else {
            activeScaleX = 1
        }
        interactionBaseScaleX = activeScaleX
        activeSourceRole = sourceRole
        startScale = baseScale.isFinite ? baseScale : 1
        targetScale = startScale
        startProjectFrame = max(0, projectFrame)
        latestProjectFrame = startProjectFrame
        self.isPlaying = isPlaying
        updateSampleCount = 0
        overBudgetSampleCount = 0
        totalApplyMilliseconds = 0
        maximumApplyMilliseconds = 0
        playbackSyncSampleCount = 0
        playbackSyncOverBudgetSampleCount = 0
        playbackSyncTotalApplyMilliseconds = 0
        playbackSyncMaximumApplyMilliseconds = 0
        retainedSurfaceMaximumApplyMilliseconds = 0
        geometrySurfaceMaximumApplyMilliseconds = 0
        dynamicOverlayMaximumApplyMilliseconds = 0
        coordinatorOverheadMaximumApplyMilliseconds = 0
        finishUptime = nil
        pendingCommittedSurfaceIDs.removeAll(keepingCapacity: true)
        performCoordinatedLayerTransaction {
            for entry in surfaces.values {
                entry.value?.beginTimelinePinchPresentation()
            }
            for entry in geometrySurfaces.values {
                entry.value?.beginTimelinePinchGeometry(
                    scaleX: activeScaleX,
                    projectFrame: startProjectFrame
                )
            }
            for entry in overlays.values {
                entry.value?.applyTimelinePinchOverlay(scaleX: activeScaleX)
            }
        }
    }

    func update(
        sourceRole: String,
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        guard activeSourceRole == sourceRole, finishUptime == nil else { return }
        let resolvedScaleX = TimelinePinchLayerTransformPolicy.clampedScaleX(
            interactionBaseScaleX
                * TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        )
        // IMPORTANT!! During playback the display-linked player sample is the
        // project-frame authority. SwiftUI gesture closures can still carry a
        // model frame from the preceding source-FPS update; accepting it here
        // would visibly rewind every lane after the render clock had already
        // advanced video, editor and retained/vector surfaces together.
        if !isPlaying {
            latestProjectFrame = max(0, projectFrame)
        }
        activeScaleX = resolvedScaleX
        let measurement = applyPresentation(
            scaleX: resolvedScaleX,
            projectFrame: latestProjectFrame
        )
        recordPhaseMaximums(measurement)
        updateSampleCount += 1
        totalApplyMilliseconds += measurement.totalMilliseconds
        maximumApplyMilliseconds = max(
            maximumApplyMilliseconds,
            measurement.totalMilliseconds
        )
        if measurement.totalMilliseconds
            > TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds {
            overBudgetSampleCount += 1
        }
    }

    /// Canonical playback continuation while two fingers remain down. The
    /// segment render-clock consumer calls this first; every retained surface,
    /// vector segment and dynamic overlay receives the same player frame in
    /// this one transaction before independent surface clocks can diverge.
    func applyPlaybackProjectFrame(_ projectFrame: Int) {
        guard activeSourceRole != nil,
              finishUptime == nil else {
            return
        }
        isPlaying = true
        let resolvedProjectFrame = max(0, projectFrame)
        guard resolvedProjectFrame != latestProjectFrame else { return }
        latestProjectFrame = resolvedProjectFrame
        let measurement = applyPresentation(
            scaleX: activeScaleX,
            projectFrame: resolvedProjectFrame
        )
        recordPhaseMaximums(measurement)
        playbackSyncSampleCount += 1
        playbackSyncTotalApplyMilliseconds += measurement.totalMilliseconds
        playbackSyncMaximumApplyMilliseconds = max(
            playbackSyncMaximumApplyMilliseconds,
            measurement.totalMilliseconds
        )
        if measurement.totalMilliseconds
            > TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds {
            playbackSyncOverBudgetSampleCount += 1
        }
    }

    func finish(
        sourceRole: String,
        scaleX: CGFloat,
        projectFrame: Int,
        targetScale: Double
    ) {
        guard activeSourceRole == sourceRole, finishUptime == nil else { return }
        update(
            sourceRole: sourceRole,
            scaleX: scaleX,
            projectFrame: projectFrame
        )
        if !isPlaying {
            latestProjectFrame = max(0, projectFrame)
        }
        self.targetScale = targetScale.isFinite ? targetScale : startScale
        finishUptime = ProcessInfo.processInfo.systemUptime
        let live = liveSurfaces()
        pendingCommittedSurfaceIDs = Set(live.map(ObjectIdentifier.init))
        performCoordinatedLayerTransaction {
            for surface in live {
                surface.finishTimelinePinchPresentation(
                    scaleX: activeScaleX,
                    projectFrame: latestProjectFrame
                )
            }
            for surface in liveGeometrySurfaces() {
                surface.finishTimelinePinchGeometry(
                    scaleX: activeScaleX,
                    projectFrame: latestProjectFrame
                )
            }
        }
        settleFinishedPinchIfPossible()
        scheduleSettleDeadlineIfNeeded()
    }

    func cancel(sourceRole: String) {
        guard activeSourceRole == sourceRole else { return }
        performCoordinatedLayerTransaction {
            for surface in liveSurfaces() {
                surface.cancelTimelinePinchPresentation()
            }
            for surface in liveGeometrySurfaces() {
                surface.resetTimelinePinchGeometry()
            }
            for overlay in liveOverlays() {
                overlay.resetTimelinePinchOverlay()
            }
        }
        resetSession()
    }

    func retainedSurfaceDidMaterialize(
        _ surface: any TimelinePinchRetainedSurfaceParticipant
    ) {
        guard surface.timelinePinchIsCommitMaterializationReady,
              surface.timelinePinchPresentedProjectFrame
                == latestProjectFrame,
              surface.timelinePinchPreparedContentWidth.isFinite,
              surface.timelinePinchPreparedContentWidth > 0,
              surface.timelinePinchPreparedTotalFrames > 0 else {
            AutomationLogger.shared.log(
                "timeline_pinch_atomic_surface_rejected",
                fields: [
                    "surface_role":
                        .string(surface.timelinePinchSurfaceRole),
                    "prepared_project_frame":
                        .int(surface.timelinePinchPresentedProjectFrame),
                    "expected_project_frame": .int(latestProjectFrame),
                    "prepared_content_width": .double(
                        Double(surface.timelinePinchPreparedContentWidth)
                    ),
                    "prepared_total_frames":
                        .int(surface.timelinePinchPreparedTotalFrames),
                    "status": .string("not_ready")
                ]
            )
            return
        }
        pendingCommittedSurfaceIDs.remove(ObjectIdentifier(surface))
        settleFinishedPinchIfPossible()
    }

    private func settleFinishedPinchIfPossible() {
        guard activeSourceRole != nil,
              let finishUptime,
              pendingCommittedSurfaceIDs.isEmpty else {
            return
        }
        let live = liveSurfaces()
        let preparedWidths = live.map(\.timelinePinchPreparedContentWidth)
        let preparedFrames = live.map(\.timelinePinchPresentedProjectFrame)
        let preparedTotalFrames = live.map(\.timelinePinchPreparedTotalFrames)
        let minimumWidth = preparedWidths.min() ?? 0
        let maximumWidth = preparedWidths.max() ?? 0
        let allSurfacesReady = live.allSatisfy(
            \.timelinePinchIsCommitMaterializationReady
        )
        let sharedFrame =
            preparedFrames.allSatisfy { $0 == latestProjectFrame }
        let sharedWidth =
            minimumWidth.isFinite
            && maximumWidth.isFinite
            && abs(maximumWidth - minimumWidth) <= 0.5
        let sharedTotalFrames =
            Set(preparedTotalFrames).count <= 1
            && preparedTotalFrames.allSatisfy { $0 > 0 }
        guard allSurfacesReady,
              sharedFrame,
              sharedWidth,
              sharedTotalFrames else {
            let totalFramesByRole = live
                .map { "\($0.timelinePinchSurfaceRole)=\($0.timelinePinchPreparedTotalFrames)" }
                .sorted()
                .joined(separator: ";")
            AutomationLogger.shared.log(
                "timeline_pinch_atomic_surface_barrier",
                fields: [
                    "prepared_surface_count": .int(live.count),
                    "prepared_frame_min":
                        .int(preparedFrames.min() ?? -1),
                    "prepared_frame_max":
                        .int(preparedFrames.max() ?? -1),
                    "expected_project_frame": .int(latestProjectFrame),
                    "prepared_width_min":
                        .double(Double(minimumWidth)),
                    "prepared_width_max":
                        .double(Double(maximumWidth)),
                    "prepared_total_frame_variant_count":
                        .int(Set(preparedTotalFrames).count),
                    "prepared_total_frames_by_role":
                        .string(totalFramesByRole),
                    "status": .string("waiting")
                ]
            )
            return
        }
        // Capture proof while the final vector geometry and inverse-scaled
        // overlays still expose the exact frame/scale/counts used for the
        // gesture. Resetting first would erase those measurements and turn a
        // correct pinch into a false synchronization failure.
        logFinishedPinch(
            settleUptime: ProcessInfo.processInfo.systemUptime - finishUptime,
            completionReason: "atomic_materialized"
        )
        // IMPORTANT!! No retained page may remove its live pinch transform on
        // its own. Ruler, waveform, clip/subtitle pages, vector replacements
        // and lightweight overlays cross the release boundary together in this
        // one disabled-actions transaction after every page has the same frame,
        // width and total-frame identity ready.
        performCoordinatedLayerTransaction {
            for surface in live {
                surface.commitTimelinePinchMaterializedPresentation()
            }
            for overlay in liveOverlays() {
                overlay.resetTimelinePinchOverlay()
            }
            for surface in liveGeometrySurfaces() {
                surface.resetTimelinePinchGeometry()
            }
        }
        resetSession()
    }

    private func logFinishedPinch(
        settleUptime: TimeInterval,
        completionReason: String
    ) {
        let live = liveSurfaces()
        let frames = live.map(\.timelinePinchPresentedProjectFrame).filter { $0 >= 0 }
        let roles = live.map(\.timelinePinchSurfaceRole).sorted()
        let overlayRoles = liveOverlays().map(\.timelinePinchOverlayRole)
        let geometry = liveGeometrySurfaces()
        let geometryRoles = geometry.map(\.timelinePinchGeometrySurfaceRole).sorted()
        let geometryFrames = geometry
            .map(\.timelinePinchGeometryProjectFrame)
            .filter { $0 >= 0 }
        let minimumFrame = frames.min() ?? latestProjectFrame
        let maximumFrame = frames.max() ?? latestProjectFrame
        let combinedSampleCount =
            updateSampleCount + playbackSyncSampleCount
        let combinedApplyMilliseconds =
            totalApplyMilliseconds + playbackSyncTotalApplyMilliseconds
        let combinedMaximumApplyMilliseconds = max(
            maximumApplyMilliseconds,
            playbackSyncMaximumApplyMilliseconds
        )
        let combinedOverBudgetSampleCount =
            overBudgetSampleCount + playbackSyncOverBudgetSampleCount
        let meanMilliseconds = combinedSampleCount > 0
            ? combinedApplyMilliseconds / Double(combinedSampleCount)
            : 0
        let surfaceScaleMatch = live.allSatisfy {
            abs($0.timelinePinchAppliedScaleX - activeScaleX) <= 0.000_1
        }
        let frameMatch =
            minimumFrame == latestProjectFrame
            && maximumFrame == latestProjectFrame
        let geometryFrameMatch = geometryFrames.allSatisfy {
            $0 == latestProjectFrame
        }
        let geometryScaleMatch = geometry.allSatisfy {
            abs($0.timelinePinchGeometryScaleX - activeScaleX) <= 0.000_1
        }
        let allSurfaceSync =
            frameMatch
            && surfaceScaleMatch
            && geometryFrameMatch
            && geometryScaleMatch
        AutomationLogger.shared.log(
            "timeline_pinch_gpu_transform_budget",
            fields: [
                "source_role": .string(activeSourceRole ?? "unknown"),
                "is_playing": .bool(isPlaying),
                "start_project_frame": .int(startProjectFrame),
                "latest_input_project_frame": .int(latestProjectFrame),
                "presented_frame_min": .int(minimumFrame),
                "presented_frame_max": .int(maximumFrame),
                "surface_frame_match": .bool(frameMatch),
                "surface_scale_match": .bool(surfaceScaleMatch),
                "geometry_frame_match": .bool(geometryFrameMatch),
                "geometry_scale_match": .bool(geometryScaleMatch),
                "retained_surface_count": .int(live.count),
                "retained_surface_roles": .string(roles.joined(separator: ",")),
                "geometry_surface_count": .int(geometry.count),
                "geometry_surface_roles": .string(
                    geometryRoles.joined(separator: ",")
                ),
                "geometry_visible_node_count": .int(
                    geometry.reduce(0) { $0 + $1.timelinePinchVisibleNodeCount }
                ),
                "fixed_text_node_count": .int(
                    geometry.reduce(0) { $0 + $1.timelinePinchFixedTextNodeCount }
                ),
                "fixed_arrow_node_count": .int(
                    geometry.reduce(0) { $0 + $1.timelinePinchFixedArrowNodeCount }
                ),
                "fixed_delete_node_count": .int(
                    geometry.reduce(0) { $0 + $1.timelinePinchFixedDeleteNodeCount }
                ),
                "geometry_mode": .string(
                    geometry.isEmpty
                        ? "missing"
                        : "vector_bounds_position_fixed_chrome"
                ),
                "subtitle_geometry_mode": .string(
                    geometry.contains {
                        $0.timelinePinchGeometrySurfaceRole
                            == "subtitle_segment_vector_geometry"
                    }
                        ? "vector_bounds_position_fixed_chrome"
                        : "missing"
                ),
                "dynamic_overlay_count": .int(overlayRoles.count),
                "clip_delete_overlay_count": .int(
                    overlayRoles.filter { $0 == "clip_delete_control" }.count
                ),
                "input_sample_count": .int(updateSampleCount),
                "playback_sync_sample_count": .int(playbackSyncSampleCount),
                "playback_sync_mean_ms": .double(
                    playbackSyncSampleCount > 0
                        ? playbackSyncTotalApplyMilliseconds
                            / Double(playbackSyncSampleCount)
                        : 0
                ),
                "playback_sync_max_ms":
                    .double(playbackSyncMaximumApplyMilliseconds),
                "playback_sync_over_240hz_budget_count":
                    .int(playbackSyncOverBudgetSampleCount),
                "gpu_transform_mean_ms": .double(meanMilliseconds),
                "gpu_transform_max_ms":
                    .double(combinedMaximumApplyMilliseconds),
                "retained_surface_max_ms":
                    .double(retainedSurfaceMaximumApplyMilliseconds),
                "geometry_surface_max_ms":
                    .double(geometrySurfaceMaximumApplyMilliseconds),
                "dynamic_overlay_max_ms":
                    .double(dynamicOverlayMaximumApplyMilliseconds),
                "coordinator_transaction_overhead_max_ms":
                    .double(coordinatorOverheadMaximumApplyMilliseconds),
                "over_240hz_budget_count":
                    .int(combinedOverBudgetSampleCount),
                "frame_budget_ms": .double(
                    TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds
                ),
                "settle_materialization_ms": .double(max(0, settleUptime * 1_000)),
                "completion_reason": .string(completionReason),
                "pending_materialization_count":
                    .int(pendingCommittedSurfaceIDs.count),
                "start_scale": .double(startScale),
                "target_scale": .double(targetScale),
                "scale_x": .double(Double(activeScaleX)),
                "all_surface_sync_status": .string(
                    allSurfaceSync ? "pass" : "fail"
                ),
                "status": .string(
                    combinedMaximumApplyMilliseconds
                        <= TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds
                        && allSurfaceSync
                        && !geometry.isEmpty
                        ? "pass"
                        : "fail"
                )
            ]
        )
    }

    private func applyPresentation(
        scaleX: CGFloat,
        projectFrame: Int
    ) -> ApplyMeasurement {
        let start = CACurrentMediaTime()
        var retainedEnd = start
        var geometryEnd = start
        var overlayEnd = start
        performCoordinatedLayerTransaction {
            for entry in surfaces.values {
                entry.value?.applyTimelinePinchPresentation(
                    scaleX: scaleX,
                    projectFrame: projectFrame
                )
            }
            retainedEnd = CACurrentMediaTime()
            for entry in geometrySurfaces.values {
                entry.value?.applyTimelinePinchGeometry(
                    scaleX: scaleX,
                    projectFrame: projectFrame
                )
            }
            geometryEnd = CACurrentMediaTime()
            for entry in overlays.values {
                entry.value?.applyTimelinePinchOverlay(scaleX: scaleX)
            }
            overlayEnd = CACurrentMediaTime()
        }
        let end = CACurrentMediaTime()
        return ApplyMeasurement(
            totalMilliseconds: max(0, (end - start) * 1_000),
            retainedSurfaceMilliseconds: max(
                0,
                (retainedEnd - start) * 1_000
            ),
            geometrySurfaceMilliseconds: max(
                0,
                (geometryEnd - retainedEnd) * 1_000
            ),
            dynamicOverlayMilliseconds: max(
                0,
                (overlayEnd - geometryEnd) * 1_000
            )
        )
    }

    private func recordPhaseMaximums(_ measurement: ApplyMeasurement) {
        retainedSurfaceMaximumApplyMilliseconds = max(
            retainedSurfaceMaximumApplyMilliseconds,
            measurement.retainedSurfaceMilliseconds
        )
        geometrySurfaceMaximumApplyMilliseconds = max(
            geometrySurfaceMaximumApplyMilliseconds,
            measurement.geometrySurfaceMilliseconds
        )
        dynamicOverlayMaximumApplyMilliseconds = max(
            dynamicOverlayMaximumApplyMilliseconds,
            measurement.dynamicOverlayMilliseconds
        )
        coordinatorOverheadMaximumApplyMilliseconds = max(
            coordinatorOverheadMaximumApplyMilliseconds,
            measurement.coordinatorOverheadMilliseconds
        )
    }

    private func performCoordinatedLayerTransaction<Result>(
        _ body: () -> Result
    ) -> Result {
        if coordinatedLayerTransactionDepth > 0 {
            coordinatedLayerTransactionDepth += 1
            defer { coordinatedLayerTransactionDepth -= 1 }
            return body()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        coordinatedLayerTransactionDepth = 1
        defer {
            coordinatedLayerTransactionDepth = 0
            CATransaction.commit()
        }
        return body()
    }

    private func liveSurfaces() -> [any TimelinePinchRetainedSurfaceParticipant] {
        pruneReleasedParticipants()
        return surfaces.values.compactMap(\.value)
    }

    private func liveOverlays() -> [any TimelinePinchDynamicOverlayParticipant] {
        pruneReleasedParticipants()
        return overlays.values.compactMap(\.value)
    }

    private func liveGeometrySurfaces()
        -> [any TimelinePinchGeometrySurfaceParticipant] {
        pruneReleasedParticipants()
        return geometrySurfaces.values.compactMap(\.value)
    }

    private func pruneReleasedParticipants() {
        surfaces = surfaces.filter { $0.value.value != nil }
        overlays = overlays.filter { $0.value.value != nil }
        geometrySurfaces = geometrySurfaces.filter { $0.value.value != nil }
        pendingCommittedSurfaceIDs = pendingCommittedSurfaceIDs.filter {
            surfaces[$0]?.value != nil
        }
    }

    private func resetSession() {
        activeSourceRole = nil
        activeScaleX = 1
        interactionBaseScaleX = 1
        pendingCommittedSurfaceIDs.removeAll(keepingCapacity: true)
        finishUptime = nil
        settleSessionToken &+= 1
    }

    // MARK: - Fail-closed settle deadline

    /// IMPORTANT!! `settleFinishedPinchIfPossible` only releases the gesture
    /// once EVERY registered page has re-materialized. Until then the retained
    /// pages that use a vector replacement stay at `opacity = 0` and
    /// `applyLive` is refused, so one page that never reports back freezes the
    /// whole timeline until the next pinch rescues it. The barrier now has more
    /// participants than it did when it was written (the clip page rejoins the
    /// retained path here), so the stall must be bounded rather than trusted.
    ///
    /// The field distribution of `settle_materialization_ms` in build 656 was
    /// p50 81.8 / p95 156.9 / max 276.9 over 47 pinches, so this deadline is
    /// more than twice the worst measured settle and cannot fire on a healthy
    /// release.
    static let settleDeadlineSeconds: TimeInterval = 0.6

    private func scheduleSettleDeadlineIfNeeded() {
        guard activeSourceRole != nil,
              finishUptime != nil else {
            return
        }
        let token = settleSessionToken
        DispatchQueue.main.asyncAfter(
            deadline: .now() + Self.settleDeadlineSeconds
        ) { [weak self] in
            self?.forceSettleFinishedPinch(token: token)
        }
    }

    private func forceSettleFinishedPinch(token: UInt64) {
        guard token == settleSessionToken,
              activeSourceRole != nil,
              let finishUptime else {
            return
        }
        logFinishedPinch(
            settleUptime: ProcessInfo.processInfo.systemUptime - finishUptime,
            completionReason: "settle_deadline_forced"
        )
        // Fail closed: a page that never materialized is returned to its own
        // committed geometry with its raster visible again. That can cost one
        // visible scale correction, which is strictly better than leaving a
        // hidden page and a frozen timeline.
        performCoordinatedLayerTransaction {
            for surface in liveSurfaces() {
                if surface.timelinePinchIsCommitMaterializationReady {
                    surface.commitTimelinePinchMaterializedPresentation()
                } else {
                    surface.cancelTimelinePinchPresentation()
                }
            }
            for overlay in liveOverlays() {
                overlay.resetTimelinePinchOverlay()
            }
            for surface in liveGeometrySurfaces() {
                surface.resetTimelinePinchGeometry()
            }
        }
        resetSession()
    }
}
