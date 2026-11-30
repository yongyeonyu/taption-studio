import SwiftUI
import UIKit

/// One silence/gap block in the timeline segment lane's content space.
struct TimelineSilenceAddTarget: Equatable {
    let id: UUID
    let index: Int
    /// The COMPLETE gap tile, borders included. The gap owns every touch
    /// inside this rectangle, which is what stops a neighbour's boundary
    /// handle from reaching across the border (see the type doc below).
    let gapRect: CGRect
    /// Centred on the gap's painted "+", never wider than the gap itself.
    let hitTarget: CGRect
}

/// Topmost owner of the segment lane's silence/gap touch.
///
/// Owner 2026-08-04 ("무음 + — 자막에디터 ok, 자막세그먼트에서는 NG"): the lane's add
/// affordance lived inside the gap tile at body z, while BOTH neighbouring
/// subtitles mount an invisible 52 pt boundary-diamond target
/// (`BoundaryHandleInteractionTuning.touchTargetSize`) at handle z directly over
/// the gap's two edges, plus a 72 pt arrow target
/// (`SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth`) that also
/// overhangs the boundary. Any silence shorter than roughly two of those targets
/// therefore had no reachable pixel left at all.
///
/// Owner 2026-08-05 (device recording `ScreenRecording_08-05-2026 08-08-10_1`):
/// pressing the GAP'S BORDER and dragging made a selection/boundary chrome
/// follow the finger. That is the same straddle seen from the other side — the
/// press lands on the neighbour's diamond/arrow target, which selects that
/// neighbour and begins its boundary drag on top of the gap. The current owner
/// contract promotes the silence block itself to a first-class movable row.
///
/// So this view owns the whole gap rectangle and arbitrates these actions:
///
/// * tap inside the painted "+" -> `onAdd` (one placeholder subtitle);
/// * a 0.4 s hold on the body or "+" -> fixed-duration row reorder;
/// * movement before hold activation -> the lane's existing pan owner.
///
/// `hitTest` returns `nil` for every point OUTSIDE a gap, so subtitle bodies,
/// their boundary handles on their own side of the border, and the surrounding
/// canvas keep their existing owners and their existing behavior. Clipping the
/// handle targets at the gap boundary is exactly what the owner asked for.
final class TimelineSilenceAddTouchOverlayView: UIView {
    static let touchSlop =
        SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
    /// One shared definition of "this was a hold, not a tap", so the gap and
    /// the subtitle blocks agree on when a press stops being a tap.
    static var longPressActivationDuration: TimeInterval {
        SubtitleSegmentLongPressMergeGesturePolicy.activationDuration
    }

    var targets: [TimelineSilenceAddTarget] = []
    /// SILSHR1130: the selected silence row's own edge arrows sit inside its
    /// gap rect. Points in these rects are not claimed, so the arrow handle
    /// below receives the press and can resize the row.
    var arrowPassThroughRects: [CGRect] = []
    var isEnabled = true {
        didSet {
            guard oldValue, !isEnabled else { return }
            cancelCurrentInteraction(at: lastPanPoint)
        }
    }
    var onAdd: ((TimelineSilenceAddTarget) -> Void)?
    /// Lane surface pan, forwarded to the SAME owner the gap tile's
    /// `segmentSurfacePanGesture` uses. Claiming the gap's touch must not
    /// remove the pan this strip of the lane already had: past the slop this
    /// view stops arbitrating a tap and becomes the pan's input source.
    var onPanBegan: ((CGPoint) -> Void)?
    var onPanChanged: ((CGPoint) -> Void)?
    var onPanEnded: ((CGPoint) -> Void)?
    var onMoveBegan: ((TimelineSilenceAddTarget, CGPoint) -> Void)?
    var onMoveChanged: ((TimelineSilenceAddTarget, CGFloat, CGPoint) -> Void)?
    var onMoveEnded: ((TimelineSilenceAddTarget, CGFloat, CGPoint) -> Void)?
    var onMoveCancelled: ((TimelineSilenceAddTarget) -> Void)?

