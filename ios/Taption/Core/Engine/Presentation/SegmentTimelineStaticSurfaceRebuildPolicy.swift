import CoreGraphics
import Foundation

/// Static-surface rebuild attribution for the timeline surfaces (owner C-2).
///
/// ## Why this exists
///
/// The legacy authority (`SegmentTimelineStaticRenderCachePolicy.rebuildReason`)
/// compares `SegmentTimelineStaticRenderSignature.blocks`, and every block in
/// that array carries an **absolute content-space `CGRect`**. Zoom rescales
/// every rect, pan/playback slides the sampled visible subset, and both land in
/// the single bucket `reason = "geometry"`. Measured on device that bucket was
/// 151 of 195 records (77%) while carrying no information about what actually
/// moved.
///
/// Product contracts 7 and 11 say a zoom only changes each block's position and
/// bounds width — glyphs, strokes and hit targets keep fixed screen-space size.
/// A geometry delta therefore can never be a reason to rebuild the static text
/// or fill artwork. It is a *placement* update.
///
/// ## Split
///
/// `SegmentTimelineStaticSurfaceRebuildKey` separates the two axes explicitly:
///
/// - **Rebuild authorities** (drawn pixels change): content/document revision,
///   palette identity, font size, viewport **size**, merge preview.
/// - **Placement authorities** (only position/bounds change): zoom content
///   width, pan content **offset**, and which visible window is sampled.
///
/// Viewport *size* and viewport *offset* were previously indistinguishable —
/// neither appeared as its own field, both were only observable through their
/// effect on block rects. They are separate members here: a size change is an
/// allowed rebuild, an offset change never is.
///
/// This type is the pure decision core. Applying a placement update to the
/// retained layers is render-path wiring and is unchanged by this policy.
nonisolated enum SegmentTimelineStaticSurfaceRebuildReason: String, Equatable, Sendable, CaseIterable {
    /// No previous surface existed.
    case firstRender = "first_render"
    /// Subtitle list / timing / drag-preview mutated (block structure changed).
    case document
    /// Subtitle content mutated while every visible block kept the identical
    /// identity, gap flag, rect and separator layout — only text could differ.
    case text
    /// Palette / theme / white-mode swap: baked fill and glyph colors change.
    case palette
    /// Timeline font size changed: glyph rasters change size.
    case fontSize = "font_size"
    /// Viewport SIZE changed (rotation, split view, lane height). The raster
    /// extent itself changes, so the static surface must be rebuilt.
    case viewportSize = "viewport_size"
    /// Merge-preview candidate set changed: the static fill bakes those colors.
    case mergePreview = "merge_preview"
    /// Presentation mode or adaptive-LOD quality changed (timeline editing
    /// availability, thermal/memory LOD coalescing multiplier). These decide
    /// *which* primitives are drawn, so they are a genuine rebuild trigger and
    /// are neither geometry nor selection.
    case renderQuality = "render_quality"

    // MARK: Placement-only reasons — never rebuild the static surface.

    /// Zoom scale changed. Contract 7/11: position and bounds width only.
    case zoomScale = "zoom_scale"
    /// Pan offset / sampled visible window changed. Position only.
    case panOffset = "pan_offset"

    /// `false` for the two placement reasons. A `false` value must never reach
    /// the rebuild counter or invalidate a retained raster.
    var rebuildsStaticSurface: Bool {
        switch self {
        case .zoomScale, .panOffset:
            return false
        case .firstRender, .document, .text, .palette, .fontSize, .viewportSize,
             .mergePreview, .renderQuality:
            return true
        }
    }

    /// Reasons that are allowed to rebuild a static surface, per owner C-2.
    static let allowedRebuildTriggers: Set<SegmentTimelineStaticSurfaceRebuildReason> = [
        .firstRender, .document, .text, .palette, .fontSize, .viewportSize,
        .mergePreview, .renderQuality
    ]

    /// Reasons that are explicitly forbidden from rebuilding a static surface.
    static let placementOnlyTriggers: Set<SegmentTimelineStaticSurfaceRebuildReason> = [
        .zoomScale, .panOffset
    ]
}

