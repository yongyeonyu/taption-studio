import TaptionCoreEngine
import Testing
import UIKit
@testable import Taption

/// Owner 668 input-leak contract: "볼륨 위젯을 움직이는데 자막에디터 스크롤이
/// 따라 움직이네? 이건 별개라서 움직이면 안된다."
///
/// Two defects made the leak possible and both are pinned here:
/// 1. The singleton window overlay was torn down by a stale slider instance's
///    `onDisappear` right after the live instance installed it (device log:
///    installed→uninstalled 24–128 ms apart on every layout-mode transition),
///    leaving the widget shieldless. Install/uninstall is now ownership-token
///    gated.
/// 2. The volume recognizers ran with `cancelsTouchesInView = false` and a
///    blanket `shouldRecognizeSimultaneouslyWith == true`, so the drag's
///    touches kept flowing into surfaces beneath/around the widget (timeline
///    scrub surfaces, the ㄴ handle's window pan, scroll views); a leaked
///    scrub then center-followed the subtitle editor. Volume gestures are now
///    exclusive.
///
/// The manager is a process singleton, so the suite is serialized and every
/// test vacates ownership on exit.
@MainActor
@Suite(.serialized)
struct VolumeSliderInputExclusivityTests {
    private func vacateSharedOverlay() {
        let manager = VolumeSliderWindowOverlayManager.shared
        if let owner = manager.ownerToken {
            manager.uninstall(owner: owner)
        }
    }

    private func installShared(
        owner: UUID,
        claimsOwnership: Bool = true,
        in window: UIWindow
    ) {
        VolumeSliderWindowOverlayManager.shared.install(
            frame: CGRect(x: 376, y: 73, width: 26, height: 148),
            currentVolume: 0.5,
            owner: owner,
            claimsOwnership: claimsOwnership,
            window: window
        )
    }

    private func overlayView(in window: UIWindow) -> UIView? {
        window.subviews.first {
            $0.accessibilityIdentifier == "VolumeSliderWindowOverlay"
        }
    }

    // MARK: - Exclusivity policy

