import Foundation

enum AppUIStrings {
    static let commonCancelTitle = "Cancel"
    static let commonOKTitle = "OK"
    static let commonOnAccessibilityValue = "On"
    static let commonOffAccessibilityValue = "Off"
    static let editorTitle = "taption"
    static let previewStatusMessage = "iPad preview sample."
    static let defaultStatusMessage = "Sample iPad UI inside the red frame."
    static let openFilesMenuTitle = "File"
    static let openVideoMenuTitle = "Video"
    static let openProjectMenuTitle = "Project"
    static let subtitleWarningTitle = "Subtitle Warning"
    static let subtitleErrorTitle = "Subtitle Error"
    static let subtitleWarningReviewDetail =
        "Review the text, timing, readability, and recognition details below."
    static let subtitleErrorReviewDetail =
        "Resolve the timing overlap shown below before final export."
    static let subtitleWarningTextChanged = "Text changed."
    static let subtitleWarningTimingChanged = "Timing changed."
    static let subtitleWarningTextAndTimingChanged = "Text and timing changed."
    static let subtitleWarningTimingOverlap =
        "Subtitle timing overlaps another caption."
    static let showSubtitleWarningsAccessibilityTitle = "Show subtitle warnings"
    // Subtitle diagnostics keep their short title and measured explanation as
    // separate catalog sources. `{observed}` is the measurement, `{limit}` the
    // active policy threshold and `{excess}` the amount beyond that threshold.
    static let subtitleWarningTooLongTitle = "Too long"
    static let subtitleWarningDetailTooLongTemplate =
        "{observed} characters, {limit} allowed. Cut about {excess} characters or split the caption. Spaces and line breaks are not counted."
    static let subtitleWarningTooFastTitle = "Reads too fast"
    static let subtitleWarningDetailTooFastTemplate =
        "{observed} characters per second, {limit} allowed. Hold the caption on screen longer, or shorten the text so a viewer can finish it."
    static let subtitleWarningTooShortDurationTitle = "Unusually short caption"
    static let subtitleWarningDetailTooShortDurationTemplate =
        "This caption lasts {observed} seconds. Check the audio and timing against the {limit}-second threshold. Consider extending it by {excess} seconds or merging it with a nearby caption."
    static let subtitleWarningTooManyLinesTitle = "Too many lines"
    static let subtitleWarningDetailTooManyLinesTemplate =
        "The text has {observed} lines, {limit} allowed. Remove {excess} line break(s)."
    static let subtitleWarningWrapsOnCanvasTitle = "Wraps on the video"
    static let subtitleWarningDetailWrapsOnCanvasTemplate =
        "At the current subtitle font size and video width this caption renders on {observed} lines. Shorten the text or reduce the font size to keep it on one line."
    static let subtitleWarningRepeatedPhraseTitle = "Repeated phrase"
    static let subtitleWarningDetailRepeatedPhraseTemplate =
        "The same run of words (3 or more) or characters (8 or more) appears twice in a row inside this caption. That is normally a recognition stutter; delete the repeat."
    static let subtitleWarningAdjacentDuplicateTitle = "Possible duplicate in adjacent captions"
    static let subtitleWarningDetailAdjacentDuplicateTemplate =
        "At least 80% of this caption appears in one continuous sequence in the previous or next caption. Case, punctuation and spaces are ignored. Check the audio before editing."
    static let subtitleWarningBracketUsageTitle = "Contains a bracket"
    static let subtitleWarningDetailBracketUsageTemplate =
        "This caption includes a round, square or curly bracket. Recognition often writes sound tags such as (laughs) that are not meant to be burned in; remove it unless the bracket is intentional."
    static let subtitleWarningSpeakerDashFormatTitle = "Speaker dash formatting"
    static let subtitleWarningDetailSpeakerDashFormatTemplate =
        "One line carries two or more standalone dashes, or only some lines of this caption start with a dash. Use exactly one leading dash per speaker line."
    static let subtitleWarningLowConfidenceTitle = "Low recognition confidence"
    static let subtitleWarningDetailLowConfidenceTemplate =
        "The recognizer scored this caption below {limit}. Listen back and correct the wording before export."
    static let subtitleWarningPossibleMisspellingTitle = "Possible misspelling"
    static let subtitleWarningDetailPossibleMisspellingTemplate =
        "The spell checker flagged {count} word(s) in this low-confidence caption."
    static let subtitleWarningDetailPossibleMisspellingWordsTemplate =
        "The spell checker flagged {count} word(s) in this low-confidence caption: {detail}."
    static let subtitleWarningPossibleRecognitionErrorTitle = "Possible recognition error"
    static let subtitleWarningDetailPossibleRecognitionErrorTemplate =
        "The on-device language model flagged this low-confidence caption. Compare it against the audio."
    static let subtitleWarningDetailPossibleRecognitionErrorReasonTemplate =
        "The on-device language model reviewed this low-confidence caption and reported: {detail}"
    // Owner (build 38): 끝말 잘림/어색, 맞춤법 틀림 and 단어 이상. `{detail}` is
    // the offending fragment taken verbatim from the caption, so the reader can
    // see which word is meant without hunting for it in the row.
    static let subtitleWarningTruncatedEndingMidWordTitle = "Cut off mid-word"
    static let subtitleWarningDetailTruncatedEndingMidWordTemplate =
        "This caption ends inside a word ({detail}) and the next caption finishes it. Move the break to a word boundary, or merge the two captions."
    static let subtitleWarningTruncatedEndingHangingParticleTitle = "Awkward split"
    static let subtitleWarningDetailTruncatedEndingHangingParticleTemplate =
        "The particle {detail} is separated from the word it belongs to. Move the break so the word and its particle stay in the same caption."
    static let subtitleWarningAnomalousWordBrokenSyllableTitle = "Broken syllable"
    static let subtitleWarningDetailAnomalousWordBrokenSyllableTemplate =
        "{detail} contains a stray Hangul letter that never formed a complete syllable. Retype the word, or re-recognize this stretch of audio."
    static let subtitleWarningAnomalousWordRepeatedCharactersTitle = "Stuttered word"
    static let subtitleWarningDetailAnomalousWordRepeatedCharactersTemplate =
        "{detail} repeats the same character four or more times. That is normally a recognition artifact; correct the spelling."
    static let subtitleWarningAnomalousWordMixedScriptTitle = "Mixed alphabets"
    static let subtitleWarningDetailAnomalousWordMixedScriptTemplate =
        "{detail} combines writing systems that do not occur together inside one word. Check it against the audio."
    static let subtitleWarningAnomalousWordNonwordRunTitle = "Not a word"
    static let subtitleWarningDetailAnomalousWordNonwordRunTemplate =
        "{detail} has no readable letter pattern. That is normally a recognition artifact; correct it or delete it."
    static let subtitleWarningSpellingTitle = "Spelling"
    static let subtitleWarningDetailSpellingKoreanTemplate =
        "{detail}. This form is not standard Korean; correct it before export."
    static let subtitleWarningDetailSpellingDictionaryTemplate =
        "The on-device dictionary does not know {count} word(s) in this caption: {detail}. Correct them, or leave them if they are names."
    static let subtitleWarningTimingOverlapTitle = "Timing overlap"
    static let subtitleWarningDetailTimingOverlapTemplate =
        "This caption's time range runs into another caption, so both would be on screen at once. Move a start or end time; most subtitle formats reject overlapping cues."
    static let subtitleWarningTextChangedTitle = "Text edited"
    static let subtitleWarningDetailTextChangedTemplate =
        "The text no longer matches the recognized or imported source and has not been saved yet. Save the project to keep the edit."
    static let subtitleWarningTimingChangedTitle = "Timing edited"
    static let subtitleWarningDetailTimingChangedTemplate =
        "The start/end times no longer match the recognized or imported source and have not been saved yet. Save the project to keep the edit."
    static let subtitleWarningTextAndTimingChangedTitle = "Text and timing edited"
    static let subtitleWarningDetailTextAndTimingChangedTemplate =
        "Both the text and the start/end times no longer match the recognized or imported source and have not been saved yet. Save the project to keep the edits."
    static let settingsMenuTitle = "Settings"
    /// Phone Phase 1 tab bar (batch 2026-08-04 #10): the 더보기 tab/popup.
    static let moreMenuTitle = "More"
    static let speakerMenuTitle = "Speaker"
    static let videoMenuTitle = "Video"
    static let voiceMenuTitle = "Voice"
    static let saveMenuTitle = "Save"
    static let fcpxmlExportMenuTitle = "FCPXML"
    // "프로젝트" menu + 프로젝트 내보내기 popup (owner 2026-07-21). English defaults;
    // Korean localization is generated via the l10n pipeline.
    static let projectMenuTitle = "Project"
    static let projectMenuImport = "Import Project"
    static let projectMenuExport = "Export Project"
    static let projectMenuOpen = "Open Project"
    static let projectExportPopupTitle = "Export Project"
    static let projectExportTaptionTitle = "Export FINALiER Project"
    static let projectExportLumaTitle = "Export to LumaFusion Project"
    static let projectExportFinalCutTitle = "Export to Final Cut Project"
    static let projectExportOutputButton = "Export"
    static let projectExportIncludeVideo = "Include Video"
    static let projectExportTargetIPad = "For iPad"
    static let projectExportTargetMacBook = "For MacBook"
    static let taptionProjectExportPreparingMessage = "Preparing FINALiER project..."
    static func taptionProjectExportReadyMessage(_ name: String) -> String {
        "FINALiER project ready: \(name)"
    }
    static func taptionProjectExportCompletedMessage(_ name: String) -> String {
        "FINALiER project exported: \(name)"
    }
    static let taptionProjectExportCancelledMessage = "FINALiER project export cancelled."
    static func taptionProjectExportFailed(_ reason: String) -> String {
        "FINALiER project export failed: \(reason)"
    }
    static let lumaMenuTitle = "Luma"
    static let youTubeChaptersMenuTitle = "Chapters"
    static let styleMenuTitle = "Caption"
    static let settingsPanelTitle = "Settings"
    static let settingsCategoryAITitle = "AI"
    static let settingsAIComingSoonMessage = "Coming soon."
    static let settingsAIAvailabilitySectionTitle = "AI Provider Availability"
    static let settingsAIAvailabilitySectionDetail = "This read-only list reports capability availability. Provider connections and model downloads are not admitted yet."
    static let settingsAIProvidersSectionTitle = "AI Services"
    static let settingsAICorrectionNotesTabTitle = "Correction Notes"
    static let settingsAIAPIKeysTabTitle = "API Keys"
    static let settingsAIAgentConnectionTabTitle = "AI Agent Connection"
    static let settingsAIAPIConnectionTabTitle = "AI API Connection"
    static let settingsAIAPIKeysDetail = "Keys are kept in the Keychain. The Claude key syncs through iCloud Keychain; speech recognition keys stay on this device."
    static let settingsAISpeechAPISectionTitle = "Speech APIs"
    static let settingsAISpeechAPINotConnectedStatus = "Not connected"
    static let settingsAISpeechAPIListDetail = "Connected speech APIs appear in the Cloud group of the Auto Caption model list."
    static let settingsAIProviderAppleFoundationModelsTitle = "Apple Foundation Models"
    static let settingsAIProviderAppleFoundationModelsDetail = "The Apple Foundation Models runtime is unavailable in this build."
    static let settingsAIProviderDownloadedLocalLLMTitle = "Downloaded Local LLM"
    static let settingsAIProviderDownloadedLocalLLMDetail = "No approved local model has been admitted or downloaded."
    static let settingsAIProviderDownloadedLocalLLMModelSectionTitle = "Local model"
    static let settingsAIProviderDownloadedLocalLLMModelChooseTitle = "Choose local model"
    static let settingsAIProviderDownloadedLocalLLMModelNoModelTitle = "No local model is available yet."
    static let settingsAIProviderDownloadedLocalLLMModelInstallTitle = "Install"
    static let settingsAIProviderDownloadedLocalLLMModelCancelTitle = "Cancel"
    static let settingsAIProviderDownloadedLocalLLMModelDeleteTitle = "Delete"
    static let settingsAIProviderDownloadedLocalLLMModelRetryTitle = "Retry"
    static let settingsAIProviderDownloadedLocalLLMModelInstalledTitle = "Installed"
    static let autoTranslationLocalLLMProviderDetail = "Translate on this device with a downloaded model."
    static let autoTranslationManualChatGPTTitle = "ChatGPT (manual JSON)"
    static let autoTranslationManualChatGPTProviderDetail = "Copy a bounded request to ChatGPT and return the validated JSON."
    static let autoTranslationManualChatGPTDetail = "Prepare the request, paste it into ChatGPT, then import its JSON response for preview before applying."
    static let autoTranslationManualPrepareTitle = "Prepare JSON"
    static let autoTranslationManualCopyTitle = "Copy request"
    static let autoTranslationManualImportTitle = "Import result"
    static let autoTranslationManualApplyTitle = "Apply proposal"
    static let autoTranslationManualClearTitle = "Clear"
    static let autoTranslationManualIdleTitle = "No request prepared"
    static let autoTranslationManualRequestPreparedTitle = "Request ready to copy"
    static let autoTranslationManualRequestCopiedTitle = "Request copied"
    static let autoTranslationManualResultImportedTitle = "Result imported"
    static let autoTranslationManualProposalReadyTitle = "Proposal ready to preview"
    static let autoTranslationManualRequestIDTemplate = "Request: {value1}"
    static let autoTranslationManualCueCountTemplate = "Validated cues: {value1} of {value2}"
    static let settingsAIProviderChatGPTOpenAITitle = "ChatGPT / OpenAI"
    static let settingsAIProviderChatGPTOpenAIDetail = "The FINALiER-managed OpenAI transport is not admitted yet."
    static let settingsAIProviderGeminiTitle = "Gemini"
    static let settingsAIProviderGeminiDetail = "The FINALiER-managed Gemini transport is not admitted yet."
    static let settingsAIProviderFutureApprovedTitle = "Future Approved Providers"
    static let settingsAIProviderFutureApprovedDetail = "Additional providers appear here only after separate approval."
    static let settingsAICapabilityTranslationTitle = "Translation"
    static let settingsAICapabilityProofreadingTitle = "Proofreading"
    static let settingsAICapabilityTrainingTitle = "Training"
    static let settingsAIAvailabilityAvailableTitle = "Available"
    static let settingsAIAvailabilityUnavailableTitle = "Unavailable"
    static let settingsAIAvailabilityNotAdmittedTitle = "Not admitted"
    static let settingsAIAvailabilityModelRequiredTitle = "Model required"
    static let settingsAIAvailabilityDownloadInProgressTitle = "Downloading"
    static let settingsAIAvailabilityConnectedTitle = "Connected"
    static let settingsAIAvailabilityConsentRequiredTitle = "Consent required"
    static let settingsAIAvailabilityErrorTitle = "Error"
    static let settingsSubtitleLearningMyTrainingSourceTitle = "My Training"
    static let settingsSubtitleLearningBuiltinSourceTitle = "Built-in"
    static let settingsSubtitleLearningGenericSourceTitle = "Generic"
    static let settingsSubtitleLearningTrainingMessage = "Training…"
    static let settingsSubtitleLearningCaptionsChangedMessage = "Captions changed. Train again with the current document."
    static let settingsSubtitleLearningSaveFailedMessage = "Could not save the trained policy."
    static let settingsSubtitleLearningCompleteActiveTemplate = "Training complete — active ({percent}% coverage)"
    static let settingsSubtitleLearningValidationFailedMessage = "Training complete — validation failed; keeping the built-in policy"
    static let settingsSubtitleLearningMoreSamplesMessage = "More caption samples are required."
    static let settingsSubtitleLearningAddLanguageTitle = "Add Language"
    static let settingsSubtitleLearningAddLanguageDetail = "Add a supported BCP-47 language before training."
    static let settingsSubtitleLearningDatasetTitle = "Training Dataset"
    static let settingsSubtitleLearningExportDatasetTitle = "Export Dataset"
    static let settingsSubtitleLearningImportArtifactTitle = "Import Artifact"
    static let settingsSubtitleLearningVerifyArtifactTitle = "Verify Artifact"
    static let settingsSubtitleLearningActivateArtifactTitle = "Activate Artifact"
    static let settingsSubtitleLearningRemoveArtifactTitle = "Remove Artifact"
    static let settingsSubtitleLearningCurrentProjectTitle = "Current Project"
    static let settingsSubtitleLearningFilesTitle = "Files"
    static let settingsSubtitleLearningPhotosAlbumTitle = "Photos Album"
    static let settingsSubtitleLearningStartTrainingTitle = "Start Training"
    static let settingsSubtitleLearningStylePolicyTitle = "Subtitle Style Policy"
    static let settingsSubtitleLearningBoundaryTimingTitle = "Boundary and Timing Model"
    static let settingsSubtitleLearningLLMAdapterTitle = "LLM Adapter"
    static let settingsSubtitleLearningMacTrainerRequiredMessage = "LLM adapter training runs on an approved Mac trainer; this iPad only imports and validates the result."
    static let settingsSubtitleLearningGroundTruthRequiredMessage = "Only reviewed subtitles can be used as ground truth. Unreviewed captions are labeled weak data."
    static let settingsSubtitleLearningDatasetPairingDetail = "Photos videos require a matching subtitle or FINALiER project selected from Files."
    static let settingsSubtitleLearningPrivacyStorageDetail = "Training extracts bounded local features, keeps raw media out of the artifact, and shows storage and privacy details before consent."
    static let settingsSubtitleLearningArtifactProvenanceDetail = "Every artifact records its base model, revision, license, SHA-256, and held-out validation metrics."
    static let settingsSubtitleLearningNoCompatibleArtifactMessage = "No compatible artifact is active for this language."
    static let settingsSubtitleLearningRemoveResetTitle = "Remove or Reset"
    static let settingsSubtitleLearningProposalTitle = "Review Learned Changes"
    static let settingsSubtitleLearningProposalDetail = "Active Boundary and Timing and LLM Adapter artifacts create a preview. Captions change only after Apply."
    static let settingsSubtitleLearningGenerateProposalTitle = "Generate Proposal"
    static let settingsSubtitleLearningReviewChangesTitle = "Review Changes"
    static let settingsSubtitleLearningProposalIdleTitle = "No proposal generated"
    static let settingsSubtitleLearningProposalRunningTemplate = "Generating proposal… {percent}%"
    static let settingsSubtitleLearningProposalReadyTemplate = "Ready: {count} suggested cue changes"
    static let settingsSubtitleLearningProposalNoChangesMessage = "No changes were suggested."
    static let settingsSubtitleLearningProposalAppliedMessage = "Proposal applied as one undoable edit."
    static let settingsSubtitleLearningProposalCancelledMessage = "Proposal generation cancelled."
    static let settingsSubtitleLearningProposalFailedMessage = "The proposal could not be generated or is no longer current."
    static let settingsSubtitleLearningProposalFramesTemplate = "Frames: {start1}-{end1} to {start2}-{end2}"
    static let settingsWordCorrectionEnterSourceMessage = "Enter the text to correct."
    static let settingsWordCorrectionSaveFailedMessage = "Could not save the correction note."
    static let settingsSliderDecreaseAccessibilityTitle = "Decrease one step"
    static let settingsSliderIncreaseAccessibilityTitle = "Increase one step"
    static let settingsInvertTrackpadDirectionTitle = "Invert Trackpad Direction"
    static let settingsInvertTrackpadDirectionDetail = "Invert one-finger trackpad direction for subtitle scrolling."
    static let settingsTrackpadHapticsTitle = "Touch Widget Haptics"
    static let settingsTrackpadHapticsDetail = "Give touch-widget actions tactile feedback when supported by the device."
    static let settingsMagnetSnappingTitle = "Magnet Snapping"
    static let settingsMagnetSnappingDetail = "Enable playhead snapping to VAD boundaries and subtitle boundary snapping when dragging."
    static let settingsMagnetSnappingStrengthTitle = "Magnet Strength"
    static let settingsMagnetSnappingStrengthDetail = "Adjust every magnet snap distance together. Negative values are weaker and positive values are stronger."
    static let settingsTrackpadHorizontalSensitivityTitle = "Trackpad Horizontal Sensitivity"
    static let settingsTrackpadHorizontalSensitivityDetail = "Adjust one-finger horizontal timeline movement. 0 is 1.00x; negative values are slower and positive values are faster."
    static let settingsTrackpadDetailSearchRateTitle = "Detail Search Rate"
    static let settingsTrackpadDetailSearchRateDetail = "Choose the fixed starting speed for long-press detail search. This does not change the current project or subtitle timing."
    static let settingsFastSearchMaximumRateTitle = "Fast Search Maximum Rate"
    static let settingsFastSearchMaximumRateDetail = "Choose the maximum fast-search rate from x2 to x6. The ruler always divides x1.0 through the selected maximum into 11 equal steps."
    static let settingsAccentThemeTitle = "Accent Theme"
    static let settingsAccentThemeDetail = "Choose a complete editor palette for surfaces, timeline handles, arrows, waveforms, and active controls."
    static let settingsAccentThemeDarkGroupTitle = "Dark"
    static let settingsAccentThemeLightGroupTitle = "White"
    static let settingsAccentThemeSplitGroupTitle = "Split"
    // Accent themes use neutral color labels. The case/key names stay put:
    // they are persistence-adjacent ids.
    static let settingsAccentThemeBlueTitle = "Gilded Eclipse"
    static let settingsAccentThemeOrangeTitle = "Citrus Voltage"
    static let settingsAccentThemeGreenTitle = "Emerald Carnival"
    static let settingsAccentThemeYellowTitle = "Glacier Sunrise"
    static let settingsAccentThemeVioletNoirTitle = "Mint Foundry"
    static let settingsAccentThemeArcticBlueTitle = "Ivory Compass"
    static let settingsAccentThemeRosePaperTitle = "Orchid Letter"
    static let settingsAccentThemeSageStudioTitle = "Garden Atelier"
    static let settingsAccentThemeWarmSandTitle = "Navy Porcelain"
    static let settingsAccentThemeLavenderFogTitle = "Bluebell Parchment"
    static let settingsAccentThemeAuroraContrastTitle = "Gilded Horizon"
    static let settingsAccentThemeFluorescentSplitTitle = "Lime Lantern"
    static let settingsAccentThemeNeonSplitTitle = "Ultraviolet Tide"
    static let settingsAccentThemeMonoContrastTitle = "Mint Monolith"
    static let settingsAccentThemeCobaltSplitTitle = "Cobalt Bazaar"
    static let settingsAccentThemeWatercolorSplitTitle = "Rainwashed Clay"
    static let settingsAccentThemeAmberShieldLightTitle = "Saffron Hearth"
    static let settingsAccentThemeAmberShieldDarkTitle = "Crimson Ember"
    static let settingsAccentThemeBlueprintDarkTitle = "Architect's Night"
    static let settingsAccentThemeElectricLimeDarkTitle = "Electric Grove"
    static let settingsAccentThemeNeonPulseDarkTitle = "Neon Nebula"
    static let settingsAccentThemePastelMonoLightTitle = "Silver Paper"
    static let settingsAccentThemeHanjiWarmLightTitle = "Hanji Afterglow"
    static let settingsAccentThemeForestCanopyLightTitle = "Canopy Morning"
    static let settingsAccentThemeMoonlitSeaSplitTitle = "Moonlit Fjord"
    static let settingsAccentThemePastelSkySplitTitle = "Glass Harbor"
    static let settingsAccentThemeDesertSunSplitTitle = "Desert Sun"
    static let settingsAccentThemeVelvetSignalDarkTitle = "Velvet Signal"
    static let settingsAccentThemeCopperNocturneDarkTitle = "Copper Nocturne"
    static let settingsAccentThemeEvergreenCinemaDarkTitle = "Evergreen Cinema"
    static let settingsAccentThemePorcelainArcadeLightTitle = "Porcelain Arcade"
    static let settingsAccentThemeMintLedgerLightTitle = "Mint Ledger"
    static let settingsAccentThemeApricotGalleryLightTitle = "Apricot Gallery"
    static let settingsAccentThemeMidnightMosaicSplitTitle = "Midnight Mosaic"
    static let settingsAccentThemeEclipseGardenSplitTitle = "Eclipse Garden"
    static let settingsAccentThemeGraphiteLagoonSplitTitle = "Graphite Lagoon"
    static let settingsAccentThemeMyThemesTitle = "My Themes"
    static let settingsAccentThemeNewThemeTitle = "New Theme"
    static let settingsAccentThemeSaveAsThemeTitle = "Save as Theme"
    static let settingsAccentThemeNamePromptTitle = "Name this theme"
    static let settingsAccentThemeNamePlaceholder = "Theme name"
    static let settingsAccentThemeInvalidName = "Enter a different theme name."
    static let settingsAccentThemeOperationFailed = "Unable to update this theme."
    static let settingsAccentThemeMaximumReached = "You can save up to 24 themes."
    static let settingsAccentThemeDuplicateNameTitle = "Theme name already exists"
    static let settingsAccentThemeDuplicateNameMessage = "Replace the existing theme or save this palette as a copy."
    static let settingsAccentThemeReplaceTitle = "Replace"
    static let settingsAccentThemeSaveAsCopyTitle = "Save as Copy"
    static let settingsAccentThemeRenameTitle = "Rename"
    static let settingsAccentThemeDeleteTitle = "Delete Theme"
    static let settingsAccentThemeDeleteMessage = "Delete “{name}”? This cannot be undone."
    static let settingsAccentThemeActiveDeleteBlocked = "Select another theme before deleting the active theme."
    static let settingsAccentThemePreviewTitle = "Preview"
    static let settingsAccentThemePreviewFitTitle = "Fit"
    static let settingsAccentThemePreviewResetTitle = "100%"
    static let settingsAccentThemePreviewZoomInTitle = "Zoom in"
    static let settingsAccentThemePreviewZoomOutTitle = "Zoom out"
    static let settingsAccentThemePreviewZoomValueTemplate = "{percent}%"
    static let settingsAccentThemePreviewAccessibilityLabel = "Full app theme preview"
    static let settingsAccentThemePreviewSubtitle = "A representative subtitle"
    static let settingsAccentThemePreviewPopup = "Representative popup"
    static let settingsAccentThemeCustomTitle = "Custom Theme"
    static let settingsAccentThemeCustomEditTitle = "Edit"
    static let settingsAccentThemeCustomSelectTitle = "Select"
    static let settingsAccentThemeCustomEditorTitle = "Custom Theme Colors"
    static let settingsAccentThemeCustomInvalidHex = "Enter a 6-digit HEX color such as #C9A227."
    static let settingsAccentThemeCustomHexPlaceholder = "#RRGGBB"
    static let settingsAccentThemeCustomContrastWarning = "Readability warning: primary text or accent contrast is below the recommended level. Your selected colors will not be changed automatically."
    static let settingsAccentThemeCustomColorUsageTemplate = "Controls {color} in the {group} group."
    static let settingsAccentThemeCustomRGBTemplate = "RGB {red}, {green}, {blue}"
    static let settingsAccentThemeCustomOnLightTitle = "On light surfaces"
    static let settingsAccentThemeCustomOnDarkTitle = "On dark surfaces"
    static let settingsAccentThemeCustomSurfaceGroupTitle = "Surface"
    static let settingsAccentThemeCustomTextGroupTitle = "Text"
    static let settingsAccentThemeCustomAccentGroupTitle = "Accent"
    static let settingsAccentThemeCustomSubtitleEditorGroupTitle = "Subtitle Editor"
    static let settingsAccentThemeCustomTimelineGroupTitle = "Timeline"
    static let settingsAccentThemeCustomBoundaryGroupTitle = "Boundary"
    static let settingsAccentThemeCustomPlayheadGroupTitle = "Playhead"
    static let settingsAccentThemeCustomGlobalCanvasGroupTitle = "Global Canvas"
    static let settingsAccentThemeCustomVideoCanvasGroupTitle = "Video Canvas"
    static let settingsAccentThemeCustomStateGroupTitle = "State"
    static let settingsZoomWindowDurationTitle = "Zoom Window Duration"
    static let settingsZoomWindowDurationDetail = "Choose how many seconds are visible when the red zoom button opens a zoomed timeline window."
    static let settingsPortraitKeyboardPositionTitle = "Portrait Keyboard Position"
    static let settingsPortraitKeyboardPositionDetail = "Swap the portrait edit touchpad between the area above or below the keyboard."
    static let settingsPortraitKeyboardBottomTitle = "Keyboard Bottom"
    static let settingsPortraitKeyboardTopTitle = "Keyboard Top"
    static let settingsTimeFrameWidgetTitle = "Time/Frame Widget"
    static let settingsTimeFrameWidgetDetail = "Choose the single location for the current time and frame indicator."
    static let settingsTimeFrameWidgetPlayheadTitle = "Playhead"
    static let settingsTimeFrameWidgetVideoTitle = "Video Widget"
    static let settingsSubtitlePreviewWidgetTitle = "Subtitle Preview Widget"
    static let settingsSubtitlePreviewWidgetDetail = "Show or hide the real-time subtitle preview widget beside the playhead."
    static let settingsVADRegionsTitle = "Show VAD Regions"
    static let settingsVADRegionsDetail = "Show detected speech regions on the waveform. If this project has no VAD result, analyze it with the current VAD settings."
    static let settingsSubtitleEditLogTitle = "Subtitle Edit Log"
    static let settingsSubtitleEditLogDetail = "Show detailed generation, timing, speaker, and edit status beside the active subtitle."
    static let settingsSubtitleStartTimeTitle = "Show Subtitle Start Time"
    static let settingsSubtitleStartTimeDetail = "Show the start time on each subtitle editor row. Hiding it also hides the end time."
    static let settingsSubtitleEndTimeTitle = "Show Subtitle End Time"
    static let settingsSubtitleEndTimeDetail = "Show the end time on each subtitle editor row. Only available while the start time is shown."
    static let settingsSubtitleTimeFormatTitle = "Subtitle Time Format"
    static let settingsSubtitleTimeFormatDetail = "Show subtitle row times as a clock (mm:ss) or as absolute frame numbers."
    static let settingsSubtitleTimeFormatClockTitle = "Time"
    static let settingsSubtitleTimeFormatFrameTitle = "Frame"
    static let settingsTextSizeTitle = "Editing Screen Text Size"
    static let settingsTextSizeDetail = "Change subtitle editor row text and timeline subtitle segment text together in one-step increments."
    static let settingsRecordingQualityTitle = "Voice Recording Quality"
    static let settingsRecordingQualityDetail = "Choose microphone audio quality for Script, Voice Input, and Live VAD recordings. This does not change video quality."
    static let settingsRecordingFormatTitle = "Voice Recording Format"
    static let settingsRecordingFormatDetail = "Choose the microphone audio file format: WAV (uncompressed) by default, or M4A for smaller files."
    static let settingsVoiceInputMicrophoneGainTitle = "Microphone Gain"
    static let settingsVoiceInputMicrophoneGainDetail = "Adjust Voice Input microphone level before speech recognition. Keep it near 0 dB unless speech is too quiet or clipping."
    static let settingsVideoExportFormatTitle = "Video Export Format"
    static let settingsVideoExportFormatDetail = "Choose the saved video file format for Video with Subtitles export. Subtitle Video export always saves a transparent MOV."
    static let settingsVideoExportFormatMP4Title = "MP4"
    static let settingsVideoExportFormatMOVTitle = "MOV"
    static let settingsVideoExportFormatAV1WebMTitle = "WebM (AV1)"
    static let settingsVideoExportLoudnessTitle = "Normalize Export Loudness"
    static let settingsVideoExportLoudnessDetail = "Analyze the final edited audio and apply one uniform gain toward the target, with a -1 dBTP ceiling. Silence and exports without audio are skipped."
    static let settingsVideoExportLoudnessPeakLimitedMessage = "The peak limit kept this export below the target loudness."
    static let settingsVideoExportLoudnessSkippedMessage = "Normalization was skipped because this export has no measurable audio."
    static let settingsVideoExportLoudnessTargetTitle = "Target Loudness"
    static let settingsVideoExportLoudnessLUFSUnit = "LUFS"
    static let settingsAV1ProfileTitle = "AV1 WebM Pixel Profile"
    static let settingsAV1ProfileDetail =
        "Choose the AV1 WebM pixel profile. HDR and Professional 12-bit keep their declared bit depth and color metadata."
    static let settingsAV1ProfileMain8Bit420SDRTitle = "Main 8-bit 4:2:0 SDR"
    static let settingsAV1ProfileMain10Bit420SDRTitle = "Main 10-bit 4:2:0 SDR"
    static let settingsAV1ProfileMain10Bit420HLGTitle = "Main 10-bit 4:2:0 HLG"
    static let settingsAV1ProfileMain10Bit420PQTitle = "Main 10-bit 4:2:0 PQ"
    static let settingsAV1ProfileProfessional12Bit420Title = "Professional 12-bit 4:2:0"
    static let settingsWaveformFloorTitle = "Waveform Floor"
    static let settingsWaveformFloorDetail = "Snap very quiet waveform peaks down to the baseline before drawing them."
    static let settingsWaveformHeightTitle = "Waveform Height"
    static let settingsWaveformHeightDetail = "Adjust vertical waveform amplitude without reloading the current media."
    static let settingsWaveformVADTitle = "VAD"
    /// Legacy title and subtitle of the standalone video-analysis menu. That
    /// menu was merged into Auto Caption, so neither is rendered any more; the
    /// keys stay in the shared catalog because deleting a localization key
    /// breaks every consumer at once and device proofs still name them.
    /// English source; Korean lives in ko.lproj (owner: 영어/한국어 분리 유지).
    static let videoAnalysisMenuTitle = "Video Analysis"
    static let videoAnalysisPopupSubtitle = "Run speech, cut, and speaker analysis in one place."
    static let videoAnalysisCutTabTitle = "Cut Analysis"
    static let videoAnalysisSpeakerTabTitle = "Speaker Recognition"
    static let speakerRecognitionSectionTitle = "On-Device Speaker Recognition"
    static let speakerRecognitionSectionDetail = "Groups voices into up to four speakers, Speaker 1 to Speaker 4. Subtitle timing, text and row count never change; only the speaker attribution is added."
    static let speakerRecognitionLimitTitle = "Speaker Limit"
    static let speakerRecognitionLimitDetail = "Recognizes up to the selected number of speakers. The first detected voice is Speaker 1, followed in first-appearance order."
    static let speakerRecognitionPrivacyDetail = "Runs locally without cloud upload. The optional Neural Speaker Model downloads only when selected."
    static let speakerRecognitionNeedsSubtitlesDetail = "Create or load subtitles first."
    static let settingsSpeakerRecognitionTitle = "Speaker Recognition"
    static let settingsSpeakerRecognitionDetail = "Let Video Analysis group voices into speakers on this device. Off runs no speaker analysis at all."
    static let speakerRecognitionDisabledDetail = "Turn Speaker Recognition on in Settings to run it."
    static let speakerRecognitionDisabledMessage = "Speaker recognition is turned off in Settings."
    static let settingsSpeakerLearningTitle = "Speaker Learning"
    static let settingsSpeakerLearningDetail = "Remember voice characteristics on this device to improve later matching. Visible speaker numbers still follow first-appearance order. Nothing is uploaded."
    static let speakerLearningResetMessage = "Remembered speaker voices were deleted."
    static func speakerLearningResetFailedMessage(_ reason: String) -> String {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty
            ? "Remembered speaker voices could not be deleted."
            : "Remembered speaker voices could not be deleted: \(trimmed)"
    }
    static let speakerEngineSectionTitle = "Recognition Engine"
    static let speakerEngineAcousticName = "Built-in Acoustic Clustering"
    static let speakerEngineFluidAudioName = "Neural Speaker Model"
    static let speakerEngineUnavailableDetail = "This engine is not available yet. Speaker recognition will use the built-in engine."
    static let speakerEngineDownloadFailedMessage = "The speaker model could not be downloaded. Check the connection and try again."
    static let speakerEngineDownloadSpaceMessage = "There is not enough free space to download the speaker model."
    static let speakerEngineModelVerificationFailedMessage = "The downloaded speaker model failed its integrity check and was removed."
    static let speakerEngineDownloadCancelledMessage = "The speaker model download was cancelled."
    static let speakerEngineDownloadTitle = "Download"
    static let speakerEngineDeleteTitle = "Delete"
    static let speakerEngineBuiltInDetail = "Included in the app. Nothing is downloaded."
    static let speakerEngineReadyDetail = "Downloaded and verified. Runs on this device."
    static let speakerEngineDownloadDetail = "Downloads a {size} MB on-device model. Apache-2.0 code, CC BY 4.0 weights."
    static let speakerRecognitionStartButtonTitle = "Start Speaker Recognition"
    static let speakerRecognitionAnalyzingTitle = "Recognizing Speakers…"
    static let speakerRecognitionStartedMessage = "Speaker recognition started."
    static let sourceSubtitleRecognitionIncompleteMessage = "Additional source caption recognition couldn't finish. Existing captions are preserved."
    static let speakerRecognitionCancelledMessage = "Speaker recognition cancelled."
    static let speakerRecognitionNeedsSubtitlesMessage = "Create or load subtitles before starting speaker recognition."
    static let speakerRecognitionNeedsAudioMessage = "Load a video with audio before starting speaker recognition."
    static let waveformVADNeedsVideoMessage = "Load a video with audio before starting VAD."
    static func speakerRecognitionCompletedMessage(speakerCount: Int) -> String {
        "Speaker recognition completed: \(speakerCount) speakers. Subtitle timing is unchanged."
    }
    /// Low-confidence outcome. The rows DID get speaker badges, so the sentence
    /// has to lead with that and then say the recognition was uncertain — the
    /// owner can retype or clear any badge exactly as before.
    static func speakerRecognitionProvisionalMessage(speakerCount: Int) -> String {
        "Speakers assigned with low confidence: \(speakerCount) speakers. Check the speaker badges and correct any that are wrong."
    }
    /// Deliberately worded with "couldn't": `BottomMenuPresentation.severity`
    /// classifies that as a failure line, which doubles its dwell time and
    /// protects it from eviction. The 2026-08-04 field run ended silently for
    /// the owner because a routine info line expired during a 28-minute
    /// analysis.
    static let speakerRecognitionIndeterminateMessage = "Speaker recognition couldn't separate the voices in this audio. No speaker was assigned and existing speaker assignments were not changed."
    static func speakerRecognitionFailedMessage(_ reason: String) -> String {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty
            ? "Speaker recognition failed."
            : "Speaker recognition failed: \(trimmed)"
    }
    static let vadAutoCutTitle = "Auto Cut Boundaries"
    static let vadAutoCutOnDetail = "A VAD run also detects video cut boundaries and splits clips."
    static let vadAutoCutOffDetail = "VAD detects speech regions only."
    static let vadNoiseSuppressionTitle = "Noise Reduction (WebRTC APM)"
    static let vadNoiseSuppressionOnDetail = "Reduces steady background noise in the VAD analysis input. Original audio is unchanged."
    static let vadNoiseSuppressionOffDetail = "Uses the original analysis audio without noise reduction."
    static let commonApplyTitle = "Apply"
    static let vadStartButtonTitle = "Start VAD"
    /// Per-tab start for Auto Caption only, next to the merged menu's combined
    /// 시작 / 정지 bar.
    static let autoCaptionStartButtonTitle = "Start Auto Caption"
    static let autoCaptionPowerPromptTitle = "Connect to Power"
    static let autoCaptionPowerBatteryMessage =
        "Connect this device to power for Auto Caption. You can continue on battery."
    static let autoCaptionPowerBatteryClampMessageTemplate =
        "Connect this device to power for Auto Caption. Continuing on battery will use Cut Analysis precision {value2} instead of {value1} for this run."
    static let autoCaptionPowerContinueButtonTitle = "Continue on Battery"
    static let autoCaptionPowerCancelButtonTitle = "Cancel"
    /// Per-tab descriptions of the merged Auto Caption menu (owner 2026-08-05
    /// "각 탭별로 설명을 추가"). 컷 분석 already shipped one; these give the
    /// other tabs the same plain title + detail introduction.
    static let autoCaptionSectionDetail = "Turns the video's speech into subtitles on this device, using the recognition model you select below."
    static let vadSectionTitle = "Speech Region Detection (VAD)"
    static let vadSectionDetail = "Finds where speech actually occurs in the audio, so subtitles and cut boundaries follow real speech instead of silence."
    static let cutAnalysisSectionTitle = "Video Cut Analysis (Clip Split)"
    static let silenceCutSplitTitle = "Split Silence into Cuts"
    static let silenceCutSplitDetail = "Use VAD to divide silence into editable cuts. Keep a margin around speech. Silence cuts do not auto-snap subtitles."
    static let silenceCutMinimumTitle = "Minimum Silence Duration"
    static let silenceCutMinimumDetail = "Silence at least this long qualifies for a cut."
    static let silenceCutSpeechMarginTitle = "Speech Margin"
    static let silenceCutSpeechMarginDetail = "Keep this much audio beside the start and end of speech."
    static let silenceCutSecondsValue = "{value1} s"
    static let silenceCutAutoDeleteTitle = "Auto-Delete Silence Cuts"
    static let silenceCutAutoDeleteDetail = "Also turns on Split Silence. Removes qualifying silence from the edited timeline before Auto Caption, then runs Video Cut Analysis."
    static let silenceCutApplyFailedMessage = "Silence cuts could not be applied. Auto Caption was stopped to protect the edited timeline."
    /// The 컷 분석 tab's explicit delete button. Unlike Auto-Delete above, which
    /// waits for the next Auto Caption run, this deletes right now.
    static let silenceCutDeleteStartButtonTitle = "Start Silence Cut Delete"
    static let silenceCutDeleteDetail = "Deletes qualifying silence from the edited timeline right now. Runs speech detection first when it has not run yet."
    static let silenceCutDeleteRunningTitle = "Deleting Silence…"
    static let silenceCutDeleteFailedMessage = "Silence cuts could not be deleted."
    static let silenceCutDeleteNoSilenceMessage = "No silence is long enough to delete with the current settings."
    static let cutAnalysisSectionDetail = "Independently of speech VAD, finds scene changes with 1-frame precision and splits clips."
    static let cutAnalysisExternalPowerRequiredMessage =
        "Connect this device to a charger before starting Cut Analysis."
    static let cutAnalysisPrecisionTitle = "Precision"
    static let cutAnalysisPrecisionDetail = "Lower numbers run faster; higher numbers increase cut-detection accuracy."
    static let cutAnalysisAnalyzingTitle = "Analyzing…"
    static let cutAnalysisStartButtonTitle = "Start Cut Analysis"
    static let cutAnalysisSubtitleAutoSnapTitle = "Subtitle Auto Snap"
    static let cutAnalysisSubtitleAutoSnapOnDetail = "Subtitles near a cut boundary align onto it automatically."
    static let cutAnalysisSubtitleAutoSnapOffDetail = "Subtitle timing is left untouched at cut boundaries."
    static let settingsModelStorageTitle = "Recognition Model Storage"
    static let settingsModelStorageDetail = "Space used by installed recognition models. Delete all but the selected model to free space."
    static let settingsModelStorageInstalledTemplate = "{count} models installed"
    static let settingsModelStorageDeleteUnusedTitle = "Delete Unused Models"
    static let settingsStorageBreakdownTitle = "Storage Breakdown"
    static let settingsStorageBreakdownDetail = "Everything the app stores on this device, line by line: the app itself, each installed model, caches, temporary files and projects. The total is close to the app size shown in the system Settings."
    static let settingsStorageBreakdownTotalTemplate = "Total {bytes}"
    static let settingsStorageBreakdownMeasuringTitle = "Measuring…"
    static let settingsStorageBreakdownAppTitle = "App"
    static let settingsStorageBreakdownModelSupportTitle = "Model Support Files"
    static let settingsStorageBreakdownCoreMLCacheTitle = "Core ML Compile Cache"
    static let settingsStorageBreakdownCachesTitle = "Caches"
    static let settingsStorageBreakdownDocumentsTitle = "Projects and Documents"
    static let settingsStorageBreakdownOtherTitle = "Other App Data"
    static let settingsWaveformVADDetail = "Turn waveform speech detection on or off, and choose a preset from 0 to 20."
    static let settingsWaveformVADPresetTitle = "Preset"
    static let settingsWaveformVADPresetDetail = "0 is conservative and 20 is sensitive."
    static let settingsVoiceInputLanguageTitle = "Language"
    static let settingsVoiceInputLanguageDetail = "Choose a major language for speech recognition in Voice Input, Script, and Live VAD. Automatic uses the system default."
    static let settingsVoiceInputLanguageAutomaticTitle = "Automatic"
    static let settingsSubtitleSaveFormatTitle = "Subtitle Save Format"
    static let settingsSubtitleSaveFormatDetail = "Choose whether SRT save keeps plain subtitle text or writes speaker color tags for speaker-separated subtitles."
    static let settingsSubtitleSaveFormatPlainTitle = "Plain"
    static let settingsSubtitleSaveFormatSpeakerColorsTitle = "Speaker Colors"
    static let settingsSubtitleSaveFormatPremiumLockedTitle = "Premium"
    static let settingsTemporaryStorageTitle = "Temporary Files"
    static let settingsTemporaryStorageDetail = "Shows reclaimable temporary files and unused app-owned working copies, including registered generated files in Documents. Projects, original videos, exports, downloaded models and files still in use are preserved."
    static let settingsTemporaryStorageRefreshTitle = "Refresh"
    static let settingsTemporaryStorageFilesTemplate = "{count} files"
    static let settingsTemporaryStorageReclaimableTemplate = "Reclaimable {bytes}"
    static let settingsTemporaryStorageLogicalAllocatedTemplate = "Logical {logical} · Allocated {allocated}"
    static let settingsTemporaryStorageDeferredE5RTTitle = "E5RT cleanup scheduled for next launch"
    static let settingsDiagnosticsLogExportTitle = "Send Logs"
    static let settingsDiagnosticsLogExportDetail = "Save current automation and interaction logs to iCloud Drive > FINALiER > FINALiERLogs."
    static let settingsDiagnosticsLogExportActionTitle = "Upload"
    static let settingsBugReportTitle = "Report a Problem"
    static let settingsBugReportDetail = "Review a sanitized recent diagnostics report, then send it to FINALiER Support or share it as a file. This report is sent only after you agree and choose Send or Share File."
    static let settingsBugReportActionTitle = "Report"
    static let settingsUsageStatisticsTitle = "Send Anonymous Usage Statistics"
    static let settingsUsageStatisticsDetail = "Sends anonymous counts of the features used, errors and processing times to help improve FINALiER. Videos, subtitles and file names are never sent. Problem reports you send yourself are separate from this setting."
    // FNR1207A01: one-line notices when cloud recognition falls back.
    static let cartesiaFallbackMissingKey = "Cloud recognition needs your Cartesia key. On-device recognition was used instead."
    static let cartesiaFallbackOffline = "No network connection. On-device recognition was used instead."
    static let cartesiaFallbackUnauthorized = "Cartesia did not accept the key. On-device recognition was used instead."
    static let cartesiaFallbackRateLimited = "The Cartesia usage limit was reached. On-device recognition was used instead."
    static let cartesiaFallbackTimedOut = "Cartesia did not respond in time. On-device recognition was used instead."
    static let cartesiaFallbackServer = "Cartesia could not process the audio. On-device recognition was used instead."
    static let cartesiaSendingDetail = "Sending audio to Cartesia"
    static let cartesiaTranscribingDetail = "Cartesia is transcribing"
    static let videoExportContinuedTaskTitle = "Video Export"
    static let analysisAutoResumedFromRollbackMessage = "Automatically resumed from 5 segments before the interruption."
    static let analysisPausedForBackgroundLimitMessage = "Paused by background time limit. Will resume automatically from 5 segments back."
    static let videoExportAutoResumedMessage = "Resuming interrupted video export automatically."
    static let analysisResumeBannerTitle = "Interrupted analysis can be resumed"
    static let analysisResumeBannerDetail = "Resumes from 5 segments before the stop point so no section is missed."
    static let analysisResumeBannerConfirm = "Resume"
    static let analysisResumeBannerDismiss = "Dismiss"
    static let cartesiaSendPromptTitle = "Send audio to Cartesia?"
    static let cartesiaSendPromptMessage = "About {minutes} min of audio taken from this video will be sent to Cartesia's servers for recognition with your Cartesia key. The video, file names and the project name are not sent. Under Cartesia's terms the audio and the result may be kept and used to improve its models unless your Cartesia account has opted out. Choosing Send also allows cloud recognition for this project. If the request fails, on-device recognition is used."
    static let cartesiaSendPromptSendButton = "Send"
    static let cartesiaSendPromptOnDeviceButton = "Use On-Device"
    static let cartesiaSettingsSectionTitle = "Cloud Recognition (Beta)"
    static let cartesiaSettingsSectionDetail = "On-device recognition is the default and nothing is sent. If you choose Cartesia here, Auto Caption asks before each send and then sends only the audio to Cartesia's servers."
    static let cartesiaSettingsReadyTitle = "Key saved"
    static let cartesiaSettingsKeyRequiredTitle = "Key needed"
    static let cartesiaSettingsKeyFieldTitle = "Cartesia API key"
    static let cartesiaSettingsKeyStorageDetail = "Your key is kept in this device's Keychain and is sent only to Cartesia."
    static let cartesiaSettingsKeyRejected = "The key could not be saved. Check it and try again."
    static let cartesiaSettingsUseTitle = "Use Cartesia for Auto Caption"
    static let cartesiaSettingsUseDetail = "Off by default. Needs your Cartesia key. Caption queue runs always use on-device recognition."
    static let cartesiaTransferConfirmTitle = "Audio is sent to Cartesia servers"
    static let cartesiaTransferConfirmMessage = "With this on, Auto Caption sends the audio of your video to Cartesia for recognition after you confirm each send. The video itself is not sent. Cartesia may keep the audio and use it to improve its models unless your Cartesia account has opted out; zero retention is offered to Cartesia Enterprise accounts only."
    static let cartesiaTransferConfirmButton = "Turn On"
    static let settingsCartesiaInkAPI = "Cartesia Ink API"
    static let settingsElevenLabsScribeAPI = "Eleven Labs Scribe API"
    static let settingsCartesiaIssueKey = "Open Cartesia API keys"
    static let settingsElevenIssueKey = "Open Eleven Labs API keys"
    static let agentKeyringName = "Keyring"
    static let agentSessionDetail = "Use a trusted FINALiER relay. Share the temporary key only with the chosen agent. Review each editing command here. Leaving this tab or waiting 10 minutes ends the session."
    static let agentRelayAddress = "The FINALiER agent relay is not configured."
    static let agentConnect = "Start agent session"
    static let agentCopy = "Copy connection instructions"
    static let agentCopied = "Copy instructions again"
    static let agentDisconnect = "End agent session"
    static let agentApprove = "Run this command"
    static let agentReject = "Decline command"
    static let agentFailed = "Could not reach the relay. Try reconnecting."
    static let agentPickleName = "Pickle"
    static let agentAllowRequests = "Allow editing requests with approval"
    static let agentToolSearchSubtitle = "Find a subtitle and jump to it"
    static let agentToolEditSubtitle = "Replace selected subtitle text"
    static let agentToolSeekFrame = "Go to frame"
    static let agentToolAddChapter = "Add chapter at playhead"
    static let agentToolJumpChapter = "Jump to chapter number"
    static let agentToolCopyChapters = "Copy chapters to clipboard"
    static let agentToolStartCaptions = "Run Auto Caption with current settings"
    static let agentToolStopCaptions = "Stop Auto Caption"
    static let agentToolDetectSpeech = "Detect speech regions"
    static let agentToolAnalyzeCuts = "Analyze video cuts"
    static let agentToolIdentifySpeakers = "Run speaker separation"
    static let agentToolStartTranslation = "Translate using current settings"
    static let agentToolCancelTranslation = "Cancel translation"
    static let agentToolTranslationTarget = "Add translation language code"
    static let agentToolExportTranslation = "Export translated SRT"
    static let agentToolFontSize = "Set subtitle font size"
    static let agentToolToggleBold = "Toggle bold subtitles"
    static let agentToolRestoreStyle = "Apply saved subtitle style"
    static let agentToolAvatarImport = "Choose an avatar pack to import"
    static let agentToolMediaCopy = "Save and copy media into project"
    static let agentToolReviewImport = "Choose review comments to import"
    static let agentToolReviewCaptions = "Prepare a caption-only review package"
    static let agentToolHelpTour = "Return home and start the core tutorial"
    static let agentToolExportVideo = "Export video with subtitles"
    static let agentToolExportMov = "Export transparent MOV"
    static let agentToolExportCut = "Export smart cut video"
    static let agentToolExportSrt = "Export SRT"
    static let agentToolExportVtt = "Export WebVTT"
    static let agentToolExportText = "Export transcript as text"
    static let agentToolExportMarkdown = "Export transcript as Markdown"
    static let agentToolExportQcCsv = "Export QC report as CSV"
    static let agentToolExportQcText = "Export QC report as text"
    static let agentToolSaveProject = "Save the current project"
    static let agentToolOpenFiles = "Select files to import"
    static let agentToolOpenVideo = "Select a video from Photos"
    static let agentToolOpenProject = "Select a project to open"
    static let agentToolExportProject = "Choose project export options"
    static let agentToolFcpxmlIpad = "Export Final Cut Pro for iPad"
    static let agentToolFcpxmlMac = "Export Final Cut Pro for Mac"
    static let agentToolFcpxmlNoVideo = "Export FCPXML without video"
    static let agentToolExportLuma = "Export for LumaFusion"
    static let agentToolVoiceInput = "Activate voice input controls"
    static let agentToolPencilMode = "Toggle pencil editing"
    static let agentToolTabTiming = "Set timing at playhead"
    static let agentToolEraseTarget = "Erase the current playhead target"
    static let agentToolSliceTarget = "Split the current playhead target"
    static let agentToolCanvasRatio = "Set canvas aspect ratio"
    static let agentToolCanvasResolution = "Set canvas resolution"
    static let agentToolCanvasAll = "Apply canvas settings to all clips"
    static let agentToolCanvasRestore = "Restore original canvas settings"
    static let agentToolDecorText = "Add text sticker"
    static let agentToolDecorBubble = "Add speech bubble"
    static let agentToolDecorShape = "Add shape"
    static let agentToolDecorMove = "Move selected decoration to X,Y (%)"
    static let agentToolDecorScale = "Scale selected decoration (%)"
    static let agentToolDecorRotate = "Rotate selected decoration (degrees)"
    static let agentToolDecorDuplicate = "Duplicate selected decoration"
    static let agentToolDecorDelete = "Delete selected decoration"
    static let agentToolDecorCaption = "Make sticker from current subtitle"
    static let agentToolHandwriting = "Draw a pen stroke using X,Y pairs (%)"
    static let agentToolHandwritingSpeed = "Set handwriting playback speed (%)"
    static let agentToolSubtitleTyping = "Enable typing effect on selected subtitle"
    static let agentToolCheckSubtitles = "Check subtitle quality"
    static let agentHubNeedsLogin = "A signed-in FINALiER account is required to pair an agent. You can check server settings here."
    static let agentTrim = "Shorten the selected clip by two seconds (frames)"
    static let cloudRecognitionSettingsSectionDetail = "On-device recognition is the default and nothing is sent. If you choose a cloud engine here, Auto Caption asks before each send and then sends only the audio to that provider's servers."
    static let elevenLabsFallbackMissingKey = "Cloud recognition needs your ElevenLabs key. On-device recognition was used instead."
    static let elevenLabsFallbackUnauthorized = "ElevenLabs did not accept the key. On-device recognition was used instead."
    static let elevenLabsFallbackRateLimited = "The ElevenLabs usage limit was reached. On-device recognition was used instead."
    static let elevenLabsFallbackTimedOut = "ElevenLabs did not respond in time. On-device recognition was used instead."
    static let elevenLabsFallbackServer = "ElevenLabs could not process the audio. On-device recognition was used instead."
    static let elevenLabsSendingDetail = "Sending audio to ElevenLabs"
    static let elevenLabsTranscribingDetail = "ElevenLabs is transcribing"
    static let elevenLabsSendPromptTitle = "Send audio to ElevenLabs?"
    static let elevenLabsSendPromptMessage = "About {minutes} min of audio taken from this video will be sent to ElevenLabs' servers for recognition with your ElevenLabs key, and the use is charged to your ElevenLabs account. The video, file names and the project name are not sent. ElevenLabs may keep the audio and the result under its terms; zero retention is offered to ElevenLabs enterprise accounts only. Choosing Send also allows cloud recognition for this project. If the request fails, on-device recognition is used."
    static let elevenLabsSettingsKeyFieldTitle = "ElevenLabs API key"
    static let elevenLabsSettingsKeyStorageDetail = "Your key is kept in this device's Keychain and is sent only to ElevenLabs."
    static let elevenLabsSettingsUseTitle = "Use ElevenLabs for Auto Caption"
    static let elevenLabsSettingsUseDetail = "Off by default. Needs your ElevenLabs key. Turning it on turns Cartesia off. Caption queue runs always use on-device recognition."
    static let elevenLabsTransferConfirmTitle = "Audio is sent to ElevenLabs servers"
    static let elevenLabsTransferConfirmMessage = "With this on, Auto Caption sends the audio of your video to ElevenLabs for recognition after you confirm each send. The video itself is not sent. ElevenLabs may keep the audio under its terms; zero retention is offered to ElevenLabs enterprise accounts only."
    // CTR1208A03: Cohere Transcribe, an optional on-device engine (beta).
    static let cohereSettingsSectionTitle = "Cohere Transcribe (Beta)"
    static let cohereSettingsSectionDetail = "An optional on-device recognition engine. The default engine stays in use unless you turn a model on here, and nothing is sent anywhere. Subtitle times follow the sections where someone speaks, so features that need word-level timing, such as splitting a subtitle at the exact word when you cut, are not available with this engine."
    static let cohereModelNanoName = "Cohere Transcribe 2.0 Nano"
    static let cohereModelFullName = "Cohere Transcribe 2.0"
    static let cohereModelDownloadSize = "Download size {size}"
    static let cohereStatusNotDownloaded = "Not downloaded"
    static let cohereStatusDownloading = "Downloading {percent}%"
    static let cohereStatusReady = "Ready"
    static let cohereStatusUnavailable = "Not available"
    static let cohereCancelDownloadTitle = "Cancel Download"
    static let cohereUnavailableMemory = "This model needs a device with {memory} GB of memory or more, so it cannot be chosen on this device."
    static let cohereUnavailableOS = "This model needs iPadOS {version} or later."
    static let cohereUnavailableGeneric = "This model cannot be used on this device."
    static let cohereUseTitle = "Use {model} for Auto Caption"
    static let cohereUseDetail = "Off by default. Caption queue runs always use the default engine."
    static let cohereDownloadSpaceMessage = "There is not enough free space to download this model. Free up some space and try again."
    static let cohereDownloadFailedMessage = "The download did not finish. Check the network connection and try again."
    static let cohereDownloadVerificationFailedMessage = "The downloaded files could not be verified, so they were removed. Try again."
    static let cohereDownloadCancelledMessage = "The download was cancelled."
    static let cohereFallbackModelMissing = "The Cohere model is not ready on this device. The default engine was used instead."
    static let cohereFallbackDeviceNotSupported = "This device cannot run the chosen Cohere model. The default engine was used instead."
    static let cohereFallbackNoSpeechSections = "Speech sections could not be found for Cohere. The default engine was used instead."
    static let cohereFallbackRunFailed = "Cohere could not finish recognition. The default engine was used instead."
    static let cohereRecognizingDetail = "Recognizing with Cohere"
    static let cohereIncompleteSectionsNotice = "Cohere stopped early in {count} sections. Check the subtitles there."
    static func cohereIncompleteSections(count: Int) -> String {
        cohereIncompleteSectionsNotice.replacingOccurrences(of: "{count}", with: String(count))
    }
    static let bugReportConsentTitle = "Send diagnostics to FINALiER Support?"
    static let bugReportConsentDetail = "For troubleshooting this report, FINALiER will prepare up to 1 MB of text from the last 24 hours: app, build and commit, OS and device class, storage totals, temperature and Low Power Mode state, installed speech model versions, counts and a hashed identifier for the open project, recent app and interaction event codes, and Apple crash/hang summaries. Media, subtitle and transcript text, voice references, filenames, paths, email addresses and credentials are removed or replaced with correlation tokens. Send delivers it over an encrypted connection to PostHog, the service FINALiER uses to receive reports, under a random report ID that is not linked to you or to your other reports; PostHog may record the connection's IP address. Share File instead creates a gzip file that the app deletes after the share sheet closes; the apps you share with and the recipient may keep copies under their policies. To delete a report you sent, email support@bokkiyaw.com with the report ID shown after sending. You can review the contents here before agreeing. The report is prepared when you continue, so it may include events newer than this view."
    static let bugReportConsentCheckboxTitle = "I agree to share recent diagnostic logs"
    static let bugReportSendTitle = "Send"
    static let bugReportSendFailedMessage = "FINALiER could not send the report. Check your internet connection and try again, or choose Share File."
    static let bugReportSentTitle = "Report Sent"
    static let bugReportSentMessageTemplate = "Thank you. Report ID: {reportID}. Keep this ID if you want the report deleted later."
    static let bugReportShareFileTitle = "Share File"
    static let bugReportReviewContentsTitle = "Review Contents"
    static let bugReportHideContentsTitle = "Hide Contents"
    static let bugReportPreparationFailedMessage = "FINALiER could not prepare a verified support attachment. No message was sent."
    static let bugReportScreenRecordingGuidance = "Send a screen recording of the problem together with this report and it will be fixed much faster."
    static let bugReportShareSubject = "FINALiER problem report"
    static let settingsRecordingQualityLowTitle = "Low"
    static let settingsRecordingQualityStandardTitle = "Standard"
    static let settingsRecordingQualityHighTitle = "High"
    static let settingsRecordingFormatM4ATitle = "M4A"
    static let settingsRecordingFormatWAVTitle = "WAV"
    static let settingsFooterNote = "Text Size starts at -2 and can be adjusted from -5 to +5."
    static let settingsDefaultTitle = "Default"
    static let settingsSaveTitle = "Save"
    static let settingsMainPlaybackWidgetTitle = "Main Playback Widget"
    static let settingsMainPlaybackWidgetDetail = "Choose the playback widget's normal vertical lane. Clip Edit hides the widget temporarily."
    static let settingsMainPlaybackWidgetTopTitle = "Top"
    static let settingsMainPlaybackWidgetBottomTitle = "Bottom"
    static let settingsLoadTitle = "Load"
    static let settingsMyDefaultsTitle = "My Defaults"
    static let settingsSaveAsUserDefaultTitle = "Save as My Default"
    static let settingsLoadUserDefaultTitle = "Load My Default"
    static let settingsFactoryResetTitle = "Factory Reset"
    static let clearCacheMenuTitle = "Clear Cache"
    static let exitMenuTitle = "Exit"
    /// Editor bottom-menu label: pressing it saves and returns to Home
    /// (owner: "종료" read as quit; the action is really go-home-with-save).
    /// The Home screen's own app-exit button keeps `exitMenuTitle`.
    static let editorHomeMenuTitle = "Home"
    static let recentProjectsTitle = "Recent Projects"
    static let recentProjectRemoveFromHistoryTitle = "Remove from Recent Projects"
    static let projectBrowserTitle = "Projects"
    static let projectBrowserImportTitle = "Open File or Folder"
    static let projectBrowserSupportedFormatsDetail =
        "FINALiER · Final Cut Pro (FCPXML) · LumaFusion\nChoose a project folder or a FINALiER transfer file."
    static let groupProjectsTitle = "Group projects"
    static let individualProjectsTitle = "Individual projects"
    static let groupProjectTypeTitle = "Group project"
    static let individualProjectTypeTitle = "Individual project"
    static let projectBrowserEmptyTitle = "No projects yet"
    static let projectBrowserEmptyDetail = "Saved projects will appear here."
    static let projectBrowserSavedAtTitle = "Saved"
    static let projectBrowserProjectLocationTitle = "Project Location"
    static let projectBrowserVideoLocationTitle = "Video Location"
    static let projectBrowserPhotosLocation = "Photos Library"
    static let projectBrowserUnavailableLocation = "Unavailable"
    static let projectBrowserMetadataTemplate = "{value1}: {value2}"
    static let projectImportEmptyTitle = "Open Project"
    static let projectImportEmptyMessage = "Project is empty."
    static let projectImportAmbiguousMessage =
        "Select a folder that contains exactly one project."
    static let projectImportUnsupportedMessage =
        "This project format is unsupported or invalid."
    static let projectBrowserDeleteTitle = "Delete"
    static let projectBrowserDeleteFailedMessage = "Project delete failed."
    static let projectSelectionTitle = "Select"
    static let projectSelectionDoneTitle = "Done"
    static let projectSelectAllTitle = "Select All"
    static let projectDeselectAllTitle = "Deselect All"
    static let temporaryStorageActiveWorkMessage = "Stop analysis or export before clearing cache."
    static let projectCardRenameTitle = "Rename"
    static let projectCardEditTitle = "Edit Project"
    static let projectCardMemoTitle = "Memo"
    static let projectCardDuplicateTitle = "Duplicate"
    static let projectCardRenameAlertTitle = "Rename Project"
    static let projectCardRenameAlertPlaceholder = "Project name"
    static let projectCardRenameConfirmTitle = "OK"
    static let projectCardDeleteConfirmTitle = "Delete Project"
    static let projectCardDeleteConfirmMessage = "Deletes the selected projects and their generated assets. Deleting a group also deletes its child projects. Unused app-owned working copies are removed. Original videos, exports and files used by other projects are kept."
    static let projectBrowserRenameFailedMessage = "Project rename failed."
    static let projectBrowserDuplicateFailedMessage = "Project duplicate failed."
    static let recentProjectUnavailableMessage = "Recent project unavailable. Use Open File."
    static let recentProjectTemporarySaveTitle = "Recent temporary save"
    static let sttMenuTitle = "Auto Caption"
    // Owner (build 36): the Auto Caption menu's "Subtitle Timing" section label
    // is deleted. The catalog entry `sttSubtitleTimingSectionTitle` is retired
    // with it — nothing renders that heading any more.
    static let sttUsesLoRATitle = "Segmentation (LoRA)"
    static let sttUsesDLTitle = "Timing (DL)"
    static let sttAlignCutsAndGapsTitle = "Align Cuts & Gaps"
    /// Owner 2026-08-04 item 3: the second-model comparison switch is named for
    /// what it does — it cross-validates STT1 against STT2 ("STT2 교차 검증").
    static let sttSTT2CrossValidationTitle = "STT2 Cross-Validation"
    static let sttSTT2CrossValidationUnavailableTitle = "STT2 Cross-Validation Unavailable"
    static let sttGuidanceWhisperModelRequiredTitle = "Whisper Model Required"
    static let sttGuidanceRecognitionModelRequiredTitle = "Recognition Model Required"
    static let sttGuidanceSTT2ModelRequiredTitle = "STT2 Model Required"
    static let sttGuidanceDownloadBeforeAutoCaptionTemplate = "Download {value1} before starting Auto Caption."
    static let sttGuidanceSelectModelBeforeAutoCaptionMessage = "Select a recognition model before starting Auto Caption."
    static let sttGuidanceSelectSecondModelMessage = "Select a second recognition model to fill the STT2 slot."
    static let sttGuidanceDownloadBeforeSTT2Template = "Download {value1} before enabling STT2."
    static let sttSTT2CrossValidationPhoneUnavailableReason =
        "STT2 cross-validation is unavailable on iPhone. Selective STT2 remains available."
    static let sttSTT2CrossValidationMemoryReason =
        "STT2 cross-validation requires at least 7 GB of physical memory."
    static let sttSTT2CrossValidationLowPowerReason =
        "Turn off Low Power Mode before enabling STT2 cross-validation."
    static let sttSTT2CrossValidationThermalReason =
        "Wait until the iPad cools down from its critical thermal state."
    static let sttSTT2CrossValidationPowerReason =
        "Connect the iPad to power before enabling STT2 cross-validation."
    static let subtitleCutsAndGapsUnavailableMessage = "Load a video and subtitles first."
    static let subtitleCutsAndGapsAlreadyAlignedMessage = "Subtitle timing is already aligned."
    static let subtitleEditorPanelTitle = "Subtitle Editor"
    static let subtitleProofreadingTitle = "Proofreading"
    static let subtitleProofreadingWordSuggestionsTitle = "Word Suggestions"
    static let subtitleProofreadingSentenceSuggestionsTitle = "Sentence Suggestions"
    static let subtitleProofreadingShowSuggestionsTitle = "Show Suggestions"
    static let subtitleProofreadingLoadingMessage = "Preparing sentence suggestions…"
    static let subtitleProofreadingUnavailableMessage =
        "Sentence suggestions require Apple Intelligence on this device."
    static let subtitleProofreadingLanguageUnavailableMessage =
        "The subtitle language could not be identified or is not supported for sentence suggestions."
    static let subtitleProofreadingRequestFailedMessage =
        "Sentence suggestions could not be prepared. Try again."
    static let subtitleProofreadingNoSuggestionsMessage = "No suggestions available."
    static let subtitleProofreadingCloseTitle = "Close Proofreading"
    static let subtitleProofreadingLineSuggestionTitle = "Line Suggestion"
    static let subtitleProofreadingLineOriginalTitle = "Current Line"
    static let subtitleProofreadingLineSuggestedTitle = "Suggested Line"
    static let subtitleProofreadingLineAcceptTitle = "Accept"
    static let subtitleProofreadingLineIgnoreTitle = "Ignore"
    static let subtitleProofreadingLocalModelDownloadMessage =
        "To get more suggestions, download the local language model (about 1 GB) in the Auto Caption menu, Translation tab. Everything runs on this device; nothing is sent."
    static let subtitleProofreadingLocalModelActiveMessage =
        "Includes suggestions from the local language model on this device. Nothing is sent."
    static let subtitleEditorUntitledFilename = "Untitled subtitles"
    static func subtitleEditorCount(_ count: Int) -> String {
        "Subtitles: \(count)"
    }
    static let subtitleSearchTitle = "Search Subtitles"
    static let subtitleSearchPlaceholder = "Search subtitles"
    static let subtitleSearchClearTitle = "Clear search"
    static let subtitleSearchDoneTitle = "Done"
    static let subtitleSearchNoResults = "No matching subtitles."
    static let videoPanelTitle = "Video Player"
    static let videoCanvasMenuTitle = "Canvas"
    static let videoCanvasAspectSectionTitle = "Aspect Ratio"
    static let videoCanvasFitSectionTitle = "Fit Method"
    static let videoCanvasResolutionSectionTitle = "Resolution"
    static let videoCanvasResolutionSourceTitle = "Source Resolution"
    static let videoCanvasAspectSourceTitle = "Source Aspect"
    static let videoCanvasFitTitle = "Fit"
    static let videoCanvasFillTitle = "Fill"
    static let videoCanvasStretchTitle = "Stretch"
    static let videoCanvasActualTitle = "Actual"
    static let videoCanvasCustomTitle = "Custom"
    static let videoCanvasAdjustTitle = "Adjust"
    static let videoCanvasEditTitle = "Edit"
    static let videoCanvasApplyTitle = "Apply"
    static let videoCanvasApplyAllTitle = "Apply All"
    static let videoCanvasCanvasSizeTitle = "Canvas Size"
    static let videoCanvasWidthTitle = "Width"
    static let videoCanvasHeightTitle = "Height"
    static let videoCanvasAspectWidthTitle = "Aspect W"
    static let videoCanvasAspectHeightTitle = "Aspect H"
    static let videoCanvasScaleUpTitle = "Scale Up"
    static let videoCanvasMoveUpTitle = "Move Up"
    static let videoCanvasMoveDownTitle = "Move Down"
    static let videoCanvasResetTitle = "Reset Adjust"
    static let videoCanvasUpdatedMessage = "Video canvas updated."
    static let videoCanvasAppliedAllMessage = "Video canvas applied to all clips."
    static let subtitleScissorsSelectedMessage = "Subtitle scissors selected."
    static let clipScissorsSelectedMessage = "Clip scissors selected."
    static let clipLinksTitle = "Clip links"
    static let clipLinksClose = "Close clip links"
    static let clipLinksEmpty = "No subtitles or artwork in this clip."
    static let clipLinksPinAll = "Unlink all"
    static let clipLinksConnectAll = "Link all to clip"
    static let clipLinksArtwork = "Emoticon item"
    static let clipLinksPin = "Unlink and keep playback time"
    static let clipLinksConnect = "Link to clip"
    static let clipLinksReference = "Reference clip"
    static let clipLinksOffset = "Start in clip"
    static let clipLinksBack = "Back to clip links"
    static let clipReorderResetTitle = "Reset"
    static let clipReorderModeFinishBeforeSaveMessage = "Finish Clip Edit before saving."
    static let clipMoveBlockedByHiddenClipMessage = "Can't move across a hidden clip."
    static let clipReorderTransitionRemovalTitle = "Remove disconnected transitions?"
    static let clipReorderTransitionRemovalMessage =
        "This order disconnects {count} transition(s). Continue and remove them?"
    static let clipReorderTransitionRemovalConfirmTitle = "Remove and Reorder"
    static let clipTransitionBoundaryHandleTitle = "Edit clip transition"
    static let clipTransitionEditorTitle = "Clip Transition"
    static let clipTransitionEffectTitle = "Effect"
    static let clipTransitionNoneTitle = "None"
    static let clipTransitionDissolveTitle = "Dissolve"
    static let clipTransitionDurationTitle = "Duration"
    static let clipTransitionAdvancedDurationTitle = "Advanced"
    static let clipTransitionAdvancedTitle = "Advanced"
    static let clipTransitionBackTitle = "Back"
    static let clipTransitionExactDurationTitle = "Exact Duration"
    static let clipTransitionCrossDissolveTitle = "Cross Dissolve"
    static let clipTransitionDipToColorTitle = "Dip to Color"
    static let clipTransitionLinearWipeTitle = "Linear Wipe"
    static let clipTransitionPushTitle = "Push"
    static let clipTransitionSlideTitle = "Slide"
    static let clipTransitionCrossZoomTitle = "Cross Zoom"
    static let clipTransitionBlurDissolveTitle = "Blur Dissolve"
    static let clipTransitionLumaFadeTitle = "Luma Fade"
    static let clipTransitionCircleIrisTitle = "Circle Iris"
    static let clipTransitionNoneSummary = "Cut directly from A to B."
    static let clipTransitionCrossDissolveSummary = "Fade A into B."
    static let clipTransitionDipToColorSummary = "Pass through a solid color."
    static let clipTransitionLinearWipeSummary = "Reveal B across the frame."
    static let clipTransitionPushSummary = "B pushes A out of frame."
    static let clipTransitionSlideSummary = "B slides over A."
    static let clipTransitionCrossZoomSummary = "Zoom A and B as they blend."
    static let clipTransitionBlurDissolveSummary = "Blur A as B comes into focus."
    static let clipTransitionLumaFadeSummary = "Reveal B by A's brightness."
    static let clipTransitionCircleIrisSummary = "Reveal B through a growing circle."
    static let clipTransitionABBadgeTitle = "A → B"
    static let clipTransitionPreviewTitle = "A/B Preview"
    static let clipTransitionPreviewATitle = "A"
    static let clipTransitionPreviewBTitle = "B"
    static let clipTransitionPreviewPlayTitle = "Play preview"
    static let clipTransitionPreviewPauseTitle = "Pause preview"
    static let clipTransitionPreviewScrubTitle = "Scrub preview"
    static let clipTransitionAlignmentTitle = "Placement"
    static let clipTransitionAlignmentCenterTitle = "Center"
    static let clipTransitionAlignmentStartTitle = "Start"
    static let clipTransitionAlignmentEndTitle = "End"
    static let clipTransitionAlignmentCustomTitle = "Custom"
    static let clipTransitionBeforeEditPointTitle = "Before edit point"
    static let clipTransitionAfterEditPointTitle = "After edit point"
    static let clipTransitionLinkSidesTitle = "Link both sides"
    static let clipTransitionEasingTitle = "Easing"
    static let clipTransitionColorTitle = "Color"
    static let clipTransitionMidpointTitle = "Midpoint"
    static let clipTransitionDirectionTitle = "Direction"
    static let clipTransitionReverseTitle = "Reverse"
    static let clipTransitionSoftnessTitle = "Softness"
    static let clipTransitionZoomAmountTitle = "Zoom amount"
    static let clipTransitionEmphasisTitle = "Emphasis"
    static let clipTransitionBlurStrengthTitle = "Blur strength"
    static let clipTransitionOrderTitle = "Order"
    static let clipTransitionCenterXTitle = "Center X"
    static let clipTransitionCenterYTitle = "Center Y"
    static let clipTransitionLinearTitle = "Linear"
    static let clipTransitionSmoothTitle = "Smooth"
    static let clipTransitionLeftTitle = "Left"
    static let clipTransitionRightTitle = "Right"
    static let clipTransitionUpTitle = "Up"
    static let clipTransitionDownTitle = "Down"
    static let clipTransitionLeftToRightTitle = "Left to right"
    static let clipTransitionRightToLeftTitle = "Right to left"
    static let clipTransitionTopToBottomTitle = "Top to bottom"
    static let clipTransitionBottomToTopTitle = "Bottom to top"
    static let clipTransitionInTitle = "In"
    static let clipTransitionOutTitle = "Out"
    static let clipTransitionBothTitle = "Both"
    static let clipTransitionLightToDarkTitle = "Light to dark"
    static let clipTransitionDarkToLightTitle = "Dark to light"
    static let transitionCompositorInvalidRequestMessage =
        "The transition compositor received an invalid request."
    static let transitionCompositorMissingSourceFrameMessage =
        "The transition compositor could not read a source frame."
    static let clipTransitionSecondsPlaceholder = "Seconds"
    static let clipTransitionSecondsUnitTitle = "sec"
    static let clipTransitionAboveRecommendedMessage =
        "Above the recommended 2-second range."
    static let clipTransitionInsufficientMediaMessage =
        "The adjacent clips do not have enough frames for this transition."
    static let clipTransitionAudioDissolveTitle = "Audio Dissolve"
    static let clipTransitionAudioUnavailableMessage =
        "Neither adjacent clip contains audio."
    static let clipTransitionSpecialButtonTitle =
        "Edit selected clip transition"
    static let mergeClipsAtPlayheadTitle = "Merge clips at playhead"
    static let unsupportedTransitionImportTitle = "Unsupported transitions replaced"
    static let unsupportedTransitionImportMessage =
        "{count} unsupported transition(s) were replaced with hard cuts at {locations}."
    static let videoTransportEraserMenuTitle = "Eraser"
    static let playbackSpeedSliderTitle = "Playback speed"
    /// Phase 2 (batch 2026-08-04 #10): accessibility label of the phone
    /// video-corner speaker toggle that presents the volume slider.
    static let videoPanelVolumeToggleTitle = "Show volume"
    static let videoPanelFullscreenTitle = "Play video full screen"
    static let videoPanelExitFullscreenTitle = "Exit full screen"
    static let eraserDeleteClipSegmentTitle = "Delete Clip Segment"
    static let eraserDeleteSubtitleSegmentTitle = "Delete Subtitle Segment"
    static let timelinePanelTitle = "Waveform"
    static let subtitleSegmentsPanelTitle = "Subtitle Segments"
    static let editorLayoutVerticalResizeHandleTitle = "Resize subtitle and timeline"
    /// Owner 2026-07-29 spec 1: the three-line subtitle overlay that replaced
    /// the edit-mode subtitle editor panel. The 2026-07-29 second pass made it
    /// editable, so it now also carries an editing hint.
    static let editModeSubtitleOverlayTitle = "Subtitle overlay"
    static let editModeSubtitleOverlayEditHint =
        "Edit subtitle text. Return splits it at the cursor; Backspace at the start merges it with the previous subtitle."
    static let silenceSegmentDeleteTitle = "Del"
    static let addSilenceSubtitleTitle = "Add subtitle"
    static let selectSubtitleRowTitle = "Select subtitle row"
    static let loadingVideoInfoMessage = "Loading video metadata..."
    static let photoLibraryAccessDeniedStatusMessage = "Photos access is off. Allow access in Settings to reopen album video projects."
    static let photoLibraryAccessDeniedAlertTitle = "Allow Photos Access"
    static let photoLibraryAccessDeniedAlertMessage = "This project uses videos from your photo library. Turn on Photos access for FINALiER in Settings, then reopen the project."
    static let photoLibraryAccessOpenSettingsButton = "Open Settings"
    static let photoLibraryLimitedSelectionMessage = "Some project videos are outside your selected Photos. Add them to continue."
    static let videoPlayerPlaceholderText = "Video Player"
    static let videoReadyMessage = "Video loaded."
    static let emptyVideoMessage = "No Video"
    static let emptySubtitlesMessage = "No Captions"
    static let playheadNoSubtitleMessage = "No Subtitle"
    static let emptyWaveformMessage = "No waveform loaded."
    static let closeSubtitlesButtonTitle = "Close Subtitles"
    static let closeVideoButtonTitle = "Close Video"
    static let deleteNLEClipButtonTitle = "Delete Clip"
    static let deleteNLEClipConfirmButtonTitle = "Delete Clip"
    static let deleteNLEClipCancelButtonTitle = "Cancel"
    static let subtitlesClosedMessage = "Subtitles closed."
    static let videoClosedMessage = "Video closed."
    static let subtitlesClosedUndoHintMessage = "Subtitles closed. Undo restores them."
    static let videoClosedUndoHintMessage = "Video closed. Undo restores it."
    static let subtitleCloseUndoneMessage = "Closed subtitles restored."
    static let videoCloseUndoneMessage = "Closed video restored."
    static let loadingWaveformMessage = "Loading waveform..."
    static let loadingWaveformProgressMessage = "Loading waveform... {percent}%"
    static let waveformFallbackMessage = "No audio waveform. Edit with ruler and subtitle segments."
    static let keyboardEditPlaceholder = "Describe the edit..."
    static let keyboardEditBarTitle = "Keyboard edit bar"
    static let keyboardEditSettingsTitle = "Edit settings"
    static let keyboardEditApplyTitle = "Apply edit"
    static let keyboardNavigationLeftTitle = "Move cursor left"
    static let keyboardNavigationRightTitle = "Move cursor right"
    static let subtitleTextEditedMessage = "Subtitle text edited."
    static let subtitleTimingEditedMessage = "Subtitle timing edited."
    static let subtitleTimingUpdateFailedMessage = "Subtitle timing update failed."
    static let subtitleRowAddedMessage = "Subtitle row added."
    static let subtitleRowDeletedMessage = "Subtitle row deleted."
    static let silenceSegmentDeletedMessage = "Silence segment deleted."
    static let silenceSegmentSplitMessage = "Silence segment split."
    static let silenceSegmentAddedMessage = "Silence converted to subtitle."
    static let subtitleImportRepairTitle = "Subtitle Errors Fixed"
    static let subtitleImportRepairOKTitle = "OK"
    static let subtitleImportRepairAppliedMessage = "Subtitle errors fixed."
    static let subtitleDamageRepairTitle = "Damaged Subtitles Detected"
    static let subtitleDamageRepairConfirmTitle = "Repair"
    static let subtitleDamageRepairLaterTitle = "Later"
    static let subtitleDamageRepairAppliedMessage = "Damaged subtitles repaired."
    static let subtitleDamageManualReviewOnlyMessage =
        "Damaged subtitles were detected but need manual review."
    static let autoCaptionImportFailedMessage = "Auto-caption produced no subtitles."
    static let subtitleSplitMessage = "Subtitle split."
    static let subtitleSplitUnavailableMessage = "Subtitle split unavailable."
    static let splitSubtitleTitle = "Split Subtitle"
    /// Owner (build 34): the 자막 분할 dialog's primary button is the app's
    /// standard confirm. `"Split"` also had to go because the accent-theme entry
    /// of the same source owned the catalog's `"Split"` lookup, which is what
    /// rendered this button as `반반` in Korean.
    static let splitSubtitleConfirmTitle = "OK"
    static let mergeProposalMerge1Title = "Merge 1"
    static let mergeProposalMerge2Title = "Merge N"
    static let segmentSelectionActionOverwriteTitle = "Overwrite"
    static let segmentSelectionActionDeleteTitle = "Delete"
    static let segmentSelectionActionCountFormat = "{count} selected"
    static let segmentSelectionActionRangeBackwardTitle = "Range Left"
    static let segmentSelectionActionRangeForwardTitle = "Range Right"
    static let playheadSliceActionDeleteSubtitleTitle = "Subtitle Delete"
    static let playheadSliceActionSplitClipTitle = "Clip Split"
    static let segmentBoundaryAdjustedMessage = "Segment boundary adjusted."
    static let subtitleSegmentMovedMessage = "Subtitle segment moved."
    nonisolated static let subtitleEditLogVADResult = "VAD result"
    nonisolated static let subtitleEditLogVADSkipped = "VAD skipped"
    nonisolated static let subtitleEditLogLoRARefined = "LoRA refined"
    nonisolated static let subtitleEditLogLoRASkipped = "LoRA skipped"
    nonisolated static let subtitleEditLogDLRefined = "DL refined"
    nonisolated static let subtitleEditLogDLSkipped = "DL skipped"
    nonisolated static let subtitleEditLogCutSnapped = "Cut snapped"
    nonisolated static let subtitleEditLogCutSnapSkipped = "Cut snap skipped"
    nonisolated static let subtitleEditLogSpeakerAssigned = "Speaker assigned"
    nonisolated static let subtitleEditLogSpeakerSkipped = "Speaker skipped"
    nonisolated static let subtitleEditLogNeedsReview = "Needs review"
    static let subtitleSegmentsMergedMessage = "Subtitle segments merged."
    static let subtitleSegmentOverwriteAppliedMessage = "Covered subtitle deleted."
    static let subtitleSelectionDeletedMessage = "Selected subtitles deleted."
    static let subtitleSpeakerAssignedMessage = "Subtitle speaker assigned."
    static let subtitleSpeakerFilterAllTitle = "All"
    static let subtitleSpeakerFilterSelectionCount = "{selection}: {count}"
    static let subtitleSpeakerFilterTitle = "Speaker filter"
    static let voiceInputPendingText = "Voice input pending"
    static let voiceSegmentRouteTitle = "Voice Segment"
    static let voiceScriptRouteTitle = "Script Authoring"
    static let voiceMenuLoadVideoDetail = "Load a video first, then choose Voice Segment, Voice Input, or Live VAD."
    static let voiceMenuSelectedPlaceholderDetail = "Voice input pending is selected. Tap Voice again to open speech input for that subtitle."
    static let voiceMenuGapReadyDetail = "The playhead is in a gap. Mark Start, create a placeholder, or start Live VAD."
    static let voiceMenuMovePlayheadIntoGapDetail = "Move the playhead into a gap to create a placeholder, or start Live VAD after loading video."
    static let voiceSegmentReadyDetail = "Mark a temporary start boundary in this gap, move the playhead, then create a voice segment."
    static let voiceSegmentOverlapDetail = "Move the boundaries into a gap before creating the segment."
    static let voiceSegmentMinimumSpanDetail = "Move the playhead at least 0.1 seconds before creating the segment."
    static let voiceSegmentRouteNeedsVideoDetail = "Load a video first to create a temporary voice segment."
    static let voiceSegmentMoveIntoGapDetail = "Move the playhead into a gap, then mark the temporary start boundary."
    static let voiceSegmentCreatePlaceholderDetail = "Create the placeholder, then select Voice input pending and tap Voice again for speech input."
    static let voiceSegmentCreatedMessage = "Voice segment created."
    static let voiceSegmentUnavailableMessage = "Voice segment unavailable."
    static let voiceInputRouteNeedsVideoDetail = "Load a video first, then create a Voice input pending placeholder in a gap."
    static let voiceInputRouteCreatePlaceholderDetail = "Create Voice input pending first, then select it and tap Voice again."
    static let voiceInputRouteSelectedPlaceholderDetail = "Voice input pending is ready. Tap Voice again to open speech input."
    static let voiceScriptRouteNeedsVideoDetail = "Load a video first, then enter Script mode."
    static let voiceScriptRouteReadyDetail = "Enter Script mode to step through segments and record each line."
    static let voiceInputLiveVADQuickStartTitle = "Live VAD"
    static let voiceInputLiveVADReadyDetail = "Start live voice capture, speak naturally, then stop to build voice subtitles."
    static let voiceInputLiveVADNeedsVideoDetail = "Load a video first, then start live microphone capture."
    static let voiceInputLiveVADDetectorDefaultLabel = "WebRTC VAD (BSD)"
    static let voiceInputLiveVADCancelledMessage = "Voice capture cancelled."
    static let voiceInputLiveVADUnavailableMessage = "Voice capture unavailable."
    static let voiceInputSpeechPanelTitle = "Voice Input"
    static let voiceInputSpeechReadyDetail = "Tap Start Listening, speak for the selected segment, then stop and tap OK to apply the text."
    static let voiceInputSpeechRequestingPermissionsDetail = "Requesting Speech and Microphone permission."
    static let voiceInputSpeechListeningDetail = "Recording speech for the selected segment."
    static let voiceInputSpeechFinalizingDetail = "Finalizing the spoken text for this segment."
    static let voiceInputSpeechReviewDetail = "Review the transcript, then tap OK to apply it."
    static let voiceInputSpeechSegmentTitle = "Segment"
    static let voiceInputSpeechDurationTitle = "Duration"
    static let voiceInputSpeechTranscriptTitle = "Transcript"
    static let voiceInputSpeechCurrentSubtitleTitle = "Current Subtitle"
    static let voiceInputSpeechTranscriptPlaceholder = "Speak after tapping Start Listening."
    static let voiceInputSpeechOKTitle = "OK"
    static let voiceInputSpeechAppliedMessage = "Voice input applied."
    static let voiceInputSelectSubtitleFirstMessage = "Select a subtitle first."
    static let voiceInputNoSubtitlesMessage = "Add a subtitle first."
    static let voiceInputSpeechCancelledMessage = "Voice input cancelled."
    static let voiceInputSpeechUnavailableMessage = "Voice input unavailable."
    static let voiceScriptAuthoringReadyMessage = "Script mode ready."
    static let voiceScriptAuthoringStoppedMessage = "Script mode closed."
    static let voiceScriptAuthoringUnavailableMessage = "Script mode unavailable."
    static let voiceInputVADSegmentsUnavailableMessage = "Voice subtitles unavailable."
    static let subtitleStyleTitle = "Subtitle Style"
    static let subtitleStylePreviewToggleAccessibilityHint = "Double tap to toggle this option."
    static let subtitleStylePreviewSpeaker1Sample = "Speaker 1 preview"
    /// Owner: the speaker-2 sample runs long on purpose so alignment and icon
    /// alignment differences are visible in the preview.
    static let subtitleStylePreviewSpeaker2Sample = "Speaker 2 preview line, long enough to show alignment"
    static let subtitleStyleTextTabTitle = "Text"
    static let subtitleStyleBackgroundTabTitle = "Background"
    static let subtitleStyleFooterExportAccessibilityTitle = "Video Export"
    static let subtitleStyleExportTransparentMOVTitle = "Subtitle Video Export"
    static let subtitleStyleExportVideoTitle = "Full Video Export (Encoded)"
    static let subtitleStyleExportSmartCutTitle = "Speed Cut Export (Lossless)"
    static let subtitleStyleExportSRTTitle = "Export SRT Subtitles"
    static let subtitleStyleExportTranslatedSRTTitle = "Export Translated SRT Subtitles"
    static let subtitleStyleExportWebVTTTitle = "Export WebVTT Subtitles"
    static let subtitleStyleSpeakerTabTitle = "Speaker"
    static let subtitleStyleSystemTabTitle = "System"
    // TXTDCR1205: text stickers and decoration.
    static let decorTabTitle = "Decoration"
    static let decorTextStickersTitle = "Text Stickers"
    static let decorShapesTitle = "Shapes and Doodles"
    static let decorEmojiTitle = "Illustrated Stickers"
    static let decorHandwritingTitle = "Handwriting"
    static let decorHandwritingOpenAccessibilityTitle = "Write by Hand"
    static let decorHandwritingPenTitle = "Pen"
    static let decorHandwritingPencilTitle = "Pencil"
    static let decorHandwritingMarkerTitle = "Marker"
    static let decorHandwritingCrayonTitle = "Crayon"
    static let decorHandwritingHighlighterTitle = "Highlighter"
    static let decorHandwritingRedoStrokeTitle = "Redo Stroke"
    static let decorHandwritingEraserTitle = "Stroke Eraser"
    static let decorHandwritingGuideToggleTitle = "Toggle Character Grid"
    static let decorHandwritingQuickShapeTitle = "Snap Shapes on Hold"
    static let decorHandwritingPreviewToggleTitle = "Toggle Live Preview"
    static let decorHandwritingCancelTitle = "Cancel Handwriting"
    static let decorHandwritingUndoStrokeTitle = "Undo Last Stroke"
    static let decorHandwritingClearTitle = "Clear Handwriting"
    static let decorHandwritingDoneTitle = "Add Handwriting to Video"
    static let decorHandwritingWidthTitle = "Line Width"
    static let decorHandwritingReplayTitle = "Replay as Written"
    static let decorHandwritingScrollBackTitle = "Show Earlier Cells"
    static let decorHandwritingScrollForwardTitle = "Show Next Cells"
    static let decorHandwritingSpeedTitle = "Writing Speed"
    static let decorHandwritingPreviewTitle = "Handwriting Preview"
    static let decorHandwritingEffectTitle = "Writing Effect"
    static let decorHandwritingTapToAddTitle = "Tap here to add handwriting"
    static let decorHandwritingTapToAddDescription = "Write in the grid pad below and tap ✓ to place it on your video."
    static let decorHandwritingSettingsTitle = "Handwriting Settings"
    static let decorHandwritingGapTitle = "Handwriting Cell Spacing"
    static let decorHandwritingMaxColumnsTitle = "Max Characters per Line"
    static let decorHandwritingMaxRowsTitle = "Max Lines"
    static let decorHandwritingBackdropTitle = "Auto Background"
    static let decorHandwritingBackdropNoneTitle = "None"
    static let decorHandwritingBackdropOutlineTitle = "Stroke Outline"
    static let decorHandwritingBackdropBoxTitle = "Full Box"
    static let decorHandwritingBackdropThicknessTitle = "Padding"
    static let decorHandwritingSoundTitle = "Writing Sound"
    static let decorHandwritingSoundNoneTitle = "None"
    static let decorHandwritingSoundPreviewAccessibilityTitle = "Preview Writing Sound"
    static let decorHandwritingSfx01 = "Pencil"
    static let decorHandwritingSfx02 = "Soft Pencil"
    static let decorHandwritingSfx03 = "Ballpoint Pen"
    static let decorHandwritingSfx04 = "Felt Pen"
    static let decorHandwritingSfx05 = "Permanent Marker"
    static let decorHandwritingSfx06 = "Whiteboard Marker"
    static let decorHandwritingSfx07 = "Chalkboard"
    static let decorStickerAllTitle = "All Stickers"
    static let decorStickerWinterTitle = "Winter Holidays"
    static let decorStickerTechTitle = "Computers and Phones"
    static let decorStickerEffectsTitle = "Visual Effects"
    static let decorStickerShapesTitle = "Geometric Shapes"
    static let decorStickerLinesTitle = "Decorative Lines"
    static let decorStickerLettersTitle = "Letters"
    static let decorStickerDigitsTitle = "Numbers"
    static let decorStickerRatingTitle = "Ratings"
    static let decorStickerVlogTitle = "Vlog"
    static let decorStickerFashionTitle = "Fashion"
    static let decorStickerDiaryTitle = "Diary Stickers"
    static let decorStickerSeasonsTitle = "Seasonal Moments"
    static let decorStickerCuteTitle = "Cute Characters"
    static let decorStickerFunTitle = "Funny Reactions"
    static let decorStickerSketchTitle = "Pencil Sketches"
    static let decorStickerFoilTitle = "Foil Balloons"
    static let decorStickerNeonTitle = "Neon Signs"
    static let decorStickerPixelTitle = "Retro Pixels"
    static let decorStickerBubblesTitle = "Speech Bubbles"
    static let decorStickerLoveTitle = "Hearts and Love"
    static let decorStickerFramesTitle = "Frames"
    static let decorStickerLabelsTitle = "Labels and Tags"
    static let decorStickerSocialTitle = "Social Reactions"
    static let decorStickerPartyTitle = "Celebrations"
    static let decorStickerWeatherTitle = "Weather"
    static let decorStickerOutdoorTitle = "Camping and Outdoors"
    static let decorStickerDessertTitle = "Desserts"
    static let decorStickerMealsTitle = "Meals"
    static let decorStickerSportsTitle = "Sports"
    static let decorStickerMusicTitle = "Music"
    static let decorStickerPalsTitle = "Characters"
    static let decorPlacesTitle = "Local Landmarks"
    static let decorPlacesSearch = "Find a landmark"
    static let decorPlacesEmpty = "No matching landmarks"
    static let decorPlacesAll = "All regions"
    static let decorMixTitle = "Mix & Match"
    static let decorStickerMoodsTitle = "Expressive Moods"
    static let decorStickerPointersTitle = "Point Markers"
    static let decorStickerArrowsTitle = "Direction Arrows"
    static let decorStickerFocusTitle = "Attention Marks"
    static let decorStickerMemoTitle = "Paper Notes"
    static let decorStickerStudioTitle = "Film Studio"
    static let decorStickerJourneyTitle = "Travel"
    static let decorStickerCafeTitle = "Café Drinks"
    static let decorStickerBotanicTitle = "Flowers and Plants"
    static let decorStickerPlaytimeTitle = "Games and Crafts"
    static let decorStickerWorkshopTitle = "Workshop Pals"
    static let decorStickerCosmosTitle = "Space Explorers"
    static let decorGridTitle = "Grid"
    static let decorGridOffTitle = "Turn Grid Off"
    static let decorGridSpacingTitle = "Grid Spacing"
    static let decorGridCoarseTitle = "Coarse (4)"
    static let decorGridMediumTitle = "Medium (8)"
    static let decorGridFineTitle = "Fine (16)"
    static let decorFromSubtitleTitle = "Sticker From Current Subtitle"
    static let decorBubbleFromSubtitleTitle = "Make Speech Bubble From Current Subtitle"
    static let decorTypographyTitle = "Typography"
    static let decorTextFinishTitle = "Outline and Shadow"
    static let decorItalicTitle = "Italic"
    static let decorAlignLeftTitle = "Align Left"
    static let decorAlignCenterTitle = "Align Center"
    static let decorAlignRightTitle = "Align Right"
    static let decorTrackingTitle = "Tracking"
    static let decorTextOutlineTitle = "Text Outline"
    static let decorBlurTitle = "Shadow Blur"
    static let decorBubbleShapeTitle = "Bubble Shape"
    static let decorBubbleAutoTitle = "Fit to Text"
    static let decorBubbleRoundTitle = "Round Bubble"
    static let decorBubbleSquareTitle = "Square Bubble"
    static let decorBubbleThoughtTitle = "Thought Bubble"
    static let decorBubbleShoutTitle = "Shout Bubble"
    static let decorWrapWidthTitle = "Wrap Width"
    static let decorTailTitle = "Tail Angle"
    static let decorInkTimingTitle = "Stroke Timing"
    static let decorInkFitTitle = "Fit to Segment"
    static let decorInkSequenceTitle = "Draw Layers With the Same Start in Order"
    static let decorFromSubtitleAccessibilityTitle = "Make Sticker From Current Subtitle"
    static let decorMyStickersTitle = "My Stickers"
    static let decorRemoveFromMyStickersTitle = "Remove From My Stickers"
    static let decorSaveToMyStickersAccessibilityTitle = "Save to My Stickers"
    static let decorSelectedTitle = "Selected Sticker"
    static let decorAddStickerAccessibilityFormat = "Add {name} {number}"
    static let decorDuplicateAccessibilityTitle = "Duplicate Sticker"
    static let decorBringToFrontAccessibilityTitle = "Bring Sticker to Front"
    static let decorSendToBackAccessibilityTitle = "Send Sticker to Back"
    static let decorLockAccessibilityTitle = "Lock Sticker"
    static let decorUnlockAccessibilityTitle = "Unlock Sticker"
    static let decorDeleteAccessibilityTitle = "Delete Sticker"
    static let decorTextFieldPlaceholder = "Sticker Text"
    static let decorColorTitle = "Sticker Color"
    static let decorScaleUpTitle = "Enlarge Sticker"
    static let decorScaleDownTitle = "Shrink Sticker"
    static let decorRotateLeftTitle = "Rotate Sticker Left 15°"
    static let decorRotateRightTitle = "Rotate Sticker Right 15°"
    static let decorOpacityTitle = "Sticker Opacity"
    static let decorExitTitle = "Exit"
    static let decorExitNoneTitle = "No Exit Effect"
    static let decorExitFadeTitle = "Fade Out"
    static let decorExitPopTitle = "Shrink Away"
    static let decorExitZoomTitle = "Zoom Away"
    static let decorExitSpinTitle = "Spin Out"
    static let decorExitBounceTitle = "Bounce Out"
    static let decorExitLeftTitle = "Slide Out Left"
    static let decorExitRightTitle = "Slide Out Right"
    static let decorExitTopTitle = "Slide Out Up"
    static let decorExitBottomTitle = "Slide Out Down"
    static let decorEntranceTitle = "Entrance"
    static let decorEntranceNoneTitle = "No Entrance"
    static let decorEntranceFadeTitle = "Fade In"
    static let decorEntrancePopTitle = "Pop"
    static let decorEntranceBounceTitle = "Bounce"
    static let decorEntranceStampTitle = "Stamp"
    static let decorEntranceSlideTitle = "Slide Up"
    static let decorEntranceTypewriterTitle = "Typewriter"
    static let decorEntranceWriteOnTitle = "Write On"
    // EMOCNV1209: the Emoticon Canvas row and its menus.
    static let decorOverlapPickerTitle = "Choose an overlapping item"
    static let decorEmoticonCanvasTitle = "Emoticon Canvas"
    static let decorEmoticonCanvasAddAccessibilityTitle = "Add to Emoticon Canvas"
    static let decorEmoticonCanvasBackToAddTitle = "Back to Emoticon Canvas Add Menu"
    static let decorEmoticonCanvasBackAccessibilityTitle = "Back to Subtitle List"
    static let decorEmoticonCanvasTextKindTitle = "Text Sticker"
    static let decorEmoticonCanvasBubbleKindTitle = "Speech Bubble"
    static let decorEmoticonCanvasStickerKindTitle = "Sticker"
    static let decorEmoticonCanvasShapeKindTitle = "Shape"
    static let subtitleStyleSpeakerCustomizationTitle = "Premium Speaker Customization"
    static let subtitleStyleSpeakerCustomizationDetail = "Attach custom prefixes or avatar icons to the S1 through S4 speakers."
    static let subtitleStyleSpeakerPrefixTitle = "Prefix"
    static let subtitleStyleSpeakerPrefixStyleButtonTitle = "Style"
    static let subtitleStyleSpeakerPrefixStyleTitle = "Prefix Style"
    static let subtitleStyleSpeakerPrefixStylePreviewText = "Test subtitle"
    static let subtitleStyleSpeakerPrefixStyleDetail = "These settings apply to the prefix text only, not to the caption body."
    static let subtitleStyleSpeakerPrefixStyleCustomFontTitle = "Custom Font"
    static let subtitleStyleSpeakerPrefixStyleCustomTextColorTitle = "Custom Text Color"
    static let subtitleStyleSpeakerPrefixStyleInheritedDetail = "Prefix follows the caption font and the speaker color."
    /// Owner (build 39): the button sits inside that editor, so the long
    /// "Reset Prefix Style" only repeated the panel title.
    static let subtitleStyleSpeakerPrefixStyleResetTitle = "Reset"
    static let subtitleStyleSpeakerPrefixSpacingTitle = "Prefix Spacing"
    static let subtitleStyleSpeakerAvatarTitle = "Avatar"
    static let subtitleStyleSpeakerAvatarNoneTitle = "None"
    static let subtitleStyleSpeakerAvatarFavoritesTitle = "Favorites"
    static let subtitleStyleSpeakerAvatarMoreTitle = "More Avatars"
    static let subtitleStyleSpeakerAvatarImportTitle = "Import Character Pack"
    static let speakerAvatarImportSourceTitle = "Choose Import Source"
    static let speakerAvatarImportFromAlbumTitle = "Album"
    static let speakerAvatarImportFromFilesTitle = "Files"
    static let speakerAvatarImageSheetIssueTemplate = "{filename}: {problem}"
    static let speakerAvatarImageSheetMissingTalkingReason = "Add a same-named Talking PNG."
    static let speakerAvatarImageSheetUnreadableReason = "The PNG could not be read."
    static let speakerAvatarImageSheetDimensionsTemplate = "The sheet must be 1800 × 1800. It is {width} × {height}."
    static let speakerAvatarImageSheetTransparencyReason = "The sheet needs a transparent background."
    static let speakerAvatarImageSheetMissingTileTemplate = "Required tile {tile} is empty."
    static let speakerAvatarImageSheetSafeAreaTemplate = "Artwork in tile {tile} crosses the circular safe area."
    static let speakerAvatarImageSheetWriteReason = "The character pack could not be saved."
    static let subtitleStyleSpeakerAvatarTemplateTitle = "Avatar Pack Template"
    static let subtitleStyleSpeakerAvatarTemplateDetail = "Use the 1800 × 1800 guide to draw a pack or attach it as an AI reference. The guide is never shown in avatars."
    static let subtitleStyleSpeakerAvatarTemplateDownloadTitle = "Download Template"
    static let subtitleStyleSpeakerAvatarTemplateExportFailedTemplate = "Template export failed: {reason}"
    static let subtitleStyleSpeakerAvatarCropTitle = "Border Shape"
    static let subtitleStyleSpeakerAvatarBorderShapeNoneTitle = "None"
    static let subtitleStyleSpeakerAvatarBorderTitle = "Border Style"
    static let subtitleStyleSpeakerAvatarBorderStyleTitle = "Avatar Border Style"
    static let subtitleStyleSpeakerAvatarBorderLineTitle = "Line Style"
    static let subtitleStyleSpeakerAvatarBorderColorTitle = "Avatar Border Color"
    static let subtitleStyleSpeakerAvatarBorderWidthTitle = "Border Width"
    static let subtitleStyleSpeakerAvatarBorderNoneTitle = "None"
    static let subtitleStyleSpeakerAvatarBorderSolidTitle = "Solid"
    static let subtitleStyleSpeakerAvatarBorderDashedTitle = "Dashed"
    static let subtitleStyleSpeakerAvatarBorderDottedTitle = "Dotted"
    static let subtitleStyleAvatarBorderWidthTemplate = "{width} px"
    static let subtitleStyleSpeakerAvatarBorderOnTitle = "On"
    static let subtitleStyleSpeakerAvatarBorderOffTitle = "No Background"
    static let subtitleStyleSpeakerAvatarBackgroundColorTitle = "Avatar Background Color"
    static let subtitleStyleSpeakerAvatarBackgroundTransparentTitle = "Transparent"
    static let subtitleStyleSpeakerAvatarCircleTitle = "Circle"
    static let subtitleStyleSpeakerAvatarOriginalTitle = "Square"
    static let subtitleStyleSpeakerAvatarLibraryTitle = "More Avatars"
    static let subtitleStyleSpeakerAvatarLibraryDetail = "Choose a built-in or imported character pack for this speaker."
    static let subtitleStyleSpeakerAvatarEmojiTitle = "Emoji"
    static let subtitleStyleSpeakerAvatarMenTitle = "Men"
    static let subtitleStyleSpeakerAvatarWomenTitle = "Women"
    static let subtitleStyleSpeakerAvatarCharactersTitle = "Characters"
    static let subtitleStyleSpeakerAvatarAnimalsTitle = "Animals"
    static let subtitleStyleSpeakerAvatarImportedTitle = "Imported Packs"
    static let subtitleStyleSpeakerAvatarImportedEmptyDetail = "No imported character packs yet."
    static let subtitleStyleSpeakerAvatarDoneTitle = "Done"
    static let subtitleStyleSpeakerAvatarFavoriteTitle = "Favorite"
    static let subtitleStyleSpeakerAvatarUnfavoriteTitle = "Unfavorite"
    static let speakerAvatarPerformanceTitle = "Avatar Performance"
    static let speakerAvatarApplyScopeTitle = "Apply To"
    static let speakerAvatarThisCueTitle = "This Subtitle"
    static let speakerAvatarSameSpeakerTitle = "All for This Speaker"
    static let speakerAvatarRepresentativeTitle = "Fixed"
    static let speakerAvatarAutomaticTitle = "Talking"
    static let speakerAvatarDefaultModeTitle = "Default Mode"
    static let speakerAvatarPackTitle = "Pack"
    static let speakerAvatarTalkingPackTitle = "Talking"
    static let speakerAvatarExpressionPackTitle = "Expression & Situation"
    static let speakerAvatarEditAccessibilityLabel = "Edit speaker avatar"
    static let speakerAvatarSpecialExpressionButtonTitle = "Choose avatar expression"
    static let speakerAvatarTalkingTileNameTemplate = "Talking pose {number}"
    static let speakerAvatarExpressionTileNameTemplate = "Expression or situation {number}"
    static let speakerAvatarExpressionSmileTitle = "Smile"
    static let speakerAvatarExpressionJoyTitle = "Joy"
    static let speakerAvatarExpressionLaughTitle = "Laugh"
    static let speakerAvatarExpressionLoveTitle = "Love"
    static let speakerAvatarExpressionCheerTitle = "Cheer"
    static let speakerAvatarExpressionAgreeTitle = "Agree"
    static let speakerAvatarExpressionThinkTitle = "Think"
    static let speakerAvatarExpressionSurpriseTitle = "Surprise"
    static let speakerAvatarExpressionSadTitle = "Sad"
    static let speakerAvatarExpressionAngryTitle = "Angry"
    static let speakerAvatarExpressionCuriousTitle = "Curious"
    static let speakerAvatarExpressionConfusedTitle = "Confused"
    static let speakerAvatarExpressionEmbarrassedTitle = "Embarrassed"
    static let speakerAvatarExpressionWorriedTitle = "Worried"
    static let speakerAvatarExpressionCryingTitle = "Crying"
    static let speakerAvatarExpressionSorryTitle = "Sorry"
    static let speakerAvatarExpressionSleepyTitle = "Sleepy"
    static let speakerAvatarExpressionBoredTitle = "Bored"
    static let speakerAvatarExpressionFrustratedTitle = "Frustrated"
    static let speakerAvatarExpressionCelebrateTitle = "Celebrate"
    static let speakerAvatarExpressionHeartTitle = "Heart"
    static let speakerAvatarExpressionSatisfiedTitle = "Satisfied"
    static let speakerAvatarExpressionHungryTitle = "Hungry"
    static let speakerAvatarExpressionHotTitle = "Hot"
    static let speakerAvatarExpressionColdTitle = "Cold"
    static func speakerAvatarExpressionTitleSource(for tile: Int) -> String {
        switch tile {
        case 1: speakerAvatarExpressionSmileTitle
        case 2: speakerAvatarExpressionJoyTitle
        case 3: speakerAvatarExpressionLaughTitle
        case 4: speakerAvatarExpressionLoveTitle
        case 5: speakerAvatarExpressionCheerTitle
        case 6: speakerAvatarExpressionAgreeTitle
        case 7: speakerAvatarExpressionThinkTitle
        case 8: speakerAvatarExpressionSurpriseTitle
        case 9: speakerAvatarExpressionSadTitle
        case 10: speakerAvatarExpressionAngryTitle
        case 11: speakerAvatarExpressionCuriousTitle
        case 12: speakerAvatarExpressionConfusedTitle
        case 13: speakerAvatarExpressionEmbarrassedTitle
        case 14: speakerAvatarExpressionWorriedTitle
        case 15: speakerAvatarExpressionCryingTitle
        case 16: speakerAvatarExpressionSorryTitle
        case 17: speakerAvatarExpressionSleepyTitle
        case 18: speakerAvatarExpressionBoredTitle
        case 19: speakerAvatarExpressionFrustratedTitle
        case 20: speakerAvatarExpressionCelebrateTitle
        case 21: speakerAvatarExpressionHeartTitle
        case 22: speakerAvatarExpressionSatisfiedTitle
        case 23: speakerAvatarExpressionHungryTitle
        case 24: speakerAvatarExpressionHotTitle
        case 25: speakerAvatarExpressionColdTitle
        default: speakerAvatarExpressionTileNameTemplate
        }
    }
    static let speakerAvatarImportOneOrTwoSheetsReason = "Select one 1800 × 1800 Talking PNG, or select a Talking + Expression pair."
    static let speakerAvatarReferenceTemplateFilename = "FINALiER Avatar 5x5 Reference Template"
    static let speakerAvatarReferenceTemplateGenerationFailedReason = "Could not create the template image."
    static let speakerAvatarPackMissingWarningTemplate = "Missing avatar packs: {count}. Tapty was used instead."
    static let subtitleStyleSpeakerColorMappingTitle = "SRT Color Mapping"
    static let subtitleStyleSpeakerColorMappingDetail = "Import and save speaker-tagged SRT by matching these speaker colors."
    static let subtitleStyleSpeakerColorMappingDuplicateDetail = "Two speakers share one color, so a plain SRT cannot tell them apart. On reopen the lower speaker number wins. Give each speaker its own color, or keep the metadata file next to the SRT."
    static let subtitleStyleSpeakerInfoSectionTitle = "Speaker Info"
    static let subtitleStyleSpeakerAvatarSectionTitle = "Character"
    static let subtitleStyleSpeakerPlaybackSectionTitle = "Playback"
    static let subtitleStyleSpeakerAppearanceSectionTitle = "Appearance"
    static let subtitleStyleSpeakerLearningTitle = "Speaker Voice Learning"
    static let subtitleStyleSpeakerLearningDetail = "Remember each speaker's voice on this device so the same person keeps the same speaker number in later analyses. Nothing is uploaded."
    static let subtitleStyleSpeakerLearningOnTitle = "On"
    static let subtitleStyleSpeakerLearningOffTitle = "Off"
    static let subtitleStyleSpeakerLearningForgetTitle = "Forget Voices"
    static let subtitleStyleSpeakerLearningRequiresRecognitionDetail = "Speaker Recognition is off, so no voice is remembered. Turn it on in Settings."
    static let subtitleStyleFontTitle = "Font"
    static let subtitleStyleFontAddTitle = "Add"
    static let subtitleStyleFontSizeTitle = "Text Size"
    static let subtitleStyleAlignmentTitle = "Alignment"
    static let subtitleStyleIconAlignmentTitle = "Icon Alignment"
    static let subtitleStyleIconAlignmentOffTitle = "Off"
    static let subtitleStyleIconAlignmentLongestLineTitle = "On"
    static let subtitleStyleSRTColorTagsTitle = "SRT Color Tags"
    static let subtitleStyleSRTColorTagsOffTitle = "Off"
    static let subtitleStyleSRTColorTagsOnTitle = "On"
    static let subtitleStylePreviewOptionTitleTemplate = "{title}:"
    static let subtitleStyleLineSpacingTitle = "Line Spacing"
    static let subtitleStyleVerticalPositionTitle = "Text Height"
    static let subtitleStyleBoldTitle = "Bold"
    static let subtitleStyleTextColorTitle = "Text Color"
    static let subtitleStyleBorderWidthTitle = "Border Width"
    static let subtitleStyleBorderColorTitle = "Border Color"
    static let subtitleStyleBorderTabTitle = "Border"
    static let subtitleStyleShadowTitle = "Shadow"
    static let subtitleStyleShadowXTitle = "Shadow X"
    static let subtitleStyleShadowYTitle = "Shadow Y"
    static let subtitleStyleShadowColorTitle = "Shadow Color"
    static let subtitleStyleBackgroundTitle = "Background"
    static let subtitleStyleBackgroundColorTitle = "Background Color"
    static let subtitleStyleBackgroundOpacityTitle = "Background Opacity"
    static let subtitleStyleBackgroundRadiusTitle = "Background Radius"
    static let subtitleStyleBackgroundMarginTitle = "Background Margin"
    static let subtitleStyleBackgroundHeightTitle = "Background Height"
    static let subtitleStyleBackgroundWidthModeTitle = "Width Mode"
    static let subtitleStyleBackgroundWidthModeManualTitle = "Fit"
    static let subtitleStyleBackgroundWidthModeFitTitle = "Manual"
    static let subtitleStyleBackgroundWidthTitle = "Background Width"
    static let subtitleStyleBackgroundFitTitle = "Manual Width"
    static let subtitleStyleBackgroundFitModeTitle = "Background Fit"
    static let subtitleStyleBackgroundFitAutomaticTitle = "Auto"
    static let subtitleStyleBackgroundFitManualTitle = "Manual"
    static let subtitleStyleResetTitle = "Reset"
    static let subtitleStyleMyDefaultsTitle = "My Defaults"
    static let subtitleStyleLoadUserDefaultTitle = "Load My Defaults"
    static let subtitleStyleSaveAsUserDefaultTitle = "Save as My Default"
    static let subtitleStyleSaveTitle = "Save"
    static let subtitleStylePresetsTitle = "Presets"
    static let subtitleStyleCancelTitle = "Cancel"
    static let subtitleStyleAppliedMessage = "Subtitle style applied."
    static let subtitleStyleSavedMessage = "Subtitle style saved."
    static let subtitleStyleFontImportSuccessTemplate = "Font added: {font}"
    static let subtitleStyleFontImportFailedTemplate = "Font import failed: {reason}"
    static let subtitleStyleFontPickerFailedMessage = "The font picker could not complete the selection."
    static let subtitleStyleFontSourceReadFailedMessage = "The selected font file could not be read."
    static let subtitleStyleFontCopyFailedMessage = "The font could not be saved in the app."
    static let subtitleStyleFontDeleteAccessibilityTemplate = "Delete {font}"
    static let subtitleStyleFontDeleteFailedTemplate = "Font deletion failed for {font}: {reason}"
    static let subtitleStyleFontDeleteFailedMessage = "The saved font could not be deleted."
    static let subtitleStyleFontUnsupportedFileMessage = "Choose a .ttf or .otf font file."
    static let subtitleStyleFontInvalidFileMessage = "The selected file is not a valid font."
    static let subtitleStyleFontMissingNameMessage = "The selected font has no usable name."
    static let subtitleStyleFontRegistrationFailedTemplate = "The selected font could not be registered: {reason}"
    static let subtitleStyleFontRegistrationFailedMessage = "The selected font could not be registered."
    static let subtitleStyleFontRegistrationDiagnosticTemplate = "The selected font could not be registered ({domain}, code {code})."
    static let subtitleStyleFontLibraryLoadFailedTemplate = "Saved fonts could not be loaded: {reason}"
    static let subtitleStyleFontLibraryLoadFailedMessage = "Saved fonts could not be loaded."
    static let subtitleStyleFontLibrarySaveFailedMessage = "Saved fonts could not be updated."
    static let subtitleStyleFontUnavailableTemplate = "Saved font {font} is unavailable. Using the default font."
    static let subtitleStyleFontUnavailableMessage = "A saved font is unavailable. Using the default font."
    static let subtitleVideoExportTitle = "Subtitle Video"
    // Owner (07-30, build 668 sweep): the export tab's "Current Video" info
    // block and the "Render Width" picker were deleted — the render width is
    // always the loaded video's width now — so their titles, the HD/FHD/UHD
    // preset labels and the width-mode strings are gone with them.
    // `subtitleVideoExportCurrentVideoUnavailable` stays: it is the renderer's
    // missing-loaded-video validation message.
    static let subtitleVideoExportCurrentVideoUnavailable = "No loaded video"
    static let subtitleVideoExportInvalidWidthMessage = "Enter a valid export width."
    static let subtitleVideoExportButtonTitle = "Export Subtitle Video"
    static let videoWithSubtitlesExportButtonTitle = "Export Video with Subtitles"
    static let subtitleVideoExportPreparingMessage = "Rendering subtitle video."
    static let subtitleVideoExportProgressTitle = "Rendering Subtitle Video"
    static let subtitleVideoExportProgressDetail = "Please wait. The save sheet opens automatically when rendering is complete."
    static let videoWithSubtitlesExportPreparingMessage = "Rendering video with subtitles."
    static let videoHardwareEncoderUnavailableMessage =
        "This export requires hardware video encoding, but this device cannot preserve the selected codec or quality. No output was created."
    static let videoWithSubtitlesExportProgressTitle = "Rendering Video with Subtitles"
    static let smartCutExportPreparingMessage = "Exporting cut video."
    static let smartCutExportCanvasNotAppliedMessage =
        "Speed Cut Export copies the original video, so canvas size, ratio and position changes are not applied. Exporting cut video."
    static let smartCutExportProgressTitle = "Exporting Cut Video"
    static let smartCutExportProgressDetail =
        "Only the frames at each cut are re-encoded; everything else is copied from the original. Subtitles are added as a track you can turn on or off."
    static let smartCutExportInProgressMessage = "Cut video export already in progress."
    static let smartCutExportUnsupportedTimelineMessage =
        "Speed Cut Export supports hard cuts only. Remove transitions and timeline gaps, then try again."
    static let smartCutExportUnsupportedSourceMessage =
        "Speed Cut Export needs H.264 or HEVC clips with the same size and orientation."
    static func smartCutExportSavedToPhotosMessage(_ filename: String) -> String {
        "Cut video saved to Photos: \(filename)"
    }
    static func smartCutExportCompletedMessage(_ filename: String) -> String {
        "Cut video saved: \(filename)"
    }
    static func smartCutExportFailed(_ reason: String) -> String {
        "Cut video export failed: \(reason)"
    }
    static let videoWithSubtitlesExportProgressDetail = "Please wait. The save sheet opens automatically when the video render is complete."
    static let subtitleVideoExportProgressFormatTitle = "Format"
    static let subtitleVideoExportProgressCancelTitle = "Cancel"
    // Shown while the export loop is pacing itself down for heat (thermal state
    // `.critical`, the THM018 degraded rung). Without it the bar simply stops
    // moving and reads as a hang even though frames are still being produced.
    static let subtitleVideoExportThermalSlowdownMessage =
        "The device is warm, so rendering slows down for a while. It keeps running."
    static let subtitleVideoExportInProgressMessage = "Subtitle video export already in progress."
    static let videoWithSubtitlesExportInProgressMessage = "Video with subtitles export already in progress."
    static let subtitleVideoExportCancelledMessage = "Subtitle video export cancelled."
    static let subtitleVideoExportUnavailableMessage = "Subtitle video export unavailable."
    static let subtitleVideoExportNoSubtitleMessage = "Add at least one subtitle before exporting subtitle video."
    static let videoWithSubtitlesExportUnavailableMessage = "Video with subtitles export unavailable."
    static let videoWithSubtitlesExportNoVideoMessage = "Load a video before exporting video with subtitles."
    static let smartCutExportNoVideoMessage = "Load a video before exporting a Smart Cut video."
    static let transparentSubtitleExportNoVideoMessage = "Load a video before exporting the transparent subtitle video."
    static let backgroundBurnedExportAlreadyRunningMessage = "A subtitle video export is already active."
    static let backgroundBurnedExportInvalidSnapshotMessage = "The export settings could not be saved for recovery."
    static let backgroundBurnedExportMissingMediaMessage = "A source video is unavailable. Reopen the project media and try again."
    static let backgroundBurnedExportFormatUnavailableMessage = "This output format is unavailable on this build."
    static let backgroundBurnedExportCheckpointUnavailableMessage = "The saved render checkpoint cannot be resumed. Cancel and start a new export."
    static let backgroundBurnedExportOutputValidationFailedMessage = "The rendered video did not pass its frame-count check. Resume to try again."
    static let backgroundBurnedExportDeliveryUncertainMessage = "The Photos save may have completed before the app stopped. Check Photos before retrying."
    static let backgroundBurnedExportPhotosAccessMissingMessage = "Photos access is unavailable. The finished video is kept in FINALiER."
    static let backgroundBurnedExportOutputFileMissingMessage = "The finished video file is missing. Resume the export to rebuild it."
    static let backgroundBurnedExportTaskTitle = "Subtitle video export"
    static let backgroundBurnedExportNotificationTitle = "Subtitle export"
    static let backgroundBurnedExportNotificationReadyMessage = "Your video is ready."
    static let backgroundBurnedExportNotificationActionMessage = "Open FINALiER to finish saving the video."
    static let backgroundBurnedExportPauseTitle = "Pause"
    static let backgroundBurnedExportResumeTitle = "Resume"
    static let backgroundBurnedExportCancelTitle = "Cancel export"
    static let backgroundBurnedExportStatePreparing = "Preparing"
    static let backgroundBurnedExportStateRenderingVideo = "Rendering video"
    static let backgroundBurnedExportStateProcessingAudio = "Processing audio"
    static let backgroundBurnedExportStateAssembling = "Assembling output"
    static let backgroundBurnedExportStateDelivering = "Saving result"
    static let backgroundBurnedExportStatePaused = "Paused"
    static let backgroundBurnedExportStateRecoveryRequired = "Resume to continue"
    static let backgroundBurnedExportStateNeedsUserAction = "Action needed"
    static let backgroundBurnedExportStateFailed = "Export failed"
    static let backgroundBurnedExportStateCancelled = "Cancelled"
    static let backgroundBurnedExportStateCompleted = "Completed"
    static let backgroundBurnedExportProjectLockedMessage = "This project is locked while its export is running."
    static let backgroundBurnedExportHomeTitle = "Switch projects"
    static let backgroundBurnedExportContinueInBackgroundTitle = "Continue in background"
    static let backgroundBurnedExportShareResultTitle = "Share video"
    static let backgroundBurnedExportSaveToPhotosTitle = "Save to Photos"
    static let backgroundBurnedExportKeepInAppTitle = "Keep in FINALiER"
    static let backgroundBurnedExportStoppingMessage = "Stopping…"
    static let backgroundBurnedExportProgressAccessibilityLabelTemplate = "{value1}, {value2} percent"
    static let av1WebMExportInvalidVideoDimensionsMessage =
        "AV1 WebM export dimensions must be positive even numbers."
    static let av1WebMExportCancelledMessage = "AV1 WebM export was cancelled."
    static func av1WebMExportEncoderUnavailable(_ reason: String) -> String {
        "The approved AV1 encoder is unavailable. \(reason)"
    }
    static func av1WebMExportEncoderFailure(_ reason: String) -> String {
        "The approved AV1 encoder failed. \(reason)"
    }
    static func av1WebMExportMuxerUnavailable(_ reason: String) -> String {
        "The approved WebM muxer is unavailable. \(reason)"
    }
    static func av1WebMExportMuxerFailure(_ reason: String) -> String {
        "The AV1 WebM muxer failed. \(reason)"
    }
    static func av1WebMExportOutputReadbackFailure(_ reason: String) -> String {
        "The AV1 WebM output readback failed. \(reason)"
    }
    static let fcpxmlExportExcludeVideoMenuTitle = "Exclude Video"
    static let fcpxmlExportIPadMenuTitle = "For iPad"
    static let fcpxmlExportMacBookMenuTitle = "For Mac"
    static let fcpxmlExportPreparingMessage = "Preparing Final Cut Pro project."
    static let fcpxmlExportProgressTitle = "Packaging Final Cut Pro Export"
    static let fcpxmlExportProgressDetail = "Please wait. The save sheet opens automatically when the export package is ready."
    static let fcpxmlExportInProgressMessage = "Final Cut Pro export already in progress."
    static let fcpxmlExportUnavailableMessage = "Final Cut Pro export is unavailable in the current product surface."
    static let fcpxmlExportNoVideoMessage = "Open a Files video before exporting FCPXML."
    static let fcpxmlExportPhotosUnsupportedMessage = "FCPXML export needs a Files video so Final Cut Pro can access the media path."
    static let fcpxmlExportNoSubtitleMessage = "Add at least one subtitle before exporting FCPXML."
    static let fcpxmlExportCancelledMessage = "FCPXML export cancelled."
    static func videoWithSubtitlesExportCompletedMessage(_ filename: String) -> String {
        "Video with subtitles saved: \(filename)"
    }
    static func videoWithSubtitlesExportSavedToPhotosMessage(_ filename: String) -> String {
        "Video with subtitles saved to Photos: \(filename)"
    }
    static func videoWithSubtitlesExportFailed(_ reason: String) -> String {
        "Video with subtitles export failed: \(reason)"
    }
    static func backgroundBurnedExportInsufficientStorageMessage(
        required: String,
        available: String
    ) -> String {
        "Video with subtitles export failed: not enough storage space (required: \(required), available: \(available))."
    }
    static func fcpxmlExportReadyMessage(_ filename: String) -> String {
        "Final Cut Pro files ready: \(filename). Keep exported files together."
    }
    static func fcpxmlExportCompletedMessage(_ filename: String) -> String {
        "Final Cut Pro files exported: \(filename)"
    }
    static func fcpxmlExportCompletedTextArtWarningMessage(_ filename: String) -> String {
        "Final Cut Pro files exported: \(filename). Text art can lose its shape in SRT. Burned-in video keeps it."
    }
    static func fcpxmlExportFailed(_ reason: String) -> String {
        "FCPXML export failed: \(reason)"
    }
    static let settingsAppliedMessage = "Settings updated."
    static let settingsDefaultLoadedMessage = "Settings default loaded."
    static let settingsSavedMessage = "Settings saved."
    static let autoCaptionSettingsSavedTemplate = "Auto Caption settings saved: {changes}"
    static let autoCaptionSettingsNoChangesMessage = "No changes."
    static let autoCaptionSettingsChangeTemplate = "{setting}: {before} → {after}"
    static let settingsSaveFailedTemplate = "Settings save failed: {reason}"
    static func settingsSaveFailed(_ reason: String) -> String {
        settingsSaveFailedTemplate.replacingOccurrences(of: "{reason}", with: reason)
    }
    static let subtitleUndoUnavailableMessage = "No subtitle edit to undo."
    static let subtitleUndoAppliedMessage = "Subtitle edit undone."
    static let subtitleRedoUnavailableMessage = "No subtitle edit to redo."
    static let subtitleRedoAppliedMessage = "Subtitle edit redone."
    static let subtitleStyleFontSelectedAccessibilityValue = "Selected"
    static let undoAvailableCountAccessibilityValue = "Undo available: {count}"
    static let editorExitedMessage = "Editor closed."
    static let srtExportRequestedMessage = "Preparing subtitle save."
    static let srtExportCancelledMessage = "Subtitle save cancelled."
    static let temporaryStorageClearedTemplate = "Temporary files cleared: {bytes} across {count} files. Projects, downloaded models, and active files were preserved."
    static let temporaryStoragePartiallyClearedTemplate = "{bytes} across {count} temporary files were cleared. {remaining} remains in use, scheduled for deletion, or could not be removed. Projects, downloaded models, and active files were preserved."
    static let temporaryStorageStoppingModelPreparation = "Stopping background model preparation before clearing temporary storage..."
    static let speechModelDownloadNeedsFreeSpaceTemplate = "{model} needs {required} of free space. Only {available} is available. Free up space and try again."
    static let speechModelDownloadOutOfSpaceTemplate = "{model} download stopped: the device ran out of space. Free up space and tap Download to resume."
    static let speechModelDownloadInterruptedTemplate = "{model} download was interrupted. Tap Download to resume where it stopped."
    static let speechModelDownloadVerificationFailedTemplate = "{model} download failed verification. Tap Download to fetch the model again."
    static let diagnosticsLogPackagePreparedMessage = "Log package ready."
    static let diagnosticsLogPackageCompletedTitle = "Log Queued"
    // Owner batch 2026-08-04 #7: iCloud finishes the transfer in the
    // background a moment after this alert (device proof: the 09:13 KST
    // upload reached the paired Mac while the old "queued" wording made it
    // read as a failure). Say that plainly instead of implying a stall.
    static let diagnosticsLogICloudExportedTemplate = "Upload started: {filename}. It will appear in iCloud Drive/FINALiER/FINALiERLogs shortly."
    static func diagnosticsLogICloudExportedMessage(filename: String) -> String {
        diagnosticsLogICloudExportedTemplate.replacingOccurrences(of: "{filename}", with: filename)
    }
    static let diagnosticsLogPackageFailedTitle = "Log Export Failed"
    static let diagnosticsLogPackageFailedTemplate = "Log export failed: {reason}"
    static func diagnosticsLogPackageFailed(_ reason: String) -> String {
        diagnosticsLogPackageFailedTemplate.replacingOccurrences(of: "{reason}", with: reason)
    }
    static let premiumFeatureUnlockTitle = "Unlock Premium"
    static let subtitleSaveCurrentFileTitle = "Current file"
    static let exportCurrentFileFallback = "New file"
    static let subtitleSpeakerSavePromptTitle = "Save Speaker Colors?"
    static let subtitleSpeakerSavePromptDetail = "This subtitle set includes speaker assignments. Save speaker color tags into the SRT or keep a plain SRT?"
    static let subtitleSpeakerSavePromptRecommendedTitle = "Recommended"
    static let subtitleSpeakerSavePromptPlainTitle = "Save Plain SRT"
    static let subtitleSpeakerSavePromptSpeakerColorsTitle = "Save Speaker Colors"
    static let subtitleSpeakerSavePromptCancelTitle = "Cancel"
    static func srtExportCompletedMessage(_ filename: String) -> String {
        "SRT saved: \(filename)"
    }
    static func srtExportCompletedTextArtWarningMessage(_ filename: String) -> String {
        "SRT saved: \(filename). Text art can lose its shape in SRT. Burned-in video keeps it."
    }
    /// `ARTSRT1208`: the same warning for exports whose notice has no filename.
    static let srtTextArtShapeWarningMessage =
        "Text art can lose its shape in SRT. Burned-in video keeps it."
    static func srtExportFailed(_ reason: String) -> String {
        "SRT save failed: \(reason)"
    }

