import SwiftUI
import AVFoundation
import Combine
import MediaPlayer
import TaptionCoreEngine
import UIKit
import os

let videoPlayerPanelLogger = Logger(subsystem: "com.taption.studio", category: "VideoPlayerPanel")

private final class ActiveSceneWindowBoundsProbe: UIView {
    var onChange: ((CGSize) -> Void)?
    private var lastPublishedSize = CGSize.zero

    override func didMoveToWindow() {
        super.didMoveToWindow()
        publishWindowSizeIfNeeded()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        publishWindowSizeIfNeeded()
    }

    func publishWindowSizeIfNeeded() {
        guard let window,
              window.bounds.width > 0,
              window.bounds.height > 0 else { return }
        let size = window.bounds.size
        guard size != lastPublishedSize else { return }
        lastPublishedSize = size
        DispatchQueue.main.async { [weak self] in
            self?.onChange?(size)
        }
    }
}

private struct ActiveSceneWindowBoundsReader: UIViewRepresentable {
    let onChange: (CGSize) -> Void

    func makeUIView(context: Context) -> ActiveSceneWindowBoundsProbe {
        let view = ActiveSceneWindowBoundsProbe(frame: .zero)
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ActiveSceneWindowBoundsProbe, context: Context) {
        view.onChange = onChange
        view.publishWindowSizeIfNeeded()
    }
}

nonisolated enum VideoPlayerPanelHorizontalAlignment: Equatable, Sendable {
    case leading
    case center
    case trailing
}

nonisolated enum VideoPlayerPanelViewportPolicy {
    static let videoAspectRatio: CGFloat = 16.0 / 9.0
    // Owner: the top controls live in a slim menu-bar band; the video's top
    // edge (the owner's red line) sits flush under the 22/24pt controls
    // instead of reserving the old 44pt touch band. The phone rail still
    // hosts 34pt controls (menu/close), so compact keeps the taller band.
    static let menuRailControlHeight: CGFloat = EditorTopChromePresentation.topMenuBarHeight
    static let compactMenuRailControlHeight: CGFloat =
        EditorTopChromePresentation.compactTopMenuBarHeight

    static func topChromeControlVerticalInset(compact: Bool) -> CGFloat {
        max(
            0,
            (
                EditorTopChromePresentation.topMenuBarHeight
                    - VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(
                        compact: compact
                    )
            ) / 2
        )
    }

    /// The loaded source aspect ratio (width / height), or the 16:9 fallback for
    /// an unloaded / zero / non-finite source. ui357-B1 sizes the container to
    /// this so the widget chrome hugs the media's aspect-fit rectangle instead of
    /// pillarboxing a non-16:9 frame inside a hard-coded 16:9 stage.
    static func resolvedSourceAspectRatio(_ sourceSize: CGSize?) -> CGFloat {
        guard let sourceSize,
              sourceSize.width.isFinite,
              sourceSize.height.isFinite,
              sourceSize.width > 0,
              sourceSize.height > 0 else {
            return videoAspectRatio
        }
        return sourceSize.width / sourceSize.height
    }

    static func baselineAlignedVideoRect(
        in size: CGSize,
        compact: Bool,
        topMenuRailLift: CGFloat,
        hidesTopMenu: Bool = false,
        overlaysTopMenu: Bool = false,
        sourceSize: CGSize? = nil,
        horizontalAlignment: VideoPlayerPanelHorizontalAlignment = .leading
    ) -> CGRect {
        guard size.width.isFinite,
              size.height.isFinite,
              size.width > 0,
              size.height > 0 else {
            return .zero
        }
        // The menu rail owns the entire top band. Starting the stage after an
        // additional proportional inset produced a visible empty strip between
        // the Canvas button and the video.
        let inlineMenuBottomY = compact ? compactMenuRailControlHeight : menuRailControlHeight
        let baselineY = (hidesTopMenu || overlaysTopMenu)
            ? 0
            : min(
                max(0, inlineMenuBottomY - max(0, topMenuRailLift)),
                max(0, size.height - 1)
            )
        let height = max(1, size.height - baselineY)
        // The container is sized to the LOADED SOURCE aspect ratio and aligned
        // by the owning layout mode. Owner 2026-12-01 (PRVCTR1201): normal
        // mode centers every source aspect (16:9, 1:1, 9:16) in the panel —
        // a square DJI 3840x3840 frame was left-aligned with a dead band on
        // the right. Software-keyboard edit mode centers its player box too;
        // `.trailing` stays for callers that pin the stage to the right.
        // It still never exceeds the widget:
        // when the source-aspect width would overflow, the stage clamps to the
        // full width and the video aspect-fits (letterboxes) inside via
        // VideoCanvasDisplayLayout.guideRect rather than leaving the frame. The
        // pad-landscape default widget width tracks the same aspect, so the
        // default split hugs the frame instead of pillarboxing a 16:9 stage.
        let aspect = resolvedSourceAspectRatio(sourceSize)
        let width = min(max(1, height * aspect), size.width)
        let x: CGFloat
        switch horizontalAlignment {
        case .leading, .center:
            x = max(0, (size.width - width) / 2)
        case .trailing:
            x = max(0, size.width - width)
        }
        return CGRect(x: x, y: baselineY, width: width, height: height)
    }
}

/// Owns otherwise-unassigned one-finger drags that begin on the rendered video
/// stage.
///
/// The subtitle editor and video player are sibling SwiftUI widgets. A
/// SwiftUI-only `DragGesture` on the video stage did not enter the physical
/// window recognizer graph on device, so a vertical swipe could still be
/// resolved by the subtitle editor's backing `UIScrollView`. The recognizer
/// below is installed on the window, just like the proven volume-slider input
/// path, and is gated to the live video-stage frame before it can begin. Every
/// direction is owned: allowing an initially-horizontal/diagonal pan to fail
/// re-enabled the subtitle editor's scroll view while the same finger was still
/// down, so a later downward component scrolled the sibling editor.
///
/// The geometry and claim rules live in
/// `TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry`; only the UIKit
/// recognizer questions below — touch type, scroll-view failure requirement,
/// owned scroll types and event admission — need UIKit and stay here.
nonisolated enum VideoSurfaceDragOwnershipPolicy {
    typealias StageProbe = TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.StageProbe
    typealias StageRefusal = TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.StageRefusal
    typealias ClaimPointSource =
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.ClaimPointSource
    typealias Enablement = TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.Enablement

    /// Both window recognizers cancel the touches they RECEIVE — pan and tap
    /// alike, from this one constant.
    ///
    /// Why it is true: the recognizers live on the window, so every other
    /// surface observes the same physical finger. `false` let a stage drag keep
    /// flowing into whatever was underneath — the same leak
    /// `VolumeSliderTrackUIView` documents, where a volume drag also scrubbed
    /// the timeline and center-followed the subtitle editor. Owning the touch
    /// without cancelling it is not exclusivity.
    ///
    /// The tradeoff, and the reason this constant is not free: a touch this
    /// recognizer received reaches its own view as
    /// `touchesBegan -> touchesCancelled` and never `touchesEnded`, so any view
    /// that completes an action from raw touch phases is silenced by it.
    ///
    /// What bounds that reach — and the reason the answer is NOT to flip this to
    /// `false` — is the delegate: `shouldReceive(touch:)` refuses every touch
    /// that no live ENABLED stage claims, so cancellation can never leave the
    /// video stage rect minus its trailing volume column and bottom corner
    /// handles. Measured (`gap-probe-plus.jsonl`, stage `(689,64,652×367)`): the
    /// timeline lane's silence "+" at window `(1142,595)` was refused at
    /// `should_receive_touch` with `reason:outside_stage`, so these recognizers
    /// were not what cancelled it; the lane's own tap recognizer is the fix that
    /// survives whichever ancestor recognizer did. Widening `shouldReceive` to
    /// accept an unclaimed touch re-opens window-wide cancellation, which is why
    /// the two rules are pinned together in `VideoSurfaceDragOwnershipPolicyTests`.
    static let cancelsTouchesInView = true
    static let minimumDirectionalComponent: CGFloat =
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.minimumDirectionalComponent

    /// A finger and an indirect pointer (mouse / trackpad press-and-drag) both
    /// drive a `UIScrollView` pan, so the stage must take both before the
    /// subtitle editor can see them; a pointer drag that began on the video was
    /// otherwise refused here and scrolled the sibling editor. Playback tap
    /// ownership stays finger-only so a pointer click keeps its established
    /// behavior, and Pencil input keeps its own policy owner.
    static func ownsTouchType(
        _ touchType: UITouch.TouchType,
        isTapCandidate: Bool
    ) -> Bool {
        switch touchType {
        case .direct:
            return true
        case .indirectPointer:
            return !isTapCandidate
        default:
            return false
        }
    }

    /// Every scroll view must wait for the stage pan — including one SwiftUI
    /// rebuilds after installation. The install-time `require(toFail:)` walk is
    /// a snapshot, and the subtitle editor's backing scroll view is recreated
    /// on list, mode and layout changes, so the same rule is answered again for
    /// each recognizer pair while the touch is live. A text view scrolls its
    /// own content and is never the editor list, so it keeps its pan.
    static func stagePanMustBeRequiredToFail(
        by other: UIGestureRecognizer
    ) -> Bool {
        guard other is UIPanGestureRecognizer else { return false }
        return other.view is UIScrollView && !(other.view is UITextView)
    }

    /// Indirect scroll — a trackpad two-finger swipe or a wheel notch — is the
    /// third physical way to move a `UIScrollView`, and it is the one the touch
    /// gates cannot see: iOS delivers it as a `UIEvent` of type `.scroll` with
    /// no `UITouch` at all, so `shouldReceive(touch:)` is never consulted and
    /// the stage pan stayed out of the contest entirely. Without this mask the
    /// stage pan is not even a candidate for the event, so the subtitle
    /// editor's scroll view resolved a two-finger scroll that began over the
    /// video.
    static let ownedScrollTypesMask: UIScrollTypeMask = .all

    /// Whether the stage pan may see an event at all.
    ///
    /// Only a scroll event is filtered here. A scroll carries no location that
    /// this callback can read on iOS, so the stage takes it as a candidate and
    /// the existing `ownsStartPoint` geometry gate in `shouldBegin` decides
    /// ownership one step later; a scroll that began over the subtitle editor
    /// fails the stage pan there and the editor scrolls as before. Touch and
    /// press events must pass through untouched — this callback runs before
    /// `shouldReceive(touch:)`, so refusing one here would drop the whole
    /// physical touch.
    static func ownsEvent(
        ofType eventType: UIEvent.EventType,
        isPanCandidate: Bool,
        isEnabled: Bool
    ) -> Bool {
        guard eventType == .scroll else { return true }
        return isPanCandidate && isEnabled
    }

    static func ownsPan(
        translation: CGPoint,
        isEnabled: Bool
    ) -> Bool {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.ownsPan(
            translation: translation,
            isEnabled: isEnabled
        )
    }

    static func ownsStartPoint(
        _ point: CGPoint,
        in bounds: CGRect,
        trailingExclusionWidth: CGFloat,
        bottomCornerExclusionSize: CGFloat
    ) -> Bool {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.ownsStartPoint(
            point,
            in: bounds,
            trailingExclusionWidth: trailingExclusionWidth,
            bottomCornerExclusionSize: bottomCornerExclusionSize
        )
    }

    /// The stage that owns a touch, chosen across **every** live video stage.
    ///
    /// Owner 2026-08-04 (3rd report): the gate answered from a single bound
    /// stage view. Two `VideoPlayerPanelView` instances coexist across every
    /// layout-mode transition — the same coexistence `VolumeSliderWindowOverlay`
    /// documents — so whenever the singleton was bound to the other instance,
    /// the visible stage was ungated, the window pan refused the touch outright,
    /// and the sibling subtitle editor's `UIScrollView` resolved the drag. The
    /// device log for build 34 shows the stage frame flipping between two stages
    /// while the stage pan never once reached `began`.
    static func claimIndex(among probes: [StageProbe]) -> Int? {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.claimIndex(among: probes)
    }

    static func refusal(among probes: [StageProbe]) -> StageRefusal {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.refusal(among: probes)
    }

    /// Which point decides pan ownership.
    ///
    /// Owner 2026-08-04 (4th report, build 36): the stage claim was answered
    /// twice against two DIFFERENT points. `shouldReceive(touch:)` asked with
    /// the touch-down point and claimed the stage; `shouldBegin` then asked
    /// again with the recognizer's LIVE centroid, which a pan only reaches
    /// after its own slop is exceeded. A downward drag that starts on the
    /// video's lower band — the letterbox included — is already past the stage
    /// edge by then, so the second answer was `outside_stage`, the stage pan
    /// failed, and the sibling subtitle editor's scroll view (which waits for
    /// exactly that failure) resolved the same finger. The owner's rule is
    /// written about where the drag BEGINS, so the recorded touch-down point
    /// decides.
    ///
    /// An indirect scroll — a trackpad two-finger swipe — never passes through
    /// `shouldReceive(touch:)` and carries no `UITouch`, so it keeps using the
    /// recognizer's live location and cannot inherit a stale touch-down point
    /// from an earlier finger.
    static func claimPointSource(
        hasTouchDownPoint: Bool,
        activeTouchCount: Int
    ) -> ClaimPointSource {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.claimPointSource(
            hasTouchDownPoint: hasTouchDownPoint,
            activeTouchCount: activeTouchCount
        )
    }

    static func claimPoint(
        touchDownWindowPoint: CGPoint?,
        liveWindowPoint: CGPoint,
        activeTouchCount: Int
    ) -> CGPoint {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.claimPoint(
            touchDownWindowPoint: touchDownWindowPoint,
            liveWindowPoint: liveWindowPoint,
            activeTouchCount: activeTouchCount
        )
    }

    /// Whether a newly arriving touch may (re)claim the pan.
    ///
    /// Owner 2026-08-04 (review follow-up): `onTouchBegan` and `onTouchEnded`
    /// were an UNPAIRED pair. `shouldReceive(touch:)` rewrote the pan claim for
    /// ANY new touch — a second finger landing on the other coexisting stage
    /// mid-drag — so `.ended` called `onTouchEnded()` on whatever the claim had
    /// become, and the stage that actually received `onTouchBegan` never got its
    /// end. Its `isKeyboardPreservingTouchActive` then stuck at `true`, so
    /// `endKeyboardNavigationInteraction` never ran and the NEXT drag silently
    /// skipped keyboard preservation. The claim is a rule about where a drag
    /// BEGINS, so once a pan owns a stage the claim is frozen for that gesture.
    static func allowsPanClaimReassignment(hasLivePanOwner: Bool) -> Bool {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry
            .allowsPanClaimReassignment(hasLivePanOwner: hasLivePanOwner)
    }

    /// The stage that must receive `onTouchEnded`: the recorded pan owner when
    /// there is one, and only otherwise the current claim (a pan that ends
    /// without ever having begun).
    static func panEndTarget<Owner>(
        livePanOwner: Owner?,
        currentClaim: Owner?
    ) -> Owner? {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.panEndTarget(
            livePanOwner: livePanOwner,
            currentClaim: currentClaim
        )
    }

    /// A pan owner that leaves the window mid-drag never sees `.ended`, so its
    /// unregister must force the paired end callback instead of silently
    /// dropping it.
    static func forcesPanEndOnUnregister<Identity: Equatable>(
        livePanOwner: Identity?,
        unregistering: Identity
    ) -> Bool {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.forcesPanEndOnUnregister(
            livePanOwner: livePanOwner,
            unregistering: unregistering
        )
    }

    /// Why the stage is armed or not.
    ///
    /// Owner 2026-08-04 (4th report follow-up): a `disabled_stage` refusal and a
    /// `is_enabled:false` geometry row named no cause, so an ordinary
    /// no-video-loaded interval — a cold launch before the project is opened, or
    /// the moment after `editor_session_exited` — read exactly like a stuck
    /// gate. The device log for build 35 was misread that way. The enablement
    /// rule itself is unchanged; only its cause is now recorded.
    /// The single source of the stage's armed state. Evaluated in the owner's
    /// documented precedence: an unloaded video outranks any canvas overlay.
    static func enablement(
        isVideoLoaded: Bool,
        isCanvasControlsPresented: Bool,
        isCanvasAdjustModeActive: Bool
    ) -> Enablement {
        TaptionCoreEngine.VideoSurfaceDragOwnershipGeometry.enablement(
            isVideoLoaded: isVideoLoaded,
            isCanvasControlsPresented: isCanvasControlsPresented,
            isCanvasAdjustModeActive: isCanvasAdjustModeActive
        )
    }
}

private final class VideoSurfacePanGestureRecognizer: UIPanGestureRecognizer {
}

