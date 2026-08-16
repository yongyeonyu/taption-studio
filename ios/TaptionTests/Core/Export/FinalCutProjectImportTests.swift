import Foundation
import TaptionCoreEngine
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

    @Test func roundTripsStandardDissolveAndEqualPowerAudioAtExactFrames() throws {
        let clips = [
            FinalCutProjectExportClip(
                stableClipID: "a",
                fileURL: URL(fileURLWithPath: "/tmp/a.mov"),
                displayName: "A",
                timelineStart: 0,
                sourceStart: 0,
                duration: 10
            ),
            FinalCutProjectExportClip(
                stableClipID: "b",
                fileURL: URL(fileURLWithPath: "/tmp/b.mov"),
                displayName: "B",
                timelineStart: 10,
                sourceStart: 0,
                duration: 10
            )
        ]
        let xml = try FinalCutProjectExport.makeXML(
            video: FinalCutProjectExportVideo(
                displayName: "transition",
                duration: 20,
                fps: 30,
                width: 1920,
                height: 1080
            ),
            subtitles: [SubtitleSegment(index: 1, start: 9, end: 10.5, text: "Span")],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/transition.srt"),
            clips: clips,
            clipTransitions: [
                NLEClipTransition(
                    leftClipID: "a",
                    rightClipID: "b",
                    audioMode: .equalPower,
                    durationFrames: 15
                )
            ]
        )

        let parsed = FinalCutProjectImport.parse(xml)
        let parsedTransition = try #require(parsed.transitions.first)
        #expect(parsed.clips.map(\.timelineStartFrame) == [0, 285])
        #expect(parsedTransition.leftClipIndex == 0)
        #expect(parsedTransition.rightClipIndex == 1)
        #expect(parsedTransition.durationFrame == 15)
        #expect(parsedTransition.isSupportedDissolve)
        #expect(parsedTransition.hasSupportedAudioCrossfade)
        #expect(parsed.cuts.first?.timelineFrame == 292)

        let reconstructed = FinalCutProjectImport.reconstruct(parsed)
        #expect(reconstructed.clips.map(\.timelineStartFrame) == [0, 300])
        #expect(reconstructed.transitions.count == 1)
        #expect(reconstructed.transitions[0].leftClipID == reconstructed.clips[0].id)
        #expect(reconstructed.transitions[0].rightClipID == reconstructed.clips[1].id)
        #expect(reconstructed.transitions[0].durationFrames == 15)
        #expect(reconstructed.transitions[0].audioMode == .equalPower)
        #expect(reconstructed.unsupportedTransitionLocations.isEmpty)
        #expect(
            NLEClipTransitionEngineAdapter.projection(
                clips: reconstructed.clips,
                transitions: reconstructed.transitions
            ).totalFrames == 585
        )
    }

    @Test func unsupportedTransitionFallsBackAndReportsItsEditPoint() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <fcpxml version="1.10">
          <resources>
            <format id="r1" frameDuration="1/30s" width="1920" height="1080"/>
            <asset id="a1" name="A" uid="file:///tmp/a.mov"><media-rep kind="original-media" src="file:///tmp/a.mov"/></asset>
            <asset id="a2" name="B" uid="file:///tmp/b.mov"><media-rep kind="original-media" src="file:///tmp/b.mov"/></asset>
            <effect id="r9" name="Page Curl" uid="Page Curl"/>
          </resources>
          <library><event><project><sequence duration="19s" format="r1"><spine>
            <asset-clip ref="a1" offset="0s" start="0s" duration="10s"></asset-clip>
            <transition name="Page Curl" offset="9s" duration="1s"><filter-video ref="r9" name="Page Curl"/></transition>
            <asset-clip ref="a2" offset="9s" start="0s" duration="10s"></asset-clip>
          </spine></sequence></project></event></library>
        </fcpxml>
        """

        let reconstructed = FinalCutProjectImport.reconstruct(
            FinalCutProjectImport.parse(xml)
        )
        #expect(reconstructed.transitions.isEmpty)
        #expect(reconstructed.unsupportedTransitionLocations == [285])
    }

    @Test func standardTransitionParsingIgnoresLineBreaksTagPackingAndAttributeOrder() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <fcpxml version="1.10"><resources>
          <format width="1920"
                  frameDuration="1/30s" id="r1" height="1080"/>
          <asset uid="file:///tmp/a.mov" id="a1" name="A"/>
          <asset name="B" id="a2" uid="file:///tmp/b.mov"/>
          <effect name="Cross Dissolve" id="rv" uid="Cross Dissolve"/>
          <effect uid="Crossfade" id="ra" name="Crossfade"/>
        </resources><library><event><project><sequence><spine>
          <asset-clip duration="10s" start="0s" name="A" ref="a1" offset="0s"></asset-clip>
          <transition duration="1/2s"
                      offset="19/2s" name="External Wrapper"><filter-video
              name="Cross Dissolve" ref="rv"/><filter-audio ref="ra"
              name="Crossfade"/></transition><asset-clip name="B" ref="a2"
              duration="10s" start="0s"><title duration="1s" lane="1"
              name="Two  spaces" offset="1s"/></asset-clip>
        </spine></sequence></project></event></library></fcpxml>
        """

        let parsed = FinalCutProjectImport.parse(xml)
        let transition = try #require(parsed.transitions.first)

        #expect(parsed.clips.map(\.timelineStartFrame) == [0, 285])
        #expect(transition.leftClipIndex == 0)
        #expect(transition.rightClipIndex == 1)
        #expect(transition.durationFrame == 15)
        #expect(transition.isSupportedDissolve)
        #expect(transition.hasSupportedAudioCrossfade)
        #expect(parsed.captions.first?.text == "Two  spaces")
        #expect(parsed.captions.first?.ownerClipIndex == 1)
    }
}
