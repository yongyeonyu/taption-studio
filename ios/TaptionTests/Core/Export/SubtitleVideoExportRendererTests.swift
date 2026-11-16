import AVFoundation
import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import TaptionSubtitlePolicy
import TaptionVideoOutputKit
import Testing
@testable import Taption

@Suite(.serialized)
struct SubtitleVideoExportRendererTests {
    private let sampleSubtitles = [
        SubtitleSegment(index: 1, start: 0.0, end: 1.2, text: "Hello"),
        SubtitleSegment(index: 2, start: 1.4, end: 2.1, text: "World")
    ]

    private var isSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    @Test func taptionEncoderHardwarePipelineKeepsRecordedFirstPartyProvenance() {
        #expect(TaptionEncoderHardwarePipelinePolicy.sourceRepository == "yongyeonyu/taption-encoder")
        #expect(
            TaptionEncoderHardwarePipelinePolicy.sourceRevision
                == "1fab2e446ce2d0f6a19774bc8c4568fe9226925a"
        )
    }

    @Test func taptionEncoderHardwarePipelineBoundsConcurrentFrames() {
        #expect(TaptionEncoderHardwarePipelinePolicy.maximumQueuedFrameCount == 6)
        #expect(TaptionEncoderHardwarePipelinePolicy.writerBackpressureNanoseconds == 100_000)
    }

    @Test func taptionEncoderFinalOutputUsesFastHardwareMode() {
        let mode = TaptionEncoderHardwarePipelinePolicy.finalOutputPerformanceMode

        #expect(mode == .fastHardware)
        #expect(mode.rawValue == "fast_hardware")
        #expect(mode.prioritizesEncodingSpeedOverQuality)
    }

    @Test func taptionEncoderTransparentAlphaKeepsQualityPreservingMode() {
        let mode = TaptionEncoderHardwarePipelinePolicy.transparentAlphaPerformanceMode

        #expect(mode == .qualityPreserving)
        #expect(!mode.prioritizesEncodingSpeedOverQuality)
    }

    @Test func taptionEncoderHardwarePipelinePreservesSixtySecondStallCeiling() {
        #expect(TaptionEncoderHardwarePipelinePolicy.maximumWriterIdleSpins() == 600_000)
        #expect(
            TaptionEncoderHardwarePipelinePolicy.maximumWriterIdleSpins(
                waitNanoseconds: 2_000_000
            ) == 30_000
        )
    }

    private func expectSubtitleHardwareOnlyRejection(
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

    private func expectBurnedHardwareOnlyRejection(
        _ operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            Issue.record("The simulator must not create a burned video through software encoding.")
        } catch let error as BurnedSubtitleVideoExportRenderError {
            guard case .hardwareEncoderUnavailable(let reason) = error,
                  !reason.isEmpty else {
                Issue.record("Unexpected burned-video error: \(error)")
                return
            }
        } catch {
            Issue.record("Unexpected burned-video error: \(error)")
        }
    }

    @Test func physicalLineCountUsesCanvasRasterWidthAndStyle() {
        let settings = SubtitleStyleSettings.desktopDefault
        let short = SubtitleSegment(index: 1, start: 0, end: 2, text: "짧은 자막")
        let long = SubtitleSegment(
            index: 2,
            start: 2,
            end: 6,
            text: String(repeating: "화면 끝까지 이어지는 긴 자막 ", count: 8)
        )
        let plan = SubtitleOverlayLayoutPlan.make(
            settings: settings,
            renderWidth: 640,
            sourceVideoWidth: 640,
            sourceVideoHeight: 360
        )

        let shortLines = SubtitleVideoExportRenderer.renderedLineCount(
            for: short,
            settings: settings,
            width: plan.renderWidth,
            height: plan.renderHeight,
            referenceHeight: CGFloat(plan.referenceVideoHeight)
        )
        let longLines = SubtitleVideoExportRenderer.renderedLineCount(
            for: long,
            settings: settings,
            width: plan.renderWidth,
            height: plan.renderHeight,
            referenceHeight: CGFloat(plan.referenceVideoHeight)
        )

        #expect(shortLines == 1)
        #expect(longLines >= 2)
    }

    @Test func autoWidthPlanUsesLoadedVideoWidthAndDesktopSuffix() throws {
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 1920,
            sourceDisplayName: "Interview.MP4",
            fallbackBaseName: "fallback",
            fps: 29.97
        )

        #expect(plan.widthMode == .matchLoadedVideo)
        #expect(plan.outputFormat == .mov)
        #expect(plan.renderWidth == 1920)
        #expect(plan.renderHeight > 0)
        #expect(plan.totalFrames > 0)
        #expect(plan.outputFilename == "Interview_자막.mov")
    }

    @Test func configuredCanvasProducesFullResolutionTransparentTrackPlan() throws {
        let canvas = VideoCanvasDisplaySettings(
            resolutionPreset: .fullHD1080,
            aspectRatioPreset: .ratio9x16
        )
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mp4,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 3840,
            loadedVideoHeight: 2160,
            canvasSettings: canvas,
            presentationReferenceWidth: 1280,
            sourceDisplayName: "Interview.MP4",
            fallbackBaseName: "fallback",
            fps: 30
        )

        #expect(plan.outputFormat == .mov)
        #expect(plan.renderWidth == 1080)
        #expect(plan.renderHeight == 1920)
        #expect(plan.referenceVideoHeight == 1920)
        #expect(plan.presentationReferenceWidth == 1280)
        #expect(plan.canvasSettings == canvas)
    }

    @Test func customWidthPlanUsesUserWidthWhenProvided() throws {
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mp4,
            widthMode: .custom,
            customWidth: 1535,
            loadedVideoWidth: 3840,
            sourceDisplayName: nil,
            fallbackBaseName: "manual_width",
            fps: 30
        )

        #expect(plan.widthMode == .custom)
        // The subtitle-only overlay is always transparent, which H.264/MP4 cannot
        // carry, so a requested MP4 is promoted to the alpha-capable MOV
        // (HEVC-with-alpha) path. See alphaCapableOverlayFormat.
        #expect(plan.outputFormat == .mov)
        #expect(plan.renderWidth == 1536)
        #expect(plan.outputFilename == "manual_width_자막.mov")
    }

    @Test func subtitleOnlyDurationMatchesLoadedVideoWhenVideoIsLonger() throws {
        // Subtitles end at 2.1s but the video is 10s: the transparent overlay must
        // span the full 10s so it lines up when composited over that video (DEX-016).
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 1920,
            loadedVideoDuration: 10.0,
            sourceDisplayName: "Interview.MP4",
            fallbackBaseName: "fallback",
            fps: 30
        )
        #expect(plan.duration == 10.0)
        #expect(plan.totalFrames == 300)
    }

    @Test func subtitleOnlyDurationUsesSubtitleExtentWithoutLoadedVideoDuration() throws {
        // No loaded video (pure subtitle draft): subtitle extent + small tail.
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .custom,
            customWidth: 1280,
            loadedVideoWidth: nil,
            sourceDisplayName: "x",
            fallbackBaseName: "fallback",
            fps: 30
        )
        #expect(abs(plan.duration - 2.6) < 0.0001) // 2.1 last-end + 0.5 tail
    }

    @Test func subtitleOnlyDurationNeverCutsLateSubtitles() throws {
        // Video shorter than the captions (1s video, captions to 2.1s): keep 2.1s.
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 1920,
            loadedVideoDuration: 1.0,
            sourceDisplayName: "x",
            fallbackBaseName: "fallback",
            fps: 30
        )
        #expect(abs(plan.duration - 2.1) < 0.0001)
    }

    @Test func autoWidthPlanFailsWithoutLoadedVideoWidth() {
        #expect(throws: SubtitleVideoExportValidationError.missingLoadedVideoWidth) {
            try SubtitleVideoExportRenderer.makePlan(
                subtitles: sampleSubtitles,
                settings: .desktopDefault,
                outputFormat: .mov,
                widthMode: .matchLoadedVideo,
                customWidth: nil,
                loadedVideoWidth: nil,
                sourceDisplayName: nil,
                fallbackBaseName: "fallback",
                fps: 30
            )
        }
    }

    @Test func premiumRequirementStartsAboveFHDForPresetAndMatchLoadedVideo() {
        #expect(
            SubtitleVideoExportRenderer.requiresPremium(
                widthMode: .custom,
                customWidth: 1280,
                loadedVideoWidth: nil
            ) == false
        )
        #expect(
            SubtitleVideoExportRenderer.requiresPremium(
                widthMode: .custom,
                customWidth: 1920,
                loadedVideoWidth: nil
            ) == false
        )
        #expect(
            SubtitleVideoExportRenderer.requiresPremium(
                widthMode: .custom,
                customWidth: 3840,
                loadedVideoWidth: nil
            ) == true
        )
        #expect(
            SubtitleVideoExportRenderer.requiresPremium(
                widthMode: .matchLoadedVideo,
                customWidth: nil,
                loadedVideoWidth: 1920
            ) == false
        )
        #expect(
            SubtitleVideoExportRenderer.requiresPremium(
                widthMode: .matchLoadedVideo,
                customWidth: nil,
                loadedVideoWidth: 3840
            ) == false
        )
    }

    @Test func freeUserAutoWidthPlanDownscales4KToFHD() throws {
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 3840,
            sourceDisplayName: "Interview.MP4",
            fallbackBaseName: "fallback",
            fps: 30.0,
            isPremiumActive: false
        )
        #expect(plan.renderWidth == 1920)
    }

    @Test func paidUserAutoWidthPlanKeeps4K() throws {
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 3840,
            sourceDisplayName: "Interview.MP4",
            fallbackBaseName: "fallback",
            fps: 30.0,
            isPremiumActive: true
        )
        #expect(plan.renderWidth == 3840)
    }

    @Test func overlayRenderHeightMatchesSubtitlePlanHeight() throws {
        let settings = SubtitleStyleSettings.desktopDefault
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: settings,
            outputFormat: .mp4,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 1920,
            loadedVideoHeight: 1080,
            sourceDisplayName: "Interview.MP4",
            fallbackBaseName: "fallback",
            fps: 30
        )
        let layoutPlan = SubtitleOverlayLayoutPlan.make(
            settings: settings,
            renderWidth: 1920,
            sourceVideoWidth: 1920,
            sourceVideoHeight: 1080
        )

        #expect(plan.renderHeight == layoutPlan.renderHeight)
        #expect(plan.referenceVideoHeight == 1080)
    }

    @Test func avatarAndTextCentersResolveToTheSameRowCoordinate() {
        for input in [
            (textHeight: CGFloat(52), baseline: CGFloat(40), avatar: CGFloat(44)),
            (textHeight: CGFloat(36), baseline: CGFloat(28), avatar: CGFloat(52)),
            (textHeight: CGFloat(64), baseline: CGFloat(48), avatar: CGFloat(30))
        ] {
            let metrics = SubtitleVideoExportBaselineRowMetrics.resolve(
                textHeight: input.textHeight,
                firstBaselineFromTop: input.baseline,
                avatarSize: input.avatar
            )
            let textCenterY = metrics.textTopOffset + input.textHeight / 2
            let avatarCenterY = metrics.avatarTopOffset + input.avatar / 2

            #expect(textCenterY == avatarCenterY)
            #expect(metrics.rowHeight >= input.textHeight)
            #expect(metrics.rowHeight >= metrics.avatarTopOffset + input.avatar)
        }
    }

    @Test func renderedCueIncludesSpeakerAvatarPresetForExport() {
        let character = SpeakerAvatarBuiltInPacks.defaultCharacter
        let avatarToken = SpeakerAvatarFrameToken.make(
            character: character,
            selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
        )
        var settings = SubtitleStyleSettings.desktopDefault
        settings.usesSpeakerColorTags = true
        settings.speakerS2Prefix = "Guest"
        settings.setSpeakerAvatarCharacter(character, for: 1)
        settings.setSpeakerAvatarCropMode(.none, for: 1)
        settings.setSpeakerAvatarBorderStyle(
            SpeakerAvatarBorderStyle(
                lineStyle: .dashed,
                colorHex: "#ABCDEF",
                width: 5
            ),
            for: 1
        )

        let segment = SubtitleSegment(
            index: 3,
            start: 0,
            end: 1,
            text: "Hello",
            speaker: "01"
        )
        let cue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)

        #expect(cue.text == "Guest Hello")
        #expect(cue.avatarToken == avatarToken)
        #expect(cue.avatarCropMode == SpeakerAvatarCropMode.none)
        #expect(cue.avatarShowsBorder == true)
        #expect(cue.avatarBorderStyle.lineStyle == .dashed)
        #expect(cue.avatarBorderStyle.width == 5)
        #expect(cue.avatarBorderColorHex == "#ABCDEF")
        #expect(cue.speakerColorHex == "#75C76B")
        #expect(cue.textColorHex == "#75C76B")
        #expect(cue.renderSignature.contains(avatarToken))
    }

    @Test func disabledSpeakerPresentationExportsPlainTextAndKeepsStoredAppearance() {
        let character = SpeakerAvatarBuiltInPacks.defaultCharacter
        var settings = SubtitleStyleSettings.desktopDefault
        settings.isSpeakerEnabled = false
        settings.usesSpeakerColorTags = true
        settings.speakerS1Prefix = "Host:"
        settings.setSpeakerAvatarCharacter(character, for: 0)
        let segment = SubtitleSegment(
            index: 4,
            start: 0,
            end: 1,
            text: "Plain text",
            speaker: "00"
        )

        let cue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)

        #expect(cue.text == "Plain text")
        #expect(cue.avatarToken == nil)
        #expect(cue.speakerColorHex == nil)
        #expect(cue.textColorHex == settings.textColorHex)
        #expect(cue.lines.first?.speakerColorHex == nil)
        #expect(cue.lines.first?.prefixText == nil)
        #expect(settings.speakerS1Prefix == "Host:")
        #expect(settings.speakerAvatarCharacter(for: 0) == character)
    }

    @Test func renderedCuePreservesLineSpeakerDecorationsForExportAlignment() {
        let character = SpeakerAvatarBuiltInPacks.defaultCharacter
        let firstSelection = SpeakerAvatarTileSelection(pack: .talking, tile: 3)
        let secondSelection = SpeakerAvatarTileSelection(pack: .expression, tile: 8)
        let firstAvatar = SpeakerAvatarFrameToken.make(
            character: character,
            selection: firstSelection
        )
        let secondAvatar = SpeakerAvatarFrameToken.make(
            character: character,
            selection: secondSelection
        )
        var settings = SubtitleStyleSettings.desktopDefault
        settings.iconAlignmentMode = .longestLine
        settings.usesSpeakerColorTags = true
        settings.speakerS1Prefix = "A:"
        settings.speakerS2Prefix = "B:"
        settings.setSpeakerAvatarCharacter(character, for: 0)
        settings.setSpeakerAvatarCharacter(character, for: 1)
        let segment = SubtitleSegment(
            index: 4,
            start: 0,
            end: 1,
            text: "Short\nA much longer subtitle line",
            speaker: "00",
            speakerLineAssignments: ["00", "01"],
            speakerAvatarLinePerformances: [
                SpeakerAvatarCuePerformance(
                    modeOverride: .manual,
                    manualSelection: firstSelection,
                    animationSeed: 1
                ),
                SpeakerAvatarCuePerformance(
                    modeOverride: .manual,
                    manualSelection: secondSelection,
                    animationSeed: 2
                )
            ]
        )

        let cue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)

        #expect(cue.text == "A: Short\nB: A much longer subtitle line")
        #expect(cue.lines.count == 2)
        #expect(cue.lines[0].avatarToken == firstAvatar)
        #expect(cue.lines[0].speakerColorHex == "#579DFF")
        #expect(cue.lines[0].textColorHex == "#579DFF")
        #expect(cue.lines[1].avatarToken == secondAvatar)
        #expect(cue.lines[1].speakerColorHex == "#75C76B")
        #expect(cue.lines[1].textColorHex == "#75C76B")
        #expect(cue.renderSignature.contains("longer subtitle line"))
    }

    @Test func burnedOverlayFrameUsesSubtitleStripHeightNearBottom() {
        let settings = SubtitleStyleSettings.desktopDefault
        let frame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: 1920,
            renderHeight: 1080,
            settings: settings
        )
        #expect(frame.width == 1920)
        #expect(
            Int(frame.height.rounded())
                == SubtitleVideoExportRenderer.overlayRenderHeight(
                    settings: settings,
                    width: 1920
                )
        )
        // The bottom safe inset is rasterised INSIDE the strip, so the strip
        // itself is placed flush with the bottom edge of the encoded frame.
        // Reserving the inset here as well burns the subtitle one inset higher
        // than the player preview shows.
        #expect(Int(frame.minY.rounded()) == 1080 - Int(frame.height.rounded()))
        #expect(abs(frame.maxY - 1080) <= 0.5)
    }

    @Test func burnedOverlayFrameClampsStripHeightInsideShortCanvas() {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.fontSize = 96
        let renderHeight: CGFloat = 120
        let frame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: 1920,
            renderHeight: Int(renderHeight),
            settings: settings
        )

        #expect(frame.minY >= 0)
        #expect(frame.height <= renderHeight)
        #expect(abs(frame.maxY - renderHeight) <= 0.5)
    }

    @Test func burnedOverlayFrameDoesNotScaleSubtitleStripWithRenderHeight() {
        let settings = SubtitleStyleSettings.desktopDefault
        let standardHeightFrame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: 1280,
            renderHeight: 720,
            settings: settings
        )
        let tallerFrame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: 1280,
            renderHeight: 1440,
            settings: settings
        )

        #expect(tallerFrame.height == standardHeightFrame.height)
        #expect(abs(tallerFrame.maxY - 1440) <= 0.5)
    }

    @Test func burnedVideoTransformNormalizesNegativeBoundsFromRotation() {
        let naturalSize = CGSize(width: 1920, height: 1080)
        let preferredTransform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0)
        let renderSize = BurnedSubtitleVideoExportRenderer.normalizedRenderSize(
            naturalSize: naturalSize,
            preferredTransform: preferredTransform
        )
        let normalizedTransform = BurnedSubtitleVideoExportRenderer.normalizedVideoTransform(
            naturalSize: naturalSize,
            preferredTransform: preferredTransform
        )
        let transformedRect = CGRect(origin: .zero, size: naturalSize)
            .applying(normalizedTransform)
            .standardized

        #expect(renderSize.width == 1080)
        #expect(renderSize.height == 1920)
        #expect(abs(transformedRect.minX) <= 0.001)
        #expect(abs(transformedRect.minY) <= 0.001)
        #expect(abs(transformedRect.width - renderSize.width) <= 0.001)
        #expect(abs(transformedRect.height - renderSize.height) <= 0.001)
    }

    @Test func burnedVideoTransformNormalizesNegativeBoundsFromVerticalFlip() {
        let naturalSize = CGSize(width: 1920, height: 1080)
        let preferredTransform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 0)
        let normalizedTransform = BurnedSubtitleVideoExportRenderer.normalizedVideoTransform(
            naturalSize: naturalSize,
            preferredTransform: preferredTransform
        )
        let transformedRect = CGRect(origin: .zero, size: naturalSize)
            .applying(normalizedTransform)
            .standardized

        #expect(abs(transformedRect.minX) <= 0.001)
        #expect(abs(transformedRect.minY) <= 0.001)
        #expect(abs(transformedRect.width - naturalSize.width) <= 0.001)
        #expect(abs(transformedRect.height - naturalSize.height) <= 0.001)
    }

    @Test func directFileFrameIsRotatedIntoDisplayOrientationBeforeFitting() {
        // Portrait iPhone clip: a 1920x1080 sensor buffer shown rotated 90°.
        let sensorExtent = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let preferredTransform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0)
        let transform = BurnedSubtitleVideoExportRenderer.displayOrientationImageTransform(
            sourceExtent: sensorExtent,
            preferredTransform: preferredTransform
        )
        let displayRect = sensorExtent.applying(transform).standardized

        #expect(abs(displayRect.minX) <= 0.001)
        #expect(abs(displayRect.minY) <= 0.001)
        #expect(abs(displayRect.width - 1080) <= 0.001)
        #expect(abs(displayRect.height - 1920) <= 0.001)
        // Core Image is bottom-left based: the sensor's top-left pixel lands
        // at the display's top-right, its bottom-left at the display top-left.
        let sensorTopLeft = CGPoint(x: 0, y: 1080).applying(transform)
        let sensorBottomLeft = CGPoint(x: 0, y: 0).applying(transform)
        #expect(abs(sensorTopLeft.x - 1080) <= 0.001)
        #expect(abs(sensorTopLeft.y - 1920) <= 0.001)
        #expect(abs(sensorBottomLeft.x) <= 0.001)
        #expect(abs(sensorBottomLeft.y - 1920) <= 0.001)

        let upright = CIImage(color: .black).cropped(to: sensorExtent)
        let untouched = BurnedSubtitleVideoExportRenderer.displayOrientedSourceFrame(
            upright,
            preferredTransform: .identity
        )
        let rotated = BurnedSubtitleVideoExportRenderer.displayOrientedSourceFrame(
            upright,
            preferredTransform: preferredTransform
        )
        #expect(untouched.extent == sensorExtent)
        #expect(abs(rotated.extent.width - 1080) <= 0.001)
        #expect(abs(rotated.extent.height - 1920) <= 0.001)
    }

    @Test func gridResamplerPassesAnOnGridSourceThroughUnchanged() {
        typealias Resampler = BurnedSubtitleVideoExportRenderer.SourceFrameGridResampler<Int>
        var inputs = (0..<4).map {
            Resampler.Input(
                sample: $0,
                presentationSeconds: Double(10 + $0) / 30,
                durationSeconds: 1.0 / 30
            )
        }[...]
        var resampler = Resampler(startFrame: 10, frameCount: 4, fps: 30)
        var outputs: [Resampler.Output] = []
        while let output = resampler.next(read: { inputs.popFirst() }) {
            outputs.append(output)
        }

        #expect(outputs.map(\.sample) == [0, 1, 2, 3])
        #expect(outputs.map(\.gridFrame) == [0, 1, 2, 3])
        #expect(outputs.allSatisfy { $0.keepsSourceTiming })
    }

    @Test func gridResamplerFillsEveryFrameOfAVariableFrameRateChunk() {
        typealias Resampler = BurnedSubtitleVideoExportRenderer.SourceFrameGridResampler<Int>
        let timestamps = [0.0, 0.1, 0.11, 0.2, 0.21, 0.22]
        var inputs = timestamps.enumerated().map {
            Resampler.Input(sample: $0.offset, presentationSeconds: $0.element, durationSeconds: 0.05)
        }[...]
        var resampler = Resampler(startFrame: 0, frameCount: 7, fps: 30)
        var outputs: [Resampler.Output] = []
        while let output = resampler.next(read: { inputs.popFirst() }) {
            outputs.append(output)
        }

        // Nearest timestamp per slot: gaps repeat a frame, bursts drop one,
        // and the source is drained once the chunk is full.
        #expect(outputs.map(\.sample) == [0, 0, 1, 1, 2, 3, 3])
        #expect(outputs.map(\.gridFrame) == Array(0..<7))
        #expect(outputs.allSatisfy { !$0.keepsSourceTiming })
        #expect(inputs.isEmpty)
    }

    @Test func burnedCueTimingQuantizationUsesHalfOpenAdjacentFrameIntervals() {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "First"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        ]

        let timings = BurnedSubtitleVideoExportRenderer.quantizedCueTimings(
            for: subtitles,
            fps: 30,
            duration: 3
        )

        #expect(timings.map(\.startFrame) == [0, 30])
        #expect(timings.map(\.endFrameExclusive) == [30, 60])
        #expect(timings[0].contains(frame: 29))
        #expect(!timings[0].contains(frame: 30))
        #expect(timings[1].contains(frame: 30))
    }

    @Test func burnedCueTimingTrimsOneFrameRoundingOverlapBeforeTheNextCueStarts() {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.001, text: "First"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        ]

        let timings = BurnedSubtitleVideoExportRenderer.quantizedCueTimings(
            for: subtitles,
            fps: 30,
            duration: 3
        )

        #expect(timings.count == 2)
        #expect(timings[0].startFrame == 0)
        #expect(timings[0].endFrameExclusive == 30)
        #expect(timings[1].startFrame == 30)
        #expect(!timings[0].contains(frame: 30))
        #expect(timings[1].contains(frame: 30))
    }

    @Test func burnedCueTimingHandlesNTSCRatesWithoutSharedBoundaryFrames() {
        for fps in [23.976, 24, 29.97, 30, 60] {
            let boundary = FrameClockSync.time(for: 48, fps: fps)
            let subtitles = [
                SubtitleSegment(index: 1, start: 0, end: boundary, text: "First"),
                SubtitleSegment(index: 2, start: boundary, end: boundary + 1, text: "Second")
            ]

            let timings = BurnedSubtitleVideoExportRenderer.quantizedCueTimings(
                for: subtitles,
                fps: fps,
                duration: boundary + 2
            )

            #expect(timings.count == 2)
            #expect(timings[0].endFrameExclusive == timings[1].startFrame)
            #expect(!timings[0].contains(frame: timings[1].startFrame))
            #expect(timings[1].contains(frame: timings[1].startFrame))
        }
    }

    @Test func burnedCueTimingKeepsTinySubtitlesAtLeastOneFrameAndClampsDuration() {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0.05, end: 0.051, text: "Tiny"),
            SubtitleSegment(index: 2, start: 2.5, end: 3.0, text: "Outside")
        ]

        let timings = BurnedSubtitleVideoExportRenderer.quantizedCueTimings(
            for: subtitles,
            fps: 30,
            duration: 1
        )

        #expect(timings.count == 1)
        #expect(timings[0].endFrameExclusive - timings[0].startFrame >= 1)
        #expect(timings[0].endFrameExclusive <= 30)
    }

    @Test func exportCueTimingClipsNegativeStartsAndOmitsCuesEndingBeforeZero() {
        let subtitles = [
            SubtitleSegment(index: 1, start: -1, end: -0.1, text: "Before zero"),
            SubtitleSegment(index: 2, start: -0.5, end: 0.5, text: "Crosses zero")
        ]

        let timings = BurnedSubtitleVideoExportRenderer.quantizedCueTimings(
            for: subtitles,
            fps: 30,
            duration: 1
        )

        #expect(timings.count == 1)
        #expect(timings[0].startFrame == 0)
        #expect(timings[0].endFrameExclusive == 15)
        #expect(
            SubtitleCueFrameSchedule.interval(
                startSeconds: -1,
                endSeconds: -0.1,
                fps: 30
            ) == nil
        )
        #expect(
            SubtitleCueFrameSchedule.interval(
                startSeconds: -0.5,
                endSeconds: 0.5,
                fps: 30
            ) == SubtitleCueFrameInterval(startFrame: 0, endFrameExclusive: 15)
        )
    }

    @Test func zeroEndCueUsesOneFrameMinimum() {
        let timings = BurnedSubtitleVideoExportRenderer.quantizedCueTimings(
            for: [SubtitleSegment(index: 1, start: 0, end: 0, text: "At zero")],
            fps: 30,
            duration: 1
        )

        #expect(timings.count == 1)
        #expect(timings[0].startFrame == 0)
        #expect(timings[0].endFrameExclusive == 1)
    }

    @Test func burnedOpacityAnimationTurnsOffAtExclusiveEndKeyTime() {
        let keyTimes = BurnedSubtitleVideoExportRenderer.opacityAnimationKeyTimes(
            startTime: 1,
            endTime: 2,
            totalDuration: 4
        )

        #expect(keyTimes.count == 6)
        #expect(keyTimes[2] == 0.25)
        #expect(keyTimes[3] < 0.5)
        #expect(keyTimes[4] == 0.5)
        #expect(keyTimes == keyTimes.sorted())
    }

    @Test func burnedExportOutputValidationRejectsMissingAndEmptyFiles() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let missingURL = directoryURL.appendingPathComponent("missing.mov")
        let emptyURL = directoryURL.appendingPathComponent("empty.mov")
        let videoURL = directoryURL.appendingPathComponent("video.mov")

        FileManager.default.createFile(atPath: emptyURL.path, contents: Data())
        try Data([0x00, 0x01]).write(to: videoURL)

        #expect(!BurnedSubtitleVideoExportRenderer.outputFileIsUsable(missingURL))
        #expect(!BurnedSubtitleVideoExportRenderer.outputFileIsUsable(emptyURL))
        #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(videoURL))
    }

    @Test func subtitleExportRenderBuffersCreateAndClearPixelBuffers() throws {
        let attributes = SubtitleVideoExportRenderBuffers.pixelBufferAttributes(width: 4, height: 4)
        var pool: CVPixelBufferPool?
        let status = CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
        #expect(status == kCVReturnSuccess)

        let resolvedPool = try #require(pool)
        let pixelBuffer = try #require(SubtitleVideoExportRenderBuffers.makePixelBuffer(from: resolvedPool))
        #expect(SubtitleVideoExportRenderBuffers.clearPixelBuffer(pixelBuffer, image: nil))

        let context = try #require(SubtitleVideoExportRenderBuffers.bitmapContext(width: 4, height: 4))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        let image = try #require(context.makeImage())

        #expect(SubtitleVideoExportRenderBuffers.clearPixelBuffer(pixelBuffer, image: image))
    }

    @Test func renderSyncCanExerciseActualOneFrameEncoderPathWhenRequested() async throws {
        let settings = SubtitleStyleSettings.desktopDefault
        let renderWidth = 320
        let renderHeight = SubtitleVideoExportRenderer.overlayRenderHeight(
            settings: settings,
            width: renderWidth
        )
        let plan = SubtitleVideoExportPlan(
            widthMode: .custom,
            outputFormat: .mp4,
            renderWidth: renderWidth,
            renderHeight: renderHeight,
            fps: 1,
            duration: 1,
            totalFrames: 1,
            outputFilename: "actual-render-test.mp4"
        )

        let render = {
            try await SubtitleVideoExportRenderer.renderSync(
                plan: plan,
                subtitles: [
                    SubtitleSegment(index: 1, start: 0, end: 1, text: "Actual render")
                ],
                settings: settings,
                forceActualRenderInTests: true
            )
        }
        if isSimulator {
            await expectSubtitleHardwareOnlyRejection { _ = try await render() }
            return
        }
        let outputURL = try await render()
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        let attributes = try FileManager.default.attributesOfItem(atPath: outputURL.path)
        let size = try #require(attributes[.size] as? NSNumber)
        #expect(size.intValue > 2)
    }

    @Test func encoderFailureCreatesNoSubtitleOutputDirectory() async throws {
        guard isSimulator else { return }
        let exportRoot = TaptionTemporaryWorkspace.exportDirectory()
        try TaptionTemporaryWorkspace.ensureDirectory(exportRoot)
        let before = try FileManager.default.contentsOfDirectory(
            at: exportRoot,
            includingPropertiesForKeys: nil
        ).map(\.lastPathComponent).sorted()
        let plan = SubtitleVideoExportPlan(
            widthMode: .custom,
            outputFormat: .mov,
            renderWidth: 320,
            renderHeight: 180,
            fps: 1,
            duration: 1,
            totalFrames: 1,
            outputFilename: "alpha-failure-must-not-exist.mov"
        )

        await expectSubtitleHardwareOnlyRejection {
            _ = try await SubtitleVideoExportRenderer.renderSync(
                plan: plan,
                subtitles: [
                    SubtitleSegment(index: 1, start: 0, end: 1, text: "Alpha")
                ],
                settings: .desktopDefault,
                forceActualRenderInTests: true
            )
        }

        let after = try FileManager.default.contentsOfDirectory(
            at: exportRoot,
            includingPropertiesForKeys: nil
        ).map(\.lastPathComponent).sorted()
        #expect(after == before)
    }

    @Test func alphaDiagnosticsAreLoggedBeforeOutputDirectoryCreation() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/Core/Release/Export/SubtitleVideoExportRenderer.swift"
            ),
            encoding: .utf8
        )
        let encoder = try #require(
            source.range(of: "encoder = try makeHardwareAlphaEncoder(plan: plan)")
        )
        let diagnostics = try #require(
            source.range(
                of: "logHardwareEncoderDiagnostics(",
                range: encoder.upperBound..<source.endIndex
            )
        )
        let outputDirectory = try #require(
            source.range(
                of: "prefix: \"subtitle-video-export\"",
                range: diagnostics.upperBound..<source.endIndex
            )
        )

        #expect(diagnostics.lowerBound < outputDirectory.lowerBound)
        #expect(source.contains("preserve_alpha_status="))
        #expect(source.contains("alpha_mode_status="))
        #expect(source.contains("hardware_readback="))
        #expect(source.contains("encoder_id_readback="))
        // 2b9eaa4f4 (build 329) folded the three encoder-creation sites into
        // `makeHardwareAlphaEncoder`; the creation failure now logs the
        // encoder's own diagnostics with outcome "failed" before rethrowing.
        #expect(source.contains("let diagnostics = encoderError.diagnostics"))
        #expect(source.contains("outcome: \"failed\""))
        #expect(source.contains("attachingHardwareEncoderDiagnostics"))
    }

    @Test func alphaHardwareFailureRetainsItsDiagnosticSnapshot() throws {
        let expected = HardwareVideoEncoderDiagnostics(
            codec: kCMVideoCodecType_HEVCWithAlpha,
            width: 640,
            height: 360,
            frameRate: 29.97,
            sessionCreateStatus: -12903,
            supportedPropertyQueryStatus: 0,
            preserveAlphaPropertySupported: true,
            preserveAlphaPropertyStatus: 0,
            alphaModePropertySupported: true,
            alphaModePropertyStatus: 0,
            prepareStatus: 0,
            hardwareReadbackStatus: -12903,
            usingHardware: false,
            encoderIDReadbackStatus: -12903,
            encoderID: nil
        )
        let error = SubtitleVideoExportRenderError.hardwareEncoderUnavailable(
            "required hardware readback failed",
            diagnostics: expected
        )

        guard case .hardwareEncoderUnavailable(let reason, let diagnostics) = error else {
            Issue.record("Expected a hardware encoder failure with diagnostics.")
            return
        }
        guard let diagnostics else {
            Issue.record("Expected the hardware encoder diagnostic snapshot to be retained.")
            return
        }
        #expect(reason == "required hardware readback failed")
        #expect(diagnostics == expected)
    }

    @Test func rendererFailuresRetainTheActiveHardwareDiagnosticSnapshot() {
        let expected = HardwareVideoEncoderDiagnostics(
            codec: kCMVideoCodecType_HEVCWithAlpha,
            width: 640,
            height: 360,
            frameRate: 29.97,
            sessionCreateStatus: 0,
            supportedPropertyQueryStatus: 0,
            preserveAlphaPropertySupported: true,
            preserveAlphaPropertyStatus: 0,
            alphaModePropertySupported: true,
            alphaModePropertyStatus: 0,
            prepareStatus: 0,
            hardwareReadbackStatus: 0,
            usingHardware: true,
            encoderIDReadbackStatus: 0,
            encoderID: "com.apple.videotoolbox.videoencoder.hevc-with-alpha"
        )
        let failures: [SubtitleVideoExportRenderError] = [
            .hardwareEncoderUnavailable("unavailable", diagnostics: nil),
            .writerUnavailable(),
            .writerInputUnavailable(),
            .unsupportedVideoCodec(),
            .pixelBufferPoolUnavailable(),
            .pixelBufferCreationFailed(),
            .appendFailed(),
            .finalizeFailed("finalize failed")
        ]

        for failure in failures {
            #expect(
                failure
                    .attachingHardwareEncoderDiagnostics(expected)
                    .hardwareEncoderDiagnostics == expected
            )
        }
        #expect(
            SubtitleVideoExportRenderError.cancelled
                .attachingHardwareEncoderDiagnostics(expected) == .cancelled
        )
    }

    @Test func alphaDiagnosticsAreFlattenedIntoExportAutomationEvents() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/ContentViewModel+ExportVideo.swift"
            ),
            encoding: .utf8
        )

        #expect(source.contains("hardwareEncoderDiagnosticsLogFields"))
        #expect(source.contains("subtitle_video_export_rendered"))
        #expect(source.contains("subtitle_video_export_failed"))
        for key in [
            "hardware_diagnostics_available",
            "hardware_encoder_codec",
            "hardware_encoder_width",
            "hardware_encoder_height",
            "hardware_encoder_fps",
            "hardware_encoder_session_create_status",
            "hardware_encoder_supported_properties_status",
            "hardware_encoder_preserve_alpha_supported",
            "hardware_encoder_preserve_alpha_status",
            "hardware_encoder_alpha_mode_supported",
            "hardware_encoder_alpha_mode_status",
            "hardware_encoder_prepare_status",
            "hardware_encoder_hardware_readback_status",
            "hardware_encoder_using_hardware",
            "hardware_encoder_id_readback_status",
            "hardware_encoder_id"
        ] {
            #expect(source.contains("\"\(key)\""))
        }
    }

    @Test func cancelledHardwareExportRemovesOnlyItsScopedOutput() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/Core/Release/Export/SubtitleVideoExportRenderer.swift"
            ),
            encoding: .utf8
        )

        #expect(source.contains("var keepsScopedOutput = false"))
        #expect(source.contains("if !keepsScopedOutput"))
        #expect(source.contains("FileManager.default.removeItem(at: tempDirectoryURL)"))
        #expect(source.contains("catch is CancellationError"))
        #expect(source.contains("keepsScopedOutput = true"))
        #expect(source.contains("var writerCompleted = false"))
        #expect(source.contains("if !writerCompleted, writer.status == .writing"))
        #expect(source.contains("writerCompleted = true"))
        // 2b9eaa4f4 (build 329): one encoder-creation site plus the render
        // call site map cancellation to `.cancelled` (2 catches) and encoder
        // failures to `.hardwareEncoderUnavailable` (3 throws). The writer
        // back-pressure loop that logged `writerError` moved into
        // `VideoOutputSamplePipeline.waitForCapacity()` (TaptionVideoOutputKit);
        // the renderer must not interpolate a raw writer NSError itself.
        #expect(
            source.components(
                separatedBy: "catch HardwareVideoEncoderError.cancelled"
            ).count - 1 == 2
        )
        #expect(source.contains("diagnostics: logHardwareEncoderFailure(error, encoder: encoder)"))
        #expect(
            source.components(
                separatedBy: "throw SubtitleVideoExportRenderError.hardwareEncoderUnavailable("
            ).count - 1 == 3
        )
        #expect(!source.contains("writerError, privacy: .public"))
        #expect(!source.contains("writerError"))
        #expect(source.contains("try await pipeline.waitForCapacity()"))
    }

    @Test func subtitleAlphaAndFlattenedOutputKeepSeparateCodecContracts() throws {
        let subtitlePlan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mp4,
            widthMode: .custom,
            customWidth: 1280,
            loadedVideoWidth: nil,
            sourceDisplayName: "Clip.mp4",
            fallbackBaseName: "fallback",
            fps: 29.97
        )
        #expect(subtitlePlan.outputFormat == .mov)

        let sdrSource = BurnedSubtitleVideoSourceProfile(
            codec: "H.264",
            bitrate: 8_000_000,
            colorPrimaries: "BT.709",
            transferFunction: "BT.709",
            hdrSummary: "SDR",
            bitDepth: 8,
            chromaSubsampling: "4:2:0",
            pixelFormat: "420v",
            resolutionWidth: 1280,
            resolutionHeight: 720,
            fps: 29.97
        )
        let flattened = BurnedSubtitleVideoEncodingPolicy.outputQuality(
            sourceProfiles: [sdrSource],
            outputFormat: .mp4,
            renderWidth: 1280,
            renderHeight: 720,
            fps: 29.97
        )
        #expect(flattened.codec == .h264)
        #expect(flattened.bitDepth == 8)
        #expect(flattened.colorSpace == .bt709)
    }

    @Test func subtitleMOVUsesHardwareHEVCAlphaAndDecodesUprightWithoutMirroring() async throws {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.alignment = .left
        settings.isBackgroundEnabled = false
        settings.isShadowEnabled = false
        settings.verticalOffset = 0

        let renderWidth = 640
        let renderHeight = SubtitleVideoExportRenderer.overlayRenderHeight(
            settings: settings,
            width: renderWidth
        )
        let plan = SubtitleVideoExportPlan(
            widthMode: .custom,
            outputFormat: .mov,
            renderWidth: renderWidth,
            renderHeight: renderHeight,
            fps: 2,
            duration: 1,
            totalFrames: 2,
            outputFilename: "aiss-prores-orientation-test.mov"
        )

        let render = {
            try await SubtitleVideoExportRenderer.renderSync(
                plan: plan,
                subtitles: [
                    SubtitleSegment(index: 1, start: 0, end: 1, text: "L")
                ],
                settings: settings,
                forceActualRenderInTests: true
            )
        }
        if isSimulator {
            await expectSubtitleHardwareOnlyRejection { _ = try await render() }
            return
        }
        let outputURL = try await render()
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        let asset = AVURLAsset(url: outputURL)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let videoTrack = try #require(videoTracks.first)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        #expect(preferredTransform == .identity)

        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true
        let displayedImage = try await imageGenerator.image(
            at: CMTime(seconds: 0.1, preferredTimescale: 600)
        ).image
        let displayedInk = try #require(overlayInkProfile(of: displayedImage))
        #expect(displayedInk.bottomGlyphEdgeInk > displayedInk.topGlyphEdgeInk)

        let formatDescriptions = try await videoTrack.load(.formatDescriptions)
        let formatDescription = try #require(formatDescriptions.first)
        let codec = CMFormatDescriptionGetMediaSubType(formatDescription)
        #expect(codec == kCMVideoCodecType_HEVC)

        let reader = try AVAssetReader(asset: asset)
        let trackOutput = AVAssetReaderTrackOutput(
            track: videoTrack,
            outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
            ]
        )
        #expect(reader.canAdd(trackOutput))
        reader.add(trackOutput)
        #expect(reader.startReading())

        let sampleBuffer = try #require(trackOutput.copyNextSampleBuffer())
        let pixelBuffer = try #require(CMSampleBufferGetImageBuffer(sampleBuffer))
        let ink = try #require(overlayInkProfile(of: pixelBuffer))
        reader.cancelReading()

        #expect(ink.inkPixels > 0)
        #expect(ink.bottomInk > ink.topInk)
        #expect(ink.leftInk > ink.rightInk)
        #expect(ink.centroidRow > Double(ink.height) / 2)
        #expect(ink.centroidCol < Double(ink.width) / 2)
        #expect(ink.topLeftAlpha == 0)
    }

    @Test func actualAlphaMOVMatchesSharedPlayerRasterAndChangesOnExactFrame() async throws {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.alignment = .left
        settings.isBackgroundEnabled = true
        settings.isShadowEnabled = true
        settings.verticalOffset = 0

        let layoutPlan = SubtitleOverlayLayoutPlan.make(
            settings: settings,
            renderWidth: 640,
            sourceVideoWidth: 640,
            sourceVideoHeight: 360
        )
        let fps = 29.97
        let frameOneTime = FrameClockSync.time(for: 1, fps: fps)
        let frameTwoTime = FrameClockSync.time(for: 2, fps: fps)
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: frameOneTime, text: "PLAYER"),
            SubtitleSegment(index: 2, start: frameOneTime, end: frameTwoTime, text: "EXPORT")
        ]
        let previewCue = SubtitleVideoExportRenderer.renderedCue(
            for: subtitles[0],
            settings: settings
        )
        let previewImage = try SubtitleVideoExportRenderer.makeOverlayImage(
            cue: previewCue,
            width: layoutPlan.renderWidth,
            height: layoutPlan.renderHeight,
            settings: settings,
            referenceHeight: CGFloat(layoutPlan.referenceVideoHeight)
        )
        let previewInk = try #require(overlayInkProfile(of: previewImage))
        let plan = SubtitleVideoExportPlan(
            widthMode: .custom,
            outputFormat: .mov,
            renderWidth: layoutPlan.renderWidth,
            renderHeight: layoutPlan.renderHeight,
            referenceVideoHeight: layoutPlan.referenceVideoHeight,
            fps: fps,
            duration: FrameClockSync.time(for: 3, fps: fps),
            totalFrames: 3,
            outputFilename: "player-export-parity-frame-exact.mov"
        )

        let render = {
            try await SubtitleVideoExportRenderer.renderSync(
                plan: plan,
                subtitles: subtitles,
                settings: settings,
                forceActualRenderInTests: true
            )
        }
        if isSimulator {
            await expectSubtitleHardwareOnlyRejection { _ = try await render() }
            return
        }
        let outputURL = try await render()
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        let asset = AVURLAsset(url: outputURL)
        let videoTrack = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let trackOutput = AVAssetReaderTrackOutput(
            track: videoTrack,
            outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
            ]
        )
        #expect(reader.canAdd(trackOutput))
        reader.add(trackOutput)
        #expect(reader.startReading())

        var sampleTimes: [CMTime] = []
        var firstDecodedInk: OverlayInkProfile?
        while let sampleBuffer = trackOutput.copyNextSampleBuffer() {
            sampleTimes.append(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
            if firstDecodedInk == nil,
               let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
                firstDecodedInk = overlayInkProfile(of: pixelBuffer)
            }
        }
        let decodedInk = try #require(firstDecodedInk)

        #expect(sampleTimes.count >= 3)
        #expect(CMTimeCompare(sampleTimes[0], .zero) == 0)
        #expect(
            FrameClockSync.frame(
                for: CMTimeGetSeconds(sampleTimes[1]),
                fps: fps,
                mode: .nearest
            ) == 1
        )
        #expect(previewInk.width == decodedInk.width)
        #expect(previewInk.height == decodedInk.height)
        #expect(abs(previewInk.centroidRow - decodedInk.centroidRow) <= 2.0)
        #expect(abs(previewInk.centroidCol - decodedInk.centroidCol) <= 2.0)
        #expect(
            abs(Double(previewInk.inkPixels - decodedInk.inkPixels))
                / Double(max(1, previewInk.inkPixels)) < 0.20
        )
        #expect(decodedInk.topLeftAlpha == 0)
    }

    // MARK: - Transparency (alpha-capable codec)

    @Test func subtitleOverlayFormatPromotesMP4ToAlphaCapableMOV() {
        // H.264 (MP4) has no alpha channel, so the always-transparent overlay must
        // be written to the alpha-capable MOV (HEVC-with-alpha) path.
        #expect(SubtitleVideoExportRenderer.alphaCapableOverlayFormat(for: .mp4) == .mov)
        #expect(SubtitleVideoExportRenderer.alphaCapableOverlayFormat(for: .mov) == .mov)
    }

    @Test func subtitleOnlyPlanForcesAlphaCapableFormatEvenWhenMP4Requested() throws {
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: sampleSubtitles,
            settings: .desktopDefault,
            outputFormat: .mp4,
            widthMode: .custom,
            customWidth: 1280,
            loadedVideoWidth: nil,
            sourceDisplayName: "Clip.mp4",
            fallbackBaseName: "fallback",
            fps: 30
        )
        #expect(plan.outputFormat == .mov)
        #expect(plan.outputFilename.hasSuffix(".mov"))
    }

    @Test func subtitleOverlayBitmapHasTransparentBackground() throws {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.isBackgroundEnabled = false
        settings.isShadowEnabled = false
        settings.verticalOffset = 0
        let image = try SubtitleVideoExportRenderer.makeOverlayImage(
            text: "Hello",
            width: 320,
            height: 240,
            settings: settings
        )
        let ink = try #require(overlayInkProfile(of: image))
        // Text actually rendered, and a corner far from the bottom-aligned text is
        // fully transparent (alpha 0) — i.e. the frame background is NOT opaque.
        #expect(ink.inkPixels > 0)
        #expect(ink.topLeftAlpha == 0)
    }

    @Test func subtitleOverlayCanMoveCompletelyOutsideTheVideoFrame() throws {
        for offset in [-720, 720] {
            var settings = SubtitleStyleSettings.desktopDefault
            settings.isBackgroundEnabled = true
            settings.backgroundOpacityPercent = 100
            settings.isShadowEnabled = false
            settings.verticalOffset = offset
            let plan = SubtitleOverlayLayoutPlan.make(
                settings: settings,
                renderWidth: 1280,
                sourceVideoWidth: 1280,
                sourceVideoHeight: 720
            )
            let image = try SubtitleVideoExportRenderer.makeOverlayImage(
                text: "Outside",
                width: plan.renderWidth,
                height: plan.renderHeight,
                settings: settings,
                referenceHeight: CGFloat(plan.referenceVideoHeight)
            )
            let ink = try #require(overlayInkProfile(of: image))

            #expect(ink.inkPixels == 0)
        }
    }

    // MARK: - Orientation (upright, non-mirrored)

    @Test func subtitleOverlayBitmapRendersUprightNotUpsideDown() throws {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.isBackgroundEnabled = false
        settings.verticalOffset = 0
        let image = try SubtitleVideoExportRenderer.makeOverlayImage(
            text: "Taption",
            width: 480,
            height: 360,
            settings: settings
        )
        let ink = try #require(overlayInkProfile(of: image))
        // Subtitles are bottom-aligned. If the pipeline were vertically flipped,
        // the ink would sit in the top half; prove it lands in the bottom half.
        #expect(ink.inkPixels > 0)
        #expect(ink.bottomInk > ink.topInk)
        #expect(ink.centroidRow > Double(ink.height) / 2)
    }

    @Test func subtitleOverlayBitmapRendersLeftAlignedTextOnTheLeftNotMirrored() throws {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.isBackgroundEnabled = false
        settings.verticalOffset = 0
        settings.alignment = .left
        let image = try SubtitleVideoExportRenderer.makeOverlayImage(
            text: "L",
            width: 480,
            height: 360,
            settings: settings
        )
        let ink = try #require(overlayInkProfile(of: image))
        // Left-aligned text hugs the left margin. A horizontal mirror would push
        // the ink into the right half; prove it stays on the left half.
        #expect(ink.inkPixels > 0)
        #expect(ink.leftInk > ink.rightInk)
        #expect(ink.centroidCol < Double(ink.width) / 2)
        #expect(ink.bottomGlyphEdgeInk > ink.topGlyphEdgeInk)
    }

    @Test func clearPixelBufferKeepsImageUprightNonMirroredAndPreservesAlpha() throws {
        let size = 16
        // Source: opaque red only in the visual top-left quadrant, transparent
        // everywhere else. The Quartz bitmap source uses a bottom-left user
        // space, so its upper half maps to the first displayed rows.
        let context = try #require(SubtitleVideoExportRenderBuffers.bitmapContext(width: size, height: size))
        context.clear(CGRect(x: 0, y: 0, width: size, height: size))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: size / 2, width: size / 2, height: size / 2))
        let source = try #require(context.makeImage())

        let attributes = SubtitleVideoExportRenderBuffers.pixelBufferAttributes(width: size, height: size)
        var pool: CVPixelBufferPool?
        #expect(CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool) == kCVReturnSuccess)
        let resolvedPool = try #require(pool)
        let buffer = try #require(SubtitleVideoExportRenderBuffers.makePixelBuffer(from: resolvedPool))
        #expect(SubtitleVideoExportRenderBuffers.clearPixelBuffer(buffer, image: source))

        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let base = try #require(CVPixelBufferGetBaseAddress(buffer))
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        let pointer = base.assumingMemoryBound(to: UInt8.self)
        // 32BGRA memory byte order is B,G,R,A → red at +2, alpha at +3.
        func alpha(row: Int, col: Int) -> UInt8 { pointer[row * bytesPerRow + col * 4 + 3] }
        func red(row: Int, col: Int) -> UInt8 { pointer[row * bytesPerRow + col * 4 + 2] }
        let last = size - 1
        // Video buffers are top-left origin (memory row 0 = top). The visual
        // top-left red must land at buffer (0,0) — upright and non-mirrored.
        #expect(alpha(row: 0, col: 0) > 200)
        #expect(red(row: 0, col: 0) > 200)
        // A vertical flip would move the red to the bottom-left; prove it did not.
        #expect(alpha(row: last, col: 0) < 20)
        // A horizontal mirror would move the red to the top-right; prove it did not.
        #expect(alpha(row: 0, col: last) < 20)
    }

    // MARK: - Avatar decode cache + overlay batch

    @Test func avatarImageCacheDecodesEachTokenOnce() {
        let cache = ExportAvatarImageCache()
        var decodeCalls = 0
        _ = cache.image(for: "speaker-1", decode: { _ in decodeCalls += 1; return nil })
        _ = cache.image(for: "speaker-1", decode: { _ in decodeCalls += 1; return nil })
        _ = cache.image(for: "speaker-2", decode: { _ in decodeCalls += 1; return nil })
        // "speaker-1" decodes once (the second call is a cache hit even though it
        // resolved to nil); "speaker-2" decodes once.
        #expect(decodeCalls == 2)
        #expect(cache.decodedTokenCount == 2)
    }

    @Test func avatarImageCacheReusesTheSameDecodedImage() throws {
        let cache = ExportAvatarImageCache()
        let context = try #require(SubtitleVideoExportRenderBuffers.bitmapContext(width: 4, height: 4))
        let decoded = try #require(context.makeImage())
        var decodeCalls = 0
        let first = cache.image(for: "tok", decode: { _ in decodeCalls += 1; return decoded })
        let second = cache.image(for: "tok", decode: { _ in decodeCalls += 1; return decoded })
        #expect(decodeCalls == 1)
        #expect(first != nil)
        #expect(first.map { ObjectIdentifier($0) } == second.map { ObjectIdentifier($0) })
    }

    @Test func avatarImageCacheEnforcesCountAndBitmapCostLRUBounds() throws {
        let context = try #require(
            SubtitleVideoExportRenderBuffers.bitmapContext(width: 4, height: 4)
        )
        let decoded = try #require(context.makeImage())
        let bitmapCost = decoded.bytesPerRow * decoded.height

        let countBounded = ExportAvatarImageCache(
            maximumEntryCount: 2,
            maximumCostBytes: Int.max
        )
        var countDecodeCalls: [String: Int] = [:]
        func countImage(_ token: String) -> CGImage? {
            countBounded.image(for: token) { key in
                countDecodeCalls[key, default: 0] += 1
                return decoded
            }
        }
        _ = countImage("a")
        _ = countImage("b")
        _ = countImage("a")
        _ = countImage("c")
        _ = countImage("b")
        #expect(countBounded.decodedTokenCount == 2)
        #expect(countDecodeCalls["a"] == 1)
        #expect(countDecodeCalls["b"] == 2)
        #expect(countDecodeCalls["c"] == 1)

        let costBounded = ExportAvatarImageCache(
            maximumEntryCount: 10,
            maximumCostBytes: bitmapCost * 2
        )
        for token in ["one", "two", "three"] {
            _ = costBounded.image(for: token) { _ in decoded }
        }
        #expect(costBounded.decodedTokenCount == 2)
        #expect(costBounded.cachedCostBytes <= bitmapCost * 2)
    }

    @Test func makeOverlayImagesDeduplicatesIdenticalCuesAndMatchesPerCueRasterization() throws {
        let cueHello = SubtitleVideoExportRenderedCue(
            text: "Hello",
            avatarToken: nil,
            avatarCropMode: nil,
            avatarShowsBorder: false,
            speakerColorHex: nil
        )
        let cueHelloAgain = SubtitleVideoExportRenderedCue(
            text: "Hello",
            avatarToken: nil,
            avatarCropMode: nil,
            avatarShowsBorder: false,
            speakerColorHex: nil
        )
        let cueWorld = SubtitleVideoExportRenderedCue(
            text: "World",
            avatarToken: nil,
            avatarCropMode: nil,
            avatarShowsBorder: false,
            speakerColorHex: nil
        )
        let settings = SubtitleStyleSettings.desktopDefault
        let images = SubtitleVideoExportRenderer.makeOverlayImages(
            cues: [cueHello, cueHelloAgain, cueWorld],
            width: 320,
            height: 240,
            settings: settings
        )
        #expect(images.count == 3)
        // Identical render signatures collapse to the same immutable CGImage.
        #expect(cueHello.renderSignature == cueHelloAgain.renderSignature)
        #expect(images[0].map { ObjectIdentifier($0) } == images[1].map { ObjectIdentifier($0) })
        #expect(images[0].map { ObjectIdentifier($0) } != images[2].map { ObjectIdentifier($0) })

        // Batch rasterization equals the per-cue path (same style, same rasterizer):
        // identical dimensions and identical non-transparent pixel counts.
        let perCue = try SubtitleVideoExportRenderer.makeOverlayImage(
            cue: cueWorld,
            width: 320,
            height: 240,
            settings: settings
        )
        let batchWorld = try #require(images[2])
        let batchInk = try #require(overlayInkProfile(of: batchWorld))
        let perCueInk = try #require(overlayInkProfile(of: perCue))
        #expect(batchInk.width == perCueInk.width)
        #expect(batchInk.height == perCueInk.height)
        #expect(batchInk.inkPixels == perCueInk.inkPixels)
    }

    @Test func onDemandOverlayRendererMatchesCanonicalRasterization() throws {
        let cue = SubtitleVideoExportRenderedCue(
            text: "On-demand parity",
            avatarToken: nil,
            avatarCropMode: nil,
            avatarShowsBorder: false,
            speakerColorHex: nil
        )
        let settings = SubtitleStyleSettings.desktopDefault
        let renderer = SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer(
            width: 320,
            height: 240,
            settings: settings
        )

        let onDemand = try #require(renderer.image(for: cue))
        let canonical = try SubtitleVideoExportRenderer.makeOverlayImage(
            cue: cue,
            width: 320,
            height: 240,
            settings: settings
        )
        let onDemandInk = try #require(overlayInkProfile(of: onDemand))
        let canonicalInk = try #require(overlayInkProfile(of: canonical))

        #expect(onDemandInk.width == canonicalInk.width)
        #expect(onDemandInk.height == canonicalInk.height)
        #expect(onDemandInk.inkPixels == canonicalInk.inkPixels)
        #expect(onDemandInk.centroidRow == canonicalInk.centroidRow)
        #expect(onDemandInk.centroidCol == canonicalInk.centroidCol)
    }

    @Test func burnedOverlayTimelineEnforcesLRUCapacity() throws {
        let cueCount = 30
        let renderedCues = (0..<cueCount).map { index in
            SubtitleVideoExportRenderedCue(
                text: "Cue \(index)",
                avatarToken: nil,
                avatarCropMode: nil,
                avatarShowsBorder: false,
                speakerColorHex: nil
            )
        }
        let renderer = SubtitleVideoExportRenderer.OnDemandOverlayImageRenderer(
            width: 160,
            height: 90,
            settings: .desktopDefault
        )
        let timeline = BurnedSubtitleVideoExportRenderer.OverlayTimeline(
            startTimes: (0..<cueCount).map(Double.init),
            endTimes: (0..<cueCount).map { Double($0) + 0.9 },
            signatures: renderedCues.map(\.renderSignature),
            renderedCues: renderedCues,
            renderer: renderer,
            placement: .identity,
            renderSize: CGSize(width: 160, height: 90),
            capacity: 24
        )

        for index in 0..<cueCount {
            _ = try #require(timeline.overlay(at: Double(index) + 0.1))
            #expect(timeline.cachedOverlayCount <= 24)
        }
        #expect(timeline.cachedOverlayCount == 24)
    }

    @MainActor
    @Test func burnedExportExercisesOnDemandTimelineEndToEnd() async throws {
        let sourceURL = try #require(
            Bundle.main.url(forResource: "taption_test_sample", withExtension: "mp4")
        )
        let cueCount = 30
        let subtitles = (0..<cueCount).map { index in
            let start = Double(index) * 0.25
            return SubtitleSegment(
                index: index + 1,
                start: start,
                end: start + 0.22,
                text: "Burned cue \(index)"
            )
        }

        let render = {
            try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
                source: .fileURL(sourceURL),
                subtitles: subtitles,
                settings: .desktopDefault,
                outputFormat: .mp4,
                fallbackBaseName: "burned-lru-test",
                fps: 30
            )
        }
        #if targetEnvironment(simulator)
        await expectBurnedHardwareOnlyRejection { _ = try await render() }
        return
        #else
        let (outputURL, plan) = try await render()
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(outputURL))
        #expect(plan.duration > 7)
        #expect(plan.renderWidth > 0)
        #expect(plan.renderHeight > 0)
        #expect(plan.outputFormat == .mp4)
        #endif
    }

    /// Prove that the reader→burn→required-hardware-encode→mux path keeps
    /// the selected codec, source audio and source duration intact. The simulator
    /// must reject the request before producing an output.
    @MainActor
    @Test func burnedWriterExportUsesSelectedHardwareCodecWithMuxedAudio() async throws {
        let sourceURL = try #require(
            Bundle.main.url(forResource: "taption_test_sample", withExtension: "mp4")
        )
        let subtitles = (0..<8).map { index -> SubtitleSegment in
            let start = Double(index) * 0.9
            return SubtitleSegment(
                index: index + 1,
                start: start,
                end: start + 0.85,
                text: "번인 자막 \(index)"
            )
        }

        let render = {
            try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
                source: .fileURL(sourceURL),
                subtitles: subtitles,
                settings: .desktopDefault,
                outputFormat: .mov,
                fallbackBaseName: "burned-writer-hevc-test",
                fps: 30
            )
        }
        if isSimulator {
            await expectBurnedHardwareOnlyRejection { _ = try await render() }
            return
        }
        let (outputURL, plan) = try await render()
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(outputURL))

        let asset = AVURLAsset(url: outputURL)

        // CFR: output stays frame-locked to the ~7.88 s source.
        let duration = try await asset.load(.duration).seconds
        #expect(duration > 7)

        // The output codec comes from the highest-fidelity contributing source.
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let videoTrack = try #require(videoTracks.first)
        let formatDescription = try #require(try await videoTrack.load(.formatDescriptions).first)
        let codec = CMFormatDescriptionGetMediaSubType(formatDescription)
        #expect(codec == plan.outputCodec.codecType)

        // Source audio is muxed through by the writer path.
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        #expect(audioTracks.count == 1)

        // Dimensions match the display-normalized plan.
        let naturalSize = try await videoTrack.load(.naturalSize)
        #expect(Int(naturalSize.width.rounded()) == plan.renderWidth)
        #expect(Int(naturalSize.height.rounded()) == plan.renderHeight)

        #expect(plan.encodingBackend == "VideoToolbox.hardware")
        #expect(plan.hardwareEncoderUsed)
        #expect(plan.effectiveEncoderID?.isEmpty == false)
        #expect(["CoreImage/Metal", "CoreImage/CPU"].contains(plan.compositorBackend))
        for stage in [
            "decode",
            "subtitle_raster",
            "compositing",
            "pixel_buffer_conversion",
            "audio_copy",
            "encode_submit",
            "encoder_backpressure",
            "writer_backpressure",
            "encode_mux"
        ] {
            #expect(plan.stageTimingsMilliseconds[stage] != nil)
        }
    }

    @MainActor
    @Test func flattenedVideoRendererKeepsVideoAndAudioWithoutRequiringSubtitleCues() async throws {
        let sourceURL = try #require(
            Bundle.main.url(forResource: "taption_test_sample", withExtension: "mp4")
        )
        let render = {
            try await BurnedSubtitleVideoExportRenderer.prepareAndRenderFlattenedVideo(
                source: .fileURL(sourceURL),
                outputFormat: .mp4,
                fallbackBaseName: "transition-package",
                fps: 30
            )
        }
        if isSimulator {
            await expectBurnedHardwareOnlyRejection { _ = try await render() }
            return
        }
        let (outputURL, plan) = try await render()
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(outputURL))
        #expect(plan.outputFilename.hasSuffix("_flattened.mp4"))
        #expect(plan.duration > 7)
        let outputAsset = AVURLAsset(url: outputURL)
        #expect(try await outputAsset.loadTracks(withMediaType: .video).count == 1)
        #expect(try await outputAsset.loadTracks(withMediaType: .audio).count == 1)
    }

    // MARK: - Backpressure wait

    @Test func backpressureWaitStaysAtTheBasePollForShortWaits() {
        let base = HardwareVideoPipelinePolicy.writerBackpressureNanoseconds
        // A wait that has not proven long yet must not add latency: the encoder
        // often frees a slot within a poll or two.
        #expect(BurnedSubtitleVideoExportRenderer.backpressureWaitNanoseconds(idleSpins: 1) == base)
        #expect(BurnedSubtitleVideoExportRenderer.backpressureWaitNanoseconds(idleSpins: 7) == base)
    }

    @Test func backpressureWaitGrowsOnlyAfterAWaitHasAlreadyGoneLong() {
        let base = HardwareVideoPipelinePolicy.writerBackpressureNanoseconds
        let short = BurnedSubtitleVideoExportRenderer.backpressureWaitNanoseconds(idleSpins: 7)
        let medium = BurnedSubtitleVideoExportRenderer.backpressureWaitNanoseconds(idleSpins: 8)
        let long = BurnedSubtitleVideoExportRenderer.backpressureWaitNanoseconds(idleSpins: 64)

        #expect(medium > short)
        #expect(long > medium)
        #expect(short == base)
    }

    @Test func backpressureWaitNeverShrinksAsTheIdleRunGrows() {
        var previous: UInt64 = 0
        for spins in [1, 7, 8, 20, 63, 64, 500, 100_000] {
            let current = BurnedSubtitleVideoExportRenderer
                .backpressureWaitNanoseconds(idleSpins: spins)
            #expect(current >= previous)
            previous = current
        }
    }

    @Test func writerStallCeilingRemainsSixtySeconds() {
        // The spin budget is derived from a fixed 0.1ms poll, so once the wait
        // is adaptive the ceiling has to be enforced against wall clock.
        #expect(BurnedSubtitleVideoExportRenderer.writerStallCeilingSeconds == 60)
    }

    // MARK: - Progress milestones

    @Test func progressMilestonesRecordTheFirstCrossingOfEachPercent() {
        var milestones = BurnedSubtitleVideoExportProgressMilestones()
        // Below the first milestone there is nothing to record: the bar is
        // allowed to read 0% now that the old 2% floor is gone.
        milestones.record(progress: 0.004, elapsedSeconds: 0.5)
        #expect(milestones.millisecondsByMilestone.isEmpty)

        milestones.record(progress: 0.01, elapsedSeconds: 30)
        #expect(milestones.millisecondsByMilestone["p01"] == 30_000)

        // A later frame below an already-recorded milestone must not move it:
        // the value has to stay "when this percent was first shown".
        milestones.record(progress: 0.015, elapsedSeconds: 40)
        #expect(milestones.millisecondsByMilestone["p01"] == 30_000)
        #expect(milestones.millisecondsByMilestone.count == 1)
    }

    @Test func progressMilestonesCatchUpWhenOneFrameJumpsSeveralPercents() {
        var milestones = BurnedSubtitleVideoExportProgressMilestones()
        milestones.record(progress: 0.35, elapsedSeconds: 120)

        // Every skipped milestone shares the frame that crossed it, so the gaps
        // between consecutive keys still read as "time spent on that percent".
        for percent in [1, 2, 10, 20, 30] {
            #expect(
                milestones.millisecondsByMilestone[
                    BurnedSubtitleVideoExportProgressMilestones.key(forPercent: percent)
                ] == 120_000
            )
        }
        #expect(milestones.millisecondsByMilestone["p40"] == nil)
    }

    @Test func progressMilestonesSampleTheStartupWindowAtOnePercentSteps() {
        // A startup stall is the symptom this exists to measure, so the first
        // ten percent get 1% resolution; the rest only needs the curve's shape.
        let percentages = BurnedSubtitleVideoExportProgressMilestones.percentages
        #expect(Array(percentages.prefix(10)) == Array(1...10))
        #expect(Array(percentages.suffix(8)) == [20, 30, 40, 50, 60, 70, 80, 90])
        #expect(percentages == percentages.sorted())
        #expect(Set(percentages).count == percentages.count)
    }

    @Test func progressMilestoneKeysSortChronologically() {
        // The log renders the dictionary in key order, so the keys have to sort
        // in the order the percents were reached.
        let keys = BurnedSubtitleVideoExportProgressMilestones.percentages
            .map(BurnedSubtitleVideoExportProgressMilestones.key(forPercent:))
        #expect(keys == keys.sorted())
        #expect(keys.first == "p01")
        #expect(keys.contains("p10"))
    }

    @Test func progressMilestonesIgnoreNonFiniteInput() {
        var milestones = BurnedSubtitleVideoExportProgressMilestones()
        milestones.record(progress: .nan, elapsedSeconds: 5)
        milestones.record(progress: 0.5, elapsedSeconds: .infinity)
        milestones.record(progress: 0.5, elapsedSeconds: -1)
        #expect(milestones.millisecondsByMilestone.isEmpty)
    }

    @Test func burnedDiagnosticsCarryProgressMilestones() {
        // The field is what carries the curve into the device log, so it must
        // round-trip and must default to empty for the AV1 call site.
        var milestones = BurnedSubtitleVideoExportProgressMilestones()
        milestones.record(progress: 0.02, elapsedSeconds: 31)
        let diagnostics = BurnedSubtitleVideoExportDiagnostics(
            encodingBackend: "VideoToolbox.hardware",
            hardwareEncoderUsed: true,
            effectiveEncoderID: nil,
            prioritizeEncodingSpeedOverQualityApplied: false,
            compositorBackend: "CoreImage/Metal",
            stageTimingsMilliseconds: [:],
            progressMilestonesMilliseconds: milestones.millisecondsByMilestone
        )
        #expect(diagnostics.progressMilestonesMilliseconds["p02"] == 31_000)

        let withoutMilestones = BurnedSubtitleVideoExportDiagnostics(
            encodingBackend: "VideoToolbox.hardware",
            hardwareEncoderUsed: true,
            effectiveEncoderID: nil,
            prioritizeEncodingSpeedOverQualityApplied: false,
            compositorBackend: "CoreImage/Metal",
            stageTimingsMilliseconds: [:]
        )
        #expect(withoutMilestones.progressMilestonesMilliseconds.isEmpty)
    }

}

