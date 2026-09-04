import Combine
import SwiftUI
import TaptionCoreEngine
import UIKit

struct TimelineTrackHostView: UIViewRepresentable {
    let renderClock: TimelineRenderClock
    let playheadColor: UIColor
    let playheadTopY: CGFloat
    let playheadHeight: CGFloat
    let playheadOpacity: CGFloat
    var playheadXOffset: CGFloat = 0

    func makeUIView(context: Context) -> TimelineTrackHostUIView {
        let view = TimelineTrackHostUIView()
        view.isUserInteractionEnabled = false
        TimelineTrackHostAccessibility.configureDecorativeSurface(view)
        view.configurePlayhead(
            color: playheadColor,
            topY: playheadTopY,
            height: playheadHeight,
            opacity: playheadOpacity,
            xOffset: playheadXOffset
        )
        TimelineTrackHostInputRouting.bind(renderClock: renderClock, to: view)
        return view
    }

    func updateUIView(_ view: TimelineTrackHostUIView, context: Context) {
        view.configurePlayhead(
            color: playheadColor,
            topY: playheadTopY,
            height: playheadHeight,
            opacity: playheadOpacity,
            xOffset: playheadXOffset
        )
    }

    static func dismantleUIView(_ view: TimelineTrackHostUIView, coordinator: ()) {
        TimelineTrackHostInputRouting.unbind(view)
    }
}

final class TimelineTrackHostUIView: UIView {
    private let playheadLayer = CALayer()
    private var layout = TimelineTrackHostLayout(
        color: .clear,
        topY: 0,
        height: 1,
        opacity: 0,
        xOffset: 0
    )
    private var frameInputSampleCount: UInt64 = 0
    var onDismantle: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        playheadLayer.anchorPoint = CGPoint(x: 0.5, y: 0)
        playheadLayer.actions = [
            "position": NSNull(),
            "bounds": NSNull(),
            "hidden": NSNull(),
            "opacity": NSNull()
        ]
        layer.addSublayer(playheadLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func configurePlayhead(
        color: UIColor,
        topY: CGFloat,
        height: CGFloat,
        opacity: CGFloat = CGFloat(PlayheadVisualState.playheadLineOpacity),
        xOffset: CGFloat = 0
    ) {
        layout = TimelineTrackHostLayout(
            color: color,
            topY: topY,
            height: height,
            opacity: opacity,
            xOffset: xOffset
        )
        // The ㄴ layout handle can move the waveform/subtitle bridge without
        // advancing the media frame. Geometry therefore commits here, not on
        // the next render-clock tick: otherwise the retained GPU tail keeps
        // its previous Y origin after the panels are resized or restored.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layout.applyStaticGeometry(to: playheadLayer)
        CATransaction.commit()
    }

    /// Per-vsync consumer: pure layer mutation inside an uncommitted-action
    /// transaction. Must stay allocation-free.
    func applyFrame(snapshot: TimelineSnapshot, frameInput: TimelineFrameInput) {
        let projection = TimelineTrackHostDisplayProjection.resolve(
            snapshot: snapshot,
            frameInput: frameInput,
            xOffset: layout.xOffset
        )
        frameInputSampleCount &+= 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playheadLayer.isHidden = !projection.isVisible
        if projection.isVisible {
            playheadLayer.position = CGPoint(x: projection.x, y: layout.topY)
        }
        CATransaction.commit()
        logEngineProfileIfNeeded(
            visible: projection.isVisible,
            snapshot: snapshot,
            frameInput: frameInput
        )
    }

    private func logEngineProfileIfNeeded(
        visible: Bool,
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput
    ) {
        guard TimelineEngineProfileLogPolicy.shouldLog(
            sampleCount: frameInputSampleCount,
            isInteractionActive: BackgroundAnalysisInteractionGate.shared.isInteractionActive
        ) else {
            return
        }
        let sampleCount = frameInputSampleCount > UInt64(Int.max)
            ? Int.max
            : Int(frameInputSampleCount)
        let documentVersion = snapshot.documentVersion > UInt64(Int.max)
            ? Int.max
            : Int(snapshot.documentVersion)
        AutomationLogger.shared.log(
            "timeline_engine_profile_sample",
            fields: [
                "timeline_render_backend": .string("calayer"),
                "surface_role": .string("playhead_layer"),
                "layer_node_count": .int(1),
                "layer_pool_reuse_count": .int(1),
                "tile_cache_hit_count": .int(0),
                "tile_cache_miss_count": .int(0),
                "frame_input_sample_count": .int(sampleCount),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "playhead_frame": .int(frameInput.playheadFrame),
                "document_version": .int(documentVersion),
                "snapshot_total_frames": .int(snapshot.totalFrames),
                "snapshot_fps": .double(snapshot.fps),
                "snapshot_segment_count": .int(snapshot.segments.count),
                "snapshot_clip_count": .int(snapshot.clips.count),
                "fixed_center_playhead_enabled": .bool(
                    FixedCenterPlayheadScrollPolicy.usesFixedCenter(
                        contentWidth: frameInput.contentWidth,
                        viewportWidth: frameInput.viewportWidth
                    )
                ),
                "content_offset_x": .double(Double(frameInput.contentOffsetX)),
                "playhead_screen_x": .double(Double(frameInput.playheadScreenX(snapshot: snapshot))),
                "visible": .bool(visible),
                "status": .string("ok")
            ]
        )
    }
}