    static func subtitleVideoExportCompletedMessage(_ filename: String) -> String {
        "Subtitle video exported: \(filename)"
    }
    static func subtitleVideoExportSavedToPhotosMessage(_ filename: String) -> String {
        "Subtitle video saved to Photos: \(filename)"
    }

    static func subtitleVideoExportFailed(_ reason: String) -> String {
        "Subtitle video export failed: \(reason)"
    }
    static let newSubtitleText = "New subtitle"
    static let seekZeroTitle = "Zero"
    static let frameJumpTitle = "Go to Frame"
    static let frameJumpInputPlaceholder = "Frame"
    static let frameJumpOKTitle = "OK"
    static let frameJumpClearTitle = "Clear"
    static let subtitleTimeEditTitle = "Edit Subtitle Time"
    static let subtitleTimeEditStartTitle = "Start"
    static let subtitleTimeEditEndTitle = "End"
    static let subtitleTimeEditDurationTitle = "Duration"
    static let subtitleTimeEditApplyTitle = "Apply"
    static let subtitleTimeEditTimeModeTitle = "Time"
    static let subtitleTimeEditFrameModeTitle = "Frame"
    static let subtitleTimeEditMovePreviousTitle = "Move all previous subtitles"
    static let subtitleTimeEditMoveFollowingTitle = "Move all following subtitles"

