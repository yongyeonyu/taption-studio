import CoreGraphics
import Testing
@testable import Taption

/// Owner feature (2026-07-11): playhead-line cut-boundary arrows.
/// Pure staged-interaction policy proof: proximity resolve, arm/disarm
/// transitions, frame-quantized drag preview, and single-commit drag end.
///
/// Build 137 owner feedback ("화살표를 움직이면 그림자처럼 이동할 부분을
/// 미리 보게 해준 다음, 손을 떼면 해당 위치로 경계가 옮겨지게. 지금은
/// 안되네"): a drag no longer requires a prior arm tap — `preview`/`commit`
/// take the resolved nearest boundary and auto-arm from `inactive`.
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

    // Adapted for the auto-arm signature: `boundaryFrame: nil` proves the
    // ARMED state's own boundary drives the drag (behavior unchanged).
    @Test func previewDragIsPaintOnlyAndFrameQuantized() {
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 100).state
        let output = PlayheadCutBoundaryArrowPolicy.preview(
            from: armed,
            boundaryFrame: nil,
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

    // Contract deliberately changed (build 137): a drag from `inactive` only
    // disarms when NO boundary is resolved — with a resolved boundary it
    // auto-arms (see dragFromInactiveAutoArmsIntoEditingPreview).
    @Test func previewFromInactiveWithoutBoundaryDisarms() {
        let output = PlayheadCutBoundaryArrowPolicy.preview(
            from: .inactive,
            boundaryFrame: nil,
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
            boundaryFrame: nil,
            translationX: -100,
            totalFrames: 1_000,
            contentWidth: 500
        )
        #expect(low.state.previewFrame == 0)

        let armedHigh = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 990).state
        let high = PlayheadCutBoundaryArrowPolicy.preview(
            from: armedHigh,
            boundaryFrame: nil,
            translationX: 100,
            totalFrames: 1_000,
            contentWidth: 500
        )
        #expect(high.state.previewFrame == 1_000)
    }

    // MARK: - Drag-from-inactive auto-arm (build 137 owner feedback)

    @Test func dragFromInactiveAutoArmsIntoEditingPreview() {
        // No prior tap: the drag itself enters editingPreview against the
        // resolved nearest boundary.
        let output = PlayheadCutBoundaryArrowPolicy.preview(
            from: .inactive,
            boundaryFrame: 100,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state.phase == .editingPreview)
        #expect(output.state.boundaryFrame == 100)
        #expect(output.state.previewFrame == 140)
        #expect(output.commit == nil)
    }

    @Test func autoArmedGhostFrameIsFrameQuantizedTarget() {
        // Sub-frame translation quantizes to the source boundary: the ghost
        // sits exactly ON the boundary, never at a fractional position.
        let output = PlayheadCutBoundaryArrowPolicy.preview(
            from: .inactive,
            boundaryFrame: 100,
            translationX: 0.4,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state.phase == .editingPreview)
        #expect(output.state.previewFrame == 100)
    }

    @Test func autoArmedDragReleaseCommitsAtGhostFrame() throws {
        let previewed = PlayheadCutBoundaryArrowPolicy.preview(
            from: .inactive,
            boundaryFrame: 100,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        ).state

        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: previewed,
            boundaryFrame: 100,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        let commit = try #require(output.commit)
        #expect(commit.fromFrame == 100)
        #expect(commit.toFrame == 140)
        #expect(commit.toFrame == previewed.previewFrame)
        #expect(output.state == .inactive)
    }

    @Test func autoArmedZeroDeltaReleaseDisarmsWithoutMutation() {
        let previewed = PlayheadCutBoundaryArrowPolicy.preview(
            from: .inactive,
            boundaryFrame: 100,
            translationX: 0.3,
            totalFrames: 1_000,
            contentWidth: 500
        ).state

        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: previewed,
            boundaryFrame: 100,
            translationX: 0.3,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state == .inactive)
        #expect(output.commit == nil)
        #expect(!output.commitsModelMutation)
    }

    @Test func singleEventDragEndFromInactiveStillCommits() throws {
        // A drag whose onChanged never fired and that started un-armed must
        // still commit against the resolved nearest boundary.
        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: .inactive,
            boundaryFrame: 100,
            translationX: -10,
            totalFrames: 1_000,
            contentWidth: 500
        )

        let commit = try #require(output.commit)
        #expect(commit.fromFrame == 100)
        #expect(commit.toFrame == 80)
        #expect(output.state == .inactive)
    }

    @Test func previewPrefersArmedBoundaryOverResolvedNearest() {
        // Once armed/editing, the staged boundary stays the drag source even
        // if the caller passes a different resolved nearest boundary.
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 100).state
        let output = PlayheadCutBoundaryArrowPolicy.preview(
            from: armed,
            boundaryFrame: 96,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state.boundaryFrame == 100)
        #expect(output.state.previewFrame == 140)
    }

    // MARK: - Commit (drag end)

    @Test func commitEmitsExactlyOneModelMutationAndDisarms() throws {
        let armed = PlayheadCutBoundaryArrowPolicy.toggleArm(from: .inactive, boundaryFrame: 100).state
        let previewed = PlayheadCutBoundaryArrowPolicy.preview(
            from: armed,
            boundaryFrame: nil,
            translationX: 20,
            totalFrames: 1_000,
            contentWidth: 500
        ).state

        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: previewed,
            boundaryFrame: nil,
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
            boundaryFrame: nil,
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
            boundaryFrame: nil,
            translationX: 0.2,
            totalFrames: 1_000,
            contentWidth: 500
        )

        #expect(output.state == .inactive)
        #expect(output.commit == nil)
        #expect(!output.commitsModelMutation)
    }

    // Contract deliberately changed (build 137): commit from `inactive` is a
    // no-op only when NO boundary is resolved — with a resolved boundary it
    // commits (see singleEventDragEndFromInactiveStillCommits).
    @Test func commitFromInactiveWithoutBoundaryNeverMutates() {
        let output = PlayheadCutBoundaryArrowPolicy.commit(
            from: .inactive,
            boundaryFrame: nil,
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
