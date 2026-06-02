import Foundation
import Testing
@testable import iPadSubtitleEditor

struct FinalCutProjectExportTests {
    @Test func defaultFilenameUsesVideoStemAndFCPXMLExtension() {
        let filename = FinalCutProjectExport.defaultFilename(
            videoURL: URL(fileURLWithPath: "/tmp/Clip One.mov"),
            srtURL: URL(fileURLWithPath: "/tmp/Clip One.srt")
        )

        #expect(filename == "Clip One_final_cut.fcpxml")
    }

    @Test func defaultSidecarFilenameUsesVideoStemAndSRTSuffix() {
        let filename = FinalCutProjectExport.defaultSidecarFilename(
            videoURL: URL(fileURLWithPath: "/tmp/Clip One.mov"),
            srtURL: nil
        )

        #expect(filename == "Clip One_final_cut.srt")
    }

    @Test func xmlIncludesVideoReferenceSRTSidecarAndCaptionLane() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/Users/example/Movie & Trailer.mov"),
            duration: 10,
            fps: 29.97,
            width: 1920,
            height: 1080
        )
        let subtitles = [
            SubtitleSegment(index: 1, start: 1, end: 2.5, text: "Hello & <Final Cut>"),
            SubtitleSegment(index: 2, start: 3, end: 4, text: "Second line"),
            SubtitleSegment(index: 3, start: 4, end: 5, text: "", isGap: false),
            SubtitleSegment(index: 4, start: 5, end: 6, text: "gap", isGap: true)
        ]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/Users/example/Movie & Trailer.srt")
        )

        #expect(xml.contains(#"<fcpxml version="1.10">"#))
        #expect(xml.contains(#"<media-rep kind="original-media" src="file:///Users/example/Movie%20&amp;%20Trailer.mov"/>"#))
        #expect(xml.contains(#"SRT sidecar: file:///Users/example/Movie%20&amp;%20Trailer.srt"#))
        #expect(xml.contains(#"frameDuration="1001/30000s""#))
        #expect(xml.contains(#"<caption lane="1" offset="29029/30000s" duration="23023/15000s" role="Taption Subtitles?captionFormat=ITT.en">"#))
        #expect(xml.contains(#"</caption>"# + "\n" + #"            </asset-clip>"#))
        #expect(xml.contains("Hello &amp; &lt;Final Cut&gt;"))
        #expect(xml.contains("Second line"))
        #expect(!xml.contains(">gap<"))
    }

    @Test func relativeMediaReferenceUsesSameFolderFilenameForFinalCutImport() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/Users/example/Movie & Trailer.mov"),
            duration: 10,
            fps: 30,
            width: 1920,
            height: 1080
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 1, end: 2, text: "Caption")],
            srtSidecarURL: URL(fileURLWithPath: "/Users/example/Movie & Trailer.srt"),
            mediaReferenceMode: .relativeToFCPXML
        )

        #expect(xml.contains(#"<media-rep kind="original-media" src="Movie%20&amp;%20Trailer.mov"/>"#))
        #expect(xml.contains(#"uid="Movie%20&amp;%20Trailer.mov""#))
        #expect(!xml.contains(#"src="file:///Users/example/"#))
    }

    @Test func sourceTimecodeOffsetsAssetClipStartForFinalCutImport() throws {
        let sourceTimecode = try #require(VideoSourceTimecode.parse("22:41:39;02", fps: 29.97))
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/Users/example/DJI_20260217224203_0075_D.MP4"),
            duration: 179.312467,
            fps: 29.97,
            width: 720,
            height: 720,
            sourceTimecode: sourceTimecode
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 14.114, end: 15.616, text: "Macau")],
            srtSidecarURL: URL(fileURLWithPath: "/Users/example/DJI_20260217224203_0075_D.srt"),
            mediaReferenceMode: .relativeToFCPXML
        )

        #expect(sourceTimecode.startFrame == 2_448_522)
        #expect(xml.contains(#"<asset id="r2" name="DJI_20260217224203_0075_D.MP4" uid="DJI_20260217224203_0075_D.MP4" start="408495087/5000s""#))
        #expect(xml.contains(#"<asset-clip ref="r2" name="DJI_20260217224203_0075_D.MP4" offset="0s" start="408495087/5000s" duration=""#))
        #expect(xml.contains(#" tcFormat="DF">"#))
        #expect(xml.contains(#"<caption lane="1" offset="211211/15000s""#))
    }

    @Test func excludeVideoXMLOmitsMediaReferenceAndPlacesCaptionsInGap() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/Users/example/Movie.mov"),
            duration: 10,
            fps: 30,
            width: 1920,
            height: 1080
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 1, end: 2, text: "Subtitle only")],
            srtSidecarURL: URL(fileURLWithPath: "/Users/example/Movie.srt"),
            videoMode: .excludeVideo
        )

        #expect(!xml.contains("<asset id=\"r2\""))
        #expect(!xml.contains("<media-rep "))
        #expect(!xml.contains("<asset-clip "))
        #expect(xml.contains(#"<gap name="Taption Captions" offset="0s" start="0s""#))
        #expect(xml.contains("Subtitle only"))

        let gapOpen = try #require(xml.range(of: "<gap "))
        let caption = try #require(xml.range(of: "<caption "))
        let gapClose = try #require(xml.range(of: "</gap>"))
        #expect(gapOpen.lowerBound < caption.lowerBound)
        #expect(caption.upperBound < gapClose.lowerBound)
    }

    @Test func includeVideoXMLRequiresAFileReference() {
        let video = FinalCutProjectExportVideo(
            displayName: "Photos Clip",
            duration: 10,
            fps: 30,
            width: 1920,
            height: 1080
        )

        #expect(throws: FinalCutProjectExportError.missingFilesVideoReference) {
            _ = try FinalCutProjectExport.makeXML(
                video: video,
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Caption")],
                srtSidecarURL: URL(fileURLWithPath: "/tmp/photos.srt"),
                videoMode: .includeVideo
            )
        }
    }

    @Test func xmlAnchorsCaptionsInsideAssetClipForFCPXMLDTDCompatibility() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/movie.mov"),
            duration: 3,
            fps: 30,
            width: 1280,
            height: 720
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Caption")],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/movie.srt")
        )

        let assetClipOpen = try #require(xml.range(of: "<asset-clip "))
        let caption = try #require(xml.range(of: "<caption "))
        let assetClipClose = try #require(xml.range(of: "</asset-clip>"))
        let spineClose = try #require(xml.range(of: "</spine>"))

        #expect(assetClipOpen.lowerBound < caption.lowerBound)
        #expect(caption.upperBound < assetClipClose.lowerBound)
        #expect(assetClipClose.upperBound < spineClose.lowerBound)
    }

    @Test func xmlRejectsEmptyCaptionSet() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/movie.mov"),
            duration: 5,
            fps: 30,
            width: 1280,
            height: 720
        )

        #expect(throws: FinalCutProjectExportError.noSubtitles) {
            _ = try FinalCutProjectExport.makeXML(
                video: video,
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "", isGap: false)],
                srtSidecarURL: URL(fileURLWithPath: "/tmp/movie.srt")
            )
        }
    }
}