/// The full set of inputs that decide whether a static surface must be rebuilt.
///
/// Every member is a scalar, a small enum-backed string, or a small ID set, so
/// comparing two keys is O(1) in the visible block count. That matters: the old
/// `.onChange(of: staticRenderSignature)` gate compared an array of up to 575
/// `CGRect`-carrying blocks on **every** SwiftUI body evaluation of the
/// subtitle track, including every pinch/pan/playback input frame.
nonisolated struct SegmentTimelineStaticSurfaceRebuildKey: Equatable, Sendable {
    // MARK: Rebuild authorities

    /// Block-collection revision. Bumped only when the subtitle list, timing,
    /// or drag preview mutates — never on pan, scroll, zoom, playback or
    /// selection.
    let contentRevision: UInt64
    /// Palette/theme identity (accent theme raw value).
    let paletteIdentity: String
    let usesWhiteMode: Bool
    let fontSizeMillis: Int
    /// Viewport SIZE, not offset.
    let viewportWidthMillis: Int
    let viewportHeightMillis: Int
    /// Segment block height follows the viewport height and text scale; it sets
    /// the raster height, so it belongs with the size authority.
    let segmentBlockHeightMillis: Int
    let displayScaleMillis: Int
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    /// Presentation mode: read-only overview vs editable timeline.
    let allowsTimelineEditing: Bool
    /// Adaptive-LOD coalescing multiplier from the resource governor. It
    /// decides how many sub-pixel blocks collapse into one drawn primitive.
    let lodCoalescingMultiplierMillis: Int

    // MARK: Placement authorities — never a rebuild

    /// Zoom: total content width in milli-points.
    let contentWidthMillis: Int64
    /// Sampled visible window identity. A pan/playback slide changes these
    /// without changing any drawn pixel, so they are placement authorities.
    ///
    /// The raw content offset is deliberately **not** a member. Including it
    /// would make this gate fire on every playback/pan input frame just to
    /// classify a change that can never rebuild anything. A pan that does not
    /// scroll a different block into the window leaves the key untouched and
    /// costs nothing; the offset is still reported as a log field.
    let visibleBlockCount: Int
    let firstVisibleBlockID: UUID?
    let lastVisibleBlockID: UUID?

    init(
        contentRevision: UInt64,
        paletteIdentity: String,
        usesWhiteMode: Bool,
        fontSize: CGFloat,
        viewportWidth: CGFloat,
        viewportHeight: CGFloat,
        segmentBlockHeight: CGFloat,
        displayScale: CGFloat,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        allowsTimelineEditing: Bool = true,
        lodCoalescingMultiplier: CGFloat = 1,
        contentWidth: CGFloat,
        visibleBlockCount: Int,
        firstVisibleBlockID: UUID?,
        lastVisibleBlockID: UUID?
    ) {
        self.contentRevision = contentRevision
        self.paletteIdentity = paletteIdentity
        self.usesWhiteMode = usesWhiteMode
        self.fontSizeMillis = Self.millis(fontSize)
        self.viewportWidthMillis = Self.millis(viewportWidth)
        self.viewportHeightMillis = Self.millis(viewportHeight)
        self.segmentBlockHeightMillis = Self.millis(segmentBlockHeight)
        self.displayScaleMillis = Self.millis(displayScale)
        self.mergePreviewCandidateSegmentIDs = mergePreviewCandidateSegmentIDs
        self.allowsTimelineEditing = allowsTimelineEditing
        self.lodCoalescingMultiplierMillis = Self.millis(lodCoalescingMultiplier)
        self.contentWidthMillis = SegmentTimelineStaticRenderCachePolicy.contentWidthMillis(contentWidth)
        self.visibleBlockCount = visibleBlockCount
        self.firstVisibleBlockID = firstVisibleBlockID
        self.lastVisibleBlockID = lastVisibleBlockID
    }

    /// Sub-milli-point deltas map to the same device pixel for every frame, so
    /// they are treated as the same value. Matches the existing content-width
    /// tolerance in `SegmentTimelineStaticRenderCachePolicy`.
    static func millis(_ value: CGFloat) -> Int {
        guard value.isFinite else { return 0 }
        return Int((Double(value) * 1_000).rounded())
    }

    /// Convenience for the render path, which already holds the visible static
    /// render signature.
    static func make(
        signature: SegmentTimelineStaticRenderSignature,
        contentRevision: UInt64,
        paletteIdentity: String,
        fontSize: CGFloat,
        viewportWidth: CGFloat,
        viewportHeight: CGFloat,
        segmentBlockHeight: CGFloat,
        displayScale: CGFloat,
        allowsTimelineEditing: Bool = true,
        lodCoalescingMultiplier: CGFloat = 1,
        contentWidth: CGFloat
    ) -> SegmentTimelineStaticSurfaceRebuildKey {
        SegmentTimelineStaticSurfaceRebuildKey(
            contentRevision: contentRevision,
            paletteIdentity: paletteIdentity,
            usesWhiteMode: signature.usesWhiteMode,
            fontSize: fontSize,
            viewportWidth: viewportWidth,
            viewportHeight: viewportHeight,
            segmentBlockHeight: segmentBlockHeight,
            displayScale: displayScale,
            mergePreviewCandidateSegmentIDs: signature.mergePreviewCandidateSegmentIDs,
            allowsTimelineEditing: allowsTimelineEditing,
            lodCoalescingMultiplier: lodCoalescingMultiplier,
            contentWidth: contentWidth,
            visibleBlockCount: signature.blocks.count,
            firstVisibleBlockID: signature.blocks.first?.id,
            lastVisibleBlockID: signature.blocks.last?.id
        )
    }
}

