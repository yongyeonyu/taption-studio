import Foundation

/// A named snapshot of a full `SubtitleStyleSettings` set. Presets let a user
/// bank several complete looks (colours, font, background, speaker chrome) and
/// re-apply any of them with a single tap, distinct from the single persisted
/// "user default" style handled by `SubtitleStyleUserSettingsStore`.
nonisolated struct SubtitleStylePreset: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let name: String
    let settings: SubtitleStyleSettings

    nonisolated init(id: String, name: String, settings: SubtitleStyleSettings) {
        self.id = id
        self.name = SubtitleStylePreset.normalizedName(name)
        self.settings = settings.normalized
    }

    nonisolated static let maximumNameLength = 40
    nonisolated static let fallbackName = "Preset"

    /// Trims whitespace, caps the length, and falls back to a non-empty label so
    /// a preset chip always has something to render.
    nonisolated static func normalizedName(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallbackName }
        return String(trimmed.prefix(maximumNameLength))
    }
}

/// Immutable-ish ordered collection of style presets with append/rename/remove
/// CRUD. Kept pure and value-typed (identity supplied by the caller, mirroring
/// `TimelineMarkerStore`) so it is trivially unit-testable and persists verbatim
/// as a JSON array.
nonisolated struct SubtitleStylePresetLibrary: Equatable, Codable, Sendable {
    private(set) var presets: [SubtitleStylePreset]

    nonisolated static let empty = SubtitleStylePresetLibrary(presets: [])
    nonisolated static let maximumPresetCount = 50

    nonisolated init(presets: [SubtitleStylePreset]) {
        self.presets = Self.normalizedPresets(presets)
    }

    nonisolated var isEmpty: Bool { presets.isEmpty }
    nonisolated var count: Int { presets.count }

    /// Appends a new preset built from a settings snapshot. Identity is supplied
    /// by the caller (the view/store generates the UUID) so the transform stays
    /// pure and deterministic. Adding past the cap keeps the earliest presets.
    nonisolated func adding(
        id: String,
        name: String,
        settings: SubtitleStyleSettings
    ) -> SubtitleStylePresetLibrary {
        var next = presets.filter { $0.id != id }
        next.append(SubtitleStylePreset(id: id, name: name, settings: settings))
        return SubtitleStylePresetLibrary(presets: next)
    }

    nonisolated func removing(id: String) -> SubtitleStylePresetLibrary {
        SubtitleStylePresetLibrary(presets: presets.filter { $0.id != id })
    }

    nonisolated func renaming(id: String, to name: String) -> SubtitleStylePresetLibrary {
        SubtitleStylePresetLibrary(
            presets: presets.map { preset in
                guard preset.id == id else { return preset }
                return SubtitleStylePreset(id: preset.id, name: name, settings: preset.settings)
            }
        )
    }

    nonisolated func updatingSettings(
        id: String,
        settings: SubtitleStyleSettings
    ) -> SubtitleStylePresetLibrary {
        SubtitleStylePresetLibrary(
            presets: presets.map { preset in
                guard preset.id == id else { return preset }
                return SubtitleStylePreset(id: preset.id, name: preset.name, settings: settings)
            }
        )
    }

    nonisolated func preset(withID id: String) -> SubtitleStylePreset? {
        presets.first { $0.id == id }
    }

    /// Drops entries with blank ids, keeps the last write per id (append-wins),
    /// preserves insertion order, and caps the total.
    private nonisolated static func normalizedPresets(
        _ presets: [SubtitleStylePreset]
    ) -> [SubtitleStylePreset] {
        var lastIndexByID: [String: Int] = [:]
        for (index, preset) in presets.enumerated() where !preset.id.isEmpty {
            lastIndexByID[preset.id] = index
        }
        var seen = Set<String>()
        var result: [SubtitleStylePreset] = []
        for (index, preset) in presets.enumerated() {
            guard !preset.id.isEmpty else { continue }
            guard lastIndexByID[preset.id] == index else { continue }
            guard seen.insert(preset.id).inserted else { continue }
            result.append(preset)
        }
        if result.count > maximumPresetCount {
            result = Array(result.prefix(maximumPresetCount))
        }
        return result
    }
}
