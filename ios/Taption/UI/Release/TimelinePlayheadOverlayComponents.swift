import AVKit
import Combine
import SwiftUI
import UIKit

nonisolated struct TimelinePlayheadBridge: Equatable {
    let xPosition: CGFloat
    let topY: CGFloat
    let bottomY: CGFloat
}

nonisolated enum TimelinePlayheadOverlayPositionPolicy {
    static func bridge(
        base: TimelinePlayheadBridge,
        live: TimelinePlayheadBridge,
        isLivePositionActive: Bool
    ) -> TimelinePlayheadBridge {
        guard isLivePositionActive else { return base }
        _ = live
        return base
    }
}

struct TimelinePlayheadBridgeView: View {
    let xPosition: CGFloat
    let topY: CGFloat
    let bottomY: CGFloat
    let visualState: PlayheadVisualState
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let height = max(1, bottomY - topY)
        Rectangle()
            .fill(
                Color.playheadAccent(
                    for: visualState,
                    whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                )
                .opacity(0.72)
            )
            .frame(width: 1, height: height)
            .position(x: xPosition, y: topY + height / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct PlayheadOverlayDetachmentDiagnostic: Equatable {
    let baseX: CGFloat
    let visualX: CGFloat
    let liveProjectionX: CGFloat
    let viewportWidth: CGFloat
    let currentFrame: Int
    let totalFrames: Int
    let sliceOffsetY: CGFloat
    let isLivePlaybackProjection: Bool
    let isPlaying: Bool

    var deltaX: CGFloat {
        abs(baseX - visualX)
    }

    var liveProjectionDeltaX: CGFloat {
        abs(baseX - liveProjectionX)
    }

    var isAnomalous: Bool {
        guard baseX.isFinite,
              visualX.isFinite,
              liveProjectionX.isFinite,
              viewportWidth.isFinite,
              viewportWidth > 0 else {
            return true
        }
        return deltaX > max(24, viewportWidth * 0.08)
    }

    var signature: String {
        let deltaBucket = Int((deltaX / 48).rounded(.down))
        let frameBucket = currentFrame / 300
        return [
            Int(baseX.rounded()),
            deltaBucket,
            Int(visualX.rounded()),
            Int(viewportWidth.rounded()),
            frameBucket,
            totalFrames,
            Int(sliceOffsetY.rounded()),
            isLivePlaybackProjection ? 1 : 0,
            isPlaying ? 1 : 0
        ]
        .map(String.init)
        .joined(separator: ":")
    }

    var automationFields: [String: AutomationLogValue] {
        [
            "base_x": .double(Double(baseX)),
            "visual_x": .double(Double(visualX)),
            "live_projection_x": .double(Double(liveProjectionX)),
            "visual_delta_x": .double(Double(deltaX)),
            "live_projection_delta_x": .double(Double(liveProjectionDeltaX)),
            "playhead_widget_position_source": .string("base_visible_playhead"),
            "live_projection_visual_position_suppressed": .bool(isLivePlaybackProjection),
            "viewport_width": .double(Double(viewportWidth)),
            "current_frame": .int(currentFrame),
            "total_frames": .int(totalFrames),
            "slice_visual_offset_y": .double(Double(sliceOffsetY)),
            "is_live_playback_projection": .bool(isLivePlaybackProjection),
            "is_playing": .bool(isPlaying)
        ]
    }
}

nonisolated struct PlayheadSliceTarget: Equatable, Sendable {
    let segmentID: UUID
    let splitFrame: Int
}

nonisolated struct PlayheadSilenceTarget: Equatable, Sendable {
    let silenceSegment: SubtitleSegment
    let playheadFrame: Int
}

nonisolated struct PlayheadClipSliceTarget: Equatable, Sendable {
    let clipID: String
    let splitFrame: Int
}

/// Owner regression (07-25, "클립 경계에서 플레이헤드의 빨콩이 올라가지 않음"):
/// whether the playhead handle's upward (clip-direction) raise is live.
///
/// The strict-interior clip scan alone goes FALSE on the exact seam frame —
/// `video_jump_next/previous_boundary` parks the playhead precisely there, and
/// the raise died before the boundary-delete branch could ever arm (device log
/// B626744A: `magnet_snapped` rows with no commit right after a jump, while
/// the same raise a few frames inside a clip committed fine). A joinable seam
/// exactly under the playhead is the boundary-delete gesture's PRIMARY case,
/// so it must open the clip band too.
///
/// Off-boundary radius is intentionally zero: the joinable-boundary term only
/// fires when the seam frame EQUALS the playhead frame. Near-seam frames are
/// strictly inside one of the two contiguous clips (already true), and a
/// playhead hovering in a gap near a seam stays dead exactly as before.
nonisolated enum PlayheadClipSliceAvailabilityPolicy {
    static func allowsClipActions(
        hasSplittableClipTarget: Bool,
        hasClipStrictlyUnderPlayhead: Bool,
        joinableBoundaryFrame: Int?,
        playheadFrame: Int
    ) -> Bool {
        hasSplittableClipTarget
            || hasClipStrictlyUnderPlayhead
            || joinableBoundaryFrame == playheadFrame
    }
}

/// Immutable per-subtitle-revision index used by the live playhead overlay.
/// Inclusive ranges intentionally preserve the pre-index boundary behavior.
nonisolated struct TimelinePlayheadSubtitleIndex: Sendable {
    private let intervals: TimelineIntervalIndex<UUID>
    private let segmentsByID: [UUID: SubtitleSegment]
    private let sourceOrderByID: [UUID: Int]
    private let fps: Double

    init(subtitles: [SubtitleSegment], fps: Double) {
        self.fps = FrameClockSync.normalizeFPS(fps)
        var triples: [(id: UUID, start: Int, end: Int)] = []
        triples.reserveCapacity(subtitles.count)
        var byID: [UUID: SubtitleSegment] = [:]
        byID.reserveCapacity(subtitles.count)
        var sourceOrder: [UUID: Int] = [:]
        sourceOrder.reserveCapacity(subtitles.count)
        for (index, segment) in subtitles.enumerated() {
            triples.append((
                id: segment.id,
                start: FrameClockSync.frame(for: segment.start, fps: self.fps),
                end: FrameClockSync.frame(for: segment.end, fps: self.fps)
            ))
            byID[segment.id] = segment
            sourceOrder[segment.id] = index
        }
        intervals = TimelineIntervalIndex(triples)
        segmentsByID = byID
        sourceOrderByID = sourceOrder
    }

    func segment(id: UUID) -> SubtitleSegment? {
        segmentsByID[id]
    }

    func targets(
        playheadFrame: Int
    ) -> (slice: PlayheadSliceTarget?, silence: PlayheadSilenceTarget?)? {
        let candidates = intervals.containing(playheadFrame).sorted {
            sourceOrderByID[$0.id, default: .max] < sourceOrderByID[$1.id, default: .max]
        }
        let minimumSideFrames = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
        var sliceTarget: PlayheadSliceTarget?
        var silenceTarget: PlayheadSilenceTarget?
        for candidate in candidates {
            guard let segment = segmentsByID[candidate.id] else { continue }
            if segment.isGap {
                if silenceTarget == nil {
                    silenceTarget = PlayheadSilenceTarget(
                        silenceSegment: segment,
                        playheadFrame: playheadFrame
                    )
                }
            } else if sliceTarget == nil,
                      let splitFrame = SubtitleSegmentSliceGesture.playheadSplitFrame(
                        currentFrame: playheadFrame,
                        segmentStartFrame: candidate.start,
                        segmentEndFrame: candidate.end,
                        minimumSideFrames: minimumSideFrames
                      ) {
                sliceTarget = PlayheadSliceTarget(segmentID: segment.id, splitFrame: splitFrame)
            }
        }
        return (sliceTarget, silenceTarget)
    }

    /// The non-gap segment under the playhead regardless of split viability.
    /// The selection bean's visibility anchors here: split viability shrinks a
    /// segment by minimumSideFrames on each side, and letting that gap drive
    /// visibility made the green bean vanish and reappear at every diamond
    /// handle during playback (owner-reported flicker).
    func containingSubtitleSegment(playheadFrame: Int) -> SubtitleSegment? {
        let candidates = intervals.containing(playheadFrame).sorted {
            sourceOrderByID[$0.id, default: .max] < sourceOrderByID[$1.id, default: .max]
        }
        for candidate in candidates {
            guard let segment = segmentsByID[candidate.id], !segment.isGap else { continue }
            return segment
        }
        return nil
    }
}

@MainActor
private final class TimelinePlayheadSubtitleIndexOwner: ObservableObject {
    private var revision = Int.min
    private var fps = 0.0
    private var index = TimelinePlayheadSubtitleIndex(subtitles: [], fps: FrameClockSync.defaultFPS)

    func resolve(
        subtitles: [SubtitleSegment],
        revision: Int,
        fps: Double
    ) -> TimelinePlayheadSubtitleIndex {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        if self.revision != revision || self.fps != normalizedFPS {
            index = TimelinePlayheadSubtitleIndex(subtitles: subtitles, fps: normalizedFPS)
            self.revision = revision
            self.fps = normalizedFPS
        }
        return index
    }
}

nonisolated struct TimelinePlayheadClipIndex: Sendable {
    private let syncedIndex: NLEMulticlipTimelinePlanner.SyncedClipIndex
    private let strictInteriorIndex: TimelineIntervalIndex<String>
    private let clipsByID: [String: AISSProjectMappedClip]
    private let cachedMergeEligibleSeamFrames: [Int]

    init(clips: [AISSProjectMappedClip]) {
        syncedIndex = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: clips)
        cachedMergeEligibleSeamFrames =
            NLEClipCutBoundaryMergeDisplayPolicy.mergeEligibleSeamFrames(in: clips)
                .sorted()
        var byID: [String: AISSProjectMappedClip] = [:]
        byID.reserveCapacity(clips.count)
        for clip in clips {
            byID[clip.id] = clip
        }
        clipsByID = byID
        strictInteriorIndex = TimelineIntervalIndex(
            clips.compactMap { clip in
                let start = clip.timelineStartFrame + 1
                let end = clip.timelineEndFrame - 1
                guard start <= end else { return nil }
                return (id: clip.id, start: start, end: end)
            }
        )
    }

    func clip(id: String) -> AISSProjectMappedClip? {
        clipsByID[id]
    }

    func syncedClipID(at frame: Int) -> String? {
        syncedIndex.syncedClipID(at: frame)
    }

    func hasClipStrictlyContaining(frame: Int) -> Bool {
        strictInteriorIndex.first(containing: frame) != nil
    }

    func mergeEligibleSeamFrames() -> [Int] {
        cachedMergeEligibleSeamFrames
    }

    func nearestMergeEligibleSeamFrame(
        at frame: Int,
        toleranceFrames: Int
    ) -> Int? {
        guard !cachedMergeEligibleSeamFrames.isEmpty else { return nil }
        var lowerBound = cachedMergeEligibleSeamFrames.startIndex
        var upperBound = cachedMergeEligibleSeamFrames.endIndex
        while lowerBound < upperBound {
            let middle = lowerBound + (upperBound - lowerBound) / 2
            if cachedMergeEligibleSeamFrames[middle] < frame {
                lowerBound = middle + 1
            } else {
                upperBound = middle
            }
        }
        let insertionIndex = lowerBound
        var best: Int?
        if insertionIndex < cachedMergeEligibleSeamFrames.endIndex {
            best = cachedMergeEligibleSeamFrames[insertionIndex]
        }
        if insertionIndex > cachedMergeEligibleSeamFrames.startIndex {
            let candidate = cachedMergeEligibleSeamFrames[
                cachedMergeEligibleSeamFrames.index(before: insertionIndex)
            ]
            if best.map({ abs(frame - candidate) <= abs(frame - $0) }) ?? true {
                best = candidate
            }
        }
        guard let best,
              abs(frame - best) <= max(0, toleranceFrames) else {
            return nil
        }
        return best
    }

    func splittableClipID(_ id: String, at frame: Int) -> String? {
        guard let clip = clipsByID[id],
              clip.timelineEndFrame - clip.timelineStartFrame >= 2,
              frame >= clip.timelineStartFrame + 1,
              frame <= clip.timelineEndFrame - 1,
              clip.sourceEndFrame - clip.sourceStartFrame >= 2 else {
            return nil
        }
        return id
    }
}

@MainActor
private final class TimelinePlayheadClipIndexOwner: ObservableObject {
    private var retainedRevision = Int.min
    private var index = TimelinePlayheadClipIndex(clips: [])

