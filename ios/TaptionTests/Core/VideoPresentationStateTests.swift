import CoreGraphics
import Testing
@testable import Taption

struct VideoPresentationStateTests {
    @Test func videoCanvasDisplaySettingsDefaultToSourceSourceFit() {
        let settings = VideoCanvasDisplaySettings.default

        #expect(settings.resolutionPreset == .source)
        #expect(settings.aspectRatioPreset == .source)
        #expect(settings.fitMethod == .fit)
        #expect(settings.linkedScale == 1)
        #expect(settings.scaleX == 1)
        #expect(settings.scaleY == 1)
        #expect(settings.positionX == 0)
        #expect(settings.positionY == 0)
        #expect(settings.isCustomAdjustIdentity)
        #expect(VideoCanvasResolutionPreset.allCases.contains(.socialVertical1080x1920))
        #expect(VideoCanvasResolutionPreset.menuPresets == [
            .source,
            .sd480,
            .hd720,
            .fullHD1080,
            .qhd1440,
            .uhd4K,
            .custom
        ])
        #expect(!VideoCanvasResolutionPreset.menuPresets.contains(.socialVertical1080x1920))
        #expect(!VideoCanvasResolutionPreset.menuPresets.contains(.square1080))
        #expect(!VideoCanvasResolutionPreset.menuPresets.contains(.ultrawide2560x1080))
        #expect(VideoCanvasAspectRatioPreset.allCases.contains(.ratio21x9))
        #expect(VideoCanvasFitMethod.allCases == [.fit, .fill, .stretch, .actual, .custom])
    }

    @Test func resetAdjustRestoresTheSourcePresentationAndNeutralTransform() {
        var settings = VideoCanvasDisplaySettings(
            resolutionPreset: .uhd4K,
            aspectRatioPreset: .ratio9x16,
            fitMethod: .custom,
            customWidth: 1234,
            customHeight: 2345,
            customAspectWidth: 3,
            customAspectHeight: 4,
            linkedScale: 1.7,
            scaleX: 1.2,
            scaleY: 0.8,
            positionX: 0.25,
            positionY: -0.125
        )

        settings.resetToSourcePresentation()

        #expect(settings.resolutionPreset == .source)
        #expect(settings.aspectRatioPreset == .source)
        #expect(settings.fitMethod == .fit)
        #expect(settings.isCustomAdjustIdentity)
        #expect(settings.customWidth == 1234)
        #expect(settings.customHeight == 2345)
        #expect(settings.customAspectWidth == 3)
        #expect(settings.customAspectHeight == 4)
    }

    @Test func videoCanvasResolutionSliderUsesStandardSizesForSelectedAspect() {
        let sourceSize = CGSize(width: 3840, height: 2160)
        let settings = VideoCanvasDisplaySettings(aspectRatioPreset: .ratio16x9)
        let options = settings.resolutionOptions(sourceSize: sourceSize)

        #expect(options.first(where: { $0.preset == .fullHD1080 })?.size == CGSize(width: 1920, height: 1080))
        #expect(options.first(where: { $0.preset == .qhd1440 })?.size == CGSize(width: 2560, height: 1440))
        #expect(options.first(where: { $0.preset == .custom })?.size == CGSize(width: 1920, height: 1080))

        let square = VideoCanvasDisplaySettings(
            resolutionPreset: .fullHD1080,
            aspectRatioPreset: .ratio1x1
        )
        #expect(square.canvasSize(sourceSize: sourceSize) == CGSize(width: 1080, height: 1080))

        let vertical = VideoCanvasDisplaySettings(
            resolutionPreset: .fullHD1080,
            aspectRatioPreset: .ratio9x16
        )
        #expect(vertical.canvasSize(sourceSize: sourceSize) == CGSize(width: 1080, height: 1920))
    }

    @Test func sourceResolutionAspectChangePreservesSourcePixelArea() {
        let settings = VideoCanvasDisplaySettings(aspectRatioPreset: .ratio4x3)
        let size = settings.canvasSize(sourceSize: CGSize(width: 1920, height: 1080))

        #expect(abs(size.width - size.height * 4 / 3) <= 2)
        // Nearest even pixels differ by at most one pixel per axis.
        #expect(size == CGSize(width: 1662, height: 1248))
    }

    @Test func canvasMenuAndWriterUseTheSameEvenGrid() {
        let source = CGSize(width: 1280, height: 828)
        var settings = VideoCanvasDisplaySettings(aspectRatioPreset: .ratio16x9)
        #expect(settings.canvasSize(sourceSize: source) == CGSize(width: 1372, height: 772))
        settings.aspectRatioPreset = .ratio9x16
        #expect(settings.canvasSize(sourceSize: source) == CGSize(width: 772, height: 1372))
        settings.aspectRatioPreset = .custom
        settings.customAspectWidth = 5
        settings.customAspectHeight = 4
        for option in settings.resolutionOptions(sourceSize: source) {
            #expect(option.size.width.truncatingRemainder(dividingBy: 2) == 0)
            #expect(option.size.height.truncatingRemainder(dividingBy: 2) == 0)
            #expect(abs(option.size.width / option.size.height - 1.25) < 0.004)
        }
        settings.resetToSourcePresentation()
        #expect(settings.canvasSize(sourceSize: source) == source)
        settings.resolutionPreset = .hd720
        let portrait = settings.canvasSize(sourceSize: CGSize(width: 828, height: 1280))
        #expect(abs(portrait.width / portrait.height - 828.0 / 1280) < 0.002)
    }

    @Test func videoCanvasDisplayLayoutTracksFitFillStretchAndCustomRect() {
        let sourceSize = CGSize(width: 1920, height: 1080)
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 300)

        let fitRect = VideoCanvasDisplayLayout.contentRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: .default
        )
        #expect(fitRect == CGRect(x: 0, y: 65.625, width: 300, height: 168.75))

        let fillRect = VideoCanvasDisplayLayout.contentRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: VideoCanvasDisplaySettings(fitMethod: .fill)
        )
        #expect(fillRect == CGRect(x: -116.66666666666669, y: 0, width: 533.3333333333334, height: 300))

        let stretchRect = VideoCanvasDisplayLayout.contentRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: VideoCanvasDisplaySettings(fitMethod: .stretch)
        )
        #expect(stretchRect == bounds)

        let customRect = VideoCanvasDisplayLayout.contentRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: VideoCanvasDisplaySettings(
                fitMethod: .custom,
                linkedScale: 1.2,
                positionX: 0.0625,
                positionY: -0.0625
            )
        )
        // Position is a fraction of the 300 × 168.75 canvas frame.
        #expect(customRect == CGRect(x: -11.25, y: 38.203125, width: 360, height: 202.5))
        #expect(VideoCanvasDisplayLayout.contentOverflowsContainer(contentRect: fillRect, containerRect: bounds))
        #expect(VideoCanvasDisplayLayout.contentOverflowsContainer(contentRect: customRect, containerRect: bounds))
        #expect(!VideoCanvasDisplayLayout.contentOverflowsContainer(contentRect: fitRect, containerRect: bounds))
    }

    @Test func videoCanvasGuideStaysFixedWhileCustomAdjustmentMovesSource() {
        let sourceSize = CGSize(width: 1920, height: 1080)
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 300)
        let verticalCanvas = VideoCanvasDisplaySettings(
            aspectRatioPreset: .ratio9x16,
            fitMethod: .custom,
            linkedScale: 1.4,
            positionX: 0.125,
            positionY: -0.0625
        )
        let identityVerticalCanvas = VideoCanvasDisplaySettings(
            aspectRatioPreset: .ratio9x16,
            fitMethod: .custom
        )

        let adjustedGuide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: verticalCanvas
        )
        let identityGuide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: identityVerticalCanvas
        )
        let adjustedSource = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: adjustedGuide,
            settings: verticalCanvas
        )
        let identitySource = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: identityGuide,
            settings: identityVerticalCanvas
        )

        #expect(adjustedGuide == identityGuide)
        #expect(adjustedGuide == CGRect(x: 65.625, y: 0, width: 168.75, height: 300))
        #expect(adjustedSource != identitySource)
        // Fractions of the 168.75 × 300 guide.
        #expect(adjustedSource.midX == identitySource.midX + 21.09375)
        #expect(adjustedSource.midY == identitySource.midY - 18.75)
        #expect(adjustedSource.width == identitySource.width * 1.4)
        #expect(adjustedSource.height == identitySource.height * 1.4)
        #expect(VideoCanvasDisplayLayout.contentOverflowsContainer(contentRect: adjustedSource, containerRect: adjustedGuide))
    }

    @Test func videoCanvasFillGuideStaysFixedWhileAdjustmentMovesFilledSource() {
        let sourceSize = CGSize(width: 1920, height: 1080)
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 300)
        let adjustedFill = VideoCanvasDisplaySettings(
            fitMethod: .fill,
            linkedScale: 1.2,
            positionX: -0.0625,
            positionY: 0.0625
        )
        let identityFill = VideoCanvasDisplaySettings(fitMethod: .fill)

        let adjustedGuide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: adjustedFill
        )
        let identityGuide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: identityFill
        )
        let adjustedSource = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: adjustedGuide,
            settings: adjustedFill
        )
        let identitySource = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: identityGuide,
            settings: identityFill
        )

        #expect(adjustedGuide == identityGuide)
        #expect(adjustedSource != identitySource)
        // Fractions of the 300 × 168.75 guide.
        #expect(adjustedSource.midX == identitySource.midX - 18.75)
        #expect(adjustedSource.midY == identitySource.midY + 10.546875)
        #expect(adjustedSource.width == identitySource.width * 1.2)
        #expect(adjustedSource.height == identitySource.height * 1.2)
        #expect(VideoCanvasDisplayLayout.contentOverflowsContainer(contentRect: adjustedSource, containerRect: adjustedGuide))
    }

    @Test func videoCanvasFillAdjustmentForVerticalFrameAllowsOnlyHorizontalMovement() {
        let sourceSize = CGSize(width: 1920, height: 1080)
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 300)
        let settings = VideoCanvasDisplaySettings(
            aspectRatioPreset: .ratio9x16,
            fitMethod: .fill
        )
        let guide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: settings
        )
        let source = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: guide,
            settings: settings
        )
        let axes = VideoCanvasDisplayLayout.movableAxes(
            contentRect: source,
            containerRect: guide
        )
        let clamped = VideoCanvasDisplayLayout.clampedSourcePosition(
            CGPoint(x: 10_000, y: 400),
            sourceSize: sourceSize,
            guideRect: guide,
            settings: settings
        )

        #expect(guide == CGRect(x: 65.625, y: 0, width: 168.75, height: 300))
        #expect(source.width > guide.width)
        #expect(source.height == guide.height)
        #expect(axes.horizontal)
        #expect(!axes.vertical)
        #expect(clamped.x == (source.width - guide.width) / 2)
        #expect(clamped.y == 0)
    }

    @Test func videoCanvasFillAdjustmentForWideFrameAllowsOnlyVerticalMovement() {
        let sourceSize = CGSize(width: 1080, height: 1920)
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 300)
        let settings = VideoCanvasDisplaySettings(
            aspectRatioPreset: .ratio16x9,
            fitMethod: .fill
        )
        let guide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: settings
        )
        let source = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: guide,
            settings: settings
        )
        let axes = VideoCanvasDisplayLayout.movableAxes(
            contentRect: source,
            containerRect: guide
        )
        let clamped = VideoCanvasDisplayLayout.clampedSourcePosition(
            CGPoint(x: 400, y: -10_000),
            sourceSize: sourceSize,
            guideRect: guide,
            settings: settings
        )

        #expect(guide == CGRect(x: 0, y: 65.625, width: 300, height: 168.75))
        #expect(source.width == guide.width)
        #expect(source.height > guide.height)
        #expect(!axes.horizontal)
        #expect(axes.vertical)
        #expect(clamped.x == 0)
        #expect(clamped.y == -(source.height - guide.height) / 2)
    }

    @Test func videoCanvasFillAdjustmentForVerticalFrameCentersSquareSourceBehindGuide() {
        let sourceSize = CGSize(width: 720, height: 720)
        let bounds = CGRect(x: 0, y: 0, width: 480, height: 480)
        let settings = VideoCanvasDisplaySettings(
            resolutionPreset: .custom,
            aspectRatioPreset: .ratio9x16,
            fitMethod: .fill,
            customWidth: 720,
            customHeight: 720
        )

        let guide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: settings
        )
        let source = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: guide,
            settings: settings
        )
        let centered = VideoCanvasDisplayLayout.clampedSourcePosition(
            .zero,
            sourceSize: sourceSize,
            guideRect: guide,
            settings: settings
        )

        #expect(guide.width / guide.height == CGFloat(9) / 16)
        #expect(source.width == source.height)
        #expect(source.height == guide.height)
        #expect(source.midX == guide.midX)
        #expect(source.midY == guide.midY)
        #expect(source.minX < guide.minX)
        #expect(source.maxX > guide.maxX)
        #expect(centered == .zero)
    }

    @Test func smallerCustomVideoMovesPreciselyInsideTheCanvasFrame() {
        let sourceSize = CGSize(width: 1920, height: 1080)
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 300)
        let settings = VideoCanvasDisplaySettings(
            fitMethod: .custom,
            linkedScale: 0.5
        )
        let guide = VideoCanvasDisplayLayout.guideRect(
            sourceSize: sourceSize,
            containerRect: bounds,
            settings: settings
        )
        let source = VideoCanvasDisplayLayout.adjustedSourceRect(
            sourceSize: sourceSize,
            guideRect: guide,
            settings: settings
        )
        let axes = VideoCanvasDisplayLayout.movableAxes(
            contentRect: source,
            containerRect: guide
        )
        let finePosition = VideoCanvasDisplayLayout.clampedSourcePosition(
            CGPoint(x: 0.1, y: -0.1),
            sourceSize: sourceSize,
            guideRect: guide,
            settings: settings
        )
        let clampedEdge = VideoCanvasDisplayLayout.clampedSourcePosition(
            CGPoint(x: 10_000, y: -10_000),
            sourceSize: sourceSize,
            guideRect: guide,
            settings: settings
        )

        #expect(VideoCanvasDisplayLayout.contentIsSmallerThanContainer(
            contentRect: source,
            containerRect: guide
        ))
        #expect(axes.horizontal)
        #expect(axes.vertical)
        #expect(finePosition == CGPoint(x: 0.1, y: -0.1))
        #expect(clampedEdge.x == (guide.width - source.width) / 2)
        #expect(clampedEdge.y == -(guide.height - source.height) / 2)
    }

    @Test func formatsPlayerLabelsLikeDesktopBar() {
        let state = VideoPresentationState(
            currentTime: 666,
            duration: 1450,
            currentFrame: 39953,
            totalFrames: 86929,
            fps: 59.94,
            resolution: CGSize(width: 3840, height: 2160),
            sourceName: "TINIPING.mov",
            details: VideoFileExtendedMetadata(
                fileSizeBytes: 734_003_200,
                container: "MOV",
                codec: "HEVC / H.265",
                bitrate: 24_500_000,
                audioSummary: "1 track | AAC | 2 ch | 48.0 kHz",
                audioFormat: "AAC",
                audioSampleRate: 48_000,
                audioBitDepth: 24,
                audioChannels: 2,
                audioBitrate: 192_000,
                recordedDate: "2026-05-29 00:14:22 +0900",
                modifiedDate: "2026-05-29 00:24:22 +0900",
                createdDate: "2026-05-29 00:10:11 +0900",
                importedDate: "2026-05-29 00:12:30 +0900",
                cameraSummary: "Apple | iPhone 17 Pro",
                locationSummary: "37.33490, -122.00902 | 12.5m",
                colorPrimaries: "BT.2020",
                transferFunction: "PQ (ST 2084)",
                yCbCrMatrix: "BT.2020 | Video range",
                chromaSubsampling: "4:2:0",
                pixelFormat: "420V",
                hdrSummary: "HDR10 / PQ"
            )
        )

        #expect(state.timeText == "11:06 / 24:10")
        #expect(state.frameText == "F 39953 / 86929")
        #expect(state.sourceInfoText == "3840x2160 | 59.94fps")
    }

    @Test func videoInfoRowsExposeDesktopLikeMetadata() {
        let state = VideoPresentationState(
            currentTime: 666,
            duration: 1450,
            currentFrame: 39953,
            totalFrames: 86929,
            fps: 59.94,
            resolution: CGSize(width: 3840, height: 2160),
            sourceName: "TINIPING.mov",
            details: VideoFileExtendedMetadata(
                fileSizeBytes: 734_003_200,
                container: "MOV",
                codec: "HEVC / H.265",
                bitrate: 24_500_000,
                audioSummary: "1 track | AAC | 2 ch | 48.0 kHz",
                audioFormat: "AAC",
                audioSampleRate: 48_000,
                audioBitDepth: 24,
                audioChannels: 2,
                audioBitrate: 192_000,
                recordedDate: "2026-05-29 00:14:22 +0900",
                modifiedDate: "2026-05-29 00:24:22 +0900",
                createdDate: "2026-05-29 00:10:11 +0900",
                importedDate: "2026-05-29 00:12:30 +0900",
                cameraSummary: "Apple | iPhone 17 Pro",
                locationSummary: "37.33490, -122.00902 | 12.5m",
                colorPrimaries: "BT.2020",
                transferFunction: "PQ (ST 2084)",
                yCbCrMatrix: "BT.2020 | Video range",
                chromaSubsampling: "4:2:0",
                pixelFormat: "420V",
                hdrSummary: "HDR10 / PQ"
            )
        )

        let sections = state.videoInfoDetailSections
        let rows = state.videoInfoDetailRows

        #expect(sections.map(\.title) == [
            AppUIStrings.videoInfoFileSectionTitle,
            AppUIStrings.videoInfoTimeSectionTitle,
            AppUIStrings.videoInfoVideoSectionTitle,
            AppUIStrings.videoInfoAudioSectionTitle
        ])
        #expect(rows.map(\.title) == [
            AppUIStrings.videoInfoFileTitle,
            AppUIStrings.videoInfoFileSizeTitle,
            AppUIStrings.videoInfoContainerTitle,
            AppUIStrings.videoInfoCreatedTitle,
            AppUIStrings.videoInfoImportedTitle,
            AppUIStrings.videoInfoModifiedTitle,
            AppUIStrings.videoInfoRecordedTitle,
            AppUIStrings.videoInfoDurationTitle,
            AppUIStrings.videoInfoFramesTitle,
            AppUIStrings.videoInfoCurrentTitle,
            AppUIStrings.videoInfoResolutionTitle,
            AppUIStrings.videoInfoFPSTitle,
            AppUIStrings.videoInfoCameraTitle,
            AppUIStrings.videoInfoLocationTitle,
            AppUIStrings.videoInfoCodecTitle,
            AppUIStrings.videoInfoVideoBitrateTitle,
            AppUIStrings.videoInfoPixelFormatTitle,
            AppUIStrings.videoInfoChromaTitle,
            AppUIStrings.videoInfoColorPrimariesTitle,
            AppUIStrings.videoInfoTransferTitle,
            AppUIStrings.videoInfoYCbCrMatrixTitle,
            AppUIStrings.videoInfoHDRTitle,
            AppUIStrings.videoInfoAudioTitle,
            AppUIStrings.videoInfoAudioFormatTitle,
            AppUIStrings.videoInfoAudioSampleRateTitle,
            AppUIStrings.videoInfoAudioBitDepthTitle,
            AppUIStrings.videoInfoAudioChannelsTitle,
            AppUIStrings.videoInfoAudioBitrateTitle
        ])
        #expect(rows.first(where: { $0.id == "file" })?.value == "TINIPING.mov")
        #expect(rows.first(where: { $0.id == "file_size" })?.value == "734.00 MB")
        #expect(rows.first(where: { $0.id == "container" })?.value == "MOV")
        #expect(rows.first(where: { $0.id == "created" })?.value == "2026-05-29 00:10:11 +0900")
        #expect(rows.first(where: { $0.id == "imported" })?.value == "2026-05-29 00:12:30 +0900")
        #expect(rows.first(where: { $0.id == "modified" })?.value == "2026-05-29 00:24:22 +0900")
        #expect(rows.first(where: { $0.id == "recorded" })?.value == "2026-05-29 00:14:22 +0900")
        #expect(rows.first(where: { $0.id == "camera" })?.value == "Apple | iPhone 17 Pro")
        #expect(rows.first(where: { $0.id == "location" })?.value == "37.33490, -122.00902 | 12.5m")
        #expect(rows.first(where: { $0.id == "resolution" })?.value == "3840x2160")
        #expect(rows.first(where: { $0.id == "fps" })?.value == "59.94 fps")
        #expect(rows.first(where: { $0.id == "duration" })?.value == "24:10 (1450.0s)")
        #expect(rows.first(where: { $0.id == "frames" })?.value == "86929")
        #expect(rows.first(where: { $0.id == "current" })?.value == "11:06 / 24:10 | F 39953 / 86929")
        #expect(rows.first(where: { $0.id == "codec" })?.value == "HEVC / H.265")
        #expect(rows.first(where: { $0.id == "bitrate" })?.value == "24.50 Mbps")
        #expect(rows.first(where: { $0.id == "audio" })?.value == "1 track | AAC | 2 ch | 48.0 kHz")
        #expect(rows.first(where: { $0.id == "audio_format" })?.value == "AAC")
        #expect(rows.first(where: { $0.id == "audio_sample_rate" })?.value == "48.0 kHz")
        #expect(rows.first(where: { $0.id == "audio_bit_depth" })?.value == "24-bit")
        #expect(rows.first(where: { $0.id == "audio_channels" })?.value == "2 ch")
        #expect(rows.first(where: { $0.id == "audio_bitrate" })?.value == "192 kbps")
        #expect(rows.first(where: { $0.id == "pixel_format" })?.value == "420V")
        #expect(rows.first(where: { $0.id == "chroma" })?.value == "4:2:0")
        #expect(rows.first(where: { $0.id == "color_primaries" })?.value == "BT.2020")
        #expect(rows.first(where: { $0.id == "transfer" })?.value == "PQ (ST 2084)")
        #expect(rows.first(where: { $0.id == "ycbcr" })?.value == "BT.2020 | Video range")
        #expect(rows.first(where: { $0.id == "hdr" })?.value == "HDR10 / PQ")
    }

    @Test func sourceInfoShowsLoadingUntilMetadataArrives() {
        let state = VideoPresentationState(
            currentTime: 0,
            duration: 0,
            currentFrame: 0,
            totalFrames: 0,
            fps: 30,
            resolution: .zero,
            sourceName: "loading.mov"
        )

        #expect(state.sourceInfoText == AppUIStrings.loadingVideoInfoMessage)
        #expect(state.videoInfoDetailRows.allSatisfy { row in
            row.id == "fps" ? row.value == "30 fps" : !row.value.isEmpty
        })
        // Owner (build 38): provenance a file never carried is not printed as
        // 정보없음 any more — the row is dropped.
        #expect(!state.videoInfoDetailRows.contains { $0.id == "recorded" })
        #expect(!state.videoInfoDetailRows.contains { $0.id == "camera" })
        #expect(!state.videoInfoDetailRows.contains { $0.id == "location" })
        #expect(state.videoInfoDetailRows.first(where: { $0.id == "file_size" })?.value == AppUIStrings.videoInfoUnavailableValue)
        #expect(state.videoInfoDetailRows.first(where: { $0.id == "container" })?.value == AppUIStrings.videoInfoUnavailableValue)
        #expect(state.videoInfoDetailRows.first(where: { $0.id == "codec" })?.value == AppUIStrings.videoInfoUnknownValue)
    }

    @Test func multiclipVideoInfoSectionsListEachClipInTimelineOrder() {
        let state = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        let clips = [
            mappedClip(
                id: "second",
                order: 1,
                displayName: "Second.mov",
                timelineStartFrame: 90,
                timelineEndFrame: 150,
                sourceFrameCount: 60,
                sourceSize: CGSize(width: 1280, height: 720)
            ),
            mappedClip(
                id: "first",
                order: 0,
                displayName: "First.mov",
                timelineStartFrame: 0,
                timelineEndFrame: 90,
                sourceFrameCount: 90,
                sourceSize: CGSize(width: 1920, height: 1080)
            )
        ]

        let sections = state.multiclipVideoInfoDetailSections(for: clips)

        // Owner: sections list the videos actually used (titled by file),
        // in timeline order — not per timeline piece.
        #expect(sections.map(\.title) == ["First.mov", "Second.mov"])
        #expect(sections[0].rows.first(where: { $0.id == "used_video_first_file" })?.value == "First.mov")
        #expect(sections[1].rows.first(where: { $0.id == "used_video_second_file" })?.value == "Second.mov")
        #expect(sections[0].rows.first(where: { $0.id == "used_video_first_resolution" })?.value == "1920x1080")
        #expect(sections[1].rows.first(where: { $0.id == "used_video_second_resolution" })?.value == "1280x720")
    }

    @Test func multiclipVideoInfoSectionsCollapseSplitPiecesOfOneSource() {
        let state = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        // One source video split into two timeline pieces: the popup must
        // describe ONE used video, not two "Clip N" sections.
        let clips = [
            mappedClip(
                id: "piece_a",
                order: 0,
                displayName: "Single.mov",
                timelineStartFrame: 0,
                timelineEndFrame: 90,
                sourceFrameCount: 150,
                sourceSize: CGSize(width: 1920, height: 1080)
            ),
            mappedClip(
                id: "piece_b",
                order: 1,
                displayName: "Single.mov",
                timelineStartFrame: 90,
                timelineEndFrame: 150,
                sourceFrameCount: 150,
                sourceSize: CGSize(width: 1920, height: 1080)
            )
        ]

        let sections = state.multiclipVideoInfoDetailSections(for: clips)

        // Single used video falls back to the whole-state sections rather than
        // per-source sections.
        #expect(sections == state.videoInfoDetailSections)
    }
}

private func mappedClip(
    id: String,
    order: Int,
    displayName: String,
    timelineStartFrame: Int,
    timelineEndFrame: Int,
    sourceFrameCount: Int,
    sourceSize: CGSize?
) -> AISSProjectMappedClip {
    AISSProjectMappedClip(
        id: id,
        order: order,
        kind: .video,
        sourceURL: URL(fileURLWithPath: "/tmp/\(displayName)"),
        displayName: displayName,
        timelineStartFrame: timelineStartFrame,
        timelineEndFrame: timelineEndFrame,
        timelineStart: FrameClockSync.time(for: timelineStartFrame, fps: 30),
        timelineEnd: FrameClockSync.time(for: timelineEndFrame, fps: 30),
        sourceFrameCount: sourceFrameCount,
        sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: 30),
        fps: 30,
        sourceSize: sourceSize
    )
}
