import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import Testing
@testable import Taption

struct SubtitleVideoExportRendererTests {
    private let sampleSubtitles = [
        SubtitleSegment(index: 1, start: 0.0, end: 1.2, text: "Hello"),
        SubtitleSegment(index: 2, start: 1.4, end: 2.1, text: "World")
    ]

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
        #expect(plan.outputFormat == .mp4)
        #expect(plan.renderWidth == 1536)
        #expect(plan.outputFilename == "manual_width_자막.mp4")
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
            sourceDisplayName: "Interview.MP4",
            fallbackBaseName: "fallback",
            fps: 30
        )

        #expect(
            plan.renderHeight
                == SubtitleVideoExportRenderer.overlayRenderHeight(
                    settings: settings,
                    width: plan.renderWidth
                )
        )
    }

    @Test func renderedCueIncludesSpeakerAvatarPresetForExport() {
        let avatarToken = SpeakerAvatarCatalog.builtInToken(for: "female_06_wide")
        var settings = SubtitleStyleSettings.desktopDefault
        settings.speakerS2Prefix = "Guest"
        settings.speakerS2Image = avatarToken
        settings.speakerS2AvatarCropMode = .original
        settings.speakerS2AvatarShowsBorder = false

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
        #expect(cue.avatarCropMode == .original)
        #expect(cue.avatarShowsBorder == false)
        #expect(cue.speakerColorHex == "#75C76B")
        #expect(cue.renderSignature.contains(avatarToken))
    }

    @Test func renderedCuePreservesLineSpeakerDecorationsForExportAlignment() {
        let firstAvatar = SpeakerAvatarCatalog.builtInToken(for: "male_01_square")
        let secondAvatar = SpeakerAvatarCatalog.builtInToken(for: "female_01_square")
        var settings = SubtitleStyleSettings.desktopDefault
        settings.iconAlignmentMode = .longestLine
        settings.speakerS1Prefix = "A:"
        settings.speakerS2Prefix = "B:"
        settings.speakerS1Image = firstAvatar
        settings.speakerS2Image = secondAvatar
        let segment = SubtitleSegment(
            index: 4,
            start: 0,
            end: 1,
            text: "Short\nA much longer subtitle line",
            speaker: "00",
            speakerLineAssignments: ["00", "01"]
        )

        let cue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)

        #expect(cue.text == "A: Short\nB: A much longer subtitle line")
        #expect(cue.lines.count == 2)
        #expect(cue.lines[0].avatarToken == firstAvatar)
        #expect(cue.lines[0].speakerColorHex == "#579DFF")
        #expect(cue.lines[1].avatarToken == secondAvatar)
        #expect(cue.lines[1].speakerColorHex == "#75C76B")
        #expect(cue.renderSignature.contains("longer subtitle line"))
    }

    @Test func burnedOverlayFrameUsesSubtitleStripHeightNearBottom() {
        let settings = SubtitleStyleSettings.desktopDefault
        let frame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: 1920,
            renderHeight: 1080,
            settings: settings
        )
        let expectedInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: 1920,
            containerHeight: 1080
        )

        #expect(frame.width == 1920)
        #expect(
            Int(frame.height.rounded())
                == SubtitleVideoExportRenderer.overlayRenderHeight(
                    settings: settings,
                    width: 1920
                )
        )
        #expect(Int(frame.minY.rounded()) == 1080 - Int(frame.height.rounded()) - Int(expectedInset.rounded()))
        #expect(frame.maxY < 1080)
    }

    @Test func burnedOverlayFramePreservesBottomInsetWhenStripWouldOverflow() {
        var settings = SubtitleStyleSettings.desktopDefault
        settings.fontSize = 96
        let renderHeight: CGFloat = 120
        let frame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: 1920,
            renderHeight: Int(renderHeight),
            settings: settings
        )
        let expectedInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: 1920,
            containerHeight: renderHeight
        )
        let expectedMaxY = renderHeight - expectedInset

        #expect(frame.minY >= 0)
        #expect(frame.height <= expectedMaxY)
        #expect(abs(frame.maxY - expectedMaxY) <= 0.5)
    }

    @Test func burnedOverlayFrameScalesSubtitleStripWithRenderHeight() {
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

        #expect(tallerFrame.height > standardHeightFrame.height)
        #expect(tallerFrame.maxY < 1440)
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

    @Test func burnedExportProgressStreamKeepsVisibleProgressWithinCompletionHeadroom() {
        #expect(
            BurnedSubtitleVideoExportRenderer.streamedProgressValue(rawProgress: 0) == 0.01
        )
        #expect(
            BurnedSubtitleVideoExportRenderer.streamedProgressValue(rawProgress: 0.5) == 0.5
        )
        #expect(
            BurnedSubtitleVideoExportRenderer.streamedProgressValue(rawProgress: 1) == 0.98
        )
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

        let outputURL = try await SubtitleVideoExportRenderer.renderSync(
            plan: plan,
            subtitles: [
                SubtitleSegment(index: 1, start: 0, end: 1, text: "Actual render")
            ],
            settings: settings,
            forceActualRenderInTests: true
        )
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        let attributes = try FileManager.default.attributesOfItem(atPath: outputURL.path)
        let size = try #require(attributes[.size] as? NSNumber)
        #expect(size.intValue > 2)
    }
}
