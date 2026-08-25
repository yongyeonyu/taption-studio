import Foundation
import TaptionThemeKit
import Testing
@testable import Taption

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

        let fallback = EditorInterfaceSettings(textSizeStep: 3)
        let loaded = store.load(defaultSettings: fallback)

        #expect(loaded.textSizeStep == 3)
        #expect(store.loadSavedSettings() == nil)
    }

    @Test func customThemeUsesVersionedStandaloneCatalogAndRoundTripsAllLeaves() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.custom.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        let custom = try EditorThemeCustomPalette.factorySeed()
        let saved = EditorInterfaceSettings().updatingCustomTheme(custom)

        try store.save(saved)

        let document = try JSONDecoder().decode(
            EditorInterfaceCustomThemeCatalogDocument.self,
            from: Data(contentsOf: store.customThemeCatalogURL)
        )
        #expect(document.schemaVersion == 1)
        #expect(document.customTheme.colors.count == 108)
        #expect(store.load().accentTheme == .custom)
        #expect(store.load().customTheme == custom)
    }

    @Test func missingCustomCatalogMigratesValidInlineTheme() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.migrateCustom.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        let custom = try EditorThemeCustomPalette.factorySeed()
        let legacySettings = EditorInterfaceSettings().updatingCustomTheme(custom)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try JSONEncoder().encode(legacySettings).write(to: store.settingsURL, options: .atomic)

        #expect(store.load().accentTheme == .custom)
        #expect(store.load().customTheme == custom)
        #expect(FileManager.default.fileExists(atPath: store.customThemeCatalogURL.path))
    }

    @Test func malformedCustomCatalogFailsClosedToObsidianGold() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.malformedCustom.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        let custom = try EditorThemeCustomPalette.factorySeed()
        let settings = EditorInterfaceSettings().updatingCustomTheme(custom)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try JSONEncoder().encode(settings).write(to: store.settingsURL, options: .atomic)

        try Data("not-json".utf8).write(to: store.customThemeCatalogURL, options: .atomic)
        #expect(store.load().accentTheme == .blue)
        #expect(store.load().customTheme == nil)
    }

    @Test func removingSavedSettingsAlsoRemovesCustomThemeCatalog() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.reset.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        try store.save(EditorInterfaceSettings().updatingCustomTheme(
            EditorThemeCustomPalette.factorySeed()
        ))

        try store.removeSavedSettings()

        #expect(!FileManager.default.fileExists(atPath: store.settingsURL.path))
        #expect(!FileManager.default.fileExists(atPath: store.customThemeCatalogURL.path))
        #expect(store.load().accentTheme == .blue)
    }
}
