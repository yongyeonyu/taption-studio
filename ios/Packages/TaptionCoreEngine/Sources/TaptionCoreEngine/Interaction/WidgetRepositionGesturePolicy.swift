import CoreGraphics

/// Owner (07-29): "메인플레이백 위젯을 아무버튼이나 1초동안 꾹 누르면 테두리가
/// 활성화 되고 그상태에서 위/아래 위치 변경되게 해줘. 그리고 설정메뉴에서는
/// 삭제하자" + "손가락을 쓸어 넘기는데 이동할 부분에 미리 1픽셀 점선을 (컬러색상에
/// 맞게) 표시해서 사용자가 거기로 이동하게 유도. 해당 위치 근처에 오면 스냅되게"
///
/// The two boundary-jump controls (`<<` and `>>`) are the only entry points.
/// The play button is reserved for playback/search-mode selection, while the
/// frame-step, scissors, eraser and I controls keep their existing holds.
public enum PackagedWidgetRepositionGesturePolicy {
    /// Owner: "1초동안 꾹". Deliberately far above the transport's existing
    /// 0.32s / 0.5s holds so a hesitant press can never reach it by accident.
    public static let activationHoldSeconds: Double = 1.0

    /// Owner: "해당 위치 근처에 오면 스냅되게". Travel within this distance of the
    /// destination commits on release.
    public static let snapDistance: CGFloat = 44

    /// Below this the finger has not committed to a direction yet, so no
    /// destination is proposed and a release cancels.
    public static let minimumTravel: CGFloat = 12

    public static let transportInnerVerticalPadding: CGFloat = 5
    public static let transportOuterPadding: CGFloat = 5

    public static func playbackWidgetHeight(buttonSize: CGFloat) -> CGFloat {
        guard buttonSize.isFinite, buttonSize >= 0 else { return 0 }
        return buttonSize
            + transportInnerVerticalPadding * 2
            + transportOuterPadding * 2
    }

    /// Five authored centres require a real middle gap between the top +0.5H
    /// and bottom -1H positions. Narrow layouts fall back to their shipped
    /// top/bottom lane instead of rendering duplicate guides or ambiguous snap
    /// targets. The extra `minimumTravel` keeps the middle destination pair
    /// independently reachable by the same gesture policy.
    public static func supportsFivePlaybackSlots(
        topLaneOffset: CGFloat,
        bottomLaneOffset: CGFloat,
        widgetHeight: CGFloat
    ) -> Bool {
        guard topLaneOffset.isFinite,
              bottomLaneOffset.isFinite,
              widgetHeight.isFinite,
              widgetHeight > 0 else {
            return false
        }
        let laneSpan = bottomLaneOffset - topLaneOffset
        let minimumSpan = widgetHeight * 1.5 + minimumTravel
        return laneSpan >= minimumSpan
    }

    /// Owner: "1픽셀 점선". A physical pixel, not a logical point — on a 2x/3x
    /// display `1.0` would draw a 2/3 device-pixel rule. Mirrors the existing
    /// `TimelineCanvasPixelAlignmentPolicy` hairline convention (`1 / scale`).
    public static func hairlineWidth(displayScale: CGFloat) -> CGFloat {
        let scale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        return 1 / max(1, scale)
    }

    /// Which widget currently owns the reposition mode. Exactly one at a time.
    public enum Target: String, Equatable, Sendable, CaseIterable {
        /// The main playback transport row; moves between the top and bottom
        /// touchpad lanes (vertical axis).
        case playbackWidget
        /// The trackpad control column — zoom toolbar AND special buttons, which
        /// already share one `controlColumnFrame` and already flip together.
        /// Moves between the left and right sides (horizontal axis).
        case controlColumn
    }

    public enum SnapState: Equatable, Sendable {
        /// No committed direction yet; releasing cancels.
        case idle
        /// Travelling toward the destination but not close enough; releasing
        /// cancels so a stray swipe never moves the widget.
        case tracking
        /// Within `snapDistance` of the destination; releasing commits.
        case snapped
    }

    public enum PlaybackVerticalSlot: String, Equatable, Sendable, CaseIterable {
        case top
        case topHalfStepDown
        case bottomFullStepUp
        case bottomHalfStepUp
        case bottom

        public var usesTopPlaybackLane: Bool {
            switch self {
            case .top, .topHalfStepDown:
                true
            case .bottomFullStepUp, .bottomHalfStepUp, .bottom:
                false
            }
        }
    }

    public struct CandidateResolution: Equatable, Sendable {
        public let candidateIndex: Int?
        public let snapState: SnapState

        public init(candidateIndex: Int?, snapState: SnapState) {
            self.candidateIndex = candidateIndex
            self.snapState = snapState
        }

        public static let idle = CandidateResolution(candidateIndex: nil, snapState: .idle)
    }

