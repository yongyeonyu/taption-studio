import Combine
import SwiftUI

/// The state behind "Try it yourself" in a Help gesture page. The real touch-widget
/// parts send their real callbacks here, and they change this sample timeline only:
/// no document, persistence or media. Clip edits go through the same
/// `NLESingleVideoTrackEditor` the editor uses.
@MainActor
final class HelpTryItSandbox: ObservableObject {
    static let fps = HelpRealWidgetFixture.fps
    static let totalFrames = HelpRealWidgetFixture.totalFrames

    private struct Snapshot {
        let subtitles: [SubtitleSegment]
        let clips: [AISSProjectMappedClip]
    }

    @Published private(set) var subtitles: [SubtitleSegment]
    @Published private(set) var clips: [AISSProjectMappedClip]
    @Published private(set) var playheadFrame: Int
    @Published private(set) var selectedSubtitleID: UUID?
    @Published private(set) var selectedClipID: String?
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoopActive = false
    @Published private(set) var subtitlesRevision = 0
    @Published var zoomState: TimelineZoomState
    @Published var viewportState = TimelineViewportState()
    @Published var sliceVisualOffset: CGFloat = 0

    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private var playbackTask: Task<Void, Never>?

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var undoCount: Int { undoStack.count }
    var redoCount: Int { redoStack.count }

    init(start: HelpRealStageContent) {
        let fixtureContent = HelpRealWidgetFixture.sample(start)
        subtitles = fixtureContent.subtitles
        clips = fixtureContent.clips
        playheadFrame = fixtureContent.frame
        selectedSubtitleID = fixtureContent.selectedSubtitleID
        selectedClipID = fixtureContent.selectedClipID
        zoomState = TimelineZoomState(scale: max(start.zoom * 1.5, TimelineZoomState.fitScale))
    }

    deinit { playbackTask?.cancel() }

    func stop() {
        playbackTask?.cancel()
        playbackTask = nil
        isPlaying = false
    }

    // MARK: Navigation

    func scrub(to frame: Int) {
        playheadFrame = min(max(frame, 0), Self.totalFrames)
    }

    func step(by frames: Int) {
        scrub(to: playheadFrame + frames)
    }

    func jump(forward: Bool) {
        let boundaries = subtitles.flatMap { [frame(of: $0.start), frame(of: $0.end)] }.sorted()
        let target = forward
            ? boundaries.first { $0 > playheadFrame } ?? Self.totalFrames
            : boundaries.last { $0 < playheadFrame } ?? 0
        scrub(to: target)
    }

