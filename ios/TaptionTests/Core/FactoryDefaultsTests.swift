import Testing
@testable import Taption

@MainActor
struct FactoryDefaultsTests {
    @Test func bundledFactoryContractDecodesWithRequestedStyleAndSettings() {
        let defaults = TaptionFactoryDefaults.current
        #expect(defaults.schemaVersion == TaptionFactoryDefaults.schema)

        let style = defaults.subtitleStyle.normalized
        #expect(style.fontFamily == "Apple SD Gothic Neo")
        #expect(style.fontSize == 40)
        #expect(style.alignment == .center)
        #expect(style.lineSpacing == 10)
        #expect(style.verticalOffset == 0)
        #expect(style.isBold)
        #expect(style.textColorHex == "#FFFFFF")
        #expect(style.borderWidth == 0)
        #expect(style.borderColorHex == "#000000")
        #expect(!style.isShadowEnabled)
        #expect(style.shadowOffsetX == 0)
        #expect(style.shadowOffsetY == 0)
        #expect(style.isBackgroundEnabled)
        #expect(style.backgroundColorHex == "#000000")
        #expect(style.backgroundOpacityPercent == 50)
        #expect(style.backgroundCornerRadius == 10)
        #expect(style.backgroundMargin == 10)
        #expect(style.backgroundHeight == 0)
        #expect(style.backgroundWidth == 0)
        #expect(style.backgroundWidthMode == .manual)
        #expect(style.iconAlignmentMode == .off)
        #expect(!style.usesSpeakerColorTags)

        for index in 0..<4 {
            let prefix = style.speakerPrefixStyle(for: index).normalized
            #expect(prefix.usesCustomFont)
            #expect(prefix.fontFamily == "Apple SD Gothic Neo")
            #expect(prefix.fontSize == 30)
            #expect(prefix.isBold)
            #expect(!prefix.usesCustomTextColor)
            #expect(prefix.borderWidth == 0)
            #expect(!prefix.isShadowEnabled)
            #expect(!prefix.isBackgroundEnabled)
            #expect(style.speakerImage(for: index).isEmpty)
            #expect(style.speakerAvatarBorderStyle(for: index).lineStyle == .solid)
            #expect(style.speakerAvatarBorderStyle(for: index).width == 2)
        }

        let interface = defaults.editorInterface.normalized
        #expect(interface.invertsTrackpadDirection)
        #expect(interface.trackpadHapticsEnabled)
        #expect(interface.enableMagnetSnapping)
        #expect(interface.magnetSnappingStrengthStep == 0)
        #expect(interface.trackpadHorizontalSensitivityStep == 0)
        #expect(interface.fastSearchMaximumRate == 6)
        #expect(interface.textSizeStep == -4)
        #expect(interface.recordingQuality == .high)
        #expect(interface.recordingFormat == .wav)
        #expect(interface.voiceInputMicrophoneGainDecibels == 5)
        #expect(interface.waveformFloor == 0.15)
        #expect(interface.waveformHeightScale == 1)
        #expect(interface.waveformVADPresetLevel == 10)
        #expect(interface.waveformVADNoiseSuppressionEnabled)
        #expect(interface.autoCaptionEnabled)
        #expect(interface.autoCaptionUsesLoRA)
        #expect(interface.autoCaptionUsesDL)
        #expect(interface.waveformVADEnabled)
        #expect(!interface.showsVADRegions)
        #expect(interface.clipAnalysisEnabled)
        #expect(!interface.speakerRecognitionEnabled)
        #expect(interface.speakerRecognitionMaximumSpeakerCount == 2)
        #expect(interface.speakerLearningEnabled)
        #expect(defaults.clipAnalysisPrecisionStep == 0)
        #expect(defaults.autoCutBoundaryDuringVADEnabled)
        #expect(defaults.subtitleAutoSnapToCutEnabled)
        #expect(defaults.autoCaptionAlignsCutsAndGapsOnStart)
        #expect(defaults.trackpadDetailSearchRate == 0.8)
        #expect(defaults.speakerDiarizationEngineID == "on_device_acoustic_window_cluster_v2")
        #expect(defaults.clipTransitionDurationSeconds == 0.5)
        #expect(defaults.clipTransitionAudioDissolveEnabled)
    }
}