    static func frameJumpRangeTitle(_ range: String) -> String {
        "Frame range: \(range)"
    }

    static func videoFrameJumpedMessage(_ frame: Int) -> String {
        "Moved to frame \(frame)."
    }

    static func voiceInputSpeechFailureDetail(_ failure: VoiceSegmentSpeechInputFailure) -> String {
        switch failure {
        case .speechPermissionDenied:
            return "Speech permission denied. Enable it in Settings to use voice input."
        case .microphonePermissionDenied:
            return "Microphone permission denied. Enable it in Settings to record voice input."
        case .onDeviceRecognitionUnavailable:
            return "On-device speech recognition is unavailable on this device."
        case .recognizerUnavailable:
            return "Apple Speech is unavailable right now."
        case .notSupportedInSimulator:
            return "Use a connected device or a mock transcript because live voice input is unavailable in Simulator."
        case .noSpeechDetected:
            return "No speech detected. Try speaking again for this segment."
        case .runtimeError:
            return "Voice input failed before the transcript could be applied."
        }
    }

    static func voiceInputSpeechFailureMessage(_ failure: VoiceSegmentSpeechInputFailure) -> String {
        switch failure {
        case .speechPermissionDenied:
            return "Speech permission denied."
        case .microphonePermissionDenied:
            return "Microphone permission denied."
        case .onDeviceRecognitionUnavailable:
            return "On-device speech unavailable."
        case .recognizerUnavailable:
            return "Apple Speech unavailable."
        case .notSupportedInSimulator:
            return "Use a device for live voice input."
        case .noSpeechDetected:
            return "No speech detected."
        case .runtimeError:
            return "Voice input failed."
        }
    }

