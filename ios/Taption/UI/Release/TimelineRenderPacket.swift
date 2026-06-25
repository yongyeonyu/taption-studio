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
    let isActive: Bool
    let isSelected: Bool
    let isEditing: Bool
    let isRestoredLastEdited: Bool
    let isOverlapping: Bool
    let isBoundaryDragAdjusted: Bool
    let isLongPressSelected: Bool
    let isMergePreviewCandidate: Bool
}

enum TimelineRenderPrimitiveRole: String, Equatable, Hashable {
    case playheadLine
    case playheadTail
    case playheadHandle
    case waveformBaseline
    case waveformColumn
    case vadSilenceFill
    case vadSpeechFill
    case vadSpeechStroke
    case rulerFrameTick
    case rulerSecondTick
    case snapFeedbackGuide
    case insertionCursor
    case inputCoalescedPreviewGuide
    case inputPredictedPreviewGuide
    case boundaryDragPreviewStroke
    case mergePreviewStroke
    case boundaryArrowFill
    case boundaryArrowStroke
    case diamondGuide
    case diamondFill
    case diamondStroke
    case diamondMark
    case globalCanvasBackground
    case globalCanvasMarkerBackground
    case globalCanvasSilenceLane
    case globalCanvasSubtitleLane
    case globalCanvasDivider
    case globalCanvasSilenceSegment
    case globalCanvasSubtitleSegment
    case globalCanvasSegmentStroke
    case globalCanvasRestoredMarker
    case globalCanvasViewportStroke
    case globalCanvasPlayhead

    var drawsAboveSegments: Bool {
        switch self {
        case .snapFeedbackGuide,
             .insertionCursor,
             .inputCoalescedPreviewGuide,
             .inputPredictedPreviewGuide,
             .boundaryDragPreviewStroke,
             .mergePreviewStroke:
            return true
        default:
            return false
        }
    }
}

struct TimelineRenderRectPrimitive: Equatable {
    let role: TimelineRenderPrimitiveRole
    let rect: CGRect
    let fill: TimelineRenderColor
}

struct TimelineRenderPolygonPrimitive: Equatable {
    let role: TimelineRenderPrimitiveRole
    let points: [CGPoint]
    let fill: TimelineRenderColor
}

struct TimelineRenderPlayheadPrimitive: Equatable {
    let frame: Int
    let contentX: CGFloat
    let viewportX: CGFloat
    let isVisible: Bool
    let rects: [TimelineRenderRectPrimitive]
}

enum TimelineBoundaryHandleInputKind: String, Equatable {
    case diamond
    case arrow
}

struct TimelineBoundaryHandleInputTarget: Equatable {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let kind: TimelineBoundaryHandleInputKind
    let initialBehavior: SubtitleBoundaryDragBehavior
    let allowsMovingMode: Bool
    let originX: CGFloat
    let rect: CGRect

    init(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        kind: TimelineBoundaryHandleInputKind,
        initialBehavior: SubtitleBoundaryDragBehavior,
        allowsMovingMode: Bool,
        originX: CGFloat? = nil,
        rect: CGRect
    ) {
        self.segmentID = segmentID
        self.edge = edge
        self.kind = kind
        self.initialBehavior = initialBehavior
        self.allowsMovingMode = allowsMovingMode
        self.originX = originX ?? rect.midX
        self.rect = rect
    }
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
    let rectPrimitives: [TimelineRenderRectPrimitive]
    let polygonPrimitives: [TimelineRenderPolygonPrimitive]
    let segments: [TimelineRenderSegmentPrimitive]
    let boundaryInputTargets: [TimelineBoundaryHandleInputTarget]
    let playhead: TimelineRenderPlayheadPrimitive
    let metrics: TimelineRenderMetrics
    let staticGeometryFingerprint: Int

