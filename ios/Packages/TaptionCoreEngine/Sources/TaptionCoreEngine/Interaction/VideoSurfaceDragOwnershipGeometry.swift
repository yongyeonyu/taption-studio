import CoreGraphics
import Foundation

/// Geometry and claim rules for the window-level recognizer that owns
/// otherwise-unassigned one-finger drags beginning on the rendered video stage.
///
/// This is the UIKit-free half of that owner. Recognizer-class questions —
/// which touch types the pan may see, which sibling scroll views must be
/// required to fail, which event types reach the recognizer at all — need
/// UIKit types and stay in the app. Everything below is `(geometry, claim
/// state) -> decision` and is exercised without a window, a recognizer or a
/// live view.
public enum VideoSurfaceDragOwnershipGeometry {
    /// Smallest directional component, in points, that counts as a drag.
    public static let minimumDirectionalComponent: CGFloat = 1

    public static func ownsPan(
        translation: CGPoint,
        isEnabled: Bool
    ) -> Bool {
        guard isEnabled else { return false }
        return max(abs(translation.x), abs(translation.y))
            >= minimumDirectionalComponent
    }

    /// Whether a start point lies on the stage's owned area, with the trailing
    /// control column and the bottom corner handles excluded.
    public static func ownsStartPoint(
        _ point: CGPoint,
        in bounds: CGRect,
        trailingExclusionWidth: CGFloat,
        bottomCornerExclusionSize: CGFloat
    ) -> Bool {
        guard bounds.contains(point) else { return false }

        let trailingExclusion = max(0, trailingExclusionWidth)
        if trailingExclusion > 0,
           point.x >= bounds.maxX - trailingExclusion {
            return false
        }

        let cornerSize = max(0, bottomCornerExclusionSize)
        if cornerSize > 0,
           point.y >= bounds.maxY - cornerSize,
           point.x <= bounds.minX + cornerSize
            || point.x >= bounds.maxX - cornerSize {
            return false
        }

        return true
    }

    /// One live video stage, with the touch already expressed in that stage's
    /// own coordinate space so the caller keeps exact per-view conversion.
    public struct StageProbe: Equatable, Sendable {
        public let localPoint: CGPoint
        public let bounds: CGRect
        public let isEnabled: Bool
        public let trailingExclusionWidth: CGFloat
        public let bottomCornerExclusionSize: CGFloat

        public init(
            localPoint: CGPoint,
            bounds: CGRect,
            isEnabled: Bool,
            trailingExclusionWidth: CGFloat,
            bottomCornerExclusionSize: CGFloat
        ) {
            self.localPoint = localPoint
            self.bounds = bounds
            self.isEnabled = isEnabled
            self.trailingExclusionWidth = trailingExclusionWidth
            self.bottomCornerExclusionSize = bottomCornerExclusionSize
        }
    }

    /// Why a stage touch was handed back to the rest of the window. Recorded on
    /// the device so a surviving report names the refusing rule in one line.
    public enum StageRefusal: String, Equatable, Sendable {
        case noLiveStage = "no_live_stage"
        case outsideStage = "outside_stage"
        case disabledStage = "disabled_stage"
        case excludedControl = "excluded_control"
    }

    /// The stage that owns a touch, chosen across **every** live video stage.
    ///
    /// Answering from a single bound stage was the defect: two panel instances
    /// coexist across every layout-mode transition, so whenever the singleton
    /// was bound to the other instance the visible stage was ungated and the
    /// sibling scroll view resolved the drag.
    public static func claimIndex(among probes: [StageProbe]) -> Int? {
        probes.firstIndex { probe in
            probe.isEnabled
                && ownsStartPoint(
                    probe.localPoint,
                    in: probe.bounds,
                    trailingExclusionWidth: probe.trailingExclusionWidth,
                    bottomCornerExclusionSize: probe.bottomCornerExclusionSize
                )
        }
    }

