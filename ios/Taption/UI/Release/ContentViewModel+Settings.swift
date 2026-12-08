import Foundation
import Combine
import AVFoundation
import Photos

// MARK: - Extension
extension ContentViewModel {
        /// Publishes a continuous canvas-control preview without adding an
        /// undo entry or scheduling an autosave for every input sample. The
        /// first value is retained until the matching release commit.
        func previewVideoCanvasDisplaySettings(_ settings: VideoCanvasDisplaySettings) {
            guard settings != videoCanvasDisplaySettings else { return }
            if pendingVideoCanvasDisplaySettingsUndoBefore == nil {
                pendingVideoCanvasDisplaySettingsUndoBefore = videoCanvasDisplaySettings
            }
            videoCanvasDisplaySettings = settings
            refreshVideoCanvasDisplaySettingsUnsavedChanges(scheduleAutosave: false)
        }

        /// Commits one complete menu-slider gesture. Discrete controls also
        /// use this seam when they have no pending preview baseline.
        func commitVideoCanvasDisplaySettingsFromMenu(_ settings: VideoCanvasDisplaySettings) {
            let before = pendingVideoCanvasDisplaySettingsUndoBefore
                ?? videoCanvasDisplaySettings
            pendingVideoCanvasDisplaySettingsUndoBefore = nil
            guard settings != before else { return }
            if settings != videoCanvasDisplaySettings {
                videoCanvasDisplaySettings = settings
            }
            registerVideoCanvasDisplaySettingsEdit(before: before, after: settings)
            refreshVideoCanvasDisplaySettingsUnsavedChanges()
        }

