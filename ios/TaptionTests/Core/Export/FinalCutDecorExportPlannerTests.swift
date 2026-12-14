import AVFoundation
import CoreGraphics
import FinalierDecorKit
import Foundation
import Testing
@testable import Taption

/// FCPEMO1214: emoticons reach Final Cut Pro as one clip per item with the
/// "Emoticons" role (owner 1-1), keyframes where FCPXML can express the
/// motion and an alpha movie otherwise (owner 2-1).
struct FinalCutDecorExportPlannerTests {
    private let width = 1920
    private let height = 1080

    private func shape(
        _ id: String, _ range: Range<Int>, layer: Int = 0,
        transform: DecorTransform = .centered, opacity: Double = 1,
        animation: DecorAnimation = .none, hidden: Bool = false
    ) -> DecorItem {
        DecorItem(
            id: id, startFrame: range.lowerBound, endFrameExclusive: range.upperBound, layer: layer,
            transform: transform, opacity: opacity, isHidden: hidden, animation: animation,
            content: .shape(DecorShape(kind: .rectangle, widthFraction: 0.25, fillHex: "#FF0000", strokeHex: nil)))
    }

    private func text(_ id: String, animation: DecorAnimation) -> DecorItem {
        DecorItem(
            id: id, startFrame: 0, endFrameExclusive: 60, animation: animation,
            content: .text(DecorTextSticker(text: "와 대박", fontSize: 300, fill: .solid("#FFFFFF"))))
    }

    private func plan(_ items: [DecorItem], fps: Double = 30) -> [FinalCutDecorExportItem] {
        FinalCutDecorExportPlanner.plan(
            document: DecorDocument(items: items), decorFPS: fps, exportFPS: fps,
            canvasWidth: width, canvasHeight: height)
    }

    // MARK: Lanes

    @Test func lanesStackBackToFrontAndNeverShareOverlappingItems() throws {
        // Document order: front (layer 2), back (layer 0), later back (layer 0).
        let planned = plan([
            shape("front", 50..<150, layer: 2),
            shape("back", 0..<100, layer: 0),
            shape("laterBack", 120..<200, layer: 0)
        ])
        let lane = Dictionary(uniqueKeysWithValues: planned.map { ($0.itemID, $0.lane) })
        // Ordered by layer, then document order.
        #expect(planned.map(\.itemID) == ["back", "laterBack", "front"])
        // "laterBack" does not overlap "back", so it reuses lane 1.
        #expect(lane["back"] == 1)
        #expect(lane["laterBack"] == 1)
        // "front" overlaps both and must sit above them.
        #expect(lane["front"] == 2)
        for a in planned {
            for b in planned where a.itemID != b.itemID && a.lane == b.lane {
                #expect(a.endFrameExclusive <= b.startFrame || b.endFrameExclusive <= a.startFrame)
            }
        }
    }

    @Test func frontItemStaysAboveABackItemEvenWhenALowerLaneIsFree() throws {
        let lanes = FinalCutDecorExportPlanner.lanes(for: [(0, 100), (200, 300), (50, 250)])
        // The third overlaps the first (lane 1) and the second (lane 1): lane 2.
        #expect(lanes == [1, 1, 2])
        let stacked = FinalCutDecorExportPlanner.lanes(for: [(0, 100), (0, 100), (0, 100)])
        #expect(stacked == [1, 2, 3])
    }

    @Test func hiddenAndEmptyItemsAreNotExported() throws {
        let planned = plan([shape("hidden", 0..<30, hidden: true), shape("empty", 10..<10), shape("seen", 0..<30)])
        #expect(planned.map(\.itemID) == ["seen"])
        #expect(planned.first?.mediaFilename == "FINALiER-Emoticon-001.png")
    }

    // MARK: Transform

    @Test func positionIsPercentOfHeightFromCentreWithYUp() throws {
        let planned = plan([shape(
            "a", 0..<30,
            transform: DecorTransform(centerX: 0.75, centerY: 0.25, scale: 1, rotationDegrees: 30),
            opacity: 0.6)])
        let item = try #require(planned.first)
        #expect(abs(item.positionX - 0.25 * 1920 / 1080 * 100) < 0.000_1)
        #expect(abs(item.positionY - 25) < 0.000_1)
        #expect(item.rotation == -30)
        #expect(item.opacity == 0.6)
        // The media holds the item without its place, turn or opacity.
        #expect(item.renderItem.transform.centerX == 0)
        #expect(item.renderItem.transform.centerY == 0)
        #expect(item.renderItem.transform.rotationDegrees == 0)
        #expect(item.renderItem.opacity == 1)
    }