    private var trackedTarget: TimelineSilenceAddTarget?
    private var trackedBeganOnAddGlyph = false
    private var trackedBeganAt: TimeInterval = 0
    private var trackedOrigin: CGPoint = .zero
    private var isForwardingPan = false
    private var lastPanPoint: CGPoint = .zero
    private var activeMoveTarget: TimelineSilenceAddTarget?
    private var activeMoveOrigin: CGPoint = .zero
    /// One physical tap creates one subtitle even when two routes survive.
    /// Time-based rather than sequence-based: the raw phases can be cancelled
    /// before `touchesBegan`, so a flag reset there is not always reached.
    private var lastConsumedAt: TimeInterval = -1
    private var lastConsumedTargetID: UUID?
    private static let duplicateAddWindow: TimeInterval = 0.25
    private func didConsumeRecently(targetID: UUID) -> Bool {
        lastConsumedTargetID == targetID
            && lastConsumedAt >= 0
            && ProcessInfo.processInfo.systemUptime - lastConsumedAt
                < Self.duplicateAddWindow
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        isAccessibilityElement = false
        // A gap has one single-finger interaction. Extra fingers on the gap
        // must never open a second arbitration; two-finger zoom stays with the
        // canvas recognizer that owns it on every other part of the lane.
        isMultipleTouchEnabled = false
        let tap = UITapGestureRecognizer(
            target: self,
            action: #selector(handleTapRecognizer(_:))
        )
        tap.numberOfTapsRequired = 1
        tap.numberOfTouchesRequired = 1
        // The raw phases below still run: this recognizer only adds a second,
        // cancellation-proof route to the same single-consumption commit.
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        addGestureRecognizer(tap)

        let longPress = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleLongPressRecognizer(_:))
        )
        longPress.minimumPressDuration = Self.longPressActivationDuration
        longPress.allowableMovement = Self.touchSlop
        longPress.numberOfTouchesRequired = 1
        addGestureRecognizer(longPress)
        tap.require(toFail: longPress)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The gap that owns this point, borders included.
    func target(at point: CGPoint) -> TimelineSilenceAddTarget? {
        guard !arrowPassThroughRects.contains(where: { $0.contains(point) }) else {
            return nil
        }
        return targets.first { $0.gapRect.contains(point) }
    }

    /// The gap whose painted "+" is under this point.
    func addTarget(at point: CGPoint) -> TimelineSilenceAddTarget? {
        targets.first { $0.hitTarget.contains(point) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let claimed = isEnabled && target(at: point) != nil
        logHitTest(point, claimed: claimed)
        return claimed ? self : nil
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        isEnabled && target(at: point) != nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        logGeometryIfChanged()
    }

    // MARK: - Bounded placement diagnostics
    //
    // Owner 2026-08-05, still-open item: the lane's "+" tap creates nothing on
    // device, and a simulator sweep across the whole gap produced no touch at
    // this view at all. "Where is this hit region, in the same window space the
    // finger uses" is the one question the existing rows could not answer, so
    // the answer is recorded once per changed placement.

    private static let geometryDiagnosticCap = 24
    private var geometryDiagnosticCount = 0
    private var lastGeometrySignature = ""
    private static let refusedHitTestCap = 24
    private var refusedHitTestCount = 0

    func recordGeometryDiagnostic() {
        logGeometryIfChanged()
    }

    private func logGeometryIfChanged() {
        guard geometryDiagnosticCount < Self.geometryDiagnosticCap else { return }
        let first = targets.first
        let signature = [
            "\(Int(bounds.width))x\(Int(bounds.height))",
            "\(targets.count)",
            "\(Int(first?.gapRect.minX ?? -1))",
            "\(Int(first?.gapRect.maxX ?? -1))",
            "\(window != nil)"
        ].joined(separator: "|")
        guard signature != lastGeometrySignature else { return }
        lastGeometrySignature = signature
        geometryDiagnosticCount += 1
        let windowFrame = window.map { convert(bounds, to: $0) } ?? .zero
        let firstGapInWindow = (first?.gapRect).flatMap { rect in
            window.map { convert(rect, to: $0) }
        } ?? .zero
        let firstPlusInWindow = (first?.hitTarget).flatMap { rect in
            window.map { convert(rect, to: $0) }
        } ?? .zero
        AutomationLogger.shared.log(
            "silence_gap_overlay_geometry",
            fields: [
                "is_enabled": .bool(isEnabled),
                "is_mounted": .bool(window != nil),
                "target_count": .int(targets.count),
                "bounds_width": .double(Double(bounds.width)),
                "bounds_height": .double(Double(bounds.height)),
                "overlay_window_x": .double(Double(windowFrame.minX)),
                "overlay_window_y": .double(Double(windowFrame.minY)),
                "overlay_window_width": .double(Double(windowFrame.width)),
                "overlay_window_height": .double(Double(windowFrame.height)),
                "gap_local_min_x": .double(Double(first?.gapRect.minX ?? -1)),
                "gap_local_max_x": .double(Double(first?.gapRect.maxX ?? -1)),
                "gap_window_min_x": .double(Double(firstGapInWindow.minX)),
                "gap_window_max_x": .double(Double(firstGapInWindow.maxX)),
                "gap_window_min_y": .double(Double(firstGapInWindow.minY)),
                "gap_window_max_y": .double(Double(firstGapInWindow.maxY)),
                "plus_window_min_x": .double(Double(firstPlusInWindow.minX)),
                "plus_window_max_x": .double(Double(firstPlusInWindow.maxX))
            ]
        )
    }

    /// A hit test that reached this view and was refused. If the finger's point
    /// arrives here in a different space than `gapRect`, this row names the
    /// mismatch directly.
    private func logHitTest(_ point: CGPoint, claimed: Bool) {
        guard refusedHitTestCount < Self.refusedHitTestCap else { return }
        refusedHitTestCount += 1
        let first = targets.first
        AutomationLogger.shared.log(
            "silence_gap_overlay_hit_test",
            fields: [
                "claimed": .bool(claimed),
                "is_enabled": .bool(isEnabled),
                "local_x": .double(Double(point.x)),
                "local_y": .double(Double(point.y)),
                "target_count": .int(targets.count),
                "first_gap_min_x": .double(Double(first?.gapRect.minX ?? -1)),
                "first_gap_max_x": .double(Double(first?.gapRect.maxX ?? -1)),
                "bounds_width": .double(Double(bounds.width)),
                "bounds_height": .double(Double(bounds.height))
            ]
        )
    }

    /// Owner 2026-08-05, measured (`silence-inert-rS4`): `hitTest` claimed
    /// every press inside the painted gap (`claimed=true`, targets exactly on
    /// the painted rect) and yet no touch phase ever reached the add path — the
    /// press arrived as `began -> cancelled`, never `ended`.
    ///
    /// Raw `touchesBegan/Ended` on a view are cancellable by ANY recognizer that
    /// receives the same touch, and this lane cannot enumerate them. Backlog #43
    /// re-checked the obvious suspect and cleared it: `gap-probe-plus.jsonl`
    /// from the same session shows the window-level video-stage recognizers
    /// REFUSING this exact touch at `should_receive_touch`
    /// (`claimed:false reason:outside_stage`), so the canceller is another
    /// recognizer above this view. That is precisely why the add is owned by a
    /// recognizer on THIS view, which touch cancellation cannot silence,
    /// instead of by a negotiation with one named recognizer. Pan keeps using
    /// the raw phases, which cancellation may end.
    @objc private func handleTapRecognizer(_ recognizer: UITapGestureRecognizer) {
        let point = recognizer.location(in: self)
        logTouchPhase("tap_recognizer", at: point)
        // Use the real press duration when the raw phases also ran, so a hold
        // stays inert on this route too.
        let held = trackedBeganAt > 0
            ? ProcessInfo.processInfo.systemUptime - trackedBeganAt
            : 0
        commitAddIfPossible(at: point, heldFor: held, route: "tap_recognizer")
    }

    @objc private func handleLongPressRecognizer(
        _ recognizer: UILongPressGestureRecognizer
    ) {
        let point = recognizer.location(in: self)
        switch recognizer.state {
        case .began:
            beginLongPressMove(at: point)
        case .changed:
            updateLongPressMove(to: point)
        case .ended:
            endLongPressMove(at: point)
        case .cancelled, .failed:
            cancelLongPressMove()
        case .possible:
            break
        @unknown default:
            cancelLongPressMove()
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else {
            super.touchesBegan(touches, with: event)
            return
        }
        logTouchPhase("began", at: touch.location(in: self))
        beginTouch(at: touch.location(in: self), timestamp: touch.timestamp)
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
        logTouchPhase("ended", at: touch.location(in: self))
        endTouch(at: touch.location(in: self), timestamp: touch.timestamp)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        let point = touches.first?.location(in: self) ?? lastPanPoint
        logTouchPhase("cancelled", at: point)
        cancelTouch(at: point)
    }

    private static let touchPhaseCap = 60
    private var touchPhaseCount = 0

    private func logTouchPhase(_ phase: String, at point: CGPoint) {
        guard touchPhaseCount < Self.touchPhaseCap else { return }
        touchPhaseCount += 1
        AutomationLogger.shared.log(
            "silence_gap_overlay_touch_phase",
            fields: [
                "phase": .string(phase),
                "local_x": .double(Double(point.x)),
                "local_y": .double(Double(point.y)),
                "in_gap": .bool(target(at: point) != nil),
                "on_add_glyph": .bool(addTarget(at: point) != nil),
                "is_forwarding_pan": .bool(isForwardingPan)
            ]
        )
    }

    // MARK: - Point-based touch contract
    //
    // The four entry points below carry the whole decision, so the
    // tap/pan/hold arbitration is exercised directly instead of through
    // synthesized `UITouch` objects.

    func beginTouch(
        at point: CGPoint,
        timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        guard isEnabled else {
            cancelCurrentInteraction(at: point)
            return
        }
        isForwardingPan = false
        trackedTarget = target(at: point)
        trackedBeganOnAddGlyph = trackedTarget?.hitTarget.contains(point) == true
        trackedBeganAt = timestamp
        trackedOrigin = point
        lastPanPoint = point
    }

    func moveTouch(to point: CGPoint) {
        guard isEnabled else {
            cancelCurrentInteraction(at: point)
            return
        }
        guard activeMoveTarget == nil else { return }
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
        // The shared segment preactivation allowance owns this handoff: anchor
        // at touch-down, then follow the live point every input frame.
        // Nothing about the GAP moves — the viewport does.
        trackedTarget = nil
        trackedBeganOnAddGlyph = false
        isForwardingPan = true
        lastPanPoint = point
        onPanBegan?(trackedOrigin)
        onPanChanged?(point)
    }

    func endTouch(
        at point: CGPoint,
        timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        guard isEnabled else {
            cancelCurrentInteraction(at: point)
            return
        }
        guard activeMoveTarget == nil else { return }
        if isForwardingPan {
            isForwardingPan = false
            onPanEnded?(point)
            return
        }
        guard let target = trackedTarget else { return }
        let beganOnAddGlyph = trackedBeganOnAddGlyph
        trackedTarget = nil
        trackedBeganOnAddGlyph = false
        guard beganOnAddGlyph, target.hitTarget.contains(point) else {
            logInertTouch(
                target,
                at: point,
                reason: beganOnAddGlyph
                    ? "released_outside_add_target"
                    : "outside_add_target"
            )
            return
        }
        commitAddIfPossible(
            at: point,
            heldFor: timestamp - trackedBeganAt,
            route: "touch_phase"
        )
    }

    /// Test seam for the recognizer route, which cannot be driven by a
    /// synthesized `UITapGestureRecognizer`.
    func commitAddForTesting(at point: CGPoint, heldFor held: TimeInterval) {
        commitAddIfPossible(at: point, heldFor: held, route: "tap_recognizer")
    }

    func beginLongPressMove(at point: CGPoint) {
        guard isEnabled,
              !isForwardingPan,
              let target = target(at: point) else { return }
        trackedTarget = nil
        trackedBeganOnAddGlyph = false
        activeMoveTarget = target
        activeMoveOrigin = point
        lastPanPoint = point
        onMoveBegan?(target, point)
    }

    func updateLongPressMove(to point: CGPoint) {
        guard isEnabled else {
            cancelCurrentInteraction(at: point)
            return
        }
        guard let target = activeMoveTarget else { return }
        lastPanPoint = point
        onMoveChanged?(target, point.x - activeMoveOrigin.x, point)
    }

    func endLongPressMove(at point: CGPoint) {
        guard isEnabled else {
            cancelCurrentInteraction(at: point)
            return
        }
        guard let target = activeMoveTarget else { return }
        activeMoveTarget = nil
        lastPanPoint = point
        onMoveEnded?(target, point.x - activeMoveOrigin.x, point)
    }

    func cancelLongPressMove() {
        guard let target = activeMoveTarget else { return }
        activeMoveTarget = nil
        onMoveCancelled?(target)
    }

    /// The one place a placeholder subtitle is created, shared by the raw touch
    /// phases and by this view's own tap recognizer. The target-aware duplicate
    /// window keeps one physical tap to one document action without dropping a
    /// rapid tap on a different silence row.
    private func commitAddIfPossible(
        at point: CGPoint,
        heldFor held: TimeInterval,
        route: String
    ) {
        guard isEnabled, !isForwardingPan else { return }
        guard let target = addTarget(at: point) else {
            if let gap = self.target(at: point) {
                logInertTouch(gap, at: point, reason: "outside_add_target")
            }
            return
        }
        guard !didConsumeRecently(targetID: target.id) else { return }
        guard held < Self.longPressActivationDuration else {
            // The long-press recognizer owns an activated hold; it must never
            // also create a subtitle through the tap route.
            logInertTouch(target, at: point, reason: "long_press")
            return
        }
        lastConsumedAt = ProcessInfo.processInfo.systemUptime
        lastConsumedTargetID = target.id
        // One tap, one placeholder subtitle, published before this callback
        // returns (EDITOR_INPUT_CALLBACK_VISIBILITY).
        AutomationLogger.shared.log(
            "silence_add_tap_consumed",
            fields: [
                "surface": .string("timeline_segment_lane"),
                "route": .string(route),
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
        cancelCurrentInteraction(at: point)
    }

    private func cancelCurrentInteraction(at point: CGPoint) {
        trackedTarget = nil
        trackedBeganOnAddGlyph = false
        cancelLongPressMove()
        guard isForwardingPan else { return }
        // Release the pan anchor exactly once, or the next pan inherits it.
        isForwardingPan = false
        onPanEnded?(point)
    }

    /// Every gap touch that deliberately does nothing. `silence_add_tap_missed`
    /// stays the name for a press that began on the "+" and drifted off it, so
    /// the existing field diagnosis keeps working.
    private func logInertTouch(
        _ target: TimelineSilenceAddTarget,
        at point: CGPoint,
        reason: String
    ) {
        AutomationLogger.shared.log(
            reason == "released_outside_add_target"
                ? "silence_add_tap_missed"
                : "silence_gap_touch_inert",
            fields: [
                "surface": .string("timeline_segment_lane"),
                "consumed_by": .string(reason),
                "segment_id": .string(target.id.uuidString),
                "index": .int(target.index),
                "local_x": .double(Double(point.x)),
                "local_y": .double(Double(point.y)),
                "gap_min_x": .double(Double(target.gapRect.minX)),
                "gap_max_x": .double(Double(target.gapRect.maxX)),
                "target_min_x": .double(Double(target.hitTarget.minX)),
                "target_max_x": .double(Double(target.hitTarget.maxX))
            ]
        )
    }
}

struct TimelineSilenceAddTouchOverlay: UIViewRepresentable {
    let targets: [TimelineSilenceAddTarget]
    var arrowPassThroughRects: [CGRect] = []
    let isEnabled: Bool
    let onAdd: (TimelineSilenceAddTarget) -> Void
    let onPanBegan: (CGPoint) -> Void
    let onPanChanged: (CGPoint) -> Void
    let onPanEnded: (CGPoint) -> Void
    let onMoveBegan: (TimelineSilenceAddTarget, CGPoint) -> Void
    let onMoveChanged: (TimelineSilenceAddTarget, CGFloat, CGPoint) -> Void
    let onMoveEnded: (TimelineSilenceAddTarget, CGFloat, CGPoint) -> Void
    let onMoveCancelled: (TimelineSilenceAddTarget) -> Void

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
            // Target geometry changes without any frame change (the overlay's
            // own frame is the whole content width), so placement diagnostics
            // belong on THIS edge, not on `layoutSubviews`.
            view.recordGeometryDiagnostic()
        }
        view.arrowPassThroughRects = arrowPassThroughRects
        view.isEnabled = isEnabled
        view.onAdd = onAdd
        view.onPanBegan = onPanBegan
        view.onPanChanged = onPanChanged
        view.onPanEnded = onPanEnded
        view.onMoveBegan = onMoveBegan
        view.onMoveChanged = onMoveChanged
        view.onMoveEnded = onMoveEnded
        view.onMoveCancelled = onMoveCancelled
    }
}
