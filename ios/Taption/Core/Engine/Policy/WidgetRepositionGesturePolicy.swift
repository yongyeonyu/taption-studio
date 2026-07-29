import CoreGraphics

/// Owner (07-29): "메인플레이백 위젯을 아무버튼이나 1초동안 꾹 누르면 테두리가
/// 활성화 되고 그상태에서 위/아래 위치 변경되게 해줘. 그리고 설정메뉴에서는
/// 삭제하자" + "손가락을 쓸어 넘기는데 이동할 부분에 미리 1픽셀 점선을 (컬러색상에
/// 맞게) 표시해서 사용자가 거기로 이동하게 유도. 해당 위치 근처에 오면 스냅되게"
///
/// The entry control is the PLAY BUTTON ONLY (owner narrowed "아무 버튼이나" after
/// review found five collisions). Everything else in the transport keeps the hold
/// behaviour it already shipped with — `<`/`>` 0.32s fast scan, `✂` 0.5s cut-target
/// toggle, `I` touch-down timing alignment, and the eraser `Menu`. Those buttons
/// are never handed a reposition action, so the collision is structural, not a
/// runtime guard.
nonisolated enum WidgetRepositionGesturePolicy {
    /// Owner: "1초동안 꾹". Deliberately far above the transport's existing
    /// 0.32s / 0.5s holds so a hesitant press can never reach it by accident.
    static let activationHoldSeconds: Double = 1.0

    /// Owner: "해당 위치 근처에 오면 스냅되게". Travel within this distance of the
    /// destination commits on release.
    static let snapDistance: CGFloat = 44

    /// Below this the finger has not committed to a direction yet, so no
    /// destination is proposed and a release cancels.
    static let minimumTravel: CGFloat = 12

    /// Owner: "1픽셀 점선". A physical pixel, not a logical point — on a 2x/3x
    /// display `1.0` would draw a 2/3 device-pixel rule. Mirrors the existing
    /// `TimelineCanvasPixelAlignmentPolicy` hairline convention (`1 / scale`).
    static func hairlineWidth(displayScale: CGFloat) -> CGFloat {
        let scale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        return 1 / max(1, scale)
    }

    /// Which widget currently owns the reposition mode. Exactly one at a time.
    enum Target: String, Equatable, Sendable, CaseIterable {
        /// The main playback transport row; moves between the top and bottom
        /// touchpad lanes (vertical axis).
        case playbackWidget
        /// The trackpad control column — zoom toolbar AND special buttons, which
        /// already share one `controlColumnFrame` and already flip together.
        /// Moves between the left and right sides (horizontal axis).
        case controlColumn
    }

    enum SnapState: Equatable, Sendable {
        /// No committed direction yet; releasing cancels.
        case idle
        /// Travelling toward the destination but not close enough; releasing
        /// cancels so a stray swipe never moves the widget.
        case tracking
        /// Within `snapDistance` of the destination; releasing commits.
        case snapped
    }

    /// - Parameters:
    ///   - translation: signed finger travel along the widget's axis.
    ///   - destinationDirection: `+1` when the destination lies in the positive
    ///     axis direction (down / right), `-1` otherwise.
    ///   - destinationDistance: positive distance from the current anchor to the
    ///     destination anchor.
    static func snapState(
        translation: CGFloat,
        destinationDirection: CGFloat,
        destinationDistance: CGFloat
    ) -> SnapState {
        guard translation.isFinite,
              destinationDistance.isFinite,
              destinationDistance > 0 else {
            return .idle
        }
        // Travel measured toward the destination; wrong-way travel stays idle.
        let towardDestination = translation * (destinationDirection < 0 ? -1 : 1)
        guard towardDestination >= minimumTravel else { return .idle }
        let remaining = destinationDistance - towardDestination
        return remaining <= snapDistance ? .snapped : .tracking
    }

    /// Only a snapped release moves the widget. Owner: the mode then ends
    /// immediately ("위치를 바꾸면 즉시 종료"), so there is no separate exit.
    static func commitsOnRelease(_ state: SnapState) -> Bool {
        state == .snapped
    }
}

/// The single source of truth for which widget is in reposition mode. Kept as a
/// plain value type so "only one active at a time" is a unit-testable rule
/// rather than an emergent property of two independent view states.
nonisolated struct WidgetRepositionModeState: Equatable, Sendable {
    private(set) var activeTarget: WidgetRepositionGesturePolicy.Target?
    private(set) var snapState: WidgetRepositionGesturePolicy.SnapState = .idle

    init() {}

    var isActive: Bool { activeTarget != nil }

    func isActive(_ target: WidgetRepositionGesturePolicy.Target) -> Bool {
        activeTarget == target
    }

    /// Activating one widget always deactivates the other: two highlighted
    /// widgets would leave the user with no way to tell which one a swipe moves.
    mutating func activate(_ target: WidgetRepositionGesturePolicy.Target) {
        activeTarget = target
        snapState = .idle
    }

    mutating func updateSnapState(_ state: WidgetRepositionGesturePolicy.SnapState) {
        guard activeTarget != nil else { return }
        snapState = state
    }

    mutating func deactivate() {
        activeTarget = nil
        snapState = .idle
    }
}