/// Outcome of classifying one static-surface input change.
nonisolated enum SegmentTimelineStaticSurfaceRebuildOutcome: Equatable, Sendable {
    /// Nothing that this surface consumes changed.
    case none
    /// An allowed trigger fired; the static surface must be rebuilt.
    case rebuild(SegmentTimelineStaticSurfaceRebuildReason)
    /// Only position / bounds width moved. Reproject the retained surface; do
    /// not rebuild and do not count this as a rebuild.
    case placementUpdate(SegmentTimelineStaticSurfaceRebuildReason)

    var rebuildReason: SegmentTimelineStaticSurfaceRebuildReason? {
        guard case .rebuild(let reason) = self else { return nil }
        return reason
    }

    var placementReason: SegmentTimelineStaticSurfaceRebuildReason? {
        guard case .placementUpdate(let reason) = self else { return nil }
        return reason
    }
}

nonisolated enum SegmentTimelineStaticSurfaceRebuildPolicy {
    /// Classifies one static-surface input change.
    ///
    /// Rebuild authorities are evaluated first, in a fixed priority order, so a
    /// combined change reports the broader cause. Only when **no** rebuild
    /// authority moved is the change attributed to placement.
    ///
    /// Fail-closed: an unrecognized difference can only come from a member of
    /// the key, and every member is classified here, so there is no silent
    /// "skip the rebuild" path. When the signatures needed to separate `.text`
    /// from `.document` are unavailable, the broader `.document` rebuild wins.
    static func classify(
        previous: SegmentTimelineStaticSurfaceRebuildKey?,
        current: SegmentTimelineStaticSurfaceRebuildKey,
        previousSignature: SegmentTimelineStaticRenderSignature? = nil,
        currentSignature: SegmentTimelineStaticRenderSignature? = nil
    ) -> SegmentTimelineStaticSurfaceRebuildOutcome {
        guard let previous else { return .rebuild(.firstRender) }
        guard previous != current else { return .none }

        if previous.viewportWidthMillis != current.viewportWidthMillis
            || previous.viewportHeightMillis != current.viewportHeightMillis
            || previous.segmentBlockHeightMillis != current.segmentBlockHeightMillis
            || previous.displayScaleMillis != current.displayScaleMillis {
            return .rebuild(.viewportSize)
        }
        if previous.paletteIdentity != current.paletteIdentity
            || previous.usesWhiteMode != current.usesWhiteMode {
            return .rebuild(.palette)
        }
        if previous.fontSizeMillis != current.fontSizeMillis {
            return .rebuild(.fontSize)
        }
        if previous.mergePreviewCandidateSegmentIDs != current.mergePreviewCandidateSegmentIDs {
            return .rebuild(.mergePreview)
        }
        if previous.allowsTimelineEditing != current.allowsTimelineEditing
            || previous.lodCoalescingMultiplierMillis != current.lodCoalescingMultiplierMillis {
            return .rebuild(.renderQuality)
        }
        if previous.contentRevision != current.contentRevision {
            let isTextOnly = isTextOnlyContentChange(
                previousKey: previous,
                currentKey: current,
                previousSignature: previousSignature,
                currentSignature: currentSignature
            )
            return .rebuild(isTextOnly ? .text : .document)
        }

        // Nothing that changes a drawn pixel moved. Contract 7/11: what is left
        // is placement only.
        if previous.contentWidthMillis != current.contentWidthMillis {
            return .placementUpdate(.zoomScale)
        }
        if previous.visibleBlockCount != current.visibleBlockCount
            || previous.firstVisibleBlockID != current.firstVisibleBlockID
            || previous.lastVisibleBlockID != current.lastVisibleBlockID {
            return .placementUpdate(.panOffset)
        }
        return .none
    }

    /// A content-revision bump with byte-identical visible geometry at an
    /// unchanged zoom can only be a text/metadata edit. Anything else (or
    /// missing signatures) is reported as the broader `.document`.
    private static func isTextOnlyContentChange(
        previousKey: SegmentTimelineStaticSurfaceRebuildKey,
        currentKey: SegmentTimelineStaticSurfaceRebuildKey,
        previousSignature: SegmentTimelineStaticRenderSignature?,
        currentSignature: SegmentTimelineStaticRenderSignature?
    ) -> Bool {
        guard previousKey.contentWidthMillis == currentKey.contentWidthMillis,
              let previousSignature,
              let currentSignature else {
            return false
        }
        return SegmentTimelineStaticRenderCoalescingPolicy.geometryChangeClass(
            previous: previousSignature,
            current: currentSignature
        ) == .none
    }
}

