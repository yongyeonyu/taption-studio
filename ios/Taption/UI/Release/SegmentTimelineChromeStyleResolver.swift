import SwiftUI

struct SegmentTimelineChromeStyle {
    let fill: Color
    let stroke: Color
    let lineWidth: CGFloat
    let usesDashedStroke: Bool
}

nonisolated struct SegmentTimelineStaticRenderSignature: Equatable {
    struct Block: Equatable {
        let id: UUID
        let rect: CGRect
        let isGap: Bool
    }

    let blocks: [Block]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    let usesWhiteMode: Bool

    var c104StableDiagnosticsID: String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        Self.append("blocks:\(blocks.count)", to: &hash)
        for block in blocks {
            Self.append(block.id.uuidString, to: &hash)
            Self.append(Self.roundedRectKey(block.rect), to: &hash)
            Self.append(block.isGap ? "gap" : "subtitle", to: &hash)
        }
        for id in mergePreviewCandidateSegmentIDs.map(\.uuidString).sorted() {
            Self.append("merge:\(id)", to: &hash)
        }
        Self.append(usesWhiteMode ? "white" : "normal", to: &hash)
        return String(hash, radix: 16)
    }

    static func == (
        lhs: SegmentTimelineStaticRenderSignature,
        rhs: SegmentTimelineStaticRenderSignature
    ) -> Bool {
        lhs.blocks == rhs.blocks &&
            lhs.mergePreviewCandidateSegmentIDs == rhs.mergePreviewCandidateSegmentIDs &&
            lhs.usesWhiteMode == rhs.usesWhiteMode
    }

    static func make(
        renderBlocks: [SegmentTimelineRenderBlock],
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        usesWhiteMode: Bool
    ) -> SegmentTimelineStaticRenderSignature {
        SegmentTimelineStaticRenderSignature(
            blocks: renderBlocks.map { block in
                Block(
                    id: block.id,
                    rect: block.rect,
                    isGap: block.segment.isGap
                )
            },
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode
        )
    }

    private static func append(_ value: String, to hash: inout UInt64) {
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        hash ^= 0xff
        hash = hash &* 1_099_511_628_211
    }

    private static func roundedRectKey(_ rect: CGRect) -> String {
        [
            rounded(rect.minX),
            rounded(rect.minY),
            rounded(rect.width),
            rounded(rect.height)
        ]
            .map(String.init)
            .joined(separator: ",")
    }

    private static func rounded(_ value: CGFloat) -> Int {
        guard value.isFinite else { return 0 }
        return Int((Double(value) * 10).rounded())
    }
}

nonisolated enum SegmentTimelineStaticRenderCacheRebuildReason: String, Equatable {
    case firstRender = "first_render"
    case geometry = "geometry"
    case selection = "selection"
    case mergePreview = "merge_preview"
    case palette = "palette"
}

nonisolated enum SegmentTimelineStaticRenderCachePolicy {
    static func shouldRecordRebuild(
        signature: SegmentTimelineStaticRenderSignature,
        contentWidth: CGFloat
    ) -> Bool {
        contentWidth.isFinite && contentWidth > 1 && !signature.blocks.isEmpty
    }

    static func rebuildReason(
        previous: SegmentTimelineStaticRenderSignature?,
        current: SegmentTimelineStaticRenderSignature
    ) -> SegmentTimelineStaticRenderCacheRebuildReason? {
        guard let previous else { return .firstRender }
        guard previous != current else { return nil }
        if previous.blocks != current.blocks {
            return .geometry
        }
        if previous.mergePreviewCandidateSegmentIDs != current.mergePreviewCandidateSegmentIDs {
            return .mergePreview
        }
        if previous.usesWhiteMode != current.usesWhiteMode {
            return .palette
        }
        return .geometry
    }
}

