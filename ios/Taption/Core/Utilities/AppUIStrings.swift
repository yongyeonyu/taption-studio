import Foundation

enum AppUIStrings {
    static let editorTitle = "taption"
    static let previewStatusMessage = "iPad preview sample."
    static let defaultStatusMessage = "Sample iPad UI inside the red frame."
    static let defaultVideoName = "Sample Video.mp4"
    static let openFilesMenuTitle = "File"
    static let openVideoMenuTitle = "Video"
    static let openProjectMenuTitle = "Open Project"
    static let addRowMenuTitle = "Sub"
    static let deleteRowButtonTitle = "Delete"
    static let settingsMenuTitle = "Settings"
    static let personalizationMenuTitle = "Personalization"
    static let speakerMenuTitle = "Speaker"
    static let videoMenuTitle = "Video"
    static let subtitlesMenuTitle = "Subtitles"
    static let voiceMenuTitle = "Voice"
    static let restartMenuTitle = "Restart"
    static let saveMenuTitle = "Save"
    static let fcpxmlExportMenuTitle = "FCPXML"
    static let lumaMenuTitle = "Luma"
    static let lumaAddToProjectMenuTitle = "Add to Project"
    static let lumaNewProjectMenuTitle = "New Project"
    static let styleMenuTitle = "Caption"
    static let settingsPanelTitle = "Settings"
    static let internalSettingsMenuTitle = "Admin Mode"
    static let internalSettingsPanelTitle = "Admin Mode"
    static let internalSettingsProductSurfaceTitle = "Product Surface"
    static let internalSettingsProductSurfaceDetail = "Choose whether this internal build behaves like the release cutline or the wider beta surface."
    static let internalSettingsReleaseModeTitle = "Release Mode"
    static let internalSettingsBetaModeTitle = "Beta Mode"
    static let internalSettingsAccessModeTitle = "Access Mode"
    static let internalSettingsAccessModeDetail = "Force the current internal build to behave like the free plan or the paid plan."
    static let internalSettingsFreeModeTitle = "Free"
    static let internalSettingsPaidModeTitle = "Paid"
    static let internalSettingsResetTitle = "Reset to Defaults"
    static let internalSettingsAppliedMessage = "Internal build settings updated."
    static let settingsInvertTrackpadDirectionTitle = "Invert Trackpad Direction"
    static let settingsInvertTrackpadDirectionDetail = "Invert one-finger trackpad direction for subtitle scrolling."
    static let settingsTrackpadHorizontalSensitivityTitle = "Trackpad Horizontal Sensitivity"
    static let settingsTrackpadHorizontalSensitivityDetail = "Adjust one-finger horizontal timeline movement. 0 is 1.00x; negative values are slower and positive values are faster."
    static let settingsTrackpadToolColumnSideTitle = "Trackpad Widget Side"
    static let settingsTrackpadToolColumnSideDetail = "Place the zoom widget and special button column on the left or right side of the touch widget."
    static let settingsTrackpadToolColumnSideLeftTitle = "Left"
    static let settingsTrackpadToolColumnSideRightTitle = "Right"
    static let settingsPlaybackWidgetPositionTitle = "Main Playback Widget Position"
    static let settingsPlaybackWidgetPositionDetail = "Move the main playback widget in the touchpad control strip to the top or bottom position."
    static let settingsPlaybackWidgetPositionBottomTitle = "Bottom"
    static let settingsPlaybackWidgetPositionTopTitle = "Top"
    static let settingsTimeFrameWidgetTitle = "Time/Frame Widget"
    static let settingsTimeFrameWidgetDetail = "Show or hide the playhead's current frame and time indicator on the timeline."
    static let settingsSubtitlePreviewWidgetTitle = "Subtitle Preview Widget"
    static let settingsSubtitlePreviewWidgetDetail = "Show or hide the real-time subtitle preview widget beside the playhead."
    static let settingsTextSizeTitle = "Editing Screen Text Size"
    static let settingsTextSizeDetail = "Change subtitle editor row text and timeline subtitle segment text together in one-step increments."
    static let settingsRecordingQualityTitle = "Voice Recording Quality"
    static let settingsRecordingQualityDetail = "Choose microphone audio quality for Script, Voice Input, and Live VAD recordings. This does not change video quality."
    static let settingsRecordingFormatTitle = "Voice Recording Format"
    static let settingsRecordingFormatDetail = "Choose the microphone audio file format: M4A by default, or WAV for uncompressed audio."
    static let settingsVoiceInputMicrophoneGainTitle = "Microphone Gain"
    static let settingsVoiceInputMicrophoneGainDetail = "Adjust Voice Input microphone level before speech recognition. Keep it near 0 dB unless speech is too quiet or clipping."
    static let settingsVideoExportFormatTitle = "Video Export Format"
    static let settingsVideoExportFormatDetail = "Choose the saved video file format for Subtitle Video export and Video with Subtitles export."
    static let settingsVideoExportFormatMP4Title = "MP4"
    static let settingsVideoExportFormatMOVTitle = "MOV"
    static let settingsWaveformFloorTitle = "Waveform Floor"
    static let settingsWaveformFloorDetail = "Snap very quiet waveform peaks down to the baseline before drawing them."
    static let settingsWaveformHeightTitle = "Waveform Height"
    static let settingsWaveformHeightDetail = "Adjust vertical waveform amplitude without reloading the current media."
    static let settingsWaveformResolutionTitle = "Waveform Resolution"
    static let settingsWaveformResolutionDetail = "Change displayed waveform column density only. Higher settings show more detail."
    static let settingsWaveformResolutionLowTitle = "Low"
    static let settingsWaveformResolutionStandardTitle = "Standard"
    static let settingsWaveformResolutionHighTitle = "High"
    static let settingsWaveformVADTitle = "VAD"
    static let settingsWaveformVADDetail = "Turn waveform speech detection on or off. Choose a simple preset from 0 to 20, or switch to User Settings and save every advanced detection value."
    static let settingsWaveformVADPresetTitle = "Preset"
    static let settingsWaveformVADPresetDetail = "0 is conservative and 20 is sensitive."
    static let settingsWaveformVADCustomTitle = "User Settings"
    static let settingsWaveformVADAdvancedTitle = "Advanced"
    static let settingsWaveformVADAdvancedPanelTitle = "Advanced VAD Settings"
    static let settingsWaveformVADModeTitle = "VAD Mode"
    static let settingsWaveformVADFrameDurationTitle = "Frame Duration"
    static let settingsWaveformVADMinimumSpeechTitle = "Minimum Speech"
    static let settingsWaveformVADSilenceHoldTitle = "Silence Hold"
    static let settingsWaveformVADLeadingPaddingTitle = "Leading Padding"
    static let settingsWaveformVADTrailingPaddingTitle = "Trailing Padding"
    static let settingsWaveformVADMergeGapTitle = "Merge Gap"
    static let settingsWaveformVADEnergyThresholdTitle = "Energy Threshold"
    static let settingsWaveformVADEnergyMinimumSpeechTitle = "Energy Minimum Speech"
    static let settingsWaveformVADEnergySilenceHoldTitle = "Energy Silence Hold"
    static let settingsWaveformVADEnergyLeadingPaddingTitle = "Energy Leading Padding"
    static let settingsWaveformVADEnergyTrailingPaddingTitle = "Energy Trailing Padding"
    static let settingsWaveformVADMinimumIntersectionTitle = "Minimum Intersection"
    static let settingsWaveformVADNoiseMultiplierTitle = "Noise Multiplier"
    static let settingsWaveformVADPeakFactorTitle = "Peak Factor"
    static let settingsDiamondHandlePositionTitle = "Timeline Diamond Handle Position"
    static let settingsDiamondHandlePositionDetail = "Place attached-boundary timeline diamond handles above, below, or on both sides of subtitle segments."
    static let settingsDiamondHandlePositionAboveTitle = "Above"
    static let settingsDiamondHandlePositionBelowTitle = "Below"
    static let settingsDiamondHandlePositionBothTitle = "Both"
    static let settingsVoiceInputLanguageTitle = "Language"
    static let settingsVoiceInputLanguageDetail = "Choose a major language for speech recognition in Voice Input, Script, and Live VAD. Automatic uses the system default."
    static let settingsVoiceInputLanguageDevicePrefix = "Device Language"
    static let settingsVoiceInputLanguageAutomaticTitle = "Automatic"
    static let settingsSubtitleSaveFormatTitle = "Subtitle Save Format"
    static let settingsSubtitleSaveFormatDetail = "Choose whether SRT save keeps plain subtitle text or writes speaker color tags for speaker-separated subtitles."
    static let settingsSubtitleSaveFormatPlainTitle = "Plain"
    static let settingsSubtitleSaveFormatSpeakerColorsTitle = "Speaker Colors"
    static let settingsSubtitleSaveFormatPremiumLockedTitle = "Premium"
    static let settingsTemporaryStorageTitle = "Temporary Files"
    static let settingsTemporaryStorageDetail = "Show the app-owned temporary logs, export files, and voice capture files stored in the system temporary folder. Clear removes them all."
    static let settingsTemporaryStorageRefreshTitle = "Refresh"
    static let settingsTemporaryStorageFilesTemplate = "{count} files"
    static let settingsSilenceRemovalThresholdTitle = "Silence Removal"
    static let settingsSilenceRemovalThresholdDetail = "Auto-trim only silence gaps longer than this threshold."
    static let settingsRecordingQualityLowTitle = "Low"
    static let settingsRecordingQualityStandardTitle = "Standard"
    static let settingsRecordingQualityHighTitle = "High"
    static let settingsRecordingFormatM4ATitle = "M4A"
    static let settingsRecordingFormatWAVTitle = "WAV"
    static let settingsAdPrivacyOptionsTitle = "Ad Privacy"
    static let settingsAdPrivacyOptionsDetail = "Open the Google ad privacy options form when the consent flow requires it."
    static let settingsAdPrivacyOptionsActionTitle = "Open Privacy Options"
    static let settingsFooterNote = "Text Size starts at 0 and can be adjusted from -5 to +5."
    static let settingsDefaultTitle = "Default"
    static let settingsSaveTitle = "Save"
    static let clearCacheMenuTitle = "Clear Cache"
    static let autoMenuTitle = "Auto"
    static let helpMenuTitle = "Help"
    static let helpScreenTitle = "Help Guide"
    static let helpScreenSubtitle = "Feature guide for the mobile subtitle editor."
    static let helpTopicsTitle = "Topics"
    static let helpVersionTitle = "Version"
    static let helpCloseTitle = "Done"
    static let helpOpenedMessage = "Help opened."
    static let exitMenuTitle = "Exit"
    static let recentProjectsTitle = "Recent Projects"
    static let recentProjectUnavailableMessage = "Recent project unavailable. Use Open File."
    static let subtitleEditorPanelTitle = "Subtitle Editor"
    static let videoPanelTitle = "Video Player"
    static let timelinePanelTitle = "Waveform"
    static let subtitleSegmentsPanelTitle = "Subtitle Segments"
    static let timelineTrackpadTitle = "Timeline Trackpad"
    static let timelineTrackpadHint = "One finger pans, double tap edits the selected subtitle, press and hold to arm playhead movement, or pinch zoom"
    static let timelineTrackpadPlayheadLockedHint = "Playhead move armed. Drag to move the playhead. Pinch zoom paused"
    static let timelineTrackpadSpecialAreaTitle = "Trackpad Special Area"
    static let timelineTrackpadSpecialPlaybackTitle = "Play or pause from the touch widget"
    static let timelineTrackpadSpecialPlaybackHint = "Tap the special touch area to toggle playback without starting a trackpad gesture"
    static let timelineTrackpadSpecialRepeatTitle = "Repeat selected subtitle segment"
    static let timelineTrackpadSpecialRepeatHint = "Loop only the selected subtitle segment while playback is active"
    static let timelineTrackpadSpecialReservedTitle = "Reserved special touch slot"
    static let timelineTrackpadSpecialScriptPreviousTitle = "Previous segment"
    static let timelineTrackpadSpecialScriptNextTitle = "Next segment"
    static let timelineTrackpadSpecialScriptRestartTitle = "Restart recording"
    static let timelineTrackpadSpecialScriptRecordTitle = "Record selected segment"
    static let timelineTrackpadSpecialScriptStopTitle = "Stop recording"
    static let editorLayoutHorizontalResizeHandleTitle = "Resize subtitle and video"
    static let editorLayoutHorizontalResizeHandleHint = "Drag the subtitle editor scrollbar sideways to resize the subtitle editor and video player"
    static let editorLayoutVerticalResizeHandleTitle = "Resize subtitle and timeline"
    static let editorLayoutVerticalResizeHandleHint = "Drag the horizontal gray handle under the video player to resize the subtitle editor and timeline"
    static let silenceSegmentPlaceholder = "Silence"
    static let silenceSegmentDeleteTitle = "Del"
    static let splitMenuTitle = "Add"
    static let addSilenceSubtitleTitle = "Sub"
    static let selectSubtitleRowTitle = "Select subtitle row"
    static let loadingVideoInfoMessage = "Loading video metadata..."
    static let videoInfoTitle = "Video Information"
    static let videoCenterPlaybackToggleTitle = "Play or pause video"
    static let videoInfoFileSectionTitle = "Video File"
    static let videoInfoTimeSectionTitle = "Playback Time"
    static let videoInfoVideoSectionTitle = "Video Track"
    static let videoInfoAudioSectionTitle = "Audio Track"
    static let videoInfoFileTitle = "File Name"
    static let videoInfoFileSizeTitle = "File Size"
    static let videoInfoCreatedTitle = "File Created Date"
    static let videoInfoImportedTitle = "Imported Date"
    static let videoInfoModifiedTitle = "Last Modified Date"
    static let videoInfoRecordedTitle = "Recording Date"
    static let videoInfoCameraTitle = "Camera Model"
    static let videoInfoLocationTitle = "GPS Location"
    static let videoInfoResolutionTitle = "Pixel Resolution"
    static let videoInfoFPSTitle = "Frame Rate (FPS)"
    static let videoInfoDurationTitle = "Total Duration"
    static let videoInfoFramesTitle = "Total Frame Count"
    static let videoInfoCurrentTitle = "Current Playhead Position"
    static let videoInfoContainerTitle = "Container Format"
    static let videoInfoCodecTitle = "Video Codec"
    static let videoInfoBitrateTitle = "Media Bit Rate"
    static let videoInfoVideoBitrateTitle = "Video Bit Rate"
    static let videoInfoAudioTitle = "Audio Summary"
    static let videoInfoAudioFormatTitle = "Audio Format"
    static let videoInfoAudioSampleRateTitle = "Audio Sample Rate"
    static let videoInfoAudioBitDepthTitle = "Audio Bit Depth"
    static let videoInfoAudioChannelsTitle = "Audio Channel Count"
    static let videoInfoAudioBitrateTitle = "Audio Bit Rate"
    static let videoInfoPixelFormatTitle = "Video Pixel Format"
    static let videoInfoChromaTitle = "Chroma Subsampling"
    static let videoInfoColorPrimariesTitle = "Color Primaries"
    static let videoInfoTransferTitle = "Transfer Function"
    static let videoInfoYCbCrMatrixTitle = "YCbCr Matrix"
    static let videoInfoHDRTitle = "HDR Format"
    static let videoInfoUnavailableValue = "Information not available"
    static let videoInfoUnknownValue = "Information unknown"
    static let videoInfoNoAudioTrackValue = "No audio track in this video"
    static let smallTrackLabel = "Small"
    static let videoPlayerPlaceholderText = "Video Player"
    static let videoReadyMessage = "Video loaded."
    static let emptyVideoMessage = "No video loaded."
    static let emptySubtitlesMessage = "No subtitles loaded."
    static let emptyWaveformMessage = "No waveform loaded."
    static let loadingWaveformMessage = "Loading waveform..."
    static let waveformFallbackMessage = "No audio waveform. Edit with ruler and subtitle segments."
    static let keyboardEditPlaceholder = "Describe the edit..."
    static let keyboardEditBarTitle = "Keyboard edit bar"
    static let keyboardEditSettingsTitle = "Edit settings"
    static let keyboardEditApplyTitle = "Apply edit"
    static let keyboardNavigationPanelTitle = "Floating keyboard navigation"
    static let keyboardNavigationMoveHandleTitle = "Move keyboard navigation"
    static let keyboardNavigationUpTitle = "Previous subtitle row"
    static let keyboardNavigationDownTitle = "Next subtitle row"
    static let keyboardNavigationLeftTitle = "Move cursor left"
    static let keyboardNavigationRightTitle = "Move cursor right"
    static let keyboardNavigationPreviousSegmentTitle = "Previous subtitle segment"
    static let keyboardNavigationNextSegmentTitle = "Next subtitle segment"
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
    static let subtitleAutosaveRecoveryTitle = "Restore Autosave Backup"
    static let subtitleAutosaveRecoveryRestoreTitle = "Restore"
    static let subtitleAutosaveRecoveryLaterTitle = "Later"
    static let subtitleAutosaveRecoverySourceTitle = "Source"
    static let subtitleAutosaveRecoverySavedTitle = "Saved"
    static let subtitleAutosaveRecoverySubtitleCountTitle = "Subtitles"
    static let subtitleAutosaveRecoveryChangedCountTitle = "Changed"
    static let subtitleAutosaveRecoveryAppliedMessage = "Autosave backup restored. Save to keep it."
    static let autoCaptionImportFailedMessage = "Auto-caption produced no subtitles."
    static let lumaProjectPreparingMessage = "Preparing Luma project."
    static let lumaProjectReadyMessage = "Luma project ready."
    static let lumaProjectInjectedMessage = "Luma subtitles injected."
    static let lumaProjectUnavailableMessage = "Luma is hidden in the current product surface."
    static let lumaProjectPremiumRequiredMessage = "Luma is available in the paid beta surface."
    static let lumaProjectUnsupportedMessage = "Choose a LumaFusion backup file."
    static let lumaProjectInvalidMessage = "That LumaFusion project could not be read."
    static let lumaProjectNoSubtitleMessage = "Add subtitles before sending to Luma."
    static let lumaProjectNoVideoMessage = "Load a video before creating a Luma project."
    static let lumaProjectPhotosUnsupportedMessage = "Luma project export needs a Files video, not a Photos-only video."
    static let lumaProjectNoOverlayTrackMessage = "No usable Luma overlay row was found."
    static let lumaProjectChooseOverlayPromptTitle = "Choose Luma Overlay Row"
    static let lumaProjectChooseOverlayPromptMessage = "Pick the overlay row for subtitle injection. taption will save a copy and keep the original untouched."
    static let lumaProjectCreateRowPromptTitle = "Create Luma Overlay Row"
    static let lumaProjectCreateRowPromptMessage = "No empty overlay row was found. Create a new overlay row in the duplicated project?"
    static let lumaProjectConfirmRowPromptTitle = "Confirm Luma Overlay Row"
    static let lumaProjectConfirmRowPromptMessage = "taption found one empty overlay row. Confirm the duplicated project should use it for subtitle injection."
    static let lumaProjectExportCompletedMessage = "Luma export completed."
    static let lumaProjectExportCancelledMessage = "Luma export cancelled."
    static let lumaExportConfirmTitle = "LumaFusion Export"
    static let lumaExportConfirmMessage = "Would you like to export this project as a LumaFusion package (.lfpackage)?"
    static let lumaExportConfirmButton = "Export"

