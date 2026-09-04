import CoreGraphics
import Foundation
import TaptionEditorTestSupport
import UIKit

#if DEBUG
extension ContentViewModel {
    struct EditingLatencyMatrixSeedResult {
        let caseCount: Int
        let openCaseCount: Int
        let highSignalCaseCount: Int
    }

    /// The strongest presentation generation currently exposed to this
    /// model-owned runner without reaching into a view/controller instance.
    /// `sampleCount` advances only when the mounted retained subtitle surface
    /// actually applies a new layer transform, while the product transaction
    /// generation binds that transform to the exact measured input action. A
    /// CADisplayLink tick, unrelated playback tick, wrong surface or unchanged
    /// target leaves at least one side unchanged and cannot pass Tier B.
    /// Lanes that mutate another surface intentionally remain OPEN until that
    /// owner exposes its own provider (Metal can also supply presentedTime).
    func makeEditingLatencyTierBProbe(
        caseID: String,
        maximumFramesPerSecond: Int? = nil
    ) -> EditingLatencyTierBProbe {
        EditingLatencyTierBProbe(
            caseID: caseID,
            maximumFramesPerSecond:
                maximumFramesPerSecond
                ?? UIScreen.main.maximumFramesPerSecond,
            presentationGenerationProvider: {
                let snapshot =
                    TimelineRetainedContentPresentationProbe.shared.snapshot(
                        surfaceRole: "subtitle_frame_track"
                    )
                guard snapshot.sampleCount > 0
                        || snapshot.liveTickCallCount > 0
                        || snapshot.settleTransformCount > 0 else {
                    return nil
                }
                return EditingLatencyPresentedGenerationObservation(
                    source:
                        "retained_subtitle_frame_track_transform+timeline_input_transaction",
                    generation: snapshot.sampleCount,
                    inputPublicationGeneration:
                        snapshot.appliedInputPresentationGeneration
                )
            }
        )
    }

