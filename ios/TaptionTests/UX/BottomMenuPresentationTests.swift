import Testing
@testable import Taption

struct BottomMenuPresentationTests {
    @Test func selectedEnabledMenuUsesFluorescentPink() {
        #expect(BottomMenuItemPresentation.selectedTextHex == "#FF0AA8")
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: true,
                isSelected: true
            ) == BottomMenuItemPresentation.selectedTextHex
        )
    }

    @Test func pressedEnabledMenuUsesSameSelectedFeedback() {
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: true,
                isSelected: false,
                isPressed: true
            ) == BottomMenuItemPresentation.selectedTextHex
        )
    }

    @Test func disabledMenuStaysDimInsteadOfSelected() {
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: false,
                isSelected: true
            ) == BottomMenuItemPresentation.normalTextHex
        )
        #expect(BottomMenuItemPresentation.foregroundOpacity(isEnabled: false) == 0.30)
    }

    @Test func bottomMenuTextAndMenuGroupUseTrueVerticalCenter() {
        #expect(BottomMenuItemPresentation.loweredTextOffsetRatio == 0)
        #expect(BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: 34) == 0)
        #expect(BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: 30) == 0)
        #expect(BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: -34) == 0)
        #expect(BottomMenuItemPresentation.mainMenuVerticalCenterRatio == 0.5)
        #expect(BottomMenuItemPresentation.mainMenuCenterY(forContainerHeight: 44) == 22)
        #expect(BottomMenuItemPresentation.mainMenuCenterY(forContainerHeight: 60) == 30)
    }

    @Test func statusLogAcceptsUsefulMessagesAndSuppressesIdleText() {
        #expect(BottomMenuStatusPresentation.shouldEnqueue(AppUIStrings.localProjectSavingMessage))
        #expect(BottomMenuStatusPresentation.shouldEnqueue(AppUIStrings.subtitleUndoAppliedMessage))
        #expect(!BottomMenuStatusPresentation.shouldEnqueue(AppUIStrings.defaultStatusMessage))
        #expect(!BottomMenuStatusPresentation.shouldEnqueue(AppUIStrings.previewStatusMessage))
        #expect(!BottomMenuStatusPresentation.shouldEnqueue("  \n"))
    }

    @Test func padStatusLogFitsThreeRowsBetweenTouchpadBoundaryAndDeviceBottom() {
        let layout = BottomMenuStatusPresentation.padFooterLayout
        let footerHeight = EditorBottomMenuLayoutMetrics.minimumPadHeight
        let topMargin =
            (footerHeight - layout.stackHeight) / 2 + layout.verticalOffsetY
        let bottomMargin =
            (footerHeight - layout.stackHeight) / 2 - layout.verticalOffsetY

        #expect(layout.fontSize == BottomMenuStatusPresentation.fontSize - 1)
        #expect(layout.stackHeight <= footerHeight)
        #expect(abs(topMargin) < 0.001)
        #expect(bottomMargin >= 9)
    }

    @Test func statusLogKeepsNewestFirstCapsAtThreeAndSuppressesRapidDuplicates() {
        var state = BottomMenuStatusLogState()
        #expect(state.enqueue("One", now: 1) != nil)
        #expect(state.enqueue("Two", now: 1.1) != nil)
        #expect(state.enqueue("Two", now: 1.2) == nil)
        #expect(state.enqueue("Three", now: 1.3) != nil)
        #expect(state.enqueue("Four", now: 1.4) != nil)
        #expect(state.entries.map(\.message) == ["Four", "Three", "Two"])
        #expect(state.displayEntries.map(\.message) == ["Two", "Three", "Four"])
    }

    @Test func statusLogUsesThreeFixedRowsWithNewestAtTheVisualCenter() {
        #expect(BottomMenuStatusPresentation.maximumVisibleEntryCount == 3)
        #expect(BottomMenuStatusPresentation.lineHeight > 0)
        #expect(BottomMenuStatusPresentation.lineSpacing > 0)
        #expect(
            BottomMenuStatusPresentation.stackHeight
                == BottomMenuStatusPresentation.lineHeight * 3
                    + BottomMenuStatusPresentation.lineSpacing * 2
        )
        #expect(
            BottomMenuStatusPresentation.newestLineCenterOffsetY
                == -(BottomMenuStatusPresentation.lineHeight
                    + BottomMenuStatusPresentation.lineSpacing)
        )
    }

    @Test func statusLogExpiresEntriesAfterThreeSeconds() {
        var state = BottomMenuStatusLogState()
        let id = state.enqueue("Ready", now: 10)
        #expect(id != nil)
        state.prune(now: 12.99)
        #expect(state.entries.count == 1)
        state.prune(now: 13)
        #expect(state.entries.isEmpty)
    }

    @Test func dirtyProjectSaveUsesSystemRedInsteadOfSavedFeedbackPink() {
        #expect(BottomMenuSavePresentation.dirtyTextHex == "#FF3B30")
    }

    @Test func vadMenuFollowsAutoCaption() throws {
        let allItems = BottomMenuItemID.allCases
        let sttIndex = try #require(allItems.firstIndex(of: .stt))
        let vadIndex = try #require(allItems.firstIndex(of: .vad))

        #expect(vadIndex == sttIndex + 1)
        #expect(BottomMenuItemID.vad.rawValue == "vad")
    }

    @Test func progressBarKeepsSmallRecognitionProgressVisible() {
        #expect(BottomMenuProgressPresentation.barHeight == 4)
        #expect(BottomMenuProgressPresentation.progressUsesLayoutNeutralOverlay)
        #expect(BottomMenuProgressPresentation.progressLayerZIndex > 0)
        #expect(BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: false))
        #expect(!BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: true))
        #expect(
            !BottomMenuProgressPresentation.usesSolidSTTActivityTint(
                isRecognizing: true,
                showsInlineProgress: true
            )
        )
        #expect(
            BottomMenuProgressPresentation.usesSolidSTTActivityTint(
                isRecognizing: true,
                showsInlineProgress: false
            )
        )
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.12) == 0.22)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.62) == 0.62)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(1.7) == 1)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(.nan) == 0.22)
    }

    @Test func videoAnalysisBarSharesRecognitionProgressPresentation() {
        // The Video Analysis (클립 분석) bar is rendered by the same
        // BottomMenuInlineProgressBar as Auto Caption, so it inherits the shared
        // fill contract: a published clip-analysis fraction maps to a proportional
        // fill, a tiny fraction stays visible, and a complete fraction fills the
        // track. The show/hide gate (clipAnalysisProgress != nil) and the raw
        // fraction pass-through live in BottomMenuTextLabel / BottomMenuTextButton
        // and stay SwiftUI-only, mirroring the recognition bar's view-level gating.
        #expect(BottomMenuProgressPresentation.barHeight == 4)
        #expect(BottomMenuProgressPresentation.progressLayerZIndex > 0)
        // Analysis just started: 0 (and any sub-threshold fraction) keeps a sliver visible.
        #expect(
            BottomMenuProgressPresentation.visibleFillFraction(0)
                == BottomMenuProgressPresentation.minimumVisibleFillFraction
        )
        // Mid analysis: the real fraction passes straight through.
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.5) == 0.5)
        // Complete / overshoot: clamps to a full track.
        #expect(BottomMenuProgressPresentation.visibleFillFraction(1) == 1)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(1.4) == 1)
    }

    @Test func vadRunKeepsVideoAnalysisIndicatorAtZero() {
        // While VAD (speech-region) analysis runs, the video-analysis indicator
        // must read 0 / off — VAD and video/cut analysis are separate modes
        // (owner: "vad 분석시 영상 분석 값은 0으로").
        #expect(
            BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: true,
                clipAnalysisProgress: nil
            ) == false
        )
        // A VAD run never publishes clipAnalysisProgress, but even a stale value
        // must not be misread as VAD lighting up video analysis: only a real
        // clip/cut analysis fraction counts.
        #expect(
            BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: false,
                clipAnalysisProgress: 0
            ) == true
        )
        #expect(
            BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: false,
                clipAnalysisProgress: 0.5
            ) == true
        )
        // Idle: nothing running.
        #expect(
            BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: false,
                clipAnalysisProgress: nil
            ) == false
        )
    }

    @Test func exitMenuUsesTextOnlyChromeInsteadOfDestructiveRole() {
        #expect(BottomMenuItemPresentation.exitChromePolicy == "textOnly")
        #expect(BottomMenuItemPresentation.exitButtonRole == nil)
    }

    @Test func installedMediumCanStartWithPinnedRuntimeDownload() throws {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            installedModelIDs: [.mediumMultilingual],
            detailText: "Medium Multilingual ready"
        )
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)
        )

        #expect(WhisperRecognitionMenuPresentation.canDownloadModel(.mediumMultilingual))
        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(state))
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: state,
                descriptor: descriptor
            ) == "Medium Multilingual · downloaded"
        )
        #expect(
            WhisperRecognitionMenuPresentation.modelTitle(
                for: descriptor,
                state: state
            ) == "Medium Multilingual · downloaded"
        )
    }

    @Test func uninstalledMediumShowsPinnedDownloadAvailable() throws {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            detailText: "Whisper ready"
        )
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)
        )

        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(state))
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: state,
                descriptor: descriptor
            ) == "Medium Multilingual · not downloaded"
        )
        #expect(
            WhisperRecognitionMenuPresentation.modelTitle(
                for: descriptor,
                state: state
            ) == "Medium Multilingual"
        )
    }

    @Test func downloadableSmallCanStartFromCompactMenuBeforeInstall() throws {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            detailText: "Whisper ready"
        )
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .smallMultilingual)
        )

        #expect(WhisperRecognitionMenuPresentation.canDownloadModel(.smallMultilingual))
        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(state))
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: state,
                descriptor: descriptor
            ) == "Small Multilingual · not downloaded"
        )
        #expect(
            WhisperRecognitionMenuPresentation.modelTitle(
                for: descriptor,
                state: state
            ) == "Small Multilingual"
        )
    }

    @Test func sttPopupPromptsForMissingModelsAndExposesPerRowActions() {
        let missing = WhisperRecognitionMenuState(selectedModelID: .smallMultilingual)
        #expect(STTRecognitionPopupInteractionPolicy.startTap(state: missing) == .promptSTT1Download)
        #expect(STTRecognitionPopupInteractionPolicy.stt2Tap(enabled: true, state: missing) == .promptSTT2Download)

        let installed = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual, .largeV3TurboSTT2]
        )
        #expect(STTRecognitionPopupInteractionPolicy.startTap(state: installed) == .startRecognition)
        #expect(STTRecognitionPopupInteractionPolicy.stt2Tap(enabled: true, state: installed) == .setSTT2(true))
        #expect(STTRecognitionPopupInteractionPolicy.modelRowActions(
            isInstalled: false,
            isDownloading: false,
            hasUpdate: false
        ) == [.download])
        #expect(STTRecognitionPopupInteractionPolicy.modelRowActions(
            isInstalled: false,
            isDownloading: true,
            hasUpdate: false
        ) == [.cancel])
        #expect(STTRecognitionPopupInteractionPolicy.modelRowActions(
            isInstalled: true,
            isDownloading: false,
            hasUpdate: true
        ) == [.update, .delete])
    }

    @Test func appleSpeechModelIsEnabledOnlyWhenIOS26RuntimeIsAvailable() {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .appleSpeechTranscriber
        )

        #expect(
            !WhisperRecognitionMenuPresentation.isModelSelectable(
                .appleSpeechTranscriber,
                appleSpeechStatus: .requiresIOS26
            )
        )
        #expect(
            !WhisperRecognitionMenuPresentation.canStartRecognition(
                state,
                appleSpeechStatus: .requiresIOS26
            )
        )
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(
                state: state,
                appleSpeechStatus: .requiresIOS26
            ) == .promptSTT1Download
        )
        #expect(
            WhisperRecognitionMenuPresentation.isModelSelectable(
                .appleSpeechTranscriber,
                appleSpeechStatus: .available
            )
        )
        #expect(
            WhisperRecognitionMenuPresentation.canStartRecognition(
                state,
                appleSpeechStatus: .available
            )
        )
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(
                state: state,
                appleSpeechStatus: .available
            ) == .startRecognition
        )
        #expect(
            !WhisperRecognitionMenuPresentation.canDownloadModel(
                .appleSpeechTranscriber
            )
        )
        #expect(
            !WhisperRecognitionMenuPresentation.canDeleteModel(
                .appleSpeechTranscriber
            )
        )
    }
}
