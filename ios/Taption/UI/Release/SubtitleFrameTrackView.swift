import SwiftUI
import Combine
import UIKit
import TaptionCoreEngine

/// Everything about the subtitle lane's hosted SwiftUI page that must force a
/// re-host while the retained lane is live.
///
/// IMPORTANT!! `TimelineRetainedContentTranslationHost.updateUIViewController`
/// skips `updateRootView` for the whole of a live gesture unless
/// `TimelineLiveSurfacePresentationPolicy.shouldRefreshMaterializedContent`
/// sees this identity change. A member that is missing here does not merely
/// update late — the hosted page keeps its PRE-GESTURE props for the entire
/// drag, so every body-derived gate inside it is structurally dead.
///
/// `wholeSegmentMoveSuppressedSegmentIDs` is that missing member for a whole
/// subtitle move. The page's own suppression gate
/// (`SegmentTimelineBlockView.suppressesCanonicalPixels`) already existed, but
/// none of the frame/selection/edit members above move when a move begins, so
/// the page never learned the moved segment had a live retained replacement:
/// builds 27-34 logged 111 `subtitle_whole_move_packet_fanout` records against
/// 0 `subtitle_whole_move_swiftui_suppression_reconciled` records. The frozen
/// page kept drawing the editing-session target's OPAQUE cover tile plus its
/// single-ink `palette.primaryText` text copy above the retained node — the
/// gray second row the owner reported three times.
///
/// Cost: the set changes when a segment enters or leaves the live replacement
/// set (move begin, an accumulated mid-drag crossing, release/cancel) — never
/// per input frame. Ordinary movement stays a CALayer translation.
struct SubtitleFrameTrackRetainedContentIdentity: Hashable {
    let subtitlesRevision: Int
    let selectedSubtitleID: UUID?
    let activeSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let focusedEditingSubtitleID: UUID?
    /// Exactly the segment IDs whose canonical SwiftUI pixels the hosted page
    /// must suppress. The page reads this member instead of recomputing the
    /// policy, so "the identity that re-hosts" and "the set that suppresses"
    /// cannot drift apart.
    let wholeSegmentMoveSuppressedSegmentIDs: Set<UUID>

    @MainActor
    static func make(
        subtitlesRevision: Int,
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        focusedEditingSubtitleID: UUID?,
        gestureManager: SubtitleFrameTrackGestureManager
    ) -> SubtitleFrameTrackRetainedContentIdentity {
        let suppressedSegmentIDs =
            SubtitleWholeSegmentMoveCanonicalPixelPolicy.hiddenSegmentIDs(
                visualKind: gestureManager.activeSegmentMoveVisualKind,
                replacementSegmentIDs: gestureManager
                    .liveWholeSegmentMoveReplacementSegmentIDs
            )
        recordSuppressionIdentityIfChanged(
            suppressedSegmentIDs: suppressedSegmentIDs,
            subtitlesRevision: subtitlesRevision,
            editingSubtitleID: editingSubtitleID,
            gestureManager: gestureManager
        )
        return SubtitleFrameTrackRetainedContentIdentity(
            subtitlesRevision: subtitlesRevision,
            selectedSubtitleID: selectedSubtitleID,
            activeSubtitleID: activeSubtitleID,
            editingSubtitleID: editingSubtitleID,
            focusedEditingSubtitleID: focusedEditingSubtitleID,
            wholeSegmentMoveSuppressedSegmentIDs: suppressedSegmentIDs
        )
    }

    /// Per-lane last RESOLVED suppression set, keyed by the gesture manager
    /// that produced it. An entry exists only while that lane's set is
    /// non-empty, so the store is empty outside a whole move.
    @MainActor
    private static var liveSuppressionSetsByOwner:
        [ObjectIdentifier: Set<UUID>] = [:]

    /// Join key shared by this factory and the hosted page's
    /// `subtitle_whole_move_swiftui_suppression_reconciled` record.
    @MainActor
    private(set) static var suppressionIdentityGeneration: UInt64 = 0

    /// IMPORTANT!! This is the OUTER half of the whole-move suppression proof.
    /// `subtitle_whole_move_swiftui_suppression_reconciled` is emitted from
    /// INSIDE the retained hosted page, so its absence has two completely
    /// different causes that a field log could not tell apart: either this
    /// factory never resolved a non-empty set (the published mirror it reads is
    /// empty, or it belongs to a different gesture-manager instance than the
    /// one running the gesture), or it did resolve one and the host never
    /// re-hosted the page for it. Recording the resolved set HERE, with the
    /// generation the reconciled record repeats, makes those two cases
    /// distinguishable from one device log.
    ///
    /// Bounded by construction: it fires only when a lane's resolved set
    /// actually changes — move begin, an accumulated mid-drag crossing,
    /// release/cancel — never per input frame and never per body evaluation.
    @MainActor
    private static func recordSuppressionIdentityIfChanged(
        suppressedSegmentIDs: Set<UUID>,
        subtitlesRevision: Int,
        editingSubtitleID: UUID?,
        gestureManager: SubtitleFrameTrackGestureManager
    ) {
        let owner = ObjectIdentifier(gestureManager)
        let previousSegmentIDs = liveSuppressionSetsByOwner[owner] ?? []
        guard previousSegmentIDs != suppressedSegmentIDs else { return }
        if suppressedSegmentIDs.isEmpty {
            liveSuppressionSetsByOwner.removeValue(forKey: owner)
        } else {
            liveSuppressionSetsByOwner[owner] = suppressedSegmentIDs
        }
        suppressionIdentityGeneration &+= 1
        AutomationLogger.shared.log(
            "subtitle_whole_move_identity_resolved",
            fields: [
                "identity_generation": .string(
                    String(suppressionIdentityGeneration)
                ),
                "identity_move_set_size": .int(suppressedSegmentIDs.count),
                "identity_move_set_ids": .string(
                    AutomationLogger.sortedIDList(suppressedSegmentIDs)
                ),
                "previous_move_set_size": .int(previousSegmentIDs.count),
                "visual_kind": .string(
                    gestureManager.activeSegmentMoveVisualKind.rawValue
                ),
                "active_segment_move_key": .string(
                    gestureManager.activeSegmentMoveDragKey ?? ""
                ),
                "published_replacement_segment_count": .int(
                    gestureManager
                        .liveWholeSegmentMoveReplacementSegmentIDs.count
                ),
                "swiftui_lane_owner_id": .string(String(describing: owner)),
                "subtitles_revision": .int(subtitlesRevision),
                "editing_subtitle_id": .string(
                    editingSubtitleID?.uuidString ?? ""
                ),
                "status": .string(
                    suppressedSegmentIDs.isEmpty ? "released" : "resolved"
                )
            ]
        )
    }
}

private struct SubtitleModeTransitionPresentationOwnershipSignature:
    Equatable {
    let editorMode: String
    let transitionGeneration: UInt64
    let contentWidthMilliPoints: Int
    let viewportWidthMilliPoints: Int
    let retainedVectorGeometryIsReady: Bool
    let swiftUIPageBuildsBaseArtwork: Bool
    let visibleRenderBlockCount: Int
    let staticFillSurfaceCount: Int
    let staticTextSurfaceCount: Int
    let subtitlesRevision: Int
    let editingSubtitleID: UUID?
}

private struct SubtitleSegmentRetainedRenderWindowResolution {
    let frameRange: ClosedRange<Int>
    let isRetained: Bool
    let cacheState: String
    let cacheHit: Bool
}

private final class SubtitleSegmentRetainedRenderWindowCache: ObservableObject {
    private var retainedPlaybackFrameRange: ClosedRange<Int>?

    func resolve(
        normalFrameRange: ClosedRange<Int>,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        retainsDuringPlayback: Bool,
        prewarmsRetainedPlaybackWindow: Bool,
        isMovementInFlight: Bool
    ) -> SubtitleSegmentRetainedRenderWindowResolution {
        let usesRetainedWindow = retainsDuringPlayback || prewarmsRetainedPlaybackWindow
        guard usesRetainedWindow else {
            retainedPlaybackFrameRange = nil
            return SubtitleSegmentRetainedRenderWindowResolution(
                frameRange: normalFrameRange,
                isRetained: false,
                cacheState: "disabled",
                cacheHit: false
            )
        }

        if let retainedPlaybackFrameRange,
           retainedPlaybackFrameRange.lowerBound <= normalFrameRange.lowerBound,
           retainedPlaybackFrameRange.upperBound >= normalFrameRange.upperBound {
            return SubtitleSegmentRetainedRenderWindowResolution(
                frameRange: retainedPlaybackFrameRange,
                isRetained: true,
                cacheState: retainsDuringPlayback ? "hit" : "prewarm_hit",
                cacheHit: true
            )
        }

        if isMovementInFlight {
            return SubtitleSegmentRetainedRenderWindowResolution(
                frameRange: normalFrameRange,
                isRetained: false,
                cacheState: "movement_visible_only",
                cacheHit: false
            )
        }

        let nextRange = SubtitleSegmentRenderWindow.retainedPlaybackFrameRange(
            containing: normalFrameRange,
            layout: layout,
            totalFrames: totalFrames
        )
        retainedPlaybackFrameRange = nextRange
        return SubtitleSegmentRetainedRenderWindowResolution(
            frameRange: nextRange,
            isRetained: true,
            cacheState: retainsDuringPlayback ? "miss" : "prewarm_miss",
            cacheHit: false
        )
    }
}

private final class SubtitleTimelineStaticTextSourceWindowCache: ObservableObject {
    private static let retainedPlaybackTrailingViewportPaddingCount: CGFloat = 0.6
    private static let retainedPlaybackLeadingViewportPaddingCount: CGFloat = 1.4

    private var retainedWindow: SegmentTimelineViewportStaticTextSourceWindow?

    func resolve(
        normalWindow: SegmentTimelineViewportStaticTextSourceWindow,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        retainsDuringPlayback: Bool
    ) -> SegmentTimelineViewportStaticTextSourceWindow {
        guard retainsDuringPlayback else {
            retainedWindow = nil
            return normalWindow
        }

        if let retainedWindow,
           retainedWindow.minX <= normalWindow.minX,
           retainedWindow.maxX >= normalWindow.maxX {
            return retainedWindow
        }

        let resolvedViewportWidth = max(1, viewportWidth)
        let trailingPadding = resolvedViewportWidth * Self.retainedPlaybackTrailingViewportPaddingCount
        let leadingPadding = resolvedViewportWidth * Self.retainedPlaybackLeadingViewportPaddingCount
        let minX = max(0, normalWindow.minX - trailingPadding)
        let maxX = min(max(0, contentWidth), normalWindow.maxX + leadingPadding)
        let nextWindow = SegmentTimelineViewportStaticTextSourceWindow(
            minX: minX,
            maxX: max(minX, maxX)
        )
        retainedWindow = nextWindow
        return nextWindow
    }
}

/// Holds the static fill/text page steady across ordinary playback and drag
/// frames. The complete timeline may still publish its executable layout frame
/// every display tick, but the expensive Metal-backed page changes only after
/// 1.25 viewports of travel.
///
/// Page capacity comes from `AdaptiveRetainedPageCapacityPolicy`. Because the
/// retained layer width is derived from that capacity, a contracted budget
/// fails the geometry match below and replaces the oversized page immediately.
private final class SubtitleTimelineGPUResidentPageCache: ObservableObject {
    private var retainedOriginX: CGFloat?
    private var retainedLayerWidth: CGFloat = 0
    private var retainedViewportWidth: CGFloat = 0
    private var retainedContentWidth: CGFloat = 0

    func resolve(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        contentOffsetX: CGFloat,
        sourceFullWidthTimelineLayerCount: Int,
        clippedTimelineLayerCount: Int,
        hitTestOverlayPreserved: Bool,
        isEnabled: Bool,
        retainedPageResolution: TimelineRetainedContentLayerResolution? = nil,
        residentViewportCount: CGFloat? = nil
    ) -> SegmentTimelineViewportLayerClipDiagnostics {
        let resolvedResidentViewportCount = retainedPageResolution?
            .residentViewportCount
            ?? residentViewportCount
            ?? AdaptiveRetainedPageCapacityPolicy
                .currentResidentViewportCount()
        let padding = isEnabled
            ? SegmentTimelineGPUResidentPagePolicy.paddingViewportCount(
                residentViewportCount: resolvedResidentViewportCount
            )
            : 0
        let candidate = SegmentTimelineViewportLayerClipDiagnostics(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            sourceFullWidthTimelineLayerCount: sourceFullWidthTimelineLayerCount,
            clippedTimelineLayerCount: clippedTimelineLayerCount,
            hitTestOverlayPreserved: hitTestOverlayPreserved,
            viewportPaddingCount: padding,
            retainedLayerOriginX: isEnabled
                ? retainedPageResolution?.window.originX
                : nil
        )
        guard isEnabled else {
            reset()
            return candidate
        }

        // The shipping canvas path already owns page reuse and generation.
        // Returning its exact origin/capacity prevents this diagnostic layer
        // from independently recentering a second page inside the shared clip.
        if retainedPageResolution != nil {
            retainedOriginX = candidate.layerOriginX
            retainedLayerWidth = candidate.layerWidth
            retainedViewportWidth = viewportWidth
            retainedContentWidth = contentWidth
            return candidate
        }

        let geometryMatches = retainedLayerWidth == candidate.layerWidth
            && retainedViewportWidth == viewportWidth
            && retainedContentWidth == contentWidth
        if geometryMatches,
           let retainedOriginX,
           SegmentTimelineGPUResidentPagePolicy.canReuse(
               layerOriginX: retainedOriginX,
               layerWidth: candidate.layerWidth,
               viewportWidth: viewportWidth,
               contentWidth: contentWidth,
               contentOffsetX: contentOffsetX
           ) {
            return SegmentTimelineViewportLayerClipDiagnostics(
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                contentOffsetX: contentOffsetX,
                sourceFullWidthTimelineLayerCount: sourceFullWidthTimelineLayerCount,
                clippedTimelineLayerCount: clippedTimelineLayerCount,
                hitTestOverlayPreserved: hitTestOverlayPreserved,
                viewportPaddingCount: padding,
                retainedLayerOriginX: retainedOriginX
            )
        }

        let nextOriginX = candidate.layerOriginX
        retainedOriginX = nextOriginX
        retainedLayerWidth = candidate.layerWidth
        retainedViewportWidth = viewportWidth
        retainedContentWidth = contentWidth
        return SegmentTimelineViewportLayerClipDiagnostics(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            sourceFullWidthTimelineLayerCount: sourceFullWidthTimelineLayerCount,
            clippedTimelineLayerCount: clippedTimelineLayerCount,
            hitTestOverlayPreserved: hitTestOverlayPreserved,
            viewportPaddingCount: padding,
            retainedLayerOriginX: nextOriginX
        )
    }

    private func reset() {
        retainedOriginX = nil
        retainedLayerWidth = 0
        retainedViewportWidth = 0
        retainedContentWidth = 0
    }
}

private struct SubtitleTimelineDisplayLineCacheKey: Hashable {
    let segmentID: UUID
    let text: String
    let widthMilliPoints: Int
    let fontSizeMilliPoints: Int
    let maxLines: Int
}

private struct SubtitleTimelineDisplayLineCacheResult {
    let displayLines: [String]
    let isHit: Bool
}

private final class SubtitleTimelineDisplayLineCache: ObservableObject {
    private struct Entry {
        let displayLines: [String]
        let byteCount: Int
        var lastAccess: UInt64
    }

    /// Owner 00.00.34 (35): "편집모드 진입 딜레이 있음".
    ///
    /// Every editor mode transition swaps the SwiftUI subtitle lane, so this
    /// `@StateObject` starts EMPTY on entry and again on exit. The first text
    /// layout pass then re-typesets every visible block through CoreText
    /// (`CTTypesetterCreateWithAttributedString` +
    /// `CTTypesetterSuggestLineBreak` per wrapped line) inside the same
    /// synchronous body evaluation that mounts the new mode. The static
    /// rasters already avoid their own `first_render` pass this way; the wrap
    /// results are host-independent for exactly the same reason — the key
    /// carries segment id, text, wrapping width, font size and line limit, so
    /// an adopted value can only belong to an identical layout.
    ///
    /// Adoption stays confined to the incoming instance's first resolve pass,
    /// so steady-state pan/zoom/eviction behaviour is unchanged.
    private static let carryOver = SubtitleTimelineStaticSurfaceCarryOverStore<
        SubtitleTimelineDisplayLineCacheKey, [String]
    >()

    private var cache: [SubtitleTimelineDisplayLineCacheKey: Entry] = [:]
    private var residentByteCount = 0
    private var accessCounter: UInt64 = 0
    private var hasCompletedFirstResolvePass = false

    private var carryOverByteBudget: Int {
        SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
            roleByteLimit: AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .textLayout
            )
        )
    }

    func displayLines(
        for segment: SubtitleSegment,
        width: CGFloat,
        fontSize: CGFloat,
        maxLines: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount
    ) -> SubtitleTimelineDisplayLineCacheResult {
        let key = SubtitleTimelineDisplayLineCacheKey(
            segmentID: segment.id,
            text: segment.text,
            widthMilliPoints: Int((max(0, width) * 1_000).rounded()),
            fontSizeMilliPoints: Int((max(0, fontSize) * 1_000).rounded()),
            maxLines: maxLines
        )
        if var entry = cache[key] {
            accessCounter &+= 1
            entry.lastAccess = accessCounter
            cache[key] = entry
            return SubtitleTimelineDisplayLineCacheResult(
                displayLines: entry.displayLines,
                isHit: true
            )
        }
        let carryOverBudget = carryOverByteBudget
        // A carried value is reported as a hit because it is exactly what a hit
        // means here: no typesetting ran for this key on this pass. That is
        // also the runtime evidence — the entry pass reports hits instead of a
        // full miss batch in `displayLineCacheHitCount`.
        let carried = Self.carryOver.value(
            for: key,
            isFirstResolvePass: !hasCompletedFirstResolvePass,
            byteBudget: carryOverBudget
        )
        let displayLines = carried
            ?? SubtitleEditorLineWrappingPolicy.displayLines(
                for: segment.text,
                width: width,
                fontSize: fontSize,
                maxLines: maxLines
            )
        let byteCount = Self.byteCount(key: key, displayLines: displayLines)
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .textLayout
        )
        if byteCount <= byteLimit {
            accessCounter &+= 1
            cache[key] = Entry(
                displayLines: displayLines,
                byteCount: byteCount,
                lastAccess: accessCounter
            )
            residentByteCount += byteCount
            trimToByteLimit(byteLimit)
        }
        if carried == nil {
            Self.carryOver.store(
                displayLines,
                byteCount: byteCount,
                for: key,
                byteBudget: carryOverBudget
            )
        }
        return SubtitleTimelineDisplayLineCacheResult(
            displayLines: displayLines,
            isHit: carried != nil
        )
    }

    func retainOnly(_ keys: Set<SubtitleTimelineDisplayLineCacheKey>) {
        // One `textLayoutPass` batch is one resolve pass. Closing it here — not
        // per lookup — is what keeps adoption to the single pass that follows a
        // host swap even though the batch makes one lookup per visible block.
        hasCompletedFirstResolvePass = true
        guard !cache.isEmpty else { return }
        var removedBytes = 0
        cache = cache.filter { key, entry in
            guard keys.contains(key) else {
                removedBytes += entry.byteCount
                return false
            }
            return true
        }
        residentByteCount = max(0, residentByteCount - removedBytes)
        trimToByteLimit(
            AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .textLayout
            )
        )
    }

    private func trimToByteLimit(_ byteLimit: Int) {
        while residentByteCount > max(0, byteLimit), !cache.isEmpty {
            guard let oldest = cache.min(by: {
                $0.value.lastAccess < $1.value.lastAccess
            }) else { break }
            if let removed = cache.removeValue(forKey: oldest.key) {
                residentByteCount = max(
                    0,
                    residentByteCount - removed.byteCount
                )
            }
        }
    }

    private static func byteCount(
        key: SubtitleTimelineDisplayLineCacheKey,
        displayLines: [String]
    ) -> Int {
        192 + key.text.utf8.count
            + displayLines.reduce(0) { $0 + $1.utf8.count + 24 }
    }
}

/// Memoizes the split-preview row expansion (S2 fan-out reduction). Scroll / pan /
/// playback frames — where subtitles, split preview, and fps are unchanged — reuse the
/// last rows instead of re-running `SubtitleSegmentSplitPreview.rows` on every reactive
/// body eval. Keyed by the same `subtitlesRevision` the A1 cache-generation gates trust.
private final class SubtitleTimelineDisplayRowsCache: ObservableObject {
    private var lastRevision: Int?
    private var lastSplitPreview: SubtitleSegmentSplitPreview?
    private var lastFPSMilliframe: Int64?
    private var lastRows: [SubtitleSegment] = []

    func rows(
        subtitlesRevision: Int,
        subtitles: [SubtitleSegment],
        splitPreview: SubtitleSegmentSplitPreview?,
        fps: Double
    ) -> [SubtitleSegment] {
        let fpsMilliframe = Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
        if lastRevision == subtitlesRevision,
           lastSplitPreview == splitPreview,
           lastFPSMilliframe == fpsMilliframe {
            return lastRows
        }
        let rows = SubtitleSegmentSplitPreview.rows(from: subtitles, preview: splitPreview, fps: fps)
        lastRevision = subtitlesRevision
        lastSplitPreview = splitPreview
        lastFPSMilliframe = fpsMilliframe
        lastRows = rows
        return rows
    }
}

struct SubtitleTimelineTextLayoutPass {
    let diagnostics: SegmentTimelineTextLayoutDiagnostics
    let displayLinesBySegmentID: [UUID: [String]]
}

struct SubtitleTimelineStaticTextSourceResolution {
    let blockLayouts: [SubtitleFrameTrackView.VisibleBlockLayout]
    let diagnostics: SegmentTimelineViewportStaticTextSourcePruningDiagnostics
}

private struct SubtitleFrameTrackVisibleLayoutResolution {
    let visibleBlocks: [SegmentTimelineBlock]
    let visibleBlockLayouts: [SubtitleFrameTrackView.VisibleBlockLayout]
    let diagnostics: SegmentTimelineVisibleLayoutPrecomputeDiagnostics
    let generation: UInt64
}

struct SubtitleFrameTrackBlockCollectionCachePayload {
    let blockCollection: SegmentTimelineBlockCollection
    let attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey>
}

struct SubtitleFrameTrackBlockCollectionResolution {
    let blockCollection: SegmentTimelineBlockCollection
    let attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey>
    let generation: UInt64
    let cacheHit: Bool
}

private struct SubtitleFrameTrackBlockCollectionSignature: Equatable {
    let displaySubtitles: [SubtitleSegment]
    let totalFrames: Int
    let fpsMilliframe: Int64
    let displayFrameRanges: [SubtitleFrameTrackCacheGeneration.BoundaryFrameRange]?
    let splitPreview: SubtitleSegmentSplitPreview?
    let forcedSelectionMovePreviewFrameRanges: [SubtitleFrameTrackCacheGeneration.BoundaryFrameRange]?
    let magnetSnappingStrengthStep: Int
}

final class SubtitleFrameTrackBlockCollectionCache: ObservableObject {
    private let hiddenResolution = SubtitleFrameTrackBlockCollectionResolution(
        blockCollection: SegmentTimelineBlockCollection(
            blocks: [],
            blocksByID: [:],
            blockIndexByID: [:]
        ),
        attachedDiamondHandleKeys: [],
        generation: 0,
        cacheHit: true
    )
    private var lastGeneration: SubtitleFrameTrackCacheGeneration.BlockCollection?
    private var lastSignature: SubtitleFrameTrackBlockCollectionSignature?
    private var lastPayload: SubtitleFrameTrackBlockCollectionCachePayload?
    private var currentPayloadGeneration: UInt64 = 0
    private(set) var lookupCount = 0
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func resolveForTimelineVisibility(
        showsBlocks: Bool,
        visibleResolution: () -> SubtitleFrameTrackBlockCollectionResolution
    ) -> SubtitleFrameTrackBlockCollectionResolution {
        guard showsBlocks else { return hiddenResolution }
        return visibleResolution()
    }

    func resolve(
        generation: SubtitleFrameTrackCacheGeneration.BlockCollection,
        displaySubtitles: [SubtitleSegment],
        totalFrames: Int,
        fps: Double,
        displayFrameRanges: [UUID: SubtitleBoundaryFrameRange]?,
        splitPreview: SubtitleSegmentSplitPreview?,
        forcedSelectionMovePreviewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?,
        magnetSnappingStrengthStep: Int,
        build: () -> SubtitleFrameTrackBlockCollectionCachePayload
    ) -> SubtitleFrameTrackBlockCollectionResolution {
        lookupCount += 1
        if generation == lastGeneration,
           let lastPayload {
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.blockCollection.rawValue,
                hit: true
            )
            hitCount += 1
            return SubtitleFrameTrackBlockCollectionResolution(
                blockCollection: lastPayload.blockCollection,
                attachedDiamondHandleKeys: lastPayload.attachedDiamondHandleKeys,
                generation: currentPayloadGeneration,
                cacheHit: true
            )
        }

        let signature = SubtitleFrameTrackBlockCollectionSignature(
            displaySubtitles: displaySubtitles,
            totalFrames: totalFrames,
            fpsMilliframe: Self.fpsMilliframe(fps),
            displayFrameRanges: SubtitleFrameTrackCacheGeneration.boundaryFrameRanges(displayFrameRanges),
            splitPreview: splitPreview,
            forcedSelectionMovePreviewFrameRanges: SubtitleFrameTrackCacheGeneration.boundaryFrameRanges(
                forcedSelectionMovePreviewFrameRanges
            ),
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let cacheHit = signature == lastSignature && lastPayload != nil
        NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
            cache: PerfSignpost.Cache.blockCollection.rawValue,
            hit: cacheHit
        )

        if cacheHit, let lastPayload {
            lastGeneration = generation
            hitCount += 1
            return SubtitleFrameTrackBlockCollectionResolution(
                blockCollection: lastPayload.blockCollection,
                attachedDiamondHandleKeys: lastPayload.attachedDiamondHandleKeys,
                generation: currentPayloadGeneration,
                cacheHit: true
            )
        }

        rebuildCount += 1
        let payload = build()
        currentPayloadGeneration = SubtitleFrameTrackCacheGeneration.nextRevision(after: currentPayloadGeneration)
        lastGeneration = generation
        lastSignature = signature
        lastPayload = payload
        return SubtitleFrameTrackBlockCollectionResolution(
            blockCollection: payload.blockCollection,
            attachedDiamondHandleKeys: payload.attachedDiamondHandleKeys,
            generation: currentPayloadGeneration,
            cacheHit: false
        )
    }

    private static func fpsMilliframe(_ fps: Double) -> Int64 {
        Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
    }

}

private struct SubtitleFrameTrackVisibleLayoutCacheKey: Equatable {
    let lowerFrame: Int
    let upperFrame: Int
    let totalFrames: Int
    let contentWidth: CGFloat
    let segmentBlockHeight: CGFloat
    let arrowWidth: CGFloat
    let diamondSize: CGFloat
    let pinnedIDs: Set<UUID>
    let attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey>
}

private struct SubtitleFrameTrackVisibleLayoutBlockSignature: Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let startFrame: Int
    let endFrame: Int
}

private final class SubtitleFrameTrackVisibleLayoutCache: ObservableObject {
    private var lastGeneration: SubtitleFrameTrackCacheGeneration.VisibleLayout?
    private var lastKey: SubtitleFrameTrackVisibleLayoutCacheKey?
    private var lastSignature: [SubtitleFrameTrackVisibleLayoutBlockSignature] = []
    private var lastVisibleBlocks: [SegmentTimelineBlock] = []
    private var lastVisibleBlockLayouts: [SubtitleFrameTrackView.VisibleBlockLayout] = []
    private var currentPayloadGeneration: UInt64 = 0
    private var lookupCount = 0
    private var hitCount = 0
    private var missCount = 0

    func resolve(
        generation: SubtitleFrameTrackCacheGeneration.VisibleLayout,
        blocks: [SegmentTimelineBlock],
        blockLookup: [UUID: SegmentTimelineBlock],
        pinnedIDs: Set<UUID>,
        attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey>,
        frameGeometry: TimelineViewportFrameGeometry,
        renderFrameRange: ClosedRange<Int>,
        totalFrames: Int,
        segmentBlockHeight: CGFloat,
        arrowSize: CGSize,
        diamondSize: CGFloat,
        isRetainedWindow: Bool
    ) -> SubtitleFrameTrackVisibleLayoutResolution {
        lookupCount += 1
        if generation == lastGeneration {
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.visibleLayout.rawValue,
                hit: true
            )
            hitCount += 1
            return SubtitleFrameTrackVisibleLayoutResolution(
                visibleBlocks: lastVisibleBlocks,
                visibleBlockLayouts: lastVisibleBlockLayouts,
                diagnostics: diagnostics(
                    cacheHit: true,
                    blockCount: lastVisibleBlockLayouts.count,
                    retainedFrameSpan: max(0, renderFrameRange.upperBound - renderFrameRange.lowerBound),
                    isRetainedWindow: isRetainedWindow
                ),
                generation: currentPayloadGeneration
            )
        }