    /// Resolves one of five playback-widget centres from the two shipped lane
    /// anchors. The additional centres are exact half/full widget-height steps,
    /// so they scale with compact and regular transports without magic offsets.
    public static func playbackWidgetOffset(
        slot: PlaybackVerticalSlot,
        topLaneOffset: CGFloat,
        bottomLaneOffset: CGFloat,
        widgetHeight: CGFloat
    ) -> CGFloat {
        guard topLaneOffset.isFinite,
              bottomLaneOffset.isFinite,
              widgetHeight.isFinite,
              widgetHeight >= 0 else {
            return 0
        }
        switch slot {
        case .top:
            return topLaneOffset
        case .topHalfStepDown:
            return topLaneOffset + widgetHeight * 0.5
        case .bottomFullStepUp:
            return bottomLaneOffset - widgetHeight
        case .bottomHalfStepUp:
            return bottomLaneOffset - widgetHeight * 0.5
        case .bottom:
            return bottomLaneOffset
        }
    }

    /// Selects the closest valid destination in the finger's current travel
    /// direction. Releases only commit inside the same 44pt snap window used by
    /// the original two-lane interaction.
    public static func candidateResolution(
        translation: CGFloat,
        destinationOffsets: [CGFloat]
    ) -> CandidateResolution {
        guard translation.isFinite,
              abs(translation) >= minimumTravel else {
            return .idle
        }
        let direction: CGFloat = translation < 0 ? -1 : 1
        var bestIndex: Int?
        var bestRemaining = CGFloat.greatestFiniteMagnitude
        for (index, offset) in destinationOffsets.enumerated() {
            guard offset.isFinite,
                  abs(offset) >= minimumTravel,
                  (offset < 0 ? -1 : 1) == direction else {
                continue
            }
            let remaining = abs(offset - translation)
            if remaining < bestRemaining {
                bestRemaining = remaining
                bestIndex = index
            }
        }
        guard let bestIndex else { return .idle }
        return CandidateResolution(
            candidateIndex: bestIndex,
            snapState: bestRemaining <= snapDistance ? .snapped : .tracking
        )
    }

    /// The widget follows every drag sample and locks exactly onto the nearest
    /// guide inside the snap window. Travel is clamped to the outermost guide so
    /// a cancelled swipe cannot throw the transport outside its five positions.
    public static func previewOffset(
        translation: CGFloat,
        destinationOffsets: [CGFloat]
    ) -> CGFloat {
        guard translation.isFinite else { return 0 }
        let finiteOffsets = destinationOffsets.filter(\.isFinite)
        guard !finiteOffsets.isEmpty else { return 0 }
        let lower = min(0, finiteOffsets.min() ?? 0)
        let upper = max(0, finiteOffsets.max() ?? 0)
        let clamped = min(max(translation, lower), upper)
        let resolution = candidateResolution(
            translation: translation,
            destinationOffsets: destinationOffsets
        )
        if resolution.snapState == .snapped,
           let index = resolution.candidateIndex,
           destinationOffsets.indices.contains(index) {
            return destinationOffsets[index]
        }
        return clamped
    }

    /// - Parameters:
    ///   - translation: signed finger travel along the widget's axis.
    ///   - destinationDirection: `+1` when the destination lies in the positive
    ///     axis direction (down / right), `-1` otherwise.
    ///   - destinationDistance: positive distance from the current anchor to the
    ///     destination anchor.
    public static func snapState(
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
    public static func commitsOnRelease(_ state: SnapState) -> Bool {
        state == .snapped
    }
}

/// The single source of truth for which widget is in reposition mode. Kept as a
/// plain value type so "only one active at a time" is a unit-testable rule
/// rather than an emergent property of two independent view states.
public struct PackagedWidgetRepositionModeState: Equatable, Sendable {
    public private(set) var activeTarget: PackagedWidgetRepositionGesturePolicy.Target?
    public private(set) var snapState: PackagedWidgetRepositionGesturePolicy.SnapState = .idle
    public private(set) var candidateIndex: Int?

    public init() {}

    public var isActive: Bool { activeTarget != nil }

    public func isActive(_ target: PackagedWidgetRepositionGesturePolicy.Target) -> Bool {
        activeTarget == target
    }

    /// Activating one widget always deactivates the other: two highlighted
    /// widgets would leave the user with no way to tell which one a swipe moves.
    public mutating func activate(_ target: PackagedWidgetRepositionGesturePolicy.Target) {
        activeTarget = target
        snapState = .idle
        candidateIndex = nil
    }

    public mutating func updateSnapState(_ state: PackagedWidgetRepositionGesturePolicy.SnapState) {
        guard activeTarget != nil else { return }
        snapState = state
        candidateIndex = nil
    }

    public mutating func updateResolution(
        _ resolution: PackagedWidgetRepositionGesturePolicy.CandidateResolution
    ) {
        guard activeTarget != nil else { return }
        snapState = resolution.snapState
        candidateIndex = resolution.candidateIndex
    }

    public mutating func deactivate() {
        activeTarget = nil
        snapState = .idle
        candidateIndex = nil
    }
}
