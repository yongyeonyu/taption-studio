import Foundation
import Testing
@testable import Taption

struct SubtitleStyleUserSettingsStoreTests {
    @Test func saveAndLoadUserSubtitleStyleSettingsFromFile() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubtitleStyleUserSettingsStoreTests.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = SubtitleStyleUserSettingsStore(baseDirectoryURL: directoryURL)
        var saved = SubtitleStyleSettings(
            usesSpeakerColorTags: true,
            textColorHex: "#39FF14",
            borderColorHex: "#123456",
            shadowColorHex: "#654321",
            backgroundColorHex: "#F6D6AD",
            speakerS1ColorHex: "#ABCDEF",
            speakerS2ColorHex: "#111111",
            speakerS3ColorHex: "#222222"
        )
        saved.setSpeakerAvatarBackgroundColorHex("#334455", for: 2)
        saved.setSpeakerAvatarBorderStyle(
            SpeakerAvatarBorderStyle(
                lineStyle: .dotted,
                colorHex: "#AABBCC",
                width: 6
            ),
            for: 2
        )

        try store.save(saved)
        let loaded = store.load()

        #expect(store.hasSavedSettings)
        #expect(loaded.textColorHex == "#39FF14")
        #expect(loaded.borderColorHex == "#123456")
        #expect(loaded.shadowColorHex == "#654321")
        #expect(loaded.backgroundColorHex == "#F6D6AD")
        #expect(loaded.speakerS1ColorHex == "#ABCDEF")
        #expect(loaded.speakerS2ColorHex == "#111111")
        #expect(loaded.speakerS3ColorHex == "#222222")
        #expect(loaded.usesSpeakerColorTags)
        #expect(loaded.speakerAvatarBackgroundColorHex(for: 2) == "#334455")
        #expect(loaded.speakerAvatarBorderStyle(for: 2).lineStyle == .dotted)
        #expect(loaded.speakerAvatarBorderStyle(for: 2).colorHex == "#AABBCC")
        #expect(loaded.speakerAvatarBorderStyle(for: 2).width == 6)
    }

    @Test func corruptUserSubtitleStyleSettingsFallsBackSafely() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubtitleStyleUserSettingsStoreTests.corrupt.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = SubtitleStyleUserSettingsStore(baseDirectoryURL: directoryURL)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try Data("not-json".utf8).write(to: store.settingsURL)

        let fallback = SubtitleStyleSettings(textColorHex: "#00B7FF")
        let loaded = store.load(defaultSettings: fallback)

        #expect(loaded.textColorHex == "#00B7FF")
    }
}