/// The live video-stage pan owner, published for the sibling surfaces that must
/// answer for it.
///
/// Two readers, one fact. The subtitle editor's scroll driver stamps
/// `active_video_pan` on its own motion probe from here, so a device row can say
/// "the editor moved WHILE the video owned the touch" in one line instead of
/// requiring a timestamp join across two event families. The ownership manager
/// itself reads it back when it suspends and restores sibling scrolling.
///
/// It is deliberately a value, not a notification hub: the manager writes it
/// inside the same main-actor callback that begins and ends the pan, so any
/// reader on the main actor sees the pan state the current touch actually has.
@MainActor
final class VideoStagePanOwnershipState {
    static let shared = VideoStagePanOwnershipState()

    private(set) var panOwnerStageIdentifier: String?

    var hasLivePanOwner: Bool { panOwnerStageIdentifier != nil }

    func setPanOwner(_ stageIdentifier: String?) {
        panOwnerStageIdentifier = stageIdentifier
    }
}

@MainActor
private final class VideoSurfaceDragOwnershipManager: NSObject {
    static let shared = VideoSurfaceDragOwnershipManager()

    /// Every live video stage, not just the most recently installed one.
    ///
    /// A single bound stage was the defect: the ownership gate answered for one
    /// instance while the finger was on the other, so the drag fell through to
    /// the subtitle editor's scroll view.
    private let liveStages = NSHashTable<VideoSurfaceDragOwnershipProbeView>
        .weakObjects()
    private weak var claimedPanStage: VideoSurfaceDragOwnershipProbeView?
    /// The stage that received `onTouchBegan` for the LIVE pan, recorded
    /// separately from the claim so the begin/end pair can never be split by a
    /// second finger's claim or by the owner leaving the window mid-drag.
    private weak var panOwnerStage: VideoSurfaceDragOwnershipProbeView?
    private weak var claimedTapStage: VideoSurfaceDragOwnershipProbeView?
    /// Where the live finger touched down, in window space. The stage claim is
    /// a rule about where a drag BEGINS, so this is the point `shouldBegin`
    /// answers with instead of the recognizer's post-slop centroid.
    private var panTouchDownWindowPoint: CGPoint?
    private weak var installedWindow: UIWindow?
    private var panGestureRecognizer: UIPanGestureRecognizer?
    private var tapGestureRecognizer: UITapGestureRecognizer?
    private var installSequence = 0
    /// Scroll views wait for the stage pan to fail. A touch outside the video
    /// is rejected by `shouldReceive` immediately, while a touch inside the
    /// video is owned before any sibling/ancestor scroll view can mutate its
    /// offset. This relationship is stable for the recognizer lifetime and
    /// never rewrites a SwiftUI scroll position.
    ///
    /// It decides who WINS the recognizer contest and nothing more, which is
    /// why `suspendedScrollViews` exists beside it: by the time the stage pan
    /// has won, the contest is over and a coast, a second finger or a scroll
    /// view that never entered it are all still free to move.
    private let scrollDependencies = NSHashTable<UIScrollView>.weakObjects()
    /// Scroll views whose `isScrollEnabled` this manager turned off for the live
    /// owned pan, with the value each one had before. The failure requirement
    /// above decides who WINS the recognizer contest; this is what makes the
    /// owner's rule absolute once the stage pan has already won — deceleration
    /// carried over from an earlier editor drag, a second finger, and a scroll
    /// view that never entered the contest are all stopped by it.
    private var suspendedScrollViews:
        [ObjectIdentifier: (scrollView: UIScrollView, wasScrollEnabled: Bool)] = [:]
    private var claimDiagnosticCount = 0
    private var lastClaimDiagnostic: (
        claimed: Bool,
        reason: String,
        source: String,
        at: TimeInterval
    )?

    func install(stage: VideoSurfaceDragOwnershipProbeView) {
        guard let window = stage.window else { return }

        if installedWindow !== window, !hasLiveStage(in: installedWindow) {
            removeInstalledRecognizer()
        }

        installSequence += 1
        stage.installSequence = installSequence
        liveStages.add(stage)

        let stageFrame = stage.convert(stage.bounds, to: window).integral
        if stageFrame != stage.lastReportedStageFrame
            || stage.lastReportedEnablement != stage.ownershipEnablement {
            stage.lastReportedStageFrame = stageFrame
            stage.lastReportedEnablement = stage.ownershipEnablement
            AutomationLogger.shared.log(
                "video_surface_drag_ownership_geometry_updated",
                fields: [
                    "stage_x": .double(Double(stageFrame.minX)),
                    "stage_y": .double(Double(stageFrame.minY)),
                    "stage_width": .double(Double(stageFrame.width)),
                    "stage_height": .double(Double(stageFrame.height)),
                    "is_enabled": .bool(stage.isOwnershipEnabled),
                    // Names an ordinary no-video interval apart from a genuinely
                    // stuck gate without needing a second log source.
                    "enablement": .string(stage.ownershipEnablement.rawValue),
                    "stage_id": .string(stage.stageIdentifier),
                    "live_stage_count": .int(liveStageViews(in: window).count)
                ]
            )
        }

        if let panGestureRecognizer {
            installScrollFailureDependencies(
                in: window,
                before: panGestureRecognizer
            )
            return
        }
        let recognizer = VideoSurfacePanGestureRecognizer(
            target: self,
            action: #selector(handleWindowPan(_:))
        )
        // Two, not one. A second finger on a one-touch pan fails it from
        // `.possible` — no claim row, no ownership row — and the subtitle
        // editor's scroll view resolves the two-finger swipe that was entirely
        // on the video. See `maximumOwnedTouchCount`.
        recognizer.maximumNumberOfTouches =
            VideoStagePanScrollSuspensionPolicy.maximumOwnedTouchCount
        recognizer.cancelsTouchesInView =
            VideoSurfaceDragOwnershipPolicy.cancelsTouchesInView
        // Enters the stage pan into the indirect-scroll contest as well, so a
        // trackpad two-finger scroll that starts over the video is resolved by
        // the same ownership gates as a finger drag instead of falling straight
        // through to the subtitle editor's scroll view.
        recognizer.allowedScrollTypesMask =
            VideoSurfaceDragOwnershipPolicy.ownedScrollTypesMask
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        recognizer.delegate = self
        window.addGestureRecognizer(recognizer)
        let tapRecognizer = UITapGestureRecognizer(
            target: self,
            action: #selector(handleWindowTap(_:))
        )
        tapRecognizer.numberOfTouchesRequired = 1
        tapRecognizer.numberOfTapsRequired = 1
        // One rule for both window recognizers: cancellation is paired with the
        // delegate's stage claim, so it can only ever reach a touch that landed
        // on a live enabled stage.
        tapRecognizer.cancelsTouchesInView =
            VideoSurfaceDragOwnershipPolicy.cancelsTouchesInView
        tapRecognizer.delaysTouchesBegan = false
        tapRecognizer.delaysTouchesEnded = false
        tapRecognizer.delegate = self
        // UIKit's standard pan/tap arbitration gives a moving touch to the pan
        // and a stationary touch to the tap. The two owned recognizers observe
        // the sequence together; foreign recognizers remain excluded. The tap
        // owner is re-resolved in `gestureRecognizerShouldBegin` because
        // SwiftUI may replace the stage before touch-up.
        window.addGestureRecognizer(tapRecognizer)
        installedWindow = window
        panGestureRecognizer = recognizer
        tapGestureRecognizer = tapRecognizer
        installScrollFailureDependencies(in: window, before: recognizer)

        AutomationLogger.shared.log(
            "video_surface_drag_ownership_installed",
            fields: [
                "stage_width": .double(Double(stage.bounds.width)),
                "stage_height": .double(Double(stage.bounds.height)),
                "trailing_exclusion_width": .double(Double(stage.trailingExclusionWidth)),
                "bottom_corner_exclusion_size": .double(Double(stage.bottomCornerExclusionSize))
            ]
        )
    }

    /// A stage leaving the window only removes itself. The window recognizers
    /// stay while any other stage is still live, so an outgoing instance can no
    /// longer disarm the surface the finger is actually on.
    func unregister(stage: VideoSurfaceDragOwnershipProbeView) {
        liveStages.remove(stage)
        // A pan owner that leaves the window mid-drag can never be reached by
        // `.ended`, so its paired end runs here instead of being dropped.
        if VideoSurfaceDragOwnershipPolicy.forcesPanEndOnUnregister(
            livePanOwner: panOwnerStage.map(ObjectIdentifier.init),
            unregistering: ObjectIdentifier(stage)
        ) {
            endPanOwnership(phase: "owner_unregistered")
        }
        if claimedPanStage === stage { claimedPanStage = nil }
        if claimedTapStage === stage { claimedTapStage = nil }
        guard !hasLiveStage(in: installedWindow) else { return }
        removeInstalledRecognizer()
        AutomationLogger.shared.log(
            "video_surface_drag_ownership_uninstalled",
            fields: [:]
        )
    }

    private func liveStageViews(
        in window: UIWindow?
    ) -> [VideoSurfaceDragOwnershipProbeView] {
        guard let window else { return [] }
        return liveStages.allObjects
            .filter { $0.window === window }
            // Freshest layout first: it is the one SwiftUI just laid out.
            .sorted { $0.installSequence > $1.installSequence }
    }

    private func hasLiveStage(in window: UIWindow?) -> Bool {
        !liveStageViews(in: window).isEmpty
    }

    /// Maps every live stage into the pure ownership policy, keeping exact
    /// per-view coordinate conversion for each stage.
    private func stageProbes(
        forWindowPoint windowPoint: CGPoint,
        in window: UIWindow
    ) -> (
        views: [VideoSurfaceDragOwnershipProbeView],
        probes: [VideoSurfaceDragOwnershipPolicy.StageProbe]
    ) {
        let views = liveStageViews(in: window)
        let probes = views.map { view in
            VideoSurfaceDragOwnershipPolicy.StageProbe(
                localPoint: view.convert(windowPoint, from: window),
                bounds: view.bounds,
                isEnabled: view.isOwnershipEnabled,
                trailingExclusionWidth: view.trailingExclusionWidth,
                bottomCornerExclusionSize: view.bottomCornerExclusionSize
            )
        }
        return (views, probes)
    }

    private func claimingStage(
        forWindowPoint windowPoint: CGPoint
    ) -> VideoSurfaceDragOwnershipProbeView? {
        guard let window = installedWindow,
              !VideoSurfaceControlExclusionRegistry.contains(windowPoint, in: window) else { return nil }
        let resolved = stageProbes(forWindowPoint: windowPoint, in: window)
        guard let index = VideoSurfaceDragOwnershipPolicy.claimIndex(
            among: resolved.probes
        ) else {
            return nil
        }
        return resolved.views[index]
    }

    /// Bounded device proof for the surviving report: one line per stage claim
    /// decision, naming the deciding point, the rule that answered and — for a
    /// refusal — the nearest live stage in BOTH coordinate spaces.
    ///
    /// Owner 2026-08-04 (4th report): the build-36 log could say
    /// `claimed:false, reason:"outside_stage", live_stage_count:1` without
    /// showing the rect that the point was compared against, so a genuine
    /// geometry mismatch and a correct refusal read identically. Every line now
    /// carries the point space, the window size, the stage's window-space rect
    /// and the same point in that stage's own space, so `stage_window_*` vs
    /// `begin_*` names any future divergence by itself. Repeats of the same
    /// verdict inside 250 ms and anything past the session cap are dropped, so
    /// a drag cannot flood the log.
    private func logClaimDecision(
        windowPoint: CGPoint,
        claimed: VideoSurfaceDragOwnershipProbeView?,
        in window: UIWindow,
        touchType: UITouch.TouchType,
        pointSource: VideoSurfaceDragOwnershipPolicy.ClaimPointSource,
        source: String,
        livePoint: CGPoint? = nil,
        ownsPan: Bool? = nil
    ) {
        guard claimDiagnosticCount < Self.claimDiagnosticSessionCap else { return }
        let resolved = stageProbes(forWindowPoint: windowPoint, in: window)
        let reason = claimed == nil
            ? VideoSurfaceDragOwnershipPolicy.refusal(among: resolved.probes).rawValue
            : "claimed"
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastClaimDiagnostic,
           last.claimed == (claimed != nil),
           last.reason == reason,
           last.source == source,
           now - last.at < 0.25 {
            return
        }
        lastClaimDiagnostic = (claimed != nil, reason, source, now)
        claimDiagnosticCount += 1
        // The nearest stage is the freshest live one when nothing claimed, so a
        // refusal still prints a rect to compare the point against.
        let describedStage = claimed ?? resolved.views.first
        let describedFrame = describedStage.map { $0.convert($0.bounds, to: window).integral }
            ?? .zero
        let describedLocalPoint = describedStage.map { $0.convert(windowPoint, from: window) }
            ?? .zero
        let claimedFrame = claimed.map { $0.convert($0.bounds, to: window).integral }
            ?? .zero
        AutomationLogger.shared.log(
            "video_stage_drag_claimed",
            fields: [
                "claimed": .bool(claimed != nil),
                "reason": .string(reason),
                "source": .string(source),
                "begin_x": .double(Double(windowPoint.x)),
                "begin_y": .double(Double(windowPoint.y)),
                "begin_point_space": .string("window"),
                "begin_point_source": .string(pointSource.rawValue),
                "live_point_x": .double(Double(livePoint?.x ?? windowPoint.x)),
                "live_point_y": .double(Double(livePoint?.y ?? windowPoint.y)),
                "window_width": .double(Double(window.bounds.width)),
                "window_height": .double(Double(window.bounds.height)),
                "live_stage_count": .int(resolved.views.count),
                "stage_rect_space": .string("window"),
                "stage_id": .string(describedStage?.stageIdentifier ?? ""),
                "stage_window_x": .double(Double(describedFrame.minX)),
                "stage_window_y": .double(Double(describedFrame.minY)),
                "stage_window_width": .double(Double(describedFrame.width)),
                "stage_window_height": .double(Double(describedFrame.height)),
                "stage_local_point_x": .double(Double(describedLocalPoint.x)),
                "stage_local_point_y": .double(Double(describedLocalPoint.y)),
                "stage_bounds_width": .double(Double(describedStage?.bounds.width ?? 0)),
                "stage_bounds_height": .double(Double(describedStage?.bounds.height ?? 0)),
                "stage_is_enabled": .bool(describedStage?.isOwnershipEnabled ?? false),
                "stage_enablement": .string(
                    describedStage?.ownershipEnablement.rawValue ?? ""
                ),
                "owns_pan": .bool(ownsPan ?? (claimed != nil)),
                "claimed_stage_id": .string(claimed?.stageIdentifier ?? ""),
                "claimed_stage_x": .double(Double(claimedFrame.minX)),
                "claimed_stage_y": .double(Double(claimedFrame.minY)),
                "claimed_stage_width": .double(Double(claimedFrame.width)),
                "claimed_stage_height": .double(Double(claimedFrame.height)),
                "touch_type": .int(touchType.rawValue),
                "subtitle_scroll_forwarded": .bool(claimed == nil)
            ]
        )
    }

    private static let claimDiagnosticSessionCap = 240

    /// Runs the live pan owner's `onTouchEnded` exactly once, from wherever the
    /// gesture actually ended, and records which stage answered.
    ///
    /// `fallbackClaim` covers the one legitimate unpaired case: a pan that ends
    /// without ever having reached `.began`, where no owner was recorded.
    private func endPanOwnership(
        phase: String,
        fallbackClaim: VideoSurfaceDragOwnershipProbeView? = nil,
        extraFields: [String: AutomationLogValue] = [:]
    ) {
        let wasOwner = panOwnerStage != nil
        let target = VideoSurfaceDragOwnershipPolicy.panEndTarget(
            livePanOwner: panOwnerStage,
            currentClaim: fallbackClaim
        )
        panOwnerStage = nil
        // Paired with `began` through the same single exit: every phase that
        // ends a pan — ended, cancelled, owner unregistered, recognizer removed
        // — runs through here, so a suspended sibling can never be left
        // unscrollable by a drag that died in an unusual way.
        VideoStagePanOwnershipState.shared.setPanOwner(nil)
        let restoredCount = restoreSiblingScrolling()
        target?.onTouchEnded()
        var fields: [String: AutomationLogValue] = [
            "phase": .string(phase),
            "ended_stage_id": .string(target?.stageIdentifier ?? ""),
            "ended_recorded_owner": .bool(wasOwner),
            "restored_scroll_view_count": .int(restoredCount),
            "subtitle_scroll_forwarded": .bool(false)
        ]
        for (key, value) in extraFields {
            fields[key] = value
        }
        AutomationLogger.shared.log("video_surface_drag_ownership", fields: fields)
    }