    func togglePlayback() {
        if isPlaying {
            stop()
            return
        }
        isPlaying = true
        playbackTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1 / Self.fps))
                guard let self, !Task.isCancelled else { return }
                self.advancePlayback()
            }
        }
    }

    private func advancePlayback() {
        if isLoopActive, let row = selectedRow, playheadFrame >= frame(of: row.end) {
            scrub(to: frame(of: row.start))
        } else if playheadFrame >= Self.totalFrames {
            stop()
        } else {
            step(by: 1)
        }
    }

    func toggleLoop() {
        isLoopActive.toggle()
        if isLoopActive, let row = selectedRow { scrub(to: frame(of: row.start)) }
        if isLoopActive, !isPlaying { togglePlayback() }
    }

    // MARK: Subtitle edits

    func selectSubtitle(_ id: UUID) {
        selectedSubtitleID = id
        selectedClipID = nil
    }

    /// Splits the subtitle or the clip under the playhead, as the slice does.
    func slice() {
        if let selectedClipID {
            applyClip(.addCut(clipID: selectedClipID, timelineFrame: playheadFrame, minimumSideFrames: 1))
            return
        }
        guard let index = subtitles.firstIndex(where: { frame(of: $0.start) < playheadFrame && playheadFrame < frame(of: $0.end) }) else {
            return
        }
        let row = subtitles[index]
        let time = Double(playheadFrame) / Self.fps
        commit {
            subtitles[index] = rebuilt(row, start: row.start, end: time)
            subtitles.insert(SubtitleSegment(index: 0, start: time, end: row.end, text: row.text), at: index + 1)
        }
        selectedSubtitleID = subtitles[index + 1].id
    }

    /// Moves the nearest subtitle boundary to the playhead.
    func alignNearestBoundary() {
        var nearest: (index: Int, edge: SubtitleBoundaryEdge, distance: Int)?
        for (index, row) in subtitles.enumerated() {
            for edge in [SubtitleBoundaryEdge.start, .end] {
                let distance = abs(frame(of: edge == .start ? row.start : row.end) - playheadFrame)
                if distance > 0, distance < nearest?.distance ?? .max {
                    nearest = (index, edge, distance)
                }
            }
        }
        guard let nearest else { return }
        moveBoundary(of: subtitles[nearest.index].id, edge: nearest.edge, toFrame: playheadFrame)
    }

    func moveBoundary(of id: UUID, edge: SubtitleBoundaryEdge, toFrame target: Int) {
        guard let index = subtitles.firstIndex(where: { $0.id == id }) else { return }
        let row = subtitles[index]
        let time: Double
        switch edge {
        case .start:
            let minimum = index > 0 ? subtitles[index - 1].end : 0
            time = min(max(Double(target) / Self.fps, minimum), row.end - 1 / Self.fps)
        case .end:
            let maximum = index + 1 < subtitles.count ? subtitles[index + 1].start : HelpRealWidgetFixture.duration
            time = max(min(Double(target) / Self.fps, maximum), row.start + 1 / Self.fps)
        }
        commit {
            subtitles[index] = edge == .start
                ? rebuilt(row, start: time, end: row.end)
                : rebuilt(row, start: row.start, end: time)
        }
    }

    func applyRange(of id: UUID, startFrame: Int, endFrame: Int) {
        guard let index = subtitles.firstIndex(where: { $0.id == id }) else { return }
        let row = subtitles[index]
        commit {
            subtitles[index] = rebuilt(row, start: Double(startFrame) / Self.fps, end: Double(endFrame) / Self.fps)
            subtitles.sort { $0.start < $1.start }
        }
    }

    /// Moves a row to a new start, stopping at its neighbours. Returns the start it reached.
    func moveSubtitle(_ id: UUID, toStartFrame target: Int) -> Int? {
        guard let index = subtitles.firstIndex(where: { $0.id == id }) else { return nil }
        let row = subtitles[index]
        let length = row.end - row.start
        let minimum = index > 0 ? subtitles[index - 1].end : 0
        let maximum = (index + 1 < subtitles.count ? subtitles[index + 1].start : HelpRealWidgetFixture.duration) - length
        let start = min(max(Double(target) / Self.fps, minimum), max(minimum, maximum))
        commit { subtitles[index] = rebuilt(row, start: start, end: start + length) }
        return frame(of: start)
    }

    func editText(of id: UUID, to text: String) {
        guard let index = subtitles.firstIndex(where: { $0.id == id }), subtitles[index].text != text else { return }
        let row = subtitles[index]
        commit {
            subtitles[index] = SubtitleSegment(id: row.id, index: row.index, start: row.start, end: row.end, text: text)
        }
    }

    func deleteSelectedSubtitle() {
        guard let selectedSubtitleID, let index = subtitles.firstIndex(where: { $0.id == selectedSubtitleID }) else { return }
        commit { subtitles.remove(at: index) }
        self.selectedSubtitleID = subtitles.indices.contains(index) ? subtitles[index].id : subtitles.last?.id
    }

    // MARK: Clip edits

    func selectClip(_ id: String) {
        selectedClipID = id
    }

    @discardableResult
    func applyClip(_ command: NLESingleVideoTrackEditor.Command) -> Bool {
        guard case .success(let outcome) = NLESingleVideoTrackEditor.apply(command, to: clips, timelineFPS: Self.fps) else {
            return false
        }
        commit { clips = outcome.clips }
        return true
    }

    func hideSelectedClip() {
        guard let selectedClipID else { return }
        applyClip(.markDeleted(clipID: selectedClipID))
    }

    // MARK: History

    func undo() -> Bool {
        guard let previous = undoStack.popLast() else { return false }
        redoStack.append(Snapshot(subtitles: subtitles, clips: clips))
        restore(previous)
        return true
    }

    func redo() -> Bool {
        guard let next = redoStack.popLast() else { return false }
        undoStack.append(Snapshot(subtitles: subtitles, clips: clips))
        restore(next)
        return true
    }

    private func restore(_ snapshot: Snapshot) {
        subtitles = snapshot.subtitles
        clips = snapshot.clips
        subtitlesRevision += 1
    }

    private func commit(_ change: () -> Void) {
        undoStack.append(Snapshot(subtitles: subtitles, clips: clips))
        redoStack.removeAll()
        change()
        subtitlesRevision += 1
    }

    // MARK: Helpers

    private var selectedRow: SubtitleSegment? {
        subtitles.first { $0.id == selectedSubtitleID }
    }

    private func frame(of time: TimeInterval) -> Int {
        Int((time * Self.fps).rounded())
    }

    private func rebuilt(_ row: SubtitleSegment, start: TimeInterval, end: TimeInterval) -> SubtitleSegment {
        SubtitleSegment(id: row.id, index: row.index, start: start, end: end, text: row.text)
    }

    // MARK: Callbacks

    /// The real timeline's callbacks, routed to this sample. Popups and modes that
    /// live in the editor outside the touch widget stay no-ops.
    var callbacks: TimelineInteractionCallbacks {
        TimelineInteractionCallbacks(
            onTouchSelectSubtitleSegment: { [weak self] in self?.selectSubtitle($0) },
            onSelectSubtitleSegment: { [weak self] id, _ in self?.selectSubtitle(id) },
            onDismissEditingTouch: {},
            onAddSubtitleFromSilenceSegment: { _ in },
            onBeginSubtitleTextEditing: { _ in },
            onEditSubtitleText: { [weak self] in self?.editText(of: $0, to: $1) },
            onTimelineTextFocusChanged: { _, _ in },
            onCancelSubtitleSplit: {},
            onCancelSilencePlayheadAdd: {},
            onCancelSubtitleSelectionAction: {},
            onRequestSubtitleSelectionActionFromDrag: { _ in },
            onBeginSubtitleBoundaryDrag: { _, _, _ in },
            onFinishSubtitleBoundaryDrag: { [weak self] id, edge, _, target in
                self?.moveBoundary(of: id, edge: edge, toFrame: target)
            },
            onCancelSubtitleBoundaryDrag: {},
            onRequestSubtitleMergeProposal: { _ in },
            onApplySubtitleSegmentUXCommitPlan: { [weak self] plan, _ in
                if case .applyMove(let id, let range, _) = plan {
                    self?.applyRange(of: id, startFrame: range.startFrame, endFrame: range.endFrame)
                }
            },
            onCancelSubtitleSelectionMove: {},
            onBeginSubtitleSelectionMove: { _ in },
            onFinishSubtitleSelectionMove: { _, _ in },
            onBeginSubtitleSegmentMove: { _ in },
            onFinishSubtitleSegmentMove: { [weak self] id, target in self?.moveSubtitle(id, toStartFrame: target) },
            onCancelSubtitleSegmentMove: { _ in },
            onJumpToTimelineMarker: { [weak self] in self?.scrub(to: $0.frame) },
            onScrubToFrame: { [weak self] frame, _ in self?.scrub(to: frame) },
            onCommitSubtitleMoveToFrame: { [weak self] in self?.scrub(to: $0) },
            onTogglePlaybackNormal: { [weak self] in self?.togglePlayback() },
            onTogglePlaybackEditing: { [weak self] in self?.togglePlayback() },
            onToggleSelectedSubtitleLoopPlayback: { [weak self] in self?.toggleLoop() },
            onEditSpeakerAvatar: { _, _, _, _ in },
            onSelectPreviousVoiceScriptSegment: {},
            onSelectNextVoiceScriptSegment: {},
            onRestartVoiceScriptRecording: {},
            onToggleVoiceScriptRecording: {},
            onFocusViewportCenterFrame: { [weak self] frame, _ in self?.scrub(to: frame) },
            onTrackpadTouchShouldDismissEditing: { false },
            onTrackpadSingleTap: {},
            onTrackpadDoubleTap: { [weak self] _ in self?.alignNearestBoundary() },
            onTrackpadTwoFingerSliceTriggered: { [weak self] in self?.slice() },
            onTrackpadTwoFingerTapTriggered: { [weak self] _ in self?.alignNearestBoundary() },
            onOpenMarkerMemo: {},
            onTrackpadHistoryAction: { [weak self] action in
                guard let self else { return false }
                return action == .undo ? self.undo() : self.redo()
            },
            onTrackpadTwoFingerSliceVisualOffsetChanged: { [weak self] in self?.sliceVisualOffset = $0 },
            onTrackpadPlayheadScrubToFrame: { [weak self] frame, _, _ in self?.scrub(to: frame) },
            onSubtitleSplitDividerScrubToFrame: { _, _ in },
            onSubtitleSplitHandleCursorScrub: { _ in },
            onHomeRecentHighlightScrub: { _ in },
            onHomeRecentOpenHighlighted: {},
            onSelectNLEClip: { [weak self] in self?.selectClip($0) },
            onMoveNLEClip: { [weak self] id, index in
                self?.applyClip(.moveToIndex(clipID: id, sameTrackIndex: index)) ?? false
            },
            onAdjustSelectedNLEClip: { [weak self] edge, direction, delta in
                guard let self, let id = self.selectedClipID else { return false }
                return self.applyClip(.trim(clipID: id, edge: edge, direction: direction, frameDelta: delta, minimumFrameCount: 1))
            },
            onClipTrimLivePreviewEvent: { _ in },
            onRequestNLEClipMergeProposal: { _, _ in false },
            onDeleteNLEClipCutBoundary: { _ in },
            onTrackpadPlayheadMovementModeChanged: { _ in },
            onUserNavigationStarted: {},
            onTimelineInteractionAnchorFrame: { [weak self] in self?.playheadFrame ?? 0 },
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
}

/// The stage while the reader tries a gesture: the real panel and the real transport
/// take touches, with no drawn fingers on top. Touches are also watched, read-only,
/// so the page can say what the touch widget recognised.
struct HelpTryItStage: View {
    let spec: HelpGestureSpec
    @ObservedObject var sandbox: HelpTryItSandbox
    let onTouches: HelpTryItTouchHandlers

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @StateObject private var fixture = HelpRealWidgetFixture()
    @StateObject private var waveform = HelpTryItWaveform()

    private static let referenceWidth: CGFloat = 560
    private static let waveformHeight: CGFloat = 130
    private static let transportButtonSize: CGFloat = 32

    private var panelScale: CGFloat { spec.stage.width / Self.referenceWidth }

    private var panelHeight: CGFloat {
        max(spec.stage.height, HelpGestureStageLayout.widgetHeight) / panelScale
    }

    private var stageHeight: CGFloat {
        (Self.waveformHeight + panelHeight) * panelScale
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / spec.stage.width
            ZStack(alignment: .top) {
                editorParts
                    .frame(
                        width: Self.referenceWidth,
                        height: Self.waveformHeight + panelHeight,
                        alignment: .topLeading
                    )
                    .scaleEffect(panelScale * scale, anchor: .topLeading)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                    .clipShape(RoundedRectangle(cornerRadius: 14 * scale, style: .continuous))

                if !HelpRealWidgetStage.supports(spec.scene) {
                    transport
                        .scaleEffect(scale, anchor: .top)
                        .padding(.top, (Self.waveformHeight + panelHeight * 0.34) * panelScale * scale)
                }
            }
            .background(HelpTryItTouchObserver(handlers: onTouches))
        }
        .aspectRatio(spec.stage.width / stageHeight, contentMode: .fit)
        .onDisappear { sandbox.stop() }
    }

    /// The editor's own widgets, laid out at a reference width and scaled as one piece.
    private var editorParts: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                waveformPanel.frame(height: Self.waveformHeight)
                SubtitleSegmentsPanelView(
                    context: fixture.context(sandbox: sandbox),
                    callbacks: sandbox.callbacks,
                    gestureManager: fixture.gestureManager,
                    canonicalLaneViewportWidth: Self.referenceWidth
                )
                .frame(height: panelHeight)
            }
            .environment(\.horizontalSizeClass, .regular)
            .environment(\.verticalSizeClass, .regular)
            playheadOverlay
        }
    }

    private var videoState: VideoPresentationState {
        fixture.videoState(frame: sandbox.playheadFrame)
    }

    private var activeText: String {
        let time = Double(sandbox.playheadFrame) / HelpTryItSandbox.fps
        return sandbox.subtitles.first { $0.start <= time && time < $0.end }?.text ?? ""
    }

    private var waveformPanel: some View {
        WaveformPanelView(
            presentationStore: waveform.store,
            clipTrimLivePreviewStore: waveform.trimPreview,
            speechRanges: [],
            isPlayheadSnapped: false,
            videoState: videoState,
            timelineTotalFrames: HelpTryItSandbox.totalFrames,
            isPlaying: sandbox.isPlaying,
            followsPlaybackCentered: sandbox.isPlaying,
            playheadVisualState: .normal,
            onRequestFrameJump: {},
            zoomState: Binding(get: { sandbox.zoomState }, set: { sandbox.zoomState = $0 }),
            viewportState: Binding(get: { sandbox.viewportState }, set: { sandbox.viewportState = $0 }),
            onUserNavigationStarted: {},
            onPlayheadScrubActivityChanged: { _ in },
            onScrubToFrame: { frame, _ in sandbox.scrub(to: frame) },
            activeSubtitleText: activeText,
            playTimePublisher: fixture.playTime,
            canonicalLaneViewportWidth: Self.referenceWidth,
            nleTimelineClips: sandbox.clips,
            nleTimelineClipsRevision: sandbox.subtitlesRevision,
            selectedNLEClipID: sandbox.selectedClipID,
            onSelectNLEClip: { sandbox.selectClip($0) },
            onSelectNLEClipForScrub: { sandbox.selectClip($0) },
            onAdjustSelectedNLEClip: sandbox.callbacks.onAdjustSelectedNLEClip
        )
    }

    @ViewBuilder
    private var playheadOverlay: some View {
        let waveformFrame = CGRect(x: 0, y: 0, width: Self.referenceWidth, height: Self.waveformHeight)
        let segmentsFrame = CGRect(x: 0, y: Self.waveformHeight, width: Self.referenceWidth, height: panelHeight)
        let trackGeometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: segmentsFrame,
            editorInterfaceSettings: editorInterfaceSettings
        )
        if let bridge = TimelinePlayheadBridgeLayout.resolve(
            waveformFrame: waveformFrame,
            subtitleSegmentsFrame: segmentsFrame,
            trackGeometry: trackGeometry,
            waveformVerticalScale: 1
        ) {
            let viewport = TimelineViewportLayout.make(
                viewportWidth: Self.referenceWidth,
                currentFrame: sandbox.playheadFrame,
                totalFrames: HelpTryItSandbox.totalFrames,
                zoomState: sandbox.zoomState
            )
            TimelinePlayheadOverlayView(
                playheadBridge: TimelinePlayheadBridge(
                    xPosition: viewport.playheadScreenX, topY: bridge.topY, bottomY: bridge.bottomY
                ),
                waveformWidgetFrame: waveformFrame,
                subtitleSegmentsWidgetFrame: segmentsFrame,
                videoState: videoState,
                playTimePublisher: fixture.playTime,
                timelineTotalFrames: HelpTryItSandbox.totalFrames,
                timelineSubtitles: sandbox.subtitles,
                timelineSubtitlesRevision: sandbox.subtitlesRevision,
                nleTimelineClips: sandbox.clips,
                nleTimelineClipsRevision: sandbox.subtitlesRevision,
                selectedNLEClipID: sandbox.selectedClipID,
                currentPlayheadVisualState: .normal,
                showsBridgeLine: true,
                trackpadSliceVisualOffsetY: sandbox.sliceVisualOffset,
                sliceEditTarget: sandbox.selectedClipID == nil ? .subtitle : .clip,
                playheadScrubLayout: viewport,
                activeSubtitleText: activeText,
                isPlaying: sandbox.isPlaying,
                onBeginSliceDrag: { sandbox.stop() },
                onSliceDragActivityChanged: { _ in },
                onBeginPlayheadScrub: {},
                onPlayheadScrubActivityChanged: { _ in },
                onScrubPlayheadFrame: { frame, _ in sandbox.scrub(to: frame) },
                requestSubtitleSplit: { _, frame in
                    sandbox.scrub(to: frame)
                    sandbox.slice()
                },
                requestSilencePlayheadAdd: { _, _ in },
                requestNLEClipSplit: { id, frame in
                    sandbox.selectClip(id)
                    sandbox.scrub(to: frame)
                    sandbox.slice()
                },
                requestNLEClipBoundaryDelete: { _ in },
                requestSubtitleDelete: { id in
                    sandbox.selectSubtitle(id)
                    sandbox.deleteSelectedSubtitle()
                },
                requestSilenceDelete: { _ in },
                onSliceDragOffsetChanged: { sandbox.sliceVisualOffset = $0 },
                onRequestFrameJump: {}
            )
        }
    }

    private var transport: some View {
        FooterVideoTransportControlsView(
            isVideoLoaded: true,
            isPlaying: sandbox.isPlaying,
            size: Self.transportButtonSize,
            iconFontSize: 14,
            buttonSpacing: 4,
            onJumpBackward: { sandbox.jump(forward: false) },
            onStepBackwardFrame: { sandbox.step(by: -1) },
            onTogglePlayback: { sandbox.togglePlayback() },
            onTabTiming: { sandbox.alignNearestBoundary() },
            onStepForwardFrame: { sandbox.step(by: 1) },
            onJumpForward: { sandbox.jump(forward: true) },
            onSlice: { sandbox.slice() },
            isSliceEnabled: true,
            isEditActionEnabled: false,
            onToggleEditMode: {},
            isEraseClipActionEnabled: sandbox.selectedClipID != nil,
            isEraseSubtitleActionEnabled: sandbox.selectedSubtitleID != nil,
            onEraseClipSegment: { sandbox.hideSelectedClip() },
            onEraseSubtitleSegment: { sandbox.deleteSelectedSubtitle() }
        )
    }
}

