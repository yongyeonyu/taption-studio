import Foundation
import Testing
@testable import Taption

/// The explicit new-structure gate: only a bundle carrying a valid marker
/// answers `enabled`, and every degraded form — missing (all legacy
/// projects), corrupt, foreign schema, foreign generation, disabled — fails
/// closed to the legacy pipeline.
struct AISSProjectSourceSubtitleStructureMarkerTests {
    private static func makeProjectURL() throws -> URL {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(
                "source-subtitle-marker-\(UUID().uuidString)",
                isDirectory: true
            )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("project.fcpxml")
    }

    @Test("A written marker round-trips to enabled")
    func markerRoundTrips() throws {
        let projectURL = try Self.makeProjectURL()
        #expect(AISSProjectSourceSubtitleStructureMarker.writeEnabled(projectURL: projectURL))
        #expect(AISSProjectSourceSubtitleStructureMarker.isEnabled(projectURL: projectURL))
    }

    @Test("Rewriting the marker is idempotent")
    func markerRewriteIsIdempotent() throws {
        let projectURL = try Self.makeProjectURL()
        #expect(AISSProjectSourceSubtitleStructureMarker.writeEnabled(projectURL: projectURL))
        let firstBytes = try Data(
            contentsOf: AISSProjectSourceSubtitleStructureMarker.url(projectURL: projectURL)
        )
        #expect(AISSProjectSourceSubtitleStructureMarker.writeEnabled(projectURL: projectURL))
        let secondBytes = try Data(
            contentsOf: AISSProjectSourceSubtitleStructureMarker.url(projectURL: projectURL)
        )
        #expect(firstBytes == secondBytes)
        #expect(AISSProjectSourceSubtitleStructureMarker.isEnabled(projectURL: projectURL))
    }

    @Test("A legacy bundle (no marker) is not enabled")
    func missingMarkerIsLegacy() throws {
        let projectURL = try Self.makeProjectURL()
        #expect(!AISSProjectSourceSubtitleStructureMarker.isEnabled(projectURL: projectURL))
    }

    @Test("A corrupt marker fails closed")
    func corruptMarkerFailsClosed() throws {
        let projectURL = try Self.makeProjectURL()
        let markerURL = AISSProjectSourceSubtitleStructureMarker.url(projectURL: projectURL)
        try FileManager.default.createDirectory(
            at: markerURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("not json".utf8).write(to: markerURL)
        #expect(!AISSProjectSourceSubtitleStructureMarker.isEnabled(projectURL: projectURL))
    }

    @Test("A foreign schema or generation fails closed")
    func foreignSchemaOrGenerationFailsClosed() throws {
        let projectURL = try Self.makeProjectURL()
        let markerURL = AISSProjectSourceSubtitleStructureMarker.url(projectURL: projectURL)
        try FileManager.default.createDirectory(
            at: markerURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(
            #"{"enabled":true,"save_generation":1,"schema":"taption.project.other.v9"}"#.utf8
        ).write(to: markerURL)
        #expect(!AISSProjectSourceSubtitleStructureMarker.isEnabled(projectURL: projectURL))

        try Data(
            #"{"enabled":true,"save_generation":99,"schema":"taption.project.source_subtitle_structure.v1"}"#.utf8
        ).write(to: markerURL)
        #expect(!AISSProjectSourceSubtitleStructureMarker.isEnabled(projectURL: projectURL))
    }

    @Test("An explicitly disabled marker fails closed")
    func disabledMarkerFailsClosed() throws {
        let projectURL = try Self.makeProjectURL()
        let markerURL = AISSProjectSourceSubtitleStructureMarker.url(projectURL: projectURL)
        try FileManager.default.createDirectory(
            at: markerURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(
            #"{"enabled":false,"save_generation":1,"schema":"taption.project.source_subtitle_structure.v1"}"#.utf8
        ).write(to: markerURL)
        #expect(!AISSProjectSourceSubtitleStructureMarker.isEnabled(projectURL: projectURL))
    }
}
