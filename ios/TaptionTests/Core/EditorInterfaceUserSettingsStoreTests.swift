import Foundation
import TaptionThemeKit
import Testing
@testable import Taption

struct EditorInterfaceUserSettingsStoreTests {
    @Test func appKeyboardShortcutOverridesPersistVersionedAndResetIndependently() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.keyboard.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        let override = KeyboardShortcutCatalog.Override(
            actionID: "play_pause",
            chord: SpecialButtonKeyChord(keyInput: "q", modifiers: [.command])
        )

        try store.saveKeyboardShortcutOverrides([override])

        let document = try JSONDecoder().decode(
            KeyboardShortcutCatalog.PreferencesDocument.self,
            from: Data(contentsOf: store.keyboardShortcutPreferencesURL)
        )
        #expect(document.schemaVersion == KeyboardShortcutCatalog.PreferencesDocument.currentSchemaVersion)
        #expect(document.validated())
        #expect(store.loadKeyboardShortcutOverrides() == [override])
        #expect(KeyboardShortcutCatalog.activeOverrides(
            from: store.loadKeyboardShortcutOverrides(),
            projectChords: [override.chord]
        ).isEmpty)
        #expect(store.loadKeyboardShortcutOverrides() == [override])

        try store.resetKeyboardShortcutOverrides()
        #expect(!FileManager.default.fileExists(atPath: store.keyboardShortcutPreferencesURL.path))
        #expect(store.loadKeyboardShortcutOverrides().isEmpty)

        try Data("{\"schemaVersion\":99,\"overrides\":[]}".utf8)
            .write(to: store.keyboardShortcutPreferencesURL, options: .atomic)
        #expect(store.loadKeyboardShortcutOverrides().isEmpty)
    }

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
            subtitleSaveFormat: .speakerColorTags,
            showsVADRegions: true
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
        #expect(loaded.showsVADRegions)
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

    @Test func customThemeUsesVersionedUserCatalogAndRoundTripsAllLeaves() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.custom.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        let custom = try EditorThemeCustomPalette.factorySeed()
        let saved = EditorInterfaceSettings().updatingCustomTheme(custom)

        try store.save(saved)

        let document = try JSONDecoder().decode(
            EditorInterfaceUserThemeCatalogDocument.self,
            from: Data(contentsOf: store.userThemeCatalogURL)
        )
        #expect(document.schemaVersion == 1)
        #expect(document.themes.count == 1)
        #expect(document.themes[0].name == "My Theme")
        #expect(document.themes[0].palette.colors.count == 116)
        #expect(store.load().accentTheme == .custom)
        #expect(store.load().customTheme == custom)
        #expect(store.load().selectedUserThemeID == document.themes[0].id)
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
        #expect(FileManager.default.fileExists(atPath: store.userThemeCatalogURL.path))
    }

    @Test func corruptCustomCatalogPreservesEmbeddedSnapshotAndClearsSelection() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.malformedCustom.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        let custom = try EditorThemeCustomPalette.factorySeed()
        let selectedID = UUID()
        let settings = EditorInterfaceSettings(textSizeStep: 3)
            .updatingCustomTheme(custom)
            .updatingSelectedUserThemeID(selectedID)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try JSONEncoder().encode(settings).write(to: store.settingsURL, options: .atomic)

        try Data("not-json".utf8).write(to: store.userThemeCatalogURL, options: .atomic)
        let loaded = store.load()
        #expect(loaded.accentTheme == .custom)
        #expect(loaded.customTheme == custom)
        #expect(loaded.selectedUserThemeID == nil)
        #expect(loaded.textSizeStep == 3)

        let builtInSettings = settings.updatingAccentTheme(.green)
        try JSONEncoder().encode(builtInSettings).write(to: store.settingsURL, options: .atomic)
        let builtInLoaded = store.load()
        #expect(builtInLoaded.accentTheme == .green)
        #expect(builtInLoaded.customTheme == custom)
        #expect(builtInLoaded.selectedUserThemeID == nil)
    }

    @Test func savingSettingsDoesNotOverwriteACorruptUserThemeCatalog() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditorInterfaceUserSettingsStoreTests.preserveCorrupt.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = EditorInterfaceUserSettingsStore(baseDirectoryURL: directoryURL)
        let corruptData = Data("not-json".utf8)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try corruptData.write(to: store.userThemeCatalogURL, options: .atomic)

        let custom = try EditorThemeCustomPalette.factorySeed()
        #expect(throws: EditorInterfaceUserThemeCatalogError.corruptPersistedCatalog) {
            try store.save(EditorInterfaceSettings().updatingCustomTheme(custom))
        }
        #expect(try Data(contentsOf: store.userThemeCatalogURL) == corruptData)
        #expect(!store.hasSavedSettings)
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
        #expect(!FileManager.default.fileExists(atPath: store.userThemeCatalogURL.path))
        #expect(!FileManager.default.fileExists(atPath: store.customThemeCatalogURL.path))
        #expect(store.load().accentTheme == .blue)
    }

    @Test func userThemeCatalogSupportsRenameEditDuplicateAndDelete() throws {
        let custom = try EditorThemeCustomPalette.factorySeed()
        let alternate = try EditorThemeCustomPalette(
            schemaVersion: custom.schemaVersion,
            baseThemeID: custom.baseThemeID,
            appearanceFamily: custom.appearanceFamily,
            splitArrangement: custom.splitArrangement,
            colors: custom.colors.merging([
                EditorThemeColorID.accentSignature + ".onDark": "#FFB347"
            ]) { _, new in new }
        )
        let createdAt = Date(timeIntervalSince1970: 1_000)
        let first = try EditorInterfaceUserTheme(
            name: "  Studio   Night ",
            palette: custom,
            createdAt: createdAt,
            modifiedAt: createdAt
        )
        let catalog = try EditorInterfaceUserThemeCatalogDocument(themes: [first])
        #expect(catalog.themes[0].name == "Studio Night")
        #expect(throws: EditorInterfaceUserThemeCatalogError.duplicateName("studio night")) {
            try catalog.inserting(name: "studio night", palette: custom)
        }

        let copied = try catalog.inserting(
            name: "studio night",
            palette: alternate,
            now: Date(timeIntervalSince1970: 2_000),
            duplicateNamePolicy: .saveAsCopy
        )
        #expect(copied.catalog.themes.count == 2)
        #expect(copied.theme.name == "studio night (Copy)")
        #expect(copied.theme.id != first.id)

        let renamed = try copied.catalog.updating(
            id: first.id,
            name: "Studio Dawn",
            palette: alternate,
            now: Date(timeIntervalSince1970: 3_000)
        )
        #expect(renamed.theme.id == first.id)
        #expect(renamed.theme.createdAt == createdAt)
        #expect(renamed.theme.modifiedAt == Date(timeIntervalSince1970: 3_000))
        let deleted = try renamed.catalog.deleting(id: copied.theme.id)
        #expect(deleted.themes.map { $0.name } == ["Studio Dawn"])
    }

    @Test func selectingBuiltInThemeClearsPersonalSelection() throws {
        let custom = try EditorThemeCustomPalette.factorySeed()
        let id = UUID()
        let settings = EditorInterfaceSettings()
            .updatingCustomTheme(custom)
            .updatingSelectedUserThemeID(id)
        let builtIn = settings.updatingAccentTheme(.violetNoir)
        #expect(builtIn.accentTheme == .violetNoir)
        #expect(builtIn.selectedUserThemeID == nil)
    }

    @Test func defaultApplicationSupportStoreSavesAndReloadsSettings() throws {
        let store = EditorInterfaceUserSettingsStore()
        let previousData = try? Data(contentsOf: store.settingsURL)
        defer {
            if let previousData {
                try? previousData.write(to: store.settingsURL, options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: store.settingsURL)
            }
        }
        let saved = EditorInterfaceSettings(waveformVADPresetLevel: 11)
        do {
            try store.save(saved)
        } catch {
            let ns = error as NSError
            Issue.record("save failed base=\(store.baseDirectoryURL.path) domain=\(ns.domain) code=\(ns.code) userInfo=\(ns.userInfo)")
            throw error
        }
        let loaded = store.load()
        #expect(loaded.waveformVADPresetLevel == 11)
    }
}