    @Test func mediaIsTheItemsOwnSizeOnTheExportCanvasPlusEffectRoom() throws {
        // 0.25 of the 3840 reference width = 960 reference px; 1920 canvas = 0.5 px each.
        // Padding: 0.2 × 960 + 80 = 272 reference px a side.
        let planned = plan([shape("a", 0..<30, transform: DecorTransform(centerX: 0.5, centerY: 0.5, scale: 2))])
        let item = try #require(planned.first)
        #expect(item.mediaWidth == Int((960 + 2 * 272) * 2 * 0.5))
        #expect(item.mediaHeight == item.mediaWidth)
        #expect(item.renderItem.transform.scale == 2)
    }

    // MARK: Keyframes

    @Test func fadeInAndOutBecomeOpacityKeyframesOnly() throws {
        let planned = plan([shape(
            "a", 0..<60, opacity: 0.5,
            animation: DecorAnimation(entrance: .fade, entranceFrames: 10, exit: .fade, exitFrames: 10))])
        let item = try #require(planned.first)
        #expect(item.form == .keyframed)
        #expect(item.keyframes.position.isEmpty)
        #expect(item.keyframes.scale.isEmpty)
        #expect(item.keyframes.rotation.isEmpty)
        let opacity = item.keyframes.opacity
        #expect(opacity.first?.frame == 0)
        // outCubic(1/10) = 1 − 0.9³ = 0.271, times the item's own opacity.
        #expect(abs((opacity.first?.values[0] ?? 0) - 0.271 * 0.5) < 0.000_1)
        #expect(opacity.contains { $0.frame == 10 && abs($0.values[0] - 0.5) < 0.000_1 })
        #expect(opacity.last?.frame == 59)
        #expect(abs((opacity.last?.values[0] ?? 0) - 0.271 * 0.5) < 0.000_1)
        // The PNG itself does not animate.
        #expect(item.renderItem.animation == .none)
    }