    func resolve(
        clips: [AISSProjectMappedClip],
        revision: Int
    ) -> TimelinePlayheadClipIndex {
        if retainedRevision != revision {
            index = TimelinePlayheadClipIndex(clips: clips)
            retainedRevision = revision
        }
        return index
    }
}

func resolvePlayheadSliceTargets(
    timelineSubtitles: [SubtitleSegment],
    playheadFrame: Int,
    fps: Double
) -> (slice: PlayheadSliceTarget?, silence: PlayheadSilenceTarget?)? {
    TimelinePlayheadSubtitleIndex(subtitles: timelineSubtitles, fps: fps)
        .targets(playheadFrame: playheadFrame)
}

nonisolated enum NLEClipCutBoundaryPriorityVisualPolicy {
    /// The clip strip already paints the canonical ✕ at the seam. The
    /// playhead overlay may duplicate that paint only while both frame truths
    /// are identical; keeping the duplicate alive throughout the wider touch
    /// exclusion radius makes it look as if the ✕ follows the playhead while
    /// a slow scrub crosses the seam.
    static func showsPriorityCopy(
        seamFrame: Int,
        playheadFrame: Int
    ) -> Bool {
        seamFrame == playheadFrame
    }
}

private struct CutBoundaryDeletePriorityTarget: Identifiable {
    let seamFrame: Int
    let center: CGPoint
    let exclusionRect: CGRect

