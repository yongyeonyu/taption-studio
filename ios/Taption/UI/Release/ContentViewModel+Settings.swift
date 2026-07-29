import Foundation
import Combine
import AVFoundation
import Photos

// MARK: - Extension
extension ContentViewModel {
        func updateVideoCanvasDisplaySettings(_ settings: VideoCanvasDisplaySettings) {
            guard settings != videoCanvasDisplaySettings else { return }
            videoCanvasDisplaySettings = settings
            refreshVideoCanvasDisplaySettingsUnsavedChanges()
            statusMessage = AppUIStrings.videoCanvasUpdatedMessage
            logAutomation(
                "video_canvas_display_settings_updated",
                fields: [
                    "resolution_preset": .string(settings.resolutionPreset.rawValue),
                    "aspect_ratio_preset": .string(settings.aspectRatioPreset.rawValue),
                    "fit_method": .string(settings.fitMethod.rawValue),
                    "linked_scale": .double(settings.linkedScale),
                    "scale_x": .double(settings.scaleX),
                    "scale_y": .double(settings.scaleY),
                    "position_x": .double(settings.positionX),
                    "position_y": .double(settings.positionY),
                    "status": .string("ok")
                ]
            )
        }

        /// Adjust-gesture commits: same settings write as
        /// `updateVideoCanvasDisplaySettings`, minus the status toast and the
        /// per-gesture autosave schedule — a drag emits a commit every ~0.1s
        /// on release and each one was scheduling a full FCPXML autosave and
        /// two extra @Published writes (owner: adjustment too slow). Unsaved
        /// tracking stays; the exit save and later autosaves cover durability.
        func commitVideoCanvasDisplaySettingsFromAdjustGesture(_ settings: VideoCanvasDisplaySettings) {
            guard settings != videoCanvasDisplaySettings else { return }
            videoCanvasDisplaySettings = settings
            refreshVideoCanvasDisplaySettingsUnsavedChanges(scheduleAutosave: false)
            logAutomation(
                "video_canvas_display_settings_updated",
                fields: [
                    "fit_method": .string(settings.fitMethod.rawValue),
                    "linked_scale": .double(settings.linkedScale),
                    "position_x": .double(settings.positionX),
                    "position_y": .double(settings.positionY),
                    "source": .string("adjust_gesture"),
                    "status": .string("ok")
                ]
            )
        }

        /// Owner O1: re-derives the canvas resolution + fps from the highest
        /// clip in the timeline. Invoked when clips are added or removed. The
        /// resolution locks to a custom size equal to the max clip; `postsStatus`
        /// controls whether the auto-update surfaces a status message (on for a
        /// user add/remove, off for the initial batch load, which has its own
        /// "loaded N clips" message).
        func recomputeAutoCanvasResolution(source: String, postsStatus: Bool) {
            let videoClips = nleTimelineClips.filter {
                $0.kind == .video || $0.timelineTrackType == "video"
            }
            guard let result = NLECanvasAutoResolutionPolicy.compute(
                clipSizes: videoClips.compactMap(\.sourceSize),
                clipFPS: videoClips.map(\.fps),
                fallbackFPS: nleTimelinePrimaryFPS
            ) else { return }

            let resolutionChanged = videoCanvasDisplaySettings.resolutionPreset != .custom
                || videoCanvasDisplaySettings.customWidth != result.width
                || videoCanvasDisplaySettings.customHeight != result.height
            let fpsChanged = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS) != result.fps
            guard resolutionChanged || fpsChanged else { return }

