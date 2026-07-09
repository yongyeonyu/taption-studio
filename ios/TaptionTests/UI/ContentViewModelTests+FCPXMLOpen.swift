import AVFoundation
import Foundation
import Testing
@testable import Taption

/// Native FCPXML open path (ACTION_ITEMS item#2): exporting a project to FCPXML
/// and re-opening it in the app must restore the clip spine and subtitles. Drives
/// the real `ContentViewModel.loadFCPXMLProject` end-to-end with an on-disk
/// `.fcpxml` whose media exists (same-device same-path case). Uses the
/// frame-centered `(F+0.5)/fps` convention that already round-trips in the
/// Dex-verified `FinalCutProjectImportAppModelTests`.
@MainActor
extension ContentViewModelTests {
    @Test func loadFCPXMLProjectRestoresClipSpineAndSubtitles() async throws {
        let videoURL = temporaryNLEVideoURL(filename: "fcpxml_open.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        defer { try? FileManager.default.removeItem(at: videoURL) }

        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: "fcpxml_open.mov",
            duration: atFrame(60),
            fps: 30,
            width: 160,
            height: 90
        )
        // Two same-source clips (a cut): timeline [0,30) and [30,60).
        let clips = [
            FinalCutProjectExportClip(fileURL: videoURL, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(30)),
            FinalCutProjectExportClip(fileURL: videoURL, displayName: "B",
                                      timelineStart: atFrame(30), sourceStart: atFrame(30), duration: lengthFrames(30))
        ]
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: "hi")]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/fcpxml_open.srt"),
            clips: clips
        )
        let fcpxmlURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("fcpxml-open-\(UUID().uuidString).fcpxml")
        try xml.write(to: fcpxmlURL, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: fcpxmlURL) }

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.loadFCPXMLProject(from: fcpxmlURL)

        // Timeline + subtitles are installed synchronously (the multisource
        // composition rebuild that follows is async and not required here).
        #expect(model.nleTimelineClips.count == 2)
        #expect(model.nleTimelineClips.first?.timelineStartFrame == 0)
        #expect(model.nleTimelineClips.last?.timelineStartFrame == 30)
        #expect(model.videoState.totalFrames == 60)
        #expect(abs(model.videoState.fps - 30) < 0.01)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "hi")
    }
}
