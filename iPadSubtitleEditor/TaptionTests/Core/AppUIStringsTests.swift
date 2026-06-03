import Testing
@testable import Taption

struct AppUIStringsTests {
    @Test func backgroundWidthModeLabelsSwapWithoutChangingStoredModes() {
        #expect(AppUIStrings.subtitleStyleBackgroundWidthModeManualTitle == "Fit")
        #expect(AppUIStrings.subtitleStyleBackgroundWidthModeFitTitle == "Manual")
        #expect(AppUIStrings.subtitleStyleBackgroundFitTitle == "Manual Width")
        #expect(SubtitleBackgroundWidthMode.manual.rawValue == "manual")
        #expect(SubtitleBackgroundWidthMode.fit.rawValue == "fit")
    }

    @Test func userFacingStringsRemainAscii() {
        for value in AppUIStrings.userFacingStrings {
            #expect(isAscii(value))
        }

        let formattedSamples = [
            AppUIStrings.fileOpenFailed("permission denied"),
            AppUIStrings.photoVideoOpenFailed("permission denied"),
            AppUIStrings.pairedFilesMessage(2),
            AppUIStrings.loadedVideoAndSrtMessage(videoCount: 1, srtCount: 2),
            AppUIStrings.loadedVideoAndTextMessage(videoCount: 1, textCount: 2),
            AppUIStrings.loadedSrtAndTextMessage(srtCount: 1, textCount: 2),
            AppUIStrings.loadedVideoSrtAndTextMessage(videoCount: 1, srtCount: 2, textCount: 3),
            AppUIStrings.loadedVideoMessage(1),
            AppUIStrings.loadedSrtMessage(3),
            AppUIStrings.loadedTextMessage(2),
            AppUIStrings.projectLoadedMessage("sample.aissproj", subtitleCount: 2),
            AppUIStrings.projectLoadFailed("missing final.srt"),
            AppUIStrings.projectFinalTrackSavedMessage("final.srt"),
            AppUIStrings.projectFinalTrackSaveFailed("permission denied"),
            AppUIStrings.openRecentProjectAccessibility("sample.aissproj"),
            AppUIStrings.recentProjectsTitle,
            AppUIStrings.recentProjectUnavailableMessage,
            AppUIStrings.editorLayoutHorizontalResizeHandleTitle,
            AppUIStrings.editorLayoutHorizontalResizeHandleHint,
            AppUIStrings.editorLayoutVerticalResizeHandleTitle,
            AppUIStrings.editorLayoutVerticalResizeHandleHint,
            AppUIStrings.voiceSegmentPanelTitle,
            AppUIStrings.voiceSegmentRouteTitle,
            AppUIStrings.voiceMenuLoadVideoDetail,
            AppUIStrings.voiceMenuSelectedPlaceholderDetail,
            AppUIStrings.voiceMenuGapReadyDetail,
            AppUIStrings.voiceMenuMovePlayheadIntoGapDetail,
            AppUIStrings.voiceSegmentReadyDetail,
            AppUIStrings.voiceSegmentPendingDetail,
            AppUIStrings.voiceSegmentOverlapDetail,
            AppUIStrings.voiceSegmentMinimumSpanDetail,
            AppUIStrings.voiceSegmentRouteNeedsVideoDetail,
            AppUIStrings.voiceSegmentMoveIntoGapDetail,
            AppUIStrings.voiceSegmentCreatePlaceholderDetail,
            AppUIStrings.voiceSegmentMarkStartTitle,
            AppUIStrings.voiceSegmentCreateTitle,
            AppUIStrings.voiceSegmentCancelTitle,
            AppUIStrings.voiceSegmentStartTitle,
            AppUIStrings.voiceSegmentCurrentTitle,
            AppUIStrings.voiceSegmentDurationTitle,
            AppUIStrings.voiceSegmentStartMarkedMessage,
            AppUIStrings.voiceSegmentCreatedMessage,
            AppUIStrings.voiceSegmentUnavailableMessage,
            AppUIStrings.voiceInputRouteNeedsVideoDetail,
            AppUIStrings.voiceInputRouteCreatePlaceholderDetail,
            AppUIStrings.voiceInputRouteSelectedPlaceholderDetail,
            AppUIStrings.voiceScriptRouteTitle,
            AppUIStrings.voiceScriptRouteNeedsVideoDetail,
            AppUIStrings.voiceScriptRouteReadyDetail,
            AppUIStrings.voiceScriptAuthoringTitle,
            AppUIStrings.voiceInputOpenVideoTitle,
            AppUIStrings.voiceRouteAvailabilityReadyTitle,
            AppUIStrings.voiceRouteAvailabilityNextTitle,
            AppUIStrings.voiceRouteAvailabilityBlockedTitle,
            AppUIStrings.voiceInputLiveVADQuickStartTitle,
            AppUIStrings.voiceInputLiveVADPanelTitle,
            AppUIStrings.voiceInputLiveVADReadyDetail,
            AppUIStrings.voiceInputLiveVADNeedsVideoDetail,
            AppUIStrings.voiceInputLiveVADRequestingPermissionsDetail,
            AppUIStrings.voiceInputLiveVADListeningDetail,
            AppUIStrings.voiceInputLiveVADTranscribingDetail,
            AppUIStrings.voiceInputLiveVADDurationTitle,
            AppUIStrings.voiceInputLiveVADDetectedTitle,
            AppUIStrings.voiceInputLiveVADDetectorTitle,
            AppUIStrings.voiceInputLiveVADSourceTitle,
            AppUIStrings.voiceInputLiveVADStartTitle,
            AppUIStrings.voiceInputLiveVADStopTitle,
            AppUIStrings.voiceInputLiveVADDetectorDefaultLabel,
            AppUIStrings.voiceInputLiveVADCancelledMessage,
            AppUIStrings.voiceInputLiveVADUnavailableMessage,
            AppUIStrings.voiceInputSpeechPanelTitle,
            AppUIStrings.voiceInputSpeechReadyDetail,
            AppUIStrings.voiceInputSpeechRequestingPermissionsDetail,
            AppUIStrings.voiceInputSpeechListeningDetail,
            AppUIStrings.voiceInputSpeechFinalizingDetail,
            AppUIStrings.voiceInputSpeechSegmentTitle,
            AppUIStrings.voiceInputSpeechDurationTitle,
            AppUIStrings.voiceInputSpeechTranscriptTitle,
            AppUIStrings.voiceInputSpeechSourceTitle,
            AppUIStrings.settingsAdPrivacyOptionsTitle,
            AppUIStrings.settingsAdPrivacyOptionsDetail,
            AppUIStrings.settingsAdPrivacyOptionsActionTitle,
            AppUIStrings.settingsTemporaryStorageTitle,
            AppUIStrings.settingsTemporaryStorageDetail,
            AppUIStrings.settingsTemporaryStorageRefreshTitle,
            AppUIStrings.temporaryStorageClearedMessage(bytes: "128 MB", fileCount: 12),
            AppUIStrings.voiceInputSpeechTranscriptPlaceholder,
            AppUIStrings.voiceInputSpeechStartListeningTitle,
            AppUIStrings.voiceInputSpeechStopTitle,
            AppUIStrings.voiceInputSpeechOKTitle,
            AppUIStrings.voiceInputSpeechReviewDetail,
            AppUIStrings.voiceInputSpeechAppliedMessage,
            AppUIStrings.voiceInputSpeechCancelledMessage,
            AppUIStrings.voiceInputSpeechUnavailableMessage,
            AppUIStrings.voiceScriptAuthoringReadyMessage,
            AppUIStrings.voiceScriptAuthoringStoppedMessage,
            AppUIStrings.voiceScriptAuthoringUnavailableMessage,
            AppUIStrings.voiceInputVADSegmentsUnavailableMessage,
            AppUIStrings.voiceInputVADSegmentsAppliedMessage(2),
            AppUIStrings.voiceInputSpeechFailureDetail(.speechPermissionDenied),
            AppUIStrings.voiceInputSpeechFailureDetail(.microphonePermissionDenied),
            AppUIStrings.voiceInputSpeechFailureDetail(.onDeviceRecognitionUnavailable),
            AppUIStrings.voiceInputSpeechFailureDetail(.recognizerUnavailable),
            AppUIStrings.voiceInputSpeechFailureDetail(.notSupportedInSimulator),
            AppUIStrings.voiceInputSpeechFailureDetail(.noSpeechDetected),
            AppUIStrings.voiceInputSpeechFailureDetail(.runtimeError),
            AppUIStrings.voiceInputSpeechFailureMessage(.speechPermissionDenied),
            AppUIStrings.voiceInputSpeechFailureMessage(.microphonePermissionDenied),
            AppUIStrings.voiceInputSpeechFailureMessage(.onDeviceRecognitionUnavailable),
            AppUIStrings.voiceInputSpeechFailureMessage(.recognizerUnavailable),
            AppUIStrings.voiceInputSpeechFailureMessage(.notSupportedInSimulator),
            AppUIStrings.voiceInputSpeechFailureMessage(.noSpeechDetected),
            AppUIStrings.voiceInputSpeechFailureMessage(.runtimeError),
            AppUIStrings.voiceInputLiveVADFailureDetail(.speechPermissionDenied),
            AppUIStrings.voiceInputLiveVADFailureDetail(.microphonePermissionDenied),
            AppUIStrings.voiceInputLiveVADFailureDetail(.onDeviceRecognitionUnavailable),
            AppUIStrings.voiceInputLiveVADFailureDetail(.recognizerUnavailable),
            AppUIStrings.voiceInputLiveVADFailureDetail(.notSupportedInSimulator),
            AppUIStrings.voiceInputLiveVADFailureDetail(.noSpeechDetected),
            AppUIStrings.voiceInputLiveVADFailureDetail(.transcriptionFailed),
            AppUIStrings.voiceInputLiveVADFailureDetail(.runtimeError),
            AppUIStrings.voiceInputLiveVADFailureMessage(.speechPermissionDenied),
            AppUIStrings.voiceInputLiveVADFailureMessage(.microphonePermissionDenied),
            AppUIStrings.voiceInputLiveVADFailureMessage(.onDeviceRecognitionUnavailable),
            AppUIStrings.voiceInputLiveVADFailureMessage(.recognizerUnavailable),
            AppUIStrings.voiceInputLiveVADFailureMessage(.notSupportedInSimulator),
            AppUIStrings.voiceInputLiveVADFailureMessage(.noSpeechDetected),
            AppUIStrings.voiceInputLiveVADFailureMessage(.transcriptionFailed),
            AppUIStrings.voiceInputLiveVADFailureMessage(.runtimeError),
            AppUIStrings.videoLoadedMessage("sample.mp4"),
            AppUIStrings.photoVideoLoadedMessage("Photos Video.mov"),
            AppUIStrings.srtLoadedMessage("sample.srt", subtitleCount: 12),
            AppUIStrings.textSeedLoadedMessage("script.txt", subtitleCount: 4),
            AppUIStrings.srtLoadFailed("parse error"),
            AppUIStrings.textSeedLoadFailed("encoding error"),
            AppUIStrings.autoCaptionImportedMessage(3),
            AppUIStrings.subtitleTextEditedMessage,
            AppUIStrings.subtitleRowDeletedMessage,
            AppUIStrings.srtExportCompletedMessage("sample.srt"),
            AppUIStrings.srtExportFailed("disk full"),
            AppUIStrings.subtitleAutosaveRecoveryTitle,
            AppUIStrings.subtitleAutosaveRecoveryRestoreTitle,
            AppUIStrings.subtitleAutosaveRecoveryLaterTitle,
            AppUIStrings.subtitleAutosaveRecoverySourceTitle,
            AppUIStrings.subtitleAutosaveRecoverySavedTitle,
            AppUIStrings.subtitleAutosaveRecoverySubtitleCountTitle,
            AppUIStrings.subtitleAutosaveRecoveryChangedCountTitle,
            AppUIStrings.subtitleAutosaveRecoveryAppliedMessage,
            AppUIStrings.subtitleAutosaveRecoveryDetail(
                sourceDisplayName: "sample.srt",
                savedAt: "2026-05-31 12:34:56"
            ),
            AppUIStrings.homeBannerAdTitle,
            AppUIStrings.homeBannerAdDetail,
            AppUIStrings.homeBannerAdUnitTitle,
            AppUIStrings.exportAdGateTitle,
            AppUIStrings.exportAdGateDetail,
            AppUIStrings.exportAdGateSaveTitle,
            AppUIStrings.exportAdGateSaveAsTitle,
            AppUIStrings.exportAdGateChangedSubtitleCountTitle,
            AppUIStrings.exportAdGateTextChangeCountTitle,
            AppUIStrings.exportAdGateTimingChangeCountTitle,
            AppUIStrings.exportAdGateCurrentFileTitle,
            AppUIStrings.exportAdGateSaveAsFileTitle,
            AppUIStrings.exportAdGateCurrentFileFallback,
            AppUIStrings.subtitleStyleSpeakerAvatarImportFailed("permission denied"),
            AppUIStrings.subtitleStyleSpeakerAvatarSaveFailed("disk full"),
            AppUIStrings.subtitleStyleFontImportSuccess("Demo Regular"),
            AppUIStrings.subtitleStyleFontImportFailed("invalid font")
        ]

        for value in formattedSamples {
            #expect(isAscii(value))
        }
    }