            var next = videoCanvasDisplaySettings
            next.resolutionPreset = .custom
            next.customWidth = result.width
            next.customHeight = result.height
            videoCanvasDisplaySettings = next
            nleTimelinePrimaryFPS = result.fps
            refreshVideoCanvasDisplaySettingsUnsavedChanges()
            if postsStatus {
                statusMessage = AppUIStrings.videoCanvasAutoResolutionMessage(
                    result.width,
                    result.height,
                    Int(result.fps.rounded())
                )
            }
            logAutomation(
                "nle_canvas_auto_resolution",
                fields: [
                    "source": .string(source),
                    "width": .int(result.width),
                    "height": .int(result.height),
                    "fps": .double(result.fps),
                    "posts_status": .bool(postsStatus),
                    "status": .string("ok")
                ]
            )
        }

        func applyVideoCanvasDisplaySettingsToAllClips(_ settings: VideoCanvasDisplaySettings) {
            if settings != videoCanvasDisplaySettings {
                videoCanvasDisplaySettings = settings
                refreshVideoCanvasDisplaySettingsUnsavedChanges()
            }
            statusMessage = AppUIStrings.videoCanvasAppliedAllMessage
            logAutomation(
                "video_canvas_display_settings_apply_all",
                fields: [
                    "resolution_preset": .string(settings.resolutionPreset.rawValue),
                    "aspect_ratio_preset": .string(settings.aspectRatioPreset.rawValue),
                    "fit_method": .string(settings.fitMethod.rawValue),
                    "linked_scale": .double(settings.linkedScale),
                    "scale_x": .double(settings.scaleX),
                    "scale_y": .double(settings.scaleY),
                    "position_x": .double(settings.positionX),
                    "position_y": .double(settings.positionY),
                    "clip_count": .int(max(1, nleTimelineClips.count)),
                    "status": .string("ok")
                ]
            )
        }

        func openHelp(topicID: String = "quick-start") {
            statusMessage = AppUIStrings.helpOpenedMessage
            logAutomation(
                "help_opened",
                fields: [
                    "screen": .string("help"),
                    "topic": .string(topicID),
                    "topic_count": .int(HelpContent.topics.count),
                    "status": .string("ok")
                ]
            )
        }
    
        func applySubtitleStyleSettings(_ settings: SubtitleStyleSettings) {
            let normalized = settings.normalized
            subtitleStyleSettings = normalized
            refreshSubtitleUnsavedChanges()
            statusMessage = AppUIStrings.subtitleStyleAppliedMessage
            logAutomation(
                "subtitle_style_updated",
                fields: [
                    "font_family": .string(normalized.fontFamily),
                    "font_size": .int(normalized.fontSize),
                    "alignment": .string(normalized.alignment.rawValue),
                    "line_spacing": .int(normalized.lineSpacing),
                    "vertical_offset": .int(normalized.verticalOffset),
                    "bold": .bool(normalized.isBold),
                    "text_color": .string(normalized.textColorHex),
                    "border_color": .string(normalized.borderColorHex),
                    "border_width": .int(normalized.borderWidth),
                    "shadow_enabled": .bool(normalized.isShadowEnabled),
                    "background_enabled": .bool(normalized.isBackgroundEnabled),
                    "background_color": .string(normalized.backgroundColorHex),
                    "background_opacity": .int(normalized.backgroundOpacityPercent),
                    "background_radius": .int(normalized.backgroundCornerRadius),
                    "background_margin": .int(normalized.backgroundMargin),
                    "background_width": .int(normalized.backgroundWidth),
                    "background_width_mode": .string(normalized.backgroundWidthMode.rawValue),
                    "background_fit_preset": .int(normalized.backgroundFitPreset.rawValue),
                    "speaker_s1_avatar_crop_mode": .string(normalized.speakerS1AvatarCropMode.rawValue),
                    "speaker_s2_avatar_crop_mode": .string(normalized.speakerS2AvatarCropMode.rawValue),
                    "speaker_s3_avatar_crop_mode": .string(normalized.speakerS3AvatarCropMode.rawValue),
                    "speaker_s4_avatar_crop_mode": .string(normalized.speakerS4AvatarCropMode.rawValue),
                    "status": .string("ok")
                ]
            )
        }
    
        func savedSubtitleStyleUserSettings() -> SubtitleStyleSettings {
            subtitleStyleUserSettingsStore.load(defaultSettings: .desktopDefault)
        }
    
        func saveSubtitleStyleUserSettings(_ settings: SubtitleStyleSettings) {
            let normalized = settings.normalized
            do {
                try subtitleStyleUserSettingsStore.save(normalized)
                subtitleStyleSettings = normalized
                refreshSubtitleUnsavedChanges()
                statusMessage = AppUIStrings.subtitleStyleSavedMessage
                logAutomation(
                    "subtitle_style_user_settings_saved",
                    fields: [
                        "text_color": .string(normalized.textColorHex),
                        "border_color": .string(normalized.borderColorHex),
                        "shadow_color": .string(normalized.shadowColorHex),
                        "background_color": .string(normalized.backgroundColorHex),
                        "speaker_s1_color": .string(normalized.speakerS1ColorHex),
                        "speaker_s2_color": .string(normalized.speakerS2ColorHex),
                        "speaker_s3_color": .string(normalized.speakerS3ColorHex),
                        "speaker_s4_color": .string(normalized.speakerS4ColorHex),
                        "status": .string("ok")
                    ]
                )
            } catch {
                statusMessage = AppUIStrings.subtitleStyleSaveFailed(error.localizedDescription)
                logAutomation(
                    "subtitle_style_user_settings_save_failed",
                    fields: [
                        "reason": .string(error.localizedDescription),
                        "status": .string("error")
                    ]
                )
            }
        }
    
        /// Long-press scissors mode switch. Reads the CURRENT model settings
        /// at call time: routing the toggle through view-captured snapshots
        /// let a stale copy flip the mode straight back (device jsonl:
        /// playhead_slice_action=subtitle, then =clip 3s later with no user
        /// input on that row).
        func togglePlayheadSliceAction() {
            applyEditorInterfaceSettings(
                editorInterfaceSettings.updatingPlayheadSliceAction(
                    editorInterfaceSettings.playheadSliceAction.toggled
                )
            )
        }

        func applyEditorInterfaceSettings(_ settings: EditorInterfaceSettings) {
            let normalized = settings.normalized
            guard editorInterfaceSettings != normalized else { return }
            let previousVADEnabled = editorInterfaceSettings.waveformVADEnabled
            let previousVADNoiseSuppressionEnabled = editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            let previousVADSettings = editorInterfaceSettings.effectiveWaveformVADSettings
            editorInterfaceSettings = normalized
            if loadedAISSProjectURL == nil && !isVideoLoaded {
                editorInterfaceSettingsStore.save(normalized)
            }
            refreshProjectUserSettingsUnsavedChanges()
            if previousVADEnabled != normalized.waveformVADEnabled
                || previousVADNoiseSuppressionEnabled != normalized.waveformVADNoiseSuppressionEnabled
                || (
                    normalized.waveformVADEnabled
                    && previousVADSettings != normalized.effectiveWaveformVADSettings
                ) {
                reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
            }
            statusMessage = AppUIStrings.settingsAppliedMessage
            logAutomation(
                "editor_settings_updated",
                fields: [
                    "playhead_slice_action": .string(normalized.playheadSliceAction.rawValue),
                    "invert_trackpad_direction": .bool(normalized.invertsTrackpadDirection),
                    "trackpad_horizontal_sensitivity_step": .double(normalized.trackpadHorizontalSensitivityStep),
                    "trackpad_horizontal_sensitivity_multiplier": .double(
                        Double(normalized.trackpadHorizontalSensitivityMultiplier)
                    ),
                    "trackpad_tool_column_side": .string(normalized.trackpadToolColumnSide.rawValue),
                    "playback_widget_position": .string(normalized.playbackWidgetPosition.rawValue),
                    "text_size_step": .int(normalized.textSizeStep),
                    "text_scale_factor": .double(Double(normalized.textScaleFactor)),
                    "recording_quality": .string(normalized.recordingQuality.rawValue),
                    "recording_format": .string(normalized.recordingFormat.rawValue),
                    "voice_input_microphone_gain_db": .double(normalized.voiceInputMicrophoneGainDecibels),
                    "video_export_format": .string(normalized.videoExportFormat.rawValue),
                    "subtitle_save_format": .string(normalized.subtitleSaveFormat.rawValue),
                    "waveform_floor_percent": .int(normalized.waveformFloorPercent),
                    "waveform_height_percent": .int(normalized.waveformHeightPercent),
                    "waveform_vad_enabled": .bool(normalized.waveformVADEnabled),
                    "waveform_vad_noise_suppression_enabled": .bool(normalized.waveformVADNoiseSuppressionEnabled),
                    "waveform_vad_preset_level": .int(normalized.waveformVADPresetLevel),
                    "silence_removal_threshold_sec": .double(normalized.silenceRemovalThreshold),
                    "voice_input_locale_identifier": .string(
                        normalized.voiceInputLocaleIdentifier ?? AppUIStrings.settingsVoiceInputLanguageAutomaticTitle
                    ),
                    "status": .string("ok")
                ]
            )
        }

        func updateClipAnalysisPrecisionStep(_ step: Int) {
            let normalized = min(10, max(-10, step))
            guard clipAnalysisPrecisionStep != normalized else { return }
            clipAnalysisPrecisionStep = normalized
            if loadedAISSProjectURL == nil && !isVideoLoaded {
                ClipAnalysisSettingsStore.savePrecisionStep(normalized)
            }
            refreshProjectUserSettingsUnsavedChanges()
        }

        func updateAutoCutBoundaryDuringVADEnabled(_ enabled: Bool) {
            guard autoCutBoundaryDuringVADEnabled != enabled else { return }
            autoCutBoundaryDuringVADEnabled = enabled
            if loadedAISSProjectURL == nil && !isVideoLoaded {
                ClipAnalysisSettingsStore.saveAutoCutEnabled(enabled)
            }
            refreshProjectUserSettingsUnsavedChanges()
        }

        func updateSubtitleAutoSnapToCutEnabled(_ enabled: Bool) {
            guard subtitleAutoSnapToCutEnabled != enabled else { return }
            subtitleAutoSnapToCutEnabled = enabled
            if loadedAISSProjectURL == nil && !isVideoLoaded {
                ClipAnalysisSettingsStore.saveSubtitleAutoSnapEnabled(enabled)
            }
            refreshProjectUserSettingsUnsavedChanges()
        }

        func applyDefaultProjectUserSettingsForProjectOpen() {
            subtitleStyleSettings = subtitleStyleUserSettingsStore
                .load(defaultSettings: .desktopDefault)
                .normalized
            editorInterfaceSettings = editorInterfaceUserSettingsStore
                .load(defaultSettings: EditorInterfaceSettings())
                .normalized
            videoCanvasDisplaySettings = .default
            clipAnalysisPrecisionStep = ClipAnalysisSettingsStore.loadPrecisionStep()
            autoCutBoundaryDuringVADEnabled = ClipAnalysisSettingsStore.loadAutoCutEnabled()
            subtitleAutoSnapToCutEnabled =
                ClipAnalysisSettingsStore.loadSubtitleAutoSnapEnabled()
        }
    

        func loadEditorInterfaceUserSettingsFromSavedDefault() {
            let previousVADEnabled = editorInterfaceSettings.waveformVADEnabled
            let previousVADNoiseSuppressionEnabled = editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            let previousVADSettings = editorInterfaceSettings.effectiveWaveformVADSettings
            let normalized = editorInterfaceUserSettingsStore
                .load(defaultSettings: editorInterfaceSettings)
                .normalized
            editorInterfaceSettings = normalized
            editorInterfaceSettingsStore.save(normalized)
            if previousVADEnabled != normalized.waveformVADEnabled
                || previousVADNoiseSuppressionEnabled != normalized.waveformVADNoiseSuppressionEnabled
                || (
                    normalized.waveformVADEnabled
                    && previousVADSettings != normalized.effectiveWaveformVADSettings
                ) {
                reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
            }
            statusMessage = AppUIStrings.settingsDefaultLoadedMessage
            logAutomation(
                "editor_settings_user_default_loaded",
                fields: editorInterfaceSettingsAutomationFields(for: normalized, status: "ok")
            )
        }
    
        func refreshEditorInterfaceUserSettingsForSettingsEntry() {
            guard let saved = editorInterfaceUserSettingsStore.loadSavedSettings(),
                  saved != editorInterfaceSettings else {
                return
            }
            let previousVADEnabled = editorInterfaceSettings.waveformVADEnabled
            let previousVADNoiseSuppressionEnabled = editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            let previousVADSettings = editorInterfaceSettings.effectiveWaveformVADSettings
            let normalized = saved.normalized
            editorInterfaceSettings = normalized
            editorInterfaceSettingsStore.save(normalized)
            if previousVADEnabled != normalized.waveformVADEnabled
                || previousVADNoiseSuppressionEnabled != normalized.waveformVADNoiseSuppressionEnabled
                || (
                    normalized.waveformVADEnabled
                    && previousVADSettings != normalized.effectiveWaveformVADSettings
                ) {
                reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
            }
            logAutomation(
                "editor_settings_user_default_applied_on_entry",
                fields: editorInterfaceSettingsAutomationFields(for: normalized, status: "ok")
            )
        }
    
        func saveEditorInterfaceUserSettings(_ settings: EditorInterfaceSettings) {
            let normalized = settings.normalized
            do {
                try editorInterfaceUserSettingsStore.save(normalized)
                editorInterfaceSettings = normalized
                editorInterfaceSettingsStore.save(normalized)
                statusMessage = AppUIStrings.settingsSavedMessage
                logAutomation(
                    "editor_settings_user_default_saved",
                    fields: editorInterfaceSettingsAutomationFields(for: normalized, status: "ok")
                )
            } catch {
                statusMessage = AppUIStrings.settingsSaveFailed(error.localizedDescription)
                logAutomation(
                    "editor_settings_user_default_save_failed",
                    fields: [
                        "reason": .string(error.localizedDescription),
                        "status": .string("error")
                    ]
                )
            }
        }
    
        func editorInterfaceSettingsAutomationFields(
            for settings: EditorInterfaceSettings,
            status: String
        ) -> [String: AutomationLogValue] {
            let normalized = settings.normalized
            return [
                "invert_trackpad_direction": .bool(normalized.invertsTrackpadDirection),
                "trackpad_horizontal_sensitivity_step": .double(normalized.trackpadHorizontalSensitivityStep),
                "trackpad_horizontal_sensitivity_multiplier": .double(
                    Double(normalized.trackpadHorizontalSensitivityMultiplier)
                ),
                "trackpad_tool_column_side": .string(normalized.trackpadToolColumnSide.rawValue),
                "playback_widget_position": .string(normalized.playbackWidgetPosition.rawValue),
                "text_size_step": .int(normalized.textSizeStep),
                "text_scale_factor": .double(Double(normalized.textScaleFactor)),
                "recording_quality": .string(normalized.recordingQuality.rawValue),
                "recording_format": .string(normalized.recordingFormat.rawValue),
                "voice_input_microphone_gain_db": .double(normalized.voiceInputMicrophoneGainDecibels),
                "video_export_format": .string(normalized.videoExportFormat.rawValue),
                "subtitle_save_format": .string(normalized.subtitleSaveFormat.rawValue),
                "waveform_floor_percent": .int(normalized.waveformFloorPercent),
                "waveform_height_percent": .int(normalized.waveformHeightPercent),
                "waveform_vad_enabled": .bool(normalized.waveformVADEnabled),
                "waveform_vad_noise_suppression_enabled": .bool(normalized.waveformVADNoiseSuppressionEnabled),
                "waveform_vad_preset_level": .int(normalized.waveformVADPresetLevel),
                "silence_removal_threshold_sec": .double(normalized.silenceRemovalThreshold),
                "voice_input_locale_identifier": .string(
                    normalized.voiceInputLocaleIdentifier ?? AppUIStrings.settingsVoiceInputLanguageAutomaticTitle
                ),
                "status": .string(status)
            ]
        }
    

}
