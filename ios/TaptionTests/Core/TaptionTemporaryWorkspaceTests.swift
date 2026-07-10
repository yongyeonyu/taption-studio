import Foundation
import Testing
@testable import Taption

struct TaptionTemporaryWorkspaceTests {
    @Test func usageCountsFilesInsideWorkspaceNamespace() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDirectory) }

        let logDirectory = TaptionTemporaryWorkspace.automationLogDirectory(baseDirectoryURL: baseDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(logDirectory)
        try Data("abc".utf8).write(to: logDirectory.appendingPathComponent("latest.jsonl"))
        try Data("defg".utf8).write(to: logDirectory.appendingPathComponent("input.jsonl"))
        let exportDirectory = TaptionTemporaryWorkspace.exportDirectory(baseDirectoryURL: baseDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(exportDirectory)
        try Data(repeating: 0x01, count: 7).write(to: exportDirectory.appendingPathComponent("sample.mov"))

        let usage = TaptionTemporaryWorkspace.usage(baseDirectoryURL: baseDirectory)

        #expect(usage.fileCount == 3)
        #expect(usage.byteCount == 14)
    }

    @Test func clearRemovesWorkspaceAndReturnsRemovedUsage() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDirectory) }

        let voiceDirectory = TaptionTemporaryWorkspace.voiceDirectory(baseDirectoryURL: baseDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(voiceDirectory)
        try Data(repeating: 0x05, count: 12).write(to: voiceDirectory.appendingPathComponent("capture.caf"))

        let removedUsage = try TaptionTemporaryWorkspace.clear(baseDirectoryURL: baseDirectory)
        let remainingUsage = TaptionTemporaryWorkspace.usage(baseDirectoryURL: baseDirectory)

        #expect(removedUsage.fileCount == 1)
        #expect(removedUsage.byteCount == 12)
        #expect(remainingUsage == .empty)
        #expect(
            !FileManager.default.fileExists(
                atPath: TaptionTemporaryWorkspace.rootDirectory(baseDirectoryURL: baseDirectory).path
            )
        )
    }

    @Test func staleEntriesPolicySelectsOnlyEntriesOlderThanMaxAge() {
        let now = Date(timeIntervalSince1970: 100_000)
        let entries = [
            TaptionTemporaryWorkspace.SweepEntry(
                url: URL(fileURLWithPath: "/tmp/fresh.mp4"),
                modifiedAt: now.addingTimeInterval(-600), // 10 min old
                size: 10
            ),
            TaptionTemporaryWorkspace.SweepEntry(
                url: URL(fileURLWithPath: "/tmp/stale.mp4"),
                modifiedAt: now.addingTimeInterval(-7200), // 2 h old
                size: 20
            )
        ]
        let stale = TaptionTemporaryWorkspace.staleEntries(entries, now: now, maxAge: 3600)
        #expect(stale.map(\.url.lastPathComponent) == ["stale.mp4"])
    }

    @Test func sweepRemovesOnlyStaleVideoCompatibilityFiles() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDirectory) }

        let dir = TaptionTemporaryWorkspace.videoCompatibilityDirectory(baseDirectoryURL: baseDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(dir)
        let staleURL = dir.appendingPathComponent("transcoded_old.mp4")
        let freshURL = dir.appendingPathComponent("transcoded_new.mp4")
        try Data(repeating: 0x02, count: 30).write(to: staleURL)
        try Data(repeating: 0x03, count: 5).write(to: freshURL)
        // Age the stale file two hours into the past.
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-7200)],
            ofItemAtPath: staleURL.path
        )

        let result = TaptionTemporaryWorkspace.sweepStaleVideoCompatibilityArtifacts(
            maxAge: 3600,
            baseDirectoryURL: baseDirectory
        )

        #expect(result.removedFileCount == 1)
        #expect(!FileManager.default.fileExists(atPath: staleURL.path))
        #expect(FileManager.default.fileExists(atPath: freshURL.path))
    }
}
