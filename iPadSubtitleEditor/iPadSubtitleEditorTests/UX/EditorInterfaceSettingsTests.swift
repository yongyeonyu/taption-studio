import Testing
@testable import iPadSubtitleEditor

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

        #expect(increased.textSizeStep == 1)
        #expect(decreased.textSizeStep == -1)
        #expect(base.toggledTrackpadDirection().invertsTrackpadDirection)
        #expect(base.toggledWhiteMode().whiteModeEnabled)
        #expect(base.updatingDiamondHandlePosition(.below).diamondHandlePosition == .below)
    }

    @Test func recordingSettingsDefaultToM4AStandardAndPointTwoSecondSilenceThreshold() {
        let settings = EditorInterfaceSettings()

        #expect(settings.recordingQuality == .standard)
        #expect(settings.recordingFormat == .m4a)
        #expect(abs(settings.silenceRemovalThreshold - 0.2) < 0.0001)
    }

    @Test func diamondHandlePositionDefaultsAboveAndPersistsBelow() throws {
        let settings = EditorInterfaceSettings(diamondHandlePosition: .below)
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(EditorInterfaceSettings().diamondHandlePosition == .above)
        #expect(settings.diamondHandlePosition == .below)
        #expect(decoded.diamondHandlePosition == .below)
    }

    @Test func silenceThresholdSteppingClampsToSafeBounds() {
        let settings = EditorInterfaceSettings(silenceRemovalThreshold: 0.2)
        let lowered = settings.steppingSilenceRemovalThreshold(-99)
        let raised = settings.steppingSilenceRemovalThreshold(99)

        #expect(abs(lowered.silenceRemovalThreshold - EditorInterfaceSettings.minimumSilenceRemovalThreshold) < 0.0001)
        #expect(abs(raised.silenceRemovalThreshold - EditorInterfaceSettings.maximumSilenceRemovalThreshold) < 0.0001)
    }

    @Test func voiceInputLocaleIdentifierDefaultsToAutomatic() {
        let settings = EditorInterfaceSettings()

        #expect(settings.voiceInputLocaleIdentifier == nil)
    }

    @Test func voiceInputLocaleIdentifierNormalizesWhitespaceToAutomatic() {
        let trimmed = EditorInterfaceSettings(voiceInputLocaleIdentifier: "en-US")
        let normalized = EditorInterfaceSettings(voiceInputLocaleIdentifier: "  en-US  ")
        let cleared = EditorInterfaceSettings(voiceInputLocaleIdentifier: "   ")

        #expect(trimmed.voiceInputLocaleIdentifier == "en-US")
        #expect(normalized.voiceInputLocaleIdentifier == "en-US")
        #expect(cleared.voiceInputLocaleIdentifier == nil)
    }
}
