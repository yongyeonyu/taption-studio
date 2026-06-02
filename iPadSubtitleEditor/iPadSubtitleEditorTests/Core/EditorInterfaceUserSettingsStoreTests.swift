import Foundation
import Testing
@testable import iPadSubtitleEditor

struct EditorInterfaceUserSettingsStoreTests {
    @Test func saveAndLoadUserEditorInterfaceSettingsFromFile() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        let saved = EditorInterfaceSettings(
            trackpadHorizontalSensitivityStep: -3,
            textSizeStep: 1,
            voiceInputMicrophoneGainDecibels: 4,
            waveformFloor: 0.35,
            waveformHeightScale: 1.25,
            waveformResolution: .high,
            voiceInputLocaleIdentifier: "ko-KR",
            playbackWidgetPosition: .topOfTouchpad,
            subtitleSaveFormat: .speakerColorTags
        )

        try store.save(saved)
        let loaded = store.load()

        #expect(store.hasSavedSettings)
        #expect(loaded.trackpadHorizontalSensitivityStep == -3)
        #expect(loaded.textSizeStep == 1)
        #expect(loaded.voiceInputMicrophoneGainDecibels == 4)
        #expect(abs(loaded.waveformFloor - 0.35) < 0.0001)
        #expect(abs(loaded.waveformHeightScale - 1.25) < 0.0001)
        #expect(loaded.waveformResolution == .high)
        #expect(loaded.voiceInputLocaleIdentifier == "ko-KR")
        #expect(loaded.playbackWidgetPosition == .topOfTouchpad)
        #expect(loaded.subtitleSaveFormat == .speakerColorTags)
    }

    @Test func corruptUserEditorInterfaceSettingsFallsBackSafely() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.corrupt.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try Data("not-json".utf8).write(to: store.settingsURL)

        let fallback = EditorInterfaceSettings(waveformResolution: .low)
        let loaded = store.load(defaultSettings: fallback)

        #expect(loaded.waveformResolution == .low)
        #expect(store.loadSavedSettings() == nil)
    }
}