    static func lumaProjectFailed(_ reason: String) -> String {
        "Luma project failed: \(reason)"
    }

    static func lumaProjectRowOptionTitle(_ offset: Int) -> String {
        "Overlay Row \(offset)"
    }

    static func lumaProjectRowOptionDetail(_ count: Int) -> String {
        "\(count) subtitle cues will be added on one row."
    }

    static let lumaProjectCreateRowOptionTitle = "Create New Overlay Row"
    static let lumaProjectCreateRowOptionDetail = "Create a fresh overlay row and place every subtitle on that row."
    static let silencePlayheadAddTitle = "Silence playhead add"
    static let silencePlayheadPreviousTitle = "Use previous silence"
    static let silencePlayheadNextTitle = "Use next silence"
    static let subtitleSplitMessage = "Subtitle split."
    static let subtitleSplitUnavailableMessage = "Subtitle split unavailable."
    static let splitSubtitleTitle = "Split Subtitle"
    static let splitSubtitleOriginalTitle = "Original"
    static let splitSubtitleFirstTitle = "First"
    static let splitSubtitleSecondTitle = "Second"
    static let splitSubtitlePointTitle = "Text slice point"
    static let splitSubtitleCancelTitle = "Cancel"
    static let splitSubtitleConfirmTitle = "Split"
    static let mergeProposalTitle = "Segment Overlap"
    static let mergeProposalMessage = "Choose how to handle the covered subtitle."
    static let mergeProposalMergeTitle = "Merge"
    static let mergeProposalDeleteTitle = "Delete Covered"
    static let mergeProposalCancelTitle = "Cancel"
    static let segmentLongPressMergeOverwriteTitle = "over write"
    static let segmentLongPressMergeMergeTitle = "merger"
    static let segmentLongPressMergeCancelTitle = "cancle"
    static let segmentSelectionActionMergeTitle = "Merge"
    static let segmentSelectionActionOverwriteTitle = "Overwrite"
    static let segmentSelectionActionMoveTitle = "Move"
    static let segmentSelectionActionDeleteTitle = "Delete"
    static let segmentBoundaryAdjustedMessage = "Segment boundary adjusted."
    static let subtitleSegmentMovedMessage = "Subtitle segment moved."
    static let subtitleSegmentsMergedMessage = "Subtitle segments merged."
    static let subtitleSegmentOverwriteAppliedMessage = "Covered subtitle deleted."
    static let subtitleSelectionDeletedMessage = "Selected subtitles deleted."
    static let subtitleSpeakerAssignedMessage = "Subtitle speaker assigned."
    static let timelineTrackpadSegmentLoopStartedMessage = "Selected subtitle loop started."
    static let timelineTrackpadSegmentLoopStoppedMessage = "Selected subtitle loop stopped."
    static let timelineTrackpadSegmentLoopUnavailableMessage = "Select a subtitle segment first to start loop playback."
    static let voiceInputPendingText = "Voice input pending"
    static let voiceSegmentPanelTitle = "Voice"
    static let voiceSegmentRouteTitle = "Voice Segment"
    static let voiceScriptRouteTitle = "Script Authoring"
    static let voiceMenuLoadVideoDetail = "Load a video first, then choose Voice Segment, Voice Input, or Live VAD."
    static let voiceMenuSelectedPlaceholderDetail = "Voice input pending is selected. Tap Voice again to open speech input for that subtitle."
    static let voiceMenuGapReadyDetail = "The playhead is in a gap. Mark Start, create a placeholder, or start Live VAD."
    static let voiceMenuMovePlayheadIntoGapDetail = "Move the playhead into a gap to create a placeholder, or start Live VAD after loading video."
    static let voiceSegmentReadyDetail = "Mark a temporary start boundary in this gap, move the playhead, then create a voice segment."
    static let voiceSegmentPendingDetail = "Move the playhead to the temporary end boundary, then create the segment."
    static let voiceSegmentOverlapDetail = "Move the boundaries into a gap before creating the segment."
    static let voiceSegmentMinimumSpanDetail = "Move the playhead at least 0.1 seconds before creating the segment."
    static let voiceSegmentRouteNeedsVideoDetail = "Load a video first to create a temporary voice segment."
    static let voiceSegmentMoveIntoGapDetail = "Move the playhead into a gap, then mark the temporary start boundary."
    static let voiceSegmentCreatePlaceholderDetail = "Create the placeholder, then select Voice input pending and tap Voice again for speech input."
    static let voiceSegmentMarkStartTitle = "Mark Start"
    static let voiceSegmentCreateTitle = "Create Segment"
    static let voiceSegmentCancelTitle = "Cancel"
    static let voiceSegmentStartTitle = "Start"
    static let voiceSegmentCurrentTitle = "Current"
    static let voiceSegmentDurationTitle = "Duration"
    static let voiceSegmentStartMarkedMessage = "Voice segment start marked."
    static let voiceSegmentCreatedMessage = "Voice segment created."
    static let voiceSegmentUnavailableMessage = "Voice segment unavailable."
    static let voiceInputRouteNeedsVideoDetail = "Load a video first, then create a Voice input pending placeholder in a gap."
    static let voiceInputRouteCreatePlaceholderDetail = "Create Voice input pending first, then select it and tap Voice again."
    static let voiceInputRouteSelectedPlaceholderDetail = "Voice input pending is ready. Tap Voice again to open speech input."
    static let voiceScriptRouteNeedsVideoDetail = "Load a video first, then enter Script mode."
    static let voiceScriptRouteReadyDetail = "Enter Script mode to step through segments and record each line."
    static let voiceScriptAuthoringTitle = "Script"
    static let voiceInputOpenVideoTitle = "Open Video"
    static let voiceRouteAvailabilityReadyTitle = "Ready"
    static let voiceRouteAvailabilityNextTitle = "Next"
    static let voiceRouteAvailabilityBlockedTitle = "Blocked"
    static let voiceInputLiveVADQuickStartTitle = "Live VAD"
    static let voiceInputLiveVADPanelTitle = "Voice Capture"
    static let voiceInputLiveVADReadyDetail = "Start live voice capture, speak naturally, then stop to build voice subtitles."
    static let voiceInputLiveVADNeedsVideoDetail = "Load a video first, then start live microphone capture."
    static let voiceInputLiveVADRequestingPermissionsDetail = "Requesting Speech and Microphone permission."
    static let voiceInputLiveVADListeningDetail = "Listening for speech and detecting subtitle ranges automatically."
    static let voiceInputLiveVADTranscribingDetail = "Transcribing the captured speech and building subtitle rows."
    static let voiceInputLiveVADDurationTitle = "Duration"
    static let voiceInputLiveVADDetectedTitle = "Detected"
    static let voiceInputLiveVADDetectorTitle = "Detector"
    static let voiceInputLiveVADSourceTitle = "Source"
    static let voiceInputLiveVADStartTitle = "Start"
    static let voiceInputLiveVADStopTitle = "Stop"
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
    static let voiceInputSpeechSourceTitle = "Source"
    static let voiceInputSpeechTranscriptPlaceholder = "Speak after tapping Start Listening."
    static let voiceInputSpeechStartListeningTitle = "Start Listening"
    static let voiceInputSpeechStopTitle = "Stop"
    static let voiceInputSpeechOKTitle = "OK"
    static let voiceInputSpeechAppliedMessage = "Voice input applied."
    static let voiceInputSpeechCancelledMessage = "Voice input cancelled."
    static let voiceInputSpeechUnavailableMessage = "Voice input unavailable."
    static let voiceScriptAuthoringReadyMessage = "Script mode ready."
    static let voiceScriptAuthoringStoppedMessage = "Script mode closed."
    static let voiceScriptAuthoringUnavailableMessage = "Script mode unavailable."
    static let voiceInputVADSegmentsUnavailableMessage = "Voice subtitles unavailable."
    static let subtitleStyleTitle = "Subtitle Style"
    static let subtitleStyleTextTabTitle = "Text"
    static let subtitleStyleEffectTabTitle = "Effect"
    static let subtitleStyleBackgroundTabTitle = "Background"
    static let subtitleStyleExportTabTitle = "Export"
    static let subtitleStyleSpeakerTabTitle = "Speaker"
    static let subtitleStyleSpeakerCustomizationTitle = "Premium Speaker Customization"
    static let subtitleStyleSpeakerCustomizationDetail = "Attach custom prefixes or avatar icons to S1, S2, and S3 speakers."
    static let subtitleStyleSpeakerPrefixTitle = "Prefix"
    static let subtitleStyleSpeakerAvatarTitle = "Avatar"
    static let subtitleStyleSpeakerAvatarNoneTitle = "None"
    static let subtitleStyleSpeakerAvatarFavoritesTitle = "Favorites"
    static let subtitleStyleSpeakerAvatarMoreTitle = "More Avatars"
    static let subtitleStyleSpeakerAvatarImportTitle = "Import Image"
    static let subtitleStyleSpeakerAvatarCropTitle = "Shape"
    static let subtitleStyleSpeakerAvatarBorderTitle = "Background"
    static let subtitleStyleSpeakerAvatarBorderOnTitle = "On"
    static let subtitleStyleSpeakerAvatarBorderOffTitle = "No Background"
    static let subtitleStyleSpeakerAvatarCircleTitle = "Circle"
    static let subtitleStyleSpeakerAvatarOriginalTitle = "Original"
    static let subtitleStyleSpeakerAvatarLibraryTitle = "More Avatars"
    static let subtitleStyleSpeakerAvatarLibraryDetail = "Pick built-in favorites or imported images for this speaker."
    static let subtitleStyleSpeakerAvatarBuiltInTitle = "Built-in"
    static let subtitleStyleSpeakerAvatarMenTitle = "Men"
    static let subtitleStyleSpeakerAvatarWomenTitle = "Women"
    static let subtitleStyleSpeakerAvatarCharactersTitle = "Characters"
    static let subtitleStyleSpeakerAvatarAnimalsTitle = "Animals"
    static let subtitleStyleSpeakerAvatarImportedTitle = "Imported"
    static let subtitleStyleSpeakerAvatarImportedEmptyDetail = "No imported images yet."
    static let subtitleStyleSpeakerAvatarDoneTitle = "Done"
    static let subtitleStyleSpeakerAvatarFavoriteTitle = "Favorite"
    static let subtitleStyleSpeakerAvatarUnfavoriteTitle = "Unfavorite"
    static let subtitleStyleSpeakerColorMappingTitle = "SRT Color Mapping"
    static let subtitleStyleSpeakerColorMappingDetail = "Import and save speaker-tagged SRT by matching these speaker colors."
    static let subtitleStyleFontTitle = "Font"
    static let subtitleStyleFontAddTitle = "Add"
    static let subtitleStyleFontSizeTitle = "Text Size"
    static let subtitleStyleAlignmentTitle = "Alignment"
    static let subtitleStyleIconAlignmentTitle = "Icon Alignment"
    static let subtitleStyleIconAlignmentOffTitle = "Off"
    static let subtitleStyleIconAlignmentLongestLineTitle = "Longest Line"
    static let subtitleStyleLineSpacingTitle = "Line Spacing"
    static let subtitleStyleVerticalPositionTitle = "Text Height"
    static let subtitleStyleBoldTitle = "Bold"
    static let subtitleStyleTextColorTitle = "Text Color"
    static let subtitleStyleBorderWidthTitle = "Border Width"
    static let subtitleStyleBorderColorTitle = "Border Color"
    static let subtitleStyleShadowTitle = "Shadow"
    static let subtitleStyleShadowXTitle = "Shadow X"
    static let subtitleStyleShadowYTitle = "Shadow Y"
    static let subtitleStyleShadowColorTitle = "Shadow Color"
    static let subtitleStyleBackgroundTitle = "Background"
    static let subtitleStyleBackgroundColorTitle = "Background Color"
    static let subtitleStyleBackgroundOpacityTitle = "Background Opacity"
    static let subtitleStyleBackgroundRadiusTitle = "Background Radius"
    static let subtitleStyleBackgroundMarginTitle = "Background Margin"
    static let subtitleStyleBackgroundWidthModeTitle = "Width Mode"
    static let subtitleStyleBackgroundWidthModeManualTitle = "Fit"
    static let subtitleStyleBackgroundWidthModeFitTitle = "Manual"
    static let subtitleStyleBackgroundWidthTitle = "Background Width"
    static let subtitleStyleBackgroundWidthAutoTitle = "0"
    static let subtitleStyleBackgroundFitTitle = "Manual Width"
    static let subtitleStyleBackgroundFit50Title = "Fit 50"
    static let subtitleStyleBackgroundFit60Title = "Fit 60"
    static let subtitleStyleResetTitle = "Default"
    static let subtitleStyleSaveTitle = "Save"
    static let subtitleStyleApplyTitle = "Apply"
    static let subtitleStyleCancelTitle = "Cancel"
    static let subtitleStyleAppliedMessage = "Subtitle style applied."
    static let subtitleStyleSavedMessage = "Subtitle style saved."
    static let subtitleStyleFontImportSuccessTemplate = "Font added: {font}"
    static let subtitleStyleFontImportFailedTemplate = "Font import failed: {reason}"
    static let subtitleVideoExportTitle = "Subtitle Video"
    static let subtitleVideoExportModeTitle = "Width Mode"
    static let subtitleVideoExportMatchLoadedVideoTitle = "Match Loaded Video"
    static let subtitleVideoExportCustomWidthTitle = "Custom Width"
    static let subtitleVideoExportCurrentVideoTitle = "Current Video"
    static let subtitleVideoExportCurrentVideoUnavailable = "No loaded video"
    static let subtitleVideoExportRenderWidthTitle = "Render Width"
    static let subtitleVideoExportWidthFieldPlaceholder = "Width"
    static let subtitleVideoExportPresetHDTitle = "[HD] 1280"
    static let subtitleVideoExportPresetFHDTitle = "[FHD] 1920"
    static let subtitleVideoExportPresetUHDTitle = "[UHD] 3840"
    static let subtitleVideoExportInvalidWidthMessage = "Enter a valid export width."
    static let subtitleVideoExportAutoWidthDetail = "Match Loaded Video uses the loaded video width when available. Widths above FHD require Premium."
    static let subtitleVideoExportButtonTitle = "Export Subtitle Video"
    static let videoWithSubtitlesExportButtonTitle = "Export Video with Subtitles"
    static let subtitleVideoExportPreparingMessage = "Rendering subtitle video."
    static let subtitleVideoExportProgressTitle = "Rendering Subtitle Video"
    static let subtitleVideoExportProgressDetail = "Please wait. The save sheet opens automatically when rendering is complete."
    static let videoWithSubtitlesExportPreparingMessage = "Rendering video with subtitles."
    static let videoWithSubtitlesExportProgressTitle = "Rendering Video with Subtitles"
    static let videoWithSubtitlesExportProgressDetail = "Please wait. The save sheet opens automatically when the video render is complete."
    static let subtitleVideoExportProgressFormatTitle = "Format"
    static let subtitleVideoExportProgressCancelTitle = "Cancel"
    static let subtitleVideoExportInProgressMessage = "Subtitle video export already in progress."
    static let videoWithSubtitlesExportInProgressMessage = "Video with subtitles export already in progress."
    static let subtitleVideoExportCancelledMessage = "Subtitle video export cancelled."
    static let subtitleVideoExportUnavailableMessage = "Subtitle video export unavailable."
    static let subtitleVideoExportNoSubtitleMessage = "Add at least one subtitle before exporting subtitle video."
    static let videoWithSubtitlesExportUnavailableMessage = "Video with subtitles export unavailable."
    static let videoWithSubtitlesExportNoVideoMessage = "Load a video before exporting video with subtitles."
    static let fcpxmlExportIncludeVideoMenuTitle = "Include Video"
    static let fcpxmlExportExcludeVideoMenuTitle = "Exclude Video"
    static let fcpxmlExportIPadMenuTitle = "For iPad"
    static let fcpxmlExportMacBookMenuTitle = "For Mac"
    static let fcpxmlExportSRTSaveMessage = "Saving Final Cut Pro SRT sidecar automatically."
    static let fcpxmlExportPreparingMessage = "Preparing Final Cut Pro project."
    static let fcpxmlExportProgressTitle = "Packaging Final Cut Pro Export"
    static let fcpxmlExportProgressDetail = "Please wait. The save sheet opens automatically when the export package is ready."
    static let fcpxmlExportInProgressMessage = "Final Cut Pro export already in progress."
    static let fcpxmlExportPremiumRequiredMessage = "Premium is required for FCPXML export."
    static let fcpxmlExportUnavailableMessage = "Final Cut Pro export is unavailable in the current product surface."
    static let fcpxmlExportNoVideoMessage = "Open a Files video before exporting FCPXML."
    static let fcpxmlExportPhotosUnsupportedMessage = "FCPXML export needs a Files video so Final Cut Pro can access the media path."
    static let fcpxmlExportNoSubtitleMessage = "Add at least one subtitle before exporting FCPXML."
    static let fcpxmlExportCancelledMessage = "FCPXML export cancelled."
    static func videoWithSubtitlesExportReadyMessage(_ filename: String) -> String {
        "Video with subtitles ready: \(filename)"
    }
    static func videoWithSubtitlesExportCompletedMessage(_ filename: String) -> String {
        "Video with subtitles saved: \(filename)"
    }
    static func videoWithSubtitlesExportSavedToPhotosMessage(_ filename: String) -> String {
        "Video with subtitles saved to Photos: \(filename)"
    }
    static func videoWithSubtitlesExportFailed(_ reason: String) -> String {
        "Video with subtitles export failed: \(reason)"
    }
    static func fcpxmlExportReadyMessage(_ filename: String) -> String {
        "Final Cut Pro files ready: \(filename). Keep exported files together."
    }
    static func fcpxmlExportCompletedMessage(_ filename: String) -> String {
        "Final Cut Pro files exported: \(filename)"
    }
    static func fcpxmlExportFailed(_ reason: String) -> String {
        "FCPXML export failed: \(reason)"
    }
    static let settingsAppliedMessage = "Settings updated."
    static let settingsDefaultLoadedMessage = "Settings default loaded."
    static let settingsSavedMessage = "Settings saved."
    static let settingsSaveFailedTemplate = "Settings save failed: {reason}"
    static func settingsSaveFailed(_ reason: String) -> String {
        settingsSaveFailedTemplate.replacingOccurrences(of: "{reason}", with: reason)
    }
    static let subtitleUndoUnavailableMessage = "No subtitle edit to undo."
    static let subtitleUndoAppliedMessage = "Subtitle edit undone."
    static let subtitleRedoUnavailableMessage = "No subtitle edit to redo."
    static let subtitleRedoAppliedMessage = "Subtitle edit redone."
    static let editorExitedMessage = "Editor closed."
    static let srtExportRequestedMessage = "Preparing subtitle save."
    static let srtExportAdGateReadyMessage = "Save options ready."
    static let srtExportAdGateCompletedMessage = "Save ad completed."
    static let srtExportAdGateCancelledMessage = "Subtitle save cancelled."
    static let srtExportAdGateUnavailableMessage = "Subtitle save ad unavailable."
    static let temporaryStorageClearedTemplate = "Temporary files cleared: {bytes} across {count} files."
    static let purchaseStateFreeTitle = "Free"
    static let purchaseStateRemoveAdsTitle = "Premium"
    static let premiumFeatureBadgeTitle = "Premium Feature"
    static let premiumFeatureUnlockTitle = "Unlock Premium"
    static let premiumFeatureRestoreTitle = "Restore Purchase"
    static let premiumFeatureDismissTitle = "Not Now"
    static let premiumFeatureFooter = "Premium also skips save and export ad gates in this build."
    static let premiumFeatureSpeakerTitle = "Speaker Settings"
    static let premiumFeatureSpeakerDetail = "Custom speaker prefixes and avatar icons are available in Premium."
    static let premiumFeatureSpeechTitle = "Speech Recognition"
    static let premiumFeatureSpeechDetail = "Voice Input, Script mode recording, and Live VAD are available in Premium."
    static let premiumFeatureSubtitleVideoExportTitle = "Subtitle Video Export"
    static let premiumFeatureSubtitleVideoExportDetail = "UHD subtitle video export is available in Premium."
    static let premiumFeatureVideoWithSubtitlesExportTitle = "Video with Subtitles Export"
    static let premiumFeatureVideoWithSubtitlesExportDetail = "Exporting the loaded video with burned-in subtitles is available in Premium."
    static let premiumFeatureFCPXMLExportTitle = "Final Cut Pro Project Export"
    static let premiumFeatureFCPXMLExportDetail = "Exporting an FCPXML project with the loaded video and subtitle captions is available in Premium."
    static let premiumFeatureLumaToolsTitle = "LumaFusion Tools"
    static let premiumFeatureLumaToolsDetail = "Adding subtitles to an existing LumaFusion project or creating a new LumaFusion project is available in Beta Premium."
    static let premiumFeatureCustomFontImportTitle = "Custom Font Import"
    static let premiumFeatureCustomFontImportDetail = "Importing custom .ttf and .otf subtitle fonts is available in Premium."
    static let premiumFeatureProcessingPurchaseTitle = "Processing purchase..."
    static let premiumFeatureRestoringTitle = "Restoring Premium..."
    static let homeBannerAdTitle = "Ad"
    static let homeBannerAdDetail = "Large adaptive top banner ad unit"
    static let homeBannerAdUnitTitle = "Home Top Banner"
    static let exportAdGateTitle = "Save subtitles"
    static let exportAdGateDetail = "Review the changed subtitle count, then choose Save or Save As."
    static let exportAdGateSaveTitle = "Save"
    static let exportAdGateSaveAsTitle = "Save As"
    static let exportAdGateChangedSubtitleCountTitle = "Changed subtitles"
    static let exportAdGateTextChangeCountTitle = "Text changes"
    static let exportAdGateTimingChangeCountTitle = "Timing changes"
    static let exportAdGateCurrentFileTitle = "Current file"
    static let exportAdGateSaveAsFileTitle = "Save As file"
    static let exportAdGateCurrentFileFallback = "New file"
    static let subtitleVideoExportAdGateTitle = "Export ad"
    static let subtitleVideoExportAdGateDetail = "Watch a 30-second ad before exporting the subtitle video."
    static let subtitleVideoExportAdGateContinueTitle = "Continue Export"
    static let subtitleVideoExportAdGateCancelTitle = "Cancel"
    static let subtitleVideoExportAdGateFormatTitle = "Ad format"
    static let subtitleVideoExportAdGateDurationTitle = "Required watch"
    static let subtitleVideoExportAdGateOutputTitle = "Output"
    static let subtitleVideoExportAdGateReadyMessage = "Export ad ready."
    static let subtitleVideoExportAdGateCompletedMessage = "Export ad completed."
    static let subtitleVideoExportAdGateUnavailableMessage = "Export ad unavailable."
    static let subtitleSpeakerSavePromptTitle = "Save Speaker Colors?"
    static let subtitleSpeakerSavePromptDetail = "This subtitle set includes speaker assignments. Save speaker color tags into the SRT or keep a plain SRT?"
    static let subtitleSpeakerSavePromptRecommendedTitle = "Recommended"
    static let subtitleSpeakerSavePromptPlainTitle = "Save Plain SRT"
    static let subtitleSpeakerSavePromptSpeakerColorsTitle = "Save Speaker Colors"
    static let subtitleSpeakerSavePromptCancelTitle = "Cancel"
    static let removeAdsProductUnavailableMessage = "Premium product unavailable."
    static let removeAdsPurchaseActiveMessage = "Premium active."
    static let removeAdsPurchasePendingMessage = "Premium purchase pending."
    static let removeAdsPurchaseCancelledMessage = "Premium purchase cancelled."
    static let removeAdsPurchaseNotFoundMessage = "No Premium purchase found."
    static let removeAdsPurchaseFailedMessage = "Premium purchase failed."
    static let removeAdsPurchaseRevokedMessage = "Premium purchase revoked."
    static func srtExportCompletedMessage(_ filename: String) -> String {
        "SRT saved: \(filename)"
    }
    static func srtExportFailed(_ reason: String) -> String {
        "SRT save failed: \(reason)"
    }

