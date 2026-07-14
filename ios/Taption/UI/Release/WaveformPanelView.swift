import SwiftUI
import Combine
import os

struct WaveformPanelView: View {
    private static let timelineViewportCoordinateSpaceName = "waveform.timeline.viewport"
    @Environment(\.appUILocalization) private var appUILocalization
    @ObservedObject var presentationStore: WaveformPresentationStore
    let speechRegionLoadState: WaveformSpeechRegionLoadState
    let speechRegionDisplayProgress: Double
    let speechRanges: [WaveformSpeechRange]
    let isPlayheadSnapped: Bool
    let videoState: VideoPresentationState
    let timelineTotalFrames: Int
    let timelineDuration: TimeInterval
    let isPlaying: Bool
    let followsPlaybackCentered: Bool
    let playheadVisualState: PlayheadVisualState
    let onRequestFrameJump: () -> Void
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let onUserNavigationStarted: () -> Void
    let onPlayheadScrubActivityChanged: (Bool) -> Void
    let onScrubToFrame: ((Int, Bool) -> Void)?
    let activeSubtitleText: String
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    var verticalScale: CGFloat = 1
    var sliceEditTarget: TimelineSliceEditTarget = .clip
    var onClipSliceEditTargetActivated: () -> Void = {}
    var onClipSliceEditTargetFocusedAtFrame: (Int?) -> Void = { _ in }
    var nleTimelineClips: [AISSProjectMappedClip] = []
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    var timelineMarkers: [TimelineMarker] = []
    var cutBoundaries: TimelineCutBoundaryCandidateStore = .empty
    var cutBoundaryEditingEnabled = false
    var onCutBoundaryDragEnded: (_ fromFrame: Int, _ toFrame: Int) -> Void = { _, _ in }
    var onCutBoundaryAdd: (_ frame: Int) -> Void = { _ in }
    var onCutBoundaryDelete: (_ frame: Int) -> Void = { _ in }
    var selectedNLEClipID: String?
    var onSelectNLEClip: (String) -> Void = { _ in }
    var onMoveSelectedNLEClip: (NLEMulticlipTimelinePlanner.ClipMoveDirection) -> Bool = { _ in false }
    var onAdjustSelectedNLEClip: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        Int
    ) -> Bool = { _, _, _ in false }
    var onCloseSelectedNLEClipPreviousGap: (String) -> Bool = { _ in false }
    var onRequestNLEClipMergeProposal: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        Int?
    ) -> Bool = { _, _ in false }
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @State private var livePlaybackFrame: Int?
    @State private var livePlaybackRefreshRevision = 0
    @State private var playbackTickScratch = PlaybackTickScratchBox()
    // Owner 2026-07-11: playhead-line cut-boundary arrows staged interaction
    // (armed → editingPreview → commit through the ruler-pin mutation path).
    @State private var cutBoundaryArrowState = PlayheadCutBoundaryArrowInteractionState.inactive
    @StateObject private var nleClipStripBlockCache = NLEClipStripBlockCacheOwner()
    @StateObject private var nleClipAvailabilityCache = NLEClipAvailabilityCacheOwner()
    // Owner 2026-07-11 ("클립 경계 그림자 프리뷰"): the selected-clip trim drag's
    // frame-quantized ghost destination (edge + boundary frame), or nil while
    // idle. Rendered as a KPD-147-style shadow; the real clip box never moves.
    @State private var clipTrimGhostPreview: NLEClipTrimGhostPreview?

    private var cache: WaveformLowResolutionCache {
        presentationStore.state.cache
    }

    private var loadState: WaveformLoadState {
        presentationStore.state.loadState
    }

    var body: some View {
        let cache = presentationStore.state.cache
        let loadState = presentationStore.state.loadState
        let waveformRenderIdentity = WaveformPanelRenderIdentity(
            cache: cache,
            loadState: loadState,
            timelineTotalFrames: timelineTotalFrames,
            timelineDuration: timelineDuration
        )
        BorderPanel(title: AppUIStrings.timelinePanelTitle, showsTitle: false) {
            GeometryReader { proxy in
                let waveformViewportIdentity = WaveformPanelViewportRenderIdentity(
                    renderIdentity: waveformRenderIdentity,
                    viewportSize: proxy.size,
                    displayScale: displayScale
                )
                let totalFrames = max(timelineTotalFrames, 1)
                let livePlaybackRevision = livePlaybackRefreshRevision
                let rulerHeight = TimelineWaveformPlayheadMetrics.scaledRulerHeight(verticalScale: verticalScale)
                let rulerDividerHeight = TimelineWaveformPlayheadMetrics.rulerDividerHeight
                let waveformPanelHeight = max(1, proxy.size.height - rulerHeight - rulerDividerHeight)
                let waveformPlayheadCenterY = TimelineWaveformPlayheadMetrics.waveformHandleCenterY(
                    canvasHeight: waveformPanelHeight,
                    lineEndY: nil,
                    verticalScale: verticalScale
                ) + rulerHeight + rulerDividerHeight

                TimelineViewportCanvas(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    zoomState: $zoomState,
                    viewportState: $viewportState,
                    followsPlaybackCentered: followsPlaybackCentered,
                    circleY: waveformPlayheadCenterY,
                    allowsPan: false,
                    allowsPinch: false,
                    showsPlayheadMarker: false,
                    playheadVisualState: playheadVisualState,
                    isPlayheadSnapped: isPlayheadSnapped,
                    scrubGesturePriority: .highPriority,
                    scrubTouchExclusionRects: { layout, size in
                        nleClipTrimHandleScrubExclusionRects(
                            layout: layout,
                            totalFrames: totalFrames,
                            canvasSize: size,
                            widgetTopY: rulerHeight + rulerDividerHeight
                        ) + playheadCutBoundaryArrowScrubExclusionRects(
                            layout: layout,
                            totalFrames: totalFrames,
                            canvasSize: size,
                            centerY: waveformPlayheadCenterY
                        ) + cutBoundaryRulerScrubExclusionRects(
                            layout: layout,
                            totalFrames: totalFrames,
                            canvasSize: size,
                            rulerHeight: rulerHeight + rulerDividerHeight
                        )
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
                    onPlayheadLongPress: onRequestFrameJump,
                    activeSubtitleText: activeSubtitleText,
                    diagnosticSurfaceRole: "waveform_panel",
                    contentInvalidationID: AnyHashable(waveformRenderIdentity),
                    playTimePublisher: playTimePublisher
                ) { layout, size in
                    let nleClipBlocks = nleClipStripBlockCache.blocks(
                        for: nleTimelineClips,
                        totalFrames: totalFrames,
                        selectedClipID: selectedNLEClipID
                    )
                    ZStack(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 0) {
                            rulerLayer(
                                layout: layout,
                                totalFrames: totalFrames,
                                rulerHeight: rulerHeight,
                                dividerHeight: rulerDividerHeight
                            )
                            waveformLayer(
                                layout: layout,
                                totalFrames: totalFrames,
                                waveformHeight: waveformPanelHeight,
                                nleClipBlocks: nleClipBlocks
                            )
                            .id(waveformRenderIdentity)
                        }
                        .zIndex(1)

                        // Clip boxes render above the waveform stack (owner
                        // 2026-07-10 "클립 박스 잘 안보이네"): fills stay
                        // translucent, strokes are fully opaque, and the box
                        // is offset below the ruler so borders never cross it.
                        nleClipWidgetSegmentBoxes(
                            blocks: nleClipBlocks,
                            layout: layout,
                            totalFrames: totalFrames,
                            widgetHeight: waveformPanelHeight
                        )
                        .offset(y: rulerHeight + rulerDividerHeight)
                        .allowsHitTesting(false)
                        .zIndex(2)

                        // Owner 2026-07-11: cut-boundary arrows on the
                        // playhead line whenever the (paused) playhead is at
                        // a cut boundary. Additional affordance — the ruler
                        // triangle pin gestures are untouched; commit reuses
                        // the exact same onCutBoundaryDragEnded model path.
                        if let arrowBoundaryFrame = resolvedPlayheadCutBoundaryFrame(totalFrames: totalFrames) {
                            playheadCutBoundaryArrowOverlay(
                                boundaryFrame: arrowBoundaryFrame,
                                layout: layout,
                                totalFrames: totalFrames,
                                arrowCenterY: waveformPlayheadCenterY,
                                waveformTopY: rulerHeight + rulerDividerHeight,
                                waveformHeight: waveformPanelHeight
                            )
                            .zIndex(3)
                        }

                        // Owner 2026-07-11 ("클립 선택 후 클립 경계면 조정 진행
                        // 시 클립 경계면이 그림자 처럼 미리보기"): the selected
                        // clip's trim-drag shadow. Same KPD-147 ghost visuals
                        // (translucent yellow line + pin + faint white origin
                        // marker); the real clip box never moves mid-drag.
                        if let ghost = clipTrimGhostPreview {
                            nleClipTrimGhostOverlay(
                                ghost: ghost,
                                blocks: nleClipBlocks,
                                layout: layout,
                                totalFrames: totalFrames,
                                waveformTopY: rulerHeight + rulerDividerHeight,
                                waveformHeight: waveformPanelHeight
                            )
                            .zIndex(4)
                        }
                    }
                    .frame(width: layout.contentWidth, height: size.height, alignment: .topLeading)
                    .contentShape(Rectangle())
                }
                .id(waveformViewportIdentity)
                .transaction { _ in
                    _ = livePlaybackRevision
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
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(editorInterfaceSettings.palette.panelBackground)
                .frame(height: 1)
        }
        .onReceive(playTimePublisher) { timeInfo in
            let frame = FrameClockSync.clampedFrame(
                timeInfo.currentFrame,
                totalFrames: max(timelineTotalFrames, 1)
            )
            if livePlaybackFrame == frame {
                livePlaybackRefreshRevision &+= 1
                return
            }
            guard PlaybackTickLeafIsolationPolicy.isEnabled else {
                livePlaybackFrame = frame
                return
            }
            // The live playback frame only drives the NLE clip highlight, so
            // the panel body needs to re-evaluate only at clip crossings.
            if let updateFrame = PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                clampedFrame: frame,
                clips: nleTimelineClips,
                previousClipID: &playbackTickScratch.lastClipID,
                hasStoredFrame: livePlaybackFrame != nil
            ) {
                livePlaybackFrame = updateFrame
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if !playing {
                livePlaybackFrame = nil
                playbackTickScratch.reset()
            }
            syncCutBoundaryArrowStateAfterContextChange()
        }
        .onChange(of: videoState.currentFrame) { _, newFrame in
            if !isPlaying {
                livePlaybackFrame = nil
            } else if livePlaybackFrame == nil {
                livePlaybackFrame = FrameClockSync.clampedFrame(
                    newFrame,
                    totalFrames: max(timelineTotalFrames, 1)
                )
            }
            // Disarm the cut-boundary arrows when the playhead leaves the
            // boundary's proximity window (tap elsewhere / scrub / seek).
            syncCutBoundaryArrowStateAfterContextChange()
        }
        .onChange(of: cutBoundaries) { _, _ in
            syncCutBoundaryArrowStateAfterContextChange()
        }
        .onChange(of: videoState.sourceName) { _, _ in
            livePlaybackFrame = nil
            playbackTickScratch.reset()
            cutBoundaryArrowState = .inactive
            clipTrimGhostPreview = nil
        }
        .onChange(of: timelineTotalFrames) { _, _ in
            livePlaybackFrame = nil
            playbackTickScratch.reset()
            clipTrimGhostPreview = nil
        }
        .onChange(of: selectedNLEClipID) { _, _ in
            // A different clip (or none) selected mid-drag can't keep a stale
            // shadow anchored to the old boundary.
            clipTrimGhostPreview = nil
        }
        .onDisappear {
            livePlaybackFrame = nil
            playbackTickScratch.reset()
        }
    }

    @ViewBuilder
    private func rulerLayer(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        rulerHeight: CGFloat,
        dividerHeight: CGFloat
    ) -> some View {
        // Empty session (no media loaded): draw no ruler at all — a lone
        // "00:00" tick over the placeholder reads as debris (owner 2026-07-11).
        if videoState.duration <= 0, videoState.totalFrames <= 0 {
            Color.clear
                .frame(width: layout.viewportWidth, height: rulerHeight + dividerHeight)
        } else if WaveformRetainedRenderWindowPolicy.isEnabled,
           let frameWindow = WaveformRetainedRenderWindowPolicy.frameWindow(
                contentOffsetX: layout.contentOffsetX,
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth,
                totalFrames: totalFrames
           ) {
            // Retained window: placed in content space so the parent's
            // scroll offset carries it; ticks re-render only when the
            // window slides to a new page, not on every scroll tick.
            VStack(alignment: .leading, spacing: 0) {
                TimelineRulerView(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    layout: layout,
                    retainedWindow: TimelineRulerRetainedWindow(
                        startX: frameWindow.startX,
                        width: frameWindow.width,
                        frameRange: frameWindow.frameRange
                    ),
                    markers: timelineMarkers,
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
                    videoState: videoState,
                    totalFrames: totalFrames,
                    layout: layout,
                    markers: timelineMarkers,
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
        nleClipBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    ) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.clear)
            if cache.isEmpty {
                if loadState.isLoading || loadState.usesFallbackTimeline {
                    WaveformFallbackTimelineView(
                        totalFrames: totalFrames,
                        fps: videoState.fps,
                        layout: layout,
                        message: loadState.isLoading
                            ? AppUIStrings.loadingWaveformMessage
                            : AppUIStrings.waveformFallbackMessage
                    )
                    .frame(width: layout.viewportWidth, height: waveformHeight)
                    .accessibilityValue(loadState.accessibilityValue)
                } else {
                    Text(appUILocalization.text(AppUIStrings.emptyWaveformMessage))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.faintText)
                        .frame(width: layout.viewportWidth, height: waveformHeight)
                        .offset(x: -layout.contentOffsetX)
                }
            } else {
                // *****************************************************************
                // * WARNING: NEVER CHANGE waveformDuration to timelineDuration!  *
                // * Using timelineDuration here will cause the waveform to stretch *
                // * and drift out of sync with audio playback when subtitle segments*
                // * extend beyond the video duration. Always use the true audio   *
                // * duration (cache.descriptor.duration) here.                    *
                // *****************************************************************
                if WaveformRetainedRenderWindowPolicy.isEnabled,
                   let renderWindow = WaveformRetainedRenderWindowPolicy.window(
                        contentOffsetX: layout.contentOffsetX,
                        viewportWidth: layout.viewportWidth,
                        contentWidth: layout.contentWidth,
                        duration: timelineDuration
                   ) {
                    // Retained window: placed in content space so the parent's
                    // scroll offset carries it; inputs change only when the
                    // window slides to a new page or zoom/geometry changes.
                    DetailedWaveformView(
                        cache: cache,
                        speechRanges: speechRanges,
                        visibleRange: renderWindow.timeRange,
                        waveformDuration: cache.descriptor.duration,
                        selectedClipRange: sliceEditTarget == .clip ? selectedClipWaveformRange() : nil,
                        playheadClipRange: sliceEditTarget == .clip
                            ? playheadClipWaveformRange(
                                currentFrame: currentPlaybackFrameForHighlight(totalFrames: totalFrames)
                            )
                            : nil
                    )
                    .frame(width: renderWindow.width, height: waveformHeight)
                    .offset(x: renderWindow.startX)
                } else {
                    DetailedWaveformView(
                        cache: cache,
                        speechRanges: speechRanges,
                        visibleRange: layout.visibleTimeRange(duration: timelineDuration),
                        waveformDuration: cache.descriptor.duration,
                        selectedClipRange: sliceEditTarget == .clip ? selectedClipWaveformRange() : nil,
                        playheadClipRange: sliceEditTarget == .clip
                            ? playheadClipWaveformRange(
                                currentFrame: currentPlaybackFrameForHighlight(totalFrames: totalFrames)
                            )
                            : nil
                    )
                    .frame(width: layout.viewportWidth, height: waveformHeight)
                    .offset(x: -layout.contentOffsetX)
                }
            }
            nleClipOverlay(
                blocks: nleClipBlocks,
                layout: layout,
                totalFrames: totalFrames,
                waveformHeight: waveformHeight
            )
        }
        .frame(width: layout.contentWidth, height: waveformHeight, alignment: .topLeading)
    }

    @ViewBuilder
    private func nleClipOverlay(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        waveformHeight: CGFloat
    ) -> some View {
        if blocks.count > 1 {
            let resolvedTotalFrames = max(totalFrames, blocks.map(\.timelineEndFrame).max() ?? 1)
            let availability = nleClipAvailabilityCache.availability(
                for: nleTimelineClips,
                selectedClipID: selectedNLEClipID,
                timelineFPS: videoState.normalizedFPS,
                minimumFrameCount: 1
            )
            ZStack(alignment: .topLeading) {
                NLEClipStripView(
                    blocks: blocks,
                    selectedAvailability: availability.selectedAvailability,
                    moveAvailability: availability.moveAvailability,
                    totalFrames: resolvedTotalFrames,
                    layout: layout,
                    viewportState: $viewportState,
                    dragCoordinateSpaceName: Self.timelineViewportCoordinateSpaceName,
                    currentFrame: videoState.currentFrame,
                    onEdgeAutoScrollFrameNudge: { frame, finished in
                        onClipSliceEditTargetFocusedAtFrame(frame)
                        onScrubToFrame?(frame, finished)
                    },
                    onSelectClip: { clipID in
                        onClipSliceEditTargetActivated()
                        onSelectNLEClip(clipID)
                    },
                    onMoveClip: { direction in
                        onClipSliceEditTargetActivated()
                        return onMoveSelectedNLEClip(direction)
                    },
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
                    }
                )
                .frame(width: layout.contentWidth, height: NLEClipStripView.height)
                .offset(y: 4)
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
        widgetHeight: CGFloat
    ) -> some View {
        if blocks.count > 1 {
            let resolvedTotalFrames = max(totalFrames, blocks.map(\.timelineEndFrame).max() ?? 1)
            nleClipSegmentBoxes(
                blocks: blocks,
                totalFrames: resolvedTotalFrames,
                layout: layout,
                widgetHeight: widgetHeight
            )
        }
    }

    private func selectedClipWaveformRange() -> WaveformClipHighlightRange? {
        guard nleTimelineClips.count > 1,
              let selectedNLEClipID,
              let selectedClip = nleTimelineClips.first(where: { $0.id == selectedNLEClipID }) else {
            return nil
        }
        return waveformRange(for: selectedClip)
    }

    private func currentPlaybackFrameForHighlight(totalFrames: Int) -> Int {
        FrameClockSync.clampedFrame(
            livePlaybackFrame ?? videoState.currentFrame,
            totalFrames: max(totalFrames, 1)
        )
    }

    private func playheadClipWaveformRange(currentFrame: Int) -> WaveformClipHighlightRange? {
        guard nleTimelineClips.count > 1,
              let playheadClipID = NLEMulticlipTimelinePlanner.syncedClipID(
                at: currentFrame,
                in: nleTimelineClips
              ),
              let playheadClip = nleTimelineClips.first(where: { $0.id == playheadClipID }) else {
            return nil
        }
        return waveformRange(for: playheadClip)
    }

    private func waveformRange(for clip: AISSProjectMappedClip) -> WaveformClipHighlightRange? {
        let fps = videoState.normalizedFPS
        let start = FrameClockSync.time(for: clip.timelineStartFrame, fps: fps)
        let end = FrameClockSync.time(for: clip.timelineEndFrame, fps: fps)
        guard end > start else { return nil }
        return WaveformClipHighlightRange(start: start, end: end)
    }

    private func nleClipTrimHandleScrubExclusionRects(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        canvasSize: CGSize,
        widgetTopY: CGFloat
    ) -> [CGRect] {
        guard NLEClipTrimHandlesVisualPolicy.isEnabled,
              nleTimelineClips.count > 1,
              let selectedNLEClipID,
              let selectedClip = nleTimelineClips.first(where: { $0.id == selectedNLEClipID }) else {
            return []
        }
        let resolvedTotalFrames = max(totalFrames, nleTimelineClips.map(\.timelineEndFrame).max() ?? 1)
        let startX = NLEClipStripTimelineLayout.contentX(
            forFrame: selectedClip.timelineStartFrame,
            totalFrames: resolvedTotalFrames,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth
        ) + layout.contentOffsetX
        let endX = NLEClipStripTimelineLayout.contentX(
            forFrame: selectedClip.timelineEndFrame,
            totalFrames: resolvedTotalFrames,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth
        ) + layout.contentOffsetX
        let hitSize = BoundaryHandleInteractionTuning.touchTargetSize
        let hitY = max(0, widgetTopY + 4 - 6)
        let hitHeight = min(max(1, canvasSize.height - hitY), hitSize)
        return [startX, endX].compactMap { centerX in
            let rect = CGRect(
                x: centerX - hitSize / 2,
                y: hitY,
                width: hitSize,
                height: hitHeight
            )
            guard rect.maxX >= 0,
                  rect.minX <= canvasSize.width,
                  rect.maxY >= 0,
                  rect.minY <= canvasSize.height else {
                return nil
            }
            return rect
        }
    }

    private func cutBoundaryRulerScrubExclusionRects(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        canvasSize: CGSize,
        rulerHeight: CGFloat
    ) -> [CGRect] {
        guard cutBoundaryEditingEnabled, !cutBoundaries.isEmpty else { return [] }
        guard let rect = TimelineRulerCutBoundaryHandlePolicy.rulerScrubExclusionRect(
            rulerHeight: rulerHeight,
            viewportSize: canvasSize
        ) else { return [] }
        return [rect]
    }

    // MARK: - Playhead cut-boundary arrows (owner 2026-07-11)

    /// The cut boundary the arrows should attach to, or `nil` (hidden).
    /// Visible only while paused, with cut-boundary editing enabled, and the
    /// playhead within the magnet proximity window of a boundary.
    private func resolvedPlayheadCutBoundaryFrame(totalFrames: Int) -> Int? {
        guard PlayheadCutBoundaryArrowVisualPolicy.isEnabled,
              cutBoundaryEditingEnabled,
              !isPlaying,
              videoState.totalFrames > 0,
              !cutBoundaries.isEmpty else {
            return nil
        }
        return PlayheadCutBoundaryArrowPolicy.nearestBoundaryFrame(
            playheadFrame: FrameClockSync.clampedFrame(
                videoState.currentFrame,
                totalFrames: max(totalFrames, 1)
            ),
            boundaryFrames: cutBoundaries.candidates.map(\.frame),
            fps: videoState.normalizedFPS
        )
    }

    @ViewBuilder
    private func playheadCutBoundaryArrowOverlay(
        boundaryFrame: Int,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        arrowCenterY: CGFloat,
        waveformTopY: CGFloat,
        waveformHeight: CGFloat
    ) -> some View {
        let resolvedState = PlayheadCutBoundaryArrowPolicy.resolvedState(
            cutBoundaryArrowState,
            nearestBoundaryFrame: boundaryFrame
        )
        let playheadContentX = layout.contentX(
            frame: FrameClockSync.clampedFrame(
                videoState.currentFrame,
                totalFrames: max(totalFrames, 1)
            ),
            totalFrames: totalFrames
        )

        if resolvedState.phase == .editingPreview,
           let previewFrame = resolvedState.previewFrame {
            let ghostX = layout.contentX(frame: previewFrame, totalFrames: totalFrames)
            // Owner build-137 feedback ("그림자처럼 이동할 부분을 미리 보게"):
            // the ORIGINAL boundary stays marked while the ghost shows the
            // frame-quantized destination, so the drag reads from → to.
            Rectangle()
                .fill(Color.white.opacity(PlayheadCutBoundaryArrowMetrics.originMarkerOpacity))
                .frame(width: 1, height: waveformHeight)
                .position(
                    x: layout.contentX(frame: boundaryFrame, totalFrames: totalFrames),
                    y: waveformTopY + waveformHeight / 2
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            // Ghost: semi-transparent yellow line spanning the waveform band
            // at the destination; release commits the boundary there.
            Rectangle()
                .fill(
                    NLEClipStripVisualStyle.selectedClipBoxStroke
                        .opacity(PlayheadCutBoundaryArrowMetrics.ghostOpacity)
                )
                .frame(
                    width: PlayheadCutBoundaryArrowMetrics.ghostLineWidth,
                    height: waveformHeight
                )
                .position(x: ghostX, y: waveformTopY + waveformHeight / 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            // Ghost echo of the ruler triangle pin: the real pins sit at
            // y = 33 in ruler space = waveformTopY - 14 at default scale.
            PlayheadCutBoundaryGhostPin()
                .position(x: ghostX, y: max(9, waveformTopY - 14))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }

        PlayheadCutBoundaryArrowsView(
            interactionState: resolvedState,
            onToggleArm: {
                toggleCutBoundaryArrowArm(boundaryFrame: boundaryFrame)
            },
            onDragPreview: { translationX in
                // Drag auto-arms (boundaryFrame fallback): no prior tap needed.
                cutBoundaryArrowState = PlayheadCutBoundaryArrowPolicy.preview(
                    from: PlayheadCutBoundaryArrowPolicy.resolvedState(
                        cutBoundaryArrowState,
                        nearestBoundaryFrame: boundaryFrame
                    ),
                    boundaryFrame: boundaryFrame,
                    translationX: translationX,
                    totalFrames: totalFrames,
                    contentWidth: layout.contentWidth
                ).state
            },
            onDragCommit: { translationX in
                commitCutBoundaryArrowDrag(
                    translationX: translationX,
                    boundaryFrame: boundaryFrame,
                    totalFrames: totalFrames,
                    contentWidth: layout.contentWidth
                )
            }
        )
        .position(x: playheadContentX, y: arrowCenterY)
    }

    // MARK: - Clip-boundary trim ghost (owner 2026-07-11)

    /// The selected-clip trim-drag shadow. Reuses the KPD-147 arrow-ghost
    /// visuals verbatim (translucent selection-yellow line + ruler-pin echo +
    /// faint white origin marker) so the two previews look identical. The
    /// destination frame is resolved by `NLEClipBoundaryGhostPolicy` inside
    /// `NLEClipStripView`; the real clip box never moves mid-drag and the trim
    /// commits on release through the existing `adjustSelectedNLEClip` path.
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
        let ghostX = NLEClipStripTimelineLayout.contentX(
            forFrame: ghost.boundaryFrame,
            totalFrames: resolvedTotalFrames,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth
        )
        let centerY = waveformTopY + waveformHeight / 2

        // The original boundary (where the trim started) stays marked in faint
        // white while the ghost shows the destination, so the drag reads
        // from → to — identical to the KPD-147 arrow ghost.
        if let originFrame = clipTrimGhostOriginFrame(ghost: ghost, blocks: blocks) {
            let originX = NLEClipStripTimelineLayout.contentX(
                forFrame: originFrame,
                totalFrames: resolvedTotalFrames,
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            )
            Rectangle()
                .fill(Color.white.opacity(PlayheadCutBoundaryArrowMetrics.originMarkerOpacity))
                .frame(width: 1, height: waveformHeight)
                .position(x: originX, y: centerY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        // Ghost: semi-transparent selection-yellow line spanning the waveform
        // band at the frame-quantized destination; release commits there.
        Rectangle()
            .fill(
                NLEClipStripVisualStyle.selectedClipBoxStroke
                    .opacity(PlayheadCutBoundaryArrowMetrics.ghostOpacity)
            )
            .frame(
                width: PlayheadCutBoundaryArrowMetrics.ghostLineWidth,
                height: waveformHeight
            )
            .position(x: ghostX, y: centerY)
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

    private func toggleCutBoundaryArrowArm(boundaryFrame: Int) {
        let output = PlayheadCutBoundaryArrowPolicy.toggleArm(
            from: PlayheadCutBoundaryArrowPolicy.resolvedState(
                cutBoundaryArrowState,
                nearestBoundaryFrame: boundaryFrame
            ),
            boundaryFrame: boundaryFrame
        )
        cutBoundaryArrowState = output.state
        AutomationLogger.shared.log(
            "playhead_cut_boundary_arrow_armed",
            fields: [
                "boundary_frame": .int(boundaryFrame),
                "playhead_frame": .int(videoState.currentFrame),
                "armed": .bool(output.state.phase == .armed),
                "source_fps": .double(videoState.normalizedFPS)
            ]
        )
    }

    private func commitCutBoundaryArrowDrag(
        translationX: CGFloat,
        boundaryFrame: Int,
        totalFrames: Int,
        contentWidth: CGFloat
    ) {
        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: PlayheadCutBoundaryArrowPolicy.resolvedState(
                cutBoundaryArrowState,
                nearestBoundaryFrame: boundaryFrame
            ),
            boundaryFrame: boundaryFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
        cutBoundaryArrowState = output.state
        if let commit = output.commit {
            // Same model call as the ruler triangle pins: keeps undo/unsaved
            // tracking and the cut_boundary_handle_drag_committed automation
            // event consistent.
            onCutBoundaryDragEnded(commit.fromFrame, commit.toFrame)
        }
    }

    /// Disarm path for spec item 4: re-resolve the armed state whenever the
    /// playhead frame, play state, or the boundary set changes. Keeps the
    /// armed state only while the armed boundary is still the resolved
    /// nearest boundary; everything else (seek away, tap elsewhere → seek,
    /// playback start, boundary moved/deleted) drops back to inactive.
    private func syncCutBoundaryArrowStateAfterContextChange() {
        guard cutBoundaryArrowState != .inactive else { return }
        let resolved = PlayheadCutBoundaryArrowPolicy.resolvedState(
            cutBoundaryArrowState,
            nearestBoundaryFrame: resolvedPlayheadCutBoundaryFrame(
                totalFrames: max(timelineTotalFrames, 1)
            )
        )
        if resolved != cutBoundaryArrowState {
            cutBoundaryArrowState = resolved
        }
    }

    private func playheadCutBoundaryArrowScrubExclusionRects(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        canvasSize: CGSize,
        centerY: CGFloat
    ) -> [CGRect] {
        guard resolvedPlayheadCutBoundaryFrame(totalFrames: totalFrames) != nil else {
            return []
        }
        let playheadViewportX = layout.contentX(
            frame: FrameClockSync.clampedFrame(
                videoState.currentFrame,
                totalFrames: max(totalFrames, 1)
            ),
            totalFrames: totalFrames
        ) + layout.contentOffsetX
        return PlayheadCutBoundaryArrowMetrics.scrubExclusionRects(
            playheadViewportX: playheadViewportX,
            centerY: centerY,
            canvasSize: canvasSize
        )
    }

    private func nleClipSegmentBoxes(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        totalFrames: Int,
        layout: TimelineViewportLayout,
        widgetHeight: CGFloat
    ) -> some View {
        Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncWaveformCanvas) { context, _ in
            let clipSegmentHeight = max(1, widgetHeight - 2)
            let clipSegmentBorderLineWidth = 1 / max(displayScale, 1)
            let segmentY = max(0, (widgetHeight - clipSegmentHeight) / 2)
            let cornerSize = CGSize(width: 2, height: 2)
            // At most ONE yellow stroke: with an explicit selection only the
            // selected clip highlights; the playhead-synced highlight applies
            // only when nothing is selected — a selected-clip drag previously
            // showed two yellow boxes (owner 2026-07-11).
            let playheadFrame = videoState.currentFrame
            let hasSelectedBlock = blocks.contains { $0.isSelected }
            var regularFillPath = Path()
            var selectedFillPath = Path()
            var regularStrokePath = Path()
            var selectedStrokePath = Path()

            for block in blocks {
                let startX = NLEClipStripTimelineLayout.contentX(
                    forFrame: block.timelineStartFrame,
                    totalFrames: totalFrames,
                    contentWidth: layout.contentWidth,
                    viewportWidth: layout.viewportWidth
                )
                let endX = NLEClipStripTimelineLayout.contentX(
                    forFrame: block.timelineEndFrame,
                    totalFrames: totalFrames,
                    contentWidth: layout.contentWidth,
                    viewportWidth: layout.viewportWidth
                )
                let visualWidth = max(1, endX - startX)
                let isPlayheadSynced = block.timelineStartFrame <= playheadFrame
                    && playheadFrame < block.timelineEndFrame
                let isHighlighted = block.isSelected || (!hasSelectedBlock && isPlayheadSynced)
                let strokeLineWidth = isHighlighted
                    ? NLEClipStripVisualStyle.selectedClipBoxStrokeLineWidth
                    : clipSegmentBorderLineWidth
                let fillRect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                    CGRect(x: startX, y: segmentY, width: visualWidth, height: clipSegmentHeight),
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

                if block.isSelected {
                    selectedFillPath.addRoundedRect(in: fillRect, cornerSize: cornerSize, style: .continuous)
                } else {
                    regularFillPath.addRoundedRect(in: fillRect, cornerSize: cornerSize, style: .continuous)
                }

                guard strokeRect.width > 0,
                      strokeRect.height > 0 else {
                    continue
                }

                if isHighlighted {
                    selectedStrokePath.addRoundedRect(in: strokeRect, cornerSize: cornerSize, style: .continuous)
                } else {
                    regularStrokePath.addRoundedRect(in: strokeRect, cornerSize: cornerSize, style: .continuous)
                }
            }

            context.fill(regularFillPath, with: .color(Color.gray.opacity(0.055)))
            context.fill(selectedFillPath, with: .color(Color.gray.opacity(0.10)))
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
        .frame(width: layout.contentWidth, height: widgetHeight, alignment: .topLeading)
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
    private var cachedBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock] = []
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func blocks(
        for clips: [AISSProjectMappedClip],
        totalFrames: Int,
        selectedClipID: String?
    ) -> [NLEMulticlipTimelinePlanner.ClipStripBlock] {
        let signature = NLEClipStripBlockCacheSignature(
            clips: clips,
            totalFrames: totalFrames,
            selectedClipID: selectedClipID
        )
        if cachedSignature == signature {
            hitCount &+= 1
            return cachedBlocks
        }

        let blocks = NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: clips,
            totalFrames: totalFrames,
            selectedClipID: selectedClipID
        )
        cachedSignature = signature
        cachedBlocks = blocks
        rebuildCount &+= 1
        return blocks
    }

    func reset() {
        cachedSignature = nil
        cachedBlocks = []
        hitCount = 0
        rebuildCount = 0
    }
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
        }
    }
}

@MainActor
final class NLEClipAvailabilityCacheOwner: ObservableObject {
    private var cachedSignature: NLEClipAvailabilityCacheSignature?
    private var cachedAvailability = NLEClipAvailabilityCacheResult.empty
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func availability(
        for clips: [AISSProjectMappedClip],
        selectedClipID: String?,
        timelineFPS: Double,
        minimumFrameCount: Int
    ) -> NLEClipAvailabilityCacheResult {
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

        let selectedAvailability = selectedClipID.flatMap { clipID in
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: clipID,
                in: clips,
                timelineFPS: timelineFPS,
                minimumFrameCount: minimumFrameCount
            )
        }
        let moveAvailability = selectedClipID.flatMap { clipID in
            NLEMulticlipTimelinePlanner.moveAvailability(
                for: clipID,
                in: clips
            )
        }
        let result = NLEClipAvailabilityCacheResult(
            selectedAvailability: selectedAvailability,
            moveAvailability: moveAvailability
        )
        cachedSignature = signature
        cachedAvailability = result
        rebuildCount &+= 1
        return result
    }

    func reset() {
        cachedSignature = nil
        cachedAvailability = .empty
        hitCount = 0
        rebuildCount = 0
    }
}

nonisolated struct NLEClipAvailabilityCacheResult: Equatable, Sendable {
    static let empty = NLEClipAvailabilityCacheResult(
        selectedAvailability: nil,
        moveAvailability: nil
    )

    let selectedAvailability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability?
    let moveAvailability: NLEMulticlipTimelinePlanner.ClipMoveAvailability?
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
    let sourceID: String
    let durationMicros: Int64
    let fpsMilliframe: Int64
    let sourcePeakCount: Int
    let levelPeakCounts: [Int]
    let contentFingerprint: UInt64
    let loadStateDescription: String
    let timelineTotalFrames: Int
    let timelineDurationMicros: Int64

    init(
        cache: WaveformLowResolutionCache,
        loadState: WaveformLoadState,
        timelineTotalFrames: Int,
        timelineDuration: TimeInterval
    ) {
        sourceID = cache.descriptor.sourceID
        durationMicros = Int64((cache.descriptor.duration * 1_000_000).rounded())
        fpsMilliframe = Int64((cache.descriptor.fps * 1_000).rounded())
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
        }
    }

    private nonisolated static func contentFingerprint(for cache: WaveformLowResolutionCache) -> UInt64 {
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