        func updateVideoCanvasDisplaySettings(_ settings: VideoCanvasDisplaySettings) {
            let before = pendingVideoCanvasDisplaySettingsUndoBefore
                ?? videoCanvasDisplaySettings
            guard settings != before else {
                pendingVideoCanvasDisplaySettingsUndoBefore = nil
                return
            }
            commitVideoCanvasDisplaySettingsFromMenu(settings)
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
                    "position_x_ratio": .double(settings.positionX),
                    "position_y_ratio": .double(settings.positionY),
                    "status": .string("ok")
                ]
            )
        }

        /// Adjust-gesture commits publish one settings/history/autosave
        /// transaction on release. Input previews stay local to the view, so
        /// no intermediate gesture sample reaches the document history.
        func commitVideoCanvasDisplaySettingsFromAdjustGesture(_ settings: VideoCanvasDisplaySettings) {
            let before = pendingVideoCanvasDisplaySettingsUndoBefore
                ?? videoCanvasDisplaySettings
            pendingVideoCanvasDisplaySettingsUndoBefore = nil
            guard settings != before else { return }
            if settings != videoCanvasDisplaySettings {
                videoCanvasDisplaySettings = settings
            }
            registerVideoCanvasDisplaySettingsEdit(before: before, after: settings)
            refreshVideoCanvasDisplaySettingsUnsavedChanges()
            logAutomation(
                "video_canvas_display_settings_updated",
                fields: [
                    "fit_method": .string(settings.fitMethod.rawValue),
                    "linked_scale": .double(settings.linkedScale),
                    "position_x_ratio": .double(settings.positionX),
                    "position_y_ratio": .double(settings.positionY),
                    "source": .string("adjust_gesture"),
                    "status": .string("ok")
                ]
            )
        }

        /// Mixed-source playback keeps the highest source FPS while the project
        /// canvas stays stable. Changing canvas size when Album appended a clip
        /// changed a 16:9 project into the new clip's 4:3 size and pushed the
        /// Taption subtitle overlay into the resulting bottom letterbox.
        func refreshTimelinePrimaryFPS(source: String) {
            let videoClips = nleTimelineClips.filter {
                $0.kind == .video || $0.timelineTrackType == "video"
            }
            let nextFPS = FrameClockSync.normalizeFPS(
                videoClips.map(\.fps).filter { $0 > 0 }.max() ?? nleTimelinePrimaryFPS
            )
            guard nextFPS != FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS) else { return }

            nleTimelinePrimaryFPS = nextFPS
            logAutomation(
                "nle_timeline_primary_fps_updated",
                fields: [
                    "source": .string(source),
                    "fps": .double(nextFPS),
                    "status": .string("ok")
                ]
            )
        }

        func applyVideoCanvasDisplaySettingsToAllClips(_ settings: VideoCanvasDisplaySettings) {
            commitVideoCanvasDisplaySettingsFromMenu(settings)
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
                    "position_x_ratio": .double(settings.positionX),
                    "position_y_ratio": .double(settings.positionY),
                    "clip_count": .int(max(1, nleTimelineClips.count)),
                    "status": .string("ok")
                ]
            )
        }

        func openHelp(topicID: String = "quick-start") {
            FinalierAnalytics.screen(.help)
            FinalierAnalytics.feature("help", "open", result: .ok, ["page": topicID])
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
            try? subtitleStyleUserSettingsStore.saveRecent(normalized)
            analyzeCurrentSpeakerAvatarPerformancesIfNeeded()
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

        @discardableResult
        func setKeyboardShortcutOverride(
            actionID: String,
            chord: SpecialButtonKeyChord?
        ) -> Bool {
            guard KeyboardShortcutCatalog.remappableActions.contains(where: { $0.id == actionID }) else {
                return false
            }
            var candidate = keyboardShortcutOverrides.filter { $0.actionID != actionID }
            if let chord {
                candidate.append(KeyboardShortcutCatalog.Override(actionID: actionID, chord: chord))
            }
            let projectChords = editorInterfaceSettings.specialButtonKeyBindings.map(\.chord)
            guard chord.map({ !projectChords.contains($0) }) ?? true else { return false }
            guard KeyboardShortcutCatalog.validationError(
                for: candidate
            ) == nil else { return false }
            do {
                try editorInterfaceUserSettingsStore.saveKeyboardShortcutOverrides(candidate)
                keyboardShortcutOverrides = KeyboardShortcutCatalog.normalized(candidate)
                return true
            } catch {
                return false
            }
        }

        @discardableResult
        func resetKeyboardShortcutOverrides() -> Bool {
            do {
                try editorInterfaceUserSettingsStore.resetKeyboardShortcutOverrides()
                keyboardShortcutOverrides = []
                return true
            } catch {
                return false
            }
        }

        func applyEditorInterfaceSettings(_ settings: EditorInterfaceSettings) {
            let normalized = settings.normalized
            // Diff against the persisted baseline, not a previewed draft, so a
            // Save after live preview still persists and runs its side effects.
            let previous = editorInterfaceSettingsPreviewBaseline ?? editorInterfaceSettings
            editorInterfaceSettingsPreviewBaseline = nil
            guard previous != normalized || editorInterfaceSettings != normalized else { return }
            FinalierAnalytics.feature("settings", "change")
            let settingsSurface = isHomeScreen ? "home" : "editor"
            let autoCaptionFeatureGatesChanged =
                previous.autoCaptionEnabled != normalized.autoCaptionEnabled
                || previous.autoCaptionUsesLoRA != normalized.autoCaptionUsesLoRA
                || previous.autoCaptionUsesDL != normalized.autoCaptionUsesDL
                || previous.waveformVADEnabled != normalized.waveformVADEnabled
                || previous.clipAnalysisEnabled != normalized.clipAnalysisEnabled
                || previous.speakerRecognitionEnabled
                    != normalized.speakerRecognitionEnabled
                || previous.speakerRecognitionMaximumSpeakerCount
                    != normalized.speakerRecognitionMaximumSpeakerCount
            let previousVADEnabled = previous.waveformVADEnabled
            let previousVADNoiseSuppressionEnabled = previous.waveformVADNoiseSuppressionEnabled
            let previousVADSettings = previous.effectiveWaveformVADSettings
            let previouslyShowingVAD = previous.showsVADRegions
            editorInterfaceSettings = normalized
            if autoCaptionFeatureGatesChanged {
                clearCombinedAutoCaptionMenuRunSummary(reason: "feature_gates_changed")
            }
            editorInterfaceSettingsStore.save(normalized)
            refreshProjectUserSettingsUnsavedChanges()
            let vadSettingsChanged = previousVADEnabled != normalized.waveformVADEnabled
                || previousVADNoiseSuppressionEnabled != normalized.waveformVADNoiseSuppressionEnabled
                || (
                    normalized.waveformVADEnabled
                    && previousVADSettings != normalized.effectiveWaveformVADSettings
                )
            if vadSettingsChanged {
                reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
            }
            if normalized.showsVADRegions && (!previouslyShowingVAD || vadSettingsChanged) {
                ensureVADDisplayAnalysisIfNeeded(
                    reason: "display_settings_enabled",
                    ignoresSavedResult: vadSettingsChanged,
                    retriesCancelled: !previouslyShowingVAD
                )
            }
            statusMessage = AppUIStrings.settingsAppliedMessage
            var fields = editorInterfaceSettingsAutomationFields(
                for: normalized,
                status: "ok"
            )
            fields["source"] = .string("live_apply")
            fields["surface"] = .string(settingsSurface)
            logAutomation(
                "editor_settings_updated",
                fields: fields
            )
        }

        func previewEditorInterfaceSettings(_ settings: EditorInterfaceSettings) {
            let normalized = settings.normalized
            guard editorInterfaceSettings != normalized else { return }
            if editorInterfaceSettingsPreviewBaseline == nil {
                editorInterfaceSettingsPreviewBaseline = editorInterfaceSettings
            }
            editorInterfaceSettings = normalized
            // Returning to the persisted value (Cancel) ends the preview.
            if editorInterfaceSettingsPreviewBaseline == normalized {
                editorInterfaceSettingsPreviewBaseline = nil
            }
        }

        func commitPreviewedEditorInterfaceSettings(_ settings: EditorInterfaceSettings) {
            let normalized = settings.normalized
            guard normalized.accentTheme == .custom,
                  let customTheme = normalized.customTheme else { return }
            do {
                try editorInterfaceUserSettingsStore.saveCustomTheme(customTheme)
            } catch {
                statusMessage = AppUIStrings.settingsSaveFailed(error.localizedDescription)
                return
            }
            editorInterfaceSettingsPreviewBaseline = nil
            editorInterfaceSettings = normalized
            editorInterfaceSettingsStore.save(normalized)
            refreshProjectUserSettingsUnsavedChanges()
            statusMessage = AppUIStrings.settingsAppliedMessage
            var fields = editorInterfaceSettingsAutomationFields(for: normalized, status: "ok")
            fields["source"] = .string("custom_theme_apply")
            logAutomation("editor_settings_updated", fields: fields)
        }

        func updateClipAnalysisPrecisionStep(_ step: Int) {
            let normalized = min(10, max(-10, step))
            guard clipAnalysisPrecisionStep != normalized else { return }
            clipAnalysisPrecisionStep = normalized
            ClipAnalysisSettingsStore.savePrecisionStep(normalized, defaults: autoCaptionPreferenceDefaults)
            refreshProjectUserSettingsUnsavedChanges()
        }

        func updateAutoCutBoundaryDuringVADEnabled(_ enabled: Bool) {
            guard autoCutBoundaryDuringVADEnabled != enabled else { return }
            autoCutBoundaryDuringVADEnabled = enabled
            ClipAnalysisSettingsStore.saveAutoCutEnabled(enabled, defaults: autoCaptionPreferenceDefaults)
            refreshProjectUserSettingsUnsavedChanges()
        }

        func updateSilenceCutSplitEnabled(_ enabled: Bool) {
            guard silenceCutSplitEnabled != enabled || (!enabled && silenceCutAutoDeleteEnabled) else {
                return
            }
            silenceCutSplitEnabled = enabled
            if !enabled { silenceCutAutoDeleteEnabled = false }
            ClipAnalysisSettingsStore.saveSilenceCutSplitEnabled(enabled, defaults: autoCaptionPreferenceDefaults)
            refreshProjectUserSettingsUnsavedChanges()
            logAutomation("silence_cut_settings_changed", fields: [
                "split_enabled": .bool(silenceCutSplitEnabled),
                "auto_delete_enabled": .bool(silenceCutAutoDeleteEnabled)
            ])
        }

        func updateSilenceCutAutoDeleteEnabled(_ enabled: Bool) {
            guard silenceCutAutoDeleteEnabled != enabled else { return }
            silenceCutAutoDeleteEnabled = enabled
            if enabled { silenceCutSplitEnabled = true }
            ClipAnalysisSettingsStore.saveSilenceCutAutoDeleteEnabled(enabled, defaults: autoCaptionPreferenceDefaults)
            refreshProjectUserSettingsUnsavedChanges()
            logAutomation("silence_cut_settings_changed", fields: [
                "split_enabled": .bool(silenceCutSplitEnabled),
                "auto_delete_enabled": .bool(silenceCutAutoDeleteEnabled)
            ])
        }

        func updateSilenceCutMinimumSeconds(_ seconds: Double) {
            let normalized = SilenceCutFramePolicy.normalizedMinimumSilenceSeconds(seconds)
            guard silenceCutMinimumSeconds != normalized else { return }
            silenceCutMinimumSeconds = normalized
            ClipAnalysisSettingsStore.saveSilenceCutMinimumSeconds(normalized, defaults: autoCaptionPreferenceDefaults)
            refreshProjectUserSettingsUnsavedChanges()
            logAutomation("silence_cut_settings_changed", fields: [
                "minimum_silence_seconds": .double(normalized)
            ])
        }

        func updateSilenceCutSpeechGuardSeconds(_ seconds: Double) {
            let normalized = SilenceCutFramePolicy.normalizedSpeechGuardSeconds(seconds)
            guard silenceCutSpeechGuardSeconds != normalized else { return }
            silenceCutSpeechGuardSeconds = normalized
            ClipAnalysisSettingsStore.saveSilenceCutSpeechGuardSeconds(normalized, defaults: autoCaptionPreferenceDefaults)
            refreshProjectUserSettingsUnsavedChanges()
            logAutomation("silence_cut_settings_changed", fields: [
                "speech_guard_seconds": .double(normalized)
            ])
        }

        /// Auto Caption 컷·공백 정렬 switch. Unlike the clip-analysis pair this is
        /// a menu preference rather than project state, so it persists
        /// immediately and survives relaunch with or without an open project.
        func updateAutoCaptionAlignsCutsAndGapsOnStart(_ enabled: Bool) {
            guard autoCaptionAlignsCutsAndGapsOnStart != enabled else { return }
            autoCaptionAlignsCutsAndGapsOnStart = enabled
            AutoCaptionSettingsStore.saveCutGapAlignmentEnabled(enabled, defaults: autoCaptionPreferenceDefaults)
            logAutomation(
                "auto_caption_cut_gap_alignment_switch_changed",
                fields: [
                    "enabled": .bool(enabled),
                    "applied_at": .string("auto_caption_start"),
                    "status": .string("ok")
                ]
            )
        }

        func updateSubtitleAutoSnapToCutEnabled(_ enabled: Bool) {
            guard subtitleAutoSnapToCutEnabled != enabled else { return }
            subtitleAutoSnapToCutEnabled = enabled
            ClipAnalysisSettingsStore.saveSubtitleAutoSnapEnabled(enabled, defaults: autoCaptionPreferenceDefaults)
            refreshProjectUserSettingsUnsavedChanges()
            logAutomation("subtitle_auto_snap_switch_changed", fields: [
                "enabled": .bool(enabled),
                "status": .string("ok")
            ])
            if enabled {
                alignCurrentSubtitlesToExistingCutsAfterEnablingAutoSnap()
            }
        }

        func applyDefaultProjectUserSettingsForProjectOpen() {
            subtitleStyleSettings = subtitleStyleUserSettingsStore
                .load(defaultSettings: .desktopDefault)
                .normalized
            // The newest saved values seed a new project. Opening an existing
            // project replaces them with that project's complete snapshot.
            videoCanvasDisplaySettings = TaptionFactoryDefaults.current.videoCanvasDisplay
            clipAnalysisPrecisionStep = ClipAnalysisSettingsStore.loadPrecisionStep(defaults: autoCaptionPreferenceDefaults)
            autoCutBoundaryDuringVADEnabled = ClipAnalysisSettingsStore.loadAutoCutEnabled(defaults: autoCaptionPreferenceDefaults)
            silenceCutSplitEnabled = ClipAnalysisSettingsStore.loadSilenceCutSplitEnabled(defaults: autoCaptionPreferenceDefaults)
            silenceCutAutoDeleteEnabled = ClipAnalysisSettingsStore.loadSilenceCutAutoDeleteEnabled(defaults: autoCaptionPreferenceDefaults)
            silenceCutMinimumSeconds = ClipAnalysisSettingsStore.loadSilenceCutMinimumSeconds(defaults: autoCaptionPreferenceDefaults)
            silenceCutSpeechGuardSeconds = ClipAnalysisSettingsStore.loadSilenceCutSpeechGuardSeconds(defaults: autoCaptionPreferenceDefaults)
            subtitleAutoSnapToCutEnabled =
                ClipAnalysisSettingsStore.loadSubtitleAutoSnapEnabled(defaults: autoCaptionPreferenceDefaults)
        }

        func resetAllSettingsToFactoryDefaults() {
            editorInterfaceSettingsPreviewBaseline = nil
            let defaults = TaptionFactoryDefaults.current
            try? editorInterfaceUserSettingsStore.removeSavedSettings()
            try? subtitleStyleUserSettingsStore.resetToFactory()
            editorInterfaceSettingsStore.save(defaults.editorInterface)
            ClipAnalysisSettingsStore.savePrecisionStep(defaults.clipAnalysisPrecisionStep, defaults: autoCaptionPreferenceDefaults)
            ClipAnalysisSettingsStore.saveAutoCutEnabled(defaults.autoCutBoundaryDuringVADEnabled, defaults: autoCaptionPreferenceDefaults)
            ClipAnalysisSettingsStore.saveSilenceCutSplitEnabled(false, defaults: autoCaptionPreferenceDefaults)
            ClipAnalysisSettingsStore.saveSilenceCutMinimumSeconds(
                SilenceCutFramePolicy.defaultMinimumSilenceSeconds,
                defaults: autoCaptionPreferenceDefaults
            )
            ClipAnalysisSettingsStore.saveSilenceCutSpeechGuardSeconds(
                SilenceCutFramePolicy.defaultSpeechGuardSeconds,
                defaults: autoCaptionPreferenceDefaults
            )
            ClipAnalysisSettingsStore.saveSubtitleAutoSnapEnabled(defaults.subtitleAutoSnapToCutEnabled, defaults: autoCaptionPreferenceDefaults)
            AutoCaptionSettingsStore.saveCutGapAlignmentEnabled(defaults.autoCaptionAlignsCutsAndGapsOnStart, defaults: autoCaptionPreferenceDefaults)
            AutoCaptionSettingsStore.resetTranslationDefaults(defaults: autoCaptionPreferenceDefaults)
            TrackpadPreciseScrubRatePolicy.setConfiguredRate(CGFloat(defaults.trackpadDetailSearchRate))
            SpeakerDiarizationEngineSelectionStore.saveSelectedEngine(
                SpeakerDiarizationEngineID.normalized(defaults.speakerDiarizationEngineID)
                    ?? .fallback
            )
            subtitleStyleSettings = defaults.subtitleStyle.normalized
            videoCanvasDisplaySettings = defaults.videoCanvasDisplay
            clipAnalysisPrecisionStep = defaults.clipAnalysisPrecisionStep
            autoCutBoundaryDuringVADEnabled = defaults.autoCutBoundaryDuringVADEnabled
            silenceCutSplitEnabled = false
            silenceCutAutoDeleteEnabled = false
            silenceCutMinimumSeconds = SilenceCutFramePolicy.defaultMinimumSilenceSeconds
            silenceCutSpeechGuardSeconds = SilenceCutFramePolicy.defaultSpeechGuardSeconds
            subtitleAutoSnapToCutEnabled = defaults.subtitleAutoSnapToCutEnabled
            autoCaptionAlignsCutsAndGapsOnStart = defaults.autoCaptionAlignsCutsAndGapsOnStart
            applyEditorInterfaceSettings(defaults.editorInterface)
            refreshSubtitleUnsavedChanges()
        }
    

        func loadEditorInterfaceUserSettingsFromSavedDefault() {
            // Loading a saved default is itself a persisted commit; drop any
            // preview baseline so a later Save diffs against the loaded value.
            editorInterfaceSettingsPreviewBaseline = nil
            let previousVADEnabled = editorInterfaceSettings.waveformVADEnabled
            let previousVADNoiseSuppressionEnabled = editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
            let previousVADSettings = editorInterfaceSettings.effectiveWaveformVADSettings
            let previouslyShowingVAD = editorInterfaceSettings.showsVADRegions
            let normalized = editorInterfaceUserSettingsStore
                .load(defaultSettings: editorInterfaceSettings)
                .normalized
            editorInterfaceSettings = normalized
            editorInterfaceSettingsStore.save(normalized)
            let vadSettingsChanged = previousVADEnabled != normalized.waveformVADEnabled
                || previousVADNoiseSuppressionEnabled != normalized.waveformVADNoiseSuppressionEnabled
                || (
                    normalized.waveformVADEnabled
                    && previousVADSettings != normalized.effectiveWaveformVADSettings
                )
            if vadSettingsChanged {
                reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
            }
            if normalized.showsVADRegions && (!previouslyShowingVAD || vadSettingsChanged) {
                ensureVADDisplayAnalysisIfNeeded(
                    reason: "display_user_default_loaded",
                    ignoresSavedResult: vadSettingsChanged,
                    retriesCancelled: !previouslyShowingVAD
                )
            }
            statusMessage = AppUIStrings.settingsDefaultLoadedMessage
            logAutomation(
                "editor_settings_user_default_loaded",
                fields: editorInterfaceSettingsAutomationFields(for: normalized, status: "ok")
            )
        }
    
        @discardableResult
        func saveEditorInterfaceUserSettings(
            _ settings: EditorInterfaceSettings
        ) -> Bool {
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
                return true
            } catch {
                statusMessage = AppUIStrings.settingsSaveFailed(error.localizedDescription)
                logAutomation(
                    "editor_settings_user_default_save_failed",
                    fields: [
                        "reason": .string(error.localizedDescription),
                        "status": .string("error")
                    ]
                )
                return false
            }
        }

        @discardableResult
        func saveAutoCaptionMenuUserSettings(
            _ settings: EditorInterfaceSettings,
            precisionStep: Int,
            subtitleAutoSnapEnabled: Bool,
            report: AutoCaptionMenuSaveReport? = nil
        ) -> Bool {
            guard saveEditorInterfaceUserSettings(settings) else {
                logAutomation(
                    "auto_caption_menu_user_default_saved",
                    fields: [
                        "clip_analysis_precision_step": .int(
                            ClipAnalysisSettingsStore.clampedPrecisionStep(precisionStep)
                        ),
                        "subtitle_auto_snap_enabled": .bool(subtitleAutoSnapEnabled),
                        "status": .string("error"),
                        "reason": .string("editor_settings_save_failed")
                    ]
                )
                return false
            }
            if !isBatchCaptionQueueWorker {
                AutoCaptionSettingsStore.saveRecognitionSelectionDefaults(
                    modelSelectionOrder: whisperRecognitionMenuState.modelSelectionOrder,
                    usesFullSTT2Comparison: whisperRecognitionMenuState.usesFullSTT2Comparison,
                    defaults: autoCaptionPreferenceDefaults
                )
            }
            ClipAnalysisSettingsStore.savePrecisionStep(precisionStep, defaults: autoCaptionPreferenceDefaults)
            ClipAnalysisSettingsStore.saveSubtitleAutoSnapEnabled(subtitleAutoSnapEnabled, defaults: autoCaptionPreferenceDefaults)
            ClipAnalysisSettingsStore.saveAutoCutEnabled(autoCutBoundaryDuringVADEnabled, defaults: autoCaptionPreferenceDefaults)
            ClipAnalysisSettingsStore.saveSilenceCutSplitEnabled(silenceCutSplitEnabled, defaults: autoCaptionPreferenceDefaults)
            ClipAnalysisSettingsStore.saveSilenceCutAutoDeleteEnabled(silenceCutAutoDeleteEnabled, defaults: autoCaptionPreferenceDefaults)
            ClipAnalysisSettingsStore.saveSilenceCutMinimumSeconds(silenceCutMinimumSeconds, defaults: autoCaptionPreferenceDefaults)
            ClipAnalysisSettingsStore.saveSilenceCutSpeechGuardSeconds(silenceCutSpeechGuardSeconds, defaults: autoCaptionPreferenceDefaults)
            AutoCaptionSettingsStore.saveCutGapAlignmentEnabled(autoCaptionAlignsCutsAndGapsOnStart, defaults: autoCaptionPreferenceDefaults)
            AutoCaptionSettingsStore.saveTranslationDefaults(subtitleTranslationState, defaults: autoCaptionPreferenceDefaults)
            for change in report?.changes ?? [] {
                logAutomation("auto_caption_menu_setting_changed", fields: [
                    "setting": .string(change.key), "title": .string(change.title),
                    "before": .string(change.before), "after": .string(change.after)
                ])
            }
            statusMessage = report?.message ?? AppUIStrings.autoCaptionSettingsNoChangesMessage
            // A second unchanged Save still emits a visible log event even
            // when the published status string is identical to the last one.
            EditorStatusEventCenter.post(statusMessage)
            // QSET019: synchronous delivery lets a visible caption queue adopt
            // these settings as its snapshot before this Save returns.
            if !isBatchCaptionQueueWorker {
                NotificationCenter.default.post(name: .taptionAutoCaptionMenuSettingsSaved, object: self)
            }
            logAutomation(
                "auto_caption_menu_user_default_saved",
                fields: [
                    "clip_analysis_precision_step": .int(
                        ClipAnalysisSettingsStore.clampedPrecisionStep(precisionStep)
                    ),
                    "subtitle_auto_snap_enabled": .bool(subtitleAutoSnapEnabled),
                    "changed_count": .int(report?.changes.count ?? 0),
                    "changed_keys": .string(report?.changes.map(\.key).joined(separator: ",") ?? ""),
                    "comparison_basis": .string("menu_open_or_last_successful_save"),
                    "status": .string("ok")
                ]
            )
            return true
        }
    
        func editorInterfaceSettingsAutomationFields(
            for settings: EditorInterfaceSettings,
            status: String
        ) -> [String: AutomationLogValue] {
            let normalized = settings.normalized
            return [
                "accent_theme": .string(normalized.accentTheme.rawValue),
                "white_mode_enabled": .bool(normalized.whiteModeEnabled),
                "invert_trackpad_direction": .bool(normalized.invertsTrackpadDirection),
                "trackpad_horizontal_sensitivity_step": .double(normalized.trackpadHorizontalSensitivityStep),
                "trackpad_horizontal_sensitivity_multiplier": .double(
                    Double(normalized.trackpadHorizontalSensitivityMultiplier)
                ),
                "trackpad_tool_column_side": .string(normalized.trackpadToolColumnSide.rawValue),
                "playback_widget_position": .string(normalized.playbackWidgetPosition.rawValue),
                "portrait_keyboard_position": .string(
                    normalized.portraitKeyboardPosition.rawValue
                ),
                "zoom_window_duration_seconds": .double(
                    normalized.zoomWindowDurationSeconds
                ),
                "text_size_step": .int(normalized.textSizeStep),
                "text_scale_factor": .double(Double(normalized.textScaleFactor)),
                "recording_quality": .string(normalized.recordingQuality.rawValue),
                "recording_format": .string(normalized.recordingFormat.rawValue),
                "voice_input_microphone_gain_db": .double(normalized.voiceInputMicrophoneGainDecibels),
                "video_export_format": .string(normalized.videoExportFormat.rawValue),
                "subtitle_save_format": .string(normalized.subtitleSaveFormat.rawValue),
                "shows_time_frame_widget": .bool(
                    normalized.showsTimeFrameWidget
                ),
                "time_frame_widget_location": .string(
                    normalized.timeFrameWidgetLocation.rawValue
                ),
                "shows_subtitle_preview_widget": .bool(
                    normalized.showsSubtitlePreviewWidget
                ),
                "shows_vad_regions": .bool(normalized.showsVADRegions),
                "auto_caption_enabled": .bool(normalized.autoCaptionEnabled),
                "auto_caption_uses_lora": .bool(normalized.autoCaptionUsesLoRA),
                "auto_caption_uses_dl": .bool(normalized.autoCaptionUsesDL),
                "waveform_floor_percent": .int(normalized.waveformFloorPercent),
                "waveform_height_percent": .int(normalized.waveformHeightPercent),
                "waveform_vad_enabled": .bool(normalized.waveformVADEnabled),
                "waveform_vad_noise_suppression_enabled": .bool(normalized.waveformVADNoiseSuppressionEnabled),
                "waveform_vad_preset_level": .int(normalized.waveformVADPresetLevel),
                "enable_magnet_snapping": .bool(
                    normalized.enableMagnetSnapping
                ),
                "magnet_snapping_strength_step": .int(
                    normalized.magnetSnappingStrengthStep
                ),
                "playhead_slice_action": .string(
                    normalized.playheadSliceAction.rawValue
                ),
                "shows_subtitle_start_time": .bool(
                    normalized.showsSubtitleStartTime
                ),
                "shows_subtitle_end_time": .bool(
                    normalized.showsSubtitleEndTime
                ),
                "subtitle_time_display_format": .string(
                    normalized.subtitleTimeDisplayFormat.rawValue
                ),
                "special_button_placement_count": .int(
                    normalized.specialButtonPlacements.count
                ),
                "special_button_placements": .string(
                    normalized.specialButtonPlacements
                        .map(\.rawValue)
                        .joined(separator: ",")
                ),
                "special_button_key_binding_count": .int(
                    normalized.specialButtonKeyBindings.count
                ),
                "special_button_key_bindings": .string(
                    normalized.specialButtonKeyBindings
                        .map {
                            "\($0.action.rawValue)=\($0.chord.displayString)"
                        }
                        .joined(separator: ",")
                ),
                "clip_analysis_enabled": .bool(normalized.clipAnalysisEnabled),
                "speaker_recognition_enabled": .bool(
                    normalized.speakerRecognitionEnabled
                ),
                "speaker_recognition_maximum_speaker_count": .int(
                    normalized.speakerRecognitionMaximumSpeakerCount
                ),
                "speaker_learning_enabled": .bool(
                    normalized.speakerLearningEnabled
                ),
                "silence_removal_threshold_sec": .double(normalized.silenceRemovalThreshold),
                "voice_input_locale_identifier": .string(
                    normalized.voiceInputLocaleIdentifier ?? AppUIStrings.settingsVoiceInputLanguageAutomaticTitle
                ),
                "status": .string(status)
            ]
        }
    

}

extension Notification.Name {
    /// Posted synchronously on the main actor by the editor model after a
    /// successful Auto Caption menu Save; `object` is that model (QSET019).
    static let taptionAutoCaptionMenuSettingsSaved = Notification.Name("TaptionAutoCaptionMenuSettingsSaved")
}