/// Aggregate non-transparent-pixel profile of a rendered overlay bitmap, used to
/// prove orientation (upright / non-mirrored) and transparency deterministically
/// without a device. The readback context is top-row-first and CoreGraphics image
/// drawing is orientation-preserving, so row 0 is the image's visual top.
private struct OverlayInkProfile {
    let width: Int
    let height: Int
    let inkPixels: Int
    let centroidRow: Double
    let centroidCol: Double
    let topLeftAlpha: UInt8
    let topInk: Int
    let bottomInk: Int
    let leftInk: Int
    let rightInk: Int
    let topGlyphEdgeInk: Int
    let bottomGlyphEdgeInk: Int
}

private func overlayInkProfile(of image: CGImage) -> OverlayInkProfile? {
    let width = image.width
    let height = image.height
    guard width > 0, height > 0 else { return nil }
    let bytesPerRow = width * 4
    var data = [UInt8](repeating: 0, count: bytesPerRow * height)
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    let drawn: Bool = data.withUnsafeMutableBytes { raw in
        guard let context = CGContext(
            data: raw.baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo
        ) else {
            return false
        }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return true
    }
    guard drawn else { return nil }

    var inkPixels = 0
    var sumRow = 0.0
    var sumCol = 0.0
    var topInk = 0
    var bottomInk = 0
    var leftInk = 0
    var rightInk = 0
    var inkByRow = [Int](repeating: 0, count: height)
    for row in 0..<height {
        for col in 0..<width {
            // RGBA readback: alpha is the last byte of each pixel.
            let alpha = data[row * bytesPerRow + col * 4 + 3]
            if alpha > 16 {
                inkPixels += 1
                inkByRow[row] += 1
                sumRow += Double(row)
                sumCol += Double(col)
                if row < height / 2 { topInk += 1 } else { bottomInk += 1 }
                if col < width / 2 { leftInk += 1 } else { rightInk += 1 }
            }
        }
    }
    let glyphEdgeInk = glyphEdgeInkCounts(inkByRow: inkByRow)
    return OverlayInkProfile(
        width: width,
        height: height,
        inkPixels: inkPixels,
        centroidRow: inkPixels > 0 ? sumRow / Double(inkPixels) : 0,
        centroidCol: inkPixels > 0 ? sumCol / Double(inkPixels) : 0,
        topLeftAlpha: data[3],
        topInk: topInk,
        bottomInk: bottomInk,
        leftInk: leftInk,
        rightInk: rightInk,
        topGlyphEdgeInk: glyphEdgeInk.top,
        bottomGlyphEdgeInk: glyphEdgeInk.bottom
    )
}

