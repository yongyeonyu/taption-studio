import Foundation
import SwiftUI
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

    @Test func newHardCutDraftUsesFactoryDissolveDurationAndAudio() {
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 59.94
        model.nleTimelineClips = transitionClips

        model.beginNLEClipTransitionEdit(pair: pair)

        #expect(model.nleClipTransitionEditPresentation?.effect == .dissolve)
        #expect(model.nleClipTransitionEditPresentation?.durationFrames == 30)
        #expect(model.nleClipTransitionEditPresentation?.audioMode == .equalPower)
        #expect(model.nleClipTransitions.isEmpty)
        #expect(model.nleClipTransitionPreviewTransitions?.count == 1)
    }

    @Test func appliedTransitionCanReopenWithItsCurrentEffectAndBeReplaced() {
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = transitionClips

        model.beginNLEClipTransitionEdit(pair: pair)
        model.applyNLEClipTransitionEdit()
        #expect(model.nleClipTransitionEditPresentation == nil)
        #expect(model.nleClipTransitions.first?.kind == .dissolve)

        model.beginNLEClipTransitionEdit(pair: pair)
        #expect(model.nleClipTransitionEditPresentation?.effect == .dissolve)
        model.setNLEClipTransitionEffect(.effect(.push))
        model.applyNLEClipTransitionEdit()
        #expect(model.nleClipTransitions.count == 1)
        #expect(model.nleClipTransitions.first?.kind == .push)
    }

    @Test func everyEffectArtworkStartsWithAAndEndsWithB() throws {
        for kind in NLEClipTransition.Kind.allCases {
            let parameters = NLETransitionEffectDispatch.effectDescriptor(for: kind)?
                .defaultParameters ?? []
            let first = try artworkAverageColor(
                kind: kind,
                parameters: parameters,
                progress: 0
            )
            let last = try artworkAverageColor(
                kind: kind,
                parameters: parameters,
                progress: 1
            )
            #expect(first.blue > first.red, "A must be visible for \(kind.rawValue)")
            #expect(last.red > last.blue, "B must be visible for \(kind.rawValue)")
        }
    }

    @Test func circleIrisArtworkUsesConfiguredCenterAndReverseAtMidpoint() throws {
        let leftCenter = try #require(NLETransitionEffectParameter(
            key: "centerX", value: "0.1"
        ))
        let rightCenter = try #require(NLETransitionEffectParameter(
            key: "centerX", value: "0.9"
        ))
        let reversed = try #require(NLETransitionEffectParameter(
            key: "reverse", value: "true"
        ))
        let left = try artworkPixelColor(
            kind: .circleIris,
            parameters: [leftCenter],
            progress: 0.35,
            x: 20
        )
        let right = try artworkPixelColor(
            kind: .circleIris,
            parameters: [rightCenter],
            progress: 0.35,
            x: 20
        )
        let reverse = try artworkPixelColor(
            kind: .circleIris,
            parameters: [leftCenter, reversed],
            progress: 0.35,
            x: 20
        )
        #expect(left.red > left.blue)
        #expect(right.blue > right.red)
        #expect(reverse.blue > reverse.red)
    }

    @Test func unavailableAudioProbeDoesNotEraseAnExistingAudioMode() async {
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = transitionClips
        model.nleClipTransitions = [
            NLEClipTransition(
                leftClipID: pair.leftClipID,
                rightClipID: pair.rightClipID,
                audioMode: .equalPower,
                durationFrames: 15
            )
        ]

        model.beginNLEClipTransitionEdit(pair: pair)
        await Task.yield()
        await Task.yield()

        #expect(model.nleClipTransitionEditPresentation?.audioMode == .equalPower)
        #expect(model.nleClipTransitionEditPresentation?.audioAvailabilityResolved == false)
    }

    @Test func audioAvailabilityWaitsUntilBothAdjacentProbesResolve() throws {
        let source = try sourceText("Taption/UI/Release/ContentViewModel+NLEClipTransition.swift")

        #expect(source.contains("guard let leftHasAudio = leftAudioState"))
        #expect(source.contains("let rightHasAudio = rightAudioState else { return }"))
        #expect(!source.contains("let hasKnownAudio = leftAudioState == true || rightAudioState == true"))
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
        #expect(model.videoState.currentFrame == 49)
        #expect(model.nleClipTransitionEditPresentation == nil)
        #expect(model.canUndoSubtitleEdit)

        #expect(model.undoSubtitleEdit())
        #expect(model.nleClipTransitions.isEmpty)
    }

    @Test func applyUsesProjectedCenterForPlayheadAndFrameNativeSubtitleSeamAt5994() throws {
        let fps = 59.94
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = fps
        model.nleTimelineClips = transitionClips
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 0, fps: fps),
                end: FrameClockSync.time(for: 60, fps: fps),
                text: "left"
            ),
            SubtitleSegment(
                index: 2,
                start: FrameClockSync.time(for: 60, fps: fps),
                end: FrameClockSync.time(for: 120, fps: fps),
                text: "right"
            )
        ]

        model.beginNLEClipTransitionEdit(pair: pair)
        model.setNLEClipTransitionEffect(.dissolve)
        model.setNLEClipTransitionDuration(seconds: 0.5)
        #expect(model.nleClipTransitionEditPresentation?.durationFrames == 30)
        model.applyNLEClipTransitionEdit()

        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: model.nleTimelineClips,
            transitions: model.nleClipTransitions
        )
        let center = try #require(
            projection.overlaps.first(where: { $0.transition.pair == pair })?
                .editPointFrame
        )
        #expect(center == 45)
        #expect(model.videoState.currentFrame == center)
        #expect(
            FrameClockSync.segmentFrameRange(
                for: model.subtitles[0],
                fps: fps
            ).upperBound == center
        )
        #expect(
            FrameClockSync.segmentFrameRange(
                for: model.subtitles[1],
                fps: fps
            ).lowerBound == center
        )
    }

    @Test func applyKeepsFollowingCueRightOfCenterWhenCurrentCueStartsNearPlayhead() throws {
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = transitionClips
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 0, fps: 30),
                end: FrameClockSync.time(for: 59, fps: 30),
                text: "previous"
            ),
            SubtitleSegment(
                index: 2,
                start: FrameClockSync.time(for: 59, fps: 30),
                end: FrameClockSync.time(for: 90, fps: 30),
                text: "current"
            ),
            SubtitleSegment(
                index: 3,
                start: FrameClockSync.time(for: 90, fps: 30),
                end: FrameClockSync.time(for: 110, fps: 30),
                text: "following"
            )
        ]

        model.beginNLEClipTransitionEdit(pair: pair)
        model.setNLEClipTransitionEffect(.dissolve)
        model.setNLEClipTransitionDuration(seconds: 10.0 / 30.0)
        model.applyNLEClipTransitionEdit()

        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: model.nleTimelineClips,
            transitions: model.nleClipTransitions
        )
        let center = try #require(projection.overlaps.first?.editPointFrame)
        let ranges = model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        let projectedRightStart = try #require(
            projection.clips.first(where: { $0.clip.id == pair.rightClipID })?
                .timelineStartFrame
        )
        let ordinaryRippleStart = 90 + (projectedRightStart - 60)
        #expect(center == 55)
        #expect(ranges[0].upperBound == center)
        #expect(ranges[1].lowerBound == center)
        // Only the ordinary transition ripple moves the following cue. It
        // must not be selected as the seam's right cue and pulled to center.
        #expect(ranges[2].lowerBound == ordinaryRippleStart)
        #expect(ranges[2].lowerBound > center)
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
        #expect(model.nleClipTransitionPreviewTransitions?.isEmpty == true)

        model.cancelNLEClipTransitionEdit()
        #expect(model.nleClipTransitions == [existing])
        #expect(model.nleClipTransitionPreviewTransitions == nil)
        #expect(model.nleClipTransitionEditPresentation == nil)
        #expect(!model.canUndoSubtitleEdit)
    }

    @Test func noneDraftRemovesExistingTransitionOnlyOnApply() {
        let existing = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            durationFrames: 15
        )
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = transitionClips
        model.nleClipTransitions = [existing]

        model.beginNLEClipTransitionEdit(pair: pair)
        model.setNLEClipTransitionEffect(.none)

        #expect(model.nleClipTransitions == [existing])
        #expect(model.nleClipTransitionPreviewTransitions?.isEmpty == true)
        #expect(!model.canUndoSubtitleEdit)

        model.applyNLEClipTransitionEdit()

        #expect(model.nleClipTransitions.isEmpty)
        #expect(model.nleClipTransitionEditPresentation == nil)
        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.nleClipTransitions == [existing])
    }

    @Test func replacingTimelineRetainsUnknownFutureTransitionAsHardCut() throws {
        let unknownKind = try #require(
            NLEClipTransition.Kind(rawValue: "futureWipe")
        )
        let unknown = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            kind: unknownKind,
            durationFrames: 500
        )
        let model = ContentViewModel(previewMode: true)

        model.replaceNLETimeline(
            with: transitionClips,
            selectedClipID: "left",
            primaryFPS: 30,
            transitions: [unknown]
        )

        #expect(model.nleClipTransitions == [unknown])
        #expect(model.nleTimelineTotalFrames == 120)
        #expect(model.nleClipTransitionProjectionSnapshot?
            .projection.unsupportedTransitions == [unknown])
    }

    @Test func popupDraftPublishesOnlyTransientPlaybackProjectionUntilApply() throws {
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = transitionClips
        model.videoState.currentFrame = 12
        let subtitlesBefore = model.subtitles

        model.beginNLEClipTransitionEdit(pair: pair)
        #expect(model.nleClipTransitions.isEmpty)
        #expect(model.nleClipTransitionPreviewTransitions?.count == 1)
        #expect(model.nleClipTransitionPreviewLoopRange != nil)
        #expect(model.videoState.currentFrame == 12)

        model.setNLEClipTransitionEffect(.dissolve)
        model.setNLEClipTransitionDuration(seconds: 0.7)
        model.setNLEClipTransitionAudioEnabled(true)
        #expect(model.nleClipTransitionEditPresentation?.durationFrames == 21)
        #expect(model.nleClipTransitions.isEmpty)
        #expect(
            model.nleClipTransitionPreviewTransitions?.first?.durationFrames
                == 21
        )
        #expect(model.nleClipTransitionPreviewLoopRange != nil)
        #expect(model.videoState.currentFrame == 12)
        #expect(model.subtitles == subtitlesBefore)
        #expect(!model.canUndoSubtitleEdit)

        let source = try sourceText("Taption/UI/Release/ContentViewModel+NLEClipTransition.swift")
        #expect(source.contains("publishNLEClipTransitionDraftPreview"))
        #expect(source.contains("reason: \"clip_transition_edit_preview\""))
        #expect(!source.contains("reason: \"clip_transition_cancel\""))
        #expect(source.contains("reason: \"clip_transition_resize_preview\""))
        #expect(source.contains("reason: \"clip_transition_apply\""))
    }

    @Test func popupScrimCancelsWhileTheCardConsumesInteriorTaps() throws {
        let source = try sourceText(
            "Taption/UI/Release/Features/ClipTransition/ClipTransitionEditor.swift"
        )
        #expect(source.contains("PrimaryEditorPopupScrim("))
        #expect(source.contains("onDismiss: onCancel"))
        #expect(source.contains(".contentShape(Rectangle())"))
        #expect(source.contains(".onTapGesture {}"))
    }

    @Test func browserContainsNineEffectsAndKeepsDurationAudioInAdvanced() throws {
        let source = try sourceText(
            "Taption/UI/Release/Features/ClipTransition/ClipTransitionEditor.swift"
        )
        let browserStart = try #require(
            source.range(of: "private func browserPanel")
        )
        let advancedStart = try #require(
            source.range(
                of: "private func advancedPanel",
                range: browserStart.upperBound..<source.endIndex
            )
        )
        let browser = source[browserStart.lowerBound..<advancedStart.lowerBound]

        #expect(NLEClipTransitionEffectCatalog.allDefinitions.count == 13)
        #expect(source.contains("LazyVGrid("))
        #expect(source.contains("TimelineView(.animation("))
        #expect(source.contains("effectTile(choice, progress: progress)"))
        #expect(!source.contains("private var previewCard"))
        #expect(!source.contains("VideoPlayer(player: previewPlayer)"))
        #expect(source.contains("slider.horizontal.3"))
        #expect(!browser.contains("durationAndAudioControls"))
        #expect(source.contains("advancedPanel"))
        #expect(source.contains("durationAndAudioControls"))
        #expect(source.contains("effectSpecificControls"))
    }

    @Test func asymmetricEffectPersistsSidesAndAlignsSubtitlesToVisualMidpoint() throws {
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = transitionClips
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 45, fps: 30),
                end: FrameClockSync.time(for: 75, fps: 30),
                text: "crossing"
            ),
            SubtitleSegment(
                index: 2,
                start: FrameClockSync.time(for: 75, fps: 30),
                end: FrameClockSync.time(for: 90, fps: 30),
                text: "following"
            )
        ]

        model.beginNLEClipTransitionEdit(pair: pair)
        model.setNLEClipTransitionEffect(.effect(.push))
        model.setNLEClipTransitionSidesLinked(false)
        model.setNLEClipTransitionSideFrames(.beforeEditPoint, frames: 2)
        model.setNLEClipTransitionSideFrames(.afterEditPoint, frames: 8)
        model.applyNLEClipTransitionEdit()

        let transition = try #require(model.nleClipTransitions.first)
        let details = try #require(
            model.nleClipTransitionDetailsByPair[transition.pair]
        )
        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: model.nleTimelineClips,
            transitions: model.nleClipTransitions,
            detailsByPair: model.nleClipTransitionDetailsByPair
        )
        let overlap = try #require(projection.overlaps.first)
        let visualMidpoint = overlap.timelineStartFrame
            + overlap.durationFrames / 2

        #expect(details.framesBeforeEditPoint == 2)
        #expect(details.framesAfterEditPoint == 8)
        #expect(overlap.editPointFrame != visualMidpoint)
        #expect(
            FrameClockSync.segmentFrameRange(
                for: model.subtitles[0],
                fps: 30
            ).upperBound == visualMidpoint
        )
        #expect(
            FrameClockSync.segmentFrameRange(
                for: model.subtitles[1],
                fps: 30
            ).lowerBound == visualMidpoint
        )
        #expect(model.requiresFlattenedFCPXMLVideo)
    }

    @Test func popupUsesTheSameSharedSettingsCardsControlsAndFooterButtons() throws {
        let editorSource = try sourceText(
            "Taption/UI/Release/Features/ClipTransition/ClipTransitionEditor.swift"
        )
        let settingsSource = try sourceText(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Common.swift"
        )
        let componentSource = try sourceText(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift"
        )

        #expect(editorSource.contains("SettingsPopupCard"))
        #expect(editorSource.contains("SettingsPopupSectionLabel"))
        #expect(editorSource.contains("SettingsPopupSegmentedControl"))
        #expect(editorSource.contains("SettingsPopupSliderValueControl"))
        #expect(editorSource.contains("SettingsPopupToggleControl"))
        #expect(editorSource.contains(".settingsPopupValueChrome(width: 96)"))
        #expect(editorSource.contains("SettingsPopupFooterActionButton"))
        #expect(
            editorSource.range(
                of: #"(?m)^\s*Toggle\("#,
                options: .regularExpression
            ) == nil
        )
        #expect(!editorSource.contains("return Slider("))
        #expect(settingsSource.contains("SettingsPopupCard(content: content)"))
        #expect(settingsSource.contains("SettingsPopupSegmentedControl("))
        #expect(settingsSource.contains("SettingsPopupSliderValueControl("))
        #expect(settingsSource.contains("SettingsPopupToggleControl("))
        #expect(settingsSource.contains("SettingsPopupFooterActionButton("))
        #expect(componentSource.contains("ViewThatFits(in: .horizontal)"))
        #expect(componentSource.contains("TaptionStandardToggleSwitch(isOn: isOn)"))
        #expect(componentSource.contains(".tint(editorInterfaceSettings.palette.accentPrimary)"))
        let scroll = try #require(editorSource.range(of: "ScrollView(.vertical"))
        let footer = try #require(editorSource.range(of: "button.clip_transition.cancel"))
        #expect(scroll.lowerBound < footer.lowerBound)
    }

    @Test func editorPopupRoutingCancelsTransitionBeforePublishingTheNextPopup() throws {
        let popupSource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+Popups.swift"
        )
        let contentSource = try sourceText("Taption/ContentView.swift")
        let mainMenuSource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift"
        )

        let prepareRange = try #require(
            popupSource.range(of: "func prepareNonTextPopupPresentation")
        )
        let cancelRange = try #require(
            popupSource.range(
                of: "onWillPresentPopup()",
                range: prepareRange.lowerBound..<popupSource.endIndex
            )
        )
        let publishRange = try #require(
            popupSource.range(
                of: "releaseStaleTextEditingStateForNonTextInteractionIfNeeded",
                range: prepareRange.lowerBound..<popupSource.endIndex
            )
        )
        #expect(cancelRange.lowerBound < publishRange.lowerBound)
        #expect(contentSource.contains("model.cancelNLEClipTransitionEdit()"))
        let projectExport = try #require(mainMenuSource.range(of: "onPresentProjectExport: {"))
        let projectExportEnd = try #require(mainMenuSource.range(
            of: "whisperRecognitionMenuState:",
            range: projectExport.lowerBound..<mainMenuSource.endIndex
        ))
        let projectExportRoute = mainMenuSource[
            projectExport.lowerBound..<projectExportEnd.lowerBound
        ]
        let cancelBeforePresentation = try #require(projectExportRoute.range(
            of: "prepareNonTextPopupPresentation(\"project_export\")"
        ))
        let presentation = try #require(projectExportRoute.range(of: "onPresentProjectExport()"))
        #expect(cancelBeforePresentation.lowerBound < presentation.lowerBound)
    }

    @Test func clipCutIsDisabledAndRejectedInsideTheHalfOpenDissolveRange() throws {
        let commandSource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+PlayheadEditCommands.swift"
        )
        #expect(commandSource.contains("playheadTransitionPair != nil"))
        #expect(commandSource.contains("guard playheadTransitionPair == nil else { return }"))
        #expect(commandSource.contains("$0.timelineStartFrame <= frame"))
        #expect(commandSource.contains("frame < $0.timelineEndFrame"))

        let gestureSource = try sourceText(
            "Taption/UI/Release/EditorCanvasView+Actions.swift"
        )
        #expect(
            gestureSource.contains(
                "guard nleClipTransitionPair(at: playheadFrame) == nil else"
            )
        )
        #expect(gestureSource.contains("clip_transition_overlap_noop"))
    }

    @Test func resizePublishesADraftAndCommitsOneUndoableDurationChange() {
        let existing = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            durationFrames: 15
        )
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = transitionClips
        model.nleClipTransitions = [existing]

        model.resizeNLEClipTransition(
            pair: pair,
            durationFrames: 18,
            finished: false
        )
        #expect(model.nleClipTransitions == [existing])
        #expect(model.nleClipTransitionResizePreviewTimelineCache != nil)
        #expect(model.nleClipTransitionResizePreviewTransitions?.first?.durationFrames == 18)

        model.resizeNLEClipTransition(
            pair: pair,
            durationFrames: 18,
            finished: true
        )
        #expect(model.nleClipTransitions.first?.durationFrames == 18)
        #expect(model.nleClipTransitionResizePreviewTimelineCache == nil)
        #expect(model.nleClipTransitionResizePreviewTransitions == nil)
        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.nleClipTransitions == [existing])
    }

    @Test func addAndResizeAlignSubtitleSeamWhileDeleteRestoresOriginal() throws {
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = transitionClips
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 45, fps: 30),
                end: FrameClockSync.time(for: 75, fps: 30),
                text: "crossing"
            ),
            SubtitleSegment(
                index: 2,
                start: FrameClockSync.time(for: 75, fps: 30),
                end: FrameClockSync.time(for: 90, fps: 30),
                text: "following"
            )
        ]
        let original = model.subtitles

        model.beginNLEClipTransitionEdit(pair: pair)
        model.setNLEClipTransitionEffect(.dissolve)
        model.setNLEClipTransitionDuration(seconds: 0.5)
        model.applyNLEClipTransitionEdit()
        let initiallyAdjusted = model.subtitles

        #expect(initiallyAdjusted != original)
        #expect(initiallyAdjusted.map(\.id) == original.map(\.id))
        #expect(model.nleTimelineTotalFrames == 105)
        let initialProjection = NLEClipTransitionEngineAdapter.projection(
            clips: model.nleTimelineClips,
            transitions: model.nleClipTransitions
        )
        let initialEditPoint = try #require(
            initialProjection.overlaps.first?.editPointFrame
        )
        #expect(
            FrameClockSync.segmentFrameRange(
                for: initiallyAdjusted[0],
                fps: 30
            ).upperBound == initialEditPoint
        )
        #expect(
            FrameClockSync.segmentFrameRange(
                for: initiallyAdjusted[1],
                fps: 30
            ).lowerBound == initialEditPoint
        )

        model.resizeNLEClipTransition(
            pair: pair,
            durationFrames: 24,
            finished: false
        )
        // A drag/change remains draft-only until release.
        #expect(model.subtitles == initiallyAdjusted)
        model.resizeNLEClipTransition(
            pair: pair,
            durationFrames: 24,
            finished: true
        )

        let resizedProjection = NLEClipTransitionEngineAdapter.projection(
            clips: model.nleTimelineClips,
            transitions: model.nleClipTransitions
        )
        let resizedEditPoint = try #require(
            resizedProjection.overlaps.first?.editPointFrame
        )
        #expect(model.subtitles != initiallyAdjusted)
        #expect(model.subtitles.map(\.id) == original.map(\.id))
        #expect(
            FrameClockSync.segmentFrameRange(
                for: model.subtitles[0],
                fps: 30
            ).upperBound == resizedEditPoint
        )
        #expect(
            FrameClockSync.segmentFrameRange(
                for: model.subtitles[1],
                fps: 30
            ).lowerBound == resizedEditPoint
        )
        #expect(model.nleTimelineTotalFrames == 96)
        model.removeNLEClipTransition(pair: pair)
        #expect(model.subtitles == original)
        #expect(model.nleTimelineTotalFrames == 120)
    }

    @Test func subtitleAdjustmentDecodesLegacyPayloadAndRoundTripsOriginalFrames() throws {
        let segmentID = UUID()
        let pair = NLEClipTransitionPair(
            leftClipID: "left",
            rightClipID: "right"
        )
        let legacyJSON = """
        {
          "pair": {"leftClipID":"left","rightClipID":"right"},
          "appliedShiftFrames": -15,
          "affectedSubtitleIDs": ["\(segmentID.uuidString)"]
        }
        """.data(using: .utf8)!
        let legacy = try JSONDecoder().decode(
            NLEClipTransitionSubtitleAdjustment.self,
            from: legacyJSON
        )
        #expect(legacy.pair == pair)
        #expect(legacy.originalSubtitleTimings.isEmpty)

        let adjustment = NLEClipTransitionSubtitleAdjustment(
            pair: pair,
            appliedShiftFrames: -15,
            affectedSubtitleIDs: [segmentID],
            originalSubtitleTimings: [
                NLEClipTransitionSubtitleTimingSnapshot(
                    segmentID: segmentID,
                    startFrame: 45,
                    endFrame: 75
                )
            ]
        )
        let decoded = try JSONDecoder().decode(
            NLEClipTransitionSubtitleAdjustment.self,
            from: JSONEncoder().encode(adjustment)
        )
        #expect(decoded == adjustment)
    }

    @Test func multipleDissolvesKeepIdentityAndRestoreIndependentSubtitleRipples() {
        let leftToMiddle = NLEClipTransitionPair(
            leftClipID: "left",
            rightClipID: "middle"
        )
        let middleToRight = NLEClipTransitionPair(
            leftClipID: "middle",
            rightClipID: "right"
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
                id: "middle",
                order: 1,
                sourcePath: "/tmp/middle.mov",
                startFrame: 60,
                endFrame: 120,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            ),
            makeNLESaveClip(
                id: "right",
                order: 2,
                sourcePath: "/tmp/right.mov",
                startFrame: 120,
                endFrame: 180,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 120
            )
        ]
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 45, fps: 30),
                end: FrameClockSync.time(for: 75, fps: 30),
                text: "first seam"
            ),
            SubtitleSegment(
                index: 2,
                start: FrameClockSync.time(for: 110, fps: 30),
                end: FrameClockSync.time(for: 135, fps: 30),
                text: "second seam"
            )
        ]
        let original = model.subtitles

        model.beginNLEClipTransitionEdit(pair: leftToMiddle)
        model.setNLEClipTransitionEffect(.dissolve)
        model.applyNLEClipTransitionEdit()
        model.beginNLEClipTransitionEdit(pair: middleToRight)
        model.setNLEClipTransitionEffect(.dissolve)
        model.applyNLEClipTransitionEdit()

        #expect(model.nleClipTransitions.count == 2)
        #expect(model.nleTimelineTotalFrames == 150)
        #expect(model.subtitles.count == original.count)
        #expect(model.subtitles.map(\.id) == original.map(\.id))

        model.removeNLEClipTransition(pair: leftToMiddle)
        model.removeNLEClipTransition(pair: middleToRight)
        #expect(model.nleClipTransitions.isEmpty)
        #expect(model.nleTimelineTotalFrames == 180)
        #expect(model.subtitles == original)
    }

    @Test func splitCancelsAStaleTransitionDraftAndOnlyTheNewHandleCreatesDissolve() throws {
        let model = ContentViewModel(previewMode: true)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = transitionClips

        model.beginNLEClipTransitionEdit(pair: pair)
        model.setNLEClipTransitionEffect(.dissolve)
        #expect(model.nleClipTransitionEditPresentation != nil)

        #expect(model.splitNLEClip("right", atFrame: 90))
        #expect(model.nleClipTransitionEditPresentation == nil)
        #expect(model.nleClipTransitionPreviewTransitions == nil)
        #expect(model.nleClipTransitions.isEmpty)

        let splitRightID = try #require(
            model.nleTimelineClips.first(where: {
                $0.id != "left" && $0.id != "right"
            })?.id
        )
        let newBoundary = NLEClipTransitionPair(
            leftClipID: "right",
            rightClipID: splitRightID
        )
        model.beginNLEClipTransitionEdit(pair: newBoundary)
        model.setNLEClipTransitionEffect(.dissolve)
        model.applyNLEClipTransitionEdit()

        #expect(model.nleClipTransitions.count == 1)
        #expect(model.nleClipTransitions.first?.pair == newBoundary)
        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: model.nleTimelineClips,
            transitions: model.nleClipTransitions
        )
        #expect(projection.overlaps.count == 1)
        #expect(projection.overlaps.first?.transition.pair == newBoundary)
        #expect(
            projection.overlaps.first?.durationFrames
                == model.nleClipTransitions.first?.durationFrames
        )
    }

    @Test func clipEraserPrioritizesTheTransitionUnderThePlayhead() throws {
        let source = try sourceText(
            "Taption/UI/Release/EditorCanvasView+PlayheadEditCommands.swift"
        )
        let eraseStart = try #require(source.range(of: "func performPlayheadEraseClip()"))
        let eraseEnd = try #require(
            source.range(
                of: "func performPlayheadEraseSubtitle()",
                range: eraseStart.upperBound..<source.endIndex
            )
        )
        let eraseSource = source[eraseStart.lowerBound..<eraseEnd.lowerBound]
        #expect(eraseSource.contains("if let pair = playheadTransitionPair"))
        #expect(eraseSource.contains("onDeleteNLEClipTransition(pair)"))
        #expect(
            eraseSource.range(of: "if let pair = playheadTransitionPair")!.lowerBound
                < eraseSource.range(of: "playheadEraseResolution.isClipDeleteEnabled")!.lowerBound
        )
    }

    private var pair: NLEClipTransitionPair {
        NLEClipTransitionPair(leftClipID: "left", rightClipID: "right")
    }

    private var transitionClips: [AISSProjectMappedClip] {
        [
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

    private func artworkAverageColor(
        kind: NLEClipTransition.Kind,
        parameters: [NLETransitionEffectParameter],
        progress: Double
    ) throws -> (red: Int, blue: Int) {
        let renderer = ImageRenderer(content:
            ClipTransitionEffectArtwork(
                kind: kind,
                parameters: parameters,
                progress: progress
            )
            .frame(width: 160, height: 90)
        )
        renderer.scale = 1
        let image = try #require(renderer.uiImage?.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(
                data: bytes.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return (red: Int(pixel[0]), blue: Int(pixel[2]))
    }

    private func artworkPixelColor(
        kind: NLEClipTransition.Kind,
        parameters: [NLETransitionEffectParameter],
        progress: Double,
        x: CGFloat
    ) throws -> (red: Int, blue: Int) {
        let renderer = ImageRenderer(content:
            ClipTransitionEffectArtwork(
                kind: kind,
                parameters: parameters,
                progress: progress
            )
            .frame(width: 160, height: 90)
        )
        renderer.scale = 1
        let image = try #require(renderer.uiImage?.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(
                data: bytes.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(
                image,
                in: CGRect(x: -x, y: -45, width: 160, height: 90)
            )
        }
        return (red: Int(pixel[0]), blue: Int(pixel[2]))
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
