import Foundation
import Testing
@testable import Taption

struct AppUIStringsTests {
    @Test func editableLanguageCatalogCoversScreensAndReservedLanguages() {
        #expect(AppLanguageCatalog.entryCount >= 800)
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "editorHomeMenuTitle",
                language: .english
            ) == "Home"
        )
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "editorHomeMenuTitle",
                language: .korean
            ) == "홈"
        )
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "editorHomeMenuTitle",
                language: .japanese
            ) == nil
        )
        #expect(
            AppLanguageCatalog.automaticTranslationRequests(for: .japanese)
                .contains { $0.variable == "editorHomeMenuTitle" }
        )
        #expect(AppLanguageCatalog.helpCatalogHasCompleteStructure())
    }

    @Test func automaticLanguageCacheIsBoundToCatalogAndLanguage() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        AppLanguageTranslationCache.store(
            ["editorHomeMenuTitle": "Inicio"],
            language: .spanish,
            rootDirectory: root
        )
        let cacheURL = AppLanguageTranslationCache.cacheURL(
            language: .spanish,
            rootDirectory: root
        )
        let compressed = try Data(contentsOf: cacheURL)
        #expect(TaptionGzip.compatibleStorageFormat(of: compressed) == .versioned)

        #expect(
            AppLanguageTranslationCache.load(
                language: .spanish,
                rootDirectory: root
            )["editorHomeMenuTitle"] == "Inicio"
        )
        #expect(
            AppLanguageTranslationCache.load(
                language: .french,
                rootDirectory: root
            ).isEmpty
        )

        let legacyPayload = try #require(
            TaptionGzip.decodeCompatible(
                compressed,
                maximumOutputByteCount: 8 * 1_024 * 1_024,
                allowsRaw: false
            )
        )
        try legacyPayload.write(to: cacheURL, options: .atomic)
        #expect(
            AppLanguageTranslationCache.load(
                language: .spanish,
                rootDirectory: root
            )["editorHomeMenuTitle"] == "Inicio"
        )
        #expect(
            TaptionGzip.compatibleStorageFormat(
                of: try Data(contentsOf: cacheURL)
            ) == .versioned
        )
    }

    @Test func editableTemplatesLocalizeRuntimeValuesWithoutLosingDetails() {
        let localization = AppUILocalization(
            language: .korean,
            automaticTranslations: [
                "fileOpenFailed": "파일 가져오기 실패: {value1}",
                "pairedFilesMessage": "{value1}개의 동일 이름 파일 쌍을 함께 열었습니다."
            ]
        )

        #expect(
            localization.text(AppUIStrings.fileOpenFailed("permission denied"))
                == "파일 가져오기 실패: permission denied"
        )
        #expect(
            localization.text(AppUIStrings.pairedFilesMessage(2))
                == "2개의 동일 이름 파일 쌍을 함께 열었습니다."
        )
    }

    @Test func semanticRunKeyBeatsAnAutomaticTranslationForADuplicateSource() {
        let localization = AppUILocalization(
            language: .korean,
            automaticTranslations: [
                "literal_testconsoleview_561_b1b39260": "달리다"
            ]
        )

        #expect(
            localization.text(key: "audioEnhancementRunTitle", source: "Run")
                == "실행"
        )
    }

    @Test func backgroundWidthModeLabelsSwapWithoutChangingStoredModes() {
        #expect(AppUIStrings.subtitleStyleBackgroundWidthModeManualTitle == "Fit")
        #expect(AppUIStrings.subtitleStyleBackgroundWidthModeFitTitle == "Manual")
        #expect(AppUIStrings.subtitleStyleBackgroundFitTitle == "Manual Width")
        #expect(SubtitleBackgroundWidthMode.manual.rawValue == "manual")
        #expect(SubtitleBackgroundWidthMode.fit.rawValue == "fit")
    }

    @Test func representativeUserFacingStringsRemainAscii() {
        let directSamples = [
            AppUIStrings.settingsMenuTitle,
            AppUIStrings.helpMenuTitle,
            AppUIStrings.voiceInputSpeechPanelTitle,
            AppUIStrings.subtitleVideoExportButtonTitle,
            AppUIStrings.subtitleStyleSaveTitle,
            AppUIStrings.videoWithSubtitlesExportButtonTitle
        ]

        for value in directSamples {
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
            AppUIStrings.projectSubtitleBackupFailedMessage,
            AppUIStrings.projectSubtitleBackupRestoredMessage,
            AppUIStrings.projectSubtitleSaveFailedExportMessage,
            AppUIStrings.localProjectSavingMessage,
            AppUIStrings.localProjectSavedMessage("Project.aissproj"),
            AppUIStrings.localProjectSaveFailed("permission denied"),
            AppUIStrings.openRecentProjectAccessibility("sample.aissproj"),
            AppUIStrings.openManagedProjectAccessibility("sample.aissproj"),
            AppUIStrings.recentProjectsTitle,
            AppUIStrings.projectBrowserTitle,
            AppUIStrings.projectBrowserEmptyTitle,
            AppUIStrings.projectBrowserEmptyDetail,
            AppUIStrings.projectBrowserSavedAtTitle,
            AppUIStrings.projectBrowserProjectLocationTitle,
            AppUIStrings.projectBrowserVideoLocationTitle,
            AppUIStrings.projectBrowserPhotosLocation,
            AppUIStrings.projectBrowserUnavailableLocation,
            AppUIStrings.projectBrowserMetadataTemplate,
            AppUIStrings.projectImportEmptyTitle,
            AppUIStrings.projectImportEmptyMessage,
            AppUIStrings.recentProjectUnavailableMessage,
            AppUIStrings.editorLayoutVerticalResizeHandleTitle,
            AppUIStrings.voiceSegmentRouteTitle,
            AppUIStrings.voiceMenuLoadVideoDetail,
            AppUIStrings.voiceMenuSelectedPlaceholderDetail,
            AppUIStrings.voiceMenuGapReadyDetail,
            AppUIStrings.voiceMenuMovePlayheadIntoGapDetail,
            AppUIStrings.voiceSegmentReadyDetail,
            AppUIStrings.voiceSegmentOverlapDetail,
            AppUIStrings.voiceSegmentMinimumSpanDetail,
            AppUIStrings.voiceSegmentRouteNeedsVideoDetail,
            AppUIStrings.voiceSegmentMoveIntoGapDetail,
            AppUIStrings.voiceSegmentCreatePlaceholderDetail,
            AppUIStrings.voiceSegmentCreatedMessage,
            AppUIStrings.voiceSegmentUnavailableMessage,
            AppUIStrings.voiceInputRouteNeedsVideoDetail,
            AppUIStrings.voiceInputRouteCreatePlaceholderDetail,
            AppUIStrings.voiceInputRouteSelectedPlaceholderDetail,
            AppUIStrings.voiceScriptRouteTitle,
            AppUIStrings.voiceScriptRouteNeedsVideoDetail,
            AppUIStrings.voiceScriptRouteReadyDetail,
            AppUIStrings.voiceInputLiveVADQuickStartTitle,
            AppUIStrings.voiceInputLiveVADReadyDetail,
            AppUIStrings.voiceInputLiveVADNeedsVideoDetail,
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
            AppUIStrings.settingsTemporaryStorageTitle,
            AppUIStrings.settingsTemporaryStorageDetail,
            AppUIStrings.settingsTemporaryStorageRefreshTitle,
            AppUIStrings.temporaryStorageClearedMessage(bytes: "128 MB", fileCount: 12),
            AppUIStrings.temporaryStoragePartiallyClearedMessage(
                bytes: "64 MB",
                fileCount: 6,
                remainingBytes: "2 GB"
            ),
            AppUIStrings.temporaryStorageStoppingModelPreparation,
            AppUIStrings.voiceInputSpeechTranscriptPlaceholder,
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
            AppUIStrings.projectBrowserDeleteTitle,
            AppUIStrings.projectBrowserDeleteFailedMessage,
            AppUIStrings.recentProjectTemporarySaveTitle,
            AppUIStrings.projectDeletedMessage("sample.aissproj"),
            AppUIStrings.recentProjectTemporarySaveDetail("2026-05-31 12:34:56"),
            AppUIStrings.subtitleSaveCurrentFileTitle,
            AppUIStrings.exportCurrentFileFallback,
            AppUIStrings.subtitleStyleSpeakerAvatarImportFailed("permission denied"),
            AppUIStrings.subtitleStyleSpeakerAvatarSaveFailed("disk full"),
            AppUIStrings.speakerAvatarPackMissingWarning(2),
            AppUIStrings.subtitleStyleFontImportSuccess("Demo Regular"),
            AppUIStrings.subtitleStyleFontImportFailed("invalid font")
        ]

        for value in formattedSamples {
            #expect(isAscii(value))
        }
    }

    @Test func homeMenuTitlesStaySimpleAndEnglish() {
        let activeHomeMenuTitles = [
            AppUIStrings.openFilesMenuTitle,
            AppUIStrings.openVideoMenuTitle,
            AppUIStrings.openProjectMenuTitle,
            AppUIStrings.helpMenuTitle,
            AppUIStrings.exitMenuTitle
        ]
        #expect(activeHomeMenuTitles == [
            "File",
            "Video",
            "Project",
            "Help",
            "Exit"
        ])

        for value in activeHomeMenuTitles {
            #expect(isAscii(value))
        }
    }

    @Test func pairedFileStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.openFilesMenuTitle == "File")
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
        #expect(AppUIStrings.mergeProposalMerge1Title == "Merge 1")
        #expect(AppUIStrings.mergeProposalMerge2Title == "Merge N")
    }

    @Test func segmentSelectionActionButtonsStayEnglishAndActionable() {
        #expect(AppUIStrings.segmentSelectionActionOverwriteTitle == "Overwrite")
        #expect(AppUIStrings.segmentSelectionActionDeleteTitle == "Delete")
    }

    @Test func subtitleEditorButtonLabelsUseRequestedRelabeling() {
        // Owner batch 2026-08-04 #1: the labeled Row/Cap pills are gone; the
        // silence row now shows one red "+" whose accessibility label reads
        // as an action.
        #expect(AppUIStrings.silenceSegmentDeleteTitle == "Del")
        #expect(AppUIStrings.addSilenceSubtitleTitle == "Add subtitle")
    }

    @Test func editorLayoutStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.editorLayoutVerticalResizeHandleTitle == "Resize subtitle and timeline")
    }

    @Test func videoInfoStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.videoInfoTitle == "Video Information")
        #expect(AppUIStrings.videoInfoFileSizeTitle == "File Size")
        #expect(AppUIStrings.videoInfoRecordedTitle == "Recording Date")
        #expect(AppUIStrings.videoInfoCameraTitle == "Camera Model")
        #expect(AppUIStrings.videoInfoLocationTitle == "GPS Location")
        #expect(AppUIStrings.videoInfoFPSTitle.contains("Frame Rate"))
        #expect(AppUIStrings.videoInfoUnavailableValue == "Information not available")
        #expect(AppUIStrings.videoCanvasMenuTitle == "Canvas")
        #expect(AppUIStrings.videoCanvasAspectSectionTitle == "Aspect Ratio")
        #expect(AppUIStrings.videoCanvasFitSectionTitle == "Fit Method")
        #expect(AppUIStrings.videoCanvasAdjustTitle == "Adjust")
        #expect(AppUIStrings.videoCanvasApplyAllTitle == "Apply All")
        #expect(AppUIStrings.videoCanvasUpdatedMessage == "Video canvas updated.")
        #expect(AppUIStrings.videoCanvasAppliedAllMessage == "Video canvas applied to all clips.")
        #expect(AppUIStrings.settingsTemporaryStorageDetail.contains("Projects, original videos, exports, downloaded models and files still in use are preserved"))
        #expect(AppUIStrings.temporaryStorageClearedMessage(bytes: "128 MB", fileCount: 12) == "Temporary files cleared: 128 MB across 12 files. Projects, downloaded models, and active files were preserved.")
        #expect(
            AppUIStrings.temporaryStoragePartiallyClearedMessage(
                bytes: "64 MB",
                fileCount: 6,
                remainingBytes: "2 GB"
            ) == "64 MB across 6 temporary files were cleared. 2 GB remains in use, scheduled for deletion, or could not be removed. Projects, downloaded models, and active files were preserved."
        )
        #expect(
            AppUIStrings.temporaryStorageStoppingModelPreparation
                == "Stopping background model preparation before clearing temporary storage..."
        )
    }

    @Test func projectBrowserAndSTTStringsStayActionable() {
        #expect(AppUIStrings.projectBrowserDeleteTitle == "Delete")
        #expect(AppUIStrings.projectBrowserDeleteFailedMessage == "Project delete failed.")
        #expect(AppUIStrings.recentProjectTemporarySaveTitle == "Recent temporary save")
        #expect(AppUIStrings.projectDeletedMessage("sample.aissproj") == "Project deleted: sample.aissproj")
        #expect(
            AppUIStrings.recentProjectTemporarySaveDetail("2026-05-31 12:34:56")
                == "Recent temporary save: 2026-05-31 12:34:56"
        )
        #expect(AppUIStrings.sttMenuTitle == "Auto Caption")
        #expect(AppUILocalization(language: .korean).text(key: "menu.stt", source: AppUIStrings.sttMenuTitle) == "자동 자막")
        #expect(AppUILocalization.english.text(key: "menu.stt", source: AppUIStrings.sttMenuTitle) == "Auto Caption")
    }

    @Test func settingsStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.settingsMenuTitle == "Settings")
        #expect(AppUIStrings.settingsPanelTitle == "Settings")
        #expect(AppUIStrings.settingsInvertTrackpadDirectionTitle == "Invert Trackpad Direction")
        #expect(AppUIStrings.settingsTrackpadHorizontalSensitivityTitle == "Trackpad Horizontal Sensitivity")
        #expect(AppUIStrings.settingsTrackpadHorizontalSensitivityDetail.contains("0 is 1.00x"))
        #expect(AppUIStrings.settingsZoomWindowDurationTitle == "Zoom Window Duration")
        #expect(AppUIStrings.settingsZoomWindowDurationDetail.contains("red zoom button"))
        #expect(AppUIStrings.settingsTextSizeTitle == "Editing Screen Text Size")
        #expect(AppUIStrings.settingsFooterNote.contains("-5 to +5"))
        #expect(AppUIStrings.settingsRecordingQualityTitle == "Voice Recording Quality")
        #expect(AppUIStrings.settingsRecordingFormatTitle == "Voice Recording Format")
        #expect(AppUIStrings.settingsVoiceInputMicrophoneGainTitle == "Microphone Gain")
        #expect(AppUIStrings.settingsVoiceInputMicrophoneGainDetail.contains("0 dB"))
        #expect(AppUIStrings.settingsWaveformFloorTitle == "Waveform Floor")
        #expect(AppUIStrings.settingsWaveformHeightTitle == "Waveform Height")
        #expect(AppUIStrings.settingsVoiceInputLanguageTitle == "Language")
        #expect(AppUIStrings.settingsSubtitleSaveFormatTitle == "Subtitle Save Format")
        #expect(AppUIStrings.settingsSubtitleSaveFormatPlainTitle == "Plain")
        #expect(AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle == "Speaker Colors")
        #expect(AppUIStrings.settingsAppliedMessage == "Settings updated.")
        #expect(AppUIStrings.settingsDefaultTitle == "Default")
        #expect(AppUIStrings.settingsSaveTitle == "Save")
        #expect(AppUIStrings.settingsDefaultLoadedMessage == "Settings default loaded.")
        #expect(AppUIStrings.settingsSavedMessage == "Settings saved.")
        #expect(AppUIStrings.settingsSaveFailed("disk full").contains("disk full"))
    }

    @Test func captionExportPresetStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.videoWithSubtitlesExportButtonTitle == "Export Video with Subtitles")
        #expect(AppUIStrings.videoWithSubtitlesExportCompletedMessage("clip.mp4").contains("clip.mp4"))
        #expect(AppUIStrings.videoWithSubtitlesExportSavedToPhotosMessage("clip.mp4").contains("Photos"))
        #expect(AppUIStrings.subtitleVideoExportSavedToPhotosMessage("clip.mov").contains("Photos"))
        #expect(AppUIStrings.fcpxmlExportMenuTitle == "FCPXML")
        #expect(AppUIStrings.fcpxmlExportExcludeVideoMenuTitle == "Exclude Video")
        #expect(AppUIStrings.fcpxmlExportIPadMenuTitle == "For iPad")
        #expect(AppUIStrings.fcpxmlExportMacBookMenuTitle == "For Mac")
        #expect(AppUIStrings.fcpxmlExportReadyMessage("clip.fcpxml").contains("clip.fcpxml"))
        #expect(AppUIStrings.fcpxmlExportPhotosUnsupportedMessage.contains("Files video"))
    }

    @Test func projectMenuKeepsOwnerRequestedOrder() {
        #expect(AppUIStrings.projectExportTaptionTitle == "Export FINALiER Project")
        #expect(AppUIStrings.projectExportIncludeVideo == "Include Video")
        #expect(
            AppUIStrings.projectImportAmbiguousMessage
                == "Select a folder that contains exactly one project."
        )
    }

    @Test func voiceBoundaryStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.voiceMenuTitle == "Voice")
        #expect(AppUIStrings.voiceSegmentRouteTitle == "Voice Segment")
        #expect(AppUIStrings.voiceScriptRouteTitle == "Script Authoring")
        #expect(AppUIStrings.voiceInputLiveVADQuickStartTitle == "Live VAD")
        #expect(AppUIStrings.voiceInputPendingText == "Voice input pending")
    }

    @Test func voiceSpeechStringsStayEnglishAndActionable() {
        #expect(AppUIStrings.voiceInputSpeechPanelTitle == "Voice Input")
        #expect(AppUIStrings.voiceInputLiveVADDetectorDefaultLabel == "WebRTC VAD (BSD)")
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

    @Test func speakerAvatarAppearanceStringsDescribeBorderStyles() {
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarBorderTitle == "Border Style")
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarBorderNoneTitle == "None")
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarBorderSolidTitle == "Solid")
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarBorderDashedTitle == "Dashed")
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarBorderDottedTitle == "Dotted")
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarBackgroundColorTitle == "Avatar Background Color")
    }

    @Test func speakerAvatarPackStringsStayEnglishAndDescribeTwoSheets() {
        #expect(
            AppUIStrings.subtitleStyleSpeakerAvatarImportTitle
                == "Import Character Pack"
        )
        #expect(
            AppUIStrings.subtitleStyleSpeakerAvatarTemplateDownloadTitle
                == "Download Template"
        )
        #expect(
            AppUIStrings.subtitleStyleSpeakerAvatarTemplateDetail
                .contains("AI reference")
        )
        #expect(
            AppUIStrings.speakerAvatarReferenceTemplateFilename
                == "FINALiER Avatar 5x5 Reference Template"
        )
        #expect(AppUIStrings.subtitleStyleSpeakerAvatarOriginalTitle == "Square")
        #expect(AppUIStrings.speakerAvatarRepresentativeTitle == "Fixed")
        #expect(AppUIStrings.speakerAvatarAutomaticTitle == "Talking")
        #expect(AppUIStrings.speakerAvatarTalkingPackTitle == "Talking")
        #expect(
            AppUIStrings.speakerAvatarExpressionPackTitle
                == "Expression & Situation"
        )
        #expect(AppUIStrings.speakerAvatarImportOneOrTwoSheetsReason.contains("one 1800 × 1800 Talking PNG"))
        #expect(AppUIStrings.speakerAvatarPackMissingWarning(2).contains("2"))
        #expect(AppUIStrings.speakerAvatarPackMissingWarning(2).contains("Tapty"))
    }

    @Test func speakerPrefixStyleEditorUsesCurrentEnglishTitles() {
        #expect(AppUIStrings.subtitleStyleSpeakerPrefixStyleTitle == "Prefix Style")
        #expect(AppUIStrings.subtitleStyleSpeakerPrefixStyleResetTitle == "Reset")
        #expect(AppUIStrings.subtitleStyleSpeakerPrefixStyleButtonTitle == "Style")
    }

    @Test func subtitleStyleIconAlignmentStringsStayEnglish() {
        #expect(AppUIStrings.subtitleStyleIconAlignmentTitle == "Icon Alignment")
        #expect(AppUIStrings.subtitleStyleIconAlignmentOffTitle == "Off")
        #expect(AppUIStrings.subtitleStyleIconAlignmentLongestLineTitle == "On")
        #expect(AppUIStrings.subtitleStyleBackgroundFitAutomaticTitle == "Auto")
        #expect(AppUIStrings.subtitleStyleSaveTitle == "Save")
        #expect(AppUIStrings.subtitleStyleResetTitle == "Reset")
        #expect(AppUIStrings.subtitleStyleMyDefaultsTitle == "My Defaults")
        #expect(AppUIStrings.subtitleStyleFontAddTitle == "Add")
        #expect(AppUIStrings.subtitleStyleSavedMessage == "Subtitle style saved.")
        #expect(AppUIStrings.subtitleStyleSaveFailed("disk full").contains("disk full"))
        #expect(AppUIStrings.subtitleStyleFontImportFailed("invalid").contains("invalid"))
    }

    @Test func settingsCopyStatesTheRealDefaultsAndExportBehavior() {
        let defaults = EditorInterfaceSettings()

        // QA-007: the recording-format copy names the real default format.
        let defaultFormat = defaults.recordingFormat.rawValue.uppercased()
        #expect(defaultFormat == "WAV")
        #expect(AppUIStrings.settingsRecordingFormatDetail.contains("\(defaultFormat) (uncompressed) by default"))
        #expect(!AppUIStrings.settingsRecordingFormatDetail.contains("M4A by default"))

        // QA-008: the text-size note names the displayed default step.
        #expect(defaults.displayedTextSizeStep == -2)
        #expect(
            AppUIStrings.settingsFooterNote.contains("starts at \(defaults.displayedTextSizeStep) ")
        )
        #expect(
            AppUIStrings.settingsFooterNote.contains(
                "from \(EditorInterfaceSettings.minimumDisplayedTextSizeStep) to +\(EditorInterfaceSettings.maximumDisplayedTextSizeStep)"
            )
        )

        // QA-009: Subtitle Video export always writes a transparent MOV, so the
        // format picker copy must not claim it controls that export.
        for requested in EditorInterfaceSettings.VideoExportFormat.allCases {
            #expect(SubtitleVideoExportRenderer.alphaCapableOverlayFormat(for: requested) == .mov)
        }
        #expect(AppUIStrings.settingsVideoExportFormatDetail.contains("transparent MOV"))
        #expect(!AppUIStrings.settingsVideoExportFormatDetail.contains("Subtitle Video export and"))
    }

    @Test func localLLMTranslationProviderCopyIsDeviceNeutral() {
        // QA-016: the provider row is shown on iPhone and iPad alike.
        #expect(!AppUIStrings.autoTranslationLocalLLMProviderDetail.contains("iPad"))
        #expect(!AppUIStrings.autoTranslationLocalLLMProviderDetail.contains("iPhone"))
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "autoTranslationLocalLLMProviderDetail",
                language: .english
            ) == AppUIStrings.autoTranslationLocalLLMProviderDetail
        )
    }

    private func isAscii(_ value: String) -> Bool {
        value.unicodeScalars.allSatisfy { $0.isASCII }
    }
}
