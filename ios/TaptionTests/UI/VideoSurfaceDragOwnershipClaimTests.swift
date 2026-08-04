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