    var id: Int { seamFrame }
}

struct TimelinePlayheadOverlayView: View {
    let playheadBridge: TimelinePlayheadBridge
    let waveformWidgetFrame: CGRect
    let subtitleSegmentsWidgetFrame: CGRect
    let videoState: VideoPresentationState
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let timelineTotalFrames: Int
    let timelineSubtitles: [SubtitleSegment]
    let timelineSubtitlesRevision: Int
    let nleTimelineClips: [AISSProjectMappedClip]
    let nleTimelineClipsRevision: Int
    let selectedNLEClipID: String?
    let currentPlayheadVisualState: PlayheadVisualState
    let showsBridgeLine: Bool
    let trackpadSliceVisualOffsetY: CGFloat
    let sliceEditTarget: TimelineSliceEditTarget
    let playheadScrubLayout: TimelineViewportLayout
    let activeSubtitleText: String
    let isPlaying: Bool
    let onBeginSliceDrag: () -> Void
    let onSliceDragActivityChanged: (Bool) -> Void
    let onBeginPlayheadScrub: () -> Void
    let onPlayheadScrubActivityChanged: (Bool) -> Void
    let onScrubPlayheadFrame: (Int, Bool) -> Void
    let requestSubtitleSplit: (UUID, Int) -> Void
    let requestSilencePlayheadAdd: (SubtitleSegment, Int) -> Void
    let requestNLEClipSplit: (String, Int) -> Void
    let requestNLEClipBoundaryDelete: (Int) -> Void
    let requestSubtitleDelete: (UUID) -> Void
    let requestSilenceDelete: (SubtitleSegment) -> Void
    let onSliceDragOffsetChanged: (CGFloat) -> Void
    let onRequestFrameJump: () -> Void
    // Owner P5': knob long-press opens the playhead action popup (marker /
    // memo / re-recognize).
    var onPlayheadKnobLongPress: () -> Void = {}
    var waveformVerticalScale: CGFloat = 1
    /// While the canvas-settings popover is presented the floating time/frame
    /// and subtitle-preview widgets are suppressed so they cannot cover it
    /// (this overlay always draws above the widget host).
    var hidesPlayheadWidgets = false

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var livePlaybackPosition: (currentTime: TimeInterval, currentFrame: Int)?
    @State private var lastDetachmentDiagnosticSignature: String?
    /// The shared overlay owns the sole retained playhead line. Child timeline
    /// canvases keep independent clocks only for their optional segment
    /// surfaces and never mount a second hidden playhead layer.
    ///
    /// IMPORTANT!! Held through `TimelineRenderClockStore` (an `@StateObject`
    /// autoclosure) rather than `@State private var = TimelineRenderClock()`,
    /// which re-ran the initializer — and its `NotificationCenter` observer
    /// registration plus matching `deinit` removal — on every parent redraw.
    /// The store never publishes, so no view update is added. One clock per
    /// view lifecycle; the per-canvas ownership contract is unchanged.
    @StateObject private var bridgeRenderClockStore = TimelineRenderClockStore()
    private var bridgeRenderClock: TimelineRenderClock {
        bridgeRenderClockStore.clock
    }
    @StateObject private var subtitleIndexOwner = TimelinePlayheadSubtitleIndexOwner()
    @StateObject private var clipIndexOwner = TimelinePlayheadClipIndexOwner()
    /// Publishes exactly twice per cut (disarm + re-arm), so the just-created
    /// seam's priority ✕ copy disappears and comes back on schedule. Never a
    /// per-input-frame publisher.
    @ObservedObject private var cutBoundaryDeleteArming =
        NLEClipCutBoundaryDeleteArmingStore.shared

