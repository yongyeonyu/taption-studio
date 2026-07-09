import Foundation
import Testing
@testable import Taption

/// Native FCPXML SAVE round trip (item#2, staged coexistence). Writing a project
/// as `.fcpxml` + `.taption.json` sidecar + `.srt` must round-trip: the fcpxml
/// re-parses to the clip spine + subtitles, and the sidecar re-decodes to the
/// app-only edit status. Device-free (pure writer, no view model).
struct TaptionFCPXMLProjectWriterTests {
    private func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
    private func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

    @Test func writesFcpxmlSidecarAndSrtThatRoundTrip() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLSave-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let src = URL(fileURLWithPath: "/tmp/save_source.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: src, displayName: "save_source.mov",
            duration: atFrame(200), fps: 30, width: 1920, height: 1080
        )
        // Two same-source clips (a cut) so the spine round trip is meaningful.
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "B",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(10), end: atFrame(30), text: "cap")]
        let env = TaptionEditEnvironment(
            editor: TaptionEditEnvironment.EditorState(
                lastPlayheadFrame: 42,
                selectedNLEClipID: "fcpxml_clip_1",
                subtitleStorage: "external_srt",
                subtitleSRTPath: "MyProject.srt",
                subtitleSegmentCount: 1,
                canvasDisplay: nil
            ),
            media: TaptionEditEnvironment.MediaIdentity(
                mediaSource: "file",
                photoLibraryIdentifier: nil,
                securityScopedBookmarkBase64: nil
            ),
            sttTracks: nil,
            vad: nil
        )

        let fcpxmlURL = dir.appendingPathComponent("MyProject.fcpxml")
        let result = try TaptionFCPXMLProjectWriter().write(
            to: fcpxmlURL,
            video: video,
            subtitles: subtitles,
            clips: clips,
            environment: env,
            styleSettings: SubtitleStyleSettings()
        )

        // All three co-located files exist with the expected names.
        #expect(fm.fileExists(atPath: result.projectURL.path))
        #expect(fm.fileExists(atPath: result.sidecarURL.path))
        #expect(fm.fileExists(atPath: result.srtSidecarURL.path))
        #expect(result.sidecarURL.lastPathComponent == "MyProject.taption.json")
        #expect(result.srtSidecarURL.lastPathComponent == "MyProject.srt")
        #expect(result.clipCount == 2)

        // FCPXML re-parses to the clip spine + subtitle.
        let xml = try String(contentsOf: result.projectURL, encoding: .utf8)
        let recon = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
        #expect(recon.clips.count == 2)
        #expect(recon.clips[1].timelineStartFrame == 100)
        #expect(recon.subtitles.count == 1)
        #expect(recon.subtitles.first?.text == "cap")

        // Sidecar re-decodes the app-only edit status.
        let decoded = try TaptionEditEnvironment.decode(from: Data(contentsOf: result.sidecarURL))
        #expect(decoded.schemaVersion == TaptionEditEnvironment.currentSchemaVersion)
        #expect(decoded.editor?.lastPlayheadFrame == 42)
        #expect(decoded.editor?.selectedNLEClipID == "fcpxml_clip_1")
        #expect(decoded.editor?.subtitleStorage == "external_srt")
        #expect(decoded.media?.mediaSource == "file")
    }

    @Test func backsUpPreviousSrtAsSingleTimestampedFile() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLBackup-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let src = URL(fileURLWithPath: "/tmp/backup_source.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: src, displayName: "backup_source.mov",
            duration: atFrame(60), fps: 30, width: 1920, height: 1080
        )
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(60))
        ]
        let writer = TaptionFCPXMLProjectWriter()
        let fcpxmlURL = dir.appendingPathComponent("Proj.fcpxml")

        func save(_ text: String, at now: Date) throws {
            _ = try writer.write(
                to: fcpxmlURL, video: video,
                subtitles: [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: text)],
                clips: clips, environment: .empty, styleSettings: SubtitleStyleSettings(), now: now
            )
        }
        func backups() -> [URL] {
            let all = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            return all.filter {
                $0.pathExtension.lowercased() == "srt"
                    && $0.deletingPathExtension().lastPathComponent.hasPrefix("Proj_")
            }
        }

        let t1 = Date(timeIntervalSince1970: 1_600_000_000)
        let t2 = Date(timeIntervalSince1970: 1_600_003_600) // +1h → different minute
        let t3 = Date(timeIntervalSince1970: 1_600_007_200) // +2h

        // First save: creates Proj.srt, nothing to back up.
        try save("AAA", at: t1)
        #expect(backups().isEmpty)

        // Second save: previous (AAA) becomes the single backup; current is BBB.
        try save("BBB", at: t2)
        let afterSecond = backups()
        #expect(afterSecond.count == 1)
        #expect(try String(contentsOf: afterSecond[0], encoding: .utf8).contains("AAA"))

        // Third save: the old backup is replaced (still one), holding the new
        // "previous" (BBB); current srt is CCC.
        try save("CCC", at: t3)
        let afterThird = backups()
        #expect(afterThird.count == 1)
        #expect(try String(contentsOf: afterThird[0], encoding: .utf8).contains("BBB"))
        let currentSRT = TaptionFCPXMLProjectWriter.srtSidecarURL(for: fcpxmlURL)
        #expect(try String(contentsOf: currentSRT, encoding: .utf8).contains("CCC"))
    }
}
