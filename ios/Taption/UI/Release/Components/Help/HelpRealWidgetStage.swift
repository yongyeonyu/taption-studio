import Combine
import SwiftUI

/// Where the real parts sit inside the 360-pt help stage, in stage points. The
/// overlay uses it to put the fingers on the real trackpad and the bean on the
/// real playhead instead of on the old drawn surface.
struct HelpRealStageGeometry: Equatable {
    var trackpad: CGRect
    var clipRowY: CGFloat
    var subtitleRowY: CGFloat
    var playheadX: CGFloat
    /// Stage-space centers of the real special-column and zoom buttons.
    var buttonCenters: [HelpCoreTutorialAnchor: CGPoint] = [:]
    /// Stage-space centers of the real transport buttons, by rail item.
    var transportCenters: [(item: HelpGestureRailItem, center: CGPoint)] = []

    static func == (lhs: HelpRealStageGeometry, rhs: HelpRealStageGeometry) -> Bool {
        lhs.trackpad == rhs.trackpad && lhs.clipRowY == rhs.clipRowY
            && lhs.subtitleRowY == rhs.subtitleRowY && lhs.playheadX == rhs.playheadX
            && lhs.buttonCenters == rhs.buttonCenters
            && lhs.transportCenters.map(\.center) == rhs.transportCenters.map(\.center)
    }

    private typealias Layout = HelpGestureStageLayout

    /// Row-space point (clip row y 26, subtitle row y 90 in the drawn scene).
    private func rowY(_ y: CGFloat) -> CGFloat {
        let span = Layout.subtitleMidpointY - Layout.clipMidpointY
        return clipRowY + (y - Layout.clipMidpointY) * (subtitleRowY - clipRowY) / span
    }

    private func trackpadPoint(_ point: CGPoint, surface: CGRect) -> CGPoint {
        CGPoint(
            x: trackpad.minX + (point.x - surface.minX) / surface.width * trackpad.width,
            y: trackpad.minY + (point.y - surface.minY) / surface.height * trackpad.height
        )
    }

    /// Maps a point of the drawn scene onto the real parts.
    func map(_ point: CGPoint, scene: HelpGestureScene) -> CGPoint {
        switch scene {
        case .buttons(let items, _, _):
            let count = items.count
            let centers = items.indices.map { Layout.railItemCenter(index: $0, count: count) }
            guard let index = centers.indices.min(by: {
                abs(point.x - centers[$0].x) < abs(point.x - centers[$1].x)
            }), abs(point.y - centers[index].y) < Layout.railItemSide else { return point }
            let target: CGPoint
            if let anchor = HelpRealWidgetStage.anchor(for: items[index]), let center = buttonCenters[anchor] {
                target = center
            } else if let entry = transportCenters.first(where: { $0.item == items[index] }) {
                target = entry.center
            } else {
                return point
            }
            return CGPoint(x: target.x + point.x - centers[index].x, y: target.y + point.y - centers[index].y)
        case .moveMenu:
            guard let first = transportCenters.first else { return point }
            return CGPoint(x: point.x + first.center.x - Layout.railItemCenter(index: 0, count: 3).x, y: point.y)
        case .segments:
            if point.y >= Segment.widgetSurface.minY - 4 {
                return trackpadPoint(point, surface: Segment.widgetSurface)
            }
            return CGPoint(x: point.x, y: segmentRowY(point.y))
        case .slice(_, let viaHandle):
            if point.y >= Layout.sliceSurface.minY, !viaHandle {
                return trackpadPoint(point, surface: Layout.sliceSurface)
            }
            return CGPoint(x: point.x == Layout.centerX ? playheadX : point.x, y: rowY(point.y))
        default:
            if point.y >= Layout.widgetSurface.minY - 8 {
                return trackpadPoint(point, surface: Layout.widgetSurface)
            }
            return point
        }
    }

    func beanY(_ y: CGFloat) -> CGFloat { rowY(y) }

    private typealias Segment = HelpSegmentStageLayout

    /// Where a drawn segment row sits over the real subtitle and clip rows.
    func rowRect(_ track: HelpSegmentTrack) -> CGRect {
        let y = track == .clip ? clipRowY : subtitleRowY
        return CGRect(x: 8, y: y - 17, width: 344, height: 34)
    }

