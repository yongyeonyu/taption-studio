import CoreGraphics
import Foundation
import QuartzCore

/// One outer Core Animation transaction for a model-rate timeline position
/// publish.
///
/// Normal mode mounts the waveform/clip lane and subtitle lane in separate
/// `TimelineViewportCanvas` instances. Each canvas owns an independent render
/// clock and each retained surface opens its own nested transaction. Without
/// one common outer transaction, Core Animation may submit the first canvas
/// before the second canvas finishes the same synchronous Combine publish,
/// which presents a one-display-frame clip/subtitle phase split during a fast
/// paused drag. Nested transactions do not reach the render server until this
/// outermost transaction commits, so every synchronous subscriber presents the
/// same input generation atomically.
///
/// This coordinator deliberately owns presentation submission only. Each
/// canvas keeps its own document snapshot and render clock; merging those
/// clocks would overwrite the clip-only and subtitle-only snapshots.
@MainActor
final class TimelineInputFramePresentationTransaction {
    static let shared = TimelineInputFramePresentationTransaction()

    private(set) var generation: UInt64 = 0
    private(set) var activeGeneration: UInt64?
    private var nestingDepth = 0

    private init() {}

    @discardableResult
    func perform<Result>(
        _ updates: () throws -> Result
    ) rethrows -> Result {
        // A nested position publish belongs to the same indivisible input
        // generation. Starting a second outer transaction here would let its
        // commit boundary split synchronous subscribers again.
        if nestingDepth > 0 {
            return try updates()
        }

        generation &+= 1
        activeGeneration = generation
        nestingDepth = 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer {
            CATransaction.commit()
            nestingDepth = 0
            activeGeneration = nil
        }
        return try updates()
    }
}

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
        "subtitle_frame_track",
        // EMOSEG1213: the emoticon segment row under the subtitle segments
        // moves inside the same render-clock tick as the subtitle lane. It has
        // no vector replacement, so a pinch scales its page like the waveform.
        "emoticon_segment_row"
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
        guard isLiveTranslationActive else { return true }
        guard let materializedIdentity else { return true }

        // A live drag changes the sampled playhead frame on every input tick,
        // but that frame is a CALayer translation, not a content rebuild.  The
        // old whole-identity comparison treated `materializationFrame` (and
        // the release-only `committedFrame`) as invalidation keys.  The retained
        // host then replaced its root view while the same drag was still live;
        // the incoming CALayer transform and the new page placement raced each
        // other, producing the waveform shake seen on the trackpad path.
        // Re-host only when the pixels themselves changed.  Release/idle still
        // takes the unconditional path above, so the final frame is re-anchored
        // exactly once.
        return !currentIdentity.hasSameMaterializedContent(as: materializedIdentity)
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
    /// The `TimelinePresentationPacket` generation this lane was driven by.
    ///
    /// IMPORTANT!! Owner contract 8 makes the shared frame the single reference
    /// point for every surface, and the packet generation is that reference's
    /// identity. Before this field only the Metal waveform scene could name the
    /// generation it presented (`presented_generation`); every retained lane
    /// consumed the POD `TimelineFrameInput` built in the same `tickOnce()` and
    /// reported no generation at all, so "these two lanes agree on the frame"
    /// and "these two lanes consumed the same published generation" were
    /// indistinguishable in a field log.
    ///
    /// `0` means the lane has no render clock (the event-driven video preview).
    /// REPORTING ONLY, exactly like `clockInstanceID`: two canvases own two
    /// clocks with independent generation counters, so a generation difference
    /// is never by itself a contract failure and must never enter
    /// `isSynchronized`.
    let presentationGeneration: UInt64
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
    /// The two project frames this lane presented before `projectFrame`
    /// (`-1` = this lane has not recorded that far back yet).
    ///
    /// IMPORTANT!! A-2 contract 3 asks for the lane agreement in a ±2-tick
    /// window around a playback subtitle-boundary crossing, and the crossing is
    /// only known AFTER it happened. Keeping two previous frames per lane makes
    /// the pre-crossing half of that window readable at crossing time without
    /// computing a span on every playback tick — which is exactly the kind of
    /// new always-on cost the 240 Hz budget forbids. Advancing this history is
    /// the same single dictionary write the ledger already performed.
    let previousProjectFrame: Int
    let secondPreviousProjectFrame: Int

    init(
        role: String,
        projectFrame: Int,
        contentOffsetX: CGFloat,
        clockInstanceID: UInt64 = 0,
        presentationGeneration: UInt64 = 0,
        participatesInTranslationComparison: Bool = true,
        isPlaying: Bool = false,
        previousProjectFrame: Int = -1,
        secondPreviousProjectFrame: Int = -1
    ) {
        self.role = role
        self.projectFrame = projectFrame
        self.contentOffsetX = contentOffsetX.isFinite ? contentOffsetX : 0
        self.clockInstanceID = clockInstanceID
        self.presentationGeneration = presentationGeneration
        self.participatesInTranslationComparison =
            participatesInTranslationComparison
        self.isPlaying = isPlaying
        self.previousProjectFrame = previousProjectFrame
        self.secondPreviousProjectFrame = secondPreviousProjectFrame
    }

    /// The frame this lane presented `tickOffset` ticks ago (`0` = now),
    /// or `nil` when this lane has no record that far back.
    func projectFrame(tickOffset: Int) -> Int? {
        let frame: Int
        switch tickOffset {
        case 0: frame = projectFrame
        case 1: frame = previousProjectFrame
        case 2: frame = secondPreviousProjectFrame
        default: return nil
        }
        return frame >= 0 ? frame : nil
    }

    /// Same lane, advanced by one recorded tick. The caller's previous sample
    /// supplies the history, so the ledger keeps writing exactly one entry per
    /// lane per tick.
    func advanced(
        projectFrame: Int,
        contentOffsetX: CGFloat,
        clockInstanceID: UInt64,
        presentationGeneration: UInt64 = 0,
        participatesInTranslationComparison: Bool,
        isPlaying: Bool
    ) -> TimelineRetainedLaneFrameSample {
        TimelineRetainedLaneFrameSample(
            role: role,
            projectFrame: projectFrame,
            contentOffsetX: contentOffsetX,
            clockInstanceID: clockInstanceID,
            presentationGeneration: presentationGeneration,
            participatesInTranslationComparison:
                participatesInTranslationComparison,
            isPlaying: isPlaying,
            previousProjectFrame: self.projectFrame,
            secondPreviousProjectFrame: previousProjectFrame
        )
    }

    /// In-place counterpart used through `Dictionary.subscript(_:default:)`, so
    /// the ledger's hot path keeps ONE hash lookup per lane record instead of a
    /// read plus a write.
    mutating func advance(
        projectFrame: Int,
        contentOffsetX: CGFloat,
        clockInstanceID: UInt64,
        presentationGeneration: UInt64 = 0,
        participatesInTranslationComparison: Bool,
        isPlaying: Bool
    ) {
        self = advanced(
            projectFrame: projectFrame,
            contentOffsetX: contentOffsetX,
            clockInstanceID: clockInstanceID,
            presentationGeneration: presentationGeneration,
            participatesInTranslationComparison:
                participatesInTranslationComparison,
            isPlaying: isPlaying
        )
    }

    /// Seed for a lane's first record. `projectFrame = -1` means "no presented
    /// frame yet", so it can never enter a span comparison.
    static func unrecorded(role: String) -> TimelineRetainedLaneFrameSample {
        TimelineRetainedLaneFrameSample(
            role: role,
            projectFrame: -1,
            contentOffsetX: 0
        )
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
    /// Every lane must consume the identical published translation. Any
    /// nonzero span is a synchronization failure, even below one device pixel.
    static let contentOffsetTolerance: CGFloat = 0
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
    /// on both the frame and the translation.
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

    /// `subtitle_frame_track=46636.17;waveform_panel=0.00` — the translation
    /// each lane last presented, paired with its role.
    ///
    /// IMPORTANT!! 664 failed drag sync on records whose `lane_frame_span` was
    /// `0`: every lane agreed on the frame and the verdict still came from
    /// `contentOffsetSpan`, which was 46,636 pt. With only the span published
    /// there was no way to say which lane held the outlier or whether the two
    /// numbers were even in the same coordinate space, so the failure could not
    /// be acted on. A lane excluded from the translation comparison is marked
    /// `*` rather than dropped, because "not compared" and "compared and equal"
    /// are different facts.
    static func contentOffsetFieldValue(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> String {
        samples
            .sorted { $0.role < $1.role }
            .map { sample in
                let offset = sample.contentOffsetX
                let value = offset.isFinite
                    ? String(format: "%.2f", Double(offset))
                    : "nan"
                return sample.participatesInTranslationComparison
                    ? "\(sample.role)=\(value)"
                    : "\(sample.role)=\(value)*"
            }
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

    /// `subtitle_frame_track=91245;waveform_panel=91245` — the presentation
    /// generation each lane was driven by (owner contract 8).
    ///
    /// REPORTING ONLY. Two canvases own two clocks with independent counters, so
    /// a difference across clocks carries no verdict; the readable fact is a lane
    /// whose generation stops rising while a sibling on the SAME clock advances,
    /// which is precisely the frozen-lane shape 657/660/663 chased.
    static func generationFieldValue(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> String {
        samples
            .sorted { $0.role < $1.role }
            .map { "\($0.role)=\($0.presentationGeneration)" }
            .joined(separator: ";")
    }

    /// Widest generation disagreement among lanes that share ONE clock, or `0`
    /// when no clock drives two or more lanes.
    ///
    /// IMPORTANT!! Restricting this to same-clock groups is what makes it
    /// readable at all: lanes on different clocks have unrelated counters, so a
    /// naive global span would report a meaningless number on every record.
    /// Lanes with no clock (`clockInstanceID == 0`, the event-driven video
    /// preview) are excluded for the same reason. Reporting only.
    static func sameClockGenerationSpan(
        _ samples: [TimelineRetainedLaneFrameSample]
    ) -> UInt64 {
        var minimumByClock: [UInt64: UInt64] = [:]
        var maximumByClock: [UInt64: UInt64] = [:]
        for sample in samples where sample.clockInstanceID != 0 {
            let generation = sample.presentationGeneration
            minimumByClock[sample.clockInstanceID] = min(
                minimumByClock[sample.clockInstanceID] ?? generation,
                generation
            )
            maximumByClock[sample.clockInstanceID] = max(
                maximumByClock[sample.clockInstanceID] ?? generation,
                generation
            )
        }
        var span: UInt64 = 0
        for (clockID, maximum) in maximumByClock {
            guard let minimum = minimumByClock[clockID] else { continue }
            span = max(span, maximum - minimum)
        }
        return span
    }
}

/// A-2 contract 3, playback arm: the lanes must still present one project frame
/// while the player timebase — not a finger — drives them.
///
/// IMPORTANT!! The interesting instant is NOT a random playing tick; it is the
/// tick where the active subtitle changes. That is where the boundary
/// transaction publishes new selection/highlight/text work into the same run
/// loop pass the retained lanes tick in, so a lane that pays for it late shows
/// a different frame there and nowhere else. A throttled 4 Hz playback
/// evaluation can miss that instant entirely, which is why the crossing gets an
/// explicit ±2-tick window instead of relying on the sampled record.
///
/// Cost bound: the window is armed only by a crossing (a few times per minute
/// of playback), the pre-crossing half is read from per-lane history the ledger
/// already writes, and each in-window span is a min/max over at most a handful
/// of lanes. Nothing is added to a tick outside an open window.
nonisolated enum TimelinePlaybackBoundaryCrossingSyncPolicy {
    /// Ticks before and after the crossing tick that belong to the window.
    static let windowTickRadius = 2

    /// Per-lane frame history the window needs: the crossing tick plus
    /// `windowTickRadius` earlier ticks.
    static var requiredLaneFrameHistoryDepth: Int { windowTickRadius + 1 }

    /// Playback keeps its own tolerance here for exactly one reason: the lanes
    /// are driven by per-canvas free-running display links, so adjacent sample
    /// times may quantize to adjacent frames. It is the SAME tolerance as the
    /// sampled playback arm — the window may never be more forgiving than the
    /// record it supplements.
    static var allowedFrameSpan: Int {
        TimelineRetainedLaneFrameSyncPolicy.allowedPlaybackFrameSpan
    }

    /// Fail-closed deadline. A window that cannot complete because a lane
    /// stopped recording is reported as a timeout, never as a pass.
    static let windowDeadline: TimeInterval = 0.25

    static func isWithinTolerance(span: Int) -> Bool {
        span <= allowedFrameSpan
    }

    /// Lane records still owed before the post-crossing half of the window is
    /// complete: `windowTickRadius` further ticks from every recording lane.
    static func pendingRecordBudget(laneCount: Int) -> Int {
        max(0, laneCount) * windowTickRadius
    }

    /// Widest disagreement across the tick offsets a single set of samples can
    /// still answer for (`0 ... windowTickRadius` ticks ago).
    ///
    /// Offsets where fewer than two lanes have a recorded frame are skipped:
    /// one lane cannot disagree with anything, and inventing a span there would
    /// manufacture a verdict the samples do not contain.
    static func frameSpan(
        _ samples: [TimelineRetainedLaneFrameSample],
        tickRadius: Int = windowTickRadius
    ) -> (span: Int, comparedOffsetCount: Int) {
        var span = 0
        var comparedOffsetCount = 0
        for offset in 0 ... max(0, tickRadius) {
            var minimum = Int.max
            var maximum = Int.min
            var count = 0
            for sample in samples {
                guard let frame = sample.projectFrame(tickOffset: offset) else {
                    continue
                }
                minimum = min(minimum, frame)
                maximum = max(maximum, frame)
                count += 1
            }
            guard count > 1 else { continue }
            comparedOffsetCount += 1
            span = max(span, maximum - minimum)
        }
        return (span, comparedOffsetCount)
    }

    /// The window verdict: the worst disagreement seen in either half.
    static func windowSpan(preSpan: Int, postSpan: Int) -> Int {
        max(preSpan, postSpan)
    }
}

/// A-2 verification counters, read by the on-device harness so its gate and the
/// emitted device record can never disagree. Pure data: no verdict lives here.
nonisolated struct TimelineLaneFrameSyncPlaybackSeekSnapshot: Sendable, Equatable {
    var boundaryCrossingCount = 0
    var boundaryCrossingWindowCompletedCount = 0
    var boundaryCrossingWindowTimeoutCount = 0
    /// Crossings whose ±2-tick window exceeded the playback tolerance OR could
    /// not compare two lanes at any offset. Both are failures.
    var boundaryCrossingOverToleranceCount = 0
    var boundaryCrossingSpanMax = -1
    var lastBoundaryCrossingSpan = -1
    var observedPlayerFrameSampleCount = 0
    var observedPlayerFrameLaneDeltaMax = -1
    var seekSettleCount = 0
    var seekSettleSettledCount = 0
    var seekSettleTimeoutCount = 0
    var seekSettleSupersededCount = 0
    /// Seeks whose target was the frame every lane already presented, so no new
    /// lane record was published. Neither a settle proof nor a failure.
    var seekSettleAlreadyAtTargetCount = 0
    var seekSettleSkippedWhilePlayingCount = 0
    var seekSettleLaneSpanMax = -1
    var seekSettleLaneMsMax: Double = -1

    /// Deltas against a baseline taken before the measured interval. Counters
    /// are monotonic, maxima are session-wide, so only the counters subtract.
    func delta(since baseline: TimelineLaneFrameSyncPlaybackSeekSnapshot)
        -> TimelineLaneFrameSyncPlaybackSeekSnapshot {
        func difference(_ after: Int, _ before: Int) -> Int {
            max(0, after - before)
        }
        return TimelineLaneFrameSyncPlaybackSeekSnapshot(
            boundaryCrossingCount: difference(
                boundaryCrossingCount,
                baseline.boundaryCrossingCount
            ),
            boundaryCrossingWindowCompletedCount: difference(
                boundaryCrossingWindowCompletedCount,
                baseline.boundaryCrossingWindowCompletedCount
            ),
            boundaryCrossingWindowTimeoutCount: difference(
                boundaryCrossingWindowTimeoutCount,
                baseline.boundaryCrossingWindowTimeoutCount
            ),
            boundaryCrossingOverToleranceCount: difference(
                boundaryCrossingOverToleranceCount,
                baseline.boundaryCrossingOverToleranceCount
            ),
            boundaryCrossingSpanMax: boundaryCrossingSpanMax,
            lastBoundaryCrossingSpan: lastBoundaryCrossingSpan,
            observedPlayerFrameSampleCount: difference(
                observedPlayerFrameSampleCount,
                baseline.observedPlayerFrameSampleCount
            ),
            observedPlayerFrameLaneDeltaMax: observedPlayerFrameLaneDeltaMax,
            seekSettleCount: difference(
                seekSettleCount,
                baseline.seekSettleCount
            ),
            seekSettleSettledCount: difference(
                seekSettleSettledCount,
                baseline.seekSettleSettledCount
            ),
            seekSettleTimeoutCount: difference(
                seekSettleTimeoutCount,
                baseline.seekSettleTimeoutCount
            ),
            seekSettleSupersededCount: difference(
                seekSettleSupersededCount,
                baseline.seekSettleSupersededCount
            ),
            seekSettleAlreadyAtTargetCount: difference(
                seekSettleAlreadyAtTargetCount,
                baseline.seekSettleAlreadyAtTargetCount
            ),
            seekSettleSkippedWhilePlayingCount: difference(
                seekSettleSkippedWhilePlayingCount,
                baseline.seekSettleSkippedWhilePlayingCount
            ),
            seekSettleLaneSpanMax: seekSettleLaneSpanMax,
            seekSettleLaneMsMax: seekSettleLaneMsMax
        )
    }
}

/// A-2 contract 4: after a discrete seek settles, every lane must present the
/// seek target frame — exactly, because a settled seek is a paused state.
///
/// IMPORTANT!! "Settled" has two different meanings and fusing them is how a
/// seek regression hides. The DECODER settle is AVPlayer reporting the seek
/// finished (a video-preview fact). The LANE settle is every retained timeline
/// lane presenting the target frame (a timeline fact). They are reported as two
/// separate durations and never substituted for one another.
nonisolated enum TimelineSeekSettleFrameSyncPolicy {
    /// A settled seek is a paused position: the exact arm applies.
    static var allowedFrameSpan: Int {
        TimelineRetainedLaneFrameSyncPolicy.allowedFrameSpan
    }

    /// Fail-closed deadline. A seek whose lanes never reach the target still
    /// emits its record, marked as a timeout with the offending lanes named.
    static let settleDeadline: TimeInterval = 1.0

    /// Hard bound on how many ticks an open window may inspect.
    ///
    /// IMPORTANT!! Without it, a seek followed immediately by a new drag leaves
    /// the window open for the whole wall-clock deadline, and every drag input
    /// frame in that second pays a settle check — a per-tick cost added to the
    /// exact path this verification exists to protect. A settle that has not
    /// happened within this many ticks is a failure anyway, so the bound cannot
    /// hide a real settle.
    static let settleTickBudget = 8

    static func recordBudget(laneCount: Int) -> Int {
        max(1, laneCount) * settleTickBudget
    }

    /// A lane counts as settled only when it recorded AFTER the seek was issued
    /// and landed on the target. Without the record-count check, a lane that was
    /// already sitting on the target frame and then froze would pass.
    static func unsettledRoles(
        _ samples: [TimelineRetainedLaneFrameSample],
        targetFrame: Int,
        recordCountsByRole: [String: UInt64],
        baselineRecordCountsByRole: [String: UInt64]
    ) -> [String] {
        samples
            .filter { sample in
                let recorded =
                    (recordCountsByRole[sample.role] ?? 0)
                    > (baselineRecordCountsByRole[sample.role] ?? 0)
                return !recorded || sample.projectFrame != targetFrame
            }
            .map(\.role)
            .sorted()
    }

    static func isSettled(
        _ samples: [TimelineRetainedLaneFrameSample],
        targetFrame: Int,
        recordCountsByRole: [String: UInt64],
        baselineRecordCountsByRole: [String: UInt64]
    ) -> Bool {
        guard !samples.isEmpty else { return false }
        return unsettledRoles(
            samples,
            targetFrame: targetFrame,
            recordCountsByRole: recordCountsByRole,
            baselineRecordCountsByRole: baselineRecordCountsByRole
        ).isEmpty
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

    /// Translation component for a content transform already expressed in the
    /// retained page's OWN local space —
    /// `screenX(pageLocalX) = contentTranslationX + scaleX * pageLocalX` —
    /// applied to a view whose layer anchor remains at its default horizontal
    /// center.
    ///
    /// The pinch overload above anchors on the fixed center because a pinch IS
    /// a zoom about the playhead. `WaveformRetainedPagePlan
    /// .staleContentTransform` instead already carries the exact canonical
    /// position of the page's first frame, so its anchor is the page origin and
    /// only the default center anchor has to be cancelled out. Both overloads
    /// reduce to the same value at `scaleX == 1`.
    static func layerTranslationX(
        contentTranslationX: CGFloat,
        residentWidth: CGFloat,
        scaleX: CGFloat
    ) -> CGFloat {
        guard contentTranslationX.isFinite else { return contentTranslationX }
        let resolvedScale = clampedScaleX(scaleX)
        let resolvedResidentWidth = max(
            1,
            residentWidth.isFinite ? residentWidth : 1
        )
        return contentTranslationX
            - (1 - resolvedScale) * resolvedResidentWidth / 2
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

    /// Rounds a retained page's composite translation onto whole device
    /// pixels while that page is displayed 1:1.
    ///
    /// ## The 671 defect this closes
    ///
    /// 669 aligned the subtitle text raster onto the device pixel grid in
    /// **content** space, and a simulator measurement proved the tile bake and
    /// the page composite became exact blits. The owner still reported blurry,
    /// double-struck settled text on device — because the last step happens
    /// somewhere the content-space alignment cannot reach: the retained host
    /// is placed by `contentController.view.transform`, whose `tx` is a
    /// continuous scroll-derived value. An already-aligned page composited at a
    /// fractional `tx` is resampled anyway.
    ///
    /// Measured on a pixel-aligned page of one-device-pixel stems at
    /// `displayScale` 2, `scaleX` 1:
    ///
    /// | `tx` fraction (pt) | phase (px) | disturbed glyph px | worst Δ |
    /// |---|---|---|---|
    /// | 0.00 | 0.00 | 0 (0.0%) | 0 |
    /// | 0.12 | 0.24 | 14,112 (8.4%) | 30/255 |
    /// | 0.25 | 0.50 | 14,112 (8.4%) | **123/255** |
    /// | 0.50 | 1.00 | 0 (0.0%) | 0 |
    ///
    /// Half a device pixel of phase splits every stem across two pixel
    /// columns. Whole-pixel phases cost nothing, which is exactly why snapping
    /// is the fix rather than a trade-off.
    ///
    /// ## Why the snap is applied to `translationX - contentOriginX`
    ///
    /// The first attempt snapped `translationX` itself and was proved a no-op
    /// by `TimelineRetainedPageTranslationPixelPhaseTests`: in the interior
    ///
    /// ```
    /// hostTranslationX = visualOffsetX + residentWindow.originX
    ///                  = contentOffsetX + (-contentOffsetX - padding)
    ///                  = -padding
    /// ```
    ///
    /// so the fractional scroll offset **cancels** and `translationX` is
    /// already a whole number (measured phase 0.0 at every zoom in a 41%–149%
    /// sweep). The page's content, however, is laid out for the window
    /// starting at `residentWindow.originX`, so a content point `p` reaches
    /// the screen at `translationX + (p - originX)`. With `p` already on the
    /// grid after the content-space alignment, the surviving phase is
    /// `frac(originX)` — and `originX` is scroll-derived and fractional.
    ///
    /// Snapping the **mapping offset** `translationX - contentOriginX` is
    /// therefore the quantity that matters: it makes every on-grid content
    /// point land on an on-grid screen point, whatever `originX` happens to be.
    ///
    /// IMPORTANT!! Two things this deliberately does **not** do.
    ///
    /// 1. It never touches `TimelineFrameXTransform`, the frame↔X mapping,
    ///    hit-testing or any project/export value. Only the final composite
    ///    position of already-computed artwork rounds, by at most half a
    ///    device pixel — the same magnitude the static fill rects have always
    ///    rounded by.
    /// 2. It stands down whenever `scaleX != 1`. A scaled page is being
    ///    resampled by the scale itself, so snapping its translation would buy
    ///    nothing and would perturb the fixed-center pinch anchor. Every
    ///    retained lane host derives both terms from the same shared
    ///    `contentOffsetX`/`contentWidth`/`viewportWidth`, so all lanes snap to
    ///    the same value and stay in lockstep.
    static func pixelSnappedTranslationX(
        _ translationX: CGFloat,
        contentOriginX: CGFloat,
        scaleX: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        guard translationX.isFinite else { return translationX }
        guard clampedScaleX(scaleX) == 1 else { return translationX }
        guard displayScale.isFinite, displayScale >= 1 else { return translationX }
        guard contentOriginX.isFinite else { return translationX }
        let mappingOffset = translationX - contentOriginX
        let snappedMappingOffset =
            (mappingOffset * displayScale).rounded() / displayScale
        return contentOriginX + snappedMappingOffset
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

    /// Identity of the pixels hosted by the retained page.  Frame anchors are
    /// intentionally excluded: while a gesture is live they belong to the
    /// shared render clock's direct transform path, not to page materialization.
    func hasSameMaterializedContent(
        as other: TimelineLiveSurfaceMaterializationIdentity
    ) -> Bool {
        totalFrames == other.totalFrames
            && ownerIdentity == other.ownerIdentity
            && contentInvalidationID == other.contentInvalidationID
            && activeSubtitleText == other.activeSubtitleText
            && documentVersion == other.documentVersion
    }
}
