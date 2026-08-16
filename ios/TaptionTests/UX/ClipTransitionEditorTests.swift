import Foundation
import Testing
import TaptionCoreEngine
@testable import Taption

@Suite("Clip transition editor")
@MainActor
struct ClipTransitionEditorTests {
    @Test func audioControlAllowsOneSidedFadeButDisablesWhenBothSidesAreSilent() {
        var presentation = makePresentation(
            leftHasAudio: false,
            rightHasAudio: false
        )
        #expect(!presentation.audioControlIsEnabled)

        presentation.rightHasAudio = true
        #expect(presentation.audioControlIsEnabled)

        presentation.effect = .none
        #expect(!presentation.audioControlIsEnabled)
    }

    @Test func importedExactFramesStayVisibleUntilTheUserEditsThem() {
        let presentation = ClipTransitionEditPresentation(
            pair: pair,
            effect: .dissolve,
            durationFrames: 17,
            maximumDurationFrames: 300,
            timelineFPS: 29.97,
            audioMode: .equalPower,
            leftHasAudio: true,
            rightHasAudio: true,
            audioAvailabilityResolved: true,
            preservesImportedExactDurationUntilEdited: true,
            isDurationLimitedByMedia: false
        )

        #expect(presentation.durationFrames == 17)
        #expect(presentation.preservesImportedExactDurationUntilEdited)
        #expect(!presentation.isAboveRecommendedRange)
    }

    @Test func draftDoesNotMutateDocumentAndApplyCreatesOneUndoableTransition() {
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "left",
                order: 0,
                sourcePath: "/tmp/left.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "right",
                order: 1,
                sourcePath: "/tmp/right.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            )
        ]

        model.beginNLEClipTransitionEdit(pair: pair)
        model.setNLEClipTransitionEffect(.dissolve)
        model.setNLEClipTransitionDuration(seconds: 5)
        #expect(model.nleClipTransitionEditPresentation?.durationFrames == 60)
        #expect(model.nleClipTransitionEditPresentation?.isDurationLimitedByMedia == true)
        model.setNLEClipTransitionDuration(seconds: 0.7)

        #expect(model.nleClipTransitions.isEmpty)
        #expect(model.nleClipTransitionEditPresentation?.durationFrames == 21)
        #expect(model.nleClipTransitionEditPresentation?.isDurationLimitedByMedia == false)

        model.applyNLEClipTransitionEdit()
        #expect(model.nleClipTransitions.count == 1)
        #expect(model.nleClipTransitions.first?.durationFrames == 21)
        #expect(model.nleClipTransitionEditPresentation == nil)
        #expect(model.canUndoSubtitleEdit)

        #expect(model.undoSubtitleEdit())
        #expect(model.nleClipTransitions.isEmpty)
    }

    @Test func cancelDiscardsRemovalDraftAndKeepsExistingTransition() {
        let existing = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            durationFrames: 15
        )
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "left",
                order: 0,
                sourcePath: "/tmp/left.mov",
                startFrame: 0,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "right",
                order: 1,
                sourcePath: "/tmp/right.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            )
        ]
        model.nleClipTransitions = [existing]

        model.beginNLEClipTransitionEdit(pair: pair)
        model.setNLEClipTransitionEffect(.none)
        #expect(model.nleClipTransitions == [existing])

        model.cancelNLEClipTransitionEdit()
        #expect(model.nleClipTransitions == [existing])
        #expect(model.nleClipTransitionEditPresentation == nil)
    }

    private var pair: NLEClipTransitionPair {
        NLEClipTransitionPair(leftClipID: "left", rightClipID: "right")
    }

    private func makePresentation(
        leftHasAudio: Bool,
        rightHasAudio: Bool
    ) -> ClipTransitionEditPresentation {
        ClipTransitionEditPresentation(
            pair: pair,
            effect: .dissolve,
            durationFrames: 15,
            maximumDurationFrames: 120,
            timelineFPS: 30,
            audioMode: .none,
            leftHasAudio: leftHasAudio,
            rightHasAudio: rightHasAudio,
            audioAvailabilityResolved: true,
            preservesImportedExactDurationUntilEdited: false,
            isDurationLimitedByMedia: false
        )
    }
}