    @Test func slideMovesPositionInTheItemsTurnedSpace() throws {
        let slide = DecorAnimation(entrance: .slideFromLeft, entranceFrames: 10)
        let upright = try #require(plan([shape("a", 0..<60, animation: slide)]).first)
        let first = try #require(upright.keyframes.position.first)
        // offsetX = −(1 − 0.271) × 0.35 of the natural width (960 ref px = 480 px).
        let dx = -(1 - 0.271) * 0.35 * 480
        #expect(abs(first.values[0] - dx / 1080 * 100) < 0.001)
        #expect(abs(first.values[1]) < 0.000_1)

        // Turned 90° clockwise, the same slide comes from above: y goes up in FCPXML.
        let turned = try #require(plan([shape(
            "b", 0..<60, transform: DecorTransform(centerX: 0.5, centerY: 0.5, rotationDegrees: 90),
            animation: slide)]).first)
        let turnedFirst = try #require(turned.keyframes.position.first)
        #expect(abs(turnedFirst.values[0]) < 0.001)
        #expect(abs(turnedFirst.values[1] - (-dx) / 1080 * 100) < 0.001)
    }

    @Test func popAndZoomBecomeScaleKeyframesAndSpinBecomesRotation() throws {
        let pop = try #require(plan([shape("p", 0..<60, animation: DecorAnimation(entrance: .pop))]).first)
        #expect(pop.form == .keyframed)
        #expect(!pop.keyframes.scale.isEmpty)
        #expect(pop.keyframes.scale.last?.values == [1])

        let zoom = try #require(plan([shape("z", 0..<60, animation: DecorAnimation(exit: .zoom))]).first)
        #expect(zoom.form == .keyframed)
        // Zoom-out grows the item as it leaves.
        #expect((zoom.keyframes.scale.last?.values[0] ?? 0) > 1)

        let spin = try #require(plan([shape(
            "s", 0..<60, transform: DecorTransform(centerX: 0.5, centerY: 0.5, rotationDegrees: 10),
            animation: DecorAnimation(entrance: .spin))]).first)
        #expect(!spin.keyframes.rotation.isEmpty)
        // Rest value is the item's own turn, counter-clockwise in FCPXML.
        #expect(spin.keyframes.rotation.last?.values == [-10])
    }

    // MARK: Still / keyframed / movie

    @Test func motionWithoutAKeyframeFormBecomesAMovie() throws {
        #expect(FinalCutDecorExportPlanner.form(of: shape("s", 0..<60), fps: 30) == .still)
        #expect(FinalCutDecorExportPlanner.form(
            of: shape("f", 0..<60, animation: DecorAnimation(entrance: .fade)), fps: 30) == .keyframed)
        #expect(FinalCutDecorExportPlanner.form(
            of: shape("l", 0..<60, animation: DecorAnimation(loop: .pulse)), fps: 30) == .movie)
        #expect(FinalCutDecorExportPlanner.form(
            of: shape("w", 0..<60, animation: DecorAnimation(entrance: .writeOn)), fps: 30) == .movie)
        #expect(FinalCutDecorExportPlanner.form(
            of: shape("b", 0..<60, animation: DecorAnimation(exit: .blur)), fps: 30) == .movie)
        #expect(FinalCutDecorExportPlanner.form(
            of: text("t", animation: DecorAnimation(entrance: .typewriter, unit: .letter)), fps: 30) == .movie)
        // Letter by letter has no single transform; the whole text does.
        #expect(FinalCutDecorExportPlanner.form(
            of: text("lf", animation: DecorAnimation(entrance: .fade, unit: .letter)), fps: 30) == .movie)
        #expect(FinalCutDecorExportPlanner.form(
            of: text("wf", animation: DecorAnimation(entrance: .fade, unit: .whole)), fps: 30) == .keyframed)

        let gif = DecorItem(
            id: "gif", startFrame: 0, endFrameExclusive: 60,
            content: .image(DecorImageSticker(
                source: .bundled(pack: "p", asset: "a"), widthFraction: 0.2, aspectRatio: 1, isAnimated: true)))
        #expect(FinalCutDecorExportPlanner.form(of: gif, fps: 30) == .movie)

        let replay = DecorItem(
            id: "ink", startFrame: 0, endFrameExclusive: 60,
            content: .drawing(DecorDrawing(
                strokes: [.init(points: [.init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: 500)])],
                playback: .asWritten)))
        #expect(FinalCutDecorExportPlanner.form(of: replay, fps: 30) == .movie)

        let movie = try #require(plan([shape("l", 0..<60, animation: DecorAnimation(loop: .pulse))]).first)
        #expect(movie.mediaFilename == "FINALiER-Emoticon-001.mov")
        #expect(movie.keyframes.isEmpty)
        // The movie keeps the motion, and has room for the pulse.
        #expect(movie.renderItem.animation.loop == .pulse)
        #expect(movie.mediaWidth % 2 == 0 && movie.mediaHeight % 2 == 0)
        let still = try #require(plan([shape("s", 0..<60)]).first)
        #expect(movie.mediaWidth > still.mediaWidth)
    }

    // MARK: FCPXML

    private let video = FinalCutProjectExportVideo(
        fileURL: URL(fileURLWithPath: "/Media/clip.mov"), duration: 10, fps: 30, width: 1920, height: 1080)
    private let subtitles = [
        SubtitleSegment(index: 1, start: 0, end: 2, text: "one"),
        SubtitleSegment(index: 2, start: 1, end: 3, text: "two")
    ]

    private func xml(_ decorations: [FinalCutDecorExportItem], clips: [FinalCutProjectExportClip] = []) throws -> String {
        try FinalCutProjectExport.makeXML(
            video: video, subtitles: subtitles, srtSidecarURL: URL(fileURLWithPath: "/tmp/c.srt"),
            mediaReferenceMode: .relativeToBundleMedia, clips: clips,
            subtitleRepresentation: .caption(format: .itt, languageCode: "ko"),
            decorations: decorations)
    }

    @Test func projectWithoutDecorationWritesTheSameXML() throws {
        let before = try FinalCutProjectExport.makeXML(
            video: video, subtitles: subtitles, srtSidecarURL: URL(fileURLWithPath: "/tmp/c.srt"),
            mediaReferenceMode: .relativeToBundleMedia,
            subtitleRepresentation: .caption(format: .itt, languageCode: "ko"))
        let hiddenOnly = plan([shape("h", 0..<30, hidden: true)])
        #expect(hiddenOnly.isEmpty)
        #expect(try xml(hiddenOnly) == before)
        #expect(!before.contains("Emoticons"))
    }

    @Test func emoticonClipsSitAboveTheSubtitleLanesWithTheirRoleAndTransform() throws {
        let planned = plan([
            shape("a", 30..<90, transform: DecorTransform(centerX: 0.75, centerY: 0.25, rotationDegrees: 30),
                  opacity: 0.6, animation: DecorAnimation(entrance: .fade, entranceFrames: 4))
        ])
        let output = try xml(planned)
        // Two overlapping subtitles use lanes 1 and 2, so the emoticon is on lane 3.
        #expect(output.contains(#"<video ref="em1" lane="3" offset="1s" start="0s" duration="2s" name="Emoticon 1" role="Emoticons">"#))
        #expect(output.contains(#"<format id="emf1" name="FFVideoFormatRateUndefined" width="#))
        #expect(output.contains(#"<media-rep kind="original-media" src="Media/FINALiER-Emoticon-001.png"/>"#))
        #expect(output.contains(#"<adjust-conform type="none"/>"#))
        #expect(output.contains(#"<adjust-transform position="44.4444 25" scale="1 1" rotation="-30"/>"#))
        #expect(output.contains(#"<adjust-blend amount="0.6">"#))
        #expect(output.contains(#"<param name="amount">"#))
        #expect(output.contains(#"<keyframe time="0s" value="0.3469" interp="linear" curve="linear"/>"#))
        // Resources stay before the library, clips inside the video clip.
        let resourcesEnd = try #require(output.range(of: "</resources>"))
        let asset = try #require(output.range(of: #"<asset id="em1""#))
        #expect(asset.lowerBound < resourcesEnd.lowerBound)
    }

    @Test func emoticonCrossingACutIsSplitWithItsOwnTimeKept() throws {
        let clips = [
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/Media/a.mov"), displayName: "A",
                timelineStart: 0, sourceStart: 0, duration: 2),
            FinalCutProjectExportClip(
                fileURL: URL(fileURLWithPath: "/Media/b.mov"), displayName: "B",
                timelineStart: 2, sourceStart: 0, duration: 2)
        ]
        let output = try xml(plan([shape("a", 30..<90)]), clips: clips)
        // Frames 30..<60 in clip A (offset 1s), 60..<90 in clip B (offset 0s,
        // start 1s into the item).
        #expect(output.contains(#"<video ref="em1" lane="3" offset="1s" start="0s" duration="1s""#))
        #expect(output.contains(#"<video ref="em1" lane="3" offset="0s" start="1s" duration="1s""#))
    }

    @Test func movieAssetsCarryTheirDurationAndFrameRate() throws {
        let output = try xml(plan([shape("l", 0..<45, animation: DecorAnimation(loop: .float))]))
        #expect(output.contains(#"<format id="emf1" frameDuration="1/30s" width="#))
        #expect(output.contains(#"duration="3/2s" hasVideo="1" format="emf1" videoSources="1">"#))
        #expect(output.contains(#"src="Media/FINALiER-Emoticon-001.mov""#))
    }

    // MARK: Media

    @Test func pngHoldsTheItemCentredAndClearAround() throws {
        let item = try #require(plan([shape(
            "a", 0..<30, transform: DecorTransform(centerX: 0.9, centerY: 0.1, rotationDegrees: 45))]).first)
        let environment = FinalCutDecorExportMedia.environment(
            canvasWidth: width, canvasHeight: height, fps: 30, images: .shared)
        let image = try #require(FinalCutDecorExportMedia.makeImage(item, atDecorFrame: 0, environment: environment))
        #expect(image.width == item.mediaWidth && image.height == item.mediaHeight)
        let pixels = try #require(rgba(image))
        func alpha(_ x: Int, _ y: Int) -> UInt8 { pixels[(y * image.width + x) * 4 + 3] }
        // Drawn upright and centred: the red square's centre and its corners are
        // filled (a 45° turn would leave them clear), the padding stays clear.
        let half = 480 / 2 - 4
        let cx = image.width / 2
        let cy = image.height / 2
        #expect(alpha(cx, cy) == 255)
        #expect(alpha(cx - half, cy - half) == 255)
        #expect(alpha(cx + half, cy + half) == 255)
        #expect(alpha(4, 4) == 0)
    }

    /// The whole bundle path with real media: PNGs, a real HEVC-with-alpha
    /// movie, the FCPXML and the zip. With `FCPEMO1214_BUNDLE_OUT` set (passed
    /// as `TEST_RUNNER_FCPEMO1214_BUNDLE_OUT`), the bundle is copied there for
    /// inspection on the Mac.
    @Test func bundleCarriesOneMediaFilePerEmoticonNextToTheFCPXML() async throws {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("fcpemo-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        let clip = work.appendingPathComponent("clip.mov")
        try Data("v".utf8).write(to: clip)

        let decorations = plan([
            shape("still", 0..<90, layer: 0, transform: DecorTransform(centerX: 0.25, centerY: 0.3, rotationDegrees: 20)),
            shape("slide", 15..<120, layer: 1, transform: DecorTransform(centerX: 0.7, centerY: 0.6),
                  opacity: 0.8, animation: DecorAnimation(entrance: .slideFromLeft, exit: .fade)),
            shape("fade", 30..<75, layer: 2, animation: DecorAnimation(entrance: .fade, exit: .zoom))
        ])
        #expect(decorations.map(\.form) == [.still, .keyframed, .keyframed])
        let mediaDirectory = work.appendingPathComponent("emoticons", isDirectory: true)
        try fm.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        let media = try await FinalCutDecorExportMedia.write(
            decorations, canvasWidth: width, canvasHeight: height, exportFPS: 30, into: mediaDirectory)
        let bundlePlan = FinalCutProjectBundlePlanner.plan(
            video: FinalCutProjectExportVideo(fileURL: clip, duration: 10, fps: 30, width: width, height: height),
            clips: [])
        let fcpxml = try FinalCutProjectExport.makeXML(
            video: bundlePlan.video, subtitles: subtitles, srtSidecarURL: work.appendingPathComponent("c.srt"),
            mediaReferenceMode: .relativeToBundleMedia,
            subtitleRepresentation: .caption(format: .itt, languageCode: "ko"),
            decorations: decorations)
        let out = work.appendingPathComponent("out", isDirectory: true)
        try fm.createDirectory(at: out, withIntermediateDirectories: true)
        let result = try FinalCutProjectBundleExport.makeBundle(
            name: "Emoticons", fcpxml: fcpxml, srt: nil, media: bundlePlan.media + media, into: out)

        let mediaFolder = result.bundleFolderURL.appendingPathComponent("Media")
        let names = try fm.contentsOfDirectory(atPath: mediaFolder.path).sorted()
        #expect(names == ["FINALiER-Emoticon-001.png", "FINALiER-Emoticon-002.png", "FINALiER-Emoticon-003.png", "clip.mov"])
        for item in decorations {
            let source = try #require(CGImageSourceCreateWithURL(
                mediaFolder.appendingPathComponent(item.mediaFilename) as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == item.mediaWidth && image.height == item.mediaHeight)
            #expect(image.alphaInfo != .none && image.alphaInfo != .noneSkipLast && image.alphaInfo != .noneSkipFirst)
        }
        // Every Media/ reference of the FCPXML is a file of the bundle.
        for name in names {
            #expect(fcpxml.contains("src=\"Media/\(name)\""))
        }
        #expect(fm.fileExists(atPath: result.zipURL.path))

        if let target = ProcessInfo.processInfo.environment["FCPEMO1214_BUNDLE_OUT"], !target.isEmpty {
            let targetURL = URL(fileURLWithPath: target, isDirectory: true)
            try? fm.removeItem(at: targetURL.appendingPathComponent(result.zipURL.lastPathComponent))
            try fm.createDirectory(at: targetURL, withIntermediateDirectories: true)
            try fm.copyItem(at: result.zipURL, to: targetURL.appendingPathComponent(result.zipURL.lastPathComponent))
        }
    }

    /// The simulator has no HEVC-with-alpha hardware encoder (the encoder
    /// reports "required hardware encoder property was not confirmed"), so this
    /// runs on a device or a Mac with one and is skipped elsewhere.
    static let hasAlphaEncoder = (try? SubtitleVideoExportRenderer.makeHardwareAlphaEncoder(
        width: 64, height: 64, fps: 30)) != nil

    @Test(.enabled(if: hasAlphaEncoder)) func movieItemIsAShortTransparentHEVCMovie() async throws {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("fcpemo-mov-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        let item = try #require(plan([shape("loop", 30..<75, animation: DecorAnimation(loop: .pulse, loopFrames: 15))]).first)
        #expect(item.form == .movie)
        let files = try await FinalCutDecorExportMedia.write(
            [item], canvasWidth: width, canvasHeight: height, exportFPS: 30, into: work)
        let movie = AVURLAsset(url: try #require(files.first).sourceURL)
        let track = try #require(try await movie.loadTracks(withMediaType: .video).first)
        let size = try await track.load(.naturalSize)
        #expect(Int(size.width) == item.mediaWidth && Int(size.height) == item.mediaHeight)
        let duration = try await movie.load(.duration)
        #expect(abs(duration.seconds - 1.5) < 0.001)
        let formats = try await track.load(.formatDescriptions)
        #expect(formats.first.map(CMFormatDescriptionGetMediaSubType) == kCMVideoCodecType_HEVCWithAlpha)
    }

    private func rgba(_ image: CGImage) -> [UInt8]? {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        guard let context = CGContext(
            data: &data, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return data
    }
}