    var body: some View {
        GeometryReader { proxy in
            let positionState = playbackPositionState
            let liveProjectedBridge = playbackPlayheadBridge(for: positionState)
            let isLivePositionActive = livePlaybackPosition != nil
            let positionBridge = TimelinePlayheadOverlayPositionPolicy.bridge(
                base: playheadBridge,
                live: liveProjectedBridge,
                isLivePositionActive: isLivePositionActive
            )
            let detachmentDiagnostic = PlayheadOverlayDetachmentDiagnostic(
                baseX: playheadBridge.xPosition,
                visualX: positionBridge.xPosition,
                liveProjectionX: liveProjectedBridge.xPosition,
                viewportWidth: proxy.size.width,
                currentFrame: positionState.currentFrame,
                totalFrames: timelineTotalFrames,
                sliceOffsetY: trackpadSliceVisualOffsetY,
                isLivePlaybackProjection: isLivePositionActive,
                isPlaying: isPlaying
            )
            let isPositionVisible = positionBridge.xPosition >= 0 && positionBridge.xPosition <= proxy.size.width
            let usesRetainedBridge = TimelineRenderSpinePolicy.isEnabled
                && TimelineRenderSpinePolicy.retainedPlayheadPresentationProven
            ZStack(alignment: .topLeading) {
                if showsBridgeLine, timelineTotalFrames > 0, usesRetainedBridge {
                    TimelineTrackHostView(
                        renderClock: bridgeRenderClock,
                        playheadColor: UIColor(
                            Color.playheadAccent(
                                for: currentPlayheadVisualState,
                                whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                            )
                        ),
                        playheadTopY: playheadBridge.topY,
                        playheadHeight: max(1, playheadBridge.bottomY - playheadBridge.topY),
                        playheadOpacity: CGFloat(PlayheadVisualState.playheadLineOpacity),
                        playheadXOffset: waveformWidgetFrame.minX
                    )
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .allowsHitTesting(false)
                    .zIndex(1)
                } else if showsBridgeLine && isPositionVisible {
                    bridgeView(positionBridge)
                        .zIndex(1)
                }
                if isPositionVisible {
                    // `sliceLayout`/`placementDiagnostics` are pure geometry with
                    // no side effects and feed only the visible overlays below
                    // (the unconditional `detachmentDiagnostic` above does not use
                    // them). Deriving them inside the visibility gate skips the
                    // slice-layout resolve + guide-resolution math on every body
                    // eval where the playhead is scrolled off-screen, without
                    // changing any rendered output.
                    let sliceLayout = interactiveSliceLayout()
                    let placementDiagnostics = playheadPlacementDiagnostics(
                        positionBridge: positionBridge,
                        sliceLayout: sliceLayout,
                        liveProjectedBridge: liveProjectedBridge,
                        isLiveProjectionActive: isLivePositionActive
                    )
                    // Owner contract 8: the slice overlay and the time/frame
                    // widget are two surfaces of the same instant, so they read
                    // ONE clamped project frame instead of clamping separately.
                    let positionFrame = FrameClockSync.clampedFrame(
                        positionState.currentFrame,
                        totalFrames: timelineTotalFrames
                    )
                    interactiveSliceOverlay(
                        positionBridge: positionBridge,
                        positionFrame: positionFrame,
                        layout: sliceLayout
                    )
                        .zIndex(2)

                    if !hidesPlayheadWidgets {
                        TimelinePlayheadLocalizedUnifiedOverlayView(
                            timeText: positionState.timeText,
                            frameText: positionState.frameText,
                            activeSubtitleText: activeSubtitleText,
                            projectFrame: positionFrame,
                            totalFrames: max(0, timelineTotalFrames),
                            sourceName: videoState.sourceName,
                            clampedXPosition: positionBridge.xPosition,
                            viewportWidth: proxy.size.width,
                            rulerHeight: TimelineWaveformPlayheadMetrics.scaledRulerHeight(
                                verticalScale: waveformVerticalScale
                            ),
                            isPlaying: isPlaying,
                            placementDiagnostics: placementDiagnostics,
                            onTapTimeFrame: onRequestFrameJump
                        )
                        .offset(x: 0, y: waveformWidgetFrame.minY)
                        .zIndex(10)
                    }
                }
            }
            .onAppear {
                syncRetainedBridgeClock()
                logDetachmentDiagnosticIfNeeded(detachmentDiagnostic)
            }
            .onChange(of: playheadScrubLayout.contentOffsetX) { _, _ in
                syncRetainedBridgeClock()
            }
            .onChange(of: playheadScrubLayout.contentWidth) { _, _ in
                syncRetainedBridgeClock()
            }
            .onChange(of: waveformWidgetFrame.width) { _, _ in
                syncRetainedBridgeClock()
            }
            .onChange(of: timelineSubtitlesRevision) { _, _ in
                syncRetainedBridgeClock()
            }
            .onChange(of: isPlaying) { _, _ in
                syncRetainedBridgeClock()
            }
            .onChange(of: detachmentDiagnostic.signature) { _, _ in
                logDetachmentDiagnosticIfNeeded(detachmentDiagnostic)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onReceive(playTimePublisher) { position in
            syncRetainedBridgeClock(position: position)
            // Every rendered value here (bridge position, diagnostics,
            // slice-target scan, time/frame text) is frame-quantized, not
            // sub-frame interpolated, so ticks that land on the same frame
            // produce byte-identical output. Skipping same-frame writes
            // avoids re-evaluating this whole body (including an O(subtitle
            // count) slice-target scan) at the raw player-tick rate, which
            // can be several times the source frame rate.
            guard livePlaybackPosition?.currentFrame != position.currentFrame else { return }
            livePlaybackPosition = position
        }
        .onChange(of: videoState.currentFrame) { _, newFrame in
            if livePlaybackPosition?.currentFrame != newFrame {
                livePlaybackPosition = nil
            }
            syncRetainedBridgeClock()
        }
        .onChange(of: videoState.sourceName) { _, _ in
            livePlaybackPosition = nil
            syncRetainedBridgeClock()
        }
        .onDisappear {
            bridgeRenderClock.setConsumer(nil)
        }
    }

    private func syncRetainedBridgeClock(
        position: (currentTime: TimeInterval, currentFrame: Int)? = nil
    ) {
        guard TimelineRenderSpinePolicy.isEnabled,
              TimelineRenderSpinePolicy.retainedPlayheadPresentationProven,
              timelineTotalFrames > 0 else {
            return
        }
        let resolvedPosition = position
            ?? livePlaybackPosition
            ?? (currentTime: videoState.currentTime, currentFrame: videoState.currentFrame)
        bridgeRenderClock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: UInt64(max(0, timelineSubtitlesRevision)),
                totalFrames: max(1, timelineTotalFrames),
                fps: videoState.normalizedFPS,
                segments: [],
                clips: []
            )
        )
        bridgeRenderClock.updateViewport(
            contentOffsetX: playheadScrubLayout.contentOffsetX,
            contentWidth: playheadScrubLayout.contentWidth,
            viewportWidth: waveformWidgetFrame.width,
            fallbackTime: resolvedPosition.currentTime,
            // Same pair as the timeline lanes: past the media end the time is
            // clamped and the frame is not, so the widget must anchor on the
            // frame to stay on the timeline's project frame.
            fallbackFrame: resolvedPosition.currentFrame,
            isPlaying: isPlaying
        )
    }

