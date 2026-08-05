import TaptionCoreEngine
import Testing
import UIKit
@testable import Taption

/// Owner (build 36 device): "영상 플레이어를 드래그하면 아직도 자막 에디터가
/// 스크롤된다."
///
/// The build-36 device log carries 125 `video_stage_drag_claimed` rows, and the
/// on-video drags read `claimed:false, reason:"outside_stage"` with exactly one
/// live stage. The point and the stage rect were both in window space — the
/// divergence was in TIME, not in space: `shouldReceive(touch:)` answered with
/// the touch-down point and claimed the stage, then `shouldBegin` asked again
/// with the recognizer's post-slop centroid, which a downward drag from the
/// stage's lower band has already carried past the stage edge. The stage pan
/// then failed and the subtitle editor's scroll view — which waits for exactly
/// that failure — resolved the same finger.
///
/// These tests pin the deciding point, the full-stage claim surface and the
/// self-identifying diagnostic.
///
/// The exclusion-zone and touch-type rules already have an owner suite in
/// `VolumeSliderInputExclusivityTests.swift`; this one covers the deciding
/// point, the armed-state cause and the diagnostic contract.
@MainActor
struct VideoSurfaceDragOwnershipClaimTests {
    /// The visible stage from the build-36 device log, in window space.
    private let deviceStage = CGRect(x: 684, y: 64, width: 647, height: 364)
    private let deviceTrailingExclusion: CGFloat = 50
    private let deviceBottomCornerExclusion: CGFloat = 42

    private func probe(
        forWindowPoint point: CGPoint,
        isEnabled: Bool = true
    ) -> VideoSurfaceDragOwnershipPolicy.StageProbe {
        VideoSurfaceDragOwnershipPolicy.StageProbe(
            localPoint: CGPoint(
                x: point.x - deviceStage.minX,
                y: point.y - deviceStage.minY
            ),
            bounds: CGRect(origin: .zero, size: deviceStage.size),
            isEnabled: isEnabled,
            trailingExclusionWidth: deviceTrailingExclusion,
            bottomCornerExclusionSize: deviceBottomCornerExclusion
        )
    }

    // MARK: - Deciding point

