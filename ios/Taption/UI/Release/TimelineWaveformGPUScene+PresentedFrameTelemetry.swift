import Foundation
import Metal
import QuartzCore
import SwiftUI
import TaptionCoreEngine
import UIKit

/// Which owner is presenting the visible waveform pixels right now.
nonisolated enum WaveformSurfaceRenderer: String, Sendable {
    /// The persistent Metal scene owns the visible pixels.
    case metal
    /// The Metal layer is hidden and the retained Canvas page IS the visible
    /// waveform (`TimelineWaveformInteractionFallbackPolicy`).
    case fallbackCanvas = "fallback"
    /// Neither owner can be presenting a waveform. This is the value that makes
    /// the owner's "사라짐" symptom observable in a log instead of only in a
    /// screen recording.
    case none
}

/// Exact visible owner used by the reconstructible waveform-frame trace.
///
/// `WaveformSurfaceRenderer.fallbackCanvas` predates the retained-host split and
/// cannot distinguish the interaction page from the pre-Metal legacy Canvas.
/// Keep that compatibility field, but make the new trace name the pixels that
/// were actually visible.
nonisolated enum WaveformPresentedPixelSurface: String, Sendable {
    case metalScene = "metal_scene"
    case retainedSwiftUIPage = "retained_swiftui_page"
    case legacyCanvas = "legacy_canvas"
    case none

    static func resolve(
        renderer: WaveformSurfaceRenderer,
        rendererReason: String
    ) -> WaveformPresentedPixelSurface {
        switch renderer {
        case .metal:
            return .metalScene
        case .fallbackCanvas:
            return [
                "interaction_gate",
                "retained_page_shipping_owner"
            ].contains(rendererReason)
                ? .retainedSwiftUIPage
                : .legacyCanvas
        case .none:
            return .none
        }
    }
}

/// One content-window decision made by either retained-page refill tracker.
/// `ownerID` is the tracker's existing `settleHoldOwnerKey`, so the device log
/// can prove whether `WaveformPanelView` and
/// `TimelineRetainedContentTranslationHost` sampled the same stream or two
/// independently advancing streams.
nonisolated struct WaveformContentPagePresentationTrace: Equatable, Sendable {
    var ownerRole = "unknown"
    var ownerID = "unknown"
    var refillDirection = "unknown"
    var contentWidth: CGFloat = .nan
    var originX: CGFloat = .nan
    var width: CGFloat = .nan
    var rasterGeneration: UInt64 = 0
    var totalFrames = 1

    var isValid: Bool {
        contentWidth.isFinite && contentWidth > 0
            && originX.isFinite
            && width.isFinite && width > 0
            && totalFrames > 0
    }
}

/// Final retained-host placement after the stale-page transform, pinch scale,
/// default layer anchor correction and device-pixel translation snap have all
/// composed. These are the values that reach `CALayer`, not policy inputs.
nonisolated struct WaveformRetainedHostPresentationTrace: Equatable, Sendable {
    var ownerRole = "waveform_panel"
    var ownerID = "unknown"
    var trackerOwnerRole = "timeline_retained_content_host"
    var trackerOwnerID = "unknown"
    var refillDirection = "unknown"
    var projectFrame = -1
    var presentationGeneration: UInt64 = 0
    var totalFrames = 1
    var viewportWidth: CGFloat = .nan
    var pageContentWidth: CGFloat = .nan
    var pageOriginX: CGFloat = .nan
    var pageWidth: CGFloat = .nan
    var pageRasterGeneration: UInt64 = 0
    var liveContentWidth: CGFloat = .nan
    var liveContentOffsetX: CGFloat = .nan
    var liveGeometryGeneration: UInt64 = 0
    var resolvedScaleX: CGFloat = 1
    var resolvedTranslationX: CGFloat = 0
    var effectiveContentTranslationX: CGFloat = 0
    var anchorPointX: CGFloat = 0.5
    var anchorPointY: CGFloat = 0.5
    var layerPositionX: CGFloat = .nan
    var layerBoundsOriginX: CGFloat = .nan
    var layerBoundsWidth: CGFloat = .nan
    var route = "unknown"
    var pinchScaleX: CGFloat = 1
    var staleTransformScaleX: CGFloat = 1
    var staleTransformTranslationX: CGFloat = 0
    var usesStaleTransform = false

    var isValid: Bool {
        projectFrame >= 0 && totalFrames > 0
            && viewportWidth.isFinite && viewportWidth > 0
            && pageContentWidth.isFinite && pageContentWidth > 0
            && pageOriginX.isFinite
            && pageWidth.isFinite && pageWidth > 0
            && liveContentWidth.isFinite && liveContentWidth > 0
            && liveContentOffsetX.isFinite
            && resolvedScaleX.isFinite && resolvedScaleX > 0
            && resolvedTranslationX.isFinite
            && effectiveContentTranslationX.isFinite
    }
}

