import Foundation
import Testing
@testable import iPadSubtitleEditor

struct EditorInterfaceSettingsStoreTests {
    @Test func loadOrCreateSavesDeviceLanguageDefaultOnlyOnFirstLaunch() throws {
        let suiteName = "EditorInterfaceSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = EditorInterfaceSettingsStore(defaults: defaults)
        let first = store.loadOrCreate(defaultSettings: .deviceLanguageDefault(deviceLocaleIdentifier: "ko-KR"))
        let second = store.loadOrCreate(defaultSettings: .deviceLanguageDefault(deviceLocaleIdentifier: "ja-JP"))

        #expect(first.voiceInputLocaleIdentifier == "ko-KR")
        #expect(second.voiceInputLocaleIdentifier == "ko-KR")
        #expect(store.hasSavedSettings)
    }

    @Test func waveformSettingsPersistAcrossSaveAndLoad() throws {
        let suiteName = "EditorInterfaceSettingsStoreTests.waveform.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = EditorInterfaceSettingsStore(defaults: defaults)
        let saved = EditorInterfaceSettings(
            waveformFloor: 0.35,
            waveformHeightScale: 1.3,
            waveformResolution: .high
        )

        store.save(saved)
        let loaded = store.load()

        #expect(abs(loaded.waveformFloor - 0.35) < 0.0001)
        #expect(abs(loaded.waveformHeightScale - 1.3) < 0.0001)
        #expect(loaded.waveformResolution == .high)
    }
}