    private func removeInstalledRecognizer() {
        // The recognizers are going away, so a still-live pan owner would never
        // receive `.ended` either.
        if panOwnerStage != nil {
            endPanOwnership(phase: "recognizer_removed")
        }
        // Safety net for the one order the paired end cannot cover: the
        // recognizers going away with a suspension still recorded. The scroll
        // views outlive this manager, so leaving one disabled would be a dead
        // subtitle editor.
        VideoStagePanOwnershipState.shared.setPanOwner(nil)
        restoreSiblingScrolling()
        if let recognizer = panGestureRecognizer {
            recognizer.view?.removeGestureRecognizer(recognizer)
        }
        if let recognizer = tapGestureRecognizer {
            recognizer.view?.removeGestureRecognizer(recognizer)
        }
        panGestureRecognizer = nil
        tapGestureRecognizer = nil
        scrollDependencies.removeAllObjects()
        installedWindow = nil
        panTouchDownWindowPoint = nil
    }

    /// Turns every sibling list scroll view off for the live owned pan and
    /// remembers what each one was, returning how many were changed.
    ///
    /// Owner rule: while a video-stage pan owns the touch the subtitle editor
    /// must not scroll AT ALL. `require(toFail:)` alone cannot deliver that —
    /// it only resolves the recognizer contest, and by `began` the contest is
    /// already over. Deceleration carried in from an earlier editor drag, a
    /// second finger landing on the editor mid-pan, and any scroll view that
    /// never entered the contest all survive it. Disabling the scroll view
    /// itself also cancels an in-flight scroll pan and halts deceleration in
    /// the same turn.
    @discardableResult
    private func suspendSiblingScrolling() -> Int {
        var suspendedCount = 0
        for scrollView in scrollDependencies.allObjects {
            let key = ObjectIdentifier(scrollView)
            guard suspendedScrollViews[key] == nil else { continue }
            suspendedScrollViews[key] = (scrollView, scrollView.isScrollEnabled)
            // A coast already in flight is an animation the enabled flag does
            // not cancel, so it is pinned to its current offset first.
            if VideoStagePanScrollSuspensionPolicy.haltsDeceleration(
                isDecelerating: scrollView.isDecelerating
            ) {
                scrollView.setContentOffset(scrollView.contentOffset, animated: false)
            }
            guard scrollView.isScrollEnabled else { continue }
            scrollView.isScrollEnabled = false
            suspendedCount += 1
        }
        return suspendedCount
    }

    /// Restores exactly the values `suspendSiblingScrolling` recorded.
    ///
    /// Never a hard-coded `true`: a scroll view its own owner had already
    /// disabled must not become scrollable because a video drag ended.
    @discardableResult
    private func restoreSiblingScrolling() -> Int {
        guard !suspendedScrollViews.isEmpty else { return 0 }
        var restoredCount = 0
        for (_, entry) in suspendedScrollViews {
            let restored = VideoStagePanScrollSuspensionPolicy.restoredScrollEnabled(
                recorded: entry.wasScrollEnabled
            )
            guard entry.scrollView.isScrollEnabled != restored else { continue }
            entry.scrollView.isScrollEnabled = restored
            restoredCount += 1
        }
        suspendedScrollViews.removeAll(keepingCapacity: true)
        return restoredCount
    }

    private func installScrollFailureDependencies(
        in window: UIWindow,
        before stagePan: UIPanGestureRecognizer
    ) {
        var registeredCount = 0
        // SwiftUI recreates the subtitle editor's backing scroll view on list,
        // mode and layout changes, and this walk runs from the stage's own
        // layout pass — including passes that happen inside a live drag. A
        // scroll view that first appears mid-pan is suspended on the spot
        // instead of arriving enabled behind the owner's finger.
        let suspendsNewDependencies = VideoStagePanScrollSuspensionPolicy
            .suspendsOnRegistration(hasLiveStagePanOwner: panOwnerStage != nil)
        func visit(_ view: UIView) {
            if let scrollView = view as? UIScrollView,
               !(scrollView is UITextView) {
                if !scrollDependencies.contains(scrollView) {
                    scrollView.panGestureRecognizer.require(toFail: stagePan)
                    scrollDependencies.add(scrollView)
                    registeredCount += 1
                    if suspendsNewDependencies,
                       suspendedScrollViews[ObjectIdentifier(scrollView)] == nil {
                        suspendedScrollViews[ObjectIdentifier(scrollView)] =
                            (scrollView, scrollView.isScrollEnabled)
                        scrollView.isScrollEnabled = false
                    }
                }
            }
            for subview in view.subviews {
                visit(subview)
            }
        }
        visit(window)
        if registeredCount > 0 {
            AutomationLogger.shared.log(
                "video_surface_drag_ownership_scroll_dependencies_installed",
                fields: [
                    "new_dependency_count": .int(registeredCount),
                    "total_dependency_count": .int(scrollDependencies.count),
                    // True only for a scroll view that appears INSIDE a live
                    // owned pan, which is suspended on arrival. Registration
                    // outside a pan still touches no scroll state.
                    "mutates_scroll_state": .bool(suspendsNewDependencies)
                ]
            )
        }
    }

    @objc private func handleWindowPan(_ recognizer: UIPanGestureRecognizer) {
        guard let window = installedWindow else { return }
        let translation = recognizer.translation(in: window)
        // An indirect scroll drives the pan with no touches attached, so this
        // separates a trackpad two-finger scroll from a finger/pointer drag in
        // the device log without changing either path's behavior.
        let inputKind = recognizer.numberOfTouches == 0
            ? "indirect_scroll"
            : "touch_drag"
        switch recognizer.state {
        case .began:
            // The stage that receives `onTouchBegan` becomes the pan OWNER for
            // the whole gesture. Every later claim decision leaves it alone, so
            // its `onTouchEnded` is guaranteed to reach the same stage.
            let owner = claimedPanStage
            panOwnerStage = owner
            // Published BEFORE the owner callback so any main-actor reader that
            // runs inside it — the subtitle editor's scroll probe included —
            // already sees the pan as owned.
            VideoStagePanOwnershipState.shared.setPanOwner(owner?.stageIdentifier)
            // A scroll view SwiftUI rebuilt since the last stage layout pass is
            // registered here, so the suspension below cannot miss a subtitle
            // list that was recreated between that pass and this finger.
            if let panGestureRecognizer {
                installScrollFailureDependencies(
                    in: window,
                    before: panGestureRecognizer
                )
            }
            let suspendedCount = suspendSiblingScrolling()
            owner?.onTouchBegan()
            AutomationLogger.shared.log(
                "video_surface_drag_ownership",
                fields: [
                    "phase": .string("began"),
                    "translation_x": .double(Double(translation.x)),
                    "translation_y": .double(Double(translation.y)),
                    "subtitle_scroll_forwarded": .bool(false),
                    "input_kind": .string(inputKind),
                    "source": .string("window_pan"),
                    "owner_stage_id": .string(owner?.stageIdentifier ?? ""),
                    "suspended_scroll_view_count": .int(suspendedCount)
                ]
            )
        case .ended, .cancelled, .failed:
            endPanOwnership(
                phase: recognizer.state == .ended ? "ended" : "cancelled",
                fallbackClaim: claimedPanStage,
                extraFields: [
                    "translation_x": .double(Double(translation.x)),
                    "translation_y": .double(Double(translation.y)),
                    "input_kind": .string(inputKind),
                    "source": .string("window_pan")
                ]
            )
            // The finger is gone, so the next decision must resolve its own
            // begin point instead of inheriting this one.
            panTouchDownWindowPoint = nil
        default:
            break
        }
    }

    @objc private func handleWindowTap(_ recognizer: UITapGestureRecognizer) {
        defer { claimedTapStage = nil }
        guard recognizer.state == .ended,
              let stage = claimedTapStage else { return }
        // Keyboard-preserving mode and normal mode share this exact route.
        // The callbacks are idempotent; wrapping the playback mutation keeps
        // the active editor session alive without giving the subtitle scroll
        // view any part of the physical tap. The callbacks come from the stage
        // the finger is actually on, never from a stale sibling instance.
        stage.onTouchBegan()
        stage.onTap()
        stage.onTouchEnded()
        AutomationLogger.shared.log(
            "video_surface_tap_ownership",
            fields: [
                "phase": .string("ended"),
                "playback_toggle_forwarded": .bool(true),
                "subtitle_scroll_forwarded": .bool(false),
                "source": .string("window_tap")
            ]
        )
    }
}

extension VideoSurfaceDragOwnershipManager: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(
        _ gestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        if gestureRecognizer === tapGestureRecognizer,
           let recognizer = gestureRecognizer as? UITapGestureRecognizer,
           let window = installedWindow {
            // SwiftUI can replace a stage between touch-down and recognition.
            // Resolve the current live owner again at touch-up instead of
            // trusting a weak reference to the retired stage instance.
            let stage = claimingStage(
                forWindowPoint: recognizer.location(in: window)
            )
            claimedTapStage = stage
            return stage?.isOwnershipEnabled == true
        }
        guard gestureRecognizer === panGestureRecognizer,
              let recognizer = gestureRecognizer as? UIPanGestureRecognizer,
              let window = installedWindow
        else {
            return false
        }

        // Re-resolved against every live stage, at claim time, so a stage view
        // recreated by a layout-mode transition is still answered from its
        // current window-space geometry. Only the POINT is remembered: a pan
        // reaches this callback after its own slop, so its live centroid has
        // already left the stage for a drag that began near the stage edge.
        let livePoint = recognizer.location(in: window)
        let pointSource = VideoSurfaceDragOwnershipPolicy.claimPointSource(
            hasTouchDownPoint: panTouchDownWindowPoint != nil,
            activeTouchCount: recognizer.numberOfTouches
        )
        let windowPoint = VideoSurfaceDragOwnershipPolicy.claimPoint(
            touchDownWindowPoint: panTouchDownWindowPoint,
            liveWindowPoint: livePoint,
            activeTouchCount: recognizer.numberOfTouches
        )
        let stage = claimingStage(forWindowPoint: windowPoint)
        let translation = recognizer.translation(in: window)
        let direction = abs(translation.x) + abs(translation.y)
            >= VideoSurfaceDragOwnershipPolicy.minimumDirectionalComponent
            ? translation
            : recognizer.velocity(in: window)
        let ownsPan = stage.map { claimed in
            VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: direction,
                isEnabled: claimed.isOwnershipEnabled
            )
        } ?? false
        logClaimDecision(
            windowPoint: windowPoint,
            claimed: ownsPan ? stage : nil,
            in: window,
            touchType: .direct,
            pointSource: pointSource,
            source: "should_begin_pan",
            livePoint: livePoint,
            ownsPan: ownsPan
        )
        guard let stage, ownsPan else { return false }
        claimedPanStage = stage
        return true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        (gestureRecognizer === panGestureRecognizer
            || gestureRecognizer === tapGestureRecognizer)
            && (otherGestureRecognizer === panGestureRecognizer
                || otherGestureRecognizer === tapGestureRecognizer)
    }

    /// Answers the scroll-view failure requirement for the live recognizer pair
    /// instead of relying only on the install-time snapshot, so a scroll view
    /// created after installation still waits for the stage pan.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        if gestureRecognizer === tapGestureRecognizer {
            // The stage tap is attached to the window, so a foreign SwiftUI
            // recognizer can otherwise win after this tap has already passed
            // both stage-geometry gates. Outside the stage `shouldReceive`
            // rejects it immediately; inside the stage the tap owns the touch.
            // Its sibling pan remains simultaneous and wins naturally once
            // movement makes the tap fail.
            return otherGestureRecognizer !== panGestureRecognizer
        }
        guard gestureRecognizer === panGestureRecognizer else { return false }
        return VideoSurfaceDragOwnershipPolicy.stagePanMustBeRequiredToFail(
            by: otherGestureRecognizer
        )
    }

    /// Runs once per event, before the touch/press callbacks. Only an indirect
    /// scroll is decided here; every touch event passes through so the existing
    /// finger and pointer gates keep owning it.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldReceive event: UIEvent
    ) -> Bool {
        VideoSurfaceDragOwnershipPolicy.ownsEvent(
            ofType: event.type,
            isPanCandidate: gestureRecognizer === panGestureRecognizer
                && hasLiveStage(in: installedWindow),
            isEnabled: liveStageViews(in: installedWindow)
                .contains(where: \.isOwnershipEnabled)
        )
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldReceive touch: UITouch
    ) -> Bool {
        PencilInputPolicy.noteTouches([touch])
        let isTapCandidate = gestureRecognizer === tapGestureRecognizer
        if isTapCandidate {
            // A refused or cancelled touch may not leave a sibling stage armed
            // for the next physical tap.
            claimedTapStage = nil
        }
        // The decor view only accepts hits on a visible item. Do not let
        // window-level playback and scrubbing win the same touch.
        guard !(touch.view is DecorCanvasUIView),
              VideoSurfaceDragOwnershipPolicy.ownsTouchType(
                  touch.type,
                  isTapCandidate: isTapCandidate
              ),
              gestureRecognizer === panGestureRecognizer || isTapCandidate,
              let window = installedWindow
        else {
            return false
        }
        let windowPoint = touch.location(in: window)
        let stage = claimingStage(forWindowPoint: windowPoint)
        // A SwiftUI Menu presents its rows in a collection above the player.
        // The window recognizers still see those touches at video coordinates.
        // Leave the entire row (including its label and padding) to the menu.
        if let stage {
            var ancestor = touch.view
            while let view = ancestor, view !== window {
                if view is UICollectionViewCell {
                    if !stage.isDescendant(of: view) { return false }
                    break
                }
                ancestor = view.superview
            }
        }
        if !isTapCandidate, touch.phase == .began {
            logClaimDecision(
                windowPoint: windowPoint,
                claimed: stage,
                in: window,
                touchType: touch.type,
                pointSource: .touchDown,
                source: "should_receive_touch"
            )
        }
        guard let stage else { return false }
        if isTapCandidate {
            claimedTapStage = stage
        } else if VideoSurfaceDragOwnershipPolicy.allowsPanClaimReassignment(
            hasLivePanOwner: panOwnerStage != nil
        ) {
            claimedPanStage = stage
            if touch.phase == .began {
                panTouchDownWindowPoint = windowPoint
            }
        }
        // A second finger arriving mid-pan is still OURS — refusing it here
        // would hand the same physical sequence back to the subtitle editor's
        // scroll view — it simply may not move the live pan's owner or its
        // recorded begin point.
        return true
    }
}

/// Overlay controls opt out of the window-level video pan/tap owner for their
/// own bounds. Weak registrations and explicit dismantling follow the view,
/// so a dismissed or relocated toolbar cannot leave an invisible touch hole.
@MainActor
enum VideoSurfaceControlExclusionRegistry {
    private static let views = NSHashTable<UIView>.weakObjects()

    static func register(_ view: UIView) { views.add(view) }
    static func unregister(_ view: UIView) { views.remove(view) }

    /// `owner` is the view a window recognizer works for. A surface in the same presented
    /// screen as an `exemptsOwnScreen` exclusion (the Help stage inside Help) keeps its own
    /// gestures; everything beneath that screen does not.
    static func contains(_ point: CGPoint, in window: UIWindow, owner: UIView? = nil) -> Bool {
        views.allObjects.contains { view in
            if let owner, (view as? VideoSurfaceControlExclusionView)?.exemptsOwnScreen == true,
               let screen = view.owningControllerView, owner.isDescendant(of: screen) {
                return false
            }
            guard view.window === window,
                  view.bounds.contains(view.convert(point, from: window)) else { return false }
            var ancestor: UIView? = view
            while let current = ancestor {
                if current.isHidden || current.alpha <= 0.01 { return false }
                ancestor = current.superview
            }
            return true
        }
    }
}

final class VideoSurfaceControlExclusionView: UIView {
    var exemptsOwnScreen = false
}

private extension UIView {
    var owningControllerView: UIView? {
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController { return controller.view }
            responder = current.next
        }
        return nil
    }
}

struct VideoSurfaceControlExclusion: UIViewRepresentable {
    var exemptsOwnScreen = false