    static func subtitleVideoExportReadyMessage(_ filename: String) -> String {
        "Subtitle video ready: \(filename)"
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
    static let previousCutTitle = "Previous Cut"
    static let previousFrameTitle = "Previous Frame"
    static let playTitle = "Play"
    static let pauseTitle = "Pause"
    static let nextFrameTitle = "Next Frame"
    static let nextCutTitle = "Next Cut"
    static let seekZeroTitle = "Zero"
    static let frameJumpTitle = "Go to Frame"
    static let frameJumpInputPlaceholder = "Frame"
    static let frameJumpOKTitle = "OK"
    static let frameJumpClearTitle = "Clear"
    static let frameJumpDeleteTitle = "Delete"
    static let subtitleTimeEditTitle = "Edit Subtitle Time"
    static let subtitleTimeEditStartTitle = "Start"
    static let subtitleTimeEditEndTitle = "End"
    static let subtitleTimeEditApplyTitle = "Apply"
    static let subtitleTimeEditCancelTitle = "Cancel"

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

    static func projectLoadFailed(_ reason: String) -> String {
        "Project import failed: \(reason)"
    }

    static func projectFinalTrackSavedMessage(_ filename: String) -> String {
        "Project final.srt saved: \(filename)"
    }

    static func projectFinalTrackSaveFailed(_ reason: String) -> String {
        "Project final.srt save failed: \(reason)"
    }

    static let subtitleImportRepairDetailTemplate = "{count} subtitle timing errors were found and fixed automatically."
    static let subtitleAutosaveRecoveryDetailTemplate = "Unsaved subtitle backup found for {sourceDisplayName}, saved at {savedAt}. Restore it now?"
    static let subtitleStyleSpeakerAvatarImportFailedTemplate = "Avatar import failed: {reason}"
    static let subtitleStyleSpeakerAvatarSaveFailedTemplate = "Avatar library save failed: {reason}"
    static let subtitleStyleSaveFailedTemplate = "Subtitle style save failed: {reason}"

    static func openRecentProjectAccessibility(_ name: String) -> String {
        "Open recent project: \(name)"
    }

    static func videoLoadedMessage(_ filename: String) -> String {
        "Video loaded: \(filename)"
    }

    static func photoVideoLoadedMessage(_ filename: String) -> String {
        "Photos video loaded: \(filename)"
    }

    static func srtLoadedMessage(_ filename: String, subtitleCount: Int) -> String {
        "SRT loaded: \(filename) (\(subtitleCount) items)"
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

    static let menuAndSettingsTranslationSourceStrings: [String] = [
        openFilesMenuTitle,
        openVideoMenuTitle,
        saveMenuTitle,
        fcpxmlExportMenuTitle,
        lumaMenuTitle,
        lumaAddToProjectMenuTitle,
        lumaNewProjectMenuTitle,
        voiceMenuTitle,
        styleMenuTitle,
        settingsMenuTitle,
        helpMenuTitle,
        exitMenuTitle,
        fcpxmlExportIPadMenuTitle,
        fcpxmlExportMacBookMenuTitle,
        lumaExportConfirmTitle,
        lumaExportConfirmMessage,
        lumaExportConfirmButton,
        settingsPanelTitle,
        settingsInvertTrackpadDirectionTitle,
        settingsInvertTrackpadDirectionDetail,
        settingsTrackpadHorizontalSensitivityTitle,
        settingsTrackpadHorizontalSensitivityDetail,
        settingsTrackpadToolColumnSideTitle,
        settingsTrackpadToolColumnSideDetail,
        settingsTrackpadToolColumnSideLeftTitle,
        settingsTrackpadToolColumnSideRightTitle,
        settingsPlaybackWidgetPositionTitle,
        settingsPlaybackWidgetPositionDetail,
        settingsPlaybackWidgetPositionBottomTitle,
        settingsPlaybackWidgetPositionTopTitle,
        settingsTimeFrameWidgetTitle,
        settingsTimeFrameWidgetDetail,
        settingsSubtitlePreviewWidgetTitle,
        settingsSubtitlePreviewWidgetDetail,
        settingsTextSizeTitle,
        settingsTextSizeDetail,
        settingsRecordingQualityTitle,
        settingsRecordingQualityDetail,
        settingsRecordingFormatTitle,
        settingsRecordingFormatDetail,
        settingsVoiceInputMicrophoneGainTitle,
        settingsVoiceInputMicrophoneGainDetail,
        settingsVideoExportFormatTitle,
        settingsVideoExportFormatDetail,
        settingsVideoExportFormatMP4Title,
        settingsVideoExportFormatMOVTitle,
        settingsWaveformFloorTitle,
        settingsWaveformFloorDetail,
        settingsWaveformHeightTitle,
        settingsWaveformHeightDetail,
        settingsWaveformResolutionTitle,
        settingsWaveformResolutionDetail,
        settingsWaveformResolutionLowTitle,
        settingsWaveformResolutionStandardTitle,
        settingsWaveformResolutionHighTitle,
        settingsWaveformVADTitle,
        settingsWaveformVADDetail,
        settingsWaveformVADPresetTitle,
        settingsWaveformVADPresetDetail,
        settingsWaveformVADCustomTitle,
        settingsWaveformVADAdvancedTitle,
        settingsWaveformVADAdvancedPanelTitle,
        settingsWaveformVADModeTitle,
        settingsWaveformVADFrameDurationTitle,
        settingsWaveformVADMinimumSpeechTitle,
        settingsWaveformVADSilenceHoldTitle,
        settingsWaveformVADLeadingPaddingTitle,
        settingsWaveformVADTrailingPaddingTitle,
        settingsWaveformVADMergeGapTitle,
        settingsWaveformVADEnergyThresholdTitle,
        settingsWaveformVADEnergyMinimumSpeechTitle,
        settingsWaveformVADEnergySilenceHoldTitle,
        settingsWaveformVADEnergyLeadingPaddingTitle,
        settingsWaveformVADEnergyTrailingPaddingTitle,
        settingsWaveformVADMinimumIntersectionTitle,
        settingsWaveformVADNoiseMultiplierTitle,
        settingsWaveformVADPeakFactorTitle,
        settingsDiamondHandlePositionTitle,
        settingsDiamondHandlePositionDetail,
        settingsDiamondHandlePositionAboveTitle,
        settingsDiamondHandlePositionBelowTitle,
        settingsDiamondHandlePositionBothTitle,
        settingsVoiceInputLanguageTitle,
        settingsVoiceInputLanguageDetail,
        settingsVoiceInputLanguageDevicePrefix,
        settingsVoiceInputLanguageAutomaticTitle,
        settingsSubtitleSaveFormatTitle,
        settingsSubtitleSaveFormatDetail,
        settingsSubtitleSaveFormatPlainTitle,
        settingsSubtitleSaveFormatSpeakerColorsTitle,
        settingsSubtitleSaveFormatPremiumLockedTitle,
        settingsTemporaryStorageTitle,
        settingsTemporaryStorageDetail,
        settingsTemporaryStorageRefreshTitle,
        settingsTemporaryStorageFilesTemplate,
        settingsSilenceRemovalThresholdTitle,
        settingsSilenceRemovalThresholdDetail,
        settingsRecordingQualityLowTitle,
        settingsRecordingQualityStandardTitle,
        settingsRecordingQualityHighTitle,
        settingsRecordingFormatM4ATitle,
        settingsRecordingFormatWAVTitle,
        settingsAdPrivacyOptionsTitle,
        settingsAdPrivacyOptionsDetail,
        settingsAdPrivacyOptionsActionTitle,
        settingsFooterNote,
        settingsDefaultTitle,
        settingsSaveTitle
    ]

    static let savePopupTranslationSourceStrings: [String] = [
        exportAdGateTitle,
        exportAdGateDetail,
        exportAdGateSaveTitle,
        exportAdGateSaveAsTitle,
        exportAdGateChangedSubtitleCountTitle,
        exportAdGateTextChangeCountTitle,
        exportAdGateTimingChangeCountTitle,
        exportAdGateCurrentFileTitle,
        exportAdGateSaveAsFileTitle,
        exportAdGateCurrentFileFallback,
        subtitleVideoExportAdGateTitle,
        subtitleVideoExportAdGateDetail,
        subtitleVideoExportAdGateContinueTitle,
        subtitleVideoExportAdGateCancelTitle,
        subtitleVideoExportAdGateFormatTitle,
        subtitleVideoExportAdGateDurationTitle,
        subtitleVideoExportAdGateOutputTitle,
        subtitleVideoExportAdGateReadyMessage,
        subtitleVideoExportAdGateCompletedMessage,
        subtitleVideoExportAdGateUnavailableMessage,
        subtitleSpeakerSavePromptTitle,
        subtitleSpeakerSavePromptDetail,
        subtitleSpeakerSavePromptRecommendedTitle,
        subtitleSpeakerSavePromptPlainTitle,
        subtitleSpeakerSavePromptSpeakerColorsTitle,
        subtitleSpeakerSavePromptCancelTitle,
        lumaProjectChooseOverlayPromptTitle,
        lumaProjectChooseOverlayPromptMessage,
        lumaProjectCreateRowPromptTitle,
        lumaProjectCreateRowPromptMessage,
        lumaProjectConfirmRowPromptTitle,
        lumaProjectConfirmRowPromptMessage,
        lumaProjectCreateRowOptionTitle,
        lumaProjectCreateRowOptionDetail
    ]

    static let voicePopupTranslationSourceStrings: [String] = [
        voiceSegmentPanelTitle,
        voiceSegmentRouteTitle,
        voiceScriptRouteTitle,
        voiceMenuLoadVideoDetail,
        voiceMenuSelectedPlaceholderDetail,
        voiceMenuGapReadyDetail,
        voiceMenuMovePlayheadIntoGapDetail,
        voiceSegmentReadyDetail,
        voiceSegmentPendingDetail,
        voiceSegmentOverlapDetail,
        voiceSegmentMinimumSpanDetail,
        voiceSegmentRouteNeedsVideoDetail,
        voiceSegmentMoveIntoGapDetail,
        voiceSegmentCreatePlaceholderDetail,
        voiceInputOpenVideoTitle,
        voiceInputLiveVADQuickStartTitle,
        voiceSegmentMarkStartTitle,
        voiceSegmentCreateTitle,
        voiceScriptAuthoringTitle,
        voiceSegmentCurrentTitle,
        voiceSegmentStartTitle,
        voiceSegmentDurationTitle,
        voiceRouteAvailabilityReadyTitle,
        voiceRouteAvailabilityNextTitle,
        voiceRouteAvailabilityBlockedTitle,
        voiceInputLiveVADPanelTitle,
        voiceInputLiveVADReadyDetail,
        voiceInputLiveVADNeedsVideoDetail,
        voiceInputLiveVADRequestingPermissionsDetail,
        voiceInputLiveVADListeningDetail,
        voiceInputLiveVADTranscribingDetail,
        voiceInputLiveVADDurationTitle,
        voiceInputLiveVADDetectedTitle,
        voiceInputLiveVADDetectorTitle,
        voiceInputLiveVADSourceTitle,
        voiceInputLiveVADStartTitle,
        voiceInputLiveVADStopTitle,
        voiceInputLiveVADUnavailableMessage,
        voiceInputLiveVADFailureDetail(.speechPermissionDenied),
        voiceInputLiveVADFailureDetail(.microphonePermissionDenied),
        voiceInputLiveVADFailureDetail(.onDeviceRecognitionUnavailable),
        voiceInputLiveVADFailureDetail(.recognizerUnavailable),
        voiceInputLiveVADFailureDetail(.notSupportedInSimulator),
        voiceInputLiveVADFailureDetail(.noSpeechDetected),
        voiceInputLiveVADFailureDetail(.transcriptionFailed),
        voiceInputLiveVADFailureDetail(.runtimeError),
        voiceInputSpeechPanelTitle,
        voiceInputSpeechReadyDetail,
        voiceInputSpeechRequestingPermissionsDetail,
        voiceInputSpeechListeningDetail,
        voiceInputSpeechFinalizingDetail,
        voiceInputSpeechReviewDetail,
        voiceInputSpeechSegmentTitle,
        voiceInputSpeechDurationTitle,
        voiceInputSpeechTranscriptTitle,
        voiceInputSpeechCurrentSubtitleTitle,
        voiceInputSpeechTranscriptPlaceholder,
        voiceInputSpeechStopTitle,
        voiceInputSpeechOKTitle,
        voiceInputSpeechUnavailableMessage,
        voiceInputSpeechFailureDetail(.speechPermissionDenied),
        voiceInputSpeechFailureDetail(.microphonePermissionDenied),
        voiceInputSpeechFailureDetail(.onDeviceRecognitionUnavailable),
        voiceInputSpeechFailureDetail(.recognizerUnavailable),
        voiceInputSpeechFailureDetail(.notSupportedInSimulator),
        voiceInputSpeechFailureDetail(.noSpeechDetected),
        voiceInputSpeechFailureDetail(.runtimeError)
    ]

    static let sharedPopupTranslationSourceStrings: [String] = [
        subtitleImportRepairTitle,
        subtitleImportRepairOKTitle,
        subtitleImportRepairDetailTemplate,
        subtitleAutosaveRecoveryTitle,
        subtitleAutosaveRecoveryRestoreTitle,
        subtitleAutosaveRecoveryLaterTitle,
        subtitleAutosaveRecoverySourceTitle,
        subtitleAutosaveRecoverySavedTitle,
        subtitleAutosaveRecoverySubtitleCountTitle,
        subtitleAutosaveRecoveryChangedCountTitle,
        subtitleAutosaveRecoveryDetailTemplate,
        voiceInputLiveVADDetectorDefaultLabel
    ]

    static let videoInfoTranslationSourceStrings: [String] = [
        loadingVideoInfoMessage,
        videoInfoTitle,
        videoInfoFileSectionTitle,
        videoInfoTimeSectionTitle,
        videoInfoVideoSectionTitle,
        videoInfoAudioSectionTitle,
        videoInfoFileTitle,
        videoInfoFileSizeTitle,
        videoInfoCreatedTitle,
        videoInfoImportedTitle,
        videoInfoModifiedTitle,
        videoInfoRecordedTitle,
        videoInfoCameraTitle,
        videoInfoLocationTitle,
        videoInfoResolutionTitle,
        videoInfoFPSTitle,
        videoInfoDurationTitle,
        videoInfoFramesTitle,
        videoInfoCurrentTitle,
        videoInfoContainerTitle,
        videoInfoCodecTitle,
        videoInfoBitrateTitle,
        videoInfoVideoBitrateTitle,
        videoInfoAudioTitle,
        videoInfoAudioFormatTitle,
        videoInfoAudioSampleRateTitle,
        videoInfoAudioBitDepthTitle,
        videoInfoAudioChannelsTitle,
        videoInfoAudioBitrateTitle,
        videoInfoPixelFormatTitle,
        videoInfoChromaTitle,
        videoInfoColorPrimariesTitle,
        videoInfoTransferTitle,
        videoInfoYCbCrMatrixTitle,
        videoInfoHDRTitle,
        videoInfoUnavailableValue,
        videoInfoUnknownValue,
        videoInfoNoAudioTrackValue
    ]

    static let captionTranslationSourceStrings: [String] = [
        subtitleStyleTitle,
        subtitleStyleTextTabTitle,
        subtitleStyleEffectTabTitle,
        subtitleStyleBackgroundTabTitle,
        subtitleStyleExportTabTitle,
        subtitleStyleSpeakerTabTitle,
        subtitleStyleSpeakerCustomizationTitle,
        subtitleStyleSpeakerCustomizationDetail,
        subtitleStyleSpeakerPrefixTitle,
        subtitleStyleSpeakerAvatarTitle,
        subtitleStyleSpeakerAvatarNoneTitle,
        subtitleStyleSpeakerAvatarFavoritesTitle,
        subtitleStyleSpeakerAvatarMoreTitle,
        subtitleStyleSpeakerAvatarImportTitle,
        subtitleStyleSpeakerAvatarCropTitle,
        subtitleStyleSpeakerAvatarBorderTitle,
        subtitleStyleSpeakerAvatarBorderOnTitle,
        subtitleStyleSpeakerAvatarBorderOffTitle,
        subtitleStyleSpeakerAvatarCircleTitle,
        subtitleStyleSpeakerAvatarOriginalTitle,
        subtitleStyleSpeakerAvatarLibraryTitle,
        subtitleStyleSpeakerAvatarLibraryDetail,
        subtitleStyleSpeakerAvatarBuiltInTitle,
        subtitleStyleSpeakerAvatarMenTitle,
        subtitleStyleSpeakerAvatarWomenTitle,
        subtitleStyleSpeakerAvatarCharactersTitle,
        subtitleStyleSpeakerAvatarAnimalsTitle,
        subtitleStyleSpeakerAvatarImportedTitle,
        subtitleStyleSpeakerAvatarImportedEmptyDetail,
        subtitleStyleSpeakerAvatarDoneTitle,
        subtitleStyleSpeakerAvatarFavoriteTitle,
        subtitleStyleSpeakerAvatarUnfavoriteTitle,
        subtitleStyleSpeakerColorMappingTitle,
        subtitleStyleSpeakerColorMappingDetail,
        subtitleStyleSpeakerPrefixPlaceholder(1),
        subtitleStyleSpeakerPrefixPlaceholder(2),
        subtitleStyleSpeakerPrefixPlaceholder(3),
        subtitleStyleFontTitle,
        subtitleStyleFontAddTitle,
        subtitleStyleFontSizeTitle,
        subtitleStyleAlignmentTitle,
        subtitleStyleIconAlignmentTitle,
        subtitleStyleIconAlignmentOffTitle,
        subtitleStyleIconAlignmentLongestLineTitle,
        subtitleStyleLineSpacingTitle,
        subtitleStyleVerticalPositionTitle,
        subtitleStyleBoldTitle,
        subtitleStyleTextColorTitle,
        subtitleStyleBorderWidthTitle,
        subtitleStyleBorderColorTitle,
        subtitleStyleShadowTitle,
        subtitleStyleShadowXTitle,
        subtitleStyleShadowYTitle,
        subtitleStyleShadowColorTitle,
        subtitleStyleBackgroundTitle,
        subtitleStyleBackgroundColorTitle,
        subtitleStyleBackgroundOpacityTitle,
        subtitleStyleBackgroundRadiusTitle,
        subtitleStyleBackgroundMarginTitle,
        subtitleStyleBackgroundWidthModeTitle,
        subtitleStyleBackgroundWidthModeManualTitle,
        subtitleStyleBackgroundWidthModeFitTitle,
        subtitleStyleBackgroundWidthTitle,
        subtitleStyleBackgroundWidthAutoTitle,
        subtitleStyleBackgroundFitTitle,
        subtitleStyleBackgroundFit50Title,
        subtitleStyleBackgroundFit60Title,
        subtitleStyleResetTitle,
        subtitleStyleSaveTitle,
        subtitleStyleApplyTitle,
        subtitleStyleCancelTitle,
        subtitleStyleAppliedMessage,
        subtitleStyleSavedMessage,
        subtitleVideoExportTitle,
        subtitleVideoExportModeTitle,
        subtitleVideoExportMatchLoadedVideoTitle,
        subtitleVideoExportCustomWidthTitle,
        subtitleVideoExportCurrentVideoTitle,
        subtitleVideoExportCurrentVideoUnavailable,
        subtitleVideoExportRenderWidthTitle,
        subtitleVideoExportWidthFieldPlaceholder,
        subtitleVideoExportPresetHDTitle,
        subtitleVideoExportPresetFHDTitle,
        subtitleVideoExportPresetUHDTitle,
        subtitleVideoExportInvalidWidthMessage,
        subtitleVideoExportAutoWidthDetail,
        subtitleVideoExportButtonTitle,
        videoWithSubtitlesExportButtonTitle,
        subtitleVideoExportPreparingMessage,
        subtitleVideoExportProgressTitle,
        subtitleVideoExportProgressDetail,
        videoWithSubtitlesExportPreparingMessage,
        videoWithSubtitlesExportProgressTitle,
        videoWithSubtitlesExportProgressDetail,
        subtitleVideoExportProgressFormatTitle,
        subtitleVideoExportProgressCancelTitle,
        subtitleVideoExportInProgressMessage,
        videoWithSubtitlesExportInProgressMessage,
        subtitleVideoExportCancelledMessage,
        subtitleVideoExportUnavailableMessage,
        subtitleVideoExportNoSubtitleMessage,
        videoWithSubtitlesExportUnavailableMessage,
        videoWithSubtitlesExportNoVideoMessage,
        fcpxmlExportIncludeVideoMenuTitle,
        fcpxmlExportExcludeVideoMenuTitle,
        fcpxmlExportSRTSaveMessage,
        fcpxmlExportPreparingMessage,
        fcpxmlExportProgressTitle,
        fcpxmlExportProgressDetail,
        fcpxmlExportInProgressMessage,
        fcpxmlExportPremiumRequiredMessage,
        fcpxmlExportUnavailableMessage,
        fcpxmlExportNoVideoMessage,
        fcpxmlExportPhotosUnsupportedMessage,
        fcpxmlExportNoSubtitleMessage,
        fcpxmlExportCancelledMessage,
        subtitleVideoExportReadyMessage("sample_subtitle.mov"),
        subtitleVideoExportCompletedMessage("sample_subtitle.mov"),
        subtitleVideoExportFailed("disk full"),
        videoWithSubtitlesExportReadyMessage("sample_video.mov"),
        videoWithSubtitlesExportCompletedMessage("sample_video.mov"),
        videoWithSubtitlesExportFailed("disk full"),
        fcpxmlExportReadyMessage("sample_final_cut.fcpxml"),
        fcpxmlExportCompletedMessage("sample_final_cut.fcpxml"),
        fcpxmlExportFailed("disk full"),
        subtitleStyleFontImportSuccessTemplate,
        subtitleStyleFontImportFailedTemplate,
        subtitleStyleSpeakerAvatarImportFailedTemplate,
        subtitleStyleSpeakerAvatarSaveFailedTemplate,
        subtitleStyleSaveFailedTemplate,
        premiumFeatureBadgeTitle,
        premiumFeatureUnlockTitle,
        premiumFeatureRestoreTitle,
        premiumFeatureDismissTitle,
        premiumFeatureFooter,
        premiumFeatureSpeakerTitle,
        premiumFeatureSpeakerDetail,
        premiumFeatureSpeechTitle,
        premiumFeatureSpeechDetail,
        premiumFeatureSubtitleVideoExportTitle,
        premiumFeatureSubtitleVideoExportDetail,
        premiumFeatureVideoWithSubtitlesExportTitle,
        premiumFeatureVideoWithSubtitlesExportDetail,
        premiumFeatureFCPXMLExportTitle,
        premiumFeatureFCPXMLExportDetail,
        premiumFeatureLumaToolsTitle,
        premiumFeatureLumaToolsDetail,
        premiumFeatureCustomFontImportTitle,
        premiumFeatureCustomFontImportDetail,
        premiumFeatureProcessingPurchaseTitle,
        premiumFeatureRestoringTitle
    ]

    static let appUITranslationSourceStrings: [String] = menuAndSettingsTranslationSourceStrings
        + savePopupTranslationSourceStrings
        + voicePopupTranslationSourceStrings
        + sharedPopupTranslationSourceStrings
        + videoInfoTranslationSourceStrings
        + captionTranslationSourceStrings
        + userFacingStrings

    static let userFacingStrings: [String] = [
        editorTitle,
        previewStatusMessage,
        defaultStatusMessage,
        defaultVideoName,
        openFilesMenuTitle,
        openVideoMenuTitle,
        openProjectMenuTitle,
        addRowMenuTitle,
        deleteRowButtonTitle,
        settingsMenuTitle,
        settingsPanelTitle,
        settingsInvertTrackpadDirectionTitle,
        settingsInvertTrackpadDirectionDetail,
        settingsTrackpadHorizontalSensitivityTitle,
        settingsTrackpadHorizontalSensitivityDetail,
        settingsTrackpadToolColumnSideTitle,
        settingsTrackpadToolColumnSideDetail,
        settingsTrackpadToolColumnSideLeftTitle,
        settingsTrackpadToolColumnSideRightTitle,
        settingsPlaybackWidgetPositionTitle,
        settingsPlaybackWidgetPositionDetail,
        settingsPlaybackWidgetPositionBottomTitle,
        settingsPlaybackWidgetPositionTopTitle,
        settingsTimeFrameWidgetTitle,
        settingsTimeFrameWidgetDetail,
        settingsSubtitlePreviewWidgetTitle,
        settingsSubtitlePreviewWidgetDetail,
        settingsTextSizeTitle,
        settingsTextSizeDetail,
        settingsRecordingQualityTitle,
        settingsRecordingQualityDetail,
        settingsRecordingFormatTitle,
        settingsRecordingFormatDetail,
        settingsVoiceInputMicrophoneGainTitle,
        settingsVoiceInputMicrophoneGainDetail,
        settingsVideoExportFormatTitle,
        settingsVideoExportFormatDetail,
        settingsVideoExportFormatMP4Title,
        settingsVideoExportFormatMOVTitle,
        settingsWaveformFloorTitle,
        settingsWaveformFloorDetail,
        settingsWaveformHeightTitle,
        settingsWaveformHeightDetail,
        settingsWaveformResolutionTitle,
        settingsWaveformResolutionDetail,
        settingsWaveformResolutionLowTitle,
        settingsWaveformResolutionStandardTitle,
        settingsWaveformResolutionHighTitle,
        settingsWaveformVADTitle,
        settingsWaveformVADDetail,
        settingsWaveformVADPresetTitle,
        settingsWaveformVADPresetDetail,
        settingsWaveformVADCustomTitle,
        settingsWaveformVADAdvancedTitle,
        settingsWaveformVADAdvancedPanelTitle,
        settingsWaveformVADModeTitle,
        settingsWaveformVADFrameDurationTitle,
        settingsWaveformVADMinimumSpeechTitle,
        settingsWaveformVADSilenceHoldTitle,
        settingsWaveformVADLeadingPaddingTitle,
        settingsWaveformVADTrailingPaddingTitle,
        settingsWaveformVADMergeGapTitle,
        settingsWaveformVADEnergyThresholdTitle,
        settingsWaveformVADEnergyMinimumSpeechTitle,
        settingsWaveformVADEnergySilenceHoldTitle,
        settingsWaveformVADEnergyLeadingPaddingTitle,
        settingsWaveformVADEnergyTrailingPaddingTitle,
        settingsWaveformVADMinimumIntersectionTitle,
        settingsWaveformVADNoiseMultiplierTitle,
        settingsWaveformVADPeakFactorTitle,
        settingsDiamondHandlePositionTitle,
        settingsDiamondHandlePositionDetail,
        settingsDiamondHandlePositionAboveTitle,
        settingsDiamondHandlePositionBelowTitle,
        settingsDiamondHandlePositionBothTitle,
        settingsVoiceInputLanguageTitle,
        settingsVoiceInputLanguageDetail,
        settingsVoiceInputLanguageDevicePrefix,
        settingsVoiceInputLanguageAutomaticTitle,
        settingsSubtitleSaveFormatTitle,
        settingsSubtitleSaveFormatDetail,
        settingsSubtitleSaveFormatPlainTitle,
        settingsSubtitleSaveFormatSpeakerColorsTitle,
        settingsSubtitleSaveFormatPremiumLockedTitle,
        settingsTemporaryStorageTitle,
        settingsTemporaryStorageDetail,
        settingsTemporaryStorageRefreshTitle,
        settingsTemporaryStorageFilesTemplate,
        settingsSilenceRemovalThresholdTitle,
        settingsSilenceRemovalThresholdDetail,
        settingsRecordingQualityLowTitle,
        settingsRecordingQualityStandardTitle,
        settingsRecordingQualityHighTitle,
        settingsRecordingFormatM4ATitle,
        settingsRecordingFormatWAVTitle,
        settingsAdPrivacyOptionsTitle,
        settingsAdPrivacyOptionsDetail,
        settingsAdPrivacyOptionsActionTitle,
        settingsFooterNote,
        settingsDefaultTitle,
        settingsSaveTitle,
        personalizationMenuTitle,
        speakerMenuTitle,
        videoMenuTitle,
        subtitlesMenuTitle,
        voiceMenuTitle,
        restartMenuTitle,
        saveMenuTitle,
        styleMenuTitle,
        clearCacheMenuTitle,
        autoMenuTitle,
        helpMenuTitle,
        helpScreenTitle,
        helpScreenSubtitle,
        helpTopicsTitle,
        helpVersionTitle,
        helpCloseTitle,
        helpOpenedMessage,
        exitMenuTitle,
        recentProjectsTitle,
        recentProjectUnavailableMessage,
        subtitleEditorPanelTitle,
        videoPanelTitle,
        timelinePanelTitle,
        subtitleSegmentsPanelTitle,
        timelineTrackpadTitle,
        timelineTrackpadHint,
        timelineTrackpadPlayheadLockedHint,
        timelineTrackpadSpecialAreaTitle,
        timelineTrackpadSpecialPlaybackTitle,
        timelineTrackpadSpecialPlaybackHint,
        timelineTrackpadSpecialRepeatTitle,
        timelineTrackpadSpecialRepeatHint,
        timelineTrackpadSpecialReservedTitle,
        timelineTrackpadSpecialScriptPreviousTitle,
        timelineTrackpadSpecialScriptNextTitle,
        timelineTrackpadSpecialScriptRestartTitle,
        timelineTrackpadSpecialScriptRecordTitle,
        timelineTrackpadSpecialScriptStopTitle,
        editorLayoutHorizontalResizeHandleTitle,
        editorLayoutHorizontalResizeHandleHint,
        editorLayoutVerticalResizeHandleTitle,
        editorLayoutVerticalResizeHandleHint,
        silenceSegmentPlaceholder,
        silenceSegmentDeleteTitle,
        splitMenuTitle,
        addSilenceSubtitleTitle,
        selectSubtitleRowTitle,
        loadingVideoInfoMessage,
        videoInfoTitle,
        videoCenterPlaybackToggleTitle,
        videoInfoFileSectionTitle,
        videoInfoTimeSectionTitle,
        videoInfoVideoSectionTitle,
        videoInfoAudioSectionTitle,
        videoInfoFileTitle,
        videoInfoFileSizeTitle,
        videoInfoCreatedTitle,
        videoInfoImportedTitle,
        videoInfoModifiedTitle,
        videoInfoRecordedTitle,
        videoInfoCameraTitle,
        videoInfoLocationTitle,
        videoInfoResolutionTitle,
        videoInfoFPSTitle,
        videoInfoDurationTitle,
        videoInfoFramesTitle,
        videoInfoCurrentTitle,
        videoInfoContainerTitle,
        videoInfoCodecTitle,
        videoInfoBitrateTitle,
        videoInfoVideoBitrateTitle,
        videoInfoAudioTitle,
        videoInfoAudioFormatTitle,
        videoInfoAudioSampleRateTitle,
        videoInfoAudioBitDepthTitle,
        videoInfoAudioChannelsTitle,
        videoInfoAudioBitrateTitle,
        videoInfoPixelFormatTitle,
        videoInfoChromaTitle,
        videoInfoColorPrimariesTitle,
        videoInfoTransferTitle,
        videoInfoYCbCrMatrixTitle,
        videoInfoHDRTitle,
        videoInfoUnavailableValue,
        videoInfoUnknownValue,
        videoInfoNoAudioTrackValue,
        smallTrackLabel,
        videoPlayerPlaceholderText,
        videoReadyMessage,
        emptyVideoMessage,
        emptySubtitlesMessage,
        emptyWaveformMessage,
        loadingWaveformMessage,
        waveformFallbackMessage,
        keyboardEditPlaceholder,
        keyboardEditBarTitle,
        keyboardEditSettingsTitle,
        keyboardEditApplyTitle,
        subtitleTextEditedMessage,
        subtitleTimingEditedMessage,
        subtitleTimingUpdateFailedMessage,
        subtitleRowAddedMessage,
        subtitleRowDeletedMessage,
        silenceSegmentDeletedMessage,
        silenceSegmentSplitMessage,
        silenceSegmentAddedMessage,
        subtitleImportRepairTitle,
        subtitleImportRepairOKTitle,
        subtitleImportRepairAppliedMessage,
        subtitleAutosaveRecoveryTitle,
        subtitleAutosaveRecoveryRestoreTitle,
        subtitleAutosaveRecoveryLaterTitle,
        subtitleAutosaveRecoverySourceTitle,
        subtitleAutosaveRecoverySavedTitle,
        subtitleAutosaveRecoverySubtitleCountTitle,
        subtitleAutosaveRecoveryChangedCountTitle,
        subtitleAutosaveRecoveryAppliedMessage,
        autoCaptionImportFailedMessage,
        silencePlayheadAddTitle,
        silencePlayheadPreviousTitle,
        silencePlayheadNextTitle,
        subtitleSplitMessage,
        subtitleSplitUnavailableMessage,
        splitSubtitleTitle,
        splitSubtitleOriginalTitle,
        splitSubtitleFirstTitle,
        splitSubtitleSecondTitle,
        splitSubtitlePointTitle,
        splitSubtitleCancelTitle,
        splitSubtitleConfirmTitle,
        mergeProposalTitle,
        mergeProposalMessage,
        mergeProposalMergeTitle,
        mergeProposalDeleteTitle,
        mergeProposalCancelTitle,
        segmentLongPressMergeOverwriteTitle,
        segmentLongPressMergeMergeTitle,
        segmentLongPressMergeCancelTitle,
        segmentSelectionActionMergeTitle,
        segmentSelectionActionOverwriteTitle,
        segmentSelectionActionMoveTitle,
        segmentSelectionActionDeleteTitle,
        segmentBoundaryAdjustedMessage,
        subtitleSegmentMovedMessage,
        subtitleSegmentsMergedMessage,
        subtitleSegmentOverwriteAppliedMessage,
        subtitleSelectionDeletedMessage,
        subtitleSpeakerAssignedMessage,
        timelineTrackpadSegmentLoopStartedMessage,
        timelineTrackpadSegmentLoopStoppedMessage,
        timelineTrackpadSegmentLoopUnavailableMessage,
        voiceInputPendingText,
        voiceSegmentPanelTitle,
        voiceSegmentRouteTitle,
        voiceScriptRouteTitle,
        voiceMenuLoadVideoDetail,
        voiceMenuSelectedPlaceholderDetail,
        voiceMenuGapReadyDetail,
        voiceMenuMovePlayheadIntoGapDetail,
        voiceSegmentReadyDetail,
        voiceSegmentPendingDetail,
        voiceSegmentOverlapDetail,
        voiceSegmentMinimumSpanDetail,
        voiceSegmentRouteNeedsVideoDetail,
        voiceSegmentMoveIntoGapDetail,
        voiceSegmentCreatePlaceholderDetail,
        voiceSegmentMarkStartTitle,
        voiceSegmentCreateTitle,
        voiceSegmentCancelTitle,
        voiceSegmentStartTitle,
        voiceSegmentCurrentTitle,
        voiceSegmentDurationTitle,
        voiceSegmentStartMarkedMessage,
        voiceSegmentCreatedMessage,
        voiceSegmentUnavailableMessage,
        voiceInputRouteNeedsVideoDetail,
        voiceInputRouteCreatePlaceholderDetail,
        voiceInputRouteSelectedPlaceholderDetail,
        voiceScriptRouteNeedsVideoDetail,
        voiceScriptRouteReadyDetail,
        voiceScriptAuthoringTitle,
        voiceInputOpenVideoTitle,
        voiceRouteAvailabilityReadyTitle,
        voiceRouteAvailabilityNextTitle,
        voiceRouteAvailabilityBlockedTitle,
        voiceInputLiveVADQuickStartTitle,
        voiceInputLiveVADPanelTitle,
        voiceInputLiveVADReadyDetail,
        voiceInputLiveVADNeedsVideoDetail,
        voiceInputLiveVADRequestingPermissionsDetail,
        voiceInputLiveVADListeningDetail,
        voiceInputLiveVADTranscribingDetail,
        voiceInputLiveVADDurationTitle,
        voiceInputLiveVADDetectedTitle,
        voiceInputLiveVADDetectorTitle,
        voiceInputLiveVADSourceTitle,
        voiceInputLiveVADStartTitle,
        voiceInputLiveVADStopTitle,
        voiceInputLiveVADDetectorDefaultLabel,
        voiceInputLiveVADCancelledMessage,
        voiceInputLiveVADUnavailableMessage,
        voiceInputSpeechPanelTitle,
        voiceInputSpeechReadyDetail,
        voiceInputSpeechRequestingPermissionsDetail,
        voiceInputSpeechListeningDetail,
        voiceInputSpeechFinalizingDetail,
        voiceInputSpeechReviewDetail,
        voiceInputSpeechSegmentTitle,
        voiceInputSpeechDurationTitle,
        voiceInputSpeechTranscriptTitle,
        voiceInputSpeechCurrentSubtitleTitle,
        voiceInputSpeechSourceTitle,
        voiceInputSpeechTranscriptPlaceholder,
        voiceInputSpeechStartListeningTitle,
        voiceInputSpeechStopTitle,
        voiceInputSpeechOKTitle,
        voiceInputSpeechAppliedMessage,
        voiceInputSpeechCancelledMessage,
        voiceInputSpeechUnavailableMessage,
        subtitleImportRepairDetail(overlapCount: 2),
        subtitleAutosaveRecoveryDetail(sourceDisplayName: "sample.srt", savedAt: "2026-05-31 12:34:56"),
        voiceScriptAuthoringReadyMessage,
        voiceScriptAuthoringStoppedMessage,
        voiceScriptAuthoringUnavailableMessage,
        voiceInputVADSegmentsUnavailableMessage,
        voiceInputSpeechFailureDetail(.speechPermissionDenied),
        voiceInputSpeechFailureDetail(.microphonePermissionDenied),
        voiceInputSpeechFailureDetail(.onDeviceRecognitionUnavailable),
        voiceInputSpeechFailureDetail(.recognizerUnavailable),
        voiceInputSpeechFailureDetail(.notSupportedInSimulator),
        voiceInputSpeechFailureDetail(.noSpeechDetected),
        voiceInputSpeechFailureDetail(.runtimeError),
        voiceInputSpeechFailureMessage(.speechPermissionDenied),
        voiceInputSpeechFailureMessage(.microphonePermissionDenied),
        voiceInputSpeechFailureMessage(.onDeviceRecognitionUnavailable),
        voiceInputSpeechFailureMessage(.recognizerUnavailable),
        voiceInputSpeechFailureMessage(.notSupportedInSimulator),
        voiceInputSpeechFailureMessage(.noSpeechDetected),
        voiceInputSpeechFailureMessage(.runtimeError),
        voiceInputLiveVADFailureDetail(.speechPermissionDenied),
        voiceInputLiveVADFailureDetail(.microphonePermissionDenied),
        voiceInputLiveVADFailureDetail(.onDeviceRecognitionUnavailable),
        voiceInputLiveVADFailureDetail(.recognizerUnavailable),
        voiceInputLiveVADFailureDetail(.notSupportedInSimulator),
        voiceInputLiveVADFailureDetail(.noSpeechDetected),
        voiceInputLiveVADFailureDetail(.transcriptionFailed),
        voiceInputLiveVADFailureDetail(.runtimeError),
        voiceInputLiveVADFailureMessage(.speechPermissionDenied),
        voiceInputLiveVADFailureMessage(.microphonePermissionDenied),
        voiceInputLiveVADFailureMessage(.onDeviceRecognitionUnavailable),
        voiceInputLiveVADFailureMessage(.recognizerUnavailable),
        voiceInputLiveVADFailureMessage(.notSupportedInSimulator),
        voiceInputLiveVADFailureMessage(.noSpeechDetected),
        voiceInputLiveVADFailureMessage(.transcriptionFailed),
        voiceInputLiveVADFailureMessage(.runtimeError),
        subtitleStyleTitle,
        subtitleStyleTextTabTitle,
        subtitleStyleEffectTabTitle,
        subtitleStyleBackgroundTabTitle,
        subtitleStyleExportTabTitle,
        subtitleStyleSpeakerTabTitle,
        subtitleStyleSpeakerCustomizationTitle,
        subtitleStyleSpeakerCustomizationDetail,
        subtitleStyleSpeakerPrefixTitle,
        subtitleStyleSpeakerAvatarTitle,
        subtitleStyleSpeakerAvatarNoneTitle,
        subtitleStyleSpeakerAvatarFavoritesTitle,
        subtitleStyleSpeakerAvatarMoreTitle,
        subtitleStyleSpeakerAvatarImportTitle,
        subtitleStyleSpeakerAvatarCropTitle,
        subtitleStyleSpeakerAvatarBorderTitle,
        subtitleStyleSpeakerAvatarBorderOnTitle,
        subtitleStyleSpeakerAvatarBorderOffTitle,
        subtitleStyleSpeakerAvatarCircleTitle,
        subtitleStyleSpeakerAvatarOriginalTitle,
        subtitleStyleSpeakerAvatarLibraryTitle,
        subtitleStyleSpeakerAvatarLibraryDetail,
        subtitleStyleSpeakerAvatarBuiltInTitle,
        subtitleStyleSpeakerAvatarMenTitle,
        subtitleStyleSpeakerAvatarWomenTitle,
        subtitleStyleSpeakerAvatarCharactersTitle,
        subtitleStyleSpeakerAvatarAnimalsTitle,
        subtitleStyleSpeakerAvatarImportedTitle,
        subtitleStyleSpeakerAvatarImportedEmptyDetail,
        subtitleStyleSpeakerAvatarDoneTitle,
        subtitleStyleSpeakerAvatarFavoriteTitle,
        subtitleStyleSpeakerAvatarUnfavoriteTitle,
        subtitleStyleFontTitle,
        subtitleStyleFontAddTitle,
        subtitleStyleFontSizeTitle,
        subtitleStyleAlignmentTitle,
        subtitleStyleIconAlignmentTitle,
        subtitleStyleIconAlignmentOffTitle,
        subtitleStyleIconAlignmentLongestLineTitle,
        subtitleStyleLineSpacingTitle,
        subtitleStyleVerticalPositionTitle,
        subtitleStyleBoldTitle,
        subtitleStyleTextColorTitle,
        subtitleStyleBorderWidthTitle,
        subtitleStyleBorderColorTitle,
        subtitleStyleShadowTitle,
        subtitleStyleShadowXTitle,
        subtitleStyleShadowYTitle,
        subtitleStyleShadowColorTitle,
        subtitleStyleBackgroundTitle,
        subtitleStyleBackgroundColorTitle,
        subtitleStyleBackgroundOpacityTitle,
        subtitleStyleBackgroundRadiusTitle,
        subtitleStyleBackgroundMarginTitle,
        subtitleStyleBackgroundWidthModeTitle,
        subtitleStyleBackgroundWidthModeManualTitle,
        subtitleStyleBackgroundWidthModeFitTitle,
        subtitleStyleBackgroundWidthTitle,
        subtitleStyleBackgroundWidthAutoTitle,
        subtitleStyleBackgroundFitTitle,
        subtitleStyleBackgroundFit50Title,
        subtitleStyleBackgroundFit60Title,
        subtitleStyleResetTitle,
        subtitleStyleSaveTitle,
        subtitleStyleApplyTitle,
        subtitleStyleCancelTitle,
        subtitleStyleAppliedMessage,
        subtitleStyleSavedMessage,
        subtitleVideoExportTitle,
        subtitleVideoExportModeTitle,
        subtitleVideoExportMatchLoadedVideoTitle,
        subtitleVideoExportCustomWidthTitle,
        subtitleVideoExportCurrentVideoTitle,
        subtitleVideoExportCurrentVideoUnavailable,
        subtitleVideoExportRenderWidthTitle,
        subtitleVideoExportWidthFieldPlaceholder,
        subtitleVideoExportPresetHDTitle,
        subtitleVideoExportPresetFHDTitle,
        subtitleVideoExportPresetUHDTitle,
        subtitleVideoExportInvalidWidthMessage,
        subtitleVideoExportAutoWidthDetail,
        subtitleVideoExportButtonTitle,
        subtitleVideoExportPreparingMessage,
        subtitleVideoExportProgressTitle,
        subtitleVideoExportProgressDetail,
        subtitleVideoExportProgressFormatTitle,
        subtitleVideoExportProgressCancelTitle,
        subtitleVideoExportInProgressMessage,
        subtitleVideoExportCancelledMessage,
        subtitleVideoExportUnavailableMessage,
        subtitleVideoExportNoSubtitleMessage,
        fcpxmlExportIncludeVideoMenuTitle,
        fcpxmlExportExcludeVideoMenuTitle,
        fcpxmlExportSRTSaveMessage,
        fcpxmlExportPreparingMessage,
        fcpxmlExportProgressTitle,
        fcpxmlExportProgressDetail,
        fcpxmlExportInProgressMessage,
        fcpxmlExportPremiumRequiredMessage,
        fcpxmlExportUnavailableMessage,
        fcpxmlExportNoVideoMessage,
        fcpxmlExportPhotosUnsupportedMessage,
        fcpxmlExportNoSubtitleMessage,
        fcpxmlExportCancelledMessage,
        subtitleVideoExportReadyMessage("sample_subtitle.mov"),
        subtitleVideoExportCompletedMessage("sample_subtitle.mov"),
        subtitleVideoExportFailed("disk full"),
        fcpxmlExportReadyMessage("sample_final_cut.fcpxml"),
        fcpxmlExportCompletedMessage("sample_final_cut.fcpxml"),
        fcpxmlExportFailed("disk full"),
        settingsAppliedMessage,
        settingsDefaultLoadedMessage,
        settingsSavedMessage,
        settingsSaveFailed("disk full"),
        subtitleUndoUnavailableMessage,
        subtitleUndoAppliedMessage,
        subtitleRedoUnavailableMessage,
        subtitleRedoAppliedMessage,
        editorExitedMessage,
        srtExportRequestedMessage,
        srtExportAdGateReadyMessage,
        srtExportAdGateCompletedMessage,
        srtExportAdGateCancelledMessage,
        srtExportAdGateUnavailableMessage,
        temporaryStorageClearedMessage(bytes: "128 MB", fileCount: 12),
        purchaseStateFreeTitle,
        purchaseStateRemoveAdsTitle,
        premiumFeatureBadgeTitle,
        premiumFeatureUnlockTitle,
        premiumFeatureRestoreTitle,
        premiumFeatureDismissTitle,
        premiumFeatureFooter,
        premiumFeatureSpeakerTitle,
        premiumFeatureSpeakerDetail,
        premiumFeatureSpeechTitle,
        premiumFeatureSpeechDetail,
        premiumFeatureSubtitleVideoExportTitle,
        premiumFeatureSubtitleVideoExportDetail,
        premiumFeatureVideoWithSubtitlesExportTitle,
        premiumFeatureVideoWithSubtitlesExportDetail,
        premiumFeatureFCPXMLExportTitle,
        premiumFeatureFCPXMLExportDetail,
        premiumFeatureLumaToolsTitle,
        premiumFeatureLumaToolsDetail,
        premiumFeatureCustomFontImportTitle,
        premiumFeatureCustomFontImportDetail,
        homeBannerAdTitle,
        homeBannerAdDetail,
        homeBannerAdUnitTitle,
        exportAdGateTitle,
        exportAdGateDetail,
        exportAdGateSaveTitle,
        exportAdGateSaveAsTitle,
        exportAdGateChangedSubtitleCountTitle,
        exportAdGateTextChangeCountTitle,
        exportAdGateTimingChangeCountTitle,
        exportAdGateCurrentFileTitle,
        exportAdGateSaveAsFileTitle,
        exportAdGateCurrentFileFallback,
        subtitleVideoExportAdGateTitle,
        subtitleVideoExportAdGateDetail,
        subtitleVideoExportAdGateContinueTitle,
        subtitleVideoExportAdGateCancelTitle,
        subtitleVideoExportAdGateFormatTitle,
        subtitleVideoExportAdGateDurationTitle,
        subtitleVideoExportAdGateOutputTitle,
        subtitleVideoExportAdGateReadyMessage,
        subtitleVideoExportAdGateCompletedMessage,
        subtitleVideoExportAdGateUnavailableMessage,
        openRecentProjectAccessibility("sample.aissproj"),
        removeAdsProductUnavailableMessage,
        removeAdsPurchaseActiveMessage,
        removeAdsPurchasePendingMessage,
        removeAdsPurchaseCancelledMessage,
        removeAdsPurchaseNotFoundMessage,
        removeAdsPurchaseFailedMessage,
        removeAdsPurchaseRevokedMessage,
        newSubtitleText,
        voiceInputVADSegmentsAppliedMessage(2),
        previousCutTitle,
        previousFrameTitle,
        playTitle,
        pauseTitle,
        nextFrameTitle,
        nextCutTitle,
        seekZeroTitle,
        frameJumpTitle,
        frameJumpInputPlaceholder,
        frameJumpOKTitle,
        frameJumpClearTitle,
        frameJumpDeleteTitle,
        frameJumpRangeTitle("0-100"),
        videoFrameJumpedMessage(10),
        photoVideoOpeningMessage,
        unsupportedFilesMessage,
        autoCaptionImportedMessage(2)
    ]

    static let homeMenuTitles: [String] = [
        openFilesMenuTitle,
        openVideoMenuTitle,
        openProjectMenuTitle,
        helpMenuTitle,
        exitMenuTitle
    ]

    static func subtitleImportRepairDetail(overlapCount: Int) -> String {
        applyingReplacements(
            ["{count}": "\(overlapCount)"],
            to: subtitleImportRepairDetailTemplate
        )
    }

    static func subtitleAutosaveRecoveryDetail(sourceDisplayName: String, savedAt: String) -> String {
        applyingReplacements(
            [
                "{sourceDisplayName}": sourceDisplayName,
                "{savedAt}": savedAt
            ],
            to: subtitleAutosaveRecoveryDetailTemplate
        )
    }

    static func subtitleStyleSpeakerPrefixPlaceholder(_ speakerIndex: Int) -> String {
        "e.g. [S\(speakerIndex)] or Name:"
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
