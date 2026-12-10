import CoreImage
import FinalierDecorKit
import Foundation
import Testing
@testable import Taption

/// TXTDCR1205: an export burns the same decoration the preview shows, only on
/// the frames that have it, and a project without decoration is untouched.
@MainActor
struct DecorExportOverlayTests {
    private func item(
        _ id: String, _ range: Range<Int>, animation: DecorAnimation = .none, hidden: Bool = false
    ) -> DecorItem {
        DecorItem(
            id: id, startFrame: range.lowerBound, endFrameExclusive: range.upperBound,
            isHidden: hidden, animation: animation,
            content: .text(DecorTextSticker(text: "와!", fontSize: 400, fill: .solid("#FF0000")))
        ).normalized()
    }

    private func alpha(of image: CIImage, at point: CGPoint) -> UInt8 {
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(
            image, toBitmap: &pixel, rowBytes: 4,
            bounds: CGRect(x: point.x, y: point.y, width: 1, height: 1),
            format: .RGBA8, colorSpace: nil)
        return pixel[3]
    }

    @Test func nothingToDrawMakesNoOverlay() throws {
        let size = CGSize(width: 640, height: 360)
        #expect(DecorExportOverlay(document: DecorDocument(), fps: 30, renderSize: size) == nil)
        #expect(DecorExportOverlay(
            document: DecorDocument(items: [item("hidden", 0..<30, hidden: true)]), fps: 30, renderSize: size) == nil)
        #expect(DecorExportOverlay.make(data: nil, fps: 30, renderSize: size) == nil)
        #expect(DecorExportOverlay.make(data: Data("not json".utf8), fps: 30, renderSize: size) == nil)
        let data = try DecorDocumentCodec.encode(DecorDocument(items: [item("a", 0..<30)]))
        #expect(DecorExportOverlay.make(data: data, fps: 30, renderSize: size) != nil)
    }

    @Test func overlayCoversOnlyTheItemsFramesAndDrawsAtItsPlace() throws {
        let size = CGSize(width: 640, height: 360)
        let overlay = try #require(DecorExportOverlay(
            document: DecorDocument(items: [item("a", 10..<40)]), fps: 30, renderSize: size))

        #expect(overlay.overlay(atFrame: 9) == nil)
        #expect(overlay.overlay(atFrame: 40) == nil)
        let image = try #require(overlay.overlay(atFrame: 10))
        #expect(image.extent == CGRect(origin: .zero, size: size))

        // The sticker is centred; a corner stays clear so the video shows.
        var hit = false
        for dx in stride(from: -60, through: 60, by: 4) where !hit {
            for dy in stride(from: -40, through: 40, by: 4) where !hit {
                hit = alpha(of: image, at: CGPoint(x: 320 + dx, y: 180 + dy)) > 200
            }
        }
        #expect(hit)
        #expect(alpha(of: image, at: CGPoint(x: 4, y: 4)) == 0)
    }

    @Test func stillFramesShareOneAppearanceAndMovingFramesDoNot() throws {
        let size = CGSize(width: 320, height: 180)
        let still = try #require(DecorExportOverlay(
            document: DecorDocument(items: [item("a", 0..<60)]), fps: 30, renderSize: size))
        #expect(still.appearanceKey(atFrame: 5) == still.appearanceKey(atFrame: 50))
        #expect(still.appearanceKey(atFrame: 60).isEmpty)

        let pop = DecorAnimation(entrance: .pop, entranceFrames: 10)
        let moving = try #require(DecorExportOverlay(
            document: DecorDocument(items: [item("a", 0..<60, animation: pop)]), fps: 30, renderSize: size))
        #expect(moving.appearanceKey(atFrame: 2) != moving.appearanceKey(atFrame: 3))
        // After the entrance it rests.
        #expect(moving.appearanceKey(atFrame: 30) == moving.appearanceKey(atFrame: 31))

        let loop = DecorAnimation(loop: .float)
        let looping = try #require(DecorExportOverlay(
            document: DecorDocument(items: [item("a", 0..<60, animation: loop)]), fps: 30, renderSize: size))
        #expect(looping.appearanceKey(atFrame: 30) != looping.appearanceKey(atFrame: 31))
    }

    @Test func exportJobCarriesDecorationAndOlderJobsDecodeWithoutIt() throws {
        let data = try DecorDocumentCodec.encode(DecorDocument(items: [item("a", 0..<30)]))
        func snapshot(_ decor: Data?) -> BackgroundBurnedExportSnapshot {
            BackgroundBurnedExportSnapshot(
                projectIdentifier: "p", projectGeneration: "g", projectDisplayName: "P",
                sourceDisplayName: "S", frameRateNumerator: 30, frameRateDenominator: 1,
                totalFrameCount: 60, subtitles: [], styleSettings: .desktopDefault,
                canvasSettings: .default, presentationReferenceWidth: 1920, outputFormat: .mp4,
                decorData: decor)
        }
        let withDecor = snapshot(data)
        let decoded = try JSONDecoder().decode(
            BackgroundBurnedExportSnapshot.self, from: JSONEncoder().encode(withDecor))
        #expect(decoded.decorData == data)
        // A job written before decoration existed has no such key.
        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot(nil))) as? [String: Any])
        object.removeValue(forKey: "decorData")
        let old = try JSONDecoder().decode(
            BackgroundBurnedExportSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.decorData == nil)
    }

    /// EMOCNV1209: decoration left the subtitle style panel for the Emoticon
    /// Canvas, so the panel offers no decoration tab and ignores a stored one.
    @Test func theSubtitleStylePanelHasNoDecorationTab() {
        #expect(SubtitleStylePopupView.availableTabs(showsSpeakerSettings: true) ==
            [.text, .background, .speaker, .system])
        #expect(SubtitleStylePopupView.availableTabs(showsSpeakerSettings: false) ==
            [.text, .background, .system])
        #expect(StyleTab(rawValue: "decor") == nil)
    }
}

