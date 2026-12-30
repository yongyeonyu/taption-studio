import Combine
import SwiftUI
import TaptionCoreEngine
import UIKit

/// Styling for the persistent vector segment surface. Geometry is always
/// supplied in the frame domain by `TimelineSnapshot`.
struct TimelineSegmentSurfaceLayerConfig: Equatable {
    let topY: CGFloat
    let height: CGFloat
    let gapFillColor: UIColor
    let subtitleFillColor: UIColor
    let selectedFillColor: UIColor
    /// Active silence fill. This must match the SwiftUI fallback surface so a
    /// playhead-highlighted gap does not change colour when ownership moves to
    /// the retained vector host.
    let selectedGapFillColor: UIColor
    let inactiveStrokeColor: UIColor
    /// Idle silence outline. Silence uses the subtitle highlight stroke while
    /// active, then returns to this role as soon as the playhead leaves.
    let gapInactiveStrokeColor: UIColor
    let selectedStrokeColor: UIColor
    let textColor: UIColor
    let subtitleMoveFillColor: UIColor
    let subtitleMoveTextColor: UIColor
    /// Active/highlighted gap "+" ink. The existing label is retained for
    /// source compatibility with focused host fixtures.
    let gapTextColor: UIColor
    let gapInactiveTextColor: UIColor
    let warningTextColor: UIColor
    let recognizedVoiceTextColor: UIColor
    /// Active/highlighted subtitle boundary-arrow fill.
    let arrowFillColor: UIColor
    let arrowIdleFillColor: UIColor
    let arrowStrokeColor: UIColor
    let fontSize: CGFloat
    let arrowWidth: CGFloat
    let arrowHeight: CGFloat
    let arrowInset: CGFloat
    let displayScale: CGFloat
    let surfaceHeight: CGFloat
    let diamondSize: CGFloat
    let diamondIdleFillColor: UIColor
    let diamondSelectedFillColor: UIColor
    let diamondMergeFillColor: UIColor
    let diamondStrokeColor: UIColor
    let diamondGuideColor: UIColor
    let liveEditPreviewColor: UIColor
    let diamondShadowsEnabled: Bool
    let diamondShadowOpacityMultiplier: Double
    let sourceName: String
    let selectedSegmentID: UUID?
    let mergePreviewSegmentIDs: Set<UUID>
    /// Diagnostic-only route identity. It never participates in geometry or
    /// styling, but lets device logs distinguish the normal and editing hosts
    /// when both are briefly resident during a SwiftUI branch handoff.
    let editorModeDiagnosticValue: String
    let editorModeTransitionGenerationDiagnostic: UInt64

    init(
        topY: CGFloat,
        height: CGFloat,
        gapFillColor: UIColor,
        subtitleFillColor: UIColor,
        selectedFillColor: UIColor,
        selectedGapFillColor: UIColor? = nil,
        inactiveStrokeColor: UIColor,
        gapInactiveStrokeColor: UIColor? = nil,
        selectedStrokeColor: UIColor,
        textColor: UIColor,
        subtitleMoveFillColor: UIColor = .black,
        subtitleMoveTextColor: UIColor = .white,
        gapTextColor: UIColor? = nil,
        gapInactiveTextColor: UIColor? = nil,
        warningTextColor: UIColor,
        recognizedVoiceTextColor: UIColor,
        arrowFillColor: UIColor,
        arrowIdleFillColor: UIColor? = nil,
        arrowStrokeColor: UIColor,
        fontSize: CGFloat,
        arrowWidth: CGFloat,
        arrowHeight: CGFloat,
        arrowInset: CGFloat,
        displayScale: CGFloat,
        surfaceHeight: CGFloat = 80,
        diamondSize: CGFloat = 18,
        diamondIdleFillColor: UIColor = .lightGray,
        diamondSelectedFillColor: UIColor = .systemPink,
        diamondMergeFillColor: UIColor = .systemGreen,
        diamondStrokeColor: UIColor = .black,
        diamondGuideColor: UIColor = UIColor.white.withAlphaComponent(
            SubtitleSegmentVisualContract.diamondGuideOpacity
        ),
        liveEditPreviewColor: UIColor = .systemRed,
        diamondShadowsEnabled: Bool = true,
        diamondShadowOpacityMultiplier: Double = 1,
        sourceName: String = "",
        selectedSegmentID: UUID? = nil,
        mergePreviewSegmentIDs: Set<UUID> = [],
        editorModeDiagnosticValue: String = "unknown",
        editorModeTransitionGenerationDiagnostic: UInt64 = 0
    ) {
        self.topY = topY
        self.height = height
        self.gapFillColor = gapFillColor
        self.subtitleFillColor = subtitleFillColor
        self.selectedFillColor = selectedFillColor
        self.selectedGapFillColor = selectedGapFillColor ?? selectedFillColor
        self.inactiveStrokeColor = inactiveStrokeColor
        self.gapInactiveStrokeColor =
            gapInactiveStrokeColor ?? inactiveStrokeColor
        self.selectedStrokeColor = selectedStrokeColor
        self.textColor = textColor
        self.subtitleMoveFillColor = subtitleMoveFillColor
        self.subtitleMoveTextColor = subtitleMoveTextColor
        self.gapTextColor = gapTextColor ?? textColor
        self.gapInactiveTextColor = gapInactiveTextColor ?? self.gapTextColor
        self.warningTextColor = warningTextColor
        self.recognizedVoiceTextColor = recognizedVoiceTextColor
        self.arrowFillColor = arrowFillColor
        self.arrowIdleFillColor = arrowIdleFillColor ?? arrowFillColor
        self.arrowStrokeColor = arrowStrokeColor
        self.fontSize = fontSize
        self.arrowWidth = arrowWidth
        self.arrowHeight = arrowHeight
        self.arrowInset = arrowInset
        self.displayScale = displayScale
        self.surfaceHeight = surfaceHeight
        self.diamondSize = diamondSize
        self.diamondIdleFillColor = diamondIdleFillColor
        self.diamondSelectedFillColor = diamondSelectedFillColor
        self.diamondMergeFillColor = diamondMergeFillColor
        self.diamondStrokeColor = diamondStrokeColor
        self.diamondGuideColor = diamondGuideColor
        self.liveEditPreviewColor = liveEditPreviewColor
        self.diamondShadowsEnabled = diamondShadowsEnabled
        self.diamondShadowOpacityMultiplier = diamondShadowOpacityMultiplier
        self.sourceName = sourceName
        self.selectedSegmentID = selectedSegmentID
        self.mergePreviewSegmentIDs = mergePreviewSegmentIDs
        self.editorModeDiagnosticValue = editorModeDiagnosticValue
        self.editorModeTransitionGenerationDiagnostic =
            editorModeTransitionGenerationDiagnostic
    }
}

/// Lightweight device-log evidence for the CPU-to-Core-Animation presentation
/// half of the persistent scene. The measured interval ends before logging,
/// and the row is sampled so diagnostics never become per-input work.
@MainActor
final class TimelineVectorSurfaceBudgetAccumulator {
    private let surfaceRole: String
    private var sampleCount: UInt64 = 0
    private var windowSampleCount = 0
    private var windowTotalMilliseconds: Double = 0
    private var windowMaximumMilliseconds: Double = 0
    private var windowOverBudgetCount = 0
    private var windowMaximumProjectFrame = 0
    private var windowMaximumVisibleNodeCount = 0
    private var windowMaximumIsPinchActive = false

    init(surfaceRole: String) {
        self.surfaceRole = surfaceRole
    }

    func record(
        beginUptime: TimeInterval,
        projectFrame: Int,
        visibleNodeCount: Int,
        isPinchActive: Bool,
        fixedTextNodeCount: Int = 0,
        fixedArrowNodeCount: Int = 0,
        fixedDiamondNodeCount: Int = 0
    ) {
        let milliseconds =
            max(0, CACurrentMediaTime() - beginUptime) * 1_000
        let budget =
            TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds
        sampleCount &+= 1
        windowSampleCount += 1
        windowTotalMilliseconds += milliseconds
        if windowSampleCount == 1 || milliseconds > windowMaximumMilliseconds {
            windowMaximumMilliseconds = milliseconds
            windowMaximumProjectFrame = projectFrame
            windowMaximumVisibleNodeCount = visibleNodeCount
            windowMaximumIsPinchActive = isPinchActive
        }
        if milliseconds > budget {
            windowOverBudgetCount += 1
        }
        guard sampleCount == 1 || windowSampleCount >= 240 else {
            return
        }
        AutomationLogger.shared.log(
            "timeline_vector_surface_budget",
            fields: [
                "surface_role": .string(surfaceRole),
                "project_frame": .int(projectFrame),
                "visible_node_count": .int(visibleNodeCount),
                "fixed_text_node_count": .int(fixedTextNodeCount),
                "fixed_arrow_node_count": .int(fixedArrowNodeCount),
                "fixed_diamond_node_count": .int(fixedDiamondNodeCount),
                "presentation_mode": .string(
                    isPinchActive ? "pinch" : "persistent"
                ),
                "sample_count": .int(windowSampleCount),
                "mean_ms": .double(
                    windowSampleCount > 0
                        ? windowTotalMilliseconds
                            / Double(windowSampleCount)
                        : 0
                ),
                "max_ms": .double(windowMaximumMilliseconds),
                "max_sample_project_frame": .int(windowMaximumProjectFrame),
                "max_sample_visible_node_count": .int(windowMaximumVisibleNodeCount),
                "max_sample_presentation_mode": .string(
                    windowMaximumIsPinchActive ? "pinch" : "persistent"
                ),
                "over_240hz_budget_count":
                    .int(windowOverBudgetCount),
                "frame_budget_ms": .double(budget),
                "status": .string(
                    windowMaximumMilliseconds <= budget
                        ? "pass"
                        : "fail"
                )
            ]
        )
        windowSampleCount = 0
        windowTotalMilliseconds = 0
        windowMaximumMilliseconds = 0
        windowOverBudgetCount = 0
    }
}

/// One exact frame-domain owner for live subtitle/clip highlighting. Adjacent
/// ranges use a half-open boundary so a shared edge can never light both
/// surfaces; only the final project frame includes the final range end.
nonisolated enum TimelineVectorSurfaceHighlightPolicy {
    static func contains(
        projectFrame: Int,
        startFrame: Int,
        endFrame: Int,
        totalFrames: Int
    ) -> Bool {
        let resolvedTotalFrames = max(1, totalFrames)
        let resolvedProjectFrame = min(
            max(0, projectFrame),
            resolvedTotalFrames
        )
        return startFrame <= resolvedProjectFrame
            && (
                resolvedProjectFrame < endFrame
                || (
                    resolvedProjectFrame == resolvedTotalFrames
                    && endFrame >= resolvedTotalFrames
                )
            )
    }
}

/// UIKit host for the persistent vector subtitle surface. Interactive SwiftUI
/// controls remain above it, while base fills/text/arrows stay in retained
/// Core Animation nodes during drag, playback and pinch.
struct TimelineSegmentSurfaceHostView: UIViewRepresentable {
    let renderClock: TimelineRenderClock
    let config: TimelineSegmentSurfaceLayerConfig
    let initialSnapshot: TimelineSnapshot
    let initialCommittedSubtitleRevision: Int?
    let initialCanonicalSubtitleRevision: Int?
    let initialHasTransientSubtitlePresentation: Bool
    let subtitleBlocksPresented: Bool
    let committedSubtitlePresentationCoordinator:
        SubtitleTimelineCommittedPresentationCoordinator?
    let initialFrameInput: TimelineFrameInput

    init(
        renderClock: TimelineRenderClock,
        config: TimelineSegmentSurfaceLayerConfig,
        initialSnapshot: TimelineSnapshot,
        initialCommittedSubtitleRevision: Int? = nil,
        initialCanonicalSubtitleRevision: Int? = nil,
        initialHasTransientSubtitlePresentation: Bool = false,
        subtitleBlocksPresented: Bool = true,
        committedSubtitlePresentationCoordinator:
            SubtitleTimelineCommittedPresentationCoordinator? = nil,
        initialFrameInput: TimelineFrameInput
    ) {
        self.renderClock = renderClock
        self.config = config
        self.initialSnapshot = initialSnapshot
        self.initialCommittedSubtitleRevision =
            initialCommittedSubtitleRevision
        self.initialCanonicalSubtitleRevision =
            initialCanonicalSubtitleRevision
        self.initialHasTransientSubtitlePresentation =
            initialHasTransientSubtitlePresentation
        self.subtitleBlocksPresented = subtitleBlocksPresented
        self.committedSubtitlePresentationCoordinator =
            committedSubtitlePresentationCoordinator
        self.initialFrameInput = initialFrameInput
    }

    func makeUIView(context: Context) -> TimelineSegmentSurfaceHostUIView {
        let view = TimelineSegmentSurfaceHostUIView()
        view.isUserInteractionEnabled = false
        view.configure(config)
        view.setSubtitleBlocksPresented(subtitleBlocksPresented)
        view.applyFrame(
            snapshot: initialSnapshot,
            frameInput: initialFrameInput,
            committedSubtitleRevision: initialCommittedSubtitleRevision,
            canonicalSubtitleRevision: initialCanonicalSubtitleRevision,
            isTransientSubtitlePresentation:
                initialHasTransientSubtitlePresentation
        )
        view.recordModeTransitionHostLifecycle(
            phase: "make_seeded_before_consumer",
            renderClockInstanceID: renderClock.instanceID,
            frameInput: initialFrameInput,
            force: true
        )
        view.bindCommittedSubtitlePresentationCoordinator(
            committedSubtitlePresentationCoordinator
        )
        TimelinePinchSurfaceCoordinator.shared.registerGeometrySurface(view)
        // A replacement retained host must seed its materialized geometry
        // before subscribing. Otherwise the synchronous settling tick below
        // replays the outgoing host's still-valid, non-zero content width into
        // this new view and briefly paints both zoom projections.
        renderClock.updateViewportGeometry(
            contentOffsetX: initialFrameInput.contentOffsetX,
            contentWidth: initialFrameInput.contentWidth,
            viewportWidth: initialFrameInput.viewportWidth,
            isPlaying: initialFrameInput.isPlaying
        )
        renderClock.setSegmentSurfaceConsumer(
            owner: view,
            role: "subtitle_segment_surface"
        ) { [weak view] snapshot, frameInput in
            view?.applyRenderClockFrame(
                snapshot: snapshot,
                frameInput: frameInput
            )
        }
        view.recordModeTransitionHostLifecycle(
            phase: "consumer_registered",
            renderClockInstanceID: renderClock.instanceID,
            frameInput: initialFrameInput,
            force: true
        )
        view.onDismantle = { [renderClock, weak view] in
            guard let view else { return }
            view.recordModeTransitionHostLifecycle(
                phase: "dismantle_requested",
                renderClockInstanceID: renderClock.instanceID,
                frameInput: nil,
                force: true
            )
            TimelinePinchSurfaceCoordinator.shared.unregisterGeometrySurface(view)
            renderClock.removeSegmentSurfaceConsumer(owner: view)
        }
        // A freshly attached consumer has no retained frame yet; while
        // paused the clock is idle, so request one settling tick that seeds
        // the vector projection without waiting for playback/model updates.
        renderClock.requestSettlingTick()
        return view
    }

    func updateUIView(_ view: TimelineSegmentSurfaceHostUIView, context: Context) {
        view.configure(config)
        view.setSubtitleBlocksPresented(subtitleBlocksPresented)
        view.applyFrame(
            snapshot: initialSnapshot,
            frameInput: initialFrameInput,
            committedSubtitleRevision: initialCommittedSubtitleRevision,
            canonicalSubtitleRevision: initialCanonicalSubtitleRevision,
            isTransientSubtitlePresentation:
                initialHasTransientSubtitlePresentation
        )
        view.bindCommittedSubtitlePresentationCoordinator(
            committedSubtitlePresentationCoordinator
        )
        synchronizeRenderClockGeometry()
        view.recordModeTransitionHostLifecycle(
            phase: "swiftui_reconciliation_update",
            renderClockInstanceID: renderClock.instanceID,
            frameInput: initialFrameInput,
            force: false
        )
    }

    /// Hands this canvas's clock the zoom geometry the SwiftUI update was
    /// materialized with, then lets that write's own tick re-feed the consumer.
    ///
    /// IMPORTANT!! A bare `requestSettlingTick()` ticks the clock on whatever
    /// geometry it already holds. This host is the subtitle canvas's only
    /// per-update UIKit surface, and that canvas's clock learns a new zoom width
    /// solely from a *position publish*; the waveform canvas is rescued by
    /// `TimelineWaveformGPUSceneHostView.updateUIView`, which pushes
    /// `updateViewportGeometry` on every update. Build 665 field records
    /// (`interaction-project-default`, session
    /// `DCAC50D2-D3F5-42BD-974F-0001AD55A564`) show exactly that asymmetry: at
    /// 05:17:17.334 every lane agreed on frame 50709 while
    /// `subtitle_frame_track=-46636.16` decoded to the PREVIOUS content width
    /// (94,639) and `waveform_panel=waveform_clip_overlay=0.01` to the current
    /// one (1,366) — six such records, always with the subtitle lane on the
    /// outgoing width, and always 23-317 ms AFTER both lanes' own
    /// `timeline_frame_x_cache_rebuild` had adopted the new width within 5-9 ms
    /// of each other. The page was already materialized at the new scale while
    /// the settling tick re-applied a translation computed from the old one.
    ///
    /// Geometry only, and PAUSED only: the time anchor stays owned by the live
    /// position publisher, so this can never rewind the shared project frame
    /// during a preview-only gesture. Fail closed — when the clock reaches no
    /// consumer (nothing can repaint from it) the previous settling-tick
    /// behavior stands.
    ///
    /// IMPORTANT!! The playback exclusion is the 666 regression fix and applies
    /// to both hosts that feed this clock: while playback is active the publisher
    /// already rewrites the geometry every model publish, and a second
    /// writer in front of a re-materialization settling tick turned two
    /// byte-identical ticks into two applied transforms, one of them backwards
    /// (`retained_subtitle_transform_reverse_count` 0 -> 1). See
    /// `settlingTickOnMaterializedGeometry()` for the full record.
    func synchronizeRenderClockGeometry() {
        guard !renderClock.hasActivePlaybackClaim else {
            // Config changes while playing keep the pre-665 path exactly.
            renderClock.requestSettlingTick()
            return
        }
        let presentedFromClock = renderClock.updateViewportGeometry(
            contentOffsetX: initialFrameInput.contentOffsetX,
            contentWidth: initialFrameInput.contentWidth,
            viewportWidth: initialFrameInput.viewportWidth,
            isPlaying: false
        )
        guard !presentedFromClock else { return }
        // Config changes while paused (e.g. white-mode palette toggle)
        // must not leave the surface cleared until the next model-driven
        // tick; one settling tick re-feeds the consumer immediately.
        renderClock.requestSettlingTick()
    }

    static func dismantleUIView(_ view: TimelineSegmentSurfaceHostUIView, coordinator: ()) {
        view.bindCommittedSubtitlePresentationCoordinator(nil)
        view.onDismantle?()
    }
}

nonisolated enum TimelineActiveSubtitleHostRenderPolicy {
    /// An intermediate scrub transaction is immediately followed by the same
    /// input callback's narrow position publish. That publish drives the
    /// retained render clock after the active subtitle ID has been installed,
    /// so rendering here as well projects the same frame twice. Playback and
    /// terminal scrub transactions do not have that guarantee and keep the
    /// immediate render path.
    static func requiresImmediateRender(
        presentationSource: ActiveSubtitleVisualTransactionSource,
        isFinal: Bool
    ) -> Bool {
        !presentationSource.isTimelineScrub || isFinal
    }
}

nonisolated enum TimelineRetainedTextAuditDiagnosticPolicy {
    /// A live input publish can change the visible-node window every frame.
    /// Building the full retained-text audit in that synchronous transaction
    /// makes diagnostics part of the 240 Hz presentation budget. Forced
    /// lifecycle audits and the first idle render still capture the exact
    /// post-gesture state because the suppressed key is not cached.
    static func shouldEvaluate(
        force: Bool,
        isInputPresentationActive: Bool
    ) -> Bool {
        force || !isInputPresentationActive
    }
}

nonisolated enum TimelineRetainedHostLifecycleDiagnosticPolicy {
    static func shouldEvaluate(
        force: Bool,
        isInteractionActive: Bool
    ) -> Bool {
        force || !isInteractionActive
    }
}

