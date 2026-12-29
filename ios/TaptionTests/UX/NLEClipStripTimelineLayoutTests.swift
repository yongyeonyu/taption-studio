import Foundation
import QuartzCore
import SwiftUI
import struct TaptionCoreEngine.NLEClipTransition
import struct TaptionCoreEngine.NLEClipTransitionOverlap
import struct TaptionCoreEngine.NLEClipTransitionPair
import Testing
@testable import Taption

struct NLEClipStripTimelineLayoutTests {
    @Test func appliedBowtieInkKeepsContrastAcrossThemes() {
        for theme in EditorAccentTheme.allCases where theme != .custom {
            let fill = theme.boundaryHandleColors(customPalette: nil).diamondSelected
            #expect(
                NLEClipTransitionBowtieContrast.contrastRatio(on: fill) >= 4.5,
                "Selected bowtie must remain visible in \(theme.rawValue)"
            )
        }
    }

    @Test func everySupportedAppliedEffectKeepsItsBowtieShape() {
        let frame = CGRect(x: 0, y: 0, width: 24, height: 24)
        for kind in NLEClipTransition.Kind.allCases {
            #expect(
                !NLEClipTransitionTimelineMaskShape(kind: kind).path(in: frame).isEmpty,
                "Applied \(kind.rawValue) must remain editable from its bowtie"
            )
        }
    }

    @Test func selectedTrimInteractionSurfaceContainsBothSubtitleSizedTargets() {
        let targetSize = SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth
        let layout = NLEClipTrimInteractionSurfaceLayout.resolve(
            visualWidth: 120,
            touchTargetSize: targetSize
        )
        let leading = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .leading,
            boundaryX: layout.leadingBoundaryX,
            touchTargetSize: targetSize,
            arrowVisibleWidth: BoundaryHandleInteractionTuning.arrowVisibleWidth,
            visualWidth: 120
        )
        let trailing = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .trailing,
            boundaryX: layout.trailingBoundaryX,
            touchTargetSize: targetSize,
            arrowVisibleWidth: BoundaryHandleInteractionTuning.arrowVisibleWidth,
            visualWidth: 120
        )
        #expect(leading.touchTargetCenterX - targetSize / 2 >= 0)
        #expect(trailing.touchTargetCenterX + targetSize / 2 <= layout.width)
        #expect(layout.leadingBoundaryX == targetSize)
        #expect(layout.trailingBoundaryX == targetSize + 120)
    }

    @Test func subtitleSplitPopupUsesCanonicalTextAndIsolatesTrackpadRouting() throws {
        let sliceSource = try sourceText("Taption/UI/Release/SubtitleTextSliceControlView.swift")
        let navigationSource = try sourceText(
            "Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift"
        )
        let popupSource = try sourceText("Taption/UI/Release/TouchWidgetPopupViews.swift")
        let contextFactorySource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift"
        )
        let trackpadSource = try sourceText(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )
        let timelinePanelsSource = try sourceText(
            "Taption/UI/Release/VideoTimelinePanels.swift"
        )
        let landscapeTouchpadSource = try sourceText(
            "Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift"
        )
        let subtitleSplitPopupSource = try sourceSlice(
            in: popupSource,
            from: "struct SubtitleSplitPopupView",
            to: "struct SubtitleActionGridButton"
        )

        #expect(
            sliceSource.components(
                separatedBy: "textColorOverride: editorInterfaceSettings.palette.primaryText"
            ).count == 3
        )
        #expect(!sliceSource.contains("textColorOverride: .white"))
        #expect(!navigationSource.contains("scrubSubtitleSplitDraftPlayhead"))
        #expect(contextFactorySource.contains(
            "onSubtitleSplitDividerScrubToFrame:"
        ))
        #expect(contextFactorySource.contains(
            "forceTrackpadPlayheadMovementMode:\n                pendingSubtitleSplitDraft != nil"
        ))
        #expect(trackpadSource.contains("case .subtitleSplitDivider:"))
        #expect(trackpadSource.contains("onSubtitleSplitDividerFrameChanged(frame, finished)"))
        #expect(trackpadSource.contains("guard let subtitleSplitDividerFrame else { return nil }"))
        #expect(trackpadSource.contains(
            "!interactionState.routesTrackpadToIsolatedSubtitleSplit"
        ))
        #expect(trackpadSource.contains(
            "guard !interactionState.routesTrackpadToIsolatedSubtitleSplit"
        ))
        #expect(timelinePanelsSource.contains(
            "allowsTwoFingerSlice: context.subtitleSplitDraft == nil"
        ))
        #expect(landscapeTouchpadSource.contains(
            "allowsTwoFingerSlice: context.subtitleSplitDraft == nil"
        ))
        #expect(popupSource.contains("if kind != \"split\""))
        #expect(popupSource.contains("editorInterfaceSettings.palette.overlayScrim"))
        #expect(popupSource.contains("SubtitleSplitPopupInteractionFramePreferenceKey"))
        #expect(popupSource.contains(".accessibilityIdentifier(\"panel.touch_widget_popup\")"))
        #expect(subtitleSplitPopupSource.contains("value: popupProxy.frame(in: .global)"))
        #expect(subtitleSplitPopupSource.contains(".accessibilityIdentifier(\"popup.subtitle_split\")"))
        #expect(popupSource.contains(".position("))
        #expect(subtitleSplitPopupSource.contains("button.subtitle_split.cancel"))
        #expect(subtitleSplitPopupSource.contains("button.subtitle_split.confirm"))
        #expect(!subtitleSplitPopupSource.contains("Image(systemName: \"xmark\")"))
        #expect(
            sourceOrder(
                in: String(subtitleSplitPopupSource),
                first: "button.subtitle_split.cancel",
                second: "button.subtitle_split.confirm"
            )
        )
    }

    @Test func subtitleMutationPublishesPostCacheStateSynchronously() throws {
        let source = try sourceText("Taption/UI/Release/ContentViewModel.swift")
        let body = try sourceSlice(
            in: source,
            from: "    private func publishCommittedSubtitlePresentation(",
            to: "    func scriptEditableSegmentIndex"
        )

        #expect(body.contains("committedSubtitlePresentationCoordinator.publish(packet)"))
        #expect(!body.contains("objectWillChange.send()"))
        #expect(!body.contains("DispatchQueue.main.async"))
        #expect(!body.contains("Task"))
    }

    @Test func twoFingerSliceUsesDirectInputFrameDetentWithoutDwellQueue() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        let body = try sourceSlice(
            in: source,
            from: "    private func emitTwoFingerSliceVisualOffset",
            to: "    private func scheduleSingleFingerPlayheadHoldLock"
        )

        #expect(body.contains(
            "SubtitleSegmentSliceGesture.detentedActionOffsetY("
        ))
        #expect(body.contains("rawOffsetY: rawOffset"))
        #expect(!body.contains("PlayheadSliceTemporalDetentState"))
        #expect(!body.contains("DispatchQueue.main.asyncAfter"))
    }

    @Test func waveformSurfacesDoNotDrawAHorizontalCenterLine() throws {
        let detailed = try sourceText("Taption/UI/Release/DetailedWaveformView.swift")
        let fallback = try sourceText("Taption/UI/Release/WaveformFallbackTimelineView.swift")
        let gpu = try sourceText("Taption/UI/Release/TimelineWaveformGPUScene.swift")
        let shaders = try sourceText("Taption/UI/Release/TimelineGPUSceneShaders.metal")

        #expect(!detailed.contains("drawBaseline"))
        #expect(!fallback.contains("var baseline = Path()"))
        #expect(!gpu.contains("baselineColor"))
        #expect(!gpu.contains("SolidRectUniforms"))
        #expect(!shaders.contains("timelineGPUSolidRectVertex"))
        #expect(!shaders.contains("TimelineGPUSolidRectUniforms"))
    }

    @Test func clipStripMaterializesOnlyPaddedVisibleWindow() {
        var blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock] = []
        blocks.reserveCapacity(300)
        for index in 0..<300 {
            let block = NLEMulticlipTimelinePlanner.ClipStripBlock(
                id: "clip-\(index)",
                displayName: "Clip \(index)",
                timelineStartFrame: index * 180,
                timelineEndFrame: (index + 1) * 180,
                leadingFraction: CGFloat(index) / 300,
                widthFraction: 1 / 300,
                isSelected: index == 150
            )
            blocks.append(block)
        }
        let layout = TimelineViewportLayout(
            viewportWidth: 1_024,
            contentWidth: 230_400,
            contentOffsetX: -114_688,
            playheadContentX: 115_200,
            playheadScreenX: 512,
            isPlayheadVisible: true
        )

        let rendered = NLEClipStripRenderWindow.blocks(
            from: blocks,
            totalFrames: 54_000,
            layout: layout
        )

        #expect(rendered.count >= 2)
        #expect(rendered.count < 10)
        #expect(rendered.contains { $0.id == "clip-150" })
    }

    @Test func clipOverviewLODStartsOnlyAboveTheRetainedNodeBudget() {
        #expect(
            !NLEClipStripPresentationPolicy.usesOverviewLOD(
                visibleClipCount: 64
            )
        )
        #expect(
            NLEClipStripPresentationPolicy.usesOverviewLOD(
                visibleClipCount: 65
            )
        )
    }

    @Test func clipBoundaryProtectionIgnoresGapsButKeepsCutsAndTransitions() {
        func block(_ id: String, _ start: Int, _ end: Int) ->
            NLEMulticlipTimelinePlanner.ClipStripBlock {
            NLEMulticlipTimelinePlanner.ClipStripBlock(
                id: id,
                displayName: id,
                timelineStartFrame: start,
                timelineEndFrame: end,
                leadingFraction: CGFloat(start) / 120,
                widthFraction: CGFloat(end - start) / 120,
                isSelected: false
            )
        }
        let blocks = [
            block("a", 0, 30),
            block("b", 60, 90),
            block("c", 90, 120)
        ]
        let hardCuts = NLEClipBoundaryProtectionPolicy.resolve(
            blocks: blocks,
            transitions: []
        )
        #expect(hardCuts.trailing == Set(["b"]))
        #expect(hardCuts.leading == Set(["c"]))

        let withGapTransition = NLEClipBoundaryProtectionPolicy.resolve(
            blocks: blocks,
            transitions: [
                NLEClipTransition(
                    leftClipID: "a",
                    rightClipID: "b",
                    durationFrames: 10
                )
            ]
        )
        #expect(withGapTransition.trailing == Set(["a", "b"]))
        #expect(withGapTransition.leading == Set(["b", "c"]))
    }

    @Test func denseClipInteractionWindowsStayInside240HzBudget() {
        let clipCount = 1_288
        let framesPerClip = 30
        let totalFrames = clipCount * framesPerClip
        let blocks = (0..<clipCount).map { index in
            NLEMulticlipTimelinePlanner.ClipStripBlock(
                id: "clip-\(index)",
                displayName: "Clip \(index)",
                timelineStartFrame: index * framesPerClip,
                timelineEndFrame: (index + 1) * framesPerClip,
                leadingFraction: CGFloat(index) / CGFloat(clipCount),
                widthFraction: 1 / CGFloat(clipCount),
                isSelected: false
            )
        }
        let overlaps = (0..<(clipCount - 1)).map { index in
            let startFrame = (index + 1) * framesPerClip - 5
            return NLEClipTransitionOverlap(
                transition: NLEClipTransition(
                    leftClipID: "clip-\(index)",
                    rightClipID: "clip-\(index + 1)",
                    durationFrames: 10
                ),
                timelineStartFrame: startFrame,
                timelineEndFrame: startFrame + 10,
                editPointFrame: startFrame + 5,
                leftSideFrameCount: 5,
                rightSideFrameCount: 5
            )
        }
        let overlapIndex = TimelineIntervalIndex(
            overlaps.enumerated().map { index, overlap in
                (
                    id: index,
                    start: overlap.timelineStartFrame,
                    end: overlap.timelineEndFrame
                )
            }
        )

        var sampleMilliseconds: [Double] = []
        sampleMilliseconds.reserveCapacity(240)
        var geometryChecksum: CGFloat = 0
        var maximumVisibleCandidates = 0
        for sampleIndex in 0..<240 {
            let frame = 3_000 + sampleIndex * framesPerClip
            let layout = TimelineViewportLayout(
                viewportWidth: 400,
                contentWidth: CGFloat(totalFrames),
                contentOffsetX: 200 - CGFloat(frame),
                playheadContentX: CGFloat(frame),
                playheadScreenX: 200,
                isPlayheadVisible: true
            )
            let started = CACurrentMediaTime()
            let blockRange = NLEClipStripRenderWindow.indexRange(
                blocks: blocks,
                totalFrames: totalFrames,
                layout: layout
            )
            let frameRange =
                SubtitleSegmentRenderWindow
                    .visibleFrameRangeWithViewportPadding(
                        for: layout,
                        totalFrames: totalFrames
                    )
            let overlapRange = overlapIndex.candidateIndexRange(
                overlapping: frameRange
            )
            if let blockRange {
                maximumVisibleCandidates = max(
                    maximumVisibleCandidates,
                    blockRange.count
                )
                for index in blockRange {
                    let geometry = NLEClipStripTimelineLayout.clipGeometry(
                        startFrame: blocks[index].timelineStartFrame,
                        endFrame: blocks[index].timelineEndFrame,
                        totalFrames: totalFrames,
                        layout: layout
                    )
                    geometryChecksum += NLEClipStripView.interactionWidth(
                        visualWidth: geometry.visualWidth,
                        isSelected: false
                    )
                }
            }
            if let overlapRange {
                geometryChecksum += CGFloat(overlapRange.count)
            }
            sampleMilliseconds.append(
                (CACurrentMediaTime() - started) * 1_000
            )
        }

        let sortedSamples = sampleMilliseconds.sorted()
        let p95Index = Int(
            (Double(sortedSamples.count - 1) * 0.95).rounded()
        )
        let p95Milliseconds = sortedSamples[p95Index]
        let maximumMilliseconds = sortedSamples.last ?? .infinity
        print(
            "dense_clip_interaction_window_240hz_proxy"
                + " samples=\(sortedSamples.count)"
                + " p95_ms=\(p95Milliseconds)"
                + " max_ms=\(maximumMilliseconds)"
                + " max_candidates=\(maximumVisibleCandidates)"
        )
        #expect(geometryChecksum > 0)
        #expect(maximumVisibleCandidates < 64)
        #expect(p95Milliseconds <= 4.167)
        #expect(maximumMilliseconds <= 4.167)
    }

    @Test func clipStripXCoordinatesUseTimelineContentWidthInsteadOfViewportWidth() {
        let contentX = NLEClipStripTimelineLayout.contentX(
            forFrame: 600,
            totalFrames: 1_200,
            contentWidth: 4_000,
            viewportWidth: 1_000
        )

        #expect(contentX == 2_000)
    }

    @Test func finalClipGeometryDoesNotDependOnViewportDragOffset() {
        let firstLayout = TimelineViewportLayout(
            viewportWidth: 1_366,
            contentWidth: 295_832.48,
            contentOffsetX: -294_685.15,
            playheadContentX: 295_832.48,
            playheadScreenX: 683,
            isPlayheadVisible: true
        )
        let draggedLayout = TimelineViewportLayout(
            viewportWidth: 1_366,
            contentWidth: 295_832.48,
            contentOffsetX: -292_100,
            playheadContentX: 293_247.33,
            playheadScreenX: 1_147.33,
            isPlayheadVisible: true
        )

        let first = NLEClipStripTimelineLayout.clipGeometry(
            startFrame: 103_270,
            endFrame: 103_849,
            totalFrames: 103_849,
            layout: firstLayout
        )
        let dragged = NLEClipStripTimelineLayout.clipGeometry(
            startFrame: 103_270,
            endFrame: 103_849,
            totalFrames: 103_849,
            layout: draggedLayout
        )

        #expect(first == dragged)
        #expect(first.endX == firstLayout.contentWidth)
        #expect(first.visualWidth > 0)
    }

    @Test func playheadClipStyleUsesYellowWithoutSelectedGreenTint() {
        #expect(NLEClipStripVisualStyle.playheadFillHex == "#FFD84A")
    }

    @Test func selectedClipUsesOneFullHeightWaveformSurface() {
        #expect(NLEClipSegmentBoxesLayout.surfaceRole(isSelected: false) == .regular)
        #expect(NLEClipSegmentBoxesLayout.surfaceRole(isSelected: true) == .selected)
        #expect(
            NLEClipSegmentBoxesLayout.fullHeightRect(
                startX: 12,
                width: 80,
                widgetHeight: 96
            ) == CGRect(x: 12, y: 0, width: 80, height: 96)
        )
    }

    @Test @MainActor func fullHeightClipSurfaceOwnsSelectionAndRailHasNoDirectMoveChrome() throws {
        // Theme overhaul (batch 2): the legacy Color.yellow/.blue literals
        // became per-theme family tokens. The semantic is unchanged — the
        // selected stroke is the theme's clip-emphasis (old "clip yellow")
        // tone and the unselected stroke is the subtitle-cut (old "subtitle
        // blue") tone — so pin the style to those exact token sources and
        // keep the pair visually distinct.
        let theme = EditorAccentThemeRuntime.currentTheme
        #expect(NLEClipStripVisualStyle.selectedClipBoxStroke == theme.clipEmphasis)
        #expect(NLEClipStripVisualStyle.clipBoxStroke == theme.subtitleCutTint)
        #expect(
            NLEClipStripVisualStyle.selectedClipBoxStroke
                != NLEClipStripVisualStyle.clipBoxStroke
        )
        #expect(NLEClipStripVisualStyle.selectedClipBoxStrokeLineWidth == 1.5)
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let stripSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let segmentBoxSource = try sourceSlice(
            in: waveformSource,
            from: "private func nleClipSegmentBoxes(",
            to: "@MainActor"
        )
        #expect(!segmentBoxSource.contains("clipBoxStroke.opacity"))
        #expect(!segmentBoxSource.contains("selectedClipBoxStroke.opacity"))
        #expect(segmentBoxSource.contains("lineWidth: clipSegmentBorderLineWidth"))
        #expect(segmentBoxSource.contains("NLEClipStripVisualStyle.selectedClipWaveformSurface"))
        #expect(segmentBoxSource.contains("NLEClipStripVisualStyle.selectedClipBoxStroke"))
        #expect(segmentBoxSource.contains("selectedFillPath.addRect(fillRect)"))
        #expect(segmentBoxSource.contains("selectedStrokePath.addRect(strokeRect)"))
        #expect(stripSource.contains(".background(Color.clear)"))
        #expect(!stripSource.contains("selectedClipLabelSurface"))
        #expect(!stripSource.contains("clipLabelSurface"))
        #expect(!stripSource.contains("NLEClipStripVisualStyle.selectedClipBoxStroke"))
        #expect(!stripSource.contains("clipMoveInsertionGuideX"))
        #expect(!stripSource.contains("movingClip"))
        #expect(!stripSource.contains("activeMoveClipID"))
        #expect(!stripSource.contains("clipMoveDragGesture("))
        #expect(!stripSource.contains("onMovePreviewChanged"))
    }

    @Test func waveformRemainsAboveClipFillWhileClipChromeStaysAboveTheWaveform() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let stackedSurface = try sourceSlice(
            in: waveformSource,
            from: "ZStack(alignment: .topLeading) {",
            to: ".id(waveformRenderIdentity)"
        )

        #expect(!stackedSurface.contains("nleClipBackgroundSegmentBoxes("))
        _ = try #require(stackedSurface.range(of: "waveformLayer("))
        #expect(waveformSource.contains("regularFillColor: UIColor.clear"))
        #expect(waveformSource.contains("selectedFillColor: UIColor.clear"))
        #expect(waveformSource.contains("drawsStrokes: true"))
    }

    @Test func singleClipKeepsTrimAndSelectionSurfaceReachable() {
        #expect(NLEClipStripPresentationPolicy.showsClipEditing(clipCount: 1))
        #expect(NLEClipStripPresentationPolicy.showsClipEditing(clipCount: 300))
        #expect(!NLEClipStripPresentationPolicy.showsClipEditing(clipCount: 0))
    }

    @Test func waveformRoutesSingleClipToTrimAndSelectionSurface() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let overlaySource = try sourceSlice(
            in: waveformSource,
            from: "private func nleClipOverlay(",
            to: "private func nleClipInteractionScrubExclusionRects("
        )
        let exclusionSource = try sourceSlice(
            in: waveformSource,
            from: "private func nleClipInteractionScrubExclusionRects(",
            to: "private func nleClipSegmentBoxes("
        )

        #expect(overlaySource.contains("NLEClipStripPresentationPolicy.showsClipEditing"))
        #expect(!overlaySource.contains("blocks.count > 1"))
        #expect(exclusionSource.contains("NLEClipStripPresentationPolicy.showsClipEditing"))
        #expect(!exclusionSource.contains("nleTimelineClips.count > 1"))
    }

    @Test func touchWidgetPanUsesLiveTrackpadSubtitleSyncPath() throws {
        let panelSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")
        let landscapeSource = try sourceText(
            "Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift"
        )
        let panelCallback = try sourceSlice(
            in: panelSource,
            from: "onCanonicalPlayheadFrameChanged: { frame, finished in",
            to: "onTrackpadDoubleTap:"
        )

        #expect(panelCallback.contains("callbacks.onTrackpadPlayheadScrubToFrame("))
        #expect(panelCallback.contains(".touchWidget"))
        #expect(!panelCallback.contains("callbacks.onFocusViewportCenterFrame(frame, finished)"))
        #expect(landscapeSource.contains("onCanonicalPlayheadFrameChanged: { frame, finished in"))
        #expect(landscapeSource.contains("callbacks.onTrackpadPlayheadScrubToFrame("))
        #expect(landscapeSource.contains(".touchWidget"))
        #expect(panelSource.contains(
            "onSubtitleSplitDividerFrameChanged: callbacks.onSubtitleSplitDividerScrubToFrame"
        ))
        #expect(landscapeSource.contains(
            "onSubtitleSplitDividerFrameChanged: callbacks.onSubtitleSplitDividerScrubToFrame"
        ))
    }

    @Test func playheadUsesOneSharedLineFromClipThroughSubtitleSegments() throws {
        let trackSource = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")
        let compositedSource = try sourceText(
            "Taption/UI/Release/SubtitleTimelineCompositedLayers.swift"
        )

        #expect(
            trackSource.contains(
                "showsPlayheadLine: false"
            )
        )
        #expect(
            trackSource.contains(
                "TimelinePlayheadBridgeView is the sole line owner"
            )
        )
        #expect(!trackSource.contains("let playheadTailPrimitives:"))
        #expect(!trackSource.contains("SubtitleTrackPlayheadTailOverlay("))
        #expect(!compositedSource.contains("SubtitleTrackPlayheadTailPrimitive"))
        #expect(!compositedSource.contains("SubtitleTrackPlayheadTailOverlayPolicy"))

        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        #expect(waveformSource.contains("showsPlayheadLine: false"))

        let playheadSource = try sourceText(
            "Taption/UI/Release/TimelinePlayheadOverlayComponents.swift"
        )
        #expect(playheadSource.contains("TimelinePlayheadBridgeView("))
        #expect(playheadSource.contains("TimelineTrackHostView("))
        // The overlay still owns exactly one bridge clock. It is held through
        // `TimelineRenderClockStore` because `@State private var =
        // TimelineRenderClock()` re-ran the initializer on every parent redraw
        // (667: instance_id 1...4563 in one session); `@StateObject` takes an
        // autoclosure and evaluates it once per view lifecycle.
        #expect(playheadSource.contains("@StateObject private var bridgeRenderClockStore = TimelineRenderClockStore()"))
        #expect(!playheadSource.contains("@State private var bridgeRenderClock = TimelineRenderClock()"))

        let viewportSource = try sourceText(
            "Taption/UI/Release/TimelineViewportCanvas.swift"
        )
        #expect(viewportSource.contains("if videoState.totalFrames > 0, showsPlayheadLine"))
    }

    @Test func clipTrimHandlesAreEnabledByDefaultWithDarkFlagOverride() throws {
        // Owner 2026-07-11 reversed the 2026-07-10 deferral: trim handles ship on
        // by default so the KPD-169 clip-boundary shadow-preview is reachable.
        // The AISS_NLE_CLIP_TRIM_HANDLES override still exists for controlled off.
        #expect(NLEClipTrimHandlesVisualPolicy.defaultIsEnabled == true)

        let timelineSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")
        let stripSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let exclusionSource = try sourceSlice(
            in: waveformSource,
            from: "private func nleClipInteractionScrubExclusionRects(",
            to: "private func nleClipSegmentBoxes("
        )

        #expect(timelineSource.contains("AISS_NLE_CLIP_TRIM_HANDLES"))
        #expect(stripSource.contains("clipTrimDragHandles("))
        // Selected-clip trim owns the shared seam hit target. An adjacent
        // unselected clip has no arrow and cannot steal input.
        #expect(stripSource.contains("activeTrimContext = resolveClipTrimContext(blockID, edge)"))
        #expect(stripSource.contains(".highPriorityGesture("))
        #expect(stripSource.contains("clipTrimDragGesture("))
        #expect(stripSource.contains(".zIndex(3)"))
        #expect(exclusionSource.contains("height: availableHeight"))
        #expect(exclusionSource.contains("NLEClipStripRenderWindow.indexRange("))
        #expect(exclusionSource.contains("NLEClipStripPresentationPolicy.usesOverviewLOD("))
        #expect(exclusionSource.contains("materializedBlocks = selectedBlock.map { [$0] } ?? []"))
        #expect(exclusionSource.contains("materializedBlocks = visibleRange.map { blocks[$0] }"))
        #expect(exclusionSource.contains("guard NLEClipTrimHandlesVisualPolicy.isEnabled else"))
    }

    @Test func onlyHighlightedClipShowsTrimArrows() {
        #expect(
            NLEClipTrimArrowPlaybackVisibilityPolicy.shows(
                isFeatureEnabled: true,
                isSelected: true,
                isPlaying: false
            )
        )
        #expect(
            NLEClipTrimArrowPlaybackVisibilityPolicy.shows(
                isFeatureEnabled: true,
                isSelected: true,
                isPlaying: true
            )
        )
        #expect(
            !NLEClipTrimArrowPlaybackVisibilityPolicy.shows(
                isFeatureEnabled: true,
                isSelected: false,
                isPlaying: false
            )
        )
        #expect(
            !NLEClipTrimArrowPlaybackVisibilityPolicy.shows(
                isFeatureEnabled: false,
                isSelected: true,
                isPlaying: false
            )
        )
    }

    @Test func clipStripFilenameLabelStaysOpaqueWhite() throws {
        let styleSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")
        let source = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let clipLabelSource = try sourceSlice(
            in: source,
            from: "Text(block.displayName)",
            to: ".contentShape(Rectangle())"
        )

        #expect(styleSource.contains("static var filenameForeground: Color"))
        #expect(styleSource.contains("Color.white"))
        #expect(clipLabelSource.contains("NLEClipStripVisualStyle.filenameForeground"))
        #expect(!clipLabelSource.contains(".opacity(1)"))
    }

    @Test func selectedClipFilenameStartsAfterTrimArrowInteriorEdge() {
        #expect(NLEClipStripVisualStyle.filenameHorizontalPadding == 5)
        #expect(
            NLEClipStripVisualStyle.selectedFilenameTrimInset
                == SubtitleBoundaryArrowMetrics.visibleWidth / 2
                    + NLEClipStripVisualStyle.filenameHorizontalPadding
        )
        #expect(
            NLEClipStripVisualStyle.selectedFilenameTrimInset
                > NLEClipStripVisualStyle.filenameHorizontalPadding
        )
    }

    @Test func clipKeyboardPolicyTrimsExactlyToPlayheadAndBoundsMoveTargets() {
        #expect(
            NLEClipKeyboardEditPolicy.trimResolution(
                edge: .leading,
                playheadFrame: 130,
                clipStartFrame: 100,
                clipEndFrame: 200
            ) == .init(edge: .leading, direction: .shorten, frameDelta: 30)
        )
        #expect(
            NLEClipKeyboardEditPolicy.trimResolution(
                edge: .leading,
                playheadFrame: 80,
                clipStartFrame: 100,
                clipEndFrame: 200
            ) == .init(edge: .leading, direction: .lengthen, frameDelta: 20)
        )
        #expect(
            NLEClipKeyboardEditPolicy.trimResolution(
                edge: .trailing,
                playheadFrame: 175,
                clipStartFrame: 100,
                clipEndFrame: 200
            ) == .init(edge: .trailing, direction: .shorten, frameDelta: 25)
        )
        #expect(
            NLEClipKeyboardEditPolicy.trimResolution(
                edge: .trailing,
                playheadFrame: 230,
                clipStartFrame: 100,
                clipEndFrame: 200
            ) == .init(edge: .trailing, direction: .lengthen, frameDelta: 30)
        )
        #expect(
            NLEClipKeyboardEditPolicy.trimResolution(
                edge: .leading,
                playheadFrame: 200,
                clipStartFrame: 100,
                clipEndFrame: 200
            ) == nil
        )
        #expect(NLEClipKeyboardEditPolicy.moveTargetIndex(sourceIndex: 1, clipCount: 3, offset: -1) == 0)
        #expect(NLEClipKeyboardEditPolicy.moveTargetIndex(sourceIndex: 1, clipCount: 3, offset: 1) == 2)
        #expect(NLEClipKeyboardEditPolicy.moveTargetIndex(sourceIndex: 0, clipCount: 3, offset: -1) == nil)
        #expect(NLEClipKeyboardEditPolicy.moveTargetIndex(sourceIndex: 2, clipCount: 3, offset: 1) == nil)
    }

    @Test func clipStripBodyTapSelectsAndSeeksAndAHeldBodyReordersInPlace() throws {
        let source = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let specialSource = try sourceText(
            "Taption/UI/Release/TrackpadSpecialTouchAreaView.swift"
        )

        // The UIKit scrub overlay yields the selected edge column. The handle
        // then owns one high-priority SwiftUI drag and its accessibility node.
        #expect(source.contains("private func clipTrimDragGesture("))
        #expect(source.contains("DragGesture(minimumDistance: 0)"))
        #expect(source.contains(".highPriorityGesture("))
        #expect(source.contains("handleClipTrimDirectTouch("))
        #expect(!source.contains("NLEClipTrimDirectTouchSurface"))
        #expect(source.contains("armClipTrimHandle(edge: edge)"))
        #expect(source.contains(".simultaneousGesture(clipTrimMergeProposalGesture(edge: edge, totalFrames: totalFrames))"))
        #expect(source.contains(".simultaneousGesture(clipPreviousGapDoubleTapGesture(edge: edge))"))
        #expect(!source.contains("clipMoveDragGesture("))
        #expect(!source.contains("onMoveClip:"))
        #expect(!source.contains("onMovePreviewChanged"))
        let bodyGestureSource = try sourceSlice(
            in: source,
            from: "private func clipBodyGesture(",
            to: "private func handleClipBodyTap("
        )
        #expect(bodyGestureSource.contains("SpatialTapGesture()"))
        #expect(!bodyGestureSource.contains("LongPressGesture"))
        #expect(!bodyGestureSource.contains("onBeginClipReorderMode"))
        let bodyTapSource = try sourceSlice(
            in: source,
            from: "private func handleClipBodyTap(",
            to: "nonisolated static func interactionWidth("
        )
        #expect(bodyTapSource.contains("(onSelectClipForScrub ?? onSelectClip)(block.id)"))
        #expect(!bodyTapSource.contains("onSelectClip(block.id)"))
        #expect(bodyTapSource.contains("onEdgeAutoScrollFrameNudge(targetFrame, true)"))
        #expect(bodyTapSource.contains("NLEClipTapSeekPolicy.targetFrame("))
        #expect(!source.contains("onBeginClipReorderMode"))
        #expect(!waveformSource.contains("onBeginNLEClipReorderMode"))
        #expect(!specialSource.contains("button.trackpad.clip_reorder.begin"))
        #expect(!specialSource.contains("onBeginClipReorderMode"))
        // LAYDRG1205: the held clip body reorders in place under the subtitle
        // segment hold contract; the tap/scrub body gesture itself is unchanged.
        #expect(source.contains("clipBodyReorderGesture(block: block, visualWidth: visualWidth)"))
        let reorderSource = try sourceText(
            "Taption/UI/Release/NLEClipStripView+InPlaceReorder.swift"
        )
        #expect(reorderSource.contains("minimumDuration: NLEClipInPlaceReorderPolicy.activationDuration"))
        #expect(reorderSource.contains("onEndClipReorder(cancelled)"))
        #expect(source.contains("NLEClipTrimArrowHandleView("))
        #expect(source.contains("x: leadingPlacement.touchTargetCenterX"))
        #expect(source.contains("x: trailingPlacement.touchTargetCenterX"))
        #expect(source.contains("arrowVisualOffsetX: leadingPlacement.arrowVisualOffsetX"))
        #expect(source.contains("arrowVisualOffsetX: trailingPlacement.arrowVisualOffsetX"))
        #expect(
            source.contains(
                "showsVisual:\n                !usesRetainedVectorBase"
            )
        )
        #expect(source.contains("if showsVisual {"))
        #expect(source.contains("SubtitleBoundaryArrowShape(edge: glyphEdge)"))
        #expect(source.contains(".accessibilityValue(trimPhase.accessibilityValue)"))
        #expect(source.contains("LongPressGesture("))
        #expect(source.contains("guard lengthenFrameDelta > 0 else { return }"))
        #expect(source.contains("_ = onRequestClipMergeProposal(edge, lengthenFrameDelta)"))
        let trimUpdateSource = try sourceSlice(
            in: source,
            from: "private func updateClipTrimDirectTouch(",
            to: "private func finishClipTrimDirectTouch("
        )
        #expect(sourceOrder(
            in: String(trimUpdateSource),
            first: "NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(",
            second: "guard activeTrimLongPressEdge != edge else { return }"
        ))
        #expect(!source.contains("button.nle_clip.move.previous"))
        #expect(!source.contains("button.nle_clip.move.next"))
        #expect(!source.contains("button.nle_clip.leading.lengthen"))
        #expect(!source.contains("button.nle_clip.trailing.lengthen"))
        #expect(!source.contains("diamond.fill"))
    }

    /// Owner 2026-07-22 (rev430 atomic F): the one-finger handle drag freezes the
    /// dragged clip's availability synchronously at touch-down and defers the
    /// document-visible selection (focus + seek) to the single release commit, so
    /// mid-drag mutates only the local ghost — no ContentViewModel / document /
    /// undo / autosave / composition change until release.
    @Test func clipTrimDragFreezesContextAtTouchDownAndDefersSelectionToRelease() throws {
        let source = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let beganSource = try sourceSlice(
            in: source,
            from: "private func handleClipTrimDirectTouch(",
            to: "private func updateClipTrimDirectTouch("
        )
        let changedSource = try sourceSlice(
            in: source,
            from: "private func updateClipTrimDirectTouch(",
            to: "private func finishClipTrimDirectTouch("
        )
        let commitSource = try sourceSlice(
            in: source,
            from: "private func commitClipTrimDrag(",
            to: "private func resolvedClipTrimInteractionState("
        )

        // Touch-down freezes availability synchronously by blockID; the drag
        // never re-selects mid-flight.
        #expect(beganSource.contains("activeTrimContext = resolveClipTrimContext(blockID, edge)"))
        #expect(!changedSource.contains("resolveClipTrimContext("))
        #expect(!changedSource.contains("onSelectClip("))
        // Selection is deferred to the single release commit, and only when the
        // dragged clip is not already the selected one.
        #expect(commitSource.contains("selectedAvailability?.clipID != clipID"))
        #expect(commitSource.contains("onSelectClip(clipID)"))
        #expect(commitSource.contains("let modelApplied = onAdjustClip(commit.edge, commit.direction, commit.frameDelta)"))
        // The frozen context is dropped once the drag ends / cancels.
        #expect(source.contains("activeTrimContext = nil"))
        // The ghost resolution prefers the frozen context over selectedAvailability.
        #expect(source.contains("if let context = activeTrimContext, context.edge == edge {"))
        // The panel resolves each clip's context off the clip list synchronously.
        #expect(waveformSource.contains("resolveClipTrimContext: { clipID, edge in"))
        #expect(waveformSource.contains("private func resolveClipTrimInteractionContext("))
        #expect(waveformSource.contains("NLEMulticlipTimelinePlanner.adjustmentAvailability("))
    }

    /// The waveform lane's `.highPriority` scrub overlay yields one-finger
    /// touches on a full-panel trim-handle column to the direct UIKit trim
    /// surface, while touches off every handle keep scrubbing.
    /// This mirrors `TouchView.point(inside:)`'s exclusion route
    /// (`!touchExclusionRects.contains { $0.contains(point) }`) so the handle rect
    /// owns the drag. Two-finger global pan/pinch runs on a separate recognizer
    /// and remains a physical-iPad gate.
    @Test func scrubOverlayRoutesHandleColumnTouchesToTrimOwner() {
        let handleSize = BoundaryHandleInteractionTuning.touchTargetSize
        let leadingEdgeX: CGFloat = 200
        let trailingEdgeX: CGFloat = 640
        // A full-panel exclusion column per clip edge, as the panel emits them.
        let exclusionRects = [leadingEdgeX, trailingEdgeX].map { centerX in
            NLEClipTrimScrubExclusionPolicy.edgeColumn(
                centerX: centerX,
                touchTargetWidth: handleSize,
                canvasSize: CGSize(width: 1_366, height: 120)
            )
        }
        // Mirrors TouchView.point(inside:): scrub captures a touch only when it is
        // outside every handle column; otherwise it falls through to the trim drag.
        func scrubCaptures(_ x: CGFloat) -> Bool {
            let point = CGPoint(x: x, y: 60)
            return !exclusionRects.contains { $0.contains(point) }
        }

        // On a handle column → the trim gesture owns it (scrub does NOT capture).
        #expect(!scrubCaptures(leadingEdgeX))
        #expect(!scrubCaptures(trailingEdgeX))
        // Off every handle → scrub owns it.
        #expect(scrubCaptures((leadingEdgeX + trailingEdgeX) / 2))
        #expect(scrubCaptures(leadingEdgeX - handleSize))
        #expect(scrubCaptures(trailingEdgeX + handleSize))
    }

    @Test func selectedClipTrimHandlesMatchSubtitleInteriorAndMicroExteriorGeometry() throws {
        let source = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let stripBody = try sourceSlice(
            in: source,
            from: "var body: some View {",
            to: "private var visibleBlocks:"
        )

        // Wide clips use subtitle-style interior arrows; selected micro clips
        // use the same mirrored exterior fallback and full 72x52 target.
        #expect(!stripBody.contains(".clipped()"))
        #expect(source.contains("NLEClipTrimEndcapPlacementPolicy.placement("))
        #expect(
            waveformSource.contains(
                "NLEClipTrimEndcapPlacementPolicy.placement("
            )
        )
        #expect(waveformSource.contains("protectsSharedTransitionBoundary:"))

        let handleWidth = SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth
        let arrowWidth = BoundaryHandleInteractionTuning.arrowVisibleWidth
        let leadingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .leading,
            boundaryX: 0,
            touchTargetSize: handleWidth,
            arrowVisibleWidth: arrowWidth,
            visualWidth: 120
        )
        let trailingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .trailing,
            boundaryX: 1_024,
            touchTargetSize: handleWidth,
            arrowVisibleWidth: arrowWidth,
            visualWidth: 120
        )
        let microPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .leading,
            boundaryX: 480,
            touchTargetSize: handleWidth,
            arrowVisibleWidth: arrowWidth,
            visualWidth: 20
        )
        let transitionPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .leading,
            boundaryX: 480,
            touchTargetSize: handleWidth,
            arrowVisibleWidth: arrowWidth,
            visualWidth: 20,
            protectsSharedTransitionBoundary: true
        )
        let targetShift = (handleWidth - BoundaryHandleInteractionTuning.touchTargetSize) / 2
        let interiorArrowOffset = BoundaryHandleInteractionTuning.arrowInteriorInset + arrowWidth / 2
        let microArrowOffset = arrowWidth / 2
        #expect(leadingPlacement.arrowPlacement == .interior)
        #expect(leadingPlacement.touchTargetCenterX == interiorArrowOffset + targetShift)
        #expect(leadingPlacement.arrowVisualOffsetX == -targetShift)
        #expect(trailingPlacement.arrowPlacement == .interior)
        #expect(trailingPlacement.touchTargetCenterX == 1_024 - interiorArrowOffset - targetShift)
        #expect(trailingPlacement.arrowVisualOffsetX == targetShift)
        #expect(microPlacement.arrowPlacement == .exterior)
        #expect(microPlacement.touchTargetCenterX == 480 - microArrowOffset - targetShift)
        #expect(microPlacement.arrowVisualOffsetX == targetShift)
        #expect(transitionPlacement.arrowPlacement == .interior)
        #expect(transitionPlacement.arrowVisualOffsetX == -targetShift)

        let leadingArrowCenter =
            leadingPlacement.touchTargetCenterX
                + leadingPlacement.arrowVisualOffsetX
        let trailingArrowCenter =
            trailingPlacement.touchTargetCenterX
                + trailingPlacement.arrowVisualOffsetX
        #expect(
            leadingArrowCenter - arrowWidth / 2
                == BoundaryHandleInteractionTuning.arrowInteriorInset
        )
        #expect(
            trailingArrowCenter + arrowWidth / 2
                == 1_024
                    - BoundaryHandleInteractionTuning.arrowInteriorInset
        )
        #expect(NLEClipTransitionBoundaryHitTestingPolicy.trimArrowClearance == 3)

        let leadingColumn = NLEClipTrimScrubExclusionPolicy.edgeColumn(
            centerX: leadingPlacement.touchTargetCenterX,
            touchTargetWidth: handleWidth,
            canvasSize: CGSize(width: 1_024, height: 160)
        )
        let trailingColumn = NLEClipTrimScrubExclusionPolicy.edgeColumn(
            centerX: trailingPlacement.touchTargetCenterX,
            touchTargetWidth: handleWidth,
            canvasSize: CGSize(width: 1_024, height: 160)
        )
        #expect(leadingColumn.width == handleWidth)
        #expect(trailingColumn.width == handleWidth)
        #expect(leadingColumn.height == 160)
        #expect(trailingColumn.height == 160)
    }

    @Test func selectedShortClipTrimTargetsUseTheSharedMinimumInteractionWidth() {
        let width = NLEClipStripView.interactionWidth(
            visualWidth: 64,
            isSelected: true
        )
        #expect(width == NLEClipStripView.selectedMinimumWidth)
        #expect(width == 148)
        #expect(
            NLEClipStripView.interactionWidth(
                visualWidth: 240,
                isSelected: true
            ) == 240
        )
        #expect(
            NLEClipStripView.interactionWidth(
                visualWidth: 12,
                isSelected: false
            ) == 22
        )
    }

    @Test func fullSubtitleSizedTrimTargetOwnsFirstDelta() throws {
        let stripSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        #expect(stripSource.contains("private func clipBodyGesture("))
        #expect(!stripSource.contains("clipMoveDragGesture("))
        #expect(!stripSource.contains("NLEClipTrimVisibleArrowHitShape"))
        #expect(!stripSource.contains("NLEClipTrimArrowHitTestingPolicy"))
        #expect(stripSource.contains("SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth"))
        #expect(stripSource.contains(".contentShape(Rectangle())"))
        #expect(stripSource.contains("width: hitWidth"))
        #expect(stripSource.contains("height: trimHandleSurfaceHeight"))
        #expect(waveformSource.contains("height: availableHeight"))
    }

    @Test func transitionBoundaryKeepsA44PointTapTargetAndBottomAligned18PointVisual() throws {
        let bounds = CGRect(x: 0, y: 0, width: 44, height: 44)
        #expect(NLEClipTransitionBoundaryHitTestingPolicy.hitRect(in: bounds) == bounds)
        #expect(NLEClipTransitionBoundaryHitTestingPolicy.visualSize == 18)

        let source = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        #expect(source.contains("width: NLEClipTransitionBoundaryHitTestingPolicy.visualSize"))
        #expect(source.contains(".frame(width: 44, height: 44)"))
        #expect(
            source.contains(
                "y: Self.height"
            )
        )
    }

    @Test func hardCutBoundaryUsesIdleChromeForSelectionAndPress() throws {
        let source = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let style = try sourceSlice(
            in: source,
            from: "private struct NLEClipTransitionBoundaryButtonStyle",
            to: "struct NLEClipTransitionBowtieShape"
        )
        let boundary = try sourceSlice(
            in: source,
            from: "private func sharedTransitionBoundaryControl(",
            to: "private func protectedTrimEdge("
        )
        let appliedTransition = try sourceSlice(
            in: source,
            from: "private func transitionSegmentControl(",
            to: "private func sharedTransitionBoundaryControl("
        )

        #expect(style.contains("isSelected: false"))
        #expect(style.contains("isPressed: false"))
        #expect(style.contains("isHighlighted: false"))
        #expect(!style.contains("let isSelected"))
        #expect(!style.contains("configuration.isPressed"))
        #expect(boundary.contains("NLEClipTransitionBoundaryButtonStyle()"))
        #expect(!boundary.contains("isSelected: selectedTransitionPair"))
        #expect(appliedTransition.contains("isSelected: isSelected"))
    }

    @Test func visibleTrimArrowKeepsPriorityAtSharedTransitionBoundary() {
        let sharedBoundary = NLEClipTrimEndcapPlacementPolicy.placement(
            edge: .leading,
            boundaryX: 100,
            touchTargetSize: SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth,
            arrowVisibleWidth: BoundaryHandleInteractionTuning.arrowVisibleWidth,
            visualWidth: 20,
            protectsSharedTransitionBoundary: true
        )
        let sharedArrowCenter = sharedBoundary.touchTargetCenterX
            + sharedBoundary.arrowVisualOffsetX
        #expect(sharedBoundary.arrowPlacement == .interior)
        #expect(
            sharedArrowCenter - BoundaryHandleInteractionTuning.arrowVisibleWidth / 2
                == 100 + NLEClipTransitionBoundaryHitTestingPolicy.visualSize / 2
                    + NLEClipTransitionBoundaryHitTestingPolicy.trimArrowClearance
        )

        let transitionBounds = CGRect(x: 0, y: 0, width: 44, height: 44)
        #expect(
            NLEClipTransitionBoundaryHitTestingPolicy.hitRect(
                in: transitionBounds,
                protectingTrimEdge: .trailing
            ) == CGRect(x: 0, y: 0, width: 22, height: 44)
        )
        #expect(
            NLEClipTransitionBoundaryHitTestingPolicy.hitRect(
                in: transitionBounds,
                protectingTrimEdge: .leading
            ) == CGRect(x: 22, y: 0, width: 22, height: 44)
        )
    }

    @Test func transitionProjectionReservesAnIndependentSegmentBetweenClips() {
        let blocks = [
            NLEMulticlipTimelinePlanner.ClipStripBlock(
                id: "left",
                displayName: "left",
                timelineStartFrame: 0,
                timelineEndFrame: 60,
                leadingFraction: 0,
                widthFraction: 0.5,
                isSelected: true
            ),
            NLEMulticlipTimelinePlanner.ClipStripBlock(
                id: "right",
                displayName: "right",
                timelineStartFrame: 60,
                timelineEndFrame: 120,
                leadingFraction: 0.5,
                widthFraction: 0.5,
                isSelected: false
            )
        ]
        let clips = [
            makeNLESaveClip(
                id: "left",
                order: 0,
                sourcePath: "/tmp/left.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "right",
                order: 1,
                sourcePath: "/tmp/right.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            )
        ]
        let pair = NLEClipTransitionPair(
            leftClipID: "left",
            rightClipID: "right"
        )
        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: clips,
            transitions: [
                NLEClipTransition(
                    leftClipID: "left",
                    rightClipID: "right",
                    durationFrames: 20
                )
            ]
        )
        let projected = NLEClipTransitionStripProjection.blocks(
            blocks,
            projection: projection,
            selectedTransitionPair: pair
        )

        #expect(projection.totalFrames == 100)
        #expect(projection.overlaps.first?.durationFrames == 20)
        #expect(projected.map(\.timelineStartFrame) == [0, 60])
        #expect(projected.map(\.timelineEndFrame) == [40, 100])
        #expect(projected.map(\.leadingFraction) == [0, 0.6])
        #expect(projected.map(\.widthFraction) == [0.4, 0.4])
        #expect(projected.allSatisfy { !$0.isSelected && !$0.deletableTrailingBoundary })
    }

    @Test @MainActor func overviewLODRetainsTheSelectedTransitionControl() {
        let blocks = [
            NLEMulticlipTimelinePlanner.ClipStripBlock(
                id: "left",
                displayName: "left",
                timelineStartFrame: 0,
                timelineEndFrame: 60,
                leadingFraction: 0,
                widthFraction: 0.5,
                isSelected: true
            ),
            NLEMulticlipTimelinePlanner.ClipStripBlock(
                id: "right",
                displayName: "right",
                timelineStartFrame: 60,
                timelineEndFrame: 120,
                leadingFraction: 0.5,
                widthFraction: 0.5,
                isSelected: false
            )
        ]
        let clips = [
            makeNLESaveClip(
                id: "left",
                order: 0,
                sourcePath: "/tmp/left.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "right",
                order: 1,
                sourcePath: "/tmp/right.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            )
        ]
        let transition = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            durationFrames: 20
        )
        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: clips,
            transitions: [transition]
        )
        let cache = NLEClipStripPresentationCacheOwner()
        let presentation = cache.presentation(
            canonicalBlocks: blocks,
            timelineRevision: 1,
            totalFrames: 120,
            projection: projection,
            projectionKey: NLEClipTransitionProjectionKey(
                topologyRevision: 1,
                transitionRevision: 1,
                inputFingerprint: 1
            ),
            transitions: [transition],
            selectedClipID: nil,
            selectedTransitionPair: transition.pair,
            isPlaying: false,
            showsBlocks: true
        )

        #expect(presentation.selectedBlock == nil)
        #expect(
            presentation.selectedTransitionOverlap?.transition.pair
                == transition.pair
        )
        #expect(
            presentation.selectedTransitionSeamFrame
                == projection.overlaps.first?.editPointFrame
        )
        let hardCut = cache.presentation(
            canonicalBlocks: blocks,
            timelineRevision: 1,
            totalFrames: 120,
            projection: nil,
            projectionKey: NLEClipTransitionProjectionKey(
                topologyRevision: 1,
                transitionRevision: 2,
                inputFingerprint: 2
            ),
            transitions: [],
            selectedClipID: nil,
            selectedTransitionPair: transition.pair,
            isPlaying: false,
            showsBlocks: true
        )
        #expect(hardCut.selectedTransitionOverlap == nil)
        #expect(hardCut.selectedTransitionSeamFrame == 60)
    }

    @Test func denseTransitionOverlapLookupVisitsOnlyVisibleWindow() throws {
        let overlaps = (0..<1_288).map { index in
            let startFrame = index * 30 + 10
            let transition = NLEClipTransition(
                leftClipID: "clip_\(index)",
                rightClipID: "clip_\(index + 1)",
                durationFrames: 10
            )
            return NLEClipTransitionOverlap(
                transition: transition,
                timelineStartFrame: startFrame,
                timelineEndFrame: startFrame + 10,
                editPointFrame: startFrame + 5,
                leftSideFrameCount: 5,
                rightSideFrameCount: 5
            )
        }

        let overlapIndex = TimelineIntervalIndex(
            overlaps.enumerated().map { index, overlap in
                (
                    id: index,
                    start: overlap.timelineStartFrame,
                    end: overlap.timelineEndFrame
                )
            }
        )
        let range = try #require(
            overlapIndex.candidateIndexRange(
                overlapping: 15_000...15_090
            )
        )

        #expect(range == 500...502)
        #expect(range.count == 3)
        #expect(overlaps[range.lowerBound].timelineEndFrame >= 15_000)
        #expect(overlaps[range.upperBound].timelineStartFrame <= 15_090)
    }

    @Test func transitionSnapProjectionAddsStartCenterEndAndRipplesExistingCuts() {
        let clips = [
            makeNLESaveClip(
                id: "left",
                order: 0,
                sourcePath: "/tmp/left.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "middle",
                order: 1,
                sourcePath: "/tmp/middle.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "right",
                order: 2,
                sourcePath: "/tmp/right.mov",
                startFrame: 120,
                endFrame: 180,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            )
        ]
        let base = TimelineCutBoundaryCandidateStore.exact(
            frames: [60, 90, 120],
            totalFrames: 180
        )
        let projected = NLEClipTransitionSnapCandidateProjection.store(
            base: base,
            clips: clips,
            transitions: [
                NLEClipTransition(
                    leftClipID: "left",
                    rightClipID: "middle",
                    durationFrames: 20
                ),
                NLEClipTransition(
                    leftClipID: "middle",
                    rightClipID: "right",
                    durationFrames: 10
                )
            ]
        )

        #expect(base.exactFrames == Set([60, 90, 120]))
        #expect(projected.totalFrames == 150)
        #expect(Set([40, 50, 60]).isSubset(of: projected.exactFrames))
        #expect(Set([90, 95, 100]).isSubset(of: projected.exactFrames))
        #expect(projected.exactFrames.contains(70))
        #expect(projected.candidates.filter { $0.frame == 50 }.count == 1)
        #expect(projected.candidates.filter { $0.frame == 95 }.count == 1)
    }

    @Test func projectedClipEdgeKeepsExplicitSilenceOriginOutOfSubtitleAutoSnap() {
        let clips = [
            makeNLESaveClip(
                id: "left", order: 0, sourcePath: "/tmp/source.mov",
                startFrame: 0, endFrame: 60,
                sourceStartFrame: 0, sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "right", order: 1, sourcePath: "/tmp/source.mov",
                startFrame: 60, endFrame: 120,
                sourceStartFrame: 60, sourceEndFrame: 120,
                sourceMediaFrameCount: 120
            )
        ]
        let base = TimelineCutBoundaryCandidateStore(
            candidates: [.init(frame: 60, kind: .exact, origin: .silence)],
            totalFrames: 120
        )
        let projected = NLEClipTransitionSnapCandidateProjection.store(
            base: base, clips: clips, transitions: []
        )
        #expect(projected.candidates.first { $0.frame == 60 }?.origin == .silence)
        #expect(!projected.subtitleAutoSnapFrames.contains(60))
    }

    @Test func projectedClipFrameResolvesToCanonicalFrameAfterDissolveRipple() {
        let clips = [
            makeNLESaveClip(
                id: "left",
                order: 0,
                sourcePath: "/tmp/left.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "right",
                order: 1,
                sourcePath: "/tmp/right.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            )
        ]
        let transitions = [
            NLEClipTransition(
                leftClipID: "left",
                rightClipID: "right",
                durationFrames: 20
            )
        ]

        let resolved = NLEClipTransitionEngineAdapter.canonicalFrameResolution(
            atProjectedFrame: 80,
            preferredClipID: "right",
            clips: clips,
            transitions: transitions
        )
        #expect(resolved?.clipID == "right")
        #expect(resolved?.projectedClipStartFrame == 40)
        #expect(resolved?.canonicalClipStartFrame == 60)
        #expect(resolved?.canonicalFrame == 100)
        #expect(
            NLEClipTransitionEngineAdapter.canonicalFrameResolution(
                atProjectedFrame: 45,
                clips: clips,
                transitions: transitions
            ) == nil
        )
    }

    @Test func splitRetargetsOnlyTheOriginalOutgoingTransition() {
        let incoming = NLEClipTransition(
            leftClipID: "before",
            rightClipID: "original",
            durationFrames: 6
        )
        let outgoing = NLEClipTransition(
            leftClipID: "original",
            rightClipID: "after",
            durationFrames: 8
        )

        let retargeted = NLEClipTransitionEngineAdapter.retargetingTransitionsAfterSplit(
            originalClipID: "original",
            rightClipID: "split_right",
            transitions: [incoming, outgoing]
        )

        #expect(retargeted[0].pair == incoming.pair)
        #expect(retargeted[1].leftClipID == "split_right")
        #expect(retargeted[1].rightClipID == "after")
        #expect(!retargeted.contains { transition in
            transition.leftClipID == "original"
                && transition.rightClipID == "split_right"
        })
    }

    @Test func transitionSegmentIsIndependentPropertyOnlyAndBowtieFilled() throws {
        let source = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let transitionSegment = try sourceSlice(
            in: source,
            from: "private func transitionSegmentControl(",
            to: "private func sharedTransitionBoundaryControl("
        )
        #expect(source.contains("ForEach(visibleTransitionSegments)"))
        #expect(source.contains("if let cachedSelectedTransitionOverlap"))
        #expect(transitionSegment.contains(".fill(Color.green.opacity(0.50))"))
        #expect(transitionSegment.contains("NLEClipTransitionTimelineMaskShape("))
        #expect(transitionSegment.contains("NLEClipTransitionBoundaryHitTestingPolicy.visualSize * 1.3"))
        #expect(transitionSegment.contains("height: trimHandleSurfaceHeight"))
        #expect(transitionSegment.contains("private func transitionAppliedButton("))
        #expect(transitionSegment.contains("nle_clip_transition_applied_button_tapped"))
        #expect(transitionSegment.contains("BoundaryHandleInteractionTuning.touchTargetSize"))
        #expect(transitionSegment.contains("y: trimHandleSurfaceHeight / 2"))
        #expect(!transitionSegment.contains(".frame(height: 1)"))
        #expect(!transitionSegment.contains("y: Self.height / 2"))
        #expect(source.contains("x: contentX(forFrame: boundary.seamFrame)"))
        #expect(source.contains("y: Self.height"))
        #expect(!source.contains("transitionResizeHandle("))
        #expect(!source.contains("transitionResizeGesture("))
        #expect(!source.contains("onResizeClipTransition"))
        #expect(source.contains("onSelectClipTransition("))

        let subtitleTrack = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        #expect(subtitleTrack.contains("SubtitleFrameTrackDissolveOverlayLayer("))
        #expect(subtitleTrack.contains("ForEach(overlaps, id: \\.transition.pair)"))
        #expect(subtitleTrack.contains("NLEClipTransitionTimelineMaskShape("))
        #expect(subtitleTrack.contains(".fill(Color.green.opacity(0.50))"))
        #expect(subtitleTrack.contains("height: segmentBlockHeight"))
    }

    @Test func liveSubtitleMoveRetainsTheAlreadyPresentedPixelRow() throws {
        let source = try sourceText("Taption/UI/Release/TimelineTrackHostView.swift")
        #expect(source.contains("if isLiveMoveSegment, let appliedRect"))
        #expect(source.contains("y: appliedRect.minY"))
        #expect(source.contains("height: appliedRect.height"))
        #expect(source.contains("x: alignedRect.minX"))
        #expect(source.contains("width: alignedRect.width"))
    }

    @Test func videoTransportLongPressRunsAlongsideButtonAndSuppressesReleaseTap() throws {
        let source = try sourceText("Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift")
        // VideoTransportButton and its eraser icon close the transport file.
        let start = try #require(source.range(of: "struct VideoTransportButton: View"))
        let body = source[start.lowerBound...]

        #expect(body.contains("Button {"))
        #expect(body.contains(".simultaneousGesture("))
        // Owner spec (07-18 review A4): toggle-capable buttons hold 0.5s (Play 1s),
        // fast scan 0.32s — the pin follows the conditional duration.
        #expect(body.contains("longPressToggle != nil ? longPressToggleDuration : 0.32"))
        #expect(body.contains("VideoTransportHoldAccelerationPolicy"))
        #expect(body.contains("DragGesture(minimumDistance: 0)"))
        #expect(body.contains("guard firesActionOnTouchDown, isEnabled else { return }"))
        #expect(body.contains("\"action_invoked_before_touch_up\": .bool(true)"))
        #expect(body.contains("\"dispatch_count\": .int(1)"))
        #expect(body.contains("suppressReleaseTap = true"))
        #expect(body.contains("suppressReleaseTap = false"))
        #expect(body.contains(".disabled(!isEnabled && longPressToggle == nil)"))
        #expect(body.contains("editorInterfaceSettings.palette.playbackSliceInk("))
        #expect(!body.contains(".onLongPressGesture("))
    }

    @Test func clipTrimDragChangedUsesStagedPreviewAndBoundedCommitOnlyOnEnd() throws {
        let source = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let changedSource = try sourceSlice(
            in: source,
            from: "private func updateClipTrimDirectTouch(",
            to: "private func finishClipTrimDirectTouch("
        )
        let endedSource = try sourceSlice(
            in: source,
            from: "private func finishClipTrimDirectTouch(",
            to: "private func armClipTrimHandle("
        )
        let commitSource = try sourceSlice(
            in: source,
            from: "private func commitClipTrimDrag(",
            to: "private func resolvedClipTrimInteractionState("
        )

        #expect(changedSource.contains("updateClipTrimDragPreview("))
        #expect(!changedSource.contains("commitClipTrimDrag("))
        #expect(!changedSource.contains("onAdjustClip("))
        #expect(source.contains("NLEClipTrimStagedInteractionPolicy.preview("))
        #expect(endedSource.contains("commitClipTrimDrag("))
        #expect(commitSource.contains("guard let ghost = resolveClipTrimGhost("))
        #expect(commitSource.contains("let commit = ghost.commit else"))
        #expect(commitSource.contains("onAdjustClip(commit.edge, commit.direction, commit.frameDelta)"))
        #expect(changedSource.contains("updateClipTrimEdgeAutoScrollSession(dragScreenX: dragViewportX)"))
        #expect(sourceOrder(
            in: String(changedSource),
            first: "updateClipTrimDragPreview(",
            second: "updateClipTrimEdgeAutoScrollSession(dragScreenX: dragViewportX)"
        ))
        #expect(source.contains("trimEdgeAutoScrollClock.start(immediateTickInterval: 1.0 / 60.0)"))
        #expect(source.contains("trimEdgeAutoScrollClock.stop()"))
        #expect(source.contains("trimEdgeAutoScrollSession.currentFrame = nudge.targetFrame"))
        #expect(source.contains("button.nle_clip.edge_auto_scroll_replay"))
        #expect(source.contains("runClipTrimEdgeAutoScrollReplay()"))
    }

    @Test func edgeAutoScrollModifierStartsWhenItAppearsAlreadyActive() throws {
        // The modifier was extracted from SubtitleFrameTrackView into its own file.
        let modifierSource = try sourceText("Taption/UI/Release/TimelineDragEdgeAutoScrollModifier.swift")
        let appearSource = try sourceSlice(
            in: modifierSource,
            from: ".onAppear {",
            to: ".onChange(of: isActive)"
        )

        #expect(appearSource.contains("refreshTick()"))
        #expect(appearSource.contains("if isActive"))
        #expect(appearSource.contains("clock.start()"))
    }

    @Test func wholeSubtitleMoveConsumesEdgeScrollIntoItsPreviewTarget() throws {
        let trackSource = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")
        let managerSource = try sourceText(
            "Taption/UX/Release/SubtitleFrameTrackGestureManager+Move.swift"
        )

        #expect(trackSource.contains("onContentOffsetConsumed: { consumedDelta in"))
        #expect(trackSource.contains("consumeWholeSegmentMoveAutoScroll("))
        #expect(trackSource.contains("dragScreenX: gestureManager.activeSegmentMoveDragScreenX"))
        #expect(trackSource.contains("? .edgeProximity\n                        : .constantMaximum"))
        #expect(trackSource.contains("constantMaximumSlotBands:"))
        #expect(trackSource.contains("visibleSlotRects: visibleRenderBlocks.compactMap"))
        #expect(trackSource.contains("dx: layout.contentOffsetX"))
        #expect(trackSource.contains("SubtitleSegmentMoveEdgeAutoScrollPolicy\n                            .maximumVelocity"))
        #expect(managerSource.contains("wholeSegmentMoveAutoScrollContentOffsetDelta"))
        #expect(managerSource.contains("refreshFingerAnchoredAutoScrollFrameDelta("))
        #expect(managerSource.contains("targetStartFrame + wholeSegmentMoveAutoScrollFrameDelta"))
        #expect(managerSource.contains("latestSegmentMoveGestureTargetStartFrame"))
        #expect(managerSource.contains("latestSelectionMoveGestureTargetStartFrame"))
    }

    @Test func waveformPanelHostsUnifiedClipStripOverlay() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let timelineSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let viewportSource = try sourceText(
            "Taption/UI/Release/TimelineViewportCanvas.swift"
        )

        #expect(waveformSource.contains("private func nleClipOverlay("))
        #expect(waveformSource.contains("private func nleClipRetainedOverlay("))
        #expect(waveformSource.contains("private func nleClipTrimGhostForeground("))
        #expect(waveformSource.contains("private func nleClipWidgetSegmentBoxes("))
        #expect(waveformSource.contains("NLEClipStripView("))
        #expect(waveformSource.contains("\"waveform_clip_overlay\""))
        #expect(waveformSource.contains("spineClips: spineClips"))
        #expect(waveformSource.contains("spineClipSurface: clipSurfaceConfig"))
        #expect(viewportSource.contains("TimelineClipSurfaceHostView("))
        #expect(
            waveformSource.contains(
                "usesRetainedVectorBase:"
            )
        )
        #expect(
            waveformSource.contains(
                "TimelineClipSurfaceLayerPolicy.isEnabled"
            )
        )
        #expect(viewportSource.contains("if let foregroundContent"))
        #expect(waveformSource.contains("trimHandleSurfaceHeight: waveformHeight"))
        #expect(waveformSource.contains(".frame(width: layout.contentWidth, height: waveformHeight)"))
        #expect(waveformSource.contains("nleClipSegmentBoxes("))
        #expect(waveformSource.contains("clipSegmentBorderLineWidth = 1 / max(displayScale, 1)"))
        #expect(waveformSource.contains("NLEClipStripVisualStyle.clipBoxStroke"))
        #expect(waveformSource.contains("TimelineRenderPerformanceTuning.usesAsyncWaveformCanvas"))
        #expect(!waveformSource.contains("selectedClipWaveformRange()"))
        #expect(waveformSource.contains("scrubGesturePriority: .highPriority"))
        #expect(waveformSource.contains("scrubTouchExclusionRects: { layout, size in"))
        #expect(waveformSource.contains("nleClipInteractionScrubExclusionRects("))
        #expect(waveformSource.contains("BoundaryHandleInteractionTuning.touchTargetSize"))
        #expect(waveformSource.contains("NLEClipTrimScrubExclusionPolicy.edgeColumn("))
        #expect(waveformSource.contains("geometry.startX + layout.contentOffsetX"))
        #expect(waveformSource.contains("geometry.endX + layout.contentOffsetX"))
        #expect(waveformSource.contains("NLEClipStripPresentationPolicy.usesOverviewLOD("))
        #expect(waveformSource.contains("materializedBlocks = selectedBlock.map { [$0] } ?? []"))
        #expect(waveformSource.contains("materializedBlocks = visibleRange.map { blocks[$0] }"))
        // The clip trim and subtitle boundary guides share red/dash/glow. Clip
        // trim alone adds the owner-approved one physical pixel of core width.
        #expect(
            waveformSource.contains(
                "editorInterfaceSettings.palette.destructiveAccent\n                    .opacity(TimelineDestinationGuideVisual.strokeOpacity)"
            )
        )
        #expect(waveformSource.contains("let guideLineWidth = TimelineDestinationGuideVisual.clipTrimLineWidth"))
        #expect(waveformSource.contains("lineWidth: guideLineWidth"))
        #expect(waveformSource.contains("dash: TimelineDestinationGuideVisual.dash"))
        #expect(!waveformSource.contains("lineWidth: 2.2"))
        #expect(waveformSource.contains("onSelectClipTransition: onSelectNLEClipTransition"))
        #expect(!waveformSource.contains("onResizeClipTransition:"))
        #expect(!waveformSource.contains("onBeginNLEClipReorderMode"))
        #expect(!timelineSource.contains("private func nleClipStrip(viewportWidth: CGFloat)"))
        #expect(!timelineSource.contains("nleClipStrip(viewportWidth: timelineContentWidth)"))
        #expect(waveformSource.contains("onCloseSelectedNLEClipPreviousGap"))
        #expect(timelineSource.contains("let onClosePreviousGap: (String) -> Bool"))
        #expect(timelineSource.contains("onClosePreviousGap(\"nle_clip_leading_double_tap\")"))
        #expect(!timelineSource.contains("nle_clip_leading_drag_snap"))
        #expect(timelineSource.contains("guard let ghost = resolveClipTrimGhost("))
        #expect(timelineSource.contains("let commit = ghost.commit else"))
        #expect(timelineSource.contains("let modelApplied = onAdjustClip(commit.edge, commit.direction, commit.frameDelta)"))
    }

    @Test func trimPreviewKeepsOriginAndDestinationArrowsBelowWaveform() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let surfaceSource = try sourceText("Taption/UI/Release/TimelineTrackHostView.swift")
        let timelineSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")

        #expect(waveformSource.contains("clipTrimGhostArrowOverlay("))
        #expect(waveformSource.contains("boundaryArrowIdleFill"))
        #expect(waveformSource.contains("originEchoOpacity"))
        #expect(waveformSource.contains("allowsHitTesting(false)"))
        #expect(surfaceSource.contains("sourceBoundaryArrowLayer"))
        #expect(surfaceSource.contains("boundaryCentredHandlePath("))
        #expect(surfaceSource.contains("hidesTrimArrowsDuringPreview"))
        #expect(timelineSource.contains("activeTrimInteractionState.phase != .editingPreview"))
    }

    @Test func uiBatch3OwnerChromeMetricsStayPinned() throws {
        let boundarySource = try sourceText("Taption/UI/Release/EditorWidgetLayoutHandleView.swift")
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let badgeSource = try sourceText("Taption/UI/Release/VideoPlayerPanelOverlays.swift")
        let playerSource = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        let subtitlePanelSource = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let helpSource = try sourceText("Taption/UI/Release/Components/Help/HelpScreenView.swift")

        #expect(boundarySource.contains("struct EditorPanelBoundaryLayer: View"))
        #expect(boundarySource.contains("EditorTopChromePresentation.interWidgetDividerThickness"))
        #expect(boundarySource.contains("x: layout.horizontalSplitX"))
        #expect(boundarySource.contains(
            "y: topReservedHeight + EditorTopChromePresentation.topMenuBarHeight"
        ))
        #expect(boundarySource.contains(
            "layout.verticalSplitY - EditorTopChromePresentation.topMenuBarHeight"
        ))
        #expect(boundarySource.contains("width: layout.splitHandleReservedWidth"))
        #expect(boundarySource.contains("x: layout.topHorizontalInset + layout.subtitleWidth"))
        #expect(!boundarySource.contains(".fill(editorInterfaceSettings.palette.topMenuBarBackground)"))
        #expect(boundarySource.contains(".fill(editorInterfaceSettings.palette.panelBackground)"))
        #expect(boundarySource.contains("y: topReservedHeight + layout.verticalSplitY"))
        #expect(rowSource.contains(".frame(width: SubtitleEditorRowWarningPresentation.reservedWidth)"))
        #expect(rowSource.contains("SubtitleEditorPanelLayoutMetrics.timeTagPairHorizontalInset"))
        // ui356-B6a superseded the fixed 82/98 × 30 badge box with a text-hugging
        // `.fixedSize()` badge; pin the current content-sized contract instead of
        // the retired fixed frame (stale assertion left by the 356 batch).
        #expect(!badgeSource.contains(".frame(width: compact ? 82 : 98, height: 30"))
        #expect(badgeSource.contains(".accessibilityIdentifier(\"label.video.position\")"))
        #expect(!playerSource.contains(".padding(.leading, 1)"))
        #expect(!playerSource.contains(".padding(.bottom, 1)"))
        #expect(playerSource.contains("? chromeStyle.panelBackgroundAlt"))
        #expect(playerSource.contains(": chromeStyle.panelBackground"))
        #expect(playerSource.contains(
            "EditorLayoutSplitHandleMetrics.videoBadgeInsets("
        ))
        #expect(playerSource.contains(
            "spacing: EditorTopChromePresentation.topRailVisibleGap"
        ))
        #expect(playerSource.contains(
            ".leading,\n                            EditorTopChromePresentation.topRailVisibleGap"
        ))
        #expect(subtitlePanelSource.contains(
            "HStack(spacing: EditorTopChromePresentation.roundControlFrameSpacing)"
        ))
        #expect(subtitlePanelSource.contains(
            "EditorTopChromePresentation.roundControlVisualInset"
        ))
        #expect(subtitlePanelSource.contains(
            "EditorTopChromePresentation.roundControlTrailingInset"
        ))
        #expect(!helpSource.contains("Color(red: 0.02, green: 0.022, blue: 0.026)"))
    }

    // ui357-B2: both owner-marked horizontal dividers use the canonical
    // vertical-divider metric (palette.divider @ interWidgetDividerThickness).
    @Test func uiBatch357CanonicalHorizontalDividersStayPinned() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let timelineSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")

        // (2a) subtitle-editor bottom / timeline top: only the shared outer
        // boundary layer owns this rule. The waveform no longer subtracts or
        // draws a second internal copy (which made the right half thicker).
        #expect(!waveformSource.contains(
            "- EditorTopChromePresentation.interWidgetDividerThickness"
        ))
        #expect(!waveformSource.contains("- rulerHeight - rulerDividerHeight - 1)"))

        // (2b) waveform/global-segment bottom / touch-surface top: a canonical
        // divider line at the shared boundary.
        let touchTopDividerSlice = try sourceSlice(
            in: timelineSource,
            from: "ui357-B2: the waveform/global-segment bottom",
            to: ".onAppear {"
        )
        #expect(touchTopDividerSlice.contains(".fill(editorInterfaceSettings.palette.divider)"))
        #expect(touchTopDividerSlice.contains(
            "height: EditorTopChromePresentation.interWidgetDividerThickness"
        ))
    }

    @Test func waveformClipSegmentBoxesRenderAsSingleCanvasPrimitive() throws {
        let source = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let segmentBoxSource = try sourceSlice(
            in: source,
            from: "private func nleClipSegmentBoxes(",
            to: "@MainActor"
        )

        #expect(segmentBoxSource.contains("Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncWaveformCanvas)"))
        #expect(segmentBoxSource.contains("var regularFillPath = Path()"))
        #expect(segmentBoxSource.contains("var regularStrokePath = Path()"))
        #expect(segmentBoxSource.contains("with: .color(NLEClipStripVisualStyle.inactiveClipWaveformSurface)"))
        #expect(segmentBoxSource.contains("with: .color(NLEClipStripVisualStyle.clipBoxStroke)"))
        // The selected clip's highlight lives in this same Canvas as two more
        // batched paths — see
        // `fullHeightClipSurfaceOwnsSelectionAndRailOnlyOwnsReorderChrome`, which
        // is the contract that moved selection rendering here so the filename rail
        // could stop splitting the waveform into two tinted bands. The old
        // "no selected* paths" expectations predate that move and asserted the
        // opposite. What this test still owns is the *primitive count*: four
        // accumulated paths for the whole strip, never one view per block.
        #expect(segmentBoxSource.contains("var selectedFillPath = Path()"))
        #expect(segmentBoxSource.contains("var selectedStrokePath = Path()"))
        #expect(segmentBoxSource.contains("with: .color(NLEClipStripVisualStyle.selectedClipWaveformSurface)"))
        #expect(segmentBoxSource.contains("with: .color(NLEClipStripVisualStyle.selectedClipBoxStroke)"))
        #expect(segmentBoxSource.contains("usesResidentStaticSurface: retainedWindow != nil"))
        #expect(segmentBoxSource.contains(
            "TimelineRenderPerformanceTuning.usesTimelineClipBoxDrawingGroup"
        ))
        #expect(!segmentBoxSource.contains("Color.blue.opacity(0.5)"))
        #expect(!segmentBoxSource.contains("ForEach(blocks)"))
        #expect(!segmentBoxSource.contains("RoundedRectangle("))
    }

    @Test func boundedRulerWaveformAndClipArtworkUseIndependentResidentGPUSurfaces() throws {
        let tuningSource = try sourceText(
            "Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift"
        )
        let rulerSource = try sourceText("Taption/UI/Release/TimelineRulerView.swift")
        let waveformSource = try sourceText("Taption/UI/Release/DetailedWaveformView.swift")
        let hostSource = try sourceText("Taption/UI/Release/TimelineTrackHostView.swift")

        #expect(tuningSource.contains("defaultUsesTimelineRulerDrawingGroup = true"))
        #expect(tuningSource.contains("defaultUsesTimelineWaveformDrawingGroup = true"))
        #expect(tuningSource.contains("defaultUsesTimelineClipBoxDrawingGroup = true"))
        #expect(rulerSource.contains(
            "TimelineRenderPerformanceTuning.usesTimelineRulerDrawingGroup"
        ))
        #expect(waveformSource.contains(
            "TimelineRenderPerformanceTuning.usesTimelineWaveformDrawingGroup"
        ))
        #expect(hostSource.contains("func timelineResidentStaticDrawingGroupIfNeeded("))
        #expect(hostSource.contains(
            "Callers must keep selection, trim and gesture overlays"
        ))
        #expect(hostSource.contains("contentController.view.transform = transform"))
        #expect(
            hostSource.contains(
                "contentController.view.layer.setAffineTransform(transform)"
            )
        )
    }

    @Test func waveformLoadingStateUsesFallbackTimelineImmediately() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let fallbackSource = try sourceSlice(
            in: waveformSource,
            from: "WaveformFallbackTimelineView(",
            to: ".accessibilityValue(loadState.accessibilityValue)"
        )

        #expect(waveformSource.contains("loadState.isLoading || loadState.usesFallbackTimeline"))
        #expect(waveformSource.contains("WaveformFallbackTimelineView("))
        #expect(waveformSource.contains("AppUIStrings.loadingWaveformMessage"))
        #expect(waveformSource.contains("AppUIStrings.waveformFallbackMessage"))
        #expect(fallbackSource.contains("fallbackViewportPinnedOffsetX("))
        #expect(fallbackSource.contains("contentOffsetX: layout.contentOffsetX"))
        #expect(waveformSource.contains("WaveformPanelRenderIdentity"))
        #expect(waveformSource.contains("WaveformPanelViewportRenderIdentity"))
        #expect(waveformSource.contains(".id(waveformRenderIdentity)"))
        #expect(!waveformSource.contains(".id(waveformViewportIdentity)"))
        #expect(waveformSource.contains("spineWaveformSurface:"))
        #expect(waveformSource.contains("TimelineWaveformGPUSceneConfiguration"))
        #expect(waveformSource.contains("contentInvalidationID: AnyHashable(waveformRenderIdentity)"))
        #expect(!waveformSource.contains("TimelineViewportCanvas(") || sourceOrder(in: waveformSource, first: "TimelineViewportCanvas(", second: "contentInvalidationID: AnyHashable(waveformRenderIdentity)"))
        #expect(waveformSource.contains("let contentFingerprint: UInt64"))
        #expect(waveformSource.contains("timelineTotalFrames: timelineTotalFrames"))
        #expect(waveformSource.contains("let timelineTotalFrames: Int"))
        #expect(waveformSource.contains("let timelineDurationMicros: Int64"))
        #expect(waveformSource.contains("timelineDuration: authoritativeWaveformDuration"))
        #expect(waveformSource.contains("self.timelineTotalFrames = max(1, timelineTotalFrames)"))
        // The placeholder call now lives in the composition-rebuild split (it was
        // pinned to ContentViewModel+NLERuntimeMedia.swift and to a one-line call
        // shape; both changed when the call gained `preservesExistingWaveform:`).
        let compositionRebuildSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+NLECompositionRebuild.swift"
        )
        #expect(compositionRebuildSource.contains("beginNLEMultisourceWaveformPlaceholder("))
        #expect(compositionRebuildSource.contains("clipCount: clips.count"))
    }

    @Test func waveformFallbackViewportCompensationCancelsParentContentOffset() {
        for contentOffsetX: CGFloat in [-320, 0, 215.5] {
            let fallbackOffsetX = WaveformPanelView.fallbackViewportPinnedOffsetX(
                contentOffsetX: contentOffsetX
            )
            #expect(abs(contentOffsetX + fallbackOffsetX) < 0.000_001)
        }
        #expect(
            WaveformPanelView.fallbackViewportPinnedOffsetX(contentOffsetX: .infinity) == 0
        )
    }

    /// Owner report (2026-07-29): the "Loading waveform…" glyphs stretched and
    /// shrank while pinching. The label was viewport-pinned at layout time but
    /// lived inside the retained page, which carries the live pinch `scaleX`
    /// as a CALayer transform that no layout offset can cancel (contract 11).
    /// The grid must keep scaling — it is time-domain timeline content — while
    /// only the glyphs move to the canvas's unscaled direct foreground.
    @Test func waveformStatusLabelIsFixedInScreenSpaceWhileTheGridStillScales() throws {
        #expect(
            WaveformTimelineStatusMessagePlacement
                .screenSpaceForeground.inheritsRetainedPinchTransform == false
        )
        #expect(
            WaveformTimelineStatusMessagePlacement
                .screenSpaceForeground.rendersInlineMessage == false
        )
        #expect(
            WaveformTimelineStatusMessagePlacement
                .inlineTimelineContent.inheritsRetainedPinchTransform
        )

        let fallbackSource = try sourceText(
            "Taption/UI/Release/WaveformFallbackTimelineView.swift"
        )
        // The grid is drawn unconditionally; only the label is gated.
        #expect(fallbackSource.contains("if messagePlacement.rendersInlineMessage {"))
        #expect(fallbackSource.contains("drawFallbackGrid(in: rect, context: context)"))
        // The accessibility element (and therefore the host's
        // `accessibilityValue(loadState…)`) survives the glyph move.
        #expect(fallbackSource.contains(".accessibilityElement(children: .ignore)"))
        #expect(fallbackSource.contains(".accessibilityLabel(message)"))

        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        #expect(waveformSource.contains("messagePlacement: .screenSpaceForeground"))
        // Both placeholder sentences resolve from one owner, so the retained
        // accessibility element and the foreground glyphs can never disagree.
        #expect(waveformSource.contains("private func waveformStatusMessage() -> WaveformStatusMessage?"))
        #expect(waveformSource.contains("AppUIStrings.loadingWaveformProgressMessage"))
        // The retained page must no longer draw either sentence itself.
        let retainedWaveformLayer = try sourceSlice(
            in: waveformSource,
            from: "private func waveformLayer(",
            to: "// Waveform geometry is video-timeline geometry."
        )
        #expect(!retainedWaveformLayer.contains("Text("))
        #expect(retainedWaveformLayer.contains("Color.clear"))

        // The label is rendered from the unscaled direct-foreground slot, the
        // same one the clip trim ghost uses.
        let foregroundSlot = try sourceSlice(
            in: waveformSource,
            from: "foregroundContent: {",
            to: "playTimePublisher: playTimePublisher,"
        )
        #expect(foregroundSlot.contains("nleClipTrimGhostForeground("))
        #expect(foregroundSlot.contains("waveformStatusMessageForeground("))

        let foregroundBuilder = try sourceSlice(
            in: waveformSource,
            from: "private func waveformStatusMessageForeground(",
            to: "@ViewBuilder\n    private func rulerLayer("
        )
        #expect(foregroundBuilder.contains("fallbackViewportPinnedOffsetX("))
        #expect(foregroundBuilder.contains(".allowsHitTesting(false)"))
        #expect(foregroundBuilder.contains(".accessibilityHidden(true)"))
        #expect(!foregroundBuilder.contains(".scaleEffect("))
    }

    @Test func mediaOpenCutBoundaryPrescanMergesWithoutReplacingExactCandidates() throws {
        let source = try sourceText("Taption/UI/Release/ContentViewModel+MediaCutBoundaryPrescan.swift")
        let body = try sourceSlice(
            in: source,
            from: "let result = await VideoCutBoundaryBackgroundDetector.detect(",
            to: "func cancelBackgroundCutBoundaryDetection("
        )

        #expect(body.contains("let previousExactCount = self.timelineCutBoundaryCandidates.exactCount"))
        #expect(body.contains("let previousExactFrames = self.timelineCutBoundaryCandidates.exactFrames"))
        #expect(body.contains("self.timelineCutBoundaryCandidates.mergingDetected("))
        #expect(body.contains(#""preserved_existing_exact_candidates": .bool(store.exactCount >= previousExactCount)"#))
        #expect(body.contains(#""preserved_existing_exact_candidate_frames": .bool(preservedExistingExactFrames)"#))
        #expect(body.contains("self.cutBoundaryDetectionRequestID == detectionRequestID"))
        #expect(body.contains("self.cutBoundaryDetectionRequestID = nil"))
        #expect(!body.contains("TimelineCutBoundaryCandidateStore.detected("))
    }

    @Test func manualVADDoesNotDuplicateTheStandaloneCutAnalysisStage() throws {
        let source = try sourceText(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        let body = try sourceSlice(
            in: source,
            from: "func startManualWaveformSpeechRegionDetection(",
            to: "private func resolvedPrimaryAnalysisAsset()"
        )

        #expect(body.contains("scheduleWaveformSpeechRegionLoad("))
        #expect(!body.contains("VideoCutBoundaryBackgroundDetector"))
        #expect(!body.contains("timelineCutBoundaryCandidates"))
        #expect(!body.contains("autoSplitNLETimelineAtConfirmedCutBoundaries"))
    }

    @Test func clipAnalysisDisplaysEachResolvedCutBeforeFinalReconciliation() throws {
        let source = try sourceText(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        let detectorCall = try sourceSlice(
            in: source,
            from: "let analyzer = try TaptionCutAnalyzer()",
            to: "// Progressive callbacks normally applied every split already;"
        )

        #expect(detectorCall.contains("withTaskCancellationHandler"))
        #expect(detectorCall.contains("cancellationToken: cancellationToken"))
        #expect(detectorCall.contains("cancellationToken.cancel()"))
        #expect(detectorCall.contains("let publishBoundary: CutBoundaryResolvedHandler = { boundary, boundaryIndex in"))
        #expect(detectorCall.contains("boundaryResolved: publishBoundary"))
        #expect(detectorCall.contains("boundary.frame > 0"))
        #expect(detectorCall.contains("boundary.frame < totalFrames"))
        #expect(detectorCall.contains("kind: .exact"))
        #expect(detectorCall.contains("applyProgressiveClipAnalysisBoundary(frame)"))
        #expect(detectorCall.contains("subtitle_alignment_published"))
        #expect(detectorCall.contains("subtitle_source_revision_after"))
        #expect(detectorCall.contains("clip_analysis_boundary_applied_progressively"))
        #expect(detectorCall.contains(#""status": .string("displayed")"#))
        #expect(detectorCall.contains("self.cutBoundaryDetectionRequestID == detectionRequestID"))
        #expect(detectorCall.contains("self.metadataRequestID == mediaRequestID"))
        #expect(detectorCall.contains("refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)"))
        #expect(!detectorCall.contains("self.videoState.sourceName == sourceName"))

        let completion = try sourceSlice(
            in: source,
            from: "// Progressive callbacks normally applied every split already;",
            to: "self.cutBoundaryDetectionLastStatus ="
        )
        #expect(completion.contains("autoSplitNLETimelineAtConfirmedCutBoundaries("))
        #expect(completion.contains("placedConfirmedFrames,"))
        #expect(completion.contains("nleTimelineClips.count - initialClipCount"))
    }

    @Test func clipAnalysisIntentUsesLevelQualifiedSealedRuntimeForConcurrentWork() throws {
        let manual = try sourceText(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        #expect(manual.contains("func startVideoClipAnalysisDetection("))
        #expect(manual.contains("case standaloneManual"))
        #expect(manual.contains("case combinedExplicitStage"))
        #expect(manual.contains("case automaticConcurrent"))
        #expect(manual.contains("case deviceValidation"))
        #expect(!manual.contains("intent: VideoClipAnalysisRunIntent ="))
        #expect(manual.contains("restartActiveScan: Bool = false"))
        #expect(manual.contains("clip_analysis_scan_requested"))
        #expect(manual.contains("clip_analysis_scan_reused"))
        #expect(manual.contains("usesLevelQualifiedSealedRuntime"))
        #expect(manual.contains("sealed_runtime_single_level"))
        #expect(!manual.contains("if !intent.usesSealedRuntime"))
        #expect(manual.contains("VideoCutAnalysisWorkExecutor.run("))
        #expect(manual.contains("analyzer.analyze("))
        #expect(manual.contains("let analyzer = try TaptionCutAnalyzer()"))

        let whisper = try sourceText(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        let apple = try sourceText(
            "Taption/UI/Release/ContentViewModel+AppleSpeechTranscriberRecognition.swift"
        )
        let combined = try sourceText(
            "Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift"
        )
        let content = try sourceText("Taption/ContentView.swift")
        #expect(whisper.contains("intent: .automaticConcurrent"))
        #expect(apple.contains("intent: .automaticConcurrent"))
        #expect(whisper.contains("restartActiveScan: true"))
        #expect(apple.contains("restartActiveScan: true"))
        #expect(combined.contains("silenceCutSplitEnabled ? .combinedAfterSilence : .combinedExplicitStage"))
        #expect(combined.contains("restartActiveScan: true"))
        #expect(content.contains("intent: .standaloneManual"))
    }

    @Test func clipAnalysisCancellationRollsBackTheProgressiveTransaction() throws {
        let source = try sourceText(
            "Taption/UI/Release/ContentViewModel+NLEProgressiveClipAnalysis.swift"
        )
        let cancellation = try sourceSlice(
            in: source,
            from: "func cancelProgressiveClipAnalysisEditBatch(",
            to: "func resetNLETimelineToSingleClipForFreshVAD("
        )

        #expect(cancellation.contains("restoreNLETimelineEditSnapshot("))
        #expect(cancellation.contains("detectProgressiveClipAnalysisConcurrentSubtitleEdit()"))
        #expect(cancellation.contains("subtitlesAtCancellation"))
        #expect(cancellation.contains("subtitles = restoredSubtitles"))
        #expect(cancellation.contains("timelineCutBoundaryCandidates = candidatesBefore"))
        #expect(cancellation.contains(#""rolled_back": .bool(didChange)"#))
        let restore = try #require(
            cancellation.range(of: "restoreNLETimelineEditSnapshot(")
        )
        let restoreCandidates = try #require(
            cancellation.range(of: "timelineCutBoundaryCandidates = candidatesBefore")
        )
        #expect(restore.lowerBound < restoreCandidates.lowerBound)

        let manualSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        let assetGuard = try #require(
            manualSource.range(of: "guard let resolved = resolvedPrimaryAnalysisAsset()")
        )
        let reset = try #require(
            manualSource.range(of: "let didResetSplits = resetsExistingSplits")
        )
        #expect(assetGuard.lowerBound < reset.lowerBound)
        let batch = try #require(
            manualSource.range(of: "beginProgressiveClipAnalysisEditBatch()")
        )
        #expect(batch.lowerBound < reset.lowerBound)
        #expect(manualSource.contains(
            "resetNLETimelineToSingleClipForFreshVAD(defersEditCommit: true)"
        ))

        let resetSource = try sourceSlice(
            in: source,
            from: "func resetNLETimelineToSingleClipForFreshVAD(",
            to: "\n}"
        )
        #expect(resetSource.contains("if !defersEditCommit"))
        #expect(resetSource.contains("refreshCutBoundaryUnsavedChanges(scheduleAutosave: !defersEditCommit)"))
        #expect(resetSource.contains("registerNLETimelineEdit("))
        #expect(resetSource.contains("scheduleNLEMultisourcePlayerRebuild("))
    }

    @Test func mediaTransitionsCancelClipAnalysisBeforeReplacingPlaybackState() throws {
        let loadedMediaSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+LoadedMediaSession.swift"
        )
        let openPath = try sourceSlice(
            in: loadedMediaSource,
            from: "func openLoadedMedia(using context: LoadedMediaOpenContext)",
            to: "func logMediaAttachAutoAnalysisSkipped("
        )
        let cancel = try #require(
            openPath.range(of: "cancelBackgroundCutBoundaryDetection(")
        )
        let clearPlayer = try #require(openPath.range(of: "playbackController.clear()"))
        #expect(cancel.lowerBound < clearPlayer.lowerBound)
        #expect(openPath.contains("restoresProgressivePlayback: false"))

        let loadSessionSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+WaveformLoadSession.swift"
        )
        let loadSession = try sourceSlice(
            in: loadSessionSource,
            from: "func beginMediaLoadSession()",
            to: "let waveformRequestID = UUID()"
        )
        #expect(loadSession.contains("cancelBackgroundCutBoundaryDetection("))
        #expect(loadSession.contains("restoresProgressivePlayback: false"))

        let batchSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+MediaBatchOpen.swift"
        )
        #expect(
            batchSource.components(separatedBy: "restoresProgressivePlayback: true").count - 1
                == 2
        )

        let projectRestoreSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+ProjectPhotoLibraryRestore.swift"
        )
        let projectAttach = try sourceSlice(
            in: projectRestoreSource,
            from: "private func attachPhotoLibraryProjectVideo(",
            to: "let loadSession = beginMediaLoadSession()"
        )
        let projectCancel = try #require(
            projectAttach.range(of: "cancelBackgroundCutBoundaryDetection(")
        )
        let projectClear = try #require(
            projectAttach.range(of: "playbackController.clear()")
        )
        #expect(projectCancel.lowerBound < projectClear.lowerBound)

        let timelineRestoreSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+NLETimelineEditing.swift"
        )
        let restore = try sourceSlice(
            in: timelineRestoreSource,
            from: "func restoreNLETimelineEditSnapshot(",
            to: "func focusedNLEClipDeletionTargetResolution()"
        )
        #expect(restore.contains("if restoresPlayback"))
        #expect(restore.contains("scheduleNLEMultisourcePlayerRebuild("))
    }

    @Test func lowResolutionCutScanStartsFromPartialWaveformReadiness() throws {
        let source = try sourceText("Taption/UI/Release/ContentViewModel+MediaCutBoundaryPrescan.swift")
        let waitPath = try sourceSlice(
            in: source,
            from: "func waitForWaveformReadinessForCutScan(",
            to: "let result = await VideoCutBoundaryBackgroundDetector.detect("
        )

        #expect(waitPath.contains("waveformLoadState.isLoading"))
        #expect(waitPath.contains("waveformCache.isEmpty"))
        #expect(waitPath.contains("cutBoundaryWaveformReadinessWaiter"))
        #expect(waitPath.contains("waveformPartialReadyUptime"))
        #expect(waitPath.contains("\"post_partial_start_delay_ms\""))
        #expect(waitPath.contains("\"waveform_readiness_source\""))
    }

    @Test func videoCanvasMenuAndStageUseExclusiveWindowInputOwnership() throws {
        let panelSource = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        let overlaySource = try sourceText("Taption/UI/Release/VideoPlayerPanelOverlays.swift")
        let waveformSource = try sourceText("Taption/UI/Release/ContentViewModel+Waveform.swift")
        let waveformIncrementalSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+WaveformIncrementalPresentation.swift"
        )
        let primaryPanelSource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let ownershipBridgeRange = try #require(
            panelSource.range(of: "VideoSurfaceDragOwnershipBridge(")
        )
        let canvasMenuRange = try #require(panelSource.range(of: "VideoCanvasControlsMenuView("))
        let canvasBindingSource = try sourceSlice(
            in: panelSource,
            from: "private var canvasControlsPresentedBinding",
            to: "private static func sourceStatusWidth"
        )
        let canvasGuideSource = try sourceSlice(
            in: panelSource,
            // The adjustment guide and dimming layer now live in the narrow
            // gesture surface so each input sample stays local to the preview.
            from: "private struct VideoCanvasAdjustmentGestureLayer: View",
            to: "private var pinchGesture: some Gesture"
        )
        let playerViewSource = try sourceSlice(
            in: panelSource,
            from: "LightweightVideoPlayerView(",
            to: "VideoPlayerLocalizedSubtitleOverlay("
        )
        let overflowSource = try sourceSlice(
            in: panelSource,
            from: "let committedVideoContentOverflowsSafeArea = VideoCanvasDisplayLayout.contentOverflowsContainer(",
            to: "let canAdjustVideoCanvas"
        )
        let clipDeleteButtonSource = try sourceSlice(
            in: panelSource,
            from: "private func topRightCloseActionButton",
            to: "private var compactOverlay"
        )

        #expect(ownershipBridgeRange.lowerBound < canvasMenuRange.lowerBound)
        #expect(panelSource.contains("VideoSurfaceDragOwnershipBridge("))
        #expect(panelSource.contains("enablement: VideoSurfaceDragOwnershipPolicy.enablement("))
        #expect(panelSource.contains("isVideoLoaded: isVideoLoaded"))
        #expect(panelSource.contains("isCanvasControlsPresented: isCanvasControlsPresented"))
        #expect(panelSource.contains("isCanvasAdjustModeActive: isCanvasAdjustModeActive"))
        #expect(panelSource.contains("VideoSurfaceDragOwnershipManager.shared.install("))
        #expect(panelSource.contains("recognizer.cancelsTouchesInView ="))
        #expect(panelSource.contains("VideoSurfaceDragOwnershipPolicy.cancelsTouchesInView"))
        #expect(panelSource.contains("UITapGestureRecognizer("))
        #expect(!panelSource.contains("tapRecognizer.require(toFail: recognizer)"))
        #expect(panelSource.contains("shouldRecognizeSimultaneouslyWith otherGestureRecognizer"))
        #expect(panelSource.contains("otherGestureRecognizer !== panGestureRecognizer"))
        #expect(panelSource.contains("let stage = claimingStage("))
        #expect(panelSource.contains("recognizer.location(in: window)"))
        #expect(panelSource.contains("defer { claimedTapStage = nil }"))
        #expect(panelSource.contains("scrollView.panGestureRecognizer.require(toFail: stagePan)"))
        #expect(panelSource.contains("onTap: handleVideoSurfacePlaybackToggle"))
        #expect(panelSource.contains(#""subtitle_scroll_forwarded": .bool(false)"#))
        // Owner (build 38): the stage ownership now DOES suspend sibling
        // scrolling, for exactly the owned pan. `require(toFail:)` only decides
        // who WINS the recognizer contest, and by `began` that contest is over
        // — a coast carried in from an earlier editor flick, a second finger,
        // and a scroll view that never entered the contest all survived it,
        // while the owner's rule is absolute: while a video-stage pan owns the
        // touch the subtitle editor must not scroll AT ALL.
        //
        // What stays forbidden is an UNPAIRED mutation. Every suspension
        // records the value it replaced and is restored through the single
        // `endPanOwnership` route, so the enabled flag is never re-asserted
        // from a literal.
        #expect(panelSource.contains("private func suspendSiblingScrolling() -> Int"))
        #expect(panelSource.contains("private func restoreSiblingScrolling() -> Int"))
        #expect(
            panelSource.contains(
                "VideoStagePanScrollSuspensionPolicy.restoredScrollEnabled("
            )
        )
        #expect(!panelSource.contains("scrollView.isScrollEnabled = true"))
        #expect(panelSource.contains("@State private var isCanvasControlsPresented"))
        #expect(panelSource.contains("@State private var canvasAdjustmentFallbackPreview"))
        #expect(!panelSource.contains("liveCanvasAdjustmentPreview"))
        #expect(!panelSource.contains("VideoWidgetKeyboardPreservingTouchOverlay("))
        #expect(!panelSource.contains(".onTapGesture(perform: handleVideoSurfacePlaybackToggle)"))
        #expect(panelSource.contains("isPresented: canvasControlsPresentedBinding"))
        #expect(panelSource.contains("VideoCanvasAdjustModeButton("))
        #expect(panelSource.contains("VideoCanvasAdjustmentGestureLayer("))
        #expect(panelSource.contains("let activeVideoCanvasDisplaySettings = canvasAdjustmentFallbackPreview ?? videoCanvasDisplaySettings"))
        #expect(panelSource.contains("let canvasGuideRect = VideoCanvasDisplayLayout.guideRect("))
        #expect(panelSource.contains("let adjustedVideoContentRect = VideoCanvasDisplayLayout.adjustedSourceRect("))
        #expect(panelSource.contains("let committedCanAdjustVideoCanvas = committedVideoContentOverflowsSafeArea"))
        #expect(panelSource.contains("let canAdjustVideoCanvas = !isDocumentEditingBlocked"))
        #expect(panelSource.contains("&& (isCanvasAdjustModeActive || committedCanAdjustVideoCanvas)"))
        #expect(!panelSource.contains("sourceVideoContentRect"))
        #expect(panelSource.contains("VideoCanvasDisplayLayout.contentOverflowsContainer("))
        #expect(panelSource.contains("VideoCanvasDisplayLayout.contentIsSmallerThanContainer("))
        #expect(panelSource.contains("private static func videoSafeContainerRect"))
        #expect(panelSource.contains(".strokeBorder("))
        #expect(panelSource.contains("lineWidth: frameBorderLineWidth"))
        #expect(panelSource.contains(".frame(width: safeVideoRect.width, height: safeVideoRect.height)"))
        #expect(panelSource.contains("videoContentRect: committedCanvasGuideRect"))
        #expect(panelSource.contains("let videoPlayerHostRect = localVideoContainerRect"))
        #expect(panelSource.contains("let realPlayerCanvasSettings = isCanvasStillFrameVisible"))
        #expect(panelSource.contains("let videoPlayerRenderTargetRect = isCanvasStillFrameVisible"))
        #expect(panelSource.contains("? committedAdjustedVideoContentRect"))
        #expect(panelSource.contains(": adjustedVideoContentRect"))
        #expect(panelSource.contains("let videoPlayerRenderSettings = Self.videoPlayerRenderSettings("))
        #expect(!panelSource.contains("let videoPlayerHostRect = isCanvasAdjustModeActive"))
        #expect(!panelSource.contains("let videoPlayerRenderTargetRect = isCanvasAdjustModeActive"))
        #expect(!panelSource.contains("let videoPlayerRenderSettings = isCanvasAdjustModeActive"))
        #expect(panelSource.contains("fitMethod: .stretch"))
        #expect(String(playerViewSource).contains("renderTargetRect: videoPlayerRenderTargetRect"))
        #expect(String(playerViewSource).contains(".frame(width: videoPlayerHostRect.width, height: videoPlayerHostRect.height)"))
        #expect(String(playerViewSource).contains(".position(x: videoPlayerHostRect.midX, y: videoPlayerHostRect.midY)"))
        #expect(String(playerViewSource).contains("displaySettings: videoPlayerRenderSettings"))
        #expect(panelSource.contains("onPreview: { next in"))
        #expect(panelSource.contains("canvasAdjustmentFallbackPreview = appliedToPlayer ? nil : settings"))
        #expect(panelSource.contains("applyRetainedCanvasPreview("))
        #expect(panelSource.contains("onCommit: { next in"))
        #expect(panelSource.contains("finishCanvasAdjustment("))
        #expect(panelSource.contains("cancelCanvasAdjustment("))
        #expect(panelSource.contains("beginRetainedCanvasStillFrame("))
        #expect(panelSource.contains("discardCanvasAdjustmentStillFrame()"))
        #expect(panelSource.contains("isCanvasAdjustModeActive && !isCanvasStillFrameCapturePending"))
        #expect(panelSource.contains("@GestureState private var isDragGestureActive = false"))
        #expect(panelSource.contains("@GestureState private var isPinchGestureActive = false"))
        #expect(panelSource.contains("cancelDragIfNeeded()"))
        #expect(panelSource.contains("cancelPinchIfNeeded()"))
        #expect(!panelSource.contains("scheduleCanvasAdjustmentCommit"))
        #expect(!panelSource.contains("pendingCanvasAdjustmentCommit"))
        #expect(panelSource.contains("private func emitPreview"))
        #expect(panelSource.contains("VideoCanvasAdjustmentPreviewPolicy.shouldPublish("))
        #expect(!panelSource.contains("VideoCanvasAdjustmentPreviewPolicy.isPublicationDue("))
        #expect(panelSource.contains("case (true, true):\n            resolved = .both"))
        #expect(panelSource.contains("case .both:\n            candidate.x += translation.width"))
        #expect(String(overflowSource).contains("contentRect: committedAdjustedVideoContentRect"))
        #expect(String(overflowSource).contains("containerRect: committedCanvasGuideRect"))
        #expect(String(canvasGuideSource).contains(".frame(width: activeGuideRect.width, height: activeGuideRect.height)"))
        #expect(String(canvasGuideSource).contains(".position(x: activeGuideRect.midX, y: activeGuideRect.midY)"))
        #expect(!String(canvasGuideSource).contains("adjustedVideoContentRect"))
        #expect(primaryPanelSource.contains("onApplyVideoCanvasDisplaySettingsToAllClips: { settings in"))
        #expect(primaryPanelSource.contains("guard !isDocumentEditingBlocked else { return }"))
        #expect(primaryPanelSource.contains("onApplyVideoCanvasDisplaySettingsToAllClips(settings)"))
        #expect(primaryPanelSource.contains("inputEnabled: EditorModalInputBlockPolicy.isVideoStageInputEnabled("))
        #expect(primaryPanelSource.contains("isSubtitleStylePopupPresented: isSubtitleStylePopupPresented"))
        var popup = EditorModalInputBlockPolicy.VideoStageInputs()
        popup.isSubtitleStylePopupPresented = true
        #expect(!EditorModalInputBlockPolicy.isVideoStageInputEnabled(popup))
        #expect(panelSource.contains("isCanvasControlsPresented = false"))
        #expect(panelSource.contains("isCanvasAdjustModeActive = false"))
        #expect(panelSource.contains(".zIndex(isPhone ? 20_000 : (isCanvasControlsPresented ? 10_000 : 140))"))
        #expect(waveformIncrementalSource.contains("\"waveform_partial_loaded\""))
        #expect(waveformSource.contains("\"filename\": .string(sourceID)"))
        #expect(overlaySource.contains("\"video_canvas_settings_updated\""))
        #expect(overlaySource.contains("\"video_canvas_settings_presented\""))
        #expect(overlaySource.contains("\"video_canvas_settings_apply_all_requested\""))
        #expect(overlaySource.contains("Button(action: togglePresented)"))
        #expect(!overlaySource.contains(".highPriorityGesture(TapGesture().onEnded(togglePresented))"))
        #expect(overlaySource.contains("@Binding var isPresented"))
        #expect(overlaySource.contains("let onApplyAll: (VideoCanvasDisplaySettings) -> Void"))
        #expect(overlaySource.contains("@State private var isResolutionSliderEditing = false"))
        #expect(overlaySource.contains("@State private var isAspectSliderEditing = false"))
        #expect(overlaySource.contains("@State private var isFitSliderEditing = false"))
        #expect(overlaySource.contains("@State private var sliderInteractionGeneration = 0"))
        #expect(
            overlaySource.components(
                separatedBy: "guard interactionGeneration == sliderInteractionGeneration"
            ).count == 7
        )
        #expect(overlaySource.contains("guard !isResolutionSliderEditing,"))
        #expect(overlaySource.contains("!isAspectSliderEditing,"))
        #expect(overlaySource.contains("!isFitSliderEditing else"))
        let resetCanvasPresentation = try sourceSlice(
            in: overlaySource,
            from: "private func resetCanvasPresentation()",
            to: "private func resolutionValueText("
        )
        #expect(resetCanvasPresentation.contains("sliderInteractionGeneration &+= 1"))
        #expect(resetCanvasPresentation.contains("isResolutionSliderEditing = false"))
        #expect(resetCanvasPresentation.contains("isAspectSliderEditing = false"))
        #expect(resetCanvasPresentation.contains("isFitSliderEditing = false"))
        #expect(resetCanvasPresentation.contains("syncSliderValues(from: next)"))
        #expect(
            sourceOrder(
                in: String(resetCanvasPresentation),
                first: "isFitSliderEditing = false",
                second: "syncSliderValues(from: next)"
            )
        )
        #expect(overlaySource.contains(".buttonStyle(.plain)"))
        #expect(!overlaySource.contains(".accessibilityAction(named: Text(AppUIStrings.videoCanvasMenuTitle), togglePresented)"))
        // Owner: the Canvas/조정 visible boxes share the speaker-filter pill's
        // canonical top-rail height while their interaction targets stay large.
        #expect(!overlaySource.contains(".frame(minWidth: compact ? 96 : 112"))
        #expect(overlaySource.contains(
            "EditorTopChromePresentation.controlVisualHeight"
        ))
        #expect(overlaySource.contains("button.video.canvas_apply_all"))
        #expect(!overlaySource.contains("videoCanvasScaleUpTitle"))
        #expect(!overlaySource.contains("videoCanvasMoveDownTitle"))
        #expect(panelSource.contains("let onPrepareNonTextPopupPresentation: (String) -> Void"))
        #expect(panelSource.contains(#"onPrepareNonTextPopupPresentation("video_canvas_settings")"#))
        // The binding now routes through the setCanvasControlsPresented helper;
        // the invariant is unchanged: popup prep runs before presentation flips.
        #expect(sourceOrder(in: String(canvasBindingSource), first: #"onPrepareNonTextPopupPresentation("video_canvas_settings")"#, second: "setCanvasControlsPresented(nextValue)"))
        // FEAT-027: hiding a clip is reversible, so the close button acts at once.
        // There is no confirmation step left to prepare a popup for, and the clip
        // the button is about now arrives as a hide target rather than as a
        // pre-computed confirmation.
        #expect(!panelSource.contains("video_clip_delete_confirmation"))
        #expect(!panelSource.contains("pendingClipDeletionConfirmation"))
        #expect(clipDeleteButtonSource.contains("onDeleteNLEClip()"))
        #expect(clipDeleteButtonSource.contains("clipHideTarget != nil"))
        #expect(!clipDeleteButtonSource.contains(".alert("))
        #expect(!overlaySource.contains("let onPrepareNonTextPopupPresentation"))
        #expect(!overlaySource.contains("lastToggleUptime"))
        #expect(overlaySource.contains("panel.video.canvas_settings"))
        #expect(!overlaySource.contains("Menu {"))
        #expect(!overlaySource.contains(".popover(isPresented: $isPresented"))
    }

    /// FEAT-027: the restore chip is drawn by `NLEClipStripView`, which both
    /// editor routes reach through their own `WaveformPanelView` construction.
    /// Both of them have to hand the markers over. The landscape route was
    /// written first and silently fell back to the empty default, so the chip
    /// existed in portrait and nowhere else — a defaulted parameter is exactly
    /// the kind of omission a compiler cannot catch, hence this source check.
    @Test func bothEditorRoutesHandHiddenClipMarkersToTheStrip() throws {
        let portrait = try sourceText("Taption/UI/Release/EditorCanvasView+TimelinePanelWidgets.swift")
        let landscape = try sourceText(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        for source in [portrait, landscape] {
            #expect(source.contains("WaveformPanelView("))
            #expect(source.contains("nleHiddenClipMarkers: nleHiddenClipMarkers"))
            #expect(source.contains("onRestoreHiddenNLEClip: onRestoreHiddenNLEClip"))
        }
        // And the panel must pass them on rather than keeping the defaults.
        let panel = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        #expect(panel.contains("hiddenMarkers: nleHiddenClipMarkers"))
        #expect(panel.contains("onRestoreHiddenClip: onRestoreHiddenNLEClip"))
        // The chip has to outrank the two clips meeting at the join it sits on.
        let strip = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        #expect(strip.contains("hiddenClipMarkerButton(marker)"))
        #expect(strip.contains(".zIndex(30)"))
        #expect(strip.contains("button.nle_clip.hidden_restore."))
    }

    @Test func viewportScrubOverlayAllowsExclusionRectsForNLETrimHandles() throws {
        let source = try sourceText("Taption/UI/Release/TimelineViewportCanvas.swift")

        #expect(source.contains("scrubTouchExclusionRects: @escaping (TimelineViewportLayout, CGSize) -> [CGRect]"))
        #expect(source.contains("touchExclusionRects: scrubTouchExclusionRects(layout, laneSize)"))
        #expect(source.contains("uiView.configureTrimDiagnostics("))
        #expect(source.contains("touchExclusionRects: touchExclusionRects"))
        #expect(source.contains("override func point(inside point: CGPoint, with event: UIEvent?) -> Bool"))
        #expect(source.contains("touchExclusionRects.first(where: { $0.contains(point) })"))
        #expect(source.contains("return false"))
        #expect(source.contains("contentInvalidationID: AnyHashable? = nil"))
        #expect(source.contains("TimelineViewportContentInvalidationKey"))
        #expect(source.contains("contentWidthPixels"))
        #expect(!source.contains("contentOffsetXPixels"))
        #expect(source.contains("invalidatingContent(layout: layout, size: laneSize)"))
        #expect(source.contains(".id(invalidationKey)"))
    }

    @Test func canvasOutsideDismissRegionsNeverCoverTheInteractiveMenu() {
        let canvasSize = CGSize(width: 1_000, height: 800)
        let menu = CGRect(x: 100, y: 50, width: 300, height: 400)
        let regions = EditorOutsideRectDismissLayoutPolicy.dismissRegions(
            canvasSize: canvasSize,
            excludedRect: menu
        )

        #expect(regions.count == 4)
        #expect(
            regions.allSatisfy {
                let overlap = $0.intersection(menu)
                return overlap.isNull || overlap.isEmpty
            }
        )
        let dismissArea = regions.reduce(CGFloat.zero) { partial, rect in
            partial + rect.width * rect.height
        }
        #expect(dismissArea == canvasSize.width * canvasSize.height - menu.width * menu.height)

        let fullyOutside = EditorOutsideRectDismissLayoutPolicy.dismissRegions(
            canvasSize: canvasSize,
            excludedRect: CGRect(x: 2_000, y: 2_000, width: 100, height: 100)
        )
        #expect(fullyOutside == [CGRect(origin: .zero, size: canvasSize)])
    }

    @Test func subtitleSplitOutsideDismissRegionsPreservePopupAndTrackpad() throws {
        let canvasSize = CGSize(width: 1_000, height: 800)
        let popup = CGRect(x: 280, y: 100, width: 440, height: 260)
        let trackpad = CGRect(x: 0, y: 600, width: 1_000, height: 200)
        let regions = EditorOutsideRectDismissLayoutPolicy.dismissRegions(
            canvasSize: canvasSize,
            excludedRects: [popup, trackpad]
        )

        #expect(
            regions.allSatisfy { region in
                [popup, trackpad].allSatisfy { excluded in
                    let overlap = region.intersection(excluded)
                    return overlap.isNull || overlap.isEmpty
                }
            }
        )
        let dismissArea = regions.reduce(CGFloat.zero) { partial, rect in
            partial + rect.width * rect.height
        }
        #expect(
            dismissArea
                == canvasSize.width * canvasSize.height
                    - popup.width * popup.height
                    - trackpad.width * trackpad.height
        )

        let rootSource = try sourceText("Taption/UI/Release/EditorCanvasView.swift")
        let popupOwnerSource = try sourceText("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let popupSource = try sourceText("Taption/UI/Release/TouchWidgetPopupViews.swift")
        let trackpadSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")
        #expect(rootSource.contains("subtitleSplitOutsideDismissOverlay()"))
        #expect(rootSource.contains("SubtitleSplitPopupInteractionFramePreferenceKey.self"))
        #expect(rootSource.contains("SubtitleSplitTrackpadInteractionFramePreferenceKey.self"))
        #expect(!rootSource.contains("isSubtitleSplitOutsideDismissArmed"))
        #expect(popupOwnerSource.contains("excludedRects: excludedRects"))
        #expect(!popupOwnerSource.contains("isSubtitleSplitOutsideDismissArmed"))
        #expect(
            popupOwnerSource.contains(
                "let trackpadFrame = subtitleSplitTrackpadInteractionFrame"
            )
        )
        #expect(
            popupOwnerSource.contains(
                "let overlayFrame = proxy.frame(in: .global)"
            )
        )
        #expect(popupSource.contains("value: popupProxy.frame(in: .global)"))
        #expect(trackpadSource.contains("let frame = trackpadProxy.frame(in: .global)"))
        #expect(trackpadSource.contains("value: frame"))
        #expect(popupOwnerSource.contains("dy: -overlayFrame.minY"))
        #expect(popupOwnerSource.contains("EditorOutsideDismissHitSurface("))
        #expect(popupOwnerSource.contains("override func point(inside point: CGPoint"))
        #expect(popupOwnerSource.contains("override func touchesBegan"))
        #expect(!popupOwnerSource.contains("UITapGestureRecognizer"))
        #expect(popupOwnerSource.contains("onDismiss: cancelSubtitleSplitPopup"))
        let touchBegan = try sourceSlice(
            in: popupOwnerSource,
            from: "override func touchesBegan",
            to: "override func touchesEnded"
        )
        let relayPublish = try #require(touchBegan.range(of: "inputRelay.touchBegan()"))
        let superclassBookkeeping = try #require(
            touchBegan.range(of: "super.touchesBegan(touches, with: event)")
        )
        #expect(relayPublish.lowerBound < superclassBookkeeping.lowerBound)
        #expect(trackpadSource.contains("SubtitleSplitTrackpadInteractionFramePreferenceKey.self"))
    }

    @Test @MainActor
    func subtitleSplitOutsideContactPublishesSynchronouslyWithinThe240HzBudget() {
        var dismissCount = 0
        let relay = EditorOutsideDismissInputRelay {
            dismissCount += 1
        }
        var maximumMilliseconds = 0.0

        for sample in 0..<240 {
            let start = DispatchTime.now().uptimeNanoseconds
            #expect(relay.touchBegan())
            let end = DispatchTime.now().uptimeNanoseconds
            maximumMilliseconds = max(
                maximumMilliseconds,
                Double(end - start) / 1_000_000
            )

            #expect(dismissCount == sample + 1)
            #expect(!relay.touchBegan())
            #expect(dismissCount == sample + 1)
            relay.touchEnded()
        }

        #expect(
            maximumMilliseconds
                <= InteractionFrameBudgetPolicy.budgetMilliseconds()
        )
    }

    @Test func renderSpinePathKeepsRequestedPlayheadMarkerOverlay() throws {
        let source = try sourceText("Taption/UI/Release/TimelineViewportCanvas.swift")
        let spineBranch = try sourceSlice(
            in: source,
            from: "if TimelineRenderSpinePolicy.isEnabled",
            to: "} else if videoState.totalFrames > 0, layout.isPlayheadVisible"
        )

        #expect(spineBranch.contains("TimelineSegmentSurfaceHostView("))
        #expect(spineBranch.contains("layout.isPlayheadVisible, showsPlayheadMarker"))
        #expect(spineBranch.contains("TimelineViewportLocalizedPlayheadView("))
        #expect(spineBranch.contains("showsLine: false"))
    }

    @Test func waveformPanelSuppressesLegacyClipAreaPlayheadPill() throws {
        let source = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let playheadSource = try sourceText("Taption/UI/Release/TimelinePlayheadView.swift")
        let viewportPlayhead = try sourceSlice(
            in: playheadSource,
            from: "struct TimelineViewportPlayheadView",
            to: "struct PlayheadInteractiveSliceOverlay"
        )

        #expect(source.contains("showsPlayheadMarker: false"))
        #expect(!source.contains("showsPlayheadMarker: sliceEditTarget == .clip"))
        #expect(!viewportPlayhead.contains("RoundedRectangle("))
        #expect(!viewportPlayhead.contains("waveformHandleVisibleWidthScale"))
        #expect(viewportPlayhead.contains("if showsLine"))
    }

    @Test func globalCanvasShowsNLEClipSelectionDimming() throws {
        let canvasSource = try sourceText("Taption/UI/Release/SubtitleGlobalCanvasView.swift")
        let panelSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")
        let drawSource = try sourceSlice(
            in: canvasSource,
            from: "private func draw(snapshot:",
            to: "private func drawClipSegments("
        )
        let clipOverlaySource = try sourceSlice(
            in: canvasSource,
            from: "private func drawClipSegments(",
            to: "private func drawSegments("
        )

        #expect(canvasSource.contains("drawClipSegments("))
        #expect(clipOverlaySource.contains("palette.globalCanvasClipAccent"))
        #expect(clipOverlaySource.contains("clipOverlay.isSelected"))
        #expect(clipOverlaySource.contains("? (usesLightCanvas ? 0.48 : 0.58)"))
        #expect(clipOverlaySource.contains(": (usesLightCanvas ? 0.18 : 0.24)"))
        #expect(drawSource.contains("let canvasBackground = palette.globalCanvasBackground"))
        #expect(drawSource.contains("context.fill(Path(rect), with: .color(canvasBackground))"))
        #expect(!drawSource.contains(".linearGradient("))
        let canvasBackground = try #require(
            drawSource.range(of: "context.fill(Path(rect), with: .color(canvasBackground))")
        )
        let clipOverlay = try #require(drawSource.range(of: "drawClipSegments("))
        let silenceLaneBackground = try #require(drawSource.range(of: "context.fill(Path(silenceRect), with: .color(silenceBgColor))"))
        let silenceSegments = try #require(drawSource.range(of: "drawSegments(\n            snapshot.silenceSegments"))
        #expect(canvasBackground.lowerBound < clipOverlay.lowerBound)
        #expect(clipOverlay.lowerBound < silenceLaneBackground.lowerBound)
        #expect(clipOverlay.lowerBound < silenceSegments.lowerBound)
        #expect(panelSource.contains("nleTimelineClips: context.nleTimelineClips"))
        #expect(panelSource.contains("selectedNLEClipID: context.selectedNLEClipID"))
    }

    @Test func globalCanvasSegmentDrawingBatchesLanePaths() throws {
        let canvasSource = try sourceText("Taption/UI/Release/SubtitleGlobalCanvasView.swift")
        let drawSegmentsSource = try sourceSlice(
            in: canvasSource,
            from: "private func drawSegments(",
            to: "private func drawDivider("
        )

        #expect(drawSegmentsSource.contains("var regularFillPath = Path()"))
        #expect(drawSegmentsSource.contains("var regularStrokePath = Path()"))
        #expect(drawSegmentsSource.contains("var overlapFillPath = Path()"))
        #expect(drawSegmentsSource.contains("var overlapStrokePath = Path()"))
        #expect(drawSegmentsSource.contains("regularFillPath.addRect(rect)"))
        #expect(drawSegmentsSource.contains("regularStrokePath.addRect(rect)"))
        #expect(drawSegmentsSource.contains("overlapFillPath.addRect(rect)"))
        #expect(drawSegmentsSource.contains("overlapStrokePath.addRect(rect)"))
        #expect(drawSegmentsSource.contains("context.fill(regularFillPath, with: .color(fill))"))
        #expect(drawSegmentsSource.contains("context.stroke(regularStrokePath, with: .color(stroke), lineWidth: 1)"))
        #expect(drawSegmentsSource.contains("context.fill(overlapFillPath, with: .color(overlapFill))"))
        #expect(drawSegmentsSource.contains("context.stroke(overlapStrokePath, with: .color(overlapStroke), lineWidth: 1.4)"))
        #expect(!drawSegmentsSource.contains("context.fill(Path(rect)"))
        #expect(!drawSegmentsSource.contains("context.stroke(Path(rect)"))
    }

    @Test func clipScrubSelectionDoesNotSeekThroughTheClipStart() throws {
        let root = try sourceText("Taption/ContentView.swift")
        let callback = try sourceSlice(in: root, from: "onSelectNLEClipForScrub:", to: "onClearNLEClipSelection:")
        #expect(callback.contains("model.selectedNLEClipID = clipID"))
        #expect(!callback.contains("focusNLEClip"))
        #expect(!callback.contains("seek("))
        let actions = try sourceText("Taption/UI/Release/EditorCanvasView+Actions.swift")
        let synchronizedSelection = try sourceSlice(
            in: actions,
            from: "private func selectPlayheadSyncedNLEClipIfNeeded",
            to: "func requestTrackpadTwoFingerSlice"
        )
        #expect(synchronizedSelection.contains("onSelectNLEClipForScrub(syncedClipID)"))
        #expect(!synchronizedSelection.contains("onSelectNLEClip(syncedClipID)"))
        for path in [
            "Taption/UI/Release/EditorCanvasView+TimelinePanelWidgets.swift",
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        ] {
            let source = try sourceText(path)
            #expect(source.contains("selectsSyncedClip: false"))
            #expect(source.contains("onSelectNLEClipForScrub(clipID)"))
        }
    }

    @Test func globalCanvasUsesPlaybackPublisherWithoutASecondPlayheadLine() throws {
        let contentSource = try sourceText("Taption/ContentView.swift")
        let canvasSource = try sourceText("Taption/UI/Release/SubtitleGlobalCanvasView.swift")
        let panelSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")
        let widgetSource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+TimelinePanelWidgets.swift"
        )

        #expect(contentSource.contains("playbackClockIsPlaying: model.isPlaying"))
        #expect(contentSource.contains("isPlaying: model.playbackVisualIsPlaying"))
        #expect(!contentSource.contains("isPlaying: model.isPlaying"))
        #expect(panelSource.contains("isPlaying: context.playbackClockIsPlaying"))
        #expect(canvasSource.contains("let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>"))
        #expect(canvasSource.contains("@State private var livePlaybackFrame: Int?"))
        #expect(!canvasSource.contains("livePlaybackRefreshRevision"))
        #expect(canvasSource.contains("Canvas(rendersAsynchronously: false)"))
        #expect(canvasSource.contains("let resolvedCurrentFrame = currentFrameForRendering(totalFrames: totalFrames)"))
        #expect(canvasSource.contains("let followsLivePlayback = followsPlaybackCentered || isPlaying || livePlaybackFrame != nil"))
        #expect(canvasSource.contains("currentFrame: resolvedCurrentFrame"))
        #expect(canvasSource.contains("followsPlaybackCentered: followsLivePlayback"))
        #expect(canvasSource.contains(".onReceive(playTimePublisher)"))
        #expect(!canvasSource.contains("guard isPlaying else { return }"))
        #expect(canvasSource.contains("guard livePlaybackFrame != frame else { return }"))
        #expect(canvasSource.contains("let frame = livePlaybackFrame ?? videoState.currentFrame"))
        #expect(canvasSource.contains("livePlaybackFrame = nil"))
        #expect(panelSource.contains("playTimePublisher: context.playTimePublisher"))
        #expect(panelSource.contains("isPlaying: context.isPlaying"))
        #expect(widgetSource.contains("isPlaying: playbackClockIsPlaying"))
        #expect(widgetSource.contains("followsPlaybackCentered: playbackClockIsPlaying"))
        #expect(panelSource.contains("showsPlayheadIndicator: false"))
    }

    @Test func postSTTPlaybackKeepsClockTicksFlowingToLightweightTimelineSurfaces() throws {
        let mediaOpenSource = try sourceText("Taption/UI/Release/ContentViewModel+LoadedMediaSession.swift")
        let recognitionSource = try sourceText("Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift")
        let timeObserverSource = try sourceSlice(
            in: mediaOpenSource,
            from: "onTimeUpdate: { [weak self] currentTime, _ in",
            to: "onPlaybackDiagnostic:"
        )
        let prewarmSource = try sourceSlice(
            in: recognitionSource,
            from: "func prewarmWhisperPostRecognitionPlaybackTimelineCache",
            to: "private func shouldCoalesceWhisperProgressiveSnapshotDuringPlayback"
        )

        #expect(!timeObserverSource.contains("shouldDeferPlaybackTimeUpdates"))
        #expect(timeObserverSource.contains("self.syncPlaybackState(currentTime: currentTime)"))
        #expect(!prewarmSource.contains("deferPlaybackTimeUpdates("))
        #expect(prewarmSource.contains("postSTTPlaybackTimeUpdateDeferredUntilUptime = nil"))
        #expect(prewarmSource.contains("\"post_stt_playback_time_updates_deferred\": .bool(false)"))
    }

    @Test func globalCanvasFitToViewScrubAvoidsRedundantViewportResetPublish() throws {
        let canvasSource = try sourceText("Taption/UI/Release/SubtitleGlobalCanvasView.swift")
        let navigateSource = try sourceSlice(
            in: canvasSource,
            from: "private func navigate(",
            to: "private func draw(snapshot:"
        )

        #expect(navigateSource.contains("if contentWidth > max(1, width)"))
        #expect(navigateSource.contains("viewportState.centerOnFrame("))
        #expect(navigateSource.contains("else if !viewportState.isSettledAtFit"))
        #expect(navigateSource.contains("viewportState.resetToFit()"))
    }

    @Test func triangleZoomUsesConfiguredWindowDuration() throws {
        let panelSource = try sourceText("Taption/UI/Release/VideoTimelinePanels.swift")
        let landscapeSource = try sourceText("Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift")
        let coordinatorSource = try sourceText("Taption/UX/Release/SubtitleEditModeCoordinator.swift")
        let settingsSource = try sourceText("Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift")

        #expect(settingsSource.contains("settingsZoomWindowDurationTitle"))
        #expect(settingsSource.contains("slider.settings.zoom_window_duration"))
        #expect(panelSource.contains("editorInterfaceSettings.zoomWindowDurationSeconds"))
        #expect(landscapeSource.contains("editorInterfaceSettings.zoomWindowDurationSeconds"))
        #expect(coordinatorSource.contains("editorInterfaceSettings.zoomWindowDurationSeconds"))
        #expect(!panelSource.contains("setVisibleDuration(seconds: 8"))
        #expect(!landscapeSource.contains("setVisibleDuration(seconds: 8"))
        #expect(!coordinatorSource.contains("setVisibleDuration(seconds: 8"))
        #expect(!panelSource.contains("Show 8 seconds zoom scale"))
        #expect(!landscapeSource.contains("Show 8 seconds zoom scale"))
    }

    @Test func subtitleEditorFollowsActiveSubtitleDuringPlaybackWithoutPublishingSelection() throws {
        let source = try sourceText(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let dispatcherSource = try sourceText("Taption/UI/Release/EditorCanvasView+Widgets.swift")
        let subtitleEditorSource = try sourceSlice(
            in: source,
            from: "func subtitleEditorWidgetView(",
            to: "func videoPlayerWidgetView("
        )

        #expect(dispatcherSource.contains("subtitleEditorWidgetView("))
        #expect(dispatcherSource.contains("videoPlayerWidgetView("))
        #expect(!dispatcherSource.contains("SubtitleEditorPanelView("))
        #expect(!dispatcherSource.contains("VideoPlayerPanelView("))
        #expect(subtitleEditorSource.contains("let subtitleEditorPlaybackTargetID ="))
        #expect(subtitleEditorSource.contains(
            "isPlaying && (editorInputScene.allowsActiveSubtitleCentering || layoutKeyboardHeight <= 80)"
        ))
        #expect(subtitleEditorSource.contains("? (activeSubtitleID ?? selectedSubtitleID)"))
        #expect(subtitleEditorSource.contains("selectedSubtitleID: subtitleEditorEffectiveSelectedID"))
        #expect(subtitleEditorSource.contains("playbackSubtitleID: subtitleEditorPlaybackTargetID"))
        #expect(subtitleEditorSource.contains("? .playback"))
        #expect(subtitleEditorSource.contains("scrollFollowSource: subtitleEditorEffectiveScrollFollowSource"))
    }

    @Test func readOnlySubtitleEditorRowsKeepSelectionWhileEditingActionsStayDisabled() throws {
        let source = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let rowSource = try sourceSlice(
            in: source,
            from: "private func rowView(",
            to: "private var closeSubtitlesButton"
        )

        // Read-only rows still select, while editing actions stay disabled.
        // Three sanctioned read-only interactions carry an exception in the
        // hit-testing gate: the speaker badge (speaker filter assignment) and,
        // since the owner's build-38 report, the time tag (numeric start/end
        // popup — `SubtitleEditorTimeTagInteractionPolicy`). The promoted
        // retained surface also owns the visible silence "+", so the hidden
        // SwiftUI button remains in the accessibility tree without taking
        // physical hit testing back from that surface. Everything else,
        // including text editing and Del, remains editing-gated.
        #expect(rowSource.contains(
            ".allowsHitTesting(allowsEditing || allowsSpeakerBadgeInteraction || allowsTimeTagInteraction)"
        ))
        #expect(rowSource.contains("let exposesPromotedSilenceAddAction ="))
        #expect(rowSource.contains("&& !exposesPromotedSilenceAddAction"))
        #expect(rowSource.contains(
            "if !allowsEditing && !allowsSpeakerBadgeInteraction && !allowsTimeTagInteraction"
        ))
        #expect(rowSource.contains("onSelectSubtitle(segment.id)"))
        #expect(rowSource.contains("row.subtitle_segment."))
        #expect(!rowSource.contains("SubtitleEditorRowReorder"))
    }

    @Test func subtitleEditorHasNoRowMovementModeOrPlaybackSuppressionGate() throws {
        let sources = try [
            "Taption/ContentView.swift",
            "Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift",
            "Taption/UI/Release/EditorCanvasView.swift",
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift",
            "Taption/UI/Release/SubtitleEditorPanelView.swift",
            "Taption/UI/Release/SubtitleEditorRowComponents.swift",
            "Taption/UI/Release/SubtitleEditorRowView.swift",
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        ].map(sourceText)

        for source in sources {
            #expect(!source.contains("SubtitleEditorRowReorder"))
            #expect(!source.contains("reorderSubtitleEditorRow"))
            #expect(!source.contains("onReorderSubtitleRow"))
            #expect(!source.contains("onReorderRow"))
            #expect(!source.contains("isRowReorderActive"))
        }

        let panelSource = sources[4]
        let retainedSource = sources[7]
        #expect(panelSource.contains("supportsRetainedPlaybackFollow"))
        #expect(panelSource.contains("usesRetainedPlaybackFollow"))
        #expect(retainedSource.contains("private func consume("))
        #expect(retainedSource.contains("transaction.presentationSource == .playback"))
    }

    @Test func subtitleEditorMetadataPlacesFilenameLeftAndCountBeforeSearch() throws {
        let source = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let topActions = try sourceSlice(
            in: source,
            from: "private var subtitleEditorTopActions",
            to: "private var subtitleEditorMetadata"
        )
        let metadata = try sourceSlice(
            in: source,
            from: "private var subtitleEditorMetadata",
            to: "private var closeSubtitlesButton"
        )

        // 00.00.13 (14): the standalone count label merged into the speaker
        // filter chip, whose label now carries the filtered subtitle count.
        // The contract is unchanged in substance: the count readout sits on
        // the top action rail before the search toggle, and the filename owns
        // the metadata band alone.
        #expect(topActions.contains("speakerFilterMenu"))
        #expect(topActions.contains(
            "\"{count}\": displayedSubtitleCount.formatted()"
        ))
        #expect(topActions.contains("menu.subtitle_editor.speaker_filter"))
        #expect(
            sourceOrder(
                in: String(topActions),
                first: "speakerFilterMenu",
                second: "searchToggleButton"
            )
        )
        #expect(metadata.contains("label.subtitle_editor.filename"))
        #expect(!metadata.contains("displayedSubtitleCount"))
        #expect(!metadata.contains("label.subtitle_editor.count"))
    }

    @Test func timelineInlineEditorMasksRetainedTextAndKeepsTopLeadingGeometry() throws {
        let source = try sourceText("Taption/UI/Release/SegmentTimelineBlockView.swift")
        let textBody = try sourceSlice(
            in: source,
            from: "private func timelineTextBody",
            to: "private var timelineTextColor"
        )

        #expect(source.contains("else if coversRetainedTextForEditingSession"))
        #expect(source.contains("editorInterfaceSettings.palette.panelBackground"))
        #expect(textBody.contains("textAlignment: .left"))
        #expect(textBody.contains(".padding(.top, 3)"))
        // Owner directive 2026-07-28: selecting a segment must change only the
        // border highlight and the edit caret. The alignment used to flip with
        // the editing session, which moved the text up by 3pt the moment a
        // segment was merely selected, so it is now fixed.
        #expect(textBody.contains("alignment: .topLeading"))
        #expect(!textBody.contains("alignment: coversRetainedTextForEditingSession"))
        // No ternary may reintroduce a selection-dependent alignment here.
        #expect(!textBody.contains("? .topLeading"))
    }

    @Test func markerFlagTapOutranksRowSelectionAndRemountsEachMarkerPopup() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        // 1f97d54eb (A11Y): the tap body is `activateMarkerFlag()`, shared with
        // the VoiceOver custom action, so the log event lives in the
        // accessibility owner while the gesture stays on the row.
        let rowAccessibilitySource = try sourceText(
            "Taption/UI/Release/SubtitleEditorRowAccessibility.swift"
        )
        let widgetSource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let popupSource = try sourceText("Taption/UI/Release/EditorCanvasView+Popups.swift")
        let markerPopupSource = try sourceText("Taption/UI/Release/TimelineMarkerMemoPopupView.swift")
        let knobPopupSource = try sourceText("Taption/UI/Release/PlayheadKnobActionPopupView.swift")

        #expect(rowSource.contains(".highPriorityGesture("))
        #expect(rowSource.contains("activateMarkerFlag()"))
        #expect(rowAccessibilitySource.contains("func activateMarkerFlag()"))
        #expect(rowAccessibilitySource.contains("\"timeline_marker_flag_tapped\""))
        #expect(widgetSource.contains("\"timeline_marker_memo_popup_requested\""))
        #expect(popupSource.contains(".id(marker.id)"))
        #expect(popupSource.contains("\"timeline_marker_memo_popup_presented\""))
        // Owner ("편집모드에서 마커 추가 창이 키보드 때문에 가림. 위로 올려줘"):
        // BOTH marker popups — the memo card and the 플레이헤드 동작 card that
        // opens it — take the editor's measured keyboard height and place
        // themselves through the one keyboard-free placement owner.
        #expect(
            popupSource.components(separatedBy: "keyboardHeight: layoutKeyboardHeight").count - 1
                >= 2
        )
        for source in [markerPopupSource, knobPopupSource] {
            #expect(source.contains("TouchWidgetPopupPlacementPolicy("))
            #expect(source.contains("taptionMarkerPopupKeyboardPlacement(placementPolicy)"))
        }
        #expect(!markerPopupSource.contains("height: availableRect.height"))
    }

    /// Owner (07-29) 1-A re-aimed this contract: software-keyboard editing
    /// still hides the search/close rail and the video close control, but the
    /// time tag column is no longer removed — edit mode keeps it and pins it
    /// to the start time alone. The old wiring
    /// (`hidesTimeTags: hidesSoftwareKeyboardEditingChrome`) must not come
    /// back.
    @Test func softwareKeyboardEditingHidesSearchCloseButKeepsStartTimeTagAndDelete() throws {
        let widgetSource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let panelSource = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")

        #expect(widgetSource.contains("hidesTopActions: hidesSubtitleEditorTopMenu"))
        #expect(!widgetSource.contains("hidesTimeTags: hidesSoftwareKeyboardEditingChrome"))
        #expect(widgetSource.contains("usesEditModeRowPresentation:"))
        #expect(widgetSource.contains(
            "&& allowsVideoPlayerClose && !hidesSoftwareKeyboardEditingChrome"
        ))
        #expect(panelSource.contains("if !hidesTopActions {"))
        #expect(panelSource.contains("if !hidesTopActions && !subtitles.isEmpty"))
        #expect(panelSource.contains("showsTimeTags: !hidesTimeTags"))
        #expect(rowSource.contains("if showsTimeTags"))
        #expect(rowSource.contains("button.subtitle_segment_delete."))
    }

    @Test func editorCanvasUsesSingleNLETimelineSnapshotForPlaybackHotPath() throws {
        let contentSource = try sourceText("Taption/ContentView.swift")
        let viewModelSource = try sourceText("Taption/UI/Release/ContentViewModel.swift")
        let canvasSource = try sourceText("Taption/UI/Release/EditorCanvasView.swift")
        let widgetSource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let editorCanvasSource = try sourceSlice(
            in: contentSource,
            from: "private var editorCanvasView: some View",
            to: "onOpenFiles: {"
        )

        #expect(editorCanvasSource.contains(
            "let timelineSnapshot = model.subtitleTimingPreviewTimelineCache"
        ))
        #expect(editorCanvasSource.contains(
            "let baseSubtitlePresentationRevision ="
        ))
        #expect(editorCanvasSource.contains(
            "let subtitlePresentationRevision: Int"
        ))
        #expect(editorCanvasSource.contains(
            "model.subtitleTimingPreviewTimelineCache?.signature.sourceFingerprint"
        ))
        #expect(editorCanvasSource.contains(
            "subtitleSourceRevision: subtitlePresentationRevision"
        ))
        #expect(editorCanvasSource.contains(
            "canonicalSubtitleSourceRevision: model.subtitleSourceRevision"
        ))
        #expect(editorCanvasSource.contains(
            "hasTransientSubtitlePresentation: hasTransientSubtitlePresentation"
        ))
        #expect(editorCanvasSource.contains(
            "?? model.nleClipTransitionResizePreviewTimelineCache"
        ))
        #expect(editorCanvasSource.contains("?? model.timelineDerivedState()"))
        #expect(editorCanvasSource.contains("let activeSubtitleID = subtitleTimingPreview == nil"))
        #expect(editorCanvasSource.contains("? model.activeSubtitleID(using: timelineSnapshot)"))
        #expect(editorCanvasSource.contains(": PlaybackSubtitleSync.resolvedActiveSubtitleID("))
        #expect(editorCanvasSource.contains("let canonicalActiveSubtitleText = model.activeSubtitleText("))
        #expect(editorCanvasSource.contains("let canonicalActiveSubtitleSegment = model.activeSubtitleSegment("))
        #expect(editorCanvasSource.contains("activeSubtitleID: activeSubtitleID"))
        #expect(editorCanvasSource.contains("let presentedEditorSubtitles: [SubtitleSegment]"))
        #expect(editorCanvasSource.contains("let canonicalEditorPanelSubtitles = model.editorPanelSubtitles(using: timelineSnapshot)"))
        #expect(editorCanvasSource.contains("let presentedTimelineSubtitles: [SubtitleSegment]"))
        #expect(editorCanvasSource.contains("let presentedTimelineSubtitleFrameIndex: FrameClockSegmentIndex"))
        #expect(editorCanvasSource.contains("translatedTimelineSubtitleFrameIndex.replacingText("))
        #expect(editorCanvasSource.contains("editorSubtitles: presentedEditorSubtitles"))
        #expect(editorCanvasSource.contains("editorPanelSubtitles: presentedEditorPanelSubtitles"))
        #expect(editorCanvasSource.contains("timelineSubtitles: presentedTimelineSubtitles"))
        #expect(editorCanvasSource.contains("timelineSubtitleFrameIndex: presentedTimelineSubtitleFrameIndex"))
        #expect(editorCanvasSource.contains("overlappingSubtitleIDs: timelineSnapshot.overlappingSubtitleIDs"))
        #expect(editorCanvasSource.contains("timelineTotalFrames: timelineSnapshot.timelineTotalFrames"))
        #expect(editorCanvasSource.contains("timelineDuration: timelineSnapshot.timelineDurationFrameTime"))
        #expect(editorCanvasSource.contains("activeSubtitleSegment: activeSubtitleSegment"))
        #expect(viewModelSource.contains("func activeSubtitleID(using cache: TimelineCache) -> UUID?"))
        #expect(viewModelSource.contains("func activeSubtitleSegment(using cache: TimelineCache, activeSubtitleID: UUID?) -> SubtitleSegment?"))
        #expect(viewModelSource.contains("displayedSubtitleFrameIndexOnDrawnTimeline"))
        #expect(viewModelSource.contains("cache.displayedSubtitleFrameIndex"))
        #expect(viewModelSource.contains("index.segment(id: activeID)"))
        #expect(canvasSource.contains("let activeSubtitleSegment: SubtitleSegment?"))
        #expect(widgetSource.contains("activeSubtitleSegment: activeSubtitleSegment"))
        #expect(!widgetSource.contains("editorSubtitles.first(where: { $0.id == id })"))
    }

    @Test func videoInfoPopupReceivesMulticlipTimelineClips() throws {
        let popupSource = try sourceText("Taption/UI/Release/VideoTimelinePopupViews.swift")
        let editorPopupSource = try sourceText("Taption/UI/Release/EditorCanvasView+Popups.swift")

        #expect(popupSource.contains("let nleTimelineClips: [AISSProjectMappedClip]"))
        #expect(popupSource.contains("videoState.multiclipVideoInfoDetailSections("))
        #expect(popupSource.contains("for: nleTimelineClips,"))
        #expect(popupSource.contains("sourceMetadata: sourceMetadataStore.entries"))
        #expect(editorPopupSource.contains("nleTimelineClips: nleTimelineClips"))
    }

    @Test func unifiedClipOverlayUsesWhiteLabelsGrayBoxesAndPlayheadOnlyWaveformTint() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let waveformRenderSource = try sourceText("Taption/UI/Release/DetailedWaveformView.swift")
        let stripSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let clipLabelSource = try sourceSlice(
            in: String(stripSource),
            from: "Text(block.displayName)",
            to: ".background(Color.clear)"
        )
        let segmentBoxSource = try sourceSlice(
            in: waveformSource,
            from: "private func nleClipSegmentBoxes(",
            to: "@MainActor"
        )
        let retainedOverlaySource = try sourceSlice(
            in: waveformSource,
            from: "private func nleClipRetainedOverlay(",
            to: "private func nleClipTrimGhostForeground("
        )

        #expect(waveformSource.contains("with: .color(NLEClipStripVisualStyle.inactiveClipWaveformSurface)"))
        #expect(waveformSource.contains("with: .color(NLEClipStripVisualStyle.selectedClipWaveformSurface)"))
        // Owner 2026-07-25 ("클립 화살표가 하이라이트 보다 위에"): the highlight
        // boxes canvas must sit inside the waveform layer BELOW the clip strip
        // overlay, so selection never covers the trim arrows or the seam ✕.
        #expect(
            sourceOrder(
                in: String(retainedOverlaySource),
                first: "nleClipWidgetSegmentBoxes(",
                second: "nleClipOverlay("
            )
        )
        #expect(
            retainedOverlaySource.contains(
                "usesRetainedVectorBase:\n                    TimelineClipSurfaceLayerPolicy.isEnabled"
            )
        )
        #expect(waveformSource.contains("NLEClipSegmentBoxesLayout.fullHeightRect("))
        #expect(!waveformSource.contains("clipSegmentHeight = max(1, widgetHeight - 2)"))
        #expect(waveformSource.contains("regularFillPath.addRect(fillRect)"))
        #expect(waveformSource.contains("selectedFillPath.addRect(fillRect)"))
        #expect(waveformSource.contains("WaveformRetainedRenderWindowPolicy.frameWindow("))
        #expect(!waveformSource.contains("@State private var retainedRenderWindowCache"))
        #expect(
            waveformSource.contains(
                "let retainedPixelWindow = retainedPixelWindow(for: layout)"
            )
        )
        #expect(
            waveformSource.contains(
                "let window = layout.retainedPageResolution?.window"
            )
        )
        #expect(waveformSource.contains("let renderStartX = retainedWindow?.startX ?? 0"))
        #expect(waveformSource.contains("let renderWidth = retainedWindow?.width ?? layout.contentWidth"))
        #expect(waveformSource.contains(".frame(width: renderWidth, height: widgetHeight"))
        #expect(waveformSource.contains(".offset(x: renderStartX)"))
        #expect(waveformSource.contains("@StateObject private var nleClipStripBlockCache = NLEClipStripBlockCacheOwner()"))
        #expect(waveformSource.contains("let nleClipBlocks = nleClipStripBlockCache.blocks("))
        #expect(waveformSource.contains("showsBlocks: showsTimelineBlocks"))
        #expect(
            waveformSource.contains(
                "nleClipRetainedOverlay(\n                                presentation: clipPresentation"
            )
        )
        #expect(waveformSource.contains("nleClipWidgetSegmentBoxes(\n                blocks: blocks"))
        #expect(waveformSource.contains("retainedOverlaySurfaceRole:"))
        #expect(waveformSource.contains("retainedOverlayContent:"))
        #expect(waveformSource.contains("foregroundContent:"))
        #expect(waveformSource.contains("nleClipTrimGhostForeground("))
        #expect(waveformSource.contains("final class NLEClipStripBlockCacheOwner: ObservableObject"))
        #expect(waveformSource.components(separatedBy: "NLEMulticlipTimelinePlanner.clipStripBlocks(").count == 2)
        #expect(!segmentBoxSource.contains(".stroke(Color.gray.opacity"))
        #expect(!waveformSource.contains("selectedClipRange:"))
        #expect(!waveformSource.contains("selectedClipWaveformRange()"))
        #expect(waveformSource.contains("let playheadClipRange = playheadClipWaveformRange("))
        #expect(waveformSource.contains("playheadClipRange: playheadClipRange"))
        #expect(!waveformRenderSource.contains("selectedClipRange"))
        #expect(waveformRenderSource.contains("guard let activeColumnRange = activeColumnRange("))
        #expect(waveformRenderSource.contains("let activeMinX = rect.minX + CGFloat(activeColumnRange.lowerBound)"))
        #expect(waveformRenderSource.contains("private func activeColumnRange("))
        #expect(!waveformRenderSource.contains("playheadClipRange?.contains(columnTime) == true"))
        // Playback keeps the waveform highlight frozen until pause/stop.
        // The leaf remains isolated so paused scrub updates do not invalidate
        // the whole panel body.
        #expect(waveformSource.contains("private struct WaveformPlaybackHighlightedDetailView: View"))
        #expect(waveformSource.contains("@State private var livePlaybackFrame: Int?"))
        #expect(!waveformSource.contains("livePlaybackRefreshRevision"))
        #expect(waveformSource.contains(".onReceive(playTimePublisher)"))
        #expect(waveformSource.contains("if !isPlaying {"))
        #expect(waveformSource.contains("guard livePlaybackFrame != frame else { return }"))
        #expect(waveformSource.contains("livePlaybackFrame ?? committedCurrentFrame"))
        #expect(waveformSource.contains("let clipIndex = NLEMulticlipTimelinePlanner.SyncedClipIndex("))
        #expect(waveformSource.contains("private func playheadClipWaveformRange("))
        #expect(waveformSource.contains("clipIndex.syncedClipID(at: currentFrame)"))
        #expect(waveformRenderSource.contains("editorInterfaceSettings.palette.waveformAccent\n                    .opacity"))
        #expect(waveformRenderSource.contains("editorInterfaceSettings.palette.inactiveWaveformAccent\n                        .opacity"))
        #expect(!waveformRenderSource.contains("NLEClipStripVisualStyle.playheadFill"))
        #expect(!waveformRenderSource.contains("isSelectedClip"))
        #expect(waveformRenderSource.contains("isPlayheadClip: true,"))
        #expect(clipLabelSource.contains("Text(block.displayName)"))
        #expect(clipLabelSource.contains("NLEClipStripVisualStyle.filenameForeground"))
        #expect(!clipLabelSource.contains(".shadow("))
        #expect(!clipLabelSource.contains(".foregroundStyle(Color.white.opacity"))
        #expect(!clipLabelSource.contains(".opacity(1)"))
        #expect(!stripSource.contains("editorInterfaceSettings.palette.mutedText.opacity"))
        #expect(!stripSource.contains("Image(systemName: \"film\")"))
        #expect(!stripSource.contains("NLEClipStripVisualStyle.selectedForeground"))
        #expect(!stripSource.contains("NLEClipStripVisualStyle.selectedFill.opacity(0.96)"))
    }

    @Test func twoFingerSliceRoutesBySurfaceAndDirection() throws {
        let source = try sourceText("Taption/UI/Release/EditorCanvasView+Actions.swift")
        let sliceSource = try sourceSlice(
            in: source,
            from: "func requestTrackpadTwoFingerSlice()",
            to: "func requestTrackpadTabTiming(source: String)"
        )

        #expect(sliceSource.contains("trackpadSliceGestureActions"))
        #expect(sliceSource.contains("slice_gesture_actions"))
        #expect(sliceSource.contains("performPlayheadSliceGestureAction("))
        #expect(sliceSource.contains("case .clipSplit:"))
        #expect(sliceSource.contains("requestSelectedNLEClipSplitIfAvailable("))
        #expect(sliceSource.contains("requestNearestNLEClipBoundaryJoinIfAvailable("))
        #expect(sliceSource.contains("requestSubtitleSplit(segmentID: slice.segmentID"))
        #expect(sliceSource.contains("requiresSelection: false"))
        #expect(sliceSource.contains("requestSilencePlayheadAdd("))
        #expect(sliceSource.contains("onDeleteSilenceSegment(silenceTarget.silenceSegment)"))
        #expect(sliceSource.contains("clip_boundary_exact_noop"))
        #expect(sliceSource.contains("subtitle_boundary_exact_noop"))
        #expect(sliceSource.contains("silence_boundary_exact_noop"))
        #expect(!sliceSource.contains("upward_subtitle_target_noop"))
        #expect(!sliceSource.contains("downward_clip_target_noop"))
    }

    @Test func nleClipSplitDefaultsToSubtitleTimingAlignment() throws {
        let source = try sourceText("Taption/UI/Release/EditorCanvasView+Actions.swift")
        let splitFunctionSource = try sourceSlice(
            in: source,
            from: "func requestSelectedNLEClipSplitIfAvailable(",
            to: "private func logNLEClipSplitIgnored"
        )
        #expect(splitFunctionSource.contains("alignsSubtitleTiming: Bool = true"))
        #expect(splitFunctionSource.contains("alignsSubtitleTiming: alignsSubtitleTiming"))
    }

    @Test func twoFingerTrackpadCommitsOnlyTheTerminalDetentedAction() throws {
        let actionSource = try sourceText("Taption/UI/Release/EditorCanvasView+Actions.swift")
        let trackpadActionSource = try sourceSlice(
            in: actionSource,
            from: "func updateTrackpadSliceVisualOffset(_ offsetY: CGFloat)",
            to: "func requestTrackpadTabTiming(source: String)"
        )
        #expect(trackpadActionSource.contains("trackpadSliceGestureActions = SubtitleSegmentSliceGesture.trackpadAction("))
        #expect(trackpadActionSource.contains("offsetY: nextOffsetY"))
        #expect(trackpadActionSource.contains(".map { [$0] } ?? []"))
        #expect(!trackpadActionSource.contains("trackpadSliceGestureActions.append(action)"))
        #expect(trackpadActionSource.contains("alignsSubtitleTiming: false"))
        #expect(trackpadActionSource.contains("requestSubtitleDelete("))
        #expect(trackpadActionSource.contains("requiresSelection: false"))
        #expect(trackpadActionSource.contains("requestSilencePlayheadAdd("))
        #expect(trackpadActionSource.contains("onDeleteSilenceSegment(silenceTarget.silenceSegment)"))

        let touchSurfaceSource = try sourceText("Taption/UI/Release/TimelineTrackpadTouchSurface.swift")
        let finishModeSource = try sourceSlice(
            in: touchSurfaceSource,
            from: "private func finishCurrentMode()",
            to: "private func finishMultiFingerTapIfNeeded()"
        )
        let touchReleaseSource = try sourceSlice(
            in: String(finishModeSource),
            from: "case .twoFingerSlice:",
            to: "case .singleFingerPending:"
        )
        #expect(touchReleaseSource.contains("let finalVisualOffset = emitTwoFingerSliceVisualOffset("))
        #expect(touchReleaseSource.contains("trackpadAction(offsetY: finalVisualOffset) != nil"))
        #expect(!touchSurfaceSource.contains("didCrossTwoFingerSliceCommitThreshold"))

        let overlaySource = try sourceText("Taption/UI/Release/TimelinePlayheadView.swift")
        let overlayCommitSource = try sourceSlice(
            in: overlaySource,
            from: "guard let action = guideResolution(",
            to: "case .playheadDrag:"
        )
        #expect(overlayCommitSource.contains("case .clipSplit:"))
        #expect(overlayCommitSource.contains("onCommitClipSlice(clipTarget)"))
        #expect(overlayCommitSource.contains("case .clipBoundaryDelete:"))
        #expect(overlayCommitSource.contains("onCommitClipBoundaryDelete()"))
        #expect(overlayCommitSource.contains("case .subtitleSplit:"))
        #expect(overlayCommitSource.contains("onCommitSlice(target)"))
        #expect(overlayCommitSource.contains("case .subtitleDelete:"))
        #expect(overlayCommitSource.contains("onCommitSubtitleDelete(target.segmentID)"))
        #expect(overlayCommitSource.contains("onCommitSilenceAdd(silenceTarget)"))
        #expect(overlayCommitSource.contains("onCommitSilenceDelete(silenceTarget)"))

        let overlayComponentsSource = try sourceText("Taption/UI/Release/TimelinePlayheadOverlayComponents.swift")
        let overlayInteractionSource = try sourceSlice(
            in: overlayComponentsSource,
            from: "PlayheadInteractiveSliceOverlay(",
            to: "private func playheadPlacementDiagnostics"
        )
        #expect(overlayInteractionSource.contains("clipTarget: clipTarget"))
        // Owner regression (07-25): the exact-seam playhead keeps the upward
        // raise live through the joinable-boundary term — the strict-interior
        // scan alone must never be the sole clip-action gate again.
        #expect(overlayInteractionSource.contains("allowsClipActions: PlayheadClipSliceAvailabilityPolicy.allowsClipActions("))
        #expect(overlayInteractionSource.contains("joinableBoundaryFrame: joinableBoundaryFrame"))
        #expect(overlayInteractionSource.contains("allowsClipBoundaryDelete: joinableBoundaryFrame != nil"))
        #expect(overlayInteractionSource.contains("allowsSubtitleActions: targets?.slice != nil || targets?.silence != nil"))
        #expect(!overlayInteractionSource.contains("actionTarget"))

        let widgetSource = try sourceText("Taption/UI/Release/EditorCanvasView+Widgets.swift")
        #expect(!widgetSource.contains("requestPlayheadSliceActionMenu("))
        #expect(widgetSource.contains("performPlayheadSliceGestureAction("))
        #expect(widgetSource.contains(".clipSplit"))
        #expect(widgetSource.contains(".clipBoundaryDelete"))
        #expect(widgetSource.contains("requiresSelection: false"))
        #expect(widgetSource.contains("requestSilenceDelete:"))

        let actionSourceForSplit = try sourceSlice(
            in: actionSource,
            from: "func requestNLEClipSplitFromPlayhead(",
            to: "private static var isTrackpadTwoFingerSliceReplayContextActive"
        )
        #expect(actionSourceForSplit.contains("let didSplit = onSplitNLEClip"))
        #expect(actionSourceForSplit.contains("if didSplit"))
        #expect(!actionSourceForSplit.contains("onSelectNLEClip(clipID)"))
    }

    @Test func trackpadSliceVisualOffsetSkipsDuplicateNoopUpdatesBeforeLogging() throws {
        let source = try sourceText("Taption/UI/Release/EditorCanvasView+Actions.swift")
        let updateSource = try sourceSlice(
            in: source,
            from: "func updateTrackpadSliceVisualOffset",
            to: "func cancelPendingSliceDraftInteractions"
        )

        #expect(updateSource.contains("let nextIsActive = nextOffsetY != 0"))
        #expect(updateSource.contains("guard nextOffsetY != trackpadSliceVisualOffsetY"))
        #expect(updateSource.contains("isPlayheadSliceDragActive != nextIsActive"))
        #expect(updateSource.contains("isPlayheadMovementVisualActive != nextIsActive"))
        #expect(updateSource.contains("return"))
        let noopGuard = try #require(updateSource.range(of: "guard nextOffsetY != trackpadSliceVisualOffsetY"))
        let traceLog = try #require(updateSource.range(of: "logEditorInteractionTrace("))
        #expect(noopGuard.lowerBound < traceLog.lowerBound)
    }

    @Test func subtitleFrameTrackUsesC132VisibleLayoutCacheBeforeRenderBlocks() throws {
        let source = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")
        let bodySource = try sourceSlice(
            in: source,
            from: "TimelineViewportCanvas(",
            to: "let viewportOverdrawDiagnostics"
        )

        #expect(source.contains("@StateObject private var visibleLayoutCache"))
        #expect(source.contains("final class SubtitleFrameTrackVisibleLayoutCache"))
        #expect(bodySource.contains("let visibleLayoutResolution = visibleLayoutCache.resolve("))
        #expect(bodySource.contains("let visibleBlocks = visibleLayoutResolution.visibleBlocks"))
        #expect(bodySource.contains("let visibleBlockLayouts = visibleLayoutResolution.visibleBlockLayouts"))
        #expect(bodySource.contains("let visibleRenderBlocks: [SegmentTimelineRenderBlock] = visibleBlockLayouts.map"))
        let cacheResolve = try #require(bodySource.range(of: "let visibleLayoutResolution = visibleLayoutCache.resolve("))
        let renderBlocks = try #require(bodySource.range(of: "let visibleRenderBlocks: [SegmentTimelineRenderBlock]"))
        #expect(cacheResolve.lowerBound < renderBlocks.lowerBound)
    }

    @Test func subtitleFrameTrackUsesC154BlockCollectionCacheBeforeVisibleLayout() throws {
        let source = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")
        let bodySource = try sourceSlice(
            in: source,
            from: "let displayFrameRanges =",
            to: "let viewportOverdrawDiagnostics"
        )

        #expect(source.contains("@StateObject private var blockCollectionCache"))
        #expect(source.contains("final class SubtitleFrameTrackBlockCollectionCache"))
        #expect(bodySource.contains("blockCollectionCache.resolveForTimelineVisibility("))
        #expect(bodySource.contains("showsBlocks: showsTimelineSegmentBlocks"))
        #expect(bodySource.contains("blockCollectionCache.resolve("))
        #expect(bodySource.contains("let blockCollection = blockCollectionResolution.blockCollection"))
        #expect(bodySource.contains("let attachedDiamondHandleKeys = blockCollectionResolution.attachedDiamondHandleKeys"))
        let blockCollectionResolve = try #require(
            bodySource.range(of: "blockCollectionCache.resolve(")
        )
        let visibleLayoutResolve = try #require(
            bodySource.range(of: "let visibleLayoutResolution = visibleLayoutCache.resolve(")
        )
        #expect(blockCollectionResolve.lowerBound < visibleLayoutResolve.lowerBound)
    }

    @Test func waveformAndSubtitleSurfacesSetSliceEditTarget() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        let subtitleSource = try sourceText("Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift")

        #expect(waveformSource.contains("onClipSliceEditTargetFocusedAtFrame(frame)"))
        #expect(waveformSource.contains("onClipSliceEditTargetActivated()"))
        #expect(subtitleSource.contains("focusSubtitleSliceEditTarget(source: \"subtitle_segment_touch\")"))
        #expect(subtitleSource.contains("focusSubtitleSliceEditTarget(source: \"subtitle_segment_select\")"))
    }

    @Test func nleClipPopupSourceDoesNotExposeOverwriteAction() throws {
        let source = try sourceText("Taption/UI/Release/TouchWidgetPopupViews.swift")
        let popupSource = try sourceSlice(
            in: source,
            from: "struct NLEClipMergeProposalPopupView",
            to: "struct NLEClipMergeProposalActionMenuState"
        )
        let stateSource = try sourceSlice(
            in: source,
            from: "struct NLEClipMergeProposalActionMenuState",
            to: "struct SubtitleTimeEditDraftState"
        )

        #expect(popupSource.contains("button.nle_clip_merge.merge"))
        #expect(popupSource.contains("button.nle_clip_merge.delete"))
        #expect(!popupSource.contains("button.nle_clip_merge.overwrite"))
        #expect(!popupSource.contains("segmentSelectionActionOverwriteTitle"))
        #expect(stateSource.contains("let mergeEnabled: Bool"))
        #expect(stateSource.contains("let deleteEnabled: Bool"))
        #expect(!stateSource.contains("overwriteEnabled"))
    }

    private func sourceText(_ path: String) throws -> String {
        try EditorSourceContractReader.read(path)
    }

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(source.range(of: endNeedle, range: start.upperBound..<source.endIndex))
        return source[start.lowerBound..<end.lowerBound]
    }

    private func sourceOrder(in source: String, first: String, second: String) -> Bool {
        guard let firstRange = source.range(of: first),
              let secondRange = source.range(of: second, range: firstRange.upperBound..<source.endIndex) else {
            return false
        }
        return firstRange.lowerBound < secondRange.lowerBound
    }
}
