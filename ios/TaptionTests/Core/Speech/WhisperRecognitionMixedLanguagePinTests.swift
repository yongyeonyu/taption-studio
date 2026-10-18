import Foundation
import Testing
@testable import Taption

/// Device evidence (iPad, 2026-10-19): Korean narration with English product
/// names was detected as English at 0.75-0.84 and pinned, so Whisper translated
/// the Korean speech into English with automatic translation turned off.
struct WhisperRecognitionMixedLanguagePinTests {
    @Test func uncertainEnglishDetectionKeepsDeviceKoreanWhenKoreanIsPlausible() {
        let pinned = WhisperRecognitionLanguageResolver.pinnableDetectedLanguage(
            detectedCode: "en", probabilities: ["en": -0.28, "ko": -1.9], hintLocaleIdentifier: "ko-KR")
        #expect(pinned == "ko")
    }

    @Test func nearCertainDetectionOfAnotherLanguageStillWins() {
        let pinned = WhisperRecognitionLanguageResolver.pinnableDetectedLanguage(
            detectedCode: "en", probabilities: ["en": -0.02, "ko": -4.0], hintLocaleIdentifier: "ko-KR")
        #expect(pinned == "en")
    }

    @Test func implausibleHintLanguageDoesNotOverrideDetection() {
        let pinned = WhisperRecognitionLanguageResolver.pinnableDetectedLanguage(
            detectedCode: "en", probabilities: ["en": -0.3, "ko": -7.0], hintLocaleIdentifier: "ko-KR")
        #expect(pinned == "en")
    }

    @Test func matchingHintAndPlainProbabilitiesAreHandled() {
        #expect(WhisperRecognitionLanguageResolver.pinnableDetectedLanguage(
            detectedCode: "ko", probabilities: ["ko": 0.6], hintLocaleIdentifier: "ko-KR") == "ko")
        #expect(WhisperRecognitionLanguageResolver.pinnableDetectedLanguage(
            detectedCode: "en", probabilities: ["en": 0.7, "ko": 0.2], hintLocaleIdentifier: "ko-KR") == "ko")
        #expect(WhisperRecognitionLanguageResolver.pinnableDetectedLanguage(
            detectedCode: "fr", probabilities: ["fr": 0.7, "ko": 0.2], hintLocaleIdentifier: "ko-KR") == "ko")
    }

    @Test func unsupportedHintLanguageIsNeverForced() {
        #expect(WhisperRecognitionLanguageResolver.pinnableDetectedLanguage(
            detectedCode: "en", probabilities: ["en": -0.3, "de": -1.0], hintLocaleIdentifier: "de-DE") == "en")
    }
}