private func overlayInkProfile(of pixelBuffer: CVPixelBuffer) -> OverlayInkProfile? {
    guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_32BGRA else {
        return nil
    }
    guard CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly) == kCVReturnSuccess else {
        return nil
    }
    defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

    guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
        return nil
    }
    let width = CVPixelBufferGetWidth(pixelBuffer)
    let height = CVPixelBufferGetHeight(pixelBuffer)
    let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
    guard width > 0, height > 0 else { return nil }

    let bytes = baseAddress.assumingMemoryBound(to: UInt8.self)
    var inkPixels = 0
    var sumRow = 0.0
    var sumCol = 0.0
    var topInk = 0
    var bottomInk = 0
    var leftInk = 0
    var rightInk = 0
    var inkByRow = [Int](repeating: 0, count: height)

    for row in 0..<height {
        for col in 0..<width {
            // 32BGRA memory order is B, G, R, A.
            let alpha = bytes[row * bytesPerRow + col * 4 + 3]
            if alpha > 16 {
                inkPixels += 1
                inkByRow[row] += 1
                sumRow += Double(row)
                sumCol += Double(col)
                if row < height / 2 { topInk += 1 } else { bottomInk += 1 }
                if col < width / 2 { leftInk += 1 } else { rightInk += 1 }
            }
        }
    }

    let glyphEdgeInk = glyphEdgeInkCounts(inkByRow: inkByRow)
    return OverlayInkProfile(
        width: width,
        height: height,
        inkPixels: inkPixels,
        centroidRow: inkPixels > 0 ? sumRow / Double(inkPixels) : 0,
        centroidCol: inkPixels > 0 ? sumCol / Double(inkPixels) : 0,
        topLeftAlpha: bytes[3],
        topInk: topInk,
        bottomInk: bottomInk,
        leftInk: leftInk,
        rightInk: rightInk,
        topGlyphEdgeInk: glyphEdgeInk.top,
        bottomGlyphEdgeInk: glyphEdgeInk.bottom
    )
}

private func glyphEdgeInkCounts(inkByRow: [Int]) -> (top: Int, bottom: Int) {
    guard let firstInkRow = inkByRow.firstIndex(where: { $0 > 0 }),
          let lastInkRow = inkByRow.lastIndex(where: { $0 > 0 }) else {
        return (0, 0)
    }
    let glyphHeight = lastInkRow - firstInkRow + 1
    let edgeBandHeight = max(1, glyphHeight / 4)
    let topEnd = min(lastInkRow + 1, firstInkRow + edgeBandHeight)
    let bottomStart = max(firstInkRow, lastInkRow - edgeBandHeight + 1)
    return (
        inkByRow[firstInkRow..<topEnd].reduce(0, +),
        inkByRow[bottomStart...lastInkRow].reduce(0, +)
    )
}
