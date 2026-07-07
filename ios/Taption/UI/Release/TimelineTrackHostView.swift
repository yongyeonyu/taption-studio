import SwiftUI
import UIKit

/// Slice-1 spine: UIKit-hosted retained-layer surface for engine-backed
/// timeline rendering. In this proving slice it owns exactly ONE node — the
/// playhead line as a CALayer moved by transform from the single
/// `TimelineRenderClock` — behind `AISS_NLE_RENDER_SPINE` (default off).
/// Later slices add waveform/ruler/segment layer trees to the same host;
/// the legacy SwiftUI playhead keeps rendering unless the flag is on.
///
/// The per-vsync path is `CATransaction`-wrapped position mutation only:
/// no SwiftUI invalidation, no body re-evaluation, no heap allocation.
struct TimelineTrackHostView: UIViewRepresentable {
    let renderClock: TimelineRenderClock
    let playheadColor: UIColor
    let playheadTopY: CGFloat
    let playheadHeight: CGFloat

    func makeUIView(context: Context) -> TimelineTrackHostUIView {
        let view = TimelineTrackHostUIView()
        view.isUserInteractionEnabled = false
        view.configurePlayhead(
            color: playheadColor,
            topY: playheadTopY,
            height: playheadHeight
        )
        renderClock.setConsumer { [weak view] snapshot, frameInput in
            view?.applyFrame(snapshot: snapshot, frameInput: frameInput)
        }
        view.onDismantle = { [renderClock] in
            renderClock.setConsumer(nil)
        }
        return view
    }

    func updateUIView(_ view: TimelineTrackHostUIView, context: Context) {
        view.configurePlayhead(
            color: playheadColor,
            topY: playheadTopY,
            height: playheadHeight
        )
    }

    static func dismantleUIView(_ view: TimelineTrackHostUIView, coordinator: ()) {
        // The consumer holds the view weakly; clearing keeps the clock from
        // ticking into a dead surface.
        view.onDismantle?()
    }
}

final class TimelineTrackHostUIView: UIView {
    private let playheadLayer = CALayer()
    private var configuredTopY: CGFloat = 0
    private var configuredHeight: CGFloat = 0
    private var frameInputSampleCount: UInt64 = 0
    var onDismantle: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        playheadLayer.anchorPoint = CGPoint(x: 0.5, y: 0)
        playheadLayer.actions = [
            "position": NSNull(),
            "bounds": NSNull(),
            "hidden": NSNull()
        ]
        layer.addSublayer(playheadLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func configurePlayhead(color: UIColor, topY: CGFloat, height: CGFloat) {
        playheadLayer.backgroundColor = color.cgColor
        configuredTopY = topY
        configuredHeight = max(1, height)
        playheadLayer.bounds = CGRect(
            x: 0,
            y: 0,
            width: 1,
            height: configuredHeight
        )
    }

    /// Per-vsync consumer: pure layer mutation inside an uncommitted-action
    /// transaction. Must stay allocation-free.
    func applyFrame(snapshot: TimelineSnapshot, frameInput: TimelineFrameInput) {
        let x = frameInput.playheadScreenX(snapshot: snapshot)
        let visible = x.isFinite
            && x >= 0
            && x <= frameInput.viewportWidth
            && snapshot.totalFrames > 0
        frameInputSampleCount &+= 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playheadLayer.isHidden = !visible
        if visible {
            playheadLayer.position = CGPoint(x: x, y: configuredTopY)
        }
        CATransaction.commit()
        logEngineProfileIfNeeded(visible: visible, snapshot: snapshot, frameInput: frameInput)
    }

    private func logEngineProfileIfNeeded(
        visible: Bool,
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput
    ) {
        guard frameInputSampleCount == 1 || frameInputSampleCount.isMultiple(of: 60) else {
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
                "fixed_center_playhead_enabled": .bool(FixedCenterPlayheadScrollPolicy.isEnabled),
                "content_offset_x": .double(Double(frameInput.contentOffsetX)),
                "playhead_screen_x": .double(Double(frameInput.playheadScreenX(snapshot: snapshot))),
                "visible": .bool(visible),
                "status": .string("ok")
            ]
        )
    }
}
