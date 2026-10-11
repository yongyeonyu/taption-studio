import Foundation
import Testing
@testable import Taption

private final class FilesLayoutTestManager: FileManager, @unchecked Sendable {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("FilesLayout-\(UUID().uuidString)").resolvingSymlinksInPath()
    var deniedMove: String?
    override func urls(for directory: FileManager.SearchPathDirectory, in domainMask: FileManager.SearchPathDomainMask) -> [URL] {
        [root.appendingPathComponent(directory == .documentDirectory ? "Documents" : "Support")]
    }
    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        if srcURL.path == deniedMove { throw CocoaError(.fileWriteNoPermission) }
        try super.moveItem(at: srcURL, to: dstURL)
    }
    func write(_ relative: String, _ content: String) throws -> URL {
        let url = root.appendingPathComponent(relative)
        try createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(content.utf8).write(to: url)
        return url
    }
}

struct TaptionFileStorageLayoutTests {
    @Test func migrationDoesNotRecreateAUserRemovedProjectFolder() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        _ = try fm.write("Documents/WhisperModels/model.bin", "model")
        _ = try TaptionFileStorageLayout.prepare(fileManager: fm)
        #expect(!fm.fileExists(atPath: fm.root.appendingPathComponent("Documents/project").path))
    }

    @Test func modelsMovePrivatelyWithoutMovingUserDocumentsOrQueue() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        _ = try fm.write("Documents/WhisperModels/Menu/model.bin", "whisper-original")
        _ = try fm.write("Documents/SpeakerDiarizationModels/model.bin", "speaker-original")
        let preserved = try ["Documents/project/film.srt", "Documents/Avatars/Talking/user.png",
            "Documents/recovery.fcpxml", "Support/BatchCaptionQueue/job.json"].map { try fm.write($0, $0) }
        #expect(try TaptionFileStorageLayout.prepare(fileManager: fm) == 2)
        #expect(try Data(contentsOf: fm.root.appendingPathComponent("Support/WhisperModels/Menu/model.bin")) == Data("whisper-original".utf8))
        #expect(try Data(contentsOf: fm.root.appendingPathComponent("Support/SpeakerDiarizationModels/model.bin")) == Data("speaker-original".utf8))
        #expect(!fm.fileExists(atPath: fm.root.appendingPathComponent("Documents/WhisperModels").path))
        #expect(!fm.fileExists(atPath: fm.root.appendingPathComponent("Documents/SpeakerDiarizationModels").path))
        for url in preserved { #expect(try Data(contentsOf: url) == Data(url.path.replacingOccurrences(of: fm.root.path + "/", with: "").utf8)) }
        #expect(try TaptionFileStorageLayout.prepare(fileManager: fm) == 0)
    }

    @Test func collisionKeepsBothVersionsAndMergesDistinctArtifacts() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        _ = try fm.write("Documents/WhisperModels/Menu/model.bin", "older-version")
        _ = try fm.write("Documents/WhisperModels/Menu/additional.bin", "additional")
        let active = try fm.write("Support/WhisperModels/Menu/model.bin", "active-version")
        _ = try TaptionFileStorageLayout.prepare(fileManager: fm)
        #expect(try Data(contentsOf: active) == Data("active-version".utf8))
        #expect(try Data(contentsOf: active.deletingLastPathComponent().appendingPathComponent("additional.bin")) == Data("additional".utf8))
        let archive = fm.root.appendingPathComponent("Support/WhisperModels/Menu/.legacy-conflicts")
        let files = try #require(fm.enumerator(at: archive, includingPropertiesForKeys: nil))
        let copies = files.compactMap { $0 as? URL }.filter { $0.lastPathComponent == "model.bin" }
        #expect(copies.count == 1)
        #expect(try Data(contentsOf: #require(copies.first)) == Data("older-version".utf8))
        #expect(try TaptionFileStorageLayout.prepare(fileManager: fm) == 0)
    }

    @Test func failedMovePreservesSourceAndRetries() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        let original = try fm.write("Documents/WhisperModels/model.bin", "keep-me")
        fm.deniedMove = original.deletingLastPathComponent().path
        #expect(throws: (any Error).self) { try TaptionFileStorageLayout.prepare(fileManager: fm) }
        #expect(try Data(contentsOf: original) == Data("keep-me".utf8))
        fm.deniedMove = nil
        #expect(try TaptionFileStorageLayout.prepare(fileManager: fm) == 1)
        #expect(try Data(contentsOf: fm.root.appendingPathComponent("Support/WhisperModels/model.bin")) == Data("keep-me".utf8))
    }

    private func completeWhisperModel(at url: URL, content: String, fileManager: FileManager) throws {
        for relative in ContentViewModel.completeWhisperMenuModelArtifactRelativePaths {
            let file = url.appendingPathComponent(relative)
            try fileManager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data((content + relative).utf8).write(to: file)
        }
    }

    @Test func completeModelCollisionsNeverMixArtifactsOrChangeTheCurrentDigest() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        let active = ContentViewModel.whisperMenuModelDirectoryURL(for: .smallMultilingual, fileManager: fm)
        let older = ContentViewModel.legacyWhisperMenuModelDirectoryURL(for: .smallMultilingual, fileManager: fm)
        try completeWhisperModel(at: active, content: "active", fileManager: fm)
        try completeWhisperModel(at: older, content: "older", fileManager: fm)
        try Data("old-version-only-artifact".utf8).write(to: older.appendingPathComponent("old-extra.bin"))
        let currentDigest = try WhisperRecognitionModelChecksum.digest(for: active)
        let olderDigest = try WhisperRecognitionModelChecksum.digest(for: older)
        #expect(currentDigest != olderDigest)
        _ = try TaptionFileStorageLayout.prepare(fileManager: fm)
        #expect(try WhisperRecognitionModelChecksum.digest(for: active) == currentDigest)
        #expect(!fm.fileExists(atPath: active.appendingPathComponent("old-extra.bin").path))
        let archive = ContentViewModel.whisperMenuModelBaseURL(fileManager: fm).appendingPathComponent(".legacy-conflicts")
        let enumerator = try #require(fm.enumerator(at: archive, includingPropertiesForKeys: nil))
        let archived = try #require(enumerator.compactMap { $0 as? URL }.first { $0.lastPathComponent == older.lastPathComponent })
        #expect(try WhisperRecognitionModelChecksum.digest(for: archived) == olderDigest)
        #expect(!fm.fileExists(atPath: fm.root.appendingPathComponent("Documents/WhisperModels").path))
    }

    @Test func aCompleteLegacyModelReplacesPartialCurrentInstallWithoutLosingEither() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        let active = ContentViewModel.whisperMenuModelDirectoryURL(for: .smallMultilingual, fileManager: fm)
        let older = ContentViewModel.legacyWhisperMenuModelDirectoryURL(for: .smallMultilingual, fileManager: fm)
        try fm.createDirectory(at: active, withIntermediateDirectories: true)
        try Data("partial-current".utf8).write(to: active.appendingPathComponent("config.json"))
        try completeWhisperModel(at: older, content: "complete-legacy", fileManager: fm)
        let originalDigest = try WhisperRecognitionModelChecksum.digest(for: older)
        _ = try TaptionFileStorageLayout.prepare(fileManager: fm)
        #expect(ContentViewModel.isCompleteWhisperMenuModelDirectory(active, fileManager: fm))
        #expect(try WhisperRecognitionModelChecksum.digest(for: active) == originalDigest)
        let archive = ContentViewModel.whisperMenuModelBaseURL(fileManager: fm).appendingPathComponent(".legacy-conflicts")
        let enumerator = try #require(fm.enumerator(at: archive, includingPropertiesForKeys: nil))
        let config = try #require(enumerator.compactMap { $0 as? URL }.first { $0.lastPathComponent == "config.json" })
        #expect(try Data(contentsOf: config) == Data("partial-current".utf8))
    }

    @Test func sourceAndDestinationSymlinksCannotRelocateForeignFiles() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        let foreign = try fm.write("Foreign/model.bin", "foreign-original")
        try fm.createDirectory(at: fm.root.appendingPathComponent("Documents"), withIntermediateDirectories: true)
        let source = fm.root.appendingPathComponent("Documents/WhisperModels")
        try fm.createSymbolicLink(at: source, withDestinationURL: foreign.deletingLastPathComponent())
        #expect(throws: (any Error).self) { try TaptionFileStorageLayout.prepare(fileManager: fm) }
        #expect(try Data(contentsOf: foreign) == Data("foreign-original".utf8))
        try fm.removeItem(at: source)
        _ = try fm.write("Documents/WhisperModels/model.bin", "app-original")
        try fm.createDirectory(at: fm.root.appendingPathComponent("Support"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: fm.root.appendingPathComponent("Support/WhisperModels"), withDestinationURL: foreign.deletingLastPathComponent())
        #expect(throws: (any Error).self) { try TaptionFileStorageLayout.prepare(fileManager: fm) }
        #expect(try Data(contentsOf: foreign) == Data("foreign-original".utf8))
        #expect(try Data(contentsOf: source.appendingPathComponent("model.bin")) == Data("app-original".utf8))
    }
}
