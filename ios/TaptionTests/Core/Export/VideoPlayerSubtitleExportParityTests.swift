import AVFoundation
import CoreGraphics
import CoreImage
import SwiftUI
import TaptionSubtitlePolicy
import Testing
@testable import Taption

struct VideoPlayerSubtitleExportParityTests {
    private var isSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    private func expectHardwareOnlyRejection(
        _ operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            Issue.record("The simulator must not create a subtitle video through software encoding.")
        } catch let error as SubtitleVideoExportRenderError {
            guard case .hardwareEncoderUnavailable = error else {
                Issue.record("Unexpected subtitle-video error: \(error)")
                return
            }
        } catch {
            Issue.record("Unexpected subtitle-video error: \(error)")
        }
    }

    @Test func canonicalPlanKeepsGeometryIdenticalAcrossSubtitleSurfaces() {
        var settings = paritySettings
        settings.fontSize = 30
        settings.lineSpacing = 12
        settings.borderWidth = 2
        settings.shadowOffsetX = 8
        settings.shadowOffsetY = -6
        settings.verticalOffset = 24
        settings.isBackgroundEnabled = true
        settings.backgroundMargin = 10
        settings.backgroundHeight = 24
        settings.backgroundCornerRadius = 8
        settings.backgroundWidth = 72
        let surfaces: [SubtitleRenderSurface] = [
            .stylePreview, .player, .fullscreen, .subtitleVideo, .burnedVideo
        ]
        let plans = surfaces.map { surface in
            SubtitleOverlayPresentationMetrics.renderPlan(
                settings: settings,
                containerWidth: 2160,
                containerHeight: 3840,
                referenceWidth: SubtitleOverlayPresentationMetrics.referenceVideoWidth,
                surface: surface,
                includesSpeakerDecoration: true
            )
        }
        let first = plans[0]
        for plan in plans.dropFirst() {
            #expect(plan.canvas == first.canvas)
            #expect(plan.fontSize == first.fontSize)
            #expect(plan.lineSpacing == first.lineSpacing)
            #expect(plan.borderWidth == first.borderWidth)
            #expect(plan.shadowOffset == first.shadowOffset)
            #expect(plan.verticalOffset == first.verticalOffset)
            #expect(plan.backgroundMargin == first.backgroundMargin)
            #expect(plan.backgroundHeight == first.backgroundHeight)
            #expect(plan.backgroundCornerRadius == first.backgroundCornerRadius)
            #expect(plan.backgroundExtraWidth == first.backgroundExtraWidth)
            #expect(plan.avatarSize == first.avatarSize)
            #expect(plan.topRasterMargin == first.topRasterMargin)
            #expect(plan.bottomRasterMargin == first.bottomRasterMargin)
        }
    }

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

    @Test func burnedOverlayPlacementDoesNotAddASecondVerticalReflection() throws {
        let width = 2
        let height = 2
        let bytesPerRow = width * 4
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
                    CGBitmapInfo(
                        rawValue: CGImageAlphaInfo.premultipliedLast.rawValue
                    )
                ),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        )
        let sourceCI = CIImage(cgImage: source)
        let positioned = BurnedSubtitleVideoExportRenderer
            .positionedOverlayImage(
                sourceCI,
                layerFrame: CGRect(x: 0, y: 0, width: width, height: height),
                renderSize: CGSize(width: width, height: height)
            )
        let ciContext = CIContext(options: [.cacheIntermediates: false])
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var canonicalBytes = [UInt8](repeating: 0, count: sourceBytes.count)
        canonicalBytes.withUnsafeMutableBytes { rawBuffer in
            ciContext.render(
                sourceCI,
                toBitmap: rawBuffer.baseAddress!,
                rowBytes: bytesPerRow,
                bounds: bounds,
                format: .RGBA8,
                colorSpace: colorSpace
            )
        }
        var positionedBytes = [UInt8](repeating: 0, count: sourceBytes.count)
        positionedBytes.withUnsafeMutableBytes { rawBuffer in
            ciContext.render(
                positioned,
                toBitmap: rawBuffer.baseAddress!,
                rowBytes: bytesPerRow,
                bounds: bounds,
                format: .RGBA8,
                colorSpace: colorSpace
            )
        }

        #expect(positionedBytes == canonicalBytes)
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

    /// A small, real 3-second fixture keeps this contract executable without a
    /// checked-in binary.  The same one-cue style is measured on the style
    /// preview, the player fallback/raster (including fullscreen reference
    /// width), the subtitle-only movie, and the burned video.  The aspect list
    /// deliberately comes from the product enum so adding a selectable preset
    /// without parity coverage fails this test instead of silently drifting.
    @MainActor
    @Test func threeSecondSingleCueKeepsBackgroundAndTextAlignedAcrossSurfacesAndAspects() async throws {
        // 640 keeps even the narrow 9:16 projection above the subtitle-only
        // exporter's 320px minimum while remaining small enough to render all
        // seven selectable aspect ratios in a focused simulator test.
        let sourceSize = CGSize(width: 640, height: 360)
        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 3,
            text: String(repeating: "고대비 자막 텍스트 ", count: 5)
        )
        var settings = paritySettings
        settings.fontSize = 30
        settings.textColorHex = "#FFFFFF"
        settings.borderColorHex = "#000000"
        settings.borderWidth = 2
        settings.isShadowEnabled = false
        settings.isBackgroundEnabled = true
        settings.backgroundColorHex = "#00FF40"
        settings.backgroundOpacityPercent = 82
        settings.backgroundWidthMode = .manual
        settings.backgroundWidth = 72
        settings.backgroundHeight = 24
        settings.backgroundMargin = 10
        settings.backgroundCornerRadius = 8
        settings.alignment = .center

        let selectableAspects = VideoCanvasAspectRatioPreset.allCases
        #expect(selectableAspects.count == 7)
        let configuredVideoWidth: CGFloat = SubtitleOverlayPresentationMetrics.referenceVideoWidth
        let fixtureURL = try await makeThreeSecondHighContrastVideo(
            width: Int(sourceSize.width),
            height: Int(sourceSize.height),
            fps: 30
        )
        defer {
            try? FileManager.default.removeItem(
                at: fixtureURL.deletingLastPathComponent()
            )
        }

        for aspect in selectableAspects {
            var canvasSettings = VideoCanvasDisplaySettings(
                resolutionPreset: .custom,
                aspectRatioPreset: aspect,
                fitMethod: .fit,
                customWidth: Int(sourceSize.width),
                customHeight: Int(sourceSize.height),
                customAspectWidth: 4,
                customAspectHeight: 5
            )
            let canvasSize = canvasSettings.canvasSize(sourceSize: sourceSize)
            // Keep the generated fixture small while retaining the selected
            // aspect ratio and the same horizontal authored-value projection.
            let roundedWidth = Int(canvasSize.width.rounded())
            let roundedHeight = Int(canvasSize.height.rounded())
            let width = max(64, roundedWidth + (roundedWidth.isMultiple(of: 2) ? 0 : 1))
            let height = max(64, roundedHeight + (roundedHeight.isMultiple(of: 2) ? 0 : 1))
            canvasSettings.customWidth = width
            canvasSettings.customHeight = height
            let resolvedSize = canvasSettings.canvasSize(sourceSize: sourceSize)
            let resolvedWidth = Int(resolvedSize.width.rounded())
            let resolvedHeight = Int(resolvedSize.height.rounded())
            let renderWidth = max(64, resolvedWidth + (resolvedWidth.isMultiple(of: 2) ? 0 : 1))
            let renderHeight = max(64, resolvedHeight + (resolvedHeight.isMultiple(of: 2) ? 0 : 1))
            let containerRect = CGRect(
                x: 0,
                y: 0,
                width: renderWidth,
                height: renderHeight
            )

            let preview = StyledSubtitleTextView(
                text: subtitle.text,
                settings: settings,
                compact: false,
                isPremiumActive: true,
                presentationContainerWidth: containerRect.width,
                presentationContainerHeight: containerRect.height,
                presentationReferenceWidth: configuredVideoWidth
            )
            let previewRenderer = ImageRenderer(
                content: preview.frame(
                    width: containerRect.width,
                    height: containerRect.height,
                    alignment: .bottom
                )
            )
            previewRenderer.scale = 1
            let previewImage = try #require(previewRenderer.cgImage)
            let previewProfile = try inkProfile(of: previewImage)
            let previewBackground = try coloredInkProfile(of: previewImage)
            let previewBackgroundProfile = try #require(previewBackground)

            let player = VideoPlayerStyledSubtitleFallbackView(
                videoContentRect: containerRect,
                text: subtitle.text,
                segment: subtitle,
                settings: settings,
                compact: false,
                isPremiumActive: true,
                fullscreenReferenceVideoWidth: configuredVideoWidth
            )
            let playerRenderer = ImageRenderer(content: player)
            playerRenderer.scale = 1
            let playerImage = try #require(playerRenderer.cgImage)
            let playerProfile = try inkProfile(of: playerImage)
            let playerBackground = try coloredInkProfile(of: playerImage)
            let playerBackgroundProfile = try #require(playerBackground)

            let raster = try VideoPlayerSubtitleOverlayRasterizer.render(
                text: subtitle.text,
                segment: subtitle,
                settings: settings,
                sourceVideoSize: resolvedSize,
                minimumRasterSize: resolvedSize,
                displayedVideoWidth: containerRect.width,
                fullscreenReferenceVideoWidth: configuredVideoWidth,
                projectFrame: 0,
                fps: 30
            )
            let displayedRasterFrame = VideoPlayerSubtitleOverlayRasterizer.displayedFrame(
                videoContentRect: containerRect,
                plan: raster.plan
            )
            #expect(displayedRasterFrame.minX >= containerRect.minX)
            #expect(displayedRasterFrame.maxX <= containerRect.maxX)
            #expect(displayedRasterFrame.minY >= containerRect.minY)
            #expect(displayedRasterFrame.maxY <= containerRect.maxY)
            let rasterProfile = try inkProfile(of: raster.image)
            let rasterBackground = try coloredInkProfile(of: raster.image)
            let rasterBackgroundProfile = try #require(rasterBackground)
            #expect(rasterBackgroundProfile.bounds.width > 0)
            #expect(rasterBackgroundProfile.bounds.height > 0)
            let expectedScale = SubtitleOverlayPresentationMetrics.widthScale(
                for: containerRect.width,
                referenceWidth: configuredVideoWidth
            )
            #expect(
                SubtitleOverlayPresentationMetrics.fontSize(
                    baseFontSize: 30,
                    containerWidth: containerRect.width,
                    referenceWidth: configuredVideoWidth
                ) == (CGFloat(30) * expectedScale).rounded()
            )
            #expect(
                SubtitleOverlayPresentationMetrics.manualBackgroundExtraWidth(
                    baseWidth: settings.backgroundWidth,
                    containerWidth: containerRect.width,
                    referenceWidth: configuredVideoWidth
                ) == (CGFloat(settings.backgroundWidth) * expectedScale).rounded()
            )
            #expect(
                SubtitleOverlayPresentationMetrics.backgroundHeight(
                    baseHeight: settings.backgroundHeight,
                    containerWidth: containerRect.width,
                    referenceWidth: configuredVideoWidth
                ) == (CGFloat(settings.backgroundHeight) * expectedScale).rounded()
            )
            #expect(
                SubtitleOverlayPresentationMetrics.backgroundMargin(
                    baseMargin: settings.backgroundMargin,
                    containerWidth: containerRect.width,
                    referenceWidth: configuredVideoWidth
                ) == (CGFloat(settings.backgroundMargin) * expectedScale).rounded()
            )
            #expect(
                SubtitleOverlayPresentationMetrics.backgroundCornerRadius(
                    baseCornerRadius: settings.backgroundCornerRadius,
                    containerWidth: containerRect.width,
                    referenceWidth: configuredVideoWidth
                ) == (CGFloat(settings.backgroundCornerRadius) * expectedScale).rounded()
            )
            let detectedBackgroundAlpha = try dominantColoredAlpha(of: raster.image)
            let backgroundAlpha = try #require(detectedBackgroundAlpha)
            let expectedBackgroundAlpha = Int(
                (255.0 * Double(settings.normalized.backgroundOpacityPercent) / 100.0).rounded()
            )
            #expect(abs(Int(backgroundAlpha) - expectedBackgroundAlpha) <= 2)

            // Probe the actual rendered geometry, not only the configured
            // values. Removing the authored width/height/margin must shrink
            // the green box by the corresponding projected pixels.
            var baselineSettings = settings
            baselineSettings.backgroundWidth = 0
            baselineSettings.backgroundHeight = 0
            baselineSettings.backgroundMargin = 0
            baselineSettings.backgroundCornerRadius = 0
            let baselineRaster = try VideoPlayerSubtitleOverlayRasterizer.render(
                text: subtitle.text,
                segment: subtitle,
                settings: baselineSettings,
                sourceVideoSize: resolvedSize,
                minimumRasterSize: resolvedSize,
                displayedVideoWidth: containerRect.width,
                fullscreenReferenceVideoWidth: configuredVideoWidth,
                projectFrame: 0,
                fps: 30
            )
            let baselineBackgroundCandidate = try coloredInkProfile(of: baselineRaster.image)
            let baselineBackground = try #require(baselineBackgroundCandidate)
            let expectedWidthExpansion = SubtitleOverlayPresentationMetrics.manualBackgroundExtraWidth(
                baseWidth: settings.backgroundWidth,
                containerWidth: containerRect.width,
                referenceWidth: configuredVideoWidth
            ) + 2 * SubtitleOverlayPresentationMetrics.backgroundMargin(
                baseMargin: settings.backgroundMargin,
                containerWidth: containerRect.width,
                referenceWidth: configuredVideoWidth
            )
            let expectedHeightExpansion = SubtitleOverlayPresentationMetrics.backgroundHeight(
                baseHeight: settings.backgroundHeight,
                containerWidth: containerRect.width,
                referenceWidth: configuredVideoWidth
            )
            #expect(
                rasterBackgroundProfile.bounds.width
                    >= baselineBackground.bounds.width + expectedWidthExpansion - 2
            )
            #expect(
                rasterBackgroundProfile.bounds.height
                    >= baselineBackground.bounds.height + expectedHeightExpansion - 2
            )

            let exportPlan = try SubtitleVideoExportRenderer.makePlan(
                subtitles: [subtitle],
                settings: settings,
                outputFormat: .mov,
                widthMode: .custom,
                customWidth: renderWidth,
                loadedVideoWidth: renderWidth,
                loadedVideoHeight: renderHeight,
                loadedVideoDuration: 3,
                sourceDisplayName: "parity-3s.mp4",
                fallbackBaseName: "parity-3s",
                fps: 30
            )
            #expect(exportPlan.duration == 3)
            #expect(exportPlan.totalFrames == 90)
            let render = {
                try await SubtitleVideoExportRenderer.renderSync(
                    plan: exportPlan,
                    subtitles: [subtitle],
                    settings: settings,
                    forceActualRenderInTests: true
                )
            }
            if isSimulator {
                await expectHardwareOnlyRejection { _ = try await render() }
                continue
            }
            let subtitleMovieURL = try await render()
            let subtitleMovieFrame = try await firstDecodedFrame(from: subtitleMovieURL)
            defer {
                try? FileManager.default.removeItem(
                    at: subtitleMovieURL.deletingLastPathComponent()
                )
            }
            let subtitleMovieProfile = try inkProfile(of: subtitleMovieFrame)
            let subtitleMovieBackground = try coloredInkProfile(of: subtitleMovieFrame)
            let subtitleMovieBackgroundProfile = try #require(subtitleMovieBackground)

            // The Core Graphics raster is the canonical comparison surface.
            // SwiftUI preview/fallback place the same box in the full canvas,
            // while the subtitle-only movie is the bottom strip; compare the
            // intrinsic box geometry and independently assert containment.
            for (profile, image) in [
                (previewProfile, previewImage),
                (playerProfile, playerImage),
                (subtitleMovieProfile, subtitleMovieFrame)
            ] {
                #expect(abs(profile.bounds.width - rasterProfile.bounds.width) <= 4)
                #expect(abs(profile.bounds.height - rasterProfile.bounds.height) <= 8)
                #expect(profile.bounds.minX >= 0)
                #expect(profile.bounds.maxX <= CGFloat(image.width))
                #expect(profile.bounds.minY >= 0)
                #expect(profile.bounds.maxY <= CGFloat(image.height))
            }
            for profile in [
                previewBackgroundProfile,
                playerBackgroundProfile,
                subtitleMovieBackgroundProfile
            ] {
                #expect(abs(profile.bounds.width - rasterBackgroundProfile.bounds.width) <= 8)
                #expect(abs(profile.bounds.height - rasterBackgroundProfile.bounds.height) <= 8)
                #expect(profile.bounds.minX >= 0)
                #expect(profile.bounds.maxX <= CGFloat(renderWidth))
                #expect(profile.bounds.minY >= 0)
                #expect(profile.bounds.maxY <= CGFloat(renderHeight))
            }
            let (burnedURL, burnedPlan) = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
                source: .fileURL(fixtureURL),
                subtitles: [subtitle],
                settings: settings,
                outputFormat: .mp4,
                fallbackBaseName: "parity-burned-3s-" + aspect.rawValue,
                fps: 30,
                canvasSettings: canvasSettings
            )
            defer {
                try? FileManager.default.removeItem(
                    at: burnedURL.deletingLastPathComponent()
                )
            }
            #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(burnedURL))
            #expect(burnedPlan.duration >= 2.9)
            #expect(Int((burnedPlan.duration * burnedPlan.fps).rounded()) >= 89)
            #expect(burnedPlan.renderWidth == renderWidth)
            #expect(burnedPlan.renderHeight > 0)
            let burnedFrame = try await firstDecodedFrame(from: burnedURL)
            let burnedProfile = try inkProfile(of: burnedFrame)
            let burnedBackground = try coloredInkProfile(of: burnedFrame)
            let burnedBackgroundProfile = try #require(burnedBackground)
            #expect(burnedProfile.inkPixelCount > 0)
            #expect(burnedProfile.bounds.width > 0)
            #expect(burnedProfile.bounds.height > 0)
            #expect(abs(burnedBackgroundProfile.bounds.width - rasterBackgroundProfile.bounds.width) <= 8)
            #expect(abs(burnedBackgroundProfile.bounds.height - rasterBackgroundProfile.bounds.height) <= 8)
        }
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
        #expect(retinaFrame.plan.renderWidth == baselineFrame.plan.renderWidth * 2)
        #expect(retinaFrame.image.height == retinaFrame.plan.renderHeight)
        #expect(baselineFrame.image.height == baselineFrame.plan.renderHeight)
        #expect(retinaFrame.image.height > baselineFrame.image.height)
        #expect(
            SubtitleOverlayPresentationMetrics.fontSize(
                baseFontSize: paritySettings.fontSize,
                containerWidth: retinaSize.width
            ) == SubtitleOverlayPresentationMetrics.fontSize(
                baseFontSize: paritySettings.fontSize,
                containerWidth: sourceSize.width
            ) * 2
        )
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

    @Test func avatarBorderShapesKeepPlayerAndExportParityWhileNoneIgnoresChrome()
    throws {
        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "Border shape parity",
            speaker: "00"
        )
        let sourceSize = CGSize(width: 640, height: 360)

        for cropMode in SpeakerAvatarCropMode.allCases {
            var settings = paritySettings
            settings.isBackgroundEnabled = false
            settings.setSpeakerAvatarCharacter(
                SpeakerAvatarBuiltInPacks.defaultCharacter,
                for: 0
            )
            settings.setSpeakerAvatarCropMode(cropMode, for: 0)
            settings.setSpeakerAvatarBackgroundColorHex("#FF0000", for: 0)
            settings.setSpeakerAvatarBorderStyle(
                SpeakerAvatarBorderStyle(
                    lineStyle: .dashed,
                    colorHex: "#FF00FF",
                    width: 8
                ),
                for: 0
            )
            let preview = try VideoPlayerSubtitleOverlayRasterizer.render(
                text: subtitle.text,
                segment: subtitle,
                settings: settings,
                sourceVideoSize: sourceSize,
                projectFrame: 0,
                fps: 30
            )
            let still = try SubtitleVideoExportRenderer.makeOverlayImage(
                segment: subtitle,
                projectFrame: 0,
                fps: 30,
                width: preview.plan.renderWidth,
                height: preview.plan.renderHeight,
                settings: settings,
                referenceHeight: CGFloat(preview.plan.referenceVideoHeight)
            )
            let previewData = try #require(preview.image.dataProvider?.data)
            let stillData = try #require(still.dataProvider?.data)
            #expect((previewData as Data) == (stillData as Data))
        }

        var firstNone = paritySettings
        firstNone.isBackgroundEnabled = false
        firstNone.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        firstNone.setSpeakerAvatarCropMode(.none, for: 0)
        firstNone.setSpeakerAvatarBackgroundColorHex("#FF0000", for: 0)
        firstNone.setSpeakerAvatarBorderStyle(
            SpeakerAvatarBorderStyle(
                lineStyle: .dashed,
                colorHex: "#FF00FF",
                width: 8
            ),
            for: 0
        )
        var secondNone = firstNone
        secondNone.setSpeakerAvatarBackgroundColorHex("#0000FF", for: 0)
        secondNone.setSpeakerAvatarBorderStyle(
            SpeakerAvatarBorderStyle(
                lineStyle: .solid,
                colorHex: "#00FF00",
                width: 1
            ),
            for: 0
        )

        let firstFrame = try VideoPlayerSubtitleOverlayRasterizer.render(
            text: subtitle.text,
            segment: subtitle,
            settings: firstNone,
            sourceVideoSize: sourceSize
        )
        let secondFrame = try VideoPlayerSubtitleOverlayRasterizer.render(
            text: subtitle.text,
            segment: subtitle,
            settings: secondNone,
            sourceVideoSize: sourceSize
        )
        let firstData = try #require(firstFrame.image.dataProvider?.data)
        let secondData = try #require(secondFrame.image.dataProvider?.data)
        #expect((firstData as Data) == (secondData as Data))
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
        let render = {
            try await SubtitleVideoExportRenderer.renderSync(
                plan: plan,
                subtitles: [subtitle],
                settings: settings,
                forceActualRenderInTests: true
            )
        }
        if isSimulator {
            await expectHardwareOnlyRejection { _ = try await render() }
            return
        }
        let outputURL = try await render()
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

    private func makeThreeSecondHighContrastVideo(
        width: Int,
        height: Int,
        fps: Int
    ) async throws -> URL {
        let directoryName = "taption-parity-3s-" + UUID().uuidString
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(directoryName, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let url = directory.appendingPathComponent("contrast.mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let outputSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        #expect(writer.canAdd(input))
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool else {
            throw CocoaError(.fileWriteUnknown)
        }
        for frame in 0..<(fps * 3) {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
            var pixelBuffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess,
                  let pixelBuffer else {
                throw CocoaError(.fileWriteUnknown)
            }
            CVPixelBufferLockBaseAddress(pixelBuffer, [])
            if let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) {
                let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
                let pointer = baseAddress.assumingMemoryBound(to: UInt8.self)
                for y in 0..<height {
                    for x in 0..<width {
                        let offset = y * bytesPerRow + x * 4
                        pointer[offset] = 28 // B
                        pointer[offset + 1] = 36 // G
                        pointer[offset + 2] = 48 // R
                        pointer[offset + 3] = 255
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
            let time = CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))
            #expect(adaptor.append(pixelBuffer, withPresentationTime: time))
        }
        input.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }
        guard writer.status == .completed else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
        return url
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

    private func rgbaBytes(of image: CGImage) throws -> (bytes: [UInt8], width: Int, height: Int) {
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
        guard drewImage else {
            throw CocoaError(.fileReadUnknown)
        }
        return (data, width, height)
    }

    private func inkProfile(of image: CGImage) throws -> InkProfile {
        let rgba = try rgbaBytes(of: image)
        return try profile(
            bytes: rgba.bytes,
            width: rgba.width,
            height: rgba.height,
            matching: { _, _, _, alpha in alpha > 16 }
        )
    }

    private func coloredInkProfile(of image: CGImage) throws -> InkProfile? {
        let rgba = try rgbaBytes(of: image)
        return try? profile(
            bytes: rgba.bytes,
            width: rgba.width,
            height: rgba.height,
            matching: { red, green, blue, alpha in
                alpha > 16
                    && Int(green) > Int(red) + 20
                    && Int(green) > Int(blue) + 8
            }
        )
    }

    private func dominantColoredAlpha(of image: CGImage) throws -> UInt8? {
        let rgba = try rgbaBytes(of: image)
        var histogram = [Int](repeating: 0, count: 256)
        for y in 0..<rgba.height {
            for x in 0..<rgba.width {
                let offset = y * rgba.width * 4 + x * 4
                let red = rgba.bytes[offset]
                let green = rgba.bytes[offset + 1]
                let blue = rgba.bytes[offset + 2]
                let alpha = rgba.bytes[offset + 3]
                guard
                    alpha > 16,
                    Int(green) > Int(red) + 20,
                    Int(green) > Int(blue) + 8
                else { continue }
                histogram[Int(alpha)] += 1
            }
        }
        guard let dominant = histogram.enumerated().max(by: { $0.element < $1.element }),
              dominant.element > 0 else {
            return nil
        }
        return UInt8(dominant.offset)
    }

    private func profile(
        bytes: [UInt8],
        width: Int,
        height: Int,
        matching predicate: (UInt8, UInt8, UInt8, UInt8) -> Bool
    ) throws -> InkProfile {
        let bytesPerRow = width * 4

        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        var count = 0
        var xTotal = 0.0
        var yTotal = 0.0
        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * 4
                guard predicate(
                    bytes[offset],
                    bytes[offset + 1],
                    bytes[offset + 2],
                    bytes[offset + 3]
                ) else { continue }
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
                count += 1
                xTotal += Double(x)
                yTotal += Double(y)
            }
        }
        guard count > 0 else {
            throw CocoaError(.fileReadUnknown)
        }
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
