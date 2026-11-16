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
        // The strip asks about drawn seams, so the drawn frame is recorded.
        #expect(splitSource.contains("seamFrame: drawnSplitFrame"))

        let joinSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+NLEClipJoining.swift"
        )
        #expect(joinSource.contains("\"activation_gesture\""))
        #expect(joinSource.contains("\"activation_ms_since_cut\""))
        #expect(joinSource.contains("\"post_cut_grace_active\""))
        #expect(joinSource.contains("consumeActivationRecord()"))
    }

    @Test func legacyBoundaryXAndHiddenTapRoutesAreRemoved() throws {
        let stripSource = try sourceText("Taption/UI/Release/NLEClipStripView.swift")
        let overlaySource = try sourceText(
            "Taption/UI/Release/TimelinePlayheadOverlayComponents.swift"
        )

        #expect(!stripSource.contains("NLEClipCutBoundaryDeleteControl"))
        #expect(!stripSource.contains("cutBoundarySeamDeleteTarget"))
        #expect(!stripSource.contains("onDeleteCutBoundary"))
        #expect(!overlaySource.contains("cutBoundaryDeletePriorityTargets"))
        #expect(!overlaySource.contains("priorityBoundaryVisualTargets"))
        #expect(overlaySource.contains("touchExclusionRects: []"))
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
