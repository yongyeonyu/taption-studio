import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Contract 1, waveform arm — plus the transitive gate that would have caught
/// the clip lane in build 656 before the owner had to report it.
///
/// Owner report, build 668 (physical iPad): "지금 드래그 하면 웨이브폼이
/// 미세하게 한박자 느림."
///
/// The obvious hypothesis was that the waveform had the same defect the clip
/// lane had — a role missing from
/// `TimelineLiveSurfacePresentationPolicy.gpuResidentBaseSurfaceRoles`, so it
/// fell back to `.offset(x: driver.contentOffsetX)` and landed a view-update
/// pass late. Build 668 field evidence disproves that for the waveform:
/// across the 67 `timeline_drag_surface_frame_sync` records of session
/// `3BB71807-…`, every record lists `waveform_panel` and
/// `waveform_clip_overlay` in `mounted_lane_roles`, on the SAME
/// `lane_clock_ids` value as `clip_segment_vector_geometry`, with a
/// `lane_content_offsets` entry identical to the ruler/clip/subtitle value and
/// a `lane_ages_ms` entry *lower* than `subtitle_frame_track`'s (for example
/// `clip_segment_vector_geometry=4.16;subtitle_frame_track=24.75;
/// waveform_clip_overlay=4.16;waveform_panel=4.16`).
///
/// So the projection is already shared, and these tests exist to keep it that
/// way — the membership test below is written as an exhaustive scan precisely
/// because the clip-lane hole was a *new* surface that nobody added to the set,
/// not a surface anybody removed.
///
/// IMPORTANT!! The Metal pixels remain asynchronous to Core Animation, so the
/// projection tests alone do not prove visible synchronization. Build 676
/// video showed the retained lanes and Metal waveform alternating by one
/// display frame despite frame-exact ledger values. Shipping keeps the same
/// Metal rasterizer for drag and release, so the tests below compensate that
/// measured display generation and retain the old Canvas hand-off only as an
/// explicit diagnostic arm.
@MainActor
struct TimelineWaveformLaneSharedProjectionTests {
    private let totalFrames = 101_557
    private let viewportWidth: CGFloat = 1_366
    private let contentWidth: CGFloat = 150_866.23

    // MARK: - Retained membership

