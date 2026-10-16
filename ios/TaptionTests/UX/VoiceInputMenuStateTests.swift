import Testing
@testable import Taption

struct VoiceInputMenuStateTests {
    @Test func noVideoStateShowsLoadVideoGuidanceAndBlocksCaptureRoutes() {
        let state = VoiceInputMenuState(
            isVideoReady: false,
            isPlayheadInGap: false,
            hasSelectedPlaceholder: false,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )

        #expect(state.helperText == AppUIStrings.voiceMenuLoadVideoDetail)
        #expect(state.shouldShowOpenVideoAction)
        #expect(!state.canMarkStart)
        #expect(!state.canCreateSegment)
        #expect(!state.canStartLiveVAD)
        #expect(state.routes.allSatisfy { $0.availability == .blocked })
    }

    @Test func inGapStateGuidesMarkStartAndKeepsLiveVADReady() {
        let state = VoiceInputMenuState(
            isVideoReady: true,
            isPlayheadInGap: true,
            hasSelectedPlaceholder: false,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )

        #expect(state.helperText == AppUIStrings.voiceMenuGapReadyDetail)
        #expect(state.canMarkStart)
        #expect(!state.canCreateSegment)
        #expect(state.canStartLiveVAD)
        #expect(state.routes.first(where: { $0.kind == .voiceSegment })?.availability == .next)
        #expect(state.routes.first(where: { $0.kind == .liveVAD })?.availability == .ready)
        #expect(state.routes.first(where: { $0.kind == .script })?.availability == .ready)
    }

    @Test func selectedPlaceholderMakesVoiceInputRouteReady() {
        let state = VoiceInputMenuState(
            isVideoReady: true,
            isPlayheadInGap: false,
            hasSelectedPlaceholder: true,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )

        #expect(state.helperText == AppUIStrings.voiceMenuSelectedPlaceholderDetail)
        #expect(state.routes.first(where: { $0.kind == .voiceInput })?.availability == .ready)
        #expect(state.routes.first(where: { $0.kind == .voiceInput })?.detail == AppUIStrings.voiceInputRouteSelectedPlaceholderDetail)
    }

    @Test func markedStartWithValidRangeMakesCreateReady() {
        let state = VoiceInputMenuState(
            isVideoReady: true,
            isPlayheadInGap: true,
            hasSelectedPlaceholder: false,
            hasMarkedStart: true,
            hasCandidateRange: true,
            overlapsExistingSubtitle: false
        )

        #expect(state.canCreateSegment)
        #expect(state.routes.first(where: { $0.kind == .voiceSegment })?.availability == .ready)
        #expect(state.routes.first(where: { $0.kind == .voiceSegment })?.detail == AppUIStrings.voiceSegmentCreatePlaceholderDetail)
        #expect(state.accessibilityValue == "segment_ready")
    }

    @Test func scriptRouteMatchesVideoAvailability() {
        let blocked = VoiceInputMenuState(
            isVideoReady: false,
            isPlayheadInGap: false,
            hasSelectedPlaceholder: false,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )
        let ready = VoiceInputMenuState(
            isVideoReady: true,
            isPlayheadInGap: false,
            hasSelectedPlaceholder: false,
            hasMarkedStart: false,
            hasCandidateRange: false,
            overlapsExistingSubtitle: false
        )

        #expect(blocked.routes.first(where: { $0.kind == .script })?.availability == .blocked)
        #expect(blocked.routes.first(where: { $0.kind == .script })?.detail == AppUIStrings.voiceScriptRouteNeedsVideoDetail)
        #expect(ready.routes.first(where: { $0.kind == .script })?.availability == .ready)
        #expect(ready.routes.first(where: { $0.kind == .script })?.detail == AppUIStrings.voiceScriptRouteReadyDetail)
    }

    @Test func contextResolverDetectsSelectedPendingPlaceholder() {
        let selectedID = UUID()
        let subtitles = [
            SubtitleSegment(
                id: selectedID,
                index: 1,
                start: 0,
                end: 1,
                text: AppUIStrings.voiceInputPendingText,
                isGap: false,
                source: VoiceInputPlaceholderPolicy.placeholderSource
            ),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "Other")
        ]

        let resolvedID = VoiceInputMenuContextResolver.selectedPendingPlaceholderID(
            selectedSubtitleID: selectedID,
            subtitles: subtitles
        )

