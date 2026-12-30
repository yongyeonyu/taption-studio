import Combine
import TaptionCoreEngine
import FinalierDecorKit
import SwiftUI

/// EMOSEG1213 (owner 2026-12-13): one emoticon segment row directly under the
/// subtitle segments. Its bars use the zoomed timeline's frame-to-x mapping,
/// so a sticker bar starts and ends under the subtitle block with the same
/// frames, and they move with that timeline during playback, scrub, pan and
/// pinch because the row is drawn by the same `TimelineViewportCanvas` the
/// subtitle and waveform lanes use (one zoom state, one viewport state, one
/// playback clock). Items that overlap in time overlap in the row. Only the
/// bars take one-finger touches; two fingers zoom the shared timeline.
///
/// Decoration is separate from subtitles: the row only reads and edits the
/// decoration document (`DecorCoordinator`); no subtitle state is touched.
struct DecorEmoticonSegmentRowView: View {
    let environment: DecorEmoticonCanvasEnvironment
    let videoState: VideoPresentationState
    let totalFrames: Int
    let zoomState: Binding<TimelineZoomState>
    let viewportState: Binding<TimelineViewportState>
    let followsPlaybackCentered: Bool
    let isPlaying: Bool
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let canonicalLaneViewportWidth: CGFloat?
    let onUserNavigationStarted: () -> Void
    @ObservedObject private var decor: DecorCoordinator
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        environment: DecorEmoticonCanvasEnvironment,
        videoState: VideoPresentationState,
        totalFrames: Int,
        zoomState: Binding<TimelineZoomState>,
        viewportState: Binding<TimelineViewportState>,
        followsPlaybackCentered: Bool,
        isPlaying: Bool,
        playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>,
        canonicalLaneViewportWidth: CGFloat?,
        onUserNavigationStarted: @escaping () -> Void
    ) {
        self.environment = environment
        self.videoState = videoState
        self.totalFrames = totalFrames
        self.zoomState = zoomState
        self.viewportState = viewportState
        self.followsPlaybackCentered = followsPlaybackCentered
        self.isPlaying = isPlaying
        self.playTimePublisher = playTimePublisher
        self.canonicalLaneViewportWidth = canonicalLaneViewportWidth
        self.onUserNavigationStarted = onUserNavigationStarted
        _decor = ObservedObject(wrappedValue: environment.binding.decor)
    }

    /// Re-hosts the retained page whenever what the bars show changes (a
    /// drag preview each input frame, a selection, an edit), even though the
    /// project frame did not move.
    private var contentIdentity: DecorEmoticonSegmentRowContentIdentity {
        DecorEmoticonSegmentRowContentIdentity(
            document: decor.presentedDocument.items,
            selectedItemID: decor.selectedItemID,
            isEditable: environment.isEditable
        )
    }

    var body: some View {
        let identity = contentIdentity
        TimelineViewportCanvas(
            videoState: videoState,
            totalFrames: totalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            followsPlaybackCentered: followsPlaybackCentered,
            isActuallyPlaying: isPlaying,
            // As on the subtitle lane: one finger belongs to the bars (select,
            // move, trim); two fingers zoom the shared viewport.
            allowsPan: false,
            allowsPinch: true,
            showsPlayheadMarker: false,
            // The playhead bridge draws the single playhead line.
            showsPlayheadLine: false,
            onUserNavigationStarted: onUserNavigationStarted,
            diagnosticSurfaceRole: "emoticon_segment_row",
            canonicalLaneViewportWidth: canonicalLaneViewportWidth,
            // A changing contentInvalidationID becomes SwiftUI .id and tears
            // down the active drag on selection or first preview. Refresh the
            // retained host without replacing the gesture-owning view.
            contentInvalidationID: nil,
            retainedContentIdentity: AnyHashable(identity),
            playTimePublisher: playTimePublisher
        ) { layout, size in
            let frames = max(1, totalFrames)
            let geometry = layout.frameGeometry(totalFrames: frames)
            DecorEmoticonCanvasView(
                environment: environment,
                totalFrames: frames,
                framesPerSecond: videoState.normalizedFPS,
                rowWidth: layout.contentWidth,
                pointsPerFrame: DecorEmoticonSegmentRowGeometry.pointsPerFrame(
                    contentWidth: layout.contentWidth,
                    totalFrames: frames + layout.trimClock.omittedCount),
                xForFrame: { geometry.xPosition(frame: $0) },
                endX: { geometry.endX(frame: $0) },
                trimClock: layout.trimClock
            )
            .frame(width: layout.contentWidth, height: size.height)
        }
        .background(editorInterfaceSettings.palette.globalCanvasBackground.opacity(0.45))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(editorInterfaceSettings.palette.chromeInk(0.10))
                .frame(height: 0.5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(editorInterfaceSettings.palette.chromeInk(0.10))
                .frame(height: 0.5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .trailing) { DecorEmoticonAddButton(environment: environment) }
    }
}

struct DecorEmoticonSegmentRowContentIdentity: Hashable {
    let document: [DecorItem]
    let selectedItemID: String?
    let isEditable: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.selectedItemID == rhs.selectedItemID && lhs.isEditable == rhs.isEditable
            && lhs.document == rhs.document
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(selectedItemID)
        hasher.combine(isEditable)
        hasher.combine(document.count)
        for item in document {
            hasher.combine(item.id)
            hasher.combine(item.startFrame)
            hasher.combine(item.endFrameExclusive)
            hasher.combine(item.layer)
            hasher.combine(item.isHidden)
            hasher.combine(item.isLocked)
        }
    }
}

nonisolated enum DecorEmoticonSegmentRowGeometry {
    /// Width of one frame on the zoomed timeline.
    static func pointsPerFrame(contentWidth: CGFloat, totalFrames: Int) -> CGFloat {
        guard totalFrames > 0, contentWidth > 0 else { return 0 }
        return contentWidth / CGFloat(totalFrames)
    }
}