/// Geometry encoded into one Metal drawable. The trace is committed only from
/// the drawable-presented handler on device (completion on Simulator), so a
/// submitted frame is never mislabeled as a visible one.
nonisolated struct WaveformMetalPresentationTrace: Equatable, Sendable {
    var ownerRole = "waveform_metal_scene"
    var ownerID = "unknown"
    var projectFrame = -1
    var presentationGeneration: UInt64 = 0
    var totalFrames = 1
    /// Canonical packet value consumed by every non-Metal timeline lane.
    var logicalContentOffsetX: CGFloat = .nan
    /// Shader value after the bounded one-refresh interaction correction.
    var contentOffsetX: CGFloat = .nan
    var contentWidth: CGFloat = .nan
    var viewportWidth: CGFloat = .nan
    var anchorPointX: CGFloat = 0.5
    var anchorPointY: CGFloat = 0.5
    var drawPlanLevelIndex = -1
    var drawPlanFirstPeakIndex = -1
    var drawPlanPeakCount = 0
    var drawPlanDecimation = 0
    var drawableWidth = 0
    var drawableHeight = 0

    var isValid: Bool {
        projectFrame >= 0 && totalFrames > 0
            && contentOffsetX.isFinite
            && contentWidth.isFinite && contentWidth > 0
            && viewportWidth.isFinite && viewportWidth > 0
    }
}

nonisolated struct WaveformPresentedFrameSpan: Equatable, Sendable {
    static let unavailable = WaveformPresentedFrameSpan(start: -1, end: -1)

    let start: Int
    let end: Int

    var isAvailable: Bool { start >= 0 && end >= start }
}

/// One reconstructible sample of the pixels the owner could see.
nonisolated struct WaveformPresentedFrameSnapshot: Equatable, Sendable {
    var sampleReason = "initial"
    var sampleSource = "unknown"
    var presentationPhase = "unknown"
    var pixelSurface = WaveformPresentedPixelSurface.none
    var surfaceReason = "initial"
    var gestureSequence: UInt64 = 0
    var isGestureActive = false
    var isPinchActive = false

    var ownerRole = "unknown"
    var ownerID = "unknown"
    var trackerOwnerRole = "unknown"
    var trackerOwnerID = "unknown"
    var refillDirection = "unknown"
    var route = "unknown"
    var projectFrame = -1
    var presentationGeneration: UInt64 = 0
    var totalFrames = 1
    var viewportWidth: CGFloat = .nan

    var pageContentWidth: CGFloat = .nan
    var pagePointsPerFrame: CGFloat = .nan
    var pageOriginX: CGFloat = .nan
    var pageWidth: CGFloat = .nan
    var pageRasterGeneration: UInt64 = 0
    var liveContentWidth: CGFloat = .nan
    var livePointsPerFrame: CGFloat = .nan
    var liveOriginX: CGFloat = .nan
    var liveContentOffsetX: CGFloat = .nan
    var liveGeometryGeneration: UInt64 = 0

    var resolvedScaleX: CGFloat = 1
    var resolvedTranslationX: CGFloat = 0
    var effectiveContentTranslationX: CGFloat = 0
    var anchorPointX: CGFloat = 0.5
    var anchorPointY: CGFloat = 0.5
    var layerPositionX: CGFloat = .nan
    var layerBoundsOriginX: CGFloat = .nan
    var layerBoundsWidth: CGFloat = .nan
    var pinchScaleX: CGFloat = 1
    var staleTransformScaleX: CGFloat = 1
    var staleTransformTranslationX: CGFloat = 0
    var usesStaleTransform = false

    var visibleFrameSpan = WaveformPresentedFrameSpan.unavailable
    var presentedFrameSpan = WaveformPresentedFrameSpan.unavailable
    var rasterFrameSpan = WaveformPresentedFrameSpan.unavailable
    var pageViewportCoverageRatio: Double = 0

    var contentTrackerOwnerID = "unknown"
    var contentRefillDirection = "unknown"
    var contentLiveRefillDirection = "unknown"
    var contentPageContentWidth: CGFloat = .nan
    var contentPagePointsPerFrame: CGFloat = .nan
    var contentPageOriginX: CGFloat = .nan
    var contentPageWidth: CGFloat = .nan
    var contentPageRasterGeneration: UInt64 = 0
    var contentLiveContentWidth: CGFloat = .nan
    var contentLivePointsPerFrame: CGFloat = .nan
    var contentLiveOriginX: CGFloat = .nan
    var contentLiveWidth: CGFloat = .nan
    var contentLiveRasterGeneration: UInt64 = 0

    var hostTrackerOwnerID = "unknown"
    var hostRefillDirection = "unknown"
    var hostPageOriginX: CGFloat = .nan
    var hostPageWidth: CGFloat = .nan
    var hostPageRasterGeneration: UInt64 = 0
    var trackerComparisonAvailable = false
    var trackerDirectionMatches = false
    var trackerOriginDeltaX: CGFloat = .nan
    var trackerWidthDeltaX: CGFloat = .nan

    var metalDrawPlanLevelIndex = -1
    var metalDrawPlanFirstPeakIndex = -1
    var metalDrawPlanPeakCount = 0
    var metalDrawPlanDecimation = 0
    var metalDrawableWidth = 0
    var metalDrawableHeight = 0
    var metalVisibleAtSubmission = false
    var metalLogicalContentOffsetX: CGFloat = .nan
    var metalPresentationCorrectionX: CGFloat = 0
}