    func makeUIView(context: Context) -> UIView {
        let view = VideoSurfaceControlExclusionView()
        view.exemptsOwnScreen = exemptsOwnScreen
        view.isUserInteractionEnabled = false
        VideoSurfaceControlExclusionRegistry.register(view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
        VideoSurfaceControlExclusionRegistry.unregister(uiView)
    }
}

private final class VideoSurfaceDragOwnershipProbeView: UIView {
    let ownerToken = UUID()
    /// Kept as the one armed-state input the gate reads, with its cause beside
    /// it so a refusal can name why the stage was not armed.
    var ownershipEnablement: VideoSurfaceDragOwnershipPolicy.Enablement = .noVideoLoaded
    var inputEnabled = true
    var isOwnershipEnabled: Bool { inputEnabled && ownershipEnablement.isEnabled }
    var trailingExclusionWidth: CGFloat = 0
    var bottomCornerExclusionSize: CGFloat = 0
    var onTouchBegan: (() -> Void) = {}
    var onTouchEnded: (() -> Void) = {}
    var onTap: (() -> Void) = {}
    /// Manager bookkeeping: freshest layout wins the claim scan, and geometry
    /// is reported per stage instead of ping-ponging between coexisting ones.
    var installSequence = 0
    var lastReportedStageFrame = CGRect.null
    var lastReportedEnablement: VideoSurfaceDragOwnershipPolicy.Enablement?

    var stageIdentifier: String {
        String(ownerToken.uuidString.prefix(8))
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        accessibilityIdentifier = "VideoSurfaceDragOwnershipProbe"
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        accessibilityIdentifier = "VideoSurfaceDragOwnershipProbe"
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        refreshInstallation()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        refreshInstallation()
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil {
            VideoSurfaceDragOwnershipManager.shared.unregister(stage: self)
        }
        super.willMove(toWindow: newWindow)
    }

    func refreshInstallation() {
        guard window != nil else { return }
        VideoSurfaceDragOwnershipManager.shared.install(stage: self)
    }
}

private struct VideoSurfaceDragOwnershipBridge: UIViewRepresentable {
    let inputEnabled: Bool
    let enablement: VideoSurfaceDragOwnershipPolicy.Enablement
    let trailingExclusionWidth: CGFloat
    let bottomCornerExclusionSize: CGFloat
    let onTouchBegan: () -> Void
    let onTouchEnded: () -> Void
    let onTap: () -> Void

    func makeUIView(context: Context) -> VideoSurfaceDragOwnershipProbeView {
        let view = VideoSurfaceDragOwnershipProbeView()
        update(
            view,
            inputEnabled: inputEnabled,
            enablement: enablement,
            trailingExclusionWidth: trailingExclusionWidth,
            bottomCornerExclusionSize: bottomCornerExclusionSize,
            onTouchBegan: onTouchBegan,
            onTouchEnded: onTouchEnded,
            onTap: onTap
        )
        return view
    }

    func updateUIView(
        _ uiView: VideoSurfaceDragOwnershipProbeView,
        context: Context
    ) {
        update(
            uiView,
            inputEnabled: inputEnabled,
            enablement: enablement,
            trailingExclusionWidth: trailingExclusionWidth,
            bottomCornerExclusionSize: bottomCornerExclusionSize,
            onTouchBegan: onTouchBegan,
            onTouchEnded: onTouchEnded,
            onTap: onTap
        )
        uiView.refreshInstallation()
    }