    static func make(
        backend: TimelineRenderBackend,
        interactionMode: TimelineInteractionMode,
        layout: TimelineViewportLayout,
        surfaceHeight: CGFloat = 1,
        playheadLineEndY: CGFloat? = nil,
        playheadHandleRect: CGRect? = nil,
        playheadVisualState: PlayheadVisualState = .normal,
        isPlayheadSnapped: Bool = false,
        whiteModeEnabled: Bool = false,
        rectPrimitives: [TimelineRenderRectPrimitive] = [],
        polygonPrimitives: [TimelineRenderPolygonPrimitive] = [],
        boundaryInputTargets: [TimelineBoundaryHandleInputTarget] = [],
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
        displayHz: Int,
        segmentPrimitiveCache: TimelineRenderPacketSegmentPrimitiveCache? = nil
    ) -> TimelineRenderPacket {
        let safeTotalFrames = max(1, totalFrames)
        let safeSurfaceHeight = max(1, surfaceHeight)
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let primitives = segmentPrimitiveCache?.primitives(
            renderBlocks: renderBlocks,
            normalizedFPS: normalizedFPS,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: palette
        ) ?? TimelineRenderPacketSegmentPrimitiveCache.makePrimitives(
            renderBlocks: renderBlocks,
            normalizedFPS: normalizedFPS,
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
        let clampedCurrentFrame = FrameClockSync.clampedFrame(currentFrame, totalFrames: safeTotalFrames)
        let playheadRects = Self.playheadRectPrimitives(
            isVisible: layout.isPlayheadVisible,
            contentX: layout.playheadContentX,
            surfaceHeight: safeSurfaceHeight,
            lineEndY: playheadLineEndY,
            handleRect: playheadHandleRect,
            visualState: playheadVisualState,
            isSnapped: isPlayheadSnapped,
            whiteModeEnabled: whiteModeEnabled
        )
        let metalPreviewStrokePrimitives = TimelineRenderPerformanceTuning.usesMetalSubtitleSegmentPrimitives(for: backend)
            ? Self.metalPreviewStrokeRectPrimitives(for: primitives)
            : []
        let finalRectPrimitives = rectPrimitives + metalPreviewStrokePrimitives
        let staticGeometryFingerprint = Self.staticGeometryFingerprint(
            rectPrimitives: finalRectPrimitives,
            polygonPrimitives: polygonPrimitives,
            segments: primitives
        )
        return TimelineRenderPacket(
            backend: backend,
            interactionMode: interactionMode,
            layout: layout,
            totalFrames: safeTotalFrames,
            currentFrame: clampedCurrentFrame,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
            rectPrimitives: finalRectPrimitives,
            polygonPrimitives: polygonPrimitives,
            segments: primitives,
            boundaryInputTargets: boundaryInputTargets,
            playhead: TimelineRenderPlayheadPrimitive(
                frame: clampedCurrentFrame,
                contentX: layout.playheadContentX,
                viewportX: layout.playheadScreenX,
                isVisible: layout.isPlayheadVisible,
                rects: playheadRects
            ),
            metrics: TimelineRenderMetrics(
                visibleSegmentCount: primitives.count,
                swiftUIOverlayNodeEstimate: TimelineRenderPerformanceTuning.swiftUIOverlayNodeEstimate(
                    backend: backend,
                    visibleSegmentCount: primitives.count
                ),
                displayHz: displayHz
            ),
            staticGeometryFingerprint: staticGeometryFingerprint
        )
    }

    private static func staticGeometryFingerprint(
        rectPrimitives: [TimelineRenderRectPrimitive],
        polygonPrimitives: [TimelineRenderPolygonPrimitive],
        segments: [TimelineRenderSegmentPrimitive]
    ) -> Int {
        var hasher = Hasher()
        hasher.combine(rectPrimitives.count)
        for primitive in rectPrimitives {
            hasher.combine(primitive.role)
            combine(primitive.rect, into: &hasher)
            combine(primitive.fill, into: &hasher)
        }
        hasher.combine(polygonPrimitives.count)
        for primitive in polygonPrimitives {
            hasher.combine(primitive.role)
            hasher.combine(primitive.points.count)
            for point in primitive.points {
                hasher.combine(point.x)
                hasher.combine(point.y)
            }
            combine(primitive.fill, into: &hasher)
        }
        hasher.combine(segments.count)
        for segment in segments {
            combine(segment.rect, into: &hasher)
            combine(segment.fill, into: &hasher)
            combine(segment.stroke, into: &hasher)
            hasher.combine(segment.lineWidth)
            hasher.combine(segment.usesDashedStroke)
        }
        return hasher.finalize()
    }

    private static func combine(_ rect: CGRect, into hasher: inout Hasher) {
        hasher.combine(rect.minX)
        hasher.combine(rect.minY)
        hasher.combine(rect.width)
        hasher.combine(rect.height)
    }

    private static func combine(_ color: TimelineRenderColor, into hasher: inout Hasher) {
        hasher.combine(color.red)
        hasher.combine(color.green)
        hasher.combine(color.blue)
        hasher.combine(color.alpha)
    }

    private static func metalPreviewStrokeRectPrimitives(
        for segments: [TimelineRenderSegmentPrimitive]
    ) -> [TimelineRenderRectPrimitive] {
        var rects: [TimelineRenderRectPrimitive] = []
        for segment in segments {
            if segment.isBoundaryDragAdjusted {
                rects.append(contentsOf: dashedBorderRectPrimitives(
                    role: .boundaryDragPreviewStroke,
                    rect: segment.rect,
                    color: segment.stroke,
                    lineWidth: segment.lineWidth
                ))
            }
            if segment.isMergePreviewCandidate {
                rects.append(contentsOf: solidBorderRectPrimitives(
                    role: .mergePreviewStroke,
                    rect: segment.rect,
                    color: segment.stroke,
                    lineWidth: segment.lineWidth
                ))
            }
        }
        return rects
    }

    private static func solidBorderRectPrimitives(
        role: TimelineRenderPrimitiveRole,
        rect: CGRect,
        color: TimelineRenderColor,
        lineWidth: CGFloat
    ) -> [TimelineRenderRectPrimitive] {
        let width = max(1, min(lineWidth, rect.width, rect.height))
        guard rect.width > 0, rect.height > 0 else { return [] }
        return [
            TimelineRenderRectPrimitive(role: role, rect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: width), fill: color),
            TimelineRenderRectPrimitive(role: role, rect: CGRect(x: rect.minX, y: rect.maxY - width, width: rect.width, height: width), fill: color),
            TimelineRenderRectPrimitive(role: role, rect: CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height), fill: color),
            TimelineRenderRectPrimitive(role: role, rect: CGRect(x: rect.maxX - width, y: rect.minY, width: width, height: rect.height), fill: color)
        ]
    }

    private static func dashedBorderRectPrimitives(
        role: TimelineRenderPrimitiveRole,
        rect: CGRect,
        color: TimelineRenderColor,
        lineWidth: CGFloat
    ) -> [TimelineRenderRectPrimitive] {
        let width = max(1, min(lineWidth, rect.width, rect.height))
        guard rect.width > 0, rect.height > 0 else { return [] }
        let dashLength = SegmentTimelineChromeStyle.boundaryAdjustedDashLength
        let gapLength = SegmentTimelineChromeStyle.boundaryAdjustedDashGapLength
        var rects: [TimelineRenderRectPrimitive] = []
        rects.append(contentsOf: dashedLineRectPrimitives(
            role: role,
            origin: CGPoint(x: rect.minX, y: rect.minY),
            length: rect.width,
            thickness: width,
            isHorizontal: true,
            color: color,
            dashLength: dashLength,
            gapLength: gapLength
        ))
        rects.append(contentsOf: dashedLineRectPrimitives(
            role: role,
            origin: CGPoint(x: rect.minX, y: rect.maxY - width),
            length: rect.width,
            thickness: width,
            isHorizontal: true,
            color: color,
            dashLength: dashLength,
            gapLength: gapLength
        ))
        rects.append(contentsOf: dashedLineRectPrimitives(
            role: role,
            origin: CGPoint(x: rect.minX, y: rect.minY),
            length: rect.height,
            thickness: width,
            isHorizontal: false,
            color: color,
            dashLength: dashLength,
            gapLength: gapLength
        ))
        rects.append(contentsOf: dashedLineRectPrimitives(
            role: role,
            origin: CGPoint(x: rect.maxX - width, y: rect.minY),
            length: rect.height,
            thickness: width,
            isHorizontal: false,
            color: color,
            dashLength: dashLength,
            gapLength: gapLength
        ))
        return rects
    }

    private static func dashedLineRectPrimitives(
        role: TimelineRenderPrimitiveRole,
        origin: CGPoint,
        length: CGFloat,
        thickness: CGFloat,
        isHorizontal: Bool,
        color: TimelineRenderColor,
        dashLength: CGFloat,
        gapLength: CGFloat
    ) -> [TimelineRenderRectPrimitive] {
        guard length > 0, thickness > 0, dashLength > 0, gapLength >= 0 else { return [] }
        var rects: [TimelineRenderRectPrimitive] = []
        var cursor: CGFloat = 0
        while cursor < length {
            let resolvedLength = min(dashLength, length - cursor)
            let rect = isHorizontal
                ? CGRect(x: origin.x + cursor, y: origin.y, width: resolvedLength, height: thickness)
                : CGRect(x: origin.x, y: origin.y + cursor, width: thickness, height: resolvedLength)
            rects.append(TimelineRenderRectPrimitive(role: role, rect: rect, fill: color))
            cursor += dashLength + gapLength
        }
        return rects
    }

    private static func playheadRectPrimitives(
        isVisible: Bool,
        contentX: CGFloat,
        surfaceHeight: CGFloat,
        lineEndY: CGFloat?,
        handleRect: CGRect?,
        visualState: PlayheadVisualState,
        isSnapped: Bool,
        whiteModeEnabled: Bool
    ) -> [TimelineRenderRectPrimitive] {
        guard isVisible else { return [] }
        let lineColor = isSnapped
            ? Color(red: 1.0, green: 0.1, blue: 0.1)
            : Color.playheadAccent(for: visualState, whiteModeEnabled: whiteModeEnabled)
        let resolvedLineEndY = max(1, min(surfaceHeight, lineEndY ?? surfaceHeight))
        let lineX = contentX - 0.5
        var rects = [
            TimelineRenderRectPrimitive(
                role: .playheadLine,
                rect: CGRect(x: lineX, y: 0, width: 1, height: resolvedLineEndY),
                fill: TimelineRenderColor(lineColor.opacity(PlayheadVisualState.playheadLineOpacity))
            )
        ]
        if lineEndY != nil, resolvedLineEndY < surfaceHeight {
            rects.append(
                TimelineRenderRectPrimitive(
                    role: .playheadTail,
                    rect: CGRect(
                        x: lineX,
                        y: resolvedLineEndY,
                        width: 1,
                        height: surfaceHeight - resolvedLineEndY
                    ),
                    fill: TimelineRenderColor(lineColor.opacity(PlayheadVisualState.subtitleTrackSegmentTailOpacity))
                )
            )
        }
        if let handleRect {
            rects.append(
                TimelineRenderRectPrimitive(
                    role: .playheadHandle,
                    rect: handleRect,
                    fill: TimelineRenderColor(Color.playheadAccent(
                        for: visualState,
                        whiteModeEnabled: whiteModeEnabled
                    ).opacity(0.3))
                )
            )
        }
        return rects
    }
}