/// Audited coverage decision for one timeline surface role.
///
/// Owner C-2 (remaining) requires the log to separate "not covered" from
/// "coverage unnecessary". A role therefore carries an explicit declaration
/// instead of being silently absent.
nonisolated enum SegmentTimelineStaticSurfaceCoverage: Equatable, Sendable {
    /// The surface owns a static/dynamic split and records at `site`. Until it
    /// evaluates once in this session it reports `pending:<site>`, never `0`.
    ///
    /// `expectedDriver` names the input whose change legitimately rebuilds this
    /// surface. It is printed next to the count so a reader can tell a healthy
    /// large number from waste without re-deriving the cause from the code
    /// (664: `video_preview=155` is a scrub across ~150 subtitle boundaries,
    /// not over-invalidation).
    case instrumented(site: String, expectedDriver: String)
    /// The surface was audited and has no static surface to rebuild.
    case notApplicable(reason: String)

    var expectedDriver: String? {
        guard case .instrumented(_, let driver) = self else { return nil }
        return driver
    }
}

/// Process-wide static-surface rebuild ledger.
///
/// Owner C-2 problem B: `surface_role` was `subtitle_frame_track` for all 195
/// measured records because no other timeline surface has a static/dynamic
/// split at all. A surface that never registers reports `n/a` rather than `0`,
/// so "not instrumented" can never be misread as "no waste".
///
/// C-2 (remaining) adds the third and fourth states so one field answers the
/// whole question:
///
/// | field value | meaning |
/// |---|---|
/// | `role=12(driver)` | instrumented, 12 measured rebuilds + expected cause |
/// | `role=0(driver)` | instrumented, evaluated, zero rebuilds |
/// | `role=pending:site` | audited + wired, not evaluated yet this session |
/// | `role=n/a:reason` | audited, nothing to rebuild (coverage unnecessary) |
/// | `role=n/a` | not covered at all |
nonisolated final class SegmentTimelineStaticSurfaceRebuildLedger: @unchecked Sendable {
    static let shared: SegmentTimelineStaticSurfaceRebuildLedger = {
        let ledger = SegmentTimelineStaticSurfaceRebuildLedger()
        ledger.applyDeclaredSurfaceCoverage()
        return ledger
    }()

    /// The seven timeline surfaces named in owner directive C-3.
    static let knownSurfaceRoles = [
        "ruler",
        "waveform",
        "clip_strip",
        "subtitle_frame_track",
        "video_preview",
        "subtitle_editor",
        "chrome"
    ]

    /// Audited coverage of every known role. `site` names the exact rebuild
    /// point; `SegmentTimelineStaticSurfaceCoverageTests` pins each site
    /// against the source so a declaration can never outlive its wiring.
    ///
    /// Drivers are attributed from the 664 device session
    /// (`interaction-project-default`, 2026-07-29T04:05:27–52Z):
    ///
    /// | role | measured | attribution |
    /// |---|---|---|
    /// | video_preview | 1 → 165 | boundary crossing index 1 → 157 in the same window (ratio 1.05) |
    /// | ruler / waveform | 4 → 17 / 18 | 4 committed zoom scales + resident-window slides across 15 scrubs |
    /// | clip_strip | 2 → 6 | clip document/selection changes |
    /// | subtitle_frame_track | 1 → 5 | first render + 4 render-quality changes |
    static let declaredSurfaceCoverage: [String: SegmentTimelineStaticSurfaceCoverage] = [
        "ruler": .instrumented(
            site: "WaveformPanelView.rulerStaticRebuildTracker",
            expectedDriver: "zoom_scale_committed_or_resident_window_slid"
        ),
        "waveform": .instrumented(
            site: "WaveformPanelView.waveformStaticRebuildTracker",
            expectedDriver: "zoom_scale_committed_or_resident_window_slid_or_peaks_revision"
        ),
        "clip_strip": .instrumented(
            site: "NLEClipStripBlockCacheOwner.blocks",
            expectedDriver: "clip_document_or_selection_changed"
        ),
        "subtitle_frame_track": .instrumented(
            site: "SubtitleFrameTrackView.emitStaticRenderSurfaceRebuild",
            expectedDriver: "document_palette_viewport_size_or_render_quality_changed"
        ),
        // 664 attribution: the raster identity is cue text + segment + style +
        // SOURCE pixel size, and the player rect is not a member, so one rebuild
        // per newly active cue is the designed cost. Measured 154 rebuilds
        // against 147 active-subtitle boundary crossings in the same 10.4 s
        // scrub; the ~5% excess comes from remounts and style/source publishes.
        "video_preview": .instrumented(
            site: "RasterizedVideoSubtitleOverlayView.rasterRequestIdentity",
            expectedDriver: "active_subtitle_text_changed"
        ),
        "subtitle_editor": .instrumented(
            site: "SubtitleEditorScrubTranscriptHostView.configure",
            expectedDriver: "editor_layout_key_changed"
        ),
        // Audited 2026-07-29: the widget/button chrome (EditorWidgetHostView,
        // SpecialButtonRailView/PaletteView, SegmentTimelineChromeLayers) holds
        // no retained raster and no cache — `SegmentTimelineChromeStyleResolver`
        // returns colors per evaluation, and the only rasterizers in
        // `Taption/UI` belong to the subtitle track and the video overlay. There
        // is nothing to invalidate, so a rebuild counter would always be 0 by
        // construction and would claim a saving that does not exist.
        "chrome": .notApplicable(reason: "vector_chrome_has_no_retained_raster")
    ]

    private let lock = NSLock()
    private var rebuildCountsByRole: [String: Int] = [:]
    private var coverageByRole: [String: SegmentTimelineStaticSurfaceCoverage] = [:]

    init() {}

    /// Seeds the audited coverage table. Applied to `shared` at construction so
    /// a role's decision is visible from process start, before the owning
    /// surface has evaluated once.
    func applyDeclaredSurfaceCoverage(
        _ coverage: [String: SegmentTimelineStaticSurfaceCoverage] =
            SegmentTimelineStaticSurfaceRebuildLedger.declaredSurfaceCoverage
    ) {
        lock.lock()
        defer { lock.unlock() }
        for (role, decision) in coverage {
            coverageByRole[role] = decision
        }
    }

    /// Marks a surface as instrumented without counting a rebuild.
    func registerSurface(role: String) {
        lock.lock()
        defer { lock.unlock() }
        if rebuildCountsByRole[role] == nil {
            rebuildCountsByRole[role] = 0
        }
    }

    /// Records an audited "nothing to rebuild" decision for a role.
    func registerNotApplicableSurface(role: String, reason: String) {
        lock.lock()
        defer { lock.unlock() }
        coverageByRole[role] = .notApplicable(reason: reason)
    }

    func coverage(role: String) -> SegmentTimelineStaticSurfaceCoverage? {
        lock.lock()
        defer { lock.unlock() }
        return coverageByRole[role]
    }

    /// The input whose change is the designed cause of this role's rebuilds.
    func expectedDriver(role: String) -> String? {
        coverage(role: role)?.expectedDriver
    }

    @discardableResult
    func recordRebuild(role: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        let next = (rebuildCountsByRole[role] ?? 0) + 1
        rebuildCountsByRole[role] = next
        return next
    }

    func rebuildCount(role: String) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        return rebuildCountsByRole[role]
    }

    /// `ruler=n/a;subtitle_frame_track=12;chrome=n/a:reason;...` over the known
    /// roles, plus any extra role that registered at runtime.
    var fieldValue: String {
        lock.lock()
        let snapshot = rebuildCountsByRole
        let coverage = coverageByRole
        lock.unlock()
        var roles = Self.knownSurfaceRoles
        for role in snapshot.keys.sorted() where !roles.contains(role) {
            roles.append(role)
        }
        for role in coverage.keys.sorted() where !roles.contains(role) {
            roles.append(role)
        }
        return roles
            .map { role in
                if let count = snapshot[role] {
                    guard let driver = coverage[role]?.expectedDriver else {
                        return "\(role)=\(count)"
                    }
                    return "\(role)=\(count)(\(driver))"
                }
                switch coverage[role] {
                case .instrumented(let site, _):
                    return "\(role)=pending:\(site)"
                case .notApplicable(let reason):
                    return "\(role)=n/a:\(reason)"
                case nil:
                    return "\(role)=n/a"
                }
            }
            .joined(separator: ";")
    }

    /// Number of timeline surfaces that carry no rebuild measurement yet.
    ///
    /// A role audited as `.notApplicable` is excluded — there is nothing to
    /// measure. A wired-but-not-yet-evaluated role still counts, so `pending`
    /// can never be read as proof of "no waste".
    var uninstrumentedSurfaceCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return Self.knownSurfaceRoles.filter { role in
            guard rebuildCountsByRole[role] == nil else { return false }
            if case .notApplicable = coverageByRole[role] { return false }
            return true
        }.count
    }

    /// Clears measurements. The audited coverage table describes the code, not
    /// the session, so it survives a reset.
    func reset() {
        lock.lock()
        defer { lock.unlock() }
        rebuildCountsByRole.removeAll(keepingCapacity: true)
    }
}

