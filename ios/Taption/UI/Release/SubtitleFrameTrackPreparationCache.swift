import Combine
import CoreGraphics
import Foundation

/// Cheap front gate for the text-layout pass. `TimelineViewportCanvas` may
/// reevaluate its geometry content while playback advances even when the
/// visible subtitle layout is unchanged. Keep that clock activity from
/// rebuilding per-block phone eligibility and sorted ID arrays on every hit.
struct SubtitleFrameTrackTextLayoutPreparationKey: Equatable {
    let visibleLayoutRevision: UInt64
    let sourceWindow: SegmentTimelineViewportStaticTextSourceWindow
    let criticalSegmentIDs: Set<UUID>
    let editingSubtitleID: UUID?
    let timelineFontSize: CGFloat
    let maxDisplayLineCount: Int
    let textFocusRenderingIDs: Set<UUID>?
    let usesPhoneSimplificationPolicy: Bool
}

final class SubtitleFrameTrackTextLayoutPreparationCache: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()

    private var lastKey: SubtitleFrameTrackTextLayoutPreparationKey?
    private var lastResolution: SubtitleFrameTrackTextLayoutPassCacheResolution?
    private(set) var lookupCount = 0
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func resolve(
        key: SubtitleFrameTrackTextLayoutPreparationKey,
        build: () -> SubtitleFrameTrackTextLayoutPassCacheResolution
    ) -> SubtitleFrameTrackTextLayoutPassCacheResolution {
        lookupCount += 1
        if key == lastKey, let lastResolution {
            hitCount += 1
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.textLayoutPass.rawValue,
                hit: true
            )
            return lastResolution
        }

        rebuildCount += 1
        let resolution = build()
        lastKey = key
        lastResolution = resolution
        return resolution
    }
}

struct SubtitleFrameTrackStaticRenderPreparationKey: Equatable {
    let visibleLayoutRevision: UInt64
    let segmentCenterY: CGFloat
    let segmentBlockHeight: CGFloat
    let allowsTimelineEditing: Bool
    let contentWidth: CGFloat
    let duration: Double
    let displayScale: CGFloat
    let lodCoalescingMultiplier: CGFloat
    let interactionCriticalSegmentIDs: Set<UUID>
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    let usesWhiteMode: Bool
    var zoomPercent: Int = 100
}

struct SubtitleFrameTrackStaticRenderPreparationPayload {
    let visibleRenderBlocks: [SegmentTimelineRenderBlock]
    let staticRenderBlocks: [SegmentTimelineRenderBlock]
    let staticRenderSignature: SegmentTimelineStaticRenderSignature
    let staticFillPrimitives: [SegmentTimelineStaticFillPrimitive]
}

struct SubtitleFrameTrackStaticRenderPreparationResolution {
    let payload: SubtitleFrameTrackStaticRenderPreparationPayload
    let generation: UInt64
    let cacheHit: Bool
}

/// Retains the full static block/signature/fill preparation between equal
/// viewport generations. Dynamic playhead/highlight overlays remain outside
/// this cache and continue to update independently.
final class SubtitleFrameTrackStaticRenderPreparationCache: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()

    private var lastKey: SubtitleFrameTrackStaticRenderPreparationKey?
    private var lastPayload: SubtitleFrameTrackStaticRenderPreparationPayload?
    private var currentGeneration: UInt64 = 0
    private(set) var lookupCount = 0
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func resolve(
        key: SubtitleFrameTrackStaticRenderPreparationKey,
        build: () -> SubtitleFrameTrackStaticRenderPreparationPayload
    ) -> SubtitleFrameTrackStaticRenderPreparationResolution {
        lookupCount += 1
        if key == lastKey, let lastPayload {
            hitCount += 1
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.staticRenderSignature.rawValue,
                hit: true
            )
            return SubtitleFrameTrackStaticRenderPreparationResolution(
                payload: lastPayload,
                generation: currentGeneration,
                cacheHit: true
            )
        }

        rebuildCount += 1
        let payload = build()
        currentGeneration = SubtitleFrameTrackCacheGeneration.nextRevision(after: currentGeneration)
        lastKey = key
        lastPayload = payload
        NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
            cache: PerfSignpost.Cache.staticRenderSignature.rawValue,
            hit: false
        )
        return SubtitleFrameTrackStaticRenderPreparationResolution(
            payload: payload,
            generation: currentGeneration,
            cacheHit: false
        )
    }
}