    private var playbackPositionState: VideoPresentationState {
        guard let livePlaybackPosition else { return videoState }
        var state = videoState
        state.currentTime = livePlaybackPosition.currentTime
        state.currentFrame = max(0, livePlaybackPosition.currentFrame)
        return state
    }

    private func playbackPlayheadBridge(for state: VideoPresentationState) -> TimelinePlayheadBridge {
        let frame = FrameClockSync.clampedFrame(state.currentFrame, totalFrames: timelineTotalFrames)
        let xPosition = waveformWidgetFrame.minX + playheadScrubLayout.viewportX(
            frame: frame,
            totalFrames: timelineTotalFrames
        )
        return TimelinePlayheadBridge(
            xPosition: xPosition,
            topY: playheadBridge.topY,
            bottomY: playheadBridge.bottomY
        )
    }

    private func bridgeView(_ bridge: TimelinePlayheadBridge) -> some View {
        TimelinePlayheadBridgeView(
            xPosition: bridge.xPosition,
            topY: bridge.topY,
            bottomY: bridge.bottomY,
            visualState: currentPlayheadVisualState
        )
    }

    @ViewBuilder
    private func interactiveSliceOverlay(
        positionBridge: TimelinePlayheadBridge,
        positionFrame: Int,
        layout: PlayheadInteractiveSliceLayout
    ) -> some View {
        let targets = playheadSliceTargets(playheadFrame: positionFrame)
        let clipTarget = playheadClipSliceTarget(playheadFrame: positionFrame)
        let beanAnchor = selectionBeanAnchor(targets: targets, clipTarget: clipTarget, playheadFrame: positionFrame)
        // Owner (07-18, log 00:59): boundary "delete" is heal-join only —
        // independent-import seams can never join, yet the red delete
        // detent armed everywhere and then silently no-op'd. The arm now
        // shows only where a join can actually happen (same tolerance as
        // the commit path).
        // The clip index resolves the exact same-source continuation seams
        // once per clip snapshot. A live playhead frame only performs the
        // nearest-frame lookup instead of rescanning all clips and their
        // lineage strings inside the SwiftUI transaction.
        let joinableBoundaryFrame = resolvedClipIndex.nearestMergeEligibleSeamFrame(
            at: positionFrame,
            toleranceFrames: max(
                6,
                FrameTimeQuantizer.frame(
                    for: 0.75,
                    fps: videoState.normalizedFPS,
                    mode: .nearest
                )
            )
        )
        let priorityBoundaryTargets = cutBoundaryDeletePriorityTargets(
            playheadX: positionBridge.xPosition,
            layout: layout
        )
        let priorityBoundaryVisualTargets = priorityBoundaryTargets.filter {
            NLEClipCutBoundaryPriorityVisualPolicy.showsPriorityCopy(
                seamFrame: $0.seamFrame,
                playheadFrame: positionFrame
            )
        }
        ZStack(alignment: .topLeading) {
            PlayheadInteractiveSliceOverlay(
                xPosition: positionBridge.xPosition,
                ovalHandleVisualState: currentPlayheadVisualState,
                ovalHandleCenterY: layout.ovalHandleCenterY,
                ovalHandleTouchHeight: layout.ovalHandleTouchHeight,
                gripRestingCenterY: layout.gripRestingCenterY,
                clipTopY: layout.clipTopY,
                clipBottomY: layout.clipBottomY,
                segmentTopY: layout.segmentTopY,
                segmentBlockHeight: layout.segmentBlockHeight,
                subtitleBottomY: layout.subtitleBottomY,
                externalSliceDragOffsetY: geometricTrackpadSliceOffsetY(layout: layout),
                playheadScrubLayout: playheadScrubLayout,
                timelineTotalFrames: timelineTotalFrames,
                editTarget: sliceEditTarget,
                target: targets?.slice,
                silenceTarget: targets?.silence,
                clipTarget: clipTarget,
                beanAnchor: beanAnchor,
                isPlaying: isPlaying,
                // Owner regression (07-25): the exact-seam playhead (boundary jump)
                // must keep the upward raise live so the boundary delete can arm —
                // see `PlayheadClipSliceAvailabilityPolicy`.
                allowsClipActions: PlayheadClipSliceAvailabilityPolicy.allowsClipActions(
                    hasSplittableClipTarget: clipTarget != nil,
                    hasClipStrictlyUnderPlayhead: hasClipUnderPlayhead(playheadFrame: positionFrame),
                    joinableBoundaryFrame: joinableBoundaryFrame,
                    playheadFrame: positionFrame
                ),
                allowsClipBoundaryDelete: joinableBoundaryFrame != nil,
                allowsSubtitleActions: targets?.slice != nil || targets?.silence != nil,
                onBeginSliceDrag: onBeginSliceDrag,
                onSliceDragActivityChanged: onSliceDragActivityChanged,
                onBeginPlayheadScrub: onBeginPlayheadScrub,
                onPlayheadScrubActivityChanged: onPlayheadScrubActivityChanged,
                onScrubPlayheadFrame: onScrubPlayheadFrame,
                onCommitSlice: { target in
                    requestSubtitleSplit(target.segmentID, target.splitFrame)
                },
                onCommitSilenceAdd: { silenceTarget in
                    requestSilencePlayheadAdd(
                        silenceTarget.silenceSegment,
                        silenceTarget.playheadFrame
                    )
                },
                onCommitClipSlice: { target in
                    requestNLEClipSplit(target.clipID, target.splitFrame)
                },
                onCommitClipBoundaryDelete: {
                    requestNLEClipBoundaryDelete(positionFrame)
                },
                onCommitSubtitleDelete: { segmentID in
                    requestSubtitleDelete(segmentID)
                },
                onCommitSilenceDelete: { silenceTarget in
                    requestSilenceDelete(silenceTarget.silenceSegment)
                },
                onSliceDragOffsetChanged: onSliceDragOffsetChanged,
                onKnobLongPress: onPlayheadKnobLongPress,
                touchExclusionRects: priorityBoundaryTargets.map(\.exclusionRect)
            )

            // The regular clip-rail ✕ remains the source of truth everywhere
            // else. Only the seam exactly under the fixed playhead gets this
            // visual copy above it, so the ✕ stays VISIBLE over the handle
            // without appearing to follow the playhead through a slow scrub.
            // Nearby seams still contribute touch-exclusion rects above; that
            // preserves tap routing without duplicating their paint.
            //
            // Build 664: this copy is paint only. The touch itself falls
            // through the handle's exclusion hole to the clip rail, which owns
            // the whole gesture and splits tap (merge) from drag (timeline).
            // A copy that captured touches here could only ever swallow the
            // drag — it has no timeline gesture of its own to continue into.
            ForEach(priorityBoundaryVisualTargets) { target in
                NLEClipCutBoundaryDeleteControl(
                    seamFrame: target.seamFrame,
                    action: requestNLEClipBoundaryDelete
                )
                .position(target.center)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .zIndex(100)
            }
        }
    }