    @Test func homeMenuTitlesStaySimpleAndEnglish() {
        #expect(AppUIStrings.homeMenuTitles == [
            "Open File",
            "Open Video",
            "Open Project",
            "Help",
            "Exit"
        ])

        for value in AppUIStrings.homeMenuTitles {
            #expect(isAscii(value))
        }
    }

    @Test func pairedFileStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.openFilesMenuTitle == "Open File")
        #expect(AppUIStrings.pairedFilesMessage(2) == "2 matching filename pairs opened together.")
        #expect(AppUIStrings.fileOpenFailed("permission denied").contains("permission denied"))
    }

    @Test func timelineTrackpadHintMentionsFingerModes() {
        #expect(AppUIStrings.timelineTrackpadHint.contains("One finger pans"))
        #expect(AppUIStrings.timelineTrackpadHint.contains("press and hold"))
        #expect(AppUIStrings.timelineTrackpadHint.contains("pinch zoom"))
        #expect(AppUIStrings.timelineTrackpadPlayheadLockedHint.contains("Playhead move armed"))
        #expect(AppUIStrings.timelineTrackpadPlayheadLockedHint.contains("Pinch zoom paused"))
    }

    @Test func segmentLongPressMergeButtonsMatchRequestedTouchWidgetCopy() {
        #expect(AppUIStrings.segmentLongPressMergeOverwriteTitle == "over write")
        #expect(AppUIStrings.segmentLongPressMergeMergeTitle == "merger")
    }

    @Test func segmentSelectionActionButtonsStayEnglishAndActionable() {
        #expect(AppUIStrings.segmentSelectionActionMergeTitle == "Merge")
        #expect(AppUIStrings.segmentSelectionActionOverwriteTitle == "Overwrite")
        #expect(AppUIStrings.segmentSelectionActionMoveTitle == "Move")
        #expect(AppUIStrings.segmentSelectionActionDeleteTitle == "Delete")
    }

    @Test func subtitleEditorButtonLabelsUseRequestedRelabeling() {
        #expect(AppUIStrings.silenceSegmentDeleteTitle == "Del")
        #expect(AppUIStrings.splitMenuTitle == "Add")
        #expect(AppUIStrings.addRowMenuTitle == "Sub")
        #expect(AppUIStrings.addSilenceSubtitleTitle == "Sub")
    }

    @Test func editorLayoutStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.editorLayoutHorizontalResizeHandleTitle == "Resize subtitle and video")
        #expect(AppUIStrings.editorLayoutHorizontalResizeHandleHint == "Drag the subtitle editor scrollbar sideways to resize the subtitle editor and video player")
        #expect(AppUIStrings.editorLayoutVerticalResizeHandleTitle == "Resize subtitle and timeline")
        #expect(AppUIStrings.editorLayoutVerticalResizeHandleHint == "Drag the horizontal gray handle under the video player to resize the subtitle editor and timeline")
        #expect(AppUIStrings.videoCenterPlaybackToggleTitle == "Play or pause video")
    }

    @Test func videoInfoStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.videoInfoTitle == "Video Information")
        #expect(AppUIStrings.videoInfoFileSizeTitle == "File Size")
        #expect(AppUIStrings.videoInfoRecordedTitle == "Recording Date")
        #expect(AppUIStrings.videoInfoCameraTitle == "Camera Model")
        #expect(AppUIStrings.videoInfoLocationTitle == "GPS Location")
        #expect(AppUIStrings.videoInfoFPSTitle.contains("Frame Rate"))
        #expect(AppUIStrings.videoInfoUnavailableValue == "Information not available")
    }

    @Test func autosaveRecoveryStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.subtitleAutosaveRecoveryTitle == "Restore Autosave Backup")
        #expect(AppUIStrings.subtitleAutosaveRecoveryRestoreTitle == "Restore")
        #expect(AppUIStrings.subtitleAutosaveRecoveryLaterTitle == "Later")
        #expect(AppUIStrings.subtitleAutosaveRecoveryAppliedMessage == "Autosave backup restored. Save to keep it.")
        #expect(
            AppUIStrings.subtitleAutosaveRecoveryDetail(
                sourceDisplayName: "sample.srt",
                savedAt: "2026-05-31 12:34:56"
            ).contains("Restore it now?")
        )
    }

    @Test func settingsStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.settingsMenuTitle == "Settings")
        #expect(AppUIStrings.settingsPanelTitle == "Settings")
        #expect(AppUIStrings.settingsInvertTrackpadDirectionTitle == "Invert Trackpad Direction")
        #expect(AppUIStrings.settingsTrackpadHorizontalSensitivityTitle == "Trackpad Horizontal Sensitivity")
        #expect(AppUIStrings.settingsTrackpadHorizontalSensitivityDetail.contains("0 is 1.00x"))
        #expect(AppUIStrings.settingsTrackpadToolColumnSideTitle == "Trackpad Widget Side")
        #expect(AppUIStrings.settingsTrackpadToolColumnSideLeftTitle == "Left")
        #expect(AppUIStrings.settingsTrackpadToolColumnSideRightTitle == "Right")
        #expect(AppUIStrings.settingsPlaybackWidgetPositionTitle == "Main Playback Widget Position")
        #expect(AppUIStrings.settingsPlaybackWidgetPositionBottomTitle == "Bottom")
        #expect(AppUIStrings.settingsPlaybackWidgetPositionTopTitle == "Top")
        #expect(AppUIStrings.settingsTextSizeTitle == "Editing Screen Text Size")
        #expect(AppUIStrings.settingsFooterNote.contains("-5 to +5"))
        #expect(AppUIStrings.settingsRecordingQualityTitle == "Voice Recording Quality")
        #expect(AppUIStrings.settingsRecordingFormatTitle == "Voice Recording Format")
        #expect(AppUIStrings.settingsVoiceInputMicrophoneGainTitle == "Microphone Gain")
        #expect(AppUIStrings.settingsVoiceInputMicrophoneGainDetail.contains("0 dB"))
        #expect(AppUIStrings.settingsWaveformFloorTitle == "Waveform Floor")
        #expect(AppUIStrings.settingsWaveformHeightTitle == "Waveform Height")
        #expect(AppUIStrings.settingsWaveformResolutionTitle == "Waveform Resolution")
        #expect(AppUIStrings.settingsDiamondHandlePositionTitle == "Timeline Diamond Handle Position")
        #expect(AppUIStrings.settingsDiamondHandlePositionAboveTitle == "Above")
        #expect(AppUIStrings.settingsDiamondHandlePositionBelowTitle == "Below")
        #expect(AppUIStrings.settingsDiamondHandlePositionBothTitle == "Both")
        #expect(AppUIStrings.settingsVoiceInputLanguageTitle == "Speech Recognition Language")
        #expect(AppUIStrings.settingsVoiceInputLanguageDevicePrefix == "Device Language")
        #expect(AppUIStrings.settingsSubtitleSaveFormatTitle == "Subtitle Save Format")
        #expect(AppUIStrings.settingsSubtitleSaveFormatPlainTitle == "Plain")
        #expect(AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle == "Speaker Colors")
        #expect(AppUIStrings.settingsSilenceRemovalThresholdTitle == "Silence Removal")
        #expect(AppUIStrings.settingsAppliedMessage == "Settings updated.")
        #expect(AppUIStrings.settingsDefaultTitle == "Default")
        #expect(AppUIStrings.settingsSaveTitle == "Save")
        #expect(AppUIStrings.settingsDefaultLoadedMessage == "Settings default loaded.")
        #expect(AppUIStrings.settingsSavedMessage == "Settings saved.")
        #expect(AppUIStrings.settingsSaveFailed("disk full").contains("disk full"))
    }

    @Test func captionExportPresetStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.subtitleVideoExportPresetHDTitle == "[HD] 1280")
        #expect(AppUIStrings.subtitleVideoExportPresetFHDTitle == "[FHD] 1920")
        #expect(AppUIStrings.subtitleVideoExportPresetUHDTitle == "[UHD] 3840")
        #expect(AppUIStrings.subtitleVideoExportAutoWidthDetail.contains("FHD require Premium"))
        #expect(AppUIStrings.videoWithSubtitlesExportButtonTitle == "Export Video with Subtitles")
        #expect(AppUIStrings.videoWithSubtitlesExportCompletedMessage("clip.mp4").contains("clip.mp4"))
        #expect(AppUIStrings.videoWithSubtitlesExportSavedToPhotosMessage("clip.mp4").contains("Photos"))
        #expect(AppUIStrings.subtitleVideoExportSavedToPhotosMessage("clip.mov").contains("Photos"))
        #expect(AppUIStrings.fcpxmlExportMenuTitle == "FCPXML")
        #expect(AppUIStrings.fcpxmlExportIncludeVideoMenuTitle == "Include Video")
        #expect(AppUIStrings.fcpxmlExportExcludeVideoMenuTitle == "Exclude Video")
        #expect(AppUIStrings.fcpxmlExportIPadMenuTitle == "For iPad")
        #expect(AppUIStrings.fcpxmlExportMacBookMenuTitle == "For Mac")
        #expect(AppUIStrings.fcpxmlExportSRTSaveMessage.contains("automatically"))
        #expect(AppUIStrings.fcpxmlExportReadyMessage("clip.fcpxml").contains("clip.fcpxml"))
        #expect(AppUIStrings.fcpxmlExportPhotosUnsupportedMessage.contains("Files video"))
    }

    @Test func voiceBoundaryStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.voiceMenuTitle == "Voice")
        #expect(AppUIStrings.voiceSegmentPanelTitle == "Voice")
        #expect(AppUIStrings.voiceSegmentRouteTitle == "Voice Segment")
        #expect(AppUIStrings.voiceScriptRouteTitle == "Script Authoring")
        #expect(AppUIStrings.voiceScriptAuthoringTitle == "Script")
        #expect(AppUIStrings.voiceInputOpenVideoTitle == "Open Video")
        #expect(AppUIStrings.voiceRouteAvailabilityReadyTitle == "Ready")
        #expect(AppUIStrings.voiceRouteAvailabilityNextTitle == "Next")
        #expect(AppUIStrings.voiceRouteAvailabilityBlockedTitle == "Blocked")
        #expect(AppUIStrings.voiceInputLiveVADQuickStartTitle == "Live VAD")
        #expect(AppUIStrings.voiceSegmentMarkStartTitle == "Mark Start")
        #expect(AppUIStrings.voiceSegmentCreateTitle == "Create Segment")
        #expect(AppUIStrings.voiceInputPendingText == "Voice input pending")
    }

    @Test func voiceSpeechStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.voiceInputSpeechPanelTitle == "Voice Input")
        #expect(AppUIStrings.voiceInputLiveVADPanelTitle == "Voice Capture")
        #expect(AppUIStrings.voiceInputLiveVADStartTitle == "Start")
        #expect(AppUIStrings.voiceInputLiveVADStopTitle == "Stop")
        #expect(AppUIStrings.voiceInputLiveVADDetectorDefaultLabel == "WebRTC VAD (BSD)")
        #expect(AppUIStrings.voiceInputSpeechStartListeningTitle == "Start Listening")
        #expect(AppUIStrings.voiceInputSpeechStopTitle == "Stop")
        #expect(AppUIStrings.voiceInputSpeechOKTitle == "OK")
        #expect(AppUIStrings.voiceInputSpeechCurrentSubtitleTitle == "Current Subtitle")
        #expect(AppUIStrings.voiceInputSpeechReviewDetail.contains("tap OK"))
        #expect(AppUIStrings.voiceInputSpeechReadyDetail.contains("Start Listening"))
        #expect(AppUIStrings.voiceInputSpeechTranscriptPlaceholder.contains("Start Listening"))
        #expect(!AppUIStrings.voiceInputSpeechReadyDetail.localizedCaseInsensitiveContains("special"))
        #expect(!AppUIStrings.voiceInputSpeechTranscriptPlaceholder.localizedCaseInsensitiveContains("special"))
        #expect(!AppUIStrings.voiceInputSpeechReviewDetail.localizedCaseInsensitiveContains("retry"))
        #expect(!AppUIStrings.voiceInputSpeechUnavailableMessage.localizedCaseInsensitiveContains("retry"))
        #expect(AppUIStrings.voiceInputVADSegmentsUnavailableMessage == "Voice subtitles unavailable.")
        #expect(AppUIStrings.voiceInputVADSegmentsAppliedMessage(2) == "2 voice subtitles added.")
    }

    @Test func speakerAvatarBackgroundStringsExposeNoBackgroundOption() {
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarBorderTitle == "Background")
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarBorderOnTitle == "On")
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarBorderOffTitle == "No Background")
    }

    @Test func subtitleStyleIconAlignmentStringsStayEnglish() {
        #expect(AppUIStrings.subtitleStyleIconAlignmentTitle == "Icon Alignment")
        #expect(AppUIStrings.subtitleStyleIconAlignmentOffTitle == "Off")
        #expect(AppUIStrings.subtitleStyleIconAlignmentLongestLineTitle == "Longest Line")
        #expect(AppUIStrings.subtitleStyleSaveTitle == "Save")
        #expect(AppUIStrings.subtitleStyleFontAddTitle == "Add")
        #expect(AppUIStrings.subtitleStyleSavedMessage == "Subtitle style saved.")
        #expect(AppUIStrings.subtitleStyleSaveFailed("disk full").contains("disk full"))
        #expect(AppUIStrings.subtitleStyleFontImportFailed("invalid").contains("invalid"))
        #expect(!AppUIStrings.captionTranslationSourceStrings.contains("Import / Save"))
    }

    @Test func translationSourceSetsCoverPopupAndWaveformSurface() {
        #expect(AppUIStrings.menuAndSettingsTranslationSourceStrings.contains(AppUIStrings.settingsWaveformFloorTitle))
        #expect(AppUIStrings.menuAndSettingsTranslationSourceStrings.contains(AppUIStrings.settingsWaveformResolutionTitle))
        #expect(AppUIStrings.menuAndSettingsTranslationSourceStrings.contains(AppUIStrings.settingsTrackpadToolColumnSideTitle))
        #expect(AppUIStrings.menuAndSettingsTranslationSourceStrings.contains(AppUIStrings.settingsTrackpadHorizontalSensitivityTitle))
        #expect(AppUIStrings.menuAndSettingsTranslationSourceStrings.contains(AppUIStrings.settingsPlaybackWidgetPositionTitle))
        #expect(AppUIStrings.menuAndSettingsTranslationSourceStrings.contains(AppUIStrings.settingsDefaultTitle))
        #expect(AppUIStrings.menuAndSettingsTranslationSourceStrings.contains(AppUIStrings.settingsSaveTitle))
        #expect(AppUIStrings.menuAndSettingsTranslationSourceStrings.contains(AppUIStrings.fcpxmlExportMenuTitle))
        #expect(AppUIStrings.appUITranslationSourceStrings.contains(AppUIStrings.fcpxmlExportIncludeVideoMenuTitle))
        #expect(AppUIStrings.appUITranslationSourceStrings.contains(AppUIStrings.fcpxmlExportExcludeVideoMenuTitle))
        #expect(AppUIStrings.appUITranslationSourceStrings.contains(AppUIStrings.premiumFeatureFCPXMLExportTitle))
        #expect(AppUIStrings.appUITranslationSourceStrings.contains(AppUIStrings.premiumFeatureCustomFontImportTitle))
        #expect(AppUIStrings.savePopupTranslationSourceStrings.contains(AppUIStrings.exportAdGateSaveAsTitle))
        #expect(AppUIStrings.savePopupTranslationSourceStrings.contains(AppUIStrings.subtitleSpeakerSavePromptTitle))
        #expect(AppUIStrings.voicePopupTranslationSourceStrings.contains(AppUIStrings.voiceInputSpeechPanelTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.subtitleVideoExportPresetUHDTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.subtitleStyleFontAddTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.subtitleStyleFontImportFailedTemplate))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.premiumFeatureSubtitleVideoExportTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.videoWithSubtitlesExportButtonTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.premiumFeatureVideoWithSubtitlesExportTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.subtitleStyleSpeakerAvatarBorderTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.subtitleStyleSpeakerAvatarAnimalsTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.subtitleStyleIconAlignmentTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.subtitleStyleSpeakerColorMappingTitle))
        #expect(AppUIStrings.captionTranslationSourceStrings.contains(AppUIStrings.subtitleStyleSaveTitle))
    }

    private func isAscii(_ value: String) -> Bool {
        value.unicodeScalars.allSatisfy { $0.isASCII }
    }
}