/// Rasterization inputs of a non-subtitle timeline lane (ruler, waveform).
///
/// IMPORTANT!! `contentOffsetX` is intentionally not a member. Pan and the live
/// drag translation move the retained page without rasterizing anything, so
/// including the offset would report every input frame as a rebuild and repeat
/// the `reason=geometry` flood the subtitle track already retired.
nonisolated struct TimelineLaneStaticRebuildKey: Hashable, Sendable {
    private let totalFrames: Int
    private let fpsMilliframe: Int
    private let contentWidthMillis: Int64
    private let viewportWidthMillis: Int64
    private let residentWindowStartMillis: Int64?
    private let residentWindowWidthMillis: Int64?
    private let contentRevision: UInt64

    init(
        totalFrames: Int,
        fps: Double,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        residentWindow: WaveformRetainedPixelWindow?,
        contentRevision: UInt64
    ) {
        self.totalFrames = max(0, totalFrames)
        self.fpsMilliframe = fps.isFinite ? Int((fps * 1_000).rounded()) : 0
        self.contentWidthMillis = Self.quantized(contentWidth)
        self.viewportWidthMillis = Self.quantized(viewportWidth)
        self.residentWindowStartMillis = residentWindow.map {
            Self.quantized($0.startX)
        }
        self.residentWindowWidthMillis = residentWindow.map {
            Self.quantized($0.width)
        }
        self.contentRevision = contentRevision
    }

    private static func quantized(_ value: CGFloat) -> Int64 {
        guard value.isFinite else { return 0 }
        return Int64((value * 1_000).rounded())
    }
}

