import CoreGraphics
import Testing
@testable import Taption

struct NLEClipTrimStagedInteractionPolicyTests {
    @Test func diagnosticsRequireExplicitEnvironmentFlag() {
        #expect(!NLEClipTrimDiagnosticsPolicy.isEnabled(environment: [:]))
        #expect(
            NLEClipTrimDiagnosticsPolicy.isEnabled(
                environment: [NLEClipTrimDiagnosticsPolicy.environmentKey: "1"]
            )
        )
        #expect(
            !NLEClipTrimDiagnosticsPolicy.isEnabled(
                environment: [NLEClipTrimDiagnosticsPolicy.environmentKey: "0"]
            )
        )
    }

    @Test func armKeepsClipModelMutationAbsent() {
        let output = NLEClipTrimStagedInteractionPolicy.arm(edge: .leading)

        #expect(output.state.phase == .armed)
        #expect(output.state.edge == .leading)
        #expect(output.previewSignedFrames == nil)
        #expect(output.commit == nil)
        #expect(!output.commitsModelMutation)
    }

    @Test func unavailableEdgeDoesNotArmOrCommit() {
        let output = NLEClipTrimStagedInteractionPolicy.arm(edge: .trailing, isAvailable: false)

        #expect(output.state == .inactive)
        #expect(output.commit == nil)
    }

    @Test func touchRoutingBeginsOnFirstNonzeroHorizontalDelta() {
        #expect(NLEClipTrimTouchRoutingPolicy.intent(translationX: 0) == .arm)
        #expect(NLEClipTrimTouchRoutingPolicy.intent(translationX: 0.01) == .drag)
        #expect(NLEClipTrimTouchRoutingPolicy.intent(translationX: -0.01) == .drag)
        #expect(NLEClipTrimTouchRoutingPolicy.intent(translationX: 1) == .drag)
        #expect(NLEClipTrimTouchRoutingPolicy.intent(translationX: -1) == .drag)
        #expect(NLEClipTrimTouchRoutingPolicy.intent(translationX: 2) == .drag)
        #expect(NLEClipTrimTouchRoutingPolicy.intent(translationX: -2) == .drag)
    }

    @Test func slowShortenDragOutranksLongPressMerge() {
        #expect(
            NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .trailing,
                translationX: -140,
                lengthenRoomFrames: 0
            )
        )
        #expect(
            NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .leading,
                translationX: 140,
                lengthenRoomFrames: 0
            )
        )
    }

    /// Owner 2026-07-25 ("클립이 줄어들기는 되지만 늘어나지는 않음"): the merge
    /// long-press used to own EVERY outward drag, so a lengthen never reached
    /// the commit and left no log. It now yields whenever the edge still has
    /// material to reveal, and keeps the gesture only when it does not.
    @Test func outwardDragWithRemainingSourceOutranksLongPressMerge() {
        #expect(
            NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .trailing,
                translationX: 140,
                lengthenRoomFrames: 600
            )
        )
        #expect(
            NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .leading,
                translationX: -140,
                lengthenRoomFrames: 600
            )
        )
        #expect(
            !NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .trailing,
                translationX: 140,
                lengthenRoomFrames: 0
            )
        )
        #expect(
            !NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .leading,
                translationX: -140,
                lengthenRoomFrames: 0
            )
        )
        // A stationary press never becomes a trim, whatever room is left.
        #expect(
            !NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .trailing,
                translationX: 0,
                lengthenRoomFrames: 600
            )
        )
        #expect(
            NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .trailing,
                translationX: 0.01,
                lengthenRoomFrames: 1
            )
        )
        #expect(
            NLEClipTrimLongPressArbitrationPolicy.mergeYieldsToTrim(
                edge: .leading,
                translationX: 0.01,
                lengthenRoomFrames: 0
            )
        )
    }

    @Test func scrubExclusionCoversDeviceObservedClipBoundaryTouchesAboveWaveformBand() {
        let canvasSize = CGSize(width: 1_366, height: 119)
        let firstEdge = NLEClipTrimScrubExclusionPolicy.edgeColumn(
            centerX: 528,
            touchTargetWidth: 52,
            canvasSize: canvasSize
        )
        let secondEdge = NLEClipTrimScrubExclusionPolicy.edgeColumn(
            centerX: 735,
            touchTargetWidth: 52,
            canvasSize: canvasSize
        )

        #expect(firstEdge == CGRect(x: 502, y: 0, width: 52, height: 119))
        #expect(firstEdge.contains(CGPoint(x: 529.5, y: 46)))
        #expect(secondEdge.contains(CGPoint(x: 741, y: 36.5)))
        #expect(!firstEdge.contains(CGPoint(x: 600, y: 46)))
        #expect(!secondEdge.contains(CGPoint(x: 680, y: 36.5)))
    }

    @Test func previewDragProducesPaintOnlyDeltaWithoutCommit() {
        let armed = NLEClipTrimStagedInteractionPolicy.arm(edge: .trailing).state
        let output = NLEClipTrimStagedInteractionPolicy.preview(
            from: armed,
            edge: .trailing,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state.phase == .editingPreview)
        #expect(output.state.edge == .trailing)
        #expect(output.state.previewSignedFrames == 40)
        #expect(output.previewSignedFrames == 40)
        #expect(output.commit == nil)
        #expect(!output.commitsModelMutation)
    }

    @Test func commitEmitsExactlyOneModelMutationDeltaOnDragEnd() throws {
        let armed = NLEClipTrimStagedInteractionPolicy.arm(edge: .trailing).state
        let preview = NLEClipTrimStagedInteractionPolicy.preview(
            from: armed,
            edge: .trailing,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        let output = NLEClipTrimStagedInteractionPolicy.commit(
            from: preview.state,
            edge: .trailing,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        let commit = try #require(output.commit)
        #expect(output.state == .inactive)
        #expect(commit.edge == .trailing)
        #expect(commit.direction == .lengthen)
        #expect(commit.frameDelta == 40)
        #expect(output.commitsModelMutation)
    }

    @Test func leadingEdgeUsesOppositeTranslationSign() throws {
        let armed = NLEClipTrimStagedInteractionPolicy.arm(edge: .leading).state
        let preview = NLEClipTrimStagedInteractionPolicy.preview(
            from: armed,
            edge: .leading,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        let output = NLEClipTrimStagedInteractionPolicy.commit(
            from: preview.state,
            edge: .leading,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        let commit = try #require(output.commit)
        #expect(preview.previewSignedFrames == -40)
        #expect(commit.edge == .leading)
        #expect(commit.direction == .shorten)
        #expect(commit.frameDelta == 40)
    }

    @Test func subFrameDragEndsWithoutCommit() {
        let armed = NLEClipTrimStagedInteractionPolicy.arm(edge: .trailing).state
        let preview = NLEClipTrimStagedInteractionPolicy.preview(
            from: armed,
            edge: .trailing,
            translationX: 0.4,
            totalFrames: 100,
            contentWidth: 1_000
        )

        let output = NLEClipTrimStagedInteractionPolicy.commit(
            from: preview.state,
            edge: .trailing,
            translationX: 0.4,
            totalFrames: 100,
            contentWidth: 1_000
        )

        #expect(output.state == .inactive)
        #expect(output.commit == nil)
    }

    @Test func switchingEdgesCancelsWithoutCommit() {
        let armed = NLEClipTrimStagedInteractionPolicy.arm(edge: .leading).state
        let preview = NLEClipTrimStagedInteractionPolicy.preview(
            from: armed,
            edge: .trailing,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(preview.state == .inactive)
        #expect(preview.commit == nil)
    }

    @Test func nonThirtyFpsFrameCountsUseTimelineFramesNotSeconds() {
        let signedFrames = NLEClipTrimStagedInteractionPolicy.signedFrameDelta(
            edge: .trailing,
            translationX: 10,
            totalFrames: 5_994,
            contentWidth: 1_000
        )

        #expect(signedFrames == 59)
    }
}
