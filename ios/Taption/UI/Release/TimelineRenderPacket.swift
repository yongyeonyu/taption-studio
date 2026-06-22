import CoreGraphics
import Foundation
import SwiftUI
import UIKit

typealias TimelineRenderBackend = TimelineRenderPerformanceTuning.TimelineRenderBackend

struct TimelineRenderColor: Equatable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat
    let alpha: CGFloat

    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(_ color: Color) {
        let uiColor = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        if uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            self.init(red: red, green: green, blue: blue, alpha: alpha)
        } else {
            self.init(red: 1, green: 1, blue: 1, alpha: 1)
        }
    }

    var cgColor: CGColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha).cgColor
    }

    var simd: SIMD4<Float> {
        SIMD4(Float(red), Float(green), Float(blue), Float(alpha))
    }
}

struct TimelineRenderSegmentPrimitive: Identifiable, Equatable {
    let id: UUID
    let segmentID: UUID
    let startFrame: Int
    let endFrame: Int
    let rect: CGRect
    let isGap: Bool
    let fill: TimelineRenderColor
    let stroke: TimelineRenderColor
    let lineWidth: CGFloat
    let usesDashedStroke: Bool
}

struct TimelineRenderPlayheadPrimitive: Equatable {
    let frame: Int
    let contentX: CGFloat
    let viewportX: CGFloat
    let isVisible: Bool
}

struct TimelineRenderMetrics: Equatable {
    let visibleSegmentCount: Int
    let swiftUIOverlayNodeEstimate: Int
    let displayHz: Int
}

struct TimelineRenderPacket: Equatable {
    let backend: TimelineRenderBackend
    let interactionMode: TimelineInteractionMode
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let currentFrame: Int
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let restoredLastEditedSubtitleID: UUID?
    let segments: [TimelineRenderSegmentPrimitive]
    let playhead: TimelineRenderPlayheadPrimitive
    let metrics: TimelineRenderMetrics

    static func make(
        backend: TimelineRenderBackend,
        interactionMode: TimelineInteractionMode,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        currentFrame: Int,
        fps: Double,
        renderBlocks: [SegmentTimelineRenderBlock],
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        restoredLastEditedSubtitleID: UUID?,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette,
        displayHz: Int
    ) -> TimelineRenderPacket {
        let safeTotalFrames = max(1, totalFrames)
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let primitives = renderBlocks.map { block in
            let style = SegmentTimelineChromeStyleResolver.resolve(
                segment: block.segment,
                activeSubtitleID: activeSubtitleID,
                selectedSubtitleID: selectedSubtitleID,
                editingSubtitleID: editingSubtitleID,
                restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
                overlappingSubtitleIDs: overlappingSubtitleIDs,
                boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
                longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
                mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
                palette: palette
            )
            let startFrame = FrameClockSync.frame(for: block.segment.start, fps: normalizedFPS)
            let endFrame = max(startFrame + 1, FrameClockSync.frame(for: block.segment.end, fps: normalizedFPS))
            return TimelineRenderSegmentPrimitive(
                id: block.id,
                segmentID: block.segment.id,
                startFrame: startFrame,
                endFrame: endFrame,
                rect: block.rect,
                isGap: block.segment.isGap,
                fill: TimelineRenderColor(style.fill),
                stroke: TimelineRenderColor(style.stroke),
                lineWidth: style.lineWidth,
                usesDashedStroke: style.usesDashedStroke
            )
        }
        return TimelineRenderPacket(
            backend: backend,
            interactionMode: interactionMode,
            layout: layout,
            totalFrames: safeTotalFrames,
            currentFrame: FrameClockSync.clampedFrame(currentFrame, totalFrames: safeTotalFrames),
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
            segments: primitives,
            playhead: TimelineRenderPlayheadPrimitive(
                frame: currentFrame,
                contentX: layout.playheadContentX,
                viewportX: layout.playheadScreenX,
                isVisible: layout.isPlayheadVisible
            ),
            metrics: TimelineRenderMetrics(
                visibleSegmentCount: primitives.count,
                swiftUIOverlayNodeEstimate: primitives.count * 4,
                displayHz: displayHz
            )
        )
    }
}

protocol TimelineRenderableSurface {
    static var supportedBackend: TimelineRenderBackend { get }
}
