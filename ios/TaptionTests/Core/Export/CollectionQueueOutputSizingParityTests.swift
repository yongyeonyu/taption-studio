import AVFoundation
import CoreGraphics
import TaptionSubtitlePolicy
import Testing
@testable import Taption

/// SUB018: a subtitle video generated from the caption queue must size its
/// burned glyphs exactly like a direct editor export of the same project.
struct CollectionQueueOutputSizingParityTests {
    private let sourceSize = CGSize(width: 1920, height: 1080)
    /// 13-inch iPad landscape window; the editor's authored 100% width.
    private let windowBounds = CGRect(x: 0, y: 0, width: 1366, height: 1024)

    private var projectStyle: SubtitleStyleSettings {
        var style = SubtitleStyleSettings.desktopDefault
        style.fontSize = 30
        style.lineSpacing = 12
        style.borderWidth = 2
        return style
    }

    private var editorFallbackStyle: SubtitleStyleSettings {
        var style = SubtitleStyleSettings.desktopDefault
        style.fontSize = 64
        return style
    }

    private func child(style: SubtitleStyleSettings?, canvas: VideoCanvasDisplaySettings?)
        -> CollectionCutExportCoordinator.PreparedChild {
        let source = URL(fileURLWithPath: "/tmp/sizing-parity.mov")
        let clip = makeNLESaveClip(id: "sizing", order: 0, sourcePath: source.path,
            startFrame: 0, endFrame: 90, sourceStartFrame: 0, sourceEndFrame: 90,
            sourceMediaFrameCount: 90)
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 3, text: "큐 출력 자막 크기 패리티")
        return CollectionCutExportCoordinator.PreparedChild(id: UUID(), name: "sizing-parity.mov",
            clips: [clip], assets: [AVURLAsset(url: source)], cues: [], subtitles: [subtitle],
            fps: 30, outputFPS: 30, sourceSize: sourceSize, accessURLs: [],
            subtitleStyle: style, videoCanvas: canvas)
    }

    private func fontSize(_ plan: SubtitleVideoExportPlan, style: SubtitleStyleSettings) -> CGFloat {
        SubtitleOverlayPresentationMetrics.renderPlan(
            settings: style,
            containerWidth: CGFloat(plan.renderWidth),
            containerHeight: CGFloat(plan.renderHeight),
            referenceWidth: plan.presentationReferenceWidth
                ?? SubtitleOverlayPresentationMetrics.referenceVideoWidth,
            surface: .subtitleVideo,
            includesSpeakerDecoration: true
        ).fontSize
    }

    @Test func queueOutputPlansTheSameGlyphMetricsAsTheEditorExport() throws {
        let style = projectStyle.normalized
        let canvas = VideoCanvasDisplaySettings.default
        let subtitles = [SubtitleSegment(index: 1, start: 0, end: 3, text: "큐 출력 자막 크기 패리티")]

        // Editor path: ContentViewModel.requestSubtitleVideoExport inputs.
        let editorReference = ContentViewModel.subtitleExportPresentationReferenceWidth(
            sourceSize: sourceSize, canvasSettings: canvas, containerBounds: windowBounds)
        let editorPlan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: subtitles, settings: style, outputFormat: .mov,
            widthMode: .matchLoadedVideo, customWidth: nil,
            loadedVideoWidth: Int(sourceSize.width), loadedVideoHeight: Int(sourceSize.height),
            loadedVideoDuration: 3, canvasSettings: canvas,
            presentationReferenceWidth: editorReference,
            sourceDisplayName: "sizing-parity", fallbackBaseName: "sizing-parity", fps: 30)

        // Queue path: CollectionQueueOutputCoordinator sizing for the same project.
        let sizing = CollectionQueueOutputCoordinator.exportSizing(
            for: [child(style: projectStyle, canvas: canvas)],
            fallbackStyle: editorFallbackStyle, fallbackCanvas: canvas, containerBounds: windowBounds)
        let queuePlan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: subtitles, settings: sizing.style, outputFormat: .mov,
            widthMode: .matchLoadedVideo, customWidth: nil,
            loadedVideoWidth: Int(sizing.renderSize.width), loadedVideoHeight: Int(sizing.renderSize.height),
            loadedVideoDuration: 3,
            canvasSettings: VideoCanvasDisplaySettings(resolutionPreset: .custom, aspectRatioPreset: .custom,
                customWidth: Int(sizing.renderSize.width), customHeight: Int(sizing.renderSize.height),
                customAspectWidth: Int(sizing.renderSize.width), customAspectHeight: Int(sizing.renderSize.height)),
            presentationReferenceWidth: sizing.presentationReferenceWidth,
            sourceDisplayName: "sizing-parity", fallbackBaseName: "sizing-parity", fps: 30)

        #expect(sizing.usesProjectStyle)
        #expect(sizing.style == style)
        #expect(queuePlan.renderWidth == editorPlan.renderWidth)
        #expect(queuePlan.renderHeight == editorPlan.renderHeight)
        #expect(queuePlan.presentationReferenceWidth == editorPlan.presentationReferenceWidth)
        #expect(editorPlan.presentationReferenceWidth == 1366)
        let editorFont = fontSize(editorPlan, style: style)
        let queueFont = fontSize(queuePlan, style: sizing.style)
        #expect(editorFont == queueFont)
        #expect(editorFont > 0)

        // The pre-SUB018 queue plan (no presentation reference, editor fallback
        // style) renders against the 3840 px canonical width and is far smaller.
        let legacyPlan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: subtitles, settings: style, outputFormat: .mov,
            widthMode: .matchLoadedVideo, customWidth: nil,
            loadedVideoWidth: Int(sourceSize.width), loadedVideoHeight: Int(sourceSize.height),
            loadedVideoDuration: 3, canvasSettings: canvas,
            sourceDisplayName: "sizing-parity", fallbackBaseName: "sizing-parity", fps: 30)
        let legacyFont = fontSize(legacyPlan, style: style)
        #expect(legacyFont < editorFont)
        #expect(editorFont / legacyFont > 2)
    }

    @Test func queueSizingPrefersTheProjectSavedStyleAndCanvasOverTheEditorValues() {
        var projectCanvas = VideoCanvasDisplaySettings.default
        projectCanvas.resolutionPreset = .custom
        projectCanvas.aspectRatioPreset = .custom
        projectCanvas.customWidth = 1280
        projectCanvas.customHeight = 720
        projectCanvas.customAspectWidth = 16
        projectCanvas.customAspectHeight = 9
        let sizing = CollectionQueueOutputCoordinator.exportSizing(
            for: [child(style: projectStyle, canvas: projectCanvas)],
            fallbackStyle: editorFallbackStyle, fallbackCanvas: .default, containerBounds: windowBounds)
        #expect(sizing.usesProjectStyle)
        #expect(sizing.usesProjectCanvas)
        #expect(sizing.style.fontSize == 30)
        #expect(sizing.canvas == projectCanvas)
        #expect(sizing.renderSize == projectCanvas.canvasSize(sourceSize: sourceSize))
        #expect(sizing.presentationReferenceWidth == ContentViewModel.subtitleExportPresentationReferenceWidth(
            sourceSize: sourceSize, canvasSettings: projectCanvas, containerBounds: windowBounds))
    }

    @Test func queueSizingFallsBackToTheEditorDefaultsWhenTheSnapshotHasNoSavedStyle() {
        let sizing = CollectionQueueOutputCoordinator.exportSizing(
            for: [child(style: nil, canvas: nil)],
            fallbackStyle: editorFallbackStyle, fallbackCanvas: .default, containerBounds: windowBounds)
        #expect(!sizing.usesProjectStyle)
        #expect(!sizing.usesProjectCanvas)
        #expect(sizing.style == editorFallbackStyle.normalized)
        #expect(sizing.canvas == .default)
        #expect(sizing.presentationReferenceWidth == 1366)

        // Without a resolvable window the renderer keeps its canonical reference.
        let headless = CollectionQueueOutputCoordinator.exportSizing(
            for: [child(style: nil, canvas: nil)],
            fallbackStyle: editorFallbackStyle, fallbackCanvas: .default, containerBounds: nil)
        #expect(headless.presentationReferenceWidth == nil)
    }
}