nonisolated enum WaveformPresentedFrameTelemetryPolicy {
    static let eventName = "waveform_presented_frame"
    /// Five points per second plots sustained drift while staying far below the
    /// 120 Hz presentation cadence. Discrete surface/page/tracker changes emit
    /// immediately and do not wait for this cadence.
    static let interactionSampleInterval: TimeInterval = 0.2
    /// One gesture gets its own bounded budget, reset on the exact begin edge.
    /// At the normal cadence this covers 48 seconds plus discrete changes.
    static let gestureRecordCap = 240
    /// A separate process cap prevents unbounded logs without allowing one
    /// early reproduction to blind every later gesture in the same session.
    static let sessionRecordCap = 2_400

    struct StateIdentity: Equatable, Sendable {
        let pixelSurface: WaveformPresentedPixelSurface
        let surfaceReason: String
        let isGestureActive: Bool
        let isPinchActive: Bool
        let retainedPageRasterGeneration: UInt64
        let liveGeometryGeneration: UInt64
        let contentPageRasterGeneration: UInt64
        let contentLiveRasterGeneration: UInt64
        let contentTrackerOwnerID: String
        let contentRefillDirection: String
        let hostTrackerOwnerID: String
        let hostRefillDirection: String
        let route: String
        let usesStaleTransform: Bool
        let metalDrawPlanLevelIndex: Int
        let metalDrawPlanDecimation: Int
    }

    static func stateIdentity(
        _ snapshot: WaveformPresentedFrameSnapshot
    ) -> StateIdentity {
        let isMetal = snapshot.pixelSurface == .metalScene
        return StateIdentity(
            pixelSurface: snapshot.pixelSurface,
            surfaceReason: snapshot.surfaceReason,
            isGestureActive: snapshot.isGestureActive,
            isPinchActive: snapshot.isPinchActive,
            // A Metal generation advances for every drawable and is therefore
            // cadence data, not a discrete state transition.
            retainedPageRasterGeneration:
                isMetal ? 0 : snapshot.pageRasterGeneration,
            liveGeometryGeneration:
                isMetal ? 0 : snapshot.liveGeometryGeneration,
            contentPageRasterGeneration:
                snapshot.contentPageRasterGeneration,
            contentLiveRasterGeneration:
                snapshot.contentLiveRasterGeneration,
            contentTrackerOwnerID: snapshot.contentTrackerOwnerID,
            contentRefillDirection: snapshot.contentRefillDirection,
            hostTrackerOwnerID: snapshot.hostTrackerOwnerID,
            hostRefillDirection: snapshot.hostRefillDirection,
            route: snapshot.route,
            usesStaleTransform: snapshot.usesStaleTransform,
            metalDrawPlanLevelIndex: snapshot.metalDrawPlanLevelIndex,
            metalDrawPlanDecimation: snapshot.metalDrawPlanDecimation
        )
    }

    static func shouldEmit(
        previousIdentity: StateIdentity?,
        candidate: WaveformPresentedFrameSnapshot,
        now: TimeInterval,
        lastEmittedAt: TimeInterval,
        allowsCadence: Bool = true
    ) -> Bool {
        let identity = stateIdentity(candidate)
        guard let previousIdentity else { return true }
        if previousIdentity != identity { return true }
        guard allowsCadence else { return false }
        guard candidate.isGestureActive else { return false }
        guard now.isFinite, lastEmittedAt.isFinite else { return true }
        return now - lastEmittedAt >= interactionSampleInterval
    }

    static func pointsPerFrame(
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> CGFloat {
        TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        ).pointsPerFrame
    }

    static func visibleOriginX(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        guard contentOffsetX.isFinite,
              contentWidth.isFinite, contentWidth > 0,
              viewportWidth.isFinite, viewportWidth > 0 else {
            return 0
        }
        return min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
    }

    static func visibleFrameSpan(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        totalFrames: Int
    ) -> WaveformPresentedFrameSpan {
        guard contentOffsetX.isFinite,
              contentWidth.isFinite, contentWidth > 0,
              viewportWidth.isFinite, viewportWidth > 0,
              totalFrames > 0 else {
            return .unavailable
        }
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        // Intersect the physical viewport with the timeline's actual screen
        // interval. At frame zero the playhead is centered and the left half
        // of the viewport is intentionally outside the project; at the final
        // frame the same is true on the right. Adding a full viewport width to
        // a clamped origin falsely labeled those out-of-domain halves as
        // visible waveform frames.
        let firstContentX = max(0, -contentOffsetX)
        let lastContentX = min(
            contentWidth,
            viewportWidth - contentOffsetX
        )
        guard lastContentX >= firstContentX else { return .unavailable }
        return WaveformPresentedFrameSpan(
            start: transform.contentFrame(
                atContentX: firstContentX,
                rounding: .down
            ),
            end: transform.contentFrame(
                atContentX: lastContentX,
                rounding: .up
            )
        )
    }

    /// Frames that the transformed retained host actually places inside the
    /// viewport. `effectiveContentTranslationX` is the post-anchor screen
    /// translation, so this inverse includes `.offset(-originX)`, page clip,
    /// stale scale and the final layer transform without re-deriving any of
    /// them from policy inputs.
    static func presentedFrameSpan(
        pageContentWidth: CGFloat,
        pageOriginX: CGFloat,
        pageWidth: CGFloat,
        totalFrames: Int,
        viewportWidth: CGFloat,
        resolvedScaleX: CGFloat,
        effectiveContentTranslationX: CGFloat
    ) -> WaveformPresentedFrameSpan {
        guard pageContentWidth.isFinite, pageContentWidth > 0,
              pageOriginX.isFinite,
              pageWidth.isFinite, pageWidth > 0,
              totalFrames > 0,
              viewportWidth.isFinite, viewportWidth > 0,
              resolvedScaleX.isFinite, resolvedScaleX > 0,
              effectiveContentTranslationX.isFinite else {
            return .unavailable
        }
        let firstLocalX = (0 - effectiveContentTranslationX) / resolvedScaleX
        let lastLocalX =
            (viewportWidth - effectiveContentTranslationX) / resolvedScaleX
        let visibleLocalStart = max(0, min(firstLocalX, lastLocalX))
        let visibleLocalEnd = min(
            pageWidth,
            max(firstLocalX, lastLocalX)
        )
        guard visibleLocalEnd >= visibleLocalStart else {
            return .unavailable
        }
        let transform = TimelineFrameXTransform(
            contentWidth: pageContentWidth,
            totalFrames: totalFrames
        )
        return WaveformPresentedFrameSpan(
            start: transform.contentFrame(
                atContentX: pageOriginX + visibleLocalStart,
                rounding: .down
            ),
            end: transform.contentFrame(
                atContentX: pageOriginX + visibleLocalEnd,
                rounding: .up
            )
        )
    }

    static func rasterFrameSpan(
        contentPage: WaveformContentPagePresentationTrace
    ) -> WaveformPresentedFrameSpan {
        guard contentPage.isValid else { return .unavailable }
        let transform = TimelineFrameXTransform(
            contentWidth: contentPage.contentWidth,
            totalFrames: contentPage.totalFrames
        )
        return WaveformPresentedFrameSpan(
            start: transform.contentFrame(
                atContentX: contentPage.originX,
                rounding: .down
            ),
            end: transform.contentFrame(
                atContentX: contentPage.originX + contentPage.width,
                rounding: .up
            )
        )
    }

    static func pageViewportCoverageRatio(
        pageWidth: CGFloat,
        viewportWidth: CGFloat,
        resolvedScaleX: CGFloat,
        effectiveContentTranslationX: CGFloat,
        liveContentOffsetX: CGFloat,
        liveContentWidth: CGFloat
    ) -> Double {
        guard pageWidth.isFinite, pageWidth > 0,
              viewportWidth.isFinite, viewportWidth > 0,
              resolvedScaleX.isFinite, resolvedScaleX > 0,
              effectiveContentTranslationX.isFinite,
              liveContentOffsetX.isFinite,
              liveContentWidth.isFinite, liveContentWidth > 0 else {
            return 0
        }
        // At frame zero (and at the project end) the fixed-center playhead
        // deliberately leaves part of the physical viewport outside the
        // timeline domain. That area has no waveform pixels to cover. Measure
        // the presented page against only the canonical content interval that
        // should be visible on screen, otherwise a perfectly covered start or
        // end frame is falsely reported as 50% blank.
        let requiredStart = max(0, liveContentOffsetX)
        let requiredEnd = min(
            viewportWidth,
            liveContentOffsetX + liveContentWidth
        )
        let requiredWidth = max(0, requiredEnd - requiredStart)
        guard requiredWidth > 0 else { return 1 }
        let firstScreenX = effectiveContentTranslationX
        let lastScreenX = effectiveContentTranslationX
            + resolvedScaleX * pageWidth
        let screenStart = min(firstScreenX, lastScreenX)
        let screenEnd = max(firstScreenX, lastScreenX)
        let covered = max(
            0,
            min(requiredEnd, screenEnd) - max(requiredStart, screenStart)
        )
        return Double(min(1, covered / requiredWidth))
    }

    static func fields(
        _ snapshot: WaveformPresentedFrameSnapshot
    ) -> [String: AutomationLogValue] {
        func number(_ value: CGFloat) -> AutomationLogValue {
            .double(value.isFinite ? Double(value) : -1)
        }
        func generation(_ value: UInt64) -> AutomationLogValue {
            .int(Int(clamping: value))
        }
        let visible = snapshot.visibleFrameSpan
        let presented = snapshot.presentedFrameSpan
        let raster = snapshot.rasterFrameSpan
        let startDelta = visible.isAvailable && presented.isAvailable
            ? presented.start - visible.start
            : -1
        let endDelta = visible.isAvailable && presented.isAvailable
            ? presented.end - visible.end
            : -1
        return [
            "sample_reason": .string(snapshot.sampleReason),
            "sample_source": .string(snapshot.sampleSource),
            "presentation_phase": .string(snapshot.presentationPhase),
            "pixel_surface": .string(snapshot.pixelSurface.rawValue),
            "surface_reason": .string(snapshot.surfaceReason),
            "gesture_sequence": generation(snapshot.gestureSequence),
            "gesture_active": .bool(snapshot.isGestureActive),
            "pinch_active": .bool(snapshot.isPinchActive),
            "owner_role": .string(snapshot.ownerRole),
            "owner_id": .string(snapshot.ownerID),
            "tracker_owner_role": .string(snapshot.trackerOwnerRole),
            "tracker_owner_id": .string(snapshot.trackerOwnerID),
            "refill_direction": .string(snapshot.refillDirection),
            "route": .string(snapshot.route),
            "project_frame": .int(snapshot.projectFrame),
            "presentation_generation": generation(
                snapshot.presentationGeneration
            ),
            "total_frames": .int(snapshot.totalFrames),
            "viewport_width": number(snapshot.viewportWidth),
            "page_content_width": number(snapshot.pageContentWidth),
            "page_points_per_frame": number(snapshot.pagePointsPerFrame),
            "page_origin_x": number(snapshot.pageOriginX),
            "page_width": number(snapshot.pageWidth),
            "page_raster_generation": generation(
                snapshot.pageRasterGeneration
            ),
            "live_content_width": number(snapshot.liveContentWidth),
            "live_points_per_frame": number(snapshot.livePointsPerFrame),
            "live_origin_x": number(snapshot.liveOriginX),
            "live_content_offset_x": number(snapshot.liveContentOffsetX),
            "live_geometry_generation": generation(
                snapshot.liveGeometryGeneration
            ),
            "resolved_scale_x": number(snapshot.resolvedScaleX),
            "resolved_translation_x": number(
                snapshot.resolvedTranslationX
            ),
            "effective_content_translation_x": number(
                snapshot.effectiveContentTranslationX
            ),
            "anchor_point": .string(
                String(
                    format: "%.4f,%.4f",
                    Double(snapshot.anchorPointX),
                    Double(snapshot.anchorPointY)
                )
            ),
            "anchor_point_x": number(snapshot.anchorPointX),
            "anchor_point_y": number(snapshot.anchorPointY),
            "layer_position_x": number(snapshot.layerPositionX),
            "layer_bounds_origin_x": number(snapshot.layerBoundsOriginX),
            "layer_bounds_width": number(snapshot.layerBoundsWidth),
            "pinch_scale_x": number(snapshot.pinchScaleX),
            "stale_transform_scale_x": number(
                snapshot.staleTransformScaleX
            ),
            "stale_transform_translation_x": number(
                snapshot.staleTransformTranslationX
            ),
            "uses_stale_transform": .bool(snapshot.usesStaleTransform),
            "visible_frame_start": .int(visible.start),
            "visible_frame_end": .int(visible.end),
            "presented_frame_start": .int(presented.start),
            "presented_frame_end": .int(presented.end),
            "raster_frame_start": .int(raster.start),
            "raster_frame_end": .int(raster.end),
            "frame_start_delta": .int(startDelta),
            "frame_end_delta": .int(endDelta),
            "page_viewport_coverage_ratio": .double(
                snapshot.pageViewportCoverageRatio
            ),
            "content_tracker_owner_id": .string(
                snapshot.contentTrackerOwnerID
            ),
            "content_refill_direction": .string(
                snapshot.contentRefillDirection
            ),
            "content_live_refill_direction": .string(
                snapshot.contentLiveRefillDirection
            ),
            "content_page_content_width": number(
                snapshot.contentPageContentWidth
            ),
            "content_page_points_per_frame": number(
                snapshot.contentPagePointsPerFrame
            ),
            "content_page_origin_x": number(snapshot.contentPageOriginX),
            "content_page_width": number(snapshot.contentPageWidth),
            "content_page_raster_generation": generation(
                snapshot.contentPageRasterGeneration
            ),
            "content_live_content_width": number(
                snapshot.contentLiveContentWidth
            ),
            "content_live_points_per_frame": number(
                snapshot.contentLivePointsPerFrame
            ),
            "content_live_origin_x": number(snapshot.contentLiveOriginX),
            "content_live_width": number(snapshot.contentLiveWidth),
            "content_live_raster_generation": generation(
                snapshot.contentLiveRasterGeneration
            ),
            "host_tracker_owner_id": .string(
                snapshot.hostTrackerOwnerID
            ),
            "host_refill_direction": .string(
                snapshot.hostRefillDirection
            ),
            "host_page_origin_x": number(snapshot.hostPageOriginX),
            "host_page_width": number(snapshot.hostPageWidth),
            "host_page_raster_generation": generation(
                snapshot.hostPageRasterGeneration
            ),
            "tracker_comparison_available": .bool(
                snapshot.trackerComparisonAvailable
            ),
            "tracker_direction_matches": .bool(
                snapshot.trackerDirectionMatches
            ),
            "tracker_origin_delta_x": number(snapshot.trackerOriginDeltaX),
            "tracker_width_delta_x": number(snapshot.trackerWidthDeltaX),
            "metal_draw_plan_level_index": .int(
                snapshot.metalDrawPlanLevelIndex
            ),
            "metal_draw_plan_first_peak_index": .int(
                snapshot.metalDrawPlanFirstPeakIndex
            ),
            "metal_draw_plan_peak_count": .int(
                snapshot.metalDrawPlanPeakCount
            ),
            "metal_draw_plan_decimation": .int(
                snapshot.metalDrawPlanDecimation
            ),
            "metal_drawable_width": .int(snapshot.metalDrawableWidth),
            "metal_drawable_height": .int(snapshot.metalDrawableHeight),
            "metal_logical_content_offset_x": number(
                snapshot.metalLogicalContentOffsetX
            ),
            "metal_presentation_correction_x": number(
                snapshot.metalPresentationCorrectionX
            ),
            "metal_visible_at_submission": .bool(
                snapshot.metalVisibleAtSubmission
            )
        ]
    }
}

