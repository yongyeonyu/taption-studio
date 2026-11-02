import Foundation
import Testing
@testable import Taption

/// A step passes only for the asked action with a real result in the editor.
struct HelpPracticeTutorialTests {
    private let start = HelpPracticeObservation(
        playheadFrame: 100, zoomScale: 1.5, subtitleCount: 3, subtitleBoundaries: [0, 10],
        clipCount: 1, visibleClipCount: 1, undoDepth: 2, redoDepth: 1
    )

    private func step(_ id: String) throws -> HelpTourStep {
        try #require(HelpTourCatalog.step(id), "\(id)")
    }

    @Test func slowSearchNeedsTheGestureAndAMovedPlayhead() throws {
        var moved = start
        moved.playheadFrame = 120
        #expect(try step("slowSearch").isComplete(from: start, to: moved, lastGesture: .slowSearch))
        // The playhead moved, but by a normal scrub: this is the wrong gesture.
        #expect(try !step("slowSearch").isComplete(from: start, to: moved, lastGesture: .scrub))
        // The right gesture with nothing changed is not done either.
        #expect(try !step("slowSearch").isComplete(from: start, to: start, lastGesture: .slowSearch))
    }

    @Test func undoAndRedoReadTheHistoryDepths() throws {
        var undone = start
        undone.undoDepth = 1
        #expect(try step("undo").isComplete(from: start, to: undone, lastGesture: .twoFingerUndo))
        var redone = start
        redone.redoDepth = 0
        #expect(try step("redo").isComplete(from: start, to: redone, lastGesture: .threeFingerRedo))
        #expect(try !step("redo").isComplete(from: start, to: redone, lastGesture: .twoFingerUndo))
    }

    @Test func aSliceMustAddToTheAskedTrack() throws {
        var moreClips = start
        moreClips.clipCount = 2
        #expect(try step("sliceClip").isComplete(from: start, to: moreClips, lastGesture: .slice))
        #expect(try !step("sliceSubtitle").isComplete(from: start, to: moreClips, lastGesture: .slice))
    }

    @Test func everyStepHasAPreviewAnimationWithFingers() throws {
        for step in HelpTourCatalog.practice {
            let specID = try #require(step.previewSpecID, "\(step.id)")
            let spec = try #require(HelpGestureSpecCatalog.spec(for: specID), "\(step.id)")
            #expect(spec.maximumFingerCount >= 1, "\(step.id)")
        }
    }

    @Test func theAutomaticStartHappensOnce() throws {
        let defaults = try #require(UserDefaults(suiteName: "HelpPracticeStoreTests"))
        defaults.removePersistentDomain(forName: "HelpPracticeStoreTests")
        #expect(HelpPracticeStore.shouldAutoStart(defaults: defaults))
        HelpPracticeStore.markSeen(defaults: defaults)
        #expect(!HelpPracticeStore.shouldAutoStart(defaults: defaults))
    }

    @Test func buttonStepsNeedNoGesture() throws {
        var switched = start
        switched.sliceTarget = "clip"
        #expect(try step("scissorsTarget").isComplete(from: start, to: switched, lastGesture: nil))
        var keyboard = start
        keyboard.isKeyboardVisible = true
        #expect(try step("pencil").isComplete(from: start, to: keyboard, lastGesture: nil))
    }

    /// A tell step has nothing to wait for, so it can never be reported done.
    @Test func tellStepsAreNeverComplete() throws {
        var moved = start
        moved.playheadFrame = 120
        #expect(try !step("welcome").isComplete(from: start, to: moved, lastGesture: .scrub))
    }
}