    static func voiceInputLiveVADFailureDetail(_ failure: VoiceInputLiveVADFailure) -> String {
        switch failure {
        case .speechPermissionDenied:
            return "Speech permission denied. Enable it in Settings to transcribe live voice capture."
        case .microphonePermissionDenied:
            return "Microphone permission denied. Enable it in Settings to capture live voice input."
        case .onDeviceRecognitionUnavailable:
            return "On-device speech recognition is unavailable for live voice capture on this device."
        case .recognizerUnavailable:
            return "Apple Speech is unavailable right now for live voice capture."
        case .notSupportedInSimulator:
            return "Use a connected device or a mock VAD session because live voice capture is unavailable in Simulator."
        case .noSpeechDetected:
            return "No speech was detected. Try speaking again after you start capture."
        case .transcriptionFailed:
            return "Voice capture finished, but speech transcription did not return usable subtitle text."
        case .runtimeError:
            return "Live voice capture failed before subtitle rows could be created."
        }
    }

    static func voiceInputLiveVADFailureMessage(_ failure: VoiceInputLiveVADFailure) -> String {
        switch failure {
        case .speechPermissionDenied:
            return "Speech permission denied."
        case .microphonePermissionDenied:
            return "Microphone permission denied."
        case .onDeviceRecognitionUnavailable:
            return "On-device speech unavailable."
        case .recognizerUnavailable:
            return "Apple Speech unavailable."
        case .notSupportedInSimulator:
            return "Use a device for live voice capture."
        case .noSpeechDetected:
            return "No speech detected."
        case .transcriptionFailed:
            return "Voice subtitles unavailable."
        case .runtimeError:
            return "Voice capture failed."
        }
    }