    public static func refusal(among probes: [StageProbe]) -> StageRefusal {
        guard !probes.isEmpty else { return .noLiveStage }
        let containing = probes.filter { $0.bounds.contains($0.localPoint) }
        guard !containing.isEmpty else { return .outsideStage }
        guard containing.contains(where: \.isEnabled) else { return .disabledStage }
        return .excludedControl
    }

    /// Which point decides pan ownership.
    ///
    /// The claim was answered twice against two DIFFERENT points: touch-down,
    /// then the recognizer's live centroid, which a pan only reaches after its
    /// own slop is exceeded. The rule is written about where the drag BEGINS,
    /// so the recorded touch-down point decides. An indirect scroll carries no
    /// touch at all and keeps the recognizer's live location, so it cannot
    /// inherit a stale touch-down point from an earlier finger.
    public enum ClaimPointSource: String, Equatable, Sendable {
        case touchDown = "touch_down"
        case recognizerLive = "recognizer_live"
    }

    public static func claimPointSource(
        hasTouchDownPoint: Bool,
        activeTouchCount: Int
    ) -> ClaimPointSource {
        hasTouchDownPoint && activeTouchCount > 0 ? .touchDown : .recognizerLive
    }

    public static func claimPoint(
        touchDownWindowPoint: CGPoint?,
        liveWindowPoint: CGPoint,
        activeTouchCount: Int
    ) -> CGPoint {
        switch claimPointSource(
            hasTouchDownPoint: touchDownWindowPoint != nil,
            activeTouchCount: activeTouchCount
        ) {
        case .touchDown:
            return touchDownWindowPoint ?? liveWindowPoint
        case .recognizerLive:
            return liveWindowPoint
        }
    }

    /// Whether a newly arriving touch may (re)claim the pan.
    ///
    /// The claim is a rule about where a drag BEGINS, so once a pan owns a
    /// stage the claim is frozen for that gesture. Rewriting it for any new
    /// touch split the begin/end pair: a second finger landing on the other
    /// coexisting stage mid-drag redirected the end callback, and the stage
    /// that actually began never got its end.
    public static func allowsPanClaimReassignment(hasLivePanOwner: Bool) -> Bool {
        !hasLivePanOwner
    }

    /// The stage that must receive the paired end callback: the recorded pan
    /// owner when there is one, and only otherwise the current claim (a pan
    /// that ends without ever having begun).
    public static func panEndTarget<Owner>(
        livePanOwner: Owner?,
        currentClaim: Owner?
    ) -> Owner? {
        livePanOwner ?? currentClaim
    }

    /// A pan owner that leaves the window mid-drag never sees `.ended`, so its
    /// unregister must force the paired end callback instead of silently
    /// dropping it.
    public static func forcesPanEndOnUnregister<Identity: Equatable>(
        livePanOwner: Identity?,
        unregistering: Identity
    ) -> Bool {
        livePanOwner == unregistering
    }

    /// Why the stage is armed or not.
    ///
    /// A bare `disabled_stage` refusal named no cause, so an ordinary
    /// no-video-loaded interval read exactly like a stuck gate. The enablement
    /// rule itself is unchanged; only its cause is recorded.
    public enum Enablement: String, Equatable, Sendable {
        case enabled
        case noVideoLoaded = "no_video_loaded"
        case canvasControlsPresented = "canvas_controls_presented"
        case canvasAdjustModeActive = "canvas_adjust_mode_active"

        public var isEnabled: Bool { self == .enabled }
    }

    /// The single source of the stage's armed state, in the documented
    /// precedence: an unloaded video outranks any canvas overlay.
    public static func enablement(
        isVideoLoaded: Bool,
        isCanvasControlsPresented: Bool,
        isCanvasAdjustModeActive: Bool
    ) -> Enablement {
        guard isVideoLoaded else { return .noVideoLoaded }
        if isCanvasControlsPresented { return .canvasControlsPresented }
        if isCanvasAdjustModeActive { return .canvasAdjustModeActive }
        return .enabled
    }
}
