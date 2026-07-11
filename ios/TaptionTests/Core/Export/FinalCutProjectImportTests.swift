import Foundation
import Testing
@testable import Taption

struct FinalCutProjectImportTests {
    // Frame-centered times so the exporter's `.floor`/`.ceil` frame conversion
    // lands on the intended frames (a raw F/fps double floors to F-1).
    private func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
    private func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

    private func video() -> FinalCutProjectExportVideo {
        FinalCutProjectExportVideo(displayName: "rt", duration: atFrame(200), fps: 30, width: 1920, height: 1080)
    }

    @Test func roundTripsSameSourceCutClipsAndCaption() throws {
        // One source split by a cut at source frame 100: clip A seq[0,100)/source[0,100),
        // clip B seq[100,200)/source[100,200).
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipA",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipB",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        let subtitles = [
            SubtitleSegment(index: 1, start: atFrame(110), end: atFrame(120), text: "Hello & <FCP>")
        ]
        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let parsed = FinalCutProjectImport.parse(xml)

        #expect(parsed.clips.count == 2)
        #expect(parsed.clips[0].timelineStartFrame == 0)
        #expect(parsed.clips[0].sourceStartFrame == 0)
        #expect(parsed.clips[0].durationFrame == 100)
        #expect(parsed.clips[1].timelineStartFrame == 100)
        #expect(parsed.clips[1].sourceStartFrame == 100)
        #expect(parsed.clips[1].durationFrame == 100)

        // Same source → identical asset ref → a same-source cut at frame 100.
        #expect(parsed.clips[0].assetRef == parsed.clips[1].assetRef)
        #expect(parsed.cuts.count == 1)
        #expect(parsed.cuts[0].timelineFrame == 100)
        #expect(parsed.cuts[0].sameSource == true)

        // Caption text round-trips unescaped and is nested in an asset-clip.
        #expect(parsed.captions.count == 1)
        #expect(parsed.captions[0].text == "Hello & <FCP>")
        #expect(parsed.captions[0].ownerAssetRef == parsed.clips[1].assetRef)
        #expect(parsed.captions[0].durationFrame >= 1)
    }

    @Test func differentSourceClipsAreNotSameSourceCut() throws {
        let clips = [
            FinalCutProjectExportClip(fileURL: URL(fileURLWithPath: "/tmp/a.mov"), displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: URL(fileURLWithPath: "/tmp/b.mov"), displayName: "B",
                                      timelineStart: atFrame(100), sourceStart: 0, duration: lengthFrames(100))
        ]
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(10), end: atFrame(20), text: "cap")]
        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let parsed = FinalCutProjectImport.parse(xml)

        #expect(parsed.clips.count == 2)
        #expect(parsed.clips[0].assetRef != parsed.clips[1].assetRef)
        #expect(parsed.cuts.count == 1)
        #expect(parsed.cuts[0].sameSource == false)
    }

    @Test func parsesFrameDurationFromFormat() throws {
        let clips = [
            FinalCutProjectExportClip(fileURL: URL(fileURLWithPath: "/tmp/a.mov"), displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(60))
        ]
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(1), end: atFrame(30), text: "cap")]
        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let parsed = FinalCutProjectImport.parse(xml)
        #expect(abs(parsed.frameDurationSeconds - 1.0 / 30.0) < 1e-6)
        #expect(parsed.clips.count == 1)
        #expect(parsed.captions.count == 1)
    }

    @Test func parsesManyCaptionsWithCachedAttributeRegexes() throws {
        // Guards the precompiled/shared attribute-regex path and the
        // single-split parse loop: a project with many titles must parse every
        // caption's text/offset/duration exactly as a per-call-compiled regex
        // would. Frame-centered subtitle times keep the exporter on the
        // intended frames.
        let src = URL(fileURLWithPath: "/tmp/movie.mov")
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "ClipA",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(400))
        ]
        let subtitles = (0..<50).map { i in
            SubtitleSegment(
                index: i + 1,
                start: atFrame(i * 6),
                end: atFrame(i * 6 + 4),
                text: "seg \(i) & <x>"
            )
        }
        let xml = try FinalCutProjectExport.makeXML(
            video: video(), subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/rt.srt"), clips: clips
        )
        let parsed = FinalCutProjectImport.parse(xml)

        #expect(parsed.captions.count == 50)
        for i in 0..<50 {
            #expect(parsed.captions[i].text == "seg \(i) & <x>")
            #expect(parsed.captions[i].durationFrame >= 1)
        }
        // The frame timebase still resolves from <format> in the same pass.
        #expect(abs(parsed.frameDurationSeconds - 1.0 / 30.0) < 1e-6)
    }

    @Test func emptyOrMalformedInputYieldsEmptyProject() {
        let parsed = FinalCutProjectImport.parse("not xml at all")
        #expect(parsed.clips.isEmpty)
        #expect(parsed.captions.isEmpty)
        #expect(parsed.cuts.isEmpty)
    }
}