    private func segmentRowY(_ y: CGFloat) -> CGFloat {
        let drawnClip = Segment.clipRow.midY
        let span = Segment.subtitleRow.midY - drawnClip
        return clipRowY + (y - drawnClip) * (subtitleRowY - clipRowY) / span
    }
}

/// What the real fixture shows for one animation frame.
struct HelpRealStageContent: Equatable {
    var playheadX: Double = 180
    var zoom: Double = 1
    /// Subtitle ranges in stage x (8...352 spans the whole project).
    var subtitles: [ClosedRange<Double>] = [24...110, 150...260, 290...340]
    var selectedSubtitle = 0
    /// Stage x where the clip is cut in two; nil keeps one clip.
    var clipCutX: Double?
    var canUndo = false
    var canRedo = false
    var isPlaying = false
    var loopActive = false
    /// Clip ranges in stage x; nil keeps `clipCutX` behaviour.
    var clipRanges: [ClosedRange<Double>]?
    var selectedClip: Int?

    private typealias Layout = HelpGestureStageLayout

    static func make(spec: HelpGestureSpec, frame: HelpGestureFrame) -> HelpRealStageContent {
        var content = HelpRealStageContent()
        content.playheadX = frame.value(.playheadX, default: Layout.centerX)
        content.zoom = frame.value(.zoom, default: 1)
        switch spec.scene {
        case .boundaryAlign:
            let boundary = frame.value(.boundaryX, default: 130)
            content.subtitles = [24...max(25, boundary), 212...340]
        case .history(let redo):
            let result = frame.value(.result)
            let present = (redo ? result : 1 - result) > 0.5
            content.subtitles = present ? [24...110, 150...260, 290...340] : [24...110, 290...340]
            content.selectedSubtitle = 0
            content.canUndo = !redo
            content.canRedo = redo
        case .slice(let target, _):
            let split = frame.value(.splitResult)
            let removed = frame.value(.deleteResult)
            let cut = Layout.centerX
            if target == .subtitle {
                if split > 0.001 {
                    content.subtitles = removed > 0.5 ? [60...(cut - 4)] : [60...(cut - 4), (cut + 4)...300]
                } else {
                    content.subtitles = [60...300]
                }
            } else {
                content.subtitles = [60...300]
                content.clipCutX = (split > 0.001 && removed <= 0.5) ? cut : nil
            }
        case .segments(let scene):
            let time = frame.time
            func range(_ block: HelpSegmentBlock) -> ClosedRange<Double>? {
                guard block.style == .solid, block.opacity.value(at: time) > 0.01 else { return nil }
                let start = block.start.value(at: time), end = block.end.value(at: time)
                return end - start > 1 ? start...end : nil
            }
            let subtitles = scene.blocks.filter { $0.track == .subtitle }.compactMap { block in
                range(block).map { (block, $0) }
            }
            if !subtitles.isEmpty {
                content.subtitles = subtitles.map(\.1)
                content.selectedSubtitle = subtitles.firstIndex { $0.0.selected.value(at: time) > 0.5 } ?? 0
            }
            let clips = scene.blocks.filter { $0.track == .clip }.compactMap { block in
                range(block).map { (block, $0) }
            }
            if clips.count > 1 {
                content.clipRanges = clips.map(\.1)
                content.selectedClip = clips.firstIndex { $0.0.selected.value(at: time) > 0.5 }
            }
        case .buttons(_, _, let result):
            let progress = frame.value(.result)
            content.isPlaying = result == .playback && progress > 0.5
            if result == .loop {
                content.loopActive = progress > 0.5
                content.selectedSubtitle = 1
            }
        default:
            break
        }
        return content
    }
}

/// Help stage that assembles the REAL touch-widget parts (subtitle track,
/// global canvas, trackpad and special-button column) from fixture data, so the
/// animation shows the app's own UI in the current theme. Fingers, zones and
/// readouts are drawn on top by `HelpGestureSceneRenderer.drawOverlay`.
///
/// The fixture owns no document, persistence or playback; every callback is a
/// no-op and hit testing is off. Only the scenes in `supports(_:)` use it.
struct HelpRealWidgetStage: View {
    let spec: HelpGestureSpec
    let frame: HelpGestureFrame
    let renderer: HelpGestureSceneRenderer