        let key = SubtitleFrameTrackVisibleLayoutCacheKey(
            lowerFrame: renderFrameRange.lowerBound,
            upperFrame: renderFrameRange.upperBound,
            totalFrames: totalFrames,
            contentWidth: frameGeometry.contentWidth,
            segmentBlockHeight: segmentBlockHeight,
            arrowWidth: arrowSize.width,
            diamondSize: diamondSize,
            pinnedIDs: pinnedIDs,
            attachedDiamondHandleKeys: attachedDiamondHandleKeys
        )
        let visibleRange = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
            count: blocks.count,
            lowerBoundFrame: renderFrameRange.lowerBound,
            upperBoundFrame: renderFrameRange.upperBound,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame }
        )
        let candidateVisibleBlocks = visibleBlocks(
            blocks: blocks,
            blockLookup: blockLookup,
            visibleRange: visibleRange,
            pinnedIDs: pinnedIDs
        )
        let signature = visibleLayoutSignature(from: candidateVisibleBlocks)
        let cacheHit = key == lastKey && signature == lastSignature
        NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
            cache: PerfSignpost.Cache.visibleLayout.rawValue,
            hit: cacheHit
        )

        if cacheHit {
            lastGeneration = generation
            hitCount += 1
            return SubtitleFrameTrackVisibleLayoutResolution(
                visibleBlocks: lastVisibleBlocks,
                visibleBlockLayouts: lastVisibleBlockLayouts,
                diagnostics: diagnostics(
                    cacheHit: true,
                    blockCount: lastVisibleBlockLayouts.count,
                    retainedFrameSpan: max(0, renderFrameRange.upperBound - renderFrameRange.lowerBound),
                    isRetainedWindow: isRetainedWindow
                ),
                generation: currentPayloadGeneration
            )
        }

        missCount += 1
        let visibleBlockLayouts = candidateVisibleBlocks.map { block in
            visibleBlockLayout(
                for: block,
                frameGeometry: frameGeometry,
                attachedDiamondHandleKeys: attachedDiamondHandleKeys,
                arrowSize: arrowSize
            )
        }
        currentPayloadGeneration = SubtitleFrameTrackCacheGeneration.nextRevision(after: currentPayloadGeneration)
        lastGeneration = generation
        lastKey = key
        lastSignature = signature
        lastVisibleBlocks = candidateVisibleBlocks
        lastVisibleBlockLayouts = visibleBlockLayouts
        return SubtitleFrameTrackVisibleLayoutResolution(
            visibleBlocks: candidateVisibleBlocks,
            visibleBlockLayouts: visibleBlockLayouts,
            diagnostics: diagnostics(
                cacheHit: false,
                blockCount: visibleBlockLayouts.count,
                retainedFrameSpan: max(0, renderFrameRange.upperBound - renderFrameRange.lowerBound),
                isRetainedWindow: isRetainedWindow
            ),
            generation: currentPayloadGeneration
        )
    }

    private func diagnostics(
        cacheHit: Bool,
        blockCount: Int,
        retainedFrameSpan: Int,
        isRetainedWindow: Bool
    ) -> SegmentTimelineVisibleLayoutPrecomputeDiagnostics {
        SegmentTimelineVisibleLayoutPrecomputeDiagnostics(
            isActive: true,
            lookupCount: lookupCount,
            hitCount: hitCount,
            missCount: missCount,
            cacheHit: cacheHit,
            blockCount: blockCount,
            retainedFrameSpan: isRetainedWindow ? retainedFrameSpan : 0
        )
    }

    private func visibleLayoutSignature(
        from visibleBlocks: [SegmentTimelineBlock]
    ) -> [SubtitleFrameTrackVisibleLayoutBlockSignature] {
        visibleBlocks.map {
            SubtitleFrameTrackVisibleLayoutBlockSignature(
                id: $0.id,
                segment: $0.segment,
                startFrame: $0.startFrame,
                endFrame: $0.endFrame
            )
        }
    }

    private func visibleBlocks(
        blocks: [SegmentTimelineBlock],
        blockLookup: [UUID: SegmentTimelineBlock],
        visibleRange: ClosedRange<Int>?,
        pinnedIDs: Set<UUID>
    ) -> [SegmentTimelineBlock] {
        var visible: [SegmentTimelineBlock] = []
        if let visibleRange {
            visible.reserveCapacity(visibleRange.count)
            visible.append(contentsOf: blocks[visibleRange])
        }
        guard !pinnedIDs.isEmpty else { return visible }

        var visibleIDs = Set<UUID>()
        visibleIDs.reserveCapacity(visible.count)
        for block in visible {
            visibleIDs.insert(block.segment.id)
        }
        for pinnedID in pinnedIDs where !visibleIDs.contains(pinnedID) {
            if let pinnedBlock = blockLookup[pinnedID] {
                insertPinnedBlock(pinnedBlock, into: &visible, visibleIDs: &visibleIDs)
            }
        }
        return visible
    }

    private func insertPinnedBlock(
        _ pinnedBlock: SegmentTimelineBlock,
        into visible: inout [SegmentTimelineBlock],
        visibleIDs: inout Set<UUID>
    ) {
        guard !visibleIDs.contains(pinnedBlock.segment.id) else { return }
        let insertionIndex = insertionIndexForBlock(pinnedBlock, in: visible)
        visible.insert(pinnedBlock, at: insertionIndex)
        visibleIDs.insert(pinnedBlock.segment.id)
    }

    private func insertionIndexForBlock(
        _ block: SegmentTimelineBlock,
        in visible: [SegmentTimelineBlock]
    ) -> Int {
        guard !visible.isEmpty else { return 0 }
        var low = 0
        var high = visible.count
        while low < high {
            let mid = (low + high) / 2
            let current = visible[mid]
            if current.startFrame < block.startFrame ||
                (current.startFrame == block.startFrame && current.endFrame <= block.endFrame) {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    private func visibleBlockLayout(
        for block: SegmentTimelineBlock,
        frameGeometry: TimelineViewportFrameGeometry,
        attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey>,
        arrowSize: CGSize
    ) -> SubtitleFrameTrackView.VisibleBlockLayout {
        let startX = frameGeometry.xPosition(frame: block.startFrame)
        let endX = frameGeometry.xPosition(frame: block.endFrame)
        let showsStartDiamond = attachedDiamondHandleKeys.contains(
            SubtitleBoundaryHandleKey(segmentID: block.segment.id, edge: .start)
        )
        let showsEndDiamond = attachedDiamondHandleKeys.contains(
            SubtitleBoundaryHandleKey(segmentID: block.segment.id, edge: .end)
        )
        let chromeLayout = SegmentTimelineBlockChromeLayoutPolicy.resolve(
            startX: startX,
            endX: endX,
            arrowWidth: arrowSize.width
        )
        return SubtitleFrameTrackView.VisibleBlockLayout(
            id: block.id,
            block: block,
            startX: startX,
            endX: endX,
            width: chromeLayout.width,
            visualX: chromeLayout.visualX,
            visualWidth: chromeLayout.visualWidth,
            arrowInset: chromeLayout.arrowInset,
            arrowStackOffset: chromeLayout.arrowStackOffset,
            arrowStackShift: chromeLayout.arrowStackShift,
            showsStartDiamond: showsStartDiamond,
            showsEndDiamond: showsEndDiamond
        )
    }
}

private struct SubtitleFrameTrackDynamicFillOverlayPrimitive: Identifiable, Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let rect: CGRect
    let drawsStartEdge: Bool
    let drawsEndEdge: Bool
}

private struct SubtitleFrameTrackDissolveOverlayLayer: View {
    let overlaps: [NLEClipTransitionOverlap]
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let segmentBlockHeight: CGFloat
    let segmentCenterY: CGFloat

    var body: some View {
        ForEach(overlaps, id: \.transition.pair) { overlap in
            let startX = layout.contentX(
                frame: overlap.timelineStartFrame,
                totalFrames: totalFrames
            )
            let endX = layout.contentX(
                frame: overlap.timelineEndFrame,
                totalFrames: totalFrames
            )
            NLEClipTransitionTimelineMaskShape(kind: overlap.transition.kind)
                .fill(Color.green.opacity(0.50))
                .frame(
                    width: max(1, endX - startX),
                    height: segmentBlockHeight
                )
                .position(
                    x: (startX + endX) / 2,
                    y: segmentCenterY
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .zIndex(Double(SubtitleSegmentVisualContract.normalSegmentZ + 1))
        }
    }
}

nonisolated enum SubtitleFrameTrackDynamicChromePolicy {
    static func drawsChrome(allowsTimelineEditing: Bool) -> Bool {
        !allowsTimelineEditing
    }
}

/// A whole-subtitle move replaces every affected canonical subtitle
/// presentation with the retained live replacement. The moving row and every
/// crossed neighbour are therefore mutually exclusive with their SwiftUI
/// fallback pixels for the full drag transaction.
nonisolated enum SubtitleWholeSegmentMoveCanonicalPixelPolicy {
    static func hiddenSegmentIDs(
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
        replacementSegmentIDs: Set<UUID>
    ) -> Set<UUID> {
        guard visualKind.isWholeSegmentMove else {
            return []
        }
        return replacementSegmentIDs
    }
}

private struct SubtitleFrameTrackDynamicOverlayLayer: View {
    let dynamicFillPrimitives: [SubtitleFrameTrackDynamicFillOverlayPrimitive]
    let drawsFills: Bool
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    let drawsChrome: Bool
    let hiddenSegmentIDs: Set<UUID>
    let vectorSceneOwnsBaseArtwork: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(dynamicFillPrimitives) { primitive in
                if !hiddenSegmentIDs.contains(primitive.id) {
                    ZStack {
                        if drawsFills {
                            SegmentTimelineDynamicFillOverlayView(
                                segment: primitive.segment,
                                activeSubtitleID: activeSubtitleID,
                                selectedSubtitleID: selectedSubtitleID,
                                editingSubtitleID: editingSubtitleID,
                                mergePreviewCandidateSegmentIDs:
                                    mergePreviewCandidateSegmentIDs
                            )
                        }
                        if drawsChrome {
                            SegmentTimelineChromeOverlayView(
                                segment: primitive.segment,
                                activeSubtitleID: activeSubtitleID,
                                selectedSubtitleID: selectedSubtitleID,
                                editingSubtitleID: editingSubtitleID,
                                overlappingSubtitleIDs: overlappingSubtitleIDs,
                                boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
                                longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
                                mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
                                drawsStartEdge: primitive.drawsStartEdge,
                                drawsEndEdge: primitive.drawsEndEdge,
                                vectorSceneOwnsBaseArtwork:
                                    vectorSceneOwnsBaseArtwork
                            )
                        }
                    }
                    .frame(width: primitive.rect.width, height: primitive.rect.height)
                    .position(x: primitive.rect.midX, y: primitive.rect.midY)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SubtitleFrameTrackLocalizedPlaybackVisualPrimitive: Identifiable, Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let rect: CGRect
}

nonisolated enum SubtitleFrameTrackPlaybackHighlightPolicy {
    static func shouldHighlight(
        segmentID: UUID,
        activeSubtitleID: UUID?,
        isEnabled: Bool
    ) -> Bool {
        isEnabled && segmentID == activeSubtitleID
    }
}

nonisolated enum SubtitleFrameTrackLocalizedHighlightLayerPolicy {
    static let maximumRetainedLayerCount = 3

    static func prewarmLayerCount(
        assignedCount: Int,
        availableCount: Int
    ) -> Int {
        max(
            0,
            maximumRetainedLayerCount
                - max(0, assignedCount)
                - max(0, availableCount)
        )
    }

    static func orderedRelevantIDs(
        initialActiveSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?,
        isEnabled: Bool,
        isTimelineScrubOverrideActive: Bool
    ) -> [UUID] {
        guard isEnabled || isTimelineScrubOverrideActive else { return [] }
        var relevantIDs: [UUID] = []
        func appendIfUnique(_ id: UUID?) {
            guard let id, !relevantIDs.contains(id) else { return }
            relevantIDs.append(id)
        }
        if isTimelineScrubOverrideActive {
            appendIfUnique(initialActiveSubtitleID)
            appendIfUnique(selectedSubtitleID)
        }
        // Paint the current row last so its live highlight stays above the
        // neutralizing layers for stale root-owned rows.
        appendIfUnique(activeSubtitleID)
        return relevantIDs
    }
}

private struct SubtitleFrameTrackLocalizedHighlightStyle {
    let fillColor: CGColor
    let strokeColor: CGColor
    let lineWidth: CGFloat
    let dashPattern: [NSNumber]?
    let drawsFill: Bool
    /// Build-39 defect: only `drawsFill` consulted lane ownership, so this page
    /// layer kept stroking the emphasized selected/active border on top of the
    /// retained vector node that already draws it — and on top of the retained
    /// boundary diamonds hosted below this page. See
    /// `SubtitleSegmentVisualContract.swiftUIPageOwnsDiamondPixels`.
    let drawsStroke: Bool
}

private struct SubtitleFrameTrackLocalizedHighlightPresentation {
    let id: UUID
    let rect: CGRect
    let neutralStyle: SubtitleFrameTrackLocalizedHighlightStyle
    let activeStyle: SubtitleFrameTrackLocalizedHighlightStyle
}

/// The active-segment highlight changes on subtitle boundaries, but the
/// segment page and its text do not. Keep that highlight in retained Core
/// Animation layers so a boundary tick mutates at most three small GPU-backed
/// shapes instead of invalidating a SwiftUI `ForEach` above the static page.
private struct SubtitleFrameTrackLocalizedPlaybackVisualLayer: UIViewRepresentable {
    let primitivesByID: [UUID: SubtitleFrameTrackLocalizedPlaybackVisualPrimitive]
    let sourceName: String
    let initialActiveSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let isEnabled: Bool
    let drawsFills: Bool
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    let hiddenSegmentIDs: Set<UUID>
    let vectorSceneOwnsBaseArtwork: Bool
    let palette: EditorChromePalette

    init(
        primitives: [SubtitleFrameTrackLocalizedPlaybackVisualPrimitive],
        sourceName: String,
        initialActiveSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        isEnabled: Bool,
        drawsFills: Bool,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        hiddenSegmentIDs: Set<UUID>,
        vectorSceneOwnsBaseArtwork: Bool,
        palette: EditorChromePalette
    ) {
        self.primitivesByID = Dictionary(
            primitives.map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        self.sourceName = sourceName
        self.initialActiveSubtitleID = initialActiveSubtitleID
        self.selectedSubtitleID = selectedSubtitleID
        self.isEnabled = isEnabled
        self.drawsFills = drawsFills
        self.overlappingSubtitleIDs = overlappingSubtitleIDs
        self.boundaryDragAdjustedSegmentIDs = boundaryDragAdjustedSegmentIDs
        self.longPressSelectedSegmentIDs = longPressSelectedSegmentIDs
        self.mergePreviewCandidateSegmentIDs = mergePreviewCandidateSegmentIDs
        self.hiddenSegmentIDs = hiddenSegmentIDs
        self.vectorSceneOwnsBaseArtwork = vectorSceneOwnsBaseArtwork
        self.palette = palette
    }

    func makeUIView(context: Context) -> SubtitleFrameTrackLocalizedHighlightHostView {
        let view = SubtitleFrameTrackLocalizedHighlightHostView()
        configure(view)
        return view
    }

    func updateUIView(
        _ view: SubtitleFrameTrackLocalizedHighlightHostView,
        context: Context
    ) {
        configure(view)
    }

    private func configure(_ view: SubtitleFrameTrackLocalizedHighlightHostView) {
        let presentations: [SubtitleFrameTrackLocalizedHighlightPresentation] =
            primitivesByID.values.compactMap {
                primitive -> SubtitleFrameTrackLocalizedHighlightPresentation? in
            guard !hiddenSegmentIDs.contains(primitive.id) else { return nil }
            // The retained vector node strokes the same selected/active body
            // outline, from a host mounted BELOW this page and BELOW nothing
            // else — so this copy landed on top of the retained boundary
            // diamonds during playback and during a playhead scrub override.
            // Keep only the state strokes the vector node never draws, exactly
            // like the chrome overlay above.
            let drawsOutline = SubtitleLaneBasePresentationOwnerPolicy
                .swiftUIPageDrawsSegmentOutline(
                    vectorSceneEnabled: vectorSceneOwnsBaseArtwork,
                    isGap: primitive.segment.isGap,
                    isOverlappingSegment:
                        overlappingSubtitleIDs.contains(primitive.id),
                    isBoundaryDragAdjustedSegment:
                        boundaryDragAdjustedSegmentIDs.contains(primitive.id),
                    isMergePreviewSegment:
                        mergePreviewCandidateSegmentIDs.contains(primitive.id)
                )
            let neutralResolvedStyle = SegmentTimelineChromeStyleResolver.resolve(
                segment: primitive.segment,
                activeSubtitleID: nil,
                selectedSubtitleID: nil,
                editingSubtitleID: nil,
                overlappingSubtitleIDs: [],
                boundaryDragAdjustedSegmentIDs: [],
                longPressSelectedSegmentIDs: [],
                mergePreviewCandidateSegmentIDs: [],
                palette: palette
            )
            let activeResolvedStyle = SegmentTimelineChromeStyleResolver.resolve(
                segment: primitive.segment,
                activeSubtitleID: primitive.id,
                selectedSubtitleID: primitive.id,
                editingSubtitleID: nil,
                overlappingSubtitleIDs: overlappingSubtitleIDs,
                boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
                longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
                mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
                palette: palette
            )
            return SubtitleFrameTrackLocalizedHighlightPresentation(
                id: primitive.id,
                rect: primitive.rect,
                neutralStyle: Self.style(
                    neutralResolvedStyle,
                    drawsFill: drawsFills,
                    drawsStroke: drawsOutline
                ),
                activeStyle: Self.style(
                    activeResolvedStyle,
                    drawsFill:
                        drawsFills
                        && SegmentTimelineDynamicFillOverlayPolicy
                            .shouldDrawDynamicFill(
                                segment: primitive.segment,
                                activeSubtitleID: primitive.id,
                                selectedSubtitleID: primitive.id,
                                editingSubtitleID: nil,
                                mergePreviewCandidateSegmentIDs:
                                    mergePreviewCandidateSegmentIDs
                            ),
                    drawsStroke: drawsOutline
                )
            )
        }
        view.configure(
            presentations: presentations,
            sourceName: sourceName,
            initialActiveSubtitleID: initialActiveSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            isEnabled: isEnabled
        )
    }

    private static func style(
        _ style: SegmentTimelineChromeStyle,
        drawsFill: Bool,
        drawsStroke: Bool
    ) -> SubtitleFrameTrackLocalizedHighlightStyle {
        SubtitleFrameTrackLocalizedHighlightStyle(
            fillColor: UIColor(style.fill).cgColor,
            strokeColor: UIColor(style.stroke).cgColor,
            lineWidth: style.lineWidth,
            dashPattern: style.usesDashedStroke ? [4, 3] : nil,
            drawsFill: drawsFill,
            drawsStroke: drawsStroke
        )
    }
}

@MainActor
private final class SubtitleFrameTrackLocalizedHighlightHostView: UIView {
    private var transactionCancellable: AnyCancellable?
    private var presentationsByID:
        [UUID: SubtitleFrameTrackLocalizedHighlightPresentation] = [:]
    private var sourceName = ""
    private var initialActiveSubtitleID: UUID?
    private var selectedSubtitleID: UUID?
    private var activeSubtitleID: UUID?
    private var isEnabled = false
    private var isTimelineScrubOverrideActive = false
    private var assignedLayers: [UUID: CAShapeLayer] = [:]
    private var availableLayers: [CAShapeLayer] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        transactionCancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .sink { [weak self] transaction in
                self?.consume(transaction)
            }
    }

    required init?(coder: NSCoder) {
        nil
    }

    deinit {
        transactionCancellable?.cancel()
    }

    func configure(
        presentations: [SubtitleFrameTrackLocalizedHighlightPresentation],
        sourceName: String,
        initialActiveSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        isEnabled: Bool
    ) {
        let sourceChanged = self.sourceName != sourceName
        let initialChanged = self.initialActiveSubtitleID != initialActiveSubtitleID
        let enabledChanged = self.isEnabled != isEnabled
        self.sourceName = sourceName
        presentationsByID = Dictionary(
            presentations.map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        self.initialActiveSubtitleID = initialActiveSubtitleID
        self.selectedSubtitleID = selectedSubtitleID
        self.isEnabled = isEnabled

        if sourceChanged {
            activeSubtitleID = initialActiveSubtitleID
            isTimelineScrubOverrideActive = false
        } else {
            if enabledChanged {
                activeSubtitleID = initialActiveSubtitleID
            } else if initialChanged, !isEnabled || activeSubtitleID == nil {
                activeSubtitleID = initialActiveSubtitleID
            }
            if initialChanged,
               isTimelineScrubOverrideActive,
               initialActiveSubtitleID == activeSubtitleID {
                isTimelineScrubOverrideActive = false
            }
        }
        render()
    }

    private func consume(_ transaction: PlaybackActiveSubtitleVisualTransaction) {
        guard transaction.sourceName == sourceName else { return }
        #if DEBUG
        guard !ActiveSubtitleVisualTransactionDebugPolicy.skips(
            .subtitleFrameTrack,
            transaction: transaction
        ) else { return }
        #endif
        var nextOverride = isTimelineScrubOverrideActive
        if transaction.presentationSource == .playback {
            guard isEnabled else { return }
        } else {
            nextOverride = !transaction.isFinal
        }
        let beginsTimelineScrubOverride =
            !isTimelineScrubOverrideActive && nextOverride
        guard activeSubtitleID != transaction.activeSubtitleID
                || isTimelineScrubOverrideActive != nextOverride else {
            return
        }
        if beginsTimelineScrubOverride {
            prewarmHighlightLayers()
        }
        activeSubtitleID = transaction.activeSubtitleID
        isTimelineScrubOverrideActive = nextOverride
        render()
    }

    private func prewarmHighlightLayers() {
        let additionalCount =
            SubtitleFrameTrackLocalizedHighlightLayerPolicy.prewarmLayerCount(
                assignedCount: assignedLayers.count,
                availableCount: availableLayers.count
            )
        guard additionalCount > 0 else { return }
        for _ in 0..<additionalCount {
            let highlightLayer = makeHighlightLayer()
            highlightLayer.isHidden = true
            layer.addSublayer(highlightLayer)
            availableLayers.append(highlightLayer)
        }
    }

    private func render() {
        let desiredIDs = SubtitleFrameTrackLocalizedHighlightLayerPolicy
            .orderedRelevantIDs(
                initialActiveSubtitleID: initialActiveSubtitleID,
                selectedSubtitleID: selectedSubtitleID,
                activeSubtitleID: activeSubtitleID,
                isEnabled: isEnabled,
                isTimelineScrubOverrideActive: isTimelineScrubOverrideActive
            )
            .filter { presentationsByID[$0] != nil }
        let desiredSet = Set(desiredIDs)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let staleIDs = assignedLayers.keys.filter { !desiredSet.contains($0) }
        for id in staleIDs {
            guard let staleLayer = assignedLayers.removeValue(forKey: id) else {
                continue
            }
            staleLayer.isHidden = true
            availableLayers.append(staleLayer)
        }

        for (zIndex, id) in desiredIDs.enumerated() {
            guard let presentation = presentationsByID[id] else { continue }
            let highlightLayer: CAShapeLayer
            if let assigned = assignedLayers[id] {
                highlightLayer = assigned
            } else if let reusable = availableLayers.popLast() {
                highlightLayer = reusable
                assignedLayers[id] = reusable
            } else {
                let created = makeHighlightLayer()
                layer.addSublayer(created)
                assignedLayers[id] = created
                highlightLayer = created
            }
            let neutralizesStaleRootHighlight =
                isTimelineScrubOverrideActive && id != activeSubtitleID
            apply(
                presentation: presentation,
                style: neutralizesStaleRootHighlight
                    ? presentation.neutralStyle
                    : presentation.activeStyle,
                zIndex: zIndex,
                to: highlightLayer
            )
        }
    }

    private func makeHighlightLayer() -> CAShapeLayer {
        let highlightLayer = CAShapeLayer()
        highlightLayer.contentsScale = window?.screen.scale ?? UIScreen.main.scale
        highlightLayer.drawsAsynchronously = true
        highlightLayer.actions = [
            "bounds": NSNull(),
            "position": NSNull(),
            "path": NSNull(),
            "fillColor": NSNull(),
            "strokeColor": NSNull(),
            "lineWidth": NSNull(),
            "lineDashPattern": NSNull(),
            "hidden": NSNull(),
            "zPosition": NSNull()
        ]
        return highlightLayer
    }

    private func apply(
        presentation: SubtitleFrameTrackLocalizedHighlightPresentation,
        style: SubtitleFrameTrackLocalizedHighlightStyle,
        zIndex: Int,
        to highlightLayer: CAShapeLayer
    ) {
        highlightLayer.frame = presentation.rect
        let inset = SubtitleSegmentVisualContract.outlineStrokeInset(
            lineWidth: style.lineWidth
        )
        highlightLayer.path = CGPath(
            rect: highlightLayer.bounds.insetBy(dx: inset, dy: inset),
            transform: nil
        )
        highlightLayer.fillColor = style.drawsFill
            ? style.fillColor
            : UIColor.clear.cgColor
        // Keep `lineWidth` (the path inset above is derived from it) and drop
        // only the pixels, so a stood-down stroke cannot move the fill rect.
        highlightLayer.strokeColor = style.drawsStroke
            ? style.strokeColor
            : UIColor.clear.cgColor
        highlightLayer.lineWidth = style.lineWidth
        highlightLayer.lineDashPattern = style.dashPattern
        highlightLayer.zPosition = CGFloat(zIndex)
        highlightLayer.isHidden = false
    }
}

/// Strip-highlight source for the edit-mode editing segment. During playback
/// the leaf transaction layer above paints the active playhead subtitle while
/// this policy suppresses only the stale editing-row highlight. On pause the
/// committed editing row returns through the static/dynamic paint path.
///
/// This feeds only the PAINT sites (fill/chrome/static signature); structural
/// uses (inline text editor mount, critical-segment partition, tap routing)
/// keep the real editing ID so the keyboard never drops.
nonisolated enum SubtitleTimelineEditingHighlightPolicy {
    static func renderedEditingHighlightID(
        editingSubtitleID: UUID?,
        isPlaying: Bool,
        isSelectedSubtitleLoopPlaybackActive: Bool
    ) -> UUID? {
        guard isPlaying, !isSelectedSubtitleLoopPlaybackActive else {
            return editingSubtitleID
        }
        return nil
    }

    /// What the editing-id path paints. Playback chrome belongs to
    /// `SubtitleFrameTrackLocalizedPlaybackVisualLayer`, not this stale ID.
    static func paintedEditingHighlightID(
        editingSubtitleID: UUID?,
        isPlaying: Bool,
        isSelectedSubtitleLoopPlaybackActive: Bool
    ) -> UUID? {
        guard !isPlaying else { return nil }
        return renderedEditingHighlightID(
            editingSubtitleID: editingSubtitleID,
            isPlaying: isPlaying,
            isSelectedSubtitleLoopPlaybackActive: isSelectedSubtitleLoopPlaybackActive
        )
    }
}

struct SubtitleFrameTrackView: View, Equatable {
    let context: TimelinePresentationContext
    let callbacks: TimelineInteractionCallbacks
    @ObservedObject var gestureManager: SubtitleFrameTrackGestureManager
    let trackHeight: CGFloat
    let canonicalLaneViewportWidth: CGFloat?
    let accentTheme: EditorAccentTheme
    let paletteIdentity: String

    // S1/A4: `callbacks` closures are view-model-backed and stable per
    // session, so equality is carried by the presentation context plus the
    // explicit visual theme. Environment-only theme changes must cross this
    // `.equatable()` boundary without invalidating timeline data caches.
    static func == (lhs: SubtitleFrameTrackView, rhs: SubtitleFrameTrackView) -> Bool {
        lhs.trackHeight == rhs.trackHeight
            && lhs.canonicalLaneViewportWidth == rhs.canonicalLaneViewportWidth
            && lhs.accentTheme == rhs.accentTheme
            && lhs.paletteIdentity == rhs.paletteIdentity
            && lhs.context == rhs.context
    }

    private static func sliceDeleteIsActive(
        selectedSubtitleID: UUID?,
        segmentID: UUID,
        playheadFrame: Int,
        segmentStart: TimeInterval,
        segmentEnd: TimeInterval,
        framesPerSecond: Double,
        visualOffsetY: CGFloat
    ) -> Bool {
        guard selectedSubtitleID == segmentID, visualOffsetY <= -6 else {
            return false
        }
        let startFrame = FrameClockSync.frame(
            for: segmentStart,
            fps: framesPerSecond
        )
        let endFrame = FrameClockSync.frame(
            for: segmentEnd,
            fps: framesPerSecond
        )
        return playheadFrame >= startFrame && playheadFrame <= endFrame
    }

    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    
    @State private var dragEdgeAutoScrollClock = TimelineDragEdgeAutoScrollClock()
    @State private var isSweepGestureAllowed = true
    @State var editModeSegmentPanAnchor: SubtitleEditModeSegmentPan.Anchor?
    @State var editModeSegmentPanLastFrame: Int?
    // Diagnostics-only bookkeeping. Reference-type holder so recording a
    // static-surface rebuild never invalidates the view tree (each @State
    // write here previously cost one extra body eval + two canvas echoes).
    private final class StaticRenderSurfaceDiagnosticsRecorder {
        var lastSignature: SegmentTimelineStaticRenderSignature?
        var rebuildCount = 0
        /// Explicit rebuild/placement authorities at the last classified tick.
        /// Replaces the old block-rect comparison, which folded zoom, pan and
        /// window scroll into one `reason = "geometry"` bucket.
        var lastRebuildKey: SegmentTimelineStaticSurfaceRebuildKey?
        /// Placement-only updates (zoom scale / pan offset) coalesced since the
        /// last emitted record. These never rebuild the static surface.
        var coalescedPlacementUpdateCount = 0
    }
    @State private var staticRenderSurfaceDiagnostics = StaticRenderSurfaceDiagnosticsRecorder()
    @State private var lastRenderPacketSampleUptime: TimeInterval = 0
    @State private var renderPacketSampleCount = 0
    @State private var adaptiveCacheBudgetGeneration = 0
    @StateObject private var retainedRenderWindowCache = SubtitleSegmentRetainedRenderWindowCache()
    @StateObject private var materializationWindowCache = SubtitleSegmentMaterializationWindowCache()
    @StateObject private var blockCollectionCache = SubtitleFrameTrackBlockCollectionCache()
    @StateObject private var visibleLayoutCache = SubtitleFrameTrackVisibleLayoutCache()
    @StateObject private var textLayoutPassCache = SubtitleFrameTrackTextLayoutPassCache()
    @StateObject private var textLayoutPreparationCache = SubtitleFrameTrackTextLayoutPreparationCache()
    @StateObject private var staticRenderPreparationCache = SubtitleFrameTrackStaticRenderPreparationCache()
    @StateObject private var staticTextSourceWindowCache = SubtitleTimelineStaticTextSourceWindowCache()
    @StateObject private var gpuResidentPageCache = SubtitleTimelineGPUResidentPageCache()
    @StateObject private var displayLineCache = SubtitleTimelineDisplayLineCache()
    @StateObject private var displayRowsCache = SubtitleTimelineDisplayRowsCache()
    @StateObject private var staticTextRasterCache = SubtitleTimelineStaticTextRasterCache()
    @StateObject private var staticTextSurfaceCache = SubtitleTimelineStaticTextSurfaceCache()
    @StateObject private var staticFillSurfaceCache = SubtitleTimelineStaticFillSurfaceCache()

    struct VisibleBlockLayout: Identifiable {
        let id: UUID
        let block: SegmentTimelineBlock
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
    }

    /// Interactive arrow availability for every visible real block.
    ///
    /// Build-500 parity: touching neighbours never remove either segment's
    /// boundary control. Each target already expands toward its own segment
    /// interior, so the two controls stay independently hittable without an
    /// overlapping touch rectangle. Only the segment's own width rule applies;
    /// the selected micro-segment retains the existing exterior placement.
    private func boundaryArrowVisibilityByID(
        from layouts: [VisibleBlockLayout],
        arrowWidth: CGFloat,
        selectedSegmentID: UUID?
    ) -> [UUID: SubtitleSegmentArrowSideVisibility] {
        SubtitleSegmentArrowVisibilityPolicy.interactiveArrowVisibilityByID(
            orderedBlocks: layouts.map { layout in
                SubtitleSegmentArrowNeighborInput(
                    id: layout.block.segment.id,
                    startX: layout.startX,
                    endX: layout.endX,
                    width: layout.width,
                    isGap: layout.block.segment.isGap,
                    arrowInteriorInset: layout.arrowInset
                )
            },
            arrowWidth: arrowWidth,
            selectedSegmentID: selectedSegmentID
        )
    }

    /// Blocks appended to the boundary-handle list purely for arrow
    /// rendering (owner 2026-07-25: arrows at every zoom level, hidden only
    /// when the left/right pair would overlap). Gated by
    /// `SubtitleSegmentArrowVisibilityPolicy` (own width plus both neighbour
    /// gaps); diamond flags are stripped so diamonds keep their previous
    /// editing/reducer gates.
    private func arrowOnlyHandleBlockLayouts(
        from layouts: [VisibleBlockLayout],
        arrowVisibility: [UUID: SubtitleSegmentArrowSideVisibility]
    ) -> [VisibleBlockLayout] {
        layouts.compactMap { layout in
            guard !layout.block.segment.isGap,
                  arrowVisibility[layout.block.segment.id]?.showsAnyArrow == true
            else { return nil }
            guard layout.showsStartDiamond || layout.showsEndDiamond else { return layout }
            return VisibleBlockLayout(
                id: layout.id,
                block: layout.block,
                startX: layout.startX,
                endX: layout.endX,
                width: layout.width,
                visualX: layout.visualX,
                visualWidth: layout.visualWidth,
                arrowInset: layout.arrowInset,
                arrowStackOffset: layout.arrowStackOffset,
                arrowStackShift: layout.arrowStackShift,
                showsStartDiamond: false,
                showsEndDiamond: false
            )
        }
    }

    private var subtitleTrackInteractionState: TouchWidgetPopupInteractionState {
        let isTouchWidgetPopupPresented = context.subtitleSplitDraft != nil
            || context.silencePlayheadAddDraft != nil
            || context.subtitleMergeProposal != nil
            || context.subtitleSelectionActionState != nil
        return isTouchWidgetPopupPresented ? .popupPresented : .idle
    }

    private func beginBodySubtitleDrag(
        segmentID: UUID,
        contentX: CGFloat,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) {
        gestureManager.beginSegmentLongPressMerge(
            segmentID: segmentID,
            subtitles: context.subtitles,
            videoState: context.videoState,
            inputRoute: "body_drag",
            dragScreenX: contentX,
            contentWidth: layout.contentWidth,
            totalFrames: totalFrames,
            contentOffsetX: layout.contentOffsetX,
            pinsMidpointToPlayhead: false
        )
    }

    private func updateBodySubtitleDrag(
        contentX: CGFloat,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) -> Bool {
        guard let selection = gestureManager.activeSegmentLongPressSelectionAction,
              let segmentID = gestureManager.dragSegmentID(
                  from: gestureManager.activeSegmentMoveDragKey
              ),
              segmentID == selection.anchorSegmentID,
              let initialScreenX = gestureManager.segmentMoveInitialDragScreenX
        else {
            return false
        }
        let translationX = contentX + layout.contentOffsetX - initialScreenX
        let targetFrame = SubtitleSegmentDragPreviewPolicy
            .wholeSegmentMoveTargetStartFrame(
                originalStartFrame: selection.startFrame,
                translationX: translationX,
                totalFrames: totalFrames,
                contentWidth: layout.contentWidth
            )
        _ = gestureManager.updateSegmentLongPressMerge(
            segmentID: segmentID,
            translationX: translationX,
            targetFrame: targetFrame,
            subtitles: context.subtitles,
            videoState: context.videoState,
            totalFrames: totalFrames,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
            contentWidth: layout.contentWidth,
            contentOffsetX: layout.contentOffsetX
        )
        return true
    }

    private func finishBodySubtitleDrag(
        contentX: CGFloat,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) -> Bool {
        guard let selection = gestureManager.activeSegmentLongPressSelectionAction,
              let segmentID = gestureManager.dragSegmentID(
                  from: gestureManager.activeSegmentMoveDragKey
              ),
              segmentID == selection.anchorSegmentID,
              let initialScreenX = gestureManager.segmentMoveInitialDragScreenX
        else {
            return false
        }
        let translationX = contentX + layout.contentOffsetX - initialScreenX
        let targetFrame = SubtitleSegmentDragPreviewPolicy
            .wholeSegmentMoveTargetStartFrame(
                originalStartFrame: selection.startFrame,
                translationX: translationX,
                totalFrames: totalFrames,
                contentWidth: layout.contentWidth
            )
        gestureManager.finishSegmentLongPressMerge(
            segmentID: segmentID,
            translationX: translationX,
            targetFrame: targetFrame,
            subtitles: context.subtitles,
            videoState: context.videoState,
            totalFrames: totalFrames,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
            contentWidth: layout.contentWidth,
            contentOffsetX: layout.contentOffsetX
        )
        return true
    }

    private func interactiveBlockView(
        blockLayout: VisibleBlockLayout,
        renderedActiveSubtitleID: UUID?,
        renderedSelectedSubtitleID: UUID?,
        renderedLongPressSelectionIDs: Set<UUID>,
        renderedOverlapSegmentIDs: Set<UUID>,
        renderedBoundaryDragAdjustedSegmentIDs: Set<UUID>,
        renderedMovePreviewSegmentIDs: Set<UUID>,
        staticDisplayLines: [String]?,
        usesRetainedStaticTextLayer: Bool,
        suppressesTextForFocusLOD: Bool,
        suppressesCanonicalPixels: Bool,
        suppressesGapTouchForLaneOverlay: Bool,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        arrowSize: CGSize,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat,
        allowsSubtitleSegmentMovement: Bool
    ) -> some View {
        let block = blockLayout.block
        let segmentID = block.segment.id
        let isSelectionMoveParticipant = context.subtitleSelectionMoveState?
            .selectedSegmentIDs.contains(segmentID) == true
        let isLongPressSelectionMoveParticipant = gestureManager
            .activeSegmentLongPressSelectionAction?
            .selectedSegmentIDs.contains(segmentID) == true
        let displayWidth = block.segment.isGap
            ? blockLayout.width
            : blockLayout.visualWidth
        let textEdgeInset = SubtitleSegmentTextSafeAreaPolicy.edgeInset(
            segmentWidth: displayWidth,
            arrowInset: blockLayout.arrowInset,
            arrowWidth: arrowSize.width
        )
        let contentStartX = block.segment.isGap
            ? blockLayout.startX
            : blockLayout.visualX
        let isSliceDeleteActive = Self.sliceDeleteIsActive(
            selectedSubtitleID: renderedSelectedSubtitleID,
            segmentID: segmentID,
            playheadFrame: context.videoState.currentFrame,
            segmentStart: block.segment.start,
            segmentEnd: block.segment.end,
            framesPerSecond: context.videoState.normalizedFPS,
            visualOffsetY: context.trackpadSliceVisualOffsetY
        )
        let handleSelectSegment: (UUID, Int?) -> Void = {
            selectedSegmentID, preferredFrame in
            if !isSelectionMoveParticipant
                && !isLongPressSelectionMoveParticipant {
                callbacks.onCancelSubtitleSelectionMove()
            }
            callbacks.onSelectSubtitleSegment(selectedSegmentID, preferredFrame)
        }
        let isTextEditingBlock = KeyboardNavigationOverlayPolicy
            .shouldRenderTimelineTextInput(
                editingSubtitleID: context.editingSubtitleID,
                segmentID: segmentID,
                keyboardNavigationMode: context.keyboardNavigationMode,
                hostsEditModeSubtitleOverlayEditor:
                    context.hostsEditModeSubtitleOverlayEditor
            )
        let isMovePreviewBlock = renderedMovePreviewSegmentIDs.contains(segmentID)
            || gestureManager.isSegmentMovingAsWhole(segmentID)

        return SegmentTimelineBlockView(
            block: block,
            accentTheme: accentTheme,
            paletteIdentity: paletteIdentity,
            isActive: segmentID == renderedActiveSubtitleID
                || segmentID == renderedSelectedSubtitleID,
            isSelected: segmentID == renderedSelectedSubtitleID,
            isTextEditing: isTextEditingBlock,
            isSliceDeleteActive: isSliceDeleteActive,
            hasUnsavedTextChange: context.unsavedSubtitleChanges
                .hasTextChange(for: segmentID),
            isLongPressSelected: renderedLongPressSelectionIDs.contains(segmentID),
            isOverlappingSegment: renderedOverlapSegmentIDs.contains(segmentID),
            isBoundaryDragAdjustedSegment:
                renderedBoundaryDragAdjustedSegmentIDs.contains(segmentID),
            staticDisplayLines: staticDisplayLines,
            usesRetainedStaticTextLayer: usesRetainedStaticTextLayer,
            suppressesTextForFocusLOD: suppressesTextForFocusLOD,
            suppressesCanonicalPixels: suppressesCanonicalPixels,
            isSelectionMoveParticipant: isSelectionMoveParticipant,
            isLongPressSelectionMoveParticipant:
                isLongPressSelectionMoveParticipant,
            onTouchSelectSegment: callbacks.onTouchSelectSubtitleSegment,
            onSelectSegment: handleSelectSegment,
            onAddSubtitleFromSilenceSegment:
                callbacks.onAddSubtitleFromSilenceSegment,
            activeEditingSegmentID: context.editingSubtitleID,
            focusedEditingSegmentID: context.focusedEditingSubtitleID,
            keyboardNavigationController: context.keyboardNavigationController,
            suppressesTextFocusAcquisition:
                context.suppressesInlineTextFocusAcquisition,
            onDismissEditingTouch: callbacks.onDismissEditingTouch,
            onBeginTextEditing: callbacks.onBeginSubtitleTextEditing,
            onEditText: callbacks.onEditSubtitleText,
            onTextFocusChanged: callbacks.onTimelineTextFocusChanged,
            onKeyboardEscapePressed: callbacks.onKeyboardEscapePressed,
            onKeyboardReturnCommit: callbacks.onKeyboardReturnCommit,
            displayWidth: displayWidth,
            textEdgeInset: textEdgeInset,
            contentWidth: layout.contentWidth,
            contentStartX: contentStartX,
            contentTopY: segmentCenterY - segmentBlockHeight / 2,
            interactionViewportOffsetX: layout.contentOffsetX,
            totalFrames: totalFrames,
            drawsCanvasChrome: false,
            isInteractionLocked:
                !subtitleTrackInteractionState.allowsSubtitleTrackGestures,
            allowsBodyDrag: allowsSubtitleSegmentMovement && !block.segment.isGap,
            allowsSurfacePan: true,
            usesLiveMovePreview: true,
            allowsLongPressMerge:
                allowsSubtitleSegmentMovement && !block.segment.isGap,
            suppressesGapTouchForLaneOverlay: suppressesGapTouchForLaneOverlay,
            onBeginLongPressMerge: { dragScreenX in
                gestureManager.beginSegmentLongPressMerge(
                    segmentID: segmentID,
                    subtitles: context.subtitles,
                    videoState: context.videoState,
                    inputRoute: "per_block_overlay",
                    dragScreenX: dragScreenX,
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames,
                    contentOffsetX: layout.contentOffsetX,
                    pinsMidpointToPlayhead: false
                )
            },
            onUpdateLongPressMerge: { translationX, targetFrame in
                gestureManager.updateSegmentLongPressMerge(
                    segmentID: segmentID,
                    translationX: translationX,
                    targetFrame: targetFrame,
                    subtitles: context.subtitles,
                    videoState: context.videoState,
                    totalFrames: totalFrames,
                    enableMagnetSnapping:
                        editorInterfaceSettings.enableMagnetSnapping,
                    magnetSnappingStrengthStep:
                        editorInterfaceSettings.magnetSnappingStrengthStep,
                    contentWidth: layout.contentWidth,
                    contentOffsetX: layout.contentOffsetX
                )
            },
            onFinishLongPressMerge: { translationX, targetFrame in
                gestureManager.finishSegmentLongPressMerge(
                    segmentID: segmentID,
                    translationX: translationX,
                    targetFrame: targetFrame,
                    subtitles: context.subtitles,
                    videoState: context.videoState,
                    totalFrames: totalFrames,
                    enableMagnetSnapping:
                        editorInterfaceSettings.enableMagnetSnapping,
                    magnetSnappingStrengthStep:
                        editorInterfaceSettings.magnetSnappingStrengthStep,
                    contentWidth: layout.contentWidth,
                    contentOffsetX: layout.contentOffsetX
                )
            },
            onCancelLongPressMerge: {
                gestureManager.cancelSegmentLongPressMerge(segmentID: segmentID)
            },
            onBeginSurfacePan: { location in
                beginSubtitleEditModeSegmentPan(
                    at: location,
                    totalFrames: totalFrames
                )
            },
            onUpdateSurfacePan: { location, finished in
                updateSubtitleEditModeSegmentPan(
                    at: location,
                    finished: finished,
                    layout: layout,
                    totalFrames: totalFrames
                )
            }
        )
        .equatable()
        .frame(width: displayWidth, height: segmentBlockHeight)
        .position(
            x: block.segment.isGap
                ? blockLayout.startX + blockLayout.width / 2
                : blockLayout.visualX + blockLayout.visualWidth / 2,
            y: segmentCenterY
        )
        .zIndex(
            isMovePreviewBlock
                ? Double(SubtitleSegmentVisualContract.movingSegmentZ)
                : Double(SubtitleSegmentVisualContract.normalSegmentZ)
        )
    }

    var body: some View {
        let fps = context.videoState.normalizedFPS
        let _ = adaptiveCacheBudgetGeneration
        let _ = NLEReactiveBodyInstrumentationPolicy.logReactiveBodyEval(
            surface: "subtitleFrameTrackView",
            playbackClockIsPlaying: context.isPlaying
        )
        let displaySubtitles = displayRowsCache.rows(
            subtitlesRevision: context.subtitlesRevision,
            subtitles: context.subtitles,
            splitPreview: context.splitPreview,
            fps: fps
        )
        let totalFrames = max(context.timelineTotalFrames, inferredTotalFrames(for: displaySubtitles, fps: fps), 1)
        let timelineDuration = context.videoState.duration > 0
            ? context.videoState.duration
            : Double(totalFrames) / max(fps, 0.001)
        let zoomPercent = context.zoomState.wrappedValue.displayPercent
        let showsTimelineSegmentBlocks = SegmentTimelineLowZoomBlockVisibilityPolicy.showsBlocks(
            zoomPercent: zoomPercent
        )
        let allowsTimelineEditing = TimelineEditingAvailabilityPolicy.isEditingAllowed(
            showsSegmentBlocks: showsTimelineSegmentBlocks,
            zoomAllowsEditing: context.zoomState.wrappedValue.allowsTimelineEditing(
                totalDuration: timelineDuration,
                detailWindowDuration: editorInterfaceSettings.zoomWindowDurationSeconds
            ),
            hasActiveEditingSession: context.editingSubtitleID != nil
        )
        // Whole-subtitle movement is a navigation-grade interaction: unlike
        // text and boundary editing it remains available at every zoom where
        // subtitle blocks are presented.
        let allowsSubtitleSegmentMovement = showsTimelineSegmentBlocks
        // AISS parity: keep the cached overview available at every block-visible
        // zoom. Per-block pixel width and dense-focus LOD decide whether text is
        // actually legible/rendered; editing remains on its stricter threshold.
        let allowsTimelineTextOverview =
            SubtitleTimelineSegmentMaterializationPolicy.allowsTextOverview(
                showsTimelineSegmentBlocks: showsTimelineSegmentBlocks
            )
        let enforceTimelineEditingAvailability: (Bool) -> Void = { isEditingAllowed in
            guard !isEditingAllowed else { return }
            if TimelineEditingAvailabilityPolicy.shouldDismissEditor(
                isEditingAllowed: isEditingAllowed,
                hasEditingOrKeyboardContext: context.isTimelineTextEditingOrPreservingKeyboard,
                preservesSoftwareKeyboardEditingSession:
                    context.editingSubtitleID != nil
                    && context.isSoftwareKeyboardVisibleDuringEditing
            ) {
                callbacks.onDismissEditingTouch()
            }
            callbacks.onCancelSubtitleSelectionAction()
            gestureManager.clearTrackSegmentSelectionDrag()
            if gestureManager.activeBoundaryDragKey != nil {
                gestureManager.cancelBoundaryDrag()
            }
            if !allowsSubtitleSegmentMovement {
                gestureManager.clearSegmentLongPressMerge()
                if gestureManager.activeSegmentMoveDragKey != nil {
                    gestureManager.cancelSegmentMove()
                }
            }
            if gestureManager.activeSelectionMoveDragKey != nil {
                gestureManager.cancelSelectionMove()
            } else {
                callbacks.onCancelSubtitleSelectionMove()
            }
        }
        let forcedSelectionMoveState = forceSegmentSelectionMovePreview
            ? forcedSelectionMoveState(in: displaySubtitles, fps: fps)
            : nil
        let forcedSelectionMovePreviewFrameRanges = forcedSelectionMoveState.map {
            forcedSelectionMoveFrameRanges(
                for: $0,
                in: displaySubtitles,
                fps: fps,
                totalFrames: totalFrames,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
        }
        let isBoundaryWholeMovePreview = gestureManager.activeBoundaryDragKey?
            .hasSuffix("singleEdgeMove") == true
        let activeBoundaryDragSegmentID = gestureManager.dragSegmentID(
            from: gestureManager.activeBoundaryDragKey
        )
        let activeBoundaryEdge: SubtitleTimelineLiveBoundaryEdge? = {
            guard !isBoundaryWholeMovePreview else { return nil }
            switch gestureManager.dragBoundaryEdge(
                from: gestureManager.activeBoundaryDragKey
            ) {
            case .start: return .start
            case .end: return .end
            case nil: return nil
            }
        }()
        let liveBoundaryDragPreviewFrameRanges =
            gestureManager.boundaryDragPreviewFrameRanges
        let displayFrameRanges = liveBoundaryDragPreviewFrameRanges
            ?? forcedSelectionMovePreviewFrameRanges
        // Live boundary deltas belong to the retained chrome transaction, not
        // the static block cache identity. Feeding them into this generation
        // rebuilt every subtitle block and attached-handle map on each sample.
        let blockCollectionFrameRanges = forcedSelectionMovePreviewFrameRanges
        let blockCollectionGeneration = SubtitleFrameTrackCacheGeneration.blockCollection(
            subtitlesRevision: context.subtitlesRevision,
            totalFrames: totalFrames,
            fps: fps,
            displayFrameRanges: blockCollectionFrameRanges,
            splitPreview: context.splitPreview,
            forcedSelectionMovePreviewFrameRanges: forcedSelectionMovePreviewFrameRanges,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        let blockCollectionResolution = blockCollectionCache.resolveForTimelineVisibility(
            showsBlocks: showsTimelineSegmentBlocks
        ) {
            blockCollectionCache.resolve(
                generation: blockCollectionGeneration,
                displaySubtitles: displaySubtitles,
                totalFrames: totalFrames,
                fps: fps,
                displayFrameRanges: blockCollectionFrameRanges,
                splitPreview: context.splitPreview,
                forcedSelectionMovePreviewFrameRanges: forcedSelectionMovePreviewFrameRanges,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            ) {
                let blockCollection = timelineBlocks(
                    for: displaySubtitles,
                    totalFrames: totalFrames,
                    fps: fps,
                    frameRanges: blockCollectionFrameRanges
                )
                let attachedDiamondHandleKeys = SubtitleBoundaryAdjustment.attachedBoundaryHandleKeys(
                    from: displaySubtitles,
                    fps: fps,
                    frameRanges: blockCollectionFrameRanges
                )
                return SubtitleFrameTrackBlockCollectionCachePayload(
                    blockCollection: blockCollection,
                    attachedDiamondHandleKeys: attachedDiamondHandleKeys
                )
            }
        }
        let blockCollection = blockCollectionResolution.blockCollection
        let blocks = blockCollection.blocks
        let attachedDiamondHandleKeys = blockCollectionResolution.attachedDiamondHandleKeys
        let focusedCenterFrame = focusedCenterFrame(
            in: blockCollection.blocksByID,
            totalFrames: totalFrames
        )
        let preservesKeyboardOnTouch = context.isTimelineTextEditingOrPreservingKeyboard

        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
        let segmentTopY = (trackHeight / 2) - (segmentBlockHeight / 2)
        let focusesSubtitleSliceTarget = context.sliceEditTarget == .subtitle
        // IMPORTANT!! The persistent presenter owns one retained vector node
        // per visible subtitle during drag, playback and pinch. Every input
        // sample changes only frame-domain position/bounds. Text and boundary
        // arrows keep fixed screen-space sizes; horizontally scaling the old
        // subtitle page is forbidden.
        let spineSegmentSurfaceConfig: TimelineSegmentSurfaceLayerConfig? = {
            guard TimelineSegmentSurfaceLayerPolicy.isEnabled else { return nil }
            let traitCollection = UITraitCollection.current
            let handleColors = accentTheme.boundaryHandleColors
            let presentationQuality = AdaptiveResourceGovernor.shared
                .currentBudget.editorPresentationQuality
            let uiColor: (SubtitleBoundaryHandleRGB) -> UIColor = { rgb in
                UIColor(
                    red: CGFloat(rgb.red),
                    green: CGFloat(rgb.green),
                    blue: CGFloat(rgb.blue),
                    alpha: 1
                ).resolvedColor(with: traitCollection)
            }
            let mergePreviewSegmentIDs = Set(
                (gestureManager.activeBoundaryMergePreview?.coveredSegmentIDs ?? [])
                    + (context.subtitleMergeProposal?.coveredSegmentIDs ?? [])
                    + [
                        gestureManager.activeBoundaryMergePreview?.draggedSegmentID,
                        context.subtitleMergeProposal?.draggedSegmentID
                    ].compactMap { $0 }
            )
            return TimelineSegmentSurfaceLayerConfig(
                topY: segmentTopY,
                height: segmentBlockHeight,
                gapFillColor: UIColor(
                    editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.56)
                ).resolvedColor(with: traitCollection),
                subtitleFillColor: UIColor(
                    editorInterfaceSettings.palette.inactiveSegmentFill
                ).resolvedColor(with: traitCollection),
                selectedFillColor: UIColor(
                    editorInterfaceSettings.palette.selectedSubtitleSegmentFill
                ).resolvedColor(with: traitCollection),
                selectedGapFillColor: UIColor(
                    editorInterfaceSettings.palette.selectedGapFill
                ).resolvedColor(with: traitCollection),
                inactiveStrokeColor: UIColor(
                    editorInterfaceSettings.palette.inactiveSegmentStroke
                ).resolvedColor(with: traitCollection),
                gapInactiveStrokeColor: UIColor(
                    editorInterfaceSettings.palette.gapStroke
                ).resolvedColor(with: traitCollection),
                selectedStrokeColor: UIColor(
                    editorInterfaceSettings.palette.selectedSubtitleSegmentStroke
                ).resolvedColor(with: traitCollection),
                textColor: UIColor(
                    editorInterfaceSettings.palette.primaryText.opacity(0.90)
                ).resolvedColor(with: traitCollection),
                subtitleMoveFillColor: UIColor(
                    editorInterfaceSettings.palette.subtitleMoveFill
                ).resolvedColor(with: traitCollection),
                subtitleMoveTextColor: UIColor(
                    editorInterfaceSettings.palette.subtitleMoveText
                ).resolvedColor(with: traitCollection),
                gapTextColor: UIColor(
                    editorInterfaceSettings.palette.timelineSilenceAddAccent.opacity(0.92)
                ).resolvedColor(with: traitCollection),
                gapInactiveTextColor: UIColor(
                    editorInterfaceSettings.palette
                        .timelineSilenceAddInactiveAccent.opacity(0.92)
                ).resolvedColor(with: traitCollection),
                warningTextColor: UIColor(
                    editorInterfaceSettings.palette.accentWarning
                ).resolvedColor(with: traitCollection),
                recognizedVoiceTextColor: UIColor(
                    editorInterfaceSettings.palette
                        .recognizedVoiceInputTextAccent
                ).resolvedColor(with: traitCollection),
                arrowFillColor: UIColor(
                    editorInterfaceSettings.palette.boundaryArrowFill
                ).resolvedColor(with: traitCollection),
                arrowIdleFillColor: UIColor(
                    editorInterfaceSettings.palette.boundaryArrowIdleFill
                ).resolvedColor(with: traitCollection),
                arrowStrokeColor: UIColor(
                    editorInterfaceSettings.palette.boundaryArrowStroke
                ).resolvedColor(with: traitCollection),
                fontSize: EditorTextScaleMetrics.timelineFontSize(
                    for: editorInterfaceSettings
                ),
                arrowWidth: BoundaryHandleInteractionTuning.arrowVisibleWidth,
                arrowHeight: BoundaryHandleInteractionTuning.arrowVisibleHeight,
                arrowInset: BoundaryHandleInteractionTuning.arrowInteriorInset,
                displayScale: displayScale,
                surfaceHeight: trackHeight,
                diamondSize: 18,
                diamondIdleFillColor: uiColor(handleColors.diamondIdle),
                diamondSelectedFillColor: uiColor(handleColors.diamondSelected),
                diamondMergeFillColor: uiColor(handleColors.mergePreview),
                diamondStrokeColor: UIColor.black.withAlphaComponent(
                    SubtitleSegmentVisualContract.diamondOutlineOpacity
                ),
                diamondGuideColor: (editorInterfaceSettings.whiteModeEnabled
                    ? UIColor.black
                    : UIColor.white).withAlphaComponent(0.34),
                liveEditPreviewColor: UIColor(
                    editorInterfaceSettings.palette.destructiveAccent
                ).resolvedColor(with: traitCollection),
                diamondShadowsEnabled:
                    presentationQuality.decorativeOverlayEffectsEnabled,
                diamondShadowOpacityMultiplier:
                    presentationQuality.shadowOpacityMultiplier,
                sourceName: context.videoState.sourceName,
                selectedSegmentID: context.selectedSubtitleID,
                mergePreviewSegmentIDs: mergePreviewSegmentIDs,
                editorModeDiagnosticValue:
                    context.editorUIMode?.logValue ?? "phone_or_fallback",
                editorModeTransitionGenerationDiagnostic:
                    context.editorModeTransitionGeneration
            )
        }()
        // STRICT 240-HZ CONTRACT: the retained surface receives drag geometry
        // from `SubtitleTimelineCommittedPresentationCoordinator.publishLive`.
        // Never bake `displayFrameRanges` into this document snapshot again:
        // doing so rebuilt all subtitle text/fill nodes on every finger sample.
        let spineSegments: [TimelineSnapshot.Segment] =
            TimelineSegmentSurfaceLayerPolicy.isEnabled
                && showsTimelineSegmentBlocks
            ? displaySubtitles.map { segment in
                return TimelineSnapshot.Segment(
                    id: segment.id,
                    startFrame: FrameClockSync.frame(
                        for: segment.start,
                        fps: fps,
                        mode: .floor
                    ),
                    endFrame: FrameClockSync.frame(
                        for: segment.end,
                        fps: fps,
                        mode: .ceil
                    ),
                    isGap: segment.isGap,
                    text: segment.text,
                    textTone: {
                        guard context.unsavedSubtitleChanges
                            .hasTextChange(for: segment.id) else {
                            return .normal
                        }
                        return VoiceInputPlaceholderPolicy
                            .isRecognizedTranscript(segment)
                            ? .recognizedVoice
                            : .warning
                    }()
                )
            }
            : []
        let spineSegmentVersion =
            TimelineSegmentSurfaceSnapshotVersion.resolve(
                segments: spineSegments
            )
        // Built once per body evaluation and consumed twice: as the retained
        // page's materialization identity (which re-hosts the page) and, inside
        // the content closure below, as the page's suppression set. One value,
        // so a suppressed segment is always a re-hosted segment.
        let retainedContentIdentity =
            SubtitleFrameTrackRetainedContentIdentity.make(
                subtitlesRevision: context.subtitlesRevision,
                selectedSubtitleID: context.selectedSubtitleID,
                activeSubtitleID: context.activeSubtitleID,
                editingSubtitleID: context.editingSubtitleID,
                focusedEditingSubtitleID: context.focusedEditingSubtitleID,
                gestureManager: gestureManager
            )

        TimelineViewportCanvas(
            videoState: context.videoState,
            totalFrames: totalFrames,
            zoomState: context.zoomState,
            viewportState: context.viewportState,
            followsPlaybackCentered: context.followsPlaybackCentered,
            isActuallyPlaying: context.isPlaying,
            // One-finger segment semantics stay on the existing scrub/edit
            // gestures. Short body drags pan through the block-owned
            // fixed-center route, while a held body drag keeps the subtitle
            // move contract. Two-finger zoom is recognized simultaneously by
            // the canonical viewport owner even when it begins on a subtitle
            // block or an empty part of this lane.
            allowsPan: false,
            allowsPinch: true,
            showsPlayheadMarker: focusesSubtitleSliceTarget,
            // TimelinePlayheadBridgeView is the sole line owner from the clip
            // lane through the subtitle body. This canvas keeps only the
            // interactive marker so it cannot leave a second lagging tail.
            showsPlayheadLine: false,
            playheadVisualState: context.playheadVisualState,
            isPlayheadSnapped: context.isPlayheadSnapped,
            selectionFocusFrame: context.isPlaying ? nil : focusedCenterFrame,
            selectionFocusToken: context.isPlaying ? nil : context.selectionFocusToken,
            selectionFollowBehavior: context.selectionFollowBehavior,
            onUserNavigationStarted: callbacks.onUserNavigationStarted,
            diagnosticSurfaceRole: "subtitle_frame_track",
            canonicalLaneViewportWidth: canonicalLaneViewportWidth,
            retainedContentIdentity: AnyHashable(retainedContentIdentity),
            playTimePublisher: context.playTimePublisher,
            spineSegments: spineSegments,
            spineDocumentVersion: spineSegmentVersion,
            spineCommittedSubtitleRevision: context.subtitlesRevision,
            spineCanonicalSubtitleRevision:
                context.canonicalSubtitlesRevision,
            spineHasTransientSubtitlePresentation:
                context.hasTransientSubtitlePresentation,
            spineSubtitleBlocksPresented: showsTimelineSegmentBlocks,
            committedSubtitlePresentationCoordinator:
                context.committedSubtitlePresentationCoordinator,
            spineSegmentSurface: spineSegmentSurfaceConfig
        ) { layout, size in
            let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
            let segmentCenterY: CGFloat = size.height / 2
            let segmentTopY = segmentCenterY - segmentBlockHeight / 2
            let segmentBottomY = segmentCenterY + segmentBlockHeight / 2
            let topDiamondGuideHeight = max(1, segmentTopY)
            let topDiamondGuideCenterY = topDiamondGuideHeight / 2
            let bottomDiamondGuideHeight = max(1, size.height - segmentBottomY)
            let bottomDiamondGuideCenterY = segmentBottomY + bottomDiamondGuideHeight / 2
            let arrowSize = CGSize(
                width: BoundaryHandleInteractionTuning.arrowVisibleWidth,
                height: BoundaryHandleInteractionTuning.arrowVisibleHeight
            )
            let diamondSize: CGFloat = 18
            let activeDragPreviewFrameRanges = isBoundaryWholeMovePreview
                ? nil
                : gestureManager.boundaryDragPreviewFrameRanges
            let sourceFrameRangesForPreviewComparison: [UUID: SubtitleBoundaryFrameRange] = {
                guard activeDragPreviewFrameRanges != nil else { return [:] }
                return gestureManager.dragPreviewSourceFrameRanges
                    ?? SubtitleBoundaryAdjustment.frameRanges(
                        from: displaySubtitles,
                        fps: context.videoState.normalizedFPS
                    )
            }()
            let renderedBoundaryDragAdjustedSegmentIDs = changedSegmentIDs(
                sourceFrameRanges: sourceFrameRangesForPreviewComparison,
                previewFrameRanges: activeDragPreviewFrameRanges
            )
            let usesLocalizedPlaybackVisualTransaction = context.isPlaying &&
                !context.isSelectedSubtitleLoopPlaybackActive &&
                context.editingSubtitleID == nil &&
                gestureManager.activeBoundaryDragKey == nil &&
                gestureManager.activeSegmentMoveDragKey == nil &&
                gestureManager.activeSelectionMoveDragKey == nil
            // Owner directive: while playback runs the strip paints NO selection
            // chrome — not for an open editing session, not for loop playback.
            // The highlight returns on pause. Paint only: the model, the
            // scroll-follow and the materialization caches keep the real ids.
            let suppressesPlaybackHighlightChrome = context.isPlaying
            let renderedActiveSubtitleID = (usesLocalizedPlaybackVisualTransaction || suppressesPlaybackHighlightChrome)
                ? nil
                : context.activeSubtitleID
            let renderedSelectedSubtitleID = (usesLocalizedPlaybackVisualTransaction || suppressesPlaybackHighlightChrome)
                ? nil
                : gestureManager.livePresentationMovingSegmentID
                    ?? context.selectedSubtitleID
            let renderedEditingHighlightSubtitleID = SubtitleTimelineEditingHighlightPolicy.paintedEditingHighlightID(
                editingSubtitleID: context.editingSubtitleID,
                isPlaying: context.isPlaying,
                isSelectedSubtitleLoopPlaybackActive: context.isSelectedSubtitleLoopPlaybackActive
            )
            let isSegmentMaterializationMovementInFlight = context.zoomState.wrappedValue
                .isPinchInteractionActive
                || context.viewportState.wrappedValue.isPanInteractionActive
                || context.followsPlaybackCentered
                || gestureManager.activeBoundaryDragKey != nil
                || gestureManager.activeSegmentMoveDragKey != nil
                || gestureManager.activeSelectionMoveDragKey != nil
            let usesGPUResidentSubtitlePage = TimelineRenderSpinePolicy.isEnabled
                && TimelineRenderSpinePolicy.retainedPlayheadPresentationProven
                && showsTimelineSegmentBlocks
            let cacheSheddingLevel = AdaptiveResourceGovernor.shared
                .currentBudget.cacheSheddingLevel
            let isGPUResidentPageMovementInFlight = context.isPlaying
                || context.zoomState.wrappedValue.isPinchInteractionActive
                || context.viewportState.wrappedValue.isPanInteractionActive
                || gestureManager.activeBoundaryDragKey != nil
                || gestureManager.activeSegmentMoveDragKey != nil
                || gestureManager.activeSelectionMoveDragKey != nil
            // The shipping path keeps only bounded GPU-backed pages resident.
            // Full-document surface materialization remains an opt-in A/B seam;
            // semantic subtitle/clip/frame indexes are resident either way.
            let usesLowZoomFullRangeRenderWindow = SegmentTimelineLowZoomStableRenderWindowPolicy
                .usesFullRangeRenderWindow(
                    showsBlocks: showsTimelineSegmentBlocks,
                    allowsTimelineEditing: allowsTimelineEditing,
                    isPinchInteractionActive: context.zoomState.wrappedValue.isPinchInteractionActive,
                    contentWidth: layout.contentWidth,
                    cacheSheddingLevel: cacheSheddingLevel
                )
            let usesAdaptiveMaterializationWindow =
                EditorViewportWindowingFeature.isEnabled
                && !usesLowZoomFullRangeRenderWindow
            let normalRenderFrameRange: ClosedRange<Int> = {
                if usesLowZoomFullRangeRenderWindow {
                    return 0...max(1, totalFrames)
                }
                if usesAdaptiveMaterializationWindow {
                    return materializationWindowCache.resolve(
                        layout: layout,
                        totalFrames: totalFrames,
                        isMovementInFlight: isSegmentMaterializationMovementInFlight,
                        cacheSheddingLevel: cacheSheddingLevel
                    )
                }
                return SubtitleSegmentRenderWindow.visibleFrameRangeWithViewportPadding(
                    for: layout,
                    totalFrames: totalFrames
                )
            }()
            let retainedRenderWindow = retainedRenderWindowCache.resolve(
                normalFrameRange: normalRenderFrameRange,
                layout: layout,
                totalFrames: totalFrames,
                retainsDuringPlayback: usesGPUResidentSubtitlePage
                    && !usesAdaptiveMaterializationWindow
                    && context.followsPlaybackCentered
                    && context.isPlaying,
                prewarmsRetainedPlaybackWindow: usesGPUResidentSubtitlePage
                    && !usesAdaptiveMaterializationWindow
                    && SubtitleSegmentRenderWindow.prewarmsRetainedPlaybackWindow(for: layout),
                isMovementInFlight: EditorViewportWindowingFeature.isEnabled
                    && isGPUResidentPageMovementInFlight
            )
            let frameGeometry = layout.frameGeometry(totalFrames: totalFrames)
            let playbackFollowingSubtitleID: UUID? = {
                guard context.followsPlaybackCentered,
                      let activeSubtitleID = context.activeSubtitleID,
                      let activeIndex = blockCollection.blockIndexByID[activeSubtitleID],
                      blocks.indices.contains(activeIndex + 1) else {
                    return nil
                }
                return blocks[activeIndex + 1].segment.id
            }()
            let interactionPinnedIDs = renderedBoundaryDragAdjustedSegmentIDs.union(
                playbackFollowingSubtitleID.map { [$0] } ?? []
            )
            let baselinePinnedIDs = pinnedSegmentIDs(
                extraPinnedSegmentIDs: interactionPinnedIDs
            )
            let pinnedIDs: Set<UUID> = {
                guard usesLocalizedPlaybackVisualTransaction else { return baselinePinnedIDs }
                let playbackVisualIDs = Set([context.activeSubtitleID, context.selectedSubtitleID].compactMap { $0 })
                return baselinePinnedIDs.subtracting(playbackVisualIDs)
            }()
            let visibleLayoutGeneration = SubtitleFrameTrackCacheGeneration.visibleLayout(
                blockCollectionRevision: blockCollectionResolution.generation,
                renderFrameRange: retainedRenderWindow.frameRange,
                totalFrames: totalFrames,
                frameGeometry: frameGeometry,
                segmentBlockHeight: segmentBlockHeight,
                arrowSize: arrowSize,
                diamondSize: diamondSize,
                pinnedIDs: pinnedIDs,
                attachedDiamondHandleKeys: attachedDiamondHandleKeys
            )
            let visibleLayoutResolution = visibleLayoutCache.resolve(
                generation: visibleLayoutGeneration,
                blocks: blocks,
                blockLookup: blockCollection.blocksByID,
                pinnedIDs: pinnedIDs,
                attachedDiamondHandleKeys: attachedDiamondHandleKeys,
                frameGeometry: frameGeometry,
                renderFrameRange: retainedRenderWindow.frameRange,
                totalFrames: totalFrames,
                segmentBlockHeight: segmentBlockHeight,
                arrowSize: arrowSize,
                diamondSize: diamondSize,
                isRetainedWindow: retainedRenderWindow.isRetained
            )
            let visibleBlocks = visibleLayoutResolution.visibleBlocks
            let visibleBlockLayouts = visibleLayoutResolution.visibleBlockLayouts
            let visibleRealBlockLayouts = visibleBlockLayouts
            let visibleRealBlocks = visibleBlocks
            let ownedDiamondHandleKeys =
                SubtitleSharedSeamHandleOwnershipPolicy.resolve(
                    orderedRealSegments: visibleRealBlockLayouts
                        .map(\.block.segment)
                        .filter { !$0.isGap },
                    attachedBoundaryHandleKeys: attachedDiamondHandleKeys,
                    selectedSegmentID: renderedSelectedSubtitleID
                )
            let visibleTimeRange = layout.visibleTimeRange(duration: context.videoState.durationFrameTime)
            let visibleDurationSeconds = max(0, visibleTimeRange.upperBound - visibleTimeRange.lowerBound)
            // Legacy 60s-visible gate. Since the 2026-07-25 owner directive it
            // no longer decides arrow visibility (that is width-based via
            // SubtitleSegmentArrowVisibilityPolicy); it only still feeds the
            // low-zoom aggregated-fill policy and the idle dense reducer.
            let showsSegmentBoundaryArrows = visibleDurationSeconds <= BoundaryHandleInteractionTuning.maxVisibleDurationForArrows
            // Owner-approved commercial-NLE UX candidate: drag edge
            // auto-scroll. The target frame already published by the
            // gesture manager (not raw touch pixels) is the source of
            // truth so this never touches the boundary/segment-move
            // translation contracts above.
            let dragEdgeAutoScrollTargetFrame: Int? = {
                if gestureManager.activeBoundaryDragKey != nil {
                    return gestureManager.activeBoundaryDragFrame
                }
                if gestureManager.activeSegmentMoveDragKey != nil || gestureManager.activeSelectionMoveDragKey != nil {
                    return gestureManager.segmentMoveInsertionCursorFrame
                }
                return nil
            }()
            let renderedSnapFeedback = gestureManager.activeBoundarySnapFeedback ?? gestureManager.forcedBoundarySnapFeedback(
                in: visibleRealBlocks,
                totalFrames: totalFrames
            ) ?? forcedSelectionMoveState.flatMap { selection in
                forcedSelectionMovePreviewFrameRanges.flatMap { previewFrameRanges in
                    SubtitleBoundarySnapFeedback.resolveSelectionMove(
                        from: displaySubtitles,
                        selection: selection,
                        previewFrameRanges: previewFrameRanges
                    )
                }
            }
            let forcedLongPressSelectionState = forceSegmentLongPressMergePreview
                ? gestureManager.forcedSegmentSelectionAction(in: visibleRealBlocks, fps: fps, subtitles: context.subtitles)
                : nil
            let renderedOverlapSegmentIDs: Set<UUID> = {
                var visibleRealIDs: Set<UUID> = []
                visibleRealIDs.reserveCapacity(visibleRealBlocks.count)
                for block in visibleRealBlocks {
                    visibleRealIDs.insert(block.segment.id)
                }
                let shouldReuseBaseOverlaps =
                    context.splitPreview == nil &&
                    gestureManager.boundaryDragPreviewFrameRanges == nil &&
                    forcedSelectionMovePreviewFrameRanges == nil
                if shouldReuseBaseOverlaps {
                    return context.overlappingSubtitleIDs.intersection(visibleRealIDs)
                }
                return overlappingIDsForBlocks(
                    visibleBlockLayouts.map(\.block),
                    fps: context.videoState.normalizedFPS,
                    constrainedTo: gestureManager.boundaryDragPreviewFrameRanges == nil ? nil : renderedBoundaryDragAdjustedSegmentIDs
                )
            }()
            let isSegmentMoveActive = gestureManager.activeSegmentMoveDragKey != nil
                || context.subtitleSelectionMoveState != nil
            let hidesBoundaryAdjustedPreview = isSegmentMoveActive || isBoundaryWholeMovePreview
            let renderedBoundaryDragAdjustedSegmentIDsForDisplay = (activeDragPreviewFrameRanges == nil || hidesBoundaryAdjustedPreview)
                ? Set<UUID>()
                : renderedBoundaryDragAdjustedSegmentIDs
            let renderedLongPressSelectionIDs = resolvedLongPressSelectionIDs(
                forcedSelectionMoveState: forcedSelectionMoveState,
                forcedLongPressSelectionState: forcedLongPressSelectionState
            )
            let renderedMovePreviewSegmentIDs: Set<UUID> = {
                var ids = Set<UUID>()
                if let id = gestureManager.dragSegmentID(from: gestureManager.activeSegmentMoveDragKey) {
                    ids.insert(id)
                }
                if let id = gestureManager.dragSegmentID(from: gestureManager.activeSelectionMoveDragKey) {
                    ids.insert(id)
                }
                if let selection = context.subtitleSelectionMoveState {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if let selection = forcedSelectionMoveState {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if gestureManager.activeSegmentMoveDragKey != nil,
                   let selection = gestureManager.activeSegmentLongPressSelectionAction {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                return ids
            }()
            // Read from the materialization identity, never recomputed here.
            // This page only exists on screen in the version the identity
            // materialized, so any set the identity does not carry would be a
            // suppression the retained host never re-hosts for.
            let wholeSegmentMoveCanonicalHiddenSegmentIDs =
                retainedContentIdentity.wholeSegmentMoveSuppressedSegmentIDs
            // Owner P0-2 (device 00.00.27 (28)): the STATIC raster bakes the
            // long-press selection band into its primitives, and the baked
            // band at the ORIGINAL frame range survived the whole-move
            // suppression — the blue afterimage the owner keeps seeing.
            // Feeding the static signature/factory a selection set with the
            // move-hidden segments subtracted re-rasters without the band on
            // the first move input (the signature change is the trigger).
            let staticLongPressSelectionIDs =
                wholeSegmentMoveCanonicalHiddenSegmentIDs.isEmpty
                ? renderedLongPressSelectionIDs
                : renderedLongPressSelectionIDs.subtracting(
                    wholeSegmentMoveCanonicalHiddenSegmentIDs
                )
            // CORE UX FEATURE: keep merge-candidate highlight visible during drag and while the merge popup is open.
            // Do not remove without explicit product sign-off.
            let renderedMergePreviewCandidateSegmentIDs = Set(
                (gestureManager.activeBoundaryMergePreview?.coveredSegmentIDs ?? []) +
                (context.subtitleMergeProposal?.coveredSegmentIDs ?? [])
            )
            let isSingleSegmentMoveActive = gestureManager.activeSegmentMoveDragKey != nil
            let isGapCandidateInSegmentMove = isSingleSegmentMoveActive
                && gestureManager.segmentMoveSuppressesGapCandidateAttachment
                && renderedSnapFeedback?.candidateKind != "subtitle"
            let renderedSnapFeedbackFrame = isSingleSegmentMoveActive
                ? SubtitleTrackSnapGuideFramePolicy.segmentMoveGuideFrame(
                    isGapCandidateInSegmentMove: isGapCandidateInSegmentMove,
                    insertionCursorFrame: gestureManager.segmentMoveInsertionCursorFrame
                )
                : SubtitleTrackSnapGuideFramePolicy.resolvedFrame(
                    isGapCandidateInSegmentMove: isGapCandidateInSegmentMove,
                    isSingleSegmentMoveActive: isSingleSegmentMoveActive,
                    snapFeedback: renderedSnapFeedback,
                    activeBoundaryDragFrame: gestureManager.activeBoundaryDragFrame,
                    sourceFrameRanges: sourceFrameRangesForPreviewComparison,
                    previewFrameRanges: activeDragPreviewFrameRanges
                )
            let selectionResolutionContext = gestureManager.cachedSelectionResolutionContext
                ?? SubtitleSegmentSelectionActionState.ResolutionContext(
                    from: context.subtitles,
                    fps: context.videoState.normalizedFPS
                )

            let cancelSegmentSelectionGesture = SpatialTapGesture(count: 1)
                .onEnded { value in
                    guard allowsTimelineEditing,
                          subtitleTrackInteractionState.allowsSubtitleTrackGestures else { return }
                    let segmentHit = segmentForLocation(
                        value.location,
                        in: visibleRealBlocks,
                        layout: layout,
                        totalFrames: totalFrames,
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight
                    )
                    guard segmentHit?.isOnSegment != true else { return }
                    gestureManager.clearTrackSegmentSelectionDrag()
                    gestureManager.clearSegmentLongPressMerge()
                    callbacks.onCancelSubtitleSelectionAction()
                    callbacks.onCancelSubtitleSelectionMove()
                }

            let segmentSweepSelectionGesture = DragGesture(
                minimumDistance: 8,
                coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
            )
            .onChanged { value in
                guard allowsTimelineEditing,
                      subtitleTrackInteractionState.allowsSubtitleTrackGestures else { return }
                guard isSweepGestureAllowed else { return }
                guard gestureManager.activeBoundaryDragKey == nil,
                      gestureManager.activeSegmentMoveDragKey == nil,
                      gestureManager.activeSelectionMoveDragKey == nil else {
                    return
                }
                if !gestureManager.isDragSelectionActive {
                    let isNearBoundary = visibleRealBlockLayouts.contains { blockLayout in
                        let startDiff = abs(value.startLocation.x - blockLayout.startX)
                        let endDiff = abs(value.startLocation.x - blockLayout.endX)
                        let threshold: CGFloat = 36.0
                        return startDiff <= threshold || endDiff <= threshold
                    }
                    if isNearBoundary {
                        isSweepGestureAllowed = false
                        return
                    }
                }
                let segmentCenterYRange = (
                    lower: segmentCenterY - segmentBlockHeight / 2 - 2,
                    upper: segmentCenterY + segmentBlockHeight / 2 + 2
                )
                guard value.location.y >= segmentCenterYRange.lower && value.location.y <= segmentCenterYRange.upper else { return }
                let targetFrame = layout.frame(atViewportX: value.location.x, totalFrames: totalFrames)
                let clampedTargetFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
                if !gestureManager.isDragSelectionActive {
                    guard let anchorSegmentID = segmentIDForLocation(
                        value.startLocation,
                        in: visibleRealBlocks,
                        layout: layout,
                        totalFrames: totalFrames,
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight
                    ) else {
                        return
                    }
                    callbacks.onCancelSubtitleSelectionMove()
                    let selection = resolveTrackSegmentSelectionState(
                        anchorSegmentID: anchorSegmentID,
                        targetFrame: clampedTargetFrame,
                        resolutionContext: selectionResolutionContext
                    )
                    guard let selection else { return }
                    let transaction = Transaction(animation: nil)
                    gestureManager.updateSegmentDragSelection(selection, animated: false)
                    callbacks.onTouchSelectSubtitleSegment(selection.anchorSegmentID)
                    gestureManager.isDragSelectionActive = true
                    withTransaction(transaction) {
                        gestureManager.dragSelectionAnchorSegmentID = anchorSegmentID
                        gestureManager.dragSelectionLastTargetFrame = clampedTargetFrame
                    }
                    return
                }
                guard let anchorSegmentID = gestureManager.dragSelectionAnchorSegmentID else { return }
                guard gestureManager.dragSelectionLastTargetFrame != clampedTargetFrame else { return }
                gestureManager.dragSelectionLastTargetFrame = clampedTargetFrame
                let selection = resolveTrackSegmentSelectionState(
                    anchorSegmentID: anchorSegmentID,
                    targetFrame: clampedTargetFrame,
                    resolutionContext: selectionResolutionContext
                )
                guard let selection else {
                    gestureManager.clearTrackSegmentSelectionDrag()
                    return
                }
                gestureManager.updateSegmentDragSelection(selection, animated: false)
            }
            .onEnded { _ in
                isSweepGestureAllowed = true
                guard allowsTimelineEditing,
                      subtitleTrackInteractionState.allowsSubtitleTrackGestures else {
                    gestureManager.clearTrackSegmentSelectionDrag()
                    return
                }
                defer {
                    if let selection = gestureManager.activeSegmentDragSelectionAction,
                       selection.selectionCount >= 2 {
                        callbacks.onRequestSubtitleSelectionActionFromDrag(selection)
                    }
                    gestureManager.clearTrackSegmentSelectionDrag()
                }
                guard gestureManager.activeSegmentDragSelectionAction?.selectionCount ?? 0 >= 2 else { return }
            }
            let c114InteractionCriticalSegmentIDs: Set<UUID> = {
                var ids = Set<UUID>()
                if let activeSubtitleID = context.activeSubtitleID {
                    ids.insert(activeSubtitleID)
                }
                if let selectedSubtitleID = context.selectedSubtitleID {
                    ids.insert(selectedSubtitleID)
                }
                if let editingSubtitleID = context.editingSubtitleID {
                    ids.insert(editingSubtitleID)
                }
                ids.formUnion(renderedOverlapSegmentIDs)
                ids.formUnion(renderedBoundaryDragAdjustedSegmentIDsForDisplay)
                ids.formUnion(renderedLongPressSelectionIDs)
                ids.formUnion(renderedMovePreviewSegmentIDs)
                ids.formUnion(renderedMergePreviewCandidateSegmentIDs)
                if let selection = context.subtitleSelectionActionState {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if let selection = context.subtitleSelectionMoveState {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if let selection = gestureManager.activeSegmentDragSelectionAction {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if let selection = gestureManager.activeSegmentLongPressSelectionAction {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if let id = gestureManager.dragSegmentID(from: gestureManager.activeBoundaryDragKey) {
                    ids.insert(id)
                }
                if let id = gestureManager.dragSegmentID(from: gestureManager.activeSegmentMoveDragKey) {
                    ids.insert(id)
                }
                if let id = gestureManager.dragSegmentID(from: gestureManager.activeSelectionMoveDragKey) {
                    ids.insert(id)
                }
                return ids
            }()
            let lodCoalescingMultiplier = CGFloat(
                AdaptiveResourceGovernor.shared.currentBudget
                    .editorPresentationQuality
                    .timelineLODCoalescingMultiplier
            )
            let staticRenderPreparation = staticRenderPreparationCache.resolve(
                key: SubtitleFrameTrackStaticRenderPreparationKey(
                    visibleLayoutRevision: visibleLayoutResolution.generation,
                    segmentCenterY: segmentCenterY,
                    segmentBlockHeight: segmentBlockHeight,
                    allowsTimelineEditing: allowsTimelineEditing,
                    contentWidth: layout.contentWidth,
                    duration: context.videoState.duration,
                    displayScale: displayScale,
                    lodCoalescingMultiplier: lodCoalescingMultiplier,
                    interactionCriticalSegmentIDs: c114InteractionCriticalSegmentIDs,
                    overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                    boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                    longPressSelectedSegmentIDs: staticLongPressSelectionIDs,
                    mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs,
                    usesWhiteMode: editorInterfaceSettings.whiteModeEnabled
                )
            ) {
                let visibleRenderBlocks: [SegmentTimelineRenderBlock] = visibleBlockLayouts.map { blockLayout in
                    let resolvedWidth = max(2, abs(blockLayout.endX - blockLayout.startX))
                    let resolvedX = min(blockLayout.startX, blockLayout.endX)
                    return SegmentTimelineRenderBlock(
                        id: blockLayout.id,
                        segment: blockLayout.block.segment,
                        rect: CGRect(
                            x: resolvedX,
                            y: segmentCenterY - segmentBlockHeight / 2,
                            width: resolvedWidth,
                            height: segmentBlockHeight
                        )
                    )
                }
                // #6 C/E low-zoom LOD (dark-flagged): quantize sub-pixel x-edges
                // and coalesce adjacent same-kind sub-pixel runs for the static
                // pipeline only (signature, fill primitives, canvas draw).
                let visualGroupingEnabled = SegmentTimelineReadOnlyVisualGroupingPolicy.isEnabled(
                    allowsTimelineEditing: allowsTimelineEditing,
                    visibleBlockCount: visibleRenderBlocks.count,
                    pixelsPerSecond: CGFloat(layout.contentWidth)
                        / CGFloat(max(context.videoState.duration, 0.001))
                        * max(1, displayScale)
                )
                let staticRenderBlocks: [SegmentTimelineRenderBlock] = SegmentTimelineLowZoomLODWiring.isEnabled
                    ? SegmentTimelineLowZoomLODWiring.staticRenderBlocks(
                        renderBlocks: visibleRenderBlocks,
                        displayScale: displayScale,
                        disablesCoalescing: !renderedMergePreviewCandidateSegmentIDs.isEmpty,
                        lodCoalescingMultiplier: lodCoalescingMultiplier,
                        visualGroupingMaxGap: visualGroupingEnabled
                            ? SegmentTimelineReadOnlyVisualGroupingPolicy.maximumPointGap(displayScale: displayScale)
                            : 0,
                        preservedIDs: c114InteractionCriticalSegmentIDs
                    )
                    : visibleRenderBlocks
                let signature = SegmentTimelineStaticRenderSignature.make(
                    renderBlocks: staticRenderBlocks,
                    activeSubtitleID: nil,
                    selectedSubtitleID: nil,
                    editingSubtitleID: nil,
                    mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs,
                    usesWhiteMode: editorInterfaceSettings.whiteModeEnabled
                )
                let fillPrimitives = SubtitleSegmentTrackStaticFillPrimitiveFactory.primitives(
                    renderBlocks: staticRenderBlocks,
                    overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                    boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                    longPressSelectedSegmentIDs: staticLongPressSelectionIDs,
                    mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs,
                    usesWhiteMode: editorInterfaceSettings.whiteModeEnabled,
                    palette: editorInterfaceSettings.palette,
                    displayScale: displayScale
                )
                return SubtitleFrameTrackStaticRenderPreparationPayload(
                    visibleRenderBlocks: visibleRenderBlocks,
                    staticRenderBlocks: staticRenderBlocks,
                    staticRenderSignature: signature,
                    staticFillPrimitives: fillPrimitives
                )
            }
            let visibleRenderBlocks = staticRenderPreparation.payload.visibleRenderBlocks
            let staticRenderBlocks = staticRenderPreparation.payload.staticRenderBlocks
            let viewportOverdrawDiagnostics = SegmentTimelineViewportOverdrawDiagnostics(
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth,
                contentOffsetX: layout.contentOffsetX,
                fullWidthTimelineLayerCount: 4
            )
            let viewportLayerClipDiagnostics = gpuResidentPageCache.resolve(
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth,
                contentOffsetX: layout.contentOffsetX,
                sourceFullWidthTimelineLayerCount: 4,
                clippedTimelineLayerCount: 4,
                hitTestOverlayPreserved: true,
                isEnabled: TimelineRenderSpinePolicy.isEnabled
                    && TimelineRenderSpinePolicy
                        .retainedPlayheadPresentationProven,
                retainedPageResolution: layout.retainedPageResolution
            )
            // 668: the clipping window's origin is subtracted from every rect
            // this page draws and added back as the layer's own offset, so
            // snapping it to the device pixel grid moves nothing on screen —
            // it only stops the window from handing a fractional phase back to
            // the pixel-aligned static fill and text artwork inside it.
            let viewportLayerOriginX = SegmentTimelineStaticTextRectPolicy
                .pixelAlignedOriginX(
                    viewportLayerClipDiagnostics.layerOriginX,
                    displayScale: displayScale
                )
            let viewportLayerWidth = viewportLayerClipDiagnostics.layerWidth
            let viewportSurfaceTolerance = 1 / max(1, displayScale)
            let normalC125StaticTextSourceWindow: SegmentTimelineViewportStaticTextSourceWindow = {
                if usesLowZoomFullRangeRenderWindow {
                    return SegmentTimelineViewportStaticTextSourceWindow(
                        minX: 0,
                        maxX: layout.contentWidth
                    )
                }
                return SegmentTimelineViewportStaticTextSourcePruningPolicy.sourceWindow(
                    viewportMinX: viewportLayerOriginX,
                    viewportWidth: viewportLayerWidth,
                    contentWidth: layout.contentWidth,
                    // The viewport layer is already a four-screen resident
                    // page. A second proportional pad would inflate this to
                    // twelve screens and defeat bounded GPU residency.
                    viewportPaddingCount: 0
                )
            }()
            let c125StaticTextSourceWindow = staticTextSourceWindowCache.resolve(
                normalWindow: normalC125StaticTextSourceWindow,
                // Retention padding is expressed in real viewports, not in
                // four-screen GPU pages.
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth,
                retainsDuringPlayback: usesGPUResidentSubtitlePage
                    && isGPUResidentPageMovementInFlight
            )
            // Text focus-LOD (#6 lever, dark-flagged): above the density
            // threshold only playhead-window/focused segments keep text;
            // nil leaves the legacy every-legible-block behavior.
            let textFocusRenderingIDs: Set<UUID>? = {
                guard SegmentTimelineTextFocusLODWiring.isEnabled,
                      SegmentTimelineTextFocusLODPolicy.isActive(
                          visibleBlockCount: visibleBlockLayouts.count,
                          activationBlockCount: SegmentTimelineTextFocusLODWiring.activationBlockCount
                      ) else { return nil }
                let halfSpanFrames = SegmentTimelineTextFocusLODWiring.focusHalfSpanFrames(fps: fps)
                let quantizedFrame = SegmentTimelineTextFocusLODWiring.quantizedFocusFrame(
                    currentFrame: context.videoState.currentFrame,
                    halfSpanFrames: halfSpanFrames
                )
                let lodBlocks = visibleBlockLayouts.map { blockLayout in
                    SegmentTimelineTextFocusLODPolicy.Block(
                        id: blockLayout.block.segment.id,
                        lowerFrame: blockLayout.block.startFrame,
                        upperFrame: blockLayout.block.endFrame,
                        width: blockLayout.block.segment.isGap
                            ? blockLayout.width
                            : blockLayout.visualWidth
                    )
                }
                return SegmentTimelineTextFocusLODPolicy.textRenderingIDs(
                    blocks: lodBlocks,
                    currentFrame: quantizedFrame,
                    focusHalfSpanFrames: halfSpanFrames,
                    // Legibility is already owned by shouldRenderText's
                    // width gate downstream; this pass only narrows focus.
                    minTextWidth: 0,
                    focusedIDs: c114InteractionCriticalSegmentIDs,
                    activationBlockCount: SegmentTimelineTextFocusLODWiring.activationBlockCount
                )
            }()
            let timelineFontSize = EditorTextScaleMetrics.timelineFontSize(for: editorInterfaceSettings)
            let textLayoutPassCacheResolution = SubtitleTimelineSegmentMaterializationPolicy
                .materializesText(allowsTextOverview: allowsTimelineTextOverview)
                ? cachedTextLayoutPassResolution(
                    visibleLayoutRevision: visibleLayoutResolution.generation,
                    visibleBlockLayouts: visibleBlockLayouts,
                    sourceWindow: c125StaticTextSourceWindow,
                    criticalSegmentIDs: c114InteractionCriticalSegmentIDs,
                    timelineFontSize: timelineFontSize,
                    textFocusRenderingIDs: textFocusRenderingIDs
                )
                : emptyOverviewTextLayoutPassResolution(
                    visibleLayoutRevision: visibleLayoutResolution.generation,
                    sourceWindow: c125StaticTextSourceWindow,
                    timelineFontSize: timelineFontSize
                )
            let c125StaticTextSourceResolution = textLayoutPassCacheResolution.staticTextSourceResolution
            let resolvedTextLayoutPass = textLayoutPassCacheResolution.textLayoutPass
            let textLayoutDiagnostics = resolvedTextLayoutPass.diagnostics
            let staticRenderSignature = staticRenderPreparation.payload.staticRenderSignature
            // Static-surface rebuild authorities, geometry-free by construction.
            // The old `.onChange(of: staticRenderSignature)` gate compared an
            // array of up to 575 rect-carrying blocks on every body evaluation
            // and reported every zoom/pan step as `reason = "geometry"`. This
            // key is all scalars, so the gate is O(1), and zoom/pan land in
            // dedicated placement members that never rebuild anything.
            let staticSurfaceRebuildKey = SegmentTimelineStaticSurfaceRebuildKey.make(
                signature: staticRenderSignature,
                contentRevision: blockCollectionResolution.generation,
                paletteIdentity: editorInterfaceSettings.paletteIdentity,
                fontSize: timelineFontSize,
                viewportWidth: layout.viewportWidth,
                viewportHeight: size.height,
                segmentBlockHeight: segmentBlockHeight,
                displayScale: displayScale,
                allowsTimelineEditing: allowsTimelineEditing,
                lodCoalescingMultiplier: lodCoalescingMultiplier,
                contentWidth: layout.contentWidth
            )
            let localizedPlaybackVisualPrimitives: [SubtitleFrameTrackLocalizedPlaybackVisualPrimitive] = visibleBlockLayouts.compactMap { blockLayout in
                let rect = SegmentTimelineDynamicFillOverlayPolicy.pixelAlignedOverlayRect(
                    x: blockLayout.block.segment.isGap ? blockLayout.startX : blockLayout.visualX,
                    centerY: segmentCenterY,
                    width: blockLayout.block.segment.isGap ? blockLayout.width : blockLayout.visualWidth,
                    height: segmentBlockHeight,
                    displayScale: displayScale
                )
                return SubtitleFrameTrackLocalizedPlaybackVisualPrimitive(
                    id: blockLayout.id,
                    segment: blockLayout.block.segment,
                    rect: rect
                )
            }
            let dynamicFillOverlayPrimitives: [SubtitleFrameTrackDynamicFillOverlayPrimitive] = visibleBlockLayouts.compactMap { blockLayout in
                guard SegmentTimelineDynamicFillOverlayPolicy.shouldDrawDynamicFill(
                    segment: blockLayout.block.segment,
                    activeSubtitleID: renderedActiveSubtitleID,
                    selectedSubtitleID: renderedSelectedSubtitleID,
                    editingSubtitleID: renderedEditingHighlightSubtitleID,
                    mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs
                ) else { return nil }
                let overlayX = blockLayout.block.segment.isGap ? blockLayout.startX : blockLayout.visualX
                let overlayWidth = blockLayout.block.segment.isGap ? blockLayout.width : blockLayout.visualWidth
                let overlayRect = SegmentTimelineDynamicFillOverlayPolicy.pixelAlignedOverlayRect(
                    x: overlayX,
                    centerY: segmentCenterY,
                    width: overlayWidth,
                    height: segmentBlockHeight,
                    displayScale: displayScale
                )
                return SubtitleFrameTrackDynamicFillOverlayPrimitive(
                    id: blockLayout.id,
                    segment: blockLayout.block.segment,
                    rect: overlayRect,
                    drawsStartEdge: {
                        let key = SubtitleBoundaryHandleKey(
                            segmentID: blockLayout.block.segment.id,
                            edge: .start
                        )
                        return !attachedDiamondHandleKeys.contains(key)
                            || ownedDiamondHandleKeys.contains(key)
                    }(),
                    drawsEndEdge: {
                        let key = SubtitleBoundaryHandleKey(
                            segmentID: blockLayout.block.segment.id,
                            edge: .end
                        )
                        return !attachedDiamondHandleKeys.contains(key)
                            || ownedDiamondHandleKeys.contains(key)
                    }()
                )
            }
            let dynamicOverlayDiagnostics = SegmentTimelineDynamicOverlayDiagnostics(
                dynamicFillOverlayCount: dynamicFillOverlayPrimitives.count,
                subtitleTailOverlayCount: 0,
                playheadOverlayCount: 0,
                frameTimeWidgetOverlayCount: context.showsPlayheadLine
                    && editorInterfaceSettings.showsTimeFrameWidget
                    && editorInterfaceSettings.timeFrameWidgetLocation == .playhead ? 1 : 0,
                subtitlePreviewWidgetOverlayCount: context.showsPlayheadLine && editorInterfaceSettings.showsSubtitlePreviewWidget ? 1 : 0
            )
            let localizedPlaybackPrimitiveCount: Int = {
                guard usesLocalizedPlaybackVisualTransaction,
                      let activeSubtitleID = context.activeSubtitleID else { return 0 }
                return localizedPlaybackVisualPrimitives.filter { $0.id == activeSubtitleID }.count
            }()
            let c116StaticTextLayerExclusionIDs: Set<UUID> = {
                var ids = Set<UUID>()
                if let editingSubtitleID = context.editingSubtitleID {
                    ids.insert(editingSubtitleID)
                }
                ids.formUnion(renderedBoundaryDragAdjustedSegmentIDsForDisplay)
                ids.formUnion(renderedLongPressSelectionIDs)
                ids.formUnion(renderedMergePreviewCandidateSegmentIDs)
                if let selection = context.subtitleSelectionActionState {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if let selection = context.subtitleSelectionMoveState {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if let selection = gestureManager.activeSegmentDragSelectionAction {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if let selection = gestureManager.activeSegmentLongPressSelectionAction {
                    ids.formUnion(selection.selectedSegmentIDs)
                }
                if let id = gestureManager.dragSegmentID(from: gestureManager.activeBoundaryDragKey) {
                    ids.insert(id)
                }
                if let id = gestureManager.dragSegmentID(from: gestureManager.activeSegmentMoveDragKey) {
                    ids.insert(id)
                }
                if let id = gestureManager.dragSegmentID(from: gestureManager.activeSelectionMoveDragKey) {
                    ids.insert(id)
                }
                return ids
            }()
            // Resolved BEFORE any raster work so the pass that will never be
            // drawn is never paid for. Same inputs as the ownership decision
            // used below to mount the fill/text layers.
            let retainedVectorGeometryIsReady =
                TimelineSegmentSurfaceLayerPolicy.isEnabled
                && layout.viewportWidth > 1
                && layout.contentWidth > 1
                && segmentBlockHeight > 1
            let swiftUIPageBuildsBaseArtwork =
                SubtitleLaneBasePresentationOwnerPolicy
                    .swiftUIPageBuildsBaseArtwork(
                        vectorSceneEnabled:
                            retainedVectorGeometryIsReady
                    )
            // Static-text bodies the retained vector scene owns, i.e. exactly
            // the segments the c116 raster pass would have produced a tile for.
            // Counted directly instead of via `tiles.count` so the reducer
            // partition below keeps its shipping input when the raster pass is
            // skipped. The A/B-off lane never evaluates it and keeps reading
            // its own tiles.
            let c116RetainedStaticTextBodyCount = swiftUIPageBuildsBaseArtwork
                ? 0
                : c125StaticTextSourceResolution
                .blockLayouts
                .reduce(into: 0) { count, blockLayout in
                    let segment = blockLayout.block.segment
                    guard !segment.isGap,
                          !c116StaticTextLayerExclusionIDs
                            .contains(segment.id),
                          resolvedTextLayoutPass
                            .displayLinesBySegmentID[segment.id] != nil else {
                        return
                    }
                    count += 1
                }
            // A/B-off lane only. Under retained vector ownership these tiles
            // and pages are BUILT and then never drawn (the layers below are
            // mounted only when `swiftUIPageBuildsBaseArtwork`), so an edit-mode
            // entry paid a full `first_render` rasterisation for artwork that
            // has no visible owner.
            let c116StaticTextPrimitives: [SegmentTimelineStaticTextPrimitive] = swiftUIPageBuildsBaseArtwork
                ? c125StaticTextSourceResolution.blockLayouts.compactMap { blockLayout in
                let segment = blockLayout.block.segment
                guard !segment.isGap,
                      !c116StaticTextLayerExclusionIDs.contains(segment.id),
                      let displayLines = resolvedTextLayoutPass.displayLinesBySegmentID[segment.id] else {
                    return nil
                }
                let displayWidth = max(1, blockLayout.visualWidth)
                let textEdgeInset = SubtitleSegmentTextSafeAreaPolicy.edgeInset(
                    segmentWidth: displayWidth,
                    arrowInset: blockLayout.arrowInset,
                    arrowWidth: arrowSize.width
                )
                return SegmentTimelineStaticTextPrimitive(
                    id: segment.id,
                    rect: CGRect(
                        x: blockLayout.visualX,
                        y: segmentCenterY - segmentBlockHeight / 2,
                        width: displayWidth,
                        height: segmentBlockHeight
                    ),
                    // Retained/static rendering must preserve the explicit
                    // Shift+Enter rows exactly like the live SwiftUI tile.
                    // Flattening here made the segment collapse back to one
                    // line as soon as it entered the rasterized fast path.
                    displayLines: TimelineSubtitleSegmentTextPresentationPolicy
                        .retainedStaticDisplayLines(displayLines),
                    hasUnsavedTextChange: context.unsavedSubtitleChanges.hasTextChange(for: segment.id),
                    hasRecognizedVoiceInputText: VoiceInputPlaceholderPolicy.isRecognizedTranscript(segment),
                    edgeInset: textEdgeInset
                )
            }
                : []
            // Passing the empty set keeps the cache instances alive and
            // releases the raster bytes they can no longer draw, instead of
            // holding a page nothing composites.
            let c116StaticTextRasterResolution = staticTextRasterCache.resolveTiles(
                primitives: c116StaticTextPrimitives,
                fontSize: EditorTextScaleMetrics.timelineFontSize(for: editorInterfaceSettings),
                displayScale: displayScale,
                primaryTextColor: editorInterfaceSettings.palette.primaryText,
                warningTextColor: editorInterfaceSettings.palette.accentWarning,
                recognizedVoiceTextColor: editorInterfaceSettings.palette.recognizedVoiceInputTextAccent
            )
            let c119StaticTextSurfaceResolution = staticTextSurfaceCache.resolveSurfaces(
                tiles: c116StaticTextRasterResolution.tiles,
                displayScale: displayScale
            )
            let c122StaticFillPrimitives = swiftUIPageBuildsBaseArtwork
                ? staticRenderPreparation.payload.staticFillPrimitives
                : []
            // IMPORTANT!! This is settled/fallback artwork only. During pinch
            // the old subtitle page is hidden and the retained vector host
            // redraws block bounds with fixed-size text/arrows. No input frame
            // may re-raster or horizontally scale this fallback surface.
            let c122StaticFillSurfaceResolution = staticFillSurfaceCache.resolveSurfaces(
                primitives: c122StaticFillPrimitives,
                displayScale: displayScale,
                generation: staticRenderPreparation.generation,
                movementRetention: SegmentTimelineStaticSurfaceTransformWiring.isEnabled
                    ? .init(
                        signature: staticRenderSignature,
                        contentWidth: layout.contentWidth,
                        isMovementInFlight: context.zoomState.wrappedValue.isPinchInteractionActive
                    )
                    : nil
            )
            let c116StaticTextLayerSegmentIDs = Set(c116StaticTextRasterResolution.tiles.map(\.id))
            // Retained ownership feeds the reducer the retained-side body
            // count; the A/B-off lane keeps reading the tiles it actually
            // rastered, so both arms produce the same partition input.
            let c116SkippedInteractiveTextBodyCount = max(
                0,
                textLayoutDiagnostics.staticTextBlockCount
                    - (
                        swiftUIPageBuildsBaseArtwork
                            ? c116StaticTextRasterResolution.tiles.count
                            : c116RetainedStaticTextBodyCount
                    )
            )
            let viewportStaticTextSourceRect = CGRect(
                x: viewportLayerOriginX,
                y: 0,
                width: viewportLayerWidth,
                height: size.height
            )
            .insetBy(dx: -viewportSurfaceTolerance, dy: -viewportSurfaceTolerance)
            let c124ViewportStaticTextSurfaces = c119StaticTextSurfaceResolution.surfaces.filter { surface in
                surface.rect.intersects(viewportStaticTextSourceRect)
            }
            let viewportStaticTextSurfacePruningDiagnostics = SegmentTimelineViewportStaticTextSurfacePruningDiagnostics(
                resolvedSurfaceCount: c119StaticTextSurfaceResolution.surfaces.count,
                drawnSurfaceCount: c124ViewportStaticTextSurfaces.count,
                viewportMinX: viewportLayerOriginX,
                viewportMaxX: viewportLayerOriginX + viewportLayerWidth
            )
            let retainedStaticTextLayerDiagnostics = SegmentTimelineRetainedStaticTextLayerDiagnostics(
                isActive: !c116StaticTextRasterResolution.tiles.isEmpty,
                primitiveCount: c116StaticTextRasterResolution.tiles.count,
                swiftUIStaticTextBodyCount: c116SkippedInteractiveTextBodyCount,
                skippedInteractiveTextBodyCount: c116SkippedInteractiveTextBodyCount,
                displayLineCount: c116StaticTextPrimitives.reduce(0) { $0 + $1.displayLines.count },
                rasterCacheLookupCount: c116StaticTextRasterResolution.lookupCount,
                rasterCacheHitCount: c116StaticTextRasterResolution.hitCount,
                rasterCacheMissCount: c116StaticTextRasterResolution.missCount,
                rasterCacheFallbackRenderCount: c116StaticTextRasterResolution.fallbackRenderCount,
                rasterCacheEvictionCount: c116StaticTextRasterResolution.evictionCount,
                stabilityKey: c116StaticTextRasterResolution.stabilityKey,
                compositedSurfaceCount: c119StaticTextSurfaceResolution.surfaces.count,
                compositedSurfaceDrawCount: c124ViewportStaticTextSurfaces.count,
                compositedSurfaceSourceTileCount: c119StaticTextSurfaceResolution.sourceTileCount,
                surfaceCacheLookupCount: c119StaticTextSurfaceResolution.lookupCount,
                surfaceCacheHitCount: c119StaticTextSurfaceResolution.hitCount,
                surfaceCacheMissCount: c119StaticTextSurfaceResolution.missCount,
                surfaceCacheRebuildCount: c119StaticTextSurfaceResolution.rebuildCount,
                surfaceCacheFallbackRenderCount: c119StaticTextSurfaceResolution.fallbackRenderCount,
                surfaceCacheEvictionCount: c119StaticTextSurfaceResolution.evictionCount,
                surfaceCacheStabilityKey: c119StaticTextSurfaceResolution.stabilityKey
            )
            let hasActiveTrackGestureForIdleReducer = gestureManager.activeBoundaryDragKey != nil ||
                gestureManager.activeSegmentMoveDragKey != nil ||
                gestureManager.activeSelectionMoveDragKey != nil ||
                gestureManager.activeSegmentLongPressSelectionAction != nil ||
                gestureManager.activeSegmentDragSelectionAction != nil
            let isC114IdleDenseReducerActive = SegmentTimelineDensePrimitiveReducerPolicy.isActiveAtIdle(
                isPlaying: context.isPlaying,
                isSubtitleEditModeActive: preservesKeyboardOnTouch,
                hasActiveTrackGesture: hasActiveTrackGestureForIdleReducer,
                showsBoundaryArrowHandles: showsSegmentBoundaryArrows,
                visibleBlockCount: visibleBlockLayouts.count,
                staticTextBlockCount: retainedStaticTextLayerDiagnostics.swiftUIStaticTextBodyCount,
                editingTextBlockCount: textLayoutDiagnostics.editingTextBlockCount,
                viewportWidth: layout.viewportWidth
            )
            let isC114DensePrimitiveReducerActive = SegmentTimelineDensePrimitiveReducerPolicy.isActive(
                isPlaying: context.isPlaying,
                usesLocalizedPlaybackVisualTransaction: usesLocalizedPlaybackVisualTransaction,
                visibleBlockCount: visibleBlockLayouts.count,
                staticTextBlockCount: retainedStaticTextLayerDiagnostics.swiftUIStaticTextBodyCount,
                editingTextBlockCount: textLayoutDiagnostics.editingTextBlockCount
            ) || isC114IdleDenseReducerActive
            let c114PrimitivePartition: (
                interactive: [VisibleBlockLayout],
                hitTestOnly: [VisibleBlockLayout],
                visibleInteractionCriticalCount: Int
            ) = {
                guard allowsTimelineEditing else {
                    return (
                        [],
                        allowsSubtitleSegmentMovement ? visibleBlockLayouts : [],
                        0
                    )
                }
                var interactive: [VisibleBlockLayout] = []
                var hitTestOnly: [VisibleBlockLayout] = []
                interactive.reserveCapacity(
                    isC114DensePrimitiveReducerActive
                        ? min(visibleBlockLayouts.count, c114InteractionCriticalSegmentIDs.count)
                        : visibleBlockLayouts.count
                )
                hitTestOnly.reserveCapacity(
                    isC114DensePrimitiveReducerActive
                        ? max(0, visibleBlockLayouts.count - c114InteractionCriticalSegmentIDs.count)
                        : 0
                )
                var visibleInteractionCriticalCount = 0

                for blockLayout in visibleBlockLayouts {
                    let segmentID = blockLayout.block.segment.id
                    let isInteractionCritical = c114InteractionCriticalSegmentIDs.contains(segmentID)
                    if isInteractionCritical {
                        visibleInteractionCriticalCount += 1
                    }
                    if SegmentTimelineDensePrimitiveReducerPolicy.keepsPerBlockPrimitive(
                        isReducerActive: isC114DensePrimitiveReducerActive,
                        segmentID: segmentID,
                        criticalSegmentIDs: c114InteractionCriticalSegmentIDs
                    ) {
                        interactive.append(blockLayout)
                    } else if SegmentTimelineDensePrimitiveReducerPolicy.needsHitTestOnlyPrimitive(
                        isReducerActive: isC114DensePrimitiveReducerActive,
                        segmentID: segmentID,
                        criticalSegmentIDs: c114InteractionCriticalSegmentIDs
                    ) {
                        hitTestOnly.append(blockLayout)
                    }
                }

                return (interactive, hitTestOnly, visibleInteractionCriticalCount)
            }()
            let c114InteractiveBlockLayouts = c114PrimitivePartition.interactive
            let c114HitTestOnlyBlockLayouts = c114PrimitivePartition.hitTestOnly
            let usesZoomIndependentMoveOverlay =
                allowsSubtitleSegmentMovement && !allowsTimelineEditing
            let usesC137TrackHitTestOverlay =
                !c114HitTestOnlyBlockLayouts.isEmpty
                && (
                    usesZoomIndependentMoveOverlay
                    || SegmentTimelineDenseHitTestOverlayPolicy.isActive(
                        isReducerActive: isC114DensePrimitiveReducerActive,
                        hitTestOnlyTargetCount: c114HitTestOnlyBlockLayouts.count
                    )
                )
            let c114ChromeOverlayBlockLayouts = c114InteractiveBlockLayouts
            // Idle-dense mode also skips the O(N) boundary-handle loop for
            // hit-test-only blocks; the playback path keeps its original
            // full-range source untouched.
            // Owner directive 2026-07-25: boundary arrows render at every
            // zoom level, so blocks wide enough for a non-overlapping arrow
            // pair join the handle list even outside the editing zoom range
            // (and, under the idle reducer, from the hit-test-only set).
            // Arrow-only additions carry no diamond flags, keeping diamond
            // behavior on its previous gates.
            // Build-500 parity restored 2026-08-01: a touching neighbour never
            // removes the other segment's independently hittable arrow.
            // Owner directive 2026-07-29 (selection priority): the selected
            // segment always keeps both arrows — outside its block when the
            // interior pair no longer fits — so a 0.1s cue stays adjustable,
            // and the neighbour's facing arrow yields to that exterior glyph.
            let boundaryArrowVisibility = boundaryArrowVisibilityByID(
                from: visibleBlockLayouts,
                arrowWidth: arrowSize.width,
                selectedSegmentID: renderedSelectedSubtitleID
            )
            let c114BoundaryHandleBlockLayouts: [VisibleBlockLayout] = {
                if isC114IdleDenseReducerActive {
                    return c114InteractiveBlockLayouts + arrowOnlyHandleBlockLayouts(
                        from: c114HitTestOnlyBlockLayouts,
                        arrowVisibility: boundaryArrowVisibility
                    )
                }
                if allowsTimelineEditing {
                    return visibleBlockLayouts
                }
                return arrowOnlyHandleBlockLayouts(
                    from: visibleBlockLayouts,
                    arrowVisibility: boundaryArrowVisibility
                )
            }()
            // Silence/gap touch targets, in the same content space every block
            // layout above uses. One per visible gap: the COMPLETE gap tile,
            // plus the centred "+" rectangle inside it. See
            // `TimelineSilenceAddTouchOverlay` for why the lane needs this
            // ABOVE the boundary-diamond band — the gap's own border region is
            // otherwise owned by the neighbours' 52 pt diamond and 72 pt arrow
            // targets, which is both why the "+" was unreachable and why a
            // press on the border dragged a neighbour's chrome.
            let silenceAddTouchTargets: [TimelineSilenceAddTarget] =
                visibleBlockLayouts.compactMap { blockLayout in
                    let segment = blockLayout.block.segment
                    guard segment.isGap,
                          // A gap hosting the active text editor paints an
                          // editor instead of the "+".
                          segment.id != context.editingSubtitleID else {
                        return nil
                    }
                    let targetWidth = TimelineSubtitleSegmentTouchSelectionPolicy
                        .gapAddHitTargetWidth(blockWidth: blockLayout.width)
                    guard targetWidth > 0 else { return nil }
                    let centerX = blockLayout.startX + blockLayout.width / 2
                    return TimelineSilenceAddTarget(
                        id: segment.id,
                        index: segment.index,
                        gapRect: CGRect(
                            x: blockLayout.startX,
                            y: 0,
                            width: blockLayout.width,
                            height: segmentBlockHeight
                        ),
                        hitTarget: CGRect(
                            x: centerX - targetWidth / 2,
                            y: 0,
                            width: targetWidth,
                            height: segmentBlockHeight
                        )
                    )
                }
            // Exactly the gaps whose every touch the lane overlay answers, so
            // the tile below and the dense hit-test overlay can stand down for
            // those ids instead of racing the same finger.
            let laneOverlayOwnsGapTouches = allowsTimelineEditing
                && subtitleTrackInteractionState.allowsSubtitleTrackGestures
            let laneOverlayOwnedGapIDs: Set<UUID> = laneOverlayOwnsGapTouches
                ? Set(silenceAddTouchTargets.map(\.id))
                : []
            let c114VisibleInteractionCriticalSegmentCount = c114PrimitivePartition.visibleInteractionCriticalCount
            let densePrimitiveReducerDiagnostics = SegmentTimelineDensePrimitiveReducerDiagnostics(
                isActive: isC114DensePrimitiveReducerActive,
                visibleBlockCount: visibleBlockLayouts.count,
                baselineInteractiveSegmentPrimitiveCount: visibleBlockLayouts.count,
                baselineChromeOverlayPrimitiveCount: visibleBlockLayouts.count,
                interactionCriticalSegmentCount: c114VisibleInteractionCriticalSegmentCount,
                trackHitTestOverlayPrimitiveCount: usesC137TrackHitTestOverlay ? 1 : 0
            )
            let primitivePressureDiagnostics = SegmentTimelinePrimitivePressureDiagnostics(
                staticRenderPrimitiveCount: visibleRenderBlocks.count,
                interactiveSegmentPrimitiveCount: c114InteractiveBlockLayouts.count,
                chromeOverlayPrimitiveCount: c114ChromeOverlayBlockLayouts.count,
                localizedPlaybackPrimitiveCount: localizedPlaybackPrimitiveCount,
                dynamicOverlayPrimitiveCount: max(
                    0,
                    dynamicOverlayDiagnostics.totalDynamicOverlayCount
                ),
                playheadTailPrimitiveCount: 0,
                retainedStaticGeometryPrimitiveCount: retainedRenderWindow.isRetained ? visibleRenderBlocks.count : 0,
                retainedStaticGeometryFrameSpan: max(0, retainedRenderWindow.frameRange.upperBound - retainedRenderWindow.frameRange.lowerBound),
                staticGeometryRetainedDuringPlayback: context.isPlaying && retainedRenderWindow.isRetained,
                dynamicOverlaySeparatedFromStaticGeometry: true
            )
            let viewportRenderBlocks = staticRenderBlocks.map { block in
                SegmentTimelineRenderBlock(
                    id: block.id,
                    segment: block.segment,
                    rect: block.rect.offsetBy(dx: -viewportLayerOriginX, dy: 0),
                    internalSeparatorXs: block.internalSeparatorXs.map { $0 - viewportLayerOriginX }
                )
            }
            let subtitleMoveAutoScrollSlotBands =
                SubtitleSegmentMoveEdgeAutoScrollPolicy.slotBands(
                    visibleSlotRects: visibleRenderBlocks.compactMap { block in
                        guard !block.segment.isGap else { return nil }
                        return block.rect.offsetBy(
                            dx: layout.contentOffsetX,
                            dy: 0
                        )
                    },
                    viewportWidth: layout.viewportWidth
                )
            let viewportLocalizedPlaybackVisualPrimitives = localizedPlaybackVisualPrimitives.map { primitive in
                SubtitleFrameTrackLocalizedPlaybackVisualPrimitive(
                    id: primitive.id,
                    segment: primitive.segment,
                    rect: primitive.rect.offsetBy(dx: -viewportLayerOriginX, dy: 0)
                )
            }
            let viewportDynamicFillOverlayPrimitives = dynamicFillOverlayPrimitives.map { primitive in
                SubtitleFrameTrackDynamicFillOverlayPrimitive(
                    id: primitive.id,
                    segment: primitive.segment,
                    rect: primitive.rect.offsetBy(dx: -viewportLayerOriginX, dy: 0),
                    drawsStartEdge: primitive.drawsStartEdge,
                    drawsEndEdge: primitive.drawsEndEdge
                )
            }
            let usesStaticTextCompositedSurfaces = !c119StaticTextSurfaceResolution.surfaces.isEmpty &&
                c119StaticTextSurfaceResolution.fallbackRenderCount == 0
            let viewportStaticTextSourceTiles = usesStaticTextCompositedSurfaces
                ? []
                : c116StaticTextRasterResolution.tiles
            let viewportStaticTextTiles = viewportStaticTextSourceTiles.map { tile in
                SegmentTimelineStaticTextRasterTile(
                    id: tile.id,
                    rect: tile.rect.offsetBy(dx: -viewportLayerOriginX, dy: 0),
                    cgImage: tile.cgImage,
                    scale: tile.scale,
                    cacheKey: tile.cacheKey
                )
            }
            let viewportStaticTextSurfaces = c124ViewportStaticTextSurfaces.map { surface in
                SegmentTimelineStaticTextCompositedSurface(
                    id: surface.id,
                    rect: surface.rect.offsetBy(dx: -viewportLayerOriginX, dy: 0),
                    cgImage: surface.cgImage,
                    scale: surface.scale,
                    cacheKey: surface.cacheKey
                )
            }
            let viewportStaticFillSourceRect = CGRect(
                x: viewportLayerOriginX,
                y: 0,
                width: viewportLayerWidth,
                height: size.height
            )
            .insetBy(dx: -viewportSurfaceTolerance, dy: -viewportSurfaceTolerance)
            let c123ViewportStaticFillSurfaces = c122StaticFillSurfaceResolution.surfaces.filter { surface in
                surface.rect.intersects(viewportStaticFillSourceRect)
            }
            let viewportStaticFillSurfacePruningDiagnostics = SegmentTimelineViewportStaticFillSurfacePruningDiagnostics(
                resolvedSurfaceCount: c122StaticFillSurfaceResolution.surfaces.count,
                drawnSurfaceCount: c123ViewportStaticFillSurfaces.count,
                viewportMinX: viewportLayerOriginX,
                viewportMaxX: viewportLayerOriginX + viewportLayerWidth
            )
            let staticFillSurfaceDiagnostics = SegmentTimelineStaticFillSurfaceDiagnostics(
                isActive: !c123ViewportStaticFillSurfaces.isEmpty &&
                    c122StaticFillSurfaceResolution.fallbackRenderCount == 0,
                sourcePrimitiveCount: c122StaticFillSurfaceResolution.sourcePrimitiveCount,
                surfaceCount: c122StaticFillSurfaceResolution.surfaces.count,
                surfaceDrawCount: c123ViewportStaticFillSurfaces.count,
                cacheLookupCount: c122StaticFillSurfaceResolution.lookupCount,
                cacheHitCount: c122StaticFillSurfaceResolution.hitCount,
                cacheMissCount: c122StaticFillSurfaceResolution.missCount,
                cacheRebuildCount: c122StaticFillSurfaceResolution.rebuildCount,
                cacheFallbackRenderCount: c122StaticFillSurfaceResolution.fallbackRenderCount,
                cacheEvictionCount: c122StaticFillSurfaceResolution.evictionCount,
                stabilityKey: c122StaticFillSurfaceResolution.stabilityKey
            )
            let viewportStaticFillSurfaces = c123ViewportStaticFillSurfaces.map { surface in
                SegmentTimelineStaticFillSurface(
                    id: surface.id,
                    rect: surface.rect.offsetBy(dx: -viewportLayerOriginX, dy: 0),
                    cgImage: surface.cgImage,
                    scale: surface.scale,
                    cacheKey: surface.cacheKey
                )
            }
            // Ownership (`retainedVectorGeometryIsReady` /
            // `swiftUIPageBuildsBaseArtwork`) is resolved above, before the
            // static raster pass, because a ready retained surface masks
            // canonical whole-move pixels itself; rescanning every subtitle for
            // an artwork page that will not draw wasted the same touch-frame
            // budget the retained path saved.
            // Owner A1: below the block-materialization threshold the boxes are
            // suppressed; draw an FCP-style density strip (thin shaded bars over
            // merged subtitle regions) so the subtitle distribution stays legible.
            let densityStripBars: [CGRect] = {
                guard swiftUIPageBuildsBaseArtwork,
                      !showsTimelineSegmentBlocks else { return [] }
                let mergeGap = SubtitleDensityStripPolicy.mergeGapFrames(
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames,
                    pixelSpan: 2
                )
                let ranges = SubtitleDensityStripPolicy.mergedFrameRanges(
                    subtitles: wholeSegmentMoveCanonicalHiddenSegmentIDs.isEmpty
                        ? displaySubtitles
                        : displaySubtitles.filter {
                            !wholeSegmentMoveCanonicalHiddenSegmentIDs
                                .contains($0.id)
                        },
                    fps: fps,
                    mergeGapFrames: mergeGap
                )
                guard !ranges.isEmpty else { return [] }
                let stripHeight = min(6, segmentBlockHeight)
                let stripY = segmentCenterY - stripHeight / 2
                return ranges.map { range in
                    let startX = layout.contentX(frame: range.lowerBound, totalFrames: totalFrames) - viewportLayerOriginX
                    let endX = layout.contentX(frame: range.upperBound, totalFrames: totalFrames) - viewportLayerOriginX
                    return CGRect(x: startX, y: stripY, width: max(1, endX - startX), height: stripHeight)
                }
            }()
            let dissolveOverlaps: [NLEClipTransitionOverlap] = {
                guard !context.nleClipTransitions.isEmpty else { return [] }
                return context.nleClipTransitionProjection?.overlaps ?? []
            }()
            let modeTransitionOwnershipSignature =
                SubtitleModeTransitionPresentationOwnershipSignature(
                    editorMode:
                        context.editorUIMode?.logValue
                            ?? "phone_or_fallback",
                    transitionGeneration:
                        context.editorModeTransitionGeneration,
                    contentWidthMilliPoints: Int(
                        (layout.contentWidth * 1_000).rounded()
                    ),
                    viewportWidthMilliPoints: Int(
                        (layout.viewportWidth * 1_000).rounded()
                    ),
                    retainedVectorGeometryIsReady:
                        retainedVectorGeometryIsReady,
                    swiftUIPageBuildsBaseArtwork:
                        swiftUIPageBuildsBaseArtwork,
                    visibleRenderBlockCount: viewportRenderBlocks.count,
                    staticFillSurfaceCount:
                        viewportStaticFillSurfaces.count,
                    staticTextSurfaceCount:
                        viewportStaticTextSurfaces.count,
                    subtitlesRevision: context.subtitlesRevision,
                    editingSubtitleID: context.editingSubtitleID
                )
            ZStack(alignment: .topLeading) {
                // Keep truly empty subtitle-lane space navigable too. Segment
                // bodies use the UIKit/SwiftUI arbitration above; this
                // background receives only touches that did not begin on an
                // interactive subtitle, gap, diamond or boundary handle.
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(
                            minimumDistance: 10,
                            coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
                        )
                        .onChanged { value in
                            if editModeSegmentPanAnchor == nil {
                                beginSubtitleEditModeSegmentPan(
                                    at: value.startLocation,
                                    totalFrames: totalFrames
                                )
                            }
                            updateSubtitleEditModeSegmentPan(
                                at: value.location,
                                finished: false,
                                layout: layout,
                                totalFrames: totalFrames
                            )
                        }
                        .onEnded { value in
                            if editModeSegmentPanAnchor == nil {
                                beginSubtitleEditModeSegmentPan(
                                    at: value.startLocation,
                                    totalFrames: totalFrames
                                )
                            }
                            updateSubtitleEditModeSegmentPan(
                                at: value.location,
                                finished: true,
                                layout: layout,
                                totalFrames: totalFrames
                            )
                        }
                    )
                if !densityStripBars.isEmpty {
                    SubtitleFrameTrackDensityStripLayer(
                        bars: densityStripBars,
                        fillColor: editorInterfaceSettings.palette.inactiveSegmentFill.opacity(0.72),
                        layerWidth: viewportLayerWidth,
                        layerHeight: size.height
                    )
                    .offset(x: viewportLayerOriginX)
                }
                // The retained vector scene owns shipping fill, text, current
                // highlight and arrow pixels at rest, during playback/drag and
                // during pinch. The rasterized SwiftUI fill page is kept only
                // as the fail-closed A/B-off fallback. Interaction and editing
                // chrome below remain mounted above the vector base.
                if swiftUIPageBuildsBaseArtwork {
                    SubtitleSegmentTrackViewportStaticCanvasLayer(
                        renderBlocks: viewportRenderBlocks,
                        surfaces: viewportStaticFillSurfaces,
                        activeSubtitleID: renderedActiveSubtitleID,
                        selectedSubtitleID: renderedSelectedSubtitleID,
                        editingSubtitleID: renderedEditingHighlightSubtitleID,
                        overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                        boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                        longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                        mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs,
                        hiddenSegmentIDs:
                            wholeSegmentMoveCanonicalHiddenSegmentIDs,
                        usesWhiteMode: editorInterfaceSettings.whiteModeEnabled,
                        showsBoundaryArrows: showsSegmentBoundaryArrows,
                        allowsTimelineEditing: allowsTimelineEditing,
                        layerWidth: viewportLayerWidth,
                        layerHeight: size.height,
                        layerOriginX: viewportLayerOriginX
                    )
                }
                SubtitleFrameTrackDynamicOverlayLayer(
                    dynamicFillPrimitives: viewportDynamicFillOverlayPrimitives,
                    drawsFills: swiftUIPageBuildsBaseArtwork,
                    activeSubtitleID: renderedActiveSubtitleID,
                    selectedSubtitleID: renderedSelectedSubtitleID,
                    editingSubtitleID: renderedEditingHighlightSubtitleID,
                    overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                    boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                    longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                    mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs,
                    drawsChrome: SubtitleFrameTrackDynamicChromePolicy.drawsChrome(
                        allowsTimelineEditing: allowsTimelineEditing
                    ),
                    hiddenSegmentIDs: wholeSegmentMoveCanonicalHiddenSegmentIDs,
                    vectorSceneOwnsBaseArtwork: !swiftUIPageBuildsBaseArtwork
                )
                .frame(width: viewportLayerWidth, height: size.height)
                .clipped()
                .offset(x: viewportLayerOriginX)
                // Must sit above the root-owned dynamic selection layer so a
                // scrub transaction can replace (and neutralize) its stale
                // committed row, but below static text so segment text never
                // disappears while the highlight changes.
                SubtitleFrameTrackLocalizedPlaybackVisualLayer(
                    primitives: viewportLocalizedPlaybackVisualPrimitives,
                    sourceName: context.videoState.sourceName,
                    initialActiveSubtitleID: context.activeSubtitleID,
                    selectedSubtitleID: context.selectedSubtitleID,
                    isEnabled: usesLocalizedPlaybackVisualTransaction,
                    drawsFills: swiftUIPageBuildsBaseArtwork,
                    overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                    boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                    longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                    mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs,
                    hiddenSegmentIDs: wholeSegmentMoveCanonicalHiddenSegmentIDs,
                    vectorSceneOwnsBaseArtwork:
                        !swiftUIPageBuildsBaseArtwork,
                    palette: editorInterfaceSettings.palette
                )
                .frame(width: viewportLayerWidth, height: size.height)
                .clipped()
                .offset(x: viewportLayerOriginX)
                // Same mutually exclusive ownership as the fill layer above.
                // Shipping text stays in retained CATextLayer glyphs after the
                // pinch settles; c116/c119 raster text is fallback-only.
                if swiftUIPageBuildsBaseArtwork {
                    SubtitleSegmentTrackStaticTextLayer(
                        tiles: viewportStaticTextTiles,
                        surfaces: viewportStaticTextSurfaces,
                        hiddenSegmentIDs:
                            wholeSegmentMoveCanonicalHiddenSegmentIDs,
                        usesWhiteMode:
                            editorInterfaceSettings.whiteModeEnabled,
                        displayScale: displayScale
                    )
                    .equatable()
                    .frame(
                        width: viewportLayerWidth,
                        height: size.height
                    )
                    .clipped()
                    .offset(x: viewportLayerOriginX)
                }
                SubtitleFrameTrackDissolveOverlayLayer(
                    overlaps: dissolveOverlaps,
                    layout: layout,
                    totalFrames: totalFrames,
                    segmentBlockHeight: segmentBlockHeight,
                    segmentCenterY: segmentCenterY
                )
                ForEach(c114InteractiveBlockLayouts) { blockLayout in
                    let segmentID = blockLayout.block.segment.id
                    interactiveBlockView(
                        blockLayout: blockLayout,
                        renderedActiveSubtitleID: renderedActiveSubtitleID,
                        renderedSelectedSubtitleID: renderedSelectedSubtitleID,
                        renderedLongPressSelectionIDs: renderedLongPressSelectionIDs,
                        renderedOverlapSegmentIDs: renderedOverlapSegmentIDs,
                        renderedBoundaryDragAdjustedSegmentIDs:
                            renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                        renderedMovePreviewSegmentIDs: renderedMovePreviewSegmentIDs,
                        staticDisplayLines:
                            resolvedTextLayoutPass.displayLinesBySegmentID[segmentID],
                        usesRetainedStaticTextLayer:
                            retainedVectorGeometryIsReady
                                || c116StaticTextLayerSegmentIDs.contains(segmentID),
                        suppressesTextForFocusLOD:
                            textFocusRenderingIDs.map { !$0.contains(segmentID) }
                                ?? false,
                        suppressesCanonicalPixels:
                            wholeSegmentMoveCanonicalHiddenSegmentIDs.contains(segmentID),
                        suppressesGapTouchForLaneOverlay:
                            laneOverlayOwnedGapIDs.contains(segmentID),
                        layout: layout,
                        totalFrames: totalFrames,
                        arrowSize: arrowSize,
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight,
                        allowsSubtitleSegmentMovement:
                            allowsSubtitleSegmentMovement
                    )
                }
                if usesC137TrackHitTestOverlay {
                    let isInteractionLockedForTrackOverlay = !subtitleTrackInteractionState.allowsSubtitleTrackGestures
                    let hitTestLayout: (CGFloat) -> (layout: VisibleBlockLayout, localX: CGFloat, width: CGFloat)? = { contentX in
                        guard let index = SegmentTimelineDenseHitTestOverlayPolicy.targetIndex(
                            atContentX: contentX,
                            targetCount: c114HitTestOnlyBlockLayouts.count,
                            isEligibleAt: {
                                !laneOverlayOwnedGapIDs.contains(
                                    c114HitTestOnlyBlockLayouts[$0].block.segment.id
                                )
                            },
                            stableIDAt: {
                                c114HitTestOnlyBlockLayouts[$0].block.segment.id.uuidString
                            },
                            zOrderAt: {
                                c114HitTestOnlyBlockLayouts[$0].block.segment.id
                                    == renderedSelectedSubtitleID ? 1 : 0
                            },
                            isGapAt: { c114HitTestOnlyBlockLayouts[$0].block.segment.isGap },
                            startXAt: { c114HitTestOnlyBlockLayouts[$0].startX },
                            widthAt: { c114HitTestOnlyBlockLayouts[$0].width },
                            visualXAt: { c114HitTestOnlyBlockLayouts[$0].visualX },
                            visualWidthAt: { c114HitTestOnlyBlockLayouts[$0].visualWidth }
                        ) else {
                            return nil
                        }
                        let blockLayout = c114HitTestOnlyBlockLayouts[index]
                        let isGap = blockLayout.block.segment.isGap
                        let width = max(1, isGap ? blockLayout.width : blockLayout.visualWidth)
                        let localX = SegmentTimelineDenseHitTestOverlayPolicy.localX(
                            forContentX: contentX,
                            isGap: isGap,
                            startX: blockLayout.startX,
                            width: blockLayout.width,
                            visualX: blockLayout.visualX,
                            visualWidth: blockLayout.visualWidth
                        )
                        return (blockLayout, localX, width)
                    }
                    let handleTrackOverlaySelection: (VisibleBlockLayout, Int?) -> Void = { blockLayout, preferredFrame in
                        let segmentID = blockLayout.block.segment.id
                        let isSelectionMoveParticipant = context.subtitleSelectionMoveState?.selectedSegmentIDs.contains(segmentID) == true
                        let isLongPressSelectionMoveParticipant = gestureManager.activeSegmentLongPressSelectionAction?.selectedSegmentIDs.contains(
                            segmentID
                        ) == true
                        if !isSelectionMoveParticipant && !isLongPressSelectionMoveParticipant {
                            callbacks.onCancelSubtitleSelectionMove()
                        }
                        callbacks.onSelectSubtitleSegment(segmentID, preferredFrame)
                    }

                    TimelineSegmentTapRecognizerOverlay(
                        onSingleTap: { contentX in
                            guard allowsTimelineEditing else { return }
                            guard let hit = hitTestLayout(contentX) else { return }
                            let block = hit.layout.block
                            let segmentID = block.segment.id
                            guard !isInteractionLockedForTrackOverlay else { return }
                            if context.editingSubtitleID != nil,
                               !block.segment.isGap {
                                // An active session makes every subtitle block
                                // a direct edit target, including the current
                                // logical target while its caret is retained.
                                callbacks.onBeginSubtitleTextEditing(segmentID)
                                return
                            }
                            if block.segment.isGap,
                               TimelineSubtitleSegmentTouchSelectionPolicy.shouldTreatGapTapAsAddSubtitle(
                                   locationX: hit.localX,
                                   blockWidth: hit.width
                               ) {
                                callbacks.onAddSubtitleFromSilenceSegment(block.segment)
                                return
                            }
                            let preferredFrame = SegmentTimelineDenseHitTestOverlayPolicy.tapFrame(
                                localX: hit.localX,
                                width: hit.width,
                                startFrame: block.startFrame,
                                endFrame: block.endFrame
                            )
                            callbacks.onDismissEditingTouch()
                            handleTrackOverlaySelection(hit.layout, preferredFrame)
                        },
                        onDoubleTap: {},
                        onDoubleTapAt: { contentX in
                            guard allowsTimelineEditing else { return }
                            guard let hit = hitTestLayout(contentX) else { return }
                            let block = hit.layout.block
                            let segmentID = block.segment.id
                            guard !isInteractionLockedForTrackOverlay,
                                  !block.segment.isGap else { return }
                            // Owner (07-18): entry is pencil/F2-only — retarget
                            // an active session, otherwise select.
                            if context.editingSubtitleID != nil {
                                callbacks.onBeginSubtitleTextEditing(segmentID)
                            } else {
                                callbacks.onTouchSelectSubtitleSegment(segmentID)
                            }
                        },
                        allowsHitAt: { contentX in
                            hitTestLayout(contentX) != nil
                        },
                        onLongPressBegan: { startX in
                            guard allowsSubtitleSegmentMovement,
                                  let hit = hitTestLayout(startX) else {
                                return
                            }
                            gestureManager.beginSegmentLongPressMerge(
                                segmentID: hit.layout.block.segment.id,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                inputRoute: "dense_track_overlay",
                                dragScreenX: startX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                contentOffsetX: layout.contentOffsetX,
                                pinsMidpointToPlayhead: false
                            )
                        },
                        onLongPressChanged: { startX, currentX in
                            guard allowsSubtitleSegmentMovement,
                                  let selection = gestureManager
                                    .activeSegmentLongPressSelectionAction else {
                                return
                            }
                            let translationX = currentX - startX
                            let targetFrame = SubtitleSegmentDragPreviewPolicy
                                .wholeSegmentMoveTargetStartFrame(
                                    originalStartFrame: selection.startFrame,
                                    translationX: translationX,
                                    totalFrames: totalFrames,
                                    contentWidth: layout.contentWidth
                                )
                            _ = gestureManager.updateSegmentLongPressMerge(
                                segmentID: selection.anchorSegmentID,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
                                contentWidth: layout.contentWidth,
                                contentOffsetX: layout.contentOffsetX
                            )
                        },
                        onLongPressEnded: { startX, currentX in
                            guard allowsSubtitleSegmentMovement,
                                  let selection = gestureManager
                                    .activeSegmentLongPressSelectionAction else {
                                return
                            }
                            let translationX = currentX - startX
                            let targetFrame = SubtitleSegmentDragPreviewPolicy
                                .wholeSegmentMoveTargetStartFrame(
                                    originalStartFrame: selection.startFrame,
                                    translationX: translationX,
                                    totalFrames: totalFrames,
                                    contentWidth: layout.contentWidth
                                )
                            gestureManager.finishSegmentLongPressMerge(
                                segmentID: selection.anchorSegmentID,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
                                contentWidth: layout.contentWidth,
                                contentOffsetX: layout.contentOffsetX
                            )
                        },
                        onLongPressCancelled: {
                            guard let segmentID = gestureManager
                                .activeSegmentLongPressSelectionAction?
                                .anchorSegmentID else {
                                return
                            }
                            gestureManager.cancelSegmentLongPressMerge(segmentID: segmentID)
                        },
                        onPanBegan: { contentX in
                            guard allowsSubtitleSegmentMovement,
                                  let hit = hitTestLayout(contentX),
                                  !hit.layout.block.segment.isGap else {
                                beginSubtitleEditModeSegmentPan(
                                    at: CGPoint(x: contentX, y: segmentCenterY),
                                    totalFrames: totalFrames
                                )
                                return
                            }
                            beginBodySubtitleDrag(
                                segmentID: hit.layout.block.segment.id,
                                contentX: contentX,
                                layout: layout,
                                totalFrames: totalFrames
                            )
                        },
                        onPanChanged: { contentX in
                            guard updateBodySubtitleDrag(
                                contentX: contentX,
                                layout: layout,
                                totalFrames: totalFrames
                            ) else {
                                updateSubtitleEditModeSegmentPan(
                                    at: CGPoint(x: contentX, y: segmentCenterY),
                                    finished: false,
                                    layout: layout,
                                    totalFrames: totalFrames
                                )
                                return
                            }
                        },
                        onPanEnded: { contentX in
                            guard finishBodySubtitleDrag(
                                contentX: contentX,
                                layout: layout,
                                totalFrames: totalFrames
                            ) else {
                                updateSubtitleEditModeSegmentPan(
                                    at: CGPoint(x: contentX, y: segmentCenterY),
                                    finished: true,
                                    layout: layout,
                                    totalFrames: totalFrames
                                )
                                return
                            }
                        }
                    )
                    .frame(width: layout.contentWidth, height: segmentBlockHeight)
                    .position(x: layout.contentWidth / 2, y: segmentCenterY)
                    .accessibilityHidden(true)
                }
                ForEach(c114ChromeOverlayBlockLayouts) { blockLayout in
                    if !wholeSegmentMoveCanonicalHiddenSegmentIDs.contains(
                        blockLayout.block.segment.id
                    ) {
                        SegmentTimelineChromeOverlayView(
                            segment: blockLayout.block.segment,
                            activeSubtitleID: renderedActiveSubtitleID,
                            selectedSubtitleID: renderedSelectedSubtitleID,
                            editingSubtitleID: renderedEditingHighlightSubtitleID,
                            overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                            boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                            longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                            mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs,
                            drawsStartEdge: {
                                let key = SubtitleBoundaryHandleKey(
                                    segmentID: blockLayout.block.segment.id,
                                    edge: .start
                                )
                                return !attachedDiamondHandleKeys.contains(key)
                                    || ownedDiamondHandleKeys.contains(key)
                            }(),
                            drawsEndEdge: {
                                let key = SubtitleBoundaryHandleKey(
                                    segmentID: blockLayout.block.segment.id,
                                    edge: .end
                                )
                                return !attachedDiamondHandleKeys.contains(key)
                                    || ownedDiamondHandleKeys.contains(key)
                            }(),
                            // P0-2 (builds 27-29): the retained vector node
                            // already strokes this outline and drops it inside
                            // the whole-move input callback. This page never
                            // re-evaluates during the drag, so its duplicate
                            // stayed at the source frame range as an empty blue
                            // box. Keep only the state strokes the node lacks.
                            vectorSceneOwnsBaseArtwork:
                                !swiftUIPageBuildsBaseArtwork,
                            // This pass is mounted above the interactive block
                            // tiles, and the editing-session target's tile
                            // covers the retained node with an opaque fill
                            // while drawing no chrome of its own. It is
                            // therefore the only surface that can still show
                            // that segment's selection border in edit mode.
                            drawsEditingSessionCoveredOutline: true
                        )
                        .frame(
                            width: blockLayout.block.segment.isGap ? blockLayout.width : blockLayout.visualWidth,
                            height: segmentBlockHeight
                        )
                        .position(
                            x: blockLayout.block.segment.isGap
                                ? blockLayout.startX + blockLayout.width / 2
                                : blockLayout.visualX + blockLayout.visualWidth / 2,
                            y: segmentCenterY
                        )
                        .zIndex(
                            renderedMovePreviewSegmentIDs.contains(blockLayout.block.segment.id)
                                || gestureManager.isSegmentMovingAsWhole(blockLayout.block.segment.id)
                                ? Double(
                                    SubtitleSegmentVisualContract.movingSegmentZ + 1
                                )
                                : Double(SubtitleSegmentVisualContract.normalSegmentZ)
                        )
                    }
                }
                // Temporarily hide the yellow move preview box until the move-mode
                // preview contract is redesigned and re-enabled.
                if let snapFeedbackFrame = renderedSnapFeedbackFrame {
                    // Owner-approved commercial-NLE UX candidate: standing
                    // snap indicator. Spans the full track height (not just
                    // the dragged row) so the guide reads as a persistent
                    // magnetic line, matching commercial NLE snap guides,
                    // instead of a single-row flash.
                    SubtitleBoundarySnapFeedbackView(
                        xPosition: layout.xPosition(frame: snapFeedbackFrame, totalFrames: totalFrames),
                        topY: 0,
                        bottomY: size.height
                    )
                    .zIndex(14)
                }
                ForEach(c114BoundaryHandleBlockLayouts) { blockLayout in
                    let block = blockLayout.block
                    let supportsDirectBoundaryEditing = SubtitleSegmentEditingPresentationPolicy.supportsDirectBoundaryEditing(
                        isGap: block.segment.isGap,
                        isEditing: preservesKeyboardOnTouch,
                        allowsEditingBoundaryControls: preservesKeyboardOnTouch
                    )
                    let ownsInlineEditingOverlay =
                        preservesKeyboardOnTouch
                        && context.editingSubtitleID == block.segment.id
                    // The retained vector scene paints the resting diamonds
                    // from a host mounted BELOW this page, so any stroke this
                    // page draws for the same segment covers them — during a
                    // boundary drag that is the live dashed border, which is
                    // exactly the moment the owner needs the handle in front.
                    // Whenever the page owns a stroke it owns the diamonds too,
                    // and the activeHandleZ/inactiveHandleZ mounts below then
                    // put them in front of it.
                    let swiftUIPageOwnsDiamondPixels = SubtitleSegmentVisualContract
                        .swiftUIPageOwnsDiamondPixels(
                            swiftUIPageBuildsBaseArtwork: swiftUIPageBuildsBaseArtwork,
                            ownsInlineEditingOverlay: ownsInlineEditingOverlay,
                            swiftUIPageDrawsSegmentOutline:
                                SubtitleLaneBasePresentationOwnerPolicy
                                    .swiftUIPageDrawsSegmentOutline(
                                        vectorSceneEnabled:
                                            retainedVectorGeometryIsReady,
                                        isGap: block.segment.isGap,
                                        isOverlappingSegment:
                                            renderedOverlapSegmentIDs
                                                .contains(block.segment.id),
                                        isBoundaryDragAdjustedSegment:
                                            renderedBoundaryDragAdjustedSegmentIDsForDisplay
                                                .contains(block.segment.id),
                                        isMergePreviewSegment:
                                            renderedMergePreviewCandidateSegmentIDs
                                                .contains(block.segment.id),
                                        isEditingSessionCoveredSegment:
                                            context.editingSubtitleID
                                                == block.segment.id
                                    )
                        )
                    let isSegmentReorder = gestureManager.isSegmentReordering(
                        block.segment.id
                    )
                    let startBoundaryArrowOwnsActiveReorder =
                        gestureManager.isBoundaryArrowReordering(
                            block.segment.id,
                            edge: .start
                        )
                    let endBoundaryArrowOwnsActiveReorder =
                        gestureManager.isBoundaryArrowReordering(
                            block.segment.id,
                            edge: .end
                        )
                    let hidesCanonicalWholeMoveChrome =
                        wholeSegmentMoveCanonicalHiddenSegmentIDs.contains(
                            block.segment.id
                        )
                    // Arrow availability is geometry-based at every zoom level.
                    // A segment hides both when its own pair cannot fit, except
                    // for the selected exterior pair. Touching neighbours do
                    // not remove either target: each expands toward its own
                    // segment interior. The actively dragged segment also keeps
                    // its handles mounted below the threshold.
                    let isActiveBoundaryDragSegment =
                        activeBoundaryDragSegmentID == block.segment.id
                    let keepsStartBoundaryArrowForDrag =
                        isActiveBoundaryDragSegment
                        && (isBoundaryWholeMovePreview
                            || activeBoundaryEdge == .start)
                    let keepsEndBoundaryArrowForDrag =
                        isActiveBoundaryDragSegment
                        && (isBoundaryWholeMovePreview
                            || activeBoundaryEdge == .end)
                    let resolvedBoundaryArrowVisibility =
                        boundaryArrowVisibility[block.segment.id] ?? .hidden
                    let startDiamondKey = SubtitleBoundaryHandleKey(
                        segmentID: block.segment.id,
                        edge: .start
                    )
                    let endDiamondKey = SubtitleBoundaryHandleKey(
                        segmentID: block.segment.id,
                        edge: .end
                    )
                    let ownsStartDiamond = ownedDiamondHandleKeys.contains(
                        startDiamondKey
                    )
                    let ownsEndDiamond = ownedDiamondHandleKeys.contains(
                        endDiamondKey
                    )
                    let startDiamondBehavior: SubtitleBoundaryDragBehavior =
                        attachedDiamondHandleKeys.contains(startDiamondKey)
                            ? .pairedBoundary
                            : .diamondMove
                    let endDiamondBehavior: SubtitleBoundaryDragBehavior =
                        attachedDiamondHandleKeys.contains(endDiamondKey)
                            ? .pairedBoundary
                            : .diamondMove
                    let showsStartBoundaryArrowForBlock =
                        resolvedBoundaryArrowVisibility.showsStartArrow
                        || keepsStartBoundaryArrowForDrag
                    let showsEndBoundaryArrowForBlock =
                        resolvedBoundaryArrowVisibility.showsEndArrow
                        || keepsEndBoundaryArrowForDrag
                    let isBoundaryArrowActive =
                        block.segment.id == renderedActiveSubtitleID
                        || block.segment.id == renderedSelectedSubtitleID
                    let liveBlockRange = liveBoundaryDragPreviewFrameRanges?[
                        block.segment.id
                    ]
                    let renderedBlockStartFrame =
                        liveBlockRange?.startFrame ?? block.startFrame
                    let renderedBlockEndFrame =
                        liveBlockRange?.endFrame ?? block.endFrame
                    let renderedBlockStartX = liveBlockRange.map {
                        layout.xPosition(
                            frame: $0.startFrame,
                            totalFrames: totalFrames
                        )
                    } ?? blockLayout.startX
                    let renderedBlockEndX = liveBlockRange.map {
                        layout.xPosition(
                            frame: $0.endFrame,
                            totalFrames: totalFrames
                        )
                    } ?? blockLayout.endX
                    // Owner directive 2026-07-29: the selected segment's pair
                    // moves outside the block (each arrow mirrored across its
                    // own boundary, still pointing at it) when the interior
                    // pair no longer fits. Outside there is nothing to collide
                    // with, so the narrow-segment vertical stack is dropped and
                    // both handles keep the full-height touch target.
                    let usesExteriorBoundaryArrows = liveBlockRange.map { _ in
                        SubtitleSegmentArrowVisibilityPolicy
                            .resolvedArrowPlacement(
                                segmentWidth: max(
                                    0,
                                    renderedBlockEndX - renderedBlockStartX
                                ),
                                arrowWidth: arrowSize.width,
                                arrowInteriorInset: blockLayout.arrowInset,
                                isSelected: true
                            ) == .exterior
                    } ?? resolvedBoundaryArrowVisibility.usesExteriorPlacement
                    let boundaryArrowStackOffset = usesExteriorBoundaryArrows
                        ? 0
                        : blockLayout.arrowStackOffset
                    let exteriorArrowCenterOffset = SubtitleSegmentArrowVisibilityPolicy
                        .arrowCenterOffsetFromBoundary(
                            placement: .exterior,
                            arrowWidth: arrowSize.width,
                            arrowInteriorInset: blockLayout.arrowInset
                        )
                    let swiftUIOwnsWholeMoveFallbackChrome =
                        !retainedVectorGeometryIsReady
                        && isActiveBoundaryDragSegment
                        && isBoundaryWholeMovePreview
                    let isStartPlayheadSnap = AttachedBoundaryPlayheadSnapPolicy.shouldUsePlayheadSnap(
                        feedback: renderedSnapFeedback,
                        segmentID: block.segment.id,
                        edge: .start,
                        boundaryFrame: renderedBlockStartFrame,
                        subtitles: displaySubtitles,
                        fps: fps,
                        frameRanges: displayFrameRanges
                    )
                    let isEndPlayheadSnap = AttachedBoundaryPlayheadSnapPolicy.shouldUsePlayheadSnap(
                        feedback: renderedSnapFeedback,
                        segmentID: block.segment.id,
                        edge: .end,
                        boundaryFrame: renderedBlockEndFrame,
                        subtitles: displaySubtitles,
                        fps: fps,
                        frameRanges: displayFrameRanges
                    )
                    let visiblePlayheadTailX = PlayheadVisualState.subtitleTrackSegmentTailGlobalX(
                        playheadContentX: layout.playheadContentX,
                        segmentStartX: blockLayout.visualX,
                        segmentWidth: blockLayout.visualWidth
                    )
                    let startSnapBoundaryX = isStartPlayheadSnap
                        ? (visiblePlayheadTailX ?? renderedBlockStartX)
                        : renderedBlockStartX
                    let endSnapBoundaryX = isEndPlayheadSnap
                        ? (visiblePlayheadTailX ?? renderedBlockEndX)
                        : renderedBlockEndX
                    let startDiamondCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.diamondCenterX(
                        boundaryX: startSnapBoundaryX,
                        edge: .start,
                        isSnappedToPlayhead: isStartPlayheadSnap
                    )
                    let endDiamondCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.diamondCenterX(
                        boundaryX: endSnapBoundaryX,
                        edge: .end,
                        isSnappedToPlayhead: isEndPlayheadSnap
                    )
                    let startArrowCenterX = usesExteriorBoundaryArrows
                        ? startSnapBoundaryX + exteriorArrowCenterOffset
                        : SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                            boundaryX: startSnapBoundaryX,
                            edge: .start,
                            inset: blockLayout.arrowInset,
                            arrowWidth: arrowSize.width,
                            stackShift: blockLayout.arrowStackShift,
                            isSnappedToPlayhead: isStartPlayheadSnap
                        )
                    let startArrowVisualCenterY = segmentCenterY - boundaryArrowStackOffset
                    let startArrowTouchLayout = SubtitleBoundaryArrowTouchLayoutPolicy.resolve(
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight,
                        visualCenterY: startArrowVisualCenterY,
                        isStacked: boundaryArrowStackOffset > 0
                    )
                    let endArrowCenterX = usesExteriorBoundaryArrows
                        ? endSnapBoundaryX - exteriorArrowCenterOffset
                        : SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                            boundaryX: endSnapBoundaryX,
                            edge: .end,
                            inset: blockLayout.arrowInset,
                            arrowWidth: arrowSize.width,
                            stackShift: blockLayout.arrowStackShift,
                            isSnappedToPlayhead: isEndPlayheadSnap
                        )
                    let endArrowVisualCenterY = segmentCenterY + boundaryArrowStackOffset
                    let endArrowTouchLayout = SubtitleBoundaryArrowTouchLayoutPolicy.resolve(
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight,
                        visualCenterY: endArrowVisualCenterY,
                        isStacked: boundaryArrowStackOffset > 0
                    )
                    if !isSegmentReorder
                        && supportsDirectBoundaryEditing
                        && !block.segment.isGap
                        && ownsStartDiamond
                        && resolvedBoundaryArrowVisibility.showsAnyArrow {
                        DiamondGuideLineView()
                            .frame(height: topDiamondGuideHeight)
                            .position(x: startSnapBoundaryX, y: topDiamondGuideCenterY)
                        DiamondHandleView(
                            segmentID: block.segment.id,
                            edge: .start,
                            isSelectedSegment: block.segment.id == renderedSelectedSubtitleID,
                            isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                            originX: startSnapBoundaryX,
                            contentWidth: layout.contentWidth,
                            showsVisual: swiftUIPageOwnsDiamondPixels,
                            dragViewportContentOffsetX: layout.contentOffsetX,
                            dragViewportWidth: layout.viewportWidth,
                            totalFrames: totalFrames,
                            preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                            isPlaying: context.isPlaying,
                            onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                            onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                            onBeginDrag: {
                                gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: startDiamondBehavior, subtitles: context.subtitles, videoState: context.videoState)
                            },
                            onSelectSegment: {
                                callbacks.onTouchSelectSubtitleSegment(block.segment.id)
                            },
                            onDragChanged: { targetFrame in
                                gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: startDiamondBehavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                            },
                            onDragEnded: { targetFrame in
                                gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: startDiamondBehavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                            }
                         )
                        .id("\(block.segment.id)-start-diamond-above")
                        .position(x: startDiamondCenterX, y: segmentTopY)
                        .zIndex(
                            block.segment.id == renderedSelectedSubtitleID
                                ? Double(SubtitleSegmentVisualContract.activeHandleZ)
                                : Double(SubtitleSegmentVisualContract.inactiveHandleZ)
                        )
                        DiamondGuideLineView()
                            .frame(height: bottomDiamondGuideHeight)
                            .position(x: startSnapBoundaryX, y: bottomDiamondGuideCenterY)
                        DiamondHandleView(
                            segmentID: block.segment.id,
                            edge: .start,
                            isSelectedSegment: block.segment.id == renderedSelectedSubtitleID,
                            isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                            originX: startSnapBoundaryX,
                            contentWidth: layout.contentWidth,
                            showsVisual: swiftUIPageOwnsDiamondPixels,
                            dragViewportContentOffsetX: layout.contentOffsetX,
                            dragViewportWidth: layout.viewportWidth,
                            totalFrames: totalFrames,
                            preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                            isPlaying: context.isPlaying,
                            onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                            onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                            onBeginDrag: {
                                gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: startDiamondBehavior, subtitles: context.subtitles, videoState: context.videoState)
                            },
                            onSelectSegment: {
                                callbacks.onTouchSelectSubtitleSegment(block.segment.id)
                            },
                            onDragChanged: { targetFrame in
                                gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: startDiamondBehavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                            },
                            onDragEnded: { targetFrame in
                                gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: startDiamondBehavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                            }
                        )
                        .id("\(block.segment.id)-start-diamond-below")
                        .position(x: startDiamondCenterX, y: segmentBottomY)
                        .zIndex(
                            block.segment.id == renderedSelectedSubtitleID
                                ? Double(SubtitleSegmentVisualContract.activeHandleZ)
                                : Double(SubtitleSegmentVisualContract.inactiveHandleZ)
                        )
                    }

                    if startBoundaryArrowOwnsActiveReorder
                        || swiftUIOwnsWholeMoveFallbackChrome || (
                        !hidesCanonicalWholeMoveChrome && !isSegmentReorder && (
                        SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                            arrowsVisible: showsStartBoundaryArrowForBlock,
                            isEditing: preservesKeyboardOnTouch,
                            isGap: block.segment.isGap,
                            allowsEditingBoundaryControls: preservesKeyboardOnTouch
                        ) || gestureManager.isSegmentMovingAsWhole(block.segment.id)
                    )) {
                    SubtitleBoundaryArrowHandleView(
                        segmentID: block.segment.id,
                        edge: .start,
                        isSelectedSegment: isBoundaryArrowActive,
                        isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                        isErrorSegment: context.overlappingSubtitleIDs.contains(block.segment.id),
                        originX: startSnapBoundaryX,
                        contentWidth: layout.contentWidth,
                        dragViewportContentOffsetX: layout.contentOffsetX,
                        dragViewportWidth: layout.viewportWidth,
                        totalFrames: totalFrames,
                        touchTargetHeight: startArrowTouchLayout.touchTargetHeight,
                        visualOffsetY: startArrowTouchLayout.visualOffsetY,
                        isExteriorPlacement: usesExteriorBoundaryArrows,
                        // The retained vector scene owns every visible arrow
                        // before, during and after pinch. Keep this SwiftUI
                        // handle mounted only as the full-size touch target.
                        showsVisual:
                            swiftUIPageBuildsBaseArtwork
                            || ownsInlineEditingOverlay
                            || usesExteriorBoundaryArrows
                            || swiftUIOwnsWholeMoveFallbackChrome,
                        liveOverlayOwnsVisual:
                            retainedVectorGeometryIsReady
                            && (startBoundaryArrowOwnsActiveReorder
                                || (isActiveBoundaryDragSegment
                                    && (isBoundaryWholeMovePreview
                                        || activeBoundaryEdge == .start))),
                        preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                        isPlaying: context.isPlaying,
                        onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                        onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                        onBeginDrag: { behavior in
                            gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: behavior, subtitles: context.subtitles, videoState: context.videoState)
                        },
                        onSelectSegment: {
                            callbacks.onTouchSelectSubtitleSegment(block.segment.id)
                        },
                        onDoubleTap: {
                            guard let proposal = SubtitleSegmentMergeProposal.resolveForSegmentLongPress(
                                from: context.subtitles,
                                segmentID: block.segment.id,
                                target: .previous,
                                fps: context.videoState.normalizedFPS,
                                totalFrames: totalFrames
                            ) else { return }
                            callbacks.onRequestSubtitleMergeProposal(proposal)
                        },
                        onDragChanged: { targetFrame, behavior in
                            let speechRanges = NLEDragSkimmingPolicy.speechRangesForBoundaryDrag(
                                behavior: behavior,
                                speechRanges: context.speechRanges
                            )
                            gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: behavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                        },
                        onDragEnded: { targetFrame, behavior in
                            let speechRanges = NLEDragSkimmingPolicy.speechRangesForBoundaryDrag(
                                behavior: behavior,
                                speechRanges: context.speechRanges
                            )
                            gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: behavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                        },
                        allowsLongPressReorder: allowsSubtitleSegmentMovement,
                        onLongPressReorderBegan: { startLocationX in
                            gestureManager.cancelBoundaryDrag()
                            gestureManager.beginSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                inputRoute: SubtitleBoundaryArrowLongPressRoutingState
                                    .inputRoute(for: .start),
                                dragScreenX: startLocationX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                contentOffsetX: layout.contentOffsetX,
                                pinsMidpointToPlayhead: false
                            )
                        },
                        onLongPressReorderChanged: { translationX in
                            guard let selection = gestureManager
                                .activeSegmentLongPressSelectionAction,
                                  selection.anchorSegmentID == block.segment.id else {
                                return
                            }
                            let targetFrame = SubtitleSegmentDragPreviewPolicy
                                .wholeSegmentMoveTargetStartFrame(
                                    originalStartFrame: selection.startFrame,
                                    translationX: translationX,
                                    totalFrames: totalFrames,
                                    contentWidth: layout.contentWidth
                                )
                            _ = gestureManager.updateSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
                                contentWidth: layout.contentWidth,
                                contentOffsetX: layout.contentOffsetX
                            )
                        },
                        onLongPressReorderEnded: { translationX in
                            guard let selection = gestureManager
                                .activeSegmentLongPressSelectionAction,
                                  selection.anchorSegmentID == block.segment.id else {
                                gestureManager.cancelSegmentLongPressMerge(
                                    segmentID: block.segment.id
                                )
                                return
                            }
                            let targetFrame = SubtitleSegmentDragPreviewPolicy
                                .wholeSegmentMoveTargetStartFrame(
                                    originalStartFrame: selection.startFrame,
                                    translationX: translationX,
                                    totalFrames: totalFrames,
                                    contentWidth: layout.contentWidth
                                )
                            gestureManager.finishSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
                                contentWidth: layout.contentWidth,
                                contentOffsetX: layout.contentOffsetX
                            )
                        },
                        onLongPressReorderCancelled: {
                            gestureManager.cancelSegmentLongPressMerge(
                                segmentID: block.segment.id
                            )
                        }
                    )
                        .id("\(block.segment.id)-start-arrow")
                        .position(
                            x: startArrowCenterX,
                            y: startArrowTouchLayout.touchTargetCenterY
                        )
                        .zIndex(
                            block.segment.isGap
                                ? Double(SubtitleSegmentVisualContract.activeHandleZ + 2)
                                : gestureManager.isSegmentMovingAsWhole(block.segment.id)
                                ? Double(SubtitleSegmentVisualContract.activeHandleZ - 1)
                                : 24
                        )
                    }
                    if !isSegmentReorder
                        && supportsDirectBoundaryEditing
                        && !block.segment.isGap
                        && ownsEndDiamond
                        && resolvedBoundaryArrowVisibility.showsAnyArrow {
                        DiamondGuideLineView()
                            .frame(height: topDiamondGuideHeight)
                            .position(x: endSnapBoundaryX, y: topDiamondGuideCenterY)
                        DiamondHandleView(
                            segmentID: block.segment.id,
                            edge: .end,
                            isSelectedSegment: block.segment.id == renderedSelectedSubtitleID,
                            isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                            originX: endSnapBoundaryX,
                            contentWidth: layout.contentWidth,
                            showsVisual: swiftUIPageOwnsDiamondPixels,
                            dragViewportContentOffsetX: layout.contentOffsetX,
                            dragViewportWidth: layout.viewportWidth,
                            totalFrames: totalFrames,
                            preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                            isPlaying: context.isPlaying,
                            onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                            onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                            onBeginDrag: {
                                gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: endDiamondBehavior, subtitles: context.subtitles, videoState: context.videoState)
                            },
                            onSelectSegment: {
                                callbacks.onTouchSelectSubtitleSegment(block.segment.id)
                            },
                            onDragChanged: { targetFrame in
                                gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: endDiamondBehavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                            },
                            onDragEnded: { targetFrame in
                                gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: endDiamondBehavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                            }
                        )
                        .id("\(block.segment.id)-end-diamond-above")
                        .position(x: endDiamondCenterX, y: segmentTopY)
                        .zIndex(
                            block.segment.id == renderedSelectedSubtitleID
                                ? Double(SubtitleSegmentVisualContract.activeHandleZ)
                                : Double(SubtitleSegmentVisualContract.inactiveHandleZ)
                        )
                        DiamondGuideLineView()
                            .frame(height: bottomDiamondGuideHeight)
                            .position(x: endSnapBoundaryX, y: bottomDiamondGuideCenterY)
                        DiamondHandleView(
                            segmentID: block.segment.id,
                            edge: .end,
                            isSelectedSegment: block.segment.id == renderedSelectedSubtitleID,
                            isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                            originX: endSnapBoundaryX,
                            contentWidth: layout.contentWidth,
                            showsVisual: swiftUIPageOwnsDiamondPixels,
                            dragViewportContentOffsetX: layout.contentOffsetX,
                            dragViewportWidth: layout.viewportWidth,
                            totalFrames: totalFrames,
                            preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                            isPlaying: context.isPlaying,
                            onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                            onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                            onBeginDrag: {
                                gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: endDiamondBehavior, subtitles: context.subtitles, videoState: context.videoState)
                            },
                            onSelectSegment: {
                                callbacks.onTouchSelectSubtitleSegment(block.segment.id)
                            },
                            onDragChanged: { targetFrame in
                                gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: endDiamondBehavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                            },
                            onDragEnded: { targetFrame in
                                gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: endDiamondBehavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                            }
                        )
                        .id("\(block.segment.id)-end-diamond-below")
                        .position(x: endDiamondCenterX, y: segmentBottomY)
                        .zIndex(
                            block.segment.id == renderedSelectedSubtitleID
                                ? Double(SubtitleSegmentVisualContract.activeHandleZ)
                                : Double(SubtitleSegmentVisualContract.inactiveHandleZ)
                        )
                    }
                    if endBoundaryArrowOwnsActiveReorder
                        || swiftUIOwnsWholeMoveFallbackChrome || (
                        !hidesCanonicalWholeMoveChrome && !isSegmentReorder && (
                        SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                            arrowsVisible: showsEndBoundaryArrowForBlock,
                            isEditing: preservesKeyboardOnTouch,
                            isGap: block.segment.isGap,
                            allowsEditingBoundaryControls: preservesKeyboardOnTouch
                        ) || gestureManager.isSegmentMovingAsWhole(block.segment.id)
                    )) {
                    SubtitleBoundaryArrowHandleView(
                        segmentID: block.segment.id,
                        edge: .end,
                        isSelectedSegment: isBoundaryArrowActive,
                        isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                        isErrorSegment: context.overlappingSubtitleIDs.contains(block.segment.id),
                        originX: endSnapBoundaryX,
                        contentWidth: layout.contentWidth,
                        dragViewportContentOffsetX: layout.contentOffsetX,
                        dragViewportWidth: layout.viewportWidth,
                        totalFrames: totalFrames,
                        touchTargetHeight: endArrowTouchLayout.touchTargetHeight,
                        visualOffsetY: endArrowTouchLayout.visualOffsetY,
                        isExteriorPlacement: usesExteriorBoundaryArrows,
                        // Same single-owner rule as the start edge above.
                        showsVisual:
                            swiftUIPageBuildsBaseArtwork
                            || ownsInlineEditingOverlay
                            || usesExteriorBoundaryArrows
                            || swiftUIOwnsWholeMoveFallbackChrome,
                        liveOverlayOwnsVisual:
                            retainedVectorGeometryIsReady
                            && (endBoundaryArrowOwnsActiveReorder
                                || (isActiveBoundaryDragSegment
                                    && (isBoundaryWholeMovePreview
                                        || activeBoundaryEdge == .end))),
                        preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                        isPlaying: context.isPlaying,
                        onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                        onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                        onBeginDrag: { behavior in
                            gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: behavior, subtitles: context.subtitles, videoState: context.videoState)
                        },
                        onSelectSegment: {
                            callbacks.onTouchSelectSubtitleSegment(block.segment.id)
                        },
                        onDoubleTap: {
                            guard let proposal = SubtitleSegmentMergeProposal.resolveForSegmentLongPress(
                                from: context.subtitles,
                                segmentID: block.segment.id,
                                target: .next,
                                fps: context.videoState.normalizedFPS,
                                totalFrames: totalFrames
                            ) else { return }
                            callbacks.onRequestSubtitleMergeProposal(proposal)
                        },
                        onDragChanged: { targetFrame, behavior in
                            let speechRanges = NLEDragSkimmingPolicy.speechRangesForBoundaryDrag(
                                behavior: behavior,
                                speechRanges: context.speechRanges
                            )
                            gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: behavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                        },
                        onDragEnded: { targetFrame, behavior in
                            let speechRanges = NLEDragSkimmingPolicy.speechRangesForBoundaryDrag(
                                behavior: behavior,
                                speechRanges: context.speechRanges
                            )
                            gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: behavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: speechRanges, cutCandidates: context.cutBoundaryCandidates, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                        },
                        allowsLongPressReorder: allowsSubtitleSegmentMovement,
                        onLongPressReorderBegan: { startLocationX in
                            gestureManager.cancelBoundaryDrag()
                            gestureManager.beginSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                inputRoute: SubtitleBoundaryArrowLongPressRoutingState
                                    .inputRoute(for: .end),
                                dragScreenX: startLocationX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                contentOffsetX: layout.contentOffsetX,
                                pinsMidpointToPlayhead: false
                            )
                        },
                        onLongPressReorderChanged: { translationX in
                            guard let selection = gestureManager
                                .activeSegmentLongPressSelectionAction,
                                  selection.anchorSegmentID == block.segment.id else {
                                return
                            }
                            let targetFrame = SubtitleSegmentDragPreviewPolicy
                                .wholeSegmentMoveTargetStartFrame(
                                    originalStartFrame: selection.startFrame,
                                    translationX: translationX,
                                    totalFrames: totalFrames,
                                    contentWidth: layout.contentWidth
                                )
                            _ = gestureManager.updateSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
                                contentWidth: layout.contentWidth,
                                contentOffsetX: layout.contentOffsetX
                            )
                        },
                        onLongPressReorderEnded: { translationX in
                            guard let selection = gestureManager
                                .activeSegmentLongPressSelectionAction,
                                  selection.anchorSegmentID == block.segment.id else {
                                gestureManager.cancelSegmentLongPressMerge(
                                    segmentID: block.segment.id
                                )
                                return
                            }
                            let targetFrame = SubtitleSegmentDragPreviewPolicy
                                .wholeSegmentMoveTargetStartFrame(
                                    originalStartFrame: selection.startFrame,
                                    translationX: translationX,
                                    totalFrames: totalFrames,
                                    contentWidth: layout.contentWidth
                                )
                            gestureManager.finishSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
                                contentWidth: layout.contentWidth,
                                contentOffsetX: layout.contentOffsetX
                            )
                        },
                        onLongPressReorderCancelled: {
                            gestureManager.cancelSegmentLongPressMerge(
                                segmentID: block.segment.id
                            )
                        }
                    )
                        .id("\(block.segment.id)-end-arrow")
                        .position(
                            x: endArrowCenterX,
                            y: endArrowTouchLayout.touchTargetCenterY
                        )
                        .zIndex(
                            block.segment.isGap
                                ? Double(SubtitleSegmentVisualContract.activeHandleZ + 2)
                                : gestureManager.isSegmentMovingAsWhole(block.segment.id)
                                ? Double(SubtitleSegmentVisualContract.activeHandleZ - 1)
                                : 24
                        )
                    }
                }
                // Topmost, and the ONLY node above the diamond band: the gap
                // owns every touch inside its own rectangle. That is what makes
                // the painted "+" reachable (both neighbouring 52 pt diamond
                // targets used to cover it) AND what stops a press on the gap's
                // border from grabbing a neighbour's handle and dragging its
                // chrome. Outside a gap this view answers nothing, so subtitle
                // bodies and their handles keep their own owners, and a drag
                // that starts on a gap still pans this lane.
                if !silenceAddTouchTargets.isEmpty {
                    TimelineSilenceAddTouchOverlay(
                        targets: silenceAddTouchTargets,
                        isEnabled: laneOverlayOwnsGapTouches,
                        onAdd: { target in
                            guard let segment = visibleBlockLayouts.first(
                                where: { $0.block.segment.id == target.id }
                            )?.block.segment else { return }
                            callbacks.onAddSubtitleFromSilenceSegment(segment)
                        },
                        onPanBegan: { location in
                            beginSubtitleEditModeSegmentPan(
                                at: location,
                                totalFrames: totalFrames
                            )
                        },
                        onPanChanged: { location in
                            updateSubtitleEditModeSegmentPan(
                                at: location,
                                finished: false,
                                layout: layout,
                                totalFrames: totalFrames
                            )
                        },
                        onPanEnded: { location in
                            updateSubtitleEditModeSegmentPan(
                                at: location,
                                finished: true,
                                layout: layout,
                                totalFrames: totalFrames
                            )
                        },
                        onMoveBegan: { target, location in
                            guard allowsSubtitleSegmentMovement else { return }
                            gestureManager.beginSegmentLongPressMerge(
                                segmentID: target.id,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                inputRoute: "silence_lane_overlay",
                                dragScreenX: location.x,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                contentOffsetX: layout.contentOffsetX,
                                pinsMidpointToPlayhead: false
                            )
                        },
                        onMoveChanged: { target, translationX, _ in
                            guard allowsSubtitleSegmentMovement,
                                  let selection = gestureManager
                                    .activeSegmentLongPressSelectionAction,
                                  selection.anchorSegmentID == target.id else {
                                return
                            }
                            let targetFrame = SubtitleSegmentDragPreviewPolicy
                                .wholeSegmentMoveTargetStartFrame(
                                    originalStartFrame: selection.startFrame,
                                    translationX: translationX,
                                    totalFrames: totalFrames,
                                    contentWidth: layout.contentWidth
                                )
                            _ = gestureManager.updateSegmentLongPressMerge(
                                segmentID: target.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
                                contentWidth: layout.contentWidth,
                                contentOffsetX: layout.contentOffsetX
                            )
                        },
                        onMoveEnded: { target, translationX, _ in
                            guard allowsSubtitleSegmentMovement,
                                  let selection = gestureManager
                                    .activeSegmentLongPressSelectionAction,
                                  selection.anchorSegmentID == target.id else {
                                gestureManager.cancelSegmentLongPressMerge(
                                    segmentID: target.id
                                )
                                return
                            }
                            let targetFrame = SubtitleSegmentDragPreviewPolicy
                                .wholeSegmentMoveTargetStartFrame(
                                    originalStartFrame: selection.startFrame,
                                    translationX: translationX,
                                    totalFrames: totalFrames,
                                    contentWidth: layout.contentWidth
                                )
                            gestureManager.finishSegmentLongPressMerge(
                                segmentID: target.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
                                contentWidth: layout.contentWidth,
                                contentOffsetX: layout.contentOffsetX
                            )
                        },
                        onMoveCancelled: { target in
                            gestureManager.cancelSegmentLongPressMerge(
                                segmentID: target.id
                            )
                        }
                    )
                    .frame(
                        width: layout.contentWidth,
                        height: segmentBlockHeight
                    )
                    .position(
                        x: layout.contentWidth / 2,
                        y: segmentCenterY
                    )
                    .zIndex(
                        Double(SubtitleSegmentVisualContract.activeHandleZ + 1)
                    )
                    .accessibilityHidden(true)
                }
            }
            .coordinateSpace(name: TimelineBoundaryDragCoordinateSpace.name)
            .transaction { transaction in
                transaction.disablesAnimations = true
                transaction.animation = nil
            }
            .onAppear {
                recordStaticRenderSurfaceRebuildIfNeeded(
                    signature: staticRenderSignature,
                    rebuildKey: staticSurfaceRebuildKey,
                    contentWidth: layout.contentWidth,
                    contentOffsetX: layout.contentOffsetX,
                    viewportWidth: layout.viewportWidth,
                    isPlaying: context.isPlaying,
                    retainedPlaybackWindow: retainedRenderWindow.isRetained
                )
                recordTimelineRenderPacketSampleIfNeeded(
                    reason: "appear",
                    currentFrame: context.videoState.currentFrame,
                    totalFrames: totalFrames,
                    sourceFPS: context.videoState.normalizedFPS,
                    renderBlocks: visibleRenderBlocks,
                    totalSubtitleRenderNodeCount: blocks.count,
                    renderFrameRange: retainedRenderWindow.frameRange,
                    retainedRenderWindowState: retainedRenderWindow.cacheState,
                    retainedRenderWindowCacheHit: retainedRenderWindow.cacheHit,
                    staticRenderSignature: staticRenderSignature,
                    textLayoutDiagnostics: textLayoutDiagnostics,
                    dynamicOverlayDiagnostics: dynamicOverlayDiagnostics,
                    retainedStaticTextLayerDiagnostics: retainedStaticTextLayerDiagnostics,
                    primitivePressureDiagnostics: primitivePressureDiagnostics,
                    densePrimitiveReducerDiagnostics: densePrimitiveReducerDiagnostics,
                    viewportStaticTextSourcePruningDiagnostics: c125StaticTextSourceResolution.diagnostics,
                    viewportStaticTextSurfacePruningDiagnostics: viewportStaticTextSurfacePruningDiagnostics,
                    viewportOverdrawDiagnostics: viewportOverdrawDiagnostics,
                    viewportLayerClipDiagnostics: viewportLayerClipDiagnostics,
                    staticFillSurfaceDiagnostics: staticFillSurfaceDiagnostics,
                    viewportStaticFillSurfacePruningDiagnostics: viewportStaticFillSurfacePruningDiagnostics,
                    visibleLayoutPrecomputeDiagnostics: visibleLayoutResolution.diagnostics,
                    retainedPageResolution: layout.retainedPageResolution,
                    contentWidth: layout.contentWidth,
                    isPlaying: context.isPlaying,
                    retainedPlaybackWindow: retainedRenderWindow.isRetained,
                    now: ProcessInfo.processInfo.systemUptime,
                    force: true
                )
                let callbacks = SubtitleFrameTrackGestureCallbacks(
                    onCancelSubtitleSelectionMove: callbacks.onCancelSubtitleSelectionMove,
                    onBeginSubtitleBoundaryDrag: callbacks.onBeginSubtitleBoundaryDrag,
                    onFinishSubtitleBoundaryDrag: callbacks.onFinishSubtitleBoundaryDrag,
                    onCancelSubtitleBoundaryDrag: callbacks.onCancelSubtitleBoundaryDrag,
                    onRequestSubtitleMergeProposal: callbacks.onRequestSubtitleMergeProposal,
                    onApplySubtitleSegmentUXCommitPlan:
                        callbacks.onApplySubtitleSegmentUXCommitPlan,
                    onBeginSubtitleSelectionMove: callbacks.onBeginSubtitleSelectionMove,
                    onFinishSubtitleSelectionMove: callbacks.onFinishSubtitleSelectionMove,
                    onBeginSubtitleSegmentMove: callbacks.onBeginSubtitleSegmentMove,
                    onFinishSubtitleSegmentMove: callbacks.onFinishSubtitleSegmentMove,
                    onCancelSubtitleSegmentMove: callbacks.onCancelSubtitleSegmentMove,
                    onTouchSelectSubtitleSegment: callbacks.onTouchSelectSubtitleSegment,
                    onCancelSubtitleSelectionAction: callbacks.onCancelSubtitleSelectionAction,
                    onUserNavigationStarted: callbacks.onUserNavigationStarted,
                    onScrubToFrame: callbacks.onScrubToFrame,
                    onCommitSubtitleMoveToFrame:
                        callbacks.onCommitSubtitleMoveToFrame
                )
                gestureManager.configureCallbacks(callbacks)
                gestureManager.configureLivePresentationCoordinator(
                    context.committedSubtitlePresentationCoordinator
                )
                gestureManager.configureDragPreviewClock()
                gestureManager.refreshSelectionResolutionContext(subtitles: context.subtitles, videoState: context.videoState, force: true)
                enforceTimelineEditingAvailability(allowsTimelineEditing)
            }
            .onChange(of: gestureManager.cachedSelectionResolutionRefreshToken) { _, _ in
                gestureManager.refreshSelectionResolutionContext(subtitles: context.subtitles, videoState: context.videoState)
            }
            .onChange(
                of: wholeSegmentMoveCanonicalHiddenSegmentIDs
            ) { previousIDs, newIDs in
                recordWholeSegmentMoveFallbackSuppression(
                    previousIDs: previousIDs,
                    hiddenIDs: newIDs,
                    visibleSegmentIDs: Set(
                        visibleRealBlocks.map(\.segment.id)
                    ),
                    interactiveSegmentIDs: Set(
                        c114InteractiveBlockLayouts.map(\.block.segment.id)
                    ),
                    chromeSourceSegmentIDs: Set(
                        c114ChromeOverlayBlockLayouts.map(
                            \.block.segment.id
                        )
                    ),
                    boundaryHandleSegmentIDs: Set(
                        c114BoundaryHandleBlockLayouts.map(
                            \.block.segment.id
                        )
                    ),
                    swiftUIPageBuildsBaseArtwork:
                        swiftUIPageBuildsBaseArtwork,
                    retainedVectorGeometryIsReady:
                        retainedVectorGeometryIsReady,
                    contentWidth: layout.contentWidth,
                    viewportWidth: layout.viewportWidth
                )
            }
            .onAppear {
                recordModeTransitionPresentationOwnership(
                    phase: "swiftui_lane_appeared",
                    signature: modeTransitionOwnershipSignature,
                    layout: layout,
                    retainedVectorGeometryIsReady:
                        retainedVectorGeometryIsReady,
                    swiftUIPageBuildsBaseArtwork:
                        swiftUIPageBuildsBaseArtwork,
                    visibleRenderBlockCount: viewportRenderBlocks.count,
                    staticFillSurfaceCount:
                        viewportStaticFillSurfaces.count,
                    staticTextSurfaceCount:
                        viewportStaticTextSurfaces.count
                )
            }
            .onChange(of: modeTransitionOwnershipSignature) { _, newValue in
                recordModeTransitionPresentationOwnership(
                    phase: "swiftui_lane_ownership_changed",
                    signature: newValue,
                    layout: layout,
                    retainedVectorGeometryIsReady:
                        retainedVectorGeometryIsReady,
                    swiftUIPageBuildsBaseArtwork:
                        swiftUIPageBuildsBaseArtwork,
                    visibleRenderBlockCount: viewportRenderBlocks.count,
                    staticFillSurfaceCount:
                        viewportStaticFillSurfaces.count,
                    staticTextSurfaceCount:
                        viewportStaticTextSurfaces.count
                )
            }
            .onChange(of: context.subtitles) { _, newSubtitles in
                gestureManager.completeCommittedBoundaryPreviewIfNeeded()
                gestureManager.refreshSelectionResolutionContext(subtitles: newSubtitles, videoState: context.videoState, force: true)
            }
            .onChange(of: allowsTimelineEditing) { _, isEditingAllowed in
                enforceTimelineEditingAvailability(isEditingAllowed)
            }
            .onChange(of: allowsSubtitleSegmentMovement) { _, _ in
                enforceTimelineEditingAvailability(allowsTimelineEditing)
            }
            // O(1) gate. Keying this on `staticRenderSignature` compared every
            // visible block rect (p50 52, max 575) on every body evaluation,
            // including every pinch/pan/playback input frame.
            .onChange(of: staticSurfaceRebuildKey) { _, newRebuildKey in
                recordStaticRenderSurfaceRebuildIfNeeded(
                    signature: staticRenderSignature,
                    rebuildKey: newRebuildKey,
                    contentWidth: layout.contentWidth,
                    contentOffsetX: layout.contentOffsetX,
                    viewportWidth: layout.viewportWidth,
                    isPlaying: context.isPlaying,
                    retainedPlaybackWindow: retainedRenderWindow.isRetained
                )
            }
            .onChange(of: context.videoState.currentFrame) { _, newFrame in
                guard !context.isPlaying,
                      ProcessInfo.processInfo.environment["TAPTION_XCUI_TOUCH_KEYBOARD_PROOF"] == "1",
                      context.editingSubtitleID != nil,
                      context.isSoftwareKeyboardVisibleDuringEditing else { return }
                recordTimelineRenderPacketSampleIfNeeded(
                    reason: "touch_keyboard_xcui_drag_frame_change",
                    currentFrame: newFrame,
                    totalFrames: totalFrames,
                    sourceFPS: context.videoState.normalizedFPS,
                    renderBlocks: visibleRenderBlocks,
                    totalSubtitleRenderNodeCount: blocks.count,
                    renderFrameRange: retainedRenderWindow.frameRange,
                    retainedRenderWindowState: retainedRenderWindow.cacheState,
                    retainedRenderWindowCacheHit: retainedRenderWindow.cacheHit,
                    staticRenderSignature: staticRenderSignature,
                    textLayoutDiagnostics: textLayoutDiagnostics,
                    dynamicOverlayDiagnostics: dynamicOverlayDiagnostics,
                    retainedStaticTextLayerDiagnostics: retainedStaticTextLayerDiagnostics,
                    primitivePressureDiagnostics: primitivePressureDiagnostics,
                    densePrimitiveReducerDiagnostics: densePrimitiveReducerDiagnostics,
                    viewportStaticTextSourcePruningDiagnostics: c125StaticTextSourceResolution.diagnostics,
                    viewportStaticTextSurfacePruningDiagnostics: viewportStaticTextSurfacePruningDiagnostics,
                    viewportOverdrawDiagnostics: viewportOverdrawDiagnostics,
                    viewportLayerClipDiagnostics: viewportLayerClipDiagnostics,
                    staticFillSurfaceDiagnostics: staticFillSurfaceDiagnostics,
                    viewportStaticFillSurfacePruningDiagnostics: viewportStaticFillSurfacePruningDiagnostics,
                    visibleLayoutPrecomputeDiagnostics: visibleLayoutResolution.diagnostics,
                    retainedPageResolution: layout.retainedPageResolution,
                    contentWidth: layout.contentWidth,
                    isPlaying: context.isPlaying,
                    retainedPlaybackWindow: retainedRenderWindow.isRetained,
                    now: ProcessInfo.processInfo.systemUptime,
                    force: true
                )
            }
            .onReceive(context.playTimePublisher) { playbackTime in
                recordTimelineRenderPacketSampleIfNeeded(
                    reason: "playback_tick",
                    currentFrame: playbackTime.currentFrame,
                    totalFrames: totalFrames,
                    sourceFPS: context.videoState.normalizedFPS,
                    renderBlocks: visibleRenderBlocks,
                    totalSubtitleRenderNodeCount: blocks.count,
                    renderFrameRange: retainedRenderWindow.frameRange,
                    retainedRenderWindowState: retainedRenderWindow.cacheState,
                    retainedRenderWindowCacheHit: retainedRenderWindow.cacheHit,
                    staticRenderSignature: staticRenderSignature,
                    textLayoutDiagnostics: textLayoutDiagnostics,
                    dynamicOverlayDiagnostics: dynamicOverlayDiagnostics,
                    retainedStaticTextLayerDiagnostics: retainedStaticTextLayerDiagnostics,
                    primitivePressureDiagnostics: primitivePressureDiagnostics,
                    densePrimitiveReducerDiagnostics: densePrimitiveReducerDiagnostics,
                    viewportStaticTextSourcePruningDiagnostics: c125StaticTextSourceResolution.diagnostics,
                    viewportStaticTextSurfacePruningDiagnostics: viewportStaticTextSurfacePruningDiagnostics,
                    viewportOverdrawDiagnostics: viewportOverdrawDiagnostics,
                    viewportLayerClipDiagnostics: viewportLayerClipDiagnostics,
                    staticFillSurfaceDiagnostics: staticFillSurfaceDiagnostics,
                    viewportStaticFillSurfacePruningDiagnostics: viewportStaticFillSurfacePruningDiagnostics,
                    visibleLayoutPrecomputeDiagnostics: visibleLayoutResolution.diagnostics,
                    retainedPageResolution: layout.retainedPageResolution,
                    contentWidth: layout.contentWidth,
                    isPlaying: context.isPlaying,
                    retainedPlaybackWindow: retainedRenderWindow.isRetained,
                    now: ProcessInfo.processInfo.systemUptime
                )
            }
            .onDisappear {
                recordModeTransitionPresentationOwnership(
                    phase: "swiftui_lane_disappeared",
                    signature: modeTransitionOwnershipSignature,
                    layout: layout,
                    retainedVectorGeometryIsReady:
                        retainedVectorGeometryIsReady,
                    swiftUIPageBuildsBaseArtwork:
                        swiftUIPageBuildsBaseArtwork,
                    visibleRenderBlockCount: viewportRenderBlocks.count,
                    staticFillSurfaceCount:
                        viewportStaticFillSurfaces.count,
                    staticTextSurfaceCount:
                        viewportStaticTextSurfaces.count
                )
                gestureManager.stopDragPreviewClock()
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: UIApplication.willResignActiveNotification
                )
            ) { _ in
                gestureManager.cancelSegmentMoveForSystemInterruption()
            }
            .simultaneousGesture(segmentSweepSelectionGesture)
            .simultaneousGesture(cancelSegmentSelectionGesture)
            .onChange(of: renderedSnapFeedback) { _, newValue in
                let snapped = newValue?.candidateKind == "playhead"
                callbacks.onPlayheadSnapChanged(snapped)
            }
            .modifier(
                TimelineDragEdgeAutoScrollModifier(
                    clock: dragEdgeAutoScrollClock,
                    isActive: SubtitleSegmentMoveEdgeAutoScrollPolicy
                        .isInteractionActive(
                            dragScreenX:
                                gestureManager.activeSegmentMoveDragScreenX,
                            targetFrame: dragEdgeAutoScrollTargetFrame,
                            hasPhysicalHorizontalMovement:
                                gestureManager
                                    .segmentMoveHasPhysicalHorizontalMovement,
                            slotBands: subtitleMoveAutoScrollSlotBands
                        ),
                    layout: layout,
                    totalFrames: totalFrames,
                    targetFrame: dragEdgeAutoScrollTargetFrame,
                    dragScreenX: gestureManager.activeSegmentMoveDragScreenX,
                    speedMode:
                        gestureManager.activeSegmentMoveDragScreenX == nil
                        ? .edgeProximity
                        : .constantMaximum,
                    constantMaximumSlotBands:
                        subtitleMoveAutoScrollSlotBands,
                    maximumVelocity:
                        SubtitleSegmentMoveEdgeAutoScrollPolicy
                            .maximumVelocity,
                    viewportState: context.viewportState,
                    onContentOffsetConsumed: { consumedDelta in
                        gestureManager.consumeWholeSegmentMoveAutoScroll(
                            consumedDelta,
                            contentWidth: layout.contentWidth,
                            subtitles: context.subtitles,
                            videoState: context.videoState,
                            totalFrames: totalFrames,
                            enableMagnetSnapping:
                                editorInterfaceSettings.enableMagnetSnapping,
                            magnetSnappingStrengthStep:
                                editorInterfaceSettings
                                    .magnetSnappingStrengthStep
                        )
                    },
                    onFixedCenterFrameNudge: { frame in
                        callbacks.onScrubToFrame(frame, false)
                    }
                )
            )
            .onReceive(
                NotificationCenter.default.publisher(
                    for: .taptionAdaptiveCacheBudgetDidChange
                )
            ) { _ in
                adaptiveCacheBudgetGeneration &+= 1
            }
        }
    }

    private func recordWholeSegmentMoveFallbackSuppression(
        previousIDs: Set<UUID>,
        hiddenIDs: Set<UUID>,
        visibleSegmentIDs: Set<UUID>,
        interactiveSegmentIDs: Set<UUID>,
        chromeSourceSegmentIDs: Set<UUID>,
        boundaryHandleSegmentIDs: Set<UUID>,
        swiftUIPageBuildsBaseArtwork: Bool,
        retainedVectorGeometryIsReady: Bool,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) {
        let visibleHiddenIDs = hiddenIDs.intersection(visibleSegmentIDs)
        let interactiveHiddenIDs = hiddenIDs.intersection(
            interactiveSegmentIDs
        )
        let chromeHiddenIDs = hiddenIDs.intersection(
            chromeSourceSegmentIDs
        )
        let boundaryHandleHiddenIDs = hiddenIDs.intersection(
            boundaryHandleSegmentIDs
        )
        AutomationLogger.shared.log(
            "subtitle_whole_move_swiftui_suppression_reconciled",
            fields: [
                // Joins this hosted-page record to the outer
                // `subtitle_whole_move_identity_resolved` record that
                // materialized the page with this set.
                "identity_generation": .string(
                    String(
                        SubtitleFrameTrackRetainedContentIdentity
                            .suppressionIdentityGeneration
                    )
                ),
                "move_session_revision": .string(
                    String(gestureManager.segmentMoveSourceSessionRevision)
                ),
                "active_segment_move_key": .string(
                    gestureManager.activeSegmentMoveDragKey ?? ""
                ),
                "visual_kind": .string(
                    gestureManager.activeSegmentMoveVisualKind.rawValue
                ),
                "previous_hidden_segment_ids": .string(
                    AutomationLogger.sortedIDList(previousIDs)
                ),
                "hidden_segment_count": .int(hiddenIDs.count),
                "hidden_segment_ids": .string(
                    AutomationLogger.sortedIDList(hiddenIDs)
                ),
                "published_replacement_segment_ids": .string(
                    AutomationLogger.sortedIDList(
                        gestureManager
                            .liveWholeSegmentMoveReplacementSegmentIDs
                    )
                ),
                "visible_hidden_segment_ids": .string(
                    AutomationLogger.sortedIDList(visibleHiddenIDs)
                ),
                "interactive_block_hidden_segment_ids": .string(
                    AutomationLogger.sortedIDList(interactiveHiddenIDs)
                ),
                "chrome_source_hidden_segment_ids": .string(
                    AutomationLogger.sortedIDList(chromeHiddenIDs)
                ),
                "chrome_rendered_hidden_segment_count": .int(0),
                "boundary_handle_source_hidden_segment_ids": .string(
                    AutomationLogger.sortedIDList(boundaryHandleHiddenIDs)
                ),
                // The editing-session target is the ONE block that still draws
                // an opaque cover tile plus its own text copy above the
                // retained node, so a device log has to say whether the moved
                // segment was that block. Without these two fields a
                // suppressed record cannot distinguish the reported gray-row
                // world from an ordinary move of a non-editing segment.
                "editing_target_id": .string(
                    context.editingSubtitleID?.uuidString ?? ""
                ),
                "editing_target_in_replacement": .bool(
                    context.editingSubtitleID.map(hiddenIDs.contains) ?? false
                ),
                "swiftui_page_builds_base_artwork": .bool(
                    swiftUIPageBuildsBaseArtwork
                ),
                "retained_vector_geometry_ready": .bool(
                    retainedVectorGeometryIsReady
                ),
                "content_width": .double(Double(contentWidth)),
                "viewport_width": .double(Double(viewportWidth)),
                "status": .string(
                    hiddenIDs.isEmpty ? "released" : "suppressed"
                )
            ]
        )
    }

    private func recordModeTransitionPresentationOwnership(
        phase: String,
        signature: SubtitleModeTransitionPresentationOwnershipSignature,
        layout: TimelineViewportLayout,
        retainedVectorGeometryIsReady: Bool,
        swiftUIPageBuildsBaseArtwork: Bool,
        visibleRenderBlockCount: Int,
        staticFillSurfaceCount: Int,
        staticTextSurfaceCount: Int
    ) {
        let owner: String
        if retainedVectorGeometryIsReady && swiftUIPageBuildsBaseArtwork {
            owner = "both_invalid"
        } else if retainedVectorGeometryIsReady {
            owner = "retained_vector"
        } else if swiftUIPageBuildsBaseArtwork {
            owner = "swiftui_fallback"
        } else {
            owner = "none_invalid"
        }
        AutomationLogger.shared.log(
            "subtitle_mode_transition_presentation_ownership",
            fields: [
                "phase": .string(phase),
                "swiftui_lane_owner_id": .string(
                    String(describing: ObjectIdentifier(gestureManager))
                ),
                "editor_ui_mode": .string(signature.editorMode),
                "transition_generation": .string(
                    String(signature.transitionGeneration)
                ),
                "subtitles_revision": .int(signature.subtitlesRevision),
                "editing_subtitle_id": .string(
                    signature.editingSubtitleID?.uuidString ?? ""
                ),
                "selected_subtitle_id": .string(
                    context.selectedSubtitleID?.uuidString ?? ""
                ),
                "active_subtitle_id": .string(
                    context.activeSubtitleID?.uuidString ?? ""
                ),
                "content_offset_x": .double(
                    Double(layout.contentOffsetX)
                ),
                "content_width": .double(Double(layout.contentWidth)),
                "viewport_width": .double(Double(layout.viewportWidth)),
                "canonical_lane_viewport_width": .double(
                    Double(canonicalLaneViewportWidth ?? -1)
                ),
                "retained_vector_policy_enabled": .bool(
                    TimelineSegmentSurfaceLayerPolicy.isEnabled
                ),
                "retained_vector_geometry_ready": .bool(
                    retainedVectorGeometryIsReady
                ),
                "swiftui_page_builds_base_artwork": .bool(
                    swiftUIPageBuildsBaseArtwork
                ),
                "resolved_base_artwork_owner": .string(owner),
                "visible_render_block_count": .int(
                    visibleRenderBlockCount
                ),
                "static_fill_surface_count": .int(
                    staticFillSurfaceCount
                ),
                "static_text_surface_count": .int(
                    staticTextSurfaceCount
                ),
                "signature_visible_render_block_count": .int(
                    signature.visibleRenderBlockCount
                ),
                "signature_static_fill_surface_count": .int(
                    signature.staticFillSurfaceCount
                ),
                "signature_static_text_surface_count": .int(
                    signature.staticTextSurfaceCount
                ),
                "content_width_signature_matches": .bool(
                    signature.contentWidthMilliPoints
                        == Int((layout.contentWidth * 1_000).rounded())
                ),
                "viewport_width_signature_matches": .bool(
                    signature.viewportWidthMilliPoints
                        == Int((layout.viewportWidth * 1_000).rounded())
                ),
                "status": .string(
                    owner == "retained_vector"
                        || owner == "swiftui_fallback"
                        ? "single_owner"
                        : "invalid_owner_count"
                )
            ]
        )
    }

    private func resolvedLongPressSelectionIDs(
        forcedSelectionMoveState: SubtitleSegmentSelectionActionState?,
        forcedLongPressSelectionState: SubtitleSegmentSelectionActionState?
    ) -> Set<UUID> {
        var ids: Set<UUID> = []
        if let selection = gestureManager.activeSegmentLongPressSelectionAction,
           gestureManager.dragSegmentID(from: gestureManager.activeSegmentMoveDragKey) == selection.anchorSegmentID {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = context.subtitleSelectionActionState {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = context.subtitleSelectionMoveState {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = forcedSelectionMoveState {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = forcedLongPressSelectionState {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = gestureManager.activeSegmentDragSelectionAction {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        return ids
    }

    private func staticTextSourceResolution(
        for visibleBlockLayouts: [VisibleBlockLayout],
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow,
        criticalSegmentIDs: Set<UUID>,
        textFocusRenderingIDs: Set<UUID>? = nil
    ) -> SubtitleTimelineStaticTextSourceResolution {
        var resolvedBlockLayouts: [VisibleBlockLayout] = []
        resolvedBlockLayouts.reserveCapacity(visibleBlockLayouts.count)
        var baselineStaticTextBlockCount = 0
        var preparedStaticTextBlockCount = 0
        var criticalPreservedStaticTextBlockCount = 0

        for blockLayout in visibleBlockLayouts {
            let segment = blockLayout.block.segment
            let displayWidth = segment.isGap ? blockLayout.width : blockLayout.visualWidth
            let isTextEditing =
                KeyboardNavigationOverlayPolicy.shouldRenderTimelineTextInput(
                    editingSubtitleID: context.editingSubtitleID,
                    segmentID: segment.id,
                    keyboardNavigationMode: context.keyboardNavigationMode,
                    hostsEditModeSubtitleOverlayEditor:
                        context.hostsEditModeSubtitleOverlayEditor
                )
            let shouldRenderText = TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
                blockDisplayWidth: Double(displayWidth),
                isTextEditing: isTextEditing,
                usesAggressivePhoneSegmentSimplification: usesAggressivePhoneSegmentSimplification(
                    displayWidth: displayWidth
                )
            )
            guard shouldRenderText else { continue }
            // Text focus-LOD: outside the playhead/focus window drop to
            // fill-only. The editing segment is never dropped.
            if let textFocusRenderingIDs,
               !isTextEditing,
               !textFocusRenderingIDs.contains(segment.id) {
                continue
            }

            let rect = CGRect(
                x: segment.isGap ? blockLayout.startX : blockLayout.visualX,
                y: 0,
                width: max(1, displayWidth),
                height: 1
            )
            let isCritical = criticalSegmentIDs.contains(segment.id)
            let isInsideSourceWindow = sourceWindow.intersects(rect)
            let shouldKeep = SegmentTimelineViewportStaticTextSourcePruningPolicy.keepsStaticTextSource(
                segmentID: segment.id,
                rect: rect,
                criticalSegmentIDs: criticalSegmentIDs,
                sourceWindow: sourceWindow
            )
            guard shouldKeep else {
                if !segment.isGap && !isTextEditing {
                    baselineStaticTextBlockCount += 1
                }
                continue
            }

            resolvedBlockLayouts.append(blockLayout)
            guard !segment.isGap, !isTextEditing else { continue }
            baselineStaticTextBlockCount += 1
            preparedStaticTextBlockCount += 1
            if isCritical && !isInsideSourceWindow {
                criticalPreservedStaticTextBlockCount += 1
            }
        }

        return SubtitleTimelineStaticTextSourceResolution(
            blockLayouts: resolvedBlockLayouts,
            diagnostics: SegmentTimelineViewportStaticTextSourcePruningDiagnostics(
                baselineStaticTextBlockCount: baselineStaticTextBlockCount,
                preparedStaticTextBlockCount: preparedStaticTextBlockCount,
                criticalPreservedStaticTextBlockCount: criticalPreservedStaticTextBlockCount,
                viewportMinX: sourceWindow.minX,
                viewportMaxX: sourceWindow.maxX
            )
        )
    }

    private func cachedTextLayoutPassResolution(
        visibleLayoutRevision: UInt64,
        visibleBlockLayouts: [VisibleBlockLayout],
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow,
        criticalSegmentIDs: Set<UUID>,
        timelineFontSize: CGFloat,
        textFocusRenderingIDs: Set<UUID>? = nil
    ) -> SubtitleFrameTrackTextLayoutPassCacheResolution {
        let preparationKey = SubtitleFrameTrackTextLayoutPreparationKey(
            visibleLayoutRevision: visibleLayoutRevision,
            sourceWindow: sourceWindow,
            criticalSegmentIDs: criticalSegmentIDs,
            editingSubtitleID: context.editingSubtitleID,
            timelineFontSize: timelineFontSize,
            maxDisplayLineCount: SubtitleMultilineTextPolicy.maxExplicitLineCount,
            textFocusRenderingIDs: textFocusRenderingIDs,
            usesPhoneSimplificationPolicy: UIDevice.current.userInterfaceIdiom == .phone
        )
        return textLayoutPreparationCache.resolve(key: preparationKey) {
            uncachedTextLayoutPassResolution(
                visibleLayoutRevision: visibleLayoutRevision,
                visibleBlockLayouts: visibleBlockLayouts,
                sourceWindow: sourceWindow,
                criticalSegmentIDs: criticalSegmentIDs,
                timelineFontSize: timelineFontSize,
                textFocusRenderingIDs: textFocusRenderingIDs
            )
        }
    }

    private func emptyOverviewTextLayoutPassResolution(
        visibleLayoutRevision: UInt64,
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow,
        timelineFontSize: CGFloat
    ) -> SubtitleFrameTrackTextLayoutPassCacheResolution {
        let generation = SubtitleFrameTrackCacheGeneration.textLayoutPass(
            visibleLayoutRevision: visibleLayoutRevision,
            sourceWindow: sourceWindow,
            criticalSegmentIDs: [],
            editingSubtitleID: nil,
            timelineFontSize: timelineFontSize,
            maxDisplayLineCount: SubtitleMultilineTextPolicy.maxExplicitLineCount,
            aggressiveSimplificationStates: [],
            textFocusRenderingIDs: nil
        )
        return textLayoutPassCache.resolveEmpty(generation: generation)
    }

    private func uncachedTextLayoutPassResolution(
        visibleLayoutRevision: UInt64,
        visibleBlockLayouts: [VisibleBlockLayout],
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow,
        criticalSegmentIDs: Set<UUID>,
        timelineFontSize: CGFloat,
        textFocusRenderingIDs: Set<UUID>? = nil
    ) -> SubtitleFrameTrackTextLayoutPassCacheResolution {
        let eligibility: SubtitleFrameTrackTextLayoutEligibility? = {
            guard SubtitleFrameTrackEmptyTextPassWiring.isEnabled else { return nil }
            return SubtitleFrameTrackTextLayoutEligibility.resolve(
                visibleBlockLayouts: visibleBlockLayouts,
                editingSubtitleID: context.editingSubtitleID,
                textFocusRenderingIDs: textFocusRenderingIDs,
                usesAggressivePhoneSegmentSimplification: { displayWidth in
                    usesAggressivePhoneSegmentSimplification(displayWidth: displayWidth)
                }
            )
        }()
        let aggressiveSimplificationStates = eligibility?.aggressiveSimplificationStates
            ?? visibleBlockLayouts.map { blockLayout in
                let segment = blockLayout.block.segment
                let displayWidth = segment.isGap ? blockLayout.width : blockLayout.visualWidth
                return usesAggressivePhoneSegmentSimplification(displayWidth: displayWidth)
            }
        let generation = SubtitleFrameTrackCacheGeneration.textLayoutPass(
            visibleLayoutRevision: visibleLayoutRevision,
            sourceWindow: sourceWindow,
            criticalSegmentIDs: criticalSegmentIDs,
            editingSubtitleID: context.editingSubtitleID,
            timelineFontSize: timelineFontSize,
            maxDisplayLineCount: SubtitleMultilineTextPolicy.maxExplicitLineCount,
            aggressiveSimplificationStates: aggressiveSimplificationStates,
            textFocusRenderingIDs: textFocusRenderingIDs
        )
        if eligibility?.hasRenderableText == false {
            return textLayoutPassCache.resolveEmpty(generation: generation)
        }
        return textLayoutPassCache.resolve(
            generation: generation,
            visibleBlockLayouts: visibleBlockLayouts,
            sourceWindow: sourceWindow,
            criticalSegmentIDs: criticalSegmentIDs,
            editingSubtitleID: context.editingSubtitleID,
            timelineFontSize: timelineFontSize,
            textFocusRenderingIDs: textFocusRenderingIDs,
            usesAggressivePhoneSegmentSimplification: { displayWidth in
                usesAggressivePhoneSegmentSimplification(displayWidth: displayWidth)
            }
        ) {
            let sourceResolution = staticTextSourceResolution(
                for: visibleBlockLayouts,
                sourceWindow: sourceWindow,
                criticalSegmentIDs: criticalSegmentIDs,
                textFocusRenderingIDs: textFocusRenderingIDs
            )
            let pass = textLayoutPass(
                for: sourceResolution.blockLayouts,
                timelineFontSize: timelineFontSize,
                textFocusRenderingIDs: textFocusRenderingIDs
            )
            return SubtitleFrameTrackTextLayoutPassCachePayload(
                staticTextSourceResolution: sourceResolution,
                textLayoutPass: pass
            )
        }
    }

    private static let staticSurfaceRole = "subtitle_frame_track"

    /// Records one static-surface input change.
    ///
    /// The classification authority is `SegmentTimelineStaticSurfaceRebuildKey`,
    /// not the block-rect array. Zoom scale and pan offset are placement
    /// authorities (contract 7/11: position and bounds width only) and can never
    /// produce a rebuild, so `reason = "geometry"` no longer exists. Every
    /// allowed rebuild trigger is an explicit member of the key, so a needed
    /// rebuild is never silently skipped.
    private func recordStaticRenderSurfaceRebuildIfNeeded(
        signature: SegmentTimelineStaticRenderSignature,
        rebuildKey: SegmentTimelineStaticSurfaceRebuildKey,
        contentWidth: CGFloat,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        isPlaying: Bool,
        retainedPlaybackWindow: Bool
    ) {
        guard TimelineRenderPerformanceTuning.usesSubtitleStaticRenderDiagnosticsLogging,
              SegmentTimelineStaticRenderCachePolicy.shouldRecordRebuild(
                signature: signature,
                contentWidth: contentWidth
              ) else {
            return
        }
        if staticRenderSurfaceDiagnostics.lastRebuildKey == nil {
            SegmentTimelineStaticSurfaceRebuildLedger.shared
                .registerSurface(role: Self.staticSurfaceRole)
        }
        let outcome = SegmentTimelineStaticSurfaceRebuildPolicy.classify(
            previous: staticRenderSurfaceDiagnostics.lastRebuildKey,
            current: rebuildKey,
            previousSignature: staticRenderSurfaceDiagnostics.lastSignature,
            currentSignature: signature
        )
        // Advance the comparison baseline for every classified change (including
        // .none / placement) so the next tick compares against the true latest
        // surface inputs.
        staticRenderSurfaceDiagnostics.lastSignature = signature
        staticRenderSurfaceDiagnostics.lastRebuildKey = rebuildKey

        switch outcome {
        case .none:
            return
        case .placementUpdate(let reason):
            // Zoom/pan reproject the retained surface; nothing is rasterized
            // again and no raster is skipped, so no black-band/freeze contract
            // is touched. Records are written at rebuild time only: count this
            // and let the next rebuild record carry the churn. The bounded
            // fail-safe below exists so a long move-only session still reports
            // once instead of never.
            staticRenderSurfaceDiagnostics.coalescedPlacementUpdateCount += 1
            guard staticRenderSurfaceDiagnostics.coalescedPlacementUpdateCount
                >= SegmentTimelineStaticSurfaceRebuildDiagnostics.placementUpdateSafetyFlushInterval else {
                return
            }
            emitStaticRenderSurfaceRebuild(
                reason: reason,
                signature: signature,
                contentWidth: contentWidth,
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                isPlaying: isPlaying,
                retainedPlaybackWindow: retainedPlaybackWindow,
                incrementsRebuildCount: false
            )
        case .rebuild(let reason):
            emitStaticRenderSurfaceRebuild(
                reason: reason,
                signature: signature,
                contentWidth: contentWidth,
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                isPlaying: isPlaying,
                retainedPlaybackWindow: retainedPlaybackWindow,
                incrementsRebuildCount: true
            )
        }
    }

    private func emitStaticRenderSurfaceRebuild(
        reason: SegmentTimelineStaticSurfaceRebuildReason,
        signature: SegmentTimelineStaticRenderSignature,
        contentWidth: CGFloat,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        isPlaying: Bool,
        retainedPlaybackWindow: Bool,
        incrementsRebuildCount: Bool
    ) {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger.shared
        if incrementsRebuildCount {
            staticRenderSurfaceDiagnostics.rebuildCount += 1
            ledger.recordRebuild(role: Self.staticSurfaceRole)
        }
        let coalesced = staticRenderSurfaceDiagnostics.coalescedPlacementUpdateCount
        staticRenderSurfaceDiagnostics.coalescedPlacementUpdateCount = 0
        AutomationLogger.shared.log(
            "subtitle_static_render_surface_rebuilt",
            fields: SegmentTimelineStaticSurfaceRebuildDiagnostics.fields(
                reason: reason,
                rebuildCount: staticRenderSurfaceDiagnostics.rebuildCount,
                signature: signature,
                contentWidth: contentWidth,
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                isPlaying: isPlaying,
                retainedPlaybackWindow: retainedPlaybackWindow,
                coalescedPlacementUpdateCount: coalesced,
                surfaceRole: Self.staticSurfaceRole,
                staticRebuildCountByRole: ledger.fieldValue,
                uninstrumentedSurfaceCount: ledger.uninstrumentedSurfaceCount
            )
        )
    }

    private func recordTimelineRenderPacketSampleIfNeeded(
        reason: String,
        currentFrame: Int,
        totalFrames: Int,
        sourceFPS: Double,
        renderBlocks: [SegmentTimelineRenderBlock],
        totalSubtitleRenderNodeCount: Int,
        renderFrameRange: ClosedRange<Int>,
        retainedRenderWindowState: String,
        retainedRenderWindowCacheHit: Bool,
        staticRenderSignature: SegmentTimelineStaticRenderSignature,
        textLayoutDiagnostics: SegmentTimelineTextLayoutDiagnostics,
        dynamicOverlayDiagnostics: SegmentTimelineDynamicOverlayDiagnostics,
        retainedStaticTextLayerDiagnostics: SegmentTimelineRetainedStaticTextLayerDiagnostics,
        primitivePressureDiagnostics: SegmentTimelinePrimitivePressureDiagnostics,
        densePrimitiveReducerDiagnostics: SegmentTimelineDensePrimitiveReducerDiagnostics,
        viewportStaticTextSourcePruningDiagnostics: SegmentTimelineViewportStaticTextSourcePruningDiagnostics,
        viewportStaticTextSurfacePruningDiagnostics: SegmentTimelineViewportStaticTextSurfacePruningDiagnostics,
        viewportOverdrawDiagnostics: SegmentTimelineViewportOverdrawDiagnostics,
        viewportLayerClipDiagnostics: SegmentTimelineViewportLayerClipDiagnostics,
        staticFillSurfaceDiagnostics: SegmentTimelineStaticFillSurfaceDiagnostics,
        viewportStaticFillSurfacePruningDiagnostics: SegmentTimelineViewportStaticFillSurfacePruningDiagnostics,
        visibleLayoutPrecomputeDiagnostics: SegmentTimelineVisibleLayoutPrecomputeDiagnostics,
        retainedPageResolution: TimelineRetainedContentLayerResolution?,
        contentWidth: CGFloat,
        isPlaying: Bool,
        retainedPlaybackWindow: Bool,
        now: TimeInterval,
        force: Bool = false
    ) {
        guard TimelineRenderPerformanceTuning.usesSubtitleStaticRenderDiagnosticsLogging else { return }
        guard force || isPlaying else { return }
        guard force || now - lastRenderPacketSampleUptime >= 1.0 else { return }
        lastRenderPacketSampleUptime = now
        renderPacketSampleCount += 1
        let displayFPS = PlaybackRefreshClock.supportedDisplayFPS()
        let observerFPS = PlaybackRefreshClock.observerFPS(
            forSourceFPS: sourceFPS,
            displayFPS: displayFPS
        )
        var fields = SegmentTimelineRenderPacketDiagnostics.fields(
                reason: reason,
                sampleIndex: renderPacketSampleCount,
                renderBlocks: renderBlocks,
                contentWidth: contentWidth,
                currentFrame: currentFrame,
                totalFrames: totalFrames,
                sourceFPS: sourceFPS,
                observerFPS: observerFPS,
                displayFPS: displayFPS,
                isPlaying: isPlaying,
                retainedPlaybackWindow: retainedPlaybackWindow,
                isC103VisibleRangeFilteringActive: true,
                visibleSubtitleRenderNodeCount: renderBlocks.count,
                subtitleRenderNodeSkippedCount: max(0, totalSubtitleRenderNodeCount - renderBlocks.count),
                frameTimeWidgetSyncSampleCount: renderPacketSampleCount,
                renderFrameRange: renderFrameRange,
                retainedRenderWindowState: retainedRenderWindowState,
                retainedRenderWindowCacheHit: retainedRenderWindowCacheHit,
                staticRenderSignatureID: staticRenderSignature.c104StableDiagnosticsID,
                textLayoutDiagnostics: textLayoutDiagnostics,
                dynamicOverlayDiagnostics: dynamicOverlayDiagnostics,
                retainedStaticTextLayerDiagnostics: retainedStaticTextLayerDiagnostics,
                primitivePressureDiagnostics: primitivePressureDiagnostics,
                densePrimitiveReducerDiagnostics: densePrimitiveReducerDiagnostics,
                viewportStaticTextSourcePruningDiagnostics: viewportStaticTextSourcePruningDiagnostics,
                viewportStaticTextSurfacePruningDiagnostics: viewportStaticTextSurfacePruningDiagnostics,
                viewportOverdrawDiagnostics: viewportOverdrawDiagnostics,
                viewportLayerClipDiagnostics: viewportLayerClipDiagnostics,
                staticFillSurfaceDiagnostics: staticFillSurfaceDiagnostics,
                viewportStaticFillSurfacePruningDiagnostics: viewportStaticFillSurfacePruningDiagnostics,
                visibleLayoutPrecomputeDiagnostics: visibleLayoutPrecomputeDiagnostics,
                surfaceRole: "subtitle_frame_track"
            )
        fields["gpu_retained_page_generation"] = .int(
            Int(clamping: retainedPageResolution?.generation ?? 0)
        )
        fields["gpu_retained_frame_lower"] = .int(
            retainedPageResolution?.frameRange.lowerBound ?? -1
        )
        fields["gpu_retained_frame_upper"] = .int(
            retainedPageResolution?.frameRange.upperBound ?? -1
        )
        fields["gpu_retained_viewport_count"] = .double(
            Double(retainedPageResolution?.residentViewportCount ?? 0)
        )
        AutomationLogger.shared.log(
            "timeline_render_packet_sample",
            fields: fields
        )
    }

    private func textLayoutPass(
        for visibleBlockLayouts: [VisibleBlockLayout],
        timelineFontSize: CGFloat,
        textFocusRenderingIDs: Set<UUID>? = nil
    ) -> SubtitleTimelineTextLayoutPass {
        var staticTextBlockCount = 0
        var editingTextBlockCount = 0
        var visibleTextLineCount = 0
        var visibleTextCharacterCount = 0
        var displayLineCacheLookupCount = 0
        var displayLineCacheHitCount = 0
        var displayLineCacheMissCount = 0
        var displayLinesBySegmentID: [UUID: [String]] = [:]
        var visibleDisplayLineCacheKeys = Set<SubtitleTimelineDisplayLineCacheKey>()
        visibleDisplayLineCacheKeys.reserveCapacity(visibleBlockLayouts.count)

        for blockLayout in visibleBlockLayouts {
            let segment = blockLayout.block.segment
            let displayWidth = segment.isGap ? blockLayout.width : blockLayout.visualWidth
            let isTextEditing =
                KeyboardNavigationOverlayPolicy.shouldRenderTimelineTextInput(
                    editingSubtitleID: context.editingSubtitleID,
                    segmentID: segment.id,
                    keyboardNavigationMode: context.keyboardNavigationMode,
                    hostsEditModeSubtitleOverlayEditor:
                        context.hostsEditModeSubtitleOverlayEditor
                )
            let shouldRenderText = TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
                blockDisplayWidth: Double(displayWidth),
                isTextEditing: isTextEditing,
                usesAggressivePhoneSegmentSimplification: usesAggressivePhoneSegmentSimplification(
                    displayWidth: displayWidth
                )
            )
            guard shouldRenderText else { continue }
            if let textFocusRenderingIDs,
               !isTextEditing,
               !textFocusRenderingIDs.contains(segment.id) {
                continue
            }

            if isTextEditing {
                editingTextBlockCount += 1
                continue
            }
            guard !segment.isGap else { continue }

            staticTextBlockCount += 1
            displayLineCacheLookupCount += 1
            let textEdgeInset = SubtitleSegmentTextSafeAreaPolicy.edgeInset(
                segmentWidth: displayWidth,
                arrowInset: blockLayout.arrowInset,
                arrowWidth: BoundaryHandleInteractionTuning.arrowVisibleWidth
            )
            let wrappingWidth = max(1, displayWidth - textEdgeInset * 2)
            let blockHeight = max(58, ceil(timelineFontSize * 2 + 40))
            let maxVisibleLineCount =
                TimelineSubtitleSegmentTextPresentationPolicy.maximumVisibleLineCount(
                    blockHeight: blockHeight,
                    fontSize: timelineFontSize
                )
            let cacheKey = SubtitleTimelineDisplayLineCacheKey(
                segmentID: segment.id,
                text: segment.text,
                widthMilliPoints: Int((wrappingWidth * 1_000).rounded()),
                fontSizeMilliPoints: Int((max(0, timelineFontSize) * 1_000).rounded()),
                maxLines: maxVisibleLineCount
            )
            visibleDisplayLineCacheKeys.insert(cacheKey)
            let cached = displayLineCache.displayLines(
                for: segment,
                width: wrappingWidth,
                fontSize: timelineFontSize,
                maxLines: maxVisibleLineCount
            )
            if cached.isHit {
                displayLineCacheHitCount += 1
            } else {
                displayLineCacheMissCount += 1
            }
            displayLinesBySegmentID[segment.id] = cached.displayLines
            let displayLines = cached.displayLines
            visibleTextLineCount += displayLines.count
            visibleTextCharacterCount += displayLines.reduce(0) { $0 + $1.count }
        }
        displayLineCache.retainOnly(visibleDisplayLineCacheKeys)

        return SubtitleTimelineTextLayoutPass(
            diagnostics: SegmentTimelineTextLayoutDiagnostics(
                staticTextBlockCount: staticTextBlockCount,
                editingTextBlockCount: editingTextBlockCount,
                visibleTextLineCount: visibleTextLineCount,
                visibleTextCharacterCount: visibleTextCharacterCount,
                usesEquatableStaticTextReuse: true,
                usesRetainedDisplayLineCache: true,
                displayLineCacheLookupCount: displayLineCacheLookupCount,
                displayLineCacheHitCount: displayLineCacheHitCount,
                displayLineCacheMissCount: displayLineCacheMissCount
            ),
            displayLinesBySegmentID: displayLinesBySegmentID
        )
    }

    private func usesAggressivePhoneSegmentSimplification(displayWidth: CGFloat) -> Bool {
        UIDevice.current.userInterfaceIdiom == .phone && displayWidth < 88
    }
}
