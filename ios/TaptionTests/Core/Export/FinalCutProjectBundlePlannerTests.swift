import Foundation
import Testing
@testable import Taption

struct FinalCutProjectBundlePlannerTests {
    /// Extracts and percent-decodes every `src="Media/…"` reference in the XML.
    private func mediaRefs(in xml: String) -> [String] {
        var refs: [String] = []
        let marker = #"src="Media/"#
        var cursor = xml.startIndex
        while let start = xml.range(of: marker, range: cursor..<xml.endIndex) {
            guard let end = xml.range(of: "\"", range: start.upperBound..<xml.endIndex) else { break }
            let encoded = String(xml[start.upperBound..<end.lowerBound])
            refs.append(encoded.removingPercentEncoding ?? encoded)
            cursor = end.upperBound
        }
        return refs
    }

    @Test func everyEmittedMediaRefHasAMatchingBundleFile() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/a/main.mov"),
            duration: 10, fps: 30, width: 1920, height: 1080
        )
        let clips = [
            FinalCutProjectExportClip(fileURL: URL(fileURLWithPath: "/a/main.mov"), displayName: "c1", timelineStart: 0, sourceStart: 0, duration: 4),
            FinalCutProjectExportClip(fileURL: URL(fileURLWithPath: "/b/second.mov"), displayName: "c2", timelineStart: 4, sourceStart: 0, duration: 4)
        ]

        let plan = FinalCutProjectBundlePlanner.plan(video: video, clips: clips)
        let xml = try FinalCutProjectExport.makeXML(
            video: plan.video,
            subtitles: [SubtitleSegment(index: 1, start: 1, end: 2, text: "hi")],
            srtSidecarURL: URL(fileURLWithPath: "/a/main.srt"),
            mediaReferenceMode: .relativeToBundleMedia,
            clips: plan.clips,
            subtitleRepresentation: .caption(format: .itt, languageCode: "ko")
        )

        let refs = Set(mediaRefs(in: xml))
        let bundled = Set(plan.media.map(\.bundleFilename))
        #expect(!refs.isEmpty)
        // Crux invariant: every emitted Media/ reference is a file the bundle copies.
        #expect(refs.isSubset(of: bundled))
    }

    @Test func distinctSourcesWithSameFilenameAreDisambiguated() {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/one/clip.mov"),
            duration: 5, fps: 30, width: 1280, height: 720
        )
        let clips = [
            FinalCutProjectExportClip(fileURL: URL(fileURLWithPath: "/one/clip.mov"), displayName: "a", timelineStart: 0, sourceStart: 0, duration: 2),
            FinalCutProjectExportClip(fileURL: URL(fileURLWithPath: "/two/clip.mov"), displayName: "b", timelineStart: 2, sourceStart: 0, duration: 2)
        ]

        let plan = FinalCutProjectBundlePlanner.plan(video: video, clips: clips)
        let names = plan.media.map(\.bundleFilename)

        // Distinct /one/clip.mov and /two/clip.mov → unique bundle names.
        #expect(Set(names).count == names.count)
        #expect(names.contains("clip.mov"))
        #expect(names.contains("clip-2.mov"))
        // The source shared by the video + first clip maps to a single media entry.
        #expect(plan.media.filter { $0.sourceURL.standardizedFileURL.path == "/one/clip.mov" }.count == 1)
    }

    @Test func planRewritesClipReferencesToMediaNames() {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/x/movie.mp4"),
            duration: 8, fps: 30, width: 1920, height: 1080
        )
        let plan = FinalCutProjectBundlePlanner.plan(video: video, clips: [])
        // Single-clip path: the video reference is rewritten to the bundle name.
        #expect(plan.video.fileURL?.lastPathComponent == "movie.mp4")
        #expect(plan.media.map(\.bundleFilename) == ["movie.mp4"])
        #expect(plan.media.first?.sourceURL.standardizedFileURL.path == "/x/movie.mp4")
    }
}