final class TimelineRenderPacketSegmentPrimitiveCache {
    private enum UUIDSetKey: Hashable {
        case overlapping
        case boundaryDragAdjusted
        case longPressSelected
        case mergePreviewCandidate
    }

    private struct BlockKey: Equatable {
        let id: UUID
        let segmentID: UUID
        let startFrame: Int
        let endFrame: Int
        let isGap: Bool
        let rect: CGRect
    }

    private struct Key {
        let blockCount: Int
        let blockFingerprint: Int
        let blocks: [BlockKey]
        let activeSubtitleID: UUID?
        let selectedSubtitleID: UUID?
        let editingSubtitleID: UUID?
        let restoredLastEditedSubtitleID: UUID?
        let overlappingSubtitleIDs: [UUID]
        let boundaryDragAdjustedSegmentIDs: [UUID]
        let longPressSelectedSegmentIDs: [UUID]
        let mergePreviewCandidateSegmentIDs: [UUID]
        let paletteIsWhiteModeEnabled: Bool

        func matches(_ other: Key, didCompareBlocks: inout Bool) -> Bool {
            guard blockCount == other.blockCount,
                  blockFingerprint == other.blockFingerprint,
                  activeSubtitleID == other.activeSubtitleID,
                  selectedSubtitleID == other.selectedSubtitleID,
                  editingSubtitleID == other.editingSubtitleID,
                  restoredLastEditedSubtitleID == other.restoredLastEditedSubtitleID,
                  overlappingSubtitleIDs == other.overlappingSubtitleIDs,
                  boundaryDragAdjustedSegmentIDs == other.boundaryDragAdjustedSegmentIDs,
                  longPressSelectedSegmentIDs == other.longPressSelectedSegmentIDs,
                  mergePreviewCandidateSegmentIDs == other.mergePreviewCandidateSegmentIDs,
                  paletteIsWhiteModeEnabled == other.paletteIsWhiteModeEnabled else {
                return false
            }
            didCompareBlocks = true
            return blocks == other.blocks
        }
    }

