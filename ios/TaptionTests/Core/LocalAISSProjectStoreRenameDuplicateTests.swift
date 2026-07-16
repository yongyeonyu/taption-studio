import Foundation
import Testing
@testable import Taption

/// Owner V1: on-disk rename / duplicate of a managed `.fcpxml` project, covering
/// the manifest asset-directory rewrite that keeps the reader's relative-path
/// resolution valid. Runs device-free in a temp directory.
struct LocalAISSProjectStoreRenameDuplicateTests {
    private func makeTempProjectDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-rename-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
    }

    /// Writes a minimal `.fcpxml` manifest plus a `<stem>.assets/subtitles/final.srt`
    /// asset, mirroring the real project shape (a bare `base_dir` value and a
    /// slash-prefixed `path`, plus an unrelated absolute media path).
    @discardableResult
    private func writeProject(stem: String, in directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let assetsSubtitles = directory
            .appendingPathComponent("\(stem).assets", isDirectory: true)
            .appendingPathComponent("subtitles", isDirectory: true)
        try FileManager.default.createDirectory(at: assetsSubtitles, withIntermediateDirectories: true)
        try "1\n00:00:00,000 --> 00:00:01,000\nHello\n".write(
            to: assetsSubtitles.appendingPathComponent("final.srt"),
            atomically: true,
            encoding: .utf8
        )
        let manifest: [String: Any] = [
            "assets": ["base_dir": "\(stem).assets"],
            "tracks": [["path": "\(stem).assets/subtitles/final.srt"]],
            "media": ["path": "/absolute/external/video.mov"]
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        let projectURL = directory.appendingPathComponent("\(stem).fcpxml")
        try data.write(to: projectURL, options: .atomic)
        return projectURL
    }

    private func manifest(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    @Test func renameMovesFileAndAssetsAndRewritesManifest() throws {
        let directory = makeTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = try writeProject(stem: "My Project", in: directory)

        let renamed = try store.renameProject(at: original, to: "Renamed Project")

        let newURL = try #require(renamed)
        #expect(newURL.lastPathComponent == "Renamed Project.fcpxml")
        #expect(!FileManager.default.fileExists(atPath: original.path))
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("My Project.assets").path))
        #expect(FileManager.default.fileExists(atPath: newURL.path))
        #expect(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent("Renamed Project.assets/subtitles/final.srt").path
        ))

        // Manifest asset references were rewritten; the external media path was not.
        let json = try manifest(at: newURL)
        let assets = try #require(json["assets"] as? [String: Any])
        #expect(assets["base_dir"] as? String == "Renamed Project.assets")
        let tracks = try #require(json["tracks"] as? [[String: Any]])
        #expect(tracks.first?["path"] as? String == "Renamed Project.assets/subtitles/final.srt")
        let media = try #require(json["media"] as? [String: Any])
        #expect(media["path"] as? String == "/absolute/external/video.mov")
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
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("Taken.fcpxml").path))
        #expect(FileManager.default.fileExists(atPath: newURL.path))
    }

    @Test func duplicateCopiesFileAndAssetsUnderNewNameAndKeepsOriginal() throws {
        let directory = makeTempProjectDirectory()
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = try writeProject(stem: "Original", in: directory)

        let duplicated = try store.duplicateProject(at: original)

        let copyURL = try #require(duplicated)
        // Original is preserved.
        #expect(FileManager.default.fileExists(atPath: original.path))
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("Original.assets/subtitles/final.srt").path))
        // Copy exists with its own assets tree and rewritten manifest.
        #expect(copyURL.lastPathComponent == "Original copy.fcpxml")
        #expect(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent("Original copy.assets/subtitles/final.srt").path
        ))
        let json = try manifest(at: copyURL)
        let tracks = try #require(json["tracks"] as? [[String: Any]])
        #expect(tracks.first?["path"] as? String == "Original copy.assets/subtitles/final.srt")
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
}