    private func update(
        _ view: VideoSurfaceDragOwnershipProbeView,
        inputEnabled: Bool,
        enablement: VideoSurfaceDragOwnershipPolicy.Enablement,
        trailingExclusionWidth: CGFloat,
        bottomCornerExclusionSize: CGFloat,
        onTouchBegan: @escaping () -> Void,
        onTouchEnded: @escaping () -> Void,
        onTap: @escaping () -> Void
    ) {
        view.inputEnabled = inputEnabled
        view.ownershipEnablement = enablement
        view.trailingExclusionWidth = trailingExclusionWidth
        view.bottomCornerExclusionSize = bottomCornerExclusionSize
        view.onTouchBegan = onTouchBegan
        view.onTouchEnded = onTouchEnded
        view.onTap = onTap
    }
}

/// What the video panel's close button will hide, when it is not closing the video
/// instead.
///
/// FEAT-027 made a delete reversible, so the panel no longer asks first: an
/// accidental hide is one undo — or one tap on the strip's hidden marker — away.
/// What it still needs is the name, because the button's accessibility label has
/// to say which clip it is about.
nonisolated struct VideoPlayerClipHideTarget: Equatable, Identifiable {
    let clipID: String
    let clipName: String

    var id: String { clipID }
}

nonisolated enum VideoFullscreenHandleVisualContract {
    static let hitTargetSize: CGFloat = 44
    static let glyphSize: CGFloat = 18
}

nonisolated enum VideoCanvasAdjustmentVisualContract {
    static let outsideGuideDimmingOpacity = 0.50
    static let defaultFrameBorderLineWidth: CGFloat = 1
    static let reducedContentFrameBorderLineWidth: CGFloat = 2
    /// Every visible line is one actual movement/snap interval.
    static let visualGridSpacing = VideoCanvasCenterSnapPolicy.defaultGridSpacing
    static let adjustmentGridLineWidth: CGFloat = 1
    static let adjustmentGridOpacity = 0.30
}

struct VideoPlayerPanelView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    let player: AVPlayer?
    var subtitleTimingPreviewFillerState: TaptionTimelineFillerState? = nil
    var fullscreenOriginalPlaybackSource: BurnedSubtitleVideoExportSource? = nil
    var fullscreenSubtitleFrameIndex: FrameClockSegmentIndex? = nil
    var onPauseEditorPlaybackForFullscreen: () -> Void = {}
    var onRestoreEditorPlaybackFromFullscreen: (
        _ frame: Int,
        _ resumesPlayback: Bool
    ) -> Void = { _, _ in }
    let videoState: VideoPresentationState
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let isVideoLoaded: Bool
    let isPlaying: Bool
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let activeSubtitleText: String
    let subtitleStyleSettings: SubtitleStyleSettings
    var activeSubtitleSegment: SubtitleSegment? = nil
    var isPremiumActive: Bool = false
    var inputEnabled = true
    let shouldInterceptEditingDismiss: Bool
    let onDismissEditingTouch: () -> Void
    let preservesKeyboardOnTouch: Bool
    let onKeyboardPreservingTouchBegan: () -> Void
    let onKeyboardPreservingTouchEnded: () -> Void
    var allowsSpeakerAvatarEditing = false
    var onPauseSpeakerAvatarInteraction: () -> Void = {}
    var onEditSpeakerAvatar: (
        _ segmentID: UUID,
        _ choice: SpeakerAvatarEditChoice,
        _ scope: SpeakerAvatarEditScope,
        _ lineIndex: Int
    ) -> Void = { _, _, _, _ in }
    /// TXTDCR1205: decoration drawn over the video; nil keeps it off.
    var decorCanvas: DecorCanvasBinding? = nil
    let onTogglePlayback: () -> Void
    let onSeekZero: () -> Void
    let onRequestFrameJump: () -> Void
    var projectDisplayName: String = ""
    let onUpdateVideoCanvasDisplaySettings: (VideoCanvasDisplaySettings) -> Void
    var onPreviewVideoCanvasDisplaySettings: ((VideoCanvasDisplaySettings) -> Void)? = nil
    // Release-only canvas adjustment commits share the history transaction
    // path while discrete menu buttons keep their status-toast path.
    var onCommitCanvasAdjustment: ((VideoCanvasDisplaySettings) -> Void)? = nil
    let onApplyVideoCanvasDisplaySettingsToAllClips: (VideoCanvasDisplaySettings) -> Void
    let onPrepareNonTextPopupPresentation: (String) -> Void
    /// Explicit presentation-state ownership handoff for the canvas-settings
    /// popover: fires on every actual open/close transition (binding writes,
    /// adjust-mode toggle, video unload, source change, disappear) so the
    /// canvas-level playhead widget overlay can yield deterministically.
    /// v289 device evidence showed a PreferenceKey bridge did not deliver
    /// this state to the global overlay at runtime.
    var onCanvasControlsPresentationChanged: (Bool) -> Void = { _ in }
    let onRequestVideoInfo: () -> Void
    /// Non-nil when the close button hides this clip instead of closing the video.
    let clipHideTarget: VideoPlayerClipHideTarget?
    let allowsVideoClose: Bool
    let onCloseVideo: () -> Void
    let onDeleteNLEClip: () -> Void
    var phoneTopMenuOverlay: AnyView? = nil
    /// IPHNUX1107: the iPhone top bar (Home, title, undo, redo, save, export).
    /// When set it replaces the rail's file status and close button, and the
    /// Canvas / Adjust chips sit just below it.
    var phoneTopBar: AnyView? = nil
    var topMenuRailLift: CGFloat = 0
    /// Owner ("캔버스 메뉴 팝업이 하단 잘림"): the vertical space the Canvas card
    /// may use, measured from this widget's TOP edge over the whole editor
    /// canvas. `0` falls back to this widget's own height, which is what the
    /// clipped landscape-editing video frame needs.
    var canvasControlsAvailableHeight: CGFloat = 0
    var hidesTopMenu = false
    /// IPHN019A1 stage 4: height of the status-bar strip the preview now covers
    /// on iPhone portrait; the rail items sit below it, over the video.
    var phoneTopBleed: CGFloat = 0
    var videoHorizontalAlignment: VideoPlayerPanelHorizontalAlignment = .leading
    @State private var transientCenterOverlaySymbolName: String?
    @State private var transientCenterOverlayVisible = false
    @State private var transientCenterOverlayScale: CGFloat = 0.82
    @State private var centerOverlaySequence = 0
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.batchCaptionQueueDocumentLocked) private var isDocumentEditingBlocked
    @State private var volume: Float = 1.0
    @State private var isVolumeInteracting = false
    @State private var volumeObservationID: UUID?
    @State private var lastRequestedSystemVolume: Float?
    @State private var pendingHardwareVolume: Float?
    /// Phase 2 (batch 2026-08-04 #10): on iPhone the always-mounted volume
    /// rail becomes a corner speaker toggle; the existing slider overlay
    /// (VerticalVolumeSlider + VolumeSliderWindowOverlayManager) mounts only
    /// while this is true. SystemVolumeBridge is unchanged.
    @State private var isPhoneVolumeSliderPresented = false
    @State private var isFullscreenPlaybackPresented = false
    @State private var fullscreenOriginalPlayer: AVPlayer?
    @State private var fullscreenOriginalPresentationSize = CGSize.zero
    @State private var fullscreenStartsPlaying = false
    @State private var fullscreenRestoresEditorPlayback = false
    @State private var fullscreenPreparationTask: Task<Void, Never>?
    @State private var isKeyboardPreservingTouchActive = false
    @State private var isPhoneSourceStatusVisible = true
    @State private var sourceStatusVisibilitySequence = 0
    @State private var isCanvasControlsPresented = false
    @State private var isCanvasAdjustModeActive = false
    @State private var decorGridSettings = DecorCanvasGridPolicy.Settings()
    @State private var canvasAdjustmentFallbackPreview: VideoCanvasDisplaySettings?
    @State private var isCanvasStillFrameVisible = false
    @State private var isCanvasStillFrameCapturePending = false
    @State private var subtitleTimingPreviewMutedPlayer: AVPlayer?
    @State private var subtitleTimingPreviewOriginalMuteState: Bool?
    @State private var activeSceneWindowSize = CGSize.zero

    /// Resolve the width the same scene would use when fullscreen presents the
    /// source. This uses the active window rather than `UIScreen.main`, so
    /// Stage Manager and split windows keep their own authored-point scale.
    private func activeSceneFullscreenVideoContentWidth() -> CGFloat? {
        guard activeSceneWindowSize.width > 0, activeSceneWindowSize.height > 0 else {
            return nil
        }
        return VideoCanvasDisplayLayout.guideRect(
            sourceSize: videoState.resolution,
            containerRect: CGRect(origin: .zero, size: activeSceneWindowSize),
            settings: videoCanvasDisplaySettings
        ).width
    }

    var body: some View {
        BorderPanel(title: AppUIStrings.videoPanelTitle, showsTitle: false, drawsBorder: false) {
            GeometryReader { proxy in
                let fullscreenReferenceVideoContentWidth = activeSceneFullscreenVideoContentWidth()
                let compact = proxy.size.width < 520
                let isPhone = UIDevice.current.userInterfaceIdiom == .phone
                let usesLightPlayerRailAppearance = editorInterfaceSettings.accentTheme.prefersLightAppearance
                let volumeSliderTrailingPadding = VideoVolumeSliderLayoutMetrics.trailingInset
                let dismissExclusionWidth = volumeSliderTrailingPadding
                    + VideoVolumeSliderLayoutMetrics.interactionExclusionWidth
                let chromeStyle = editorInterfaceSettings.palette
                let safeVideoRect = Self.videoSafeContainerRect(
                    in: proxy.size,
                    compact: compact,
                    topMenuRailLift: topMenuRailLift,
                    hidesTopMenu: hidesTopMenu,
                    overlaysTopMenu: isPhone && compact && phoneTopBleed > 0,
                    sourceSize: videoState.resolution,
                    horizontalAlignment: videoHorizontalAlignment
                )
                // Owner 2026-12-01 (PRVCTR1201): the close, volume and
                // fullscreen controls stay pinned to the panel's right edge on
                // every device and source aspect, never to the video's edge.
                let sideWidgetControlCenterInset =
                    VideoVolumeSliderLayoutMetrics.panelEdgeControlCenterInset
                let localVideoContainerRect = CGRect(origin: .zero, size: safeVideoRect.size)
                let activeVideoCanvasDisplaySettings = canvasAdjustmentFallbackPreview ?? videoCanvasDisplaySettings
                let canvasGuideRect = VideoCanvasDisplayLayout.guideRect(
                    sourceSize: videoState.resolution,
                    containerRect: localVideoContainerRect,
                    settings: activeVideoCanvasDisplaySettings
                )
                let adjustedVideoContentRect = VideoCanvasDisplayLayout.adjustedSourceRect(
                    sourceSize: videoState.resolution,
                    guideRect: canvasGuideRect,
                    settings: activeVideoCanvasDisplaySettings
                )
                let committedCanvasGuideRect = VideoCanvasDisplayLayout.guideRect(
                    sourceSize: videoState.resolution,
                    containerRect: localVideoContainerRect,
                    settings: videoCanvasDisplaySettings
                )
                let committedAdjustedVideoContentRect = VideoCanvasDisplayLayout.adjustedSourceRect(
                    sourceSize: videoState.resolution,
                    guideRect: committedCanvasGuideRect,
                    settings: videoCanvasDisplaySettings
                )
                let committedVideoContentOverflowsSafeArea = VideoCanvasDisplayLayout.contentOverflowsContainer(
                    contentRect: committedAdjustedVideoContentRect,
                    containerRect: committedCanvasGuideRect
                )
                let committedCanAdjustVideoCanvas = committedVideoContentOverflowsSafeArea
                    || !videoCanvasDisplaySettings.isCustomAdjustIdentity
                // Keep one stable player host and resolve the visible video into
                // an explicit target rect in both normal and adjustment modes.
                // Switching back to a guide-sized host after adjustment made
                // AVPlayerLayer apply aspect-fit a second time, which restored
                // black margins even though the committed settings were correct.
                let videoPlayerHostRect = localVideoContainerRect
                let realPlayerCanvasSettings = isCanvasStillFrameVisible
                    ? videoCanvasDisplaySettings
                    : activeVideoCanvasDisplaySettings
                let videoPlayerRenderTargetRect = isCanvasStillFrameVisible
                    ? committedAdjustedVideoContentRect
                    : adjustedVideoContentRect
                let videoPlayerRenderSettings = Self.videoPlayerRenderSettings(
                    for: realPlayerCanvasSettings
                )
                let canAdjustVideoCanvas = !isDocumentEditingBlocked
                    && (isCanvasAdjustModeActive || committedCanAdjustVideoCanvas)
                let isSubtitleTimingPreviewFillerFrame =
                    subtitleTimingPreviewFillerState?.clips.contains { filler in
                        videoState.currentFrame >= filler.startFrame
                            && videoState.currentFrame < filler.endFrame
                    } == true
                let _ = EditorTopChromePresentation.controlsTopInset(
                    forPanelHeight: proxy.size.height
                )

                ZStack {
                    ActiveSceneWindowBoundsReader { size in
                        if activeSceneWindowSize != size {
                            activeSceneWindowSize = size
                        }
                    }
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)

                    VideoWidgetEditingDismissOverlay(
                        isActive: shouldInterceptEditingDismiss,
                        onDismiss: onDismissEditingTouch
                    )
                    .frame(width: max(0, proxy.size.width - dismissExclusionWidth), height: proxy.size.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .opacity(shouldInterceptEditingDismiss ? 1.0 : 0.0)
                    .allowsHitTesting(shouldInterceptEditingDismiss)
                    .zIndex(0)

                    // Home/normal mode shares the subtitle panel's base
                    // surface so the retired center split cannot reappear as
                    // a color seam. Keyboard edit mode retains its recessed
                    // player well.
                    Rectangle()
                        .fill(
                            hidesTopMenu
                                ? chromeStyle.panelBackgroundAlt
                                : chromeStyle.panelBackground
                        )

                    // Owner: the band above the video is the SAME unified top
                    // menu-bar color as the rest of the strip — the second
                    // (lighter) wash tone is gone.
                    if !hidesTopMenu {
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(chromeStyle.topMenuBarBackground)
                                .frame(height: max(0, safeVideoRect.minY))
                            Spacer(minLength: 0)
                        }
                        .allowsHitTesting(false)
                    }

                    ZStack {
                        // No second panelBackgroundAlt fill here: the color
                        // is a translucent white wash, so stacking it only
                        // over the video body rendered the ~45pt menu-rail
                        // band above baselineY visibly darker than the rest
                        // of the widget. The outer rectangle already backs
                        // the full widget in one uniform coat.
                        if let player {
                            LightweightVideoPlayerView(
                                player: player,
                                displaySettings: videoPlayerRenderSettings,
                                renderTargetRect: videoPlayerRenderTargetRect
                            )
                            .frame(width: videoPlayerHostRect.width, height: videoPlayerHostRect.height)
                            .position(x: videoPlayerHostRect.midX, y: videoPlayerHostRect.midY)
                            .clipped()
                        } else if isVideoLoaded {
                            Text(appUILocalization.text(AppUIStrings.videoReadyMessage))
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(chromeStyle.secondaryText)
                        } else {
                            Text(appUILocalization.text(AppUIStrings.emptyVideoMessage))
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(chromeStyle.secondaryText)
                        }

                        if isSubtitleTimingPreviewFillerFrame {
                            Color.black
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }

                        if player != nil, let decorCanvas {
                            // TXTDCR1205: decoration sits under the subtitles.
                            DecorCanvasOverlay(
                                binding: decorCanvas,
                                currentProjectFrame: videoState.currentFrame,
                                fps: videoState.normalizedFPS,
                                playTimePublisher: playTimePublisher,
                                accentColor: chromeStyle.menuSelectionAccent,
                                gridSettings: decorGridSettings
                            )
                            .frame(
                                width: max(1, committedCanvasGuideRect.width),
                                height: max(1, committedCanvasGuideRect.height)
                            )
                            .position(x: committedCanvasGuideRect.midX, y: committedCanvasGuideRect.midY)
                        }

                        if player != nil, decorGridSettings.showsGrid(adjustingVideo: isCanvasAdjustModeActive) {
                            DecorCanvasGridOverlay(spacing: decorGridSettings.spacing, color: chromeStyle.accentPrimary)
                                .frame(
                                    width: max(1, committedCanvasGuideRect.width),
                                    height: max(1, committedCanvasGuideRect.height)
                                )
                                .position(x: committedCanvasGuideRect.midX, y: committedCanvasGuideRect.midY)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }

                        if player != nil,
                           let fullscreenReferenceVideoContentWidth {
                            VideoPlayerLocalizedSubtitleOverlay(
                                sourceName: videoState.sourceName,
                                isPlaying: isPlaying,
                                // Never mount a subtitle against provisional geometry while
                                // a newly opened project's player is still being prepared.
                                videoContentRect: committedCanvasGuideRect,
                                fullscreenReferenceVideoContentWidth: fullscreenReferenceVideoContentWidth,
                                activeSubtitleText: activeSubtitleText,
                                activeSubtitleSegment: activeSubtitleSegment,
                                subtitleStyleSettings: subtitleStyleSettings,
                                sourcePresentationSize: videoState.resolution,
                                compact: compactOverlay,
                                isPremiumActive: isPremiumActive,
                                currentProjectFrame: videoState.currentFrame,
                                fps: videoState.normalizedFPS,
                                playTimePublisher: playTimePublisher,
                                allowsAvatarEditing: allowsSpeakerAvatarEditing,
                                onAvatarInteractionBegan: onPauseSpeakerAvatarInteraction,
                                onAvatarEdit: onEditSpeakerAvatar
                            )
                        }

                        if !isDocumentEditingBlocked,
                           isCanvasAdjustModeActive && !isCanvasStillFrameCapturePending {
                            VideoCanvasAdjustmentGestureLayer(
                                settings: videoCanvasDisplaySettings,
                                sourceSize: videoState.resolution,
                                containerRect: localVideoContainerRect,
                                isVideoLoaded: isVideoLoaded,
                                onPreview: { next in
                                    publishCanvasAdjustmentPreview(
                                        next,
                                        sourceSize: videoState.resolution,
                                        containerRect: localVideoContainerRect
                                    )
                                },
                                onCommit: { next in
                                    finishCanvasAdjustment(
                                        next,
                                        sourceSize: videoState.resolution,
                                        containerRect: localVideoContainerRect
                                    )
                                },
                                onCancel: { entrySettings in
                                    cancelCanvasAdjustment(
                                        to: isDocumentEditingBlocked
                                            ? videoCanvasDisplaySettings : entrySettings,
                                        sourceSize: videoState.resolution,
                                        containerRect: localVideoContainerRect
                                    )
                                }
                            )
                        }
                    }
                    .contentShape(Rectangle())
                    .frame(width: safeVideoRect.width, height: safeVideoRect.height)
                    .background {
                        VideoSurfaceDragOwnershipBridge(
                            inputEnabled: inputEnabled && !isFullscreenPlaybackPresented,
                            enablement: VideoSurfaceDragOwnershipPolicy.enablement(
                                isVideoLoaded: isVideoLoaded,
                                isCanvasControlsPresented: isCanvasControlsPresented && !isDocumentEditingBlocked,
                                isCanvasAdjustModeActive: isCanvasAdjustModeActive && !isDocumentEditingBlocked
                            ),
                            trailingExclusionWidth: dismissExclusionWidth,
                            bottomCornerExclusionSize:
                                EditorLayoutSplitHandleMetrics.handleSize + 14,
                            onTouchBegan: {
                                beginKeyboardPreservingTouchIfNeeded()
                                if isPhone, isVideoLoaded, !isPhoneSourceStatusVisible {
                                    schedulePhoneSourceStatusAutoHideIfNeeded(
                                        reason: "video_touch"
                                    )
                                }
                            },
                            onTouchEnded: endKeyboardPreservingTouchIfNeeded,
                            onTap: handleVideoSurfacePlaybackToggle
                        )
                        // UIViewRepresentable otherwise keeps its 1×1 ideal
                        // size inside a SwiftUI background on device. The
                        // window recognizer then rejects every real video
                        // touch because its ownership bounds never cover the
                        // stage. Force the probe to consume the full proposed
                        // video rectangle so the exclusive vertical-pan gate
                        // uses the same surface the user sees.
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                    }
                    .position(x: safeVideoRect.midX, y: safeVideoRect.midY)
                    .clipped()

                }
                .onChange(of: volume) { _, newValue in
                    let clamped = VideoVolumeSynchronizationPolicy.displayedVolume(
                        systemOutputVolume: newValue
                    )
                    if isVolumeInteracting {
                        lastRequestedSystemVolume = clamped
                        SystemVolumeBridge.shared.setSystemVolume(clamped)
                        AutomationLogger.shared.log(
                            "video_panel_volume_binding_set_system_volume",
                            fields: [
                                "requested_volume": .double(Double(clamped)),
                                "has_player": .bool(player != nil),
                                "volume_owner": .string("system_output")
                            ]
                        )
                    }
                    videoPlayerPanelLogger.debug("video_panel_volume_binding_changed newValue: \(clamped, privacy: .public)")
                }
                .onChange(of: isSubtitleTimingPreviewFillerFrame, initial: true) {
                    _, isFillerFrame in
                    updateSubtitleTimingPreviewMute(
                        for: player,
                        isFillerFrame: isFillerFrame
                    )
                }
                .onAppear {
                    let systemVolume = VideoVolumeSynchronizationPolicy.displayedVolume(
                        systemOutputVolume: AVAudioSession.sharedInstance().outputVolume
                    )
                    if let player {
                        let previousPlayerVolume = player.volume
                        player.volume = VideoVolumeSynchronizationPolicy.normalizedPlayerVolume
                        updateSubtitleTimingPreviewMute(
                            for: player,
                            isFillerFrame: isSubtitleTimingPreviewFillerFrame
                        )
                        videoPlayerPanelLogger.debug("video_panel_volume_on_appear system: \(systemVolume, privacy: .public) previous_player: \(previousPlayerVolume, privacy: .public)")
                        AutomationLogger.shared.log(
                            "video_panel_volume_slider_on_appear",
                            fields: [
                                "system_output_volume": .double(Double(systemVolume)),
                                "previous_player_volume": .double(Double(previousPlayerVolume)),
                                "player_volume": .double(Double(player.volume)),
                                "volume_owner": .string("system_output")
                            ]
                        )
                    }
                    volume = systemVolume
                    SystemVolumeBridge.shared.warmupIfNeeded()

                    volumeObservationID = AudioSessionVolumeObserver.shared.addObserver { newVolume in
                        let clamped = VideoVolumeSynchronizationPolicy.displayedVolume(
                            systemOutputVolume: newVolume
                        )
                        if isVolumeInteracting {
                            if let requested = lastRequestedSystemVolume,
                               abs(requested - clamped) <= 0.0001 {
                                return
                            }
                            pendingHardwareVolume = clamped
                            return
                        }
                        volume = clamped
                        player?.volume = VideoVolumeSynchronizationPolicy.normalizedPlayerVolume
                        updateSubtitleTimingPreviewMute(
                            for: player,
                            isFillerFrame: isSubtitleTimingPreviewFillerFrame
                        )
                    }
                }
                .onDisappear {
                    restoreSubtitleTimingPreviewMuteIfNeeded()
                    if let volumeObservationID {
                        AudioSessionVolumeObserver.shared.removeObserver(volumeObservationID)
                        self.volumeObservationID = nil
                    }
                }
                .onChange(of: isVolumeInteracting) { _, isInteracting in
                    guard !isInteracting else {
                        pendingHardwareVolume = nil
                        return
                    }
                    lastRequestedSystemVolume = nil
                    if let pendingHardwareVolume {
                        self.pendingHardwareVolume = nil
                        volume = pendingHardwareVolume
                    }
                }
                .onChange(of: player) { _, newPlayer in
                    updateSubtitleTimingPreviewMute(
                        for: newPlayer,
                        isFillerFrame: isSubtitleTimingPreviewFillerFrame
                    )
                    if isVolumeInteracting {
                        videoPlayerPanelLogger.debug("video_panel_player_changed_ignored_interaction")
                        return
                    }
                    if let newPlayer {
                        let previousPlayerVolume = newPlayer.volume
                        let systemVolume = VideoVolumeSynchronizationPolicy.displayedVolume(
                            systemOutputVolume: AVAudioSession.sharedInstance().outputVolume
                        )
                        newPlayer.volume = VideoVolumeSynchronizationPolicy.normalizedPlayerVolume
                        videoPlayerPanelLogger.debug("video_panel_player_changed system: \(systemVolume, privacy: .public) previous_player: \(previousPlayerVolume, privacy: .public)")
                        AutomationLogger.shared.log(
                            "video_panel_volume_slider_player_changed",
                            fields: [
                                "system_output_volume": .double(Double(systemVolume)),
                                "previous_player_volume": .double(Double(previousPlayerVolume)),
                                "player_volume": .double(Double(newPlayer.volume)),
                                "volume_owner": .string("system_output")
                            ]
                        )
                        volume = systemVolume
                    }
                }
                .overlay {
                    if let symbolName = effectiveCenterOverlaySymbolName {
                        CenterPlaybackOverlayView(systemName: symbolName, compact: compact)
                            .opacity(effectiveCenterOverlayOpacity)
                            .scaleEffect(effectiveCenterOverlayScale)
                            .position(x: safeVideoRect.midX, y: safeVideoRect.midY)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                            .accessibilityIdentifier("overlay.video.center_playback")
                    }
                }
                .overlay(alignment: .topLeading) {
                    Button(appUILocalization.text(AppUIStrings.seekZeroTitle)) {
                        onSeekZero()
                    }
                    .font(.system(size: 1))
                    .frame(width: 1, height: 1)
                    .opacity(0.01)
                    .disabled(!isVideoLoaded)
                    .accessibilityIdentifier("button.video.seek_zero")
                }
                .overlay(alignment: .bottomLeading) {
                    if isVideoLoaded,
                       editorInterfaceSettings.showsTimeFrameWidget,
                       editorInterfaceSettings.timeFrameWidgetLocation == .videoWidget {
                        // Leaf view owns the per-frame playback subscription so
                        // the whole video panel body no longer re-evaluates on
                        // every playback tick.
                        LivePlaybackPositionBadge(
                            videoState: videoState,
                            playTimePublisher: playTimePublisher,
                            isPlaying: isPlaying,
                            compact: compact,
                            onRequestFrameJump: onRequestFrameJump
                        )
                        // The badge is a player-owned widget. In normal mode
                        // it clears the visible ㄴ stroke by exactly one
                        // physical pixel, not the handle's invisible 44pt hit
                        // target; edit mode has no leading handle.
                        .padding(
                            videoHorizontalAlignment == .leading
                                ? EditorLayoutSplitHandleMetrics.videoBadgeInsets(
                                    displayScale: displayScale
                                )
                                : EdgeInsets(top: 0, leading: 1 / max(1, displayScale), bottom: 1 / max(1, displayScale), trailing: 0)
                        )
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    // Phase 2 (batch 2026-08-04 #10): iPhone presents the same
                    // slider only while the corner speaker toggle is on; iPad
                    // keeps the always-mounted rail and places the owner's
                    // full-screen square directly below that volume widget.
                    if isVideoLoaded, !isPhone || isPhoneVolumeSliderPresented {
                        VStack(spacing: 2) {
                            VerticalVolumeSlider(
                                player: player,
                                volume: $volume,
                                isInteracting: $isVolumeInteracting,
                                compact: compact,
                                usesLightPlayerRailAppearance: usesLightPlayerRailAppearance,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                                onKeyboardPreservingTouchBegan: onKeyboardPreservingTouchBegan,
                                onKeyboardPreservingTouchEnded: onKeyboardPreservingTouchEnded
                            )
                            if !isPhone {
                                fullscreenHandleButton
                            }
                        }
                        .padding(
                            .trailing,
                            VideoVolumeSliderLayoutMetrics.trailingPadding(
                                forHitTargetSize: VideoFullscreenHandleVisualContract.hitTargetSize,
                                controlCenterInset: sideWidgetControlCenterInset
                            )
                        )
                        .padding(.bottom, VideoVolumeSliderLayoutMetrics.loweredGroupBottomInset)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if isVideoLoaded, isPhone {
                        HStack(spacing: 2) {
                            phoneVolumeToggleButton
                            fullscreenHandleButton
                        }
                        .padding(.trailing, max(0, volumeSliderTrailingPadding - 2))
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if isVideoLoaded && !hidesTopMenu && phoneTopBar == nil {
                        Group {
                            HStack(alignment: .center, spacing: compact ? 6 : 8) {
                                let closeActionSpacing: CGFloat = compact ? 6 : 8
                                let closeActionWidth = showsTopRightCloseAction
                                    ? EditorCloseIndicatorVisualContract.hitTargetSize + closeActionSpacing
                                    : 0
                                let statusWidth = max(
                                    120,
                                    Self.sourceStatusWidth(containerWidth: proxy.size.width, compact: compact) - closeActionWidth
                                )
                                if VideoSourceStatusVisibilityPolicy.shouldRender(
                                    isPhone: isPhone,
                                    isPhoneStatusVisible: isPhoneSourceStatusVisible
                                ) {
                                    VideoSourceStatusView(
                                        videoState: videoState,
                                        isVideoLoaded: isVideoLoaded,
                                        availableWidth: statusWidth,
                                        compact: compact,
                                        projectDisplayName: projectDisplayName,
                                        onRequestVideoInfo: onRequestVideoInfo
                                    )
                                    .frame(width: statusWidth, alignment: .trailing)
                                }

                                if showsTopRightCloseAction {
                                    topRightCloseActionButton(palette: chromeStyle)
                                }
                            }
                            .frame(
                                height: EditorTopChromePresentation.topMenuBarHeight,
                                alignment: .center
                            )
                        }
                        .padding(
                            .trailing,
                            VideoVolumeSliderLayoutMetrics.trailingPadding(
                                forHitTargetSize: EditorCloseIndicatorVisualContract.hitTargetSize,
                                controlCenterInset: sideWidgetControlCenterInset
                            )
                        )
                        .padding(.top, phoneTopBleed)
                        .offset(
                            y: EditorTopChromePresentation.menuRailVerticalOffset(
                                topReservedHeight: topMenuRailLift
                            )
                        )
                        .zIndex(70)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if isVideoLoaded && !hidesTopMenu {
                        // Vertically centered inside the unified top bar.
                        HStack(
                            alignment: .top,
                            spacing: EditorTopChromePresentation.topRailVisibleGap
                        ) {
                            if isPhone, let phoneTopMenuOverlay {
                                phoneTopMenuOverlay
                                    .zIndex(20_000)
                            }

                            // The canvas below this widget is part of the
                            // card's placement rect; without it the card was
                            // clamped to the video widget and lost its last
                            // rows.
                            canvasControlsMenu(
                                compact: compact,
                                availableHeight: max(
                                    proxy.size.height,
                                    canvasControlsAvailableHeight
                                ),
                                availableWidth: proxy.size.width
                            )
                            .padding(
                                .top,
                                VideoPlayerPanelViewportPolicy
                                    .topChromeControlVerticalInset(compact: compact)
                            )

                            VideoCanvasAdjustModeButton(
                                isEnabled: canAdjustVideoCanvas,
                                isActive: isCanvasAdjustModeActive,
                                compact: compact,
                                onToggle: toggleCanvasAdjustMode
                            )
                            .padding(
                                .top,
                                VideoPlayerPanelViewportPolicy
                                    .topChromeControlVerticalInset(compact: compact)
                            )

                            DecorCanvasGridMenu(settings: $decorGridSettings, compact: compact)
                                .padding(
                                    .top,
                                    VideoPlayerPanelViewportPolicy
                                        .topChromeControlVerticalInset(compact: compact)
                                )
                        }
                        // When the Canvas card is open its full layout must be
                        // part of this overlay's hit-test bounds. Keeping the
                        // parent at the 32pt rail height reproduced the same
                        // visible-but-untouchable failure even after the card
                        // itself started reporting its real size.
                        .frame(
                            height: isCanvasControlsPresented
                                ? nil
                                : EditorTopChromePresentation.topMenuBarHeight,
                            alignment: .topLeading
                        )
                        .padding(
                            .leading,
                            EditorTopChromePresentation.topRailVisibleGap
                        )
                        .padding(.top, phoneTopBleed + (phoneTopBar == nil ? 0 : PhoneEditorTopBarView.height))
                        .offset(
                            y: EditorTopChromePresentation.menuRailVerticalOffset(
                                topReservedHeight: topMenuRailLift
                            )
                        )
                        .zIndex(isPhone ? 20_000 : (isCanvasControlsPresented ? 10_000 : 140))
                    }
                }
                .overlay(alignment: .top) {
                    if let phoneTopBar, !hidesTopMenu {
                        phoneTopBar
                            .padding(.top, phoneTopBleed)
                            .offset(
                                y: EditorTopChromePresentation.menuRailVerticalOffset(
                                    topReservedHeight: topMenuRailLift
                                )
                            )
                            .zIndex(30_000)
                    }
                }
                .onChange(of: canAdjustVideoCanvas) { _, enabled in
                    guard !isDocumentEditingBlocked else { return }
                    if !enabled {
                        isCanvasAdjustModeActive = false
                        canvasAdjustmentFallbackPreview = nil
                        discardCanvasAdjustmentStillFrame()
                    }
                }
                .onChange(of: isDocumentEditingBlocked, initial: true) { _, locked in
                    guard locked else { return }
                    if isCanvasAdjustModeActive || canvasAdjustmentFallbackPreview != nil
                        || isCanvasStillFrameVisible || isCanvasStillFrameCapturePending {
                        cancelCanvasAdjustment(
                            to: videoCanvasDisplaySettings,
                            sourceSize: videoState.resolution,
                            containerRect: localVideoContainerRect
                        )
                    }
                    setCanvasControlsPresented(false)
                    isCanvasAdjustModeActive = false
                    discardCanvasAdjustmentStillFrame()
                }
                .onDisappear {
                    setCanvasControlsPresented(false)
                    isCanvasAdjustModeActive = false
                    canvasAdjustmentFallbackPreview = nil
                    discardCanvasAdjustmentStillFrame()
                    isFullscreenPlaybackPresented = false
                    cancelFullscreenPreparation()
                    endKeyboardPreservingTouchIfNeeded()
                    cancelPhoneSourceStatusVisibility()
                }
            }
        }
        .onAppear {
            schedulePhoneSourceStatusAutoHideIfNeeded(reason: "appear")
        }
        .onChange(of: isVideoLoaded) { _, loaded in
            if loaded {
                schedulePhoneSourceStatusAutoHideIfNeeded(reason: "video_loaded")
            } else {
                setCanvasControlsPresented(false)
                isCanvasAdjustModeActive = false
                canvasAdjustmentFallbackPreview = nil
                discardCanvasAdjustmentStillFrame()
                cancelPhoneSourceStatusVisibility()
                isPhoneSourceStatusVisible = false
                isFullscreenPlaybackPresented = false
                cancelFullscreenPreparation()
            }
        }
        .onChange(of: videoState.sourceName) { _, _ in
            setCanvasControlsPresented(false)
            isCanvasAdjustModeActive = false
            canvasAdjustmentFallbackPreview = nil
            discardCanvasAdjustmentStillFrame()
            isFullscreenPlaybackPresented = false
            cancelFullscreenPreparation()
            schedulePhoneSourceStatusAutoHideIfNeeded(reason: "source_changed")
        }
        .onChange(of: videoCanvasDisplaySettings) { _, _ in
            canvasAdjustmentFallbackPreview = nil
            if !isCanvasAdjustModeActive {
                discardCanvasAdjustmentStillFrame()
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIApplication.didReceiveMemoryWarningNotification
            )
        ) { _ in
            discardCanvasAdjustmentStillFrame()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: .taptionDismissVideoCanvasControls
            )
        ) { _ in
            setCanvasControlsPresented(false)
        }
        .fullScreenCover(
            isPresented: $isFullscreenPlaybackPresented,
            onDismiss: {
                fullscreenOriginalPlayer?.pause()
                fullscreenOriginalPlayer = nil
                fullscreenOriginalPresentationSize = .zero
                AutomationLogger.shared.log(
                    "video_panel_fullscreen_dismissed",
                    fields: ["status": .string("closed")]
                )
            }
        ) {
            if let fullscreenOriginalPlayer {
                VideoPlayerFullscreenPlaybackView(
                    player: fullscreenOriginalPlayer,
                    videoState: videoState,
                    sourcePresentationSize: fullscreenOriginalPresentationSize,
                    videoCanvasDisplaySettings: videoCanvasDisplaySettings,
                    startsPlaying: fullscreenStartsPlaying,
                    subtitleFrameIndex: fullscreenSubtitleFrameIndex,
                    fallbackActiveSubtitleText: activeSubtitleText,
                    fallbackActiveSubtitleSegment: activeSubtitleSegment,
                    subtitleStyleSettings: subtitleStyleSettings,
                    isPremiumActive: isPremiumActive,
                    playTimePublisher: playTimePublisher,
                    onRestoreEditorPlayback: { frame, resumesPlayback in
                        guard fullscreenRestoresEditorPlayback else { return }
                        fullscreenRestoresEditorPlayback = false
                        onRestoreEditorPlaybackFromFullscreen(frame, resumesPlayback)
                    },
                    onDismiss: { isFullscreenPlaybackPresented = false }
                )
            } else {
                Color.black.ignoresSafeArea()
            }
        }
    }

    @ViewBuilder
    private func canvasControlsMenu(
        compact: Bool,
        availableHeight: CGFloat,
        availableWidth: CGFloat
    ) -> some View {
        VideoCanvasControlsMenuView(
            settings: videoCanvasDisplaySettings,
            onUpdate: onUpdateVideoCanvasDisplaySettings,
            onPreview: onPreviewVideoCanvasDisplaySettings,
            onCommit: onCommitCanvasAdjustment,
            onApplyAll: onApplyVideoCanvasDisplaySettingsToAllClips,
            onRequestCanvasAdjustMode: {
                guard !isDocumentEditingBlocked else { return }
                if !isCanvasAdjustModeActive {
                    toggleCanvasAdjustMode()
                }
            },
            compact: compact,
            availableHeight: availableHeight,
            availableWidth: availableWidth,
            sourceSize: videoState.resolution,
            isPresented: canvasControlsPresentedBinding
        )
        .disabled(isDocumentEditingBlocked)
    }

    private var showsTopRightCloseAction: Bool {
        clipHideTarget != nil || allowsVideoClose
    }

    @ViewBuilder
    private func topRightCloseActionButton(palette: EditorChromePalette) -> some View {
        Button {
            // No confirmation step: a hide keeps the clip in the project, so the
            // owner can take it back with one undo or one tap on the strip marker.
            if clipHideTarget != nil {
                onDeleteNLEClip()
            } else {
                onCloseVideo()
            }
        } label: {
            EditorCloseIndicatorView(palette: palette)
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .accessibilityLabel(
            appUILocalization.text(
                clipHideTarget == nil
                    ? AppUIStrings.closeVideoButtonTitle
                    : AppUIStrings.deleteNLEClipButtonTitle
            )
        )
        .accessibilityIdentifier("button.video.close")
    }

    /// Phase 2 (batch 2026-08-04 #10): the phone volume corner toggle. Tapping
    /// presents/dismisses the existing volume slider overlay. The visible
    /// speaker glyph stays compact while the tappable frame spans the shared
    /// minimum touch target.
    private var phoneVolumeToggleButton: some View {
        let usesLightPlayerRailAppearance = editorInterfaceSettings.accentTheme.prefersLightAppearance
        return Button {
            isPhoneVolumeSliderPresented.toggle()
            AutomationLogger.shared.log(
                "video_panel_phone_volume_toggle",
                fields: ["presented": .bool(isPhoneVolumeSliderPresented)]
            )
        } label: {
            Image(
                systemName: isPhoneVolumeSliderPresented
                    ? "speaker.wave.2.fill"
                    : (volume == 0 ? "speaker.slash.fill" : "speaker.wave.2")
            )
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(usesLightPlayerRailAppearance ? .white : .black)
                .frame(
                    width: VideoVolumeSliderLayoutMetrics.phoneToggleGlyphDimension,
                    height: VideoVolumeSliderLayoutMetrics.phoneToggleGlyphDimension
                )
                .background(
                    (usesLightPlayerRailAppearance ? Color.black : Color.white)
                        .opacity(isPhoneVolumeSliderPresented ? 0.72 : 0.35)
                )
                .clipShape(Circle())
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            appUILocalization.text(AppUIStrings.videoPanelVolumeToggleTitle)
        )
        .accessibilityIdentifier("button.video_panel.volume_toggle")
        .accessibilityValue(isPhoneVolumeSliderPresented ? "presented" : "hidden")
    }

    /// The visual stays backgroundless while the invisible 44pt target remains
    /// fully contained by the player-side rail.
    private var fullscreenHandleButton: some View {
        let enabled = player != nil
            && isVideoLoaded
            && fullscreenOriginalPlaybackSource != nil
            && fullscreenPreparationTask == nil
        return Button(action: presentOriginalFullscreenPlayback) {
            Image(systemName: "rectangle")
                .font(.system(
                    size: VideoFullscreenHandleVisualContract.glyphSize,
                    weight: .semibold
                ))
                .foregroundStyle(
                    (editorInterfaceSettings.accentTheme.prefersLightAppearance ? Color.black : Color.white)
                        .opacity(enabled ? 1 : 0.38)
                )
                .frame(
                    width: VideoFullscreenHandleVisualContract.hitTargetSize,
                    height: VideoFullscreenHandleVisualContract.hitTargetSize
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(
            appUILocalization.text(AppUIStrings.videoPanelFullscreenTitle)
        )
        .accessibilityIdentifier("button.video_panel.fullscreen")
    }

    private func presentOriginalFullscreenPlayback() {
        guard player != nil,
              isVideoLoaded,
              let source = fullscreenOriginalPlaybackSource,
              fullscreenPreparationTask == nil else {
            AutomationLogger.shared.log(
                "video_panel_fullscreen_preparation_failed",
                fields: [
                    "source_name": .string(videoState.sourceName),
                    "reason": .string("original_source_unavailable"),
                    "status": .string("editor_preserved")
                ]
            )
            return
        }

        onPrepareNonTextPopupPresentation("video_fullscreen")
        setCanvasControlsPresented(false)
        isCanvasAdjustModeActive = false
        canvasAdjustmentFallbackPreview = nil
        discardCanvasAdjustmentStillFrame()
        let requestedFrame = videoState.currentFrame
        let requestedFPS = videoState.normalizedFPS
        let startsPlaying = isPlaying
        if startsPlaying {
            // Freeze the editor at the frame captured for the original asset.
            // Letting the proxy advance during async preparation caused a
            // visible backwards jump when fullscreen appeared.
            onPauseEditorPlaybackForFullscreen()
        }

        fullscreenPreparationTask = Task { @MainActor in
            do {
                let asset = try await source.loadAsset()
                try Task.checkCancellation()
                let presentationSize = try await Self.originalPresentationSize(
                    asset: asset,
                    videoComposition: source.runtimeVideoComposition,
                    fallback: videoState.resolution
                )
                try Task.checkCancellation()

                let item = AVPlayerItem(asset: asset)
                item.videoComposition = source.runtimeVideoComposition
                item.audioMix = source.runtimeAudioMix
                let originalPlayer = AVPlayer(playerItem: item)
                originalPlayer.actionAtItemEnd = .pause
                await originalPlayer.seek(
                    to: FrameClockSync.cmTime(for: requestedFrame, fps: requestedFPS),
                    toleranceBefore: .zero,
                    toleranceAfter: .zero
                )

                fullscreenOriginalPlayer = originalPlayer
                fullscreenOriginalPresentationSize = presentationSize
                fullscreenStartsPlaying = startsPlaying
                fullscreenRestoresEditorPlayback = true
                fullscreenPreparationTask = nil
                isFullscreenPlaybackPresented = true
                AutomationLogger.shared.log(
                    "video_panel_fullscreen_presented",
                    fields: [
                        "source_name": .string(videoState.sourceName),
                        "current_frame": .int(requestedFrame),
                        "was_playing": .bool(startsPlaying),
                        "presentation_width": .int(Int(presentationSize.width.rounded())),
                        "presentation_height": .int(Int(presentationSize.height.rounded())),
                        "source_route": .string("original_asset"),
                        "status": .string("presented")
                    ]
                )
            } catch is CancellationError {
                fullscreenPreparationTask = nil
            } catch {
                fullscreenPreparationTask = nil
                if startsPlaying {
                    onRestoreEditorPlaybackFromFullscreen(requestedFrame, true)
                }
                AutomationLogger.shared.log(
                    "video_panel_fullscreen_preparation_failed",
                    fields: [
                        "source_name": .string(videoState.sourceName),
                        "reason": .string(String(describing: error)),
                        "status": .string("editor_preserved")
                    ]
                )
            }
        }
    }

    private func cancelFullscreenPreparation() {
        fullscreenPreparationTask?.cancel()
        fullscreenPreparationTask = nil
        fullscreenOriginalPlayer?.pause()
        fullscreenOriginalPlayer = nil
        fullscreenOriginalPresentationSize = .zero
        fullscreenRestoresEditorPlayback = false
    }

    private static func originalPresentationSize(
        asset: AVAsset,
        videoComposition: AVVideoComposition?,
        fallback: CGSize
    ) async throws -> CGSize {
        if let renderSize = videoComposition?.renderSize,
           renderSize.width > 0,
           renderSize.height > 0 {
            return renderSize
        }
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            return fallback
        }
        async let naturalSize = track.load(.naturalSize)
        async let preferredTransform = track.load(.preferredTransform)
        let transformed = CGRect(
            origin: .zero,
            size: try await naturalSize
        ).applying(try await preferredTransform)
        let size = CGSize(width: abs(transformed.width), height: abs(transformed.height))
        guard size.width > 0, size.height > 0 else { return fallback }
        return size
    }

    private var compactOverlay: Bool {
        let width = activeSceneWindowSize.width > 0
            ? activeSceneWindowSize.width
            : 760
        return width < 760
    }

    private var canvasControlsPresentedBinding: Binding<Bool> {
        Binding(
            get: { isCanvasControlsPresented },
            set: { nextValue in
                guard !nextValue || !isDocumentEditingBlocked else { return }
                if nextValue && !isCanvasControlsPresented {
                    onPrepareNonTextPopupPresentation("video_canvas_settings")
                    isCanvasAdjustModeActive = false
                    canvasAdjustmentFallbackPreview = nil
                    discardCanvasAdjustmentStillFrame()
                }
                setCanvasControlsPresented(nextValue)
            }
        )
    }

    private func setCanvasControlsPresented(_ presented: Bool) {
        guard !presented || !isDocumentEditingBlocked else { return }
        guard isCanvasControlsPresented != presented else { return }
        isCanvasControlsPresented = presented
        onCanvasControlsPresentationChanged(presented)
    }

    private func toggleCanvasAdjustMode() {
        guard !isDocumentEditingBlocked, isVideoLoaded else { return }
        setCanvasControlsPresented(false)
        let nextValue = !isCanvasAdjustModeActive
        if !nextValue {
            canvasAdjustmentFallbackPreview = nil
            discardCanvasAdjustmentStillFrame()
        }
        isCanvasAdjustModeActive = nextValue
        if nextValue {
            isCanvasStillFrameVisible = false
            isCanvasStillFrameCapturePending = true
            LightweightPlayerLayerViewStore.shared.beginRetainedCanvasStillFrame(
                frameIndex: videoState.currentFrame,
                fps: videoState.normalizedFPS,
                sessionIdentity: [
                    projectDisplayName,
                    videoState.sourceName,
                    String(videoState.totalFrames),
                    "\(videoState.resolution.width)x\(videoState.resolution.height)"
                ].joined(separator: "|")
            ) { ready in
                isCanvasStillFrameCapturePending = false
                guard !isDocumentEditingBlocked, isCanvasAdjustModeActive else {
                    LightweightPlayerLayerViewStore.shared
                        .discardRetainedCanvasStillFrame()
                    return
                }
                isCanvasStillFrameVisible = ready
            }
        }
        AutomationLogger.shared.log(
            "video_canvas_adjust_mode_toggled",
            fields: [
                "active": .bool(isCanvasAdjustModeActive),
                "settings": .string(videoCanvasDisplaySettings.summaryText),
                "status": .string("ok")
            ]
        )
    }

    /// Gesture commits ride a lighter model path than menu edits when the host
    /// provides one (no status toast, no per-gesture autosave schedule).
    private func finishCanvasAdjustment(
        _ settings: VideoCanvasDisplaySettings,
        sourceSize: CGSize,
        containerRect: CGRect
    ) {
        guard !isDocumentEditingBlocked else {
            cancelCanvasAdjustment(
                to: videoCanvasDisplaySettings,
                sourceSize: sourceSize,
                containerRect: containerRect
            )
            return
        }
        let guideRect = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: containerRect,
            settings: settings
        )
        let renderTargetRect = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: guideRect,
            settings: settings
        )
        LightweightPlayerLayerViewStore.shared.finishRetainedCanvasStillFrame(
            displaySettings: Self.videoPlayerRenderSettings(for: settings),
            renderTargetRect: renderTargetRect
        )
        isCanvasStillFrameVisible = false
        canvasAdjustmentFallbackPreview = nil
        (onCommitCanvasAdjustment ?? onUpdateVideoCanvasDisplaySettings)(settings)
    }

    private func cancelCanvasAdjustment(
        to settings: VideoCanvasDisplaySettings,
        sourceSize: CGSize,
        containerRect: CGRect
    ) {
        let guideRect = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: containerRect,
            settings: settings
        )
        let renderTargetRect = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: guideRect,
            settings: settings
        )
        LightweightPlayerLayerViewStore.shared.finishRetainedCanvasStillFrame(
            displaySettings: Self.videoPlayerRenderSettings(for: settings),
            renderTargetRect: renderTargetRect
        )
        isCanvasStillFrameVisible = false
        canvasAdjustmentFallbackPreview = nil
    }

    private func publishCanvasAdjustmentPreview(
        _ settings: VideoCanvasDisplaySettings,
        sourceSize: CGSize,
        containerRect: CGRect
    ) {
        guard !isDocumentEditingBlocked else { return }
        let guideRect = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: containerRect,
            settings: settings
        )
        let renderTargetRect = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: guideRect,
            settings: settings
        )
        let renderSettings = Self.videoPlayerRenderSettings(for: settings)
        let appliedToStill = LightweightPlayerLayerViewStore.shared
            .applyRetainedCanvasStillPreview(
                displaySettings: renderSettings,
                renderTargetRect: renderTargetRect
            )
        if !appliedToStill {
            let appliedToPlayer = LightweightPlayerLayerViewStore.shared.applyRetainedCanvasPreview(
                displaySettings: renderSettings,
                renderTargetRect: renderTargetRect
            )
            canvasAdjustmentFallbackPreview = appliedToPlayer ? nil : settings
        } else {
            canvasAdjustmentFallbackPreview = nil
        }
    }

    private func discardCanvasAdjustmentStillFrame() {
        isCanvasStillFrameVisible = false
        isCanvasStillFrameCapturePending = false
        LightweightPlayerLayerViewStore.shared.discardRetainedCanvasStillFrame()
    }

    private static func videoPlayerRenderSettings(
        for settings: VideoCanvasDisplaySettings
    ) -> VideoCanvasDisplaySettings {
        VideoCanvasDisplaySettings(
            resolutionPreset: settings.resolutionPreset,
            aspectRatioPreset: settings.aspectRatioPreset,
            fitMethod: .stretch,
            customWidth: settings.customWidth,
            customHeight: settings.customHeight,
            customAspectWidth: settings.customAspectWidth,
            customAspectHeight: settings.customAspectHeight
        )
    }

    private static func videoSafeContainerRect(
        in size: CGSize,
        compact: Bool,
        topMenuRailLift: CGFloat,
        hidesTopMenu: Bool,
        overlaysTopMenu: Bool = false,
        sourceSize: CGSize,
        horizontalAlignment: VideoPlayerPanelHorizontalAlignment
    ) -> CGRect {
        VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: compact,
            topMenuRailLift: topMenuRailLift,
            hidesTopMenu: hidesTopMenu,
            overlaysTopMenu: overlaysTopMenu,
            sourceSize: sourceSize,
            horizontalAlignment: horizontalAlignment
        )
    }

    private static func sourceStatusWidth(containerWidth: CGFloat, compact: Bool) -> CGFloat {
        let horizontalInset: CGFloat = compact ? 20 : 28
        let maximumWidth: CGFloat = compact ? 380 : 560
        return min(max(120, containerWidth - horizontalInset), maximumWidth)
    }

    private func schedulePhoneSourceStatusAutoHideIfNeeded(reason: String) {
        guard VideoSourceStatusVisibilityPolicy.shouldAutoHide(
            isPhone: UIDevice.current.userInterfaceIdiom == .phone,
            isVideoLoaded: isVideoLoaded
        ) else {
            isPhoneSourceStatusVisible = true
            return
        }
        sourceStatusVisibilitySequence += 1
        let sequence = sourceStatusVisibilitySequence
        withAnimation(.easeOut(duration: 0.16)) {
            isPhoneSourceStatusVisible = true
        }
        AutomationLogger.shared.log(
            "video_source_status_visible",
            fields: [
                "reason": .string(reason),
                "auto_hide_sec": .double(VideoSourceStatusVisibilityPolicy.phoneAutoHideDelay)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + VideoSourceStatusVisibilityPolicy.phoneAutoHideDelay) {
            guard sourceStatusVisibilitySequence == sequence,
                  VideoSourceStatusVisibilityPolicy.shouldAutoHide(
                      isPhone: UIDevice.current.userInterfaceIdiom == .phone,
                      isVideoLoaded: isVideoLoaded
                  ) else {
                return
            }
            withAnimation(.easeOut(duration: 0.20)) {
                isPhoneSourceStatusVisible = false
            }
            AutomationLogger.shared.log(
                "video_source_status_hidden",
                fields: [
                    "reason": .string(reason),
                    "auto_hide_sec": .double(VideoSourceStatusVisibilityPolicy.phoneAutoHideDelay)
                ]
            )
        }
    }

    private func cancelPhoneSourceStatusVisibility() {
        sourceStatusVisibilitySequence += 1
    }

    private var forcedCenterOverlaySymbolName: String? {
        switch ProcessInfo.processInfo.environment["AISS_FORCE_VIDEO_PLAYBACK_TAP_OVERLAY"]?.lowercased() {
        case "play":
            "play.fill"
        case "pause":
            "pause.fill"
        default:
            nil
        }
    }

    private var effectiveCenterOverlaySymbolName: String? {
        forcedCenterOverlaySymbolName ?? transientCenterOverlaySymbolName
    }

    private var effectiveCenterOverlayOpacity: Double {
        forcedCenterOverlaySymbolName == nil ? (transientCenterOverlayVisible ? 1 : 0) : 1
    }

    private var effectiveCenterOverlayScale: CGFloat {
        forcedCenterOverlaySymbolName == nil ? transientCenterOverlayScale : 1
    }

    private func handleVideoSurfacePlaybackToggle() {
        guard isVideoLoaded else { return }
        AutomationLogger.shared.log(
            "video_surface_playback_tapped",
            fields: [
                "has_player": .bool(player != nil),
                "is_video_loaded": .bool(isVideoLoaded),
                "preserves_keyboard_on_touch": .bool(preservesKeyboardOnTouch)
            ]
        )
        showCenterPlaybackOverlay(symbolName: isPlaying ? "pause.fill" : "play.fill")
        onTogglePlayback()
    }

    private func beginKeyboardPreservingTouchIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard preservesKeyboardOnTouch, !isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = true
        onKeyboardPreservingTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = false
        onKeyboardPreservingTouchEnded()
    }

    private func showCenterPlaybackOverlay(symbolName: String) {
        centerOverlaySequence += 1
        let sequence = centerOverlaySequence
        transientCenterOverlaySymbolName = symbolName
        transientCenterOverlayVisible = false
        transientCenterOverlayScale = 0.82

        withAnimation(.easeOut(duration: 0.08)) {
            transientCenterOverlayVisible = true
        }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.68)) {
            transientCenterOverlayScale = 1
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
            guard centerOverlaySequence == sequence else { return }
            withAnimation(.easeOut(duration: 0.24)) {
                transientCenterOverlayVisible = false
                transientCenterOverlayScale = 1.06
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
            guard centerOverlaySequence == sequence else { return }
            transientCenterOverlaySymbolName = nil
            transientCenterOverlayScale = 0.82
        }
    }

    private func updateSubtitleTimingPreviewMute(
        for player: AVPlayer?,
        isFillerFrame: Bool
    ) {
        if let mutedPlayer = subtitleTimingPreviewMutedPlayer {
            let ownsCurrentPlayer = player.map { mutedPlayer === $0 } ?? false
            if !isFillerFrame || !ownsCurrentPlayer {
                restoreSubtitleTimingPreviewMuteIfNeeded()
            }
        }
        guard isFillerFrame, let player else { return }
        if subtitleTimingPreviewMutedPlayer == nil {
            subtitleTimingPreviewMutedPlayer = player
            subtitleTimingPreviewOriginalMuteState = player.isMuted
        }
        player.isMuted = true
    }

    private func restoreSubtitleTimingPreviewMuteIfNeeded() {
        guard let mutedPlayer = subtitleTimingPreviewMutedPlayer else {
            subtitleTimingPreviewOriginalMuteState = nil
            return
        }
        mutedPlayer.isMuted = subtitleTimingPreviewOriginalMuteState
            ?? mutedPlayer.isMuted
        subtitleTimingPreviewMutedPlayer = nil
        subtitleTimingPreviewOriginalMuteState = nil
    }

}