    static func fileOpenFailed(_ reason: String) -> String {
        "File import failed: \(reason)"
    }

    static let photoVideoOpeningMessage = "Opening Photos video."

    static func photoVideoOpenFailed(_ reason: String) -> String {
        "Photo video open failed: \(reason)"
    }

    static let unsupportedFilesMessage = "No supported files were provided."

    static func pairedFilesMessage(_ count: Int) -> String {
        "\(count) matching filename pair\(count == 1 ? "" : "s") opened together."
    }

    static func loadedVideoAndSrtMessage(videoCount: Int, srtCount: Int) -> String {
        "Loaded \(videoCount) video\(videoCount == 1 ? "" : "s") and \(srtCount) SRT file\(srtCount == 1 ? "" : "s")."
    }

    static func loadedVideoAndTextMessage(videoCount: Int, textCount: Int) -> String {
        "Loaded \(videoCount) video\(videoCount == 1 ? "" : "s") and \(textCount) text file\(textCount == 1 ? "" : "s")."
    }

    static func loadedSrtAndTextMessage(srtCount: Int, textCount: Int) -> String {
        "Loaded \(srtCount) SRT file\(srtCount == 1 ? "" : "s") and \(textCount) text file\(textCount == 1 ? "" : "s")."
    }

    static func loadedVideoSrtAndTextMessage(videoCount: Int, srtCount: Int, textCount: Int) -> String {
        "Loaded \(videoCount) video\(videoCount == 1 ? "" : "s"), \(srtCount) SRT file\(srtCount == 1 ? "" : "s"), and \(textCount) text file\(textCount == 1 ? "" : "s")."
    }

