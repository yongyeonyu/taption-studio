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

struct SubtitleModeTransitionPresentationOwnershipSignature:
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

struct SubtitleSegmentRetainedRenderWindowResolution {
    let frameRange: ClosedRange<Int>
    let isRetained: Bool
    let cacheState: String
    let cacheHit: Bool
}

final class SubtitleSegmentRetainedRenderWindowCache: ObservableObject {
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

final class SubtitleTimelineStaticTextSourceWindowCache: ObservableObject {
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
final class SubtitleTimelineGPUResidentPageCache: ObservableObject {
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

struct SubtitleTimelineDisplayLineCacheKey: Hashable {
    let segmentID: UUID
    let text: String
    let widthMilliPoints: Int
    let fontSizeMilliPoints: Int
    let maxLines: Int
}

struct SubtitleTimelineDisplayLineCacheResult {
    let displayLines: [String]
    let isHit: Bool
}

final class SubtitleTimelineDisplayLineCache: ObservableObject {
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
final class SubtitleTimelineDisplayRowsCache: ObservableObject {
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
        let fpsMilliframe = Int64(
            (TaptionCoreEngine.FrameTimeQuantizer.normalizeFPS(fps) * 1_000)
                .rounded()
        )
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

struct SubtitleFrameTrackVisibleLayoutResolution {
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

struct SubtitleFrameTrackBlockCollectionSignature: Equatable {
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
    private(set) var incrementalPatchCount = 0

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
        editScript: TimelineSpliceEditScript? = nil,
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

        let normalizedFPSMilliframe = Self.fpsMilliframe(fps)
        let normalizedDisplayFrameRanges =
            SubtitleFrameTrackCacheGeneration.boundaryFrameRanges(displayFrameRanges)
        let normalizedForcedRanges =
            SubtitleFrameTrackCacheGeneration.boundaryFrameRanges(forcedSelectionMovePreviewFrameRanges)

        if let lastPayload,
           let lastSignature,
           splitPreview == nil,
           lastSignature.totalFrames == totalFrames,
           lastSignature.fpsMilliframe == normalizedFPSMilliframe,
           lastSignature.displayFrameRanges == normalizedDisplayFrameRanges,
           lastSignature.splitPreview == nil,
           lastSignature.forcedSelectionMovePreviewFrameRanges == normalizedForcedRanges,
           lastSignature.magnetSnappingStrengthStep == magnetSnappingStrengthStep,
           displaySubtitles.count == lastPayload.blockCollection.blocks.count,
           displaySubtitles.count == lastSignature.displaySubtitles.count,
           let offset = Self.singleTextOnlyDiffOffset(
               previous: lastSignature.displaySubtitles,
               next: displaySubtitles,
               hint: editScript
           ),
           displaySubtitles.indices.contains(offset) {
            let existingBlock = lastPayload.blockCollection.blocks[offset]
            let previousSegment = lastSignature.displaySubtitles[offset]
            let updatedSegment = displaySubtitles[offset]
            if existingBlock.id == updatedSegment.id,
               previousSegment.id == updatedSegment.id,
               previousSegment.start == updatedSegment.start,
               previousSegment.end == updatedSegment.end,
               previousSegment.isGap == updatedSegment.isGap,
               previousSegment.index == updatedSegment.index {
                incrementalPatchCount += 1
                let patchedBlock = SegmentTimelineBlock(
                    id: existingBlock.id,
                    segment: updatedSegment,
                    startFrame: existingBlock.startFrame,
                    endFrame: existingBlock.endFrame
                )
                var nextBlocks = lastPayload.blockCollection.blocks
                nextBlocks[offset] = patchedBlock
                var nextBlocksByID = lastPayload.blockCollection.blocksByID
                nextBlocksByID[updatedSegment.id] = patchedBlock
                let patchedPayload = SubtitleFrameTrackBlockCollectionCachePayload(
                    blockCollection: SegmentTimelineBlockCollection(
                        blocks: nextBlocks,
                        blocksByID: nextBlocksByID,
                        blockIndexByID: lastPayload.blockCollection.blockIndexByID
                    ),
                    attachedDiamondHandleKeys: lastPayload.attachedDiamondHandleKeys
                )
                var nextSignatureRows = lastSignature.displaySubtitles
                nextSignatureRows[offset] = updatedSegment
                currentPayloadGeneration = SubtitleFrameTrackCacheGeneration.nextRevision(
                    after: currentPayloadGeneration
                )
                self.lastGeneration = generation
                self.lastSignature = SubtitleFrameTrackBlockCollectionSignature(
                    displaySubtitles: nextSignatureRows,
                    totalFrames: totalFrames,
                    fpsMilliframe: normalizedFPSMilliframe,
                    displayFrameRanges: normalizedDisplayFrameRanges,
                    splitPreview: nil,
                    forcedSelectionMovePreviewFrameRanges: normalizedForcedRanges,
                    magnetSnappingStrengthStep: magnetSnappingStrengthStep
                )
                self.lastPayload = patchedPayload
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.blockCollection.rawValue,
                    hit: true
                )
                return SubtitleFrameTrackBlockCollectionResolution(
                    blockCollection: patchedPayload.blockCollection,
                    attachedDiamondHandleKeys: patchedPayload.attachedDiamondHandleKeys,
                    generation: currentPayloadGeneration,
                    cacheHit: false
                )
            }
        }

