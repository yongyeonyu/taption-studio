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

    static let clipLaneRole = "waveform_clip_overlay"

    /// Contract 3 lane (A-2). Honest naming: AVPlayer does not expose the frame
    /// its layer is currently displaying, so this lane carries the frame that
    /// was last *requested* of the player's seek queue, not a displayed frame.
    /// Never rename it to something that claims otherwise.
    static let videoPreviewLaneRole = "video_preview"

    /// Every timeline page that must translate with the shared project frame.
    ///
    /// IMPORTANT!! Membership here is the whole difference between a lane that
    /// moves inside the render-clock tick and a lane that waits for a SwiftUI
    /// view update. A role that is absent falls back to
    /// `.offset(x: driver.contentOffsetX)`, which publishes an
    /// `ObservableObject` and therefore lands in a *later* view-update pass, and
    /// it is never registered with `TimelinePinchSurfaceCoordinator`, so pinch
    /// can neither hide its raster nor include it in the atomic commit barrier.
    ///
    /// `waveform_clip_overlay` was split out of `waveform_panel` into its own
    /// retained page after this list was written and was never added, so the
    /// clip lane silently left the retained path: build 656 field pinch records
    /// all report `retained_surface_roles = subtitle_frame_track,waveform_panel`
    /// with `retained_surface_count = 2`. That is the measured cause of the clip
    /// boxes standing still under a drag while the ruler/waveform/subtitle lanes
    /// moved, and of the duplicated clip highlight after a zoom (the stale
    /// SwiftUI clip page stayed visible on top of `clip_segment_vector_geometry`
    /// instead of being hidden for the gesture).
    static let gpuResidentBaseSurfaceRoles: Set<String> = [
        "waveform_panel",
        clipLaneRole,
        "subtitle_frame_track"
    ]

    /// Launch-frozen A/B for the clip lane rejoining the retained path.
    ///
    /// Moving the clip page into a `UIHostingController` also moves its trim
    /// handles, cut-delete controls and drag recognizers into that hosted view.
    /// The subtitle page has shipped that exact nesting for a long time, but
    /// clip-lane gesture behavior is a physical-device fact, not a simulator
    /// one. `AISS_NLE_CLIP_RETAINED_LANE=0` restores the previous SwiftUI
    /// offset path without a rebuild, so a device regression has an immediate
    /// answer instead of blocking on one.
    static let clipLaneUsesRetainedPath: Bool = {
        guard let rawValue = getenv("AISS_NLE_CLIP_RETAINED_LANE") else {
            return true
        }
        switch String(cString: rawValue)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() {
        case "0", "false", "no", "off":
            return false
        default:
            return true
        }
    }()

    static func isRetainedLaneRole(_ surfaceRole: String) -> Bool {
        guard gpuResidentBaseSurfaceRoles.contains(surfaceRole) else {
            return false
        }
        guard surfaceRole == clipLaneRole else { return true }
        return clipLaneUsesRetainedPath
    }

    /// The retained host is viewport-clipped and materializes only bounded
    /// resident pages. It never allocates a full-timeline texture.
    static func usesGPUResidentBaseSurface(
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        surfaceRole: String
    ) -> Bool {
        guard isRetainedLaneRole(surfaceRole) else {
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

/// One retained lane's last presented project frame and translation.
nonisolated struct TimelineRetainedLaneFrameSample: Equatable, Sendable {
    let role: String
    let projectFrame: Int
    let contentOffsetX: CGFloat
    /// Which `TimelineRenderClock` produced this lane's frame. Every
    /// `TimelineViewportCanvas` owns its own clock, so lanes on different
    /// canvases are driven by different instances and a divergence has to say
    /// which instance stalled. Build 660's records could show `waveform_panel`
    /// and `waveform_clip_overlay` frozen together while `subtitle_frame_track`
    /// advanced, but not that the first two shared one clock and the third
    /// another — which is exactly the shape of the defect. `0` means the lane
    /// has no render clock at all (the event-driven video-preview lane).
    ///
    /// REPORTING ONLY. It must never enter `isSynchronized`: the contract is
    /// one project frame across lanes regardless of how many clocks exist.
    let clockInstanceID: UInt64
    /// The video preview has no horizontal timeline translation at all — it
    /// only has a frame. Comparing its (absent) `contentOffsetX` against the
    /// timeline lanes would report a permanent false mismatch, so it opts out
    /// of the translation half of the contract and stays in the frame half,
    /// which is the half contract 3 is about.
    let participatesInTranslationComparison: Bool
    /// Whether THIS lane's own sample was taken while its clock claimed
    /// playback.
    ///
    /// IMPORTANT!! The ledger used to keep one shared flag written by whichever
    /// lane recorded last, so a start/stop edge where one canvas clock is still
    /// free-running and another has already stopped was labelled by that last
    /// writer alone. Build 663 field record (23:25:12.426Z):
    /// `subtitle_frame_track=50923` (clock 1, still extrapolating past the stop,
    /// `idle_state=stale_playback_anchor` 808 ms later) against
    /// `waveform_panel=50892` (clock 2, already stopped) was reported as
    /// `paused_exact`. Per-lane state makes that edge visible AND keeps the
    /// exact arm: playback tolerance now requires every compared lane to have
    /// been sampled while playing.
    let isPlaying: Bool

    init(
        role: String,
        projectFrame: Int,
        contentOffsetX: CGFloat,
        clockInstanceID: UInt64 = 0,
        participatesInTranslationComparison: Bool = true,
        isPlaying: Bool = false
    ) {
        self.role = role
        self.projectFrame = projectFrame
        self.contentOffsetX = contentOffsetX.isFinite ? contentOffsetX : 0
        self.clockInstanceID = clockInstanceID
        self.participatesInTranslationComparison =
            participatesInTranslationComparison
        self.isPlaying = isPlaying
    }
}

/// Drag/pan counterpart of the pinch coordinator's `surface_frame_match`.
///
/// IMPORTANT!! `timeline_pinch_gpu_transform_budget` proves every lane consumed
/// one project frame, but it only exists for pinch. Ordinary drag and pan had
/// no per-lane check at all, which is why the clip lane could sit on the
/// SwiftUI offset path — outside the render-clock tick and outside the pinch
/// coordinator — through an entire release without a single failing record.
/// This comparison closes that hole: it is evaluated after a tick has completed
/// so a lane that has not yet been updated in the current tick cannot register
/// as a false mismatch.
nonisolated enum TimelineRetainedLaneFrameSyncPolicy {
    /// Sub-half-point differences map to the same device pixel at 2x.
    static let contentOffsetTolerance: CGFloat = 0.5
    /// The contract is exact: every lane shows the same project frame.
    static let allowedFrameSpan = 0
    /// Playback tolerance, and the only reason it is not 0.
    ///
    /// IMPORTANT!! Each `TimelineViewportCanvas` owns its own render clock and
    /// during playback those clocks free-run on separate `CADisplayLink`
    /// callbacks, so two lanes can legitimately quantize adjacent sample times
    /// to adjacent frames. One frame is that quantization, nothing else — a
    /// frozen or release-only lane diverges without bound and still fails.
    /// Playback results are counted and reported separately so they can never
    /// dilute the exact paused drag signal.
    static let allowedPlaybackFrameSpan = 1

    static func allowedFrameSpan(isPlaying: Bool) -> Int {
        isPlaying ? allowedPlaybackFrameSpan : allowedFrameSpan
    }

    /// Reporting threshold for "this lane's last record is old". It NEVER
    /// removes a lane from the comparison: a lane whose retained layer has not
    /// been re-driven is still showing that frame on screen, which is precisely
    /// the frozen-lane defect 657/660/663 hunt. It only names the lanes whose
    /// age explains a span, so a device read no longer has to infer it.
    static let staleLaneReportingWindow: TimeInterval = 0.25

    /// Playback tolerance requires EVERY compared lane to have been sampled
    /// while playing.
    ///
    /// IMPORTANT!! This is strictly stricter than the previous "last recorder
    /// wins" flag: a start/stop edge where one clock still claims playback and
    /// another has stopped now stays on the exact arm instead of borrowing the
    /// tolerant one. It can never widen a span.
    static func usesPlaybackTolerance(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> Bool {
        !samples.isEmpty && samples.allSatisfy(\.isPlaying)
    }

    /// True when the compared lanes disagree about playback itself, which is a
    /// defect in its own right and the direct explanation for a 663-shaped span.
    static func hasMixedPlaybackState(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> Bool {
        samples.contains(where: \.isPlaying)
            && !samples.allSatisfy(\.isPlaying)
    }

    /// `subtitle_frame_track=1;waveform_panel=0` — which lanes were sampled
    /// while their clock claimed playback.
    static func playbackStateFieldValue(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> String {
        samples
            .sorted { $0.role < $1.role }
            .map { "\($0.role)=\($0.isPlaying ? 1 : 0)" }
            .joined(separator: ";")
    }

    /// Roles whose last record is older than `staleLaneReportingWindow`.
    /// Reported, never excused.
    static func staleLaneRoles(
        ageMillisecondsByRole: [String: Double],
        windowMilliseconds: Double = staleLaneReportingWindow * 1_000
    ) -> [String] {
        ageMillisecondsByRole
            .filter { $0.value > windowMilliseconds }
            .keys
            .sorted()
    }

    static func frameSpan(_ samples: [TimelineRetainedLaneFrameSample]) -> Int {
        let frames = samples.map(\.projectFrame).filter { $0 >= 0 }
        guard let minimum = frames.min(), let maximum = frames.max() else {
            return 0
        }
        return maximum - minimum
    }

    static func contentOffsetSpan(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> CGFloat {
        let offsets = samples
            .filter(\.participatesInTranslationComparison)
            .map(\.contentOffsetX)
            .filter(\.isFinite)
        guard let minimum = offsets.min(), let maximum = offsets.max() else {
            return 0
        }
        return maximum - minimum
    }

    /// A single lane is trivially synchronized; two or more must agree exactly
    /// on the frame and within one device pixel on the translation.
    static func isSynchronized(
        _ samples: [TimelineRetainedLaneFrameSample],
        isPlaying: Bool = false
    ) -> Bool {
        guard samples.count > 1 else { return true }
        return frameSpan(samples) <= allowedFrameSpan(isPlaying: isPlaying)
            && contentOffsetSpan(samples) <= contentOffsetTolerance
    }

    /// `subtitle_frame_track=13440;waveform_clip_overlay=13440` — sorted so a
    /// log diff is stable across dictionary iteration order.
    static func laneFieldValue(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> String {
        samples
            .sorted { $0.role < $1.role }
            .map { "\($0.role)=\($0.projectFrame)" }
            .joined(separator: ";")
    }

    /// `subtitle_frame_track,video_preview,waveform_panel` — the lane identity
    /// on its own, so a field log can be filtered by role without parsing the
    /// frame pairs.
    static func roleFieldValue(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> String {
        samples
            .map(\.role)
            .sorted()
            .joined(separator: ",")
    }

    /// `subtitle_frame_track=1;waveform_clip_overlay=2;waveform_panel=2` — the
    /// render-clock instance behind each lane's frame. Reporting only; it never
    /// participates in `isSynchronized`, which stays exactly as strict as
    /// before.
    static func clockFieldValue(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> String {
        samples
            .sorted { $0.role < $1.role }
            .map { "\($0.role)=\($0.clockInstanceID)" }
            .joined(separator: ";")
    }
}

/// Which time a paused render-clock anchor must present.
///
/// IMPORTANT!! The live position bus carries a `(time, frame)` pair, and those
/// two are NOT always the same position: `TimelinePlayerSync
/// .synchronizedTimelineState` deliberately keeps the dragged *timeline* frame
/// while clamping the *media* time to the last decodable frame, because the
/// editable timeline may extend past the media (a subtitle, gap or clip tail).
/// A retained lane that re-derives its frame from that clamped time therefore
/// lands `timelineTotalFrames - mediaTotalFrames` frames behind the input frame
/// for every drag position in that tail, while the video-preview lane records
/// the frame actually handed to the seek queue.
///
/// Build 662 device evidence (`interaction-project-drag`,
/// `beta_device_test_interaction_project_drag_performance_started`:
/// `media_total_frames=101555`, `timeline_total_frames=101557`): dragging to the
/// timeline end published `(time(101555), frame 101557)`, and the same tick
/// recorded `subtitle_frame_track=101555;video_preview=101557;
/// waveform_clip_overlay=101555;waveform_panel=101555` — `lane_frame_span=2`.
/// The offset is not a coalescing lead and not a record-time skew (all four lane
/// ages were within 0.22 ms of each other); it is this frame/time domain split.
///
/// Quantizing the anchor to the caller's exact frame makes the presented frame
/// AND the fixed-center translation come from one position again. Playback is
/// excluded on purpose: while playing, the anchor is the base of a wall-clock /
/// timebase extrapolation, so snapping it to a frame boundary would inject up to
/// half a frame of jitter into every extrapolated tick. Fail-closed: a caller
/// that has no exact frame keeps the existing time-derived behavior.
nonisolated enum TimelineRetainedLaneFrameAnchorPolicy {
    static func anchorTime(
        fallbackTime: TimeInterval,
        fallbackFrame: Int?,
        fps: Double,
        isPlaying: Bool
    ) -> TimeInterval {
        guard !isPlaying,
              let fallbackFrame,
              fallbackFrame >= 0,
              fallbackTime.isFinite else {
            return fallbackTime
        }
        let frameTime = FrameClockSync.time(for: fallbackFrame, fps: fps)
        guard frameTime.isFinite else { return fallbackTime }
        return frameTime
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
