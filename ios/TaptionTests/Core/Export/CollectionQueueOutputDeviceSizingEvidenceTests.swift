import AVFoundation
import CoreGraphics
import TaptionSubtitlePolicy
import Testing
@testable import Taption

/// SUB018 follow-up (2026-10-18 physical iPad evidence). Inputs are the exact
/// values read back from the device: project `DJI_20260619142342_0075_D`
/// (3840×2160 @ 59.94, saved style fontSize 40 / Apple SD Gothic Neo bold /
/// lineSpacing 10 / background on / border 0, canvas preset `source`) and the
/// `caption_queue_output_sizing` row of build 344 (render 3840×2160,
/// presentation_reference_width 1366). The suite measures the rasterized ink,
/// not only the plan arithmetic, and includes a discriminating case.
struct CollectionQueueOutputDeviceSizingEvidenceTests {
    private let sourceSize = CGSize(width: 3840, height: 2160)
    private let sourceFPS = 60000.0 / 1001.0
    /// iPad Pro 12.9 landscape window (the device log's 1366 reference).
    private let iPadWindow = CGRect(x: 0, y: 0, width: 1366, height: 1024)
    /// Discriminating container: an iPhone landscape window.
    private let iPhoneWindow = CGRect(x: 0, y: 0, width: 852, height: 393)

    private var deviceStyle: SubtitleStyleSettings {
        var style = SubtitleStyleSettings.desktopDefault
        style.fontFamily = "Apple SD Gothic Neo"
        style.fontSize = 40
        style.isBold = true
        style.lineSpacing = 10
        style.borderWidth = 0
        style.isShadowEnabled = false
        style.isBackgroundEnabled = true
        style.backgroundOpacityPercent = 50
        style.backgroundCornerRadius = 10
        style.backgroundMargin = 10
        style.backgroundWidthMode = .manual
        style.backgroundWidth = 0
        style.alignment = .center
        style.verticalOffset = 0
        return style.normalized
    }

    private var deviceSubtitle: SubtitleSegment {
        SubtitleSegment(index: 2, start: 18.13, end: 19.42, text: "안녕하세요 소설가 윤모시입니다")
    }

    private func child(style: SubtitleStyleSettings?, canvas: VideoCanvasDisplaySettings?)
        -> CollectionCutExportCoordinator.PreparedChild {
        let source = URL(fileURLWithPath: "/tmp/DJI_20260619142342_0075_D.MP4")
        let clip = makeNLESaveClip(id: "0075", order: 0, sourcePath: source.path,
            startFrame: 0, endFrame: 2077, sourceStartFrame: 0, sourceEndFrame: 2077,
            sourceMediaFrameCount: 2077)
        return CollectionCutExportCoordinator.PreparedChild(id: UUID(), name: "DJI_20260619142342_0075_D.MP4",
            clips: [clip], assets: [AVURLAsset(url: source)], cues: [], subtitles: [deviceSubtitle],
            fps: sourceFPS, outputFPS: sourceFPS, sourceSize: sourceSize, accessURLs: [],
            subtitleStyle: style, videoCanvas: canvas)
    }

    private func editorPlan(window: CGRect?) throws -> SubtitleVideoExportPlan {
        let canvas = VideoCanvasDisplaySettings.default
        let reference = window.flatMap {
            ContentViewModel.subtitleExportPresentationReferenceWidth(
                sourceSize: sourceSize, canvasSettings: canvas, containerBounds: $0)
        }
        return try SubtitleVideoExportRenderer.makePlan(
            subtitles: [deviceSubtitle], settings: deviceStyle, outputFormat: .mov,
            widthMode: .matchLoadedVideo, customWidth: nil,
            loadedVideoWidth: Int(sourceSize.width), loadedVideoHeight: Int(sourceSize.height),
            loadedVideoDuration: 34.65, canvasSettings: canvas,
            presentationReferenceWidth: reference,
            sourceDisplayName: "DJI_20260619142342_0075_D", fallbackBaseName: "DJI_20260619142342_0075_D",
            fps: sourceFPS)
    }