private struct DecorCanvasGridMenu: View {
    @Binding var settings: DecorCanvasGridPolicy.Settings
    var compact = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        Menu {
            Button {
                settings.select(nil)
            } label: {
                let title = appUILocalization.text(AppUIStrings.decorGridOffTitle)
                if settings.isVisible {
                    Text(title)
                } else {
                    Label(title, systemImage: "checkmark")
                }
            }
            .accessibilityIdentifier("button.video.decor_grid.off")
            Section(appUILocalization.text(AppUIStrings.decorGridSpacingTitle)) {
                ForEach(DecorCanvasGridPolicy.Spacing.allCases) { spacing in
                    Button {
                        settings.select(spacing)
                    } label: {
                        if settings.isVisible && settings.spacing == spacing {
                            Label(title(for: spacing), systemImage: "checkmark")
                        } else {
                            Text(title(for: spacing))
                        }
                    }
                    .accessibilityIdentifier("button.video.decor_grid.\(spacing.rawValue)")
                }
            }
        } label: {
            Image(systemName: "square.grid.3x3")
                .font(.system(size: compact ? 12 : 13, weight: .bold))
                .foregroundStyle(settings.isVisible
                    ? editorInterfaceSettings.palette.accentOnPrimary
                    : editorInterfaceSettings.palette.primaryText.opacity(0.92))
                .frame(
                    width: compact ? 30 : 34,
                    height: VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(compact: compact)
                )
                .background(
                    settings.isVisible
                        ? editorInterfaceSettings.palette.chromeChipActiveSurface
                        : editorInterfaceSettings.palette.chromeChipSurface(darkBlackWash: 0.50)
                )
                .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
                        .stroke(
                            settings.isVisible
                                ? editorInterfaceSettings.palette.accentPrimary.opacity(0.92)
                                : editorInterfaceSettings.palette.chromeControlBorder(darkBorderWash: 1),
                            lineWidth: 1
                        )
                }
        }
        .accessibilityIdentifier("button.video.decor_grid")
        .accessibilityLabel(appUILocalization.text(AppUIStrings.decorGridTitle))
        .accessibilityAddTraits(settings.isVisible ? [.isSelected] : [])
    }

    private func title(for spacing: DecorCanvasGridPolicy.Spacing) -> String {
        switch spacing {
        case .coarse: return appUILocalization.text(AppUIStrings.decorGridCoarseTitle)
        case .medium: return appUILocalization.text(AppUIStrings.decorGridMediumTitle)
        case .fine: return appUILocalization.text(AppUIStrings.decorGridFineTitle)
        }
    }
}

