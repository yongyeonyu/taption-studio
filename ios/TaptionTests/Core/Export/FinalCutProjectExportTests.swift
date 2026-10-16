import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

private actor ProgressRecorder {
    private var values: [Double] = []

    func append(_ value: Double) {
        values.append(value)
    }

    func snapshot() -> [Double] {
        values
    }
}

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
        #expect(xml.contains(#"<format id="r1" name="FFVideoFormat1080p2997" frameDuration="1001/30000s" width="1920" height="1080"/>"#))
        #expect(xml.contains(#"<media-rep kind="original-media" src="file:///Users/example/Movie%20&amp;%20Trailer.mov"/>"#))
        #expect(xml.contains(#"SRT sidecar: file:///Users/example/Movie%20&amp;%20Trailer.srt"#))
        #expect(xml.contains(#"frameDuration="1001/30000s""#))
        #expect(xml.contains(#"<effect id="r3" name="Basic Title" uid=".../Titles.localized/Bumper:Opener.localized/Basic Title.localized/Basic Title.moti"/>"#))
        #expect(xml.contains(#"<text-style-def id="ts1">"#))
        #expect(xml.contains(#"<title ref="r3" lane="1" offset="29029/30000s" duration="23023/15000s" name="Hello &amp; &lt;Final Cut&gt;">"#))
        #expect(xml.contains(#"</title>"# + "\n" + #"            </asset-clip>"#))
        #expect(xml.contains("Hello &amp; &lt;Final Cut&gt;"))
        #expect(xml.contains("Second line"))
        #expect(!xml.contains(">gap<"))
    }

    @Test func captionRepresentationEmitsEditableCaptionTrackWithITTRole() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/Users/example/Movie.mov"),
            duration: 10,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let subtitles = [
            SubtitleSegment(index: 1, start: 1, end: 2, text: "안녕하세요"),
            SubtitleSegment(index: 2, start: 3, end: 4, text: "Second & <line>")
        ]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/Users/example/Movie.srt"),
            subtitleRepresentation: .caption(format: .itt, languageCode: "ko")
        )

        // Owner (round 1): editable caption TRACK, not a styled <title> overlay.
        #expect(xml.contains(#"<caption lane="1""#))
        #expect(xml.contains(#"role="iTT?captionFormat=ITT.ko""#))
        #expect(xml.contains(#"<text placement="bottom">"#))
        #expect(xml.contains("</caption>"))
        // Content is XML-escaped and non-Latin (Korean) survives.
        #expect(xml.contains("안녕하세요"))
        #expect(xml.contains("Second &amp; &lt;line&gt;"))
        // The subtitle spine entries are captions, not <title> overlays.
        #expect(!xml.contains(#"<title ref="r3" lane="1""#))
    }

    @Test func captionRepresentationCEA608UsesLine21Role() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/Users/example/Movie.mov"),
            duration: 5,
            fps: 30,
            width: 1280,
            height: 720
        )
        let subtitles = [SubtitleSegment(index: 1, start: 1, end: 2, text: "Broadcast")]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/Users/example/Movie.srt"),
            subtitleRepresentation: .caption(format: .cea608, languageCode: "en")
        )

        #expect(xml.contains(#"role="CEA608?captionFormat=CEA-608.Line21;channel=CC1""#))
        #expect(xml.contains(#"<caption lane="1""#))
    }

    @Test func defaultRepresentationStillEmitsTitleOverlayNotCaption() throws {
        // Guard: the native-save default path is unchanged (still <title>, no <caption>).
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/Users/example/Movie.mov"),
            duration: 5,
            fps: 30,
            width: 1280,
            height: 720
        )
        let subtitles = [SubtitleSegment(index: 1, start: 1, end: 2, text: "Hello")]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/Users/example/Movie.srt")
        )

        #expect(xml.contains(#"<title ref="r3" lane="1""#))
        #expect(!xml.contains("<caption"))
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
        #expect(xml.contains(#"<format id="r1" name="FFVideoFormat720p2997" frameDuration="1001/30000s" width="720" height="720"/>"#))
        #expect(xml.contains(#"<asset id="r2" name="DJI_20260217224203_0075_D.MP4" uid="DJI_20260217224203_0075_D.MP4" start="408495087/5000s""#))
        #expect(xml.contains(#"<asset-clip ref="r2" name="DJI_20260217224203_0075_D.MP4" offset="0s" start="408495087/5000s" duration=""#))
        #expect(xml.contains(#" tcFormat="DF">"#))
        #expect(xml.contains(#"<title ref="r3" lane="1" offset="211211/15000s""#))
    }

    @Test func uhdVideoUsesExplicit3840x2160FormatNameForFinalCutImport() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/taycan.mp4"),
            duration: 5,
            fps: 59.94,
            width: 3840,
            height: 2160
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Caption")],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/taycan.srt")
        )

        #expect(xml.contains(#"<format id="r1" name="FFVideoFormat3840x2160p5994" frameDuration="1001/60000s" width="3840" height="2160"/>"#))
    }

    @Test func overlappingCaptionsAreDistributedAcrossMultipleLanes() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/movie.mov"),
            duration: 8,
            fps: 30,
            width: 1920,
            height: 1080
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [
                SubtitleSegment(index: 1, start: 1, end: 3, text: "First"),
                SubtitleSegment(index: 2, start: 2, end: 4, text: "Second"),
                SubtitleSegment(index: 3, start: 4, end: 5, text: "Third")
            ],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/movie.srt")
        )

        #expect(xml.contains(#"<title ref="r3" lane="1" offset="1s" duration="2s""#))
        #expect(xml.contains(#"<title ref="r3" lane="2" offset="2s" duration="2s""#))
        #expect(xml.contains(#"<title ref="r3" lane="1" offset="4s" duration="1s""#))
    }

    @Test func includeVideoXMLUsesActualAssetDurationWhenCaptionsRunLongerThanVideo() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/movie.mov"),
            duration: 2,
            fps: 30,
            width: 1920,
            height: 1080
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 3.5, text: "Long tail")],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/movie.srt")
        )

        #expect(xml.contains(#"<asset id="r2" name="movie.mov" uid="file:///tmp/movie.mov" start="0s" duration="2s" hasVideo="1" hasAudio="1" format="r1">"#))
        #expect(xml.contains(#"<sequence duration="7/2s" format="r1""#))
        #expect(xml.contains(#"<asset-clip ref="r2" name="movie.mov" offset="0s" start="0s" duration="2s">"#))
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
        #expect(xml.contains(#"<gap name="FINALiER Captions" offset="0s" start="0s""#))
        #expect(xml.contains("Subtitle only"))

        let gapOpen = try #require(xml.range(of: "<gap "))
        let titleNode = try #require(xml.range(of: "<title "))
        let gapClose = try #require(xml.range(of: "</gap>"))
        #expect(gapOpen.lowerBound < titleNode.lowerBound)
        #expect(titleNode.upperBound < gapClose.lowerBound)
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
                videoMode: .ipad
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
        let titleNode = try #require(xml.range(of: "<title "))
        let assetClipClose = try #require(xml.range(of: "</asset-clip>"))
        let spineClose = try #require(xml.range(of: "</spine>"))

        #expect(assetClipOpen.lowerBound < titleNode.lowerBound)
        #expect(titleNode.upperBound < assetClipClose.lowerBound)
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

    @Test func copyVideoForRelativeExportReportsProgressAndPreservesBytes() async throws {
        let fileManager = FileManager.default
        let sourceDirectoryURL = fileManager.temporaryDirectory
            .appendingPathComponent("FinalCutProjectExportTests-\(UUID().uuidString)", isDirectory: true)
        let outputDirectoryURL = fileManager.temporaryDirectory
            .appendingPathComponent("FinalCutProjectExportCopy-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: sourceDirectoryURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: outputDirectoryURL, withIntermediateDirectories: true)
        defer {
            try? fileManager.removeItem(at: sourceDirectoryURL)
            try? fileManager.removeItem(at: outputDirectoryURL)
        }

        let sourceURL = sourceDirectoryURL.appendingPathComponent("clip.mp4")
        let sourceData = Data((0..<(1_600_000)).map { UInt8($0 % 251) })
        try sourceData.write(to: sourceURL)

        let recorder = ProgressRecorder()
        let copiedURL = try await FinalCutProjectExport.copyVideoForRelativeExport(
            from: sourceURL,
            to: outputDirectoryURL,
            reportProgress: { progress in
                await recorder.append(progress)
            }
        )

        let recordedProgress = await recorder.snapshot()
        #expect(copiedURL == outputDirectoryURL.appendingPathComponent("clip.mp4"))
        #expect(try Data(contentsOf: copiedURL) == sourceData)
        #expect(recordedProgress.first == 0)
        #expect(recordedProgress.last == 1)
        #expect(recordedProgress.contains(where: { $0 > 0 && $0 < 1 }))
    }

    @Test func resolvedVideoPrefersLoadedSourceMetadataOverFallbackValues() async throws {
        let url = URL(fileURLWithPath: "/tmp/source.mov")
        let sourceTimecode = try #require(VideoSourceTimecode.parse("01:00:00;00", fps: 59.94))

        let resolved = await FinalCutProjectExport.resolvedVideo(
            fileURL: url,
            displayName: "Source.mov",
            fallbackDuration: 10,
            fallbackFPS: 30,
            fallbackWidth: 1920,
            fallbackHeight: 1080,
            metadataLoader: { _ in
                VideoFileMetadata(
                    duration: 465.848717,
                    fps: 59.94,
                    resolution: CGSize(width: 3840, height: 2160),
                    details: .empty,
                    sourceTimecode: sourceTimecode
                )
            }
        )

        #expect(resolved.fileURL == url)
        #expect(resolved.displayName == "Source.mov")
        #expect(resolved.duration == 465.848717)
        #expect(resolved.fps == FrameClockSync.normalizeFPS(59.94))
        #expect(resolved.width == 3840)
        #expect(resolved.height == 2160)
        #expect(resolved.sourceTimecode == sourceTimecode)
    }

    @Test func xmlIncludesCustomStylingAndPositionCalibration() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/movie.mov"),
            duration: 5,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let subtitles = [
            SubtitleSegment(index: 1, start: 1, end: 3, text: "Calibrated Position")
        ]
        let customStyle = SubtitleStyleSettings(
            fontFamily: "Helvetica Neue",
            fontSize: 50,
            alignment: .left,
            verticalOffset: 20, // calibrated offset: -400 + (1.5 * 20) = -370
            isBold: true,
            textColorHex: "#FF0000",
            borderColorHex: "#00FF00",
            borderWidth: 3
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/tmp/movie.srt"),
            styleSettings: customStyle
        )

        // Assert resource definitions
        #expect(xml.contains(#"<text-style-def id="ts1">"#))
        // Font resolved to HelveticaNeue-Bold
        #expect(xml.contains(#"font="HelveticaNeue-Bold""#))
        // FontSize: 50 * 1.3333333 = 67
        #expect(xml.contains(#"fontSize="67""#))
        // FontColor: FF0000 RGBA (1 0 0 1)
        #expect(xml.contains(#"fontColor="1.000000 0.000000 0.000000 1.000000""#))
        // StrokeColor: 00FF00 RGBA (0 1 0 1)
        #expect(xml.contains(#"strokeColor="0.000000 1.000000 0.000000 1.000000""#))
        // StrokeWidth: 3 * 1.3333333 = 4.0
        #expect(xml.contains(#"strokeWidth="4.0""#))
        // Alignment: left
        #expect(xml.contains(#"alignment="left""#))
        // Bold: 1
        #expect(xml.contains(#"bold="1""#))

        // Assert title position: value="0 -370.000"
        #expect(xml.contains(#"<param name="Position" key="9999/999166631/999166633/1/100/101" value="0 -370.000"/>"#))
    }

    @Test func xmlKeepsImportedPostScriptFontNameExact() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/movie.mov"),
            duration: 5,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let style = SubtitleStyleSettings(
            fontFamily: "CreatorDisplay-Regular",
            isBold: true
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 1, end: 3, text: "Custom face")],
            srtSidecarURL: URL(fileURLWithPath: "/tmp/movie.srt"),
            styleSettings: style
        )

        #expect(xml.contains(#"font="CreatorDisplay-Regular""#))
    }

    @Test func multiclipSpineEmitsAssetClipsAndAnchoredCaptions() throws {
        let video = FinalCutProjectExportVideo(
            displayName: "proj",
            duration: 20,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let clips = [
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/m/A.mov"),
                displayName: "A",
                timelineStart: 0,
                sourceStart: 0,
                duration: 10
            ),
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/m/B.mov"),
                displayName: "B",
                timelineStart: 10,
                sourceStart: 0,
                duration: 10
            )
        ]
        let subtitles = [
            SubtitleSegment(index: 1, start: 1, end: 2.5, text: "First"),
            SubtitleSegment(index: 2, start: 11, end: 12, text: "Second")
        ]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/m/proj.srt"),
            clips: clips
        )

        // Two distinct source assets.
        #expect(xml.contains(#"<asset id="a1" name="A" uid="file:///m/A.mov" start="0s" duration="10s" hasVideo="1" hasAudio="1" format="r1">"#))
        #expect(xml.contains(#"<asset id="a2" name="B" uid="file:///m/B.mov" start="0s" duration="10s" hasVideo="1" hasAudio="1" format="r1">"#))
        // Clips laid end-to-end on the spine (clip count / in-out / order / cut points).
        #expect(xml.contains(#"<asset-clip ref="a1" offset="0s" name="A" start="0s" duration="10s">"#))
        #expect(xml.contains(#"<asset-clip ref="a2" offset="10s" name="B" start="0s" duration="10s">"#))
        // Captions anchored inside their containing clip with parent-relative offsets.
        #expect(xml.contains(#"<title ref="r3" lane="1" offset="1s" duration="3/2s" name="First">"#))
        #expect(xml.contains(#"<title ref="r3" lane="1" offset="1s" duration="1s" name="Second">"#))
        // Multiclip mode does not emit the single-clip r2 asset fallback.
        #expect(!xml.contains(#"id="r2""#))
    }

    @Test func multiclipSplitsBoundarySpanningSubtitleAtCut() throws {
        // Owner decision (item #3): a subtitle straddling a cut is split at the
        // boundary — one title per side, each clipped to its clip's range.
        let video = FinalCutProjectExportVideo(
            displayName: "proj",
            duration: 20,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let clips = [
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/m/A.mov"),
                displayName: "A",
                timelineStart: 0,
                sourceStart: 0,
                duration: 10
            ),
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/m/B.mov"),
                displayName: "B",
                timelineStart: 10,
                sourceStart: 0,
                duration: 10
            )
        ]
        // Spans the 10s cut: 9s..12s.
        let subtitles = [SubtitleSegment(index: 1, start: 9, end: 12, text: "Span")]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: URL(fileURLWithPath: "/m/proj.srt"),
            clips: clips
        )

        // Clip A gets 9s..10s (local offset 9s, duration 1s).
        #expect(xml.contains(#"<title ref="r3" lane="1" offset="9s" duration="1s" name="Span">"#))
        // Clip B gets 10s..12s (local offset 0s, duration 2s).
        #expect(xml.contains(#"<title ref="r3" lane="1" offset="0s" duration="2s" name="Span">"#))
        // The unsplit full 3s duration must NOT appear anywhere.
        #expect(!xml.contains(#"duration="3s" name="Span""#))
    }

    @Test func multiclipInsertsGapForHoleBetweenClips() throws {
        let video = FinalCutProjectExportVideo(
            displayName: "p",
            duration: 30,
            fps: 30,
            width: 1280,
            height: 720
        )
        let clips = [
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/m/A.mov"),
                displayName: "A",
                timelineStart: 0,
                sourceStart: 0,
                duration: 5
            ),
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/m/B.mov"),
                displayName: "B",
                timelineStart: 10,
                sourceStart: 2,
                duration: 5
            )
        ]

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 1, end: 2, text: "Cap")],
            srtSidecarURL: URL(fileURLWithPath: "/m/p.srt"),
            clips: clips
        )

        #expect(xml.contains(#"<asset-clip ref="a1" offset="0s" name="A" start="0s" duration="5s">"#))
        // Hole from 5s to 10s becomes a gap on the spine.
        #expect(xml.contains(#"<gap name="FINALiER Timeline" offset="5s" start="0s" duration="5s">"#))
        // Second clip keeps its source in-point (2s) and timeline position (10s).
        #expect(xml.contains(#"<asset-clip ref="a2" offset="10s" name="B" start="2s" duration="5s">"#))
    }

    @Test func emptyClipsKeepsSingleClipSpine() throws {
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/m/Solo.mov"),
            duration: 5,
            fps: 30,
            width: 1920,
            height: 1080
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 1, end: 2, text: "Solo")],
            srtSidecarURL: URL(fileURLWithPath: "/m/Solo.srt"),
            clips: []
        )

        #expect(xml.contains(#"<asset id="r2""#))
        #expect(!xml.contains(#"id="a1""#))
        #expect(xml.contains(#"<asset-clip ref="r2""#))
    }

    @Test func multiclipDissolveEmitsStandardTransitionResourcesAndShortensSequence() throws {
        let video = FinalCutProjectExportVideo(
            displayName: "transition",
            duration: 20,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let clips = [
            FinalCutProjectExportClip(
                stableClipID: "clip-a",
                fileURL: URL(fileURLWithPath: "/m/A.mov"),
                displayName: "A",
                timelineStart: 0,
                sourceStart: 0,
                duration: 10
            ),
            FinalCutProjectExportClip(
                stableClipID: "clip-b",
                fileURL: URL(fileURLWithPath: "/m/B.mov"),
                displayName: "B",
                timelineStart: 10,
                sourceStart: 0,
                duration: 10
            )
        ]
        let transition = NLEClipTransition(
            leftClipID: "clip-a",
            rightClipID: "clip-b",
            audioMode: .equalPower,
            durationFrames: 15
        )

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 9, end: 10.5, text: "Span")],
            srtSidecarURL: URL(fileURLWithPath: "/m/transition.srt"),
            clips: clips,
            clipTransitions: [transition]
        )

        #expect(xml.contains(#"<sequence duration="39/2s""#))
        #expect(xml.contains(#"<asset-clip ref="a2" offset="19/2s" name="B""#))
        #expect(xml.contains(#"<transition name="Cross Dissolve" offset="19/2s" duration="1/2s">"#))
        #expect(xml.contains(#"<filter-video ref="r4" name="Cross Dissolve"/>"#))
        #expect(xml.contains(#"<filter-audio ref="r5" name="Audio Crossfade"/>"#))
        #expect(xml.components(separatedBy: #"name="Span""#).count - 1 == 2)
    }
}
