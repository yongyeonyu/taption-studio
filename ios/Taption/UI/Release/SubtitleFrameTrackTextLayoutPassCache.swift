import Combine
import SwiftUI

struct SubtitleFrameTrackTextLayoutPassCachePayload {
    let staticTextSourceResolution: SubtitleTimelineStaticTextSourceResolution
    let textLayoutPass: SubtitleTimelineTextLayoutPass
}

struct SubtitleFrameTrackTextLayoutPassCacheResolution {
    let staticTextSourceResolution: SubtitleTimelineStaticTextSourceResolution
    let textLayoutPass: SubtitleTimelineTextLayoutPass
    let cacheHit: Bool
}

private struct SubtitleFrameTrackTextLayoutPassBlockSignature: Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let startX: CGFloat
    let endX: CGFloat
    let width: CGFloat
    let visualX: CGFloat
    let visualWidth: CGFloat
    let arrowInset: CGFloat
    let arrowStackOffset: CGFloat
    let arrowStackShift: CGFloat
    let showsStartDiamond: Bool
    let showsEndDiamond: Bool
    let usesAggressivePhoneSegmentSimplification: Bool
}

private struct SubtitleFrameTrackTextLayoutPassSignature: Equatable {
    let blockLayouts: [SubtitleFrameTrackTextLayoutPassBlockSignature]
    let sourceWindow: SegmentTimelineViewportStaticTextSourceWindow
    let criticalSegmentIDs: [UUID]
    let editingSubtitleID: UUID?
    let timelineFontSize: CGFloat
    let maxDisplayLineCount: Int
    // Must mirror the generation key: a focus-window move with otherwise
    // identical layout would fallback-hit and re-key the stale payload to the
    // new generation, freezing text-focus LOD rendering.
    let textFocusRenderingIDs: [UUID]?
}

final class SubtitleFrameTrackTextLayoutPassCache: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()

    private var lastGeneration: SubtitleFrameTrackCacheGeneration.TextLayoutPass?
    private var lastSignature: SubtitleFrameTrackTextLayoutPassSignature?
    private var lastPayload: SubtitleFrameTrackTextLayoutPassCachePayload?
    private(set) var lookupCount = 0
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func resolve(
        generation: SubtitleFrameTrackCacheGeneration.TextLayoutPass,
        visibleBlockLayouts: [SubtitleFrameTrackView.VisibleBlockLayout],
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow,
        criticalSegmentIDs: Set<UUID>,
        editingSubtitleID: UUID?,
        timelineFontSize: CGFloat,
        maxDisplayLineCount: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount,
        textFocusRenderingIDs: Set<UUID>? = nil,
        usesAggressivePhoneSegmentSimplification: (CGFloat) -> Bool,
        build: () -> SubtitleFrameTrackTextLayoutPassCachePayload
    ) -> SubtitleFrameTrackTextLayoutPassCacheResolution {
        lookupCount += 1
        if generation == lastGeneration,
           let lastPayload {
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.textLayoutPass.rawValue,
                hit: true
            )
            hitCount += 1
            return SubtitleFrameTrackTextLayoutPassCacheResolution(
                staticTextSourceResolution: lastPayload.staticTextSourceResolution,
                textLayoutPass: lastPayload.textLayoutPass,
                cacheHit: true
            )
        }

        let signature = SubtitleFrameTrackTextLayoutPassSignature(
            blockLayouts: visibleBlockLayouts.map { blockLayout in
                let segment = blockLayout.block.segment
                let displayWidth = segment.isGap ? blockLayout.width : blockLayout.visualWidth
                return SubtitleFrameTrackTextLayoutPassBlockSignature(
                    id: blockLayout.id,
                    segment: segment,
                    startX: blockLayout.startX,
                    endX: blockLayout.endX,
                    width: blockLayout.width,
                    visualX: blockLayout.visualX,
                    visualWidth: blockLayout.visualWidth,
                    arrowInset: blockLayout.arrowInset,
                    arrowStackOffset: blockLayout.arrowStackOffset,
                    arrowStackShift: blockLayout.arrowStackShift,
                    showsStartDiamond: blockLayout.showsStartDiamond,
                    showsEndDiamond: blockLayout.showsEndDiamond,
                    usesAggressivePhoneSegmentSimplification: usesAggressivePhoneSegmentSimplification(displayWidth)
                )
            },
            sourceWindow: sourceWindow,
            criticalSegmentIDs: criticalSegmentIDs.sorted { $0.uuidString < $1.uuidString },
            editingSubtitleID: editingSubtitleID,
            timelineFontSize: timelineFontSize,
            maxDisplayLineCount: maxDisplayLineCount,
            textFocusRenderingIDs: textFocusRenderingIDs?.sorted { $0.uuidString < $1.uuidString }
        )
        let cacheHit = signature == lastSignature && lastPayload != nil
        NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
            cache: PerfSignpost.Cache.textLayoutPass.rawValue,
            hit: cacheHit
        )

        if cacheHit, let lastPayload {
            lastGeneration = generation
            hitCount += 1
            return SubtitleFrameTrackTextLayoutPassCacheResolution(
                staticTextSourceResolution: lastPayload.staticTextSourceResolution,
                textLayoutPass: lastPayload.textLayoutPass,
                cacheHit: true
            )
        }

        rebuildCount += 1
        let payload = build()
        lastGeneration = generation
        lastSignature = signature
        lastPayload = payload
        return SubtitleFrameTrackTextLayoutPassCacheResolution(
            staticTextSourceResolution: payload.staticTextSourceResolution,
            textLayoutPass: payload.textLayoutPass,
            cacheHit: false
        )
    }
}