/// Sample peaks for the real waveform lane, so the stage is not an empty row.
@MainActor
private final class HelpTryItWaveform: ObservableObject {
    let trimPreview = NLEClipTrimLivePreviewStore()
    let store: WaveformPresentationStore

    init() {
        let peaks = (0..<720).map { index -> Float in
            let position = Float(index) / 12
            return 0.18 + 0.6 * abs(sin(position) * sin(position * 0.37))
        }
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: HelpRealWidgetFixture.duration,
            fps: HelpRealWidgetFixture.fps,
            sourceID: "help-try-it"
        )
        store = WaveformPresentationStore(state: WaveformPresentationState(
            peaks: peaks,
            cache: cache,
            loadState: .loaded(requestID: UUID(), peakCount: peaks.count, cacheLevelCount: cache.levels.count)
        ))
    }
}

struct HelpTryItTouchHandlers {
    let onBegan: (Int, CGPoint, TimeInterval) -> Void
    let onMoved: (Int, CGPoint, TimeInterval) -> Void
    let onEnded: (Int, CGPoint, TimeInterval) -> Void
    let onCancelled: () -> Void
}

/// Watches touches that land on the stage without taking them from the real parts.
/// It lives on the window because a sibling or background view never sees touches
/// that the parts above it own. It stops the page scroll view from taking the drag.
private final class HelpTryItTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var handlers: HelpTryItTouchHandlers?
    weak var stage: UIView?

    private var identifiers: [ObjectIdentifier: Int] = [:]
    private var nextIdentifier = 0
    private var liveCount = 0

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let stage else { return false }
        return stage.bounds.contains(touch.location(in: stage))
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        !(otherGestureRecognizer.view is UIScrollView)
    }

    private func identifier(for touch: UITouch) -> Int {
        let key = ObjectIdentifier(touch)
        if let existing = identifiers[key] { return existing }
        nextIdentifier += 1
        identifiers[key] = nextIdentifier
        return nextIdentifier
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            liveCount += 1
            handlers?.onBegan(identifier(for: touch), touch.location(in: stage), touch.timestamp)
        }
        state = state == .possible ? .began : .changed
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            handlers?.onMoved(identifier(for: touch), touch.location(in: stage), touch.timestamp)
        }
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            handlers?.onEnded(identifier(for: touch), touch.location(in: stage), touch.timestamp)
            identifiers[ObjectIdentifier(touch)] = nil
            liveCount = max(0, liveCount - 1)
        }
        state = liveCount == 0 ? .ended : .changed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches { identifiers[ObjectIdentifier(touch)] = nil }
        liveCount = 0
        handlers?.onCancelled()
        state = .cancelled
    }

    override func reset() {
        identifiers = [:]
        liveCount = 0
        super.reset()
    }
}

private struct HelpTryItTouchObserver: UIViewRepresentable {
    let handlers: HelpTryItTouchHandlers

    final class HostView: UIView {
        let recognizer = HelpTryItTouchRecognizer(target: nil, action: nil)

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            recognizer.stage = self
            window?.addGestureRecognizer(recognizer)
        }
    }

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.isUserInteractionEnabled = false
        view.recognizer.handlers = handlers
        // Automation-only: the parts on top report no single frame for a multi-touch test.
        if ProcessInfo.processInfo.environment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] == "1" {
            view.isAccessibilityElement = true
            view.accessibilityIdentifier = "stage.help.try_it"
        }
        return view
    }

    func updateUIView(_ uiView: HostView, context: Context) {
        uiView.recognizer.handlers = handlers
    }

    static func dismantleUIView(_ uiView: HostView, coordinator: ()) {
        uiView.recognizer.view?.removeGestureRecognizer(uiView.recognizer)
    }
}
