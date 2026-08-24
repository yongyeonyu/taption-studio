import Foundation
import Testing
@testable import Taption

struct EditorInterfaceSettingsStoreTests {
    @Test func loadOrCreateSavesDeviceLanguageDefaultOnlyOnFirstLaunch() throws {
        let suiteName = "EditorInterfaceSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = EditorInterfaceSettingsStore(defaults: defaults)
        let first = store.loadOrCreate(defaultSettings: .deviceLanguageDefault(deviceLocaleIdentifier: "ko-KR"))
        let second = store.loadOrCreate(defaultSettings: .deviceLanguageDefault(deviceLocaleIdentifier: "ja-JP"))

        #expect(first.voiceInputLocaleIdentifier == "ko-KR")
        #expect(first.displayedTextSizeStep == -2)
        #expect(first.textSizeStep == EditorInterfaceSettings.defaultTextSizeStep)
        #expect(second.voiceInputLocaleIdentifier == "ko-KR")
        #expect(store.hasSavedSettings)
    }

    @Test func waveformSettingsPersistAcrossSaveAndLoad() throws {
        let suiteName = "EditorInterfaceSettingsStoreTests.waveform.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = EditorInterfaceSettingsStore(defaults: defaults)
        let saved = EditorInterfaceSettings(
            voiceInputMicrophoneGainDecibels: 4,
            waveformFloor: 0.35,
            waveformHeightScale: 1.3
        )

        store.save(saved)
        let loaded = store.load()

        #expect(loaded.voiceInputMicrophoneGainDecibels == 4)
        #expect(abs(loaded.waveformFloor - 0.35) < 0.0001)
        #expect(abs(loaded.waveformHeightScale - 1.3) < 0.0001)
    }

    @Test func trackpadHorizontalSensitivityPersistsAcrossSaveAndLoad() throws {
        let suiteName = "EditorInterfaceSettingsStoreTests.trackpad-sensitivity.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = EditorInterfaceSettingsStore(defaults: defaults)
        let saved = EditorInterfaceSettings(trackpadHorizontalSensitivityStep: -4.5)

        store.save(saved)
        let loaded = store.load()

        #expect(loaded.trackpadHorizontalSensitivityStep == -4.5)
    }

    @Test func fastSearchMaximumRatePersistsAcrossSaveAndLoad() throws {
        let suiteName = "EditorInterfaceSettingsStoreTests.fast-search-maximum.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = EditorInterfaceSettingsStore(defaults: defaults)
        store.save(EditorInterfaceSettings(fastSearchMaximumRate: 4))

        #expect(store.load().fastSearchMaximumRate == 4)
    }

    @Test func zoomWindowDurationPersistsAcrossSaveAndLoad() throws {
        let suiteName = "EditorInterfaceSettingsStoreTests.zoom-window-duration.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = EditorInterfaceSettingsStore(defaults: defaults)
        let saved = EditorInterfaceSettings(zoomWindowDurationSeconds: 17)

        store.save(saved)
        let loaded = store.load()

        #expect(loaded.zoomWindowDurationSeconds == 17)
    }

    @Test func legacyWhiteModePreferenceFallsBackAndIsRemovedOnNextSave() throws {
        let suiteName = "EditorInterfaceSettingsStoreTests.white-mode.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = EditorInterfaceSettingsStore(defaults: defaults)
        let legacyData = try #require(
            #"{"whiteModeEnabled":true,"textSizeStep":1}"#.data(using: .utf8)
        )

        defaults.set(legacyData, forKey: "editor_interface_settings")
        let loaded = store.load()
        store.save(loaded)
        let savedData = try #require(defaults.data(forKey: "editor_interface_settings"))
        let savedObject = try #require(
            JSONSerialization.jsonObject(with: savedData) as? [String: Any]
        )

        #expect(!loaded.whiteModeEnabled)
        #expect(loaded.textSizeStep == 1)
        #expect(loaded.displayedTextSizeStep == 3)
        #expect(savedObject["whiteModeEnabled"] == nil)
    }
}
