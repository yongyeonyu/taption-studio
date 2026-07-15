import Foundation
import Testing
@testable import Taption

struct WhisperRecognitionLanguagePinPolicyTests {
    @Test func explicitProjectLanguageIsPinned() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: "ja-JP",
            systemLocaleIdentifier: "en-US"
        )
        #expect(resolution.localeIdentifier == "ja-JP")
        #expect(resolution.isPinned)
    }

    @Test func projectLanguageCanonicalizedFromPrimarySubtag() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: "en_GB",
            systemLocaleIdentifier: "ko-KR"
        )
        #expect(resolution.localeIdentifier == "en-US")
        #expect(resolution.isPinned)
    }

    @Test func automaticFallsBackToDeviceLanguage() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: nil,
            systemLocaleIdentifier: "en-US"
        )
        // A non-Korean device on "Automatic" no longer forces Korean.
        #expect(resolution.localeIdentifier == "en-US")
        #expect(!resolution.isPinned)
    }

    @Test func automaticEmptyStringTreatedAsUnset() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: "",
            systemLocaleIdentifier: "ja-JP"
        )
        #expect(resolution.localeIdentifier == "ja-JP")
        #expect(!resolution.isPinned)
    }

    @Test func unrecognizedDeviceLocaleUsesHistoricalDefault() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: nil,
            systemLocaleIdentifier: "sw-KE" // Swahili — not in the recognition catalog
        )
        #expect(resolution.localeIdentifier == "ko-KR")
        #expect(!resolution.isPinned)
    }

    @Test func customFallbackIsHonored() {
        let resolution = WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: nil,
            systemLocaleIdentifier: nil,
            fallbackLocaleIdentifier: "en-US"
        )
        #expect(resolution.localeIdentifier == "en-US")
        #expect(!resolution.isPinned)
    }
}
