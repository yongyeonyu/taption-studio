import SwiftUI
import Combine
import QuartzCore
import TaptionCoreEngine
import UIKit
import os

struct WaveformPanelView: View, Equatable {
    static func == (lhs: WaveformPanelView, rhs: WaveformPanelView) -> Bool {
        lhs.presentationStore === rhs.presentationStore
            && lhs.clipTrimLivePreviewStore === rhs.clipTrimLivePreviewStore
            && lhs.playTimePublisher === rhs.playTimePublisher
            && lhs.speechCleanupCoordinator === rhs.speechCleanupCoordinator
            && lhs.speechRanges == rhs.speechRanges
            && lhs.isPlayheadSnapped == rhs.isPlayheadSnapped
            && lhs.videoState == rhs.videoState
            && lhs.timelineTotalFrames == rhs.timelineTotalFrames
            && lhs.isPlaying == rhs.isPlaying
            && lhs.followsPlaybackCentered == rhs.followsPlaybackCentered
            && lhs.followsPlayheadClipHighlightDuringPlayback == rhs.followsPlayheadClipHighlightDuringPlayback
            && lhs.playheadVisualState == rhs.playheadVisualState
            && lhs.zoomState == rhs.zoomState
            && lhs.viewportState == rhs.viewportState
            && lhs.activeSubtitleText == rhs.activeSubtitleText
            && lhs.canonicalLaneViewportWidth == rhs.canonicalLaneViewportWidth
            && lhs.verticalScale == rhs.verticalScale
            && lhs.nleTimelineClipsRevision == rhs.nleTimelineClipsRevision
            && lhs.nleTimelineClips.count == rhs.nleTimelineClips.count
            && (lhs.nleTimelineClipsRevision != 0 || lhs.nleTimelineClips == rhs.nleTimelineClips)
            && lhs.nleHiddenClipMarkers == rhs.nleHiddenClipMarkers
            && lhs.timelineFillerState == rhs.timelineFillerState
            && lhs.nleClipTransitions == rhs.nleClipTransitions
            && lhs.nleClipTransitionProjectionKey == rhs.nleClipTransitionProjectionKey
            && lhs.selectedNLEClipTransitionPair == rhs.selectedNLEClipTransitionPair
            && lhs.timelineMarkers == rhs.timelineMarkers
            && lhs.markerSnappingEnabled == rhs.markerSnappingEnabled
            && lhs.markerSnappingStrengthStep == rhs.markerSnappingStrengthStep
            && lhs.cutBoundaries == rhs.cutBoundaries
            && lhs.cutBoundaryEditingEnabled == rhs.cutBoundaryEditingEnabled
            && lhs.selectedNLEClipID == rhs.selectedNLEClipID
    }

    private static let timelineViewportCoordinateSpaceName = "waveform.timeline.viewport"

    /// `TimelineViewportCanvas` moves its content closure by `contentOffsetX`.
    /// The fallback grid already draws ticks in viewport coordinates, so its
    /// viewport-sized surface must cancel that parent movement exactly once.
    /// Loaded waveform and ruler viewport surfaces use the same compensation.
    nonisolated static func fallbackViewportPinnedOffsetX(contentOffsetX: CGFloat) -> CGFloat {
        guard contentOffsetX.isFinite else { return 0 }
        return -contentOffsetX
    }