    @StateObject private var fixture = HelpRealWidgetFixture()
    @State private var trackpadGlobal: CGRect?
    @State private var buttonFramesGlobal: [HelpCoreTutorialAnchor: CGRect] = [:]

    /// Reference width the real panel is laid out at before it is scaled into
    /// the 360-pt stage. Wide enough that real text stays readable.
    private static let referenceWidth: CGFloat = 560

    static func supports(_ scene: HelpGestureScene) -> Bool {
        switch scene {
        case .scrub(let keyboardOpen): return !keyboardOpen
        case .zoomPinch, .boundaryAlign, .history, .slice, .segments: return true
        case .buttons(let items, let highlighted, _):
            return items.indices.contains(highlighted) && anchor(for: items[highlighted]) != nil
        default: return false
        }
    }

    /// The real control a drawn rail item stands for; nil when the real button
    /// lives outside the touch widget (frame step, scissors, lasso, ...).
    static func anchor(for item: HelpGestureRailItem) -> HelpCoreTutorialAnchor? {
        switch item {
        case .symbol("minus"): return .zoomOut
        case .symbol("plus"): return .zoomIn
        case .glyph("%"): return .zoomFit
        case .symbol("repeat"): return .specialRepeat
        case .symbol("play.fill"): return .specialPlayback
        case .symbol("chevron.left.2"): return .specialPrevious
        case .symbol("chevron.right.2"): return .specialNext
        default: return nil
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / spec.stage.width
            let panelScale = spec.stage.width / Self.referenceWidth
            let referenceSize = CGSize(width: Self.referenceWidth, height: stageHeight / panelScale)
            let content = HelpRealStageContent.make(spec: spec, frame: frame)
            let origin = proxy.frame(in: .global).origin
            let geometry = resolveGeometry(origin: origin, scale: scale)
            ZStack(alignment: .topLeading) {
                SubtitleSegmentsPanelView(
                    context: fixture.context(content),
                    callbacks: HelpRealWidgetFixture.callbacks,
                    gestureManager: fixture.gestureManager,
                    canonicalLaneViewportWidth: referenceSize.width
                )
                .environment(\.horizontalSizeClass, .regular)
                .environment(\.verticalSizeClass, .regular)
                .frame(width: referenceSize.width, height: referenceSize.height)
                .scaleEffect(panelScale * scale, anchor: .topLeading)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 14 * scale, style: .continuous))
                .allowsHitTesting(false)
                .accessibilityRepresentation { Color.clear.accessibilityHidden(true) }

                Canvas { context, size in
                    var drawing = context
                    renderer.drawOverlay(frame, in: &drawing, size: size, geometry: geometry)
                }
                .allowsHitTesting(false)
            }
            .onPreferenceChange(TouchWidgetTrackpadInteractionFramePreferenceKey.self) { frame in
                if trackpadGlobal != frame { trackpadGlobal = frame }
            }
            .onPreferenceChange(HelpCoreTutorialGlobalFrameKey.self) { frames in
                if buttonFramesGlobal != frames { buttonFramesGlobal = frames }
            }
        }
        .aspectRatio(spec.stage.width / stageHeight, contentMode: .fit)
    }

    /// The real special column needs the room of the standard widget stage, so
    /// the short button-rail stage grows to it.
    private var stageHeight: CGFloat {
        max(spec.stage.height, HelpGestureStageLayout.widgetHeight)
    }

    private func resolveGeometry(origin: CGPoint, scale: CGFloat) -> HelpRealStageGeometry {
        let stage = CGSize(width: spec.stage.width, height: stageHeight)
        var trackpad = CGRect(x: 8, y: stage.height * 0.4, width: 344, height: stage.height * 0.58)
        if let global = trackpadGlobal, scale > 0 {
            trackpad = CGRect(
                x: (global.minX - origin.x) / scale,
                y: (global.minY - origin.y) / scale,
                width: global.width / scale,
                height: global.height / scale
            )
        }
        var geometry = HelpRealStageGeometry(
            trackpad: trackpad,
            clipRowY: stage.height * 0.22,
            subtitleRowY: stage.height * 0.10,
            playheadX: HelpGestureStageLayout.centerX
        )
        if scale > 0 {
            for (anchor, global) in buttonFramesGlobal {
                geometry.buttonCenters[anchor] = CGPoint(
                    x: (global.midX - origin.x) / scale,
                    y: (global.midY - origin.y) / scale
                )
            }
        }
        return geometry
    }
}