    static func loadedVideoMessage(_ count: Int) -> String {
        "Loaded \(count) video\(count == 1 ? "" : "s")."
    }

    static func loadedSrtMessage(_ count: Int) -> String {
        "Loaded \(count) SRT file\(count == 1 ? "" : "s")."
    }

    static func loadedTextMessage(_ count: Int) -> String {
        "Loaded \(count) text file\(count == 1 ? "" : "s")."
    }

    static func matchingSubtitleFolderAccessMessage(_ filename: String) -> String {
        "Matching subtitle found: \(filename). Allow folder access to load it."
    }

    static let matchingSubtitleFolderAccessCancelledMessage = "Matching subtitle folder access cancelled."

    static func matchingSubtitleFolderAccessFailed(_ reason: String) -> String {
        "Matching subtitle folder access failed: \(reason)"
    }

    static func matchingSubtitleNotFoundInFolderMessage(_ filename: String) -> String {
        "Matching subtitle not found in the selected folder: \(filename)"
    }

    static func projectLoadedMessage(_ name: String, subtitleCount: Int) -> String {
        "Project loaded: \(name) (\(subtitleCount) subtitles)"
    }

    static func projectImportedWithoutMediaMessage(_ name: String) -> String {
        "Project imported without media: \(name). Import a LumaFusion package to restore video."
    }

