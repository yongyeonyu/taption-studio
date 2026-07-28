import CoreGraphics
import Foundation

/// Single owner for the performance-critical retained timeline presentation
/// decisions.
///
/// IMPORTANT!! Ruler, waveform and clip artwork are bounded GPU-resident base
/// surfaces. Subtitle blocks are retained vector CALayer nodes whose position
/// and bounds width are recomputed from the same project frame per input;
/// subtitle text and arrows remain fixed-size child layers and must never
/// inherit a page-scale transform. Selection, edit chrome, caret and hit
/// testing stay lightweight dynamic overlays. Performance policy must never
/// defer a visible surface until release or let it consume a project frame
/// different from the video preview.
nonisolated enum TimelineLiveSurfacePresentationPolicy {
    enum TransformRoute: Equatable {
        case settledUIView
        case liveCALayer
    }

    static let maximumViewportPages: CGFloat = 3
    static let maximumTextureWidth: CGFloat = 8_192
    /// Every distinct input frame is handed to the decoder's latest-only
    /// scrub queue. The decoder queue, not the input callback, coalesces work.
    static let videoPreviewInputDispatchInterval: TimeInterval = 0
    static let videoPreviewInputFrameDelta = 1

    /// The retained host is viewport-clipped and materializes only bounded
    /// resident pages. It never allocates a full-timeline texture.
    static func usesGPUResidentBaseSurface(
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        surfaceRole: String
    ) -> Bool {
        switch surfaceRole {
        case "waveform_panel", "subtitle_frame_track":
            break
        default:
            return false
        }
        guard contentWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth > 0,
              viewportWidth > 0 else {
            return false
        }

        // These limits remain explicit diagnostic/documentation contracts.
        // The actual host is clipped to a bounded resident window, so long
        // projects use the same fast path without creating one giant texture.
        _ = maximumTextureWidth
        _ = maximumViewportPages
        return true
    }

    static func usesRetainedHost(
        renderSpineEnabled: Bool,
        retainedContentPresentationProven: Bool
    ) -> Bool {
        renderSpineEnabled && retainedContentPresentationProven
    }

    /// UIKit owns settled geometry for exact hit testing. Once a gesture is
    /// captured, live input mutates only the existing backing CALayer.
    static func transformRoute(
        isLiveTranslationActive: Bool
    ) -> TransformRoute {
        isLiveTranslationActive ? .liveCALayer : .settledUIView
    }

    /// Ordinary physical trackpad pan arms the interaction gate but does not
    /// enter the dedicated playhead-handle recognizer's movement state.
    static func isLive(
        declaredLive: Bool,
        physicalInteractionGateActive: Bool
    ) -> Bool {
        declaredLive || physicalInteractionGateActive
    }

    /// A CALayer transform owns ordinary per-input movement. Re-materialize
    /// only for initial content, document/text changes, selection/edit-overlay
    /// boundary changes, or the exact release settlement.
    static func shouldRefreshMaterializedContent(
        isLiveTranslationActive: Bool,
        currentIdentity: TimelineLiveSurfaceMaterializationIdentity,
        materializedIdentity: TimelineLiveSurfaceMaterializationIdentity?
    ) -> Bool {
        !isLiveTranslationActive || currentIdentity != materializedIdentity
    }
}