/// Joins the two refill trackers, the retained host's final affine and the
/// device-acknowledged Metal geometry into one bounded event. Updates on the
/// hot path only copy value types under one lock; dictionaries and formatted
/// strings are created only for rows that pass the state/cadence/cap gates.
nonisolated enum WaveformPresentedFrameDiagnosticPolicy {
    static func shouldAssemble(
        allowsDiagnosticEmission: Bool,
        isInteractionActive: Bool
    ) -> Bool {
        allowsDiagnosticEmission && !isInteractionActive
    }
}

nonisolated final class WaveformPresentedFrameTelemetryLedger: @unchecked
    Sendable {
    static let shared = WaveformPresentedFrameTelemetryLedger()

    private let lock = NSLock()
    private var pixelSurface = WaveformPresentedPixelSurface.none
    private var surfaceReason = "initial"
    private var currentContentPage = WaveformContentPagePresentationTrace()
    private var placedContentPage = WaveformContentPagePresentationTrace()
    private var retainedHost = WaveformRetainedHostPresentationTrace()
    private var metalFrame = WaveformMetalPresentationTrace()
    private var metalPresentationPhase = "unknown"
    private var metalVisibleAtSubmission = false
    private var isGestureActive = false
    private var isPinchActive = false
    private var gestureSequence: UInt64 = 0
    private var lastEmittedIdentity:
        WaveformPresentedFrameTelemetryPolicy.StateIdentity?
    private var lastEmittedAt: TimeInterval = 0
    private var emittedCount = 0
    private var currentGestureEmittedCount = 0
    private var lastSnapshot: WaveformPresentedFrameSnapshot?

    init() {}

    var snapshot: WaveformPresentedFrameSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return lastSnapshot
    }

    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return min(
            emittedCount,
            WaveformPresentedFrameTelemetryPolicy.sessionRecordCap
        )
    }

    func recordPixelSurface(
        _ surface: WaveformPresentedPixelSurface,
        reason: String,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        pixelSurface = surface
        surfaceReason = reason
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: "pixel_surface_changed",
            source: "surface_owner",
            phase: "owner_state",
            allowsCadence: false
        )
        lock.unlock()
        emit(pending)
    }

    func recordContentPage(
        _ page: WaveformContentPagePresentationTrace,
        presentationHeld: Bool,
        pinchActive: Bool,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        currentContentPage = page
        if !placedContentPage.isValid || !presentationHeld {
            placedContentPage = page
        }
        updateGestureStateLocked(
            active: presentationHeld,
            pinchActive: pinchActive
        )
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: "content_page_state_changed",
            source: page.ownerRole,
            phase: "retained_content_resolved",
            allowsCadence: false
        )
        lock.unlock()
        emit(pending)
    }

    func recordRetainedHostPresentation(
        _ trace: WaveformRetainedHostPresentationTrace,
        presentationHeld: Bool,
        pinchActive: Bool,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        retainedHost = trace
        updateGestureStateLocked(
            active: presentationHeld,
            pinchActive: pinchActive
        )
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: "retained_host_presented",
            source: trace.ownerRole,
            phase: "calayer_transform_applied",
            allowsCadence: pixelSurface != .metalScene
        )
        lock.unlock()
        emit(pending)
    }

    func recordMetalPresented(
        _ trace: WaveformMetalPresentationTrace,
        presentationPhase: String,
        visibleAtSubmission: Bool,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        metalFrame = trace
        metalPresentationPhase = presentationPhase
        metalVisibleAtSubmission = visibleAtSubmission
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: "metal_frame_presented",
            source: trace.ownerRole,
            phase: presentationPhase,
            allowsCadence: pixelSurface == .metalScene
        )
        lock.unlock()
        emit(pending)
    }

    func recordGestureState(
        active: Bool,
        pinchActive: Bool,
        allowsDiagnosticEmission: Bool = true,
        now: TimeInterval = CACurrentMediaTime()
    ) {
        let shouldAssembleDiagnostic =
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: allowsDiagnosticEmission,
                isInteractionActive:
                    BackgroundAnalysisInteractionGate.shared
                        .isInteractionActive
            )
        lock.lock()
        let wasActive = isGestureActive
        updateGestureStateLocked(active: active, pinchActive: pinchActive)
        guard shouldAssembleDiagnostic else {
            lock.unlock()
            return
        }
        let trigger: String
        if active && !wasActive {
            trigger = "gesture_begin"
        } else if !active && wasActive {
            trigger = "gesture_end"
        } else {
            trigger = "gesture_cadence"
        }
        let pending = preparedEmissionLocked(
            now: now,
            trigger: trigger,
            source: pinchActive ? "pinch_coordinator" : "interaction_gate",
            phase: "gesture_state",
            allowsCadence: false
        )
        lock.unlock()
        emit(pending)
    }

    private func updateGestureStateLocked(
        active: Bool,
        pinchActive: Bool
    ) {
        if active && !isGestureActive {
            gestureSequence &+= 1
            currentGestureEmittedCount = 0
            lastEmittedIdentity = nil
            lastEmittedAt = 0
        }
        isGestureActive = active
        isPinchActive = pinchActive
    }

    private func preparedEmissionLocked(
        now: TimeInterval,
        trigger: String,
        source: String,
        phase: String,
        allowsCadence: Bool
    ) -> WaveformPresentedFrameSnapshot? {
        // The cap bounds hot-path work as well as file size. Once exhausted,
        // skip the geometry join and identity construction entirely; otherwise
        // a long editing session would keep paying for a log that can no longer
        // emit.
        guard emittedCount
                < WaveformPresentedFrameTelemetryPolicy.sessionRecordCap else {
            return nil
        }
        if isGestureActive,
           currentGestureEmittedCount
                >= WaveformPresentedFrameTelemetryPolicy.gestureRecordCap {
            return nil
        }
        guard var candidate = composedSnapshotLocked(
            source: source,
            phase: phase
        ) else {
            return nil
        }
        let identity = WaveformPresentedFrameTelemetryPolicy.stateIdentity(
            candidate
        )
        guard WaveformPresentedFrameTelemetryPolicy.shouldEmit(
            previousIdentity: lastEmittedIdentity,
            candidate: candidate,
            now: now,
            lastEmittedAt: lastEmittedAt,
            allowsCadence: allowsCadence
        ) else {
            return nil
        }
        candidate.sampleReason = lastEmittedIdentity == identity
            ? "cadence"
            : trigger
        lastEmittedIdentity = identity
        lastEmittedAt = now
        lastSnapshot = candidate
        emittedCount += 1
        if isGestureActive {
            currentGestureEmittedCount += 1
        }
        return candidate
    }

    private func composedSnapshotLocked(
        source: String,
        phase: String
    ) -> WaveformPresentedFrameSnapshot? {
        var result = WaveformPresentedFrameSnapshot()
        result.sampleSource = source
        result.presentationPhase = phase
        result.pixelSurface = pixelSurface
        result.surfaceReason = surfaceReason
        result.gestureSequence = gestureSequence
        result.isGestureActive = isGestureActive
        result.isPinchActive = isPinchActive

        switch pixelSurface {
        case .metalScene:
            guard metalFrame.isValid else { return nil }
            let presentedOriginX = WaveformPresentedFrameTelemetryPolicy.visibleOriginX(
                contentOffsetX: metalFrame.contentOffsetX,
                contentWidth: metalFrame.contentWidth,
                viewportWidth: metalFrame.viewportWidth
            )
            let logicalOriginX = WaveformPresentedFrameTelemetryPolicy.visibleOriginX(
                contentOffsetX: metalFrame.logicalContentOffsetX,
                contentWidth: metalFrame.contentWidth,
                viewportWidth: metalFrame.viewportWidth
            )
            result.ownerRole = metalFrame.ownerRole
            result.ownerID = metalFrame.ownerID
            result.trackerOwnerRole = "metal_shader_uniforms"
            result.trackerOwnerID = metalFrame.ownerID
            result.refillDirection = "not_applicable"
            result.route = "metal_shader_uniforms"
            result.projectFrame = metalFrame.projectFrame
            result.presentationGeneration =
                metalFrame.presentationGeneration
            result.totalFrames = metalFrame.totalFrames
            result.viewportWidth = metalFrame.viewportWidth
            result.pageContentWidth = metalFrame.contentWidth
            result.pagePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: metalFrame.contentWidth,
                    totalFrames: metalFrame.totalFrames
                )
            result.pageOriginX = presentedOriginX
            result.pageWidth = metalFrame.viewportWidth
            result.pageRasterGeneration =
                metalFrame.presentationGeneration
            result.liveContentWidth = metalFrame.contentWidth
            result.livePointsPerFrame = result.pagePointsPerFrame
            result.liveOriginX = logicalOriginX
            result.liveContentOffsetX = metalFrame.logicalContentOffsetX
            result.liveGeometryGeneration =
                metalFrame.presentationGeneration
            result.resolvedScaleX = 1
            result.resolvedTranslationX = 0
            result.effectiveContentTranslationX = 0
            result.anchorPointX = metalFrame.anchorPointX
            result.anchorPointY = metalFrame.anchorPointY
            result.visibleFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.visibleFrameSpan(
                    contentOffsetX: metalFrame.logicalContentOffsetX,
                    contentWidth: metalFrame.contentWidth,
                    viewportWidth: metalFrame.viewportWidth,
                    totalFrames: metalFrame.totalFrames
                )
            result.presentedFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.visibleFrameSpan(
                    contentOffsetX: metalFrame.contentOffsetX,
                    contentWidth: metalFrame.contentWidth,
                    viewportWidth: metalFrame.viewportWidth,
                    totalFrames: metalFrame.totalFrames
                )
            result.pageViewportCoverageRatio = 1
            result.metalDrawPlanLevelIndex =
                metalFrame.drawPlanLevelIndex
            result.metalDrawPlanFirstPeakIndex =
                metalFrame.drawPlanFirstPeakIndex
            result.metalDrawPlanPeakCount = metalFrame.drawPlanPeakCount
            result.metalDrawPlanDecimation = metalFrame.drawPlanDecimation
            result.metalDrawableWidth = metalFrame.drawableWidth
            result.metalDrawableHeight = metalFrame.drawableHeight
            result.metalLogicalContentOffsetX =
                metalFrame.logicalContentOffsetX
            result.metalPresentationCorrectionX =
                metalFrame.logicalContentOffsetX.isFinite
                    ? metalFrame.contentOffsetX
                        - metalFrame.logicalContentOffsetX
                    : 0
            result.metalVisibleAtSubmission = metalVisibleAtSubmission
            result.presentationPhase = metalPresentationPhase
        case .retainedSwiftUIPage, .legacyCanvas, .none:
            guard retainedHost.isValid else { return nil }
            result.ownerRole = retainedHost.ownerRole
            result.ownerID = retainedHost.ownerID
            result.trackerOwnerRole = retainedHost.trackerOwnerRole
            result.trackerOwnerID = retainedHost.trackerOwnerID
            result.refillDirection = retainedHost.refillDirection
            result.route = retainedHost.route
            result.projectFrame = retainedHost.projectFrame
            result.presentationGeneration =
                retainedHost.presentationGeneration
            result.totalFrames = retainedHost.totalFrames
            result.viewportWidth = retainedHost.viewportWidth
            result.pageContentWidth = retainedHost.pageContentWidth
            result.pagePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: retainedHost.pageContentWidth,
                    totalFrames: retainedHost.totalFrames
                )
            result.pageOriginX = retainedHost.pageOriginX
            result.pageWidth = retainedHost.pageWidth
            result.pageRasterGeneration =
                retainedHost.pageRasterGeneration
            result.liveContentWidth = retainedHost.liveContentWidth
            result.livePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: retainedHost.liveContentWidth,
                    totalFrames: retainedHost.totalFrames
                )
            result.liveOriginX =
                WaveformPresentedFrameTelemetryPolicy.visibleOriginX(
                    contentOffsetX: retainedHost.liveContentOffsetX,
                    contentWidth: retainedHost.liveContentWidth,
                    viewportWidth: retainedHost.viewportWidth
                )
            result.liveContentOffsetX = retainedHost.liveContentOffsetX
            result.liveGeometryGeneration =
                retainedHost.liveGeometryGeneration
            result.resolvedScaleX = retainedHost.resolvedScaleX
            result.resolvedTranslationX =
                retainedHost.resolvedTranslationX
            result.effectiveContentTranslationX =
                retainedHost.effectiveContentTranslationX
            result.anchorPointX = retainedHost.anchorPointX
            result.anchorPointY = retainedHost.anchorPointY
            result.layerPositionX = retainedHost.layerPositionX
            result.layerBoundsOriginX = retainedHost.layerBoundsOriginX
            result.layerBoundsWidth = retainedHost.layerBoundsWidth
            result.pinchScaleX = retainedHost.pinchScaleX
            result.staleTransformScaleX =
                retainedHost.staleTransformScaleX
            result.staleTransformTranslationX =
                retainedHost.staleTransformTranslationX
            result.usesStaleTransform = retainedHost.usesStaleTransform
            result.visibleFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.visibleFrameSpan(
                    contentOffsetX: retainedHost.liveContentOffsetX,
                    contentWidth: retainedHost.liveContentWidth,
                    viewportWidth: retainedHost.viewportWidth,
                    totalFrames: retainedHost.totalFrames
                )
            result.presentedFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.presentedFrameSpan(
                    pageContentWidth: retainedHost.pageContentWidth,
                    pageOriginX: retainedHost.pageOriginX,
                    pageWidth: retainedHost.pageWidth,
                    totalFrames: retainedHost.totalFrames,
                    viewportWidth: retainedHost.viewportWidth,
                    resolvedScaleX: retainedHost.resolvedScaleX,
                    effectiveContentTranslationX:
                        retainedHost.effectiveContentTranslationX
                )
            result.pageViewportCoverageRatio =
                WaveformPresentedFrameTelemetryPolicy
                    .pageViewportCoverageRatio(
                        pageWidth: retainedHost.pageWidth,
                        viewportWidth: retainedHost.viewportWidth,
                        resolvedScaleX: retainedHost.resolvedScaleX,
                        effectiveContentTranslationX:
                            retainedHost.effectiveContentTranslationX,
                        liveContentOffsetX:
                            retainedHost.liveContentOffsetX,
                        liveContentWidth:
                            retainedHost.liveContentWidth
                    )
        }

        let placed = placedContentPage
        let current = currentContentPage
        if placed.isValid {
            result.contentTrackerOwnerID = placed.ownerID
            result.contentRefillDirection = placed.refillDirection
            result.contentPageContentWidth = placed.contentWidth
            result.contentPagePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: placed.contentWidth,
                    totalFrames: placed.totalFrames
                )
            result.contentPageOriginX = placed.originX
            result.contentPageWidth = placed.width
            result.contentPageRasterGeneration = placed.rasterGeneration
            result.rasterFrameSpan =
                WaveformPresentedFrameTelemetryPolicy.rasterFrameSpan(
                    contentPage: placed
                )
        }
        if current.isValid {
            if !placed.isValid {
                result.contentTrackerOwnerID = current.ownerID
                result.contentRefillDirection = current.refillDirection
            }
            result.contentLiveRefillDirection = current.refillDirection
            result.contentLiveContentWidth = current.contentWidth
            result.contentLivePointsPerFrame =
                WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                    contentWidth: current.contentWidth,
                    totalFrames: current.totalFrames
                )
            result.contentLiveOriginX = current.originX
            result.contentLiveWidth = current.width
            result.contentLiveRasterGeneration = current.rasterGeneration
        }
        if retainedHost.isValid {
            result.hostTrackerOwnerID = retainedHost.trackerOwnerID
            result.hostRefillDirection = retainedHost.refillDirection
            result.hostPageOriginX = retainedHost.pageOriginX
            result.hostPageWidth = retainedHost.pageWidth
            result.hostPageRasterGeneration =
                retainedHost.pageRasterGeneration
        }
        // Compare the two owners that actually place the pixels on screen.
        // `current` may already describe the next asynchronously prepared
        // window while present-until-replaced deliberately keeps `placed`
        // visible. Comparing that plan to the old host reports a large false
        // drift even though the displayed page and host are identical.
        result.trackerComparisonAvailable = placed.isValid
            && retainedHost.isValid
        if result.trackerComparisonAvailable {
            result.trackerDirectionMatches = placed.refillDirection
                == retainedHost.refillDirection
            result.trackerOriginDeltaX = placed.originX
                - retainedHost.pageOriginX
            result.trackerWidthDeltaX = placed.width
                - retainedHost.pageWidth
        }
        if !result.rasterFrameSpan.isAvailable,
           result.pixelSurface == .metalScene {
            result.rasterFrameSpan = result.visibleFrameSpan
        }
        return result
    }

    private func emit(_ snapshot: WaveformPresentedFrameSnapshot?) {
        guard let snapshot else { return }
        AutomationLogger.shared.log(
            WaveformPresentedFrameTelemetryPolicy.eventName,
            fields: WaveformPresentedFrameTelemetryPolicy.fields(snapshot)
        )
    }
}
