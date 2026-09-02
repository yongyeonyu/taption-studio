import Foundation
import TaptionProjectFormatKit
import Testing
@testable import Taption

/// Owner V1: on-disk rename / duplicate of a managed `.fcpxml` project.
///
/// The fixture mirrors the REAL disk shape `TaptionFCPXMLProjectWriter`
/// produces: the project file is FCPXML (XML, not JSON), and the assets
/// directory carries `manifest.json` (schema `taption.fcpxml_project_assets.v1`),
/// the stem-derived canonical `<stem>.srt`, `taption-project.json`, and
/// per-track files under `subtitles/`. The previous fixture wrote JSON into
/// the `.fcpxml`, which let a JSON-parse of the XML project file pass in
/// tests while throwing on every real project — hiding the owner-reported
/// "rename does nothing" defect. Runs device-free in a temp directory.
struct LocalAISSProjectStoreRenameDuplicateTests {
    private static let fixtureXML = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE fcpxml>
    <fcpxml version="1.10">
      <resources>
        <asset id="r2" name="video">
          <media-rep kind="original-media" src="video.mov"/>
        </asset>
      </resources>
    </fcpxml>
    """

    private func makeTempProjectDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-rename-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
    }

    @discardableResult
    private func writeProject(stem: String, in directory: URL) throws -> URL {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let projectFolder = directory.appendingPathComponent(stem, isDirectory: true)
        try fileManager.createDirectory(at: projectFolder, withIntermediateDirectories: false)
        let projectURL = projectFolder.appendingPathComponent("\(stem).fcpxml")
        try Self.fixtureXML.write(to: projectURL, atomically: true, encoding: .utf8)

        let assets = projectFolder.appendingPathComponent("\(stem).assets", isDirectory: true)
        let subtitles = assets.appendingPathComponent("subtitles", isDirectory: true)
        try fileManager.createDirectory(at: subtitles, withIntermediateDirectories: true)
        let canonicalSRT = assets.appendingPathComponent("\(stem).srt")
        try "1\n00:00:00,000 --> 00:00:01,000\nHello\n".write(
            to: canonicalSRT,
            atomically: true,
            encoding: .utf8
        )
        try #"{"schema":"fixture-sidecar"}"#.write(
            to: SubtitleMetadataSidecar.sidecarURL(forSRTURL: canonicalSRT),
            atomically: true,
            encoding: .utf8
        )
        try "1\n00:00:00,000 --> 00:00:01,000\nTrack\n".write(
            to: subtitles.appendingPathComponent("final.srt"),
            atomically: true,
            encoding: .utf8
        )
        try #"{"schema":"fixture"}"#.write(
            to: assets.appendingPathComponent("taption-project.json"),
            atomically: true,
            encoding: .utf8
        )

        let manifest = TaptionFCPXMLProjectManifest(
            projectFilename: "\(stem).fcpxml",
            policyVersion: "fixture-policy",
            policySHA256: "fixture-sha",
            entries: [
                TaptionFCPXMLProjectManifest.Entry(
                    relativePath: "../\(stem).fcpxml",
                    role: "canonical_fcpxml",
                    sha256: "aa",
                    byteSize: 1
                ),
                TaptionFCPXMLProjectManifest.Entry(
                    relativePath: "\(stem).srt",
                    role: "canonical_srt",
                    sha256: "bb",
                    byteSize: 2
                ),
                TaptionFCPXMLProjectManifest.Entry(
                    relativePath: "taption-project.json",
                    role: "taption_project_state",
                    sha256: "cc",
                    byteSize: 3
                )
            ]
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(
            to: assets.appendingPathComponent("manifest.json"),
            options: .atomic
        )
        return projectURL
    }

    private func manifest(forProjectAt projectURL: URL) throws -> TaptionFCPXMLProjectManifest {
        let manifestURL = TaptionFCPXMLProjectWriter.manifestURL(for: projectURL)
        let data = try Data(contentsOf: manifestURL)
        return try JSONDecoder().decode(TaptionFCPXMLProjectManifest.self, from: data)
    }

    @Test func renameMovesFileAssetsAndStemSidecarsAndRewritesManifest() throws {
        let directory = makeTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = try writeProject(stem: "My Project", in: directory)

        let renamed = try store.renameProject(at: original, to: "Renamed Project")

        let newURL = try #require(renamed)
        #expect(newURL.lastPathComponent == "Renamed Project.fcpxml")
        #expect(newURL.deletingLastPathComponent().lastPathComponent == "Renamed Project")
        #expect(!FileManager.default.fileExists(atPath: original.path))
        #expect(!FileManager.default.fileExists(
            atPath: directory.appendingPathComponent("My Project").path
        ))
        #expect(FileManager.default.fileExists(atPath: newURL.path))

        // The FCPXML content moved byte-for-byte — no parsing, no rewrite.
        #expect(try String(contentsOf: newURL, encoding: .utf8) == Self.fixtureXML)

        // Stem-derived canonical SRT was renamed with the project; fixed-name
        // and per-track files stayed put.
        let newAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: newURL)
        let renamedSRT = newAssets.appendingPathComponent("Renamed Project.srt")
        let oldSRT = newAssets.appendingPathComponent("My Project.srt")
        #expect(FileManager.default.fileExists(atPath: renamedSRT.path))
        #expect(!FileManager.default.fileExists(atPath: oldSRT.path))
        #expect(FileManager.default.fileExists(
            atPath: SubtitleMetadataSidecar.sidecarURL(forSRTURL: renamedSRT).path
        ))
        #expect(!FileManager.default.fileExists(
            atPath: SubtitleMetadataSidecar.sidecarURL(forSRTURL: oldSRT).path
        ))
        #expect(FileManager.default.fileExists(atPath: newAssets.appendingPathComponent("subtitles/final.srt").path))
        #expect(FileManager.default.fileExists(atPath: newAssets.appendingPathComponent("taption-project.json").path))

        // Manifest name fields follow the new stem; roles and hashes survive.
        let rewritten = try manifest(forProjectAt: newURL)
        #expect(rewritten.projectFilename == "Renamed Project.fcpxml")
        #expect(rewritten.entries.map(\.relativePath) == [
            "../Renamed Project.fcpxml",
            "Renamed Project.srt",
            "taption-project.json"
        ])
        #expect(rewritten.entries.map(\.sha256) == ["aa", "bb", "cc"])
    }

    @Test func renameToSameNameIsANoOp() throws {
        let directory = makeTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = try writeProject(stem: "Stable", in: directory)

        let result = try store.renameProject(at: original, to: "Stable")

        #expect(result?.standardizedFileURL == original.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: original.path))
    }

    @Test func renameAvoidsCollidingWithAnExistingProject() throws {
        let directory = makeTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        try writeProject(stem: "Taken", in: directory)
        let original = try writeProject(stem: "Source", in: directory)

        let renamed = try store.renameProject(at: original, to: "Taken")

        let newURL = try #require(renamed)
        // The existing "Taken" project is untouched; the rename lands on a
        // suffixed stem instead of clobbering it.
        #expect(newURL.lastPathComponent != "Taken.fcpxml")
        #expect(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent("Taken/Taken.fcpxml").path
        ))
        #expect(FileManager.default.fileExists(atPath: newURL.path))
        #expect(newURL.deletingLastPathComponent().deletingLastPathComponent() == directory)
    }

    @Test func duplicateCopiesFileAndAssetsUnderNewNameAndKeepsOriginal() throws {
        let directory = makeTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = try writeProject(stem: "Original", in: directory)

        let duplicated = try store.duplicateProject(at: original)

        let copyURL = try #require(duplicated)
        // Original is fully preserved, canonical SRT included.
        #expect(FileManager.default.fileExists(atPath: original.path))
        let originalAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: original)
        #expect(FileManager.default.fileExists(atPath: originalAssets.appendingPathComponent("Original.srt").path))
        #expect(FileManager.default.fileExists(atPath: originalAssets.appendingPathComponent("subtitles/final.srt").path))

        // Copy exists with its own assets tree, re-stemmed SRT and manifest.
        #expect(copyURL.lastPathComponent == "Original copy.fcpxml")
        #expect(copyURL.deletingLastPathComponent().lastPathComponent == "Original copy")
        let copyAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: copyURL)
        #expect(FileManager.default.fileExists(atPath: copyAssets.appendingPathComponent("Original copy.srt").path))
        #expect(FileManager.default.fileExists(atPath: copyAssets.appendingPathComponent("subtitles/final.srt").path))
        let copyManifest = try manifest(forProjectAt: copyURL)
        #expect(copyManifest.projectFilename == "Original copy.fcpxml")
        #expect(copyManifest.entries.map(\.relativePath).contains("Original copy.srt"))
    }

    @Test func duplicatingTwiceProducesDistinctSuffixedCopies() throws {
        let directory = makeTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = try writeProject(stem: "Clip", in: directory)

        let first = try #require(try store.duplicateProject(at: original))
        let second = try #require(try store.duplicateProject(at: original))

        #expect(first.lastPathComponent == "Clip copy.fcpxml")
        #expect(second.lastPathComponent != first.lastPathComponent)
        #expect(FileManager.default.fileExists(atPath: first.path))
        #expect(FileManager.default.fileExists(atPath: second.path))
    }

    @Test func editRenamesProjectAndPersistsNormalizedMemo() throws {
        let directory = makeTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = try writeProject(stem: "Original", in: directory)

        let edited = try #require(try store.editProject(
            at: original,
            title: "Edited",
            memo: "  First line\r\nSecond line  "
        ))

        #expect(edited.lastPathComponent == "Edited.fcpxml")
        #expect(store.projectBrowserMemo(for: edited) == "First line\nSecond line")
        #expect(store.projectBrowserMemo(for: original) == nil)
    }

    @Test func duplicateCarriesProjectBrowserMemo() throws {
        let directory = makeTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = try writeProject(stem: "Original", in: directory)
        _ = try store.editProject(at: original, title: "Original", memo: "Keep this memo")

        let duplicate = try #require(try store.duplicateProject(at: original))

        #expect(store.projectBrowserMemo(for: duplicate) == "Keep this memo")
    }
}