    static func projectLoadFailed(_ reason: String) -> String {
        "Project import failed: \(reason)"
    }

    static let projectAssetStateResetMessage =
        "Project assets were out of date — opened from the video timeline; saving refreshes them"

    static let projectSaveRecoveredRolledBackMessage =
        "The last save was interrupted — the previous saved version was restored"

    static let projectSaveRecoveredForwardCommittedMessage =
        "The last save was interrupted and has been completed"

    static func projectFinalTrackSavedMessage(_ filename: String) -> String {
        "Project final.srt saved: \(filename)"
    }

    static func projectFinalTrackSaveFailed(_ reason: String) -> String {
        "Project final.srt save failed: \(reason)"
    }

    static let projectSubtitleBackupFailedMessage =
        "Project backup failed. Export the current subtitles as a new SRT."

    static let projectSubtitleBackupRestoredMessage =
        "Project subtitle backup restored."

    static let projectSubtitleSaveFailedExportMessage =
        "Project save failed. Export the current subtitles as a new SRT."

    // L-5: the same three outcomes, now carrying the reason they were logging
    // for machines only.
    static let projectSubtitleBackupFailedTemplate =
        "Project backup failed: {reason}. Export the current subtitles as a new SRT."
    static func projectSubtitleBackupFailed(_ reason: String) -> String {
        projectSubtitleBackupFailedTemplate.replacingOccurrences(of: "{reason}", with: reason)
    }

    static let projectSubtitleBackupRestoredTemplate =
        "Project save failed: {reason}. Subtitle backup restored."
    static func projectSubtitleBackupRestored(_ reason: String) -> String {
        projectSubtitleBackupRestoredTemplate.replacingOccurrences(of: "{reason}", with: reason)
    }

    static let projectSubtitleSaveFailedExportTemplate =
        "Project save failed: {reason}. Export the current subtitles as a new SRT."
    static func projectSubtitleSaveFailedExport(_ reason: String) -> String {
        projectSubtitleSaveFailedExportTemplate.replacingOccurrences(of: "{reason}", with: reason)
    }

    // MARK: - Long-running progress reported into the bottom status log

    static let subtitleVideoExportProgressTemplate = "Rendering subtitle video... {percent}%"
    static let speakerRecognitionProgressTemplate = "Speaker recognition... {percent}%"
    static let cutAnalysisContinuingOnBatteryMessage = "Continuing Cut Analysis on battery power."
    static let cutAnalysisStartingStatusMessage = "Starting Cut Analysis..."
    static let cutAnalysisProgressTemplate = "Analyzing cuts... {percent}%"
    static let cutAnalysisProgressWithCountTemplate = "Analyzing cuts... {percent}% ({count} cuts found)"
    static let vadStartingStatusMessage = "Starting voice region analysis..."
    static let vadProgressTemplate = "Analyzing voice regions... {percent}%"
    static let vadCompletedStatusTemplate = "Voice region analysis complete ({count} regions)."
    static let vadCompletedEmptyStatusMessage = "Voice region analysis complete (no speech detected)."
    static let vadFailedStatusMessage = "Voice region analysis failed."
    static let autoCaptionStatusProgressTemplate = "Auto Caption... {percent}%"
    static let autoCaptionPreparingAudioProgressTemplate = "Auto Caption: preparing audio... {percent}%"
    static let autoCaptionUploadingProgressTemplate = "Auto Caption: uploading audio... {percent}%"
    static let autoCaptionWaitingServerProgressTemplate = "Auto Caption: waiting for server transcription... {percent}%"
    static let autoCaptionModelLoadingStatusMessage = "Auto Caption: loading recognition model..."
    static let autoCaptionStartingStatusMessage = "Starting Auto Caption..."
    static let translationStartingStatusMessage = "Starting Auto Translation..."
    static let translationProgressTemplate = "Translating captions... {percent}%"
    static let translationCompletedStatusTemplate = "Auto Translation complete ({count} languages)."
    static let translationFailedStatusMessage = "Auto Translation failed."
    static let autoTranslationUnlimitedTargetsDetail =
        "Select one or more languages to translate together."
    static let autoTranslationSRTExportCompletedTemplate =
        "Exported {count} translated SRT files."
    static let autoTranslationTracksAutosavedMessage =
        "Saved translated subtitles automatically."

