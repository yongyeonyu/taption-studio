import Foundation
import Testing
@testable import Taption

struct WhisperRecognitionLanguagePinPolicyTests {
    @Test func automaticDetectionSkipsNoisePrefixAndIgnoresInvalidSpeechRanges() {
        let range = WhisperRecognitionLanguageResolver.detectionRange(duration: 120, speechRanges: [
            .init(start: .nan, end: 2), .init(start: 130, end: 140),
            .init(start: 1, end: 1.1), .init(start: 42, end: 50)])
        #expect(range == RecognitionTimeRange(start: 42, end: 72))
    }

    @Test func automaticDetectionBoundsShortAndAbsentVADInputs() {
        #expect(WhisperRecognitionLanguageResolver.detectionRange(duration: 5, speechRanges: [])
            == nil)
        #expect(WhisperRecognitionLanguageResolver.detectionRange(duration: .infinity, speechRanges: []) == nil)
        #expect(WhisperRecognitionLanguageResolver.detectionRange(duration: 10,
            speechRanges: [.init(start: 9, end: 15)]) == RecognitionTimeRange(start: 9, end: 10))
    }

    @Test func missingVADDoesNotPinMusicPrefixLanguageForLongVideo() {
        for duration in [30.0, 1796.2778166666667] {
            #expect(WhisperRecognitionLanguageResolver.detectionRange(
                duration: duration, speechRanges: []
            ) == nil)
            #expect(WhisperRecognitionLanguageResolver.detectionRange(
                duration: duration, speechRanges: [
                    .init(start: .nan, end: 8), .init(start: -5, end: -1),
                    .init(start: 10, end: 5), .init(start: duration, end: duration + 10)
                ]
            ) == nil)
        }
    }

    @Test func confirmedSpeechAtZeroStillAllowsWholeTrackLanguageDetection() {
        #expect(WhisperRecognitionLanguageResolver.detectionRange(
            duration: 120, speechRanges: [.init(start: 0, end: 8)]
        ) == RecognitionTimeRange(start: 0, end: 30))
    }

    @Test func automaticDetectedLanguageWinsOverContradictingSystemHint() {
        let korean = WhisperRecognitionLanguageResolver.effectiveLanguage(requestedLocaleIdentifier: nil,
            hintLocaleIdentifier: "en-US", detectedLocaleIdentifier: "ko", isPinned: false)
        let english = WhisperRecognitionLanguageResolver.effectiveLanguage(requestedLocaleIdentifier: nil,
            hintLocaleIdentifier: "ko-KR", detectedLocaleIdentifier: "en", isPinned: false)
        #expect(korean.effectiveLocaleIdentifier == "ko-KR")
        #expect(english.effectiveLocaleIdentifier == "en-US")
        #expect(korean.source == "detected" && english.source == "detected")
        #expect(korean.effectiveLocaleIdentifier != english.effectiveLocaleIdentifier)
    }

    @Test func automaticUsesPrimaryIPadLanguageInsteadOfRegionLocale() {
        let deviceLocale = WhisperRecognitionLanguagePinPolicy.deviceLocaleIdentifier(
            preferredLanguageIdentifiers: ["en-US", "ko-KR"],
            currentLocaleIdentifier: "ko_KR"
        )
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: nil,
            systemLocaleIdentifier: deviceLocale
        )

        #expect(resolution.localeIdentifier == "en-US")
        #expect(resolution.decoderLanguageCode == nil)
        #expect(!resolution.isPinned)
    }

    @Test func explicitSettingWinsOverPrimaryIPadLanguage() {
        let deviceLocale = WhisperRecognitionLanguagePinPolicy.deviceLocaleIdentifier(
            preferredLanguageIdentifiers: ["en-US", "ko-KR"],
            currentLocaleIdentifier: "ko_KR"
        )
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: "ja-JP",
            systemLocaleIdentifier: deviceLocale
        )

        #expect(resolution.localeIdentifier == "ja-JP")
        #expect(resolution.decoderLanguageCode == "ja")
        #expect(resolution.isPinned)
    }

    @Test func automaticFallsBackToRegionLocaleWhenPreferredLanguagesAreUnavailable() {
        let deviceLocale = WhisperRecognitionLanguagePinPolicy.deviceLocaleIdentifier(
            preferredLanguageIdentifiers: [],
            currentLocaleIdentifier: "en_GB"
        )
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: nil,
            systemLocaleIdentifier: deviceLocale
        )

        #expect(resolution.localeIdentifier == "en-US")
        #expect(resolution.decoderLanguageCode == nil)
        #expect(!resolution.isPinned)
    }

    @Test func explicitProjectLanguageIsPinned() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: "ja-JP",
            systemLocaleIdentifier: "en-US"
        )
        #expect(resolution.localeIdentifier == "ja-JP")
        #expect(resolution.decoderLanguageCode == "ja")
        #expect(resolution.isPinned)
    }

    @Test func projectLanguageCanonicalizedFromPrimarySubtag() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: "en_GB",
            systemLocaleIdentifier: "ko-KR"
        )
        #expect(resolution.localeIdentifier == "en-US")
        #expect(resolution.decoderLanguageCode == "en")
        #expect(resolution.isPinned)
    }

    @Test func automaticFallsBackToDeviceLanguage() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: nil,
            systemLocaleIdentifier: "en-US"
        )
        // A non-Korean device on "Automatic" no longer forces Korean.
        #expect(resolution.localeIdentifier == "en-US")
        #expect(resolution.decoderLanguageCode == nil)
        #expect(!resolution.isPinned)
    }

    @Test func automaticEmptyStringTreatedAsUnset() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: "",
            systemLocaleIdentifier: "ja-JP"
        )
        #expect(resolution.localeIdentifier == "ja-JP")
        #expect(resolution.decoderLanguageCode == nil)
        #expect(!resolution.isPinned)
    }

    @Test func unrecognizedDeviceLocaleUsesHistoricalDefault() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: nil,
            systemLocaleIdentifier: "sw-KE" // Swahili — not in the recognition catalog
        )
        #expect(resolution.localeIdentifier == "ko-KR")
        #expect(resolution.decoderLanguageCode == nil)
        #expect(!resolution.isPinned)
    }

    @Test func customFallbackIsHonored() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: nil,
            systemLocaleIdentifier: nil,
            fallbackLocaleIdentifier: "en-US"
        )
        #expect(resolution.localeIdentifier == "en-US")
        #expect(resolution.decoderLanguageCode == nil)
        #expect(!resolution.isPinned)
    }
}