@MainActor
final class TimelineSegmentSurfaceHostUIView: UIView,
    TimelinePinchGeometrySurfaceParticipant,
    SubtitleTimelineCommittedPresentationConsumer {
    private enum SnapshotInputSource: String, Equatable {
        case committedPacket = "committed_packet"
        case swiftUIReconciliation = "swiftui_reconciliation"
        case renderClock = "render_clock"
    }

    private struct StaleSnapshotDiagnosticKey: Equatable {
        let source: SnapshotInputSource
        let incomingDocumentVersion: UInt64
        let canonicalDocumentVersion: UInt64
        let committedRevision: Int
    }

    private struct HostLifecycleDiagnosticKey: Equatable {
        let editorMode: String
        let documentVersion: UInt64
        let contentWidthMilliPoints: Int
        let viewportWidthMilliPoints: Int
        let boundsWidthMilliPoints: Int
        let boundsHeightMilliPoints: Int
        let configurationGeneration: Int
        let textLayoutGeneration: Int
        let subtitleBlocksPresented: Bool
        let windowPresent: Bool
    }

    private struct TextAuditDiagnosticKey: Equatable {
        let editorMode: String
        let documentVersion: UInt64
        let contentWidthMilliPoints: Int
        let viewportWidthMilliPoints: Int
        let configurationGeneration: Int
        let textLayoutGeneration: Int
        let visibleNodeCount: Int
        let fixedTextNodeCount: Int
        let usesDensityStrip: Bool
    }

    private struct RejectedProjectionDiagnosticKey: Equatable {
        let source: SnapshotInputSource
        let contentOffsetMilliPoints: Int
        let contentWidthMilliPoints: Int
        let viewportWidthMilliPoints: Int
        let documentVersion: UInt64
    }

    private struct HostRegistryEntry {
        let editorMode: String
        let clockInstanceID: UInt64
        let windowPresent: Bool
    }

    /// Diagnostic registry only. It records identities, not view references,
    /// so it cannot extend a UIKit host's lifetime. A count above one during a
    /// normal/editing handoff proves actual retained-host coexistence.
    private static var hostRegistry: [String: HostRegistryEntry] = [:]

    private nonisolated struct SubtitleSnapshotDifference: Sendable {
        let mismatchCount: Int
        let mismatchIDs: [UUID]
        let firstIncomingRange: SubtitleBoundaryFrameRange?
        let firstCanonicalRange: SubtitleBoundaryFrameRange?

        var matches: Bool { mismatchCount == 0 }
    }

    private var config: TimelineSegmentSurfaceLayerConfig?
    private var configurationGeneration = 0
    private var lastSnapshot: TimelineSnapshot?
    private var clipEditTopology: SubtitleTimelineClipEditTopology?
    private var clipEditCanonicalSnapshot: TimelineSnapshot?
    private var lastFrameInput: TimelineFrameInput?
    private weak var committedSubtitlePresentationCoordinator:
        SubtitleTimelineCommittedPresentationCoordinator?
    /// Materialization identity. Voice and timing previews deliberately use a
    /// non-canonical fingerprint, so this value is not an ordering domain for
    /// committed packets.
    private var lastCommittedSubtitleRevision = -1
    /// Monotonic ContentViewModel subtitle source revision shared with the
    /// synchronous committed-packet publisher.
    private var lastCanonicalSubtitleRevision = -1
    /// The coordinator packet is the only post-cache subtitle document that
    /// is guaranteed to have been produced after `subtitles.didSet`. SwiftUI
    /// and the render clock may still carry the pre-didSet value during the
    /// same main-actor callback, so retain this packet until SwiftUI presents
    /// a semantically identical subtitle document.
    private var lastCommittedSubtitleSnapshot: TimelineSnapshot?
    private var lastCommittedMutationID = ""
    private var committedSnapshotNeedsSwiftUIReconciliation = false
    private var subtitleBlocksPresented = true
    /// Last editor mode-transition generation this host answered the shared
    /// `ui_surface_visibility_check` for. One `UInt64` compare per rendered
    /// frame; the ledger write happens once per transition.
    private var lastSurfaceVisibilityCheckTransitionGeneration: UInt64?
    private var requiresDocumentGeometryRebuild = false
    private var lastStaleSnapshotDiagnosticKey:
        StaleSnapshotDiagnosticKey?
    private var visibilityOrderedSegments: [TimelineSnapshot.Segment] = []
    /// UUID-only companion column keeps the density-strip input path from
    /// materializing full Segment values (and their Strings) before deciding
    /// whether a retained node is needed.
    private var visibilityOrderedSegmentIDs: [UUID] = []
    private var segmentIndexByID: [UUID: Int] = [:]
    private var livePreviewSegmentIndices: Set<Int> = []
    /// Clip reorder publishes every row on each display sample. Once the first
    /// packet has captured the affected indices, later packets can overwrite
    /// those frame columns directly and restore canonical geometry only on the
    /// terminal cancel packet.
    private var livePreviewReplacesAllFrameRanges = false
    private var livePreviewOrderedFrameRangeTopologyID: UUID?
    /// Stable canonical-row offsets arranged in the transient timeline order.
    /// This is a compact permutation of POD columns, not a copied subtitle
    /// document, so visibility remains exact after a clip moves across pages.
    private var livePreviewPresentationOrderRowOffsets: [Int] = []
    private var livePreviewPresentationPrefixMaximumEndFrames: [Int] = []
    private var livePreviewSubtitleFrameRuns: [ClosedRange<Int>] = []
    private var livePreviewDensityContentGeneration: UInt64 = 0
    private var livePreviewOrderValidationMarks: [UInt64] = []
    private var livePreviewOrderValidationGeneration: UInt64 = 0
    private var validatedLivePreviewPresentationTopologyID: UUID?
    #if DEBUG
    private(set) var canonicalLivePreviewRestoreWriteCountForTesting = 0
    #endif
    private var livePreviewVisualKind:
        SubtitleTimelineLivePresentationPacket.VisualKind = .none
    private var liveActiveBoundaryEdge: SubtitleTimelineLiveBoundaryEdge?
    private var liveSelectedSegmentID: UUID?
    private var liveSelectedSegmentOverridesConfig = false
    private var visualTransactionSelectedSegmentID: UUID?
    private var visualTransactionOverridesConfig = false
    private var activeSubtitleVisualTransactionCancellable: AnyCancellable?
    private var liveMergePreviewSegmentIDs: Set<UUID> = []
    private var liveMergePreviewOverridesConfig = false
    private var liveSharpSegmentIDs: Set<UUID> = []
    private var liveDimmedSegmentIDs: Set<UUID> = []
    /// Session-scoped whole-segment replacements. Unlike frame overrides,
    /// this includes captions crossed in earlier drag samples whose current
    /// geometry is canonical again but whose canonical pixels must remain off.
    private var liveWholeSegmentMoveReplacementSegmentIDs: Set<UUID> = []
    private var liveSourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange] = [:]
    private var liveOverwriteBoundaryFrames: [Int] = []
    private let subtitlePresentationDiagnosticID = UUID().uuidString
    private var diagnosticRenderClockInstanceID: UInt64 = 0
    /// Once SwiftUI has requested dismantle, the later `window_detached`
    /// lifecycle event for the same host must not resurrect its diagnostic
    /// registry entry; otherwise every dead host stays in
    /// `registered_subtitle_host_count` / `coexisting_surface_ids` forever
    /// and the "exactly one authoritative retained host" evidence is
    /// unusable (device session 962536F5: count grew 2→7 and never shrank).
    private var hasRequestedDismantleForDiagnostics = false
    private var lifecycleDiagnosticSequence: UInt64 = 0
    private var textAuditDiagnosticSequence: UInt64 = 0
    private var lastHostLifecycleDiagnosticKey:
        HostLifecycleDiagnosticKey?
    private var lastTextAuditDiagnosticKey: TextAuditDiagnosticKey?
    private var lastRejectedProjectionDiagnosticKey:
        RejectedProjectionDiagnosticKey?
    /// Wall time of this host's first `seed` + geometry pass, in milliseconds.
    /// Negative until that pass runs, so it is written exactly once per host —
    /// which is exactly once per editor mode transition.
    private var firstMaterializationElapsedMilliseconds: Double = -1
    private var wholeMoveLayerAuditSampleCount = 0
    private var lastWholeMoveLayerAuditReplacementIDs: Set<UUID> = []
    private var lastWholeMoveLayerAuditCheapAnomaly = false
    private var wholeMoveRejectedPacketCount = 0
    private let sourceGhostLayer = CAShapeLayer()
    private let sourceBoundaryArrowLayer = CAShapeLayer()
    private let overwriteBoundaryLayer = CAShapeLayer()
    private let activeBoundaryArrowLayer = CAShapeLayer()
    private let activeDiamondGuideLayer = CAShapeLayer()
    private let activeDiamondLayer = CAShapeLayer()
    private var activeBoundaryArrowCount = 0
    private var activeDiamondSegmentID: UUID?
    private var activeDiamondCount = 0
    private var lastLivePresentationGeneration: UInt64 = 0
    /// Whole-document flat geometry columns. Owner directive 2026-07-29:
    /// "계산은 전량, 반영은 차분".
    private var flatGeometry = TimelineSegmentFlatGeometryBuffer()
    /// Merged non-gap subtitle frame runs, rebuilt on document change only.
    private var documentSubtitleFrameRuns: [ClosedRange<Int>] = []
    private var densityStripNode: DensityStripNode?
    private var densityStripBands: [SubtitleDensityStripPolicy.DensityBand] = []
    private var densityStripBandFrameSpan = 0
    private var densityStripHiddenReplacementIDs: Set<UUID> = []
    private var densityStripHiddenDocumentVersion: UInt64?
    private var cachedDensityStripHiddenCanonicalRanges: [ClosedRange<Int>] = []
    private var densityStripHiddenRangeBuildCount = 0
    private var usesDensityStrip = false
    private var densityStripEvaluationCount: UInt64 = 0
    private var densityStripOwnershipSuppressedCount = 0
    private var lastDensityStripDecision:
        SubtitleDensityStripActivationPolicy.Decision?
    private var lastDensityStripOwnership:
        SubtitleDensityStripPresentationOwnership?
    private static let densityStripRebuildTracker =
        TimelineStaticSurfaceRebuildKeyTracker(role: "subtitle_density_strip")
    private var nodesBySegmentID: [UUID: SegmentNode] = [:]
    private var reusableNodes: [SegmentNode] = []
    /// Keep a small ready-to-rebind pool so a fast pan does not allocate a new
    /// Core Animation tree for every newly entered subtitle. Off-window nodes
    /// leave the document-ID map immediately; otherwise a full-project scrub
    /// eventually retains one layer tree per subtitle.
    private static let maximumReusableSegmentNodeCount = 64
    private var visibleNodes: [SegmentNode] = []
    private var nextVisibleNodes: [SegmentNode] = []
    private var visibilityGeneration = 0
    private var isPinchActive = false
    private var isCommitMaterializationPending = false
    /// A committed packet already publishes its post-cache pixels before the
    /// input callback returns. Whole-document retained-text auditing is
    /// diagnostic follow-up and must not run inside that same 240 Hz budget.
    private var isApplyingCommittedSubtitlePresentation = false
    /// Cadence at which subtitle blocks are allowed to re-run CoreText line
    /// breaking. Bumped at gesture begin and at gesture commit only, so the
    /// wrapped lines a block presents are the settled ones and no input frame
    /// ever re-bakes text. See `SubtitleSegmentBlockTextLayoutPolicy`.
    private var textLayoutGeneration = 0
    private var activeBaseContentWidth: CGFloat?
    private var activeScaleX: CGFloat = 1
    private var activeProjectFrame = -1
    private let budgetAccumulator =
        TimelineVectorSurfaceBudgetAccumulator(
            surfaceRole: "subtitle_segment_vector_geometry"
        )
    private(set) var visibleNodeCount = 0
    private(set) var fixedTextNodeCount = 0
    private(set) var fixedArrowNodeCount = 0
    private(set) var fixedDiamondNodeCount = 0
    var onDismantle: (() -> Void)?

    var subtitlePresentationConsumerDiagnosticID: String {
        subtitlePresentationDiagnosticID
    }

    var subtitlePresentationConsumerDiagnosticRole: String {
        "timeline_segment_surface_host"
    }

    var subtitlePresentationExclusiveRole: String? {
        "subtitle_segment_surface"
    }

    var subtitlePresentationTransitionGeneration: UInt64 {
        config?.editorModeTransitionGenerationDiagnostic ?? 0
    }

    func setSubtitlePresentationActive(_ isActive: Bool) {
        guard isHidden == isActive else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        isHidden = !isActive
        layer.isHidden = !isActive
        CATransaction.commit()
    }

    #if DEBUG
    var densityStripHasVisibilityMaskForTesting: Bool {
        densityStripNode?.hasVisibilityMaskForTesting == true
    }

    var densityStripHiddenFrameRangesForTesting: [ClosedRange<Int>] {
        densityStripNode?.hiddenFrameRangesForTesting ?? []
    }

    var densityStripHiddenRangeBuildCountForTesting: Int {
        densityStripHiddenRangeBuildCount
    }

    var densityStripIsPresentedForTesting: Bool {
        densityStripNode?.isPresented == true
    }

    var densityStripBandsForTesting: [
        SubtitleDensityStripPolicy.DensityBand
    ] {
        densityStripBands
    }

    var firstVisibleNodeWidthForTesting: CGFloat {
        visibleNodes.first?.visibleWidthForTesting ?? 0
    }

    var firstVisibleNodeFontSizeForTesting: CGFloat {
        visibleNodes.first?.fontSizeForTesting ?? 0
    }

    var visibleChromeUsesIdentityTransformsForTesting: Bool {
        visibleNodes.allSatisfy {
            $0.fixedChromeUsesIdentityTransformsForTesting
        }
    }

    var highlightedVisibleNodeCountForTesting: Int {
        visibleNodes.reduce(into: 0) { count, node in
            if node.isHighlightedForTesting {
                count += 1
            }
        }
    }

    /// Text-line frames of the first visible node, in the node's own space.
    var firstVisibleNodeTextLineFramesForTesting: [CGRect] {
        visibleNodes.first?.presentedTextLineFramesForTesting ?? []
    }

    var firstVisibleNodeTextLinesForTesting: [String] {
        visibleNodes.first?.presentedTextLinesForTesting ?? []
    }

    var visibleNodeTextAlignmentModesForTesting: [CATextLayerAlignmentMode] {
        visibleNodes.flatMap(\.textAlignmentModesForTesting)
    }

    func presentedTextLineStylesForTesting(
        segmentID: UUID
    ) -> [(color: CGColor?, opacity: Float)] {
        nodesBySegmentID[segmentID]?.presentedTextLineStylesForTesting ?? []
    }

    func arrowFillColorsForTesting(
        segmentID: UUID
    ) -> (start: CGColor?, end: CGColor?)? {
        nodesBySegmentID[segmentID]?.arrowFillColorsForTesting
    }

    func arrowStrokeColorsForTesting(
        segmentID: UUID
    ) -> (start: CGColor?, end: CGColor?)? {
        nodesBySegmentID[segmentID]?.arrowStrokeColorsForTesting
    }

    func bodyOutlineDashPatternForTesting(segmentID: UUID) -> [NSNumber]? {
        nodesBySegmentID[segmentID]?.bodyOutlineDashPatternForTesting
    }

    func speakerStripeForTesting(
        segmentID: UUID
    ) -> (isHidden: Bool, color: CGColor?)? {
        nodesBySegmentID[segmentID]?.speakerStripeForTesting
    }

    func boundaryArrowVisibilityForTesting(
        segmentID: UUID
    ) -> SubtitleSegmentArrowSideVisibility? {
        nodesBySegmentID[segmentID]?.boundaryArrowVisibilityForTesting
    }

    var activeBoundaryArrowCountForTesting: Int {
        activeBoundaryArrowCount
    }

    func presentedTextLinesForTesting(segmentID: UUID) -> [String] {
        nodesBySegmentID[segmentID]?.presentedTextLinesForTesting ?? []
    }

    func presentedTextLineContainmentForTesting(
        segmentID: UUID
    ) -> [(
        clipsToBounds: Bool,
        truncatesTail: Bool,
        withinNodeBounds: Bool
    )] {
        nodesBySegmentID[segmentID]?
            .presentedTextLineContainmentForTesting ?? []
    }

    func uncontainedTextLineCountForTesting(segmentID: UUID) -> Int {
        nodesBySegmentID[segmentID]?.uncontainedTextLineCountForTesting ?? 0
    }

    func presentedTextLinesClearBodyChromeForTesting(segmentID: UUID) -> Bool {
        nodesBySegmentID[segmentID]?
            .presentedTextLinesClearBodyChromeForTesting ?? true
    }

    func isHighlightedForTesting(segmentID: UUID) -> Bool {
        nodesBySegmentID[segmentID]?.isHighlightedForTesting == true
    }

    func lineTextFontForTesting(
        segmentID: UUID
    ) -> (font: UIFont, rootFrame: CGRect, textFrame: CGRect)? {
        nodesBySegmentID[segmentID]?.lineTextFontForTesting
    }

    func bodyOutlineStyleForTesting(
        segmentID: UUID
    ) -> (lineWidth: CGFloat, opacity: Float, strokeColor: CGColor?)? {
        nodesBySegmentID[segmentID]?.bodyOutlineStyleForTesting
    }

    func bodyOutlineGeometryForTesting(
        segmentID: UUID
    ) -> (
        lineWidth: CGFloat,
        strokeCenterInset: CGFloat,
        paintedOutsideExtent: CGFloat,
        paintedInsideExtent: CGFloat
    )? {
        nodesBySegmentID[segmentID]?.bodyOutlineGeometryForTesting
    }

    /// Presented geometry of every visible node, in presentation order. Two
    /// hosts showing the same projection must produce the same digest no
    /// matter how they arrived there.
    var visibleNodeGeometryDigestForTesting: String {
        visibleNodes
            .map(\.geometryDigestForTesting)
            .joined(separator: ";")
    }

    var visibleSegmentIDsForTesting: [UUID] {
        visibleNodes.compactMap(\.presentedSegmentID)
    }

    /// Nodes still allocated and prepared for this document. The resident scene
    /// must never be torn down at release — the next input and pinch begin have
    /// to project without allocating inside the gesture.
    var residentNodeCountForTesting: Int {
        nodesBySegmentID.count
    }

    var reusableNodeCountForTesting: Int {
        reusableNodes.count
    }

    var lastCommittedSubtitleRevisionForTesting: Int {
        lastCommittedSubtitleRevision
    }

    var lastCanonicalSubtitleRevisionForTesting: Int {
        lastCanonicalSubtitleRevision
    }

    var lastSnapshotForTesting: TimelineSnapshot? {
        lastSnapshot
    }

    var visibilityOrderedSegmentsForTesting: [TimelineSnapshot.Segment] {
        visibilityOrderedSegments
    }

    var flatGeometrySegmentCountForTesting: Int {
        flatGeometry.count
    }

    var lastLivePresentationGenerationForTesting: UInt64 {
        lastLivePresentationGeneration
    }

    func livePreviewNodeCountForTesting(
        kind: SubtitleTimelineLivePresentationPacket.VisualKind
    ) -> Int {
        visibleNodes.reduce(into: 0) { count, node in
            if node.livePreviewVisualKindForTesting == kind {
                count += 1
            }
        }
    }

    func diamondSelectionStateForTesting(
        segmentID: UUID
    ) -> (
        isSelected: Bool,
        zPosition: CGFloat,
        visibleDiamondCount: Int
    )? {
        guard let nodeState = nodesBySegmentID[segmentID]?
            .diamondSelectionStateForTesting else {
            return nil
        }
        if activeDiamondSegmentID == segmentID {
            return (
                isSelected: true,
                zPosition: SubtitleSegmentVisualContract.activeHandleZ,
                visibleDiamondCount: activeDiamondCount
            )
        }
        return nodeState
    }

    func livePreviewStyleForTesting(
        segmentID: UUID
    ) -> (
        kind: SubtitleTimelineLivePresentationPacket.VisualKind,
        dashPattern: [Double],
        shadowOpacity: Float,
        hasPinnedShadowPath: Bool,
        strokeColor: CGColor?
    )? {
        nodesBySegmentID[segmentID]?.livePreviewStyleForTesting
    }

    func bodyFillColorForTesting(segmentID: UUID) -> CGColor? {
        nodesBySegmentID[segmentID]?.bodyFillColorForTesting
    }

    func bodyTextOpacityForTesting(
        segmentID: UUID
    ) -> (
        bodyFill: CGFloat,
        bodyOutline: Float,
        text: Float
    )? {
        nodesBySegmentID[segmentID]?.bodyTextOpacityForTesting
    }

    func visualLODForTesting(
        segmentID: UUID
    ) -> SegmentTimelineSubtitleVisualLODStyle? {
        nodesBySegmentID[segmentID]?.visualLODForTesting
    }

    func usesExclusiveReorderPresentationForTesting(
        segmentID: UUID
    ) -> Bool {
        nodesBySegmentID[segmentID]?
            .usesExclusiveReorderPresentationForTesting == true
    }

    var sourceGhostIsVisibleForTesting: Bool {
        !sourceGhostLayer.isHidden && sourceGhostLayer.path != nil
    }

    func frameRangeForTesting(segmentID: UUID) -> SubtitleBoundaryFrameRange? {
        guard let index = segmentIndexByID[segmentID] else { return nil }
        return SubtitleBoundaryFrameRange(
            startFrame: flatGeometry.startFrame(at: index),
            endFrame: flatGeometry.endFrame(at: index)
        )
    }

    /// D-1 write accounting: `position` is the translation-only fast path,
    /// `resize` is the full size-derived write set, `skipped` is an input whose
    /// pixel-aligned geometry was already presented.
    var vectorSurfaceWriteCountsForTesting:
        (position: UInt64, resize: UInt64, skipped: UInt64) {
        (
            SegmentNode.positionWriteCount,
            SegmentNode.resizeWriteCount,
            SegmentNode.skippedApplyCount
        )
    }

    func resetVectorSurfaceWriteCountsForTesting() {
        SegmentNode.resetWriteCountsForTesting()
    }

    static var forcesFullVectorWriteSetForTesting: Bool {
        get { SegmentNode.forcesFullWriteSetForTesting }
        set { SegmentNode.forcesFullWriteSetForTesting = newValue }
    }

    /// Cost-curve harness only.
    ///
    /// Keeps the node-count harness deterministic even when a test process
    /// explicitly disables the shipping vector feature through its A/B flag.
    /// It is DEBUG-only and defaults to false.
    static var presentsOutsideOwnershipForTesting = false
    #endif

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = true
        layer.masksToBounds = true
        layer.actions = [
            "position": NSNull(),
            "bounds": NSNull(),
            "hidden": NSNull(),
            "transform": NSNull()
        ]
        for overlayLayer in [
            sourceGhostLayer,
            sourceBoundaryArrowLayer,
            overwriteBoundaryLayer,
            activeBoundaryArrowLayer,
            activeDiamondGuideLayer,
            activeDiamondLayer
        ] {
            overlayLayer.anchorPoint = .zero
            overlayLayer.fillColor = nil
            overlayLayer.lineJoin = .miter
            overlayLayer.lineCap = .butt
            overlayLayer.isHidden = true
            overlayLayer.actions = [
                "position": NSNull(),
                "bounds": NSNull(),
                "hidden": NSNull(),
                "path": NSNull(),
                "fillColor": NSNull(),
                "strokeColor": NSNull(),
                "lineWidth": NSNull(),
                "lineDashPattern": NSNull()
            ]
            layer.addSublayer(overlayLayer)
        }
        sourceGhostLayer.zPosition = SubtitleSegmentVisualContract.sourceGhostZ
        sourceBoundaryArrowLayer.zPosition =
            SubtitleSegmentVisualContract.sourceGhostZ + 1
        overwriteBoundaryLayer.zPosition = SubtitleSegmentVisualContract.overwriteBoundaryZ
        activeBoundaryArrowLayer.zPosition = SubtitleSegmentVisualContract.activeHandleZ
        activeDiamondGuideLayer.zPosition = SubtitleSegmentVisualContract.activeHandleZ
        activeDiamondLayer.zPosition = SubtitleSegmentVisualContract.activeHandleZ
        activeSubtitleVisualTransactionCancellable =
            PlaybackActiveSubtitleVisualTransactionBus.publisher
                .sink { [weak self] transaction in
                    self?.consumeActiveSubtitleVisualTransaction(transaction)
                }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        recordModeTransitionHostLifecycle(
            phase: window == nil ? "window_detached" : "window_attached",
            renderClockInstanceID: diagnosticRenderClockInstanceID,
            frameInput: lastFrameInput,
            force: true
        )
    }

    func recordModeTransitionHostLifecycle(
        phase: String,
        renderClockInstanceID: UInt64,
        frameInput: TimelineFrameInput?,
        force: Bool
    ) {
        if renderClockInstanceID > 0 {
            diagnosticRenderClockInstanceID = renderClockInstanceID
        }
        guard TimelineRetainedHostLifecycleDiagnosticPolicy.shouldEvaluate(
            force: force,
            isInteractionActive:
                BackgroundAnalysisInteractionGate.shared
                    .isInteractionActive
                || TimelineInputFramePresentationTransaction.shared
                    .activeGeneration != nil
        ) else {
            return
        }
        let resolvedFrameInput = frameInput ?? lastFrameInput
        let editorMode = config?.editorModeDiagnosticValue ?? "unconfigured"
        let key = HostLifecycleDiagnosticKey(
            editorMode: editorMode,
            documentVersion: lastSnapshot?.documentVersion ?? 0,
            contentWidthMilliPoints: Self.milliPoints(
                resolvedFrameInput?.contentWidth ?? -1
            ),
            viewportWidthMilliPoints: Self.milliPoints(
                resolvedFrameInput?.viewportWidth ?? -1
            ),
            boundsWidthMilliPoints: Self.milliPoints(bounds.width),
            boundsHeightMilliPoints: Self.milliPoints(bounds.height),
            configurationGeneration: configurationGeneration,
            textLayoutGeneration: textLayoutGeneration,
            subtitleBlocksPresented: subtitleBlocksPresented,
            windowPresent: window != nil
        )
        guard force || key != lastHostLifecycleDiagnosticKey else { return }
        lastHostLifecycleDiagnosticKey = key
        lifecycleDiagnosticSequence &+= 1

        let isDismantling = phase == "dismantle_requested"
        if isDismantling {
            hasRequestedDismantleForDiagnostics = true
        }
        if !isDismantling && !hasRequestedDismantleForDiagnostics {
            Self.hostRegistry[subtitlePresentationDiagnosticID] =
                HostRegistryEntry(
                    editorMode: editorMode,
                    clockInstanceID: diagnosticRenderClockInstanceID,
                    windowPresent: window != nil
                )
        }
        let registeredHosts = Self.hostRegistry
        let coexistingHosts = registeredHosts.filter {
            $0.key != subtitlePresentationDiagnosticID
        }
        let windowResidentHosts = registeredHosts.filter {
            $0.value.windowPresent
        }
        let coexistingWindowHosts = coexistingHosts.filter {
            $0.value.windowPresent
        }
        let presentationFrame = layer.presentation()?.frame
        AutomationLogger.shared.log(
            "subtitle_mode_transition_retained_host_lifecycle",
            fields: [
                "surface_id": .string(subtitlePresentationDiagnosticID),
                "lifecycle_sequence": .string(
                    String(lifecycleDiagnosticSequence)
                ),
                "phase": .string(phase),
                "editor_ui_mode": .string(editorMode),
                "transition_generation": .string(
                    String(
                        config?
                            .editorModeTransitionGenerationDiagnostic ?? 0
                    )
                ),
                "clock_instance_id": .string(
                    String(diagnosticRenderClockInstanceID)
                ),
                "snapshot_document_version": .string(
                    String(lastSnapshot?.documentVersion ?? 0)
                ),
                "snapshot_segment_count": .int(
                    lastSnapshot?.segments.count ?? 0
                ),
                "committed_subtitles_revision": .int(
                    lastCommittedSubtitleRevision
                ),
                "configuration_generation": .int(
                    configurationGeneration
                ),
                "text_layout_generation": .int(textLayoutGeneration),
                "subtitle_blocks_presented": .bool(
                    subtitleBlocksPresented
                ),
                "content_offset_x": .double(
                    Double(resolvedFrameInput?.contentOffsetX ?? -1)
                ),
                "content_width": .double(
                    Double(resolvedFrameInput?.contentWidth ?? -1)
                ),
                "viewport_width": .double(
                    Double(resolvedFrameInput?.viewportWidth ?? -1)
                ),
                "playhead_frame": .int(
                    resolvedFrameInput?.playheadFrame ?? -1
                ),
                "frame_input_is_playing": .bool(
                    resolvedFrameInput?.isPlaying == true
                ),
                "host_frame": .string(Self.rectValue(frame)),
                "host_bounds": .string(Self.rectValue(bounds)),
                "presentation_frame": .string(
                    presentationFrame.map(Self.rectValue) ?? "missing"
                ),
                "window_present": .bool(window != nil),
                "superview_present": .bool(superview != nil),
                "superview_type": .string(
                    superview.map { String(describing: type(of: $0)) }
                        ?? "none"
                ),
                "host_hidden": .bool(isHidden),
                "host_alpha": .double(Double(alpha)),
                "host_sublayer_count": .int(
                    layer.sublayers?.count ?? 0
                ),
                // The one duration in the mode-transition audit trail: how long
                // this host's first materialization took, against the node
                // counts below that explain it.
                "first_materialization_elapsed_ms": .double(
                    firstMaterializationElapsedMilliseconds
                ),
                "visible_node_count": .int(visibleNodeCount),
                "fixed_text_node_count": .int(fixedTextNodeCount),
                "fixed_arrow_node_count": .int(fixedArrowNodeCount),
                "fixed_diamond_node_count": .int(fixedDiamondNodeCount),
                "resident_node_count": .int(nodesBySegmentID.count),
                "uses_density_strip": .bool(usesDensityStrip),
                "pinch_active": .bool(isPinchActive),
                "commit_materialization_pending": .bool(
                    isCommitMaterializationPending
                ),
                "registered_subtitle_host_count": .int(
                    registeredHosts.count
                ),
                "window_resident_subtitle_host_count": .int(
                    windowResidentHosts.count
                ),
                "coexisting_surface_ids": .string(
                    coexistingHosts.keys.sorted().joined(separator: ",")
                ),
                "coexisting_window_surface_ids": .string(
                    coexistingWindowHosts.keys.sorted().joined(separator: ",")
                ),
                "coexisting_modes": .string(
                    coexistingHosts.values.map(\.editorMode)
                        .sorted().joined(separator: ",")
                ),
                "source_name": .string(
                    DiagnosticsUserContentMask.displayName(
                        config?.sourceName ?? ""
                    )
                ),
                "selected_segment_id": .string(
                    config?.selectedSegmentID?.uuidString ?? ""
                ),
                "status": .string(
                    coexistingWindowHosts.isEmpty
                        ? "recorded"
                        : "overlapping_hosts_detected"
                )
            ]
        )
        recordModeTransitionTextAuditIfNeeded(
            frameInput: resolvedFrameInput,
            phase: phase,
            force: force
        )
        if isDismantling {
            Self.hostRegistry[subtitlePresentationDiagnosticID] = nil
        }
    }

    private func recordModeTransitionTextAuditIfNeeded(
        frameInput: TimelineFrameInput?,
        phase: String,
        force: Bool
    ) {
        guard let frameInput else { return }
        guard TimelineRetainedTextAuditDiagnosticPolicy.shouldEvaluate(
            force: force,
            isInputPresentationActive:
                TimelineInputFramePresentationTransaction.shared
                    .activeGeneration != nil
                || BackgroundAnalysisInteractionGate.shared
                    .isInteractionActive
                || isApplyingCommittedSubtitlePresentation
        ) else {
            return
        }
        let editorMode = config?.editorModeDiagnosticValue ?? "unconfigured"
        let key = TextAuditDiagnosticKey(
            editorMode: editorMode,
            documentVersion: lastSnapshot?.documentVersion ?? 0,
            contentWidthMilliPoints: Self.milliPoints(
                frameInput.contentWidth
            ),
            viewportWidthMilliPoints: Self.milliPoints(
                frameInput.viewportWidth
            ),
            configurationGeneration: configurationGeneration,
            textLayoutGeneration: textLayoutGeneration,
            visibleNodeCount: visibleNodeCount,
            fixedTextNodeCount: fixedTextNodeCount,
            usesDensityStrip: usesDensityStrip
        )
        guard force || key != lastTextAuditDiagnosticKey else { return }
        lastTextAuditDiagnosticKey = key
        textAuditDiagnosticSequence &+= 1

        let states = visibleNodes.map(\.textLayerDiagnosticState)
        let missingStates = states.filter(\.isMissingExpectedText)
        let expectedTextCount = states.reduce(into: 0) { count, state in
            if state.expectsText { count += 1 }
        }
        let presentedTextCount = states.reduce(into: 0) { count, state in
            if state.presentsText { count += 1 }
        }
        var reasonCounts: [String: Int] = [:]
        for state in states {
            reasonCounts[state.reason, default: 0] += 1
        }
        let orderedSamples = missingStates
            + states.filter { !$0.isMissingExpectedText }
        let sampleLimit = 64
        let status: String
        if !missingStates.isEmpty {
            status = "missing_expected_text"
        } else if usesDensityStrip {
            status = "density_strip"
        } else if states.isEmpty {
            status = "no_visible_nodes"
        } else {
            status = "all_expected_text_present"
        }
        AutomationLogger.shared.log(
            "subtitle_mode_transition_retained_text_audit",
            fields: [
                "surface_id": .string(subtitlePresentationDiagnosticID),
                "text_audit_sequence": .string(
                    String(textAuditDiagnosticSequence)
                ),
                "phase": .string(phase),
                "editor_ui_mode": .string(editorMode),
                "transition_generation": .string(
                    String(
                        config?
                            .editorModeTransitionGenerationDiagnostic ?? 0
                    )
                ),
                "clock_instance_id": .string(
                    String(diagnosticRenderClockInstanceID)
                ),
                "snapshot_document_version": .string(
                    String(lastSnapshot?.documentVersion ?? 0)
                ),
                "snapshot_segment_count": .int(
                    lastSnapshot?.segments.count ?? 0
                ),
                "content_offset_x": .double(
                    Double(frameInput.contentOffsetX)
                ),
                "content_width": .double(Double(frameInput.contentWidth)),
                "viewport_width": .double(Double(frameInput.viewportWidth)),
                "playhead_frame": .int(frameInput.playheadFrame),
                "configuration_generation": .int(
                    configurationGeneration
                ),
                "text_layout_generation": .int(textLayoutGeneration),
                "visible_node_count": .int(states.count),
                "expected_text_node_count": .int(expectedTextCount),
                "presented_text_node_count": .int(presentedTextCount),
                "fixed_text_node_count": .int(fixedTextNodeCount),
                "missing_expected_text_count": .int(
                    missingStates.count
                ),
                "missing_expected_text_ids": .string(
                    missingStates.compactMap(\.segmentID)
                        .map(\.uuidString).sorted().joined(separator: ",")
                ),
                "text_reason_counts": .string(
                    reasonCounts.keys.sorted().map {
                        "\($0)=\(reasonCounts[$0] ?? 0)"
                    }.joined(separator: ",")
                ),
                "sampled_text_layer_states": .string(
                    orderedSamples.prefix(sampleLimit)
                        .map(\.compactValue).joined(separator: "||")
                ),
                "unsampled_text_layer_state_count": .int(
                    max(0, orderedSamples.count - sampleLimit)
                ),
                "uses_density_strip": .bool(usesDensityStrip),
                "host_window_present": .bool(window != nil),
                "host_hidden": .bool(isHidden),
                "status": .string(status)
            ]
        )
    }

    private static func milliPoints(_ value: CGFloat) -> Int {
        guard value.isFinite else { return Int.min }
        return Int((value * 1_000).rounded())
    }

    private static func rectValue(_ rect: CGRect) -> String {
        guard !rect.isNull else { return "null" }
        return String(
            format: "%.2f/%.2f/%.2f/%.2f",
            rect.minX,
            rect.minY,
            rect.width,
            rect.height
        )
    }

    func setSubtitleBlocksPresented(_ isPresented: Bool) {
        guard subtitleBlocksPresented != isPresented else { return }
        subtitleBlocksPresented = isPresented
        requiresDocumentGeometryRebuild = true
        lastStaleSnapshotDiagnosticKey = nil
    }

    func configure(_ config: TimelineSegmentSurfaceLayerConfig) {
        guard config != self.config else { return }
        let previousTransitionGeneration = self.config?
            .editorModeTransitionGenerationDiagnostic
        let sourceChanged = self.config?.sourceName != config.sourceName
        let selectedSegmentConfigChanged =
            self.config?.selectedSegmentID != config.selectedSegmentID
        if liveSelectedSegmentOverridesConfig,
           selectedSegmentConfigChanged {
            liveSelectedSegmentID = nil
            liveSelectedSegmentOverridesConfig = false
        }
        if sourceChanged {
            visualTransactionSelectedSegmentID = nil
            visualTransactionOverridesConfig = false
        } else if visualTransactionOverridesConfig,
                  selectedSegmentConfigChanged {
            // Matching config means SwiftUI caught the synchronous visual
            // transaction. A different ID is an explicit later selection and
            // must take ownership rather than leaving a stale bus override.
            visualTransactionSelectedSegmentID = nil
            visualTransactionOverridesConfig = false
        }
        if self.config?.mergePreviewSegmentIDs
            != config.mergePreviewSegmentIDs {
            liveMergePreviewSegmentIDs = []
            liveMergePreviewOverridesConfig = false
        }
        self.config = config
        configurationGeneration &+= 1
        renderCurrentGeometryIfNeeded()
        if let previousTransitionGeneration,
           previousTransitionGeneration
            != config.editorModeTransitionGenerationDiagnostic {
            // `updateUIView` can advance a retained host without changing the
            // coordinator instance. Refresh its cached exclusive-generation
            // claim now; relying only on `bind` leaves the old generation in
            // the registry and permits the previous mode's host to coexist.
            committedSubtitlePresentationCoordinator?.register(self)
        }
    }

    private func consumeActiveSubtitleVisualTransaction(
        _ transaction: PlaybackActiveSubtitleVisualTransaction
    ) {
        guard let config,
              transaction.sourceName == config.sourceName else { return }
        let startedAt = ProcessInfo.processInfo.systemUptime
        let previousID = visualTransactionSelectedSegmentID
        let resolvedID: UUID? = transaction.activeSubtitleID.flatMap { id in
            guard segmentIndexByID[id] != nil else { return nil }
            return id
        }
        visualTransactionSelectedSegmentID = resolvedID
        visualTransactionOverridesConfig = true
        // Gesture packets outrank playback while a gesture is live. Once the
        // packet is terminal, the next playhead transaction becomes the exact
        // visible truth without waiting 80-140 ms for root selection publish.
        if livePreviewVisualKind == .none {
            liveSelectedSegmentID = nil
            liveSelectedSegmentOverridesConfig = false
        }
        guard TimelineActiveSubtitleHostRenderPolicy.requiresImmediateRender(
            presentationSource: transaction.presentationSource,
            isFinal: transaction.isFinal
        ) else {
            // `publishLivePlaybackPosition` follows in this same input callback
            // and renders the retained host once with `resolvedID` already
            // installed. Keep all visible lanes frame-exact without paying for
            // a duplicate geometry projection at every crossed boundary.
            return
        }
        renderCurrentGeometryIfNeeded()
        guard previousID != resolvedID || transaction.isFinal else { return }
        let elapsedMilliseconds = max(
            0,
            ProcessInfo.processInfo.systemUptime - startedAt
        ) * 1_000
        AutomationLogger.shared.log(
            "subtitle_segment_live_selection_applied",
            fields: [
                "source_name": .string(
                    DiagnosticsUserContentMask.displayName(
                        transaction.sourceName
                    )
                ),
                "presentation_source": .string(
                    String(describing: transaction.presentationSource)
                ),
                "previous_segment_id": .string(previousID?.uuidString ?? ""),
                "active_segment_id": .string(resolvedID?.uuidString ?? ""),
                "current_frame": .int(transaction.currentFrame),
                "is_final": .bool(transaction.isFinal),
                "apply_elapsed_ms": .double(elapsedMilliseconds),
                "frame_budget_ms": .double(
                    InteractionFrameBudgetPolicy.budgetMilliseconds()
                ),
                "active_diamond_count": .int(activeDiamondCount),
                "active_handle_z": .double(
                    Double(SubtitleSegmentVisualContract.activeHandleZ)
                ),
                "moving_segment_z": .double(
                    Double(SubtitleSegmentVisualContract.movingSegmentZ)
                ),
                "handle_above_segment": .bool(
                    SubtitleSegmentVisualContract.activeHandleZ
                        > SubtitleSegmentVisualContract.movingSegmentZ
                ),
                "status": .string(
                    elapsedMilliseconds <= InteractionFrameBudgetPolicy
                        .budgetMilliseconds()
                        ? "pass"
                        : "fail"
                )
            ]
        )
    }

    func bindCommittedSubtitlePresentationCoordinator(
        _ coordinator: SubtitleTimelineCommittedPresentationCoordinator?
    ) {
        guard committedSubtitlePresentationCoordinator !== coordinator else {
            return
        }
        committedSubtitlePresentationCoordinator?.unregister(self)
        committedSubtitlePresentationCoordinator = coordinator
        coordinator?.register(self)
    }

    func seed(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput
    ) {
        if requiresDocumentGeometryRebuild
            || lastSnapshot?.documentVersion != snapshot.documentVersion {
            let nextVisibilityOrderedSegments =
                TimelineSegmentVectorSurfacePlan.orderedForVisibility(
                    snapshot.segments
                )
            reconcileNodesForDocumentChange(
                snapshot: snapshot,
                nextSegments: nextVisibilityOrderedSegments
            )
            visibilityOrderedSegments = nextVisibilityOrderedSegments
            rebuildDocumentGeometryColumns(snapshot: snapshot)
            requiresDocumentGeometryRebuild = false
        }
        lastSnapshot = snapshot
        lastFrameInput = frameInput
        nextVisibleNodes.reserveCapacity(snapshot.segments.count)
        visibleNodes.reserveCapacity(snapshot.segments.count)
        // Segment nodes are materialized only when their prepared index enters
        // the resident viewport. Project open and bulk replacement therefore
        // never allocate one CALayer tree per off-screen subtitle.
    }

    /// Document-cadence preparation of everything the per-input passes read as
    /// plain numbers: the flat geometry columns and the merged subtitle runs the
    /// density strip shades.
    private func rebuildDocumentGeometryColumns(snapshot: TimelineSnapshot) {
        visibilityOrderedSegmentIDs = visibilityOrderedSegments.map(\.id)
        flatGeometry.rebuild(
            segments: visibilityOrderedSegments,
            documentVersion: snapshot.documentVersion
        )
        segmentIndexByID.removeAll(keepingCapacity: true)
        segmentIndexByID.reserveCapacity(visibilityOrderedSegments.count)
        for (index, segment) in visibilityOrderedSegments.enumerated() {
            segmentIndexByID[segment.id] = index
        }
        let preservesLiveWholeSegmentMove =
            livePreviewVisualKind.isWholeSegmentMove
        livePreviewSegmentIndices.removeAll(keepingCapacity: true)
        livePreviewReplacesAllFrameRanges = false
        livePreviewOrderedFrameRangeTopologyID = nil
        livePreviewPresentationOrderRowOffsets = []
        livePreviewPresentationPrefixMaximumEndFrames = []
        livePreviewSubtitleFrameRuns = []
        livePreviewDensityContentGeneration = 0
        livePreviewOrderValidationMarks = Array(
            repeating: 0,
            count: visibilityOrderedSegments.count
        )
        validatedLivePreviewPresentationTopologyID = nil
        densityStripNode?.invalidateTexture()
        if !preservesLiveWholeSegmentMove {
            livePreviewVisualKind = .none
            liveSharpSegmentIDs = []
            liveDimmedSegmentIDs = []
        }
        rebuildDocumentSubtitleFrameRuns()
        densityStripBandFrameSpan = 0
        densityStripBands = []
    }

    private func rebuildDocumentSubtitleFrameRuns() {
        var mergedRuns: [ClosedRange<Int>] = []
        mergedRuns.reserveCapacity(visibilityOrderedSegments.count)
        for segment in visibilityOrderedSegments where !segment.isGap {
            let lower = min(segment.startFrame, segment.endFrame)
            let upper = max(segment.startFrame, segment.endFrame)
            if let previous = mergedRuns.last,
               lower <= previous.upperBound {
                mergedRuns[mergedRuns.count - 1] =
                    previous.lowerBound...max(previous.upperBound, upper)
            } else {
                mergedRuns.append(lower...upper)
            }
        }
        // Merge only exact touches/overlaps here. Visual coalescing is the
        // band span's job and must follow zoom, not the document.
        documentSubtitleFrameRuns = mergedRuns
    }

    /// Applies a producer-proven local document replacement without rebuilding
    /// every subtitle row. Future viewport lookups remain exact because IDs,
    /// frame columns, index lookup and density runs all advance together before
    /// the committed packet returns.
    private func applyBoundedCommittedDocumentReplacement(
        snapshot: TimelineSnapshot,
        beforeRange: Range<Int>
    ) -> Bool {
        func matches(
            _ lhs: TimelineSnapshot.Segment,
            _ rhs: TimelineSnapshot.Segment
        ) -> Bool {
            // Text tone is owned by the unsaved-change presentation that
            // SwiftUI reconciles after this synchronous document packet. It
            // does not participate in row identity or visibility ordering.
            // Requiring it at the two splice anchors made a local split/delete
            // fall back to a 2,000-row rebuild whenever that independent tone
            // transaction was still mounted on the retained surface.
            lhs.id == rhs.id
                && lhs.startFrame == rhs.startFrame
                && lhs.endFrame == rhs.endFrame
                && lhs.isGap == rhs.isGap
                && lhs.text == rhs.text
        }
        guard subtitleBlocksPresented,
              !requiresDocumentGeometryRebuild,
              let previousSnapshot = lastSnapshot,
              previousSnapshot.documentVersion != snapshot.documentVersion,
              previousSnapshot.segments.count == visibilityOrderedSegments.count,
              flatGeometry.describes(
                segmentCount: visibilityOrderedSegments.count,
                documentVersion: previousSnapshot.documentVersion
              ),
              beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= visibilityOrderedSegments.count else {
            return false
        }
        let suffixCount = visibilityOrderedSegments.count - beforeRange.upperBound
        let afterUpperBound = snapshot.segments.count - suffixCount
        guard afterUpperBound >= beforeRange.lowerBound else { return false }
        let afterRange = beforeRange.lowerBound..<afterUpperBound
        let prefixAnchorMatches = beforeRange.lowerBound == 0
            || matches(
                visibilityOrderedSegments[beforeRange.lowerBound - 1],
                snapshot.segments[afterRange.lowerBound - 1]
            )
        let suffixAnchorMatches = suffixCount == 0
            || matches(
                visibilityOrderedSegments[beforeRange.upperBound],
                snapshot.segments[afterRange.upperBound]
            )
        guard prefixAnchorMatches, suffixAnchorMatches else {
            return false
        }
        let replacement = snapshot.segments[afterRange]

        let replacementIDs = Set(replacement.map(\.id))
        let removedResidentIDs = visibilityOrderedSegments[beforeRange]
            .lazy
            .map(\.id)
            .filter { !replacementIDs.contains($0) && self.nodesBySegmentID[$0] != nil }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for segmentID in removedResidentIDs {
            guard let node = nodesBySegmentID.removeValue(forKey: segmentID)
            else { continue }
            node.hide()
            recycleSegmentNode(node)
        }
        CATransaction.commit()

        let removedIDs = visibilityOrderedSegments[beforeRange].map(\.id)
        visibilityOrderedSegments.replaceSubrange(beforeRange, with: replacement)
        visibilityOrderedSegmentIDs.replaceSubrange(
            beforeRange,
            with: replacement.map(\.id)
        )
        guard flatGeometry.replaceSubrange(
            beforeRange,
            with: replacement,
            documentVersion: snapshot.documentVersion
        ) else {
            requiresDocumentGeometryRebuild = true
            return false
        }
        for segmentID in removedIDs {
            segmentIndexByID.removeValue(forKey: segmentID)
        }
        if beforeRange.lowerBound < visibilityOrderedSegments.count {
            for index in beforeRange.lowerBound..<visibilityOrderedSegments.count {
                segmentIndexByID[visibilityOrderedSegments[index].id] = index
            }
        }
        rebuildDocumentSubtitleFrameRuns()
        densityStripBandFrameSpan = 0
        densityStripBands = []
        lastSnapshot = snapshot
        return true
    }

    /// The render clock updates the same vector nodes while playback advances
    /// during a held pinch. This keeps the fixed-center frame synchronized with
    /// the video instead of freezing the zoom overlay at gesture start.
    func applyFrame(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput,
        committedSubtitleRevision: Int? = nil,
        canonicalSubtitleRevision: Int? = nil,
        isTransientSubtitlePresentation: Bool = false
    ) {
        // A newly mounted/reconciled SwiftUI host can receive an old render
        // clock packet with a 0×0 viewport. Rendering that packet against the
        // still-visible UIKit view projects the whole document at zero width,
        // which looks exactly like a broken subtitle move after Pencil entry.
        // Preserve the last valid retained scene until a real viewport arrives.
        guard Self.hasRenderableProjectionGeometry(frameInput) else {
            recordRejectedProjectionIfNeeded(
                source: .swiftUIReconciliation,
                snapshot: snapshot,
                frameInput: frameInput
            )
            return
        }
        applyFrame(
            snapshot: snapshot,
            frameInput: frameInput,
            committedSubtitleRevision: committedSubtitleRevision,
            canonicalSubtitleRevision: canonicalSubtitleRevision,
            isTransientSubtitlePresentation:
                isTransientSubtitlePresentation,
            source: .swiftUIReconciliation
        )
    }

    /// A display-link tick owns only the current frame and viewport transform.
    /// Its scene snapshot was captured before the tick was scheduled and can
    /// therefore predate a synchronous subtitle commit made earlier in the
    /// same input callback. Re-seeding the subtitle document here was the 701
    /// physical-device regression: the commit rendered correctly, then this
    /// path restored the old boundary until another action refreshed the
    /// clock. Keep the already-mounted document and consume only frame input.
    func applyRenderClockFrame(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput
    ) {
        // Render-clock consumers are registered before their newly mounted
        // canvas has published geometry. Do not let that 0×0 bootstrap packet
        // overwrite an already visible subtitle surface.
        guard Self.hasRenderableProjectionGeometry(frameInput) else {
            recordRejectedProjectionIfNeeded(
                source: .renderClock,
                snapshot: snapshot,
                frameInput: frameInput
            )
            return
        }
        guard let mountedSnapshot = lastSnapshot else {
            applyFrame(
                snapshot: snapshot,
                frameInput: frameInput,
                committedSubtitleRevision: nil,
                canonicalSubtitleRevision: nil,
                isTransientSubtitlePresentation: false,
                source: .renderClock
            )
            return
        }
        if subtitleBlocksPresented,
           snapshot.documentVersion != mountedSnapshot.documentVersion {
            logSuppressedStaleSnapshotIfNeeded(
                incoming: snapshot,
                canonical: mountedSnapshot,
                source: .renderClock,
                incomingRevision: nil,
                frameInput: frameInput
            )
        }
        lastFrameInput = frameInput
        applyFrameOnlyGeometry(frameInput: frameInput)
    }

    private func applyFrame(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput,
        committedSubtitleRevision: Int?,
        canonicalSubtitleRevision: Int?,
        isTransientSubtitlePresentation: Bool,
        source: SnapshotInputSource
    ) {
        if let topology = clipEditTopology, source != .committedPacket {
            let incomingRevision = canonicalSubtitleRevision ?? committedSubtitleRevision
            if (incomingRevision ?? topology.canonicalRevision) <= topology.canonicalRevision {
                lastFrameInput = frameInput
                applyFrameOnlyGeometry(frameInput: frameInput)
                return
            }
            clipEditTopology = nil
            clipEditCanonicalSnapshot = nil
            requiresDocumentGeometryRebuild = true
        }
        guard Self.hasUniqueSubtitleIDs(snapshot) else {
            recordRejectedDuplicateSnapshotIfNeeded(
                snapshot: snapshot,
                source: source
            )
            return
        }
        let resolvedCanonicalRevision =
            canonicalSubtitleRevision ?? committedSubtitleRevision
        if let resolvedCanonicalRevision {
            guard resolvedCanonicalRevision >= lastCanonicalSubtitleRevision else {
                return
            }
        }
        if let committedSubtitleRevision {
            let canonicalRevisionAdvanced =
                (resolvedCanonicalRevision ?? lastCanonicalSubtitleRevision)
                > lastCanonicalSubtitleRevision
            if source != .committedPacket,
               canonicalRevisionAdvanced
                    || isTransientSubtitlePresentation {
                // A newly mounted host can legitimately receive the current
                // SwiftUI document before it has observed a coordinator
                // packet. A timing/Voice draft is also legitimate at the same
                // canonical revision. Neither may be governed by an older
                // canonical barrier.
                lastCommittedSubtitleSnapshot = nil
                lastCommittedMutationID = ""
                committedSnapshotNeedsSwiftUIReconciliation = false
            }
            lastCommittedSubtitleRevision = committedSubtitleRevision
        }
        if let resolvedCanonicalRevision {
            lastCanonicalSubtitleRevision = resolvedCanonicalRevision
        }

        var effectiveSnapshot = snapshot
        if source == .swiftUIReconciliation,
           subtitleBlocksPresented,
           committedSnapshotNeedsSwiftUIReconciliation,
           let canonical = lastCommittedSubtitleSnapshot,
           committedSubtitleRevision == nil
                || committedSubtitleRevision == lastCommittedSubtitleRevision {
            let difference = Self.subtitleSnapshotDifference(
                incoming: snapshot,
                canonical: canonical
            )
            if difference.matches {
                committedSnapshotNeedsSwiftUIReconciliation = false
                lastStaleSnapshotDiagnosticKey = nil
                AutomationLogger.shared.log(
                    "subtitle_segment_surface_commit_reconciled",
                    fields: [
                        "mutation_id": .string(lastCommittedMutationID),
                        "subtitles_revision":
                            .int(lastCommittedSubtitleRevision),
                        "snapshot_document_version":
                            .string(String(snapshot.documentVersion)),
                        "timeline_segment_count":
                            .int(snapshot.segments.count),
                        "presentation_source": .string(source.rawValue),
                        "status": .string("canonical_match")
                    ]
                )
            } else {
                effectiveSnapshot = Self.snapshot(
                    preservingSubtitleDocumentFrom: canonical,
                    adoptingNonSubtitleStateFrom: snapshot
                )
                logSuppressedStaleSnapshotIfNeeded(
                    incoming: snapshot,
                    canonical: canonical,
                    source: source,
                    incomingRevision: committedSubtitleRevision,
                    frameInput: frameInput,
                    knownDifference: difference
                )
            }
        }

        // Owner 00.00.34 (35) "편집모드 진입 딜레이 있음": every
        // `subtitle_mode_transition_*` record carries geometry, ownership and
        // node counts, and not one carries a duration — so a device log could
        // say WHAT the transition did but never how long any of it took. This
        // host is created fresh per mode swap and its first materialization
        // builds every visible node's layers inside the entry's own
        // synchronous pass, which makes it the single largest attributable
        // block. Measure exactly that first pass, once per host.
        let materializationStart = firstMaterializationElapsedMilliseconds < 0
            ? CFAbsoluteTimeGetCurrent()
            : 0
        seed(snapshot: effectiveSnapshot, frameInput: frameInput)
        applyFrameOnlyGeometry(frameInput: frameInput)
        if firstMaterializationElapsedMilliseconds < 0 {
            firstMaterializationElapsedMilliseconds =
                (CFAbsoluteTimeGetCurrent() - materializationStart) * 1_000
            recordModeTransitionHostLifecycle(
                phase: "first_materialization",
                renderClockInstanceID: diagnosticRenderClockInstanceID,
                frameInput: frameInput,
                force: true
            )
        }
    }

    private static func hasRenderableProjectionGeometry(
        _ frameInput: TimelineFrameInput
    ) -> Bool {
        frameInput.contentOffsetX.isFinite
            && frameInput.contentWidth.isFinite
            && frameInput.contentWidth > 1
            && frameInput.viewportWidth.isFinite
            && frameInput.viewportWidth > 1
    }

    private nonisolated static func hasUniqueSubtitleIDs(
        _ snapshot: TimelineSnapshot
    ) -> Bool {
        var ids = Set<UUID>()
        ids.reserveCapacity(snapshot.segments.count)
        for segment in snapshot.segments {
            if !ids.insert(segment.id).inserted {
                return false
            }
        }
        return true
    }

    private func recordRejectedDuplicateSnapshotIfNeeded(
        snapshot: TimelineSnapshot,
        source: SnapshotInputSource
    ) {
        guard !Self.hasUniqueSubtitleIDs(snapshot) else { return }
        var seen = Set<UUID>()
        var duplicateIDs: [UUID] = []
        for segment in snapshot.segments {
            if !seen.insert(segment.id).inserted,
               duplicateIDs.count < 8 {
                duplicateIDs.append(segment.id)
            }
        }
        AutomationLogger.shared.log(
            "subtitle_segment_surface_snapshot_rejected_duplicate_id",
            fields: [
                "surface_id": .string(subtitlePresentationDiagnosticID),
                "presentation_source": .string(source.rawValue),
                "snapshot_document_version": .string(
                    String(snapshot.documentVersion)
                ),
                "snapshot_segment_count": .int(snapshot.segments.count),
                "duplicate_segment_ids": .string(
                    duplicateIDs.map(\.uuidString).joined(separator: ",")
                ),
                "status": .string("rejected")
            ]
        )
    }

    private func recordRejectedProjectionIfNeeded(
        source: SnapshotInputSource,
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput
    ) {
        let key = RejectedProjectionDiagnosticKey(
            source: source,
            contentOffsetMilliPoints: Self.milliPoints(
                frameInput.contentOffsetX
            ),
            contentWidthMilliPoints: Self.milliPoints(
                frameInput.contentWidth
            ),
            viewportWidthMilliPoints: Self.milliPoints(
                frameInput.viewportWidth
            ),
            documentVersion: snapshot.documentVersion
        )
        guard key != lastRejectedProjectionDiagnosticKey else { return }
        lastRejectedProjectionDiagnosticKey = key
        AutomationLogger.shared.log(
            "subtitle_mode_transition_projection_rejected",
            fields: [
                "surface_id": .string(subtitlePresentationDiagnosticID),
                "editor_ui_mode": .string(
                    config?.editorModeDiagnosticValue ?? "unconfigured"
                ),
                "transition_generation": .string(
                    String(
                        config?
                            .editorModeTransitionGenerationDiagnostic ?? 0
                    )
                ),
                "clock_instance_id": .string(
                    String(diagnosticRenderClockInstanceID)
                ),
                "presentation_source": .string(source.rawValue),
                "snapshot_document_version": .string(
                    String(snapshot.documentVersion)
                ),
                "snapshot_segment_count": .int(snapshot.segments.count),
                "content_offset_x": .double(
                    Double(frameInput.contentOffsetX)
                ),
                "content_width": .double(Double(frameInput.contentWidth)),
                "viewport_width": .double(Double(frameInput.viewportWidth)),
                "content_offset_finite": .bool(
                    frameInput.contentOffsetX.isFinite
                ),
                "content_width_finite": .bool(
                    frameInput.contentWidth.isFinite
                ),
                "viewport_width_finite": .bool(
                    frameInput.viewportWidth.isFinite
                ),
                "host_window_present": .bool(window != nil),
                "host_frame": .string(Self.rectValue(frame)),
                "host_bounds": .string(Self.rectValue(bounds)),
                "status": .string("rejected_non_renderable_geometry")
            ]
        )
    }

    private func applyFrameOnlyGeometry(frameInput: TimelineFrameInput) {
        if isPinchActive, frameInput.isPlaying {
            TimelinePinchSurfaceCoordinator.shared.applyPlaybackProjectFrame(
                frameInput.playheadFrame
            )
            return
        }
        if !isPinchActive {
            renderCurrentGeometryIfNeeded()
        }
        // Paused gestures are driven only by the synchronous input
        // coordinator. A settling/model clock tick may carry a stale frame and
        // must never overwrite the exact touch frame after that callback.
    }

    private nonisolated static func subtitleSnapshotDifference(
        incoming: TimelineSnapshot,
        canonical: TimelineSnapshot
    ) -> SubtitleSnapshotDifference {
        if incoming.segments.isEmpty || canonical.segments.isEmpty {
            let mismatching = incoming.segments.isEmpty
                ? canonical.segments
                : incoming.segments
            return SubtitleSnapshotDifference(
                mismatchCount: mismatching.count,
                mismatchIDs: mismatching.prefix(8).map(\.id),
                firstIncomingRange: incoming.segments.first.map {
                    SubtitleBoundaryFrameRange(
                        startFrame: $0.startFrame,
                        endFrame: $0.endFrame
                    )
                },
                firstCanonicalRange: canonical.segments.first.map {
                    SubtitleBoundaryFrameRange(
                        startFrame: $0.startFrame,
                        endFrame: $0.endFrame
                    )
                }
            )
        }

        var mismatchIDs: [UUID] = []
        mismatchIDs.reserveCapacity(8)
        var mismatchCount = 0
        var firstIncomingRange: SubtitleBoundaryFrameRange?
        var firstCanonicalRange: SubtitleBoundaryFrameRange?

        func recordMismatch(
            id: UUID,
            incomingSegment: TimelineSnapshot.Segment?,
            canonicalSegment: TimelineSnapshot.Segment?
        ) {
            mismatchCount += 1
            if mismatchCount == 1 {
                firstIncomingRange = incomingSegment.map {
                    SubtitleBoundaryFrameRange(
                        startFrame: $0.startFrame,
                        endFrame: $0.endFrame
                    )
                }
                firstCanonicalRange = canonicalSegment.map {
                    SubtitleBoundaryFrameRange(
                        startFrame: $0.startFrame,
                        endFrame: $0.endFrame
                    )
                }
            }
            if mismatchIDs.count < 8 {
                mismatchIDs.append(id)
            }
        }

        var incomingIDs = Set<UUID>()
        incomingIDs.reserveCapacity(incoming.segments.count)
        var duplicateIncomingSegments: [TimelineSnapshot.Segment] = []
        for incomingSegment in incoming.segments {
            if !incomingIDs.insert(incomingSegment.id).inserted {
                duplicateIncomingSegments.append(incomingSegment)
            }
        }
        var canonicalIDs = Set<UUID>()
        canonicalIDs.reserveCapacity(canonical.segments.count)
        var duplicateCanonicalSegments: [TimelineSnapshot.Segment] = []
        for canonicalSegment in canonical.segments {
            if !canonicalIDs.insert(canonicalSegment.id).inserted {
                duplicateCanonicalSegments.append(canonicalSegment)
            }
        }
        for duplicate in duplicateIncomingSegments {
            recordMismatch(
                id: duplicate.id,
                incomingSegment: duplicate,
                canonicalSegment: nil
            )
        }
        for duplicate in duplicateCanonicalSegments {
            recordMismatch(
                id: duplicate.id,
                incomingSegment: nil,
                canonicalSegment: duplicate
            )
        }
        guard duplicateIncomingSegments.isEmpty,
              duplicateCanonicalSegments.isEmpty else {
            return SubtitleSnapshotDifference(
                mismatchCount: mismatchCount,
                mismatchIDs: mismatchIDs,
                firstIncomingRange: firstIncomingRange,
                firstCanonicalRange: firstCanonicalRange
            )
        }

        let positionalIDsMatch = incoming.segments.count == canonical.segments.count
            && zip(incoming.segments, canonical.segments).allSatisfy {
                $0.0.id == $0.1.id
            }
        if positionalIDsMatch {
            for (incomingSegment, canonicalSegment) in zip(
                incoming.segments,
                canonical.segments
            ) where !subtitleSegmentsMatch(
                incomingSegment,
                canonicalSegment
            ) {
                recordMismatch(
                    id: incomingSegment.id,
                    incomingSegment: incomingSegment,
                    canonicalSegment: canonicalSegment
                )
            }
        } else {
            let canonicalByID = Dictionary(grouping: canonical.segments, by: \.id)
            for incomingSegment in incoming.segments {
                let canonicalSegment = canonicalByID[incomingSegment.id]?.first
                guard canonicalSegment.map({
                    subtitleSegmentsMatch(incomingSegment, $0)
                }) != true else { continue }
                recordMismatch(
                    id: incomingSegment.id,
                    incomingSegment: incomingSegment,
                    canonicalSegment: canonicalSegment
                )
            }
            for canonicalSegment in canonical.segments
            where !incomingIDs.contains(canonicalSegment.id) {
                recordMismatch(
                    id: canonicalSegment.id,
                    incomingSegment: nil,
                    canonicalSegment: canonicalSegment
                )
            }
        }
        return SubtitleSnapshotDifference(
            mismatchCount: mismatchCount,
            mismatchIDs: mismatchIDs,
            firstIncomingRange: firstIncomingRange,
            firstCanonicalRange: firstCanonicalRange
        )
    }

    private nonisolated static func subtitleSegmentsMatch(
        _ incoming: TimelineSnapshot.Segment,
        _ canonical: TimelineSnapshot.Segment
    ) -> Bool {
        incoming.startFrame == canonical.startFrame
            && incoming.endFrame == canonical.endFrame
            && incoming.isGap == canonical.isGap
            && incoming.text == canonical.text
    }

    /// Keeps selection/warning tone supplied by SwiftUI while retaining the
    /// coordinator's post-cache identity, timing, gap and text document.
    private static func snapshot(
        preservingSubtitleDocumentFrom canonical: TimelineSnapshot,
        adoptingNonSubtitleStateFrom incoming: TimelineSnapshot
    ) -> TimelineSnapshot {
        let incomingSegmentsByID = Dictionary(grouping: incoming.segments, by: \.id)
        let segments = canonical.segments.map { segment in
            TimelineSnapshot.Segment(
                id: segment.id,
                startFrame: segment.startFrame,
                endFrame: segment.endFrame,
                isGap: segment.isGap,
                text: segment.text,
                textTone: incomingSegmentsByID[segment.id]?.first?.textTone
                    ?? segment.textTone
            )
        }
        return TimelineSnapshot(
            documentVersion: canonical.documentVersion,
            totalFrames: incoming.totalFrames,
            fps: incoming.fps,
            segments: segments,
            clips: incoming.clips
        )
    }

    private func logSuppressedStaleSnapshotIfNeeded(
        incoming: TimelineSnapshot,
        canonical: TimelineSnapshot,
        source: SnapshotInputSource,
        incomingRevision: Int?,
        frameInput: TimelineFrameInput,
        knownDifference: SubtitleSnapshotDifference? = nil
    ) {
        let diagnosticKey = StaleSnapshotDiagnosticKey(
            source: source,
            incomingDocumentVersion: incoming.documentVersion,
            canonicalDocumentVersion: canonical.documentVersion,
            committedRevision: lastCommittedSubtitleRevision
        )
        guard diagnosticKey != lastStaleSnapshotDiagnosticKey else { return }
        let difference = knownDifference ?? Self.subtitleSnapshotDifference(
            incoming: incoming,
            canonical: canonical
        )
        guard !difference.matches else { return }
        lastStaleSnapshotDiagnosticKey = diagnosticKey
        AutomationLogger.shared.log(
            "subtitle_segment_surface_stale_snapshot_suppressed",
            fields: [
                "mutation_id": .string(lastCommittedMutationID),
                "subtitles_revision": .int(lastCommittedSubtitleRevision),
                "incoming_subtitles_revision":
                    .int(incomingRevision ?? -1),
                "incoming_document_version":
                    .string(String(incoming.documentVersion)),
                "canonical_document_version":
                    .string(String(canonical.documentVersion)),
                "incoming_segment_count": .int(incoming.segments.count),
                "canonical_segment_count": .int(canonical.segments.count),
                "mismatch_segment_count": .int(difference.mismatchCount),
                "mismatch_segment_ids": .string(
                    difference.mismatchIDs.prefix(8)
                        .map(\.uuidString)
                        .joined(separator: ",")
                ),
                "first_incoming_range": .string(
                    Self.rangeDiagnosticValue(difference.firstIncomingRange)
                ),
                "first_canonical_range": .string(
                    Self.rangeDiagnosticValue(difference.firstCanonicalRange)
                ),
                "playhead_frame": .int(frameInput.playheadFrame),
                "presentation_source": .string(source.rawValue),
                "suppression_reason": .string(
                    source == .renderClock
                        ? "clock_owns_frame_input_only"
                        : "awaiting_post_cache_swiftui_reconciliation"
                ),
                "status": .string("suppressed")
            ]
        )
    }

    private nonisolated static func rangeDiagnosticValue(
        _ range: SubtitleBoundaryFrameRange?
    ) -> String {
        guard let range else { return "missing" }
        return "\(range.startFrame)-\(range.endFrame)"
    }

    func applyLiveSubtitlePresentation(
        _ packet: SubtitleTimelineLivePresentationPacket
    ) -> SubtitleTimelineLivePresentationReceipt {
        let startedAt = ProcessInfo.processInfo.systemUptime
        guard packet.generation >= lastLivePresentationGeneration,
              lastSnapshot != nil,
              lastFrameInput != nil else {
            if packet.visualKind.isWholeSegmentMove {
                wholeMoveRejectedPacketCount += 1
                let shouldRecord = wholeMoveRejectedPacketCount == 1
                    || wholeMoveRejectedPacketCount.isMultiple(of: 32)
                    || packet.phase != .changed
                if shouldRecord {
                    AutomationLogger.shared.log(
                        "subtitle_whole_move_retained_packet_rejected",
                        fields: [
                            "surface_id": .string(
                                subtitlePresentationDiagnosticID
                            ),
                            "generation": .string(
                                String(packet.generation)
                            ),
                            "last_applied_generation": .string(
                                String(lastLivePresentationGeneration)
                            ),
                            "has_snapshot": .bool(lastSnapshot != nil),
                            "has_frame_input": .bool(lastFrameInput != nil),
                            "replacement_segment_ids": .string(
                                AutomationLogger.sortedIDList(
                                    packet
                                        .wholeSegmentMoveReplacementSegmentIDs
                                )
                            ),
                            "host_window_present": .bool(window != nil),
                            "host_hidden": .bool(isHidden),
                            "host_alpha": .double(Double(alpha)),
                            "status": .string("rejected")
                        ]
                    )
                }
            } else {
                wholeMoveRejectedPacketCount = 0
            }
            return SubtitleTimelineLivePresentationReceipt(
                applied: false,
                generation: packet.generation,
                elapsedMilliseconds: max(
                    0,
                    ProcessInfo.processInfo.systemUptime - startedAt
                ) * 1_000,
                visibleNodeCount: visibleNodeCount
            )
        }
        wholeMoveRejectedPacketCount = 0

        if packet.phase == .cancelled, let canonical = clipEditCanonicalSnapshot,
           let frameInput = lastFrameInput {
            clipEditTopology = nil
            clipEditCanonicalSnapshot = nil
            requiresDocumentGeometryRebuild = true
            seed(snapshot: canonical, frameInput: frameInput)
        } else if let topology = packet.clipEditTopology,
                  clipEditTopology?.id != topology.id {
            guard topology.canonicalRevision == lastCanonicalSubtitleRevision,
                  topology.snapshot.documentVersion == lastSnapshot?.documentVersion,
                  Self.hasUniqueSubtitleIDs(topology.snapshot),
                  let frameInput = lastFrameInput else {
                return .init(applied: false, generation: packet.generation,
                             elapsedMilliseconds: 0, visibleNodeCount: visibleNodeCount)
            }
            clipEditCanonicalSnapshot = clipEditCanonicalSnapshot ?? lastSnapshot
            clipEditTopology = topology
            requiresDocumentGeometryRebuild = true
            seed(snapshot: topology.snapshot, frameInput: frameInput)
        }

        let carriesOrderedFrameRanges = packet.orderedFrameRangeTopologyID != nil
            || !packet.orderedFrameRangeSegmentIDs.isEmpty
            || !packet.orderedFrameRanges.isEmpty
        if carriesOrderedFrameRanges {
            guard let topologyID = packet.orderedFrameRangeTopologyID,
                  packet.orderedFrameRangeSegmentIDs.count
                    == packet.orderedFrameRanges.count,
                  packet.orderedFrameRanges.count
                    == visibilityOrderedSegmentIDs.count,
                  topologyID == livePreviewOrderedFrameRangeTopologyID
                    || packet.orderedFrameRangeSegmentIDs
                        == visibilityOrderedSegmentIDs else {
                return SubtitleTimelineLivePresentationReceipt(
                    applied: false,
                    generation: packet.generation,
                    elapsedMilliseconds: max(
                        0,
                        ProcessInfo.processInfo.systemUptime - startedAt
                    ) * 1_000,
                    visibleNodeCount: visibleNodeCount
                )
            }
            guard !packet.replacesAllFrameRanges
                    || (
                        packet.presentationOrderRowOffsets.count
                            == visibilityOrderedSegmentIDs.count
                        && packet.presentationPrefixMaximumEndFrames.count
                            == visibilityOrderedSegmentIDs.count
                    ) else {
                return SubtitleTimelineLivePresentationReceipt(
                    applied: false,
                    generation: packet.generation,
                    elapsedMilliseconds: max(
                        0,
                        ProcessInfo.processInfo.systemUptime - startedAt
                    ) * 1_000,
                    visibleNodeCount: visibleNodeCount
                )
            }
            let needsPresentationTopologyValidation =
                packet.replacesAllFrameRanges
                && topologyID != validatedLivePreviewPresentationTopologyID
            guard !needsPresentationTopologyValidation
                    || validatesCompleteFrameReplacement(packet) else {
                return SubtitleTimelineLivePresentationReceipt(
                    applied: false,
                    generation: packet.generation,
                    elapsedMilliseconds: max(
                        0,
                        ProcessInfo.processInfo.systemUptime - startedAt
                    ) * 1_000,
                    visibleNodeCount: visibleNodeCount
                )
            }
            if needsPresentationTopologyValidation {
                validatedLivePreviewPresentationTopologyID = topologyID
            }
        }
        let continuesCompleteFrameReplacement = packet.phase == .changed
            && packet.replacesAllFrameRanges
            && livePreviewReplacesAllFrameRanges
            && packet.orderedFrameRangeTopologyID
                == livePreviewOrderedFrameRangeTopologyID
        if !continuesCompleteFrameReplacement {
            restoreCanonicalLivePreviewRanges()
        }
        if carriesOrderedFrameRanges {
            for (index, range) in packet.orderedFrameRanges.enumerated() {
                flatGeometry.updateFrameRange(
                    at: index,
                    startFrame: range.startFrame,
                    endFrame: range.endFrame
                )
            }
        } else {
            livePreviewSegmentIndices.reserveCapacity(packet.frameRanges.count)
            for (segmentID, range) in packet.frameRanges {
                guard let index = segmentIndexByID[segmentID] else { continue }
                flatGeometry.updateFrameRange(
                    at: index,
                    startFrame: range.startFrame,
                    endFrame: range.endFrame
                )
                if !continuesCompleteFrameReplacement {
                    livePreviewSegmentIndices.insert(index)
                }
            }
        }
        livePreviewReplacesAllFrameRanges = packet.phase == .changed
            && packet.replacesAllFrameRanges
        livePreviewOrderedFrameRangeTopologyID =
            livePreviewReplacesAllFrameRanges
                ? packet.orderedFrameRangeTopologyID
                : nil
        if livePreviewReplacesAllFrameRanges {
            livePreviewPresentationOrderRowOffsets =
                packet.presentationOrderRowOffsets
            livePreviewPresentationPrefixMaximumEndFrames =
                packet.presentationPrefixMaximumEndFrames
            if livePreviewSubtitleFrameRuns
                != packet.presentationSubtitleFrameRuns {
                livePreviewSubtitleFrameRuns =
                    packet.presentationSubtitleFrameRuns
                livePreviewDensityContentGeneration = packet.generation
                densityStripBandFrameSpan = 0
                densityStripBands = []
                densityStripNode?.invalidateTexture()
            }
        }
        livePreviewVisualKind = packet.visualKind
        liveActiveBoundaryEdge = packet.activeBoundaryEdge
        // Whole-subtitle movement replaces the old canonical body completely.
        // Never retain a source ghost behind its black/red/white replacement.
        liveSourceGhostFrameRanges = packet.visualKind.isWholeSegmentMove
            ? [:]
            : packet.sourceGhostFrameRanges
        liveOverwriteBoundaryFrames = packet.overwriteBoundaryFrames
        let liveInteractionSegmentID = packet.movingSegmentID
            ?? packet.selectedSegmentID
        liveSelectedSegmentID = liveInteractionSegmentID
        liveSelectedSegmentOverridesConfig = liveInteractionSegmentID != nil
        liveMergePreviewSegmentIDs = packet.mergePreviewSegmentIDs
        liveMergePreviewOverridesConfig = true
        liveSharpSegmentIDs = packet.sharpSegmentIDs
        liveDimmedSegmentIDs = packet.dimmedSegmentIDs
        liveWholeSegmentMoveReplacementSegmentIDs =
            packet.visualKind.isWholeSegmentMove
            ? packet.wholeSegmentMoveReplacementSegmentIDs.union(
                SubtitleWholeSegmentMoveVisualPolicy.replacementSegmentIDs(
                    visualKind: packet.visualKind,
                    previewSegmentIDs: Set(
                        packet.frameRanges.keys
                    ),
                    sharpSegmentIDs: packet.sharpSegmentIDs,
                    dimmedSegmentIDs: packet.dimmedSegmentIDs
                )
            )
            : []
        lastLivePresentationGeneration = packet.generation
        renderCurrentGeometryIfNeeded()
        let renderElapsedMilliseconds = max(
            0,
            ProcessInfo.processInfo.systemUptime - startedAt
        ) * 1_000
        recordWholeSegmentMoveLayerAuditIfNeeded(
            packet: packet,
            applyElapsedMilliseconds: renderElapsedMilliseconds
        )
        let callbackElapsedMilliseconds = max(
            0,
            ProcessInfo.processInfo.systemUptime - startedAt
        ) * 1_000
        if packet.phase == .cancelled {
            AutomationLogger.shared.log(
                "subtitle_segment_live_restore_applied",
                fields: [
                    "generation": .string(String(packet.generation)),
                    "explicit_range_count": .int(packet.frameRanges.count),
                    "selected_segment_id": .string(
                        packet.selectedSegmentID?.uuidString ?? ""
                    ),
                    "source_ghost_count": .int(
                        packet.sourceGhostFrameRanges.count
                    ),
                    "overwrite_boundary_count": .int(
                        packet.overwriteBoundaryFrames.count
                    ),
                    "merge_preview_count": .int(
                        packet.mergePreviewSegmentIDs.count
                    ),
                    "visible_node_count": .int(visibleNodeCount),
                    "apply_elapsed_ms": .double(callbackElapsedMilliseconds),
                    "frame_budget_ms": .double(
                        InteractionFrameBudgetPolicy.budgetMilliseconds()
                    ),
                    "status": .string(
                        callbackElapsedMilliseconds
                            <= InteractionFrameBudgetPolicy
                            .budgetMilliseconds()
                            ? "pass"
                            : "fail"
                    )
                ]
            )
        }
        if packet.phase != .changed {
            wholeMoveLayerAuditSampleCount = 0
            lastWholeMoveLayerAuditReplacementIDs = []
            lastWholeMoveLayerAuditCheapAnomaly = false
        }
        let completedCallbackElapsedMilliseconds = max(
            0,
            ProcessInfo.processInfo.systemUptime - startedAt
        ) * 1_000
        return SubtitleTimelineLivePresentationReceipt(
            applied: true,
            generation: packet.generation,
            elapsedMilliseconds: completedCallbackElapsedMilliseconds,
            visibleNodeCount: visibleNodeCount
        )
    }

    private func validatesCompleteFrameReplacement(
        _ packet: SubtitleTimelineLivePresentationPacket
    ) -> Bool {
        let count = visibilityOrderedSegmentIDs.count
        guard packet.presentationOrderRowOffsets.count == count else {
            return false
        }
        guard packet.presentationPrefixMaximumEndFrames.count == count else {
            return false
        }
        if livePreviewOrderValidationMarks.count != count {
            livePreviewOrderValidationMarks = Array(repeating: 0, count: count)
            livePreviewOrderValidationGeneration = 0
        }
        livePreviewOrderValidationGeneration &+= 1
        if livePreviewOrderValidationGeneration == 0 {
            livePreviewOrderValidationMarks = Array(repeating: 0, count: count)
            livePreviewOrderValidationGeneration = 1
        }
        let validationGeneration = livePreviewOrderValidationGeneration
        var previousStartFrame: Int?
        var prefixMaximumEndFrame = Int.min
        for (position, rowOffset) in
            packet.presentationOrderRowOffsets.enumerated() {
            guard rowOffset >= 0,
                  rowOffset < count,
                  livePreviewOrderValidationMarks[rowOffset]
                    != validationGeneration else {
                return false
            }
            livePreviewOrderValidationMarks[rowOffset] = validationGeneration
            let range = packet.orderedFrameRanges[rowOffset]
            let startFrame = min(range.startFrame, range.endFrame)
            if let previousStartFrame,
               startFrame < previousStartFrame {
                return false
            }
            previousStartFrame = startFrame
            prefixMaximumEndFrame = max(
                prefixMaximumEndFrame,
                max(range.startFrame, range.endFrame)
            )
            guard packet.presentationPrefixMaximumEndFrames[position]
                    == prefixMaximumEndFrame else {
                return false
            }
        }
        var previousRun: ClosedRange<Int>?
        for run in packet.presentationSubtitleFrameRuns {
            if let previousRun,
               run.lowerBound <= previousRun.upperBound {
                return false
            }
            previousRun = run
        }
        return true
    }

    private func restoreCanonicalLivePreviewRanges() {
        if livePreviewReplacesAllFrameRanges {
            for (index, segment) in visibilityOrderedSegments.enumerated() {
                flatGeometry.updateFrameRange(
                    at: index,
                    startFrame: segment.startFrame,
                    endFrame: segment.endFrame
                )
                #if DEBUG
                canonicalLivePreviewRestoreWriteCountForTesting += 1
                #endif
            }
        } else {
            for index in livePreviewSegmentIndices
            where visibilityOrderedSegments.indices.contains(index) {
                let segment = visibilityOrderedSegments[index]
                flatGeometry.updateFrameRange(
                    at: index,
                    startFrame: segment.startFrame,
                    endFrame: segment.endFrame
                )
                #if DEBUG
                canonicalLivePreviewRestoreWriteCountForTesting += 1
                #endif
            }
        }
        livePreviewSegmentIndices.removeAll(keepingCapacity: true)
        livePreviewReplacesAllFrameRanges = false
        livePreviewOrderedFrameRangeTopologyID = nil
        livePreviewPresentationOrderRowOffsets = []
        livePreviewPresentationPrefixMaximumEndFrames = []
        livePreviewSubtitleFrameRuns = []
        livePreviewDensityContentGeneration = 0
        validatedLivePreviewPresentationTopologyID = nil
        densityStripBandFrameSpan = 0
        densityStripBands = []
        densityStripNode?.invalidateTexture()
        livePreviewVisualKind = .none
        liveActiveBoundaryEdge = nil
        liveSourceGhostFrameRanges = [:]
        liveOverwriteBoundaryFrames = []
        liveSharpSegmentIDs = []
        liveDimmedSegmentIDs = []
        liveWholeSegmentMoveReplacementSegmentIDs = []
    }

    private func recordWholeSegmentMoveLayerAuditIfNeeded(
        packet: SubtitleTimelineLivePresentationPacket,
        applyElapsedMilliseconds: Double
    ) {
        guard packet.visualKind.isWholeSegmentMove else { return }
        wholeMoveLayerAuditSampleCount += 1
        let replacementIDs = liveWholeSegmentMoveReplacementSegmentIDs
        let replacementIDsChanged = replacementIDs
            != lastWholeMoveLayerAuditReplacementIDs
        let overBudget = applyElapsedMilliseconds
            > InteractionFrameBudgetPolicy.budgetMilliseconds()
        let cheapAnomaly = !packet.sourceGhostFrameRanges.isEmpty
            || replacementIDs.isEmpty
            || overBudget
        let cheapAnomalyChanged =
            cheapAnomaly != lastWholeMoveLayerAuditCheapAnomaly
        let isPeriodicSample = wholeMoveLayerAuditSampleCount == 1
            || wholeMoveLayerAuditSampleCount.isMultiple(of: 32)
        let shouldRecord = replacementIDsChanged
            || isPeriodicSample
            || cheapAnomalyChanged
            || packet.phase != .changed
        lastWholeMoveLayerAuditCheapAnomaly = cheapAnomaly
        guard shouldRecord else {
            return
        }
        let diagnosticStartedAt = ProcessInfo.processInfo.systemUptime
        let packetMismatchIDs = replacementIDs.symmetricDifference(
            packet.wholeSegmentMoveReplacementSegmentIDs
        )
        var missingIndexIDs: Set<UUID> = []
        var missingNodeIDs: Set<UUID> = []
        var visibleReplacementIDs: Set<UUID> = []
        var visibleCanonicalOutlineIDs: Set<UUID> = []
        var visibleNonExclusiveStyleIDs: Set<UUID> = []
        var uncontainedTextLineIDs: Set<UUID> = []
        var uncontainedTextLineCount = 0
        var otherTextLineIDs: Set<UUID> = []
        var moveTextLineTotal = 0
        var otherTextLineTotal = 0
        var canonicalRanges: [UUID: SubtitleBoundaryFrameRange] = [:]
        var presentedRanges: [UUID: SubtitleBoundaryFrameRange] = [:]
        var layerStates: [String] = []
        layerStates.reserveCapacity(min(32, replacementIDs.count))

        for segmentID in replacementIDs {
            guard let index = segmentIndexByID[segmentID],
                  visibilityOrderedSegments.indices.contains(index) else {
                missingIndexIDs.insert(segmentID)
                continue
            }
            let segment = visibilityOrderedSegments[index]
            canonicalRanges[segmentID] = SubtitleBoundaryFrameRange(
                startFrame: segment.startFrame,
                endFrame: segment.endFrame
            )
            presentedRanges[segmentID] = SubtitleBoundaryFrameRange(
                startFrame: flatGeometry.startFrame(at: index),
                endFrame: flatGeometry.endFrame(at: index)
            )
            guard let node = nodesBySegmentID[segmentID] else {
                if flatGeometry.geometry(
                    at: index,
                    projection: TimelineSegmentVectorSurfacePlan.projection(
                        totalFrames: lastSnapshot?.totalFrames ?? 1,
                        contentWidth: lastFrameInput?.contentWidth ?? 1,
                        viewportWidth: lastFrameInput?.viewportWidth ?? 1,
                        projectFrame: lastFrameInput?.playheadFrame ?? 0,
                        topY: config?.topY ?? 0,
                        height: config?.height ?? 1,
                        sharedContentOffsetX:
                            lastFrameInput?.contentOffsetX
                    )
                ).isVisible {
                    missingNodeIDs.insert(segmentID)
                }
                continue
            }
            let state = node.wholeMoveLayerDiagnosticState
            guard state.isVisible else { continue }
            visibleReplacementIDs.insert(segmentID)
            let usesDirectMovingStyle =
                SubtitleWholeSegmentMoveVisualPolicy
                .usesDirectMovingStyle(
                    segmentID: segmentID,
                    selectedSegmentID: packet.movingSegmentID,
                    visualKind: packet.visualKind,
                    replacementSegmentIDs: replacementIDs
                )
            if usesDirectMovingStyle {
                if state.hasVisibleCanonicalOutline {
                    visibleCanonicalOutlineIDs.insert(segmentID)
                }
                if !state.hasExclusiveReplacementStyle {
                    visibleNonExclusiveStyleIDs.insert(segmentID)
                }
                if state.hasUncontainedTextLine {
                    uncontainedTextLineIDs.insert(segmentID)
                    uncontainedTextLineCount += state.uncontainedTextLineCount
                }
                moveTextLineTotal += state.moveTextLineCount
                otherTextLineTotal += state.otherTextLineCount
                if state.hasNonMoveReplacementTextLine {
                    otherTextLineIDs.insert(segmentID)
                }
            }
            if layerStates.count < 32 {
                layerStates.append(
                    "\(segmentID.uuidString):\(state.compactValue)"
                )
            }
        }

        let hostIsVisible = window != nil
            && superview != nil
            && !isHidden
            && alpha > 0.001
        let sourceGhostVisible = !sourceGhostLayer.isHidden
            && sourceGhostLayer.path != nil
        let hasAnomaly = !packetMismatchIDs.isEmpty
            || !missingIndexIDs.isEmpty
            || !missingNodeIDs.isEmpty
            || !visibleCanonicalOutlineIDs.isEmpty
            || !visibleNonExclusiveStyleIDs.isEmpty
            || !uncontainedTextLineIDs.isEmpty
            || !otherTextLineIDs.isEmpty
            || sourceGhostVisible
            || !packet.sourceGhostFrameRanges.isEmpty
            || replacementIDs.isEmpty
            || overBudget
        lastWholeMoveLayerAuditReplacementIDs = replacementIDs
        let diagnosticPrepareElapsedMilliseconds = max(
            0,
            ProcessInfo.processInfo.systemUptime - diagnosticStartedAt
        ) * 1_000

        AutomationLogger.shared.log(
            hasAnomaly
                ? "subtitle_whole_move_retained_layer_audit_anomaly"
                : "subtitle_whole_move_retained_layer_audit",
            fields: [
                "surface_id": .string(subtitlePresentationDiagnosticID),
                "generation": .string(String(packet.generation)),
                "surface_sample_index": .int(
                    wholeMoveLayerAuditSampleCount
                ),
                "phase": .string(packet.phase.rawValue),
                "visual_kind": .string(packet.visualKind.rawValue),
                "selected_segment_id": .string(
                    packet.selectedSegmentID?.uuidString ?? ""
                ),
                "moving_segment_id": .string(
                    packet.movingSegmentID?.uuidString ?? ""
                ),
                "snapshot_document_version": .string(
                    String(lastSnapshot?.documentVersion ?? 0)
                ),
                "replacement_segment_count": .int(replacementIDs.count),
                "replacement_segment_ids": .string(
                    AutomationLogger.sortedIDList(replacementIDs)
                ),
                "packet_surface_replacement_mismatch_ids": .string(
                    AutomationLogger.sortedIDList(packetMismatchIDs)
                ),
                "packet_frame_ranges": .string(
                    AutomationLogger.sortedFrameRangeMap(packet.frameRanges)
                ),
                "canonical_frame_ranges": .string(
                    AutomationLogger.sortedFrameRangeMap(canonicalRanges)
                ),
                "presented_frame_ranges": .string(
                    AutomationLogger.sortedFrameRangeMap(presentedRanges)
                ),
                "missing_segment_index_ids": .string(
                    AutomationLogger.sortedIDList(missingIndexIDs)
                ),
                "missing_materialized_node_ids": .string(
                    AutomationLogger.sortedIDList(missingNodeIDs)
                ),
                "visible_replacement_ids": .string(
                    AutomationLogger.sortedIDList(visibleReplacementIDs)
                ),
                "visible_canonical_outline_ids": .string(
                    AutomationLogger.sortedIDList(
                        visibleCanonicalOutlineIDs
                    )
                ),
                "visible_nonexclusive_style_ids": .string(
                    AutomationLogger.sortedIDList(
                        visibleNonExclusiveStyleIDs
                    )
                ),
                // Frozen wrapped lines presented at a live width they were not
                // wrapped for. Non-zero means a replacement can paint text
                // outside its own block.
                "text_layer_exceeds_bounds": .int(uncontainedTextLineCount),
                "text_layer_exceeds_bounds_ids": .string(
                    AutomationLogger.sortedIDList(uncontainedTextLineIDs)
                ),
                // Per-line paint accounting for the replacement set. Zero
                // `line_paint_other` with the owner still seeing a wrong line
                // means the retained node is NOT the painter and a surface
                // above it owns those pixels; non-zero convicts this node and
                // `visible_layer_states` names the exact line and colour.
                "line_paint_move": .int(moveTextLineTotal),
                "line_paint_other": .int(otherTextLineTotal),
                "line_paint_other_ids": .string(
                    AutomationLogger.sortedIDList(otherTextLineIDs)
                ),
                "visible_layer_states": .string(
                    layerStates.sorted().joined(separator: ",")
                ),
                "source_ghost_layer_visible": .bool(sourceGhostVisible),
                "source_ghost_packet_count": .int(
                    packet.sourceGhostFrameRanges.count
                ),
                "active_diamond_segment_id": .string(
                    activeDiamondSegmentID?.uuidString ?? ""
                ),
                "active_diamond_count": .int(activeDiamondCount),
                "visible_node_count": .int(visibleNodeCount),
                "materialized_node_count": .int(nodesBySegmentID.count),
                "uses_density_strip": .bool(usesDensityStrip),
                "host_window_present": .bool(window != nil),
                "host_superview_present": .bool(superview != nil),
                "host_visible": .bool(hostIsVisible),
                "host_hidden": .bool(isHidden),
                "host_alpha": .double(Double(alpha)),
                "host_frame": .string(
                    String(
                        format: "%.1f/%.1f/%.1f/%.1f",
                        frame.minX,
                        frame.minY,
                        frame.width,
                        frame.height
                    )
                ),
                "host_bounds": .string(
                    String(
                        format: "%.1f/%.1f/%.1f/%.1f",
                        bounds.minX,
                        bounds.minY,
                        bounds.width,
                        bounds.height
                    )
                ),
                "packet_age_ms": .double(
                    max(
                        0,
                        ProcessInfo.processInfo.systemUptime
                            - packet.createdUptime
                    ) * 1_000
                ),
                "pre_audit_apply_elapsed_ms": .double(
                    applyElapsedMilliseconds
                ),
                "diagnostic_prepare_elapsed_ms": .double(
                    diagnosticPrepareElapsedMilliseconds
                ),
                "frame_budget_ms": .double(
                    InteractionFrameBudgetPolicy.budgetMilliseconds()
                ),
                "status": .string(hasAnomaly ? "anomaly" : "sampled")
            ]
        )
    }

    func applyCommittedSubtitlePresentation(
        _ packet: SubtitleTimelineCommittedPresentationPacket
    ) -> SubtitleTimelineCommittedPresentationReceipt {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let previousRevision = lastCanonicalSubtitleRevision
        let previousSnapshot = lastSnapshot
        let targetSnapshot = packet.effectiveTimelineLaneSnapshot
        let targetCommittedRevision = packet.effectiveTimelineLaneRevision
        guard Self.hasUniqueSubtitleIDs(targetSnapshot) else {
            recordRejectedDuplicateSnapshotIfNeeded(
                snapshot: targetSnapshot,
                source: .committedPacket
            )
            return SubtitleTimelineCommittedPresentationReceipt(
                applied: false,
                revision: packet.revision,
                elapsedMilliseconds: max(
                    0,
                    ProcessInfo.processInfo.systemUptime - startedAt
                ) * 1_000,
                visibleNodeCount: visibleNodeCount
            )
        }
        guard packet.revision >= lastCanonicalSubtitleRevision,
              let frameInput = lastFrameInput else {
            return SubtitleTimelineCommittedPresentationReceipt(
                applied: false,
                revision: packet.revision,
                elapsedMilliseconds: max(
                    0,
                    ProcessInfo.processInfo.systemUptime - startedAt
                ) * 1_000,
                visibleNodeCount: visibleNodeCount
            )
        }

        // The terminal live preview is already the newest visible truth. Never
        // restore the previous canonical ranges during the live -> committed
        // handoff; adopting the new snapshot below either rebuilds the exact
        // canonical columns or confirms the same terminal geometry in place.
        if clipEditTopology != nil {
            clipEditTopology = nil
            clipEditCanonicalSnapshot = nil
            requiresDocumentGeometryRebuild = true
        }
        livePreviewSegmentIndices.removeAll(keepingCapacity: true)
        livePreviewReplacesAllFrameRanges = false
        livePreviewOrderedFrameRangeTopologyID = nil
        livePreviewPresentationOrderRowOffsets = []
        livePreviewPresentationPrefixMaximumEndFrames = []
        livePreviewSubtitleFrameRuns = []
        livePreviewDensityContentGeneration = 0
        validatedLivePreviewPresentationTopologyID = nil
        densityStripBandFrameSpan = 0
        densityStripBands = []
        densityStripNode?.invalidateTexture()
        livePreviewVisualKind = .none
        liveActiveBoundaryEdge = nil
        liveSourceGhostFrameRanges = [:]
        liveOverwriteBoundaryFrames = []
        liveSelectedSegmentID = packet.selectedSegmentID
        liveSelectedSegmentOverridesConfig = packet.selectedSegmentID != nil
        liveMergePreviewSegmentIDs = []
        liveMergePreviewOverridesConfig = false
        liveSharpSegmentIDs = []
        liveDimmedSegmentIDs = []
        liveWholeSegmentMoveReplacementSegmentIDs = []
        lastCommittedSubtitleSnapshot = targetSnapshot
        lastCommittedMutationID = packet.mutationID
        committedSnapshotNeedsSwiftUIReconciliation = true
        lastStaleSnapshotDiagnosticKey = nil
        let presentationSnapshot: TimelineSnapshot
        if subtitleBlocksPresented {
            presentationSnapshot = targetSnapshot
        } else {
            presentationSnapshot = TimelineSnapshot(
                documentVersion: targetSnapshot.documentVersion,
                totalFrames: targetSnapshot.totalFrames,
                fps: targetSnapshot.fps,
                segments: [],
                clips: targetSnapshot.clips
            )
        }
        let usedBoundedDocumentReplacement = packet.drawnSnapshot == nil
            ? (packet.presentationReplacementRange.map {
                applyBoundedCommittedDocumentReplacement(
                    snapshot: presentationSnapshot,
                    beforeRange: $0
                )
            } ?? false)
            : false
        isApplyingCommittedSubtitlePresentation = true
        applyFrame(
            snapshot: presentationSnapshot,
            frameInput: frameInput,
            committedSubtitleRevision: targetCommittedRevision,
            canonicalSubtitleRevision: packet.revision,
            isTransientSubtitlePresentation: false,
            source: .committedPacket
        )
        isApplyingCommittedSubtitlePresentation = false
        let elapsedMilliseconds = max(
            0,
            ProcessInfo.processInfo.systemUptime - startedAt
        ) * 1_000
        let canonicalGeometryMatches = subtitleBlocksPresented
            ? surfaceGeometryMatches(snapshot: targetSnapshot)
            : visibleNodeCount == 0 && visibilityOrderedSegments.isEmpty
        let applied = lastCommittedSubtitleRevision == targetCommittedRevision
            && lastCanonicalSubtitleRevision == packet.revision
            && lastSnapshot?.documentVersion == targetSnapshot.documentVersion
            && canonicalGeometryMatches
        let previousSnapshotForDiagnostic = previousSnapshot ?? .empty
        let mutationID = packet.mutationID
        let mutationKind = packet.mutationKind
        let revision = packet.revision
        let selectedSegmentID = packet.selectedSegmentID
        let snapshot = targetSnapshot
        let previousSnapshotDocumentVersion = previousSnapshot.map {
            String($0.documentVersion)
        } ?? "missing"
        let diagnosticVisibleNodeCount = visibleNodeCount
        let diagnosticFixedTextNodeCount = fixedTextNodeCount
        let diagnosticFixedArrowNodeCount = fixedArrowNodeCount
        let diagnosticFixedDiamondNodeCount = fixedDiamondNodeCount
        let diagnosticSubtitleBlocksPresented = subtitleBlocksPresented
        let diagnosticUsedBoundedDocumentReplacement =
            usedBoundedDocumentReplacement
        let packetAgeMilliseconds = max(
            0,
            ProcessInfo.processInfo.systemUptime - packet.createdUptime
        ) * 1_000
        Task.detached(priority: .utility) {
            let changed = Self.subtitleSnapshotDifference(
                incoming: previousSnapshotForDiagnostic,
                canonical: snapshot
            )
            AutomationLogger.shared.log(
                "subtitle_segment_surface_commit_applied",
                fields: [
                    "mutation_id": .string(mutationID),
                    "mutation_kind": .string(mutationKind),
                    "subtitles_revision": .int(revision),
                    "selected_segment_id": .string(
                        selectedSegmentID?.uuidString ?? ""
                    ),
                    "previous_subtitles_revision": .int(previousRevision),
                    "snapshot_document_version": .string(
                        String(snapshot.documentVersion)
                    ),
                    "previous_snapshot_document_version": .string(
                        previousSnapshotDocumentVersion
                    ),
                    "timeline_segment_count": .int(snapshot.segments.count),
                    "changed_segment_count": .int(changed.mismatchCount),
                    "changed_segment_ids": .string(
                        changed.mismatchIDs.prefix(8)
                            .map(\.uuidString)
                            .joined(separator: ",")
                    ),
                    "first_previous_range": .string(
                        Self.rangeDiagnosticValue(changed.firstIncomingRange)
                    ),
                    "first_committed_range": .string(
                        Self.rangeDiagnosticValue(changed.firstCanonicalRange)
                    ),
                    "visible_node_count": .int(diagnosticVisibleNodeCount),
                    "fixed_text_node_count": .int(diagnosticFixedTextNodeCount),
                    "fixed_arrow_node_count": .int(diagnosticFixedArrowNodeCount),
                    "fixed_diamond_node_count": .int(diagnosticFixedDiamondNodeCount),
                    "subtitle_blocks_presented": .bool(
                        diagnosticSubtitleBlocksPresented
                    ),
                    "bounded_document_replacement": .bool(
                        diagnosticUsedBoundedDocumentReplacement
                    ),
                    "canonical_geometry_matches":
                        .bool(canonicalGeometryMatches),
                    "surface_apply_ms": .double(elapsedMilliseconds),
                    "packet_age_ms": .double(packetAgeMilliseconds),
                    "publication_phase": .string(
                        "post_commit_utility_diagnostic"
                    ),
                    "presentation_source": .string("committed_packet"),
                    "applied_synchronously": .bool(applied),
                    "status": .string(applied ? "presented" : "rejected")
                ]
            )
        }
        return SubtitleTimelineCommittedPresentationReceipt(
            applied: applied,
            revision: packet.revision,
            elapsedMilliseconds: elapsedMilliseconds,
            visibleNodeCount: visibleNodeCount
        )
    }

    private func surfaceGeometryMatches(snapshot: TimelineSnapshot) -> Bool {
        lastSnapshot?.documentVersion == snapshot.documentVersion
            && visibilityOrderedSegments.count == snapshot.segments.count
            && segmentIndexByID.count == snapshot.segments.count
            && flatGeometry.describes(
                segmentCount: snapshot.segments.count,
                documentVersion: snapshot.documentVersion
            )
    }

    var timelinePinchGeometrySurfaceRole: String {
        "subtitle_segment_vector_geometry"
    }

    var timelinePinchVisibleNodeCount: Int {
        visibleNodeCount
    }

    var timelinePinchFixedTextNodeCount: Int {
        fixedTextNodeCount
    }

    var timelinePinchFixedArrowNodeCount: Int {
        fixedArrowNodeCount
    }

    var timelinePinchGeometryProjectFrame: Int {
        activeProjectFrame
    }

    var timelinePinchGeometryScaleX: CGFloat {
        activeScaleX
    }

    func beginTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        if !isPinchActive {
            activeBaseContentWidth = lastFrameInput?.contentWidth
        }
        isPinchActive = true
        isCommitMaterializationPending = false
        // The first projection of a gesture still carries the settled widths,
        // so re-resolving lines here reproduces exactly the wrap the settled
        // page was showing one frame earlier. Nothing re-wraps after this until
        // the gesture commits.
        textLayoutGeneration &+= 1
        applyTimelinePinchGeometry(
            scaleX: scaleX,
            projectFrame: projectFrame
        )
    }

    func applyTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        activeScaleX =
            TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        activeProjectFrame = max(0, projectFrame)
        renderCurrentGeometryIfNeeded()
    }

    func finishTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        // Commit width is now final, so the last frames this scene presents
        // before the SwiftUI page re-materializes already carry the settled
        // wrap. The handoff changes ownership, not layout.
        textLayoutGeneration &+= 1
        applyTimelinePinchGeometry(
            scaleX: scaleX,
            projectFrame: projectFrame
        )
        isCommitMaterializationPending = true
    }

    func resetTimelinePinchGeometry() {
        isPinchActive = false
        isCommitMaterializationPending = false
        activeScaleX = 1
        activeProjectFrame = -1
        activeBaseContentWidth = nil
        // Release never clears or changes the resident segment scene. The same
        // vector fill, text, highlight and arrow pixels remain visible after
        // the transparent SwiftUI interaction page returns.
        renderCurrentGeometryIfNeeded()
    }

    /// Whether this retained scene owns the subtitle lane's base pixels.
    ///
    /// The scene presents persistently. It owns vector fills and CATextLayer
    /// glyphs, current-frame highlight and fixed-size arrows at rest, during
    /// playback/drag and during pinch. The SwiftUI page above it keeps
    /// transparent interaction targets plus editing chrome; its raster base is
    /// mutually exclusive and exists only when this feature is disabled.
    ///
    /// Keeping arrows vector-owned outside pinch prevents the release-time
    /// all-arrows-to-current-arrow swap without doubling hit-tested pixels.
    /// Build 673 device evidence showed the reason to keep this scene alive:
    /// its pinch-time glyphs were crisp, while the settled c116 -> c119 -> Canvas
    /// bitmap chain remained blurred after a render-quality rebuild.
    private var ownsPresentation: Bool {
        #if DEBUG
        if Self.presentsOutsideOwnershipForTesting { return true }
        #endif
        // Single definition shared with the SwiftUI page, so "the vector scene
        // presents" and "the SwiftUI page is hidden" can never drift apart again
        // and leave the lane with no owner (the 664 blank-lane regression).
        return SubtitleLaneBasePresentationOwnerPolicy.vectorScenePresents(
            vectorSceneEnabled:
                TimelineSegmentSurfaceLayerPolicy.isEnabled,
            isPinchActive: isPinchActive,
            isCommitMaterializationPending: isCommitMaterializationPending
        )
    }

    private func renderCurrentGeometryIfNeeded() {
        guard let lastSnapshot,
              let lastFrameInput else {
            return
        }
        guard ownsPresentation else {
            // Nodes stay resident and prepared, so the next pinch begin still
            // projects them without allocating inside the gesture.
            //
            // IMPORTANT!! Count the skip. The 664 A/B was unreadable precisely
            // because this branch is silent: zero rows could mean "the strip
            // never activated" or "this surface never ran at all". The counter
            // is flushed into the next emitted decision row, so the next device
            // run distinguishes them without paying a log write per input.
            densityStripOwnershipSuppressedCount &+= 1
            emitDensityStripOwnershipSuppressionIfNeeded(
                frameInput: lastFrameInput
            )
            if visibleNodeCount > 0 || densityStripNode?.isPresented == true {
                hideAllNodes()
            }
            return
        }
        render(
            snapshot: lastSnapshot,
            frameInput: lastFrameInput,
            scaleX: isPinchActive ? activeScaleX : 1,
            projectFrame: isPinchActive && activeProjectFrame >= 0
                ? activeProjectFrame
                : lastFrameInput.playheadFrame
        )
    }

    private func render(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput,
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        let beginUptime = CACurrentMediaTime()
        // 658 measured 636 visible subtitle nodes at 2.59–2.95 ms per pass on a
        // 730-subtitle document. `timeline_vector_surface_budget` already tracks
        // the per-pass cost; this scope lets the main-run-loop pass attribute a
        // stall to the projection instead of `unattributed`.
        MainActorStallProbe.shared.beginScope("subtitle_segment_vector_render")
        defer { MainActorStallProbe.shared.endScope("subtitle_segment_vector_render") }
        guard let config,
              snapshot.totalFrames > 0,
              !snapshot.segments.isEmpty else {
            hideAllNodes()
            return
        }
        let contentWidth = max(
            frameInput.viewportWidth,
            (activeBaseContentWidth ?? frameInput.contentWidth)
                * TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        )
        let projection = TimelineSegmentVectorSurfacePlan.projection(
            totalFrames: snapshot.totalFrames,
            contentWidth: contentWidth,
            viewportWidth: frameInput.viewportWidth,
            projectFrame: projectFrame,
            topY: config.topY,
            height: config.height,
            // Outside pinch, consume the exact published translation used by
            // the retained SwiftUI interaction page above this vector base.
            // Pinch instead derives the scaled fixed-center anchor from the
            // coordinator's one shared project frame.
            sharedContentOffsetX:
                isPinchActive ? nil : frameInput.contentOffsetX,
            trimClock: frameInput.trimClock
        )
        var visibleIndex = 0
        var visibleTextCount = 0
        var visibleArrowCount = 0
        var visibleDiamondCount = 0
        visibilityGeneration &+= 1
        nextVisibleNodes.removeAll(keepingCapacity: true)
        let ownsTransaction = !TimelinePinchSurfaceCoordinator.shared
            .isApplyingCoordinatedLayerTransaction
        if ownsTransaction {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        // Fail-closed: the columns are consumed by index, so a buffer that does
        // not describe the current ordering is REBUILT here rather than trusted.
        // After this line `flatGeometry` and `visibilityOrderedSegments` share
        // one index space by construction, so the loop below can never present
        // a mismatched or missing subtitle.
        if !flatGeometry.describes(
            segmentCount: visibilityOrderedSegments.count,
            documentVersion: snapshot.documentVersion
        ) || visibilityOrderedSegmentIDs.count
            != visibilityOrderedSegments.count {
            rebuildDocumentGeometryColumns(snapshot: snapshot)
        }
        let usesLivePresentationOrder = livePreviewReplacesAllFrameRanges
            && livePreviewPresentationOrderRowOffsets.count
                == visibilityOrderedSegments.count
        // Under a clip permutation this range is expressed in transient
        // presentation positions. At rest it remains canonical row indices.
        var candidateRange = usesLivePresentationOrder
            ? flatGeometry.visiblePresentationPositionRange(
                rowOffsets: livePreviewPresentationOrderRowOffsets,
                prefixMaximumEndFrames:
                    livePreviewPresentationPrefixMaximumEndFrames,
                frameRange: projection.visibleFrameRange
            )
            : TimelineSegmentVectorSurfacePlan.visibleSegmentIndexRange(
                segments: visibilityOrderedSegments,
                frameRange: projection.visibleFrameRange
            )
        // A whole-segment move can carry an originally off-window segment into
        // view. The visibility binary search is intentionally canonical, so
        // widen its index span by the O(changed) preview indices instead of
        // rebuilding/sorting the document on every input.
        if !usesLivePresentationOrder,
           let liveMinimum = livePreviewSegmentIndices.min(),
           let liveMaximum = livePreviewSegmentIndices.max() {
            if let existingRange = candidateRange {
                candidateRange = (
                    min(existingRange.lowerBound, liveMinimum)
                        ... max(existingRange.upperBound, liveMaximum)
                )
            } else {
                candidateRange = liveMinimum...liveMaximum
            }
        }
        let legibleBlockWidth = SubtitleSegmentArrowVisibilityPolicy
            .minimumSegmentWidthForArrows(
                arrowWidth: config.arrowWidth,
                arrowInteriorInset: config.arrowInset
            )
        let densityStripVisibleCandidateCount = candidateRange?.count ?? 0
        let stripDecision = SubtitleDensityStripActivationPolicy.resolve(
            visibleNodeCount: densityStripVisibleCandidateCount,
            viewportWidth: frameInput.viewportWidth,
            contentWidth: contentWidth,
            legibleBlockWidth: legibleBlockWidth,
            wasActive: usesDensityStrip
        )
        usesDensityStrip = stripDecision.usesDensityStrip
        let liveWholeSegmentMoveReplacementSegmentIDs =
            self.liveWholeSegmentMoveReplacementSegmentIDs
        // The density texture already owns every canonical subtitle pixel. Its
        // retained block pass therefore needs only subtitles intersecting the
        // exact playhead frame, unless a live preview also needs replacement
        // blocks. Keep the full visible count above for the density decision,
        // then narrow the presentation pass with the existing allocation-free
        // binary search. A 1,000-cue fit-to-view scrub is O(log n + overlaps),
        // not a scan of the entire document on every input sample.
        if usesDensityStrip,
           livePreviewSegmentIndices.isEmpty,
           liveWholeSegmentMoveReplacementSegmentIDs.isEmpty {
            candidateRange = usesLivePresentationOrder
                ? flatGeometry.visiblePresentationPositionRange(
                    rowOffsets: livePreviewPresentationOrderRowOffsets,
                    prefixMaximumEndFrames:
                        livePreviewPresentationPrefixMaximumEndFrames,
                    frameRange: projectFrame...projectFrame
                )
                : TimelineSegmentVectorSurfacePlan.visibleSegmentIndexRange(
                    segments: visibilityOrderedSegments,
                    frameRange: projectFrame...projectFrame
                )
        }
        if usesLivePresentationOrder {
            flatGeometry.project(
                rowOffsets: livePreviewPresentationOrderRowOffsets,
                positions: candidateRange,
                using: projection
            )
        } else {
            flatGeometry.project(indices: candidateRange, using: projection)
        }
        applyDensityStrip(
            isActive: usesDensityStrip,
            snapshot: snapshot,
            projection: projection,
            contentWidth: contentWidth,
            config: config
        )
        emitDensityStripDecisionIfNeeded(
            decision: stripDecision,
            viewportWidth: frameInput.viewportWidth,
            contentWidth: contentWidth,
            legibleBlockWidth: legibleBlockWidth,
            documentSegmentCount: visibilityOrderedSegments.count
        )
        let effectiveMergePreviewSegmentIDs =
            liveMergePreviewOverridesConfig
            ? liveMergePreviewSegmentIDs
            : config.mergePreviewSegmentIDs
        let effectiveSelectedSegmentID: UUID? =
            if liveSelectedSegmentOverridesConfig {
                liveSelectedSegmentID
            } else if visualTransactionOverridesConfig {
                visualTransactionSelectedSegmentID
            } else {
                config.selectedSegmentID
            }
        applyLiveInteractionOverlays(
            projection: projection,
            config: config,
            selectedSegmentID: effectiveSelectedSegmentID
        )
        if let candidateRange {
            for candidatePosition in candidateRange {
                let index = usesLivePresentationOrder
                    ? livePreviewPresentationOrderRowOffsets[candidatePosition]
                    : candidatePosition
                let previousIndex: Int? = if usesLivePresentationOrder {
                    candidatePosition > 0
                        ? livePreviewPresentationOrderRowOffsets[
                            candidatePosition - 1
                        ]
                        : nil
                } else {
                    index > 0 ? index - 1 : nil
                }
                let nextIndex: Int? = if usesLivePresentationOrder {
                    candidatePosition + 1
                        < livePreviewPresentationOrderRowOffsets.count
                        ? livePreviewPresentationOrderRowOffsets[
                            candidatePosition + 1
                        ]
                        : nil
                } else {
                    index + 1 < visibilityOrderedSegments.count
                        ? index + 1
                        : nil
                }
                // IMPORTANT!! The scan reads the POD columns only. Loading
                // `visibilityOrderedSegments[index]` here would retain/release a
                // `UUID` and a `String` for every candidate — 640 of them at the
                // low-zoom density the strip exists for — to answer two integer
                // questions. The `Segment` is loaded once, below, and only for a
                // node that is actually presented.
                let isHighlighted =
                    TimelineVectorSurfaceHighlightPolicy.contains(
                        projectFrame: projectFrame,
                        startFrame: flatGeometry.startFrame(at: index),
                        endFrame: flatGeometry.endFrame(at: index),
                        totalFrames: snapshot.totalFrames
                    )
                let segmentID = visibilityOrderedSegmentIDs[index]
                let isLiveWholeSegmentMoveReplacement =
                    liveWholeSegmentMoveReplacementSegmentIDs.contains(segmentID)
                let usesDirectMovingStyle =
                    SubtitleWholeSegmentMoveVisualPolicy
                    .usesDirectMovingStyle(
                        segmentID: segmentID,
                        selectedSegmentID: effectiveSelectedSegmentID,
                        visualKind: livePreviewVisualKind,
                        replacementSegmentIDs:
                            liveWholeSegmentMoveReplacementSegmentIDs
                    )
                // Strip mode still presents the highlighted subtitle and every
                // whole-move replacement as retained blocks.  Skipping the
                // replacement here left its canonical strip/outline visible.
                if usesDensityStrip,
                   !isHighlighted,
                   !isLiveWholeSegmentMoveReplacement,
                   !livePreviewSegmentIndices.contains(index) {
                    continue
                }
                let geometry = flatGeometry.geometry(
                    at: index,
                    projection: projection
                )
                guard geometry.isVisible else { continue }
                let segment = visibilityOrderedSegments[index]
                let node = node(for: segmentID)
                node.configureIfNeeded(
                    segment: segment,
                    documentVersion: snapshot.documentVersion,
                    config: config,
                    configurationGeneration: configurationGeneration
                )
                let bodyContentOpacity: Float
                if isLiveWholeSegmentMoveReplacement
                    || liveSharpSegmentIDs.contains(segment.id) {
                    // Live geometry stays fully legible for both the directly
                    // moved subtitle and every crossed subtitle. Styling is
                    // resolved independently below, so crossed subtitles keep
                    // their canonical colours at the new geometry.
                    bodyContentOpacity =
                        SubtitleSegmentVisualContract.sharpSegmentOpacity
                } else if liveDimmedSegmentIDs.contains(segment.id) {
                    bodyContentOpacity =
                        SubtitleSegmentVisualContract.dimmedSegmentOpacity
                } else {
                    bodyContentOpacity =
                        SubtitleSegmentVisualContract.sharpSegmentOpacity
                }
                let presentedLiveVisualKind:
                    SubtitleTimelineLivePresentationPacket.VisualKind
                if usesDirectMovingStyle {
                    // Only the subtitle under the finger owns move-mode
                    // black/white/red chrome. Crossed live replacements keep
                    // their existing visual style at their updated geometry.
                    presentedLiveVisualKind = .segmentReorder
                } else if livePreviewVisualKind.isWholeSegmentMove {
                    // Crossed subtitles participate in live geometry only.
                    // They intentionally keep canonical fill/text/outline
                    // instead of inheriting the direct subtitle's move chrome.
                    presentedLiveVisualKind = .none
                } else if livePreviewSegmentIndices.contains(index) {
                    presentedLiveVisualKind = livePreviewVisualKind
                } else {
                    presentedLiveVisualKind = .none
                }
                let canonicalArrowVisibility:
                    SubtitleSegmentArrowSideVisibility
                if !usesDirectMovingStyle,
                   !(usesDensityStrip
                    && segment.id == effectiveSelectedSegmentID
                    && livePreviewVisualKind == .none) {
                    let placement =
                        segment.id == effectiveSelectedSegmentID
                            && livePreviewVisualKind == .boundaryTrim
                        ? SubtitleSegmentArrowVisibilityPolicy
                            .resolvedArrowPlacement(
                                segmentWidth: geometry.screenRect.width,
                                arrowWidth: config.arrowWidth,
                                arrowInteriorInset: config.arrowInset,
                                isSelected: true
                            ) ?? .interior
                        : .interior
                    canonicalArrowVisibility =
                        SubtitleSegmentArrowSideVisibility(
                            showsStartArrow: true,
                            showsEndArrow: true,
                            placement: placement
                        )
                } else {
                    canonicalArrowVisibility = .hidden
                }
                let retainedArrowVisibility =
                    SubtitleSegmentTransientArrowOwnershipPolicy
                    .retainedVisibility(
                        baseline: canonicalArrowVisibility,
                        segmentID: segment.id,
                        activeSegmentID: effectiveSelectedSegmentID,
                        visualKind: livePreviewVisualKind,
                        activeBoundaryEdge: liveActiveBoundaryEdge
                    )
                node.apply(
                    screenRect: geometry.screenRect,
                    visualLODRenderWidth:
                        flatGeometry.projectedWidth(at: index),
                    config: config,
                    // The vector surface is the single fill owner at rest,
                    // during drag/playback and during pinch. Derive exactly one
                    // highlight from the same shared project frame in every
                    // phase so releasing a pinch cannot change text contrast.
                    // The directly moved subtitle owns the full black/red
                    // body. Do not retain a selected-blue fill beneath it merely
                    // because the playhead still falls in the source range.
                    //
                    // The explicit selection is highlighted too. The SwiftUI
                    // page stopped stroking the plain body outline when the
                    // vector node took sole ownership of it, so a selection
                    // whose range does not contain the playhead — the state a
                    // carried-over selection lands in on the first edit-mode
                    // entry — had no outline owner left at all.
                    isHighlighted:
                        usesDirectMovingStyle
                        ? false
                        : (isHighlighted
                            || segment.id == effectiveSelectedSegmentID),
                    // The body-reorder preview owns the whole visible block.
                    // Do not leave the source boundary arrows over the lifted
                    // black/white block; the normal arrows return on release.
                    boundaryArrowVisibility: retainedArrowVisibility,
                    // Owner directive 2026-08-04 ("다이아몬드는 항상 앞"): unlike
                    // the source arrows above, attached diamonds are NOT source
                    // chrome — `applyDiamonds` places them on the live rect, so
                    // they travel with the lifted block. Suppressing them for
                    // every move participant is what made the diamonds vanish
                    // behind the replacement body and reappear on release.
                    showsStartDiamond:
                        segment.id != effectiveSelectedSegmentID
                        && showsAttachedStartDiamond(
                            at: index,
                            previousIndex: previousIndex,
                            selectedSegmentID: effectiveSelectedSegmentID
                        ),
                    showsEndDiamond:
                        segment.id != effectiveSelectedSegmentID
                        && showsAttachedEndDiamond(
                            at: index,
                            nextIndex: nextIndex,
                            selectedSegmentID: effectiveSelectedSegmentID
                        ),
                    ownsStartSeam:
                        flatGeometry.isGap(at: index)
                        || !isAttachedStartSeam(
                            at: index,
                            previousIndex: previousIndex
                        )
                        || SubtitleSharedSeamOwnershipPolicy.ownsStartSeam(
                            segmentID: segment.id,
                            previousSegmentID: previousIndex.map {
                                visibilityOrderedSegments[$0].id
                            },
                            selectedSegmentID: effectiveSelectedSegmentID
                        ),
                    ownsEndSeam:
                        flatGeometry.isGap(at: index)
                        || !isAttachedEndSeam(
                            at: index,
                            nextIndex: nextIndex
                        )
                        || SubtitleSharedSeamOwnershipPolicy.ownsEndSeam(
                            segmentID: segment.id,
                            nextSegmentID: nextIndex.map {
                                visibilityOrderedSegments[$0].id
                            },
                            selectedSegmentID: effectiveSelectedSegmentID
                        ),
                    diamondIsSelected:
                        !usesDirectMovingStyle
                        && segment.id == effectiveSelectedSegmentID,
                    diamondIsMergePreview:
                        !usesDirectMovingStyle
                        && effectiveMergePreviewSegmentIDs.contains(segment.id),
                    liveVisualKind: presentedLiveVisualKind,
                    isLiveMoveSegment: usesDirectMovingStyle,
                    hidesCanonicalBodyOutline:
                        usesDirectMovingStyle,
                    bodyContentOpacity: bodyContentOpacity,
                    configurationGeneration: configurationGeneration,
                    textLayoutGeneration: textLayoutGeneration,
                    // SOLGAP1127: one row and it is a gap.
                    isSoleSilenceRow: SoleSilenceRowAddPolicy.isSoleSilenceRow(
                        isGap: flatGeometry.isGap(at: index),
                        rowCount: visibilityOrderedSegments.count
                    )
                )
                node.visibilityGeneration = visibilityGeneration
                visibleTextCount += node.fixedTextNodeCount
                visibleArrowCount += node.fixedArrowNodeCount
                visibleDiamondCount += node.fixedDiamondNodeCount
                nextVisibleNodes.append(node)
                visibleIndex += 1
            }
        }
        for node in visibleNodes
        where node.visibilityGeneration != visibilityGeneration {
            node.hide()
            guard let segmentID = node.presentedSegmentID,
                  nodesBySegmentID[segmentID] === node else {
                continue
            }
            nodesBySegmentID.removeValue(forKey: segmentID)
            recycleSegmentNode(node)
        }
        if ownsTransaction {
            CATransaction.commit()
        }
        swap(&visibleNodes, &nextVisibleNodes)
        visibleNodeCount = visibleIndex
        fixedTextNodeCount = visibleTextCount
        fixedArrowNodeCount = visibleArrowCount + activeBoundaryArrowCount
        fixedDiamondNodeCount = visibleDiamondCount + activeDiamondCount
        budgetAccumulator.record(
            beginUptime: beginUptime,
            projectFrame: projectFrame,
            visibleNodeCount: visibleNodeCount,
            isPinchActive: isPinchActive,
            fixedTextNodeCount: fixedTextNodeCount,
            fixedArrowNodeCount: fixedArrowNodeCount,
            fixedDiamondNodeCount: fixedDiamondNodeCount
        )
        // The audit key excludes translation-only offset changes, so ordinary
        // drag/playback keeps the same zero-log fast path. A new host, a mode
        // viewport width, a document/config generation or text-layout cadence
        // change records the exact CATextLayer state needed to explain a blank
        // subtitle block.
        recordModeTransitionTextAuditIfNeeded(
            frameInput: frameInput,
            phase: "vector_render",
            force: false
        )
        recordSurfaceVisibilityCheckIfNeeded()
    }

    /// Shared startup / mode-transition visibility answer for the subtitle
    /// segment lane: the host is mounted, has a real frame, and materialized at
    /// least one retained node whenever the document actually has subtitles.
    private func recordSurfaceVisibilityCheckIfNeeded() {
        let generation = config?.editorModeTransitionGenerationDiagnostic ?? 0
        guard lastSurfaceVisibilityCheckTransitionGeneration != generation else {
            return
        }
        lastSurfaceVisibilityCheckTransitionGeneration = generation
        let documentHasSubtitles = !(lastSnapshot?.segments.isEmpty ?? true)
        UISurfaceVisibilityCheckLedger.shared.record(
            surface: UISurfaceVisibilityCheckSurface.timelineSegmentLane,
            mounted: window != nil,
            frameWidth: bounds.width,
            frameHeight: bounds.height,
            contentReady: !documentHasSubtitles || visibleNodeCount > 0
        )
    }

    private func isAttachedStartSeam(
        at index: Int,
        previousIndex: Int?
    ) -> Bool {
        guard let previousIndex,
              previousIndex >= 0,
              index < visibilityOrderedSegments.count,
              !flatGeometry.isGap(at: index),
              !flatGeometry.isGap(at: previousIndex) else {
            return false
        }
        return abs(
            flatGeometry.endFrame(at: previousIndex)
                - flatGeometry.startFrame(at: index)
        ) <= 1
    }

    private func isAttachedEndSeam(
        at index: Int,
        nextIndex: Int?
    ) -> Bool {
        guard let nextIndex,
              index >= 0,
              nextIndex < visibilityOrderedSegments.count,
              !flatGeometry.isGap(at: index),
              !flatGeometry.isGap(at: nextIndex) else {
            return false
        }
        return abs(
            flatGeometry.startFrame(at: nextIndex)
                - flatGeometry.endFrame(at: index)
        ) <= 1
    }

    private func showsAttachedStartDiamond(
        at index: Int,
        previousIndex: Int?,
        selectedSegmentID: UUID?
    ) -> Bool {
        guard isAttachedStartSeam(
            at: index,
            previousIndex: previousIndex
        ), let previousIndex else { return false }
        return SubtitleSharedSeamOwnershipPolicy.ownsStartSeam(
            segmentID: visibilityOrderedSegments[index].id,
            previousSegmentID: visibilityOrderedSegments[previousIndex].id,
            selectedSegmentID: selectedSegmentID
        )
    }

    private func showsAttachedEndDiamond(
        at index: Int,
        nextIndex: Int?,
        selectedSegmentID: UUID?
    ) -> Bool {
        guard isAttachedEndSeam(
            at: index,
            nextIndex: nextIndex
        ), let nextIndex else { return false }
        return SubtitleSharedSeamOwnershipPolicy.ownsEndSeam(
            segmentID: visibilityOrderedSegments[index].id,
            nextSegmentID: visibilityOrderedSegments[nextIndex].id,
            selectedSegmentID: selectedSegmentID
        )
    }

    private func applyLiveInteractionOverlays(
        projection: TimelineSegmentVectorSurfacePlan.Projection,
        config: TimelineSegmentSurfaceLayerConfig,
        selectedSegmentID: UUID?
    ) {
        for overlayLayer in [
            sourceGhostLayer,
            sourceBoundaryArrowLayer,
            overwriteBoundaryLayer,
            activeBoundaryArrowLayer,
            activeDiamondGuideLayer,
            activeDiamondLayer
        ] {
            overlayLayer.position = .zero
            overlayLayer.bounds = bounds
            overlayLayer.contentsScale = max(1, config.displayScale)
        }

        if liveSourceGhostFrameRanges.isEmpty {
            sourceGhostLayer.isHidden = true
            sourceGhostLayer.path = nil
        } else {
            let path = CGMutablePath()
            for range in liveSourceGhostFrameRanges.values {
                let geometry = projection.geometry(
                    startFrame: range.startFrame,
                    endFrame: range.endFrame
                )
                guard geometry.isVisible else { continue }
                path.addRect(geometry.screenRect.insetBy(dx: 1, dy: 1))
            }
            sourceGhostLayer.path = path
            sourceGhostLayer.fillColor = config.subtitleFillColor
                .withAlphaComponent(
                    CGFloat(SubtitleSegmentVisualContract.sourceGhostOpacity)
                ).cgColor
            sourceGhostLayer.strokeColor = config.liveEditPreviewColor
                .withAlphaComponent(
                    SubtitleSegmentVisualContract.sourceGhostStrokeOpacity
                ).cgColor
            sourceGhostLayer.lineWidth = 2
            sourceGhostLayer.lineDashPattern = SubtitleSegmentVisualContract
                .boundaryLayerDashPattern
            sourceGhostLayer.isHidden = path.isEmpty
        }

        sourceBoundaryArrowLayer.isHidden = true
        sourceBoundaryArrowLayer.path = nil
        sourceBoundaryArrowLayer.opacity = 1

        if liveOverwriteBoundaryFrames.isEmpty {
            overwriteBoundaryLayer.isHidden = true
            overwriteBoundaryLayer.path = nil
        } else {
            let path = CGMutablePath()
            for frame in liveOverwriteBoundaryFrames {
                let x = projection.edgeX(
                    startFrame: frame,
                    endFrame: frame
                ).minimumX
                guard projection.visibleBounds.minX - 1 <= x,
                      x <= projection.visibleBounds.maxX + 1 else {
                    continue
                }
                path.move(to: CGPoint(x: x, y: config.topY - 6))
                path.addLine(
                    to: CGPoint(x: x, y: config.topY + config.height + 6)
                )
            }
            overwriteBoundaryLayer.path = path
            overwriteBoundaryLayer.strokeColor = config.liveEditPreviewColor.cgColor
            overwriteBoundaryLayer.lineWidth = 2.3
            overwriteBoundaryLayer.lineDashPattern = SubtitleSegmentVisualContract
                .boundaryLayerDashPattern
            overwriteBoundaryLayer.isHidden = path.isEmpty
        }

        // Active diamonds are host-owned top-level chrome. Keep them mounted
        // during whole-segment movement as well: their geometry is derived
        // from the same transient frame columns, so they follow the selected
        // subtitle without exposing the hidden canonical body beneath the
        // black/red/white reorder replacement.
        guard let selectedSegmentID,
              let selectedIndex = segmentIndexByID[selectedSegmentID],
              visibilityOrderedSegments.indices.contains(selectedIndex),
              !flatGeometry.isGap(at: selectedIndex) else {
            activeBoundaryArrowLayer.isHidden = true
            activeBoundaryArrowLayer.path = nil
            activeBoundaryArrowCount = 0
            sourceBoundaryArrowLayer.isHidden = true
            sourceBoundaryArrowLayer.path = nil
            activeDiamondGuideLayer.isHidden = true
            activeDiamondLayer.isHidden = true
            activeDiamondGuideLayer.path = nil
            activeDiamondLayer.path = nil
            activeDiamondSegmentID = nil
            activeDiamondCount = 0
            return
        }
        let startFrame = flatGeometry.startFrame(at: selectedIndex)
        let endFrame = flatGeometry.endFrame(at: selectedIndex)
        let selectedGeometry = projection.geometry(
            startFrame: startFrame,
            endFrame: endFrame
        )
        let resolvedArrowPlacement = selectedGeometry.isVisible
            ? SubtitleSegmentArrowVisibilityPolicy.resolvedArrowPlacement(
                segmentWidth: selectedGeometry.screenRect.width,
                arrowWidth: config.arrowWidth,
                arrowInteriorInset: config.arrowInset,
                isSelected: true
            )
            : nil
        let showsBoundaryHandles = resolvedArrowPlacement != nil
        guard showsBoundaryHandles else {
            activeBoundaryArrowLayer.isHidden = true
            activeBoundaryArrowLayer.path = nil
            activeBoundaryArrowCount = 0
            sourceBoundaryArrowLayer.isHidden = true
            sourceBoundaryArrowLayer.path = nil
            activeDiamondGuideLayer.isHidden = true
            activeDiamondLayer.isHidden = true
            activeDiamondGuideLayer.path = nil
            activeDiamondLayer.path = nil
            activeDiamondSegmentID = nil
            activeDiamondCount = 0
            return
        }

        let liveArrowVisibility: SubtitleSegmentArrowSideVisibility =
            if livePreviewVisualKind == .none {
                usesDensityStrip ? .visible : .hidden
            } else {
                SubtitleSegmentTransientArrowOwnershipPolicy.liveVisibility(
                    segmentID: selectedSegmentID,
                    activeSegmentID: selectedSegmentID,
                    visualKind: livePreviewVisualKind,
                    activeBoundaryEdge: liveActiveBoundaryEdge
                )
            }
        if liveArrowVisibility.showsAnyArrow,
           let placement = resolvedArrowPlacement {
            let centerY = selectedGeometry.screenRect.midY
            let arrowPath = CGMutablePath()
            if livePreviewVisualKind == .boundaryTrim,
               let activeBoundaryEdge = liveActiveBoundaryEdge {
                let frame = activeBoundaryEdge == .start
                    ? startFrame
                    : endFrame
                let x = projection.edgeX(
                    startFrame: frame,
                    endFrame: frame
                ).minimumX
                let rect = CGRect(
                    x: x - config.arrowWidth / 2,
                    y: centerY - config.arrowHeight / 2,
                    width: config.arrowWidth,
                    height: config.arrowHeight
                )
                arrowPath.addPath(
                    SubtitleSegmentVisualContract.boundaryCentredHandlePath(
                        edge: activeBoundaryEdge == .start ? .start : .end,
                        in: rect
                    )
                )
            } else {
                let centerOffset = SubtitleSegmentArrowVisibilityPolicy
                    .arrowCenterOffsetFromBoundary(
                        placement: placement,
                        arrowWidth: config.arrowWidth,
                        arrowInteriorInset: config.arrowInset
                    )
                let startRect = CGRect(
                    x: selectedGeometry.screenRect.minX + centerOffset
                        - config.arrowWidth / 2,
                    y: centerY - config.arrowHeight / 2,
                    width: config.arrowWidth,
                    height: config.arrowHeight
                )
                let endRect = CGRect(
                    x: selectedGeometry.screenRect.maxX - centerOffset
                        - config.arrowWidth / 2,
                    y: centerY - config.arrowHeight / 2,
                    width: config.arrowWidth,
                    height: config.arrowHeight
                )
                if liveArrowVisibility.showsStartArrow {
                    arrowPath.addPath(
                        SubtitleSegmentVisualContract.boundaryHandlePath(
                            edge: .start,
                            hugsMinX: placement == .interior,
                            in: startRect
                        )
                    )
                }
                if liveArrowVisibility.showsEndArrow {
                    arrowPath.addPath(
                        SubtitleSegmentVisualContract.boundaryHandlePath(
                            edge: .end,
                            hugsMinX: placement != .interior,
                            in: endRect
                        )
                    )
                }
            }
            activeBoundaryArrowLayer.path = arrowPath
            activeBoundaryArrowLayer.fillColor = config.arrowFillColor.cgColor
            activeBoundaryArrowLayer.strokeColor = config.arrowStrokeColor.cgColor
            activeBoundaryArrowLayer.opacity = 1
            activeBoundaryArrowLayer.lineWidth =
                SubtitleSegmentVisualContract.boundaryHandleStrokeWidth
            activeBoundaryArrowLayer.lineJoin = .round
            activeBoundaryArrowLayer.lineCap = .round
            activeBoundaryArrowLayer.isHidden = false
            activeBoundaryArrowCount =
                (liveArrowVisibility.showsStartArrow ? 1 : 0)
                + (liveArrowVisibility.showsEndArrow ? 1 : 0)
        } else {
            activeBoundaryArrowLayer.isHidden = true
            activeBoundaryArrowLayer.path = nil
            activeBoundaryArrowCount = 0
        }

        let originArrowVisibility =
            SubtitleSegmentTransientArrowOwnershipPolicy.originVisibility(
                baseline: .visible,
                segmentID: selectedSegmentID,
                activeSegmentID: selectedSegmentID,
                visualKind: livePreviewVisualKind,
                activeBoundaryEdge: liveActiveBoundaryEdge
            )
        if originArrowVisibility.showsAnyArrow,
           let activeBoundaryEdge = liveActiveBoundaryEdge,
           let sourceRange = liveSourceGhostFrameRanges[selectedSegmentID] {
            let originFrame = activeBoundaryEdge == .start
                ? sourceRange.startFrame
                : sourceRange.endFrame
            let originX = projection.edgeX(
                startFrame: originFrame,
                endFrame: originFrame
            ).minimumX
            let originRect = CGRect(
                x: originX - config.arrowWidth / 2,
                y: selectedGeometry.screenRect.midY - config.arrowHeight / 2,
                width: config.arrowWidth,
                height: config.arrowHeight
            )
            sourceBoundaryArrowLayer.path = SubtitleSegmentVisualContract
                .boundaryCentredHandlePath(
                    edge: activeBoundaryEdge == .start ? .start : .end,
                    in: originRect
                )
            sourceBoundaryArrowLayer.fillColor = config.arrowIdleFillColor.cgColor
            sourceBoundaryArrowLayer.strokeColor = config.arrowStrokeColor.cgColor
            sourceBoundaryArrowLayer.lineWidth =
                SubtitleSegmentVisualContract.boundaryHandleStrokeWidth
            sourceBoundaryArrowLayer.lineJoin = .round
            sourceBoundaryArrowLayer.lineCap = .round
            sourceBoundaryArrowLayer.opacity = Float(
                activeBoundaryEdge == .start
                    ? originArrowVisibility.startOpacity
                    : originArrowVisibility.endOpacity
            )
            sourceBoundaryArrowLayer.isHidden = false
        }

        let guidePath = CGMutablePath()
        let diamondPath = CGMutablePath()
        let topY = config.topY
        let bottomY = config.topY + config.height
        if showsBoundaryHandles {
            let x = projection.edgeX(
                startFrame: startFrame,
                endFrame: startFrame
            ).minimumX
            guidePath.move(to: CGPoint(x: x, y: 0))
            guidePath.addLine(to: CGPoint(x: x, y: config.surfaceHeight))
            diamondPath.addPath(
                SubtitleSegmentVisualContract.diamondPath(
                    center: CGPoint(x: x, y: topY),
                    size: config.diamondSize
                )
            )
            diamondPath.addPath(
                SubtitleSegmentVisualContract.diamondPath(
                    center: CGPoint(x: x, y: bottomY),
                    size: config.diamondSize
                )
            )
        }
        if showsBoundaryHandles {
            let x = projection.edgeX(
                startFrame: endFrame,
                endFrame: endFrame
            ).minimumX
            guidePath.move(to: CGPoint(x: x, y: 0))
            guidePath.addLine(to: CGPoint(x: x, y: config.surfaceHeight))
            diamondPath.addPath(
                SubtitleSegmentVisualContract.diamondPath(
                    center: CGPoint(x: x, y: topY),
                    size: config.diamondSize
                )
            )
            diamondPath.addPath(
                SubtitleSegmentVisualContract.diamondPath(
                    center: CGPoint(x: x, y: bottomY),
                    size: config.diamondSize
                )
            )
        }
        activeDiamondGuideLayer.path = guidePath
        activeDiamondGuideLayer.fillColor = nil
        activeDiamondGuideLayer.strokeColor = config.diamondGuideColor.cgColor
        activeDiamondGuideLayer.lineWidth = 0.7
        activeDiamondGuideLayer.lineDashPattern =
            SubtitleSegmentVisualContract.diamondGuideLayerDashPattern
        activeDiamondGuideLayer.isHidden = false

        activeDiamondLayer.path = diamondPath
        activeDiamondLayer.fillColor = config.diamondSelectedFillColor.cgColor
        activeDiamondLayer.strokeColor = config.diamondStrokeColor.cgColor
        activeDiamondLayer.lineWidth = SubtitleSegmentVisualContract
            .diamondOutlineWidth(isHighlighted: true)
        activeDiamondLayer.lineDashPattern = nil
        activeDiamondLayer.shadowColor = config.diamondSelectedFillColor.cgColor
        activeDiamondLayer.shadowOpacity = config.diamondShadowsEnabled
            ? Float(
                SubtitleSegmentVisualContract.selectedDiamondShadowOpacity
                    * max(0, config.diamondShadowOpacityMultiplier)
            )
            : 0
        activeDiamondLayer.shadowRadius = 3
        activeDiamondLayer.shadowOffset = .zero
        activeDiamondLayer.shadowPath = diamondPath
        activeDiamondLayer.opacity =
            SubtitleSegmentVisualContract.selectedDiamondOpacity
        activeDiamondLayer.isHidden = false
        activeDiamondSegmentID = selectedSegmentID
        activeDiamondCount = 4
    }

    private func node(for segmentID: UUID) -> SegmentNode {
        if let existing = nodesBySegmentID[segmentID] {
            return existing
        }
        let node = reusableNodes.popLast()
            ?? SegmentNode(parentLayer: layer)
        nodesBySegmentID[segmentID] = node
        return node
    }

    private func recycleSegmentNode(_ node: SegmentNode) {
        if reusableNodes.count < Self.maximumReusableSegmentNodeCount {
            reusableNodes.append(node)
        } else {
            node.removeFromParentLayer()
        }
    }

    /// Writes a `presentation_ownership = not_owned` row so a device run can
    /// tell "this surface never ran" apart from "it ran and chose blocks".
    ///
    /// This is the missing half of the 664 evidence: the subtitle vector scene
    /// produced zero rows of any kind for the whole A/B, which read as "no data"
    /// when the true statement was "the SwiftUI page owned the lane for the
    /// entire session, so this scene — and therefore the strip inside it — was
    /// never on the drag/playback path at all".
    private func emitDensityStripOwnershipSuppressionIfNeeded(
        frameInput: TimelineFrameInput
    ) {
        let isFirst = lastDensityStripOwnership == nil
        guard isFirst
            || densityStripOwnershipSuppressedCount.isMultiple(
                of: SubtitleDensityStripDiagnostics.unchangedSampleInterval
            ) else {
            return
        }
        lastDensityStripOwnership = .notOwned
        lastDensityStripDecision = nil
        AutomationLogger.shared.log(
            SubtitleDensityStripDiagnostics.event,
            fields: SubtitleDensityStripDiagnostics.fields(
                decision: SubtitleDensityStripActivationPolicy.Decision(
                    presentation: .individualBlocks,
                    reason: .invalidGeometry,
                    visibleNodeCount: 0,
                    enterVisibleNodeCount:
                        SubtitleDensityStripActivationPolicy.maxVisibleNodeCount(),
                    releaseVisibleNodeCount:
                        SubtitleDensityStripActivationPolicy.releaseVisibleNodeCount()
                ),
                ownership: .notOwned,
                viewportWidth: frameInput.viewportWidth,
                contentWidth: frameInput.contentWidth,
                legibleBlockWidth: 0,
                bandCount: densityStripBands.count,
                bandFrameSpan: densityStripBandFrameSpan,
                documentSegmentCount: visibilityOrderedSegments.count,
                textureRebuildCount: Self.densityStripRebuildTracker.rebuildCount,
                suppressedByOwnershipWindowCount:
                    densityStripOwnershipSuppressedCount,
                evaluationCount: Int(
                    min(densityStripEvaluationCount, UInt64(Int.max))
                )
            )
        )
    }

    /// Writes one `subtitle_density_strip_decision` row when — and only when —
    /// the answer changed, this is the first evaluation, or a sampling interval
    /// elapsed.
    ///
    /// IMPORTANT!! This must never become a per-input-frame log write. The
    /// decision is a step function of zoom, so a changed decision is rare; the
    /// interval flush exists only so a long unchanged session still proves which
    /// side it was on. `suppressed_by_ownership_window_count` is the field the
    /// 664 A/B needed and did not have.
    private func emitDensityStripDecisionIfNeeded(
        decision: SubtitleDensityStripActivationPolicy.Decision,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        legibleBlockWidth: CGFloat,
        documentSegmentCount: Int
    ) {
        densityStripEvaluationCount &+= 1
        let ownership: SubtitleDensityStripPresentationOwnership
        if isCommitMaterializationPending {
            ownership = .commitSettle
        } else if isPinchActive {
            ownership = .pinch
        } else {
            ownership = .settled
        }
        let changed =
            lastDensityStripDecision?.presentation != decision.presentation
            || lastDensityStripDecision?.reason != decision.reason
            || lastDensityStripOwnership != ownership
        let sampled = densityStripEvaluationCount == 1
            || densityStripEvaluationCount.isMultiple(
                of: UInt64(SubtitleDensityStripDiagnostics.unchangedSampleInterval)
            )
        guard changed || sampled else { return }
        lastDensityStripDecision = decision
        lastDensityStripOwnership = ownership
        AutomationLogger.shared.log(
            SubtitleDensityStripDiagnostics.event,
            fields: SubtitleDensityStripDiagnostics.fields(
                decision: decision,
                ownership: ownership,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                legibleBlockWidth: legibleBlockWidth,
                bandCount: densityStripBands.count,
                bandFrameSpan: densityStripBandFrameSpan,
                documentSegmentCount: documentSegmentCount,
                textureRebuildCount: Self.densityStripRebuildTracker.rebuildCount,
                suppressedByOwnershipWindowCount:
                    densityStripOwnershipSuppressedCount,
                evaluationCount: Int(
                    min(densityStripEvaluationCount, UInt64(Int.max))
                )
            )
        )
        densityStripOwnershipSuppressedCount = 0
    }

    /// Presents (or stands down) the density strip for one input sample.
    ///
    /// The texture is a function of the document and the band span only, so a
    /// pan writes `position`, a zoom writes `bounds`, and only a document change
    /// or a settled band-span change re-rasterizes. Every rebuild is counted in
    /// the shared static-surface ledger under `subtitle_density_strip`.
    private func applyDensityStrip(
        isActive: Bool,
        snapshot: TimelineSnapshot,
        projection: TimelineSegmentVectorSurfacePlan.Projection,
        contentWidth: CGFloat,
        config: TimelineSegmentSurfaceLayerConfig
    ) {
        guard isActive else {
            densityStripNode?.hide()
            return
        }
        let effectiveSubtitleFrameRuns = livePreviewReplacesAllFrameRanges
            ? livePreviewSubtitleFrameRuns
            : documentSubtitleFrameRuns
        guard !effectiveSubtitleFrameRuns.isEmpty else {
            densityStripNode?.hide()
            return
        }
        let bandPointWidth =
            projection.visibleBounds.width > 0
            ? projection.visibleBounds.width
                / CGFloat(
                    max(1, SubtitleDensityStripActivationPolicy.maxVisibleNodeCount())
                )
            : 1
        let span = SubtitleDensityStripPolicy.bandFrameSpan(
            contentWidth: contentWidth,
            totalFrames: snapshot.totalFrames,
            bandPointWidth: bandPointWidth
        )
        if span != densityStripBandFrameSpan || densityStripBands.isEmpty {
            densityStripBandFrameSpan = span
            densityStripBands = SubtitleDensityStripPolicy.densityBands(
                mergedRanges: effectiveSubtitleFrameRuns,
                totalFrames: snapshot.totalFrames,
                bandFrameSpan: span
            )
        }
        let node = densityStripNode ?? {
            let created = DensityStripNode(parentLayer: layer)
            densityStripNode = created
            return created
        }()
        let hiddenCanonicalRanges = densityStripHiddenCanonicalRanges(
            snapshot: snapshot
        )
        let textureKey = SubtitleDensityStripPolicy.TextureKey(
            documentVersion: snapshot.documentVersion,
            presentationGeneration: livePreviewReplacesAllFrameRanges
                ? livePreviewDensityContentGeneration
                : 0,
            bandFrameSpan: span,
            totalFrames: snapshot.totalFrames,
            colorIdentity: String(
                describing: config.subtitleFillColor.cgColor.components ?? []
            )
        )
        if node.updateTextureIfNeeded(
            key: textureKey,
            bands: densityStripBands,
            bandFrameSpan: span,
            totalFrames: snapshot.totalFrames,
            color: config.subtitleFillColor
        ) {
            Self.densityStripRebuildTracker.recordRebuildIfKeyChanged(textureKey)
        }
        node.apply(
            contentOffsetX: projection.contentOffsetX,
            contentWidth: contentWidth,
            pointsPerFrame: projection.transform.pointsPerFrame,
            topY: config.topY,
            height: config.height,
            displayScale: config.displayScale,
            hiddenFrameRanges: hiddenCanonicalRanges
        )
    }

    /// Canonical source pixels behind whole-move replacements are hidden by an
    /// even-odd mask. Overlapping ranges must be merged first: adding two
    /// overlapping holes to an even-odd path inverts their intersection twice
    /// and exposes the exact stale border this mask exists to suppress.
    ///
    /// The result is keyed by document generation and replacement IDs so an
    /// unchanged drag sample performs no full-array collection or sort.
    private func densityStripHiddenCanonicalRanges(
        snapshot: TimelineSnapshot
    ) -> [ClosedRange<Int>] {
        let replacementIDs = liveWholeSegmentMoveReplacementSegmentIDs
        if densityStripHiddenDocumentVersion == snapshot.documentVersion,
           densityStripHiddenReplacementIDs == replacementIDs {
            return cachedDensityStripHiddenCanonicalRanges
        }

        densityStripHiddenDocumentVersion = snapshot.documentVersion
        densityStripHiddenReplacementIDs = replacementIDs
        densityStripHiddenRangeBuildCount += 1
        guard !replacementIDs.isEmpty else {
            cachedDensityStripHiddenCanonicalRanges = []
            return []
        }

        let sortedRanges = replacementIDs.compactMap {
            segmentID -> ClosedRange<Int>? in
            guard let index = segmentIndexByID[segmentID],
                  visibilityOrderedSegments.indices.contains(index) else {
                return nil
            }
            let segment = visibilityOrderedSegments[index]
            return min(segment.startFrame, segment.endFrame)
                ... max(segment.startFrame, segment.endFrame)
        }.sorted {
            if $0.lowerBound == $1.lowerBound {
                return $0.upperBound < $1.upperBound
            }
            return $0.lowerBound < $1.lowerBound
        }

        var mergedRanges: [ClosedRange<Int>] = []
        mergedRanges.reserveCapacity(sortedRanges.count)
        for range in sortedRanges {
            guard let previous = mergedRanges.last,
                  range.lowerBound <= previous.upperBound else {
                mergedRanges.append(range)
                continue
            }
            mergedRanges[mergedRanges.count - 1] =
                previous.lowerBound ... max(
                    previous.upperBound,
                    range.upperBound
                )
        }
        cachedDensityStripHiddenCanonicalRanges = mergedRanges
        return mergedRanges
    }

    /// Reconcile only already-resident ids. Added/off-screen rows stay as frame
    /// columns until they enter the viewport; allocating every document node
    /// made a 1,304-row project-open commit spend ~50 ms on the main actor.
    private func reconcileNodesForDocumentChange(
        snapshot _: TimelineSnapshot,
        nextSegments: [TimelineSnapshot.Segment]
    ) {
        var retainedResidentIDs = Set<UUID>()
        retainedResidentIDs.reserveCapacity(nodesBySegmentID.count)
        for segment in nextSegments
        where nodesBySegmentID[segment.id] != nil {
            retainedResidentIDs.insert(segment.id)
        }
        let removedIDs = nodesBySegmentID.keys.filter {
            !retainedResidentIDs.contains($0)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for segmentID in removedIDs {
            guard let node = nodesBySegmentID.removeValue(forKey: segmentID)
            else { continue }
            node.hide()
            recycleSegmentNode(node)
        }
        CATransaction.commit()
    }

    private func hideAllNodes() {
        let ownsTransaction = !TimelinePinchSurfaceCoordinator.shared
            .isApplyingCoordinatedLayerTransaction
        if ownsTransaction {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        for node in visibleNodes {
            node.hide()
        }
        densityStripNode?.hide()
        sourceGhostLayer.isHidden = true
        sourceBoundaryArrowLayer.isHidden = true
        overwriteBoundaryLayer.isHidden = true
        activeBoundaryArrowLayer.isHidden = true
        activeDiamondGuideLayer.isHidden = true
        activeDiamondLayer.isHidden = true
        activeBoundaryArrowCount = 0
        activeDiamondSegmentID = nil
        activeDiamondCount = 0
        if ownsTransaction {
            CATransaction.commit()
        }
        visibleNodes.removeAll(keepingCapacity: true)
        nextVisibleNodes.removeAll(keepingCapacity: true)
        visibleNodeCount = 0
        fixedTextNodeCount = 0
        fixedArrowNodeCount = 0
        fixedDiamondNodeCount = 0
    }
}