/// Owner C-2 (remaining): the ruler, waveform and clip-strip surfaces had no
/// static/dynamic split at all, so `static_rebuild_count_by_role` reported
/// `n/a` for them and "not instrumented" was indistinguishable from "no waste".
///
/// Those surfaces do not own a `SegmentTimelineStaticRenderSignature`; their
/// static content is fully described by the inputs that select what is
/// rasterized (total frames, zoomed content width, resident window range,
/// content revision). Placement — `contentOffsetX` — is deliberately absent:
/// pan/zoom translation reprojects a retained page and must never be counted
/// as a rebuild, which is the same rule `SegmentTimelineStaticSurfaceRebuildPolicy`
/// applies to the subtitle track.
///
/// This is instrumentation only. It allocates nothing per input frame and takes
/// one uncontended lock per evaluation of the surface it watches.
nonisolated final class TimelineStaticSurfaceRebuildKeyTracker: @unchecked Sendable {
    let role: String
    private let ledger: SegmentTimelineStaticSurfaceRebuildLedger
    private let lock = NSLock()
    private var lastKey: AnyHashable?

    init(
        role: String,
        ledger: SegmentTimelineStaticSurfaceRebuildLedger = .shared
    ) {
        self.role = role
        self.ledger = ledger
        ledger.registerSurface(role: role)
    }

    /// `true` when this evaluation rebuilt the surface, i.e. the rasterized
    /// inputs changed. Repeat evaluations with the same key are placement or
    /// no-op passes and are not counted.
    @discardableResult
    func recordRebuildIfKeyChanged(_ key: AnyHashable) -> Bool {
        lock.lock()
        if let lastKey, lastKey == key {
            lock.unlock()
            return false
        }
        lastKey = key
        lock.unlock()
        ledger.recordRebuild(role: role)
        return true
    }

    var rebuildCount: Int {
        ledger.rebuildCount(role: role) ?? 0
    }

    func reset() {
        lock.lock()
        lastKey = nil
        lock.unlock()
    }
}