/// Pure geometry for the 240 Hz pinch preview. The retained page is already
/// translated so its base project frame sits at the fixed center playhead.
/// Scaling that page around the same screen X preserves the exact frame while
/// changing only one CALayer affine per surface.
nonisolated enum TimelinePinchLayerTransformPolicy {
    static let frameBudgetMilliseconds = 1_000.0 / 240.0

    static func clampedScaleX(_ scaleX: CGFloat) -> CGFloat {
        guard scaleX.isFinite else { return 1 }
        return max(
            1.0 / 4_800.0,
            min(4_800, scaleX)
        )
    }

    /// Translation component for a view whose layer anchor remains at its
    /// default horizontal center. The result maps every base screen point `x`
    /// to `fixedCenterX + scaleX * (x - fixedCenterX)`.
    static func layerTranslationX(
        baseTranslationX: CGFloat,
        residentWidth: CGFloat,
        viewportWidth: CGFloat,
        scaleX: CGFloat
    ) -> CGFloat {
        let resolvedScale = clampedScaleX(scaleX)
        let resolvedResidentWidth = max(1, residentWidth.isFinite ? residentWidth : 1)
        let fixedCenterX = max(1, viewportWidth.isFinite ? viewportWidth : 1) / 2
        return resolvedScale * baseTranslationX
            + (1 - resolvedScale) * (fixedCenterX - resolvedResidentWidth / 2)
    }

    static func projectedScreenX(
        baseScreenX: CGFloat,
        viewportWidth: CGFloat,
        scaleX: CGFloat
    ) -> CGFloat {
        let fixedCenterX = max(1, viewportWidth.isFinite ? viewportWidth : 1) / 2
        return fixedCenterX
            + clampedScaleX(scaleX) * (baseScreenX - fixedCenterX)
    }

    static func inverseOverlayScaleX(parentScaleX: CGFloat) -> CGFloat {
        1 / max(0.000_1, clampedScaleX(parentScaleX))
    }
}

nonisolated enum TimelinePinchGlobalViewportProjectionPolicy {
    struct UnitRange: Equatable, Sendable {
        let start: Double
        let end: Double
    }

    static func projectedRange(
        baseStart: Double,
        baseEnd: Double,
        anchor: Double,
        scaleX: CGFloat
    ) -> UnitRange {
        let start = min(1, max(0, baseStart.isFinite ? baseStart : 0))
        let end = min(1, max(start, baseEnd.isFinite ? baseEnd : 1))
        let resolvedAnchor = min(1, max(0, anchor.isFinite ? anchor : 0))
        let resolvedScale = Double(
            TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        )
        let projectedStart = max(
            0,
            min(1, resolvedAnchor - (resolvedAnchor - start) / resolvedScale)
        )
        let projectedEnd = max(
            projectedStart,
            min(1, resolvedAnchor + (end - resolvedAnchor) / resolvedScale)
        )
        return UnitRange(start: projectedStart, end: projectedEnd)
    }
}

nonisolated enum TimelinePinchCommitMaterializationPolicy {
    static func expectedContentWidth(
        baseContentWidth: CGFloat,
        scaleX: CGFloat
    ) -> CGFloat {
        max(1, baseContentWidth) * TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
    }

    static func matchesCommittedWidth(
        expectedContentWidth: CGFloat,
        candidateContentWidth: CGFloat,
        displayScale: CGFloat
    ) -> Bool {
        guard expectedContentWidth.isFinite,
              candidateContentWidth.isFinite,
              expectedContentWidth > 0,
              candidateContentWidth > 0 else {
            return false
        }
        let resolvedDisplayScale = max(1, displayScale.isFinite ? displayScale : 1)
        return abs(expectedContentWidth - candidateContentWidth)
            <= max(1 / resolvedDisplayScale, expectedContentWidth * 0.000_001)
    }
}

/// Stable identity for the content prepared inside a retained timeline host.
/// The project-frame translation itself is deliberately not a model commit;
/// it is applied directly from `TimelineFrameInput` on every input callback.
nonisolated struct TimelineLiveSurfaceMaterializationIdentity: Hashable {
    let materializationFrame: Int
    let committedFrame: Int
    /// IMPORTANT!! A retained controller may attach while a zoom commit is
    /// still materializing. Carry the canonical frame extent with that page;
    /// defaulting a new host to one frame clamps every live surface to frame 1
    /// and makes the waveform/ruler appear to vanish after release.
    let totalFrames: Int
    let ownerIdentity: AnyHashable?
    let contentInvalidationID: AnyHashable?
    let activeSubtitleText: String
    let documentVersion: UInt64
}