        let signature = SubtitleFrameTrackBlockCollectionSignature(
            displaySubtitles: displaySubtitles,
            totalFrames: totalFrames,
            fpsMilliframe: normalizedFPSMilliframe,
            displayFrameRanges: normalizedDisplayFrameRanges,
            splitPreview: splitPreview,
            forcedSelectionMovePreviewFrameRanges: normalizedForcedRanges,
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

    private static func singleTextOnlyDiffOffset(
        previous: [SubtitleSegment],
        next: [SubtitleSegment],
        hint: TimelineSpliceEditScript?
    ) -> Int? {
        if case .textOnly(let offset) = hint,
           previous.indices.contains(offset),
           next.indices.contains(offset) {
            return offset
        }
        var diffOffset: Int?
        for index in previous.indices {
            if previous[index] != next[index] {
                if diffOffset != nil {
                    return nil
                }
                diffOffset = index
            }
        }
        return diffOffset
    }

    private static func fpsMilliframe(_ fps: Double) -> Int64 {
        Int64(
            (TaptionCoreEngine.FrameTimeQuantizer.normalizeFPS(fps) * 1_000)
                .rounded()
        )
    }

}

struct SubtitleFrameTrackVisibleLayoutCacheKey: Equatable {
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

struct SubtitleFrameTrackVisibleLayoutBlockSignature: Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let startFrame: Int
    let endFrame: Int
}

final class SubtitleFrameTrackVisibleLayoutCache: ObservableObject {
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
        let frameTransform = TaptionCoreEngine.PackagedTimelineFrameXTransform(
            contentWidth: frameGeometry.contentWidth,
            totalFrames: frameGeometry.totalFrames
        )
        let visibleBlockLayouts = candidateVisibleBlocks.map { block in
            visibleBlockLayout(
                for: block,
                frameTransform: frameTransform,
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
        frameTransform: TaptionCoreEngine.PackagedTimelineFrameXTransform,
        attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey>,
        arrowSize: CGSize
    ) -> SubtitleFrameTrackView.VisibleBlockLayout {
        let startX = frameTransform.contentX(forFrame: block.startFrame)
        let endX = frameTransform.contentX(forFrame: block.endFrame)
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

struct SubtitleFrameTrackDynamicFillOverlayPrimitive: Identifiable, Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let rect: CGRect
    let drawsStartEdge: Bool
    let drawsEndEdge: Bool
}

struct SubtitleFrameTrackDissolveOverlayLayer: View {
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

struct SubtitleFrameTrackDynamicOverlayLayer: View {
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

struct SubtitleFrameTrackLocalizedPlaybackVisualPrimitive: Identifiable, Equatable {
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

struct SubtitleFrameTrackLocalizedHighlightStyle {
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

struct SubtitleFrameTrackLocalizedHighlightPresentation {
    let id: UUID
    let rect: CGRect
    let neutralStyle: SubtitleFrameTrackLocalizedHighlightStyle
    let activeStyle: SubtitleFrameTrackLocalizedHighlightStyle
}

/// The active-segment highlight changes on subtitle boundaries, but the
/// segment page and its text do not. Keep that highlight in retained Core
/// Animation layers so a boundary tick mutates at most three small GPU-backed
/// shapes instead of invalidating a SwiftUI `ForEach` above the static page.
struct SubtitleFrameTrackLocalizedPlaybackVisualLayer: UIViewRepresentable {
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
final class SubtitleFrameTrackLocalizedHighlightHostView: UIView {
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