    /// Owner (07-25, "경계 사이 X를 눌러 합치기가 ... 플레이헤드가 있으면 안
    /// 눌린다"): rects (overlay space) around the clip strip's seam ✕ merge
    /// controls that sit close enough to the playhead for the handle's touch
    /// rectangle to cover them. They are carved out of the handle's content
    /// shape so the tap falls through to the ✕ button; the scrub/slice
    /// gesture everywhere else is untouched. Only merge-eligible seams
    /// (exact same-source continuation) qualify — mirroring where the ✕
    /// actually renders.
    private func cutBoundaryDeletePriorityTargets(
        playheadX: CGFloat,
        layout: PlayheadInteractiveSliceLayout
    ) -> [CutBoundaryDeletePriorityTarget] {
        guard !nleTimelineClips.isEmpty else { return [] }
        let handleHalfWidth = CGFloat(
            PlayheadVisualState.subtitleTrackHandleTouchTargetSize
        ) / 2
        let reach = handleHalfWidth
            + NLEClipCutBoundaryMergeDisplayPolicy.deleteControlHitSize
        return resolvedClipIndex
            .mergeEligibleSeamFrames()
            .compactMap { seamFrame in
                // Build 663: the seam a cut JUST created sits exactly under the
                // fixed-center playhead. Mounting its ✕ copy there (and carving
                // the handle's touch shape for it) made the next grab undo the
                // cut, so the just-created seam gets neither the priority copy
                // nor the exclusion hole until its grace window expires. The
                // clip strip's own ✕ still paints below (disarmed look).
                guard NLEClipCutBoundaryDeleteArmingStore.shared.isDeleteArmed(
                    seamFrame: seamFrame
                ) else { return nil }
                let seamX = waveformWidgetFrame.minX
                    + playheadScrubLayout.viewportX(
                        frame: seamFrame,
                        totalFrames: timelineTotalFrames
                    )
                guard abs(seamX - playheadX) <= reach else { return nil }
                return CutBoundaryDeletePriorityTarget(
                    seamFrame: seamFrame,
                    center: CGPoint(
                        x: seamX,
                        y: layout.clipTopY
                            + NLEClipCutBoundaryMergeDisplayPolicy
                                .deleteControlCenterYOffset
                    ),
                    exclusionRect: NLEClipCutBoundaryMergeDisplayPolicy
                        .deleteControlExclusionRect(
                            seamCenterX: seamX,
                            clipRailTopY: layout.clipTopY
                        )
                )
            }
    }

