import Foundation
import Testing
@testable import Taption

struct LocalAISSProjectStoreTests {
    @Test func deniedProjectTraversalPreservesFilesAndAllowsDeletionRetry() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("local-denied-\(UUID().uuidString)")
        let directory = root.appendingPathComponent("project")
        let folder = directory.appendingPathComponent("Denied")
        let project = folder.appendingPathComponent("Denied.fcpxml")
        let output = folder.appendingPathComponent("export.srt")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            try? fm.removeItem(at: root)
        }
        try Data("native project".utf8).write(to: project)
        try Data("exported subtitles".utf8).write(to: output)
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        #expect(try !store.isProjectMissing(at: project))
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.path)
        #expect(!fm.fileExists(atPath: project.path))
        #expect(throws: CocoaError.self) { try store.isProjectMissing(at: project) }
        #expect(throws: CocoaError.self) { try store.deleteProject(at: project) }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        #expect(try Data(contentsOf: project) == Data("native project".utf8))
        #expect(try store.deleteProject(at: project))
        #expect(try store.isProjectMissing(at: project))
        #expect(try Data(contentsOf: output) == Data("exported subtitles".utf8))
    }

    @Test func projectFilesListsOnlyNativeFCPXMLProjects() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: projectDirectory, withIntermediateDirectories: true)

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let legacyURL = projectDirectory.appendingPathComponent("Legacy.aissproj")
        try "{}".write(to: legacyURL, atomically: true, encoding: .utf8)

        // A native FCPXML project + its assets tree.
        let projectFolder = projectDirectory.appendingPathComponent("Native", isDirectory: true)
        try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: false)
        let fcpxmlURL = projectFolder.appendingPathComponent("Native.fcpxml")
        try "<fcpxml/>".write(to: fcpxmlURL, atomically: true, encoding: .utf8)
        let assetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
        try FileManager.default.createDirectory(at: assetsURL, withIntermediateDirectories: true)
        try "{}".write(to: assetsURL.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)

        let listed = Set(store.projectFiles().map { $0.url.lastPathComponent })
        #expect(listed == ["Native.fcpxml"])
        #expect(!listed.contains("Legacy.aissproj"))
    }

    @Test func deleteProjectRemovesFCPXMLProjectAndCompanions() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: projectDirectory, withIntermediateDirectories: true)

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let projectFolder = projectDirectory.appendingPathComponent("Native", isDirectory: true)
        try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: false)
        let fcpxmlURL = projectFolder.appendingPathComponent("Native.fcpxml")
        try "x".write(to: fcpxmlURL, atomically: true, encoding: .utf8)
        let assetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
        try FileManager.default.createDirectory(at: assetsURL, withIntermediateDirectories: true)
        let sidecarURL = assetsURL.appendingPathComponent("taption-project.json")
        let srtURL = assetsURL.appendingPathComponent("Native.srt")
        let manifestURL = assetsURL.appendingPathComponent("manifest.json")
        for url in [sidecarURL, srtURL, manifestURL] {
            try "x".write(to: url, atomically: true, encoding: .utf8)
        }

        #expect(try store.deleteProject(at: fcpxmlURL))
        #expect(!FileManager.default.fileExists(atPath: fcpxmlURL.path))
        #expect(!FileManager.default.fileExists(atPath: assetsURL.path))
        #expect(!FileManager.default.fileExists(atPath: projectFolder.path))
        #expect(store.projectFiles().isEmpty)
    }
}
