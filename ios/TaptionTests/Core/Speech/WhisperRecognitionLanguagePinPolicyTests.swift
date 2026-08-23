import Foundation
import Testing
@testable import Taption

struct WhisperRecognitionLanguagePinPolicyTests {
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
