import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Owner directive C-2: the static subtitle surface must stop rebuilding for
/// geometry. Zoom scale and pan offset only move position and bounds width
/// (contracts 7/11), so they are placement updates, never rebuilds.
struct SegmentTimelineStaticSurfaceRebuildPolicyTests {
    // MARK: - 1. `reason:"geometry"` is gone

    @Test func rebuildReasonVocabularyHasNoGeometryBucket() {
        let rawValues = Set(SegmentTimelineStaticSurfaceRebuildReason.allCases.map(\.rawValue))

        #expect(!rawValues.contains("geometry"))
        #expect(rawValues == [
            "first_render",
            "document",
            "text",
            "palette",
            "font_size",
            "viewport_size",
            "merge_preview",
            "render_quality",
            "zoom_scale",
            "pan_offset"
        ])
    }

    @Test func allowedAndForbiddenTriggersMatchTheOwnerDirective() {
        #expect(
            SegmentTimelineStaticSurfaceRebuildReason.allowedRebuildTriggers == [
                .firstRender, .document, .text, .palette, .fontSize, .viewportSize,
                .mergePreview, .renderQuality
            ]
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildReason.placementOnlyTriggers == [.zoomScale, .panOffset]
        )
        for reason in SegmentTimelineStaticSurfaceRebuildReason.allCases {
            let isAllowed = SegmentTimelineStaticSurfaceRebuildReason
                .allowedRebuildTriggers.contains(reason)
            #expect(reason.rebuildsStaticSurface == isAllowed)
        }
    }

    /// The load-bearing regression gate: a long zoom + pan + playback +
    /// selection session must produce zero rebuilds.
    @Test func zoomPanPlaybackAndSelectionProduceZeroStaticRebuilds() {
        let blockIDs = (0..<8).map { _ in UUID() }
        var previous = key(contentWidth: 4_000, blockIDs: blockIDs)
        var rebuildCount = 0
        var placementCount = 0
        var noOpCount = 0

        // 60 pinch steps.
        for step in 1...60 {
            let zoomed = key(contentWidth: 4_000 + CGFloat(step) * 137.5, blockIDs: blockIDs)
            record(
                previous: previous,
                current: zoomed,
                rebuilds: &rebuildCount,
                placements: &placementCount,
                noOps: &noOpCount
            )
            previous = zoomed
        }
        // 60 pan steps that translate the timeline without scrolling a
        // different block into the window: the gate must not fire at all.
        for _ in 1...60 {
            let panned = key(contentWidth: 12_250, blockIDs: blockIDs)
            record(
                previous: previous,
                current: panned,
                rebuilds: &rebuildCount,
                placements: &placementCount,
                noOps: &noOpCount
            )
            previous = panned
        }
        // 60 playback ticks that slide the retained window: a different visible
        // subset is sampled while the block collection revision is unchanged.
        for step in 1...60 {
            let slid = key(
                contentWidth: 12_250,
                blockIDs: Array(blockIDs.dropFirst(step % 4).prefix(6))
            )
            record(
                previous: previous,
                current: slid,
                rebuilds: &rebuildCount,
                placements: &placementCount,
                noOps: &noOpCount
            )
            previous = slid
        }

        #expect(rebuildCount == 0)
        #expect(placementCount == 120)
        #expect(noOpCount == 60)
    }

    @Test func zoomIsAPlacementUpdateNotARebuild() {
        let ids = [UUID(), UUID()]
        let base = key(contentWidth: 4_000, blockIDs: ids)
        let zoomed = key(contentWidth: 96_000, blockIDs: ids)

        let outcome = SegmentTimelineStaticSurfaceRebuildPolicy.classify(
            previous: base,
            current: zoomed
        )

        #expect(outcome == .placementUpdate(.zoomScale))
        #expect(outcome.rebuildReason == nil)
        #expect(outcome.placementReason?.rebuildsStaticSurface == false)
    }

    @Test func panOffsetAndSampledWindowAreSeparatedFromViewportSize() {
        let ids = [UUID(), UUID(), UUID()]
        let base = key(contentWidth: 12_000, blockIDs: ids)

        // Pan that keeps the same sampled window leaves the identity untouched,
        // so the gate does not fire and costs nothing.
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(contentWidth: 12_000, blockIDs: ids)
            ) == .none
        )

        // A pan/playback slide that samples a different window is placement.
        let scrolledWindow = key(contentWidth: 12_000, blockIDs: [ids[1], ids[2]])
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(previous: base, current: scrolledWindow)
                == .placementUpdate(.panOffset)
        )

        // Viewport SIZE, in contrast, is an allowed rebuild trigger. Size and
        // offset are separate authorities; only size can rebuild.
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(contentWidth: 12_000, blockIDs: ids, viewportWidth: 1_024)
            ) == .rebuild(.viewportSize)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(contentWidth: 12_000, blockIDs: ids, viewportHeight: 220)
            ) == .rebuild(.viewportSize)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(contentWidth: 12_000, blockIDs: ids, segmentBlockHeight: 60)
            ) == .rebuild(.viewportSize)
        )
    }

    // MARK: - 2. Allowed triggers still rebuild (fail-closed)

    @Test func documentPaletteFontSizeAndMergePreviewStillRebuild() {
        let ids = [UUID(), UUID()]
        let base = key(contentWidth: 12_000, blockIDs: ids)

        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(contentWidth: 12_000, blockIDs: ids, contentRevision: 9)
            ) == .rebuild(.document)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(
                    contentWidth: 12_000,
                    blockIDs: ids,
                    paletteIdentity: "rose-paper"
                )
            ) == .rebuild(.palette)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(
                    contentWidth: 12_000,
                    blockIDs: ids,
                    usesWhiteMode: true
                )
            ) == .rebuild(.palette)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(contentWidth: 12_000, blockIDs: ids, fontSize: 19)
            ) == .rebuild(.fontSize)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(
                    contentWidth: 12_000,
                    blockIDs: ids,
                    mergePreviewCandidateSegmentIDs: [ids[0]]
                )
            ) == .rebuild(.mergePreview)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(
                    contentWidth: 12_000,
                    blockIDs: ids,
                    allowsTimelineEditing: false
                )
            ) == .rebuild(.renderQuality)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: key(
                    contentWidth: 12_000,
                    blockIDs: ids,
                    lodCoalescingMultiplier: 2.5
                )
            ) == .rebuild(.renderQuality)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(previous: nil, current: base)
                == .rebuild(.firstRender)
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(previous: base, current: base) == .none
        )
    }

    /// Not building a static surface that is actually needed would be a blank
    /// timeline. A content revision bump always rebuilds, even when the visible
    /// geometry happens to be byte-identical.
    @Test func contentRevisionBumpWithIdenticalGeometryRebuildsAsText() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let block = SegmentTimelineRenderBlock(
            id: segment.id,
            segment: segment,
            rect: CGRect(x: 20, y: 12, width: 140, height: 44)
        )
        let signature = SegmentTimelineStaticRenderSignature.make(
            renderBlocks: [block],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            mergePreviewCandidateSegmentIDs: [],
            usesWhiteMode: false
        )
        let base = key(contentWidth: 12_000, blockIDs: [segment.id])
        let edited = key(
            contentWidth: 12_000,
            blockIDs: [segment.id],
            contentRevision: 2
        )

        // Identical geometry + revision bump => text-only edit, still a rebuild.
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: edited,
                previousSignature: signature,
                currentSignature: signature
            ) == .rebuild(.text)
        )
        // Without signatures the classifier fails closed to the broader reason.
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(previous: base, current: edited)
                == .rebuild(.document)
        )
        // A retimed block at the same revision-bump is a document rebuild.
        let movedSignature = SegmentTimelineStaticRenderSignature.make(
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 240, y: 12, width: 140, height: 44)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            mergePreviewCandidateSegmentIDs: [],
            usesWhiteMode: false
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: edited,
                previousSignature: signature,
                currentSignature: movedSignature
            ) == .rebuild(.document)
        )
    }

    /// A combined edit + zoom must still rebuild. The rebuild authority is
    /// checked before the placement authority, so zoom can never mask an edit.
    @Test func combinedEditAndZoomStillRebuilds() {
        let ids = [UUID()]
        let base = key(contentWidth: 4_000, blockIDs: ids)
        let editedAndZoomed = key(
            contentWidth: 40_000,
            blockIDs: ids,
            contentRevision: 17
        )

        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(
                previous: base,
                current: editedAndZoomed
            ) == .rebuild(.document)
        )
    }

    // MARK: - 3. Selection stays out of the static signature (no regression)

    @Test func selectionAndPlayheadNeverEnterTheRebuildKey() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let block = SegmentTimelineRenderBlock(
            id: segment.id,
            segment: segment,
            rect: CGRect(x: 20, y: 12, width: 140, height: 44)
        )
        func signature(
            active: UUID?,
            selected: UUID?,
            editing: UUID?
        ) -> SegmentTimelineStaticRenderSignature {
            SegmentTimelineStaticRenderSignature.make(
                renderBlocks: [block],
                activeSubtitleID: active,
                selectedSubtitleID: selected,
                editingSubtitleID: editing,
                mergePreviewCandidateSegmentIDs: [],
                usesWhiteMode: false
            )
        }
        let plain = rebuildKey(signature: signature(active: nil, selected: nil, editing: nil))
        let allSelected = rebuildKey(
            signature: signature(active: segment.id, selected: segment.id, editing: segment.id)
        )

        #expect(plain == allSelected)
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(previous: plain, current: allSelected)
                == .none
        )

        let fields = SegmentTimelineStaticSurfaceRebuildDiagnostics.fields(
            reason: .firstRender,
            rebuildCount: 1,
            signature: signature(active: segment.id, selected: segment.id, editing: segment.id),
            contentWidth: 12_000,
            contentOffsetX: -400,
            viewportWidth: 1_366
        )
        #expect(fields["dynamic_selection_excluded_from_static_signature"] == .bool(true))
        #expect(fields["active_subtitle_id_present"] == .bool(true))
        #expect(fields["selected_subtitle_id_present"] == .bool(true))
        #expect(fields["editing_subtitle_id_present"] == .bool(true))
    }

    // MARK: - 4. Instrumentation

    @Test func diagnosticsFieldsSubdivideTheRebuildReasonAndTriggerClass() {
        let segment = SubtitleSegment(index: 1, start: 1, end: 3, text: "Hello")
        let signature = SegmentTimelineStaticRenderSignature.make(
            renderBlocks: [
                SegmentTimelineRenderBlock(
                    id: segment.id,
                    segment: segment,
                    rect: CGRect(x: 20, y: 12, width: 140, height: 44)
                )
            ],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            mergePreviewCandidateSegmentIDs: [],
            usesWhiteMode: false
        )

        let rebuild = SegmentTimelineStaticSurfaceRebuildDiagnostics.fields(
            reason: .document,
            rebuildCount: 4,
            signature: signature,
            contentWidth: 12_345.678,
            contentOffsetX: -401.234,
            viewportWidth: 1_366,
            coalescedPlacementUpdateCount: 0,
            surfaceRole: "subtitle_frame_track",
            staticRebuildCountByRole: "subtitle_frame_track=4",
            uninstrumentedSurfaceCount: 6
        )
        #expect(rebuild["reason"] == .string("document"))
        #expect(rebuild["rebuild_reason"] == .string("document"))
        #expect(rebuild["rebuild_trigger_class"] == .string("rebuild"))
        #expect(rebuild["static_rebuild_count"] == .int(4))
        #expect(rebuild["static_rebuild_count_by_role"] == .string("subtitle_frame_track=4"))
        #expect(rebuild["uninstrumented_surface_count"] == .int(6))
        #expect(rebuild["content_width"] == .double(12_345.68))
        #expect(rebuild["content_offset_x"] == .double(-401.23))
        #expect(rebuild["viewport_width"] == .double(1_366))
        #expect(rebuild["surface_role"] == .string("subtitle_frame_track"))

        let placement = SegmentTimelineStaticSurfaceRebuildDiagnostics.fields(
            reason: .zoomScale,
            rebuildCount: 4,
            signature: signature,
            contentWidth: 96_000,
            contentOffsetX: -8_000,
            viewportWidth: 1_366,
            coalescedPlacementUpdateCount: 120
        )
        #expect(placement["reason"] == .string("zoom_scale"))
        #expect(placement["rebuild_trigger_class"] == .string("placement_update"))
        #expect(placement["coalesced_placement_update_count"] == .int(120))
        // Back-compat alias for the existing log analyzer.
        #expect(placement["coalesced_viewport_geometry_count"] == .int(120))
        // A placement update does not advance the rebuild counter.
        #expect(placement["static_rebuild_count"] == .int(4))
    }

    /// Records are written at rebuild time. The fail-safe flush must stay far
    /// above the 151 `reason=geometry` writes the old path produced in one
    /// 15 min session.
    @Test func placementUpdatesAreCoalescedOffTheInteractionHotPath() {
        #expect(
            SegmentTimelineStaticSurfaceRebuildDiagnostics.placementUpdateSafetyFlushInterval == 6_000
        )
        #expect(
            SegmentTimelineStaticSurfaceRebuildDiagnostics.placementUpdateSafetyFlushInterval > 151
        )
    }

    @Test func rebuildLedgerSeparatesInstrumentedSurfacesFromUninstrumentedOnes() {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger()

        #expect(ledger.uninstrumentedSurfaceCount == 7)
        #expect(ledger.fieldValue.contains("ruler=n/a"))
        #expect(ledger.fieldValue.contains("subtitle_frame_track=n/a"))

        ledger.registerSurface(role: "subtitle_frame_track")
        #expect(ledger.rebuildCount(role: "subtitle_frame_track") == 0)
        #expect(ledger.uninstrumentedSurfaceCount == 6)
        #expect(ledger.fieldValue.contains("subtitle_frame_track=0"))

        #expect(ledger.recordRebuild(role: "subtitle_frame_track") == 1)
        #expect(ledger.recordRebuild(role: "subtitle_frame_track") == 2)
        #expect(ledger.fieldValue.contains("subtitle_frame_track=2"))
        // Roles that never registered stay `n/a`, so "not instrumented" can
        // never be misread as "no waste".
        #expect(ledger.fieldValue.contains("waveform=n/a"))
        #expect(ledger.rebuildCount(role: "waveform") == nil)

        ledger.reset()
        #expect(ledger.uninstrumentedSurfaceCount == 7)
    }

    @Test func knownSurfaceRolesCoverTheSevenTimelineSurfaces() {
        #expect(SegmentTimelineStaticSurfaceRebuildLedger.knownSurfaceRoles == [
            "ruler",
            "waveform",
            "clip_strip",
            "subtitle_frame_track",
            "video_preview",
            "subtitle_editor",
            "chrome"
        ])
    }

    // MARK: - 4b. C-2 remaining: ruler / waveform / clip strip wiring

    /// Placement (`contentOffsetX`) is not a member of the lane key, so pan and
    /// the live drag translation can never be counted as a rebuild — the same
    /// rule the subtitle track already enforces through its rebuild policy.
    @Test func laneRebuildKeyIgnoresPlacementAndTracksRasterInputs() {
        let base = TimelineLaneStaticRebuildKey(
            totalFrames: 54_000,
            fps: 30,
            contentWidth: 96_000,
            viewportWidth: 1_366,
            residentWindow: WaveformRetainedPixelWindow(startX: 4_000, width: 5_464),
            contentRevision: 42
        )
        let jittered = TimelineLaneStaticRebuildKey(
            totalFrames: 54_000,
            fps: 30,
            contentWidth: 96_000.000_2,
            viewportWidth: 1_366.000_1,
            residentWindow: WaveformRetainedPixelWindow(startX: 4_000, width: 5_464),
            contentRevision: 42
        )
        let zoomed = TimelineLaneStaticRebuildKey(
            totalFrames: 54_000,
            fps: 30,
            contentWidth: 192_000,
            viewportWidth: 1_366,
            residentWindow: WaveformRetainedPixelWindow(startX: 4_000, width: 5_464),
            contentRevision: 42
        )
        let slid = TimelineLaneStaticRebuildKey(
            totalFrames: 54_000,
            fps: 30,
            contentWidth: 96_000,
            viewportWidth: 1_366,
            residentWindow: WaveformRetainedPixelWindow(startX: 9_000, width: 5_464),
            contentRevision: 42
        )
        let recontented = TimelineLaneStaticRebuildKey(
            totalFrames: 54_000,
            fps: 30,
            contentWidth: 96_000,
            viewportWidth: 1_366,
            residentWindow: WaveformRetainedPixelWindow(startX: 4_000, width: 5_464),
            contentRevision: 43
        )

        #expect(base == jittered)
        #expect(base != zoomed)
        #expect(base != slid)
        #expect(base != recontented)
    }

    @Test func laneRebuildTrackerCountsOnlyChangedRasterInputs() {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger()
        let tracker = TimelineStaticSurfaceRebuildKeyTracker(
            role: "ruler",
            ledger: ledger
        )

        // Registration alone turns `n/a` into a real measurement.
        #expect(ledger.rebuildCount(role: "ruler") == 0)
        #expect(ledger.fieldValue.contains("ruler=0"))
        #expect(ledger.uninstrumentedSurfaceCount == 6)

        let first = TimelineLaneStaticRebuildKey(
            totalFrames: 1_000,
            fps: 30,
            contentWidth: 4_000,
            viewportWidth: 1_000,
            residentWindow: nil,
            contentRevision: 0
        )
        #expect(tracker.recordRebuildIfKeyChanged(first))
        #expect(tracker.rebuildCount == 1)
        #expect(!tracker.recordRebuildIfKeyChanged(first))
        #expect(tracker.rebuildCount == 1)

        let zoomed = TimelineLaneStaticRebuildKey(
            totalFrames: 1_000,
            fps: 30,
            contentWidth: 8_000,
            viewportWidth: 1_000,
            residentWindow: nil,
            contentRevision: 0
        )
        #expect(tracker.recordRebuildIfKeyChanged(zoomed))
        #expect(ledger.fieldValue.contains("ruler=2"))
        // Sibling roles stay honestly uninstrumented in this ledger instance.
        #expect(ledger.fieldValue.contains("waveform=n/a"))
        #expect(ledger.fieldValue.contains("clip_strip=n/a"))
    }

    /// C-2 remaining: `ruler`, `waveform` and `clip_strip` are wired at their
    /// real rebuild points. `video_preview`, `subtitle_editor` and `chrome` are
    /// deliberately left at `n/a` — see the report note; they have no
    /// static/dynamic raster split to measure.
    @Test func rulerWaveformAndClipStripAreWiredIntoTheRebuildLedger() throws {
        let source = try sourceText("Taption/UI/Release/WaveformPanelView.swift")

        #expect(source.contains("TimelineStaticSurfaceRebuildKeyTracker(role: \"ruler\")"))
        #expect(source.contains("TimelineStaticSurfaceRebuildKeyTracker(role: \"waveform\")"))
        #expect(source.contains("rulerStaticRebuildTracker.recordRebuildIfKeyChanged("))
        #expect(source.contains("waveformStaticRebuildTracker.recordRebuildIfKeyChanged("))
        #expect(source.contains("staticSurfaceLedger.registerSurface(role: \"clip_strip\")"))
        #expect(source.contains("staticSurfaceLedger.recordRebuild(role: \"clip_strip\")"))
        // The clip strip records at its cache miss, never at a cache hit.
        let clipCache = try sourceSlice(
            in: source,
            from: "final class NLEClipStripBlockCacheOwner",
            to: "    func reset() {"
        )
        #expect(
            sourceOrder(
                in: String(clipCache),
                first: "hitCount &+= 1",
                second: "staticSurfaceLedger.recordRebuild(role: \"clip_strip\")"
            )
        )
        #expect(
            sourceOrder(
                in: String(clipCache),
                first: "rebuildCount &+= 1",
                second: "staticSurfaceLedger.recordRebuild(role: \"clip_strip\")"
            ),
            "the ledger increment must sit on the cache-miss path only"
        )
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex)
        )
        return source[start.lowerBound..<end.lowerBound]
    }

    private func sourceOrder(in source: String, first: String, second: String) -> Bool {
        guard let firstRange = source.range(of: first),
              let secondRange = source.range(
                of: second,
                range: firstRange.upperBound..<source.endIndex
              ) else {
            return false
        }
        return firstRange.lowerBound < secondRange.lowerBound
    }

    // MARK: - 5. Quantization

    @Test func subMilliPointJitterDoesNotChangeTheRebuildKey() {
        let ids = [UUID()]
        let base = key(contentWidth: 12_000, blockIDs: ids)
        let jittered = key(
            contentWidth: 12_000.000_2,
            blockIDs: ids,
            fontSize: 17.000_1,
            viewportWidth: 1_366.000_2
        )

        #expect(base == jittered)
        #expect(
            SegmentTimelineStaticSurfaceRebuildPolicy.classify(previous: base, current: jittered)
                == .none
        )
    }

    @Test func nonFiniteGeometryQuantizesToZeroInsteadOfTrapping() {
        #expect(SegmentTimelineStaticSurfaceRebuildKey.millis(.nan) == 0)
        #expect(SegmentTimelineStaticSurfaceRebuildKey.millis(.infinity) == 0)
        #expect(SegmentTimelineStaticSurfaceRebuildKey.millis(-12.5) == -12_500)
        #expect(SegmentTimelineStaticRenderCachePolicy.contentWidthMillis(.nan) == 0)
    }

    // MARK: - Helpers

    private func record(
        previous: SegmentTimelineStaticSurfaceRebuildKey,
        current: SegmentTimelineStaticSurfaceRebuildKey,
        rebuilds: inout Int,
        placements: inout Int,
        noOps: inout Int
    ) {
        switch SegmentTimelineStaticSurfaceRebuildPolicy.classify(
            previous: previous,
            current: current
        ) {
        case .none:
            noOps += 1
        case .rebuild:
            rebuilds += 1
        case .placementUpdate:
            placements += 1
        }
    }

    private func key(
        contentWidth: CGFloat,
        blockIDs: [UUID],
        contentRevision: UInt64 = 1,
        paletteIdentity: String = "blue",
        usesWhiteMode: Bool = false,
        fontSize: CGFloat = 17,
        viewportWidth: CGFloat = 1_366,
        viewportHeight: CGFloat = 180,
        segmentBlockHeight: CGFloat = 44,
        displayScale: CGFloat = 2,
        mergePreviewCandidateSegmentIDs: Set<UUID> = [],
        allowsTimelineEditing: Bool = true,
        lodCoalescingMultiplier: CGFloat = 1
    ) -> SegmentTimelineStaticSurfaceRebuildKey {
        SegmentTimelineStaticSurfaceRebuildKey(
            contentRevision: contentRevision,
            paletteIdentity: paletteIdentity,
            usesWhiteMode: usesWhiteMode,
            fontSize: fontSize,
            viewportWidth: viewportWidth,
            viewportHeight: viewportHeight,
            segmentBlockHeight: segmentBlockHeight,
            displayScale: displayScale,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            allowsTimelineEditing: allowsTimelineEditing,
            lodCoalescingMultiplier: lodCoalescingMultiplier,
            contentWidth: contentWidth,
            visibleBlockCount: blockIDs.count,
            firstVisibleBlockID: blockIDs.first,
            lastVisibleBlockID: blockIDs.last
        )
    }

    private func rebuildKey(
        signature: SegmentTimelineStaticRenderSignature
    ) -> SegmentTimelineStaticSurfaceRebuildKey {
        SegmentTimelineStaticSurfaceRebuildKey.make(
            signature: signature,
            contentRevision: 1,
            paletteIdentity: "blue",
            fontSize: 17,
            viewportWidth: 1_366,
            viewportHeight: 180,
            segmentBlockHeight: 44,
            displayScale: 2,
            contentWidth: 12_000
        )
    }
}
