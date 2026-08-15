import Foundation
import Testing
@testable import Taption

/// Owner build 663 live regression: every clip cut was merged back 1.4–2.2 s
/// later by `playhead_slice_handle_clip_boundary_delete` at the same
/// `boundary_frame`, with the owner's real timeline pan starting only AFTER the
/// join. Two independent defenses are pinned here.
struct NLEClipCutBoundaryDeleteArmingPolicyTests {
    // MARK: - Defense ①: clear tap only

    @Test func stationaryTouchStillCommitsTheMerge() {
        #expect(
            !NLEClipCutBoundaryDeleteArmingPolicy.cancelsActivationForTranslation(
                dx: 0,
                dy: 0
            )
        )
        #expect(!NLEClipCutBoundaryDeleteArmingPolicy.cancelsActivation(travel: 0))
        // A wobbly finger inside the 26 pt ✕ is still a tap.
        #expect(!NLEClipCutBoundaryDeleteArmingPolicy.cancelsActivation(travel: 6))
    }

    @Test func touchThatBecomesADragCancelsTheMerge() {
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.cancelsActivationForTranslation(
                dx: 14,
                dy: 0
            )
        )
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.cancelsActivationForTranslation(
                dx: 0,
                dy: -18
            )
        )
        #expect(NLEClipCutBoundaryDeleteArmingPolicy.cancelsActivation(travel: 40))
    }

    @Test func nonFiniteTravelNeverCancels() {
        #expect(
            !NLEClipCutBoundaryDeleteArmingPolicy.cancelsActivationForTranslation(
                dx: .nan,
                dy: .infinity
            )
        )
        #expect(!NLEClipCutBoundaryDeleteArmingPolicy.cancelsActivation(travel: .nan))
    }

    // MARK: - Defense ②: post-cut grace

    @Test func freshlyCreatedSeamIsDisarmedForTheGraceWindow() {
        let created: TimeInterval = 1_000
        #expect(
            !NLEClipCutBoundaryDeleteArmingPolicy.isDeleteArmed(
                seamFrame: 47_880,
                lastCreatedSeamFrame: 47_880,
                lastCreatedAt: created,
                now: created + 0.01
            )
        )
        // Device pattern: the join fired 1.4–2.2 s after the cut. That is past
        // the grace window on purpose — the grace only blocks the immediate
        // reflex touch; the tap guard covers the rest.
        #expect(
            !NLEClipCutBoundaryDeleteArmingPolicy.isDeleteArmed(
                seamFrame: 47_880,
                lastCreatedSeamFrame: 47_880,
                lastCreatedAt: created,
                now: created + 0.74
            )
        )
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.isDeleteArmed(
                seamFrame: 47_880,
                lastCreatedSeamFrame: 47_880,
                lastCreatedAt: created,
                now: created + NLEClipCutBoundaryDeleteArmingPolicy.postCutGraceInterval
            )
        )
    }

    @Test func otherSeamsStayArmedDuringTheGrace() {
        let created: TimeInterval = 1_000
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.isDeleteArmed(
                seamFrame: 48_119,
                lastCreatedSeamFrame: 47_880,
                lastCreatedAt: created,
                now: created + 0.1
            )
        )
    }

    @Test func missingOrUnusableClockFailsOpen() {
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.isDeleteArmed(
                seamFrame: 47_880,
                lastCreatedSeamFrame: nil,
                lastCreatedAt: nil,
                now: 1_000
            )
        )
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.isDeleteArmed(
                seamFrame: 47_880,
                lastCreatedSeamFrame: 47_880,
                lastCreatedAt: .nan,
                now: 1_000
            )
        )
        // A clock that went backwards must not disarm the control forever.
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.isDeleteArmed(
                seamFrame: 47_880,
                lastCreatedSeamFrame: 47_880,
                lastCreatedAt: 1_000,
                now: 999
            )
        )
    }

    @Test func remainingGraceReportsOnlyWhileDisarmed() {
        let created: TimeInterval = 1_000
        let remaining = NLEClipCutBoundaryDeleteArmingPolicy.remainingGrace(
            seamFrame: 47_880,
            lastCreatedSeamFrame: 47_880,
            lastCreatedAt: created,
            now: created + 0.25
        )
        #expect(remaining != nil)
        #expect(abs((remaining ?? 0) - 0.5) < 0.0001)
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.remainingGrace(
                seamFrame: 47_880,
                lastCreatedSeamFrame: 47_880,
                lastCreatedAt: created,
                now: created + 5
            ) == nil
        )
    }

    // MARK: - Defense ③: diagnostics

    @Test func millisecondsSinceCutMatchesTheDeviceLogUnit() {
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.millisecondsSinceCut(
                lastCreatedAt: 1_000,
                now: 1_002.016
            ) == 2_016
        )
        #expect(
            NLEClipCutBoundaryDeleteArmingPolicy.millisecondsSinceCut(
                lastCreatedAt: nil,
                now: 1_000
            ) == -1
        )
    }

    // MARK: - Wiring pins (mutation-detectable)

    @Test func splitRecordsTheCreatedSeamAndJoinLogsTheActivation() throws {
        let splitSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+NLEClipSplitting.swift"
        )
        #expect(
            splitSource.contains(
                "NLEClipCutBoundaryDeleteArmingStore.shared.noteCutCreated("
            )
        )
        #expect(splitSource.contains("seamFrame: result.splitFrame"))

        let joinSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+NLEClipJoining.swift"
        )
        #expect(joinSource.contains("\"activation_gesture\""))
        #expect(joinSource.contains("\"activation_ms_since_cut\""))
        #expect(joinSource.contains("\"post_cut_grace_active\""))
        #expect(joinSource.contains("consumeActivationRecord()"))
    }

    @Test func deleteControlActivationIsTapGatedAndGraceGated() throws {
        let stripSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        #expect(stripSource.contains("consumeTrackingTravel()"))
        #expect(stripSource.contains(".cancelsActivation(travel: peakTravel)"))
        #expect(stripSource.contains("guard !cancelledByDrag else {"))
        #expect(stripSource.contains("guard store.isDeleteArmed(seamFrame: seamFrame) else {"))
        #expect(stripSource.contains("nle_clip_cut_boundary_delete_ignored"))
        #expect(stripSource.contains("override func point(inside point: CGPoint, with event: UIEvent?) -> Bool"))
        #expect(stripSource.contains("override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool"))
    }

    @Test func playheadPriorityCopySkipsTheJustCreatedSeam() throws {
        let overlaySource = try sourceText(
            "Taption/UI/Release/TimelinePlayheadOverlayComponents.swift"
        )
        let targetsSource = try sourceSlice(
            in: overlaySource,
            from: "private func cutBoundaryDeletePriorityTargets(",
            to: "/// Anchor for the "
        )
        #expect(
            targetsSource.contains(
                "guard NLEClipCutBoundaryDeleteArmingStore.shared.isDeleteArmed("
            )
        )
        // The exclusion hole in the playhead handle is derived from the same
        // list, so a disarmed seam also stops carving the handle's touch shape.
        #expect(
            overlaySource.contains(
                "touchExclusionRects: priorityBoundaryTargets.map(\\.exclusionRect)"
            )
        )
    }

    /// Device log 2026-08-11: the real seam was frame 13,084 while a slow
    /// scrub moved the playhead 13,082 -> 13,123 -> 13,034. The canonical clip
    /// strip ✕ must remain at 13,084; its playhead-overlay copy is valid only
    /// for the exact-frame overlap.
    @Test func playheadPriorityCopyPaintsOnlyAtTheExactSeamFrame() throws {
        #expect(
            NLEClipCutBoundaryPriorityVisualPolicy.showsPriorityCopy(
                seamFrame: 13_084,
                playheadFrame: 13_084
            )
        )
        for nearbyFrame in [13_082, 13_123, 13_034] {
            #expect(
                !NLEClipCutBoundaryPriorityVisualPolicy.showsPriorityCopy(
                    seamFrame: 13_084,
                    playheadFrame: nearbyFrame
                )
            )
        }

        let overlaySource = try sourceText(
            "Taption/UI/Release/TimelinePlayheadOverlayComponents.swift"
        )
        #expect(overlaySource.contains("ForEach(priorityBoundaryVisualTargets)"))
        // The wider list still owns the touch holes, so this visual fix cannot
        // regress tapping a seam that is partly covered by the handle.
        #expect(
            overlaySource.contains(
                "touchExclusionRects: priorityBoundaryTargets.map(\\.exclusionRect)"
            )
        )
    }

    // MARK: - Build 664: the ✕ must never own a touch it cannot finish

    /// Owner build 664 ("클립을 컷 한다음에 멈춤"): 20 grabs in 47 s were logged
    /// `nle_clip_cut_boundary_delete_ignored / touch_became_drag` while the
    /// timeline never moved. Cancelling the merge is not releasing the touch —
    /// a `UIControl` owns the gesture it accepts. The tap verdict therefore
    /// belongs to the clip rail, which also owns the drag.
    @Test func clipRailTapOnTheTrailingSeamResolvesThatSeam() {
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.tappedSeamFrame(
                localX: 200,
                localY: 8,
                visualWidth: 200,
                timelineStartFrame: 900,
                timelineEndFrame: 1_543,
                hasLeadingSeamControl: false,
                hasTrailingSeamControl: true
            ) == 1_543
        )
        // The ✕ box straddles the boundary: the right half lands on the NEXT
        // clip, whose leading edge is the same seam.
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.tappedSeamFrame(
                localX: 6,
                localY: 8,
                visualWidth: 300,
                timelineStartFrame: 1_543,
                timelineEndFrame: 2_100,
                hasLeadingSeamControl: true,
                hasTrailingSeamControl: false
            ) == 1_543
        )
    }

    @Test func clipBodyTapsNeverResolveASeam() {
        // Horizontally away from either boundary: plain select/seek.
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.tappedSeamFrame(
                localX: 120,
                localY: 8,
                visualWidth: 200,
                timelineStartFrame: 900,
                timelineEndFrame: 1_543,
                hasLeadingSeamControl: true,
                hasTrailingSeamControl: true
            ) == nil
        )
        // Right X, but below the 26pt ✕ box at the top of the 34pt rail.
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.tappedSeamFrame(
                localX: 200,
                localY: 30,
                visualWidth: 200,
                timelineStartFrame: 900,
                timelineEndFrame: 1_543,
                hasLeadingSeamControl: false,
                hasTrailingSeamControl: true
            ) == nil
        )
        // A boundary with no ✕ (independent-import seam) stays a body tap.
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.tappedSeamFrame(
                localX: 200,
                localY: 8,
                visualWidth: 200,
                timelineStartFrame: 900,
                timelineEndFrame: 1_543,
                hasLeadingSeamControl: false,
                hasTrailingSeamControl: false
            ) == nil
        )
        #expect(
            NLEClipCutBoundaryMergeDisplayPolicy.tappedSeamFrame(
                localX: .nan,
                localY: 8,
                visualWidth: 200,
                timelineStartFrame: 900,
                timelineEndFrame: 1_543,
                hasLeadingSeamControl: true,
                hasTrailingSeamControl: true
            ) == nil
        )
    }

    @Test func seamDeleteControlTakesNoTouchesAtAll() throws {
        let stripSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let hitTestSource = try sourceSlice(
            in: stripSource,
            from: "override func point(inside point: CGPoint, with event: UIEvent?) -> Bool",
            to: "// MARK: - Tap classification"
        )
        // Unconditional pass-through. An arming-gated `true` is exactly what
        // swallowed the owner's drags once the grace expired.
        #expect(hitTestSource.contains("return false"))
        #expect(hitTestSource.contains("isDeleteArmed") == false)
        #expect(hitTestSource.contains("return true") == false)

        let controlSource = try sourceSlice(
            in: stripSource,
            from: "private func cutBoundaryDeleteControl(",
            to: "private func cutBoundarySeamDeleteTarget("
        )
        #expect(controlSource.contains(".allowsHitTesting(false)"))
    }

    @Test func clipRailTapRoutesTheSeamMergeBeforeSelectAndSeek() throws {
        let stripSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let tapSource = try sourceSlice(
            in: stripSource,
            from: "SpatialTapGesture()",
            to: "LongPressGesture(minimumDuration: 0.35, maximumDistance: 12)"
        )
        // The exact binding form, not just the symbol: a disabled condition
        // (`if false, let ...`) would keep the call text and the ordering while
        // silently returning every seam tap to select/seek.
        let seamRoute = try #require(
            tapSource.range(of: "if let seamFrame = cutBoundarySeamDeleteTarget(")
        )
        let selectRoute = try #require(tapSource.range(of: "onSelectClip(block.id)"))
        #expect(seamRoute.lowerBound < selectRoute.lowerBound)
        #expect(tapSource.contains("onDeleteCutBoundary(seamFrame)"))

        let targetSource = try sourceSlice(
            in: stripSource,
            from: "private func cutBoundarySeamDeleteTarget(",
            to: "private func clipButton("
        )
        #expect(targetSource.contains("NLEClipCutBoundaryMergeDisplayPolicy.tappedSeamFrame("))
        // The post-cut grace still blocks the tap that follows a cut.
        #expect(
            targetSource.contains(
                "guard NLEClipCutBoundaryDeleteArmingStore.shared.isDeleteArmed("
            )
        )
    }

    @Test func playheadPriorityCopyIsPaintOnly() throws {
        let overlaySource = try sourceText(
            "Taption/UI/Release/TimelinePlayheadOverlayComponents.swift"
        )
        let copySource = try sourceSlice(
            in: overlaySource,
            from: "ForEach(priorityBoundaryVisualTargets) { target in",
            to: "private func cutBoundaryDeletePriorityTargets("
        )
        #expect(copySource.contains(".allowsHitTesting(false)"))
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

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex)
        )
        return source[start.lowerBound..<end.lowerBound]
    }
}