    @Test func claimUsesTheTouchDownPointWhileTheFingerIsDown() {
        let touchDown = CGPoint(x: 1_007, y: 420)
        let live = CGPoint(x: 1_007, y: 452)

        #expect(
            VideoSurfaceDragOwnershipPolicy.claimPointSource(
                hasTouchDownPoint: true,
                activeTouchCount: 1
            ) == .touchDown
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.claimPoint(
                touchDownWindowPoint: touchDown,
                liveWindowPoint: live,
                activeTouchCount: 1
            ) == touchDown
        )
    }

    /// An indirect scroll (trackpad two-finger swipe) never passes through
    /// `shouldReceive(touch:)`, so it must not inherit an earlier finger's
    /// begin point.
    @Test func indirectScrollKeepsTheRecognizerLivePoint() {
        let stale = CGPoint(x: 1_007, y: 200)
        let live = CGPoint(x: 300, y: 800)

        #expect(
            VideoSurfaceDragOwnershipPolicy.claimPointSource(
                hasTouchDownPoint: true,
                activeTouchCount: 0
            ) == .recognizerLive
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.claimPoint(
                touchDownWindowPoint: stale,
                liveWindowPoint: live,
                activeTouchCount: 0
            ) == live
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.claimPoint(
                touchDownWindowPoint: nil,
                liveWindowPoint: live,
                activeTouchCount: 1
            ) == live
        )
    }

    /// The exact device failure shape: begin inside the stage's bottom band,
    /// pull down, and the recognizer's live centroid is already outside by the
    /// time ownership is asked for.
    @Test func downwardDragFromTheStageBottomBandStaysOwnedAfterTheSlop() {
        let touchDown = CGPoint(x: deviceStage.midX, y: deviceStage.maxY - 8)
        let live = CGPoint(x: deviceStage.midX, y: deviceStage.maxY + 24)

        #expect(
            VideoSurfaceDragOwnershipPolicy.claimIndex(
                among: [probe(forWindowPoint: touchDown)]
            ) == 0
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.claimIndex(
                among: [probe(forWindowPoint: live)]
            ) == nil
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.refusal(
                among: [probe(forWindowPoint: live)]
            ) == .outsideStage
        )

        let decided = VideoSurfaceDragOwnershipPolicy.claimPoint(
            touchDownWindowPoint: touchDown,
            liveWindowPoint: live,
            activeTouchCount: 1
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.claimIndex(
                among: [probe(forWindowPoint: decided)]
            ) == 0
        )
    }

    // MARK: - Claim surface

    @Test func everyPointOnTheVisibleStageClaimsIncludingLetterbox() {
        let owned = [
            CGPoint(x: deviceStage.minX + 1, y: deviceStage.minY + 1),
            CGPoint(x: deviceStage.midX, y: deviceStage.minY + 2),
            CGPoint(x: deviceStage.minX + 4, y: deviceStage.midY),
            CGPoint(x: deviceStage.midX, y: deviceStage.maxY - 2),
            CGPoint(x: deviceStage.midX, y: deviceStage.midY)
        ]
        for point in owned {
            #expect(
                VideoSurfaceDragOwnershipPolicy.claimIndex(
                    among: [probe(forWindowPoint: point)]
                ) == 0,
                "\(point) must claim"
            )
        }
    }

    @Test func documentedControlZonesAndOffStagePointsDoNotClaim() {
        let refused = [
            CGPoint(x: deviceStage.maxX - 4, y: deviceStage.midY),
            CGPoint(x: deviceStage.minX + 4, y: deviceStage.maxY - 4),
            CGPoint(x: deviceStage.maxX - 4, y: deviceStage.maxY - 4),
            CGPoint(x: deviceStage.minX - 40, y: deviceStage.midY),
            CGPoint(x: deviceStage.midX, y: deviceStage.maxY + 40)
        ]
        for point in refused {
            #expect(
                VideoSurfaceDragOwnershipPolicy.claimIndex(
                    among: [probe(forWindowPoint: point)]
                ) == nil,
                "\(point) must not claim"
            )
        }
    }

    @Test func refusalNamesTheRuleThatAnswered() {
        #expect(VideoSurfaceDragOwnershipPolicy.refusal(among: []) == .noLiveStage)
        #expect(
            VideoSurfaceDragOwnershipPolicy.refusal(
                among: [probe(forWindowPoint: CGPoint(x: 100, y: 900))]
            ) == .outsideStage
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.refusal(
                among: [
                    probe(
                        forWindowPoint: CGPoint(x: deviceStage.midX, y: deviceStage.midY),
                        isEnabled: false
                    )
                ]
            ) == .disabledStage
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.refusal(
                among: [
                    probe(
                        forWindowPoint: CGPoint(
                            x: deviceStage.maxX - 4,
                            y: deviceStage.midY
                        )
                    )
                ]
            ) == .excludedControl
        )
    }

    /// The freshest live stage still wins across a layout-mode transition, so a
    /// stale coexisting instance cannot answer for the finger.
    @Test func freshestLiveStageAnswersWhenTwoInstancesCoexist() {
        let stale = VideoSurfaceDragOwnershipPolicy.StageProbe(
            localPoint: CGPoint(x: -600, y: 400),
            bounds: CGRect(x: 0, y: 0, width: 408, height: 230),
            isEnabled: true,
            trailingExclusionWidth: deviceTrailingExclusion,
            bottomCornerExclusionSize: deviceBottomCornerExclusion
        )
        let live = probe(
            forWindowPoint: CGPoint(x: deviceStage.midX, y: deviceStage.midY)
        )
        #expect(VideoSurfaceDragOwnershipPolicy.claimIndex(among: [stale, live]) == 1)
    }

    // MARK: - Armed state and its cause

    /// Owner scope addition 2026-08-04: the build-35 log showed the stage
    /// reporting `is_enabled:false` for several seconds and refusing a touch as
    /// `disabled_stage`. Every such interval in that log sits between
    /// `app_launched`/`editor_session_exited` and the next project open — no
    /// video was loaded, so the refusal was correct. These pin the rule and,
    /// with `enablement`, make the cause readable from one row.
    @Test func stageIsArmedOnlyWithALoadedVideoAndNoCanvasOverlay() {
        #expect(
            VideoSurfaceDragOwnershipPolicy.enablement(
                isVideoLoaded: true,
                isCanvasControlsPresented: false,
                isCanvasAdjustModeActive: false
            ) == .enabled
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.enablement(
                isVideoLoaded: false,
                isCanvasControlsPresented: false,
                isCanvasAdjustModeActive: false
            ) == .noVideoLoaded
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.enablement(
                isVideoLoaded: true,
                isCanvasControlsPresented: true,
                isCanvasAdjustModeActive: false
            ) == .canvasControlsPresented
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.enablement(
                isVideoLoaded: true,
                isCanvasControlsPresented: false,
                isCanvasAdjustModeActive: true
            ) == .canvasAdjustModeActive
        )
        // An unloaded video outranks any overlay, so the cause never reads as a
        // canvas overlay while there is nothing to drag.
        #expect(
            VideoSurfaceDragOwnershipPolicy.enablement(
                isVideoLoaded: false,
                isCanvasControlsPresented: true,
                isCanvasAdjustModeActive: true
            ) == .noVideoLoaded
        )
    }

    @Test func onlyTheArmedCauseCountsAsEnabled() {
        #expect(VideoSurfaceDragOwnershipPolicy.Enablement.enabled.isEnabled)
        for cause in [
            VideoSurfaceDragOwnershipPolicy.Enablement.noVideoLoaded,
            .canvasControlsPresented,
            .canvasAdjustModeActive
        ] {
            #expect(!cause.isEnabled, "\(cause.rawValue) must not arm the stage")
        }
    }

    /// A stage left disabled by a lifecycle interval must never answer for a
    /// finger that a live armed stage owns, no matter which one is fresher.
    @Test func aDisabledStageNeverStealsTheClaimFromAnArmedStage() {
        let point = CGPoint(x: deviceStage.midX, y: deviceStage.midY)
        let disabled = probe(forWindowPoint: point, isEnabled: false)
        let armed = probe(forWindowPoint: point)

        #expect(VideoSurfaceDragOwnershipPolicy.claimIndex(among: [disabled, armed]) == 1)
        #expect(VideoSurfaceDragOwnershipPolicy.claimIndex(among: [armed, disabled]) == 0)
        #expect(VideoSurfaceDragOwnershipPolicy.claimIndex(among: [disabled]) == nil)
        #expect(VideoSurfaceDragOwnershipPolicy.refusal(among: [disabled]) == .disabledStage)
    }

    // MARK: - Pan begin/end pairing

    /// Review finding: `onTouchBegan` and `onTouchEnded` were unpaired.
    /// `shouldReceive(touch:)` rewrote the pan claim for ANY new touch, so a
    /// second finger landing on the other coexisting stage mid-drag redirected
    /// the end callback and the stage that actually began the pan kept
    /// `isKeyboardPreservingTouchActive == true` forever — the next drag then
    /// silently skipped keyboard preservation.
    @Test func theRecordedPanOwnerAnswersEveryEnd() {
        let noStage: String? = nil

        // Normal end: begin and end are the same stage.
        #expect(
            VideoSurfaceDragOwnershipPolicy.panEndTarget(
                livePanOwner: "stage_a",
                currentClaim: "stage_a"
            ) == "stage_a"
        )
        // Second finger mid-pan: the claim moved to the other coexisting stage,
        // but the end must still reach the stage that received the begin.
        #expect(
            VideoSurfaceDragOwnershipPolicy.panEndTarget(
                livePanOwner: "stage_a",
                currentClaim: "stage_b"
            ) == "stage_a"
        )
        // The owner left the window mid-drag: the claim is already nil, and the
        // recorded owner still answers.
        #expect(
            VideoSurfaceDragOwnershipPolicy.panEndTarget(
                livePanOwner: "stage_a",
                currentClaim: noStage
            ) == "stage_a"
        )
        // A pan that ends without ever having begun is the one legitimate
        // unpaired case, so the live claim answers.
        #expect(
            VideoSurfaceDragOwnershipPolicy.panEndTarget(
                livePanOwner: noStage,
                currentClaim: "stage_b"
            ) == "stage_b"
        )
        #expect(
            VideoSurfaceDragOwnershipPolicy.panEndTarget(
                livePanOwner: noStage,
                currentClaim: noStage
            ) == nil
        )
    }

    @Test func aLivePanFreezesTheClaimAgainstEveryNewTouch() {
        #expect(
            VideoSurfaceDragOwnershipPolicy.allowsPanClaimReassignment(
                hasLivePanOwner: false
            )
        )
        #expect(
            !VideoSurfaceDragOwnershipPolicy.allowsPanClaimReassignment(
                hasLivePanOwner: true
            )
        )
    }

    /// A stage leaving the window mid-drag never reaches `.ended`, so its own
    /// unregister — and only its own — must force the paired end callback.
    @Test func onlyTheOwnersUnregisterForcesTheEndCallback() {
        let noStage: String? = nil
        #expect(
            VideoSurfaceDragOwnershipPolicy.forcesPanEndOnUnregister(
                livePanOwner: "stage_a",
                unregistering: "stage_a"
            )
        )
        #expect(
            !VideoSurfaceDragOwnershipPolicy.forcesPanEndOnUnregister(
                livePanOwner: "stage_a",
                unregistering: "stage_b"
            )
        )
        #expect(
            !VideoSurfaceDragOwnershipPolicy.forcesPanEndOnUnregister(
                livePanOwner: noStage,
                unregistering: "stage_a"
            )
        )
    }

    // MARK: - Implementation contract

    @Test func beginDecisionUsesTheRecordedTouchDownPointAndSelfIdentifyingLog() throws {
        let source = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")

        // The claim at begin time is answered with the recorded touch-down
        // point, not with the recognizer's post-slop centroid.
        #expect(source.contains("private var panTouchDownWindowPoint: CGPoint?"))
        #expect(source.contains("panTouchDownWindowPoint = windowPoint"))
        #expect(source.contains("VideoSurfaceDragOwnershipPolicy.claimPoint("))
        #expect(source.contains("touchDownWindowPoint: panTouchDownWindowPoint"))
        #expect(source.contains("activeTouchCount: recognizer.numberOfTouches"))
        // Fresh geometry, never a cached rect.
        #expect(source.contains("let stage = claimingStage(forWindowPoint: windowPoint)"))
        #expect(source.contains("localPoint: view.convert(windowPoint, from: window)"))

        // One line names both spaces, so a future mismatch self-identifies.
        for field in [
            #""begin_point_space": .string("window")"#,
            #""begin_point_source""#,
            #""stage_rect_space": .string("window")"#,
            #""stage_window_x""#,
            #""stage_local_point_x""#,
            #""window_width""#,
            #""owns_pan""#,
            #""stage_enablement""#,
            #""enablement""#
        ] {
            #expect(source.contains(field), "missing diagnostic field \(field)")
        }

        // The pan owner is recorded at `.began`, kept out of the claim path and
        // ended exactly once from wherever the gesture actually ended.
        #expect(source.contains("private weak var panOwnerStage: VideoSurfaceDragOwnershipProbeView?"))
        // The stage recorded at `.began` is the stage that receives the begin
        // callback. The two statements no longer have to be adjacent — the pan
        // owner is also published and the siblings are suspended between them —
        // but `owner` remains the single value both use.
        #expect(source.contains("let owner = claimedPanStage"))
        #expect(source.contains("panOwnerStage = owner"))
        #expect(source.contains("owner?.onTouchBegan()"))
        #expect(source.contains("VideoSurfaceDragOwnershipPolicy.allowsPanClaimReassignment("))
        #expect(source.contains("VideoSurfaceDragOwnershipPolicy.panEndTarget("))
        #expect(source.contains("VideoSurfaceDragOwnershipPolicy.forcesPanEndOnUnregister("))
        #expect(source.contains("endPanOwnership(phase: \"owner_unregistered\")"))
        // The claim path may no longer call the end callback directly: every end
        // goes through the one paired route.
        #expect(!source.contains("claimedPanStage?.onTouchEnded()"))
        #expect(!source.contains("claimedPanStage?.onTouchBegan()"))

        // The armed state has exactly one source, and the gate reads its cause.
        #expect(source.contains("VideoSurfaceDragOwnershipPolicy.enablement("))
        #expect(source.contains("isVideoLoaded: isVideoLoaded"))
        #expect(source.contains("isCanvasControlsPresented: isCanvasControlsPresented"))
        #expect(source.contains("isCanvasAdjustModeActive: isCanvasAdjustModeActive"))
        #expect(source.contains("var isOwnershipEnabled: Bool { ownershipEnablement.isEnabled }"))
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}

