import Testing
@testable import iPadSubtitleEditor

@MainActor
struct EditorInterfaceSettingsTests {
    @Test func textSizeStepClampsToRequestedPlusMinusTwentyPercentRange() {
        let large = EditorInterfaceSettings(textSizeStep: 99)
        let small = EditorInterfaceSettings(textSizeStep: -99)

        #expect(large.textSizeStep == 4)
        #expect(small.textSizeStep == -4)
        #expect(large.textScaleFactor == 1.2)
        #expect(small.textScaleFactor == 0.8)
    }

    @Test func steppingHelpersPreserveNormalization() {
        let base = EditorInterfaceSettings()
        let increased = base.steppingTextSize(1)
        let decreased = base.steppingTextSize(-1)
        let liftedFloor = base.steppingWaveformFloor(9)
        let reducedHeight = base.steppingWaveformHeightScale(-9)

        #expect(increased.textSizeStep == 1)
        #expect(decreased.textSizeStep == -1)
        #expect(base.toggledTrackpadDirection().invertsTrackpadDirection)
        #expect(base.updatingTrackpadToolColumnSide(.left).trackpadToolColumnSide == .left)
        #expect(base.toggledWhiteMode().whiteModeEnabled)
        #expect(base.updatingDiamondHandlePosition(.below).diamondHandlePosition == .below)
        #expect(base.updatingDiamondHandlePosition(.both).diamondHandlePosition == .both)
        #expect(base.updatingVideoExportFormat(.mp4).videoExportFormat == .mp4)
        #expect(base.updatingSubtitleSaveFormat(.speakerColorTags).subtitleSaveFormat == .speakerColorTags)
        #expect(abs(liftedFloor.waveformFloor - EditorInterfaceSettings.maximumWaveformFloor) < 0.0001)
        #expect(abs(reducedHeight.waveformHeightScale - EditorInterfaceSettings.minimumWaveformHeightScale) < 0.0001)
        #expect(base.updatingWaveformResolution(.high).waveformResolution == .high)
    }

    @Test func recordingSettingsDefaultToM4AStandardMovAndPointTwoSecondSilenceThreshold() {
        let settings = EditorInterfaceSettings()

        #expect(settings.recordingQuality == .standard)
        #expect(settings.recordingFormat == .m4a)
        #expect(settings.videoExportFormat == .mov)
        #expect(abs(settings.waveformFloor - 0.15) < 0.0001)
        #expect(settings.waveformHeightScale == 1)
        #expect(settings.waveformResolution == .standard)
        #expect(abs(settings.silenceRemovalThreshold - 0.2) < 0.0001)
    }

    @Test func diamondHandlePositionDefaultsAboveAndPersistsBelowOrBoth() throws {
        let below = EditorInterfaceSettings(diamondHandlePosition: .below)
        let both = EditorInterfaceSettings(diamondHandlePosition: .both)
        let belowData = try JSONEncoder().encode(below)
        let bothData = try JSONEncoder().encode(both)
        let belowDecoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: belowData)
        let bothDecoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: bothData)

        #expect(EditorInterfaceSettings().diamondHandlePosition == .above)
        #expect(below.diamondHandlePosition == .below)
        #expect(both.diamondHandlePosition == .both)
        #expect(belowDecoded.diamondHandlePosition == .below)
        #expect(bothDecoded.diamondHandlePosition == .both)
    }

    @Test func trackpadToolColumnSideDefaultsRightAndPersistsLeft() throws {
        let left = EditorInterfaceSettings(trackpadToolColumnSide: .left)
        let leftData = try JSONEncoder().encode(left)
        let leftDecoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: leftData)

        #expect(EditorInterfaceSettings().trackpadToolColumnSide == .right)
        #expect(left.trackpadToolColumnSide == .left)
        #expect(leftDecoded.trackpadToolColumnSide == .left)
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
            waveformHeightScale: -2,
            waveformResolution: .high
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(abs(settings.waveformFloor - EditorInterfaceSettings.maximumWaveformFloor) < 0.0001)
        #expect(abs(settings.waveformHeightScale - EditorInterfaceSettings.minimumWaveformHeightScale) < 0.0001)
        #expect(decoded.waveformResolution == .high)
    }

    @Test func waveformDisplayHelpersApplyFloorHeightAndResolutionWithoutReloadState() {
        let settings = EditorInterfaceSettings(
            waveformFloor: 0.25,
            waveformHeightScale: 1.4,
            waveformResolution: .high
        )
        let expectedMultiplier: Double
        switch settings.effectiveWaveformResolution {
        case .low:
            expectedMultiplier = 0.7
        case .standard:
            expectedMultiplier = 1
        case .high:
            expectedMultiplier = 1.45
        }

        #expect(settings.waveformFloorPercent == 25)
        #expect(settings.waveformHeightPercent == 140)
        #expect(abs(settings.waveformColumnWidthMultiplier - expectedMultiplier) < 0.0001)
        #expect(abs(settings.adjustedWaveformPeak(0.2) - 0) < 0.0001)
        #expect(settings.adjustedWaveformPeak(0.8) > 0.7)
        #expect(settings.waveformAmplitude(forPeak: 0.1, availableHeight: 80) == 0)
        #expect(settings.waveformAmplitude(forPeak: 0.8, availableHeight: 80) > 20)
    }

    @Test func voiceInputLocaleIdentifierDefaultsToAutomatic() {
        let settings = EditorInterfaceSettings()

        #expect(settings.voiceInputLocaleIdentifier == nil)
    }

    @Test func deviceLanguageDefaultUsesPreferredLocaleAsInitialLanguageSetting() {
        let settings = EditorInterfaceSettings.deviceLanguageDefault(deviceLocaleIdentifier: "ko-KR")

        #expect(settings.voiceInputLocaleIdentifier == "ko-KR")
    }

    @Test func voiceInputLocaleIdentifierNormalizesWhitespaceToAutomatic() {
        let trimmed = EditorInterfaceSettings(voiceInputLocaleIdentifier: "en-US")
        let normalized = EditorInterfaceSettings(voiceInputLocaleIdentifier: "  en-US  ")
        let cleared = EditorInterfaceSettings(voiceInputLocaleIdentifier: "   ")

        #expect(trimmed.voiceInputLocaleIdentifier == "en-US")
        #expect(normalized.voiceInputLocaleIdentifier == "en-US")
        #expect(cleared.voiceInputLocaleIdentifier == nil)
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
}