/// Isolated sample state for the Help stage: no document model, persistence or
/// running playback.
@MainActor
final class HelpRealWidgetFixture: ObservableObject {
    private let playTimePublisher = PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>()
    private let committedPresentation = SubtitleTimelineCommittedPresentationCoordinator()
    private let keyboardNavigation = EditorTextInputNavigationController()
    let gestureManager = SubtitleFrameTrackGestureManager()
    var playTime: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never> { playTimePublisher }

    func videoState(frame: Int) -> VideoPresentationState {
        VideoPresentationState(
            currentTime: Double(frame) / Self.fps,
            duration: Self.duration,
            currentFrame: frame,
            totalFrames: Self.totalFrames,
            fps: Self.fps,
            resolution: Self.resolution,
            sourceName: "Taption.mp4"
        )
    }

    static let fps = 30.0
    static let totalFrames = 360
    static let duration = Double(totalFrames) / fps
    private static let resolution = CGSize(width: 640, height: 360)
    private static let sampleTexts = ["Hello", "Welcome", "Thanks", "Okay"]

    /// Stage x (8...352) to project time.
    private static func time(forX x: Double) -> Double {
        min(max((x - 8) / 344, 0), 1) * duration
    }

    private static func clips(cutX: Double?, ranges explicit: [ClosedRange<Double>]?) -> [AISSProjectMappedClip] {
        let cutFrame = cutX.map { Int((time(forX: $0) * fps).rounded()) }
        var ranges: [(Int, Int)] = cutFrame.map { [(0, $0), ($0, totalFrames)] } ?? [(0, totalFrames)]
        if let explicit {
            ranges = explicit.map {
                (Int((time(forX: $0.lowerBound) * fps).rounded()), Int((time(forX: $0.upperBound) * fps).rounded()))
            }.filter { $0.1 > $0.0 }
        }
        return ranges.enumerated().map { index, range in
            AISSProjectMappedClip(
                id: "help-stage-\(index)", order: index, kind: .video,
                sourceURL: nil, displayName: "Taption.mp4",
                timelineStartFrame: range.0, timelineEndFrame: range.1,
                timelineStart: Double(range.0) / fps, timelineEnd: Double(range.1) / fps,
                sourceFrameCount: range.1 - range.0, sourceDuration: Double(range.1 - range.0) / fps,
                sourceStartFrame: range.0, sourceEndFrame: range.1,
                sourceMediaFrameCount: totalFrames, sourceMediaDuration: duration,
                fps: fps, sourceSize: resolution,
                sourceInstanceID: "help-stage"
            )
        }
    }

    /// The sample rows and clips one stage content describes.
    static func sample(_ content: HelpRealStageContent) -> (
        subtitles: [SubtitleSegment],
        selectedSubtitleID: UUID?,
        clips: [AISSProjectMappedClip],
        selectedClipID: String?,
        frame: Int
    ) {
        let subtitles = content.subtitles.enumerated().map { index, range in
            SubtitleSegment(
                index: index + 1,
                start: time(forX: range.lowerBound),
                end: time(forX: range.upperBound),
                text: sampleTexts[index % sampleTexts.count]
            )
        }
        return (
            subtitles,
            subtitles.indices.contains(content.selectedSubtitle)
                ? subtitles[content.selectedSubtitle].id : subtitles.first?.id,
            clips(cutX: content.clipCutX, ranges: content.clipRanges),
            content.selectedClip.map { "help-stage-\($0)" },
            Int((time(forX: content.playheadX) * fps).rounded())
        )
    }

    func context(_ content: HelpRealStageContent) -> TimelinePresentationContext {
        let sample = Self.sample(content)
        return context(
            subtitles: sample.subtitles,
            selected: sample.selectedSubtitleID,
            clips: sample.clips,
            selectedClipID: sample.selectedClipID,
            frame: sample.frame,
            revision: 0,
            isPlaying: content.isPlaying,
            loopActive: content.loopActive,
            undoCount: content.canUndo ? 1 : 0,
            redoCount: content.canRedo ? 1 : 0,
            zoomState: .constant(TimelineZoomState(scale: max(content.zoom * 1.5, TimelineZoomState.fitScale))),
            viewportState: .constant(TimelineViewportState())
        )
    }

