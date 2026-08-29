import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Owner directive C-2 (remaining): the fixed/variable split ledger must cover
/// every timeline surface, and every surface must prove its zoom/pan rebuild
/// count instead of being silently absent from the log.
///
/// Each test drives the exact key/cache the shipping surface uses, so a wiring
/// regression moves the assertion, not just a comment.
struct SegmentTimelineStaticSurfaceCoverageTests {
    // MARK: - 1. Coverage vocabulary

    /// `n/a` (not covered), `n/a:reason` (coverage unnecessary), `pending:site`
    /// (covered, no evaluation yet) and `12` (measured) must all be
    /// distinguishable in one log field.
    @Test func coverageLedgerSeparatesNotCoveredFromCoverageUnnecessary() {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger()

        // Before the audit table is applied every role is honestly unknown.
        #expect(ledger.fieldValue.contains("chrome=n/a;") || ledger.fieldValue.hasSuffix("chrome=n/a"))
        #expect(ledger.uninstrumentedSurfaceCount == 7)

        ledger.applyDeclaredSurfaceCoverage()

        #expect(ledger.fieldValue.contains("chrome=n/a:vector_chrome_has_no_retained_raster"))
        #expect(
            ledger.fieldValue.contains(
                "video_preview=pending:RasterizedVideoSubtitleOverlayView.rasterRequestIdentity"
            )
        )
        #expect(
            ledger.fieldValue.contains(
                "subtitle_editor=pending:SubtitleEditorScrubTranscriptHostView.configure"
            )
        )
        // `notApplicable` is the only state excluded from the alarm count; a
        // wired-but-unevaluated surface still has no measurement.
        #expect(ledger.uninstrumentedSurfaceCount == 6)

        ledger.registerSurface(role: "video_preview")
        #expect(ledger.fieldValue.contains("video_preview=0(active_subtitle_text_changed)"))
        #expect(!ledger.fieldValue.contains("video_preview=pending"))
        #expect(ledger.uninstrumentedSurfaceCount == 5)

        #expect(ledger.recordRebuild(role: "video_preview") == 1)
        #expect(ledger.fieldValue.contains("video_preview=1(active_subtitle_text_changed)"))

        // The audit table describes the code, not the session, so it survives a
        // measurement reset.
        ledger.reset()
        #expect(ledger.fieldValue.contains("chrome=n/a:vector_chrome_has_no_retained_raster"))
        #expect(ledger.uninstrumentedSurfaceCount == 6)
    }

    @Test func everyKnownSurfaceRoleHasAnAuditedCoverageDecision() {
        let coverage = SegmentTimelineStaticSurfaceRebuildLedger.declaredSurfaceCoverage

        for role in SegmentTimelineStaticSurfaceRebuildLedger.knownSurfaceRoles {
            #expect(coverage[role] != nil, "role \(role) has no audited coverage decision")
        }
        #expect(coverage.count == SegmentTimelineStaticSurfaceRebuildLedger.knownSurfaceRoles.count)
        #expect(coverage["chrome"] == .notApplicable(reason: "vector_chrome_has_no_retained_raster"))

        // Every instrumented role must name the input that legitimately drives
        // its count, so a large number is readable without re-deriving it.
        for role in SegmentTimelineStaticSurfaceRebuildLedger.knownSurfaceRoles where role != "chrome" {
            let driver = coverage[role]?.expectedDriver
            #expect(driver?.isEmpty == false, "role \(role) declares no expected driver")
        }
        #expect(coverage["chrome"]?.expectedDriver == nil)
    }

    /// 664 first device data: `video_preview=155` while every other surface sat
    /// at 3–13. Attribution from the same session
    /// (`interaction-project-default`, 2026-07-29T04:05:27–52Z):
    /// `c108_boundary_crossing_index` ran 1 → 157 while the ledger ran 1 → 165,
    /// i.e. one raster per newly active cue (ratio 1.05). The number is the
    /// designed cost of a fast scrub across ~150 subtitles, not waste, and the
    /// field now says so in place.
    @Test func expectedDriverIsPrintedNextToTheMeasuredCount() {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger()
        ledger.applyDeclaredSurfaceCoverage()

        #expect(
            SegmentTimelineStaticSurfaceRebuildLedger
                .declaredSurfaceCoverage["video_preview"]?.expectedDriver
                == "active_subtitle_text_changed"
        )

        ledger.registerSurface(role: "video_preview")
        for _ in 0..<155 {
            _ = ledger.recordRebuild(role: "video_preview")
        }
        #expect(ledger.fieldValue.contains("video_preview=155(active_subtitle_text_changed)"))
        #expect(ledger.expectedDriver(role: "video_preview") == "active_subtitle_text_changed")

        // The ruler/waveform finding from 663/664 is named too: a committed
        // zoom scale or a resident-window slide, never a live pinch frame.
        #expect(
            ledger.expectedDriver(role: "ruler")
                == "zoom_scale_committed_or_resident_window_slid"
        )
        // A role with no audited coverage prints the bare count, never a
        // borrowed driver.
        ledger.registerSurface(role: "experimental_lane")
        #expect(ledger.fieldValue.contains("experimental_lane=0"))
        #expect(!ledger.fieldValue.contains("experimental_lane=0("))
        #expect(ledger.expectedDriver(role: "experimental_lane") == nil)
    }

    @Test func explicitNotApplicableRegistrationIsHonouredAtRuntime() {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger()
        ledger.registerNotApplicableSurface(role: "chrome", reason: "audited_no_raster")

        #expect(ledger.coverage(role: "chrome") == .notApplicable(reason: "audited_no_raster"))
        #expect(ledger.fieldValue.contains("chrome=n/a:audited_no_raster"))
        #expect(ledger.uninstrumentedSurfaceCount == 6)
    }

    // MARK: - 2. Declared sites exist in the shipping source

    /// A declaration that outlives its wiring would report `pending` forever
    /// and read as "covered". Each instrumented site is pinned to the source.
    @MainActor
    @Test func declaredInstrumentedSitesExistInTheShippingSource() throws {
        let waveformPanel = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        #expect(waveformPanel.contains("TimelineStaticSurfaceRebuildKeyTracker(role: \"ruler\")"))
        #expect(waveformPanel.contains("TimelineStaticSurfaceRebuildKeyTracker(role: \"waveform\")"))
        #expect(waveformPanel.contains("staticSurfaceLedger.recordRebuild(role: \"clip_strip\")"))

        let subtitleTrack = try sourceText("Taption/UI/Release/SubtitleFrameTrackView.swift")
        #expect(subtitleTrack.contains("ledger.recordRebuild(role: Self.staticSurfaceRole)"))

        let videoOverlay = try sourceText("Taption/UI/Release/RasterizedVideoSubtitleOverlayView.swift")
        #expect(
            videoOverlay.contains("TimelineStaticSurfaceRebuildKeyTracker(role: \"video_preview\")")
        )
        #expect(
            videoOverlay.contains("Self.staticRebuildTracker.recordRebuildIfKeyChanged(requestIdentity)")
        )
        #expect(
            videoOverlay.contains(
                "renderedContentIdentity == currentContentIdentity"
            )
        )
        // 664 follow-up probe: the text-unchanged counter must sit INSIDE the
        // rebuild branch, so it can only ever count real re-rasters.
        #expect(
            RasterizedVideoSubtitleOverlayView.textUnchangedRerasterRole
                == "video_preview_text_unchanged"
        )
        #expect(
            sourceOrder(
                in: videoOverlay,
                first: "if Self.staticRebuildTracker.recordRebuildIfKeyChanged(requestIdentity) {",
                second: "ledger.recordRebuild(role: Self.textUnchangedRerasterRole)"
            )
        )
        #expect(videoOverlay.contains("Self.lastRasterCueText == text"))

        let editorSurface = try sourceText("Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift")
        #expect(editorSurface.contains("Self.staticSurfaceLedger.registerSurface(role: \"subtitle_editor\")"))
        #expect(editorSurface.contains("Self.staticSurfaceLedger.recordRebuild(role: \"subtitle_editor\")"))
        // The ledger increment must sit on the layout-changed branch only, next
        // to the existing packet rebuild counter.
        #expect(
            sourceOrder(
                in: editorSurface,
                first: "packetRebuildCount += 1",
                second: "Self.staticSurfaceLedger.recordRebuild(role: \"subtitle_editor\")"
            )
        )
    }

    // MARK: - 3. video_preview — placement reuses, displayed-width changes rebuild

    /// The 659 report recorded `video_preview` as "no rasterized static
    /// component". That is wrong: `RasterizedVideoSubtitleOverlayView` renders
    /// the export-parity bitmap and rescales it into the player rect. The raster
    /// identity excludes position and height, so layout motion is placement
    /// only. Displayed width is included because authored point sizes must be
    /// rerasterized when entering fullscreen or changing the player width.
    @MainActor
    @Test func videoPreviewRasterIdentityExcludesPlacementButIncludesDisplayedWidth() {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger()
        let tracker = TimelineStaticSurfaceRebuildKeyTracker(role: "video_preview", ledger: ledger)
        let settings = SubtitleStyleSettings()
        let segment = SubtitleSegment(index: 0, start: 0, end: 2, text: "cue")

        func identity(
            text: String = "cue",
            sourceVideoSize: CGSize = CGSize(width: 1920, height: 1080),
            displayedVideoWidth: CGFloat = 960
        ) -> String {
            RasterizedVideoSubtitleOverlayView.rasterRequestIdentity(
                text: text,
                segment: segment,
                settings: settings,
                sourceVideoSize: sourceVideoSize,
                displayedVideoWidth: displayedVideoWidth
            )
        }

        #expect(tracker.recordRebuildIfKeyChanged(identity()))
        #expect(tracker.rebuildCount == 1)

        // Translation and height-only placement changes keep the same width,
        // so the raster is reused throughout the sweep.
        for _ in 0..<120 {
            #expect(!tracker.recordRebuildIfKeyChanged(identity()))
        }
        #expect(tracker.rebuildCount == 1)
        #expect(ledger.fieldValue.contains("video_preview=1"))

        // Fullscreen/player-width changes, a new cue and a source-resolution
        // change are genuine rebuilds.
        #expect(
            tracker.recordRebuildIfKeyChanged(
                identity(displayedVideoWidth: 1_280)
            )
        )
        #expect(tracker.recordRebuildIfKeyChanged(identity(text: "next cue")))
        #expect(
            tracker.recordRebuildIfKeyChanged(
                identity(text: "next cue", sourceVideoSize: CGSize(width: 3840, height: 2160))
            )
        )
        #expect(tracker.rebuildCount == 4)
    }

    @MainActor
    @Test func videoPreviewRejectsRasterFromAnObsoleteFullscreenReferenceWidth() {
        let segment = SubtitleSegment(index: 0, start: 0, end: 2, text: "cue")
        let settings = SubtitleStyleSettings()

        func identity(
            settings: SubtitleStyleSettings = SubtitleStyleSettings(),
            fullscreenReferenceVideoWidth: CGFloat
        ) -> String {
            RasterizedVideoSubtitleOverlayView.rasterContentIdentity(
                text: "cue",
                segment: segment,
                settings: settings,
                sourceVideoSize: CGSize(width: 1920, height: 1080),
                displayedVideoWidth: 640,
                fullscreenReferenceVideoWidth: fullscreenReferenceVideoWidth
            )
        }

        let portraitReference = identity(fullscreenReferenceVideoWidth: 768)
        let landscapeReference = identity(fullscreenReferenceVideoWidth: 1_366)
        #expect(portraitReference != landscapeReference)
        #expect(landscapeReference == identity(fullscreenReferenceVideoWidth: 1_366))

        var largerStyle = settings
        largerStyle.fontSize += 1
        #expect(
            landscapeReference != identity(
                settings: largerStyle,
                fullscreenReferenceVideoWidth: 1_366
            )
        )
    }

    // MARK: - 4. subtitle_editor — timeline zoom/pan never rebuild row packets

    /// Mirrors `SubtitleEditorScrubTranscriptHostView.configure`: the retained
    /// row packets are rebuilt only when the source name or the layout key
    /// moves. Timeline zoom/pan are not members of that key.
    @MainActor
    @Test func subtitleEditorLayoutKeyIgnoresTimelineZoomAndPan() {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger()
        ledger.registerSurface(role: "subtitle_editor")
        var installedKey: SubtitleEditorScrubTranscriptLayoutKey?
        var packetRebuildCount = 0

        /// The shipping branch, reproduced exactly.
        func configure(_ key: SubtitleEditorScrubTranscriptLayoutKey) {
            guard installedKey != key else { return }
            installedKey = key
            packetRebuildCount += 1
            ledger.recordRebuild(role: "subtitle_editor")
        }

        func layoutKey(panelWidthPixels: Int = 1_280) -> SubtitleEditorScrubTranscriptLayoutKey {
            SubtitleEditorScrubTranscriptLayoutKey(
                subtitlesRevision: 7,
                projectionKey: .all,
                panelWidthPixels: panelWidthPixels,
                textSizeStep: 0,
                hidesTimeTags: false,
                usesEditModeRowPresentation: false,
                viewportIndexGeneration: 3,
                visualState: SubtitleEditorScrubTranscriptVisualStateKey(
                    overlappingSubtitleIDs: [],
                    subtitleLintFindings: [:],
                    lowConfidenceSubtitleIDs: [],
                    unsavedSubtitleChanges: .empty,
                    timelineMarkerFrames: [],
                    timelineMarkersFPS: 30,
                    interfaceSettings: EditorInterfaceSettings(),
                    showsSpeakerIcon: false
                )
            )
        }

        configure(layoutKey())
        #expect(packetRebuildCount == 1)

        // 120 timeline zoom/pan input frames: no member of the editor layout key
        // is a timeline content width or offset, so the retained packets stand.
        for _ in 0..<120 {
            configure(layoutKey())
        }
        #expect(packetRebuildCount == 1)
        #expect(ledger.fieldValue.contains("subtitle_editor=1"))

        // A panel resize does change the rasterized row layout.
        configure(layoutKey(panelWidthPixels: 960))
        #expect(packetRebuildCount == 2)
        #expect(ledger.fieldValue.contains("subtitle_editor=2"))
    }

    // MARK: - 5. clip_strip — zoom/pan are not cache inputs

    @MainActor
    @Test func clipStripBlockCacheDoesNotRebuildForZoomOrPan() {
        let cache = NLEClipStripBlockCacheOwner()
        let clips = (0..<8).map { Self.mappedClip(index: $0) }

        _ = cache.blocks(for: clips, totalFrames: 54_000, selectedClipID: nil)
        #expect(cache.rebuildCount == 1)

        // The signature has no viewport, content-width or offset term, so a zoom
        // and pan sweep can only hit the cache.
        for _ in 0..<120 {
            _ = cache.blocks(for: clips, totalFrames: 54_000, selectedClipID: nil)
        }
        #expect(cache.rebuildCount == 1)
        #expect(cache.hitCount == 120)

        // Selection and clip geometry are genuine rebuilds.
        _ = cache.blocks(for: clips, totalFrames: 54_000, selectedClipID: "clip-3")
        #expect(cache.rebuildCount == 2)
    }

    // MARK: - 6. ruler / waveform — measured finding, not a fix

    /// FINDING (owner C-2 remaining, report only — no fix in this batch):
    /// `TimelineLaneStaticRebuildKey` carries the zoomed content width, and
    /// `WaveformRetainedRenderWindowCache` re-resolves its resident window
    /// whenever the content width moves. The ruler and waveform retained page
    /// is therefore rebuilt **once per distinct published content width**, i.e.
    /// once per committed zoom step, with `rebuild_reason = zoom_scale` in the
    /// shared vocabulary — the reason the subtitle track classifies as
    /// placement-only.
    ///
    /// Live pinch input frames are NOT counted here: `.changed` drives
    /// `TimelinePinchSurfaceCoordinator` with a preview scale and only
    /// `.ended` commits `zoomState`, so the cost lands per gesture, not per
    /// input frame. Panning inside the resident page costs nothing, which is
    /// the contrast that makes the zoom result a real finding rather than a
    /// measurement artefact.
    @Test func rulerAndWaveformRebuildOncePerZoomStep() {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger()
        let tracker = TimelineStaticSurfaceRebuildKeyTracker(role: "ruler", ledger: ledger)
        let windowCache = WaveformRetainedRenderWindowCache()
        let viewportWidth: CGFloat = 1_366

        func evaluate(contentWidth: CGFloat, contentOffsetX: CGFloat) -> Bool {
            let residentWindow = windowCache.resolve(
                contentOffsetX: contentOffsetX,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                isEnabled: true
            )
            return tracker.recordRebuildIfKeyChanged(
                TimelineLaneStaticRebuildKey(
                    totalFrames: 54_000,
                    fps: 30,
                    contentWidth: contentWidth,
                    viewportWidth: viewportWidth,
                    residentWindow: residentWindow,
                    contentRevision: 0
                )
            )
        }

        _ = evaluate(contentWidth: 96_000, contentOffsetX: -20_000)
        #expect(tracker.rebuildCount == 1)

        // Pan inside the resident page: zero rebuilds (contract holds).
        for step in 0..<40 {
            #expect(!evaluate(contentWidth: 96_000, contentOffsetX: -20_000 - CGFloat(step) * 8))
        }
        #expect(tracker.rebuildCount == 1)

        // Zoom sweep: every input frame with a distinct scale rebuilds.
        var zoomRebuilds = 0
        for step in 1...30 {
            if evaluate(contentWidth: 96_000 + CGFloat(step) * 1_500, contentOffsetX: -20_000) {
                zoomRebuilds += 1
            }
        }
        #expect(zoomRebuilds == 30, "ruler/waveform rebuild once per zoom step — reported, not fixed")
        #expect(tracker.rebuildCount == 31)
        #expect(ledger.fieldValue.contains("ruler=31"))
    }

    /// The reported reason for the finding above uses the shared C-2
    /// vocabulary, where a zoom is classified as placement — the ruler/waveform
    /// lane path does not consult that classifier today. Pinning both facts
    /// keeps the follow-up batch honest.
    @Test func zoomIsAPlacementReasonInTheSharedVocabulary() {
        #expect(!SegmentTimelineStaticSurfaceRebuildReason.zoomScale.rebuildsStaticSurface)
        #expect(!SegmentTimelineStaticSurfaceRebuildReason.panOffset.rebuildsStaticSurface)
    }

    // MARK: - Helpers

    @MainActor
    private static func mappedClip(index: Int) -> AISSProjectMappedClip {
        let start = index * 300
        let end = start + 300
        return AISSProjectMappedClip(
            id: "clip-\(index)",
            timelineTrackID: "video_track_0",
            timelineTrackType: "video",
            timelineTrackOrder: 0,
            order: index,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/clip-\(index).mov"),
            displayName: "clip-\(index).mov",
            timelineStartFrame: start,
            timelineEndFrame: end,
            timelineStart: FrameClockSync.time(for: start, fps: 30),
            timelineEnd: FrameClockSync.time(for: end, fps: 30),
            sourceFrameCount: 300,
            sourceDuration: FrameClockSync.time(for: 300, fps: 30),
            sourceStartFrame: 0,
            sourceEndFrame: 300,
            sourceMediaFrameCount: 300,
            fps: 30,
            sourceSize: CGSize(width: 1920, height: 1080)
        )
    }

    // MARK: - Raster passes that nothing draws are not paid for

    /// Owner (00.00.29 (30)): edit-mode entry is faster, make it faster still.
    ///
    /// Under retained vector ownership `swiftUIPageBuildsBaseArtwork` is false
    /// everywhere, so the c116 tiles, the c119 composited text pages and the
    /// c122 fill pages were BUILT on every mode-transition mount and then never
    /// mounted by any layer. Field log `TaptionLogs-20260804-142436` (build 30)
    /// shows two of those passes per landscape entry — e.g. 05:20:55.325Z
    /// `reason=first_render visible_block_count=44 viewport_width=948.98`
    /// followed 190 ms later by `reason=viewport_size viewport_width=958.22`.
    ///
    /// The ownership decision therefore has to be resolved BEFORE the raster
    /// pass, the A/B-off lane has to keep building exactly as before, and the
    /// dense-primitive reducer has to keep its shipping partition input.
    @Test func retainedOwnershipSkipsRasterPassesItWouldNeverDraw() throws {
        let track = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        // Ownership is known before any raster cache is consulted.
        #expect(
            sourceOrder(
                in: track,
                first: "let swiftUIPageBuildsBaseArtwork =",
                second: "let c116StaticTextRasterResolution = staticTextRasterCache.resolveTiles("
            )
        )
        // Both raster sources are emptied on the retained arm and untouched on
        // the A/B-off arm.
        #expect(
            track.contains(
                "let c116StaticTextPrimitives: [SegmentTimelineStaticTextPrimitive] = swiftUIPageBuildsBaseArtwork"
            )
        )
        #expect(
            track.contains(
                "            let c122StaticFillPrimitives = swiftUIPageBuildsBaseArtwork\n"
                    + "                ? staticRenderPreparation.payload.staticFillPrimitives\n"
                    + "                : []"
            )
        )
        // The reducer partition input keeps a real count on both arms: the
        // rastered tiles when the page draws them, the retained-side body count
        // when it does not.
        #expect(
            track.contains(
                "                    - (\n"
                    + "                        swiftUIPageBuildsBaseArtwork\n"
                    + "                            ? c116StaticTextRasterResolution.tiles.count\n"
                    + "                            : c116RetainedStaticTextBodyCount\n"
                    + "                    )"
            )
        )
        #expect(
            track.contains(
                "            let c116RetainedStaticTextBodyCount = swiftUIPageBuildsBaseArtwork\n"
                    + "                ? 0\n"
                    + "                : c125StaticTextSourceResolution"
            )
        )
        // The retained-side count applies the same three admissions the c116
        // primitive builder does, so the two arms cannot drift.
        #expect(
            track.contains(
                "                    guard !segment.isGap,\n"
                    + "                          !c116StaticTextLayerExclusionIDs\n"
                    + "                            .contains(segment.id),\n"
                    + "                          resolvedTextLayoutPass\n"
                    + "                            .displayLinesBySegmentID[segment.id] != nil else {"
            )
        )
        // Both reducer call sites still read the diagnostics field, not a
        // freshly invented number.
        #expect(
            track.components(
                separatedBy:
                    "staticTextBlockCount: retainedStaticTextLayerDiagnostics"
                    + ".swiftUIStaticTextBodyCount,"
            ).count - 1 == 2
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
}
