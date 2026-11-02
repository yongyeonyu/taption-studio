import Foundation
import Testing
@testable import Taption

/// A step passes only for the asked action with a real result in the editor.
struct HelpPracticeTutorialTests {
    private let start = HelpPracticeObservation(
        playheadFrame: 100, zoomScale: 1.5, subtitleCount: 3, subtitleBoundaries: [0, 10],
        clipCount: 1, visibleClipCount: 1, undoDepth: 2, redoDepth: 1
    )

    @Test func slowSearchNeedsTheGestureAndAMovedPlayhead() {
        var moved = start
        moved.playheadFrame = 120
        #expect(HelpPracticeStep.slowSearch.isComplete(from: start, to: moved, lastGesture: .slowSearch))
        // The playhead moved, but by a normal scrub: this is the wrong gesture.
        #expect(!HelpPracticeStep.slowSearch.isComplete(from: start, to: moved, lastGesture: .scrub))
        // The right gesture with nothing changed is not done either.
        #expect(!HelpPracticeStep.slowSearch.isComplete(from: start, to: start, lastGesture: .slowSearch))
    }

    @Test func undoAndRedoReadTheHistoryDepths() {
        var undone = start
        undone.undoDepth = 1
        #expect(HelpPracticeStep.undo.isComplete(from: start, to: undone, lastGesture: .twoFingerUndo))
        var redone = start
        redone.redoDepth = 0
        #expect(HelpPracticeStep.redo.isComplete(from: start, to: redone, lastGesture: .threeFingerRedo))
        #expect(!HelpPracticeStep.redo.isComplete(from: start, to: redone, lastGesture: .twoFingerUndo))
    }

    @Test func aSliceMustAddToTheAskedTrack() {
        var moreClips = start
        moreClips.clipCount = 2
        #expect(HelpPracticeStep.sliceClip.isComplete(from: start, to: moreClips, lastGesture: .slice))
        #expect(!HelpPracticeStep.sliceSubtitle.isComplete(from: start, to: moreClips, lastGesture: .slice))
    }

    @Test func everyStepHasAPreviewAnimationWithFingers() throws {
        for step in HelpPracticeStep.allCases {
            let spec = try #require(HelpGestureSpecCatalog.spec(for: step.previewSpecID), "\(step)")
            #expect(spec.maximumFingerCount >= 1, "\(step)")
        }
    }

    @Test func theAutomaticStartHappensOnce() throws {
        let defaults = try #require(UserDefaults(suiteName: "HelpPracticeStoreTests"))
        defaults.removePersistentDomain(forName: "HelpPracticeStoreTests")
        #expect(HelpPracticeStore.shouldAutoStart(defaults: defaults))
        HelpPracticeStore.markSeen(defaults: defaults)
        #expect(!HelpPracticeStore.shouldAutoStart(defaults: defaults))
    }

    @Test func buttonStepsNeedNoGesture() {
        var switched = start
        switched.sliceTarget = "clip"
        #expect(HelpPracticeStep.scissorsTarget.isComplete(from: start, to: switched, lastGesture: nil))
        var keyboard = start
        keyboard.isKeyboardVisible = true
        #expect(HelpPracticeStep.pencil.isComplete(from: start, to: keyboard, lastGesture: nil))
    }
}