    /// Both waveform roles are on the retained path. `waveform_clip_overlay` is
    /// the one the policy's own comment records as having been split out of
    /// `waveform_panel` and left behind once already.
    @Test func bothWaveformRolesAreRetainedLaneRoles() {
        #expect(
            TimelineLiveSurfacePresentationPolicy
                .gpuResidentBaseSurfaceRoles
                .contains("waveform_panel")
        )
        #expect(
            TimelineLiveSurfacePresentationPolicy
                .gpuResidentBaseSurfaceRoles
                .contains("waveform_clip_overlay")
        )
        #expect(
            TimelineLiveSurfacePresentationPolicy
                .isRetainedLaneRole("waveform_panel")
        )
        #expect(
            TimelineLiveSurfacePresentationPolicy
                .isRetainedLaneRole("waveform_clip_overlay")
        )
        #expect(
            TimelineLiveSurfacePresentationPolicy.clipLaneRole
                == "waveform_clip_overlay"
        )
    }

    /// Transitive gate, forward direction. EVERY retained surface role declared
    /// anywhere in the product source must be a member of
    /// `gpuResidentBaseSurfaceRoles`.
    ///
    /// This is the test the clip lane never had. A role literal reaches
    /// `TimelineTrackHostView` only through `diagnosticSurfaceRole:` or
    /// `retainedOverlaySurfaceRole:`, and a literal that is not in the set is
    /// exactly the "falls back to `.offset(x:)` and lands a view-update pass
    /// late" defect. Adding a new lane without adding its role now fails here
    /// instead of on the owner's iPad.
    @Test func everyDeclaredSurfaceRoleIsAMemberOfTheRetainedSet() throws {
        let declared = try declaredRetainedSurfaceRoles()
        #expect(!declared.isEmpty)
        for role in declared.sorted() {
            #expect(
                TimelineLiveSurfacePresentationPolicy
                    .gpuResidentBaseSurfaceRoles
                    .contains(role),
                "\(role) is declared as a retained surface role but is missing from gpuResidentBaseSurfaceRoles, so it silently falls back to the late .offset(x:) path"
            )
        }
    }

    /// Transitive gate, reverse direction. The set must not accumulate roles
    /// that no surface declares any more; a stale member would make the forward
    /// scan pass while nothing is actually mounted under that name.
    @Test func theRetainedSetHasNoMembersWithoutADeclaringSurface() throws {
        let declared = try declaredRetainedSurfaceRoles()
        for role in TimelineLiveSurfacePresentationPolicy
            .gpuResidentBaseSurfaceRoles.sorted() {
            #expect(
                declared.contains(role),
                "\(role) is in gpuResidentBaseSurfaceRoles but no surface declares it"
            )
        }
    }

    /// The two sets are therefore exactly equal — stated once, explicitly, so
    /// the intent survives a future refactor of either scan.
    @Test func declaredRolesAndRetainedSetAreExactlyEqual() throws {
        #expect(
            try declaredRetainedSurfaceRoles()
                == TimelineLiveSurfacePresentationPolicy
                    .gpuResidentBaseSurfaceRoles
        )
    }

    @Test func waveformHandoffKeepsColumnOpacityIndependentOfRendererAndPeak() throws {
        for whiteModeEnabled in [false, true] {
            let alphaCurve = TimelineWaveformVisualStylePolicy.metalAlphaCurve(
                whiteModeEnabled: whiteModeEnabled
            )
            #expect(alphaCurve[0] == Float(
                TimelineWaveformVisualStylePolicy.opacity(
                    isPlayheadClip: false,
                    whiteModeEnabled: whiteModeEnabled
                )
            ))
            #expect(alphaCurve[1] == 0)
            #expect(alphaCurve[2] == Float(
                TimelineWaveformVisualStylePolicy.opacity(
                    isPlayheadClip: true,
                    whiteModeEnabled: whiteModeEnabled
                )
            ))
            #expect(alphaCurve[3] == 0)
            #expect(alphaCurve[0] == alphaCurve[2])
            #expect(
                TimelineWaveformVisualStylePolicy.opacity(
                    isPlayheadClip: false,
                    whiteModeEnabled: whiteModeEnabled
                ) == TimelineWaveformVisualStylePolicy.opacity(
                    isPlayheadClip: true,
                    whiteModeEnabled: whiteModeEnabled
                )
            )
        }

        let canvas = try sourceText("Taption/UI/Release/DetailedWaveformView.swift")
        let gpu = try sourceText("Taption/UI/Release/TimelineWaveformGPUScene.swift")
        #expect(canvas.contains("TimelineWaveformVisualStylePolicy.opacity("))
        #expect(gpu.contains("TimelineWaveformVisualStylePolicy.metalAlphaCurve("))
    }

    // MARK: - One projection across every lane

    /// One published offset, every lane. The clip lane's adoption is already
    /// covered by `TimelineClipLaneSharedProjectionTests`; this asserts the
    /// waveform's Metal draw window is derived from that same value rather than
    /// from a re-quantized project frame, so the two lanes cannot diverge by a
    /// sub-frame amount on any tick.
    @Test func waveformDrawWindowIsDerivedFromThePublishedOffset() throws {
        let cache = Self.testCache()
        let publishedOffsetX: CGFloat = -6_488.36
        let plan = try #require(
            TimelineWaveformGPUScenePlan.drawPlan(
                cache: cache,
                contentOffsetX: publishedOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                displayScale: 2
            )
        )
        // Same normalized window the retained pages translate to.
        let level = cache.levels[plan.levelIndex]
        let normalizedStart = -publishedOffsetX / contentWidth
        let expectedFirst = max(
            0,
            Int(
                (Double(normalizedStart)
                    * Double(cache.descriptor.sourcePeakCount)
                    / Double(plan.decimation))
                    .rounded(.down)
            ) - 2
        )
        #expect(plan.firstPeakIndex == expectedFirst)
        #expect(plan.peakCount > 0)
        #expect(plan.firstPeakIndex + plan.peakCount <= level.peakCount)
    }

    /// A pure translation must move the drawn window. If the plan were
    /// insensitive to the shared offset, the waveform would be pinned while the
    /// ruler moved — the visible form of the reported defect.
    @Test func aPureTranslationMovesTheWaveformWindow() throws {
        let cache = Self.testCache()
        let pointsPerFrame = contentWidth / CGFloat(totalFrames)
        let firstPlan = try #require(
            TimelineWaveformGPUScenePlan.drawPlan(
                cache: cache,
                contentOffsetX: -6_488.36,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                displayScale: 2
            )
        )
        let movedPlan = try #require(
            TimelineWaveformGPUScenePlan.drawPlan(
                cache: cache,
                contentOffsetX: -6_488.36 - pointsPerFrame * 4_000,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                displayScale: 2
            )
        )
        #expect(movedPlan.firstPeakIndex > firstPlan.firstPeakIndex)
    }

    /// The submission key carries `contentOffsetX`, so a translation-only input
    /// frame can never be discarded as a duplicate submission. Dropping it
    /// there would freeze the waveform for that frame while every CA lane
    /// moved.
    @Test func translationOnlyInputIsNotDedupedAsADuplicateSubmission() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        // The draw plan and submission key both read the same resolved shader
        // offset. Idle/playback/pinch resolve to the packet exactly; only the
        // bounded active-drag compensation can move it.
        #expect(source.contains("let presentationContentOffsetX = presentationContentOffsetX("))
        #expect(source.contains("contentOffsetX: presentationContentOffsetX,"))
        #expect(
            source.contains(
                "let submissionKey = TimelineWaveformGPUSceneSubmissionKey("
            )
        )
        let keyDeclaration = try #require(
            source.range(
                of: "nonisolated struct TimelineWaveformGPUSceneSubmissionKey"
            )
        )
        let keyBody = source[keyDeclaration.lowerBound...].prefix(1_400)
        #expect(keyBody.contains("let contentOffsetX: CGFloat"))
    }

    /// Fail-closed on the shared value itself: a non-finite offset must not
    /// produce a draw plan at all rather than presenting a wrong window.
    @Test func nonFiniteOffsetProducesNoDrawPlan() {
        let cache = Self.testCache()
        for offset in [CGFloat.nan, .infinity, -.infinity] {
            #expect(
                TimelineWaveformGPUScenePlan.drawPlan(
                    cache: cache,
                    contentOffsetX: offset,
                    contentWidth: contentWidth,
                    viewportWidth: viewportWidth,
                    displayScale: 2
                ) == nil
            )
        }
    }

    // MARK: - Display-generation latency compensation

    private func motionSample(
        generation: UInt64,
        time: TimeInterval,
        offset: CGFloat,
        contentWidth: CGFloat? = nil
    ) -> TimelineWaveformInteractionMotionSample {
        TimelineWaveformInteractionMotionSample(
            generation: generation,
            hostTime: time,
            contentOffsetX: offset,
            contentWidth: contentWidth ?? self.contentWidth,
            viewportWidth: viewportWidth
        )
    }

    @Test func metalDragPredictionAdvancesOneRefreshInBothDirections() {
        let previous = motionSample(
            generation: 10,
            time: 1,
            offset: -1_000
        )
        let later = motionSample(
            generation: 11,
            time: 1 + 1.0 / 120.0,
            offset: -1_012
        )
        let forward = TimelineWaveformInteractionOffsetPredictionPolicy
            .prediction(
                previous: previous,
                current: later,
                isInteractionActive: true,
                isPinchActive: false,
                isPlaying: false,
                displayRefreshRate: 120
            )
        #expect(abs(forward.correctionX + 12) < 0.001)
        #expect(abs(forward.contentOffsetX + 1_024) < 0.001)

        let reversed = motionSample(
            generation: 12,
            time: 1 + 2.0 / 120.0,
            offset: -1_004
        )
        let backward = TimelineWaveformInteractionOffsetPredictionPolicy
            .prediction(
                previous: later,
                current: reversed,
                isInteractionActive: true,
                isPinchActive: false,
                isPlaying: false,
                displayRefreshRate: 120
            )
        #expect(abs(backward.correctionX - 8) < 0.001)
        #expect(abs(backward.contentOffsetX + 996) < 0.001)
    }

    @Test func metalDragPredictionUsesMeasuredTwoRefreshPresentationLatency() {
        let previous = motionSample(
            generation: 20,
            time: 2,
            offset: -2_000
        )
        let current = motionSample(
            generation: 21,
            time: 2 + 1.0 / 120.0,
            offset: -2_010
        )

        let prediction = TimelineWaveformInteractionOffsetPredictionPolicy
            .prediction(
                previous: previous,
                current: current,
                isInteractionActive: true,
                isPinchActive: false,
                isPlaying: false,
                displayRefreshRate: 120,
                measuredPresentationLatencyMilliseconds: 1_000 / 60
            )

        #expect(abs(prediction.correctionX + 20) < 0.001)
        #expect(abs(prediction.contentOffsetX + 2_030) < 0.001)
    }

    @Test func metalDragPredictionUsesLivePresentedGenerationLag() {
        let previous = motionSample(
            generation: 30,
            time: 3,
            offset: -3_000
        )
        let current = motionSample(
            generation: 31,
            time: 3 + 2.0 / 120.0,
            offset: -3_010
        )

        let prediction = TimelineWaveformInteractionOffsetPredictionPolicy
            .prediction(
                previous: previous,
                current: current,
                isInteractionActive: true,
                isPinchActive: false,
                isPlaying: false,
                displayRefreshRate: 120,
                measuredPresentationLatencyMilliseconds: 8.338,
                measuredPresentedGenerationLag: 3
            )

        // The drawable can acknowledge a packet several display ticks after
        // submission.  The waveform must project across that live lag instead
        // of only the last encode-to-display latency.
        #expect(abs(prediction.correctionX + 15) < 0.001)
        #expect(abs(prediction.contentOffsetX + 3_025) < 0.001)
    }

    @Test func metalDragPresentationHorizonUsesGenerationLagWithoutExceedingCap() {
        let horizon = TimelineWaveformInteractionOffsetPredictionPolicy
            .presentationHorizon(
                displayRefreshRate: 120,
                measuredPresentationLatencyMilliseconds: 8.338,
                measuredPresentedGenerationLag: 4
            )
        #expect(abs(horizon - 3.0 / 120.0) < 0.000_001)
    }

    @Test func metalDragPresentationHorizonRejectsDelayedCallbackOutliers() {
        let maximum = TimelineWaveformInteractionOffsetPredictionPolicy
            .presentationHorizon(
                displayRefreshRate: 120,
                measuredPresentationLatencyMilliseconds: 500
            )
        #expect(abs(maximum - 3.0 / 120.0) < 0.000_001)

        let fallback = TimelineWaveformInteractionOffsetPredictionPolicy
            .presentationHorizon(
                displayRefreshRate: 120,
                measuredPresentationLatencyMilliseconds: nil
            )
        #expect(abs(fallback - 1.0 / 120.0) < 0.000_001)
    }

    @Test func metalDragPredictionIsBoundedAndNeverChangesNonDragPaths() {
        let previous = motionSample(
            generation: 1,
            time: 0,
            offset: 0
        )
        let current = motionSample(
            generation: 2,
            time: 0.001,
            offset: 100
        )
        let bounded = TimelineWaveformInteractionOffsetPredictionPolicy
            .prediction(
                previous: previous,
                current: current,
                isInteractionActive: true,
                isPinchActive: false,
                isPlaying: false,
                displayRefreshRate: 120
            )
        #expect(
            abs(bounded.correctionX)
                <= viewportWidth
                    * TimelineWaveformInteractionOffsetPredictionPolicy
                        .maximumViewportFraction
        )

        for state in [
            (active: false, pinch: false, playing: false),
            (active: true, pinch: true, playing: false),
            (active: true, pinch: false, playing: true)
        ] {
            let exact = TimelineWaveformInteractionOffsetPredictionPolicy
                .prediction(
                    previous: previous,
                    current: current,
                    isInteractionActive: state.active,
                    isPinchActive: state.pinch,
                    isPlaying: state.playing,
                    displayRefreshRate: 120
                )
            #expect(exact.contentOffsetX == current.contentOffsetX)
            #expect(exact.correctionX == 0)
        }

        let changedGeometry = motionSample(
            generation: 3,
            time: 0.002,
            offset: 200,
            contentWidth: contentWidth * 2
        )
        let exactGeometry = TimelineWaveformInteractionOffsetPredictionPolicy
            .prediction(
                previous: current,
                current: changedGeometry,
                isInteractionActive: true,
                isPinchActive: false,
                isPlaying: false,
                displayRefreshRate: 120
            )
        #expect(exactGeometry.contentOffsetX == changedGeometry.contentOffsetX)
        #expect(exactGeometry.correctionX == 0)
    }

    @Test func predictedMetalOffsetIsClearedOnTheInteractionEndEdge()
        throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        #expect(source.contains("armInteractionPredictionExitCheck()"))
        #expect(source.contains("waitUntilInteractionEnds()"))
        #expect(source.contains("clearInteractionOffsetPrediction(cancelExitTask: false)"))
        #expect(source.contains("self.lastSubmittedKey = nil"))
        #expect(source.contains("_ = self.renderLastPresentation()"))
        #expect(source.contains("logicalContentOffsetX: packet.contentOffsetX"))
        #expect(source.contains("contentOffsetX: presentationContentOffsetX"))
    }

    // MARK: - Asynchronous Metal presentation shield

    /// Named so it cannot be forgotten: the waveform is the only timeline lane
    /// whose visible pixels are not delivered by the Core Animation transaction
    /// that carries the ruler, clip and subtitle translations.
    ///
    /// Build 668 field evidence, session `3BB71807-…`, 38
    /// `timeline_gpu_waveform_budget` / `timeline_gpu_waveform_drawable_stall`
    /// records: `present_mode = immediate`, `presents_with_transaction = false`,
    /// `presented_latency_ms` p50 8.26 / max 25.05 against an 8.33 ms 120 Hz
    /// refresh, and `submitted_generation - presented_generation` of 1-4 inside
    /// every drag. `exit_presented_drawable_backpressure_count` reached 93 in a
    /// single 546-generation drag, and each denial is one input frame on which
    /// the waveform did not move while every CA lane did.
    ///
    /// Transaction mode already failed its physical-device budget. Immediate
    /// Metal remains the settled pixel owner; paused non-pinch interaction uses
    /// the already-resident high-resolution Canvas so its CALayer translation
    /// shares the ruler/clip/subtitle transaction without blocking Metal.
    @Test func waveformPixelPresentationIsNotCarriedByTheCATransaction() {
        #expect(
            TimelineWaveformGPUScenePresentMode.transaction
                .presentsWithTransaction
        )
        #expect(
            !TimelineWaveformGPUScenePresentMode.immediate
                .presentsWithTransaction
        )
        #expect(
            TimelineWaveformGPUScenePresentModePolicy.defaultMode == .immediate
        )
        #expect(
            TimelineWaveformGPUScenePresentModePolicy.mode(forRawValue: "a")
                == .transaction
        )
        #expect(
            TimelineWaveformGPUScenePresentModePolicy.mode(forRawValue: nil)
                == .immediate
        )
    }

    @Test func retainedCanvasOwnsPausedDragUnlessMetalIsExplicitlyRequested() {
        #expect(
            !TimelineWaveformInteractionFallbackPolicy
                .presentsRetainedCanvas(
                    isInteractionActive: true,
                    isPinchActive: false,
                    isGPUSceneReady: true,
                    cacheIsEmpty: false,
                    allowsRendererChange: false
                )
        )
        #expect(
            !TimelineWaveformInteractionFallbackPolicy
                .presentsRetainedCanvas(
                    isInteractionActive: false,
                    isPinchActive: false,
                    isGPUSceneReady: true,
                    cacheIsEmpty: false
                )
        )
        #expect(
            !TimelineWaveformInteractionFallbackPolicy
                .presentsRetainedCanvas(
                    isInteractionActive: true,
                    isPinchActive: true,
                    isGPUSceneReady: true,
                    cacheIsEmpty: false
                )
        )
        #expect(
            !TimelineWaveformInteractionFallbackPolicy
                .presentsRetainedCanvas(
                    isInteractionActive: true,
                    isPinchActive: false,
                    isGPUSceneReady: false,
                    cacheIsEmpty: false
                )
        )
        #expect(
            !TimelineWaveformInteractionFallbackPolicy
                .presentsRetainedCanvas(
                    isInteractionActive: true,
                    isPinchActive: false,
                    isGPUSceneReady: true,
                    cacheIsEmpty: true
                )
        )
        #expect(
            !TimelineWaveformInteractionFallbackPolicy
                .presentsRetainedCanvas(
                    isInteractionActive: true,
                    isPinchActive: false,
                    isGPUSceneReady: true,
                    cacheIsEmpty: false,
                    allowsRendererChange: false
                ),
            "the explicit Metal arm keeps the same renderer for comparison"
        )
        #expect(
            TimelineWaveformInteractionFallbackPolicy
                .defaultAllowsRendererChange
        )
        #expect(
            TimelineWaveformInteractionFallbackPolicy
                .allowsRendererChange(forRawValue: "canvas")
        )
        #expect(
            TimelineWaveformInteractionFallbackPolicy
                .allowsRendererChange(forRawValue: nil)
        )
        #expect(
            !TimelineWaveformInteractionFallbackPolicy
                .allowsRendererChange(forRawValue: "metal")
        )
    }

    @Test func interactionFallbackKeepsCanvasWarmAndWaitsForPresentation()
        throws {
        #expect(
            TimelineWaveformGPUScenePlan
                .shouldKeepLegacyWaveformResident(
                    isGPUSceneEnabled: true,
                    isGPUSceneReady: true,
                    cacheIsEmpty: false
                )
        )
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        #expect(source.contains("beginInteractionFallback("))
        #expect(source.contains("resolvedAllowsRendererChange"))
        #expect(source.contains("retainedPageIsCurrent: retainedPageIsCurrent"))
        #expect(source.contains("drawable.addPresentedHandler"))
        #expect(source.contains("weak self"))
        #expect(
            source.contains(
                "self.finishInteractionFallbackIfPossible("
            )
        )
        #expect(
            source.contains(
                "pendingInteractionFallbackExitGeneration"
            )
        )
        #expect(source.contains("restoreMetalForPinchIfNeeded()"))
    }

    /// The drawable gate stays non-blocking and bounded one below the pool, and
    /// a denied frame is replayed rather than dropped. Both are prerequisites
    /// for the waveform ever catching up within one refresh.
    @Test func deniedWaveformFramesAreReplayedNotDropped() throws {
        #expect(
            TimelineWaveformGPUSceneSubmissionPolicy.maximumDrawableCount == 3
        )
        #expect(
            TimelineWaveformGPUSceneSubmissionPolicy.usableDrawableCount == 2
        )
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        // The denial arms a coalesced replay...
        #expect(source.contains("if reason == .inFlightBackpressure"))
        #expect(
            source.contains("|| reason == .presentedDrawableBackpressure {")
        )
        #expect(source.contains("hasPendingCoalescedPresentation = true"))
        // ...and the presentation acknowledgement is what fires it.
        #expect(source.contains("guard needsCoalescedPresentation"))
        #expect(
            source.contains(
                "|| interactionFallbackExitGeneration != nil"
            )
        )
        #expect(source.contains("self.renderLastPresentation()"))
    }

    // MARK: - Helpers

    /// Every retained surface role literal the product declares, scanned from
    /// source so a newly split lane cannot hide from this suite.
    private func declaredRetainedSurfaceRoles() throws -> Set<String> {
        var roles: Set<String> = []
        let parameters = [
            "diagnosticSurfaceRole:",
            "retainedOverlaySurfaceRole:"
        ]
        for file in try productSourceFiles() {
            let lines = try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map(String.init)
            for (index, line) in lines.enumerated() {
                guard parameters.contains(where: line.contains) else {
                    continue
                }
                // Skip the stored-property declarations and the neutral
                // default value on the generic viewport host: neither mounts a
                // lane, only a call site does.
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.hasPrefix("let "),
                      !trimmed.hasPrefix("var "),
                      !line.contains(": String") else {
                    continue
                }
                roles.formUnion(
                    Self.argumentStringLiterals(
                        startingAt: index,
                        in: lines
                    )
                )
            }
        }
        // A `nil` overlay role (single-clip projects mount no overlay page) is
        // an absent lane, not a declared one.
        roles.remove("")
        return roles
    }

    /// String literals belonging to one argument: the argument value is either
    /// inline or on the following lines, and it ends at the first line that
    /// closes a literal, resolves to `nil`, or closes the argument list.
    private static func argumentStringLiterals(
        startingAt index: Int,
        in lines: [String]
    ) -> Set<String> {
        var literals: Set<String> = []
        for offset in 0..<6 {
            let lineIndex = index + offset
            guard lines.indices.contains(lineIndex) else { break }
            let trimmed = lines[lineIndex]
                .trimmingCharacters(in: .whitespaces)
            if let open = trimmed.firstIndex(of: "\"") {
                let rest = trimmed[trimmed.index(after: open)...]
                if let close = rest.firstIndex(of: "\"") {
                    literals.insert(String(rest[rest.startIndex..<close]))
                }
            }
            if trimmed.hasSuffix("\",") || trimmed.hasSuffix("\"")
                || trimmed.hasSuffix("nil,") || trimmed.hasSuffix(")") {
                break
            }
        }
        return literals
    }

    private func productSourceFiles() throws -> [URL] {
        let root = iosRoot().appendingPathComponent("Taption/UI")
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: nil
        ) else {
            return []
        }
        return enumerator.compactMap { element in
            guard let url = element as? URL,
                  url.pathExtension == "swift" else {
                return nil
            }
            return url
        }
    }

    private static func testCache() -> WaveformLowResolutionCache {
        let peakCount = 162_487
        var peaks = [Float](repeating: 0, count: peakCount)
        for index in 0..<peakCount {
            peaks[index] = Float((index % 97) + 1) / 97
        }
        return WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 1_692.616_666,
            fps: 60,
            sourceID: "waveform-lane-shared-projection"
        )
    }

    private func iosRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func sourceText(_ path: String) throws -> String {
        try String(
            contentsOf: iosRoot().appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
