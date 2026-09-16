import CoreGraphics
import Testing
@testable import Taption

/// Measures, on a real device, where the burned-in subtitle strip actually lands
/// relative to the bottom edge of the encoded frame, and compares it with the
/// player raster the subtitle style panel promises.
///
/// The player rasterizes the cue once and displays the strip flush with the
/// bottom of the video rect (`VideoPlayerSubtitleOverlayRasterizer.displayedFrame`
/// keeps `maxY == videoContentRect.maxY`). The bottom safe inset is therefore
/// already baked into the raster. The burned pipeline additionally lifts the
/// strip by `SubtitleOverlayPresentationMetrics.bottomInset`, so a second
/// application shows up as a bottom gap that is one inset too large.
struct BurnedSubtitleBottomPlacementParityTests {

    @Test func burnedBottomGapMatchesPlayerRasterBottomGap() throws {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.isBackgroundEnabled = false
        settings.isShadowEnabled = false
        settings.alignment = .center
        settings.verticalOffset = 0

        let width = 1280
        let height = 720
        let text = "자막 위치 검증 Subtitle"

        let player = try VideoPlayerSubtitleOverlayRasterizer.render(
            text: text,
            segment: nil,
            settings: settings,
            sourceVideoSize: CGSize(width: width, height: height)
        )
        let playerInkBottom = try Self.lowestInkRow(of: player.image)
        let playerGap = CGFloat(player.image.height) - CGFloat(playerInkBottom + 1)

        let overlayFrame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: width,
            renderHeight: height,
            settings: settings
        )
        let stripHeight = Int(overlayFrame.height.rounded())
        #expect(stripHeight > 0)

        let exportImage = try SubtitleVideoExportRenderer.makeOverlayImage(
            text: text,
            width: width,
            height: stripHeight,
            settings: settings,
            referenceHeight: CGFloat(height)
        )
        let exportInkBottom = try Self.lowestInkRow(of: exportImage)
        let inkBottomInFrame = overlayFrame.minY + CGFloat(exportInkBottom + 1)
        let exportGap = CGFloat(height) - inkBottomInFrame

        let inset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: CGFloat(width),
            containerHeight: CGFloat(height)
        )

        #expect(
            abs(exportGap - playerGap) <= 2,
            """
            burned bottom gap \(exportGap) must match player bottom gap \(playerGap) \
            (bottomInset \(inset), stripHeight \(stripHeight), \
            overlayFrame \(overlayFrame))
            """
        )
    }

    /// The player raster and the burned strip are produced by the same
    /// `SubtitleVideoExportRenderer.makeFrameImage` call, so any style drift
    /// between preview and export can only come from the arguments those two
    /// callers pass. This sweeps the user-visible style controls and compares
    /// the measured ink rather than trusting the shared code path.
    @Test func burnedRasterMatchesPlayerRasterAcrossStyleVariants() throws {
        let variants: [(String, (inout SubtitleStyleSettings) -> Void)] = [
            ("default", { _ in }),
            ("largeFont", { $0.fontSize = 64 }),
            ("background", { $0.isBackgroundEnabled = true }),
            ("shadow", { $0.isShadowEnabled = true }),
            ("leftAlign", { $0.alignment = .left }),
            ("raisedOffset", { $0.verticalOffset = 40 })
        ]
        let width = 1280
        let height = 720
        let text = "스타일 비교 Style parity"
        let tolerance: CGFloat = 2

        for (name, mutate) in variants {
            var settings = SubtitleStyleSettings.desktopDefault
            mutate(&settings)

            let player = try VideoPlayerSubtitleOverlayRasterizer.render(
                text: text,
                segment: nil,
                settings: settings,
                sourceVideoSize: CGSize(width: width, height: height)
            )
            let playerInk = try Self.inkBounds(of: player.image)

            let overlayFrame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
                renderWidth: width,
                renderHeight: height,
                settings: settings
            )
            let stripHeight = Int(overlayFrame.height.rounded())
            let exportImage = try SubtitleVideoExportRenderer.makeOverlayImage(
                text: text,
                width: width,
                height: stripHeight,
                settings: settings,
                referenceHeight: CGFloat(height)
            )
            let exportInk = try Self.inkBounds(of: exportImage)

            let playerGap = CGFloat(player.image.height) - playerInk.bounds.maxY
            let exportGap = CGFloat(exportImage.height) - exportInk.bounds.maxY

            #expect(
                abs(exportInk.bounds.minX - playerInk.bounds.minX) <= tolerance,
                "\(name): left margin \(exportInk.bounds.minX) vs player \(playerInk.bounds.minX)"
            )
            #expect(
                abs(exportInk.bounds.width - playerInk.bounds.width) <= tolerance,
                "\(name): ink width \(exportInk.bounds.width) vs player \(playerInk.bounds.width)"
            )
            #expect(
                abs(exportGap - playerGap) <= tolerance,
                "\(name): bottom gap \(exportGap) vs player \(playerGap)"
            )
            let inkRatio = Double(exportInk.count) / Double(max(1, playerInk.count))
            #expect(
                inkRatio > 0.96 && inkRatio < 1.04,
                "\(name): ink pixel ratio \(inkRatio)"
            )
        }
    }

    /// Bottom-most raster row that carries any ink, in top-down image pixels.
    private static func lowestInkRow(of image: CGImage) throws -> Int {
        Int(try inkBounds(of: image).bounds.maxY) - 1
    }

    /// Ink bounding box in top-down image pixels, with `maxY` exclusive, plus
    /// the number of pixels that carry ink.
    private static func inkBounds(of image: CGImage) throws -> (bounds: CGRect, count: Int) {
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: max(1, width * height * 4))
        guard let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        var count = 0
        for y in 0..<height {
            for x in 0..<width where bytes[(y * width + x) * 4 + 3] > 16 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
                count += 1
            }
        }
        guard count > 0, maxX >= 0, maxY >= 0 else {
            throw CocoaError(.fileReadUnknown)
        }
        return (
            bounds: CGRect(
                x: CGFloat(minX),
                y: CGFloat(minY),
                width: CGFloat(maxX - minX + 1),
                height: CGFloat(maxY - minY + 1)
            ),
            count: count
        )
    }
}