    func context(sandbox: HelpTryItSandbox) -> TimelinePresentationContext {
        context(
            subtitles: sandbox.subtitles,
            selected: sandbox.selectedSubtitleID,
            clips: sandbox.clips,
            selectedClipID: sandbox.selectedClipID,
            frame: sandbox.playheadFrame,
            revision: sandbox.subtitlesRevision,
            isPlaying: sandbox.isPlaying,
            loopActive: sandbox.isLoopActive,
            undoCount: sandbox.undoCount,
            redoCount: sandbox.redoCount,
            zoomState: Binding(get: { sandbox.zoomState }, set: { sandbox.zoomState = $0 }),
            viewportState: Binding(get: { sandbox.viewportState }, set: { sandbox.viewportState = $0 })
        )
    }

    private func context(
        subtitles: [SubtitleSegment],
        selected: UUID?,
        clips: [AISSProjectMappedClip],
        selectedClipID: String?,
        frame: Int,
        revision: Int,
        isPlaying: Bool,
        loopActive: Bool,
        undoCount: Int,
        redoCount: Int,
        zoomState: Binding<TimelineZoomState>,
        viewportState: Binding<TimelineViewportState>
    ) -> TimelinePresentationContext {
        let videoState = videoState(frame: frame)
        return TimelinePresentationContext(
            subtitles: subtitles,
            subtitleStyleSettings: .desktopDefault,
            subtitlesRevision: revision,
            canonicalSubtitlesRevision: revision,
            hasTransientSubtitlePresentation: false,
            videoState: videoState,
            playTimePublisher: playTimePublisher,
            committedSubtitlePresentationCoordinator: committedPresentation,
            timelineTotalFrames: Self.totalFrames,
            isVideoLoaded: true,
            isPremiumActive: true,
            isBetaMode: false,
            activeSubtitleID: selected,
            selectedSubtitleID: selected,
            overlappingSubtitleIDs: [],
            unsavedSubtitleChanges: .empty,
            selectionFocusToken: nil,
            selectionFollowBehavior: .center,
            navigationFocusFrame: nil,
            isPlaying: isPlaying,
            playbackClockIsPlaying: isPlaying,
            isSelectedSubtitleLoopPlaybackActive: loopActive,
            canUndoSubtitleEdit: undoCount > 0,
            subtitleUndoCount: undoCount,
            canRedoSubtitleEdit: redoCount > 0,
            subtitleRedoCount: redoCount,
            editingSubtitleID: nil,
            focusedEditingSubtitleID: nil,
            editorUIMode: .landscapeNormal,
            editorModeTransitionGeneration: 0,
            hostsEditModeSubtitleOverlayEditor: false,
            keepsTouchWidgetVisibleDuringEditing: false,
            isSoftwareKeyboardVisibleDuringEditing: false,
            keyboardNavigationMode: nil,
            showsEmbeddedTouchControls: true,
            splitPreview: nil,
            subtitleSplitDraft: nil,
            silencePlayheadAddDraft: nil,
            subtitleMergeProposal: nil,
            subtitleSelectionActionState: nil,
            nleClipMergeProposal: nil,
            subtitleSelectionMoveState: nil,
            playheadVisualState: .normal,
            showsPlayheadLine: true,
            trackpadSliceVisualOffsetY: 0,
            sliceEditTarget: selectedClipID == nil ? .subtitle : .clip,
            voiceScriptState: VoiceScriptAuthoringState(),
            speechRanges: [],
            cutBoundaryCandidates: .empty,
            nleTimelineClips: clips,
            selectedNLEClipTransitionPair: nil,
            trackpadSegmentBoundaryIndex: .empty,
            selectedNLEClipID: selectedClipID,
            isPlayheadSnapped: false,
            forceTrackpadPlayheadMovementMode: false,
            homeRecentTrackpadState: nil,
            isVoiceInputPanelVisible: false,
            isVoiceInputBoundaryPanelVisible: false,
            voiceInputBoundaryDraft: VoiceInputBoundaryDraftState(
                currentFrame: frame,
                totalFrames: Self.totalFrames,
                fps: Self.fps
            ),
            voiceInputMenuState: VoiceInputMenuState(
                isVideoReady: true,
                isPlayheadInGap: false,
                hasSelectedPlaceholder: false,
                hasMarkedStart: false,
                hasCandidateRange: false,
                overlapsExistingSubtitle: false
            ),
            voiceInputLiveVADSessionState: nil,
            voiceInputSpeechSessionState: nil,
            keyboardNavigationController: keyboardNavigation,
            suppressesInlineTextFocusAcquisition: true,
            // Real zoom is logarithmic and 1 is "fit the whole project"; a
            // normal editing view is zoomed in, so the stage starts at 1.5x.
            zoomState: zoomState,
            viewportState: viewportState
        )
    }