        #expect(resolvedID == selectedID)
    }

    @Test func contextResolverDetectsPlayheadInsideGapRange() {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "", isGap: true),
            SubtitleSegment(index: 2, start: 2, end: 3, text: "Line")
        ]

        let isInGap = VoiceInputMenuContextResolver.isPlayheadInGap(
            currentFrame: 30,
            fps: 30,
            subtitles: subtitles
        )

        #expect(isInGap)
    }

    @Test func contextResolverDetectsCandidateRangeOverlapAndCarriesItIntoMenuState() {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "", isGap: true),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "Overlap target")
        ]
        let draftState = VoiceInputBoundaryDraftState(
            currentFrame: 45,
            totalFrames: 120,
            fps: 30,
            startFrame: 15
        )

        let overlaps = VoiceInputMenuContextResolver.overlapsExistingSubtitle(
            candidateRange: draftState.candidateRange,
            fps: draftState.fps,
            subtitles: subtitles
        )
        let state = VoiceInputMenuContextResolver.resolveState(
            isVideoLoaded: true,
            totalFrames: 120,
            selectedSubtitleID: nil,
            subtitles: subtitles,
            draftState: draftState
        )

        #expect(overlaps)
        #expect(state.overlapsExistingSubtitle)
        #expect(state.routes.first(where: { $0.kind == .voiceSegment })?.detail == AppUIStrings.voiceSegmentOverlapDetail)
    }

    @Test func contextResolverPrefersSelectedThenActiveAndNeverFallsBackToTheFirstSubtitle() {
        let selectedID = UUID()
        let activeID = UUID()
        let fallbackID = UUID()
        let subtitles = [
            SubtitleSegment(id: UUID(), index: 1, start: 0, end: 1, text: "", isGap: true),
            SubtitleSegment(id: fallbackID, index: 2, start: 1, end: 2, text: "Fallback"),
            SubtitleSegment(id: activeID, index: 3, start: 2, end: 3, text: "Active"),
            SubtitleSegment(id: selectedID, index: 4, start: 3, end: 4, text: "Selected")
        ]

        let selectedTarget = VoiceInputMenuContextResolver.directTargetSegmentID(
            selectedSubtitleID: selectedID,
            activeSubtitleID: activeID,
            subtitles: subtitles
        )
        let activeTarget = VoiceInputMenuContextResolver.directTargetSegmentID(
            selectedSubtitleID: UUID(),
            activeSubtitleID: activeID,
            subtitles: subtitles
        )
        let noPickTarget = VoiceInputMenuContextResolver.directTargetSegmentID(
            selectedSubtitleID: nil,
            activeSubtitleID: nil,
            subtitles: subtitles
        )
        let staleSelectionTarget = VoiceInputMenuContextResolver.directTargetSegmentID(
            selectedSubtitleID: UUID(),
            activeSubtitleID: nil,
            subtitles: subtitles
        )

        #expect(selectedTarget == selectedID)
        #expect(activeTarget == activeID)
        // QA-006: with no selected/active subtitle, Voice must not overwrite
        // the first subtitle (`fallbackID`) the user never picked.
        #expect(noPickTarget == nil)
        #expect(staleSelectionTarget == nil)
        #expect(noPickTarget != fallbackID)
    }

    @Test func noTargetStatusNamesTheMissingSubtitleStep() {
        let withSubtitle = [
            SubtitleSegment(id: UUID(), index: 1, start: 0, end: 1, text: "One")
        ]
        let gapsOnly = [
            SubtitleSegment(id: UUID(), index: 1, start: 0, end: 1, text: "", isGap: true)
        ]

        #expect(
            VoiceInputMenuContextResolver.noTargetStatusMessage(subtitles: withSubtitle)
                == AppUIStrings.voiceInputSelectSubtitleFirstMessage
        )
        #expect(
            VoiceInputMenuContextResolver.noTargetStatusMessage(subtitles: gapsOnly)
                == AppUIStrings.voiceInputNoSubtitlesMessage
        )
        #expect(
            VoiceInputMenuContextResolver.noTargetStatusMessage(subtitles: [])
                == AppUIStrings.voiceInputNoSubtitlesMessage
        )
        #expect(AppUIStrings.voiceInputSelectSubtitleFirstMessage == "Select a subtitle first.")
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "voiceInputSelectSubtitleFirstMessage",
                language: .korean
            ) == "먼저 자막을 선택하세요."
        )
        #expect(
            VoiceInputMenuContextResolver.primaryToolbarButtonAction(
                isPremiumActive: true,
                isVoiceScriptModeActive: false,
                hasActiveSpeechSession: false,
                hasActiveLiveVADSession: false,
                isVoiceInputPanelPresented: false,
                directTargetSegmentID: VoiceInputMenuContextResolver.directTargetSegmentID(
                    selectedSubtitleID: nil,
                    activeSubtitleID: nil,
                    subtitles: withSubtitle
                )
            ) == .noTarget
        )
    }

    @Test func contextResolverBoundaryButtonActionExitsBeforePremiumThenStartsDirectInput() {
        let targetID = UUID()

        #expect(
            VoiceInputMenuContextResolver.boundaryButtonAction(
                isVoiceScriptModeActive: true,
                hasActiveSpeechSession: false,
                isPremiumActive: false,
                directTargetSegmentID: nil
            ) == .exitCurrentMode
        )
        #expect(
            VoiceInputMenuContextResolver.boundaryButtonAction(
                isVoiceScriptModeActive: false,
                hasActiveSpeechSession: false,
                isPremiumActive: false,
                directTargetSegmentID: targetID
            ) == .presentPremiumPrompt
        )
        #expect(
            VoiceInputMenuContextResolver.boundaryButtonAction(
                isVoiceScriptModeActive: false,
                hasActiveSpeechSession: false,
                isPremiumActive: true,
                directTargetSegmentID: targetID
            ) == .startDirectInput(targetSegmentID: targetID)
        )
        #expect(
            VoiceInputMenuContextResolver.boundaryButtonAction(
                isVoiceScriptModeActive: false,
                hasActiveSpeechSession: false,
                isPremiumActive: true,
                directTargetSegmentID: nil
            ) == .noTarget
        )
    }

    @Test func contextResolverPrimaryToolbarButtonActionMatchesCurrentExitAndEntryRules() {
        let targetID = UUID()

        #expect(
            VoiceInputMenuContextResolver.primaryToolbarButtonAction(
                isPremiumActive: false,
                isVoiceScriptModeActive: true,
                hasActiveSpeechSession: true,
                hasActiveLiveVADSession: true,
                isVoiceInputPanelPresented: true,
                directTargetSegmentID: targetID
            ) == .presentPremiumPrompt
        )
        #expect(
            VoiceInputMenuContextResolver.primaryToolbarButtonAction(
                isPremiumActive: true,
                isVoiceScriptModeActive: false,
                hasActiveSpeechSession: false,
                hasActiveLiveVADSession: true,
                isVoiceInputPanelPresented: false,
                directTargetSegmentID: targetID
            ) == .exitCurrentMode
        )
        #expect(
            VoiceInputMenuContextResolver.primaryToolbarButtonAction(
                isPremiumActive: true,
                isVoiceScriptModeActive: false,
                hasActiveSpeechSession: false,
                hasActiveLiveVADSession: false,
                isVoiceInputPanelPresented: false,
                directTargetSegmentID: targetID
            ) == .startDirectInput(targetSegmentID: targetID)
        )
        #expect(
            VoiceInputMenuContextResolver.primaryToolbarButtonAction(
                isPremiumActive: true,
                isVoiceScriptModeActive: false,
                hasActiveSpeechSession: false,
                hasActiveLiveVADSession: false,
                isVoiceInputPanelPresented: false,
                directTargetSegmentID: nil
            ) == .noTarget
        )
    }

    @Test func contextResolverBoundaryPanelVisibilityTracksEitherPanelOrMarkedStart() {
        #expect(!VoiceInputMenuContextResolver.isBoundaryPanelVisible(
            isVoiceInputPanelPresented: false,
            startFrame: nil
        ))
        #expect(VoiceInputMenuContextResolver.isBoundaryPanelVisible(
            isVoiceInputPanelPresented: true,
            startFrame: nil
        ))
        #expect(VoiceInputMenuContextResolver.isBoundaryPanelVisible(
            isVoiceInputPanelPresented: false,
            startFrame: 24
        ))
    }

    @Test func directSpeechSessionWithoutBoundaryDraftKeepsBoundaryPanelHidden() {
        let segmentID = UUID()
        let state = VoiceInputMenuContextResolver.resolvePresentationState(
            selectedSubtitleID: segmentID,
            activeSubtitleID: segmentID,
            subtitles: [
                SubtitleSegment(
                    id: segmentID,
                    index: 1,
                    start: 0,
                    end: 1,
                    text: "Direct voice target"
                )
            ],
            isVoiceInputPanelPresented: false,
            startFrame: nil,
            forceVoiceInputPanel: false,
            didRequestForcedVoiceInputPanel: false,
            forceVoiceInputSpeechPanel: false,
            didRequestForcedVoiceInputSpeechPanel: false,
            hasActiveSpeechSession: true,
            forceVoiceInputLiveVADPanel: false,
            didRequestForcedVoiceInputLiveVADPanel: false,
            hasActiveLiveVADSession: false,
            isVideoLoaded: true,
            totalFrames: 90
        )

        #expect(!state.isBoundaryPanelVisible)
        #expect(state.directTargetSegmentID == segmentID)
    }

    @Test func contextResolverForcedBoundaryPanelRequiresSingleOutstandingRequest() {
        #expect(VoiceInputMenuContextResolver.shouldPresentForcedBoundaryPanel(
            forceVoiceInputPanel: true,
            didRequestForcedVoiceInputPanel: false
        ))
        #expect(!VoiceInputMenuContextResolver.shouldPresentForcedBoundaryPanel(
            forceVoiceInputPanel: false,
            didRequestForcedVoiceInputPanel: false
        ))
        #expect(!VoiceInputMenuContextResolver.shouldPresentForcedBoundaryPanel(
            forceVoiceInputPanel: true,
            didRequestForcedVoiceInputPanel: true
        ))
    }

    @Test func contextResolverForcedSpeechTargetRequiresForceNoPriorRequestNoActiveSession() {
        let targetID = UUID()

        #expect(VoiceInputMenuContextResolver.forcedSpeechTargetID(
            forceVoiceInputSpeechPanel: true,
            didRequestForcedVoiceInputSpeechPanel: false,
            hasActiveSpeechSession: false,
            selectedPendingPlaceholderID: targetID
        ) == targetID)

        #expect(VoiceInputMenuContextResolver.forcedSpeechTargetID(
            forceVoiceInputSpeechPanel: false,
            didRequestForcedVoiceInputSpeechPanel: false,
            hasActiveSpeechSession: false,
            selectedPendingPlaceholderID: targetID
        ) == nil)

        #expect(VoiceInputMenuContextResolver.forcedSpeechTargetID(
            forceVoiceInputSpeechPanel: true,
            didRequestForcedVoiceInputSpeechPanel: true,
            hasActiveSpeechSession: false,
            selectedPendingPlaceholderID: targetID
        ) == nil)

        #expect(VoiceInputMenuContextResolver.forcedSpeechTargetID(
            forceVoiceInputSpeechPanel: true,
            didRequestForcedVoiceInputSpeechPanel: false,
            hasActiveSpeechSession: true,
            selectedPendingPlaceholderID: targetID
        ) == nil)
    }

    @Test func contextResolverForcedLiveVADPanelRequiresForceNoSessionAndLoadedVideo() {
        #expect(VoiceInputMenuContextResolver.shouldPresentForcedLiveVADPanel(
            forceVoiceInputLiveVADPanel: true,
            didRequestForcedVoiceInputLiveVADPanel: false,
            hasActiveLiveVADSession: false,
            isVideoLoaded: true,
            totalFrames: 120
        ))
        #expect(!VoiceInputMenuContextResolver.shouldPresentForcedLiveVADPanel(
            forceVoiceInputLiveVADPanel: false,
            didRequestForcedVoiceInputLiveVADPanel: false,
            hasActiveLiveVADSession: false,
            isVideoLoaded: true,
            totalFrames: 120
        ))
        #expect(!VoiceInputMenuContextResolver.shouldPresentForcedLiveVADPanel(
            forceVoiceInputLiveVADPanel: true,
            didRequestForcedVoiceInputLiveVADPanel: true,
            hasActiveLiveVADSession: false,
            isVideoLoaded: true,
            totalFrames: 120
        ))
        #expect(!VoiceInputMenuContextResolver.shouldPresentForcedLiveVADPanel(
            forceVoiceInputLiveVADPanel: true,
            didRequestForcedVoiceInputLiveVADPanel: false,
            hasActiveLiveVADSession: true,
            isVideoLoaded: true,
            totalFrames: 120
        ))
        #expect(!VoiceInputMenuContextResolver.shouldPresentForcedLiveVADPanel(
            forceVoiceInputLiveVADPanel: true,
            didRequestForcedVoiceInputLiveVADPanel: false,
            hasActiveLiveVADSession: false,
            isVideoLoaded: false,
            totalFrames: 120
        ))
        #expect(!VoiceInputMenuContextResolver.shouldPresentForcedLiveVADPanel(
            forceVoiceInputLiveVADPanel: true,
            didRequestForcedVoiceInputLiveVADPanel: false,
            hasActiveLiveVADSession: false,
            isVideoLoaded: true,
            totalFrames: 0
        ))
    }

    @Test func contextResolverPresentationStateAssemblesCurrentVoiceInputRoutingTruth() {
        let selectedID = UUID()
        let activeID = UUID()
        let subtitles = [
            SubtitleSegment(id: UUID(), index: 1, start: 0, end: 1, text: "", isGap: true),
            SubtitleSegment(id: activeID, index: 2, start: 1, end: 2, text: "Active"),
            SubtitleSegment(
                id: selectedID,
                index: 3,
                start: 2,
                end: 3,
                text: AppUIStrings.voiceInputPendingText,
                isGap: false,
                source: VoiceInputPlaceholderPolicy.placeholderSource
            )
        ]

        let state = VoiceInputMenuContextResolver.resolvePresentationState(
            selectedSubtitleID: selectedID,
            activeSubtitleID: activeID,
            subtitles: subtitles,
            isVoiceInputPanelPresented: false,
            startFrame: 24,
            forceVoiceInputPanel: true,
            didRequestForcedVoiceInputPanel: false,
            forceVoiceInputSpeechPanel: true,
            didRequestForcedVoiceInputSpeechPanel: false,
            hasActiveSpeechSession: false,
            forceVoiceInputLiveVADPanel: true,
            didRequestForcedVoiceInputLiveVADPanel: false,
            hasActiveLiveVADSession: false,
            isVideoLoaded: true,
            totalFrames: 120
        )

        #expect(state.selectedPendingPlaceholderID == selectedID)
        #expect(state.isBoundaryPanelVisible)
        #expect(state.directTargetSegmentID == selectedID)
        #expect(state.shouldPresentForcedBoundaryPanel)
        #expect(state.forcedSpeechTargetID == selectedID)
        #expect(state.shouldPresentForcedLiveVADPanel)
    }

    @Test func contextResolverContextAssemblesMenuPresentationAndOverlapTruthTogether() {
        let selectedID = UUID()
        let activeID = UUID()
        let subtitles = [
            SubtitleSegment(id: UUID(), index: 1, start: 0, end: 1, text: "", isGap: true),
            SubtitleSegment(id: activeID, index: 2, start: 1, end: 2, text: "Active"),
            SubtitleSegment(
                id: selectedID,
                index: 3,
                start: 2,
                end: 3,
                text: AppUIStrings.voiceInputPendingText,
                isGap: false,
                source: VoiceInputPlaceholderPolicy.placeholderSource
            ),
            SubtitleSegment(index: 4, start: 4, end: 5, text: "Overlap target")
        ]
        let draftState = VoiceInputBoundaryDraftState(
            currentFrame: 75,
            totalFrames: 180,
            fps: 30,
            startFrame: 45
        )

        let context = VoiceInputMenuContextResolver.resolveContext(
            isVideoLoaded: true,
            totalFrames: 180,
            selectedSubtitleID: selectedID,
            activeSubtitleID: activeID,
            subtitles: subtitles,
            draftState: draftState,
            isVoiceInputPanelPresented: false,
            forceVoiceInputPanel: true,
            didRequestForcedVoiceInputPanel: false,
            forceVoiceInputSpeechPanel: true,
            didRequestForcedVoiceInputSpeechPanel: false,
            hasActiveSpeechSession: false,
            forceVoiceInputLiveVADPanel: true,
            didRequestForcedVoiceInputLiveVADPanel: false,
            hasActiveLiveVADSession: false
        )

        #expect(context.overlapsExistingSubtitle)
        #expect(context.menuState.overlapsExistingSubtitle)
        #expect(context.menuState.routes.first(where: { $0.kind == .voiceSegment })?.detail == AppUIStrings.voiceSegmentOverlapDetail)
        #expect(context.presentationState.selectedPendingPlaceholderID == selectedID)
        #expect(context.presentationState.directTargetSegmentID == selectedID)
        #expect(context.presentationState.shouldPresentForcedBoundaryPanel)
        #expect(context.presentationState.forcedSpeechTargetID == selectedID)
        #expect(context.presentationState.shouldPresentForcedLiveVADPanel)
    }
}
