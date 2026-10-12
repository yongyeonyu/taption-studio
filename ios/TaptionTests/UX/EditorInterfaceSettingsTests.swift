import Testing
import TaptionThemeKit
@testable import Taption

@MainActor
struct EditorInterfaceSettingsTests {
    @Test func vadDisplayDefaultsOffAndPersistsWithoutChangingAnalysisGate() throws {
        let defaults = EditorInterfaceSettings()
        #expect(!defaults.showsVADRegions)
        #expect(defaults.waveformVADEnabled)

        let visible = defaults.updatingShowsVADRegions(true)
        #expect(visible.showsVADRegions)
        #expect(visible.waveformVADEnabled)
        let decoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: JSONEncoder().encode(visible)
        )
        #expect(decoded.showsVADRegions)
        #expect(!decoded.updatingShowsVADRegions(false).showsVADRegions)

        let legacy = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: Data(#"{"waveformVADEnabled":true}"#.utf8)
        )
        #expect(!legacy.showsVADRegions)
    }

    @Test func touchWidgetHapticsDefaultOnAndPersistPerProject() throws {
        let defaults = EditorInterfaceSettings()
        #expect(defaults.trackpadHapticsEnabled)

        let disabled = defaults.updatingTrackpadHapticsEnabled(false)
        #expect(!disabled.trackpadHapticsEnabled)

        let data = try JSONEncoder().encode(disabled)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
        #expect(!decoded.trackpadHapticsEnabled)

        let legacy = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: Data(#"{"textSizeStep":-2}"#.utf8)
        )
        #expect(legacy.trackpadHapticsEnabled)
    }

    @Test func videoExportLoudnessNormalizationDefaultsOffAndPersistsTarget() throws {
        let defaults = EditorInterfaceSettings()
        #expect(!defaults.videoExportLoudnessNormalizationEnabled)
        #expect(defaults.videoExportTargetLUFS == -16)

        let settings = defaults
            .updatingVideoExportLoudnessNormalization(true)
            .updatingVideoExportTargetLUFS(-20.4)
        #expect(settings.videoExportTargetLUFS == -20)
        let decoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.videoExportLoudnessNormalizationEnabled)
        #expect(decoded.videoExportTargetLUFS == -20)
        #expect(EditorInterfaceSettings().updatingVideoExportTargetLUFS(-99).videoExportTargetLUFS == -24)
        #expect(EditorInterfaceSettings().updatingVideoExportTargetLUFS(99).videoExportTargetLUFS == -14)
    }

    @Test func subtitleEditLogDefaultsOnAndPersistsPerProject() throws {
        let defaults = EditorInterfaceSettings()
        #expect(defaults.showsSubtitleEditLog)

        let hidden = defaults.updatingShowsSubtitleEditLog(false)
        #expect(!hidden.showsSubtitleEditLog)

        let data = try JSONEncoder().encode(hidden)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
        #expect(!decoded.showsSubtitleEditLog)

        let legacy = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: Data(#"{"textSizeStep":-2}"#.utf8)
        )
        #expect(legacy.showsSubtitleEditLog)
    }

    @Test func timeFrameWidgetLocationIsExclusiveAndPersists() throws {
        let video = EditorInterfaceSettings()
            .updatingTimeFrameWidgetLocation(.videoWidget)
        #expect(video.showsTimeFrameWidget)
        #expect(video.timeFrameWidgetLocation == .videoWidget)

        let data = try JSONEncoder().encode(video)
        let decoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: data
        )
        #expect(decoded.timeFrameWidgetLocation == .videoWidget)

        let legacy = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: Data(#"{"showsTimeFrameWidget":false}"#.utf8)
        )
        #expect(legacy.timeFrameWidgetLocation == .playhead)
        #expect(legacy.showsTimeFrameWidget)
    }

    @Test func textSizeStepUsesNewDisplayedBaselineWhilePreservingStoredScale() {
        let defaultSettings = EditorInterfaceSettings()
        let currentMinusTwo = EditorInterfaceSettings(textSizeStep: -2)
        let large = EditorInterfaceSettings(textSizeStep: 99)
        let small = EditorInterfaceSettings(textSizeStep: -99)

        #expect(defaultSettings.textSizeStep == -4)
        #expect(defaultSettings.displayedTextSizeStep == -2)
        #expect(defaultSettings.textScaleFactor == 0.8)
        #expect(currentMinusTwo.displayedTextSizeStep == 0)
        #expect(large.textSizeStep == 4)
        #expect(small.textSizeStep == -7)
        #expect(large.displayedTextSizeStep == 5)
        #expect(small.displayedTextSizeStep == -5)
        #expect(large.textScaleFactor == 1.2)
        #expect(small.textScaleFactor == 0.65)
    }

    @Test func displayedTextSizeSteppingUsesMinusFiveThroughFiveRange() {
        let base = EditorInterfaceSettings()
        let minimum = base.updatingDisplayedTextSizeStep(-99)
        let maximum = base.updatingDisplayedTextSizeStep(99)
        let increased = base.steppingDisplayedTextSize(1)
        let decreased = base.steppingDisplayedTextSize(-1)

        #expect(minimum.displayedTextSizeStep == -5)
        #expect(minimum.textSizeStep == -7)
        #expect(maximum.displayedTextSizeStep == 5)
        #expect(maximum.textSizeStep == 3)
        #expect(increased.displayedTextSizeStep == -1)
        #expect(increased.textSizeStep == -3)
        #expect(decreased.displayedTextSizeStep == -3)
        #expect(decreased.textSizeStep == -5)
    }

    @Test func voiceInputTranscriptFontSizeFollowsEditorTextScale() {
        let base = EditorInterfaceSettings()
        let large = EditorInterfaceSettings(textSizeStep: 4)
        let small = EditorInterfaceSettings(textSizeStep: -4)

        #expect(abs(EditorTextScaleMetrics.voiceInputTranscriptFontSize(for: base) - 11.2) < 0.0001)
        #expect(abs(EditorTextScaleMetrics.voiceInputCompactTranscriptFontSize(for: base) - 9.6) < 0.0001)
        #expect(abs(EditorTextScaleMetrics.voiceInputTranscriptFontSize(for: large) - 16.8) < 0.0001)
        #expect(abs(EditorTextScaleMetrics.voiceInputCompactTranscriptFontSize(for: small) - 9.6) < 0.0001)
    }

    @Test func steppingHelpersPreserveNormalization() {
        let base = EditorInterfaceSettings()
        let increased = base.steppingDisplayedTextSize(1)
        let decreased = base.steppingDisplayedTextSize(-1)
        let liftedFloor = base.steppingWaveformFloor(9)
        let reducedHeight = base.steppingWaveformHeightScale(-9)
        let fasterTrackpad = base.steppingTrackpadHorizontalSensitivity(0.5)

        #expect(increased.displayedTextSizeStep == -1)
        #expect(decreased.displayedTextSizeStep == -3)
        #expect(base.toggledTrackpadDirection().invertsTrackpadDirection != base.invertsTrackpadDirection)
        #expect(fasterTrackpad.trackpadHorizontalSensitivityStep == 0.5)
        #expect(base.updatingTrackpadToolColumnSide(.left).trackpadToolColumnSide == .left)
        #expect(base.updatingPlaybackWidgetPosition(.topOfTouchpad).playbackWidgetPosition == .topOfTouchpad)
        #expect(base.updatingPortraitKeyboardPosition(.aboveTrackpad).portraitKeyboardPosition == .aboveTrackpad)
        #expect(base.toggledPortraitKeyboardPosition().portraitKeyboardPosition == .aboveTrackpad)
        #expect(!base.whiteModeEnabled)
        #expect(base.updatingVideoExportFormat(.mp4).videoExportFormat == .mp4)
        #expect(base.updatingSubtitleSaveFormat(.speakerColorTags).subtitleSaveFormat == .speakerColorTags)
        #expect(abs(liftedFloor.waveformFloor - EditorInterfaceSettings.maximumWaveformFloor) < 0.0001)
        #expect(abs(reducedHeight.waveformHeightScale - EditorInterfaceSettings.minimumWaveformHeightScale) < 0.0001)
    }

    @Test func legacyWhiteModeValuesDecodeToDisabledAndDoNotReencode() throws {
        let legacyData = try #require(
            #"{"whiteModeEnabled":true,"textSizeStep":2}"#.data(using: .utf8)
        )

        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: legacyData)
        let encoded = try JSONEncoder().encode(decoded)
        let jsonObject = try #require(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )

        #expect(!decoded.whiteModeEnabled)
        #expect(decoded.textSizeStep == 2)
        #expect(decoded.displayedTextSizeStep == 4)
        #expect(jsonObject["whiteModeEnabled"] == nil)
    }

    @Test func recordingSettingsDefaultToWAVHighMP4FiveDBAndPointTwoSecondSilenceThreshold() {
        let settings = EditorInterfaceSettings()

        #expect(settings.recordingQuality == .high)
        #expect(settings.recordingFormat == .wav)
        #expect(settings.voiceInputMicrophoneGainDecibels == 5)
        #expect(settings.videoExportFormat == .mp4)
        #expect(abs(settings.waveformFloor - 0.15) < 0.0001)
        #expect(settings.waveformHeightScale == 1)
        #expect(abs(settings.silenceRemovalThreshold - 0.2) < 0.0001)
    }

    @Test func voiceInputMicrophoneGainClampsRoundsAndPersists() throws {
        let quietBoost = EditorInterfaceSettings(voiceInputMicrophoneGainDecibels: 5.6)
        let tooQuiet = EditorInterfaceSettings(voiceInputMicrophoneGainDecibels: -99)
        let tooLoud = EditorInterfaceSettings(voiceInputMicrophoneGainDecibels: 99)
        let invalid = EditorInterfaceSettings(voiceInputMicrophoneGainDecibels: .nan)
        let stepped = EditorInterfaceSettings(voiceInputMicrophoneGainDecibels: 11)
            .steppingVoiceInputMicrophoneGain(3)
        let data = try JSONEncoder().encode(quietBoost)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(quietBoost.voiceInputMicrophoneGainDecibels == 6)
        #expect(tooQuiet.voiceInputMicrophoneGainDecibels == -12)
        #expect(tooLoud.voiceInputMicrophoneGainDecibels == 12)
        #expect(invalid.voiceInputMicrophoneGainDecibels == 5)
        #expect(stepped.voiceInputMicrophoneGainDecibels == 12)
        #expect(decoded.voiceInputMicrophoneGainDecibels == 6)
    }

    @Test func trackpadToolColumnSideDefaultsRightAndPersistsLeft() throws {
        let left = EditorInterfaceSettings(trackpadToolColumnSide: .left)
        let leftData = try JSONEncoder().encode(left)
        let leftDecoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: leftData)

        #expect(EditorInterfaceSettings().trackpadToolColumnSide == .right)
        #expect(left.trackpadToolColumnSide == .left)
        #expect(leftDecoded.trackpadToolColumnSide == .left)
    }

    @Test func zoomWindowDurationDefaultsEightAndClampsFiveThroughTwentySeconds() throws {
        let defaultSettings = EditorInterfaceSettings()
        let short = EditorInterfaceSettings(zoomWindowDurationSeconds: -1)
        let long = EditorInterfaceSettings(zoomWindowDurationSeconds: 99)
        let rounded = EditorInterfaceSettings(zoomWindowDurationSeconds: 12.6)
        let updated = defaultSettings.updatingZoomWindowDurationSeconds(19)
        let legacyDecoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try #require(#"{"textSizeStep":-2}"#.data(using: .utf8))
        )
        #expect(defaultSettings.zoomWindowDurationSeconds == 8)
        #expect(defaultSettings.zoomWindowDurationDisplayText == "8s")
        #expect(short.zoomWindowDurationSeconds == 5)
        #expect(long.zoomWindowDurationSeconds == 20)
        #expect(rounded.zoomWindowDurationSeconds == 13)
        #expect(updated.zoomWindowDurationSeconds == 19)
        #expect(legacyDecoded.zoomWindowDurationSeconds == 8)
    }

    @Test func playbackWidgetPositionDefaultsTopAndPersistsAllFivePositions() throws {
        let legacyDecoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try #require(#"{"textSizeStep":-2}"#.data(using: .utf8))
        )

        #expect(EditorInterfaceSettings().playbackWidgetPosition == .topOfTouchpad)
        #expect(legacyDecoded.playbackWidgetPosition == .topOfTouchpad)
        #expect(EditorInterfaceSettings.PlaybackWidgetPosition.allCases.count == 5)
        for position in EditorInterfaceSettings.PlaybackWidgetPosition.allCases {
            let settings = EditorInterfaceSettings(playbackWidgetPosition: position)
            let encoded = try JSONEncoder().encode(settings)
            let decoded = try JSONDecoder().decode(
                EditorInterfaceSettings.self,
                from: encoded
            )
            #expect(decoded.playbackWidgetPosition == position)
        }
        #expect(EditorInterfaceSettings.PlaybackWidgetPosition.topOfTouchpad.usesTopPlaybackLane)
        #expect(
            EditorInterfaceSettings.PlaybackWidgetPosition.topOfTouchpadHalfStepDown
                .usesTopPlaybackLane
        )
        #expect(
            !EditorInterfaceSettings.PlaybackWidgetPosition.bottomOfTouchpadFullStepUp
                .usesTopPlaybackLane
        )
        #expect(
            !EditorInterfaceSettings.PlaybackWidgetPosition.bottomOfTouchpadHalfStepUp
                .usesTopPlaybackLane
        )
        #expect(!EditorInterfaceSettings.PlaybackWidgetPosition.bottomOfTouchpad.usesTopPlaybackLane)
    }

    @Test func mainPlaybackWidgetProjectsLegacySlotsWithoutMutatingStoredPosition() {
        let legacyTop = EditorInterfaceSettings(
            playbackWidgetPosition: .topOfTouchpadHalfStepDown
        )
        let legacyBottom = EditorInterfaceSettings(
            playbackWidgetPosition: .bottomOfTouchpadHalfStepUp
        )

        #expect(legacyTop.mainPlaybackWidgetLocation == .top)
        #expect(legacyBottom.mainPlaybackWidgetLocation == .bottom)
        #expect(
            legacyBottom.updatingMainPlaybackWidgetLocation(.top).playbackWidgetPosition
                == .topOfTouchpad
        )
        #expect(
            legacyTop.updatingMainPlaybackWidgetLocation(.bottom).playbackWidgetPosition
                == .bottomOfTouchpad
        )
        #expect(legacyBottom.playbackWidgetPosition == .bottomOfTouchpadHalfStepUp)
    }

    @Test func portraitKeyboardPositionDefaultPersistsAndToggles() throws {
        let customized = EditorInterfaceSettings(
            portraitKeyboardPosition: .aboveTrackpad
        )
        let data = try JSONEncoder().encode(customized)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
        let legacyDecoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try #require(#"{"textSizeStep":-2}"#.data(using: .utf8))
        )

        #expect(EditorInterfaceSettings().portraitKeyboardPosition == .belowTrackpad)
        #expect(customized.toggledPortraitKeyboardPosition().portraitKeyboardPosition == .belowTrackpad)
        #expect(decoded.portraitKeyboardPosition == .aboveTrackpad)
        #expect(legacyDecoded.portraitKeyboardPosition == .belowTrackpad)
    }

    @Test func trackpadHorizontalSensitivityClampsPersistsAndKeepsZeroOneToOne() throws {
        let defaultSettings = EditorInterfaceSettings()
        let slow = EditorInterfaceSettings(trackpadHorizontalSensitivityStep: -99)
        let fast = EditorInterfaceSettings(trackpadHorizontalSensitivityStep: 99)
        let rounded = EditorInterfaceSettings(trackpadHorizontalSensitivityStep: 0.26)
        let data = try JSONEncoder().encode(
            EditorInterfaceSettings(trackpadHorizontalSensitivityStep: 7.5)
        )
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(defaultSettings.trackpadHorizontalSensitivityStep == 0)
        #expect(defaultSettings.trackpadHorizontalSensitivityMultiplier == 1)
        #expect(slow.trackpadHorizontalSensitivityStep == -32)
        #expect(abs(slow.trackpadHorizontalSensitivityMultiplier - 0.01) < 0.0001)
        #expect(fast.trackpadHorizontalSensitivityStep == 32)
        #expect(abs(fast.trackpadHorizontalSensitivityMultiplier - 10.0) < 0.0001)
        #expect(rounded.trackpadHorizontalSensitivityStep == 0.5)
        #expect(decoded.trackpadHorizontalSensitivityStep == 7.5)
    }

    @Test func trackpadHorizontalSensitivityUsesRequestedPiecewiseExponentialCheckpoints() {
        let checkpoints: [(Double, Double)] = [
            (-32, 0.01),
            (-16, 0.1),
            (-8, pow(10.0, -0.5)),
            (0, 1),
            (16, pow(10.0, 0.5)),
            (32, 10.0)
        ]

        for (step, multiplier) in checkpoints {
            #expect(
                abs(
                    EditorInterfaceSettings.trackpadHorizontalSensitivityMultiplier(for: step)
                        - multiplier
                ) < 0.0001
            )
        }
    }

    @Test func fastSearchMaximumRateClampsUpdatesPersistsAndDefaultsLegacyToSix() throws {
        let defaultSettings = EditorInterfaceSettings()
        let belowMinimum = EditorInterfaceSettings(fastSearchMaximumRate: -1)
        let aboveMaximum = EditorInterfaceSettings(fastSearchMaximumRate: 99)
        let updated = defaultSettings.updatingFastSearchMaximumRate(3)
        let data = try JSONEncoder().encode(updated)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
        let legacyDecoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try #require(#"{"textSizeStep":-2}"#.data(using: .utf8))
        )
        let belowMinimumDecoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try #require(#"{"fastSearchMaximumRate":-999}"#.data(using: .utf8))
        )
        let aboveMaximumDecoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try #require(#"{"fastSearchMaximumRate":999}"#.data(using: .utf8))
        )

        #expect(defaultSettings.fastSearchMaximumRate == 6)
        #expect(belowMinimum.fastSearchMaximumRate == 2)
        #expect(aboveMaximum.fastSearchMaximumRate == 6)
        #expect(updated.fastSearchMaximumRate == 3)
        #expect(decoded.fastSearchMaximumRate == 3)
        #expect(legacyDecoded.fastSearchMaximumRate == 6)
        #expect(belowMinimumDecoded.fastSearchMaximumRate == 2)
        #expect(aboveMaximumDecoded.fastSearchMaximumRate == 6)
    }

    @Test func magnetSnappingStrengthDisplayScaleRebasesFormerMinusFiveToZero() throws {
        let defaultSettings = EditorInterfaceSettings()
        let weak = EditorInterfaceSettings(magnetSnappingStrengthStep: -99)
        let strong = EditorInterfaceSettings(magnetSnappingStrengthStep: 99)
        let roundedTripData = try JSONEncoder().encode(
            EditorInterfaceSettings(magnetSnappingStrengthStep: 4)
        )
        let roundTripped = try JSONDecoder().decode(EditorInterfaceSettings.self, from: roundedTripData)
        let legacyDecoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try #require(#"{"textSizeStep":-2}"#.data(using: .utf8))
        )

        #expect(defaultSettings.magnetSnappingStrengthStep == 0)
        #expect(defaultSettings.displayedMagnetSnappingStrengthStep == 5)
        #expect(EditorInterfaceSettings.magnetSnappingStrengthMultiplier(for: 0) == 1)
        #expect(weak.magnetSnappingStrengthStep == -15)
        #expect(weak.displayedMagnetSnappingStrengthStep == -10)
        #expect(strong.magnetSnappingStrengthStep == 5)
        #expect(strong.displayedMagnetSnappingStrengthStep == 10)
        #expect(abs(EditorInterfaceSettings.magnetSnappingStrengthMultiplier(for: -5) - 0.5) < 0.0001)
        #expect(abs(EditorInterfaceSettings.magnetSnappingStrengthMultiplier(for: 5) - 1.5) < 0.0001)
        #expect(roundTripped.magnetSnappingStrengthStep == 4)
        #expect(roundTripped.displayedMagnetSnappingStrengthStep == 9)
        #expect(legacyDecoded.magnetSnappingStrengthStep == 0)
        #expect(legacyDecoded.displayedMagnetSnappingStrengthStep == 5)
    }

    @Test func displayedMagnetSnappingStrengthUsesMinusTenThroughTenRange() {
        let base = EditorInterfaceSettings()
        let minimum = base.updatingDisplayedMagnetSnappingStrengthStep(-99)
        let formerMinusFiveOrigin = base.updatingDisplayedMagnetSnappingStrengthStep(0)
        let maximum = base.updatingDisplayedMagnetSnappingStrengthStep(99)

        #expect(minimum.displayedMagnetSnappingStrengthStep == -10)
        #expect(minimum.magnetSnappingStrengthStep == -15)
        #expect(formerMinusFiveOrigin.displayedMagnetSnappingStrengthStep == 0)
        #expect(formerMinusFiveOrigin.magnetSnappingStrengthStep == -5)
        #expect(maximum.displayedMagnetSnappingStrengthStep == 10)
        #expect(maximum.magnetSnappingStrengthStep == 5)
    }

    @Test func silenceThresholdSteppingClampsToSafeBounds() {
        let settings = EditorInterfaceSettings(silenceRemovalThreshold: 0.2)
        let lowered = settings.steppingSilenceRemovalThreshold(-99)
        let raised = settings.steppingSilenceRemovalThreshold(99)

        #expect(abs(lowered.silenceRemovalThreshold - EditorInterfaceSettings.minimumSilenceRemovalThreshold) < 0.0001)
        #expect(abs(raised.silenceRemovalThreshold - EditorInterfaceSettings.maximumSilenceRemovalThreshold) < 0.0001)
    }

    @Test func waveformSettingsClampAndPersistThroughCodableRoundTrip() throws {
        let settings = EditorInterfaceSettings(
            waveformFloor: 1.7,
            waveformHeightScale: -2
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(abs(settings.waveformFloor - EditorInterfaceSettings.maximumWaveformFloor) < 0.0001)
        #expect(abs(settings.waveformHeightScale - EditorInterfaceSettings.minimumWaveformHeightScale) < 0.0001)
        #expect(abs(decoded.waveformFloor - EditorInterfaceSettings.maximumWaveformFloor) < 0.0001)
        #expect(abs(decoded.waveformHeightScale - EditorInterfaceSettings.minimumWaveformHeightScale) < 0.0001)
    }

    /// The owner removed the resolution knob, so the column density is fixed at
    /// the former `.low` value for every device and every stored setting.
    @Test func waveformColumnDensityIsFixedLowAndIgnoresRetiredStoredResolution() throws {
        let settings = EditorInterfaceSettings()
        let legacyHigh = try #require(
            #"{"waveformResolution":"high","waveformFloor":0.25}"#.data(using: .utf8)
        )
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: legacyHigh)

        #expect(abs(settings.waveformColumnWidthMultiplier - 0.7) < 0.0001)
        #expect(abs(decoded.waveformColumnWidthMultiplier - 0.7) < 0.0001)
    }

    /// A `waveformResolution` key is present in every settings payload written by
    /// a shipped build; retiring the coding key must not make those undecodable.
    @Test func legacyWaveformResolutionKeyStillDecodesAndDoesNotReencode() throws {
        let legacyData = try #require(
            #"{"waveformResolution":"high","waveformHeightScale":1.4,"textSizeStep":2}"#
                .data(using: .utf8)
        )

        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: legacyData)
        let encoded = try JSONEncoder().encode(decoded)
        let jsonObject = try #require(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )

        #expect(abs(decoded.waveformHeightScale - 1.4) < 0.0001)
        #expect(decoded.textSizeStep == 2)
        #expect(jsonObject["waveformResolution"] == nil)
    }

    /// A `diamondHandlePosition` key is present in every settings payload written
    /// by a shipped build, including the `above`/`below` values the owner retired;
    /// dropping the coding key must not make those undecodable.
    @Test func legacyDiamondHandlePositionKeyStillDecodesAndDoesNotReencode() throws {
        let legacyData = try #require(
            #"{"diamondHandlePosition":"above","waveformHeightScale":1.4,"textSizeStep":2}"#
                .data(using: .utf8)
        )

        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: legacyData)
        let encoded = try JSONEncoder().encode(decoded)
        let jsonObject = try #require(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )

        #expect(abs(decoded.waveformHeightScale - 1.4) < 0.0001)
        #expect(decoded.textSizeStep == 2)
        #expect(jsonObject["diamondHandlePosition"] == nil)
    }

    @Test func waveformDisplayHelpersApplyFloorAndHeightWithoutReloadState() {
        let settings = EditorInterfaceSettings(
            waveformFloor: 0.25,
            waveformHeightScale: 1.4
        )

        #expect(settings.waveformFloorPercent == 25)
        #expect(settings.waveformHeightPercent == 140)
        #expect(abs(settings.adjustedWaveformPeak(0.2) - 0) < 0.0001)
        #expect(settings.adjustedWaveformPeak(0.8) > 0.7)
        #expect(settings.waveformAmplitude(forPeak: 0.1, availableHeight: 80) == 0)
        #expect(settings.waveformAmplitude(forPeak: 0.8, availableHeight: 80) > 20)
    }

    @Test func waveformVADPresetLevelClampsToTheZeroToTwentyRange() {
        let base = EditorInterfaceSettings()
        let low = base.updatingWaveformVADPresetLevel(-99)
        let high = base.updatingWaveformVADPresetLevel(99)

        #expect(low.waveformVADPresetLevel == WaveformVADSensitivitySettings.minimumPresetLevel)
        #expect(high.waveformVADPresetLevel == WaveformVADSensitivitySettings.maximumPresetLevel)
        #expect(WaveformVADSensitivitySettings.minimumPresetLevel == 0)
        #expect(WaveformVADSensitivitySettings.maximumPresetLevel == 20)
        #expect(EditorInterfaceSettings().waveformVADPresetLevel == 10)
    }

    /// VAD tuning is one 0...20 preset (owner), so the preset curve is the only
    /// thing that resolves to the engine — there is no longer a custom override.
    @Test func waveformVADEffectiveSettingsAlwaysResolveThroughThePreset() {
        for level in 0...20 {
            let settings = EditorInterfaceSettings(waveformVADPresetLevel: level)
            #expect(settings.effectiveWaveformVADSettings == WaveformVADSensitivitySettings.preset(level: level))
        }
    }

    /// `preset(level:)` is the inverse of `presetLevel(matching:)` across the whole
    /// range, which is what lets a project restore the level it was saved with.
    @Test func waveformVADPresetLevelRoundTripsThroughTheResolvedBlob() {
        for level in 0...20 {
            let resolved = WaveformVADSensitivitySettings.preset(level: level)
            #expect(WaveformVADSensitivitySettings.presetLevel(matching: resolved) == level)
        }
    }

    /// A blob the preset curve cannot express came from the retired custom path;
    /// it has no faithful level, so a project carrying one restores to the default.
    @Test func waveformVADOffCurveBlobHasNoMatchingPresetLevel() {
        var offCurve = WaveformVADSensitivitySettings.preset(level: 10)
        offCurve.mode = 0

        #expect(WaveformVADSensitivitySettings.presetLevel(matching: offCurve) == nil)
    }

    @Test func waveformVADPresetTwentyMapsToHighestSensitivity() {
        let mostSensitive = WaveformVADSensitivitySettings.preset(
            level: WaveformVADSensitivitySettings.maximumPresetLevel
        )

        #expect(mostSensitive.mode == 3)
        #expect(mostSensitive.frameDurationMilliseconds == 10)
        #expect(abs(mostSensitive.minimumSpeechDuration - 0.05) < 0.0001)
        #expect(abs(mostSensitive.silenceHoldDuration - 0.015) < 0.0001)
        #expect(abs(Double(mostSensitive.energyThreshold) - 0.01) < 0.0001)
        #expect(abs(Double(mostSensitive.dynamicNoiseMultiplier) - 1.0) < 0.0001)
        #expect(abs(Double(mostSensitive.dynamicPeakFactor) - 0.05) < 0.0001)
    }

    @Test func waveformVADSettingsPersistThroughCodableRoundTrip() throws {
        let settings = EditorInterfaceSettings(
            waveformVADEnabled: false,
            waveformVADNoiseSuppressionEnabled: true,
            waveformVADPresetLevel: 2
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(decoded.waveformVADEnabled == false)
        #expect(decoded.waveformVADNoiseSuppressionEnabled == true)
        #expect(decoded.waveformVADPresetLevel == 2)
    }

    /// Every settings payload written by a shipped build carries
    /// `waveformVADSelectionMode` — including the `custom` value the owner retired,
    /// and `waveformVADCustomSettings` alongside it. Neither is a coding key now.
    /// Decoding must ignore both rather than throw: `decodeIfPresent` on a retired
    /// enum case throws `dataCorrupted`, which would fail the WHOLE settings decode
    /// and silently reset every unrelated preference to its default.
    @Test func legacyWaveformVADCustomModePayloadStillDecodesAndDoesNotReencode() throws {
        let legacyData = try #require(
            #"{"waveformVADSelectionMode":"custom","waveformVADCustomSettings":{"mode":0,"frameDurationMilliseconds":30,"minimumSpeechDuration":0.44,"silenceHoldDuration":0.12,"leadingPadding":0.01,"trailingPadding":0.03,"mergeGapTolerance":0.01,"energyThreshold":0.09,"energyMinimumSpeechDuration":0.16,"energySilenceHoldDuration":0.03,"energyLeadingPadding":0,"energyTrailingPadding":0.01,"minimumIntersectionDuration":0.08,"dynamicNoiseMultiplier":2.9,"dynamicPeakFactor":0.31},"waveformVADPresetLevel":7,"textSizeStep":2,"accentTheme":"green"}"#
                .data(using: .utf8)
        )

        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: legacyData)
        let encoded = try JSONEncoder().encode(decoded)
        let jsonObject = try #require(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )

        // The stored level keeps its meaning: the range was already 0...20.
        #expect(decoded.waveformVADPresetLevel == 7)
        #expect(decoded.effectiveWaveformVADSettings == WaveformVADSensitivitySettings.preset(level: 7))
        // Unrelated preferences survive a payload that names the retired mode.
        #expect(decoded.textSizeStep == 2)
        #expect(decoded.accentTheme == .green)
        #expect(jsonObject["waveformVADSelectionMode"] == nil)
        #expect(jsonObject["waveformVADCustomSettings"] == nil)
    }

    @Test func unknownFutureAccentThemeFallsBackWithoutResettingOtherSettings() throws {
        let futureData = try #require(
            #"{"accentTheme":"future-split-theme","textSizeStep":2,"trackpadHorizontalSensitivityStep":7.5,"waveformVADPresetLevel":7,"showsSubtitleStartTime":false}"#
                .data(using: .utf8)
        )

        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: futureData)

        #expect(decoded.accentTheme == .blue)
        #expect(decoded.textSizeStep == 2)
        #expect(decoded.trackpadHorizontalSensitivityStep == 7.5)
        #expect(decoded.waveformVADPresetLevel == 7)
        #expect(decoded.showsSubtitleStartTime == false)
    }

    @Test func waveformVADTogglePersistsInNormalizedSettings() {
        let base = EditorInterfaceSettings()
        let disabled = base.updatingWaveformVADEnabled(false)
        let enabled = disabled.updatingWaveformVADEnabled(true)
        let noiseSuppressionEnabled = base.updatingWaveformVADNoiseSuppressionEnabled(true)

        #expect(base.waveformVADEnabled == true)
        #expect(base.waveformVADNoiseSuppressionEnabled == true)
        #expect(disabled.waveformVADEnabled == false)
        #expect(enabled.waveformVADEnabled == true)
        #expect(noiseSuppressionEnabled.waveformVADNoiseSuppressionEnabled == true)
    }

    @Test func mergedAutoCaptionFeatureGatesUseFactoryValuesAndPersistPerProject() throws {
        let defaults = EditorInterfaceSettings()
        #expect(defaults.autoCaptionEnabled)
        #expect(defaults.autoCaptionUsesLoRA)
        #expect(defaults.autoCaptionUsesDL)
        #expect(defaults.waveformVADEnabled)
        #expect(defaults.clipAnalysisEnabled)
        #expect(!defaults.speakerRecognitionEnabled)

        let disabled = defaults
            .updatingAutoCaptionEnabled(false)
            .updatingAutoCaptionUsesLoRA(false)
            .updatingAutoCaptionUsesDL(false)
            .updatingWaveformVADEnabled(false)
            .updatingClipAnalysisEnabled(false)
            .updatingSpeakerRecognitionEnabled(false)
        let decoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: JSONEncoder().encode(disabled)
        )

        #expect(!decoded.autoCaptionEnabled)
        #expect(!decoded.autoCaptionUsesLoRA)
        #expect(!decoded.autoCaptionUsesDL)
        #expect(!decoded.waveformVADEnabled)
        #expect(!decoded.clipAnalysisEnabled)
        #expect(!decoded.speakerRecognitionEnabled)
    }

    @Test func legacyProjectsPreserveExplicitGatesAndUseFactoryForMissingGates() throws {
        let legacyData = try #require(
            #"{"waveformVADEnabled":false,"speakerRecognitionEnabled":false}"#
                .data(using: .utf8)
        )
        let migrated = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: legacyData
        )

        #expect(migrated.autoCaptionEnabled)
        #expect(migrated.autoCaptionUsesLoRA)
        #expect(migrated.autoCaptionUsesDL)
        #expect(!migrated.waveformVADEnabled)
        #expect(migrated.clipAnalysisEnabled)
        #expect(!migrated.speakerRecognitionEnabled)
    }

    @Test func projectFeatureGateRestorePreservesEveryOtherLiveSetting() {
        let live = EditorInterfaceSettings(textSizeStep: 1)
            .updatingAccentTheme(.green)
        let project = EditorInterfaceSettings()
            .updatingAutoCaptionEnabled(false)
            .updatingAutoCaptionUsesLoRA(false)
            .updatingAutoCaptionUsesDL(false)
            .updatingWaveformVADEnabled(false)
            .updatingClipAnalysisEnabled(false)
            .updatingSpeakerRecognitionEnabled(false)

        let resolved = live.applyingAutoCaptionFeatureGates(from: project)

        #expect(resolved.textSizeStep == live.textSizeStep)
        #expect(resolved.accentTheme == .green)
        #expect(!resolved.autoCaptionEnabled)
        #expect(!resolved.autoCaptionUsesLoRA)
        #expect(!resolved.autoCaptionUsesDL)
        #expect(!resolved.waveformVADEnabled)
        #expect(!resolved.clipAnalysisEnabled)
        #expect(!resolved.speakerRecognitionEnabled)
    }

    @Test func voiceInputLocaleIdentifierDefaultsToAutomatic() {
        let settings = EditorInterfaceSettings()

        #expect(settings.voiceInputLocaleIdentifier == nil)
    }

    @Test func voiceInputLocaleCatalogUsesRequestedMajorLanguageOrder() {
        #expect(
            VoiceInputLocaleCatalog.majorOptions.map(\.label) == [
                "Korean",
                "English",
                "Japanese",
                "Spanish",
                "French",
                "German",
                "Portuguese",
                "Hindi",
                "Chinese"
            ]
        )
        #expect(
            VoiceInputLocaleCatalog.majorOptions.map(\.id) == [
                "ko-KR",
                "en-US",
                "ja-JP",
                "es-ES",
                "fr-FR",
                "de-DE",
                "pt-BR",
                "hi-IN",
                "zh-CN"
            ]
        )
    }

    @Test func deviceLanguageDefaultUsesPreferredLocaleAsInitialLanguageSetting() {
        let settings = EditorInterfaceSettings.deviceLanguageDefault(deviceLocaleIdentifier: "ko-KR")

        #expect(settings.voiceInputLocaleIdentifier == "ko-KR")
    }

    @Test func deviceLanguageDefaultCollapsesRegionalSpeechLocalesToMajorLanguage() {
        let english = EditorInterfaceSettings.deviceLanguageDefault(deviceLocaleIdentifier: "en-GB")
        let chinese = EditorInterfaceSettings.deviceLanguageDefault(deviceLocaleIdentifier: "zh-Hant-TW")
        let unsupported = EditorInterfaceSettings.deviceLanguageDefault(deviceLocaleIdentifier: "it-IT")

        #expect(english.voiceInputLocaleIdentifier == "en-US")
        #expect(chinese.voiceInputLocaleIdentifier == "zh-CN")
        #expect(unsupported.voiceInputLocaleIdentifier == nil)
    }

    @Test func voiceInputLocaleIdentifierNormalizesWhitespaceToAutomatic() {
        let trimmed = EditorInterfaceSettings(voiceInputLocaleIdentifier: "en-US")
        let normalized = EditorInterfaceSettings(voiceInputLocaleIdentifier: "  en-US  ")
        let cleared = EditorInterfaceSettings(voiceInputLocaleIdentifier: "   ")

        #expect(trimmed.voiceInputLocaleIdentifier == "en-US")
        #expect(normalized.voiceInputLocaleIdentifier == "en-US")
        #expect(cleared.voiceInputLocaleIdentifier == nil)
    }

    @Test func voiceInputLocaleIdentifierUsesMajorLanguageRepresentatives() {
        let britishEnglish = EditorInterfaceSettings(voiceInputLocaleIdentifier: "en-GB")
        let australianEnglish = EditorInterfaceSettings(voiceInputLocaleIdentifier: "en-AU")
        let mandarin = EditorInterfaceSettings(voiceInputLocaleIdentifier: "cmn-Hans-CN")
        let unsupported = EditorInterfaceSettings(voiceInputLocaleIdentifier: "ru-RU")

        #expect(britishEnglish.voiceInputLocaleIdentifier == "en-US")
        #expect(australianEnglish.voiceInputLocaleIdentifier == "en-US")
        #expect(mandarin.voiceInputLocaleIdentifier == "zh-CN")
        #expect(unsupported.voiceInputLocaleIdentifier == nil)
    }

    @Test func videoExportFormatPersistsThroughCodableRoundTrip() throws {
        let settings = EditorInterfaceSettings(
            videoExportFormat: .mp4,
            subtitleSaveFormat: .speakerColorTags
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(decoded.videoExportFormat == .mp4)
        #expect(decoded.subtitleSaveFormat == .speakerColorTags)
    }

    @Test func customThemeDefaultsToObsidianGoldAndRoundTripsAllLeaves() throws {
        let defaults = EditorInterfaceSettings()
        #expect(defaults.accentTheme == .blue)
        #expect(defaults.customTheme == nil)

        let seed = try EditorThemeCustomPalette.factorySeed()
        var colors = seed.colors
        colors[EditorThemeColorID.timelineWaveform + ".onDark"] = "#123456"
        let custom = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: colors
        )
        let customized = defaults.updatingCustomTheme(custom)
        let decoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: JSONEncoder().encode(customized)
        )

        #expect(decoded.accentTheme == .custom)
        #expect(decoded.customTheme == custom)
        #expect(decoded.paletteIdentity == customized.paletteIdentity)
        #expect(decoded.paletteIdentity != EditorAccentTheme.blue.rawValue)
    }

    @Test func selectingABuiltInThemeKeepsTheSavedCustomPalette() throws {
        let custom = try EditorThemeCustomPalette.factorySeed()
        let customized = EditorInterfaceSettings().updatingCustomTheme(custom)
        let builtIn = customized.updatingAccentTheme(.green)

        #expect(builtIn.accentTheme == .green)
        #expect(builtIn.customTheme == custom)
        #expect(builtIn.updatingAccentTheme(.custom).customTheme == custom)
    }

    @Test func malformedCustomPayloadFallsBackOnlyTheThemeField() throws {
        let custom = try EditorThemeCustomPalette.factorySeed()
        let settings = EditorInterfaceSettings(
            textSizeStep: 3,
            customTheme: custom
        ).updatingAccentTheme(.custom)
        var object = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(settings)
            ) as? [String: Any]
        )
        var customObject = try #require(object["customTheme"] as? [String: Any])
        var colors = try #require(customObject["colors"] as? [String: String])
        colors[EditorThemeColorID.accentSignature + ".onDark"] = "#12"
        customObject["colors"] = colors
        object["customTheme"] = customObject

        let decoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: JSONSerialization.data(withJSONObject: object)
        )

        #expect(decoded.accentTheme == .blue)
        #expect(decoded.customTheme == nil)
        #expect(decoded.textSizeStep == 3)
    }

    // MARK: - B2 subtitle time-display settings

    @Test func subtitleTimeDisplayDefaultsShowClockStartAndEnd() {
        let settings = EditorInterfaceSettings()

        #expect(settings.showsSubtitleStartTime)
        #expect(settings.showsSubtitleEndTime)
        #expect(settings.resolvedShowsSubtitleEndTime)
        #expect(settings.subtitleTimeDisplayFormat == .clock)
    }

    @Test func hidingStartTimeCascadesEndTimeOff() {
        let hidden = EditorInterfaceSettings().updatingShowsSubtitleStartTime(false)

        #expect(!hidden.showsSubtitleStartTime)
        #expect(!hidden.showsSubtitleEndTime)
        #expect(!hidden.resolvedShowsSubtitleEndTime)
    }

    @Test func endTimeCannotBeEnabledWhileStartIsHidden() {
        let base = EditorInterfaceSettings().updatingShowsSubtitleStartTime(false)
        let attempted = base.updatingShowsSubtitleEndTime(true)

        #expect(!attempted.showsSubtitleEndTime)
        #expect(!attempted.resolvedShowsSubtitleEndTime)
    }

    @Test func reEnablingStartLeavesEndOffUntilItIsTurnedBackOn() {
        let start = EditorInterfaceSettings()
            .updatingShowsSubtitleStartTime(false)
            .updatingShowsSubtitleStartTime(true)

        #expect(start.showsSubtitleStartTime)
        #expect(!start.showsSubtitleEndTime)

        let both = start.updatingShowsSubtitleEndTime(true)
        #expect(both.resolvedShowsSubtitleEndTime)
    }

    @Test func subtitleTimeDisplaySettingsPersistThroughCodableRoundTrip() throws {
        let settings = EditorInterfaceSettings()
            .updatingSubtitleTimeDisplayFormat(.frame)
            .updatingShowsSubtitleEndTime(false)
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(decoded.subtitleTimeDisplayFormat == .frame)
        #expect(decoded.showsSubtitleStartTime)
        #expect(!decoded.showsSubtitleEndTime)
    }
}
