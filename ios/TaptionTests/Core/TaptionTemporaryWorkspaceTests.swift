import Foundation
import Testing
@testable import Taption

struct TaptionTemporaryWorkspaceTests {
    @Test func appInfoPlistEnablesFilesAppDocumentSharing() {
        let fileSharing = Bundle.main.object(forInfoDictionaryKey: "UIFileSharingEnabled") as? Bool
        let openInPlace = Bundle.main.object(forInfoDictionaryKey: "LSSupportsOpeningDocumentsInPlace") as? Bool

        #expect(fileSharing == true)
        #expect(openInPlace == true)
    }

    @Test func defaultWorkspaceRootLivesInDocumentsForFilesAppVisibility() throws {
        let documents = try #require(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first)
        let root = TaptionTemporaryWorkspace.rootDirectory()

        #expect(root.standardizedFileURL.path.hasPrefix(documents.standardizedFileURL.path + "/"))
        #expect(root.lastPathComponent == "TaptionTemporaryWorkspace")
    }

    @MainActor
    @Test func appLaunchCreatesFilesVisibleTemporaryAndProjectDirectories() throws {
        _ = ContentViewModel(previewMode: false)
        let documents = try #require(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first)
        let documentsPath = documents.standardizedFileURL.path
        let temporaryRoot = TaptionTemporaryWorkspace.rootDirectory()
        let projectRoot = LocalAISSProjectStore.defaultProjectDirectoryURL()
        var isTemporaryDirectory = ObjCBool(false)
        var isProjectDirectory = ObjCBool(false)

        #expect(temporaryRoot.standardizedFileURL.path.hasPrefix(documentsPath + "/"))
        #expect(projectRoot.standardizedFileURL.path.hasPrefix(documentsPath + "/"))
        #expect(temporaryRoot.lastPathComponent == "TaptionTemporaryWorkspace")
        #expect(projectRoot.lastPathComponent == "project")
        #expect(FileManager.default.fileExists(atPath: temporaryRoot.path, isDirectory: &isTemporaryDirectory))
        #expect(FileManager.default.fileExists(atPath: projectRoot.path, isDirectory: &isProjectDirectory))
        #expect(isTemporaryDirectory.boolValue)
        #expect(isProjectDirectory.boolValue)
    }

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
        let recentProjectsDirectory = TaptionTemporaryWorkspace.recentProjectsDirectory(baseDirectoryURL: baseDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(recentProjectsDirectory)
        try Data("[]".utf8).write(to: TaptionTemporaryWorkspace.recentProjectsStoreURL(baseDirectoryURL: baseDirectory))

        let usage = TaptionTemporaryWorkspace.usage(baseDirectoryURL: baseDirectory)

        #expect(usage.fileCount == 4)
        #expect(usage.byteCount == 16)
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
}
