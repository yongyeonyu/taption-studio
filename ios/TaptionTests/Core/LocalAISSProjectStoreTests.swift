import Foundation
import Testing
@testable import Taption

struct LocalAISSProjectStoreTests {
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
