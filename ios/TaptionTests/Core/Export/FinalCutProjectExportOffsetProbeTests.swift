import Foundation
import Testing
@testable import Taption

/// Probe for the multiclip subtitle `<title>` `offset` convention
/// (`clip-trim-editing-and-subtitle-clip-relative-sync` / item 1 Phase 1).
///
/// A `<title>` nested in an `<asset-clip>` uses a **parent-local** offset. A
/// subtitle at sequence frame 110, inside clip B whose sequence range is
/// `[100,200)` and source in-point is 200, sits 10 frames (`1/3s`) into clip B,
/// so the correct FCPXML title offset is `1/3s` (`subtitle.seqFrame −
/// clip.seqStart`, matching the proven single-clip path).
///
/// The exporter previously computed `clip.sourceStart + (P − O) = 200 + 10 = 210`
/// frames (`7s`), beyond clip B's own 100-frame length. Now fixed to the
/// clip-local offset; this test locks that. (FCP subscription is unavailable, so
/// per owner the trusted single-clip convention is carried forward and final
/// interop is verified by the owner in LumaFusion.) The full XML is still printed
/// for the owner's LumaFusion open.
struct FinalCutProjectExportOffsetProbeTests {
    @Test func multiclipTitleOffsetIsClipLocal() throws {
        // Frame-centered times ((F + 0.5)/fps) so the exporter's `.floor` frame
        // conversion lands exactly on the intended frame (a raw `F/fps` double
        // like 110.0/30.0 floats to 109.999… and floors to the wrong frame).
        func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
        func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

        let video = FinalCutProjectExportVideo(
            displayName: "offset_probe",
            duration: atFrame(200),
            fps: 30,
            width: 1920,
            height: 1080
        )
        // Clip A: sequence [0,100) over source [0,100).
        // Clip B: sequence [100,200) over source [200,300) — a cut skipping
        // source [100,200).
        let clips = [
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/tmp/clipA.mov"),
                displayName: "ClipA",
                timelineStart: 0,
                sourceStart: 0,
                duration: lengthFrames(100)
            ),
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/tmp/clipB.mov"),
                displayName: "ClipB",
                timelineStart: atFrame(100),
                sourceStart: atFrame(200),
                duration: lengthFrames(100)
            )
        ]
        // Subtitle at sequence frames [110,120): 10 frames into clip B.
        let subtitles = [
            SubtitleSegment(index: 1, start: atFrame(110), end: atFrame(120), text: "MARKER")
        ]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/offset_probe.srt"),
            clips: clips
        )
        print("=== FCPXML OFFSET PROBE (open in Final Cut Pro) ===\n\(xml)\n=== END PROBE ===")

        #expect(xml.contains(#"name="MARKER""#))
        // Clip-local: 10 frames into clip B (not the old source-absolute 7s).
        #expect(xml.contains(#"offset="1/3s""#))
        #expect(!xml.contains(#"offset="7s""#))
    }
}