    static let subtitleVideoExportPhotosFallbackTemplate =
        "Saving to Photos failed: {reason}. Save {filename} to Files instead."
    static func subtitleVideoExportPhotosFallback(reason: String, filename: String) -> String {
        subtitleVideoExportPhotosFallbackTemplate
            .replacingOccurrences(of: "{reason}", with: reason)
            .replacingOccurrences(of: "{filename}", with: filename)
    }

    // MARK: - Autosave (L-4: success stays silent, failure speaks)

    static let autosaveFailedMessage = "Autosave failed. Save the project manually."
    static let autosaveBackupFailedTemplate = "Autosave backup failed: {reason}"
    static func autosaveBackupFailed(_ reason: String) -> String {
        autosaveBackupFailedTemplate.replacingOccurrences(of: "{reason}", with: reason)
    }

    // MARK: - L-9: status text that used to be hardcoded English

    static let autoCaptionStartingMessage = "Auto Caption starting"
    static let autoCaptionStartAllButtonTitle = "Start All"
    static let autoCaptionStopAllButtonTitle = "Stop"
    static let autoCaptionRunPlanTemplate = "Will run: {value1}"
    static let autoCaptionRunFailuresTemplate = "Failed: {value1}"
    static let autoCaptionNoFunctionsSelectedTitle = "No functions selected"
    static let autoCaptionOverallProgressTitle = "Overall progress"
    static let autoCaptionElapsedTimeTemplate = "Elapsed time {value1}"
    static let autoCaptionEstimatedTimeRemainingTemplate =
        "Estimated time remaining {value1}"
    static let autoCaptionCalculatingEstimatedTimeTitle = "Calculating estimated time"
    static let autoCaptionRunTimingAccessibilityTemplate =
        "Elapsed time {value1}. Estimated time remaining {value2}."
    static let autoCaptionDetailedProgressTitle = "Detailed progress"
    static let autoCaptionRunWaitingReason = "Waiting"
    static let autoCaptionRunRunningReason = "Running"
    static let autoCaptionRunCompletedReason = "Completed"
    static let autoCaptionRunUnavailableReason = "Unavailable"
    static let autoCaptionRunFailedReason = "Failed"
    static let autoCaptionRunCancelledReason = "Cancelled"
    static let autoTranslationTitle = "Auto Translation"
    static let autoTranslationDetail =
        "Create independent translated subtitle tracks with Apple Translation. The source subtitles stay unchanged."
    static let autoTranslationOutputStyleTitle = "Output Style"
    static let autoTranslationTranslatedOnlyTitle = "Translated only"
    static let autoTranslationWithOriginalTitle = "Translation + original"
    static let autoTranslationSourceLanguageTitle = "Source Language"
    static let autoTranslationTargetLanguagesTitle = "Target Languages"
    static let autoTranslationSearchPlaceholder = "Search languages"
    static let autoTranslationInstalledTitle = "Installed"
    static let autoTranslationDownloadRequiredTitle = "Download required"
    static let autoTranslationUnsupportedTitle = "Unsupported"
    static let autoTranslationAppleProviderTitle = "Apple Translation"
    static let autoTranslationAppleProviderDetail =
        "Runs on this device. Apple may ask to download a language model."
    static let autoTranslationChatGPTUnavailableTitle = "ChatGPT (Not configured)"
    static let autoTranslationChatGPTUnavailableDetail =
        "Remote translation is not active in this version."
    static let autoTranslationNoTargetDetail =
        "Select at least one target language before starting."
    static let autoTranslationTargetLimitTemplate =
        "Select up to {value1} target languages."
    static let autoTranslationStartTitle = "Start Translation"
    static let autoTranslationCancelTitle = "Cancel Translation"
    static let autoTranslationExportTitle = "Export Translation SRT"
    static let autoTranslationPreviewTitle = "Preview Language"
    static let autoTranslationRemoveLanguageTitle = "Remove language"
    static let autoTranslationCaptionProgressTemplate =
        "{value1}/{value2} captions"
    static let autoTranslationNoSourceFailure = "No source subtitles"
    static let autoTranslationInvalidTargetsFailure =
        "Choose valid target languages"
    static let autoTranslationSourceTargetMatchFailure =
        "Source and target languages must differ"
    static let autoTranslationProviderUnavailableFailure =
        "Translation provider unavailable"
    static let autoTranslationIncompleteResponsesFailure =
        "Some captions were not translated"
    static let autoTranslationStaleSourceFailure =
        "Subtitles changed during translation"
    static let autoTranslationProviderFailure = "Translation provider failed"
    static let cutAnalysisPreparingStageTitle = "Preparing"
    static let cutAnalysisDecodingStageTitle = "Preparing frames and features"
    static let cutAnalysisRecoveryStageTitle = "Checking additional boundaries"
    static let cutAnalysisAnalyzingStageTitle = "Analyzing boundaries"
    static let cutAnalysisRefiningStageTitle = "Refining boundaries"
    static let cutAnalysisEstimatingRemainingTitle = "Calculating remaining time"
    static let cutAnalysisFrameProgressTemplate = "{value1}/{value2} frames"
    static let cutAnalysisRemainingSecondsTemplate = "About {value1}–{value2} sec remaining"
    static let cutAnalysisRemainingMinutesTemplate = "About {value1}–{value2} min remaining"
    static let clipAnalysisNoCutsFoundMessage = "Clip Analysis found no cuts."
    static let clipAnalysisCutsFoundTemplate = "Clip Analysis found {count} cuts."
    static func clipAnalysisCutsFoundMessage(_ count: Int) -> String {
        clipAnalysisCutsFoundTemplate.replacingOccurrences(
            of: "{count}",
            with: String(count)
        )
    }
    static let clipAnalysisFailedTemplate = "Clip Analysis failed: {reason}"
    static func clipAnalysisFailedMessage(_ reason: String) -> String {
        clipAnalysisFailedTemplate.replacingOccurrences(of: "{reason}", with: reason)
    }
    /// Owner 2026-07-30: deselecting every recognition model is allowed, so the
    /// panel says so instead of naming a model that is no longer picked.
    static let autoCaptionNoModelSelectedStatus =
        "No recognition model selected. Tap a model to assign STT1."
    static let autoCaptionSTT2SystemEngineUnsupportedNotice =
        "Apple SpeechTranscriber cannot run the STT2 refinement pass yet, so STT2 will be skipped."
    static let autoCaptionSTT2SkippedBehindSystemSTT1Notice =
        "STT2 is skipped while Apple SpeechTranscriber holds STT1."
    // STTUNI1213: the Auto Caption model list in two groups.
    static let autoCaptionSTT2SkippedBehindOptionalSTT1Notice =
        "STT2 is skipped while a Cohere or cloud model holds STT1."
    static let autoCaptionSTT2OptionalEngineUnsupportedNotice =
        "Cohere and cloud models cannot run the STT2 refinement pass yet, so STT2 will be skipped."
    static let sttModelGroupOnDeviceTitle = "On this device"
    static let sttModelGroupCloudTitle = "Cloud"
    static let sttModelCloudConnectInSettings = "Connect in Settings to use"
    static let sttModelCloudConnectedStatus = "Connected"
    static let cloudRecognitionConnectionKeyRejected = "The provider did not accept the key. Check it and save it again."
    static let cloudRecognitionConnectionUnreachable = "The connection could not be checked. Check the network and try again."
    static let autoCaptionStoppedMessage = "Auto Caption stopped."
    static let autoCaptionEmptyGapRecognitionTemplate = "Checking empty subtitle segments · {completed}/{total}"
    static let autoCaptionEmptyGapVerificationTemplate = "Verifying recovered subtitles with STT2 · {completed}/{total}"
    static let autoCaptionFailedMessage = "Auto Caption failed."
    static let autoCaptionWaitingForEditMessage = "Auto Caption waiting for edit to finish"
    static let autoCaptionCompleteTemplate = "Auto Caption complete · {count} draft rows"
    static func autoCaptionComplete(rowCount: Int) -> String {
        autoCaptionCompleteTemplate.replacingOccurrences(of: "{count}", with: String(rowCount))
    }
    static let autoCaptionRetryingTemplate = "Auto Caption retrying with {model}"
    static func autoCaptionRetrying(model: String) -> String {
        autoCaptionRetryingTemplate.replacingOccurrences(of: "{model}", with: model)
    }
    // Owner 2026-11-30 20:02: Speech recognition engine choice (자동/Whisper/Deepgram).
    // Every line states only what is verified: where the engine runs, whether it
    // needs a network, and that the server engine asks before each send. No speed
    // or accuracy number appears until a measured comparison exists.
    static let sttEngineSettingsTitle = "Speech Recognition Engine"
    static let sttEngineSettingsDetail =
        "Choose the engine that turns the video's speech into subtitles. Whisper runs on this device; Deepgram runs on the server and sends extracted audio after a confirmation for each send."
    static let sttEngineOptionAutoTitle = "Auto"
    static let sttEngineOptionAutoDetail =
        "Runs Whisper on this device first and continues with Deepgram only if Whisper fails."
    static let sttEngineOptionWhisperTitle = "Whisper"
    static let sttEngineOptionWhisperDetail =
        "Runs on this device. Works offline and uses no server or credit."
    static let sttEngineOptionDeepgramTitle = "Deepgram"
    static let sttEngineOptionDeepgramDetail =
        "Runs on the server and handles Korean and English in one recording. Needs a network connection and a confirmation for every send."
    static let sttEngineOptionDeepgramUnavailableDetail =
        "Runs on the server. This build has no relay, so it cannot run yet."
    static let sttEngineUnavailableTitle = "Deepgram unavailable"
    static let sttEngineUnavailableMessage =
        "This build has no AI relay, so the on-device Whisper engine will run instead."
    static let sttEngineFallbackTitle = "Switching to {engine}"
    static let sttEngineFallbackMessage =
        "{failed} did not finish. {engine} will continue on this project."
    static let sttEngineMissingVideoMessage =
        "Open a video before starting Auto Caption."
    static let sttEnginePreparingAudioMessage = "Preparing audio"
    static let sttEnginePreparingUploadMessage = "Preparing the audio upload"
    static let sttEngineBuildingSubtitlesMessage = "Building subtitles"
    static let sttEngineCompleteMessage = "Auto Caption complete"
    static let sttEngineDeepgramStartingMessage = "Deepgram Auto Caption starting"
    static let sttEngineDeepgramTranscribingMessage = "Deepgram transcribing"
    static let sttEngineDeepgramFailedMessage = "Deepgram recognition failed."
    static let sttEngineDeepgramBudgetPausedMessage =
        "The relay paused Deepgram for this month. Nothing was charged."
    static let sttEngineDeepgramRateLimitedMessage =
        "The relay is limiting Deepgram requests. Try again shortly."
    static let sttEngineDeepgramNotAuthorizedMessage =
        "The relay could not verify this device."
    static let sttEngineSendDeclinedMessage =
        "Audio was not sent. Deepgram did not run."
    static let sttEngineSendConsentTitle = "Send audio to Deepgram?"
    static let sttEngineSendConsentMessage =
        "Extracted audio ({duration}, {size}) from this project goes through FINALiER's relay to Deepgram. Video is never sent, and the relay stores no audio."
    static let sttEngineSendConsentConfirmTitle = "Send"
    static let sttEngineDurationSecondsTemplate = "{seconds} s"
    static let sttEngineDurationMinutesTemplate = "{minutes} min {seconds} s"
    static let sttEngineMegabyteTemplate = "{size} MB"
    static let autoCaptionProgressTemplate = "Auto Caption {percent}% · {count} draft rows"
    static func autoCaptionProgress(percent: Int, rowCount: Int) -> String {
        autoCaptionProgressTemplate
            .replacingOccurrences(of: "{percent}", with: String(percent))
            .replacingOccurrences(of: "{count}", with: String(rowCount))
    }
    static let bilingualSubtitlePreparingMessage = "Preparing bilingual subtitles..."
    static let h265ConversionPreparingMessage = "Preparing H.265 conversion..."
    static let h265ConversionCancelledMessage = "H.265 conversion cancelled."
    static let h265ConversionFailedTemplate = "H.265 conversion failed: {reason}"
    static func h265ConversionFailed(_ reason: String) -> String {
        h265ConversionFailedTemplate.replacingOccurrences(of: "{reason}", with: reason)
    }
    static let transcodeRequiredTemplate =
        "{codec} video detected. Transcode required before editing."
    static func transcodeRequired(codec: String) -> String {
        transcodeRequiredTemplate.replacingOccurrences(of: "{codec}", with: codec)
    }
    static let unsupportedMediaFormatTitle = "Unsupported Video Format"
    static let unsupportedMediaFormatTemplate =
        "This video format ({codec} in {container}) cannot be played on this device."
    static func unsupportedMediaFormat(codec: String, container: String) -> String {
        unsupportedMediaFormatTemplate
            .replacingOccurrences(of: "{codec}", with: codec)
            .replacingOccurrences(of: "{container}", with: container)
    }

    static let localProjectSavingMessage = "Saving project..."

    static func localProjectSavedMessage(_ filename: String) -> String {
        "Project saved: \(filename)"
    }

    static func localProjectSaveFailed(_ reason: String) -> String {
        "Project save failed: \(reason)"
    }

    static let editorExitSaveFailureTitle = "Project Save Failed"
    static let editorExitSaveFailureMessageTemplate =
        "The project could not be saved. {reason}"
    static let editorExitSaveFailureRetryTitle = "Try Again"
    static let editorExitSaveFailureHomeWithoutSaveTitle = "Home Without Saving"
    static let editorExitSaveFailureCancelTitle = "Cancel"

    static let subtitleImportRepairDetailTemplate = "{count} subtitle timing errors were found and fixed automatically."
    static let subtitleDamageRepairDetailTemplate =
        "{count} subtitles look damaged. Repair them?"
    static let subtitleDamageRepairManualReviewDetailTemplate =
        "{count} more need manual review and will not be changed."
    static let subtitleStyleSpeakerAvatarImportFailedTemplate = "Avatar import failed: {reason}"
    static let subtitleStyleSpeakerAvatarSaveFailedTemplate = "Avatar library save failed: {reason}"
    static let subtitleStylePresetSaveFailedMessage = "Couldn't save presets. Please try again."
    static let subtitleStyleSaveFailedTemplate = "Subtitle style save failed: {reason}"

    static func openRecentProjectAccessibility(_ name: String) -> String {
        "Open recent project: \(name)"
    }

    static func openManagedProjectAccessibility(_ name: String) -> String {
        "Open project: \(name)"
    }

    static func selectManagedProjectAccessibility(_ name: String) -> String {
        "Select project: \(name)"
    }

    static func projectsDeleteSelectedTitle(count: Int) -> String {
        "Delete Selected (\(count))"
    }

    static func projectsDeleteConfirmTitle(count: Int) -> String {
        "Delete \(count) Projects"
    }

    static func projectsDeletedMessage(deleted: Int, failed: Int) -> String {
        "Projects deleted: \(deleted). Failed: \(failed)."
    }

    static func projectDeletedMessage(_ filename: String) -> String {
        "Project deleted: \(filename)"
    }

    static func projectRenamedMessage(_ filename: String) -> String {
        "Project renamed: \(filename)"
    }

    static func projectDuplicatedMessage(_ filename: String) -> String {
        "Project duplicated: \(filename)"
    }

    static func recentProjectTemporarySaveDetail(_ savedAt: String) -> String {
        "\(recentProjectTemporarySaveTitle): \(savedAt)"
    }

    static func videoLoadedMessage(_ filename: String) -> String {
        "Video loaded: \(filename)"
    }

    static func photoVideoLoadedMessage(_ filename: String) -> String {
        "Photos video loaded: \(filename)"
    }

    static let srtDocumentPreviewTitle = "Subtitle Preview"
    static let srtDocumentPreviewReadOnly = "Read-only preview. Your current project is unchanged."
    static let srtDocumentPreviewFailed = "This subtitle file could not be previewed. Check that it is a readable SRT file in UTF-8 or UTF-16."
    static let srtDocumentPreviewTooLarge = "This subtitle file is larger than the 16 MB preview limit."
    static let srtDocumentPreviewClose = "Close Preview"

    static func srtLoadedMessage(_ filename: String, subtitleCount: Int) -> String {
        "SRT loaded: \(filename) (\(subtitleCount) items)"
    }

    static func subtitleCutsAndGapsAlignedMessage(edgeCount: Int, gapCount: Int) -> String {
        "Aligned \(edgeCount) subtitle edges and closed \(gapCount) short gaps."
    }

    static func textSeedLoadedMessage(_ filename: String, subtitleCount: Int) -> String {
        "Text loaded: \(filename) (\(subtitleCount) items)"
    }

    static func autoCaptionImportedMessage(_ count: Int) -> String {
        "Auto-caption imported: \(count) item\(count == 1 ? "" : "s")."
    }

    static func voiceInputVADSegmentsAppliedMessage(_ count: Int) -> String {
        "\(count) voice subtitle\(count == 1 ? "" : "s") added."
    }

    static func srtLoadFailed(_ reason: String) -> String {
        "SRT import failed: \(reason)"
    }

    static func textSeedLoadFailed(_ reason: String) -> String {
        "Text import failed: \(reason)"
    }

    static func subtitleStyleSpeakerPrefixPlaceholder(_ speakerIndex: Int) -> String {
        "e.g. [S\(speakerIndex)] or Name:"
    }

    static func speakerAvatarPackMissingWarning(_ count: Int) -> String {
        applyingReplacements(
            ["{count}": String(max(0, count))],
            to: speakerAvatarPackMissingWarningTemplate
        )
    }

    static func subtitleStyleSpeakerAvatarImportFailed(_ reason: String) -> String {
        applyingReplacements(
            ["{reason}": reason],
            to: subtitleStyleSpeakerAvatarImportFailedTemplate
        )
    }

    static func subtitleStyleSpeakerAvatarSaveFailed(_ reason: String) -> String {
        applyingReplacements(
            ["{reason}": reason],
            to: subtitleStyleSpeakerAvatarSaveFailedTemplate
        )
    }

    static func subtitleStyleFontImportSuccess(_ font: String) -> String {
        applyingReplacements(
            ["{font}": font],
            to: subtitleStyleFontImportSuccessTemplate
        )
    }

    static func subtitleStyleFontImportFailed(_ reason: String) -> String {
        applyingReplacements(
            ["{reason}": reason],
            to: subtitleStyleFontImportFailedTemplate
        )
    }

    static func subtitleStyleSaveFailed(_ reason: String) -> String {
        applyingReplacements(
            ["{reason}": reason],
            to: subtitleStyleSaveFailedTemplate
        )
    }

    static func temporaryStorageClearedMessage(bytes: String, fileCount: Int) -> String {
        applyingReplacements(
            [
                "{bytes}": bytes,
                "{count}": "\(fileCount)"
            ],
            to: temporaryStorageClearedTemplate
        )
    }

    static func temporaryStoragePartiallyClearedMessage(
        bytes: String,
        fileCount: Int,
        remainingBytes: String
    ) -> String {
        applyingReplacements(
            [
                "{bytes}": bytes,
                "{count}": "\(fileCount)",
                "{remaining}": remainingBytes
            ],
            to: temporaryStoragePartiallyClearedTemplate
        )
    }

    static func speechModelDownloadNeedsFreeSpaceMessage(
        model: String,
        requiredSize: String,
        availableSize: String
    ) -> String {
        applyingReplacements(
            [
                "{model}": model,
                "{required}": requiredSize,
                "{available}": availableSize
            ],
            to: speechModelDownloadNeedsFreeSpaceTemplate
        )
    }

    static func speechModelDownloadOutOfSpaceMessage(model: String) -> String {
        applyingReplacements(["{model}": model], to: speechModelDownloadOutOfSpaceTemplate)
    }

    static func speechModelDownloadInterruptedMessage(model: String) -> String {
        applyingReplacements(["{model}": model], to: speechModelDownloadInterruptedTemplate)
    }

    static func speechModelDownloadVerificationFailedMessage(model: String) -> String {
        applyingReplacements(["{model}": model], to: speechModelDownloadVerificationFailedTemplate)
    }

    private static func applyingReplacements(
        _ replacements: [String: String],
        to template: String
    ) -> String {
        var updatedReplacements = replacements
        if let countValue = replacements["{count}"] {
            updatedReplacements["{수}"] = countValue
            updatedReplacements["{개수}"] = countValue
        }
        return updatedReplacements.reduce(template) { partial, entry in
            partial.replacingOccurrences(of: entry.key, with: entry.value)
        }
    }
}
