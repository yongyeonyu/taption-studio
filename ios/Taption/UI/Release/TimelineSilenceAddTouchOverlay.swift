import SwiftUI
import UIKit

/// One silence "+" target in the timeline segment lane's content space.
struct TimelineSilenceAddTarget: Equatable {
    let id: UUID
    let index: Int
    /// Centred on the gap's painted "+", never wider than the gap itself.
    let hitTarget: CGRect
}

/// Topmost owner of the segment lane's silence "+" touch.
///
/// Owner 2026-08-04 ("무음 + — 자막에디터 ok, 자막세그먼트에서는 NG"): the lane's add
/// affordance lived inside the gap tile at body z, while BOTH neighbouring
/// subtitles mount an invisible 52 pt boundary-diamond target
/// (`BoundaryHandleInteractionTuning.touchTargetSize`) at handle z directly over
/// the gap's two edges. Any silence shorter than roughly two of those targets
/// therefore had no reachable pixel left at all, which is why the identical
/// document action worked from the subtitle editor and not from the lane.
///
/// This view applies the same rule the subtitle editor's retained transcript
/// already follows: the surface that presents the glyph owns the touch, and it
/// owns NOTHING else. `hitTest` returns `nil` for every point outside a target,
/// so gap-edge selection, boundary drags, whole-segment moves and surface pan
/// keep their existing owners and their existing behavior.
final class TimelineSilenceAddTouchOverlayView: UIView {
    static let touchSlop: CGFloat = 10

    var targets: [TimelineSilenceAddTarget] = []
    var isEnabled = true
    var onAdd: ((TimelineSilenceAddTarget) -> Void)?
    /// Lane surface pan, forwarded to the SAME owner the gap tile's
    /// `segmentSurfacePanGesture` uses. Claiming the glyph's touch must not
    /// remove the pan this strip of the lane already had: past the slop this
    /// view stops being an add target and becomes the pan's input source.
    var onPanBegan: ((CGPoint) -> Void)?
    var onPanChanged: ((CGPoint) -> Void)?
    var onPanEnded: ((CGPoint) -> Void)?

    private var trackedTarget: TimelineSilenceAddTarget?
    private var trackedOrigin: CGPoint = .zero
    private var isForwardingPan = false
    private var lastPanPoint: CGPoint = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func target(at point: CGPoint) -> TimelineSilenceAddTarget? {
        targets.first { $0.hitTarget.contains(point) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isEnabled, target(at: point) != nil else { return nil }
        return self
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        isEnabled && target(at: point) != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else {
            super.touchesBegan(touches, with: event)
            return
        }
        beginTouch(at: touch.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else {
            super.touchesMoved(touches, with: event)
            return
        }
        moveTouch(to: touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else {
            cancelTouch(at: lastPanPoint)
            return
        }
        endTouch(at: touch.location(in: self))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancelTouch(at: touches.first?.location(in: self) ?? lastPanPoint)
    }

    // MARK: - Point-based touch contract
    //
    // The four entry points below carry the whole decision, so the tap/pan
    // arbitration is exercised directly instead of through synthesized
    // `UITouch` objects.

    func beginTouch(at point: CGPoint) {
        isForwardingPan = false
        trackedTarget = target(at: point)
        trackedOrigin = point
        lastPanPoint = point
    }

    func moveTouch(to point: CGPoint) {
        if isForwardingPan {
            lastPanPoint = point
            onPanChanged?(point)
            return
        }
        guard trackedTarget != nil else { return }
        guard abs(point.x - trackedOrigin.x) > Self.touchSlop
            || abs(point.y - trackedOrigin.y) > Self.touchSlop else {
            return
        }
        // Same handoff the gap tile's DragGesture(minimumDistance: 10) makes:
        // anchor at touch-down, then follow the live point every input frame.
        trackedTarget = nil
        isForwardingPan = true
        lastPanPoint = point
        onPanBegan?(trackedOrigin)
        onPanChanged?(point)
    }

    func endTouch(at point: CGPoint) {
        if isForwardingPan {
            isForwardingPan = false
            onPanEnded?(point)
            return
        }
        guard let target = trackedTarget else { return }
        trackedTarget = nil
        guard target.hitTarget.contains(point) else {
            AutomationLogger.shared.log(
                "silence_add_tap_missed",
                fields: [
                    "surface": .string("timeline_segment_lane"),
                    "consumed_by": .string("released_outside_target"),
                    "segment_id": .string(target.id.uuidString),
                    "index": .int(target.index),
                    "local_x": .double(Double(point.x)),
                    "local_y": .double(Double(point.y)),
                    "target_min_x": .double(Double(target.hitTarget.minX)),
                    "target_max_x": .double(Double(target.hitTarget.maxX))
                ]
            )
            return
        }
        // One tap, one placeholder subtitle, published before this callback
        // returns (EDITOR_INPUT_CALLBACK_VISIBILITY).
        AutomationLogger.shared.log(
            "silence_add_tap_consumed",
            fields: [
                "surface": .string("timeline_segment_lane"),
                "segment_id": .string(target.id.uuidString),
                "index": .int(target.index),
                "target_center_x": .double(Double(target.hitTarget.midX)),
                "target_center_y": .double(Double(target.hitTarget.midY)),
                "target_width": .double(Double(target.hitTarget.width))
            ]
        )
        onAdd?(target)
    }

    func cancelTouch(at point: CGPoint) {
        trackedTarget = nil
        guard isForwardingPan else { return }
        // Release the pan anchor exactly once, or the next pan inherits it.
        isForwardingPan = false
        onPanEnded?(point)
    }
}

struct TimelineSilenceAddTouchOverlay: UIViewRepresentable {
    let targets: [TimelineSilenceAddTarget]
    let isEnabled: Bool
    let onAdd: (TimelineSilenceAddTarget) -> Void
    let onPanBegan: (CGPoint) -> Void
    let onPanChanged: (CGPoint) -> Void
    let onPanEnded: (CGPoint) -> Void

    func makeUIView(context: Context) -> TimelineSilenceAddTouchOverlayView {
        let view = TimelineSilenceAddTouchOverlayView()
        apply(to: view)
        return view
    }

    func updateUIView(
        _ view: TimelineSilenceAddTouchOverlayView,
        context: Context
    ) {
        apply(to: view)
    }

    private func apply(to view: TimelineSilenceAddTouchOverlayView) {
        if view.targets != targets {
            view.targets = targets
        }
        view.isEnabled = isEnabled
        view.onAdd = onAdd
        view.onPanBegan = onPanBegan
        view.onPanChanged = onPanChanged
        view.onPanEnded = onPanEnded
    }
}
