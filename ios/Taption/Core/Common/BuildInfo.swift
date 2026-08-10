import Foundation

/// Build provenance surfaced in the diagnostics log header so a captured log can
/// be tied to the exact source it was built from. The app target generates the
/// resource from Git on every build; these values are never hand-maintained.
enum BuildInfo {
    private nonisolated static let provenance: [String: String] = {
        guard let url = Bundle.main.url(
            forResource: "TaptionBuildProvenance",
            withExtension: "plist"
        ),
        let data = try? Data(contentsOf: url),
        let value = try? PropertyListSerialization.propertyList(
            from: data,
            options: [],
            format: nil
        ) as? [String: String] else {
            return [:]
        }
        return value
    }()

    /// Full Git SHA, with `-dirty` only for a build made from tracked edits.
    nonisolated static let commitSHA = provenance["commit_sha"] ?? "unavailable"

    /// Branch plus short SHA for quick visual identification in a device log.
    nonisolated static let buildTag = provenance["build_tag"] ?? "unavailable"

    /// Commit date (yyyy-MM-dd).
    nonisolated static let sourceDate = provenance["source_date"] ?? "unavailable"
}
