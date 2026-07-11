import CoreGraphics
import Testing
@testable import Taption

/// Owner feature (2026-07-11): playhead-line cut-boundary arrows.
/// Pure staged-interaction policy proof: proximity resolve, arm/disarm
/// transitions, frame-quantized drag preview, and single-commit drag end.
struct PlayheadCutBoundaryArrowPolicyTests {

    // MARK: - Proximity threshold (magnet mirror)

    @Test func proximityThresholdMirrorsMagnetFloorAtCommonFPS() {
        // max(6, round(fps * 0.098)) — identical shape to the boundary magnet.
        #expect(PlayheadCutBoundaryArrowPolicy.proximityThresholdFrames(fps: 30) == 6)
        #expect(PlayheadCutBoundaryArrowPolicy.proximityThresholdFrames(fps: 24) == 6)
        #expect(PlayheadCutBoundaryArrowPolicy.proximityThresholdFrames(fps: 60) == 6)
        #expect(PlayheadCutBoundaryArrowPolicy.proximityThresholdFrames(fps: 120) == 12)
        // Invalid fps normalizes to the 30fps default.
        #expect(PlayheadCutBoundaryArrowPolicy.proximityThresholdFrames(fps: 0) == 6)
    }

    // MARK: - Visibility resolve

    @Test func nearestBoundaryResolvesOnlyWithinThreshold() {
        // Threshold at 30fps is 6 frames.
        #expect(
            PlayheadCutBoundaryArrowPolicy.nearestBoundaryFrame(
                playheadFrame: 100,
                boundaryFrames: [90, 107, 200],
                fps: 30
            ) == nil
        )
        #expect(
            PlayheadCutBoundaryArrowPolicy.nearestBoundaryFrame(
                playheadFrame: 100,
                boundaryFrames: [95, 104, 200],
                fps: 30
            ) == 104
        )
        #expect(
            PlayheadCutBoundaryArrowPolicy.nearestBoundaryFrame(
                playheadFrame: 100,
                boundaryFrames: [],
                fps: 30
            ) == nil
        )
    }

    @Test func nearestBoundaryDistanceTieResolvesToLowerFrame() {
        #expect(
            PlayheadCutBoundaryArrowPolicy.nearestBoundaryFrame(
                playheadFrame: 100,
                boundaryFrames: [104, 96],
                fps: 30
            ) == 96
        )
    }

    @Test func exactBoundaryHitResolvesToThatBoundary() {
        #expect(
            PlayheadCutBoundaryArrowPolicy.nearestBoundaryFrame(
                playheadFrame: 104,
                boundaryFrames: [104, 100],
                fps: 30
            ) == 104
        )
    }

    // MARK: - Arm / disarm transitions

    @Test func tapArmsThenSecondTapDisarms() {
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 104)

        #expect(armed.state.phase == .armed)
        #expect(armed.state.boundaryFrame == 104)
        #expect(armed.state.previewFrame == 104)
        #expect(armed.commit == nil)
        #expect(!armed.commitsModelMutation)

        let disarmed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: armed.state, boundaryFrame: 104)

        #expect(disarmed.state == .inactive)
        #expect(disarmed.commit == nil)
    }

    @Test func togglingWithoutABoundaryDisarms() {
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 104).state
        let output = PlayheadCutBoundaryArrowPolicy.toggleArm(from: armed, boundaryFrame: nil)

        #expect(output.state == .inactive)
        #expect(output.commit == nil)
    }

    @Test func armingADifferentBoundaryRearmsInsteadOfDisarming() {
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 104).state
        let output = PlayheadCutBoundaryArrowPolicy.toggleArm(from: armed, boundaryFrame: 96)

        #expect(output.state.phase == .armed)
        #expect(output.state.boundaryFrame == 96)
        #expect(output.commit == nil)
    }

    @Test func resolvedStateDisarmsWhenPlayheadLeavesProximity() {
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 104).state

        #expect(
            PlayheadCutBoundaryArrowPolicy.resolvedState(armed, nearestBoundaryFrame: 104) == armed
        )
        #expect(
            PlayheadCutBoundaryArrowPolicy.resolvedState(armed, nearestBoundaryFrame: nil) == .inactive
        )
        #expect(
            PlayheadCutBoundaryArrowPolicy.resolvedState(armed, nearestBoundaryFrame: 96) == .inactive
        )
        #expect(
            PlayheadCutBoundaryArrowPolicy.resolvedState(.inactive, nearestBoundaryFrame: 104) == .inactive
        )
    }

    // MARK: - Drag delta → boundary frame

    @Test func signedFrameDeltaQuantizesTowardZero() {
        // 1000 frames / 500 pt = 2 frames per point.
        #expect(
            PlayheadCutBoundaryArrowPolicy.signedFrameDelta(
                translationX: 20,
                totalFrames: 1_000,
                contentWidth: 500
            ) == 40
        )
        #expect(
            PlayheadCutBoundaryArrowPolicy.signedFrameDelta(
                translationX: -20,
                totalFrames: 1_000,
                contentWidth: 500
            ) == -40
        )
        #expect(
            PlayheadCutBoundaryArrowPolicy.signedFrameDelta(
                translationX: 0.4,
                totalFrames: 1_000,
                contentWidth: 500
            ) == 0
        )
        #expect(
            PlayheadCutBoundaryArrowPolicy.signedFrameDelta(
                translationX: 0.9,
                totalFrames: 1_000,
                contentWidth: 500
            ) == 1
        )
    }

    @Test func previewDragIsPaintOnlyAndFrameQuantized() {
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 100).state
        let output = PlayheadCutBoundaryArrowPolicy.preview(
            from: armed,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state.phase == .editingPreview)
        #expect(output.state.boundaryFrame == 100)
        #expect(output.state.previewFrame == 140)
        #expect(output.commit == nil)
        #expect(!output.commitsModelMutation)
    }

    @Test func previewFromInactiveDisarms() {
        let output = PlayheadCutBoundaryArrowPolicy.preview(
            from: .inactive,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state == .inactive)
        #expect(output.commit == nil)
    }

    @Test func previewClampsToTimelineBounds() {
        let armedLow = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 5).state
        let low = PlayheadCutBoundaryArrowPolicy.preview(
            from: armedLow,
            translationX: -100,
            totalFrames: 1_000,
            contentWidth: 500
        )
        #expect(low.state.previewFrame == 0)

        let armedHigh = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 990).state
        let high = PlayheadCutBoundaryArrowPolicy.preview(
            from: armedHigh,
            translationX: 100,
            totalFrames: 1_000,
            contentWidth: 500
        )
        #expect(high.state.previewFrame == 1_000)
    }

    // MARK: - Commit (drag end)

    @Test func commitEmitsExactlyOneModelMutationAndDisarms() throws {
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 100).state
        let previewed = PlayheadCutBoundaryArrowPolicy.preview(
            from: armed,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        ).state

        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: previewed,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        let commit = try #require(output.commit)
        #expect(commit.fromFrame == 100)
        #expect(commit.toFrame == 140)
        #expect(output.state == .inactive)
        #expect(output.commitsModelMutation)
    }

    @Test func commitDirectlyFromArmedStillEmitsMutation() throws {
        // A drag whose onChanged never fired (single-event end) must still
        // commit from the armed phase.
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 100).state
        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: armed,
            translationX: -10,
            totalFrames: 1_000,
            contentWidth: 500
        )

        let commit = try #require(output.commit)
        #expect(commit.fromFrame == 100)
        #expect(commit.toFrame == 80)
        #expect(output.state == .inactive)
    }

    @Test func zeroDeltaCommitDisarmsWithoutModelMutation() {
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 100).state
        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: armed,
            translationX: 0.2,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state == .inactive)
        #expect(output.commit == nil)
        #expect(!output.commitsModelMutation)
    }

    @Test func commitFromInactiveNeverMutates() {
        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: .inactive,
            translationX: 40,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state == .inactive)
        #expect(output.commit == nil)
    }

    // MARK: - Ship-enabled kill switch

    @Test func visualPolicyDefaultsEnabled() {
        #expect(PlayheadCutBoundaryArrowVisualPolicy.defaultIsEnabled)
    }
}