    /// Anchor for the "초록콩" (green bean): the actionable target of the
    /// current slice-edit mode, with its temporal 50% midpoint for diagnostics.
    /// nil when the mode has nothing actionable at the playhead — the bean
    /// then stays hidden.
    private func selectionBeanAnchor(
        targets: (slice: PlayheadSliceTarget?, silence: PlayheadSilenceTarget?)?,
        clipTarget: PlayheadClipSliceTarget?,
        playheadFrame: Int
    ) -> PlayheadSelectionBeanAnchor? {
        switch sliceEditTarget {
        case .clip:
            // Fall back to the clip under the playhead when the splittable
            // filter rejects it (boundary proximity): the bean stays visible
            // through clip diamonds; the split commit still requires a
            // splittable target.
            let anchorClipID = clipTarget?.clipID
                ?? resolvedClipIndex.syncedClipID(at: playheadFrame)
            guard let anchorClipID,
                  let clip = resolvedClipIndex.clip(id: anchorClipID) else {
                return nil
            }
            return PlayheadSelectionBeanAnchor(
                targetKind: .clip,
                midpointFrame: PlayheadSelectionBeanPolicy.midpointFrame(
                    startFrame: clip.timelineStartFrame,
                    endFrame: clip.timelineEndFrame
                )
            )
        case .subtitle:
            let anchorSegment: SubtitleSegment?
            if let sliceTarget = targets?.slice {
                anchorSegment = resolvedSubtitleIndex.segment(id: sliceTarget.segmentID)
            } else if let silenceSegment = targets?.silence?.silenceSegment {
                anchorSegment = silenceSegment
            } else {
                // Split viability goes nil within minimumSideFrames of each
                // boundary; anchoring visibility to it flickered the bean at
                // every diamond crossing during playback. Anchor to the
                // containing segment instead — the split commit path still
                // validates through targets.slice.
                anchorSegment = resolvedSubtitleIndex.containingSubtitleSegment(
                    playheadFrame: playheadFrame
                )
            }
            guard let anchorSegment else { return nil }
            let fps = videoState.normalizedFPS
            return PlayheadSelectionBeanAnchor(
                targetKind: .subtitle,
                midpointFrame: PlayheadSelectionBeanPolicy.midpointFrame(
                    startFrame: FrameClockSync.frame(for: anchorSegment.start, fps: fps),
                    endFrame: FrameClockSync.frame(for: anchorSegment.end, fps: fps)
                )
            )
        }
    }

    private func playheadPlacementDiagnostics(
        positionBridge: TimelinePlayheadBridge,
        sliceLayout: PlayheadInteractiveSliceLayout,
        liveProjectedBridge: TimelinePlayheadBridge,
        isLiveProjectionActive: Bool
    ) -> PlayheadPlacementTransactionDiagnostics {
        let dragIntent = PlayheadPlacementTransactionDiagnosticPolicy.dragIntent(
            visualState: currentPlayheadVisualState,
            sliceOffsetY: trackpadSliceVisualOffsetY
        )
        let gripCenterY = SubtitleSegmentSliceGesture.guideResolution(
            restingY: sliceLayout.gripRestingCenterY,
            dragOffsetY: geometricTrackpadSliceOffsetY(layout: sliceLayout),
            clipTopY: sliceLayout.clipTopY,
            clipBottomY: sliceLayout.clipBottomY,
            subtitleTopY: sliceLayout.segmentTopY,
            subtitleBottomY: sliceLayout.subtitleBottomY
        ).centerY
        return PlayheadPlacementTransactionDiagnostics(
            lineX: positionBridge.xPosition,
            handleCenterX: positionBridge.xPosition,
            handleCenterY: sliceLayout.ovalHandleCenterY,
            gripCenterX: positionBridge.xPosition,
            gripCenterY: gripCenterY,
            gripRestingCenterY: sliceLayout.gripRestingCenterY,
            handleTouchCenterY: sliceLayout.ovalHandleCenterY,
            expectedRailMinY: sliceLayout.handleRailMinY,
            expectedRailMaxY: sliceLayout.handleRailMaxY,
            dragIntent: dragIntent,
            visualPositionSource: isLiveProjectionActive
                ? "live_playback_projection"
                : "base_visible_playhead",
            liveProjectionX: liveProjectedBridge.xPosition,
            liveProjectionVisualPositionSuppressed: false
        )
    }

    private func logDetachmentDiagnosticIfNeeded(_ diagnostic: PlayheadOverlayDetachmentDiagnostic) {
        guard diagnostic.isAnomalous,
              lastDetachmentDiagnosticSignature != diagnostic.signature else {
            return
        }
        lastDetachmentDiagnosticSignature = diagnostic.signature
        AutomationLogger.shared.log(
            "playhead_overlay_detachment_detected",
            fields: diagnostic.automationFields
        )
    }

    private func interactiveSliceLayout() -> PlayheadInteractiveSliceLayout {
        PlayheadInteractiveSliceLayout.resolve(
            waveformWidgetFrame: waveformWidgetFrame,
            subtitleSegmentsWidgetFrame: subtitleSegmentsWidgetFrame,
            editorInterfaceSettings: editorInterfaceSettings,
            waveformVerticalScale: waveformVerticalScale,
            editTarget: sliceEditTarget
        )
    }

    /// The two-finger slice offset arrives already carrying the finger-travel
    /// detent (`detentedActionOffsetY`, plateau at the fixed split threshold).
    /// Remap it onto the live band geometry so the knob catches at the band's
    /// true 50% midpoint (owner 2026-07-11) instead of ~35%. The stored
    /// `trackpadSliceVisualOffsetY` and the committed action stay unchanged; only
    /// the rendered knob and its placement diagnostic use this geometric offset.
    private func geometricTrackpadSliceOffsetY(layout: PlayheadInteractiveSliceLayout) -> CGFloat {
        SubtitleSegmentSliceGesture.geometricTwoFingerVisualOffsetY(
            fingerTravelDetentedOffsetY: trackpadSliceVisualOffsetY,
            restingY: layout.gripRestingCenterY,
            clipTopY: layout.clipTopY,
            clipBottomY: layout.clipBottomY,
            subtitleTopY: layout.segmentTopY,
            subtitleBottomY: layout.subtitleBottomY
        )
    }

    private func playheadClipSliceTarget(playheadFrame: Int) -> PlayheadClipSliceTarget? {
        guard !nleTimelineClips.isEmpty else { return nil }
        if let selectedClipID = selectedNLEClipID,
           let clipID = splittableClipID(selectedClipID, playheadFrame: playheadFrame) {
            return PlayheadClipSliceTarget(clipID: clipID, splitFrame: playheadFrame)
        }
        guard let syncedClipID = resolvedClipIndex.syncedClipID(at: playheadFrame),
              let clipID = splittableClipID(syncedClipID, playheadFrame: playheadFrame) else {
            return nil
        }
        return PlayheadClipSliceTarget(clipID: clipID, splitFrame: playheadFrame)
    }