    @Test func videoSurfaceOwnsEveryPanDirectionSoSubtitleScrollCannotInheritIt() {
        #expect(VideoSurfaceDragOwnershipPolicy.cancelsTouchesInView)
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: CGPoint(x: 0, y: 8),
                isEnabled: true
            )
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: CGPoint(x: 8, y: 0),
                isEnabled: true
            )
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: CGPoint(x: 8, y: 2),
                isEnabled: true
            )
        )
        #expect(
            !VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: CGPoint(x: 8, y: 8),
                isEnabled: false
            )
        )
    }

    @Test func volumeGesturePolicyIsExclusive() {
        #expect(VolumeSliderGestureExclusivityPolicy.cancelsTouchesInView)
        #expect(
            VolumeSliderGestureExclusivityPolicy.allowsSimultaneousRecognition(
                isOtherRecognizerOwnedByVolumeSlider: true
            )
        )
        #expect(
            !VolumeSliderGestureExclusivityPolicy.allowsSimultaneousRecognition(
                isOtherRecognizerOwnedByVolumeSlider: false
            )
        )
    }

    // MARK: - Window overlay ownership

    @Test func staleOwnerUninstallIsIgnoredAndCallbacksSurvive() {
        vacateSharedOverlay()
        defer { vacateSharedOverlay() }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1366, height: 1024))
        let manager = VolumeSliderWindowOverlayManager.shared
        let liveOwner = UUID()
        let staleOwner = UUID()

        installShared(owner: liveOwner, in: window)
        #expect(manager.isInstalled)
        #expect(manager.ownerToken == liveOwner)
        var receivedVolume: Float?
        manager.onVolumeChanged = { receivedVolume = $0 }

        manager.uninstall(owner: staleOwner)

        #expect(manager.isInstalled)
        #expect(manager.ownerToken == liveOwner)
        #expect(overlayView(in: window) != nil)
        manager.onVolumeChanged?(0.25)
        #expect(receivedVolume == 0.25)
    }

    @Test func currentOwnerUninstallTearsDownAndClearsCallbacks() {
        vacateSharedOverlay()
        defer { vacateSharedOverlay() }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1366, height: 1024))
        let manager = VolumeSliderWindowOverlayManager.shared
        let owner = UUID()

        installShared(owner: owner, in: window)
        manager.onVolumeChanged = { _ in }
        manager.uninstall(owner: owner)

        #expect(!manager.isInstalled)
        #expect(manager.ownerToken == nil)
        #expect(overlayView(in: window) == nil)
        #expect(manager.onVolumeChanged == nil)
    }

    @Test func incomingInstanceTakesOverAndOutgoingTeardownIsIgnored() {
        // The exact device-log sequence: incoming slider installs, outgoing
        // slider's onDisappear fires afterwards. The overlay must survive.
        vacateSharedOverlay()
        defer { vacateSharedOverlay() }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1366, height: 1024))
        let manager = VolumeSliderWindowOverlayManager.shared
        let outgoing = UUID()
        let incoming = UUID()

        installShared(owner: outgoing, in: window)
        installShared(owner: incoming, in: window)
        #expect(manager.ownerToken == incoming)

        manager.uninstall(owner: outgoing)

        #expect(manager.isInstalled)
        #expect(manager.ownerToken == incoming)
        #expect(overlayView(in: window) != nil)
    }

    @Test func nonClaimingRefreshCannotStealLiveOwnership() {
        vacateSharedOverlay()
        defer { vacateSharedOverlay() }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1366, height: 1024))
        let manager = VolumeSliderWindowOverlayManager.shared
        let liveOwner = UUID()
        let staleOwner = UUID()

        installShared(owner: liveOwner, in: window)
        installShared(owner: staleOwner, claimsOwnership: false, in: window)

        #expect(manager.ownerToken == liveOwner)
        #expect(manager.isInstalled)
    }

    @Test func nonClaimingRefreshHealsVacantOverlay() {
        // A raced teardown leaves the overlay vacant; the surviving slider's
        // next geometry refresh (claimsOwnership: false) must reinstall it.
        vacateSharedOverlay()
        defer { vacateSharedOverlay() }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1366, height: 1024))
        let manager = VolumeSliderWindowOverlayManager.shared
        let owner = UUID()

        installShared(owner: owner, claimsOwnership: false, in: window)

        #expect(manager.isInstalled)
        #expect(manager.ownerToken == owner)
        #expect(overlayView(in: window) != nil)
    }

    @Test func overlayPanCancelsTouchesAndRefusesForeignSimultaneity() throws {
        vacateSharedOverlay()
        defer { vacateSharedOverlay() }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1366, height: 1024))
        let manager = VolumeSliderWindowOverlayManager.shared

        installShared(owner: UUID(), in: window)
        let overlay = try #require(overlayView(in: window))
        let pan = try #require(
            overlay.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first
        )

        #expect(pan.cancelsTouchesInView)

        let foreignPan = UIPanGestureRecognizer()
        #expect(
            manager.gestureRecognizer(
                pan, shouldRecognizeSimultaneouslyWith: foreignPan
            ) == false
        )
        let siblingOnOverlay = UITapGestureRecognizer()
        overlay.addGestureRecognizer(siblingOnOverlay)
        #expect(
            manager.gestureRecognizer(
                pan, shouldRecognizeSimultaneouslyWith: siblingOnOverlay
            )
        )
    }

    // MARK: - Track view window gestures

    @Test func trackViewWindowGesturesAreExclusive() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1366, height: 1024))
        let trackView = VolumeSliderTrackUIView(
            frame: CGRect(x: 376, y: 73, width: 20, height: 162)
        )
        window.addSubview(trackView)
        defer { trackView.removeFromSuperview() }

        let pan = try #require(trackView.windowPanGR)
        let tap = try #require(trackView.windowTapGR)
        #expect(pan.cancelsTouchesInView)
        #expect(tap.cancelsTouchesInView)

        // Own siblings may recognize together; any foreign recognizer may not.
        #expect(
            trackView.gestureRecognizer(pan, shouldRecognizeSimultaneouslyWith: tap)
        )
        #expect(
            trackView.gestureRecognizer(tap, shouldRecognizeSimultaneouslyWith: pan)
        )
        let foreignPan = UIPanGestureRecognizer()
        #expect(
            trackView.gestureRecognizer(
                pan, shouldRecognizeSimultaneouslyWith: foreignPan
            ) == false
        )
    }
}

