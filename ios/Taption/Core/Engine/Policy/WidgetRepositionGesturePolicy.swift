import CoreGraphics
import TaptionCoreEngine

/// App seam for the packaged widget reposition rules (REFACT1128 A5). The app
/// owns these types so consumers need no engine import; every calculation
/// delegates to `TaptionCoreEngine`.
nonisolated enum WidgetRepositionGesturePolicy {
    private typealias Package = TaptionCoreEngine.PackagedWidgetRepositionGesturePolicy

    static let activationHoldSeconds: Double = Package.activationHoldSeconds
    static let snapDistance: CGFloat = Package.snapDistance
    static let minimumTravel: CGFloat = Package.minimumTravel
    static let transportInnerVerticalPadding: CGFloat = Package.transportInnerVerticalPadding
    static let transportOuterPadding: CGFloat = Package.transportOuterPadding

    /// Which widget currently owns the reposition mode. Exactly one at a time.
    enum Target: String, Equatable, Sendable, CaseIterable {
        case playbackWidget
        case controlColumn

        fileprivate init(_ packageValue: TaptionCoreEngine.PackagedWidgetRepositionGesturePolicy.Target) {
            switch packageValue {
            case .playbackWidget: self = .playbackWidget
            case .controlColumn: self = .controlColumn
            }
        }

        fileprivate var packageValue: TaptionCoreEngine.PackagedWidgetRepositionGesturePolicy.Target {
            switch self {
            case .playbackWidget: .playbackWidget
            case .controlColumn: .controlColumn
            }
        }
    }

    enum SnapState: Equatable, Sendable {
        case idle
        case tracking
        case snapped

        fileprivate init(_ packageValue: TaptionCoreEngine.PackagedWidgetRepositionGesturePolicy.SnapState) {
            switch packageValue {
            case .idle: self = .idle
            case .tracking: self = .tracking
            case .snapped: self = .snapped
            }
        }

        fileprivate var packageValue: TaptionCoreEngine.PackagedWidgetRepositionGesturePolicy.SnapState {
            switch self {
            case .idle: .idle
            case .tracking: .tracking
            case .snapped: .snapped
            }
        }
    }

    enum PlaybackVerticalSlot: String, Equatable, Sendable, CaseIterable {
        case top
        case topHalfStepDown
        case bottomFullStepUp
        case bottomHalfStepUp
        case bottom

        var usesTopPlaybackLane: Bool { packageValue.usesTopPlaybackLane }

        fileprivate var packageValue: TaptionCoreEngine.PackagedWidgetRepositionGesturePolicy.PlaybackVerticalSlot {
            switch self {
            case .top: .top
            case .topHalfStepDown: .topHalfStepDown
            case .bottomFullStepUp: .bottomFullStepUp
            case .bottomHalfStepUp: .bottomHalfStepUp
            case .bottom: .bottom
            }
        }
    }

    struct CandidateResolution: Equatable, Sendable {
        let candidateIndex: Int?
        let snapState: SnapState

        static let idle = CandidateResolution(candidateIndex: nil, snapState: .idle)

        fileprivate var packageValue: TaptionCoreEngine.PackagedWidgetRepositionGesturePolicy.CandidateResolution {
            .init(candidateIndex: candidateIndex, snapState: snapState.packageValue)
        }
    }

    static func playbackWidgetHeight(buttonSize: CGFloat) -> CGFloat {
        Package.playbackWidgetHeight(buttonSize: buttonSize)
    }

    static func supportsFivePlaybackSlots(
        topLaneOffset: CGFloat,
        bottomLaneOffset: CGFloat,
        widgetHeight: CGFloat
    ) -> Bool {
        Package.supportsFivePlaybackSlots(
            topLaneOffset: topLaneOffset,
            bottomLaneOffset: bottomLaneOffset,
            widgetHeight: widgetHeight
        )
    }

    static func hairlineWidth(displayScale: CGFloat) -> CGFloat {
        Package.hairlineWidth(displayScale: displayScale)
    }

    static func playbackWidgetOffset(
        slot: PlaybackVerticalSlot,
        topLaneOffset: CGFloat,
        bottomLaneOffset: CGFloat,
        widgetHeight: CGFloat
    ) -> CGFloat {
        Package.playbackWidgetOffset(
            slot: slot.packageValue,
            topLaneOffset: topLaneOffset,
            bottomLaneOffset: bottomLaneOffset,
            widgetHeight: widgetHeight
        )
    }

    static func candidateResolution(
        translation: CGFloat,
        destinationOffsets: [CGFloat]
    ) -> CandidateResolution {
        let resolution = Package.candidateResolution(
            translation: translation,
            destinationOffsets: destinationOffsets
        )
        return CandidateResolution(
            candidateIndex: resolution.candidateIndex,
            snapState: SnapState(resolution.snapState)
        )
    }

    static func previewOffset(
        translation: CGFloat,
        destinationOffsets: [CGFloat]
    ) -> CGFloat {
        Package.previewOffset(
            translation: translation,
            destinationOffsets: destinationOffsets
        )
    }

    static func snapState(
        translation: CGFloat,
        destinationDirection: CGFloat,
        destinationDistance: CGFloat
    ) -> SnapState {
        SnapState(Package.snapState(
            translation: translation,
            destinationDirection: destinationDirection,
            destinationDistance: destinationDistance
        ))
    }

    static func commitsOnRelease(_ state: SnapState) -> Bool {
        Package.commitsOnRelease(state.packageValue)
    }
}

/// App-facing reposition mode value; the one-active-widget rule is packaged.
nonisolated struct WidgetRepositionModeState: Equatable, Sendable {
    private var packageValue = TaptionCoreEngine.PackagedWidgetRepositionModeState()

    init() {}

    var activeTarget: WidgetRepositionGesturePolicy.Target? {
        packageValue.activeTarget.map { WidgetRepositionGesturePolicy.Target($0) }
    }

    var snapState: WidgetRepositionGesturePolicy.SnapState {
        WidgetRepositionGesturePolicy.SnapState(packageValue.snapState)
    }

    var candidateIndex: Int? { packageValue.candidateIndex }

    var isActive: Bool { packageValue.isActive }

    func isActive(_ target: WidgetRepositionGesturePolicy.Target) -> Bool {
        packageValue.isActive(target.packageValue)
    }

    mutating func activate(_ target: WidgetRepositionGesturePolicy.Target) {
        packageValue.activate(target.packageValue)
    }

    mutating func updateSnapState(_ state: WidgetRepositionGesturePolicy.SnapState) {
        packageValue.updateSnapState(state.packageValue)
    }

    mutating func updateResolution(
        _ resolution: WidgetRepositionGesturePolicy.CandidateResolution
    ) {
        packageValue.updateResolution(resolution.packageValue)
    }

    mutating func deactivate() {
        packageValue.deactivate()
    }
}
