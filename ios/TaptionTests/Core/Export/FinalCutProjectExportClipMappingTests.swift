import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct FinalCutProjectExportClipMappingTests {
    private func makeClip(
        id: String,
        order: Int,
        displayName: String,
        trackType: String = "video",
        kind: MediaAssetKind = .video,
        timelineStart: TimeInterval,
        sourceStart: TimeInterval,
        sourceEnd: TimeInterval
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            timelineTrackType: trackType,
            order: order,
            kind: kind,
            sourceURL: nil,
            displayName: displayName,
            timelineStartFrame: Int((timelineStart * 30).rounded()),
            timelineEndFrame: Int(((timelineStart + (sourceEnd - sourceStart)) * 30).rounded()),
            timelineStart: timelineStart,
            timelineEnd: timelineStart + (sourceEnd - sourceStart),
            sourceFrameCount: Int(((sourceEnd - sourceStart) * 30).rounded()),
            sourceDuration: sourceEnd - sourceStart,
            sourceStartFrame: Int((sourceStart * 30).rounded()),
            sourceEndFrame: Int((sourceEnd * 30).rounded()),
            sourceStart: sourceStart,
            sourceEnd: sourceEnd,
            fps: 30,
            sourceSize: CGSize(width: 1280, height: 720)
        )
    }

    @Test func singleClipMapsTimelineSourceAndDuration() {
        let clip = makeClip(
            id: "a", order: 0, displayName: "A.mov",
            timelineStart: 2.0, sourceStart: 0.5, sourceEnd: 3.5
        )
        let exported = FinalCutProjectExportClip(mappedClip: clip)
        #expect(exported.displayName == "A.mov")
        #expect(exported.timelineStart == 2.0)
        #expect(exported.sourceStart == 0.5)
        #expect(exported.duration == 3.0) // sourceEnd - sourceStart
    }

    @Test func exportClipsSortsByOrder() {
        let clips = [
            makeClip(id: "second", order: 1, displayName: "B.mov", timelineStart: 2.0, sourceStart: 0.5, sourceEnd: 3.5),
            makeClip(id: "first", order: 0, displayName: "A.mov", timelineStart: 0.0, sourceStart: 0.0, sourceEnd: 2.0)
        ]
        let exported = FinalCutProjectExport.exportClips(from: clips)
        #expect(exported.map(\.displayName) == ["A.mov", "B.mov"])
        #expect(exported[0].timelineStart == 0.0)
        #expect(exported[0].duration == 2.0)
        #expect(exported[1].timelineStart == 2.0)
        #expect(exported[1].sourceStart == 0.5)
        #expect(exported[1].duration == 3.0)
    }

    @Test func nonVideoTrackClipsAreExcludedFromSpine() {
        let clips = [
            makeClip(id: "v", order: 0, displayName: "V.mov", timelineStart: 0.0, sourceStart: 0.0, sourceEnd: 2.0),
            makeClip(id: "a", order: 1, displayName: "A.m4a", trackType: "audio", kind: .audio,
                     timelineStart: 0.0, sourceStart: 0.0, sourceEnd: 2.0)
        ]
        let exported = FinalCutProjectExport.exportClips(from: clips)
        #expect(exported.map(\.displayName) == ["V.mov"])
    }

    @Test func emptyClipsMapToEmptyForSingleClipFallback() {
        #expect(FinalCutProjectExport.exportClips(from: []).isEmpty)
    }

    @Test func confirmedCutFramesBecomeSameSourceFCPXMLClipSplits() throws {
        let source = URL(fileURLWithPath: "/tmp/cut-source.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: source,
            duration: 10,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let clips = FinalCutProjectExport.exportClips(
            from: [],
            video: video,
            confirmedCutFrames: [90, 210]
        )

        #expect(clips.count == 3)
        #expect(clips.map(\.fileURL) == [source, source, source])
        #expect(clips.map { Int(($0.timelineStart * 30).rounded()) } == [0, 90, 210])
        #expect(clips.map { Int(($0.sourceStart * 30).rounded()) } == [0, 90, 210])
        #expect(clips.map { Int(($0.duration * 30).rounded()) } == [90, 120, 90])

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 10, text: "caption")],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/cut-source.srt"),
            clips: clips
        )
        let reconstructed = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
        #expect(reconstructed.clips.map(\.timelineStartFrame) == [0, 90, 210])
        #expect(reconstructed.subtitles.count == 3)
    }
}
