import AVFoundation
import CoreGraphics
import CoreImage
import SwiftUI
import Testing
@testable import Taption

struct VideoPlayerSubtitleExportParityTests {
    @Test func asymmetricAvatarPixelsStayUprightInTopLeftOverlayContext() throws {
        let width = 2
        let height = 2
        let bytesPerRow = width * 4
        // Visual top: red, green. Visual bottom: blue, yellow. A vertical
        // reflection swaps those rows and makes the failure unambiguous.
        let sourceBytes: [UInt8] = [
            255, 0, 0, 255, 0, 255, 0, 255,
            0, 0, 255, 255, 255, 255, 0, 255
        ]
        let provider = try #require(
            CGDataProvider(data: Data(sourceBytes) as CFData)
        )
        let source = try #require(
            CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.union(
                    CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
                ),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        )
        var outputBytes = [UInt8](repeating: 0, count: sourceBytes.count)
        let drew = outputBytes.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let context = CGContext(
                data: rawBuffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
                    | CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return false
            }
            // The same top-left coordinate system used by makeFrameImage.
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            SubtitleVideoExportRenderer.drawUprightAvatarPixels(
                source,
                in: rect,
                reflectedWithin: rect,
                context: context
            )
            return true
        }

        #expect(drew)
        #expect(outputBytes == sourceBytes)
    }

    @MainActor
    @Test func configuredPlayerViewIsNeverBlankWhileRasterLoads() throws {
        let contentRect = CGRect(x: 0, y: 0, width: 640, height: 360)
        let view = VideoPlayerStyledSubtitleFallbackView(
            videoContentRect: contentRect,
            text: "플레이어 자막 표시",
            segment: nil,
            settings: paritySettings,
            compact: false,
            isPremiumActive: true
        )
        .frame(width: contentRect.width, height: contentRect.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        let profile = try inkProfile(of: image)

        #expect(profile.inkPixelCount > 0)
        #expect(profile.bounds.maxY <= contentRect.maxY)
        #expect(profile.bounds.minY >= contentRect.minY)
    }

    @MainActor
    @Test func playerRasterOrientationMatchesTheUprightStyledFallback() throws {
        #expect(VideoPlayerSubtitleOverlayRasterizer.swiftUIImageOrientation == .up)

        var settings = paritySettings
        settings.alignment = .left
        settings.verticalOffset = 0
        settings.isBackgroundEnabled = false
        settings.isShadowEnabled = false
        let contentRect = CGRect(x: 0, y: 0, width: 640, height: 360)
        let text = "L"
        let fallback = VideoPlayerStyledSubtitleFallbackView(
            videoContentRect: contentRect,
            text: text,
            segment: nil,
            settings: settings,
            compact: false,
            isPremiumActive: true
        )
        .frame(width: contentRect.width, height: contentRect.height)
        let fallbackRenderer = ImageRenderer(content: fallback)
        fallbackRenderer.scale = 1
        let fallbackImage = try #require(fallbackRenderer.cgImage)

        let frame = try VideoPlayerSubtitleOverlayRasterizer.render(
            text: text,
            segment: nil,
            settings: settings,
            sourceVideoSize: contentRect.size
        )
        let displayedFrame = VideoPlayerSubtitleOverlayRasterizer.displayedFrame(
            videoContentRect: contentRect,
            plan: frame.plan
        )
        let raster = ZStack(alignment: .topLeading) {
            Image(
                decorative: frame.image,
                scale: 1,
                orientation: VideoPlayerSubtitleOverlayRasterizer.swiftUIImageOrientation
            )
            .resizable()
            .frame(width: displayedFrame.width, height: displayedFrame.height)
            .position(x: displayedFrame.midX, y: displayedFrame.midY)
        }
        .frame(
            width: contentRect.width,
            height: contentRect.height,
            alignment: .topLeading
        )
        let rasterRenderer = ImageRenderer(content: raster)
        rasterRenderer.scale = 1
        let rasterImage = try #require(rasterRenderer.cgImage)

        let fallbackProfile = try inkProfile(of: fallbackImage)
        let rasterProfile = try inkProfile(of: rasterImage)
        let fallbackIsLeft = fallbackProfile.centroid.x < contentRect.midX
        let rasterIsLeft = rasterProfile.centroid.x < contentRect.midX
        let fallbackIsBottom = fallbackProfile.centroid.y > contentRect.midY
        let rasterIsBottom = rasterProfile.centroid.y > contentRect.midY

        #expect(fallbackIsLeft)
        #expect(fallbackIsBottom)
        #expect(rasterIsLeft == fallbackIsLeft)
        #expect(rasterIsBottom == fallbackIsBottom)
    }

    @Test func playerPlacementKeepsCanonicalStripInsideVideoContentRect() throws {
        let settings = paritySettings
        let frame = try VideoPlayerSubtitleOverlayRasterizer.render(
            text: "플레이어와 출력 자막 일치",
            segment: nil,
            settings: settings,
            sourceVideoSize: CGSize(width: 1920, height: 1080)
        )
        let contentRect = CGRect(x: 83, y: 41, width: 1024, height: 576)
        let displayed = VideoPlayerSubtitleOverlayRasterizer.displayedFrame(
            videoContentRect: contentRect,
            plan: frame.plan
        )

        #expect(displayed.minX == contentRect.minX)
        #expect(displayed.maxX == contentRect.maxX)
        #expect(displayed.maxY == contentRect.maxY)
        #expect(displayed.minY >= contentRect.minY)
        #expect(displayed.width > 0)
        #expect(displayed.height > 0)
    }

    @Test func retinaRasterPreservesTheSourceCanvasAndMeetsDisplayDensity() throws {
        let sourceSize = CGSize(width: 1280, height: 720)
        #expect(
            VideoPlayerSubtitleOverlayRasterizer.resolvedRenderSize(
                sourceVideoSize: sourceSize,
                minimumRasterSize: nil
            ) == sourceSize
        )

        let retinaSize = VideoPlayerSubtitleOverlayRasterizer.resolvedRenderSize(
            sourceVideoSize: sourceSize,
            minimumRasterSize: CGSize(width: 2560, height: 1440)
        )
        #expect(retinaSize == CGSize(width: 2560, height: 1440))

        let baselineFrame = try VideoPlayerSubtitleOverlayRasterizer.render(
            text: "Retina subtitle",
            segment: nil,
            settings: paritySettings,
            sourceVideoSize: sourceSize
        )
        let retinaFrame = try VideoPlayerSubtitleOverlayRasterizer.render(
            text: "Retina subtitle",
            segment: nil,
            settings: paritySettings,
            sourceVideoSize: sourceSize,
            minimumRasterSize: retinaSize
        )
        #expect(retinaFrame.image.width == baselineFrame.image.width * 2)
        #expect(abs(retinaFrame.image.height - baselineFrame.image.height * 2) <= 4)
        #expect(retinaFrame.plan.renderWidth == baselineFrame.plan.renderWidth * 2)
        #expect(abs(retinaFrame.plan.renderHeight - baselineFrame.plan.renderHeight * 2) <= 4)
    }

    @Test func previewAndStillExportShareFrameExactAvatarRaster() throws {
        var settings = paritySettings
        settings.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        settings.setSpeakerAvatarPlaybackMode(.automatic, for: 0)
        settings.speakerAvatarProjectConfiguration.updateBehavior(for: 0) {
            $0.animationSeed = 912
        }
        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 3,
            text: "Frame exact avatar",
            speaker: "00"
        )
        let sourceSize = CGSize(width: 1280, height: 720)
        let projectFrame = 37
        let preview = try VideoPlayerSubtitleOverlayRasterizer.render(
            text: subtitle.text,
            segment: subtitle,
            settings: settings,
            sourceVideoSize: sourceSize,
            projectFrame: projectFrame,
            fps: 30
        )
        let still = try SubtitleVideoExportRenderer.makeOverlayImage(
            segment: subtitle,
            projectFrame: projectFrame,
            fps: 30,
            width: preview.plan.renderWidth,
            height: preview.plan.renderHeight,
            settings: settings,
            referenceHeight: CGFloat(preview.plan.referenceVideoHeight)
        )
        let previewData = try #require(preview.image.dataProvider?.data)
        let stillData = try #require(still.dataProvider?.data)

        #expect(preview.avatarRegions.map(\.lineIndex) == [0])
        #expect(preview.image.width == still.width)
        #expect(preview.image.height == still.height)
        #expect((previewData as Data) == (stillData as Data))
    }

    @Test func avatarCentersWithKoreanSubtitleText() throws {
        var settings = paritySettings
        settings.alignment = .left
        settings.verticalOffset = 0
        settings.isBackgroundEnabled = false
        settings.isShadowEnabled = false
        settings.borderWidth = 0
        settings.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        settings.setSpeakerAvatarPlaybackMode(.representative, for: 0)
        settings.setSpeakerAvatarShowsBorder(false, for: 0)
        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "이거",
            speaker: "00"
        )
        let frame = try SubtitleVideoExportRenderer.makeOverlayFrame(
            cue: SubtitleVideoExportRenderer.renderedCue(
                for: subtitle,
                settings: settings,
                projectFrame: 0,
                fps: 30
            ),
            width: 640,
            height: 360,
            settings: settings
        )
        let avatarRegion = try #require(frame.avatarRegions.first).rect
        let avatarBand = try #require(frame.image.cropping(to: CGRect(
            x: floor(avatarRegion.minX),
            y: 0,
            width: ceil(avatarRegion.maxX) - floor(avatarRegion.minX),
            height: CGFloat(frame.image.height)
        )))
        let textBandX = ceil(avatarRegion.maxX)
        let textBand = try #require(frame.image.cropping(to: CGRect(
            x: textBandX,
            y: 0,
            width: CGFloat(frame.image.width) - textBandX,
            height: CGFloat(frame.image.height)
        )))
        let avatarInk = try inkProfile(of: avatarBand)
        let textInk = try inkProfile(of: textBand)

        // The player and export share one raster. Keep the enlarged avatar on
        // the same visual center line as the text instead of lifting it to a
        // typographic-baseline bottom alignment.
        #expect(abs(avatarRegion.midY - textInk.bounds.midY) <= avatarRegion.height * 0.25)
        #expect(avatarRegion.height > textInk.bounds.height)
        #expect(abs(avatarInk.bounds.midY - textInk.bounds.midY) <= avatarRegion.height * 0.25)
    }

    @MainActor
    @Test func actualAlphaMOVFrameMatchesConfiguredPlayerRaster() async throws {
        let settings = paritySettings
        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "플레이어와 출력 자막 일치"
        )
        let playerFrame = try VideoPlayerSubtitleOverlayRasterizer.render(
            text: subtitle.text,
            segment: subtitle,
            settings: settings,
            sourceVideoSize: CGSize(width: 1280, height: 720)
        )
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: [subtitle],
            settings: settings,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 1280,
            loadedVideoHeight: 720,
            loadedVideoDuration: 1,
            sourceDisplayName: "player-export-parity.mp4",
            fallbackBaseName: "player-export-parity",
            fps: 30
        )
        let outputURL = try await SubtitleVideoExportRenderer.renderSync(
            plan: plan,
            subtitles: [subtitle],
            settings: settings,
            forceActualRenderInTests: true
        )
        defer {
            try? FileManager.default.removeItem(
                at: outputURL.deletingLastPathComponent()
            )
        }

        let exportedFrame = try await firstDecodedFrame(from: outputURL)
        let playerProfile = try inkProfile(of: playerFrame.image)
        let exportedProfile = try inkProfile(of: exportedFrame)
        let inkRatio = Double(exportedProfile.inkPixelCount)
            / Double(max(1, playerProfile.inkPixelCount))

        print(
            "PLAYER_EXPORT_SUBTITLE_PARITY "
                + "player_bounds=\(playerProfile.bounds) "
                + "export_bounds=\(exportedProfile.bounds) "
                + "player_ink=\(playerProfile.inkPixelCount) "
                + "export_ink=\(exportedProfile.inkPixelCount) "
                + "centroid_dx=\(abs(playerProfile.centroid.x - exportedProfile.centroid.x)) "
                + "centroid_dy=\(abs(playerProfile.centroid.y - exportedProfile.centroid.y))"
        )

        #expect(exportedFrame.width == playerFrame.image.width)
        #expect(exportedFrame.height == playerFrame.image.height)
        #expect(abs(playerProfile.bounds.minX - exportedProfile.bounds.minX) <= 3)
        #expect(abs(playerProfile.bounds.minY - exportedProfile.bounds.minY) <= 3)
        #expect(abs(playerProfile.bounds.maxX - exportedProfile.bounds.maxX) <= 3)
        #expect(abs(playerProfile.bounds.maxY - exportedProfile.bounds.maxY) <= 3)
        #expect(abs(playerProfile.centroid.x - exportedProfile.centroid.x) <= 2)
        #expect(abs(playerProfile.centroid.y - exportedProfile.centroid.y) <= 2)
        #expect(inkRatio >= 0.90)
        #expect(inkRatio <= 1.10)
    }

    private var paritySettings: SubtitleStyleSettings {
        SubtitleStyleSettings(
            fontFamily: SubtitleStyleFontCatalog.defaultFontFamily,
            fontSize: 54,
            alignment: .center,
            lineSpacing: 12,
            verticalOffset: 18,
            isBold: true,
            textColorHex: "#F4FF24",
            borderColorHex: "#000000",
            borderWidth: 5,
            isShadowEnabled: true,
            shadowColorHex: "#111111",
            shadowOffsetX: 3,
            shadowOffsetY: 4,
            isBackgroundEnabled: true,
            backgroundColorHex: "#050505",
            backgroundOpacityPercent: 62,
            backgroundCornerRadius: 12,
            backgroundMargin: 14,
            backgroundWidthMode: .fit,
            backgroundFitPreset: .fit80
        )
    }

    private func firstDecodedFrame(from url: URL) async throws -> CGImage {
        var lastError: Error?
        for attempt in 0..<6 {
            do {
                let asset = AVURLAsset(url: url)
                let tracks = try await asset.loadTracks(withMediaType: .video)
                let track = try #require(tracks.first)
                let reader = try AVAssetReader(asset: asset)
                let output = AVAssetReaderTrackOutput(
                    track: track,
                    outputSettings: [
                        kCVPixelBufferPixelFormatTypeKey as String:
                            Int(kCVPixelFormatType_32BGRA)
                    ]
                )
                output.alwaysCopiesSampleData = false
                reader.add(output)
                #expect(reader.startReading())
                let sample = try #require(output.copyNextSampleBuffer())
                let pixelBuffer = try #require(CMSampleBufferGetImageBuffer(sample))
                let image = CIImage(cvPixelBuffer: pixelBuffer)
                let context = CIContext(options: [.cacheIntermediates: false])
                return try #require(context.createCGImage(image, from: image.extent))
            } catch {
                lastError = error
                guard attempt < 5 else { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        throw lastError ?? CocoaError(.fileReadUnknown)
    }

    private func inkProfile(of image: CGImage) throws -> InkProfile {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var data = [UInt8](repeating: 0, count: bytesPerRow * height)
        let drewImage = data.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let context = CGContext(
                data: rawBuffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    | CGBitmapInfo.byteOrder32Big.rawValue
            ) else {
                return false
            }
            context.clear(CGRect(x: 0, y: 0, width: width, height: height))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        #expect(drewImage)

        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        var count = 0
        var xTotal = 0.0
        var yTotal = 0.0
        for y in 0..<height {
            for x in 0..<width {
                let alpha = data[y * bytesPerRow + x * 4 + 3]
                guard alpha > 16 else { continue }
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
                count += 1
                xTotal += Double(x)
                yTotal += Double(y)
            }
        }
        #expect(count > 0)
        return InkProfile(
            bounds: CGRect(
                x: minX,
                y: minY,
                width: maxX - minX + 1,
                height: maxY - minY + 1
            ),
            centroid: CGPoint(
                x: xTotal / Double(max(1, count)),
                y: yTotal / Double(max(1, count))
            ),
            inkPixelCount: count
        )
    }
}

private struct InkProfile {
    let bounds: CGRect
    let centroid: CGPoint
    let inkPixelCount: Int
}
