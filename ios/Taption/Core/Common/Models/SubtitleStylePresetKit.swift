import Foundation

/// Versioned, project-independent container for a preset library: the same
/// document is the on-disk `style_presets.json` and the portable Brand Kit file
/// a user exports or imports (`STYPRS1104`). It carries only style values; no
/// subtitle text, timing, frames, speaker identity, paths or URLs.
nonisolated struct SubtitleStylePresetKit: Equatable, Sendable {
    nonisolated static let format = "finalier.style-presets"
    nonisolated static let currentSchemaVersion = 1
    /// Upper bound for any kit file the app reads (disk or import).
    nonisolated static let maximumBytes = 1_048_576
    nonisolated static let maximumNameLength = 60
    nonisolated static let defaultName = "FINALiER Brand Kit"
    nonisolated static let maximumIDLength = 64

    let schemaVersion: Int
    /// Monotonic save counter; every persisted write bumps it so preview,
    /// reopen and export can name the generation they resolved.
    let generation: Int
    let name: String
    let presets: [SubtitleStylePreset]

    nonisolated init(
        schemaVersion: Int = SubtitleStylePresetKit.currentSchemaVersion,
        generation: Int = 0,
        name: String = SubtitleStylePresetKit.defaultName,
        presets: [SubtitleStylePreset]
    ) {
        self.schemaVersion = schemaVersion
        self.generation = max(0, generation)
        self.name = Self.normalizedName(name)
        self.presets = SubtitleStylePresetLibrary(presets: presets).presets
    }

    nonisolated var library: SubtitleStylePresetLibrary {
        SubtitleStylePresetLibrary(presets: presets)
    }

    nonisolated static func normalizedName(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return defaultName }
        return String(trimmed.prefix(maximumNameLength))
    }

    /// Stable ids survive export/import verbatim when they are plain tokens;
    /// anything else is replaced so a crafted file cannot smuggle odd keys.
    nonisolated static func isValidPresetID(_ id: String) -> Bool {
        guard !id.isEmpty, id.count <= maximumIDLength else { return false }
        return id.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 0x30 && scalar.value <= 0x39)
                || (scalar.value >= 0x41 && scalar.value <= 0x5A)
                || (scalar.value >= 0x61 && scalar.value <= 0x7A)
                || scalar == "-" || scalar == "_" || scalar == "."
        }
    }

    nonisolated static func makePresetID() -> String {
        "preset-\(UUID().uuidString.lowercased())"
    }
}

nonisolated enum SubtitleStylePresetKitDecodeError: Error, Equatable {
    case exceedsMaximumBytes
    case malformed
    case unknownFormat
    case newerSchemaVersion(Int)
}

/// Strict codec for the kit document. Decoding tolerates the legacy bare
/// array (`[SubtitleStylePreset]`) the first preset store wrote, rejects any
/// other shape, refuses newer schema versions and clamps every style value
/// through `SubtitleStyleSettings.normalized`.
nonisolated enum SubtitleStylePresetKitCodec {
    private struct Document: Codable {
        var format: String
        var schemaVersion: Int
        var generation: Int?
        var name: String?
        var presets: [PresetRecord]
    }

    private struct PresetRecord: Codable {
        var id: String
        var name: String
        var settings: SubtitleStyleSettings
    }

    nonisolated static func encode(_ kit: SubtitleStylePresetKit) throws -> Data {
        let document = Document(
            format: SubtitleStylePresetKit.format,
            schemaVersion: kit.schemaVersion,
            generation: kit.generation,
            name: kit.name,
            presets: kit.presets.map {
                PresetRecord(id: $0.id, name: $0.name, settings: $0.settings)
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(document)
    }

    /// `makeReplacementID` supplies ids for records whose id is not a plain
    /// token; tests pass a deterministic generator.
    nonisolated static func decode(
        _ data: Data,
        makeReplacementID: () -> String = SubtitleStylePresetKit.makePresetID
    ) throws -> SubtitleStylePresetKit {
        guard data.count <= SubtitleStylePresetKit.maximumBytes else {
            throw SubtitleStylePresetKitDecodeError.exceedsMaximumBytes
        }
        let decoder = JSONDecoder()
        if let legacy = try? decoder.decode([PresetRecord].self, from: data) {
            return SubtitleStylePresetKit(
                generation: 0,
                presets: sanitized(legacy, makeReplacementID: makeReplacementID)
            )
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SubtitleStylePresetKitDecodeError.malformed
        }
        guard let format = object["format"] as? String,
              format == SubtitleStylePresetKit.format else {
            throw SubtitleStylePresetKitDecodeError.unknownFormat
        }
        guard let schemaVersion = object["schemaVersion"] as? Int, schemaVersion >= 0 else {
            throw SubtitleStylePresetKitDecodeError.malformed
        }
        guard schemaVersion <= SubtitleStylePresetKit.currentSchemaVersion else {
            throw SubtitleStylePresetKitDecodeError.newerSchemaVersion(schemaVersion)
        }
        let document: Document
        do {
            document = try decoder.decode(Document.self, from: data)
        } catch {
            throw SubtitleStylePresetKitDecodeError.malformed
        }
        return SubtitleStylePresetKit(
            schemaVersion: document.schemaVersion,
            generation: document.generation ?? 0,
            name: document.name ?? SubtitleStylePresetKit.defaultName,
            presets: sanitized(document.presets, makeReplacementID: makeReplacementID)
        )
    }

    private nonisolated static func sanitized(
        _ records: [PresetRecord],
        makeReplacementID: () -> String
    ) -> [SubtitleStylePreset] {
        records.prefix(SubtitleStylePresetLibrary.maximumPresetCount).map { record in
            SubtitleStylePreset(
                id: SubtitleStylePresetKit.isValidPresetID(record.id)
                    ? record.id
                    : makeReplacementID(),
                name: record.name,
                settings: record.settings.normalized
            )
        }
    }
}

extension SubtitleStylePresetLibrary {
    nonisolated struct MergeResult: Equatable, Sendable {
        let library: SubtitleStylePresetLibrary
        let addedCount: Int
        let updatedCount: Int
        let droppedCount: Int
    }

    /// Imports presets: an id already present is updated in place (a Brand Kit
    /// re-import refreshes the same presets), new ids append, and anything past
    /// the library cap is dropped and counted.
    nonisolated func merging(_ incoming: [SubtitleStylePreset]) -> MergeResult {
        var next = presets
        var added = 0
        var updated = 0
        var dropped = 0
        for preset in incoming {
            if let index = next.firstIndex(where: { $0.id == preset.id }) {
                next[index] = preset
                updated += 1
            } else if next.count < Self.maximumPresetCount {
                next.append(preset)
                added += 1
            } else {
                dropped += 1
            }
        }
        return MergeResult(
            library: SubtitleStylePresetLibrary(presets: next),
            addedCount: added,
            updatedCount: updated,
            droppedCount: dropped
        )
    }

    nonisolated func duplicating(
        id: String,
        newID: String,
        name: String
    ) -> SubtitleStylePresetLibrary {
        guard let source = preset(withID: id),
              let index = presets.firstIndex(where: { $0.id == id }) else { return self }
        var next = presets
        next.insert(
            SubtitleStylePreset(id: newID, name: name, settings: source.settings),
            at: index + 1
        )
        return SubtitleStylePresetLibrary(presets: next)
    }
}
