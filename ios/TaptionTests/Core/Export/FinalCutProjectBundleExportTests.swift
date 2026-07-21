import Foundation
import Testing
@testable import Taption

struct FinalCutProjectBundleExportTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fcp-bundle-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func makeBundleWritesFcpxmlSrtMediaFolderAndZip() throws {
        let fm = FileManager.default
        let work = try makeTempDir()
        defer { try? fm.removeItem(at: work) }

        let clipA = work.appendingPathComponent("Clip A.mov")
        let clipB = work.appendingPathComponent("Clip B.mov")
        try Data("AAAA".utf8).write(to: clipA)
        try Data("BBBB".utf8).write(to: clipB)

        let out = work.appendingPathComponent("out", isDirectory: true)
        try fm.createDirectory(at: out, withIntermediateDirectories: true)

        let result = try FinalCutProjectBundleExport.makeBundle(
            name: "My Project",
            fcpxml: #"<fcpxml><media-rep src="Media/Clip%20A.mov"/></fcpxml>"#,
            srt: "1\n00:00:00,000 --> 00:00:01,000\nhi\n",
            media: [
                .init(sourceURL: clipA),
                .init(sourceURL: clipB),
                .init(sourceURL: clipA) // duplicate → copied once
            ],
            into: out
        )

        #expect(fm.fileExists(atPath: result.bundleFolderURL.path))
        #expect(fm.fileExists(atPath: result.bundleFolderURL.appendingPathComponent("My Project.fcpxml").path))
        #expect(fm.fileExists(atPath: result.bundleFolderURL.appendingPathComponent("My Project.srt").path))

        let mediaDir = result.bundleFolderURL.appendingPathComponent("Media")
        #expect(fm.fileExists(atPath: mediaDir.appendingPathComponent("Clip A.mov").path))
        #expect(fm.fileExists(atPath: mediaDir.appendingPathComponent("Clip B.mov").path))
        #expect(result.copiedMediaCount == 2) // duplicate deduped
        #expect(result.skippedMissingMedia.isEmpty)

        #expect(fm.fileExists(atPath: result.zipURL.path))
        #expect(result.zipURL.lastPathComponent == "My Project.zip")
    }

    @Test func makeBundleSkipsMissingSourceMediaWithoutFailing() throws {
        let fm = FileManager.default
        let work = try makeTempDir()
        defer { try? fm.removeItem(at: work) }

        let present = work.appendingPathComponent("present.mov")
        try Data("x".utf8).write(to: present)
        let absent = work.appendingPathComponent("gone.mov") // never created

        let result = try FinalCutProjectBundleExport.makeBundle(
            name: "P",
            fcpxml: "<fcpxml/>",
            srt: nil,
            media: [.init(sourceURL: present), .init(sourceURL: absent)],
            into: work
        )

        #expect(result.copiedMediaCount == 1)
        #expect(result.skippedMissingMedia == ["gone.mov"])
        #expect(fm.fileExists(atPath: result.zipURL.path))
    }

    @Test func emitterAndBundleAgreeOnRelativeMediaPaths() throws {
        // End-to-end: makeXML(.relativeToBundleMedia) emits Media/<file> refs that
        // resolve against the file the bundle copies into Media/.
        let fm = FileManager.default
        let work = try makeTempDir()
        defer { try? fm.removeItem(at: work) }

        let clip = work.appendingPathComponent("scene.mov")
        try Data("v".utf8).write(to: clip)

        let video = FinalCutProjectExportVideo(
            fileURL: clip, duration: 5, fps: 30, width: 1920, height: 1080
        )
        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 1, end: 2, text: "hi")],
            srtSidecarURL: work.appendingPathComponent("scene.srt"),
            mediaReferenceMode: .relativeToBundleMedia,
            subtitleRepresentation: .caption(format: .itt, languageCode: "ko")
        )
        #expect(xml.contains(#"src="Media/scene.mov""#))
        #expect(xml.contains("<caption"))

        let out = work.appendingPathComponent("out", isDirectory: true)
        try fm.createDirectory(at: out, withIntermediateDirectories: true)
        let result = try FinalCutProjectBundleExport.makeBundle(
            name: "scene",
            fcpxml: xml,
            srt: nil,
            media: [.init(sourceURL: clip)],
            into: out
        )
        #expect(fm.fileExists(atPath: result.bundleFolderURL.appendingPathComponent("Media/scene.mov").path))
    }
}