    static let callbacks = TimelineInteractionCallbacks(
        onTouchSelectSubtitleSegment: { _ in },
        onSelectSubtitleSegment: { _, _ in },
        onDismissEditingTouch: {},
        onAddSubtitleFromSilenceSegment: { _ in },
        onBeginSubtitleTextEditing: { _ in },
        onEditSubtitleText: { _, _ in },
        onTimelineTextFocusChanged: { _, _ in },
        onCancelSubtitleSplit: {},
        onCancelSilencePlayheadAdd: {},
        onCancelSubtitleSelectionAction: {},
        onRequestSubtitleSelectionActionFromDrag: { _ in },
        onBeginSubtitleBoundaryDrag: { _, _, _ in },
        onFinishSubtitleBoundaryDrag: { _, _, _, _ in },
        onCancelSubtitleBoundaryDrag: {},
        onRequestSubtitleMergeProposal: { _ in },
        onApplySubtitleSegmentUXCommitPlan: { _, _ in },
        onCancelSubtitleSelectionMove: {},
        onBeginSubtitleSelectionMove: { _ in },
        onFinishSubtitleSelectionMove: { _, _ in },
        onBeginSubtitleSegmentMove: { _ in },
        onFinishSubtitleSegmentMove: { _, _ in nil },
        onCancelSubtitleSegmentMove: { _ in },
        onJumpToTimelineMarker: { _ in },
        onScrubToFrame: { _, _ in },
        onCommitSubtitleMoveToFrame: { _ in },
        onTogglePlaybackNormal: {},
        onTogglePlaybackEditing: {},
        onToggleSelectedSubtitleLoopPlayback: {},
        onEditSpeakerAvatar: { _, _, _, _ in },
        onSelectPreviousVoiceScriptSegment: {},
        onSelectNextVoiceScriptSegment: {},
        onRestartVoiceScriptRecording: {},
        onToggleVoiceScriptRecording: {},
        onFocusViewportCenterFrame: { _, _ in },
        onTrackpadTouchShouldDismissEditing: { false },
        onTrackpadSingleTap: {},
        onTrackpadDoubleTap: { _ in },
        onTrackpadTwoFingerSliceTriggered: {},
        onTrackpadTwoFingerTapTriggered: { _ in },
        onOpenMarkerMemo: {},
        onTrackpadHistoryAction: { _ in false },
        onTrackpadTwoFingerSliceVisualOffsetChanged: { _ in },
        onTrackpadPlayheadScrubToFrame: { _, _, _ in },
        onSubtitleSplitDividerScrubToFrame: { _, _ in },
        onSubtitleSplitHandleCursorScrub: { _ in },
        onHomeRecentHighlightScrub: { _ in },
        onHomeRecentOpenHighlighted: {},
        onSelectNLEClip: { _ in },
        onMoveNLEClip: { _, _ in false },
        onAdjustSelectedNLEClip: { _, _, _ in false },
        onClipTrimLivePreviewEvent: { _ in },
        onRequestNLEClipMergeProposal: { _, _ in false },
        onDeleteNLEClipCutBoundary: { _ in },
        onTrackpadPlayheadMovementModeChanged: { _ in },
        onUserNavigationStarted: {},
        onTimelineInteractionAnchorFrame: { 0 },
        onKeyboardNavigationTouchBegan: {},
        onKeyboardNavigationTouchEnded: {},
        onKeyboardNavigationMoveUp: {},
        onKeyboardNavigationMoveDown: {},
        onKeyboardNavigationMoveLeft: {},
        onKeyboardNavigationMoveRight: {},
        onKeyboardEscapePressed: {},
        onConfirmVoiceInputSpeechSession: {},
        onPlayheadSnapChanged: { _ in }
    )
}