    private func splittableClipID(_ clipID: String, playheadFrame: Int) -> String? {
        resolvedClipIndex.splittableClipID(clipID, at: playheadFrame)
    }

    private func hasClipUnderPlayhead(playheadFrame: Int) -> Bool {
        resolvedClipIndex.hasClipStrictlyContaining(frame: playheadFrame)
    }

    private func playheadSliceTargets(
        playheadFrame: Int
    ) -> (slice: PlayheadSliceTarget?, silence: PlayheadSilenceTarget?)? {
        resolvedSubtitleIndex.targets(playheadFrame: playheadFrame)
    }

    private var resolvedSubtitleIndex: TimelinePlayheadSubtitleIndex {
        subtitleIndexOwner.resolve(
            subtitles: timelineSubtitles,
            revision: timelineSubtitlesRevision,
            fps: videoState.normalizedFPS
        )
    }

    private var resolvedClipIndex: TimelinePlayheadClipIndex {
        clipIndexOwner.resolve(
            clips: nleTimelineClips,
            revision: nleTimelineClipsRevision
        )
    }
}

private struct TimelinePlayheadLocalizedUnifiedOverlayView: View {
    let timeText: String
    let frameText: String
    let activeSubtitleText: String
    let projectFrame: Int
    let totalFrames: Int
    let sourceName: String
    let clampedXPosition: CGFloat
    let viewportWidth: CGFloat
    let rulerHeight: CGFloat
    let isPlaying: Bool
    let placementDiagnostics: PlayheadPlacementTransactionDiagnostics
    let onTapTimeFrame: (() -> Void)?

    @State private var localizedActiveSubtitleText: String?

    var body: some View {
        PlayheadUnifiedOverlayView(
            timeText: timeText,
            frameText: frameText,
            activeSubtitleText: localizedActiveSubtitleText ?? activeSubtitleText,
            projectFrame: projectFrame,
            totalFrames: totalFrames,
            clampedXPosition: clampedXPosition,
            viewportWidth: viewportWidth,
            rulerHeight: rulerHeight,
            isPlaying: isPlaying,
            placementDiagnostics: placementDiagnostics,
            onTapTimeFrame: onTapTimeFrame
        )
        .onReceive(PlaybackActiveSubtitleVisualTransactionBus.publisher) { transaction in
            guard transaction.sourceName == sourceName else { return }
            #if DEBUG
            guard !ActiveSubtitleVisualTransactionDebugPolicy.skips(
                .playhead,
                transaction: transaction
            ) else { return }
            #endif
            if transaction.presentationSource == .playback {
                guard isPlaying else { return }
            }
            if localizedActiveSubtitleText != transaction.activeSubtitleText {
                localizedActiveSubtitleText = transaction.activeSubtitleText
            }
        }
        .onChange(of: sourceName) { _, _ in
            localizedActiveSubtitleText = nil
        }
        .onChange(of: activeSubtitleText) { _, updatedText in
            guard let localizedActiveSubtitleText,
                  localizedActiveSubtitleText != updatedText else {
                return
            }
            self.localizedActiveSubtitleText = nil
        }
        .onChange(of: isPlaying) { _, isPlaying in
            if !isPlaying {
                localizedActiveSubtitleText = nil
            }
        }
    }
}

struct SubtitleEditorKeyboardOverlayModifier: ViewModifier {
    let ignoresKeyboard: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if ignoresKeyboard {
            content.ignoresSafeArea(.keyboard, edges: .bottom)
        } else {
            content
        }
    }
}

nonisolated enum EditorOutsideRectDismissLayoutPolicy {
    /// Four disjoint hit-test rectangles leave the menu itself with no
    /// dismiss view above it. This is more robust than an even-odd SwiftUI
    /// content shape, whose hole could still win hit testing on iPad.
    static func dismissRegions(
        canvasSize: CGSize,
        excludedRect: CGRect
    ) -> [CGRect] {
        dismissRegions(
            canvasSize: canvasSize,
            excludedRects: [excludedRect]
        )
    }

    /// Produces disjoint hit-test rectangles around every interactive hole.
    /// Subtitle split uses two: the popup card and the live touch widget. The
    /// resulting overlay can cancel every other tap without stealing the
    /// widget's single/double-tap and drag arbitration.
    static func dismissRegions(
        canvasSize: CGSize,
        excludedRects: [CGRect]
    ) -> [CGRect] {
        let bounds = CGRect(
            origin: .zero,
            size: CGSize(
                width: max(0, canvasSize.width),
                height: max(0, canvasSize.height)
            )
        )
        guard !bounds.isEmpty else { return [] }

        return excludedRects.reduce(into: [bounds]) { regions, rawExcluded in
            let excluded = rawExcluded.standardized.intersection(bounds)
            guard !excluded.isNull, !excluded.isEmpty else { return }

            regions = regions.flatMap { region in
                let overlap = region.intersection(excluded)
                guard !overlap.isNull, !overlap.isEmpty else { return [region] }
                return [
                    CGRect(
                        x: region.minX,
                        y: region.minY,
                        width: region.width,
                        height: max(0, overlap.minY - region.minY)
                    ),
                    CGRect(
                        x: region.minX,
                        y: overlap.maxY,
                        width: region.width,
                        height: max(0, region.maxY - overlap.maxY)
                    ),
                    CGRect(
                        x: region.minX,
                        y: overlap.minY,
                        width: max(0, overlap.minX - region.minX),
                        height: overlap.height
                    ),
                    CGRect(
                        x: overlap.maxX,
                        y: overlap.minY,
                        width: max(0, region.maxX - overlap.maxX),
                        height: overlap.height
                    )
                ]
                .filter { !$0.isEmpty }
            }
        }
    }
}