private struct DecorCanvasGridOverlay: View {
    let spacing: DecorCanvasGridPolicy.Spacing
    let color: Color

    var body: some View {
        Canvas { context, size in
            var major = Path()
            var minor = Path()
            for vertical in [true, false] {
                let length = vertical ? size.width : size.height
                let lines = DecorCanvasGridPolicy.lines(length: length, size: size, spacing: spacing)
                for (index, value) in lines.enumerated() {
                    let start = vertical ? CGPoint(x: value, y: 0) : CGPoint(x: 0, y: value)
                    let end = vertical ? CGPoint(x: value, y: size.height) : CGPoint(x: size.width, y: value)
                    if DecorCanvasGridPolicy.isMajor(index: index, count: lines.count, spacing: spacing) {
                        major.move(to: start)
                        major.addLine(to: end)
                    } else {
                        minor.move(to: start)
                        minor.addLine(to: end)
                    }
                }
            }
            // Composite once so crossings and the contrast keyline stay at 50%.
            context.opacity = DecorCanvasGridPolicy.overlayOpacity
            context.drawLayer { layer in
                layer.stroke(minor, with: .color(.black), lineWidth: 2)
                layer.stroke(major, with: .color(.black), lineWidth: 3)
                layer.stroke(minor, with: .color(.white), lineWidth: 1)
                layer.stroke(major, with: .color(color), lineWidth: 2)
            }
        }
    }
}

private struct VideoCanvasAdjustModeButton: View {
    let isEnabled: Bool
    let isActive: Bool
    var compact = false
    let onToggle: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: compact ? 4 : 6) {
                Image(systemName: "hand.draw.fill")
                    .font(.system(size: compact ? 12 : 13, weight: .bold))
                Text(appUILocalization.text(AppUIStrings.videoCanvasAdjustTitle))
                    .font(.system(size: compact ? 10 : 11, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, compact ? 8 : 10)
            .frame(
                height: VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(
                    compact: compact
                )
            )
            .background(backgroundColor)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                    .stroke(borderColor, lineWidth: 1)
            )
            .frame(
                height: VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(
                    compact: compact
                ),
                alignment: .leading
            )
            // Review A8: the slim visual keeps the flush baseline, but the
            // TOUCH target stays at the 44pt HIG minimum — the shape extends
            // past the frame without affecting layout.
            .contentShape(Rectangle().inset(by: -11))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1.0 : 0.42)
        .accessibilityIdentifier("button.video.canvas_adjust")
        .accessibilityLabel(appUILocalization.text(AppUIStrings.videoCanvasAdjustTitle))
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    private var foregroundColor: Color {
        isActive
            ? editorInterfaceSettings.palette.accentOnPrimary
            : editorInterfaceSettings.palette.primaryText.opacity(0.92)
    }

    private var backgroundColor: Color {
        isActive
            ? editorInterfaceSettings.palette.chromeChipActiveSurface
            : editorInterfaceSettings.palette.chromeChipSurface(darkBlackWash: 0.50)
    }

    private var borderColor: Color {
        isActive
            ? editorInterfaceSettings.palette.accentPrimary.opacity(0.92)
            : editorInterfaceSettings.palette.chromeControlBorder(darkBorderWash: 1)
    }
}