/// Help stage for the buttons that live on the real playback transport (frame
/// step, scissors, eraser, tap timing, pencil). It shows the app's own
/// `FooterVideoTransportControlsView` in the current theme with a no-op fixture.
struct HelpRealTransportStage: View {
    let spec: HelpGestureSpec
    let frame: HelpGestureFrame
    let renderer: HelpGestureSceneRenderer

    @State private var transportGlobal: CGRect?

    private static let buttonSize: CGFloat = 32
    private static let buttonSpacing: CGFloat = 4

    /// Visible order of the full transport.
    private static let order: [HelpGestureRailItem] = [
        .symbol("chevron.left.2"), .symbol("chevron.left"), .symbol("scissors"),
        .symbol("eraser"), .symbol("play.fill"), .glyph("I"), .symbol("pencil"),
        .symbol("chevron.right"), .symbol("chevron.right.2")
    ]

    static func supports(_ scene: HelpGestureScene) -> Bool {
        if case .moveMenu = scene { return true }
        guard case .buttons(let items, let highlighted, _) = scene, items.indices.contains(highlighted) else { return false }
        return HelpRealWidgetStage.anchor(for: items[highlighted]) == nil
            && order.contains(items[highlighted])
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / spec.stage.width
            let origin = proxy.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                FooterVideoTransportControlsView(
                    isVideoLoaded: true,
                    isPlaying: false,
                    size: Self.buttonSize,
                    iconFontSize: 14,
                    buttonSpacing: Self.buttonSpacing,
                    onJumpBackward: {},
                    onStepBackwardFrame: {},
                    onTogglePlayback: {},
                    onTabTiming: {},
                    onStepForwardFrame: {},
                    onJumpForward: {},
                    onSlice: {},
                    isSliceEnabled: true,
                    isEditActionEnabled: true,
                    onToggleEditMode: {},
                    isEraseClipActionEnabled: true,
                    isEraseSubtitleActionEnabled: true,
                    onEraseClipSegment: {},
                    onEraseSubtitleSegment: {}
                )
                .scaleEffect(scale, anchor: .center)
                .position(x: proxy.size.width / 2, y: transportCenterY(height: proxy.size.height, scale: scale))
                .allowsHitTesting(false)
                .accessibilityRepresentation { Color.clear.accessibilityHidden(true) }

                Canvas { context, size in
                    var drawing = context
                    renderer.drawOverlay(frame, in: &drawing, size: size, geometry: geometry(origin: origin, scale: scale))
                }
                .allowsHitTesting(false)
            }
            .onPreferenceChange(PlaybackTransportFramePreferenceKey.self) { frames in
                if transportGlobal != frames.first { transportGlobal = frames.first }
            }
        }
        .aspectRatio(spec.stage.width / spec.stage.height, contentMode: .fit)
    }

    /// The move-menu scene slides the whole transport between its slots.
    private func transportCenterY(height: CGFloat, scale: CGFloat) -> CGFloat {
        guard case .moveMenu = spec.scene else { return height / 2 }
        let railY = frame.value(.railY, default: Double(HelpGestureStageLayout.moveMenuSlotYs[2]))
        return CGFloat(railY) * scale
    }

    private func geometry(origin: CGPoint, scale: CGFloat) -> HelpRealStageGeometry {
        var geometry = HelpRealStageGeometry(
            trackpad: .zero,
            clipRowY: 0,
            subtitleRowY: 0,
            playheadX: HelpGestureStageLayout.centerX
        )
        guard let global = transportGlobal, scale > 0 else { return geometry }
        let pitch = Self.buttonSize + Self.buttonSpacing
        let span = pitch * CGFloat(Self.order.count - 1)
        let midX = (global.midX - origin.x) / scale
        let midY = (global.midY - origin.y) / scale
        let startX = midX - span / 2
        geometry.transportCenters = Self.order.enumerated().map { index, item in
            (item, CGPoint(x: startX + pitch * CGFloat(index), y: midY))
        }
        return geometry
    }
}
