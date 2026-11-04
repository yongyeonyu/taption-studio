import Foundation

/// Narrow app bridge for Style Presets (`STYPRS1104`). The library, its
/// persistence and the overlay state live in
/// `UI/Release/Features/StylePresets/`; the model only applies a chosen preset
/// to the open document through the same `applySubtitleStyleSettings` path the
/// panel's Save uses, so preview, project reopen, burn-in and FCPXML export
/// read one `subtitleStyleSettings` value by construction.
extension ContentViewModel {
    /// Applies `preset` as an undoable style edit. Subtitle text, timing,
    /// frames and speaker identity are not touched: only `subtitleStyleSettings`
    /// changes, and undo restores the previous style.
    func applySubtitleStylePreset(_ preset: SubtitleStylePreset) {
        let before = subtitleStyleSettings.normalized
        let after = preset.settings.normalized
        applySubtitleStyleSettings(after)
        registerSubtitleStyleEdit(before: before, after: after)
        logAutomation(
            "subtitle_style_preset_applied",
            fields: [
                "preset_id": .string(preset.id),
                "changed": .bool(before != after),
                "status": .string("ok")
            ]
        )
    }
}