/// TXTDCR1205: handwriting keeps where, how large and how fast it was written.
struct DecorHandwritingCaptureTests {
    @Test func theDrawingIsCutToItsInkAndKeepsSizeTimingAndPressure() throws {
        typealias Sample = DecorHandwritingCapture.RawStroke.Sample
        let stroke = DecorHandwritingCapture.RawStroke(
            tool: .pen, colorHex: "#FF0000", width: 10,
            samples: [
                Sample(x: 100, y: 100, time: 0, force: 0.5),
                Sample(x: 300, y: 200, time: 0.25, force: 1),
            ])
        let drawing = try #require(DecorHandwritingCapture.drawing(
            from: [stroke], canvasSize: CGSize(width: 800, height: 450), playback: .asWritten))

        // Ink is 200 x 100 points plus 10 of room on every side.
        #expect(abs(drawing.widthFraction - 220.0 / 800) < 0.0001)
        #expect(abs(drawing.aspectRatio - 220.0 / 120) < 0.0001)
        let points = drawing.strokes[0].points
        #expect(abs(points[0].x - 10.0 / 220) < 0.0001)
        #expect(abs(points[1].y - 110.0 / 120) < 0.0001)
        #expect(points.map(\.timeMS) == [0, 250])
        #expect(points.map(\.force) == [0.5, 1])
        // 10 points on an 800-point page is 48 on the 3840 reference canvas.
        #expect(abs(drawing.strokes[0].width - 48) < 0.0001)
        #expect(drawing.playback == .asWritten)
    }

    @Test func anEmptyPageMakesNoDrawing() {
        #expect(DecorHandwritingCapture.drawing(
            from: [], canvasSize: CGSize(width: 800, height: 450), playback: .none) == nil)
        let empty = DecorHandwritingCapture.RawStroke(tool: .pen, colorHex: "#FFFFFF", width: 6, samples: [])
        #expect(DecorHandwritingCapture.drawing(
            from: [empty], canvasSize: CGSize(width: 800, height: 450), playback: .none) == nil)
    }
}
