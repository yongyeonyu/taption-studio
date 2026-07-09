import Foundation
import Testing
@testable import Taption

/// In-app FCPXML save → load round trip: export a project to FCPXML, parse it
/// back, and reconstruct the app clip/subtitle model. This is the device-free
/// verification the owner asked for (FCPXML save/load inside the app).
struct FinalCutProjectImportAppModelTests {
    private func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
    private func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }
    private func video() -> FinalCutProjectExportVideo {
        FinalCutProjectExportVideo(displayName: "rt", duration: atFrame(200), fps: 30, width: 1920, height: 1080)
    }

    @Test func reconstructsClipsAndSubtitlesFromExportedFCPXML() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipA",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipB",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        // Subtitle inside clip A (does not span the cut) for a clean round trip.
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(10), end: atFrame(30), text: "cap")]

        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let recon = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))

        #expect(recon.clips.count == 2)
        #expect(recon.clips[0].timelineStartFrame == 0)
        #expect(recon.clips[0].sourceStartFrame == 0)
        #expect(recon.clips[0].sourceFrameCount == 100)
        #expect(recon.clips[0].kind == .video)
        #expect(abs(recon.clips[0].fps - 30) < 0.01)
        #expect(recon.clips[0].sourceURL?.absoluteString.contains("movie.mov") == true)
        #expect(recon.clips[1].timelineStartFrame == 100)
        #expect(recon.clips[1].sourceStartFrame == 100)
        // Same source → both clips resolve to the same URL.
        #expect(recon.clips[0].sourceURL == recon.clips[1].sourceURL)

        #expect(recon.subtitles.count == 1)
        #expect(recon.subtitles[0].text == "cap")
        // Sequence frame 10 (clip A at timeline 0) → ~10/30s.
        #expect(abs(recon.subtitles[0].start - 10.0 / 30.0) < 0.02)
    }

    @Test func subtitleInSecondClipUsesThatClipTimelineStart() throws {
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipA",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipB",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        // Subtitle at sequence frame 150 — inside clip B — must reconstruct to
        // ~150/30s on the timeline (owning clip start 100 + clip-local offset 50).
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(150), end: atFrame(160), text: "B")]
        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let recon = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
        #expect(recon.subtitles.count == 1)
        #expect(abs(recon.subtitles[0].start - 150.0 / 30.0) < 0.02)
    }
}
