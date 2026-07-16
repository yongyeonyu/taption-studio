import Foundation
import Testing
@testable import Taption

struct SubtitleStylePresetStoreTests {
    @Test func saveAndLoadPresetLibraryRoundTrips() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubtitleStylePresetStoreTests.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = SubtitleStylePresetStore(baseDirectoryURL: directoryURL)
        let library = SubtitleStylePresetLibrary.empty
            .adding(id: "a", name: "Neon", settings: SubtitleStyleSettings(textColorHex: "#39FF14"))
            .adding(id: "b", name: "Classic", settings: SubtitleStyleSettings(fontSize: 64))

        try store.save(library)
        #expect(store.hasSavedPresets)

        let loaded = store.load()
        #expect(loaded.count == 2)
        #expect(loaded.preset(withID: "a")?.name == "Neon")
        #expect(loaded.preset(withID: "a")?.settings.textColorHex == "#39FF14")
        #expect(loaded.preset(withID: "b")?.settings.fontSize == 64)
        #expect(loaded.presets.map(\.id) == ["a", "b"])
    }

    @Test func loadWithoutSavedFileReturnsEmpty() {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubtitleStylePresetStoreTests.empty.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = SubtitleStylePresetStore(baseDirectoryURL: directoryURL)
        #expect(!store.hasSavedPresets)
        #expect(store.load().isEmpty)
    }

    @Test func corruptPresetFileFallsBackToEmpty() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubtitleStylePresetStoreTests.corrupt.\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let store = SubtitleStylePresetStore(baseDirectoryURL: directoryURL)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try Data("not-json".utf8).write(to: store.presetsURL)

        #expect(store.load().isEmpty)
    }
}