    private struct SortedUUIDSnapshot {
        let ids: Set<UUID>
        let sortedIDs: [UUID]
    }

    private var cachedKey: Key?
    private var cachedPrimitives: [TimelineRenderSegmentPrimitive] = []
    private var sortedUUIDSnapshots: [UUIDSetKey: SortedUUIDSnapshot] = [:]
    private(set) var cacheMissCount = 0
    private(set) var uuidSetSortCount = 0
    private(set) var blockArrayDeepCompareCount = 0

    func primitives(
        renderBlocks: [SegmentTimelineRenderBlock],
        normalizedFPS: Double,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        restoredLastEditedSubtitleID: UUID?,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette
    ) -> [TimelineRenderSegmentPrimitive] {
        let blockKeys = Self.blockKeys(renderBlocks: renderBlocks, normalizedFPS: normalizedFPS)
        let key = Key(
            blockCount: blockKeys.count,
            blockFingerprint: Self.blockFingerprint(blockKeys),
            blocks: blockKeys,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
            overlappingSubtitleIDs: sortedUUIDs(overlappingSubtitleIDs, for: .overlapping),
            boundaryDragAdjustedSegmentIDs: sortedUUIDs(boundaryDragAdjustedSegmentIDs, for: .boundaryDragAdjusted),
            longPressSelectedSegmentIDs: sortedUUIDs(longPressSelectedSegmentIDs, for: .longPressSelected),
            mergePreviewCandidateSegmentIDs: sortedUUIDs(mergePreviewCandidateSegmentIDs, for: .mergePreviewCandidate),
            paletteIsWhiteModeEnabled: palette.isWhiteModeEnabled
        )
        if let cachedKey {
            var didCompareBlocks = false
            let isCacheHit = key.matches(cachedKey, didCompareBlocks: &didCompareBlocks)
            if didCompareBlocks {
                blockArrayDeepCompareCount += 1
            }
            if isCacheHit {
                return cachedPrimitives
            }
        }
        let primitives = Self.makePrimitives(
            renderBlocks: renderBlocks,
            blockKeys: blockKeys,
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
        cachedKey = key
        cachedPrimitives = primitives
        cacheMissCount += 1
        return primitives
    }

    static func makePrimitives(
        renderBlocks: [SegmentTimelineRenderBlock],
        normalizedFPS: Double,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        restoredLastEditedSubtitleID: UUID?,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette
    ) -> [TimelineRenderSegmentPrimitive] {
        makePrimitives(
            renderBlocks: renderBlocks,
            blockKeys: blockKeys(renderBlocks: renderBlocks, normalizedFPS: normalizedFPS),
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
    }

    private static func blockKeys(
        renderBlocks: [SegmentTimelineRenderBlock],
        normalizedFPS: Double
    ) -> [BlockKey] {
        renderBlocks.map { block in
            let startFrame = FrameClockSync.frame(for: block.segment.start, fps: normalizedFPS)
            let endFrame = max(startFrame + 1, FrameClockSync.frame(for: block.segment.end, fps: normalizedFPS))
            return BlockKey(
                id: block.id,
                segmentID: block.segment.id,
                startFrame: startFrame,
                endFrame: endFrame,
                isGap: block.segment.isGap,
                rect: block.rect
            )
        }
    }

    private static func blockFingerprint(_ keys: [BlockKey]) -> Int {
        var hasher = Hasher()
        hasher.combine(keys.count)
        for key in keys {
            hasher.combine(key.id)
            hasher.combine(key.segmentID)
            hasher.combine(key.startFrame)
            hasher.combine(key.endFrame)
            hasher.combine(key.isGap)
            hasher.combine(key.rect.minX)
            hasher.combine(key.rect.minY)
            hasher.combine(key.rect.width)
            hasher.combine(key.rect.height)
        }
        return hasher.finalize()
    }

    private static func makePrimitives(
        renderBlocks: [SegmentTimelineRenderBlock],
        blockKeys: [BlockKey],
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        restoredLastEditedSubtitleID: UUID?,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette
    ) -> [TimelineRenderSegmentPrimitive] {
        zip(renderBlocks, blockKeys).map { block, blockKey in
            let segmentID = block.segment.id
            let isSelected = segmentID == selectedSubtitleID
            let isEditing = segmentID == editingSubtitleID
            let isActive = segmentID == activeSubtitleID || isSelected || isEditing
            let isRestoredLastEdited = segmentID == restoredLastEditedSubtitleID
            let isOverlapping = overlappingSubtitleIDs.contains(segmentID)
            let isBoundaryDragAdjusted = boundaryDragAdjustedSegmentIDs.contains(segmentID)
            let isLongPressSelected = longPressSelectedSegmentIDs.contains(segmentID)
            let isMergePreviewCandidate = mergePreviewCandidateSegmentIDs.contains(segmentID)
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
            return TimelineRenderSegmentPrimitive(
                id: block.id,
                segmentID: block.segment.id,
                startFrame: blockKey.startFrame,
                endFrame: blockKey.endFrame,
                rect: block.rect,
                isGap: block.segment.isGap,
                fill: TimelineRenderColor(style.fill),
                stroke: TimelineRenderColor(style.stroke),
                lineWidth: style.lineWidth,
                usesDashedStroke: style.usesDashedStroke,
                isActive: isActive,
                isSelected: isSelected,
                isEditing: isEditing,
                isRestoredLastEdited: isRestoredLastEdited,
                isOverlapping: isOverlapping,
                isBoundaryDragAdjusted: isBoundaryDragAdjusted,
                isLongPressSelected: isLongPressSelected,
                isMergePreviewCandidate: isMergePreviewCandidate
            )
        }
    }

    private func sortedUUIDs(_ ids: Set<UUID>, for key: UUIDSetKey) -> [UUID] {
        guard !ids.isEmpty else {
            return []
        }
        if let snapshot = sortedUUIDSnapshots[key], snapshot.ids == ids {
            return snapshot.sortedIDs
        }
        let sortedIDs = ids.sorted { $0.uuidString < $1.uuidString }
        sortedUUIDSnapshots[key] = SortedUUIDSnapshot(ids: ids, sortedIDs: sortedIDs)
        uuidSetSortCount += 1
        return sortedIDs
    }
}

protocol TimelineRenderableSurface {
    static var supportedBackend: TimelineRenderBackend { get }
}
