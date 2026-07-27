import CoreGraphics
import Foundation

/// Single owner for the performance-critical retained timeline presentation
/// decisions.
///
/// IMPORTANT!! The ruler, waveform, clip artwork, subtitle blocks and subtitle
/// text are prepared as bounded GPU-resident base surfaces. During every drag
/// input frame, their host moves only by the shared horizontal CALayer
/// transform. Selection, edit chrome, caret and hit testing remain lightweight
/// dynamic overlays. Performance policy must never defer a visible surface
/// until release or let it consume a project frame different from the video
/// preview.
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

/// Stable identity for the content prepared inside a retained timeline host.
/// The project-frame translation itself is deliberately not a model commit;
/// it is applied directly from `TimelineFrameInput` on every input callback.
nonisolated struct TimelineLiveSurfaceMaterializationIdentity: Hashable {
    let materializationFrame: Int
    let committedFrame: Int
    let ownerIdentity: AnyHashable?
    let contentInvalidationID: AnyHashable?
    let activeSubtitleText: String
    let documentVersion: UInt64
}
