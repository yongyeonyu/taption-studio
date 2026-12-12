import Foundation
import Testing
@testable import Taption

/// Owner 2026-11-30 20:02: the engine choice is a device-persisted setting, and
/// changing it must not touch any other preference or the subtitle document.
struct EditorInterfaceSettingsSpeechRecognitionEngineTests {
    @Test func engineDefaultsToAuto() {
        #expect(EditorInterfaceSettings().speechRecognitionEngine == .auto)
        #expect(EditorInterfaceSettings.defaultSpeechRecognitionEngine == .auto)
    }

    @Test func engineIsPersistedByTheSettingsStore() throws {
        let suiteName = "EditorInterfaceSettingsEngineTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = EditorInterfaceSettingsStore(defaults: defaults)

        store.save(EditorInterfaceSettings().updatingSpeechRecognitionEngine(.deepgram))
        #expect(store.load().speechRecognitionEngine == .deepgram)

        store.save(EditorInterfaceSettings().updatingSpeechRecognitionEngine(.whisper))
        #expect(store.load().speechRecognitionEngine == .whisper)
    }

    @Test func unknownStoredEngineFallsBackToAutoWithoutLosingOtherPreferences() throws {
        let encoded = try JSONEncoder().encode(
            EditorInterfaceSettings(voiceInputMicrophoneGainDecibels: 3)
        )
        var object = try #require(
            try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        object["speechRecognitionEngine"] = "assemblyAI"
        let data = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(decoded.speechRecognitionEngine == .auto)
        #expect(decoded.voiceInputMicrophoneGainDecibels == 3)
    }

    @Test func changingEngineChangesNothingElse() throws {
        let base = EditorInterfaceSettings()
        let changed = base.updatingSpeechRecognitionEngine(.deepgram)
        #expect(changed.speechRecognitionEngine == .deepgram)
        #expect(changed != base)

        var baseFields = try #require(
            try JSONSerialization.jsonObject(
                with: JSONEncoder().encode(base)
            ) as? [String: Any]
        )
        var changedFields = try #require(
            try JSONSerialization.jsonObject(
                with: JSONEncoder().encode(changed)
            ) as? [String: Any]
        )
        #expect(baseFields["speechRecognitionEngine"] as? String == "auto")
        #expect(changedFields["speechRecognitionEngine"] as? String == "deepgram")
        baseFields.removeValue(forKey: "speechRecognitionEngine")
        changedFields.removeValue(forKey: "speechRecognitionEngine")
        #expect(
            NSDictionary(dictionary: baseFields)
                .isEqual(to: changedFields)
        )
    }

    @Test func everyEngineOptionIsKnownToTheSettingsCard() {
        #expect(
            EditorInterfaceSettings.SpeechRecognitionEngine.allCases
                == [.auto, .whisper, .deepgram]
        )
    }
}