    func performEditingLatencyTierBSeedCases(
        segment: SubtitleSegment,
        sourceRows: [SubtitleSegment],
        totalFrames: Int,
        triangleZoomScale: Double,
        viewportWidth: CGFloat,
        boundaryTierASamplesMS: [Double],
        moveTierASamplesMS: [Double],
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> EditingLatencyMatrixSeedResult {
        let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        let layout = TimelineViewportLayout.make(
            viewportWidth: viewportWidth,
            currentFrame: segmentRange.upperBound,
            totalFrames: totalFrames,
            zoomState: TimelineZoomState(scale: triangleZoomScale)
        )
        let originalSubtitles = subtitles
        timelineInteraction.zoomToScale(
            triangleZoomScale,
            probeSource: "beta_device_test.seed"
        )

        let boundaryResult = await measureEditingLatencyTierBBoundarySeed(
            segment: segment,
            sourceRows: sourceRows,
            totalFrames: totalFrames,
            viewportWidth: viewportWidth,
            layout: layout
        )
        let boundaryPassed = logEditingLatencyCase(
            caseID: "E1",
            name: "Boundary drag trim start/end",
            startState: "selected_row_triangle_zoom_viewing",
            tierASamplesMS: boundaryTierASamplesMS,
            tierB: boundaryResult,
            inputTickCount: 24,
            documentMutationCount: subtitles == originalSubtitles ? 0 : 1,
            configuration: configuration,
            proofLogger: proofLogger
        )

        let moveResult = await measureEditingLatencyTierBMoveSeed(
            segment: segment,
            sourceRows: sourceRows,
            totalFrames: totalFrames,
            viewportWidth: viewportWidth,
            layout: layout
        )
        let movePassed = logEditingLatencyCase(
            caseID: "E2",
            name: "Whole-subtitle move drag",
            startState: "selected_row_triangle_zoom_viewing",
            tierASamplesMS: moveTierASamplesMS,
            tierB: moveResult,
            inputTickCount: 24,
            documentMutationCount: subtitles == originalSubtitles ? 0 : 1,
            configuration: configuration,
            proofLogger: proofLogger
        )

        let openCaseCount = (boundaryPassed ? 0 : 1) + (movePassed ? 0 : 1)
        let highSignalCaseCount = [
            boundaryResult,
            moveResult
        ].filter {
            $0.frameTiming.overBudgetCount > 0
        }.count
        let fields: [String: AutomationLogValue] = [
            "case_count": .int(2),
            "open_case_count": .int(openCaseCount),
            "high_signal_case_count": .int(highSignalCaseCount),
            "tier_b_proxy": .string(
                "input_to_retained_surface_generation_at_display_boundary"
            ),
            "manual_photon_confirmation_required": .bool(true),
            "status": .string(openCaseCount == 0 ? "ok" : "open")
        ]
        logAutomation("editing_latency_matrix_seed_completed", fields: fields)
        proofLogger.log("editing_latency_matrix_seed_completed", fields: fields)
        return EditingLatencyMatrixSeedResult(
            caseCount: 2,
            openCaseCount: openCaseCount,
            highSignalCaseCount: highSignalCaseCount
        )
    }

    private func measureEditingLatencyTierBBoundarySeed(
        segment: SubtitleSegment,
        sourceRows: [SubtitleSegment],
        totalFrames: Int,
        viewportWidth: CGFloat,
        layout: TimelineViewportLayout
    ) async -> EditingLatencyTierBResult {
        let probe = makeEditingLatencyTierBProbe(caseID: "E1")
        await probe.start()
        let manager = SubtitleFrameTrackGestureManager()
        manager.beginBoundaryDrag(
            segmentID: segment.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: sourceRows,
            videoState: videoState
        )
        for sampleIndex in 0..<24 {
            let progress = CGFloat(sampleIndex % 12) / 11
            let targetFrame = layout.frame(
                atViewportX: viewportWidth * (0.40 + progress * 0.20),
                totalFrames: totalFrames
            )
            let expected = probe.recordInputEvent()
            manager.updateBoundaryDrag(
                segmentID: segment.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: targetFrame,
                subtitles: sourceRows,
                videoState: videoState,
                totalFrames: totalFrames,
                speechRanges: waveformSpeechRanges,
                cutCandidates: timelineCutBoundaryCandidates,
                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
            probe.bindInputToPresentationGeneration(
                inputGeneration: expected,
                targetInputPublicationGeneration:
                    TimelineInputFramePresentationTransaction.shared.generation
            )
            _ = await probe.waitForInputCommit(expectedSampleCount: expected)
        }
        manager.cancelBoundaryDrag()
        return probe.stop()
    }

    private func measureEditingLatencyTierBMoveSeed(
        segment: SubtitleSegment,
        sourceRows: [SubtitleSegment],
        totalFrames: Int,
        viewportWidth: CGFloat,
        layout: TimelineViewportLayout
    ) async -> EditingLatencyTierBResult {
        let probe = makeEditingLatencyTierBProbe(caseID: "E2")
        await probe.start()
        let manager = SubtitleFrameTrackGestureManager()
        manager.beginSegmentMove(
            segmentID: segment.id,
            subtitles: sourceRows,
            videoState: videoState
        )
        for sampleIndex in 0..<24 {
            let progress = CGFloat(sampleIndex % 12) / 11
            let targetFrame = layout.frame(
                atViewportX: viewportWidth * (0.40 + progress * 0.20),
                totalFrames: totalFrames
            )
            let expected = probe.recordInputEvent()
            manager.updateSegmentMove(
                segmentID: segment.id,
                targetStartFrame: targetFrame,
                subtitles: sourceRows,
                videoState: videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
            probe.bindInputToPresentationGeneration(
                inputGeneration: expected,
                targetInputPublicationGeneration:
                    TimelineInputFramePresentationTransaction.shared.generation
            )
            _ = await probe.waitForInputCommit(expectedSampleCount: expected)
        }
        manager.cancelSegmentMove()
        return probe.stop()
    }

    @discardableResult
    func logEditingLatencyCase(
        caseID: String,
        name: String,
        startState: String,
        tierASamplesMS: [Double],
        tierB: EditingLatencyTierBResult,
        inputTickCount: Int,
        documentMutationCount: Int,
        d1FullRebuildCount: Int = 0,
        tierC: EditingLatencyTierCSummary? = nil,
        coverageMode: String = "automated_internal_input_proxy",
        forcedOpenReason: String? = nil,
        additionalFields: [String: AutomationLogValue] = [:],
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) -> Bool {
        let tierA = EditingLatencyDistributionSummary.make(samplesMS: tierASamplesMS)
        let tierAPassed = tierA.sampleCount > 0
            && tierA.p95Milliseconds
                <= InteractionFrameBudgetPolicy.budgetMilliseconds()
        let tierBPassed = tierB.passesVisiblePresentation(
            expectedInputCount: inputTickCount
        )
            && tierB.frameTiming.overBudgetCount == 0
            && tierB.maximumFramesPerSecond
                >= InteractionFrameBudgetPolicy.visiblePresentationRefreshHz
        let passed = tierAPassed
            && tierBPassed
            && documentMutationCount == 0
            && d1FullRebuildCount == 0
            && forcedOpenReason == nil
        let feltLagSignal = tierAPassed && tierB.frameTiming.overBudgetCount > 0
        let thermalState = Self.editingLatencyThermalStateLabel(ProcessInfo.processInfo.thermalState)
        var fields = betaDeviceTestFields(configuration: configuration)
        fields.merge([
            "case_id": .string(caseID),
            "case_name": .string(name),
            "start_state": .string(startState),
            "coverage_mode": .string(coverageMode),
            "fixture_duration_sec": .double(1_800),
            "fixture_subtitle_count": .int(1_000),
            "fixture_clip_count": .int(300),
            "version": .string(AppVersion.bundleShortVersion),
            "build": .string(AppVersion.bundleBuildNumber),
            "editor_viewport_windowing_enabled": .bool(EditorViewportWindowingFeature.isEnabled),
            "thermal_start": .string(thermalState),
            "tier_a_sample_count": .int(tierA.sampleCount),
            "tier_a_p50_ms": .double(tierA.p50Milliseconds),
            "tier_a_p95_ms": .double(tierA.p95Milliseconds),
            "tier_a_max_ms": .double(tierA.maximumMilliseconds),
            "tier_a_budget_ms": .double(InteractionFrameBudgetPolicy.budgetMilliseconds()),
            "tier_a_passed": .bool(tierAPassed),
            "tier_b_proxy": .string(
                "input_to_retained_surface_generation_at_display_boundary"
            ),
            "tier_b_input_sample_count": .int(tierB.inputLatency.sampleCount),
            "tier_b_input_p50_ms": .double(tierB.inputLatency.p50Milliseconds),
            "tier_b_input_p95_ms": .double(tierB.inputLatency.p95Milliseconds),
            "tier_b_input_max_ms": .double(tierB.inputLatency.maximumMilliseconds),
            "tier_b_worst_hitch_ms": .double(tierB.inputLatency.maximumMilliseconds),
            "tier_b_input_timeout_count": .int(tierB.inputTimeoutCount),
            "tier_b_visible_budget_ms": .double(
                InteractionFrameBudgetPolicy.visiblePresentationMilliseconds
            ),
            "tier_b_visible_p95_passed": .bool(
                tierB.inputLatency.p95Milliseconds
                    <= InteractionFrameBudgetPolicy.visiblePresentationMilliseconds
            ),
            "tier_b_input_over_budget_count": .int(
                tierB.inputPresentationOverBudgetCount
            ),
            "tier_b_generation_source": .string(
                tierB.presentationGenerationSource.isEmpty
                    ? "unavailable"
                    : tierB.presentationGenerationSource
            ),
            "tier_b_issued_generation_count": .int(
                tierB.issuedInputGenerationCount
            ),
            "tier_b_presentation_acknowledged_generation_count": .int(
                tierB.displayBoundaryAcknowledgedGenerationCount
            ),
            "tier_b_unacknowledged_generation_count": .int(
                tierB.unacknowledgedGenerationCount
            ),
            "tier_b_generation_mismatch_count": .int(
                tierB.displayBoundaryGenerationMismatchCount
            ),
            "tier_b_generation_unavailable_count": .int(
                tierB.presentationGenerationUnavailableCount
            ),
            "tier_b_input_bound_generation_unavailable_count": .int(
                tierB.inputBoundGenerationUnavailableCount
            ),
            "tier_b_generation_presentation_matched": .bool(
                tierB.displayBoundaryGenerationMatched
            ),
            "tier_b_dropped_frame_count": .int(
                tierB.inputPresentationOverBudgetCount
            ),
            "tier_b_raw_cadisplaylink_over_budget_interval_count": .int(
                tierB.frameTiming.overBudgetCount
            ),
            "tier_b_longest_stall_ms": .double(tierB.frameTiming.frameTimeMaxMilliseconds),
            "tier_b_frame_interval_p95_ms": .double(tierB.frameTiming.frameTimeP95Milliseconds),
            "tier_b_maximum_refresh_hz": .int(tierB.maximumFramesPerSecond),
            "tier_b_refresh_held": .bool(tierB.refreshHeld),
            "tier_b_body_eval_count": .int(tierB.counters.bodyEvalCount),
            "tier_b_top_body_eval_surface": .string(tierB.counters.topBodyEvalSurface),
            "tier_b_body_eval_counts_by_surface": .string(tierB.counters.bodyEvalCountsSummary),
            "tier_b_main_hops_per_tick": .double(tierB.mainHopsPerTick(inputTickCount: inputTickCount)),
            "tier_b_allocated_main_hop_ratio": .double(tierB.allocatedMainHopRatio),
            "tier_b_passed": .bool(tierBPassed),
            "tier_c_status": .string(tierC == nil ? "not_requested" : "measured"),
            "tier_c_sample_count": .int(tierC?.sampleCount ?? 0),
            "tier_c_cpu_p50_percent": .double(tierC?.cpu.p50Milliseconds ?? 0),
            "tier_c_cpu_p95_percent": .double(tierC?.cpu.p95Milliseconds ?? 0),
            "tier_c_rss_start_bytes": .int(tierC?.rssStartBytes ?? 0),
            "tier_c_rss_end_bytes": .int(tierC?.rssEndBytes ?? 0),
            "tier_c_rss_peak_bytes": .int(tierC?.rssPeakBytes ?? 0),
            "tier_c_thermal_start": .string(tierC?.thermalStart ?? "not_measured"),
            "tier_c_thermal_end": .string(tierC?.thermalEnd ?? "not_measured"),
            "tier_c_thermal_worst": .string(tierC?.thermalWorst ?? "not_measured"),
            "document_mutation": .int(documentMutationCount),
            "d1_full_rebuild_count": .int(d1FullRebuildCount),
            "d1_timing_rebuild_count": .int(0),
            "d1_cancel_rebuild_count": .int(0),
            "d1_delete_rebuild_count": .int(0),
            "d1_add_rebuild_count": .int(0),
            "felt_lag_signal_tier_a_pass_tier_b_drop": .bool(feltLagSignal),
            "manual_photon_confirmation_required": .bool(true),
            "verdict_reason": .string(forcedOpenReason ?? (passed ? "all_automated_gates_passed" : "automated_gate_open")),
            "verdict": .string(passed ? "PASS" : "OPEN"),
            "status": .string(passed ? "ok" : "open")
        ]) { _, new in new }
        fields.merge(additionalFields) { _, new in new }
        logAutomation("editing_latency_case", fields: fields)
        proofLogger.log("editing_latency_case", fields: fields)
        return passed
    }

    nonisolated static func editingLatencyThermalStateLabel(
        _ state: ProcessInfo.ThermalState
    ) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }
}
#endif