/// During adjustment the canvas guide is the exported frame. Video pixels
/// outside that frame remain visible for positioning, but are dimmed so the
/// owner can distinguish crop overflow without decoding a second preview.
private struct VideoCanvasOverflowDimmingOverlay: View {
    let guideRect: CGRect

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let visibleGuide = guideRect.intersection(bounds)
            guard !visibleGuide.isNull, visibleGuide.width > 0, visibleGuide.height > 0 else {
                context.fill(
                    Path(bounds),
                    with: .color(
                        Color.black.opacity(
                            VideoCanvasAdjustmentVisualContract.outsideGuideDimmingOpacity
                        )
                    )
                )
                return
            }
            var outside = Path()
            outside.addRect(bounds)
            outside.addRect(visibleGuide)
            context.fill(
                outside,
                with: .color(
                    Color.black.opacity(
                        VideoCanvasAdjustmentVisualContract.outsideGuideDimmingOpacity
                    )
                ),
                style: FillStyle(eoFill: true)
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct VideoCanvasGuideOverlay: View {
    let showsFillMovementGuides: Bool
    let showsAdjustmentGrid: Bool
    let frameBorderLineWidth: CGFloat
    // Owner O4: the axis that is currently centre-snapped turns its guide line
    // solid yellow; the other stays the resting blue dashed guide.
    var snappedHorizontal: Bool = false
    var snappedVertical: Bool = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack {
            if showsAdjustmentGrid {
                Canvas { context, size in
                    let spacing = VideoCanvasAdjustmentVisualContract.visualGridSpacing
                    guard spacing.isFinite, spacing > 0 else { return }
                    var grid = Path()
                    var x = spacing
                    while x < size.width {
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                        x += spacing
                    }
                    var y = spacing
                    while y < size.height {
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                        y += spacing
                    }
                    context.stroke(
                        grid,
                        with: .color(
                            editorInterfaceSettings.palette.accentPrimary.opacity(
                                VideoCanvasAdjustmentVisualContract.adjustmentGridOpacity
                            )
                        ),
                        lineWidth: VideoCanvasAdjustmentVisualContract.adjustmentGridLineWidth
                    )
                }
            }

            Rectangle()
                .strokeBorder(
                    editorInterfaceSettings.palette.accentPrimary.opacity(0.50),
                    lineWidth: frameBorderLineWidth
                )

            if showsFillMovementGuides {
                GeometryReader { proxy in
                    let midX = proxy.size.width / 2
                    let midY = proxy.size.height / 2
                    // Vertical centre line — indicates horizontal centring.
                    Path { path in
                        path.move(to: CGPoint(x: midX, y: 0))
                        path.addLine(to: CGPoint(x: midX, y: proxy.size.height))
                    }
                    .stroke(guideColor(snapped: snappedHorizontal), style: guideStyle(snapped: snappedHorizontal))
                    // Horizontal centre line — indicates vertical centring.
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: midY))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: midY))
                    }
                    .stroke(guideColor(snapped: snappedVertical), style: guideStyle(snapped: snappedVertical))
                }
            }
        }
    }

    private func guideColor(snapped: Bool) -> Color {
        snapped
            ? editorInterfaceSettings.palette.accentWarning.opacity(0.95)
            : editorInterfaceSettings.palette.accentPrimary.opacity(0.32)
    }

    private func guideStyle(snapped: Bool) -> StrokeStyle {
        snapped
            ? StrokeStyle(lineWidth: 1.5)
            : StrokeStyle(lineWidth: 1, dash: [5, 4])
    }
}

private struct VideoCanvasAdjustmentGestureLayer: View {
    let settings: VideoCanvasDisplaySettings
    let sourceSize: CGSize
    let containerRect: CGRect
    let isVideoLoaded: Bool
    let onPreview: (VideoCanvasDisplaySettings) -> Void
    let onCommit: (VideoCanvasDisplaySettings) -> Void
    let onCancel: (VideoCanvasDisplaySettings) -> Void
    @State private var liveSettings: VideoCanvasDisplaySettings
    @State private var canvasCenterSnap = VideoCanvasCenterSnapPolicy.Result(
        position: .zero,
        snappedHorizontal: false,
        snappedVertical: false
    )
    @State private var dragStartPosition: CGPoint?
    @State private var pinchStartScale: Double?
    @State private var dragEntrySettings: VideoCanvasDisplaySettings?
    @State private var pinchEntrySettings: VideoCanvasDisplaySettings?
    @State private var lastPreviewSettings: VideoCanvasDisplaySettings?
    @State private var lastSnapHapticTarget: VideoCanvasCenterSnapPolicy.HapticTarget?
    @GestureState private var isDragGestureActive = false
    @GestureState private var isPinchGestureActive = false
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.batchCaptionQueueDocumentLocked) private var isDocumentEditingBlocked

    init(
        settings: VideoCanvasDisplaySettings,
        sourceSize: CGSize,
        containerRect: CGRect,
        isVideoLoaded: Bool,
        onPreview: @escaping (VideoCanvasDisplaySettings) -> Void,
        onCommit: @escaping (VideoCanvasDisplaySettings) -> Void,
        onCancel: @escaping (VideoCanvasDisplaySettings) -> Void
    ) {
        self.settings = settings
        self.sourceSize = sourceSize
        self.containerRect = containerRect
        self.isVideoLoaded = isVideoLoaded
        self.onPreview = onPreview
        self.onCommit = onCommit
        self.onCancel = onCancel
        _liveSettings = State(initialValue: settings)
    }

    var body: some View {
        let activeGuideRect = guideRect(for: liveSettings)
        let activeContentRect = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: activeGuideRect,
            settings: liveSettings
        )
        let activeContentIsSmallerThanGuide = VideoCanvasDisplayLayout.contentIsSmallerThanContainer(
            contentRect: activeContentRect,
            containerRect: activeGuideRect
        )
        let activeContentOverflowsGuide = VideoCanvasDisplayLayout.contentOverflowsContainer(
            contentRect: activeContentRect,
            containerRect: activeGuideRect
        )

        return ZStack {
            if activeContentOverflowsGuide {
                VideoCanvasOverflowDimmingOverlay(guideRect: activeGuideRect)
            }
            if isVideoLoaded,
               activeGuideRect.width > 0,
               activeGuideRect.height > 0 {
                VideoCanvasGuideOverlay(
                    showsFillMovementGuides: liveSettings.fitMethod == .fill,
                    showsAdjustmentGrid: true,
                    frameBorderLineWidth: activeContentIsSmallerThanGuide
                        ? VideoCanvasAdjustmentVisualContract.reducedContentFrameBorderLineWidth
                        : VideoCanvasAdjustmentVisualContract.defaultFrameBorderLineWidth,
                    snappedHorizontal: canvasCenterSnap.snappedHorizontal,
                    snappedVertical: canvasCenterSnap.snappedVertical
                )
                .frame(width: activeGuideRect.width, height: activeGuideRect.height)
                .position(x: activeGuideRect.midX, y: activeGuideRect.midY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }

            Rectangle()
                .fill(Color.white.opacity(0.001))
                .contentShape(Rectangle())
        }
            .simultaneousGesture(pinchGesture)
            .gesture(dragGesture)
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("overlay.video.canvas_adjust")
            .accessibilityLabel(appUILocalization.text(AppUIStrings.videoCanvasAdjustTitle))
            .onChange(of: isDragGestureActive) { wasActive, isActive in
                guard wasActive, !isActive else { return }
                cancelDragIfNeeded()
            }
            .onChange(of: isPinchGestureActive) { wasActive, isActive in
                guard wasActive, !isActive else { return }
                cancelPinchIfNeeded()
            }
            .onChange(of: settings) { _, nextSettings in
                guard dragEntrySettings == nil, pinchEntrySettings == nil else {
                    return
                }
                liveSettings = nextSettings
            }
            .onChange(of: isDocumentEditingBlocked) { _, locked in
                guard locked else { return }
                cancelDragIfNeeded()
                cancelPinchIfNeeded()
            }
            .onDisappear {
                if let entrySettings = dragEntrySettings ?? pinchEntrySettings {
                    liveSettings = entrySettings
                    onCancel(entrySettings)
                }
                dragEntrySettings = nil
                pinchEntrySettings = nil
                PerformanceInteractionIntervalRecorder.shared.cancel(
                    .pinch,
                    source: "video_canvas_adjust_pinch"
                )
                PerformanceInteractionIntervalRecorder.shared.cancel(
                    .drag,
                    source: "video_canvas_adjust_drag"
                )
            }
    }

    private var pinchGesture: some Gesture {
        MagnificationGesture(minimumScaleDelta: 0.01)
            .updating($isPinchGestureActive) { _, isActive, _ in
                isActive = true
            }
            .onChanged { magnification in
                guard !isDocumentEditingBlocked else { return }
                if pinchStartScale == nil {
                    PerformanceInteractionIntervalRecorder.shared.begin(
                        .pinch,
                        source: "video_canvas_adjust_pinch"
                    )
                    pinchEntrySettings = liveSettings
                    pinchStartScale = liveSettings.linkedScale
                }
                let baseScale = pinchStartScale ?? liveSettings.linkedScale
                let next = updatedCustom {
                    $0.linkedScale = VideoCanvasDisplaySettings.clampedScale(baseScale * Double(magnification))
                }
                emitPreview(next)
            }
            .onEnded { magnification in
                guard !isDocumentEditingBlocked else {
                    cancelPinchIfNeeded()
                    return
                }
                defer {
                    PerformanceInteractionIntervalRecorder.shared.end(
                        .pinch,
                        source: "video_canvas_adjust_pinch"
                    )
                }
                let baseScale = pinchStartScale ?? liveSettings.linkedScale
                let next = updatedCustom {
                    $0.linkedScale = VideoCanvasDisplaySettings.clampedScale(baseScale * Double(magnification))
                }
                emitPreview(next, force: true)
                pinchStartScale = nil
                pinchEntrySettings = nil
                lastPreviewSettings = nil
                onCommit(next)
            }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isDragGestureActive) { _, isActive, _ in
                isActive = true
            }
            .onChanged { value in
                guard !isDocumentEditingBlocked else { return }
                if dragStartPosition == nil {
                    PerformanceInteractionIntervalRecorder.shared.begin(
                        .drag,
                        source: "video_canvas_adjust_drag"
                    )
                    dragEntrySettings = liveSettings
                    dragStartPosition = screenOffset(of: liveSettings)
                }
                let basePosition = dragStartPosition ?? screenOffset(of: liveSettings)
                let lockedAxis = axis(for: value.translation)
                let snap = snapResult(for: value.translation, from: basePosition, axis: lockedAxis)
                let next = updatedCustom { applyClampedPosition(snap.position, to: &$0) }
                updateSnapEngagement(snap)
                emitPreview(next)
            }
            .onEnded { value in
                guard !isDocumentEditingBlocked else {
                    cancelDragIfNeeded()
                    return
                }
                defer {
                    PerformanceInteractionIntervalRecorder.shared.end(
                        .drag,
                        source: "video_canvas_adjust_drag"
                    )
                }
                let basePosition = dragStartPosition ?? screenOffset(of: liveSettings)
                let lockedAxis = axis(for: value.translation)
                let snap = snapResult(for: value.translation, from: basePosition, axis: lockedAxis)
                let next = updatedCustom { applyClampedPosition(snap.position, to: &$0) }
                emitPreview(next, force: true)
                dragStartPosition = nil
                dragEntrySettings = nil
                lastPreviewSettings = nil
                lastSnapHapticTarget = nil
                clearSnapState()
                onCommit(next)
            }
    }

    private func cancelDragIfNeeded() {
        guard let entrySettings = dragEntrySettings else { return }
        dragEntrySettings = nil
        dragStartPosition = nil
        lastPreviewSettings = nil
        lastSnapHapticTarget = nil
        clearSnapState()
        PerformanceInteractionIntervalRecorder.shared.cancel(
            .drag,
            source: "video_canvas_adjust_drag"
        )
        onCancel(entrySettings)
    }

    private func cancelPinchIfNeeded() {
        guard let entrySettings = pinchEntrySettings else { return }
        pinchEntrySettings = nil
        pinchStartScale = nil
        lastPreviewSettings = nil
        PerformanceInteractionIntervalRecorder.shared.cancel(
            .pinch,
            source: "video_canvas_adjust_pinch"
        )
        onCancel(entrySettings)
    }

    /// Fires once for each distinct centre/grid detent. A continuous drag can
    /// move directly between snapped lines without passing through an unsnapped
    /// sample, so a boolean engagement flag would silently drop those ticks.
    private func updateSnapEngagement(_ snap: VideoCanvasCenterSnapPolicy.Result) {
        if let target = snap.hapticTarget,
           target != lastSnapHapticTarget {
            EditorHaptics.triggerLightFeedback()
        }
        lastSnapHapticTarget = snap.hapticTarget
        canvasCenterSnap = snap
    }

    private func updatedCustom(_ mutate: (inout VideoCanvasDisplaySettings) -> Void) -> VideoCanvasDisplaySettings {
        var next = liveSettings
        if next.fitMethod != .fill {
            next.fitMethod = .custom
        }
        mutate(&next)
        return next
    }

    private func emitPreview(_ next: VideoCanvasDisplaySettings, force: Bool = false) {
        guard force || VideoCanvasAdjustmentPreviewPolicy.shouldPublish(
            previous: lastPreviewSettings,
            next: next
        ) else { return }
        lastPreviewSettings = next
        liveSettings = next
        onPreview(next)
    }

    private func axis(for translation: CGSize) -> VideoCanvasAdjustmentDragAxis {
        _ = translation
        let activeGuideRect = guideRect(for: liveSettings)
        let currentRect = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: activeGuideRect,
            settings: liveSettings
        )
        let axes = VideoCanvasDisplayLayout.movableAxes(
            contentRect: currentRect,
            containerRect: activeGuideRect
        )
        let resolved: VideoCanvasAdjustmentDragAxis
        switch (axes.horizontal, axes.vertical) {
        case (true, false):
            resolved = .horizontal
        case (false, true):
            resolved = .vertical
        case (true, true):
            resolved = .both
        case (false, false):
            resolved = .none
        }
        return resolved
    }

    /// Moves every available axis under the finger, then applies centre/grid
    /// snapping independently to x and y.
    private func snapResult(
        for translation: CGSize,
        from basePosition: CGPoint,
        axis: VideoCanvasAdjustmentDragAxis
    ) -> VideoCanvasCenterSnapPolicy.Result {
        var candidate = basePosition
        switch axis {
        case .horizontal:
            candidate.x += translation.width
        case .vertical:
            candidate.y += translation.height
        case .both:
            candidate.x += translation.width
            candidate.y += translation.height
        case .none:
            break
        }
        return VideoCanvasCenterSnapPolicy.snap(candidate: candidate, axis: axis)
    }

    private func applyClampedPosition(
        _ position: CGPoint,
        to settings: inout VideoCanvasDisplaySettings
    ) {
        let clamped = VideoCanvasDisplayLayout.clampedSourcePosition(
            position,
            sourceSize: sourceSize,
            guideRect: guideRect(for: liveSettings),
            settings: settings
        )
        // CANVENC1201: the finger moves in on-screen points; the project
        // stores the canvas fraction that the export applies in pixels.
        let fraction = VideoCanvasDisplayLayout.positionFraction(
            offset: clamped,
            frameSize: guideRect(for: liveSettings).size
        )
        settings.positionX = VideoCanvasDisplaySettings.clampedPosition(Double(fraction.x))
        settings.positionY = VideoCanvasDisplaySettings.clampedPosition(Double(fraction.y))
    }

    /// The stored canvas fraction as an offset in this preview's guide points.
    private func screenOffset(of settings: VideoCanvasDisplaySettings) -> CGPoint {
        VideoCanvasDisplayLayout.positionOffset(
            settings: settings,
            frameSize: guideRect(for: settings).size
        )
    }

    private func guideRect(for settings: VideoCanvasDisplaySettings) -> CGRect {
        VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: containerRect,
            settings: settings
        )
    }

    private func clearSnapState() {
        canvasCenterSnap = VideoCanvasCenterSnapPolicy.Result(
            position: .zero,
            snappedHorizontal: false,
            snappedVertical: false
        )
    }
}