nonisolated enum SegmentTimelineStaticSurfaceRebuildDiagnostics {
    /// Records are written at rebuild time. Placement-only updates (zoom/pan)
    /// never rebuild anything, so they are accumulated and flushed into the
    /// next rebuild record as `coalesced_placement_update_count` instead of
    /// producing their own log write.
    ///
    /// This bound is only a fail-safe so a long move-only session that never
    /// rebuilds still reports its churn once. At 60 Hz it is ~100 s of
    /// *continuous* window motion, versus the 151 `reason=geometry` records the
    /// old path wrote in one 15 min session.
    static let placementUpdateSafetyFlushInterval = 6_000

    static func fields(
        reason: SegmentTimelineStaticSurfaceRebuildReason,
        rebuildCount: Int,
        signature: SegmentTimelineStaticRenderSignature,
        contentWidth: CGFloat,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        isPlaying: Bool = false,
        retainedPlaybackWindow: Bool = false,
        coalescedPlacementUpdateCount: Int = 0,
        surfaceRole: String = "subtitle_frame_track",
        staticRebuildCountByRole: String = "",
        uninstrumentedSurfaceCount: Int = 0
    ) -> [String: AutomationLogValue] {
        [
            // Kept for the existing analyzer. The vocabulary no longer contains
            // "geometry": zoom/pan report zoom_scale / pan_offset and are
            // classified as placement updates, not rebuilds.
            "reason": .string(reason.rawValue),
            "rebuild_reason": .string(reason.rawValue),
            "rebuild_trigger_class": .string(
                reason.rebuildsStaticSurface ? "rebuild" : "placement_update"
            ),
            "surface_role": .string(surfaceRole),
            "static_rebuild_count": .int(max(0, rebuildCount)),
            "static_rebuild_count_by_role": .string(staticRebuildCountByRole),
            "uninstrumented_surface_count": .int(max(0, uninstrumentedSurfaceCount)),
            "visible_block_count": .int(signature.blocks.count),
            "content_width": .double(round2(Double(contentWidth))),
            "content_offset_x": .double(round2(Double(contentOffsetX))),
            "viewport_width": .double(round2(Double(viewportWidth))),
            "is_playing": .bool(isPlaying),
            "retained_playback_window": .bool(retainedPlaybackWindow),
            "coalesced_placement_update_count": .int(max(0, coalescedPlacementUpdateCount)),
            // Back-compat alias for the existing log analyzer.
            "coalesced_viewport_geometry_count": .int(max(0, coalescedPlacementUpdateCount)),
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
