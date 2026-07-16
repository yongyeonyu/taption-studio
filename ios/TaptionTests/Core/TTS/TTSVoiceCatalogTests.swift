import Foundation
import Testing
@testable import Taption

struct TTSVoiceCatalogTests {
    private func personal(_ id: String, _ lang: String) -> TTSVoiceDescriptor {
        TTSVoiceDescriptor(id: id, kind: .personal, name: id, languageBCP47: lang)
    }
    private func system(_ id: String, _ lang: String) -> TTSVoiceDescriptor {
        TTSVoiceDescriptor(id: id, kind: .system, name: id, languageBCP47: lang)
    }

    @Test func prefersAuthorizedPersonalVoiceForLanguage() {
        let catalog = TTSVoiceCatalog(
            voices: [personal("pv.ko", "ko-KR"), system("sys.ko", "ko-KR")],
            personalVoiceAuthorization: .authorized
        )
        let result = catalog.resolve(language: "ko-KR")
        #expect(result.voice?.id == "pv.ko")
        #expect(result.fallback == .none)
        #expect(!result.suggestsPersonalVoiceTraining)
    }

    @Test func fallsBackToSystemAndNudgesWhenPersonalNotAuthorized() {
        let catalog = TTSVoiceCatalog(
            voices: [personal("pv.ko", "ko-KR"), system("sys.ko", "ko-KR")],
            personalVoiceAuthorization: .notDetermined
        )
        let result = catalog.resolve(language: "ko")
        #expect(result.voice?.id == "sys.ko")
        #expect(result.fallback == .personalUnavailable)
        #expect(result.suggestsPersonalVoiceTraining)
    }

    @Test func unsupportedDeviceUsesSystemWithoutNudge() {
        let catalog = TTSVoiceCatalog(
            voices: [system("sys.ko", "ko-KR")],
            personalVoiceAuthorization: .unsupported
        )
        let result = catalog.resolve(language: "ko-KR")
        #expect(result.voice?.id == "sys.ko")
        #expect(result.fallback == .none)
        #expect(!result.suggestsPersonalVoiceTraining)
    }

    @Test func honorsPreferredVoiceWhenInstalled() {
        let catalog = TTSVoiceCatalog(
            voices: [system("sys.a", "en-US"), system("sys.b", "en-US")],
            personalVoiceAuthorization: .unsupported
        )
        let result = catalog.resolve(language: "en-US", preferredVoiceID: "sys.b")
        #expect(result.voice?.id == "sys.b")
        #expect(result.fallback == .none)
    }

    @Test func missingPreferredVoiceFallsBackToLanguageMatch() {
        let catalog = TTSVoiceCatalog(
            voices: [system("sys.en", "en-US")],
            personalVoiceAuthorization: .unsupported
        )
        let result = catalog.resolve(language: "en", preferredVoiceID: "sys.gone")
        #expect(result.voice?.id == "sys.en")
        #expect(result.fallback == .requestedVoiceMissing)
    }

    @Test func storedPersonalPreferenceIgnoredWhenDeauthorized() {
        let catalog = TTSVoiceCatalog(
            voices: [personal("pv.ko", "ko-KR"), system("sys.ko", "ko-KR")],
            personalVoiceAuthorization: .denied
        )
        let result = catalog.resolve(language: "ko", preferredVoiceID: "pv.ko")
        #expect(result.voice?.id == "sys.ko")
        #expect(result.fallback == .personalUnavailable)
    }

    @Test func noLanguageMatchTakesAnyVoice() {
        let catalog = TTSVoiceCatalog(
            voices: [system("sys.en", "en-US")],
            personalVoiceAuthorization: .unsupported
        )
        let result = catalog.resolve(language: "ja-JP")
        #expect(result.voice?.id == "sys.en")
        #expect(result.fallback == .languageUnavailable)
    }

    @Test func emptyCatalogResolvesToNil() {
        let catalog = TTSVoiceCatalog(voices: [], personalVoiceAuthorization: .unsupported)
        let result = catalog.resolve(language: "en")
        #expect(result.voice == nil)
        #expect(result.fallback == .languageUnavailable)
    }

    @Test func hasUsablePersonalVoiceRequiresAuthAndTraining() {
        #expect(TTSVoiceCatalog(voices: [personal("p", "ko-KR")], personalVoiceAuthorization: .authorized).hasUsablePersonalVoice)
        #expect(!TTSVoiceCatalog(voices: [personal("p", "ko-KR")], personalVoiceAuthorization: .denied).hasUsablePersonalVoice)
        #expect(!TTSVoiceCatalog(voices: [system("s", "ko-KR")], personalVoiceAuthorization: .authorized).hasUsablePersonalVoice)
    }
}
