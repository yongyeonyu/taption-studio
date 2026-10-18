import Foundation
import TaptionFileSupportKit

/// Explicit per-project opt-in marker for the source-domain subtitle structure
/// (the caption producer/playlist split of `NLESourceSubtitleDomain`).
///
/// The owner's gate is absolute: the new structure applies ONLY to projects
/// created on it. A legacy project bundle simply has no marker file, every
/// reader here fails closed to `false`, and the legacy subtitle pipeline runs
/// without a single changed line. The marker is written into the project's
/// working set (and so into the next `.finalier` generation) by the first save
/// of a newly created project and never retrofitted onto an existing project.
///
/// The marker deliberately lives beside the other sidecar assets rather than
/// inside `TaptionProjectUserSettingsAsset`: user settings are rewritten on
/// every save from live editor state, while this marker is a create-time fact
/// about the project's storage structure.
nonisolated enum AISSProjectSourceSubtitleStructureMarker {
    static let filename = "source-subtitle-structure.json"
    static let schema = "taption.project.source_subtitle_structure.v1"

    /// Format generation. Bumping it fails closed against markers written by an
    /// earlier generation without needing a schema change.
    static let saveGeneration = 1

    struct Payload: Codable, Equatable, Sendable {
        let schema: String
        let saveGeneration: Int
        let enabled: Bool

        enum CodingKeys: String, CodingKey {
            case schema
            case enabled
            case saveGeneration = "save_generation"
        }
    }

    static func url(projectURL: URL) -> URL {
        FinalierProjectPaths.workingDirectory(for: projectURL)
            .appendingPathComponent(filename)
    }

    /// Writes the enabled marker for a newly created project bundle.
    /// Temp-stage + readback + atomic replace, matching the sibling asset
    /// stores, so a torn write can never leave a corrupt marker that would
    /// silently flip a project between structures.
    @discardableResult
    static func writeEnabled(
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        let payload = Payload(schema: schema, saveGeneration: saveGeneration, enabled: true)
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySortedUnescaped)
        guard let data = try? encoder.encode(payload) else { return false }
        let markerURL = url(projectURL: projectURL)
        let directory = markerURL.deletingLastPathComponent()
        let stagedURL = directory
            .appendingPathComponent("\(filename).tmp-\(UUID().uuidString)")
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: stagedURL)
            let readback = try Data(contentsOf: stagedURL)
            guard readback == data,
                  (try? JSONDecoder().decode(Payload.self, from: readback)) == payload else {
                try? fileManager.removeItem(at: stagedURL)
                return false
            }
            if fileManager.fileExists(atPath: markerURL.path) {
                _ = try fileManager.replaceItemAt(markerURL, withItemAt: stagedURL)
            } else {
                try fileManager.moveItem(at: stagedURL, to: markerURL)
            }
            return true
        } catch {
            try? fileManager.removeItem(at: stagedURL)
            return false
        }
    }

    /// Fail-closed structure detection: `true` only for a readable, well-formed
    /// marker of this exact schema and generation with `enabled == true`.
    /// Missing file (every legacy project), corrupt bytes, foreign schema and
    /// future/past generations all answer `false` — the legacy pipeline.
    static func isEnabled(
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        let markerURL = url(projectURL: projectURL)
        guard fileManager.fileExists(atPath: markerURL.path),
              let data = try? Data(contentsOf: markerURL),
              let payload = try? JSONDecoder().decode(Payload.self, from: data) else {
            return false
        }
        return payload.schema == schema
            && payload.saveGeneration == saveGeneration
            && payload.enabled
    }
}