/// Owner (build 38, device): "비디오 플레이어 스크롤 동작시 자막에디터 스크롤 동작
/// 여전히 가능."
///
/// The build-38 session proves the claim path is healthy — both real on-video
/// drags were claimed at begin time and owned end to end, zero `should_begin_pan`
/// refusals in nine minutes — and proves nothing at all about the editor,
/// because the editor had no motion event. These pin the two rules that close
/// that gap: the bounded probe that makes the editor's motion measurable, and
/// the suspension that makes the owner's "not at all" absolute instead of
/// leaving it to the recognizer contest.
@MainActor
struct VideoStagePanEditorScrollSuppressionTests {
    // MARK: - Bounded leak probe

    @Test func probeAlwaysRecordsBothEdgesOfAMovementSession() {
        #expect(
            SubtitleEditorScrollLeakProbePolicy.phase(
                isMoving: true,
                wasMoving: false,
                now: 100,
                lastMovementRowAt: nil
            ) == .begin
        )
        #expect(
            SubtitleEditorScrollLeakProbePolicy.phase(
                isMoving: false,
                wasMoving: true,
                now: 100,
                lastMovementRowAt: 99.99
            ) == .end
        )
        // A settled scroll view that is not moving produces nothing at all, so
        // an idle editor cannot emit a single row.
        #expect(
            SubtitleEditorScrollLeakProbePolicy.phase(
                isMoving: false,
                wasMoving: false,
                now: 100,
                lastMovementRowAt: nil
            ) == nil
        )
    }

    @Test func probeSamplesAtMostOneMovementRowPerInterval() {
        let interval = SubtitleEditorScrollLeakProbePolicy.movementRowInterval
        #expect(interval == 0.25)

        // Inside the window: dropped, so a 120 Hz scroll cannot flood the log.
        #expect(
            SubtitleEditorScrollLeakProbePolicy.phase(
                isMoving: true,
                wasMoving: true,
                now: 100 + interval - 0.01,
                lastMovementRowAt: 100
            ) == nil
        )
        // At the boundary and beyond: one row.
        #expect(
            SubtitleEditorScrollLeakProbePolicy.phase(
                isMoving: true,
                wasMoving: true,
                now: 100 + interval,
                lastMovementRowAt: 100
            ) == .move
        )
        #expect(SubtitleEditorScrollLeakProbePolicy.emits(recordedRowCount: 0))
        #expect(
            !SubtitleEditorScrollLeakProbePolicy.emits(
                recordedRowCount: SubtitleEditorScrollLeakProbePolicy.sessionRowCap
            )
        )
    }

    /// Deceleration is user driven on purpose: "the editor was still coasting
    /// from an earlier editor flick" is a competing explanation the owner's
    /// report has to be able to separate from "a video-owned pan moved it".
    @Test func userDrivenCoversEveryPhysicalScrollPhase() {
        #expect(
            SubtitleEditorScrollLeakProbePolicy.isUserDriven(
                isTracking: false,
                isDragging: false,
                isDecelerating: true,
                isScrollbarDragging: false
            )
        )
        #expect(
            SubtitleEditorScrollLeakProbePolicy.isUserDriven(
                isTracking: false,
                isDragging: false,
                isDecelerating: false,
                isScrollbarDragging: true
            )
        )
        // A programmatic follow/seed moves the offset with every physical flag
        // clear, so it is never reported as the owner's leak.
        #expect(
            !SubtitleEditorScrollLeakProbePolicy.isUserDriven(
                isTracking: false,
                isDragging: false,
                isDecelerating: false,
                isScrollbarDragging: false
            )
        )
    }

    // MARK: - Suspension rule

    @Test func siblingScrollingIsSuspendedForExactlyTheOwnedPan() {
        #expect(
            !VideoStagePanScrollSuspensionPolicy.allowsSiblingScroll(
                hasLiveStagePanOwner: true
            )
        )
        #expect(
            VideoStagePanScrollSuspensionPolicy.allowsSiblingScroll(
                hasLiveStagePanOwner: false
            )
        )
        #expect(
            VideoStagePanScrollSuspensionPolicy.suspendsOnRegistration(
                hasLiveStagePanOwner: true
            )
        )
        #expect(
            !VideoStagePanScrollSuspensionPolicy.suspendsOnRegistration(
                hasLiveStagePanOwner: false
            )
        )
    }

    /// A two-finger swipe on the video failed the one-touch stage pan from
    /// `.possible` — before `shouldBegin` was ever asked, so it left no claim
    /// row and no ownership row — and the subtitle editor's scroll view, which
    /// takes one or two fingers, resolved it. The stage owns both counts.
    @Test func stagePanOwnsTwoFingerSwipesSoTheyCannotFailIntoTheEditor() throws {
        #expect(VideoStagePanScrollSuspensionPolicy.maximumOwnedTouchCount == 2)

        let source = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        #expect(
            source.contains(
                "recognizer.maximumNumberOfTouches =\n            VideoStagePanScrollSuspensionPolicy.maximumOwnedTouchCount"
            )
        )
        #expect(!source.contains("recognizer.maximumNumberOfTouches = 1"))
    }

    /// A coast already in flight is an animation `isScrollEnabled = false` does
    /// not necessarily cancel, and an editor coasting while the finger drives
    /// the video reads to the owner exactly like the leak.
    @Test func suspensionHaltsAnInFlightCoastAsWellAsNewTouches() throws {
        #expect(
            VideoStagePanScrollSuspensionPolicy.haltsDeceleration(isDecelerating: true)
        )
        #expect(
            !VideoStagePanScrollSuspensionPolicy.haltsDeceleration(isDecelerating: false)
        )

        let source = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        #expect(source.contains("VideoStagePanScrollSuspensionPolicy.haltsDeceleration("))
        #expect(
            source.contains(
                "scrollView.setContentOffset(scrollView.contentOffset, animated: false)"
            )
        )
    }

    /// A scroll view its own owner had already disabled must not become
    /// scrollable because a video drag ended.
    @Test func restoreReturnsTheRecordedValueNeverAHardCodedTrue() {
        #expect(
            !VideoStagePanScrollSuspensionPolicy.restoredScrollEnabled(recorded: false)
        )
        #expect(
            VideoStagePanScrollSuspensionPolicy.restoredScrollEnabled(recorded: true)
        )
        #expect(
            VideoStagePanScrollSuspensionPolicy.restoredScrollEnabled(recorded: nil)
        )
    }

    // MARK: - Published pan owner

    @Test func panOwnerStateIsSetAndClearedAsOneValue() {
        let state = VideoStagePanOwnershipState.shared
        let restore = state.panOwnerStageIdentifier
        defer { state.setPanOwner(restore) }

        state.setPanOwner(nil)
        #expect(!state.hasLivePanOwner)
        state.setPanOwner("BC53C5C7")
        #expect(state.hasLivePanOwner)
        #expect(state.panOwnerStageIdentifier == "BC53C5C7")
        state.setPanOwner(nil)
        #expect(!state.hasLivePanOwner)
        #expect(state.panOwnerStageIdentifier == nil)
    }

    // MARK: - Implementation contract

    @Test func ownedPanSuspendsAndRestoresSiblingScrollingThroughOnePairedRoute() throws {
        let source = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")

        // Published before the owner callback, so a main-actor reader inside it
        // already sees the pan as owned.
        #expect(
            source.contains(
                "VideoStagePanOwnershipState.shared.setPanOwner(owner?.stageIdentifier)"
            )
        )
        #expect(source.contains("let suspendedCount = suspendSiblingScrolling()"))
        // Every end route runs through `endPanOwnership`, so a drag that dies in
        // an unusual way cannot leave the editor unscrollable.
        #expect(source.contains("VideoStagePanOwnershipState.shared.setPanOwner(nil)"))
        #expect(source.contains("let restoredCount = restoreSiblingScrolling()"))
        #expect(source.contains(#""suspended_scroll_view_count""#))
        #expect(source.contains(#""restored_scroll_view_count""#))
        // The recorded value decides the restore, never a literal.
        #expect(
            source.contains(
                "VideoStagePanScrollSuspensionPolicy.restoredScrollEnabled("
            )
        )
        #expect(
            source.contains(
                ".suspendsOnRegistration(hasLiveStagePanOwner: panOwnerStage != nil)"
            )
        )
        // The failure requirement stays: suspension is the second line, not a
        // replacement for the recognizer contest.
        #expect(source.contains("scrollView.panGestureRecognizer.require(toFail: stagePan)"))
    }

    @Test func editorScrollDriverEmitsTheBoundedOwnershipProbe() throws {
        let source = try sourceText(
            "Taption/UI/Release/SubtitleEditorViewportAndScrollSupport.swift"
        )

        #expect(source.contains(#""subtitle_editor_scroll_offset_changed""#))
        for field in [
            #""offset_y""#,
            #""is_user_driven""#,
            #""active_video_pan""#,
            #""video_pan_stage_id""#,
            #""is_decelerating""#,
            #""is_scroll_enabled""#,
            #""phase""#
        ] {
            #expect(source.contains(field), "missing probe field \(field)")
        }
        // Bounded by the policy, not by an ad-hoc counter in the view layer.
        #expect(source.contains("SubtitleEditorScrollLeakProbePolicy.phase("))
        #expect(source.contains("SubtitleEditorScrollLeakProbePolicy.emits("))
        #expect(source.contains("SubtitleEditorScrollLeakProbePolicy.isUserDriven("))
        // The live pan owner is read on the same turn that moved the pixels.
        #expect(source.contains("VideoStagePanOwnershipState.shared"))
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