/// Owner regression contract: a one-finger drag that starts on the video stage
/// belongs to the video stage and must never scroll the neighbouring subtitle
/// editor. Interactive video chrome keeps its own input lanes.
struct VideoSurfaceDragOwnershipPolicyTests {
    @Test func videoPanIsExclusiveInEveryDirection() {
        #expect(VideoSurfaceDragOwnershipPolicy.cancelsTouchesInView)
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: CGPoint(x: 2, y: 18),
                isEnabled: true
            )
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: CGPoint(x: 18, y: 2),
                isEnabled: true
            )
        )
        #expect(
            !VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: CGPoint(x: 0, y: 18),
                isEnabled: false
            )
        )
    }

    @Test func videoPanStartPointExcludesVolumeAndResizeHandles() {
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 300)
        let owns: (CGPoint) -> Bool = { point in
            VideoSurfaceDragOwnershipPolicy.ownsStartPoint(
                point,
                in: bounds,
                trailingExclusionWidth: 60,
                bottomCornerExclusionSize: 44
            )
        }

        #expect(owns(CGPoint(x: 250, y: 150)))
        #expect(!owns(CGPoint(x: 470, y: 150)))
        #expect(!owns(CGPoint(x: 20, y: 280)))
        #expect(
            !VideoSurfaceDragOwnershipPolicy.ownsStartPoint(
                CGPoint(x: 470, y: 280),
                in: bounds,
                trailingExclusionWidth: 0,
                bottomCornerExclusionSize: 44
            )
        )
        #expect(!owns(CGPoint(x: -1, y: 150)))
    }

    /// Owner 2026-08-04: "비디오 플레이어를 아래로 스크롤하듯이 드래그하면
    /// 자막에디터가 스크롤 됨." A mouse/trackpad press-and-drag arrives as an
    /// `.indirectPointer` touch, which the stage recognizer refused, so the
    /// sibling subtitle editor's scroll view resolved the same drag.
    @Test func videoPanOwnsFingerAndPointerDragButNotPencil() {
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsTouchType(
                .direct, isTapCandidate: false
            )
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsTouchType(
                .indirectPointer, isTapCandidate: false
            )
        )
        #expect(
            !VideoSurfaceDragOwnershipPolicy.ownsTouchType(
                .pencil, isTapCandidate: false
            )
        )
        // The playback tap stays finger-only: a pointer click keeps whatever
        // behavior it already had.
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsTouchType(
                .direct, isTapCandidate: true
            )
        )
        #expect(
            !VideoSurfaceDragOwnershipPolicy.ownsTouchType(
                .indirectPointer, isTapCandidate: true
            )
        )
    }

    /// The install-time `require(toFail:)` walk is a snapshot. The subtitle
    /// editor's backing scroll view is rebuilt by SwiftUI while the panel is
    /// live, so the refusal must also be decided per recognizer pair.
    @MainActor
    @Test func everyListScrollViewMustWaitForTheStagePan() {
        let scrollView = UIScrollView()
        #expect(
            VideoSurfaceDragOwnershipPolicy.stagePanMustBeRequiredToFail(
                by: scrollView.panGestureRecognizer
            )
        )

        let textView = UITextView()
        #expect(
            !VideoSurfaceDragOwnershipPolicy.stagePanMustBeRequiredToFail(
                by: textView.panGestureRecognizer
            )
        )

        let plainView = UIView()
        let plainPan = UIPanGestureRecognizer()
        plainView.addGestureRecognizer(plainPan)
        #expect(
            !VideoSurfaceDragOwnershipPolicy.stagePanMustBeRequiredToFail(
                by: plainPan
            )
        )

        let scrollTap = UITapGestureRecognizer()
        scrollView.addGestureRecognizer(scrollTap)
        #expect(
            !VideoSurfaceDragOwnershipPolicy.stagePanMustBeRequiredToFail(
                by: scrollTap
            )
        )

        let detachedPan = UIPanGestureRecognizer()
        #expect(
            !VideoSurfaceDragOwnershipPolicy.stagePanMustBeRequiredToFail(
                by: detachedPan
            )
        )
    }

    /// The policy is only load-bearing if the stage recognizer's delegate asks
    /// it. The manager is file-private, so pin the wiring at the source seam.
    @Test func stageRecognizerDelegateAsksTheRefusalPolicy() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UI/Release/VideoPlayerPanelView.swift"
                ),
            encoding: .utf8
        )

        #expect(source.contains("shouldBeRequiredToFailBy otherGestureRecognizer"))
        #expect(
            source.contains(
                "VideoSurfaceDragOwnershipPolicy.stagePanMustBeRequiredToFail("
            )
        )
        #expect(source.contains("VideoSurfaceDragOwnershipPolicy.ownsTouchType("))
        #expect(!source.contains("guard touch.type == .direct,"))
    }

    /// Owner build 30 follow-up: "비디오 위젯 위에서 스크롤하면 여전히
    /// 자막에디터가 스크롤된다." A trackpad two-finger scroll is a `.scroll`
    /// `UIEvent` with no `UITouch`, so both touch gates were bypassed and the
    /// stage pan was never a candidate for it.
    @Test func videoStageEntersTheIndirectScrollContest() {
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownedScrollTypesMask
                .contains(.continuous)
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownedScrollTypesMask
                .contains(.discrete)
        )
        #expect(VideoSurfaceDragOwnershipPolicy.ownedScrollTypesMask == .all)
    }

    @Test func stageTakesScrollEventsOnlyAsAnEnabledPanCandidate() {
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsEvent(
                ofType: .scroll, isPanCandidate: true, isEnabled: true
            )
        )
        // Canvas controls / adjust mode own the stage instead.
        #expect(
            !VideoSurfaceDragOwnershipPolicy.ownsEvent(
                ofType: .scroll, isPanCandidate: true, isEnabled: false
            )
        )
        // The playback tap must never consume a scroll.
        #expect(
            !VideoSurfaceDragOwnershipPolicy.ownsEvent(
                ofType: .scroll, isPanCandidate: false, isEnabled: true
            )
        )
    }

    /// This callback runs before `shouldReceive(touch:)`, so refusing a touch
    /// or press event here would drop the whole physical gesture — including
    /// the finger and pointer drags already proven to be owned.
    @Test func eventGateNeverSwallowsTouchOrPressEvents() {
        for eventType: UIEvent.EventType in [.touches, .presses, .hover, .motion] {
            #expect(
                VideoSurfaceDragOwnershipPolicy.ownsEvent(
                    ofType: eventType, isPanCandidate: false, isEnabled: false
                )
            )
            #expect(
                VideoSurfaceDragOwnershipPolicy.ownsEvent(
                    ofType: eventType, isPanCandidate: true, isEnabled: true
                )
            )
        }
    }

    // MARK: - Live-stage claim (owner 2026-08-04, 3rd report)

    /// Two `VideoPlayerPanelView` instances coexist across every layout-mode
    /// transition — build 34's device log shows the ownership stage frame
    /// flipping between `(596,66,428×411)` and `(0,32,408×230)` while the stage
    /// pan never once reached `began`, and every editor scroll write in that
    /// session came from the timeline-trackpad center-follow instead. The gate
    /// answered from ONE bound stage, so the finger on the other stage fell
    /// through to the sibling subtitle editor's scroll view.
    private func stage(
        touchAt point: CGPoint,
        frame: CGRect,
        isEnabled: Bool = true,
        trailingExclusionWidth: CGFloat = 50,
        bottomCornerExclusionSize: CGFloat = 44
    ) -> VideoSurfaceDragOwnershipPolicy.StageProbe {
        VideoSurfaceDragOwnershipPolicy.StageProbe(
            localPoint: CGPoint(x: point.x - frame.minX, y: point.y - frame.minY),
            bounds: CGRect(origin: .zero, size: frame.size),
            isEnabled: isEnabled,
            trailingExclusionWidth: trailingExclusionWidth,
            bottomCornerExclusionSize: bottomCornerExclusionSize
        )
    }

    private static let keyboardEditStageFrame =
        CGRect(x: 0, y: 32, width: 408, height: 230)
    private static let normalStageFrame =
        CGRect(x: 596, y: 66, width: 428, height: 411)

    @Test func verticalDragOnVideoCenterIsClaimedWhileASecondStageIsLive() {
        let touch = CGPoint(x: 810, y: 270) // centre of the visible stage
        let staleStage = stage(
            touchAt: touch,
            frame: Self.keyboardEditStageFrame
        )
        let visibleStage = stage(
            touchAt: touch,
            frame: Self.normalStageFrame
        )

        // The bound-stage regression: asking only the other instance refuses
        // the touch, which is exactly what handed the drag to the editor.
        #expect(VideoSurfaceDragOwnershipPolicy.claimIndex(among: [staleStage]) == nil)
        #expect(
            VideoSurfaceDragOwnershipPolicy.claimIndex(
                among: [staleStage, visibleStage]
            ) == 1
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.claimIndex(
                among: [visibleStage, staleStage]
            ) == 0
        )
    }

    /// The stage container is the owned surface, not the `AVPlayerLayer`: a
    /// drag that begins on a letterbox bar is still a drag on the video player.
    @Test func letterboxAreaInsideTheStageIsClaimed() {
        let frame = Self.normalStageFrame
        let topBar = CGPoint(x: frame.midX, y: frame.minY + 4)
        let bottomBar = CGPoint(x: frame.midX, y: frame.maxY - 4)
        let leadingBar = CGPoint(x: frame.minX + 2, y: frame.midY)

        for point in [topBar, bottomBar, leadingBar] {
            #expect(
                VideoSurfaceDragOwnershipPolicy.claimIndex(
                    among: [stage(touchAt: point, frame: frame)]
                ) == 0
            )
        }
    }

    /// A flick is decided before any translation has accumulated, so the begin
    /// gate falls back to velocity.
    @Test func fastFlickIsOwnedBeforeTranslationAccumulates() {
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: CGPoint(x: 0, y: 2_400),
                isEnabled: true
            )
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: CGPoint(x: -1_800, y: 12),
                isEnabled: true
            )
        )
        #expect(
            !VideoSurfaceDragOwnershipPolicy.ownsPan(
                translation: .zero,
                isEnabled: true
            )
        )
    }

    /// Control case: a drag that begins on the subtitle editor must scroll it.
    @Test func editorOriginDragIsNeverClaimed() {
        let editorTouch = CGPoint(x: 300, y: 700)
        let stages = [
            stage(touchAt: editorTouch, frame: Self.normalStageFrame),
            stage(touchAt: editorTouch, frame: Self.keyboardEditStageFrame)
        ]

        #expect(VideoSurfaceDragOwnershipPolicy.claimIndex(among: stages) == nil)
        #expect(
            VideoSurfaceDragOwnershipPolicy.refusal(among: stages)
                == .outsideStage
        )
    }

    @Test func refusalNamesTheRuleThatAnsweredForDeviceProof() {
        let frame = Self.normalStageFrame
        #expect(
            VideoSurfaceDragOwnershipPolicy.refusal(among: []) == .noLiveStage
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.refusal(
                among: [
                    stage(
                        touchAt: CGPoint(x: frame.midX, y: frame.midY),
                        frame: frame,
                        isEnabled: false
                    )
                ]
            ) == .disabledStage
        )
        // Volume column: the slider keeps its own input lane.
        #expect(
            VideoSurfaceDragOwnershipPolicy.refusal(
                among: [
                    stage(
                        touchAt: CGPoint(x: frame.maxX - 10, y: frame.midY),
                        frame: frame
                    )
                ]
            ) == .excludedControl
        )
    }

    // MARK: - Receive/cancel contract (backlog #43, owner 2026-08-05)

    /// Measured stage geometry, `gap-probe-plus.jsonl` (iPad, landscape normal,
    /// window 1376×1032): `video_surface_drag_ownership_geometry_updated`
    /// reported `(689,64,652×367)`, `enablement:enabled`, `live_stage_count:1`.
    private static let measuredStageFrame =
        CGRect(x: 689, y: 64, width: 652, height: 367)

    /// Backlog #43: both window recognizers run with
    /// `cancelsTouchesInView = true`, so a touch they RECEIVE reaches its own
    /// view as `touchesBegan -> touchesCancelled` and can never complete a raw
    /// touch action. "Which touches do they receive" is therefore the exact
    /// blast radius of that cancellation, and the delegate's stage claim — not
    /// the touch type, and not the recognizer's own state — is what bounds it.
    ///
    /// Every raw-touch surface in the app sits outside the claimed stage area.
    /// The first point is the measurement that once blamed these recognizers for
    /// the dead silence "+": in the same session `should_receive_touch` answered
    /// `claimed:false reason:outside_stage` for window `(1142,595)`.
    @Test func windowCancellationCannotReachARawTouchSurfaceOutsideTheStage() {
        let frame = Self.measuredStageFrame
        let rawTouchSurfacePoints: [CGPoint] = [
            CGPoint(x: 1_142, y: 595),  // TimelineSilenceAddTouchOverlayView "+"
            CGPoint(x: 688, y: 900),    // TimelineTrackpadTouchSurface widget
            CGPoint(x: 400, y: 520),    // TimelineViewportCanvas.TouchView
            CGPoint(x: 300, y: 300)     // SubtitleEditorScrubTranscriptHostView
        ]

        for point in rawTouchSurfacePoints {
            let probes = [stage(touchAt: point, frame: frame)]
            #expect(VideoSurfaceDragOwnershipPolicy.claimIndex(among: probes) == nil)
            #expect(
                VideoSurfaceDragOwnershipPolicy.refusal(among: probes)
                    == .outsideStage
            )
        }

        // The touch TYPE never saves them: the playback tap accepts every
        // finger, so the claim is the only gate keeping it off these surfaces.
        #expect(
            VideoSurfaceDragOwnershipPolicy.ownsTouchType(
                .direct, isTapCandidate: true
            )
        )

        // Positive control: the stage itself is still owned, or the drag
        // ownership this cancellation exists for would be gone.
        #expect(
            VideoSurfaceDragOwnershipPolicy.claimIndex(
                among: [
                    stage(
                        touchAt: CGPoint(x: frame.midX, y: frame.midY),
                        frame: frame
                    )
                ]
            ) == 0
        )
    }

    /// The two raw-touch surfaces that DO overlap the stage rectangle keep their
    /// own input through the claim exclusions, not through luck: the volume
    /// track's window gestures own the trailing column, and the landscape
    /// editing "ㄴ" resize hit view owns the bottom corners.
    @Test func inStageRawTouchSurfacesAreRefusedByTheClaimExclusions() {
        let frame = Self.measuredStageFrame
        let volumeColumn = CGPoint(x: frame.maxX - 12, y: frame.midY)
        let bottomLeftResizeCorner = CGPoint(x: frame.minX + 10, y: frame.maxY - 10)
        let bottomRightResizeCorner = CGPoint(x: frame.maxX - 10, y: frame.maxY - 10)

        for point in [volumeColumn, bottomLeftResizeCorner, bottomRightResizeCorner] {
            let probes = [stage(touchAt: point, frame: frame)]
            #expect(VideoSurfaceDragOwnershipPolicy.claimIndex(among: probes) == nil)
            #expect(
                VideoSurfaceDragOwnershipPolicy.refusal(among: probes)
                    == .excludedControl
            )
        }

        // Home (no project open) is the third bound: the touch widget drives the
        // 최근 프로젝트 list there, and an unloaded video disarms every claim.
        let homeProbes = [
            stage(
                touchAt: CGPoint(x: frame.midX, y: frame.midY),
                frame: frame,
                isEnabled: VideoSurfaceDragOwnershipPolicy.enablement(
                    isVideoLoaded: false,
                    isCanvasControlsPresented: false,
                    isCanvasAdjustModeActive: false
                ).isEnabled
            )
        ]
        #expect(VideoSurfaceDragOwnershipPolicy.claimIndex(among: homeProbes) == nil)
    }

    /// The contract is only load-bearing if both recognizers read the same
    /// cancellation rule AND the delegate still refuses an unclaimed touch.
    /// Widening either half re-opens window-wide touch cancellation.
    @Test func bothWindowRecognizersPairCancellationWithTheStageClaim() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UI/Release/VideoPlayerPanelView.swift"
                ),
            encoding: .utf8
        )

        // One rule, both recognizers: the pan install, the tap install and the
        // policy declaration.
        let ruleReferences = source.components(
            separatedBy: "VideoSurfaceDragOwnershipPolicy.cancelsTouchesInView"
        ).count - 1
        #expect(ruleReferences >= 2)
        #expect(!source.contains("tapRecognizer.cancelsTouchesInView = true"))
        #expect(VideoSurfaceDragOwnershipPolicy.cancelsTouchesInView)

        // The bounding half: no touch is received without a live enabled stage
        // claiming its window point.
        #expect(source.contains("shouldReceive touch: UITouch"))
        #expect(
            source.contains("let stage = claimingStage(forWindowPoint: windowPoint)")
        )
        #expect(source.contains("guard let stage else { return false }"))
    }

    /// A disabled stage (canvas controls / adjust mode own the surface) must
    /// not shadow a live sibling stage that does own the touch.
    @Test func disabledStageDoesNotShadowTheLiveOne() {
        let frame = Self.normalStageFrame
        let touch = CGPoint(x: frame.midX, y: frame.midY)
        #expect(
            VideoSurfaceDragOwnershipPolicy.claimIndex(
                among: [
                    stage(touchAt: touch, frame: frame, isEnabled: false),
                    stage(touchAt: touch, frame: frame)
                ]
            ) == 1
        )
    }

    /// The registry is only load-bearing if the manager asks it for every gate.
    @Test func stageGateAsksEveryLiveStageAndProvesItOnDevice() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UI/Release/VideoPlayerPanelView.swift"
                ),
            encoding: .utf8
        )

        #expect(source.contains("VideoSurfaceDragOwnershipPolicy.claimIndex("))
        #expect(source.contains("VideoSurfaceDragOwnershipPolicy.refusal("))
        #expect(source.contains("private let liveStages = NSHashTable<"))
        #expect(source.contains("func claimingStage("))
        #expect(source.contains("video_stage_drag_claimed"))
        // The single-bound-stage gate is what handed the drag to the editor.
        #expect(!source.contains("ownerView.convert(windowPoint, from: window)"))
        #expect(!source.contains("func uninstall(owner: UUID)"))
    }

    @Test func stageRecognizerWiresTheScrollMaskAndEventGate() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UI/Release/VideoPlayerPanelView.swift"
                ),
            encoding: .utf8
        )

        #expect(source.contains("recognizer.allowedScrollTypesMask ="))
        #expect(
            source.contains(
                "VideoSurfaceDragOwnershipPolicy.ownedScrollTypesMask"
            )
        )
        #expect(source.contains("shouldReceive event: UIEvent"))
        #expect(source.contains("VideoSurfaceDragOwnershipPolicy.ownsEvent("))
    }
}