    @Environment(\.appUILocalization) private var appUILocalization
    @ObservedObject var presentationStore: WaveformPresentationStore
    let clipTrimLivePreviewStore: NLEClipTrimLivePreviewStore
    var speechRanges: [WaveformSpeechRange]
    let isPlayheadSnapped: Bool
    let videoState: VideoPresentationState
    var timelineTotalFrames: Int
    let isPlaying: Bool
    let followsPlaybackCentered: Bool
    var followsPlayheadClipHighlightDuringPlayback = false
    let playheadVisualState: PlayheadVisualState
    let onRequestFrameJump: () -> Void
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let onUserNavigationStarted: () -> Void
    let onPlayheadScrubActivityChanged: (Bool) -> Void
    var onScrubToFrame: ((Int, Bool) -> Void)?
    let activeSubtitleText: String
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    /// Canonical width shared by every detailed timeline lane. Never replace
    /// this with a lane-local GeometryReader width in a composed editor stack.
    var canonicalLaneViewportWidth: CGFloat?
    var verticalScale: CGFloat = 1
    var onClipSliceEditTargetActivated: () -> Void = {}
    var onClipSliceEditTargetFocusedAtFrame: (Int?) -> Void = { _ in }
    var nleTimelineClips: [AISSProjectMappedClip] = []
    /// Where hidden clips collapsed to, in drawn frames (FEAT-027). Empty unless
    /// something is hidden, and empty while a timing preview is showing because
    /// the preview draws a different timeline.
    var nleHiddenClipMarkers: [NLETimelineHiddenMarker] = []
    var onRestoreHiddenNLEClip: (String) -> Void = { _ in }
    var timelineFillerState: TaptionTimelineFillerState = .empty
    var nleTimelineClipsRevision: Int = 0
    var nleClipTransitions: [NLEClipTransition] = []
    var nleClipTransitionProjection: NLEClipTransitionProjection?
    var nleClipTransitionProjectionKey: NLEClipTransitionProjectionKey? = nil
    var selectedNLEClipTransitionPair: NLEClipTransitionPair?
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    var timelineMarkers: [TimelineMarker] = []
    var onCreateTimelineMarker: (_ frame: Int) -> TimelineMarker? = { _ in nil }
    var onEditTimelineMarkerMemo: (_ marker: TimelineMarker) -> Void = { _ in }
    var onDeleteTimelineMarker: (_ marker: TimelineMarker) -> Void = { _ in }
    var onMoveTimelineMarker: (_ marker: TimelineMarker, _ destinationFrame: Int) -> TimelineMarkerMoveResult = { _, _ in .missing }
    var markerSnapCandidateProvider: () -> [SubtitleBoundarySnapCandidate] = { [] }
    var markerSnappingEnabled = true
    var markerSnappingStrengthStep = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    var cutBoundaries: TimelineCutBoundaryCandidateStore = .empty
    var cutBoundaryEditingEnabled = false
    var onCutBoundaryDragEnded: (_ fromFrame: Int, _ toFrame: Int) -> Void = { _, _ in }
    var onCutBoundaryAdd: (_ frame: Int) -> Void = { _ in }
    var onCutBoundaryDelete: (_ frame: Int) -> Void = { _ in }
    var selectedNLEClipID: String?
    var onSelectNLEClip: (String) -> Void = { _ in }
    var onSelectNLEClipForScrub: (String) -> Void = { _ in }
    var onSelectNLEClipTransition: (NLEClipTransitionPair, Int) -> Void = { _, _ in }
    var onRequestNewNLEClipTransition: (NLEClipTransitionPair) -> Void = { _ in }
    var onResizeNLEClipTransition: (NLEClipTransitionPair, Int, Bool) -> Void = { _, _, _ in }
    var onAdjustSelectedNLEClip: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        Int
    ) -> Bool = { _, _, _ in false }
    var onClipTrimLivePreviewEvent:
        (NLEClipTrimLivePreviewEvent) -> Void = { _ in }
    var onCloseSelectedNLEClipPreviousGap: (String) -> Bool = { _ in false }
    var onRequestNLEClipMergeProposal: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        Int?
    ) -> Bool = { _, _ in false }
    /// Owner 349: delete a same-source cut boundary at the given seam frame.
    var onDeleteNLEClipCutBoundary: (Int) -> Void = { _ in }
    /// LAYDRG1205: a held clip body reorders in place. Begin opens the
    /// cancelable reorder session, move publishes a drawn-clip slot, end
    /// commits once (or restores the entry order when cancelled).
    var onBeginNLEClipInPlaceReorder: (String) -> Bool = { _ in false }
    var onMoveNLEClipInPlaceReorder: (String, Int) -> Bool = { _, _ in false }
    var onEndNLEClipInPlaceReorder: (_ cancelled: Bool) -> Void = { _ in }
    /// Owner 2026-07-25 ("컷 길이 조정 자석 스냅"): static magnet targets for a
    /// clip-trim boundary drag (subtitle edges, cut/clip boundaries, VAD, ends
    /// — playhead merged live by the drag session). Called ONCE per drag at
    /// handle touch-down while freezing the trim context; the panel itself has
    /// no subtitle model, so the owner (`ContentViewModel`) supplies them.
    var clipTrimSnapCandidateProvider: () -> [SubtitleBoundarySnapCandidate] = { [] }
    /// WAVJMP1129: live model frame for the waveform drag scrub's anchor.
    var liveScrubAnchorFrame: (() -> Int)? = nil
    /// FEAT-031: cut candidates kept as stripes after the cleanup popup closes.
    var speechCleanupCoordinator: SpeechCleanupCoordinator? = nil
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    // The VAD result remains available to editing policies through the model.
    // Only its waveform bands obey this display choice.
    private var visibleSpeechRanges: [WaveformSpeechRange] {
        editorInterfaceSettings.showsVADRegions ? speechRanges : []
    }
    @StateObject private var nleClipStripBlockCache = NLEClipStripBlockCacheOwner()
    @StateObject private var nleClipStripPresentationCache =
        NLEClipStripPresentationCacheOwner()
    @StateObject private var nleClipAvailabilityCache = NLEClipAvailabilityCacheOwner()
    /// Owner C-2 (remaining): the ruler and waveform now report real
    /// `static_rebuild_count_by_role` numbers instead of `n/a`. The key omits
    /// `contentOffsetX` on purpose — translating the retained page is a
    /// placement update, never a rebuild.
    @State private var rulerStaticRebuildTracker =
        TimelineStaticSurfaceRebuildKeyTracker(role: "ruler")
    @State private var waveformStaticRebuildTracker =
        TimelineStaticSurfaceRebuildKeyTracker(role: "waveform")
    // Owner 2026-07-11 ("클립 경계 그림자 프리뷰"): the selected-clip trim drag's
    // frame-quantized ghost destination (edge + boundary frame), or nil while
    // idle. Rendered as a KPD-147-style shadow; the real clip box never moves.
    @State private var clipTrimGhostPreview: NLEClipTrimGhostPreview?
    // Owner: the loading placeholder must show extraction progress
    // ("Loading waveform… NN%"). Fed by the throttled fraction notifications
    // the extractor posts (~1%/250ms); reset whenever the request changes.
    @State private var loadingWaveformProgressPercent: Int?
    @State private var loadingWaveformProgressRequestID: UUID?
    /// The proven Canvas remains resident underneath Metal after the first
    /// complete GPU frame. It is normally covered by the opaque Metal layer,
    /// but becomes the synchronous visible waveform during paused non-pinch
    /// interactions; the persistent GPU scene stays mounted across every zoom.
    @State private var gpuWaveformReady = false
    private var cache: WaveformLowResolutionCache {
        let sourceCache = trimClock.isIdentity ? presentationStore.state.cache
            : trimProjection.waveform(presentationStore.state.cache, visualFrames: timelineTotalFrames)
        let timelineDuration = WaveformVideoDurationContract.authoritativeDuration(
            totalFrames: timelineTotalFrames,
            fps: videoState.fps,
            fallback: sourceCache.descriptor.duration
        )
        let leadingFrames = timelineFillerState.leading?.frameCount ?? 0
        if leadingFrames > 0 {
            return sourceCache.paddingWithSilence(
                leadingDuration: FrameClockSync.time(
                    for: leadingFrames,
                    fps: videoState.normalizedFPS
                ),
                toDuration: timelineDuration
            )
        }
        return timelineDuration > sourceCache.descriptor.duration
            ? sourceCache.extendingWithSilence(toDuration: timelineDuration)
            : sourceCache.updatingDescriptor(duration: timelineDuration)
    }

    private var authoritativeWaveformDuration: TimeInterval {
        WaveformVideoDurationContract.authoritativeDuration(
            totalFrames: timelineTotalFrames,
            fps: videoState.fps,
            fallback: cache.descriptor.duration
        )
    }

    private var loadState: WaveformLoadState {
        presentationStore.state.loadState
    }

    @Environment(\.nleTrimClock) private var trimClock
    @Environment(\.nleTrimPeaks) private var trimPeaks
    @StateObject private var trimProjection = TrimStripProjection()

    var body: some View {
        visualPanel.renderedPanel
    }

    /// Only the horizontal canvas consumes expanded coordinates. Project,
    /// navigation, subtitle edits and the player continue to use kept frames.
    private var visualPanel: Self {
        let clock = trimClock
        guard !clock.isIdentity else { return self }
        var view = self
        let fps = videoState.normalizedFPS
        view.timelineTotalFrames = timelineTotalFrames + clock.omittedCount
        trimProjection.resolve(
            clock: clock, revision: nleTimelineClipsRevision, clips: nleTimelineClips, fps: fps,
            projection: nleClipTransitionProjection, key: nleClipTransitionProjectionKey)
        view.nleTimelineClips = trimProjection.clips
        view.nleClipTransitionProjection = trimProjection.projection
        view.nleHiddenClipMarkers = nleHiddenClipMarkers.map {
            .init(displayFrame: clock.visual($0.displayFrame), clipIDs: $0.clipIDs)
        }
        view.speechRanges = speechRanges.map {
            WaveformSpeechRange(
                start: Double(clock.visual(FrameClockSync.frame(for: $0.start, fps: fps))) / fps,
                end: Double(clock.visual(FrameClockSync.frame(for: $0.end, fps: fps), end: true)) / fps)
        }
        view.timelineMarkers = timelineMarkers.map { $0.atTrimFrame(clock.visual($0.frame)) }
        view.onCreateTimelineMarker = { frame in
            onCreateTimelineMarker(clock.media(frame)).map { $0.atTrimFrame(clock.visual($0.frame)) }
        }
        view.onEditTimelineMarkerMemo = { marker in
            onEditTimelineMarkerMemo(marker.atTrimFrame(clock.media(marker.frame)))
        }
        view.onMoveTimelineMarker = { marker, frame in
            onMoveTimelineMarker(marker.atTrimFrame(clock.media(marker.frame)), clock.media(frame))
        }
        view.onDeleteTimelineMarker = { marker in
            onDeleteTimelineMarker(marker.atTrimFrame(clock.media(marker.frame)))
        }
        view.cutBoundaries = .init(candidates: cutBoundaries.candidates.map {
            .init(frame: clock.visual($0.frame), kind: $0.kind, origin: $0.origin)
        }, totalFrames: view.timelineTotalFrames)
        view.onCutBoundaryDragEnded = { onCutBoundaryDragEnded(clock.media($0), clock.media($1)) }
        view.onCutBoundaryAdd = { onCutBoundaryAdd(clock.media($0)) }
        view.onCutBoundaryDelete = { onCutBoundaryDelete(clock.media($0)) }
        view.onDeleteNLEClipCutBoundary = { onDeleteNLEClipCutBoundary(clock.media($0)) }
        view.onSelectNLEClipTransition = { onSelectNLEClipTransition($0, clock.media($1)) }
        view.onClipSliceEditTargetFocusedAtFrame = { onClipSliceEditTargetFocusedAtFrame($0.map(clock.media)) }
        if let scrub = onScrubToFrame {
            view.onScrubToFrame = { scrub(clock.media($0), $1) }
        }
        if let anchor = liveScrubAnchorFrame {
            view.liveScrubAnchorFrame = { clock.visual(anchor()) }
        }
        view.markerSnapCandidateProvider = { clock.placing(markerSnapCandidateProvider()) }
        view.clipTrimSnapCandidateProvider = { clock.placing(clipTrimSnapCandidateProvider()) }
        return view
    }

    private var renderedPanel: some View {
        let cache = self.cache
        let loadState = presentationStore.state.loadState
        let waveformRenderIdentity = WaveformPanelRenderIdentity(
            cache: cache,
            loadState: loadState,
            timelineTotalFrames: timelineTotalFrames,
            timelineDuration: authoritativeWaveformDuration,
            paletteIdentity: editorInterfaceSettings.paletteIdentity,
            usesWhiteMode: editorInterfaceSettings.whiteModeEnabled,
            speechRanges: visibleSpeechRanges,
            trimRevision: trimClock.isIdentity ? nil : nleTimelineClipsRevision
        )
        let showsTimelineBlocks = SegmentTimelineLowZoomBlockVisibilityPolicy.showsBlocks(
            zoomPercent: zoomState.displayPercent
        )
        return BorderPanel(title: AppUIStrings.timelinePanelTitle, showsTitle: false, drawsBorder: false) {
            GeometryReader { proxy in
                let totalFrames = max(timelineTotalFrames, 1)
                let rulerHeight = TimelineWaveformPlayheadMetrics.scaledRulerHeight(verticalScale: verticalScale)
                let rulerDividerHeight = TimelineWaveformPlayheadMetrics.rulerDividerHeight
                // ui357-B2: reserve the boundary line's FULL canonical thickness
                // (it is drawn at `interWidgetDividerThickness`, not 1pt) so the
                // subtitle-editor-bottom / timeline-top divider lands exactly on
                // the shared frame boundary instead of overflowing the stack by
                // 1px and reading as an offset double rule.
                let waveformPanelHeight = max(
                    1,
                    proxy.size.height - rulerHeight - rulerDividerHeight
                )
                let nleClipBlocks = nleClipStripBlockCache.blocks(
                    for: nleTimelineClips,
                    totalFrames: totalFrames,
                    selectedClipID: selectedNLEClipID,
                    timelineRevision: nleTimelineClipsRevision,
                    showsBlocks: showsTimelineBlocks
                )
                let clipPresentation =
                    nleClipStripPresentationCache.presentation(
                        canonicalBlocks: nleClipBlocks,
                        timelineRevision: nleTimelineClipsRevision,
                        totalFrames: totalFrames,
                        projection: nleClipTransitionProjection,
                        projectionKey: nleClipTransitionProjectionKey,
                        transitions: nleClipTransitions,
                        selectedClipID: selectedNLEClipID,
                        selectedTransitionPair:
                            selectedNLEClipTransitionPair,
                        isPlaying: isPlaying,
                        showsBlocks: showsTimelineBlocks
                    )
                let displayNLEClipBlocks = clipPresentation.blocks
                let spineClips = clipPresentation.spineClips
                let clipSurfaceVersion = clipPresentation.surfaceVersion
                let clipSurfaceConfig:
                    TimelineClipSurfaceLayerConfig? = {
                        guard !spineClips.isEmpty || !timelineMarkers.isEmpty else {
                            return nil
                        }
                        let traits = UITraitCollection.current
                        return TimelineClipSurfaceLayerConfig(
                            topY: rulerHeight + rulerDividerHeight,
                            height: waveformPanelHeight,
                            // The clip fill is a distinct retained layer below
                            // the waveform.  This vector host owns only the
                            // clip chrome above it (border/title/selection/
                            // trim controls), otherwise an opaque clip fill
                            // would hide the waveform during playback.
                            regularFillColor: UIColor.clear,
                            selectedFillColor: UIColor.clear,
                            regularStrokeColor: UIColor(
                                NLEClipStripVisualStyle.clipBoxStroke
                            ).resolvedColor(with: traits),
                            selectedStrokeColor: UIColor(
                                NLEClipStripVisualStyle
                                    .selectedClipBoxStroke
                            ).resolvedColor(with: traits),
                            textColor: UIColor(
                                NLEClipStripVisualStyle.filenameForeground
                            ).resolvedColor(with: traits),
                            arrowFillColor: UIColor(
                                editorInterfaceSettings.palette.boundaryArrowFill
                            ).resolvedColor(with: traits),
                            arrowStrokeColor: UIColor(
                                editorInterfaceSettings.palette.boundaryArrowStroke
                            ).resolvedColor(with: traits),
                            deleteFillColor: UIColor(
                                editorInterfaceSettings.palette
                                    .destructiveAccent
                            ).resolvedColor(with: traits),
                            deleteStrokeColor:
                                UIColor.white.withAlphaComponent(0.75),
                            fontSize: 9,
                            arrowWidth:
                                BoundaryHandleInteractionTuning
                                    .arrowVisibleWidth,
                            arrowHeight:
                                BoundaryHandleInteractionTuning
                                    .arrowVisibleHeight,
                            arrowInset:
                                BoundaryHandleInteractionTuning
                                    .arrowInteriorInset,
                            displayScale: displayScale,
                            isPlaying: isPlaying,
                            hidesTrimArrowsDuringPreview:
                                clipTrimGhostPreview != nil,
                            suppressedClipID: nil,
                            protectedLeadingClipIDs:
                                clipPresentation.protectedLeadingClipIDs,
                            protectedTrailingClipIDs:
                                clipPresentation.protectedTrailingClipIDs,
                            midlineMarkers: timelineMarkers.map { marker in
                                TimelineClipSurfaceMidlineMarker(
                                    id: marker.id,
                                    frame: FrameClockSync.clampedFrame(
                                        marker.frame,
                                        totalFrames: totalFrames
                                    ),
                                    color: UIColor(
                                        editorInterfaceSettings.palette
                                            .markerFlagAccent(
                                                for: marker.contentKind
                                            )
                                    ).resolvedColor(with: traits),
                                    contentKind: marker.contentKind
                                )
                            }
                        )
                    }()
                let waveformGPUSceneConfiguration:
                    TimelineWaveformGPUSceneConfiguration? = {
                        guard !cache.isEmpty else {
                            return nil
                        }
                        let traits = UITraitCollection.current
                        let palette = editorInterfaceSettings.palette
                        let whiteModeEnabled =
                            editorInterfaceSettings.whiteModeEnabled
                        return TimelineWaveformGPUSceneConfiguration(
                            waveformRevision:
                                waveformRenderIdentity
                                    .contentFingerprint,
                            styleRevision:
                                TimelineWaveformGPUScenePlan
                                    .styleRevision(
                                        accentThemeRawValue:
                                            editorInterfaceSettings
                                                .paletteIdentity,
                                        waveformFloor:
                                            editorInterfaceSettings
                                                .waveformFloor,
                                        waveformHeightScale:
                                            editorInterfaceSettings
                                                .waveformHeightScale,
                                        whiteModeEnabled:
                                            whiteModeEnabled
                                    ),
                            cache: cache,
                            speechRanges: speechRanges,
                            showsSpeechRanges: editorInterfaceSettings.showsVADRegions,
                            topY: rulerHeight + rulerDividerHeight,
                            height: waveformPanelHeight,
                            displayScale: displayScale,
                            waveformFloor:
                                editorInterfaceSettings.waveformFloor,
                            waveformHeightScale:
                                editorInterfaceSettings
                                    .waveformHeightScale,
                            waveformColumnWidthMultiplier:
                                editorInterfaceSettings
                                    .waveformColumnWidthMultiplier,
                            backgroundColor: UIColor(
                                palette.panelBackground
                            ).resolvedColor(with: traits),
                            inactiveWaveformColor: UIColor(
                                palette.inactiveWaveformAccent
                            ).resolvedColor(with: traits),
                            activeWaveformColor: UIColor(
                                palette.waveformAccent
                            ).resolvedColor(with: traits),
                            speechFillColor: UIColor(
                                palette.destructiveAccent.opacity(0.20)
                            ).resolvedColor(with: traits),
                            speechStrokeColor: UIColor(
                                palette.destructiveAccent.opacity(0.55)
                            ).resolvedColor(with: traits),
                            whiteModeEnabled: whiteModeEnabled,
                            followsPlayheadClipHighlightDuringPlayback:
                                followsPlayheadClipHighlightDuringPlayback
                        )
                    }()

                TimelineViewportCanvas(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    zoomState: $zoomState,
                    viewportState: $viewportState,
                    followsPlaybackCentered: followsPlaybackCentered,
                    isActuallyPlaying: isPlaying,
                    // One-finger navigation stays on the frame-exact scrub
                    // overlay below. The shared UIKit pinch recognizer must
                    // remain active across the ruler, waveform and clip rail
                    // so a two-finger gesture beginning on any of them updates
                    // the canonical zoom/viewport transform.
                    allowsPan: false,
                    allowsPinch: true,
                    showsPlayheadMarker: false,
                    showsPlayheadLine: false,
                    playheadVisualState: playheadVisualState,
                    isPlayheadSnapped: isPlayheadSnapped,
                    scrubGesturePriority: .highPriority,
                    scrubTouchExclusionRects: { layout, size in
                        // Owner 2026-09-16: the ruler `?` badge is REMOVED.
                        // No badge rect needs to be carved out of the scrub
                        // overlay anymore — the whole lane is a scrub surface.
                        var rects: [CGRect] = []
                        guard showsTimelineBlocks else { return rects }
                        rects.append(
                            contentsOf: nleClipInteractionScrubExclusionRects(
                                blocks: clipPresentation.blocks,
                                selectedBlock: clipPresentation.selectedBlock,
                                selectedTransitionOverlap:
                                    clipPresentation.selectedTransitionOverlap,
                                selectedTransitionSeamFrame:
                                    clipPresentation.selectedTransitionSeamFrame,
                                transitionOverlaps:
                                    clipPresentation.transitionOverlaps,
                                transitionOverlapIndex:
                                    clipPresentation.transitionOverlapIndex,
                                protectedLeadingClipIDs:
                                    clipPresentation.protectedLeadingClipIDs,
                                protectedTrailingClipIDs:
                                    clipPresentation.protectedTrailingClipIDs,
                                layout: layout,
                                totalFrames: totalFrames,
                                canvasSize: size,
                                widgetTopY: rulerHeight + rulerDividerHeight
                            )
                        )
                        return rects
                    },
                    liveScrubAnchorFrame: liveScrubAnchorFrame,
                    onScrubSurfaceTap: { layout, location, frame in
                        // Cut-boundary editing is always on in shipped builds
                        // and must not swallow the tap (BUG-014).
                        guard location.y < rulerHeight,
                              videoState.duration > 0
                                || videoState.totalFrames > 0 else { return }
                        handleRulerMarkerTap(
                            frame: frame,
                            layout: layout,
                            totalFrames: totalFrames
                        )
                    },
                    onScrubSurfaceHold: { layout, location, frame in
                        guard location.y < rulerHeight,
                              let marker = TimelineRulerMarkerTapPolicy.holdTarget(
                                frame: frame,
                                markers: timelineMarkers,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames
                              ) else { return }
                        AutomationLogger.shared.log(
                            "timeline_marker_ruler_held",
                            fields: [
                                "marker_id": .string(marker.id),
                                "frame": .int(marker.frame)
                            ]
                        )
                        onDeleteTimelineMarker(marker)
                    },
                    onUserNavigationStarted: {
                        onClipSliceEditTargetFocusedAtFrame(nil)
                        onUserNavigationStarted()
                    },
                    onScrubFrame: { frame, finished in
                        onClipSliceEditTargetFocusedAtFrame(frame)
                        onScrubToFrame?(frame, finished)
                    },
                    onPlayheadScrubActivityChanged: onPlayheadScrubActivityChanged,
                    onPlayheadLongPress: nil,
                    scrubSurface: .waveformDrag,
                    activeSubtitleText: activeSubtitleText,
                    diagnosticSurfaceRole: "waveform_panel",
                    usesExpandedTrimFrames: true,
                    canonicalLaneViewportWidth: canonicalLaneViewportWidth,
                    contentInvalidationID: AnyHashable(waveformRenderIdentity),
                    retainedOverlaySurfaceRole:
                        spineClips.isEmpty
                            ? nil
                            : "waveform_clip_overlay",
                    retainedOverlayContentInvalidationID:
                        AnyHashable(clipSurfaceVersion),
                    retainedOverlayContent: {
                        overlayLayout, overlaySize in
                        AnyView(
                            nleClipRetainedOverlay(
                                presentation: clipPresentation,
                                layout: overlayLayout,
                                totalFrames: totalFrames,
                                waveformTopY:
                                    rulerHeight + rulerDividerHeight,
                                waveformHeight: waveformPanelHeight
                            )
                            .frame(
                                width: overlayLayout.contentWidth,
                                height: overlaySize.height,
                                alignment: .topLeading
                            )
                        )
                    },
                    foregroundContent: {
                        foregroundLayout, foregroundSize in
                        // Unscaled, untranslated screen-space slot. Only
                        // chrome belongs here: the trim ghost and the waveform
                        // status label. Anything time-domain must stay in the
                        // retained page so it keeps scaling with zoom.
                        AnyView(
                            ZStack(alignment: .topLeading) {
                                NLEClipTrimLivePreviewOverlay(
                                    store: clipTrimLivePreviewStore,
                                    layout: foregroundLayout,
                                    totalFrames: totalFrames,
                                    waveformTopY:
                                        rulerHeight + rulerDividerHeight,
                                    waveformHeight: waveformPanelHeight,
                                    backgroundColor:
                                        editorInterfaceSettings.palette
                                            .panelBackground,
                                    waveformColor:
                                        editorInterfaceSettings.palette
                                            .waveformAccent
                                )
                                nleClipTrimGhostForeground(
                                    blocks: displayNLEClipBlocks,
                                    layout: foregroundLayout,
                                    totalFrames: totalFrames,
                                    waveformTopY:
                                        rulerHeight + rulerDividerHeight,
                                    waveformHeight: waveformPanelHeight,
                                    canvasSize: foregroundSize
                                )
                                waveformStatusMessageForeground(
                                    layout: foregroundLayout,
                                    waveformTopY:
                                        rulerHeight + rulerDividerHeight,
                                    waveformHeight: waveformPanelHeight
                                )
                                if let speechCleanupCoordinator {
                                    SpeechCleanupTimelineStripesView(
                                        coordinator: speechCleanupCoordinator,
                                        layout: foregroundLayout,
                                        totalFrames: totalFrames,
                                        timelineRevision: nleTimelineClipsRevision,
                                        waveformTopY:
                                            rulerHeight + rulerDividerHeight,
                                        waveformHeight: waveformPanelHeight
                                    )
                                }
                            }
                        )
                    },
                    playTimePublisher: playTimePublisher,
                    spineClips: spineClips,
                    spineDocumentVersion: clipSurfaceVersion,
                    spineClipSurface: clipSurfaceConfig,
                    spineWaveformSurface:
                        waveformGPUSceneConfiguration,
                    onWaveformGPUReadinessChanged: { isReady in
                        guard gpuWaveformReady != isReady else {
                            return
                        }
                        // UIKit callbacks can arrive inside a representable
                        // update. Defer only this one-time readiness handoff;
                        // project-frame presentation itself stays synchronous.
                        DispatchQueue.main.async {
                            gpuWaveformReady = isReady
                        }
                    }
                ) { layout, size in
                    // `TimelineViewportCanvas` sampled capacity and direction
                    // exactly once. The pixels use the immutable page already
                    // handed to their retained UIKit host; there is no second
                    // cache/tracker cadence that can move the raster inside a
                    // different outer clip.
                    let retainedPageResolution =
                        layout.retainedPageResolution
                    let residentViewportCount =
                        retainedPageResolution?.residentViewportCount
                            ?? AdaptiveRetainedPageCapacityPolicy
                                .minimumResidentViewportCount
                    let retainedPixelWindow = retainedPixelWindow(
                        for: layout
                    )
                    let retainedWaveformRenderWindows =
                        retainedPixelWindow.map {
                            WaveformRetainedRenderWindowPolicy
                                .rasterSafeWindows(
                                    pixelWindow: $0,
                                    contentWidth: layout.contentWidth,
                                    duration: authoritativeWaveformDuration,
                                    displayScale: displayScale
                                )
                        } ?? []
                    // Owner ("웨이브폼의 상태를 로그로 확인하게 추가"): joins this
                    // page with the Metal/fallback renderer state into one
                    // bounded `waveform_surface_state` record.
                    let _ = recordWaveformSurfaceState(
                        window: retainedPixelWindow,
                        layout: layout,
                        retainedPageResolution: retainedPageResolution,
                        residentViewportCount: residentViewportCount
                    )
                    // C-2 instrumentation. This closure IS the retained page's
                    // rebuild, so a key change here is exactly one rebuild of
                    // the ruler / waveform surface.
                    let _ = rulerStaticRebuildTracker.recordRebuildIfKeyChanged(
                        TimelineLaneStaticRebuildKey(
                            totalFrames: totalFrames,
                            fps: videoState.fps,
                            contentWidth: layout.contentWidth,
                            viewportWidth: layout.viewportWidth,
                            residentWindow: retainedPixelWindow,
                            contentRevision: 0
                        )
                    )
                    let _ = waveformStaticRebuildTracker.recordRebuildIfKeyChanged(
                        TimelineLaneStaticRebuildKey(
                            totalFrames: totalFrames,
                            fps: videoState.fps,
                            contentWidth: layout.contentWidth,
                            viewportWidth: layout.viewportWidth,
                            residentWindow: retainedPixelWindow,
                            contentRevision:
                                waveformRenderIdentity.contentFingerprint
                        )
                    )
                    // Owner ("UI들이 시작할 때 제대로 show되는지 체크"): one bounded
                    // row per surface per startup / mode transition, so a device
                    // log answers "did the ruler and the waveform actually show
                    // up" in one grep instead of only in a recording.
                    // Call-site audit: the ruler's raster-safe sub-window was
                    // derived twice per body pass — once for the visibility
                    // check and once for the ruler itself. One derivation also
                    // removes the possibility of the check reporting a window
                    // the ruler did not draw.
                    let rulerFrameWindow = rulerRetainedFrameWindow(
                        layout: layout,
                        totalFrames: totalFrames,
                        retainedPixelWindow: retainedPixelWindow
                    )
                    let _ = recordSurfaceVisibilityChecks(
                        layout: layout,
                        totalFrames: totalFrames,
                        rulerHeight: rulerHeight,
                        waveformHeight: waveformPanelHeight,
                        retainedPixelWindow: retainedPixelWindow,
                        retainedWaveformRenderWindows:
                            retainedWaveformRenderWindows,
                        rulerFrameWindow: rulerFrameWindow
                    )
                    VStack(alignment: .leading, spacing: 0) {
                        // EditorPanelBoundaryLayer is the single owner of
                        // the full-width subtitle/video-to-timeline rule.
                        // Drawing the same rule here made only the waveform
                        // side double-thick.
                        rulerLayer(
                            layout: layout,
                            totalFrames: totalFrames,
                            rulerHeight: rulerHeight,
                            dividerHeight: rulerDividerHeight,
                            rulerFrameWindow: rulerFrameWindow
                        )
                        ZStack(alignment: .topLeading) {
                            // Keep clip interaction above the waveform; the
                            // retained clip host and interactive overlay above
                            // still own border, title, selection, and trim
                            // chrome.
                            waveformLayer(
                                layout: layout,
                                totalFrames: totalFrames,
                                waveformHeight: waveformPanelHeight,
                                retainedPixelWindow: retainedPixelWindow,
                                retainedWaveformRenderWindows:
                                    retainedWaveformRenderWindows,
                                usesLegacyWaveform:
                                    TimelineWaveformGPUScenePlan
                                        .shouldKeepLegacyWaveformResident(
                                            isGPUSceneEnabled:
                                                TimelineWaveformGPUScenePolicy
                                                    .isEnabled,
                                            isGPUSceneReady:
                                                gpuWaveformReady,
                                            cacheIsEmpty: cache.isEmpty
                                        )
                            )
                        }
                        .id(waveformRenderIdentity)
                    }
                    .frame(width: layout.contentWidth, height: size.height, alignment: .topLeading)
                    .contentShape(Rectangle())
                }
                .transaction { _ in
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .coordinateSpace(name: Self.timelineViewportCoordinateSpaceName)
            }
        }
        .overlay(alignment: .topLeading) {
            AccessibilitySentinel(
                label: AppUIStrings.timelinePanelTitle,
                value: "\(cache.descriptor.sourcePeakCount) peaks | \(cache.levels.count) cache levels | waveform \(loadState.accessibilityValue) | \(TimelinePlayerSync.accessibilityValue(for: videoState))",
                identifier: "panel.timeline"
            )
        }
        .overlay(alignment: .topTrailing) {
            if let selectedNLEClipID, !isPlaying, clipTrimGhostPreview == nil {
                NLEClipLinkButton(clipID: selectedNLEClipID)
            }
        }
        .onChange(of: videoState.sourceName) { _, _ in
            clipTrimGhostPreview = nil
        }
        .onChange(of: timelineTotalFrames) { _, _ in
            clipTrimGhostPreview = nil
        }
        .onChange(of: selectedNLEClipID) { _, _ in
            // A different clip (or none) selected mid-drag can't keep a stale
            // shadow anchored to the old boundary.
            clipTrimGhostPreview = nil
        }
        .onReceive(loadingWaveformProgressFractionPublisher) { update in
            applyLoadingWaveformProgress(update)
        }
    }

    /// Throttled decode-progress fractions for the loading placeholder.
    /// Fraction posts carry no peaks payload and arrive at most ~4/s, so the
    /// bounded main-queue hops stay far below interaction budgets.
    private var loadingWaveformProgressFractionPublisher: AnyPublisher<(UUID, Double), Never> {
        NotificationCenter.default
            .publisher(for: WaveformAsyncLoadProgressNotification.name)
            .compactMap { notification -> (UUID, Double)? in
                guard let userInfo = notification.userInfo,
                      userInfo[WaveformAsyncLoadProgressNotification.kindKey] as? String
                        == WaveformAsyncLoadProgressNotification.progressFractionKind,
                      let requestID = userInfo[
                        WaveformAsyncLoadProgressNotification.requestIDKey
                      ] as? UUID,
                      let fraction = userInfo[
                        WaveformAsyncLoadProgressNotification.fractionKey
                      ] as? Double else {
                    return nil
                }
                return (requestID, fraction)
            }
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }

    private func retainedPixelWindow(
        for layout: TimelineViewportLayout
    ) -> WaveformRetainedPixelWindow? {
        guard WaveformRetainedRenderWindowPolicy.isEnabled,
              let window = layout.retainedPageResolution?.window else {
            return nil
        }
        return WaveformRetainedPixelWindow(
            startX: window.originX,
            width: window.width
        )
    }

    /// Records this lane's resolved retained page into the shared waveform
    /// surface state.
    ///
    /// This is the only place the page can change, so it is also the only place
    /// a new raster generation can begin. The renderer half of the same record
    /// is written by `TimelineWaveformGPUSceneUIView`; the ledger emits one
    /// joint row, change-gated and sampled at most once a second while a
    /// gesture is in flight, with a hard per-session cap.
    private func recordWaveformSurfaceState(
        window: WaveformRetainedPixelWindow?,
        layout: TimelineViewportLayout,
        retainedPageResolution:
            TimelineRetainedContentLayerResolution?,
        residentViewportCount: CGFloat
    ) {
        guard let window, let retainedPageResolution else { return }
        let now = CACurrentMediaTime()
        if !TimelineWaveformGPUScenePolicy.isEnabled, !cache.isEmpty {
            WaveformSurfaceStateLedger.shared.recordRenderer(
                .fallbackCanvas,
                reason: "retained_page_shipping_owner",
                projectFrame: videoState.currentFrame,
                now: now
            )
        }
        WaveformSurfaceStateLedger.shared.recordRetainedPage(
            originX: window.startX,
            width: window.width,
            residentViewportCount: residentViewportCount,
            direction: retainedPageResolution.refillDirection,
            retainedPageGeneration: retainedPageResolution.generation,
            retainedFrameRange: retainedPageResolution.frameRange,
            contentOffsetX: layout.contentOffsetX,
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth,
            isInteractionActive: BackgroundAnalysisInteractionGate.shared
                .isInteractionActive,
            now: now
        )
        let pinchActive = TimelinePinchSurfaceCoordinator.shared
            .isPinchPresentationActive
        WaveformPresentedFrameTelemetryLedger.shared.recordContentPage(
            WaveformContentPagePresentationTrace(
                ownerRole: "waveform_panel_content",
                ownerID: retainedPageResolution.refillTrackerOwnerID,
                refillDirection: WaveformSurfaceStatePolicy.directionName(
                    retainedPageResolution.refillDirection
                ),
                contentWidth: layout.contentWidth,
                originX: window.startX,
                width: window.width,
                rasterGeneration: WaveformSurfaceStateLedger.shared
                    .snapshot.rasterGeneration,
                totalFrames: max(1, timelineTotalFrames)
            ),
            presentationHeld:
                WaveformRetainedPageSettleHold.isRetainedPageHoldActive(
                    now: now
                ) || pinchActive,
            pinchActive: pinchActive,
            now: now
        )
    }

    /// Startup / mode-transition visibility of this panel's two owned surfaces.
    ///
    /// The ruler and the waveform live in the SAME retained page, so a page that
    /// fails to resolve takes both with it — which is exactly the build-36
    /// "눈금자가 사라짐" report. Reporting them separately is what distinguishes
    /// "the page never materialized" (both `content_ready=false`) from "the
    /// ruler drew nothing on a live page" (ruler false, waveform true).
    private func recordSurfaceVisibilityChecks(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        rulerHeight: CGFloat,
        waveformHeight: CGFloat,
        retainedPixelWindow: WaveformRetainedPixelWindow?,
        retainedWaveformRenderWindows:
            [WaveformRetainedRenderWindow],
        rulerFrameWindow: (startX: CGFloat, width: CGFloat, frameRange: ClosedRange<Int>)?
    ) {
        // A pre-media / pre-geometry body pass has nothing to show yet, and
        // consuming the epoch there would answer a question nobody asked. Wait
        // for the first pass that COULD present.
        guard videoState.duration > 0 || videoState.totalFrames > 0,
              layout.viewportWidth > 1,
              layout.contentWidth > 1 else {
            return
        }
        let ledger = UISurfaceVisibilityCheckLedger.shared
        // Ruler: the frame window the ruler is actually drawing this pass — the
        // caller resolved it once from the presentable page — AND a page narrow
        // enough for one rasterized surface to actually draw it.
        let rulerPageWidth = rulerFrameWindow?.width ?? layout.viewportWidth
        // "Tick content drawn" is a real count, not an assumption: the same pure
        // policy the ruler renders from, asked for the same window.
        let rulerSecondMarkCount = rulerFrameWindow.map { window in
            TimelineRulerTickPolicy.secondMarks(
                visibleFrameRange: window.frameRange,
                fps: videoState.normalizedFPS,
                width: window.width
            ).count
        } ?? 0
        // Owner P0 blind spot (build 36): tick COUNT alone reported
        // `content_ready=true` for a page whose raster surface Core Animation
        // never allocated, i.e. for a strip that presented zero pixels. Content
        // is only ready when a surface that wide can actually be drawn.
        let rulerIsRasterizable = WaveformRetainedRenderWindowPolicy.isRasterSafe(
            width: rulerPageWidth,
            displayScale: displayScale
        )
        ledger.record(
            surface: UISurfaceVisibilityCheckSurface.timelineRuler,
            mounted: true,
            frameWidth: rulerPageWidth,
            frameHeight: rulerHeight,
            contentReady: rulerSecondMarkCount > 0 && rulerIsRasterizable
        )
        // Waveform: an owner is presenting pixels (renderer != none) AND the
        // retained page covers the visible viewport.
        let surfaceState = WaveformSurfaceStateLedger.shared.snapshot
        let coversViewport = retainedPixelWindow.map { window in
            WaveformSurfaceStatePolicy.uncoveredViewportRatio(
                windowOriginX: window.startX,
                windowWidth: window.width,
                contentOffsetX: layout.contentOffsetX,
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth
            ) == 0
        } ?? false
        // `renderer == .none` before the first Metal frame is not a blank while
        // the retained Canvas is resident, which it unconditionally is once
        // peaks exist — so readiness is "an owner can paint AND the page covers
        // the viewport", with the live renderer identity carried by
        // `waveform_surface_state` in the same session.
        let hasPresentingOwner = surfaceState.renderer != .none
            || TimelineWaveformGPUScenePlan.shouldKeepLegacyWaveformResident(
                isGPUSceneEnabled: TimelineWaveformGPUScenePolicy.isEnabled,
                isGPUSceneReady: gpuWaveformReady,
                cacheIsEmpty: cache.isEmpty
            )
        let retainedRasterPlanReady = retainedPixelWindow.map { window in
            WaveformRetainedRenderWindowPolicy
                .isCompleteRasterSafeTiling(
                    retainedWaveformRenderWindows,
                    of: window,
                    displayScale: displayScale
                )
        } ?? false
        // A ready Metal scene can own visible pixels independently. Shipping
        // keeps Metal disabled for exact synchronous placement, so its retained
        // Canvas must prove that every backing tile is allocatable as well as
        // geometrically covered.
        let retainedRasterRequired =
            TimelineWaveformGPUScenePlan.shouldUseLegacyWaveform(
                isGPUSceneEnabled: TimelineWaveformGPUScenePolicy.isEnabled,
                isGPUSceneReady: gpuWaveformReady,
                cacheIsEmpty: cache.isEmpty
            )
        let maximumWaveformRasterWidth =
            retainedWaveformRenderWindows.map(\.width).max()
        ledger.record(
            surface: UISurfaceVisibilityCheckSurface.timelineWaveform,
            mounted: true,
            frameWidth: maximumWaveformRasterWidth
                ?? retainedPixelWindow?.width
                ?? layout.viewportWidth,
            frameHeight: waveformHeight,
            contentReady: !cache.isEmpty
                && hasPresentingOwner
                && coversViewport
                && (!retainedRasterRequired || retainedRasterPlanReady)
        )
    }

    private func applyLoadingWaveformProgress(_ update: (requestID: UUID, fraction: Double)) {
        guard case .loading(let currentRequestID) = presentationStore.state.loadState,
              currentRequestID == update.requestID else {
            return
        }
        let percent = min(99, max(0, Int((update.fraction * 100).rounded(.down))))
        if loadingWaveformProgressRequestID != update.requestID {
            loadingWaveformProgressRequestID = update.requestID
        }
        if loadingWaveformProgressPercent != percent {
            loadingWaveformProgressPercent = percent
        }
    }

    private func loadingWaveformMessage(for loadState: WaveformLoadState) -> String {
        guard case .loading(let requestID) = loadState,
              requestID == loadingWaveformProgressRequestID,
              let percent = loadingWaveformProgressPercent else {
            return appUILocalization.text(AppUIStrings.loadingWaveformMessage)
        }
        return appUILocalization.text(
            AppUIStrings.loadingWaveformProgressMessage,
            replacements: ["{percent}": String(percent)]
        )
    }

    /// Legacy Canvas waveform vs the persistent Metal scene. Hoisted out of the
    /// retained content closure so the unscaled foreground resolves the same
    /// placeholder state the retained page does.
    private var usesLegacyWaveformSurface: Bool {
        TimelineWaveformGPUScenePlan.shouldUseLegacyWaveform(
            isGPUSceneEnabled: TimelineWaveformGPUScenePolicy.isEnabled,
            isGPUSceneReady: gpuWaveformReady,
            cacheIsEmpty: cache.isEmpty
        )
    }

    private struct WaveformStatusMessage: Equatable {
        let text: String
        let fontSize: CGFloat
    }

    /// The single owner of "which placeholder sentence is on screen".
    /// `waveformLayer` uses it for the accessibility element inside the
    /// retained page; the foreground uses it for the visible glyphs. Both must
    /// agree, so neither branch may re-derive the condition locally.
    private func waveformStatusMessage() -> WaveformStatusMessage? {
        guard usesLegacyWaveformSurface,
              loadState.isResolvedForPresentation || loadState.isLoading,
              cache.isEmpty else {
            return nil
        }
        if loadState.isLoading {
            return WaveformStatusMessage(
                text: loadingWaveformMessage(for: loadState),
                fontSize: 13
            )
        }
        if loadState.usesFallbackTimeline {
            return WaveformStatusMessage(
                text: appUILocalization.text(AppUIStrings.waveformFallbackMessage),
                fontSize: 13
            )
        }
        return WaveformStatusMessage(
            text: appUILocalization.text(AppUIStrings.emptyWaveformMessage),
            fontSize: 16
        )
    }

    /// Owner report (2026-07-29): the "Loading waveform…" glyphs stretched and
    /// shrank while pinching. The label was laid out viewport-pinned, but it
    /// lived inside the retained page, and that page carries the live pinch
    /// `scaleX` (and the live drag translation) as a CALayer transform which no
    /// layout-time offset can cancel.
    ///
    /// This foreground slot is the canvas's direct foreground — the same one
    /// the clip trim ghost uses. It is a sibling of the retained host, so it
    /// never receives that transform: the glyphs keep a fixed screen-space size
    /// and a fixed viewport position, while the fallback grid underneath keeps
    /// scaling because it IS timeline content. The `{percent}` text still
    /// refreshes through the normal placeholder state updates.
    @ViewBuilder
    private func waveformStatusMessageForeground(
        layout: TimelineViewportLayout,
        waveformTopY: CGFloat,
        waveformHeight: CGFloat
    ) -> some View {
        if let status = waveformStatusMessage() {
            Text(status.text)
                .font(.system(size: status.fontSize, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.faintText)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .frame(width: layout.viewportWidth, height: waveformHeight)
                .offset(
                    x: Self.fallbackViewportPinnedOffsetX(
                        contentOffsetX: layout.contentOffsetX
                    ),
                    y: waveformTopY
                )
                .allowsHitTesting(false)
                // The accessibility element (label + load-state value) stays on
                // the retained placeholder surface; duplicating it here would
                // announce the same sentence twice.
                .accessibilityHidden(true)
        }
    }

    /// The ruler's retained page in the frame domain, derived from the SAME
    /// resident page the waveform uses so both lanes swap together.
    ///
    /// Core Animation rasterizes the ruler's `Canvas` + `drawingGroup`. Once
    /// `AdaptiveRetainedPageCapacityPolicy` grants enough viewports for the
    /// page to pass the raster ceiling, that surface is not allocated at all
    /// and the ruler draws NOTHING — owner P0, build 36. So the ruler takes the
    /// rasterizable sub-window of the shared page: same content-space geometry,
    /// same frame→x transform, just bounded. The retained SwiftUI waveform
    /// below instead preserves the complete page using safe tiles.
    private func handleRulerMarkerTap(
        frame: Int,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) {
        switch TimelineRulerMarkerTapPolicy.action(
            frame: frame,
            markers: timelineMarkers,
            contentWidth: layout.contentWidth,
            totalFrames: totalFrames
        ) {
        case .edit(let marker):
            onEditTimelineMarkerMemo(marker)
        case .add(let frame):
            let snapped = TimelineMarkerPlacementPolicy.snappedFrame(
                requestedFrame: frame,
                candidates: markerSnapCandidateProvider(),
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                enableMagnetSnapping: markerSnappingEnabled,
                magnetSnappingStrengthStep: markerSnappingStrengthStep
            )
            if let marker = onCreateTimelineMarker(snapped) {
                onEditTimelineMarkerMemo(marker)
            }
        }
    }

    private func rulerRetainedFrameWindow(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        retainedPixelWindow: WaveformRetainedPixelWindow?
    ) -> (startX: CGFloat, width: CGFloat, frameRange: ClosedRange<Int>)? {
        guard let retainedPixelWindow else { return nil }
        return WaveformRetainedRenderWindowPolicy.frameWindow(
            pixelWindow: WaveformRetainedRenderWindowPolicy.rasterSafePixelWindow(
                retainedPixelWindow,
                contentOffsetX: layout.contentOffsetX,
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth,
                displayScale: displayScale
            ),
            contentWidth: layout.contentWidth,
            totalFrames: totalFrames
        )
    }

    @ViewBuilder
    private func rulerLayer(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        rulerHeight: CGFloat,
        dividerHeight: CGFloat,
        rulerFrameWindow: (startX: CGFloat, width: CGFloat, frameRange: ClosedRange<Int>)?
    ) -> some View {
        // Empty session (no media loaded): draw no ruler at all — a lone
        // "00:00" tick over the placeholder reads as debris (owner 2026-07-11).
        if videoState.duration <= 0, videoState.totalFrames <= 0 {
            Color.clear
                .frame(width: layout.viewportWidth, height: rulerHeight + dividerHeight)
        } else if let frameWindow = rulerFrameWindow {
            // Retained window: placed in content space so the parent's
            // scroll offset carries it; ticks re-render only when the
            // window slides to a new page, not on every scroll tick.
            VStack(alignment: .leading, spacing: 0) {
                TimelineRulerView(
                    trimClock: trimClock,
                    videoState: videoState,
                    totalFrames: totalFrames,
                    layout: layout,
                    retainedWindow: TimelineRulerRetainedWindow(
                        startX: frameWindow.startX,
                        width: frameWindow.width,
                        frameRange: frameWindow.frameRange
                    ),
                    markers: timelineMarkers,
                    onMarkerAdd: onCreateTimelineMarker,
                    onMarkerTap: onEditTimelineMarkerMemo,
                    onMarkerDelete: onDeleteTimelineMarker,
                    onMarkerMove: onMoveTimelineMarker,
                    markerSnapCandidateProvider: markerSnapCandidateProvider,
                    markerSnappingEnabled: markerSnappingEnabled,
                    markerSnappingStrengthStep: markerSnappingStrengthStep,
                    cutBoundaries: cutBoundaries,
                    cutBoundaryEditingEnabled: cutBoundaryEditingEnabled,
                    onCutBoundaryDragEnded: onCutBoundaryDragEnded,
                    onCutBoundaryAdd: onCutBoundaryAdd,
                    onCutBoundaryDelete: onCutBoundaryDelete
                )
                .frame(width: frameWindow.width, height: rulerHeight)
                DividerLine()
                    .frame(height: dividerHeight)
            }
            .frame(width: frameWindow.width, height: rulerHeight + dividerHeight, alignment: .leading)
            .offset(x: frameWindow.startX)
            .frame(width: layout.contentWidth, height: rulerHeight + dividerHeight, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                TimelineRulerView(
                    trimClock: trimClock,
                    videoState: videoState,
                    totalFrames: totalFrames,
                    layout: layout,
                    markers: timelineMarkers,
                    onMarkerAdd: onCreateTimelineMarker,
                    onMarkerTap: onEditTimelineMarkerMemo,
                    onMarkerDelete: onDeleteTimelineMarker,
                    onMarkerMove: onMoveTimelineMarker,
                    markerSnapCandidateProvider: markerSnapCandidateProvider,
                    markerSnappingEnabled: markerSnappingEnabled,
                    markerSnappingStrengthStep: markerSnappingStrengthStep,
                    cutBoundaries: cutBoundaries,
                    cutBoundaryEditingEnabled: cutBoundaryEditingEnabled,
                    onCutBoundaryDragEnded: onCutBoundaryDragEnded,
                    onCutBoundaryAdd: onCutBoundaryAdd,
                    onCutBoundaryDelete: onCutBoundaryDelete
                )
                .frame(width: layout.viewportWidth, height: rulerHeight)
                DividerLine()
                    .frame(height: dividerHeight)
            }
            .frame(width: layout.viewportWidth, height: rulerHeight + dividerHeight, alignment: .leading)
            // 삭제 금지: zoom/pan 중에도 ruler header는 visible viewport에 고정되어야 한다.
            // 이 보정을 지우면 확대 시 ruler가 content offset에 밀려 사라져 보인다.
            .offset(x: -layout.contentOffsetX)
            .frame(width: layout.contentWidth, height: rulerHeight + dividerHeight, alignment: .leading)
        }
    }

    private func waveformLayer(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        waveformHeight: CGFloat,
        retainedPixelWindow: WaveformRetainedPixelWindow?,
        retainedWaveformRenderWindows:
            [WaveformRetainedRenderWindow],
        usesLegacyWaveform: Bool
    ) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.clear)
            clipTrimGhostArrowOverlay(
                layout: layout,
                totalFrames: totalFrames,
                waveformHeight: waveformHeight
            )
            if !usesLegacyWaveform {
                Color.clear
            } else if !loadState.isResolvedForPresentation && !loadState.isLoading {
                Color.clear
                    .frame(width: layout.viewportWidth, height: waveformHeight)
                    .accessibilityValue(loadState.accessibilityValue)
            } else if cache.isEmpty {
                if loadState.isLoading || loadState.usesFallbackTimeline {
                    // Grid only. The sentence itself is rendered by
                    // `waveformStatusMessageForeground` outside this retained
                    // page so the pinch scaleX can never stretch its glyphs.
                    WaveformFallbackTimelineView(
                        totalFrames: totalFrames,
                        fps: videoState.fps,
                        layout: layout,
                        message: loadState.isLoading
                            ? loadingWaveformMessage(for: loadState)
                            : appUILocalization.text(AppUIStrings.waveformFallbackMessage),
                        messagePlacement: .screenSpaceForeground,
                        // Owner (2026-07-29): no ruler debris across the clip
                        // segments while the waveform is still arriving. The
                        // ruler above keeps the ticks; the permanent no-audio
                        // fallback keeps the grid.
                        drawsGrid: WaveformFallbackTimelineGridPolicy.drawsGrid(
                            isLoading: loadState.isLoading,
                            usesFallbackTimeline: loadState.usesFallbackTimeline
                        )
                    )
                    .frame(width: layout.viewportWidth, height: waveformHeight)
                    .offset(
                        x: Self.fallbackViewportPinnedOffsetX(
                            contentOffsetX: layout.contentOffsetX
                        )
                    )
                    .accessibilityValue(loadState.accessibilityValue)
                } else {
                    // Same split: the placeholder keeps the accessibility
                    // element, the visible glyphs live in the foreground.
                    Color.clear
                        .frame(width: layout.viewportWidth, height: waveformHeight)
                        .offset(x: -layout.contentOffsetX)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            appUILocalization.text(AppUIStrings.emptyWaveformMessage)
                        )
                }
            } else {
                // Waveform geometry is video-timeline geometry. The exact
                // frame-derived video duration is the sole horizontal authority;
                // subtitle extent and independently rounded audio duration are not.
                if let retainedPixelWindow,
                   !retainedWaveformRenderWindows.isEmpty {
                    // Retained window: placed in content space so the parent's
                    // scroll offset carries it. The complete 4-10 viewport
                    // interaction runway remains one synchronously translated
                    // host, but its waveform backing is split below the 8,192px
                    // surface ceiling so high zoom can never allocate a blank
                    // single Canvas.
                    WaveformPlaybackHighlightedDetailView(
                        cache: cache,
                        speechRanges: visibleSpeechRanges,
                        renderWindows: retainedWaveformRenderWindows,
                        waveformDuration: authoritativeWaveformDuration,
                        nleTimelineClips: nleTimelineClips,
                        totalFrames: totalFrames,
                        normalizedFPS: videoState.normalizedFPS,
                        committedCurrentFrame: videoState.currentFrame,
                        sourceName: videoState.sourceName,
                        isPlaying: isPlaying,
                        usesResidentStaticSurface: true,
                        playTimePublisher: playTimePublisher
                    )
                    .frame(
                        width: retainedPixelWindow.width,
                        height: waveformHeight
                    )
                    .offset(x: retainedPixelWindow.startX)
                } else {
                    WaveformPlaybackHighlightedDetailView(
                        cache: cache,
                        speechRanges: visibleSpeechRanges,
                        renderWindows: [
                            WaveformRetainedRenderWindow(
                                startX: 0,
                                width: layout.viewportWidth,
                                timeRange: layout.visibleTimeRange(
                                    duration: authoritativeWaveformDuration
                                )
                            )
                        ],
                        waveformDuration: authoritativeWaveformDuration,
                        nleTimelineClips: nleTimelineClips,
                        totalFrames: totalFrames,
                        normalizedFPS: videoState.normalizedFPS,
                        committedCurrentFrame: videoState.currentFrame,
                        sourceName: videoState.sourceName,
                        isPlaying: isPlaying,
                        usesResidentStaticSurface: false,
                        playTimePublisher: playTimePublisher
                    )
                    .frame(width: layout.viewportWidth, height: waveformHeight)
                    .offset(x: -layout.contentOffsetX)
                }
            }
        }
        .frame(width: layout.contentWidth, height: waveformHeight, alignment: .topLeading)
    }

    /// During clip trim, the waveform is the visual plane in front of the
    /// origin/destination arrows. The transparent trim targets remain in the
    /// retained clip page above this view, so moving the arrows here changes
    /// only pixels, never gesture ownership.
    @ViewBuilder
    private func clipTrimGhostArrowOverlay(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        waveformHeight: CGFloat
    ) -> some View {
        if let ghost = clipTrimGhostPreview,
           let selectedNLEClipID,
           let selectedClip = nleTimelineClips.first(where: {
               $0.id == selectedNLEClipID
           }) {
            let originFrame = ghost.edge == .leading
                ? selectedClip.timelineStartFrame
                : selectedClip.timelineEndFrame
            let originX = NLEClipStripTimelineLayout.contentX(
                forFrame: originFrame,
                totalFrames: max(totalFrames, 1),
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            )
            let destinationX = NLEClipStripTimelineLayout.unclampedContentX(
                forFrame: ghost.boundaryFrame,
                totalFrames: max(totalFrames, 1),
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            )
            let edge: SubtitleBoundaryEdge = ghost.edge == .leading
                ? .start
                : .end
            clipTrimGhostArrow(
                edge: edge,
                color: editorInterfaceSettings.palette.boundaryArrowIdleFill,
                opacity: PlayheadCutBoundaryArrowMetrics.originEchoOpacity
            )
            .position(
                x: TimelineDestinationGuideVisual.pixelAlignedX(
                    originX,
                    displayScale: displayScale
                ),
                y: waveformHeight / 2
            )
            clipTrimGhostArrow(
                edge: edge,
                color: editorInterfaceSettings.palette.boundaryArrowFill,
                opacity: 1
            )
            .position(
                x: TimelineDestinationGuideVisual.pixelAlignedX(
                    destinationX,
                    displayScale: displayScale
                ),
                y: waveformHeight / 2
            )
        }
    }

    private func clipTrimGhostArrow(
        edge: SubtitleBoundaryEdge,
        color: Color,
        opacity: CGFloat
    ) -> some View {
        SubtitleBoundaryArrowShape(edge: edge)
            .fill(color)
            .overlay(
                SubtitleBoundaryArrowShape(edge: edge)
                    .stroke(
                        editorInterfaceSettings.palette.boundaryArrowStroke,
                        lineWidth: 1
                    )
            )
            .frame(
                width: BoundaryHandleInteractionTuning.arrowVisibleWidth,
                height: BoundaryHandleInteractionTuning.arrowVisibleHeight
            )
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Clip artwork and input live in a retained page separate from the
    /// waveform/ruler. Ordinary drag/playback translates both pages from the
    /// same render-clock sample. Pinch hides only this page and replaces it
    /// with `TimelineClipSurfaceHostView`, so the waveform never disappears
    /// and no clip bitmap, filename, arrow or ✕ is stretched.
    private func nleClipRetainedOverlay(
        presentation: NLEClipStripPresentation,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        waveformTopY: CGFloat,
        waveformHeight: CGFloat
    ) -> some View {
        let blocks = presentation.blocks
        let retainedPixelWindow = retainedPixelWindow(for: layout)
        return ZStack(alignment: .topLeading) {
            // Clip boxes render above the waveform drawing but below filename,
            // trim-arrow and seam controls.
            nleClipWidgetSegmentBoxes(
                blocks: blocks,
                layout: layout,
                totalFrames: totalFrames,
                widgetHeight: waveformHeight,
                retainedPixelWindow: retainedPixelWindow,
                usesRetainedVectorBase:
                    TimelineClipSurfaceLayerPolicy.isEnabled
            )
            .allowsHitTesting(false)
            if !trimClock.isIdentity {
                let first = retainedPixelWindow?.startX ?? max(0, -layout.contentOffsetX)
                let last = first + (retainedPixelWindow?.width ?? layout.viewportWidth)
                let scale = layout.contentWidth / CGFloat(max(totalFrames, 1))
                ForEach(trimClock.spans, id: \.id) { span in
                    let left = CGFloat(span.visual.lowerBound) * scale
                    let right = CGFloat(span.visual.upperBound) * scale
                    let visibleStart = max(left, first)
                    let visibleEnd = min(right, last)
                    if visibleEnd - visibleStart > 0.5 {
                        TrimHatch(
                            background: editorInterfaceSettings.palette.panelBackground,
                            ink: editorInterfaceSettings.palette.mutedText,
                            left: left - visibleStart, right: right - visibleStart,
                            peaks: trimProjection.peaks(for: span.id) { trimPeaks($0) }
                        )
                        .frame(width: visibleEnd - visibleStart, height: waveformHeight)
                        .offset(x: visibleStart)
                    }
                }
            }
            nleClipOverlay(
                presentation: presentation,
                layout: layout,
                totalFrames: totalFrames,
                waveformHeight: waveformHeight
            )
        }
        .frame(
            width: layout.contentWidth,
            height: waveformHeight,
            alignment: .topLeading
        )
        .offset(y: waveformTopY)
    }

    /// IMPORTANT!! The trim destination is a live dynamic overlay, not retained page
    /// content. Every boundary input immediately redraws it at the current
    /// project frame; release-only materialization must never make the preview
    /// disappear.
    private func nleClipTrimGhostForeground(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        waveformTopY: CGFloat,
        waveformHeight: CGFloat,
        canvasSize: CGSize
    ) -> AnyView {
        guard let ghost = clipTrimGhostPreview else {
            return AnyView(EmptyView())
        }
        return AnyView(
            nleClipTrimGhostOverlay(
                ghost: ghost,
                blocks: blocks,
                layout: layout,
                totalFrames: totalFrames,
                waveformTopY: waveformTopY,
                waveformHeight: waveformHeight
            )
            .frame(
                width: layout.contentWidth,
                height: canvasSize.height,
                alignment: .topLeading
            )
            .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private func nleClipOverlay(
        presentation: NLEClipStripPresentation,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        waveformHeight: CGFloat
    ) -> some View {
        let blocks = presentation.blocks
        if NLEClipStripPresentationPolicy.showsClipEditing(clipCount: blocks.count) {
            let resolvedTotalFrames = max(totalFrames, 1)
            let availability = nleClipAvailabilityCache.availability(
                for: nleTimelineClips,
                selectedClipID: selectedNLEClipID,
                timelineFPS: videoState.normalizedFPS,
                minimumFrameCount: 1,
                timelineRevision: nleTimelineClipsRevision
            )
            ZStack(alignment: .topLeading) {
                NLEClipStripView(
                    blocks: blocks,
                    transitionByPair: presentation.transitionByPair,
                    transitionOverlaps: presentation.transitionOverlaps,
                    transitionOverlapIndex:
                        presentation.transitionOverlapIndex,
                    cachedSelectedTransitionOverlap:
                        presentation.selectedTransitionOverlap,
                    cachedSelectedTransitionSeamFrame:
                        presentation.selectedTransitionSeamFrame,
                    protectedLeadingClipIDs:
                        presentation.protectedLeadingClipIDs,
                    protectedTrailingClipIDs:
                        presentation.protectedTrailingClipIDs,
                    selectedClipID: presentation.selectedBlock?.id,
                    cachedSelectedBlock: presentation.selectedBlock,
                    selectedTransitionPair: selectedNLEClipTransitionPair,
                    selectedAvailability: availability.selectedAvailability,
                    totalFrames: resolvedTotalFrames,
                    timelineFillerState: timelineFillerState,
                    hiddenMarkers: nleHiddenClipMarkers,
                    onRestoreHiddenClip: onRestoreHiddenNLEClip,
                    layout: layout,
                    viewportState: $viewportState,
                    dragCoordinateSpaceName: Self.timelineViewportCoordinateSpaceName,
                    currentFrame: trimClock.visual(videoState.currentFrame),
                    liveAnchorFrame: liveScrubAnchorFrame,
                    isPlaying: isPlaying,
                    timelineFPS: videoState.normalizedFPS,
                    usesRetainedVectorBase:
                        TimelineClipSurfaceLayerPolicy.isEnabled,
                    trimHandleSurfaceHeight: waveformHeight,
                    onEdgeAutoScrollFrameNudge: { frame, finished in
                        onClipSliceEditTargetFocusedAtFrame(frame)
                        onScrubToFrame?(frame, finished)
                    },
                    onSelectClip: { clipID in
                        onClipSliceEditTargetActivated()
                        onSelectNLEClip(clipID)
                    },
                    onSelectClipForScrub: { clipID in
                        onClipSliceEditTargetActivated()
                        onSelectNLEClipForScrub(clipID)
                    },
                    onSelectClipTransition: onSelectNLEClipTransition,
                    onRequestNewClipTransition: onRequestNewNLEClipTransition,
                    onAdjustClip: { edge, direction, frameDelta in
                        onClipSliceEditTargetActivated()
                        return onAdjustSelectedNLEClip(edge, direction, frameDelta)
                    },
                    onClosePreviousGap: { source in
                        onClipSliceEditTargetActivated()
                        return onCloseSelectedNLEClipPreviousGap(source)
                    },
                    onRequestClipMergeProposal: { edge, frameDelta in
                        onClipSliceEditTargetActivated()
                        return onRequestNLEClipMergeProposal(edge, frameDelta)
                    },
                    onClipTrimGhostPreview: { edge, boundaryFrame in
                        if let edge, let boundaryFrame {
                            clipTrimGhostPreview = NLEClipTrimGhostPreview(
                                edge: edge,
                                boundaryFrame: boundaryFrame
                            )
                        } else {
                            clipTrimGhostPreview = nil
                        }
                    },
                    onClipTrimLivePreviewEvent:
                        onClipTrimLivePreviewEvent,
                    resolveClipTrimContext: { clipID, edge in
                        resolveClipTrimInteractionContext(clipID: clipID, edge: edge)
                    },
                    onBeginClipReorder: { clipID in
                        guard onBeginNLEClipInPlaceReorder(clipID) else { return false }
                        onClipSliceEditTargetActivated()
                        return true
                    },
                    onMoveClipReorder: onMoveNLEClipInPlaceReorder,
                    onEndClipReorder: onEndNLEClipInPlaceReorder
                )
                .frame(width: layout.contentWidth, height: waveformHeight)
                .zIndex(1)
            }
            .frame(width: layout.contentWidth, height: waveformHeight, alignment: .topLeading)
            .zIndex(20)
        }
    }

    @ViewBuilder
    private func nleClipWidgetSegmentBoxes(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        widgetHeight: CGFloat,
        retainedPixelWindow: WaveformRetainedPixelWindow?,
        usesRetainedVectorBase: Bool
    ) -> some View {
        if !usesRetainedVectorBase,
           NLEClipStripPresentationPolicy.showsClipEditing(clipCount: blocks.count) {
            let resolvedTotalFrames = max(totalFrames, blocks.map(\.timelineEndFrame).max() ?? 1)
            nleClipSegmentBoxes(
                blocks: blocks,
                totalFrames: resolvedTotalFrames,
                layout: layout,
                widgetHeight: widgetHeight,
                retainedPixelWindow: retainedPixelWindow
            )
        }
    }

    /// rev430 atomic F: resolve the dragged clip's trim availability + source
    /// bounds SYNCHRONOUSLY by `clipID` so `NLEClipStripView` can freeze an
    /// immutable trim context at touch-down. Computed straight off the clip list
    /// with the same fps the panel's `selectedAvailability` and the release
    /// `adjustSelectedNLEClip` commit use, so the ghost lands where release does —
    /// even when the grabbed clip is not the currently selected one, so the arrow
    /// arms on the first drag tick without a selected-state re-render.
    private func resolveClipTrimInteractionContext(
        clipID: String,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> NLEClipTrimInteractionContext? {
        guard let clip = nleTimelineClips.first(where: { $0.id == clipID }),
              let availability = NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: clipID,
                in: nleTimelineClips,
                timelineFPS: videoState.normalizedFPS,
                minimumFrameCount: 1
              ) else {
            return nil
        }
        return NLEClipTrimInteractionContext(
            clipID: clip.id,
            edge: edge,
            timelineStartFrame: clip.timelineStartFrame,
            timelineEndFrame: clip.timelineEndFrame,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrame: clip.sourceEndFrame,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            availability: availability,
            timelineFPS: videoState.normalizedFPS,
            snapCandidates: clipTrimSnapCandidateProvider()
        )
    }

    private func nleClipInteractionScrubExclusionRects(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        selectedBlock: NLEMulticlipTimelinePlanner.ClipStripBlock?,
        selectedTransitionOverlap: NLEClipTransitionOverlap?,
        selectedTransitionSeamFrame: Int?,
        transitionOverlaps: [NLEClipTransitionOverlap],
        transitionOverlapIndex: TimelineIntervalIndex<Int>,
        protectedLeadingClipIDs: Set<String>,
        protectedTrailingClipIDs: Set<String>,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        canvasSize: CGSize,
        widgetTopY: CGFloat
    ) -> [CGRect] {
        guard NLEClipStripPresentationPolicy.showsClipEditing(
            clipCount: blocks.count
        ) else {
            return []
        }
        let resolvedTotalFrames = max(totalFrames, 1)
        guard let visibleRange = NLEClipStripRenderWindow.indexRange(
            blocks: blocks,
            totalFrames: resolvedTotalFrames,
            layout: layout
        ) else {
            return []
        }
        let usesOverviewLOD = NLEClipStripPresentationPolicy.usesOverviewLOD(
            visibleClipCount: visibleRange.count
        )
        let materializedBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
        if usesOverviewLOD {
            materializedBlocks = selectedBlock.map { [$0] } ?? []
        } else {
            materializedBlocks = visibleRange.map { blocks[$0] }
        }
        let hitSize = BoundaryHandleInteractionTuning.touchTargetSize
        let trimHitWidth = SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth
        // The scrub gesture is `.highPriority`, i.e. a blocking TouchView overlay
        // over the whole lane; only touches inside these rects fall through to
        // clip gestures. Match subtitle-segment direct manipulation: the complete
        // clip surface owns select/reorder, and a clear tap still seeks through
        // `NLEClipTapSeekPolicy` in the strip button.
        let hitY = max(0, widgetTopY)
        let availableHeight = max(1, canvasSize.height - hitY)
        var rects: [CGRect] = materializedBlocks.compactMap { clip in
            let geometry = NLEClipStripTimelineLayout.clipGeometry(
                startFrame: clip.timelineStartFrame,
                endFrame: clip.timelineEndFrame,
                totalFrames: resolvedTotalFrames,
                layout: layout
            )
            let hitWidth = NLEClipStripView.interactionWidth(
                visualWidth: geometry.visualWidth,
                isSelected: clip.id == selectedNLEClipID
            )
            let rect = CGRect(
                x: geometry.centerX + layout.contentOffsetX - hitWidth / 2,
                y: hitY,
                width: hitWidth,
                height: availableHeight
            )
            guard rect.maxX >= 0,
                  rect.minX <= canvasSize.width,
                  rect.maxY >= 0,
                  rect.minY <= canvasSize.height else {
                return nil
            }
            return rect
        }

        // The high-priority scrub overlay must also pass through every applied
        // bowtie that the strip actually materializes. Restrict this to the
        // visible overlap index; overview LOD draws only the selected one.
        if !usesOverviewLOD {
            let visibleFrames = SubtitleSegmentRenderWindow
                .visibleFrameRangeWithViewportPadding(
                    for: layout,
                    totalFrames: resolvedTotalFrames
                )
            if let range = transitionOverlapIndex.candidateIndexRange(
                overlapping: visibleFrames
            ) {
                for sortedIndex in range {
                    guard let overlapIndex = transitionOverlapIndex.interval(
                        atSortedIndex: sortedIndex
                    )?.id,
                        transitionOverlaps.indices.contains(overlapIndex)
                    else { continue }
                    let overlap = transitionOverlaps[overlapIndex]
                    guard overlap.timelineEndFrame >= visibleFrames.lowerBound,
                          overlap.timelineStartFrame <= visibleFrames.upperBound,
                          overlap.timelineEndFrame > overlap.timelineStartFrame
                    else { continue }
                    let centerX = NLEClipStripTimelineLayout.contentX(
                        forFrame: overlap.editPointFrame,
                        totalFrames: resolvedTotalFrames,
                        contentWidth: layout.contentWidth,
                        viewportWidth: layout.viewportWidth
                    ) + layout.contentOffsetX
                    let rect = CGRect(
                        x: centerX - hitSize / 2,
                        y: hitY,
                        width: hitSize,
                        height: availableHeight
                    )
                    if rect.maxX >= 0,
                       rect.minX <= canvasSize.width {
                        rects.append(rect)
                    }
                }
            }
        }

        // Overview LOD keeps exactly one selected transition control. Punch
        // through the blocking scrub overlay for that same O(1) control so a
        // zoom-out cannot make the active transition popup's owner disappear.
        let selectedTransitionCenterX: CGFloat?
        let selectedTransitionHitWidth: CGFloat
        if let selectedTransitionOverlap {
            let startX = NLEClipStripTimelineLayout.contentX(
                forFrame: selectedTransitionOverlap.timelineStartFrame,
                totalFrames: resolvedTotalFrames,
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            ) + layout.contentOffsetX
            let endX = NLEClipStripTimelineLayout.contentX(
                forFrame: selectedTransitionOverlap.timelineEndFrame,
                totalFrames: resolvedTotalFrames,
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            ) + layout.contentOffsetX
            selectedTransitionCenterX = (startX + endX) / 2
            selectedTransitionHitWidth = max(hitSize, endX - startX)
        } else if let selectedTransitionSeamFrame {
            selectedTransitionCenterX = NLEClipStripTimelineLayout.contentX(
                forFrame: selectedTransitionSeamFrame,
                totalFrames: resolvedTotalFrames,
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            ) + layout.contentOffsetX
            selectedTransitionHitWidth = hitSize
        } else {
            selectedTransitionCenterX = nil
            selectedTransitionHitWidth = 0
        }
        if let selectedTransitionCenterX {
            let rect = CGRect(
                x: selectedTransitionCenterX
                    - selectedTransitionHitWidth / 2,
                y: hitY,
                width: selectedTransitionHitWidth,
                height: availableHeight
            )
            if rect.maxX >= 0,
               rect.minX <= canvasSize.width,
               rect.maxY >= 0,
               rect.minY <= canvasSize.height {
                rects.append(rect)
            }
        }

        guard NLEClipTrimHandlesVisualPolicy.isEnabled else {
            return rects
        }
        // Selected-clip trim arrows need full-panel pass-through columns.
        // These must match the actual handle geometry or the overlay swallows
        // the drag:
        //   1. The UIKit scrub overlay covers ruler + waveform. A finger can land
        //      slightly above the waveform seam while still targeting the visible
        //      clip boundary, so the pass-through must span the FULL panel. Device
        //      traces caught exact edge-X touches at y=46/36.5 while the old column
        //      started at y=47; both were incorrectly captured as scrubs.
        //   2. Only the highlighted clip exposes arrows, so only that clip's
        //      edges may punch holes through the scrub surface.
        //   3. TimelineViewportCanvas mounts this whole content closure with
        //      `.offset(x: layout.contentOffsetX)`. The scrub overlay lives in
        //      viewport coordinates, so clip-edge content X must use the same
        //      additive offset. Subtracting it mirrors the pass-through column
        //      away from the visible arrow and lets the overlay eat the drag.
        var edgeCenterXs: [CGFloat] = []
        edgeCenterXs.reserveCapacity(2)
        for clip in materializedBlocks where clip.id == selectedNLEClipID {
            let protectsLeadingSharedTransitionBoundary =
                protectedLeadingClipIDs.contains(clip.id)
            let protectsTrailingSharedTransitionBoundary =
                protectedTrailingClipIDs.contains(clip.id)
            let geometry = NLEClipStripTimelineLayout.clipGeometry(
                startFrame: clip.timelineStartFrame,
                endFrame: clip.timelineEndFrame,
                totalFrames: resolvedTotalFrames,
                layout: layout
            )
            let leadingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
                edge: .leading,
                boundaryX: geometry.startX + layout.contentOffsetX,
                touchTargetSize: trimHitWidth,
                arrowVisibleWidth:
                    BoundaryHandleInteractionTuning.arrowVisibleWidth,
                visualWidth: geometry.visualWidth,
                protectsSharedTransitionBoundary:
                    protectsLeadingSharedTransitionBoundary
            )
            let trailingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
                edge: .trailing,
                boundaryX: geometry.endX + layout.contentOffsetX,
                touchTargetSize: trimHitWidth,
                arrowVisibleWidth:
                    BoundaryHandleInteractionTuning.arrowVisibleWidth,
                visualWidth: geometry.visualWidth,
                protectsSharedTransitionBoundary:
                    protectsTrailingSharedTransitionBoundary
            )
            edgeCenterXs.append(leadingPlacement.touchTargetCenterX)
            edgeCenterXs.append(trailingPlacement.touchTargetCenterX)
        }
        rects.append(contentsOf: edgeCenterXs.compactMap { centerX in
            let rect = NLEClipTrimScrubExclusionPolicy.edgeColumn(
                centerX: centerX,
                touchTargetWidth: trimHitWidth,
                canvasSize: canvasSize
            )
            guard rect.maxX >= 0,
                  rect.minX <= canvasSize.width,
                  rect.maxY >= 0,
                  rect.minY <= canvasSize.height else {
                return nil
            }
            return rect
        })
        return rects
    }

    // MARK: - Clip-boundary trim ghost (owner 2026-07-11)

    /// The selected-clip trim preview keeps the real clip box fixed and marks
    /// the frame-quantized destination with the same red dashed boundary the
    /// subtitle arrow/diamond moves draw through
    /// `SubtitleBoundarySnapFeedbackView`; both read their color, width and
    /// dash from `TimelineDestinationGuideVisual`. The model commits only on
    /// release, but the guide itself moves on every drag input frame.
    @ViewBuilder
    private func nleClipTrimGhostOverlay(
        ghost: NLEClipTrimGhostPreview,
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        waveformTopY: CGFloat,
        waveformHeight: CGFloat
    ) -> some View {
        let resolvedTotalFrames = max(totalFrames, blocks.map(\.timelineEndFrame).max() ?? 1)
        let guideLineWidth = TimelineDestinationGuideVisual.clipTrimLineWidth(
            displayScale: displayScale
        )
        let ghostX = TimelineDestinationGuideVisual.pixelAlignedX(
            NLEClipStripTimelineLayout.unclampedContentX(
                forFrame: ghost.boundaryFrame,
                totalFrames: resolvedTotalFrames,
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            ),
            displayScale: displayScale,
            lineWidth: guideLineWidth
        )
        let centerY = waveformTopY + waveformHeight / 2

        // The original boundary (where the trim started) stays marked in faint
        // white while the ghost shows the destination, so the drag reads
        // from → to — identical to the KPD-147 arrow ghost.
        if let originFrame = clipTrimGhostOriginFrame(ghost: ghost, blocks: blocks) {
            let originX = TimelineDestinationGuideVisual.pixelAlignedX(
                NLEClipStripTimelineLayout.contentX(
                    forFrame: originFrame,
                    totalFrames: resolvedTotalFrames,
                    contentWidth: layout.contentWidth,
                    viewportWidth: layout.viewportWidth
                ),
                displayScale: displayScale
            )
            Rectangle()
                .fill(
                    editorInterfaceSettings.palette
                        .chromeInk(PlayheadCutBoundaryArrowMetrics.originMarkerOpacity)
                )
                .frame(width: 1, height: waveformHeight)
                .position(x: originX, y: centerY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        // Red dashed destination guide spanning the complete clip/waveform band.
        Path { path in
            path.move(to: CGPoint(x: ghostX, y: waveformTopY))
            path.addLine(to: CGPoint(x: ghostX, y: waveformTopY + waveformHeight))
        }
            .stroke(
                editorInterfaceSettings.palette.destructiveAccent
                    .opacity(TimelineDestinationGuideVisual.strokeOpacity),
                style: StrokeStyle(
                    lineWidth: guideLineWidth,
                    lineCap: .round,
                    dash: TimelineDestinationGuideVisual.dash
                )
            )
            // Keep the shared glow and dash while the clip-only core remains
            // exactly one physical pixel heavier than the subtitle guide.
            .shadow(
                color: editorInterfaceSettings.palette.destructiveAccent
                    .opacity(TimelineDestinationGuideVisual.glowOpacity),
                radius: TimelineDestinationGuideVisual.glowRadius
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        // Ghost echo of the ruler triangle pin at the destination.
        PlayheadCutBoundaryGhostPin()
            .position(x: ghostX, y: max(9, waveformTopY - 14))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The trimmed edge's pre-drag frame (leading = start, trailing = end) of
    /// the currently selected strip block — the ghost's faint white origin.
    private func clipTrimGhostOriginFrame(
        ghost: NLEClipTrimGhostPreview,
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    ) -> Int? {
        guard let selectedBlock = blocks.first(where: { $0.isSelected }) else { return nil }
        return ghost.edge == .leading
            ? selectedBlock.timelineStartFrame
            : selectedBlock.timelineEndFrame
    }

    private func nleClipSegmentBoxes(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        totalFrames: Int,
        layout: TimelineViewportLayout,
        widgetHeight: CGFloat,
        retainedPixelWindow: WaveformRetainedPixelWindow?
    ) -> some View {
        let retainedWindow = retainedPixelWindow.flatMap {
            WaveformRetainedRenderWindowPolicy.frameWindow(
                pixelWindow: $0,
                contentWidth: layout.contentWidth,
                totalFrames: totalFrames
            )
        }
        let renderStartX = retainedWindow?.startX ?? 0
        let renderWidth = retainedWindow?.width ?? layout.contentWidth
        let renderBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
        if let frameRange = retainedWindow?.frameRange {
            renderBlocks = blocks.filter {
                $0.timelineEndFrame >= frameRange.lowerBound
                    && $0.timelineStartFrame <= frameRange.upperBound
            }
        } else {
            renderBlocks = blocks
        }
        return NLEClipSegmentBoxesLayer(
            blocks: renderBlocks,
            totalFrames: totalFrames,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth,
            renderStartX: renderStartX,
            renderWidth: renderWidth,
            usesResidentStaticSurface: retainedWindow != nil,
            widgetHeight: widgetHeight,
            drawsStrokes: true
        )
        .equatable()
        .offset(x: renderStartX)
    }

}

/// Small leaf that redraws only the clip-trim delta. The main waveform remains
/// resident; shortening masks the removed range immediately, while lengthening
/// paints bounded source-domain peaks up to the moving boundary.
private struct NLEClipTrimLivePreviewOverlay: View {
    @ObservedObject var store: NLEClipTrimLivePreviewStore
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let waveformTopY: CGFloat
    let waveformHeight: CGFloat
    let backgroundColor: Color
    let waveformColor: Color

    var body: some View {
        if let preview = store.presentation {
            let transform = TimelineFrameXTransform(
                contentWidth: max(layout.contentWidth, layout.viewportWidth),
                totalFrames: max(1, totalFrames)
            )
            let rawStartX = transform.unclampedContentX(
                forFrame: preview.changedTimelineRange.lowerBound
            ) + layout.contentOffsetX
            let rawEndX = transform.unclampedContentX(
                forFrame: preview.changedTimelineRange.upperBound
            ) + layout.contentOffsetX
            let startX = max(0, min(layout.viewportWidth, rawStartX))
            let endX = max(0, min(layout.viewportWidth, rawEndX))
            let width = max(0, endX - startX)

            if width > 0 {
                ZStack {
                    if !preview.revealsSourceWaveform {
                        TrimHatch(background: backgroundColor, ink: waveformColor,
                                  left: rawStartX - startX, right: rawEndX - startX)
                    }
                    if preview.revealsSourceWaveform {
                        Rectangle().fill(backgroundColor)
                        Canvas { context, size in
                            let peaks = preview.sampledSourcePeaks
                            guard !peaks.isEmpty else { return }
                            let columnWidth = max(
                                1,
                                (size.width / CGFloat(peaks.count)) * 0.72
                            )
                            for (index, peak) in peaks.enumerated() {
                                let normalized = max(0, min(1, CGFloat(peak)))
                                let height = max(1, normalized * size.height * 0.84)
                                let centerX = (
                                    CGFloat(index) + 0.5
                                ) * size.width / CGFloat(peaks.count)
                                let rect = CGRect(
                                    x: centerX - (columnWidth / 2),
                                    y: (size.height - height) / 2,
                                    width: columnWidth,
                                    height: height
                                )
                                context.fill(
                                    Path(roundedRect: rect, cornerRadius: 0.5),
                                    with: .color(waveformColor)
                                )
                            }
                        }
                    }
                }
                .frame(width: width, height: max(1, waveformHeight))
                .offset(x: startX, y: waveformTopY)
                .clipped()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

/// Retained clip segment boxes over the waveform band. Only a four-viewport
/// GPU surface is mounted at high zoom; a full-document Canvas can
/// exceed the device texture limit and drop both the resting and selected
/// outlines. The shared window stays resident across a full viewport drag.
private struct NLEClipSegmentBoxesLayer: View, Equatable {
    let blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    let totalFrames: Int
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let renderStartX: CGFloat
    let renderWidth: CGFloat
    let usesResidentStaticSurface: Bool
    let widgetHeight: CGFloat
    /// The fill lives under the waveform.  Borders are drawn by the vector
    /// chrome host above it so no border can be occluded by a waveform bar.
    let drawsStrokes: Bool
    @Environment(\.displayScale) private var displayScale

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.totalFrames == rhs.totalFrames &&
            lhs.contentWidth == rhs.contentWidth &&
            lhs.viewportWidth == rhs.viewportWidth &&
            lhs.renderStartX == rhs.renderStartX &&
            lhs.renderWidth == rhs.renderWidth &&
            lhs.usesResidentStaticSurface == rhs.usesResidentStaticSurface &&
            lhs.widgetHeight == rhs.widgetHeight &&
            lhs.drawsStrokes == rhs.drawsStrokes &&
            lhs.blocks == rhs.blocks
    }

    var body: some View {
        Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncWaveformCanvas) { context, _ in
            let clipSegmentBorderLineWidth = 1 / max(displayScale, 1)
            var regularFillPath = Path()
            var regularStrokePath = Path()
            var selectedFillPath = Path()
            var selectedStrokePath = Path()

            for block in blocks {
                let startX = NLEClipStripTimelineLayout.contentX(
                    forFrame: block.timelineStartFrame,
                    totalFrames: totalFrames,
                    contentWidth: contentWidth,
                    viewportWidth: viewportWidth
                ) - renderStartX
                let endX = NLEClipStripTimelineLayout.contentX(
                    forFrame: block.timelineEndFrame,
                    totalFrames: totalFrames,
                    contentWidth: contentWidth,
                    viewportWidth: viewportWidth
                ) - renderStartX
                let visualWidth = max(1, endX - startX)
                let strokeLineWidth = clipSegmentBorderLineWidth
                let fillRect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                    NLEClipSegmentBoxesLayout.fullHeightRect(
                        startX: startX,
                        width: visualWidth,
                        widgetHeight: widgetHeight
                    ),
                    displayScale: displayScale
                )
                let strokeRect = fillRect.insetBy(
                    dx: strokeLineWidth / 2,
                    dy: strokeLineWidth / 2
                )
                guard fillRect.width > 0,
                      fillRect.height > 0 else {
                    continue
                }

                if NLEClipSegmentBoxesLayout.surfaceRole(isSelected: block.isSelected) == .selected {
                    selectedFillPath.addRect(fillRect)
                } else {
                    regularFillPath.addRect(fillRect)
                }

                guard drawsStrokes,
                      strokeRect.width > 0,
                      strokeRect.height > 0 else {
                    continue
                }

                if NLEClipSegmentBoxesLayout.surfaceRole(isSelected: block.isSelected) == .selected {
                    selectedStrokePath.addRect(strokeRect)
                } else {
                    regularStrokePath.addRect(strokeRect)
                }
            }

            context.fill(
                regularFillPath,
                with: .color(NLEClipStripVisualStyle.inactiveClipWaveformSurface)
            )
            context.fill(
                selectedFillPath,
                with: .color(NLEClipStripVisualStyle.selectedClipWaveformSurface)
            )
            context.stroke(
                regularStrokePath,
                with: .color(NLEClipStripVisualStyle.clipBoxStroke),
                lineWidth: clipSegmentBorderLineWidth
            )
            context.stroke(
                selectedStrokePath,
                with: .color(NLEClipStripVisualStyle.selectedClipBoxStroke),
                lineWidth: NLEClipStripVisualStyle.selectedClipBoxStrokeLineWidth
            )
        }
        .frame(width: renderWidth, height: widgetHeight, alignment: .topLeading)
        .timelineResidentStaticDrawingGroupIfNeeded(
            usesResidentStaticSurface
                && TimelineRenderPerformanceTuning.usesTimelineClipBoxDrawingGroup
        )
    }
}

nonisolated enum NLEClipSegmentBoxesLayout {
    enum SurfaceRole: Equatable {
        case regular
        case selected
    }

    static func surfaceRole(isSelected: Bool) -> SurfaceRole {
        isSelected ? .selected : .regular
    }

    static func fullHeightRect(
        startX: CGFloat,
        width: CGFloat,
        widgetHeight: CGFloat
    ) -> CGRect {
        CGRect(
            x: startX,
            y: 0,
            width: max(1, width),
            height: max(1, widgetHeight)
        )
    }
}

/// Owner 2026-07-11 ("클립 경계 그림자 프리뷰"): the in-flight selected-clip
/// trim drag's ghost boundary — which edge is being dragged and the
/// frame-quantized destination the shadow is drawn at. `nil` while idle.
private struct NLEClipTrimGhostPreview: Equatable {
    let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    let boundaryFrame: Int
}

@MainActor
final class NLEClipStripBlockCacheOwner: ObservableObject {
    private var cachedSignature: NLEClipStripBlockCacheSignature?
    private var cachedRevisionKey: NLEClipStripBlockCacheRevisionKey?
    private var cachedBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock] = []
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0
    private(set) var signatureMaterializationCount = 0
    /// Owner C-2 (remaining): this cache miss IS the clip strip's static
    /// rebuild — the block geometry the retained clip page rasterizes. Zoom and
    /// pan never reach here (the signature has no viewport term), so the
    /// reported count is rebuilds only.
    private let staticSurfaceLedger = SegmentTimelineStaticSurfaceRebuildLedger.shared

    init() {
        staticSurfaceLedger.registerSurface(role: "clip_strip")
    }

    func blocks(
        for clips: [AISSProjectMappedClip],
        totalFrames: Int,
        selectedClipID: String?,
        timelineRevision: Int? = nil,
        showsBlocks: Bool = true
    ) -> [NLEMulticlipTimelinePlanner.ClipStripBlock] {
        guard showsBlocks else { return [] }
        if let timelineRevision {
            let revisionKey = NLEClipStripBlockCacheRevisionKey(
                timelineRevision: timelineRevision,
                totalFrames: totalFrames,
                selectedClipID: selectedClipID
            )
            if cachedRevisionKey == revisionKey {
                hitCount &+= 1
                return cachedBlocks
            }
            return rebuild(
                clips: clips,
                totalFrames: totalFrames,
                selectedClipID: selectedClipID,
                revisionKey: revisionKey,
                signature: nil
            )
        }
        signatureMaterializationCount &+= 1
        let signature = NLEClipStripBlockCacheSignature(
            clips: clips,
            totalFrames: totalFrames,
            selectedClipID: selectedClipID
        )
        if cachedSignature == signature {
            hitCount &+= 1
            return cachedBlocks
        }
        return rebuild(
            clips: clips,
            totalFrames: totalFrames,
            selectedClipID: selectedClipID,
            revisionKey: nil,
            signature: signature
        )
    }

    private func rebuild(
        clips: [AISSProjectMappedClip],
        totalFrames: Int,
        selectedClipID: String?,
        revisionKey: NLEClipStripBlockCacheRevisionKey?,
        signature: NLEClipStripBlockCacheSignature?
    ) -> [NLEMulticlipTimelinePlanner.ClipStripBlock] {
        let blocks = NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: clips,
            totalFrames: totalFrames,
            selectedClipID: selectedClipID
        )
        cachedSignature = signature
        cachedRevisionKey = revisionKey
        cachedBlocks = blocks
        rebuildCount &+= 1
        staticSurfaceLedger.recordRebuild(role: "clip_strip")
        return blocks
    }

    func reset() {
        cachedSignature = nil
        cachedRevisionKey = nil
        cachedBlocks = []
        hitCount = 0
        rebuildCount = 0
        signatureMaterializationCount = 0
    }
}

private nonisolated struct NLEClipStripBlockCacheRevisionKey: Equatable,
    Sendable {
    let timelineRevision: Int
    let totalFrames: Int
    let selectedClipID: String?
}

private nonisolated struct NLEClipStripBlockCacheSignature: Hashable, Sendable {
    private let totalFrames: Int
    private let selectedClipID: String?
    private let clips: [ClipSignature]

    init(
        clips: [AISSProjectMappedClip],
        totalFrames: Int,
        selectedClipID: String?
    ) {
        self.totalFrames = totalFrames
        self.selectedClipID = selectedClipID
        self.clips = clips.map(ClipSignature.init)
    }

    private nonisolated struct ClipSignature: Hashable, Sendable {
        let id: String
        let timelineTrackID: String
        let timelineTrackType: String
        let timelineTrackOrder: Int
        let order: Int
        let kindRawValue: String
        let displayName: String
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        // Source-identity inputs to `canHealJoin`, so `deletableTrailingBoundary`
        // refreshes when a source-level change (relink, re-analysis, fps) leaves
        // the timeline frames untouched.
        let sourceInstanceID: String
        let sourceURL: URL?
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        let sourceMediaFrameCount: Int
        let fpsMilliframe: Int64

        init(_ clip: AISSProjectMappedClip) {
            id = clip.id
            timelineTrackID = clip.timelineTrackID
            timelineTrackType = clip.timelineTrackType
            timelineTrackOrder = clip.timelineTrackOrder
            order = clip.order
            kindRawValue = clip.kind.rawValue
            displayName = clip.displayName
            timelineStartFrame = clip.timelineStartFrame
            timelineEndFrame = clip.timelineEndFrame
            sourceInstanceID = clip.sourceInstanceID
            sourceURL = clip.sourceURL
            sourceStartFrame = clip.sourceStartFrame
            sourceEndFrame = clip.sourceEndFrame
            sourceMediaFrameCount = clip.sourceMediaFrameCount
            fpsMilliframe = Int64(
                FrameTimeQuantizer.rateCacheKey(fps: clip.fps)
            )
        }
    }
}

/// Document-cadence clip presentation shared by the retained SwiftUI page and
/// the vector host. A playhead-only input now reads this immutable value in
/// O(1) instead of rebuilding transition dictionaries, clip snapshots, hashes,
/// and protected-boundary sets across the whole NLE document.
@MainActor
final class NLEClipStripPresentationCacheOwner: ObservableObject {
    private var cachedKey: NLEClipStripPresentationRevisionKey?
    private var cachedPresentation = NLEClipStripPresentation.empty
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func presentation(
        canonicalBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        timelineRevision: Int,
        totalFrames: Int,
        projection: NLEClipTransitionProjection?,
        projectionKey: NLEClipTransitionProjectionKey?,
        transitions: [NLEClipTransition],
        selectedClipID: String?,
        selectedTransitionPair: NLEClipTransitionPair?,
        isPlaying: Bool,
        showsBlocks: Bool
    ) -> NLEClipStripPresentation {
        guard let projectionKey else {
            return rebuildPresentation(
                canonicalBlocks: canonicalBlocks,
                projection: projection,
                transitions: transitions,
                selectedClipID: selectedClipID,
                selectedTransitionPair: selectedTransitionPair,
                isPlaying: isPlaying,
                showsBlocks: showsBlocks,
                key: nil
            )
        }
        let key = NLEClipStripPresentationRevisionKey(
            timelineRevision: timelineRevision,
            transitionProjectionKey: projectionKey,
            totalFrames: totalFrames,
            selectedClipID: selectedClipID,
            selectedTransitionPair: selectedTransitionPair,
            isPlaying: isPlaying,
            showsBlocks: showsBlocks
        )
        if cachedKey == key {
            hitCount &+= 1
            return cachedPresentation
        }
        return rebuildPresentation(
            canonicalBlocks: canonicalBlocks,
            projection: projection,
            transitions: transitions,
            selectedClipID: selectedClipID,
            selectedTransitionPair: selectedTransitionPair,
            isPlaying: isPlaying,
            showsBlocks: showsBlocks,
            key: key
        )
    }

    private func rebuildPresentation(
        canonicalBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        projection: NLEClipTransitionProjection?,
        transitions: [NLEClipTransition],
        selectedClipID: String?,
        selectedTransitionPair: NLEClipTransitionPair?,
        isPlaying: Bool,
        showsBlocks: Bool,
        key: NLEClipStripPresentationRevisionKey?
    ) -> NLEClipStripPresentation {
        let blocks = NLEClipTransitionStripProjection.blocks(
            canonicalBlocks,
            projection: projection,
            selectedTransitionPair: selectedTransitionPair
        )
        let spineClips = blocks.map { block in
            TimelineSnapshot.Clip(
                id: block.id,
                startFrame: block.timelineStartFrame,
                endFrame: block.timelineEndFrame,
                title: block.displayName,
                isSelected: block.isSelected,
                deletesTrailingBoundary: block.deletableTrailingBoundary
            )
        }
        let transitionByPair = Dictionary(
            transitions.map { ($0.pair, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        let transitionOverlaps = (projection?.overlaps ?? []).sorted {
            if $0.timelineStartFrame != $1.timelineStartFrame {
                return $0.timelineStartFrame < $1.timelineStartFrame
            }
            return $0.timelineEndFrame < $1.timelineEndFrame
        }
        let transitionOverlapIndex = TimelineIntervalIndex(
            transitionOverlaps.enumerated().map { index, overlap in
                (
                    id: index,
                    start: overlap.timelineStartFrame,
                    end: overlap.timelineEndFrame
                )
            }
        )
        let selectedBlock = selectedClipID.flatMap { selectedClipID in
            blocks.first {
                $0.id == selectedClipID && $0.isSelected
            }
        }
        let selectedTransitionOverlap = selectedTransitionPair.flatMap { pair in
            transitionOverlaps.first { $0.transition.pair == pair }
        }
        let selectedTransitionSeamFrame = selectedTransitionPair.flatMap { pair in
            selectedTransitionOverlap?.editPointFrame
                ?? blocks.first { $0.id == pair.rightClipID }?
                    .timelineStartFrame
        }
        let protectedBoundaryIDs = NLEClipBoundaryProtectionPolicy.resolve(
            blocks: blocks,
            transitions: transitions
        )
        let presentation = NLEClipStripPresentation(
            blocks: blocks,
            spineClips: spineClips,
            surfaceVersion: TimelineClipSurfaceSnapshotVersion.resolve(
                clips: spineClips,
                isPlaying: isPlaying,
                transitionIdentity: key?.transitionProjectionKey
                    .inputFingerprint ?? 0,
                selectedTransitionLeftClipID:
                    selectedTransitionPair?.leftClipID,
                selectedTransitionRightClipID:
                    selectedTransitionPair?.rightClipID
            ),
            transitionByPair: transitionByPair,
            transitionOverlaps: transitionOverlaps,
            transitionOverlapIndex: transitionOverlapIndex,
            selectedBlock: selectedBlock,
            selectedTransitionOverlap: selectedTransitionOverlap,
            selectedTransitionSeamFrame: selectedTransitionSeamFrame,
            protectedLeadingClipIDs: showsBlocks
                ? protectedBoundaryIDs.leading
                : [],
            protectedTrailingClipIDs: showsBlocks
                ? protectedBoundaryIDs.trailing
                : []
        )
        cachedKey = key
        cachedPresentation = presentation
        rebuildCount &+= 1
        return presentation
    }

    func reset() {
        cachedKey = nil
        cachedPresentation = .empty
        hitCount = 0
        rebuildCount = 0
    }
}

nonisolated enum NLEClipBoundaryProtectionPolicy {
    struct Result: Equatable, Sendable {
        let leading: Set<String>
        let trailing: Set<String>
    }

    static func resolve(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        transitions: [NLEClipTransition]
    ) -> Result {
        var leading = Set<String>()
        var trailing = Set<String>()
        if blocks.count > 1 {
            for index in blocks.indices.dropFirst() {
                let left = blocks[blocks.index(before: index)]
                let right = blocks[index]
                guard left.timelineEndFrame == right.timelineStartFrame else {
                    continue
                }
                trailing.insert(left.id)
                leading.insert(right.id)
            }
        }
        for transition in transitions {
            trailing.insert(transition.leftClipID)
            leading.insert(transition.rightClipID)
        }
        return Result(leading: leading, trailing: trailing)
    }
}

struct NLEClipStripPresentation {
    static let empty = NLEClipStripPresentation(
        blocks: [],
        spineClips: [],
        surfaceVersion: 0,
        transitionByPair: [:],
        transitionOverlaps: [],
        transitionOverlapIndex: TimelineIntervalIndex<Int>.empty,
        selectedBlock: nil,
        selectedTransitionOverlap: nil,
        selectedTransitionSeamFrame: nil,
        protectedLeadingClipIDs: [],
        protectedTrailingClipIDs: []
    )

    let blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    let spineClips: [TimelineSnapshot.Clip]
    let surfaceVersion: UInt64
    let transitionByPair: [NLEClipTransitionPair: NLEClipTransition]
    let transitionOverlaps: [NLEClipTransitionOverlap]
    let transitionOverlapIndex: TimelineIntervalIndex<Int>
    let selectedBlock: NLEMulticlipTimelinePlanner.ClipStripBlock?
    let selectedTransitionOverlap: NLEClipTransitionOverlap?
    let selectedTransitionSeamFrame: Int?
    let protectedLeadingClipIDs: Set<String>
    let protectedTrailingClipIDs: Set<String>
}

private nonisolated struct NLEClipStripPresentationRevisionKey: Equatable,
    Sendable {
    let timelineRevision: Int
    let transitionProjectionKey: NLEClipTransitionProjectionKey
    let totalFrames: Int
    let selectedClipID: String?
    let selectedTransitionPair: NLEClipTransitionPair?
    let isPlaying: Bool
    let showsBlocks: Bool
}

@MainActor
final class NLEClipAvailabilityCacheOwner: ObservableObject {
    private var cachedSignature: NLEClipAvailabilityCacheSignature?
    private var cachedRevisionKey: NLEClipAvailabilityCacheRevisionKey?
    private var cachedAvailability = NLEClipAvailabilityCacheResult.empty
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func availability(
        for clips: [AISSProjectMappedClip],
        selectedClipID: String?,
        timelineFPS: Double,
        minimumFrameCount: Int,
        timelineRevision: Int? = nil
    ) -> NLEClipAvailabilityCacheResult {
        if let timelineRevision {
            let revisionKey = NLEClipAvailabilityCacheRevisionKey(
                timelineRevision: timelineRevision,
                selectedClipID: selectedClipID,
                timelineFPS: timelineFPS,
                minimumFrameCount: minimumFrameCount
            )
            if cachedRevisionKey == revisionKey {
                hitCount &+= 1
                return cachedAvailability
            }
            return rebuildAvailability(
                clips: clips,
                selectedClipID: selectedClipID,
                timelineFPS: timelineFPS,
                minimumFrameCount: minimumFrameCount,
                revisionKey: revisionKey,
                signature: nil
            )
        }
        let signature = NLEClipAvailabilityCacheSignature(
            clips: clips,
            selectedClipID: selectedClipID,
            timelineFPS: timelineFPS,
            minimumFrameCount: minimumFrameCount
        )
        if cachedSignature == signature {
            hitCount &+= 1
            return cachedAvailability
        }
        return rebuildAvailability(
            clips: clips,
            selectedClipID: selectedClipID,
            timelineFPS: timelineFPS,
            minimumFrameCount: minimumFrameCount,
            revisionKey: nil,
            signature: signature
        )
    }

    private func rebuildAvailability(
        clips: [AISSProjectMappedClip],
        selectedClipID: String?,
        timelineFPS: Double,
        minimumFrameCount: Int,
        revisionKey: NLEClipAvailabilityCacheRevisionKey?,
        signature: NLEClipAvailabilityCacheSignature?
    ) -> NLEClipAvailabilityCacheResult {
        let selectedAvailability = selectedClipID.flatMap { clipID in
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: clipID,
                in: clips,
                timelineFPS: timelineFPS,
                minimumFrameCount: minimumFrameCount
            )
        }
        let result = NLEClipAvailabilityCacheResult(
            selectedAvailability: selectedAvailability
        )
        cachedSignature = signature
        cachedRevisionKey = revisionKey
        cachedAvailability = result
        rebuildCount &+= 1
        return result
    }

    func reset() {
        cachedSignature = nil
        cachedRevisionKey = nil
        cachedAvailability = .empty
        hitCount = 0
        rebuildCount = 0
    }
}

private nonisolated struct NLEClipAvailabilityCacheRevisionKey: Equatable,
    Sendable {
    let timelineRevision: Int
    let selectedClipID: String?
    let timelineFPSMilliframe: Int64
    let minimumFrameCount: Int

    init(
        timelineRevision: Int,
        selectedClipID: String?,
        timelineFPS: Double,
        minimumFrameCount: Int
    ) {
        self.timelineRevision = timelineRevision
        self.selectedClipID = selectedClipID
        self.timelineFPSMilliframe = Int64(
            (FrameClockSync.normalizeFPS(timelineFPS) * 1_000).rounded()
        )
        self.minimumFrameCount = max(1, minimumFrameCount)
    }
}

nonisolated struct NLEClipAvailabilityCacheResult: Equatable, Sendable {
    static let empty = NLEClipAvailabilityCacheResult(
        selectedAvailability: nil
    )

    let selectedAvailability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability?
}

private nonisolated struct NLEClipAvailabilityCacheSignature: Hashable, Sendable {
    private let selectedClipID: String?
    private let timelineFPSMilliframe: Int64
    private let minimumFrameCount: Int
    private let clips: [ClipSignature]

    init(
        clips: [AISSProjectMappedClip],
        selectedClipID: String?,
        timelineFPS: Double,
        minimumFrameCount: Int
    ) {
        self.selectedClipID = selectedClipID
        self.timelineFPSMilliframe = Self.fpsMilliframe(timelineFPS)
        self.minimumFrameCount = max(1, minimumFrameCount)
        self.clips = clips.map(ClipSignature.init)
    }

    private nonisolated static func fpsMilliframe(_ fps: Double) -> Int64 {
        Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
    }

    private nonisolated struct ClipSignature: Hashable, Sendable {
        let id: String
        let timelineTrackID: String
        let timelineTrackType: String
        let timelineTrackOrder: Int
        let order: Int
        let kindRawValue: String
        let displayName: String
        let sourceURLPath: String
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        let sourceMediaFrameCount: Int
        let fpsMilliframe: Int64

        init(_ clip: AISSProjectMappedClip) {
            id = clip.id
            timelineTrackID = clip.timelineTrackID
            timelineTrackType = clip.timelineTrackType
            timelineTrackOrder = clip.timelineTrackOrder
            order = clip.order
            kindRawValue = clip.kind.rawValue
            displayName = clip.displayName
            sourceURLPath = clip.sourceURL?.standardizedFileURL.path ?? ""
            timelineStartFrame = clip.timelineStartFrame
            timelineEndFrame = clip.timelineEndFrame
            sourceStartFrame = clip.sourceStartFrame
            sourceEndFrame = clip.sourceEndFrame
            sourceMediaFrameCount = clip.sourceMediaFrameCount
            fpsMilliframe = NLEClipAvailabilityCacheSignature.fpsMilliframe(clip.fps)
        }
    }
}

nonisolated struct WaveformPanelViewportRenderIdentity: Hashable, Sendable {
    let renderIdentity: WaveformPanelRenderIdentity
    let viewportWidthPixels: Int64
    let viewportHeightPixels: Int64

    init(
        renderIdentity: WaveformPanelRenderIdentity,
        viewportSize: CGSize,
        displayScale: CGFloat
    ) {
        self.renderIdentity = renderIdentity
        viewportWidthPixels = Self.quantized(viewportSize.width, displayScale: displayScale)
        viewportHeightPixels = Self.quantized(viewportSize.height, displayScale: displayScale)
    }

    private nonisolated static func quantized(_ value: CGFloat, displayScale: CGFloat) -> Int64 {
        guard value.isFinite else { return 0 }
        let resolvedScale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        return Int64((Double(value) * Double(resolvedScale)).rounded())
    }
}

nonisolated struct WaveformPanelRenderIdentity: Hashable, Sendable {
    // Silent waveforms may have identical samples and total width across
    // trims. The retained ruler must still repaint at the new join.
    let trimRevision: Int?
    let sourceID: String
    let durationMicros: Int64
    let fpsMilliframe: Int64
    let sourcePeakCount: Int
    let levelPeakCounts: [Int]
    let contentFingerprint: UInt64
    let loadStateDescription: String
    let timelineTotalFrames: Int
    let timelineDurationMicros: Int64
    /// IMPORTANT!! The accent theme is part of this lane's identity, not just
    /// of its environment. This identity is the ruler/waveform page's
    /// `contentInvalidationID`, so it decides both the SwiftUI `.id()` of the
    /// retained content and `TimelineLiveSurfaceMaterializationIdentity`.
    /// While it stayed palette-blind, a theme change could not re-materialize
    /// the already-rasterized page: `shouldRefreshMaterializedContent` refuses
    /// a refresh whenever the lane is live (playback, scrub, or an armed
    /// `BackgroundAnalysisInteractionGate` — a settings/editor touch arms it),
    /// and every other identity member is constant while the editor is idle.
    /// The ruler therefore kept the OLD palette until the next drag moved
    /// `materializationFrame`, which is exactly the owner's portrait report.
    /// The sibling lanes already carry this: the segment lane through
    /// `SegmentTimelineStaticSurfaceRebuildKey.paletteIdentity`, the Metal
    /// waveform through `TimelineWaveformGPUScenePlan.styleRevision`.
    let paletteIdentity: String
    let usesWhiteMode: Bool
    /// The retained Canvas must refresh when visible VAD bands change, even
    /// while a settings touch keeps the interaction gate active. Reuse the
    /// overlay's complete boundary signature, without changing source peaks
    /// or their revision. Hidden results have no effect on the painted page.
    let speechOverlaySignature: WaveformSpeechOverlayMergeSignature

    init(
        cache: WaveformLowResolutionCache,
        loadState: WaveformLoadState,
        timelineTotalFrames: Int,
        timelineDuration: TimeInterval,
        paletteIdentity: String,
        usesWhiteMode: Bool,
        speechRanges: [WaveformSpeechRange] = [],
        trimRevision: Int? = nil
    ) {
        self.trimRevision = trimRevision
        self.paletteIdentity = paletteIdentity
        self.usesWhiteMode = usesWhiteMode
        speechOverlaySignature = WaveformSpeechOverlayMergeSignature(
            speechRanges: speechRanges,
            fps: cache.descriptor.fps
        )
        sourceID = cache.descriptor.sourceID
        durationMicros = Int64((cache.descriptor.duration * 1_000_000).rounded())
        fpsMilliframe = Int64(
            FrameTimeQuantizer.rateCacheKey(fps: cache.descriptor.fps)
        )
        sourcePeakCount = cache.descriptor.sourcePeakCount
        levelPeakCounts = cache.levels.map(\.peakCount)
        let signpost = PerfSignpost.waveformSignposter.beginAnimationInterval(
            PerfSignpost.WaveformPhase.panelIdentity.signpostName
        )
        contentFingerprint = Self.contentFingerprint(for: cache)
        PerfSignpost.waveformSignposter.endInterval(
            PerfSignpost.WaveformPhase.panelIdentity.signpostName,
            signpost
        )
        self.timelineTotalFrames = max(1, timelineTotalFrames)
        timelineDurationMicros = Int64((max(0, timelineDuration) * 1_000_000).rounded())
        switch loadState {
        case .idle:
            loadStateDescription = "idle"
        case .loading:
            loadStateDescription = "loading"
        case .loaded(_, let peakCount, let cacheLevelCount):
            loadStateDescription = "loaded:\(peakCount):\(cacheLevelCount)"
        case .empty:
            loadStateDescription = "empty"
        case .cancelled:
            loadStateDescription = "cancelled"
        case .failed:
            loadStateDescription = "failed"
        }
    }

    nonisolated static func contentFingerprint(for cache: WaveformLowResolutionCache) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        func mix(_ value: UInt64) {
            hash ^= value
            hash &*= 0x100000001b3
        }

        mix(UInt64(bitPattern: Int64(cache.descriptor.sourcePeakCount)))
        mix(UInt64(bitPattern: Int64(cache.levels.count)))
        for level in cache.levels.prefix(3) {
            mix(UInt64(bitPattern: Int64(level.decimation)))
            mix(UInt64(bitPattern: Int64(level.peakCount)))
            guard !level.peaks.isEmpty else { continue }
            let sampleCount = min(64, level.peaks.count)
            let denominator = max(1, sampleCount - 1)
            let lastIndex = level.peaks.count - 1
            for sampleIndex in 0..<sampleCount {
                let peakIndex = (sampleIndex * lastIndex) / denominator
                let peak = level.peaks[peakIndex]
                mix(UInt64(bitPattern: Int64(peakIndex)))
                mix(UInt64(peak.isFinite ? peak.bitPattern : Float(0).bitPattern))
            }
        }
        return hash
    }
}


/// Leaf host for the playhead-clip waveform highlight. Playback recolors only
/// when the playhead crosses a clip boundary, without rebuilding root clip
/// selection or interaction chrome.
private struct WaveformPlaybackHighlightedDetailView: View {
    let cache: WaveformLowResolutionCache
    let speechRanges: [WaveformSpeechRange]
    let renderWindows: [WaveformRetainedRenderWindow]
    let waveformDuration: TimeInterval
    let nleTimelineClips: [AISSProjectMappedClip]
    let totalFrames: Int
    let normalizedFPS: Double
    let committedCurrentFrame: Int
    let sourceName: String
    let isPlaying: Bool
    let usesResidentStaticSurface: Bool
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>

    @State private var livePlaybackFrame: Int?
    @State private var playbackTickScratch = PlaybackTickScratchBox()

    var body: some View {
        let clipIndex = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: nleTimelineClips)
        let playheadClipRange = playheadClipWaveformRange(
            currentFrame: FrameClockSync.clampedFrame(
                livePlaybackFrame ?? committedCurrentFrame,
                totalFrames: max(totalFrames, 1)
            ),
            clipIndex: clipIndex
        )
        // Contiguous layout is intentional. An offset-only ZStack shrink-wraps
        // to one tile and is then centered inside the full retained page,
        // shifting every tile's time mapping at high zoom. A zero-spacing
        // HStack owns the complete page width in layout space, so tile 0 starts
        // at the page origin and every following tile begins at the exact prior
        // tile end without any presentation correction.
        HStack(alignment: .top, spacing: 0) {
            ForEach(renderWindows.indices, id: \.self) { index in
                let renderWindow = renderWindows[index]
                DetailedWaveformView(
                    cache: cache,
                    speechRanges: speechRanges,
                    visibleRange: renderWindow.timeRange,
                    waveformDuration: waveformDuration,
                    playheadClipRange: playheadClipRange,
                    usesResidentStaticSurface: usesResidentStaticSurface
                )
                .frame(width: renderWindow.width)
            }
        }
        .onReceive(playTimePublisher) { timeInfo in
            let frame = FrameClockSync.clampedFrame(
                timeInfo.currentFrame,
                totalFrames: max(totalFrames, 1)
            )
            guard livePlaybackFrame != frame else { return }
            guard PlaybackTickLeafIsolationPolicy.isEnabled else {
                livePlaybackFrame = frame
                return
            }
            // The live playback frame only drives the clip highlight, so this
            // subtree needs to re-evaluate only at clip crossings.
            if let updateFrame = PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                clampedFrame: frame,
                clipIndex: clipIndex,
                sourceClipCount: nleTimelineClips.count,
                previousClipID: &playbackTickScratch.lastClipID,
                hasStoredFrame: livePlaybackFrame != nil
            ) {
                livePlaybackFrame = updateFrame
            }
        }
        .onChange(of: committedCurrentFrame) { _, newFrame in
            if !isPlaying {
                livePlaybackFrame = nil
            } else if livePlaybackFrame == nil {
                livePlaybackFrame = FrameClockSync.clampedFrame(
                    newFrame,
                    totalFrames: max(totalFrames, 1)
                )
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing {
                livePlaybackFrame = FrameClockSync.clampedFrame(
                    committedCurrentFrame,
                    totalFrames: max(totalFrames, 1)
                )
                playbackTickScratch.reset()
            } else {
                livePlaybackFrame = nil
                playbackTickScratch.reset()
            }
        }
        .onAppear {
            if isPlaying {
                livePlaybackFrame = FrameClockSync.clampedFrame(
                    committedCurrentFrame,
                    totalFrames: max(totalFrames, 1)
                )
            }
        }
        .onChange(of: sourceName) { _, _ in
            livePlaybackFrame = nil
            playbackTickScratch.reset()
        }
        .onChange(of: totalFrames) { _, _ in
            livePlaybackFrame = nil
            playbackTickScratch.reset()
        }
        .onDisappear {
            livePlaybackFrame = nil
            playbackTickScratch.reset()
        }
    }

    private func playheadClipWaveformRange(
        currentFrame: Int,
        clipIndex: NLEMulticlipTimelinePlanner.SyncedClipIndex
    ) -> WaveformClipHighlightRange? {
        guard nleTimelineClips.count > 1,
              let playheadClipID = clipIndex.syncedClipID(at: currentFrame),
              let playheadClip = clipIndex.clip(id: playheadClipID) else {
            return nil
        }
        let start = FrameClockSync.time(for: playheadClip.timelineStartFrame, fps: normalizedFPS)
        let end = FrameClockSync.time(for: playheadClip.timelineEndFrame, fps: normalizedFPS)
        guard end > start else { return nil }
        return WaveformClipHighlightRange(start: start, end: end)
    }
}

private extension TimelineMarker {
    func atTrimFrame(_ position: Int) -> Self {
        .init(id: id, frame: position, label: label, colorHex: colorHex, chapterTitle: chapterTitle, kind: kind)
    }
}

private extension NLETrimClock {
    func placing(_ list: [SubtitleBoundarySnapCandidate]) -> [SubtitleBoundarySnapCandidate] {
        list.map { .init(frame: visual($0.frame), segmentID: $0.segmentID, kind: $0.kind) }
    }
}

/// One projection per edit revision; never rebuild peak buffers on scrub.
@MainActor
private final class TrimStripProjection: ObservableObject {
    private var clock = NLETrimClock.identity
    private var revision: Int?
    private var key: NLEClipTransitionProjectionKey?
    private var fps = 0.0
    private(set) var clips: [AISSProjectMappedClip] = []
    private(set) var projection: NLEClipTransitionProjection?
    private var peaksByID: [String: [Float]] = [:]
    func peaks(for id: String, load: @MainActor @Sendable (String) -> [Float]) -> [Float] {
        if let peaks = peaksByID[id] { return peaks }
        let peaks = load(id)
        if !peaks.isEmpty { peaksByID[id] = peaks }
        return peaks
    }

    private var cached: WaveformLowResolutionCache?
    private var cachedSource: WaveformLowResolutionCache?

    func resolve(clock: NLETrimClock, revision: Int, clips: [AISSProjectMappedClip], fps: Double,
                 projection: NLEClipTransitionProjection?, key: NLEClipTransitionProjectionKey?) {
        guard self.revision != revision || self.clock != clock || self.fps != fps
            || key == nil || self.key != key else { return }
        if self.clock != clock || self.fps != fps || self.revision != revision {
            cached = nil
            cachedSource = nil
            peaksByID.removeAll()
        }
        self.clock = clock
        self.revision = revision
        self.fps = fps
        self.key = key
        self.clips = clips.map {
            NLETimelineDisplay.rebuilt($0, start: clock.visual($0.timelineStartFrame),
                                       end: clock.visual($0.timelineEndFrame, end: true),
                                       order: $0.order, fps: fps)
        }
        self.projection = projection.map { p in
            NLEClipTransitionProjection(
                clips: p.clips.map {
                    .init(clip: $0.clip, timelineStartFrame: clock.visual($0.timelineStartFrame),
                          timelineEndFrame: clock.visual($0.timelineEndFrame, end: true))
                }, overlaps: p.overlaps.map {
                    .init(transition: $0.transition, timelineStartFrame: clock.visual($0.timelineStartFrame),
                          timelineEndFrame: clock.visual($0.timelineEndFrame, end: true),
                          editPointFrame: clock.visual($0.editPointFrame),
                          leftSideFrameCount: $0.leftSideFrameCount, rightSideFrameCount: $0.rightSideFrameCount)
                }, acceptedTransitions: p.acceptedTransitions, unsupportedTransitions: p.unsupportedTransitions,
                rejectedTransitions: p.rejectedTransitions, totalFrames: p.totalFrames + clock.omittedCount)
        }
    }

    func waveform(_ source: WaveformLowResolutionCache, visualFrames: Int) -> WaveformLowResolutionCache {
        guard !clock.isIdentity, !source.isEmpty else { return source }
        if let cached, cachedSource == source { return cached }
        let d = source.descriptor
        // The pre-edit waveform can survive until the compact mix is published.
        // Its samples are already in visual order. Never pad it twice.
        guard fps > 0, abs(d.duration * fps - Double(visualFrames)) > 0.5 else { return source }
        let rate = d.sourcePointsPerSecond / fps
        guard rate.isFinite, rate > 0 else { return source }
        let extra = Double(clock.omittedCount) * rate
        guard extra < Double(Int.max - d.sourcePeakCount) else { return source }
        let levels = source.levels.map { level -> WaveformCacheLevel in
            let scale = rate / Double(max(1, level.decimation))
            var samples: [Float] = []
            var cursor = 0
            for span in clock.spans {
                let stop = min(level.peaks.count, Int((Double(span.frame) * scale).rounded()))
                samples.append(contentsOf: level.peaks[cursor..<stop])
                cursor = stop
                let target = Int((Double(span.visual.upperBound) * scale).rounded())
                samples.append(contentsOf: repeatElement(0, count: max(0, target - samples.count)))
            }
            samples.append(contentsOf: level.peaks[cursor...])
            return WaveformCacheLevel(decimation: level.decimation, peaks: samples)
        }
        let result = WaveformLowResolutionCache(
            descriptor: .init(sourceID: d.sourceID, duration: d.duration + Double(clock.omittedCount) / fps,
                              fps: d.fps, sourcePeakCount: d.sourcePeakCount + Int(extra.rounded()),
                              sourcePointsPerSecond: d.sourcePointsPerSecond),
            levels: levels)
        cached = result
        cachedSource = source
        return result
    }
}

/// Keep the stripe phase attached to the original left edge when panning.
/// Clip the canvas itself to the resident page even for hour-long source spans.
private struct TrimHatch: View {
    let background: Color
    let ink: Color
    var left: CGFloat = 0
    var right: CGFloat? = nil
    var peaks: [Float] = []

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(x: left + 0.75, y: 0, width: max(0, (right ?? size.width) - left - 1.5),
                              height: size.height)
            guard rect.width > 0 else { return }
            let outline = Path(roundedRect: rect, cornerRadius: 4)
            context.clip(to: outline)
            if !peaks.isEmpty {
                let step = rect.width / CGFloat(peaks.count)
                var path = Path()
                for (i, value) in peaks.enumerated() {
                    let x = rect.minX + CGFloat(i) * step
                    if x > size.width || x + step < 0 { continue }
                    let h = max(1, min(1, CGFloat(value)) * size.height * 0.84)
                    path.addRect(CGRect(x: x, y: rect.midY - h/2, width: max(0.7, step * 0.8), height: h))
                }
                context.fill(path, with: .color(ink))
            }
            context.fill(outline, with: .color(background.opacity(0.74)))
            var hatch = Path()
            let first = rect.minX - size.height
            var x = first + max(0, floor((-size.height - first) / 10)) * 10
            while x < min(rect.maxX, size.width) {
                hatch.move(to: CGPoint(x: x, y: size.height))
                hatch.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 10
            }
            context.stroke(hatch, with: .color(ink.opacity(0.40)), lineWidth: 1)
            context.stroke(Path(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), cornerRadius: 4),
                           with: .color(ink.opacity(0.9)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            if rect.width > 26 {
                context.draw(Text(Image(systemName: "trash.slash")).font(.system(size: 15)).foregroundColor(ink),
                             at: CGPoint(x: rect.midX, y: rect.midY))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
