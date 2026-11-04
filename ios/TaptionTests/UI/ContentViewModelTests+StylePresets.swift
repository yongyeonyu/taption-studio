import Foundation
import Testing
@testable import Taption

/// `STYPRS1104`: applying a preset changes only `subtitleStyleSettings`, is
/// undoable, and feeds preview, project snapshot and export from one value.
extension ContentViewModelTests {
    @Test func applyingPresetChangesOnlyStyleAndUndoRestoresIt() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SubtitleStyleUserSettingsStore(baseDirectoryURL: root)
        let model = ContentViewModel(previewMode: false, subtitleStyleUserSettingsStore: store)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.2, text: "First line", speaker: "S1"),
            SubtitleSegment(index: 2, start: 1.5, end: 2.75, text: "Second line", speaker: "S2")
        ]
        let subtitlesBefore = model.subtitles
        let clipsBefore = model.nleTimelineClips
        let styleBefore = model.subtitleStyleSettings.normalized
        #expect(!model.canUndoSubtitleEdit)

        var look = styleBefore
        look.textColorHex = "#FFCC00"
        look.fontSize = styleBefore.fontSize + 6
        look.isBackgroundEnabled = !styleBefore.isBackgroundEnabled
        let preset = SubtitleStylePreset(id: "brand-gold", name: "Brand Gold", settings: look)

        model.applySubtitleStylePreset(preset)

        #expect(model.subtitleStyleSettings == look.normalized)
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.subtitles.map(\.text) == ["First line", "Second line"])
        #expect(model.subtitles.map(\.start) == subtitlesBefore.map(\.start))
        #expect(model.subtitles.map(\.end) == subtitlesBefore.map(\.end))
        #expect(model.subtitles.map(\.speaker) == ["S1", "S2"])
        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.hasUnsavedSubtitleStyleChanges)
        #expect(model.canUndoSubtitleEdit)

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitleStyleSettings == styleBefore)
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.canRedoSubtitleEdit)

        // Applying an identical preset registers nothing.
        model.applySubtitleStylePreset(SubtitleStylePreset(id: "same", name: "Same", settings: styleBefore))
        #expect(!model.canUndoSubtitleEdit)
        #expect(model.subtitleStyleSettings == styleBefore)
    }

    @Test func previewProjectSnapshotAndExportResolveTheAppliedPreset() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SubtitleStyleUserSettingsStore(baseDirectoryURL: root)
        let model = ContentViewModel(previewMode: false, subtitleStyleUserSettingsStore: store)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "S1"),
            SubtitleSegment(index: 2, start: 1.2, end: 2, text: "World", speaker: "S2")
        ]
        var look = model.subtitleStyleSettings.normalized
        look.speakerS1ColorHex = "#FF0000"
        look.speakerS2ColorHex = "#00FF00"
        look.textColorHex = "#123456"
        let preset = SubtitleStylePreset(id: "kit-a", name: "Kit A", settings: look)
        let resolved = preset.settings.normalized

        model.applySubtitleStylePreset(preset)

        // Preview reads the live value.
        #expect(model.subtitleStyleSettings == resolved)
        // Project save/reopen snapshot carries the same value.
        #expect(model.currentProjectUserSettingsAsset.subtitleStyle == resolved)
        // The export paths pass `subtitleStyleSettings.normalized`: the SRT with
        // speaker colours produced by the model equals the formatter fed the
        // preset directly.
        let exported = model.srtExportContent(for: .speakerColorTags)
        let expected = SRTExport.contents(
            for: model.correctedSubtitlesForCurrentFPS(),
            speakerColorMode: .speakerColorTags,
            styleSettings: resolved
        )
        #expect(exported == expected)
        #expect(exported.contains("#FF0000") || exported.contains("ff0000"))
        // And it differs from the pre-preset rendering, so the comparison is live.
        var other = resolved
        other.speakerS1ColorHex = "#0000FF"
        #expect(exported != SRTExport.contents(
            for: model.correctedSubtitlesForCurrentFPS(),
            speakerColorMode: .speakerColorTags,
            styleSettings: other
        ))
    }
}