nonisolated enum SegmentTimelineStaticRenderDiagnostics {
    static func fields(
        reason: SegmentTimelineStaticRenderCacheRebuildReason,
        rebuildCount: Int,
        signature: SegmentTimelineStaticRenderSignature,
        contentWidth: CGFloat,
        isPlaying: Bool = false,
        retainedPlaybackWindow: Bool = false,
        surfaceRole: String = "subtitle_frame_track"
    ) -> [String: AutomationLogValue] {
        [
            "reason": .string(reason.rawValue),
            "surface_role": .string(surfaceRole),
            "static_rebuild_count": .int(max(0, rebuildCount)),
            "visible_block_count": .int(signature.blocks.count),
            "content_width": .double(round2(Double(contentWidth))),
            "is_playing": .bool(isPlaying),
            "retained_playback_window": .bool(retainedPlaybackWindow),
            "active_subtitle_id_present": .bool(signature.activeSubtitleID != nil),
            "selected_subtitle_id_present": .bool(signature.selectedSubtitleID != nil),
            "editing_subtitle_id_present": .bool(signature.editingSubtitleID != nil),
            "dynamic_selection_excluded_from_static_signature": .bool(true),
            "merge_preview_count": .int(signature.mergePreviewCandidateSegmentIDs.count),
            "uses_white_mode": .bool(signature.usesWhiteMode),
            "status": .string("ok")
        ]
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

nonisolated struct SegmentTimelineTextLayoutDiagnostics: Equatable {
    static let zero = SegmentTimelineTextLayoutDiagnostics(
        staticTextBlockCount: 0,
        editingTextBlockCount: 0,
        visibleTextLineCount: 0,
        visibleTextCharacterCount: 0,
        usesEquatableStaticTextReuse: false,
        usesRetainedDisplayLineCache: false
    )

    let staticTextBlockCount: Int
    let editingTextBlockCount: Int
    let visibleTextLineCount: Int
    let visibleTextCharacterCount: Int
    let usesEquatableStaticTextReuse: Bool
    let usesRetainedDisplayLineCache: Bool
    let displayLineCacheLookupCount: Int
    let displayLineCacheHitCount: Int
    let displayLineCacheMissCount: Int

    nonisolated init(
        staticTextBlockCount: Int,
        editingTextBlockCount: Int,
        visibleTextLineCount: Int,
        visibleTextCharacterCount: Int,
        usesEquatableStaticTextReuse: Bool,
        usesRetainedDisplayLineCache: Bool = false,
        displayLineCacheLookupCount: Int = 0,
        displayLineCacheHitCount: Int = 0,
        displayLineCacheMissCount: Int = 0
    ) {
        self.staticTextBlockCount = staticTextBlockCount
        self.editingTextBlockCount = editingTextBlockCount
        self.visibleTextLineCount = visibleTextLineCount
        self.visibleTextCharacterCount = visibleTextCharacterCount
        self.usesEquatableStaticTextReuse = usesEquatableStaticTextReuse
        self.usesRetainedDisplayLineCache = usesRetainedDisplayLineCache
        self.displayLineCacheLookupCount = displayLineCacheLookupCount
        self.displayLineCacheHitCount = displayLineCacheHitCount
        self.displayLineCacheMissCount = displayLineCacheMissCount
    }
}

nonisolated struct SegmentTimelineDynamicOverlayDiagnostics: Equatable {
    static let zero = SegmentTimelineDynamicOverlayDiagnostics(
        dynamicFillOverlayCount: 0,
        subtitleTailOverlayCount: 0,
        playheadOverlayCount: 0,
        frameTimeWidgetOverlayCount: 0,
        subtitlePreviewWidgetOverlayCount: 0
    )

    let dynamicFillOverlayCount: Int
    let subtitleTailOverlayCount: Int
    let playheadOverlayCount: Int
    let frameTimeWidgetOverlayCount: Int
    let subtitlePreviewWidgetOverlayCount: Int

    var totalDynamicOverlayCount: Int {
        [
            dynamicFillOverlayCount,
            subtitleTailOverlayCount,
            playheadOverlayCount,
            frameTimeWidgetOverlayCount,
            subtitlePreviewWidgetOverlayCount
        ].reduce(0) { $0 + max(0, $1) }
    }

    func stabilityKey() -> String {
        return [
            "c106-overlay-owner-v1",
            dynamicFillOverlayCount > 0 ? "dynamic-fill-owner" : "dynamic-fill-idle",
            subtitleTailOverlayCount >= 0 ? "tail-owner" : "tail-idle",
            playheadOverlayCount > 0 ? "playhead-owner" : "playhead-idle",
            frameTimeWidgetOverlayCount > 0 ? "frame-time-owner" : "frame-time-idle",
            subtitlePreviewWidgetOverlayCount > 0 ? "subtitle-preview-owner" : "subtitle-preview-idle"
        ].joined(separator: ":")
    }
}

nonisolated struct SegmentTimelinePrimitivePressureDiagnostics: Equatable {
    static let zero = SegmentTimelinePrimitivePressureDiagnostics(
        staticRenderPrimitiveCount: 0,
        interactiveSegmentPrimitiveCount: 0,
        chromeOverlayPrimitiveCount: 0,
        localizedPlaybackPrimitiveCount: 0,
        dynamicOverlayPrimitiveCount: 0,
        playheadTailPrimitiveCount: 0,
        retainedStaticGeometryPrimitiveCount: 0,
        retainedStaticGeometryFrameSpan: 0,
        staticGeometryRetainedDuringPlayback: false,
        dynamicOverlaySeparatedFromStaticGeometry: true
    )

    let staticRenderPrimitiveCount: Int
    let interactiveSegmentPrimitiveCount: Int
    let chromeOverlayPrimitiveCount: Int
    let localizedPlaybackPrimitiveCount: Int
    let dynamicOverlayPrimitiveCount: Int
    let playheadTailPrimitiveCount: Int
    let retainedStaticGeometryPrimitiveCount: Int
    let retainedStaticGeometryFrameSpan: Int
    let staticGeometryRetainedDuringPlayback: Bool
    let dynamicOverlaySeparatedFromStaticGeometry: Bool

    var visibleDensityCount: Int {
        max(0, staticRenderPrimitiveCount)
    }

    var staticLikePrimitiveCount: Int {
        max(0, staticRenderPrimitiveCount)
            + max(0, interactiveSegmentPrimitiveCount)
            + max(0, chromeOverlayPrimitiveCount)
    }

    var dynamicPrimitiveCount: Int {
        max(0, dynamicOverlayPrimitiveCount)
            + max(0, localizedPlaybackPrimitiveCount)
            + max(0, playheadTailPrimitiveCount)
    }

    var totalPrimitiveCount: Int {
        staticLikePrimitiveCount + dynamicPrimitiveCount
    }

    var primitivePressureScore: Double {
        let density = max(1, visibleDensityCount)
        let rawScore = Double(totalPrimitiveCount) / Double(density)
        return (rawScore * 100).rounded() / 100
    }

    var primitivePressureViolationCount: Int {
        dynamicOverlaySeparatedFromStaticGeometry ? 0 : 1
    }

    var ownerCandidate: String {
        if !staticGeometryRetainedDuringPlayback && staticRenderPrimitiveCount > 0 {
            return "retained_static_geometry"
        }
        if dynamicPrimitiveCount > staticLikePrimitiveCount {
            return "dynamic_primitive_pressure"
        }
        if visibleDensityCount >= 64,
           staticLikePrimitiveCount >= max(1, dynamicPrimitiveCount) * 4 {
            return "dense_subtitle_track_primitives"
        }
        return "none"
    }
}

nonisolated struct SegmentTimelineDensePrimitiveReducerDiagnostics: Equatable {
    static let zero = SegmentTimelineDensePrimitiveReducerDiagnostics(
        isActive: false,
        visibleBlockCount: 0,
        baselineInteractiveSegmentPrimitiveCount: 0,
        baselineChromeOverlayPrimitiveCount: 0,
        interactionCriticalSegmentCount: 0
    )

    let isActive: Bool
    let visibleBlockCount: Int
    let baselineInteractiveSegmentPrimitiveCount: Int
    let baselineChromeOverlayPrimitiveCount: Int
    let interactionCriticalSegmentCount: Int

    var baselineStaticPrimitiveCount: Int {
        max(0, visibleBlockCount)
            + max(0, baselineInteractiveSegmentPrimitiveCount)
            + max(0, baselineChromeOverlayPrimitiveCount)
    }

    func skippedInteractiveSegmentPrimitiveCount(actual: Int) -> Int {
        max(0, baselineInteractiveSegmentPrimitiveCount - max(0, actual))
    }

    func hitTestOnlyPrimitiveCount(actualInteractivePrimitiveCount: Int) -> Int {
        skippedInteractiveSegmentPrimitiveCount(actual: actualInteractivePrimitiveCount)
    }

    func inputHitTestPrimitiveCount(actualInteractivePrimitiveCount: Int) -> Int {
        max(0, actualInteractivePrimitiveCount)
            + hitTestOnlyPrimitiveCount(actualInteractivePrimitiveCount: actualInteractivePrimitiveCount)
    }

    func inputHitTestPreservationViolationCount(actualInteractivePrimitiveCount: Int) -> Int {
        guard isActive else { return 0 }
        return inputHitTestPrimitiveCount(actualInteractivePrimitiveCount: actualInteractivePrimitiveCount) >= max(0, visibleBlockCount) ? 0 : 1
    }

    func skippedChromeOverlayPrimitiveCount(actual: Int) -> Int {
        max(0, baselineChromeOverlayPrimitiveCount - max(0, actual))
    }

    func reductionCount(actualStaticPrimitiveCount: Int) -> Int {
        max(0, baselineStaticPrimitiveCount - max(0, actualStaticPrimitiveCount))
    }

    func reductionRatio(actualStaticPrimitiveCount: Int) -> Double {
        let baseline = max(1, baselineStaticPrimitiveCount)
        let ratio = Double(reductionCount(actualStaticPrimitiveCount: actualStaticPrimitiveCount)) / Double(baseline)
        return (ratio * 1_000).rounded() / 1_000
    }

    func violationCount(actualStaticPrimitiveCount: Int) -> Int {
        guard isActive else { return 0 }
        return reductionCount(actualStaticPrimitiveCount: actualStaticPrimitiveCount) > 0 ? 0 : 1
    }

    func ownerCandidate(actualStaticPrimitiveCount: Int) -> String {
        guard isActive else { return "not_active" }
        if violationCount(actualStaticPrimitiveCount: actualStaticPrimitiveCount) > 0 {
            return "dense_subtitle_track_primitives"
        }
        return "dense_subtitle_track_primitives_reduced"
    }
}

nonisolated enum SegmentTimelineDensePrimitiveReducerPolicy {
    static let denseVisibleBlockThreshold = 64

    static func isActive(
        isPlaying: Bool,
        usesLocalizedPlaybackVisualTransaction: Bool,
        visibleBlockCount: Int,
        staticTextBlockCount: Int,
        editingTextBlockCount: Int
    ) -> Bool {
        isPlaying &&
            usesLocalizedPlaybackVisualTransaction &&
            visibleBlockCount >= denseVisibleBlockThreshold &&
            staticTextBlockCount == 0 &&
            editingTextBlockCount == 0
    }

    static func keepsPerBlockPrimitive(
        isReducerActive: Bool,
        segmentID: UUID,
        criticalSegmentIDs: Set<UUID>
    ) -> Bool {
        !isReducerActive || criticalSegmentIDs.contains(segmentID)
    }

    static func needsHitTestOnlyPrimitive(
        isReducerActive: Bool,
        segmentID: UUID,
        criticalSegmentIDs: Set<UUID>
    ) -> Bool {
        isReducerActive && !criticalSegmentIDs.contains(segmentID)
    }
}

nonisolated enum SegmentTimelineRenderPacketDiagnostics {
    static func fields(
        reason: String,
        sampleIndex: Int,
        renderBlocks: [SegmentTimelineRenderBlock],
        contentWidth: CGFloat,
        currentFrame: Int,
        totalFrames: Int,
        sourceFPS: Double,
        observerFPS: Int,
        displayFPS: Int,
        isPlaying: Bool,
        retainedPlaybackWindow: Bool,
        isC103VisibleRangeFilteringActive: Bool = false,
        visibleSubtitleRenderNodeCount: Int? = nil,
        subtitleRenderNodeSkippedCount: Int? = nil,
        frameTimeWidgetSyncSampleCount: Int? = nil,
        renderFrameRange: ClosedRange<Int>? = nil,
        retainedRenderWindowState: String = "unknown",
        retainedRenderWindowCacheHit: Bool = false,
        staticRenderSignatureID: String? = nil,
        textLayoutDiagnostics: SegmentTimelineTextLayoutDiagnostics = .zero,
        dynamicOverlayDiagnostics: SegmentTimelineDynamicOverlayDiagnostics = .zero,
        primitivePressureDiagnostics: SegmentTimelinePrimitivePressureDiagnostics = .zero,
        densePrimitiveReducerDiagnostics: SegmentTimelineDensePrimitiveReducerDiagnostics = .zero,
        surfaceRole: String = "subtitle_frame_track"
    ) -> [String: AutomationLogValue] {
        let windowLower = max(0, renderFrameRange?.lowerBound ?? 0)
        let windowUpper = max(windowLower, renderFrameRange?.upperBound ?? windowLower)
        let stableSignatureID = staticRenderSignatureID ?? "unavailable"
        let stableKey = [
            "\(windowLower)",
            "\(windowUpper)",
            "\(renderBlocks.count)",
            "\(Int(Double(contentWidth).rounded()))",
            stableSignatureID
        ].joined(separator: ":")
        let dynamicOverlayStabilityKey = dynamicOverlayDiagnostics.stabilityKey()
        let c114ReductionRatio = densePrimitiveReducerDiagnostics.reductionRatio(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c114ViolationCount = densePrimitiveReducerDiagnostics.violationCount(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c114InteractiveReductionCount = densePrimitiveReducerDiagnostics.skippedInteractiveSegmentPrimitiveCount(
            actual: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114HitTestOnlyPrimitiveCount = densePrimitiveReducerDiagnostics.hitTestOnlyPrimitiveCount(
            actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114InputHitTestPrimitiveCount = densePrimitiveReducerDiagnostics.inputHitTestPrimitiveCount(
            actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114InputHitTestPreservationViolationCount = densePrimitiveReducerDiagnostics
            .inputHitTestPreservationViolationCount(
                actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
            )
        let c114ChromeReductionCount = densePrimitiveReducerDiagnostics.skippedChromeOverlayPrimitiveCount(
            actual: primitivePressureDiagnostics.chromeOverlayPrimitiveCount
        )
        let c114StaticReductionCount = densePrimitiveReducerDiagnostics.reductionCount(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c114ReducedStaticPrimitivePressureScore = round2(
            Double(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)) /
                Double(max(1, primitivePressureDiagnostics.visibleDensityCount))
        )
        let c114OwnerCandidate = densePrimitiveReducerDiagnostics.ownerCandidate(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        return [
            "reason": .string(reason),
            "surface_role": .string(surfaceRole),
            "render_packet_sample_index": .int(max(1, sampleIndex)),
            "timeline_render_backend": .string("swiftui"),
            "render_backend": .string("swiftui"),
            "visible_segment_count": .int(renderBlocks.count),
            "content_width": .double(round2(Double(contentWidth))),
            "current_frame": .int(max(0, currentFrame)),
            "total_frames": .int(max(0, totalFrames)),
            "source_fps": .double(round2(sourceFPS)),
            "observer_fps": .int(observerFPS),
            "display_hz": .int(displayFPS),
            "display_fps": .int(displayFPS),
            "is_playing": .bool(isPlaying),
            "retained_playback_window": .bool(retainedPlaybackWindow),
            "is_c103_visible_range_filtering_active": .bool(isC103VisibleRangeFilteringActive),
            "visible_subtitle_render_node_count": .int(max(0, visibleSubtitleRenderNodeCount ?? renderBlocks.count)),
            "subtitle_render_node_skipped_count": .int(max(0, subtitleRenderNodeSkippedCount ?? 0)),
            "frame_time_widget_sync_sample_count": .int(max(0, frameTimeWidgetSyncSampleCount ?? sampleIndex)),
            "c104_render_window_lower_frame": .int(windowLower),
            "c104_render_window_upper_frame": .int(windowUpper),
            "c104_render_window_frame_span": .int(max(0, windowUpper - windowLower)),
            "c104_retained_render_window_state": .string(retainedRenderWindowState),
            "c104_retained_render_window_cache_hit": .bool(retainedRenderWindowCacheHit),
            "c104_static_render_signature_id": .string(stableSignatureID),
            "c104_render_packet_stability_key": .string(stableKey),
            "c105_text_measurement_static_block_count": .int(max(0, textLayoutDiagnostics.staticTextBlockCount)),
            "c105_text_measurement_editing_block_count": .int(max(0, textLayoutDiagnostics.editingTextBlockCount)),
            "c105_text_measurement_line_count": .int(max(0, textLayoutDiagnostics.visibleTextLineCount)),
            "c105_text_measurement_character_count": .int(max(0, textLayoutDiagnostics.visibleTextCharacterCount)),
            "c105_static_text_equatable_reuse_active": .bool(textLayoutDiagnostics.usesEquatableStaticTextReuse),
            "c105_measurement_separated_from_packet_reuse": .bool(textLayoutDiagnostics.usesEquatableStaticTextReuse),
            "is_c115_text_measurement_cache_active": .bool(textLayoutDiagnostics.usesRetainedDisplayLineCache),
            "c115_text_measurement_cache_hit_count": .int(max(0, textLayoutDiagnostics.displayLineCacheHitCount)),
            "c115_text_measurement_cache_miss_count": .int(max(0, textLayoutDiagnostics.displayLineCacheMissCount)),
            "is_c115_visible_text_layout_cache_active": .bool(textLayoutDiagnostics.usesRetainedDisplayLineCache),
            "c115_visible_text_layout_cache_lookup_count": .int(max(0, textLayoutDiagnostics.displayLineCacheLookupCount)),
            "c115_visible_text_layout_cache_hit_count": .int(max(0, textLayoutDiagnostics.displayLineCacheHitCount)),
            "c115_visible_text_layout_cache_miss_count": .int(max(0, textLayoutDiagnostics.displayLineCacheMissCount)),
            "c115_visible_text_layout_cache_hit_ratio": .double(
                round2(
                    Double(max(0, textLayoutDiagnostics.displayLineCacheHitCount)) /
                        Double(max(1, textLayoutDiagnostics.displayLineCacheLookupCount))
                )
            ),
            "c106_dynamic_overlay_layer_owner": .string("subtitle_frame_track_dynamic_overlay"),
            "c106_dynamic_overlay_count": .int(dynamicOverlayDiagnostics.totalDynamicOverlayCount),
            "c106_dynamic_fill_overlay_count": .int(max(0, dynamicOverlayDiagnostics.dynamicFillOverlayCount)),
            "c106_subtitle_tail_overlay_count": .int(max(0, dynamicOverlayDiagnostics.subtitleTailOverlayCount)),
            "c106_playhead_overlay_count": .int(max(0, dynamicOverlayDiagnostics.playheadOverlayCount)),
            "c106_frame_time_widget_overlay_count": .int(max(0, dynamicOverlayDiagnostics.frameTimeWidgetOverlayCount)),
            "c106_subtitle_preview_widget_overlay_count": .int(max(0, dynamicOverlayDiagnostics.subtitlePreviewWidgetOverlayCount)),
            "c106_dynamic_overlay_separated_from_static_signature": .bool(true),
            "c106_static_packet_ignores_dynamic_overlay_position": .bool(true),
            "c106_overlay_packet_stability_key": .string(dynamicOverlayStabilityKey),
            "is_c113_visible_density_primitive_pressure_evidence_active": .bool(isPlaying),
            "c113_visible_density_count": .int(max(0, primitivePressureDiagnostics.visibleDensityCount)),
            "c113_static_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c113_static_render_primitive_count": .int(max(0, primitivePressureDiagnostics.staticRenderPrimitiveCount)),
            "c113_interactive_segment_primitive_count": .int(max(0, primitivePressureDiagnostics.interactiveSegmentPrimitiveCount)),
            "c113_chrome_overlay_primitive_count": .int(max(0, primitivePressureDiagnostics.chromeOverlayPrimitiveCount)),
            "c113_localized_playback_primitive_count": .int(max(0, primitivePressureDiagnostics.localizedPlaybackPrimitiveCount)),
            "c113_dynamic_overlay_primitive_count": .int(max(0, primitivePressureDiagnostics.dynamicOverlayPrimitiveCount)),
            "c113_playhead_tail_primitive_count": .int(max(0, primitivePressureDiagnostics.playheadTailPrimitiveCount)),
            "c113_retained_static_geometry_primitive_count": .int(max(0, primitivePressureDiagnostics.retainedStaticGeometryPrimitiveCount)),
            "c113_retained_static_geometry_frame_span": .int(max(0, primitivePressureDiagnostics.retainedStaticGeometryFrameSpan)),
            "c113_visible_primitive_density_count": .int(max(0, primitivePressureDiagnostics.totalPrimitiveCount)),
            "c113_total_timeline_primitive_count": .int(max(0, primitivePressureDiagnostics.totalPrimitiveCount)),
            "c113_static_like_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c113_dynamic_primitive_count": .int(max(0, primitivePressureDiagnostics.dynamicPrimitiveCount)),
            "c113_primitive_pressure_score": .double(primitivePressureDiagnostics.primitivePressureScore),
            "c113_primitive_pressure_violation_count": .int(
                max(0, primitivePressureDiagnostics.primitivePressureViolationCount)
            ),
            "is_c113_primitive_pressure_violation_detected": .bool(
                primitivePressureDiagnostics.primitivePressureViolationCount > 0
            ),
            "c113_static_geometry_retained_during_playback": .bool(
                primitivePressureDiagnostics.staticGeometryRetainedDuringPlayback
            ),
            "c113_dynamic_overlay_separated_from_static_geometry": .bool(
                primitivePressureDiagnostics.dynamicOverlaySeparatedFromStaticGeometry
            ),
            "c113_visible_density_primitive_pressure_owner_candidate": .string(
                primitivePressureDiagnostics.ownerCandidate
            ),
            "c113_primitive_pressure_owner_candidate": .string(primitivePressureDiagnostics.ownerCandidate),
            "is_c114_dense_subtitle_track_primitive_reducer_active": .bool(
                densePrimitiveReducerDiagnostics.isActive
            ),
            "is_c114_dense_track_primitive_reducer_active": .bool(
                densePrimitiveReducerDiagnostics.isActive
            ),
            "c114_visible_block_count": .int(max(0, densePrimitiveReducerDiagnostics.visibleBlockCount)),
            "c114_baseline_static_primitive_count": .int(
                max(0, densePrimitiveReducerDiagnostics.baselineStaticPrimitiveCount)
            ),
            "c114_static_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c114_reduced_static_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c114_interactive_segment_primitive_count": .int(
                max(0, primitivePressureDiagnostics.interactiveSegmentPrimitiveCount)
            ),
            "c114_chrome_overlay_primitive_count": .int(
                max(0, primitivePressureDiagnostics.chromeOverlayPrimitiveCount)
            ),
            "c114_interactive_primitive_reduction_count": .int(c114InteractiveReductionCount),
            "c114_interactive_segment_primitive_skipped_count": .int(
                c114InteractiveReductionCount
            ),
            "c114_chrome_primitive_reduction_count": .int(c114ChromeReductionCount),
            "c114_chrome_overlay_primitive_skipped_count": .int(
                c114ChromeReductionCount
            ),
            "c114_static_primitive_pressure_reduction_count": .int(c114StaticReductionCount),
            "c114_static_primitive_reduction_count": .int(
                c114StaticReductionCount
            ),
            "c114_reduced_static_primitive_pressure_score": .double(
                c114ReducedStaticPrimitivePressureScore
            ),
            "c114_static_primitive_reduction_ratio": .double(c114ReductionRatio),
            "c114_hit_test_only_primitive_count": .int(c114HitTestOnlyPrimitiveCount),
            "c114_input_hit_test_primitive_count": .int(c114InputHitTestPrimitiveCount),
            "c114_input_hit_test_preservation_violation_count": .int(
                c114InputHitTestPreservationViolationCount
            ),
            "c114_interaction_critical_segment_count": .int(
                max(0, densePrimitiveReducerDiagnostics.interactionCriticalSegmentCount)
            ),
            "c114_dense_subtitle_track_primitive_reducer_violation_count": .int(c114ViolationCount),
            "c114_dense_track_primitive_reducer_violation_count": .int(c114ViolationCount),
            "c114_dense_subtitle_track_primitive_reducer_owner_candidate": .string(c114OwnerCandidate),
            "c114_dense_track_primitive_reducer_owner_candidate": .string(
                c114OwnerCandidate
            ),
            "status": .string("ok")
        ]
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

enum SegmentTimelineChromeStyleResolver {
    static func resolve(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette
    ) -> SegmentTimelineChromeStyle {
        let _ = longPressSelectedSegmentIDs
        let segmentID = segment.id
        let isGap = segment.isGap
        let isOverlap = overlappingSubtitleIDs.contains(segmentID)
        let isBoundaryAdjusted = boundaryDragAdjustedSegmentIDs.contains(segmentID)
        let isMergePreview = mergePreviewCandidateSegmentIDs.contains(segmentID)
        let active = isActive(
            segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID
        )
        let overlapStrokeOpacity: CGFloat = segmentID == selectedSubtitleID ? 1.0 : 0.5

        let fill: Color = {
            if isGap {
                return active ? palette.selectedGapFill : palette.panelBackgroundAlt.opacity(0.56)
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.50)
            }
            return active
                ? palette.selectedSubtitleSegmentFill
                : palette.inactiveSegmentFill
        }()

        let stroke: Color = {
            if isOverlap {
                return Color.red.opacity(overlapStrokeOpacity)
            }
            if isBoundaryAdjusted {
                return (
                    palette.isWhiteModeEnabled
                        ? palette.accentAlert
                        : Color(red: 1.0, green: 0.02, blue: 0.38)
                )
                .opacity(0.95)
            }
            if isGap {
                return active ? palette.selectedGapStroke : palette.gapStroke
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.86)
            }
            return active
                ? palette.accentPrimaryStroke
                : palette.inactiveSegmentStroke
        }()

        let lineWidth: CGFloat = {
            if isOverlap || isBoundaryAdjusted {
                return 2.3
            }
            if isMergePreview {
                return 2
            }
            return active ? 2 : 1
        }()

        return SegmentTimelineChromeStyle(
            fill: fill,
            stroke: stroke,
            lineWidth: lineWidth,
            usesDashedStroke: isBoundaryAdjusted
        )
    }

    private static func isActive(
        _ segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?
    ) -> Bool {
        segment.id == activeSubtitleID ||
            segment.id == selectedSubtitleID ||
            segment.id == editingSubtitleID
    }
}

struct SegmentTimelineChromeOverlayView: View {
    let segment: SubtitleSegment
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )

        Group {
            if style.usesDashedStroke {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        style.stroke,
                        style: StrokeStyle(lineWidth: style.lineWidth, dash: [4, 3], dashPhase: 0)
                    )
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(style.stroke, lineWidth: style.lineWidth)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleSegmentTrackCanvasLayer: View {
    let renderBlocks: [SegmentTimelineRenderBlock]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    let usesWhiteMode: Bool
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    var staticRenderSignature: SegmentTimelineStaticRenderSignature {
        SegmentTimelineStaticRenderSignature.make(
            renderBlocks: renderBlocks,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode
        )
    }

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            for block in orderedBlocks {
                draw(block: block, in: size, context: &context)
            }
        }
        .subtitleTrackDrawingGroupIfNeeded()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var orderedBlocks: [SegmentTimelineRenderBlock] {
        guard !mergePreviewCandidateSegmentIDs.isEmpty else { return renderBlocks }
        var regularBlocks: [SegmentTimelineRenderBlock] = []
        var mergePreviewBlocks: [SegmentTimelineRenderBlock] = []
        regularBlocks.reserveCapacity(renderBlocks.count)
        mergePreviewBlocks.reserveCapacity(min(renderBlocks.count, mergePreviewCandidateSegmentIDs.count))

        for renderBlock in renderBlocks {
            if mergePreviewCandidateSegmentIDs.contains(renderBlock.segment.id) {
                mergePreviewBlocks.append(renderBlock)
            } else {
                regularBlocks.append(renderBlock)
            }
        }
        return regularBlocks + mergePreviewBlocks
    }

    private func draw(
        block: SegmentTimelineRenderBlock,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let fillRect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            block.rect,
            displayScale: displayScale
        )
        guard fillRect.minX <= size.width, fillRect.maxX >= 0 else { return }
        let path = Path(fillRect)
        let style = visualStyle(for: block.segment)
        context.fill(path, with: .color(style.fill))
    }

    private func visualStyle(for segment: SubtitleSegment) -> BlockVisualStyle {
        let chromeStyle = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )
        return BlockVisualStyle(fill: chromeStyle.fill)
    }

    struct BlockVisualStyle {
        let fill: Color
    }
}

nonisolated enum SegmentTimelineStaticFillRectPolicy {
    static func pixelAlignedRect(
        _ rect: CGRect,
        displayScale: CGFloat
    ) -> CGRect {
        guard rect.minX.isFinite,
              rect.minY.isFinite,
              rect.maxX.isFinite,
              rect.maxY.isFinite else {
            return .zero
        }
        let scale = max(displayScale, 1)
        let minimumPixel = 1 / scale
        let minX = pixelAligned(rect.minX, scale: scale)
        let minY = pixelAligned(rect.minY, scale: scale)
        let maxX = pixelAligned(rect.maxX, scale: scale)
        let maxY = pixelAligned(rect.maxY, scale: scale)
        return CGRect(
            x: minX,
            y: minY,
            width: max(minimumPixel, maxX - minX),
            height: max(minimumPixel, maxY - minY)
        )
    }

    private static func pixelAligned(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        (value * scale).rounded() / scale
    }
}

nonisolated enum SegmentTimelineDynamicFillOverlayPolicy {
    static func pixelAlignedOverlayRect(
        x: CGFloat,
        centerY: CGFloat,
        width: CGFloat,
        height: CGFloat,
        displayScale: CGFloat
    ) -> CGRect {
        SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            CGRect(
                x: x,
                y: centerY - height / 2,
                width: width,
                height: height
            ),
            displayScale: displayScale
        )
    }

    static func shouldDrawDynamicFill(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        mergePreviewCandidateSegmentIDs: Set<UUID>
    ) -> Bool {
        let segmentID = segment.id
        let isActive = segmentID == activeSubtitleID ||
            segmentID == selectedSubtitleID ||
            segmentID == editingSubtitleID
        guard isActive else { return false }
        guard !segment.isGap else { return true }
        return !mergePreviewCandidateSegmentIDs.contains(segmentID)
    }
}

struct SegmentTimelineDynamicFillOverlayView: View {
    let segment: SubtitleSegment
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Group {
            if SegmentTimelineDynamicFillOverlayPolicy.shouldDrawDynamicFill(
                segment: segment,
                activeSubtitleID: activeSubtitleID,
                selectedSubtitleID: selectedSubtitleID,
                editingSubtitleID: editingSubtitleID,
                mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs
            ) {
                Rectangle().fill(dynamicFill)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var dynamicFill: Color {
        SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        ).fill
    }
}

nonisolated struct SubtitleTrackPlayheadTailPrimitive: Identifiable, Equatable {
    let id: UUID
    let x: CGFloat
    let topY: CGFloat
    let height: CGFloat
    let lineWidth: CGFloat
}

nonisolated enum SubtitleTrackPlayheadTailOverlayPolicy {
    static let defaultLineWidth: CGFloat = 1

    static func primitive(
        id: UUID,
        playheadContentX: CGFloat,
        segmentStartX: CGFloat,
        segmentWidth: CGFloat,
        segmentTopY: CGFloat,
        segmentHeight: CGFloat,
        lineWidth: CGFloat = defaultLineWidth
    ) -> SubtitleTrackPlayheadTailPrimitive? {
        guard let globalX = PlayheadVisualState.subtitleTrackSegmentTailGlobalX(
            playheadContentX: playheadContentX,
            segmentStartX: segmentStartX,
            segmentWidth: segmentWidth
        ) else {
            return nil
        }
        return SubtitleTrackPlayheadTailPrimitive(
            id: id,
            x: globalX,
            topY: segmentTopY,
            height: max(0, segmentHeight),
            lineWidth: max(0, lineWidth)
        )
    }

    static func pixelAlignedRect(
        for primitive: SubtitleTrackPlayheadTailPrimitive,
        displayScale: CGFloat
    ) -> CGRect {
        let scale = max(displayScale, 1)
        let minimumPixel = 1 / scale
        let lineWidth = max(minimumPixel, primitive.lineWidth)
        let originX = pixelAligned(primitive.x - lineWidth / 2, scale: scale)
        let originY = pixelAligned(primitive.topY, scale: scale)
        let maxY = pixelAligned(primitive.topY + primitive.height, scale: scale)
        return CGRect(
            x: originX,
            y: originY,
            width: lineWidth,
            height: max(minimumPixel, maxY - originY)
        )
    }

    private static func pixelAligned(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        (value * scale).rounded() / scale
    }
}

struct SubtitleTrackPlayheadTailOverlay: View {
    let primitives: [SubtitleTrackPlayheadTailPrimitive]
    let visualState: PlayheadVisualState
    let whiteModeEnabled: Bool
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(primitives) { primitive in
                let rect = SubtitleTrackPlayheadTailOverlayPolicy.pixelAlignedRect(
                    for: primitive,
                    displayScale: displayScale
                )
                Rectangle()
                    .fill(tailColor)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var tailColor: Color {
        Color.playheadAccent(
            for: visualState,
            whiteModeEnabled: whiteModeEnabled
        )
        .opacity(PlayheadVisualState.subtitleTrackSegmentTailOpacity)
    }
}

extension SubtitleSegmentTrackCanvasLayer: Equatable {
    static func == (
        lhs: SubtitleSegmentTrackCanvasLayer,
        rhs: SubtitleSegmentTrackCanvasLayer
    ) -> Bool {
        lhs.staticRenderSignature == rhs.staticRenderSignature
    }
}

private extension View {
    @ViewBuilder
    func subtitleTrackDrawingGroupIfNeeded() -> some View {
        if TimelineRenderPerformanceTuning.usesSubtitleSegmentDrawingGroup {
            drawingGroup(opaque: false, colorMode: .linear)
        } else {
            self
        }
    }
}