    private func queuePlan(window: CGRect?) throws -> (SubtitleVideoExportPlan, CollectionQueueOutputCoordinator.ExportSizing) {
        var homeStyle = SubtitleStyleSettings.desktopDefault
        homeStyle.fontSize = 64
        let sizing = CollectionQueueOutputCoordinator.exportSizing(
            for: [child(style: deviceStyle, canvas: .default)],
            fallbackStyle: homeStyle, fallbackCanvas: .default, containerBounds: window)
        let size = sizing.renderSize
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: [deviceSubtitle], settings: sizing.style, outputFormat: .mov,
            widthMode: .matchLoadedVideo, customWidth: nil,
            loadedVideoWidth: Int(size.width), loadedVideoHeight: Int(size.height),
            loadedVideoDuration: 34.65,
            canvasSettings: VideoCanvasDisplaySettings(resolutionPreset: .custom, aspectRatioPreset: .custom,
                customWidth: Int(size.width), customHeight: Int(size.height),
                customAspectWidth: Int(size.width), customAspectHeight: Int(size.height)),
            presentationReferenceWidth: sizing.presentationReferenceWidth,
            sourceDisplayName: "DJI_20260619142342_0075_D", fallbackBaseName: "DJI_20260619142342_0075_D",
            fps: sourceFPS)
        return (plan, sizing)
    }

    private func fontSize(_ plan: SubtitleVideoExportPlan) -> CGFloat {
        SubtitleOverlayPresentationMetrics.renderPlan(
            settings: deviceStyle,
            containerWidth: CGFloat(plan.renderWidth), containerHeight: CGFloat(plan.renderHeight),
            referenceWidth: plan.presentationReferenceWidth ?? SubtitleOverlayPresentationMetrics.referenceVideoWidth,
            surface: .subtitleVideo, includesSpeakerDecoration: true
        ).fontSize
    }

    private func overlay(_ plan: SubtitleVideoExportPlan) throws -> CGImage {
        try SubtitleVideoExportRenderer.makeOverlayFrame(
            cue: SubtitleVideoExportRenderer.renderedCue(for: deviceSubtitle, settings: deviceStyle,
                projectFrame: 1087, fps: sourceFPS),
            width: plan.renderWidth, height: plan.renderHeight, settings: deviceStyle,
            referenceHeight: CGFloat(plan.referenceVideoHeight),
            presentationReferenceWidth: plan.presentationReferenceWidth
        ).image
    }

    // MARK: Plan parity with the device numbers

    @Test func devicePlanMatchesTheBuild344SizingLogAndTheEditorPlan() throws {
        let editor = try editorPlan(window: iPadWindow)
        let (queue, sizing) = try queuePlan(window: iPadWindow)

        // Build 344 `caption_queue_output_sizing`: 3840×2160, reference 1366, font 40, project style.
        #expect(sizing.usesProjectStyle && sizing.usesProjectCanvas)
        #expect(sizing.style.fontSize == 40)
        #expect(queue.renderWidth == 3840 && queue.renderHeight == 2160)
        #expect(queue.presentationReferenceWidth == 1366)
        #expect(queue.renderWidth == editor.renderWidth && queue.renderHeight == editor.renderHeight)
        #expect(queue.presentationReferenceWidth == editor.presentationReferenceWidth)
        #expect(queue.fps == editor.fps)
        #expect(queue.outputFormat == editor.outputFormat)

        // 40 pt authored at 1366 pt → 40 × 3840 / 1366 = 112.4 → 112 px in the 4K frame.
        let queueFont = fontSize(queue)
        #expect(queueFont == fontSize(editor))
        #expect(abs(queueFont - 112) <= 1)

        // Pre-SUB018 queue (canonical 3840 reference): 40 px, the ~1/2.8 glyph the owner saw.
        let legacy = try editorPlan(window: nil)
        #expect(legacy.presentationReferenceWidth == nil)
        #expect(fontSize(legacy) == 40)
        #expect(abs(queueFont / fontSize(legacy) - 3840.0 / 1366.0) < 0.05)
    }

    // MARK: Rasterized evidence (shares no arithmetic with the plan)

    @Test func rasterizedQueueOverlayInkEqualsTheEditorOverlayAndDwarfsTheLegacyRaster() throws {
        let editor = try overlay(editorPlan(window: iPadWindow))
        let queue = try overlay(queuePlan(window: iPadWindow).0)
        let legacy = try overlay(editorPlan(window: nil))

        #expect(editor.width == queue.width && editor.height == queue.height)
        let editorData = try #require(editor.dataProvider?.data) as Data
        let queueData = try #require(queue.dataProvider?.data) as Data
        #expect(editorData == queueData)

        let queueInk = try inkBounds(of: queue)
        let legacyInk = try inkBounds(of: legacy)
        // The background box (text + margins) scales with the glyphs: expect ≈2.8×.
        let ratio = queueInk.height / legacyInk.height
        #expect(ratio > 2.3 && ratio < 3.3, "ink ratio \(ratio): queue \(queueInk) vs legacy \(legacyInk)")
        // Discriminating case: an iPhone-sized window must produce a different
        // raster, so the comparison above cannot pass by rendering a constant.
        let phoneInk = try inkBounds(of: overlay(queuePlan(window: iPhoneWindow).0))
        #expect(phoneInk.height > queueInk.height * 1.3, "phone \(phoneInk) vs iPad \(queueInk)")
    }

    // MARK: Window-bounds resolution while the app is not foreground-active

    @Test func windowBoundsResolutionPrefersActiveThenOtherScenesThenLastKnown() {
        let active = CGRect(x: 0, y: 0, width: 1366, height: 1024)
        let inactive = CGRect(x: 0, y: 0, width: 1194, height: 834)
        let remembered = CGRect(x: 0, y: 0, width: 1032, height: 1376)
        #expect(ContentViewModel.subtitleExportWindowBounds(
            activeSceneBounds: active, otherSceneBounds: [inactive], lastKnown: remembered) == active)
        #expect(ContentViewModel.subtitleExportWindowBounds(
            activeSceneBounds: nil, otherSceneBounds: [.zero, inactive], lastKnown: remembered) == inactive)
        #expect(ContentViewModel.subtitleExportWindowBounds(
            activeSceneBounds: .zero, otherSceneBounds: [], lastKnown: remembered) == remembered)
        #expect(ContentViewModel.subtitleExportWindowBounds(
            activeSceneBounds: nil, otherSceneBounds: [], lastKnown: nil) == nil)
    }

    @Test func queueSizingWithoutAnyWindowStillFallsBackToTheCanonicalReference() throws {
        let (plan, sizing) = try queuePlan(window: nil)
        #expect(sizing.presentationReferenceWidth == nil)
        #expect(fontSize(plan) == 40)
    }

    // MARK: Raster measurement

    private func inkBounds(of image: CGImage) throws -> CGRect {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var data = [UInt8](repeating: 0, count: bytesPerRow * height)
        let drew = data.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: bytesPerRow, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            context.clear(CGRect(x: 0, y: 0, width: width, height: height))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drew else { throw CocoaError(.fileReadUnknown) }
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            let row = y * bytesPerRow
            for x in 0..<width where data[row + x * 4 + 3] > 16 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { throw CocoaError(.fileReadCorruptFile) }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}
