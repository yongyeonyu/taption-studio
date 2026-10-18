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
        let preserved = try ["Documents/project/film.srt", "Documents/Export/final.mp4",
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

    // HIDE019 (owner 2026-10-19): `Avatars` and `huggingface` are app-internal and
    // must leave Files. Bytes move; nothing is copied or discarded.
    @Test func avatarsAndHuggingFaceLeaveDocumentsByteIdenticallyAndOnlyOnce() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        let entries = ["Documents/Avatars/Talking/User.png", "Documents/Avatars/Expression/User.png",
            "Documents/Avatars/Templates/Talking-Template.png", "Documents/Avatars/.image-sheet-migration-v1-complete",
            "Documents/huggingface/models/openai/whisper-small/tokenizer.json",
            "Documents/huggingface/models/openai/whisper-small/config.json"]
        for entry in entries { _ = try fm.write(entry, "bytes:" + entry) }
        let userDocument = try fm.write("Documents/project/film.srt", "user")
        #expect(try TaptionFileStorageLayout.prepare(fileManager: fm) == 2)
        for entry in entries {
            let moved = fm.root.appendingPathComponent(entry.replacingOccurrences(of: "Documents/", with: "Support/"))
            #expect(try Data(contentsOf: moved) == Data(("bytes:" + entry).utf8), "\(entry)")
        }
        let documents = fm.root.appendingPathComponent("Documents")
        let listed = Set(try fm.contentsOfDirectory(atPath: documents.path))
        #expect(!listed.contains("Avatars"))
        #expect(!listed.contains("huggingface"))
        #expect(try Data(contentsOf: userDocument) == Data("user".utf8))
        #expect(TaptionFileStorageLayout.avatarsRootURL(fileManager: fm) == fm.root.appendingPathComponent("Support/Avatars", isDirectory: true))
        #expect(TaptionFileStorageLayout.huggingFaceRootURL(fileManager: fm) == fm.root.appendingPathComponent("Support/huggingface", isDirectory: true))
        let hub = try TaptionFileStorageLayout.huggingFaceRootURL(fileManager: fm).resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(hub.isExcludedFromBackup == true)
        // Avatar sheets are user-authored content and stay in backup.
        let avatars = try TaptionFileStorageLayout.avatarsRootURL(fileManager: fm).resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(avatars.isExcludedFromBackup != true)
        #expect(try TaptionFileStorageLayout.prepare(fileManager: fm) == 0)
    }

    @Test func avatarsAndHuggingFaceCollisionsKeepBothVersionsPrivately() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        _ = try fm.write("Documents/Avatars/Talking/User.png", "older-sheet")
        _ = try fm.write("Documents/Avatars/Talking/Other.png", "other-sheet")
        let activeSheet = try fm.write("Support/Avatars/Talking/User.png", "active-sheet")
        _ = try fm.write("Documents/huggingface/models/openai/whisper-small/tokenizer.json", "older-tokenizer")
        let activeTokenizer = try fm.write("Support/huggingface/models/openai/whisper-small/tokenizer.json", "active-tokenizer")
        _ = try TaptionFileStorageLayout.prepare(fileManager: fm)
        #expect(try Data(contentsOf: activeSheet) == Data("active-sheet".utf8))
        #expect(try Data(contentsOf: activeSheet.deletingLastPathComponent().appendingPathComponent("Other.png")) == Data("other-sheet".utf8))
        #expect(try Data(contentsOf: activeTokenizer) == Data("active-tokenizer".utf8))
        func archived(_ root: String, _ name: String) throws -> [URL] {
            let enumerator = try #require(fm.enumerator(at: fm.root.appendingPathComponent(root), includingPropertiesForKeys: nil))
            return enumerator.compactMap { $0 as? URL }.filter { $0.lastPathComponent == name }
        }
        let sheets = try archived("Support/TaptionAvatarReferences/Legacy/Conflicts", "User.png")
        #expect(sheets.count == 1)
        #expect(try Data(contentsOf: #require(sheets.first)) == Data("older-sheet".utf8))
        let tokenizers = try archived("Support/huggingface/.legacy-conflicts", "tokenizer.json")
        #expect(tokenizers.count == 1)
        #expect(try Data(contentsOf: #require(tokenizers.first)) == Data("older-tokenizer".utf8))
        #expect(!fm.fileExists(atPath: fm.root.appendingPathComponent("Documents/Avatars").path))
        #expect(!fm.fileExists(atPath: fm.root.appendingPathComponent("Documents/huggingface").path))
        #expect(try TaptionFileStorageLayout.prepare(fileManager: fm) == 0)
    }

    @Test func failedPrivateDirectoryMovePreservesSourceAndRetries() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        let sheet = try fm.write("Documents/Avatars/Talking/User.png", "keep-sheet")
        let tokenizer = try fm.write("Documents/huggingface/models/openai/whisper-small/tokenizer.json", "keep-tokenizer")
        fm.deniedMove = fm.root.appendingPathComponent("Documents/huggingface").path
        #expect(throws: (any Error).self) { try TaptionFileStorageLayout.prepare(fileManager: fm) }
        #expect(try Data(contentsOf: tokenizer) == Data("keep-tokenizer".utf8))
        #expect(try Data(contentsOf: fm.root.appendingPathComponent("Support/Avatars/Talking/User.png")) == Data("keep-sheet".utf8))
        #expect(!fm.fileExists(atPath: sheet.path))
        fm.deniedMove = nil
        #expect(try TaptionFileStorageLayout.prepare(fileManager: fm) == 1)
        #expect(try Data(contentsOf: fm.root.appendingPathComponent("Support/huggingface/models/openai/whisper-small/tokenizer.json")) == Data("keep-tokenizer".utf8))
        #expect(!fm.fileExists(atPath: fm.root.appendingPathComponent("Documents/huggingface").path))
    }

    @Test func privateRootSymlinksCannotRelocateForeignFiles() throws {
        let fm = FilesLayoutTestManager()
        defer { try? fm.removeItem(at: fm.root) }
        let foreign = try fm.write("Foreign/User.png", "foreign-original")
        try fm.createDirectory(at: fm.root.appendingPathComponent("Documents"), withIntermediateDirectories: true)
        let source = fm.root.appendingPathComponent("Documents/Avatars")
        try fm.createSymbolicLink(at: source, withDestinationURL: foreign.deletingLastPathComponent())
        #expect(throws: (any Error).self) { try TaptionFileStorageLayout.prepare(fileManager: fm) }
        #expect(try Data(contentsOf: foreign) == Data("foreign-original".utf8))
        #expect(!fm.fileExists(atPath: fm.root.appendingPathComponent("Support/Avatars").path))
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
