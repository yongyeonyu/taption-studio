import CoreGraphics
import CoreImage
import Foundation
import Testing
@testable import Taption

/// CANVENC1201: the encoded picture must sit where the canvas showed it.
/// The preview draws `VideoCanvasDisplayLayout.adjustedSourceRect` inside the
/// on-screen guide; the export renders `transformedSourceFrame` into the
/// canvas pixels. Both are compared as fractions of their own frame, on an
/// iPad-sized and an iPhone-sized container.
struct VideoCanvasExportParityTests {
    private static let sourceSize = CGSize(width: 1920, height: 1080)

    @Test(arguments: [
        CGSize(width: 820, height: 640),  // iPad landscape preview area
        CGSize(width: 390, height: 300)   // iPhone portrait preview area
    ])
    func exportedPicturePlacementMatchesTheCanvasPreview(containerSize: CGSize) throws {
        let settings = VideoCanvasDisplaySettings(
            resolutionPreset: .fullHD1080,
            aspectRatioPreset: .ratio1x1,
            fitMethod: .custom,
            linkedScale: 0.5,
            positionX: 0.2,
            positionY: 0.1
        )

        let container = CGRect(origin: .zero, size: containerSize)
        let guide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: Self.sourceSize,
            containerRect: container,
            settings: settings
        )
        let preview = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: Self.sourceSize,
            guideRect: guide,
            settings: settings
        )
        let previewFraction = Self.fraction(of: preview, in: guide)

        let renderSize = settings.canvasSize(sourceSize: Self.sourceSize)
        let exported = try #require(Self.exportedPictureRect(settings: settings, renderSize: renderSize))
        let exportedFraction = Self.fraction(
            of: exported,
            in: CGRect(origin: .zero, size: renderSize)
        )

        // One output pixel of tolerance for edge rounding.
        let tolerance = 1.5 / renderSize.width
        #expect(abs(exportedFraction.minX - previewFraction.minX) < tolerance)
        #expect(
            abs(exportedFraction.minY - previewFraction.minY) < tolerance,
            "exported \(exported) in \(renderSize), preview \(preview) in guide \(guide)"
        )
        #expect(abs(exportedFraction.width - previewFraction.width) < tolerance)
        #expect(abs(exportedFraction.height - previewFraction.height) < tolerance)
        // Moved right and down, as on screen.
        #expect(exported.midX > renderSize.width / 2)
        #expect(exported.midY > renderSize.height / 2)
    }

    /// A vertical source on a 16:9 canvas is pillarboxed: the fit rectangle
    /// starts at a non-zero X, which must not be scaled a second time.
    @Test func pillarboxedSourceSitsWhereThePreviewShowsIt() throws {
        let verticalSource = CGSize(width: 1080, height: 1920)
        let settings = VideoCanvasDisplaySettings(
            resolutionPreset: .fullHD1080,
            aspectRatioPreset: .ratio16x9,
            fitMethod: .custom,
            linkedScale: 0.75,
            positionX: -0.125,
            positionY: 0.0625
        )
        let container = CGRect(x: 0, y: 0, width: 820, height: 640)
        let guide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: verticalSource, containerRect: container, settings: settings
        )
        let preview = Self.fraction(
            of: VideoCanvasDisplayLayout.adjustedSourceRect(
                sourceSize: verticalSource, guideRect: guide, settings: settings
            ),
            in: guide
        )
        let renderSize = settings.canvasSize(sourceSize: verticalSource)
        let exported = try #require(Self.exportedPictureRect(
            settings: settings, renderSize: renderSize, sourceSize: verticalSource
        ))
        let fraction = Self.fraction(of: exported, in: CGRect(origin: .zero, size: renderSize))
        let tolerance = 1.5 / renderSize.height
        #expect(abs(fraction.minX - preview.minX) < tolerance, "exported \(exported) preview \(preview)")
        #expect(abs(fraction.minY - preview.minY) < tolerance, "exported \(exported) preview \(preview)")
        #expect(abs(fraction.width - preview.width) < tolerance)
        #expect(abs(fraction.height - preview.height) < tolerance)
    }

    @Test func savedPositionMeansTheSameFractionOnEveryDevice() {
        let settings = VideoCanvasDisplaySettings(
            fitMethod: .custom,
            linkedScale: 0.5,
            positionX: -0.15,
            positionY: 0.05
        )
        let fractions = [CGSize(width: 820, height: 640), CGSize(width: 390, height: 300)].map { size in
            let guide = VideoCanvasDisplayLayout.guideRect(
                sourceSize: Self.sourceSize,
                containerRect: CGRect(origin: .zero, size: size),
                settings: settings
            )
            return Self.fraction(
                of: VideoCanvasDisplayLayout.adjustedSourceRect(
                    sourceSize: Self.sourceSize,
                    guideRect: guide,
                    settings: settings
                ),
                in: guide
            )
        }
        #expect(abs(fractions[0].midX - fractions[1].midX) < 0.0001)
        #expect(abs(fractions[0].midY - fractions[1].midY) < 0.0001)
    }

    @Test func positionsSavedByEarlierBuildsReturnToTheCenter() throws {
        // Earlier builds stored container points under `position_x`.
        let legacyManifest: [String: Any] = [
            "fit_method": "custom",
            "linked_scale": 0.5,
            "position_x": 84.0,
            "position_y": -42.0
        ]
        let fromManifest = VideoCanvasDisplaySettings(projectManifestDictionary: legacyManifest)
        #expect(fromManifest.positionX == 0)
        #expect(fromManifest.positionY == 0)
        #expect(fromManifest.linkedScale == 0.5)

        let legacyJSON = Data("""
        {"resolutionPreset":"source","aspectRatioPreset":"source","fitMethod":"custom",
         "customWidth":1920,"customHeight":1080,"customAspectWidth":16,"customAspectHeight":9,
         "linkedScale":0.5,"scaleX":1,"scaleY":1,"positionX":84,"positionY":-42}
        """.utf8)
        let decoded = try JSONDecoder().decode(VideoCanvasDisplaySettings.self, from: legacyJSON)
        #expect(decoded.positionX == 0)
        #expect(decoded.positionY == 0)
        #expect(decoded.linkedScale == 0.5)

        let moved = VideoCanvasDisplaySettings(fitMethod: .custom, positionX: 0.25, positionY: -0.125)
        let roundTrip = try JSONDecoder().decode(
            VideoCanvasDisplaySettings.self,
            from: JSONEncoder().encode(moved)
        )
        #expect(roundTrip == moved)
        #expect(VideoCanvasDisplaySettings(projectManifestDictionary: moved.projectManifestDictionary) == moved)
    }

    /// Speed Cut copies the source, so it tells the user whenever the canvas
    /// would have changed the picture.
    @Test func speedCutNoticeAppliesOnlyWhenTheCanvasChangesThePicture() {
        var settings = VideoCanvasDisplaySettings.default
        #expect(settings.isSourcePresentation)
        settings.positionX = 0.3  // dormant: fit ignores position
        #expect(settings.isSourcePresentation)
        #expect(!VideoCanvasDisplaySettings(aspectRatioPreset: .ratio1x1).isSourcePresentation)
        #expect(!VideoCanvasDisplaySettings(resolutionPreset: .hd720).isSourcePresentation)
        #expect(!VideoCanvasDisplaySettings(fitMethod: .fill).isSourcePresentation)
        var reset = VideoCanvasDisplaySettings(aspectRatioPreset: .ratio9x16, fitMethod: .custom, linkedScale: 1.5)
        reset.resetToSourcePresentation()
        #expect(reset.isSourcePresentation)
    }

    // MARK: - Helpers

    private static func fraction(of rect: CGRect, in frame: CGRect) -> CGRect {
        CGRect(
            x: (rect.minX - frame.minX) / frame.width,
            y: (rect.minY - frame.minY) / frame.height,
            width: rect.width / frame.width,
            height: rect.height / frame.height
        )
    }

    /// Renders a white source through the export transform onto the black
    /// canvas and returns the white pixels' bounds in top-left image
    /// coordinates (the orientation the encoder writes).
    private static func exportedPictureRect(
        settings: VideoCanvasDisplaySettings,
        renderSize: CGSize,
        sourceSize: CGSize = sourceSize
    ) -> CGRect? {
        let source = CIImage(color: CIColor.white)
            .cropped(to: CGRect(origin: .zero, size: sourceSize))
        let frame = BurnedSubtitleVideoExportRenderer.transformedSourceFrame(
            source,
            renderSize: renderSize,
            settings: settings
        )
        let width = Int(renderSize.width)
        let height = Int(renderSize.height)
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        guard let image = context.createCGImage(
            frame,
            from: CGRect(origin: .zero, size: renderSize)
        ) else { return nil }

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let bitmap = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        // CGContext memory row 0 is the image's top row.
        var minX = width, minY = height, maxX = -1, maxY = -1
        for row in 0..<height {
            for column in 0..<width where pixels[(row * width + column) * 4] > 127 {
                minX = min(minX, column)
                maxX = max(maxX, column)
                minY = min(minY, row)
                maxY = max(maxY, row)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}
