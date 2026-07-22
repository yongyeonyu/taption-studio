import Combine
import CoreGraphics
import Foundation
import UIKit

#if DEBUG
extension ContentViewModel {
    func performInteractionPerformanceBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var projectLoadTierCAccumulator = EditingLatencyTierCAccumulator()
        projectLoadTierCAccumulator.record(
            sample: PlaybackResourceSampler.sample(),
            thermalState: Self.editingLatencyThermalStateLabel(ProcessInfo.processInfo.thermalState)
        )
        let projectLoadProbe = EditingLatencyTierBProbe(
            caseID: "project_load",
            maximumFramesPerSecond: UIScreen.main.maximumFramesPerSecond
        )
        await projectLoadProbe.start()
        let projectLoadExpectedSampleCount = projectLoadProbe.recordInputEvent()
        let projectLoadStartedUptime = ProcessInfo.processInfo.systemUptime
        let prepared = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        let waveformSettled = await waitForInteractionPerformanceWaveform(timeoutSeconds: 45)
        _ = await projectLoadProbe.waitForInputCommit(
            expectedSampleCount: projectLoadExpectedSampleCount,
            timeoutSeconds: 1
        )
        let projectLoadElapsedMS = max(
            0,
            ProcessInfo.processInfo.systemUptime - projectLoadStartedUptime
        ) * 1_000
        projectLoadTierCAccumulator.record(
            sample: PlaybackResourceSampler.sample(),
            thermalState: Self.editingLatencyThermalStateLabel(ProcessInfo.processInfo.thermalState)
        )
        let projectLoadTierB = projectLoadProbe.stop()
        let sourceSubtitleCount = subtitles.filter { !$0.isGap }.count
        let subtitleCountPassed = prepared.usedPairedSubtitle && sourceSubtitleCount == 1_000
        let refreshRatePassed = UIScreen.main.maximumFramesPerSecond >= 120
        let viewportWindowingEnabled = EditorViewportWindowingFeature.isEnabled

        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields.merge([
            "workflow": .string("interaction_performance"),
            "fixture_duration_sec": .double(configuration.duration),
            "subtitle_count": .int(sourceSubtitleCount),
            "expected_subtitle_count": .int(1_000),
            "waveform_settled": .bool(waveformSettled),
            "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond),
            "editor_viewport_windowing_enabled": .bool(viewportWindowingEnabled),
            "stage": .string("started")
        ]) { _, new in new }
        logAutomation("beta_device_test_interaction_performance_started", fields: startedFields)
        proofLogger.log("beta_device_test_interaction_performance_started", fields: startedFields)

        logBetaDeviceTestAssertion(
            "interaction_performance_fixture",
            passed: subtitleCountPassed && refreshRatePassed,
            fields: [
                "paired_subtitle_used": .bool(prepared.usedPairedSubtitle),
                "subtitle_count": .int(sourceSubtitleCount),
                "duration_sec": .double(videoState.duration),
                "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond),
                "waveform_settled": .bool(waveformSettled)
            ],
            proofLogger: proofLogger
        )

        guard subtitleCountPassed else {
            var failedFields = startedFields
            failedFields["assertion_failure_count"] = .int(1)
            failedFields["status"] = .string("failed")
            logAutomation("beta_device_test_completed", fields: failedFields)
            proofLogger.log("beta_device_test_completed", fields: failedFields)
            return
        }

        let fps = videoState.normalizedFPS
        let totalFrames = max(videoState.totalFrames, FrameClockSync.frame(for: 1_800, fps: fps, mode: .nearest))
        let clipFixture = interactionPerformanceClipFixture(
            mediaURL: configuration.mediaURL,
            totalFrames: totalFrames,
            fps: fps,
            clipCount: 300
        )
        nleTimelineClips = clipFixture
        nleTimelinePrimaryFPS = fps

        let coldTimelineResult = interactionPerformanceTimelineCalculationSamples(iterations: 24)
        let coldTimelineSamples = coldTimelineResult.samplesMS
        let coldTimelineP95 = Self.interactionPerformancePercentile(
            coldTimelineSamples.sorted(),
            percentile: 0.95
        )
        logInteractionPerformanceSamples(
            event: "interaction_performance_subtitle_calculation",
            samplesMS: coldTimelineSamples,
            fields: [
                "subtitle_count": .int(sourceSubtitleCount),
                "timeline_row_count": .int(timelineSubtitles.count),
                "iteration_count": .int(coldTimelineSamples.count),
                "cache_mode": .string("forced_cold_rebuild")
            ],
            proofLogger: proofLogger
        )
        logInteractionPerformanceTimelineCacheProfiles(
            coldTimelineResult.buildProfiles,
            subtitleCount: sourceSubtitleCount,
            proofLogger: proofLogger
        )

        var acceptanceFailureCount = coldTimelineP95 <= (1_000.0 / 120.0) ? 0 : 1
        let spliceProbe = interactionPerformanceTimelineSpliceProbe()
        if !spliceProbe.passed {
            acceptanceFailureCount += 1
        }
        let spliceFields: [String: AutomationLogValue] = [
            "timing_rebuild_count": .int(spliceProbe.timingRebuildCount),
            "cancel_rebuild_count": .int(spliceProbe.cancelRebuildCount),
            "delete_rebuild_count": .int(spliceProbe.deleteRebuildCount),
            "add_rebuild_count": .int(spliceProbe.addRebuildCount),
            "unsupported_rebuild_count": .int(spliceProbe.unsupportedRebuildCount),
            "supported_rebuild_count": .int(spliceProbe.supportedRebuildCount),
            "status": .string(spliceProbe.passed ? "ok" : "failed")
        ]
        logAutomation("interaction_performance_timeline_splice_probe", fields: spliceFields)
        proofLogger.log("interaction_performance_timeline_splice_probe", fields: spliceFields)

        let keyboardResult = interactionPerformanceKeyboardSamples(iterations: 400)
        if keyboardResult.controllerPublishCount != 0 {
            acceptanceFailureCount += 1
        }
        logInteractionPerformanceSamples(
            event: "interaction_performance_keyboard_input",
            samplesMS: keyboardResult.samplesMS,
            fields: [
                "input_count": .int(keyboardResult.samplesMS.count),
                "navigation_controller_publish_count": .int(keyboardResult.controllerPublishCount),
                "synchronization_publish_count": .int(keyboardResult.synchronizationPublishCount),
                "input_path": .string("synchronized_text_and_utf16_caret")
            ],
            proofLogger: proofLogger
        )

        var postCommitTimelineRefreshMS: Double?
        if let editedID = subtitles.dropFirst(subtitles.count / 2).first?.id,
           let originalText = subtitle(for: editedID)?.text {
            let commitStart = ProcessInfo.processInfo.systemUptime
            updateSubtitleText(for: editedID, to: originalText + " 입력반응")
            let commitMS = Self.interactionPerformanceElapsedMS(since: commitStart)
            logInteractionPerformanceSamples(
                event: "interaction_performance_keyboard_model_commit",
                samplesMS: [commitMS],
                fields: [
                    "subtitle_count": .int(subtitles.count),
                    "commit_mode": .string("single_debounced_commit")
                ],
                proofLogger: proofLogger
            )
            let refreshStart = ProcessInfo.processInfo.systemUptime
            _ = timelineDerivedState()
            let refreshMS = Self.interactionPerformanceElapsedMS(since: refreshStart)
            postCommitTimelineRefreshMS = refreshMS
            if refreshMS > 1 {
                acceptanceFailureCount += 1
            }
            logInteractionPerformanceSamples(
                event: "interaction_performance_keyboard_timeline_refresh",
                samplesMS: [refreshMS],
                fields: [
                    "subtitle_count": .int(subtitles.count),
                    "refresh_mode": .string("post_text_commit")
                ],
                proofLogger: proofLogger
            )
            _ = undoSubtitleEdit()
        }

        let zoomScales = interactionPerformanceZoomScales(
            totalDuration: max(configuration.duration, videoState.duration),
            detailWindowDuration: editorInterfaceSettings.zoomWindowDurationSeconds,
            stepCount: 5
        )
        let viewportWidth: CGFloat = 1_024
        let sourceRows = timelineSubtitles
        let editorViewportIndex = SubtitleEditorViewportIndex(subtitles: sourceRows)
        let editorViewportOffsetY = max(0, editorViewportIndex.contentHeight * 0.5 - 384)
        var editorViewportSamplesMS: [Double] = []
        editorViewportSamplesMS.reserveCapacity(240)
        var editorMaterializedRange = 0..<sourceRows.count
        for _ in 0..<240 {
            let sampleStarted = ProcessInfo.processInfo.systemUptime
            editorMaterializedRange = SubtitleEditorViewportWindowPolicy.resolve(
                index: editorViewportIndex,
                contentOffsetY: editorViewportOffsetY,
                viewportHeight: 768,
                previousRange: editorMaterializedRange,
                isMovementSettled: true,
                lastMovementDirection: .towardLaterRows,
                isWindowingEnabled: viewportWindowingEnabled
            )
            editorViewportSamplesMS.append(Self.interactionPerformanceElapsedMS(since: sampleStarted))
        }
        let editorWindowBounded = viewportWindowingEnabled
            ? editorMaterializedRange.count < sourceRows.count
            : editorMaterializedRange.count == sourceRows.count
        if !editorWindowBounded {
            acceptanceFailureCount += 1
        }
        logInteractionPerformanceSamples(
            event: "interaction_performance_editor_viewport_resolution",
            samplesMS: editorViewportSamplesMS,
            fields: [
                "editor_viewport_windowing_enabled": .bool(viewportWindowingEnabled),
                "timeline_row_count": .int(sourceRows.count),
                "current_materialized_editor_row_count": .int(editorMaterializedRange.count),
                "viewport_height": .double(768),
                "window_bounded": .bool(editorWindowBounded)
            ],
            proofLogger: proofLogger
        )

        // Owner-requested 0...50% overview proof. This drives the published
        // viewport offset so the real SwiftUI timeline receives each input;
        // Tier B measures event-to-next-display-link while the launch-frozen
        // A/B flag can restore the old per-block rendering in the same binary.
        let originalLowZoomProbeScale = timelineZoomScale
        let originalLowZoomProbeOffset = timelineViewportContentOffsetX
        let lowZoomProbeScale = pow(TimelineZoomState.maximumScale, 0.50)
        timelineZoomScale = lowZoomProbeScale
        timelineViewportContentOffsetX = 0
        try? await Task.sleep(nanoseconds: 250_000_000)
        let lowZoomProbe = EditingLatencyTierBProbe(
            caseID: "LZ1",
            maximumFramesPerSecond: UIScreen.main.maximumFramesPerSecond
        )
        await lowZoomProbe.start()
        var lowZoomTierASamplesMS: [Double] = []
        lowZoomTierASamplesMS.reserveCapacity(48)
        for index in 0..<48 {
            let expected = lowZoomProbe.recordInputEvent()
            let sampleStarted = ProcessInfo.processInfo.systemUptime
            timelineViewportContentOffsetX = -Double(index + 1) * 640
            lowZoomTierASamplesMS.append(Self.interactionPerformanceElapsedMS(since: sampleStarted))
            _ = await lowZoomProbe.waitForInputCommit(expectedSampleCount: expected)
        }
        let lowZoomTierB = lowZoomProbe.stop()
        timelineZoomScale = originalLowZoomProbeScale
        timelineViewportContentOffsetX = originalLowZoomProbeOffset
        let lowZoomProbePassed = logEditingLatencyCase(
            caseID: "LZ1",
            name: "Low zoom overview timeline drag",
            startState: "paused_50_percent_read_only_overview",
            tierASamplesMS: lowZoomTierASamplesMS,
            tierB: lowZoomTierB,
            inputTickCount: lowZoomTierASamplesMS.count,
            documentMutationCount: 0,
            additionalFields: [
                "zoom_percent": .int(TimelineZoomState.displayPercent(forScale: lowZoomProbeScale)),
                "low_zoom_block_suppression_enabled": .bool(
                    SegmentTimelineLowZoomBlockVisibilityPolicy.isEnabled
                ),
                "subtitle_blocks_visible": .bool(
                    SegmentTimelineLowZoomBlockVisibilityPolicy.showsBlocks(zoomPercent: 50)
                )
            ],
            configuration: configuration,
            proofLogger: proofLogger
        )
        if !lowZoomProbePassed {
            acceptanceFailureCount += 1
        }
        let viewportPanBenchmark = runTimelineViewportPanPerformanceBenchmark(
            sourceRows: sourceRows,
            totalFrames: totalFrames,
            viewportWidth: viewportWidth,
            proofLogger: proofLogger
        )
        if !viewportPanBenchmark.passed {
            acceptanceFailureCount += 1
        }
        let dragSegment = subtitles[min(subtitles.count - 1, subtitles.count / 2)]
        let dragRange = FrameClockSync.segmentFrameRange(for: dragSegment, fps: fps)
        let originalSubtitles = subtitles
        let blocks = NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: clipFixture,
            totalFrames: totalFrames,
            selectedClipID: clipFixture[clipFixture.count / 2].id
        )
        var zoomFailureCount = 0
        var triangleInteractionFailureCount = 0
        var triangleBoundaryTierASamplesMS: [Double] = []
        var triangleMoveTierASamplesMS: [Double] = []

        for scale in zoomScales {
            timelineZoomScale = scale
            var viewportState = TimelineViewportState()
            let contentWidth = TimelineZoomState(scale: scale).contentWidth(fitting: viewportWidth)
            viewportState.centerOnFrame(
                dragRange.upperBound,
                totalFrames: totalFrames,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth
            )
            let layout = TimelineViewportLayout.make(
                viewportWidth: viewportWidth,
                currentFrame: dragRange.upperBound,
                totalFrames: totalFrames,
                zoomState: TimelineZoomState(scale: scale),
                viewportState: viewportState,
                followsPlaybackCentered: false,
                usesFixedCenterPlayhead: false
            )
            let visibleFrameRange = SubtitleSegmentRenderWindow.visibleFrameRangeWithViewportPadding(
                for: layout,
                totalFrames: totalFrames,
                viewportPaddingCount: 1
            )
            let visibleClipCount = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
                count: blocks.count,
                lowerBoundFrame: visibleFrameRange.lowerBound,
                upperBoundFrame: visibleFrameRange.upperBound,
                startFrameAt: { blocks[$0].timelineStartFrame },
                endFrameAt: { blocks[$0].timelineEndFrame }
            ).map { $0.count } ?? 0
            let materializedClipCount = NLEClipStripRenderWindow.indexRange(
                blocks: blocks,
                totalFrames: totalFrames,
                layout: layout
            ).map(\.count) ?? 0
            let subtitleVisibleRange = layout.visibleFrameRange(totalFrames: totalFrames)
            let subtitleMovementRange = viewportWindowingEnabled
                ? subtitleVisibleRange
                : SubtitleSegmentRenderWindow.visibleFrameRangeWithViewportPadding(
                    for: layout,
                    totalFrames: totalFrames
                )
            let visibleSubtitleCount = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
                count: sourceRows.count,
                lowerBoundFrame: subtitleVisibleRange.lowerBound,
                upperBoundFrame: subtitleVisibleRange.upperBound,
                startFrameAt: {
                    FrameClockSync.segmentFrameRange(for: sourceRows[$0], fps: fps).lowerBound
                },
                endFrameAt: {
                    FrameClockSync.segmentFrameRange(for: sourceRows[$0], fps: fps).upperBound
                }
            ).map(\.count) ?? 0
            let materializedSubtitleCount = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
                count: sourceRows.count,
                lowerBoundFrame: subtitleMovementRange.lowerBound,
                upperBoundFrame: subtitleMovementRange.upperBound,
                startFrameAt: {
                    FrameClockSync.segmentFrameRange(for: sourceRows[$0], fps: fps).lowerBound
                },
                endFrameAt: {
                    FrameClockSync.segmentFrameRange(for: sourceRows[$0], fps: fps).upperBound
                }
            ).map(\.count) ?? 0

            let manager = SubtitleFrameTrackGestureManager()
            manager.beginBoundaryDrag(
                segmentID: dragSegment.id,
                edge: .end,
                behavior: .singleEdge,
                subtitles: sourceRows,
                videoState: videoState
            )
            var boundarySamples: [Double] = []
            boundarySamples.reserveCapacity(120)
            for sampleIndex in 0..<120 {
                let progress = CGFloat(sampleIndex % 40) / 39
                let viewportX = viewportWidth * (0.38 + progress * 0.24)
                let targetFrame = layout.frame(atViewportX: viewportX, totalFrames: totalFrames)
                let sampleStarted = ProcessInfo.processInfo.systemUptime
                manager.updateBoundaryDrag(
                    segmentID: dragSegment.id,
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
                boundarySamples.append(Self.interactionPerformanceElapsedMS(since: sampleStarted))
            }
            manager.cancelBoundaryDrag()

            var segmentMoveSamples: [Double] = []
            if scale == zoomScales[0] {
                let segmentMoveManager = SubtitleFrameTrackGestureManager()
                segmentMoveManager.beginSegmentMove(
                    segmentID: dragSegment.id,
                    subtitles: sourceRows,
                    videoState: videoState
                )
                segmentMoveSamples.reserveCapacity(120)
                for sampleIndex in 0..<120 {
                    let progress = CGFloat(sampleIndex % 40) / 39
                    let viewportX = viewportWidth * (0.38 + progress * 0.24)
                    let targetFrame = layout.frame(atViewportX: viewportX, totalFrames: totalFrames)
                    let sampleStarted = ProcessInfo.processInfo.systemUptime
                    segmentMoveManager.updateSegmentMove(
                        segmentID: dragSegment.id,
                        targetStartFrame: targetFrame,
                        subtitles: sourceRows,
                        videoState: videoState,
                        totalFrames: totalFrames,
                        enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                        magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
                    )
                    segmentMoveSamples.append(Self.interactionPerformanceElapsedMS(since: sampleStarted))
                }
                segmentMoveManager.cancelSegmentMove()
            }

            var clipGhostSamples: [Double] = []
            clipGhostSamples.reserveCapacity(120)
            let selectedBlock = blocks[blocks.count / 2]
            for sampleIndex in 0..<120 {
                let translation = CGFloat((sampleIndex % 41) - 20) * 2
                let sampleStarted = ProcessInfo.processInfo.systemUptime
                _ = NLEClipBoundaryGhostPolicy.resolve(
                    edge: .trailing,
                    edgeFrame: selectedBlock.timelineEndFrame,
                    translationX: translation,
                    totalFrames: totalFrames,
                    contentWidth: layout.contentWidth,
                    lowerBoundFrame: selectedBlock.timelineStartFrame + 1,
                    upperBoundFrame: min(totalFrames, selectedBlock.timelineEndFrame + 180)
                )
                clipGhostSamples.append(Self.interactionPerformanceElapsedMS(since: sampleStarted))
            }

            var touchSamples: [Double] = []
            touchSamples.reserveCapacity(32)
            for sampleIndex in 0..<32 {
                let viewportX = viewportWidth * CGFloat(sampleIndex + 1) / 33
                let sampleStarted = ProcessInfo.processInfo.systemUptime
                _ = NLEDragSkimmingPolicy.frame(
                    atViewportX: viewportX,
                    layout: layout,
                    totalFrames: totalFrames,
                    surface: .globalCanvasDrag
                )
                touchSamples.append(Self.interactionPerformanceElapsedMS(since: sampleStarted))
            }

            let zoomPercent = Self.interactionPerformanceZoomPercent(scale: scale)
            let zoomPassed = boundarySamples.allSatisfy { $0.isFinite && $0 >= 0 }
                && clipGhostSamples.allSatisfy { $0.isFinite && $0 >= 0 }
                && touchSamples.allSatisfy { $0.isFinite && $0 >= 0 }
                && Self.interactionPerformancePercentile(boundarySamples.sorted(), percentile: 0.50) <= (1_000.0 / 120.0)
                && Self.interactionPerformancePercentile(boundarySamples.sorted(), percentile: 0.95) <= (1_000.0 / 120.0)
                && materializedClipCount == visibleClipCount
                && (viewportWindowingEnabled
                    ? materializedSubtitleCount == visibleSubtitleCount
                    : materializedSubtitleCount >= visibleSubtitleCount)
                && subtitles == originalSubtitles
            if !zoomPassed { zoomFailureCount += 1 }

            let sharedFields: [String: AutomationLogValue] = [
                "zoom_scale": .double(scale),
                "zoom_percent": .int(zoomPercent),
                "triangle_or_higher": .bool(scale + 0.0001 >= zoomScales[0]),
                "visible_frame_count": .int(max(0, visibleFrameRange.upperBound - visibleFrameRange.lowerBound)),
                "clip_count": .int(blocks.count),
                "current_materialized_clip_count": .int(materializedClipCount),
                "visible_clip_count": .int(visibleClipCount),
                "current_materialized_subtitle_count": .int(materializedSubtitleCount),
                "visible_subtitle_count": .int(visibleSubtitleCount),
                "editor_viewport_windowing_enabled": .bool(viewportWindowingEnabled),
                "subtitle_count": .int(sourceSubtitleCount),
                "timeline_row_count": .int(sourceRows.count)
            ]
            logInteractionPerformanceSamples(
                event: "interaction_performance_subtitle_boundary_drag",
                samplesMS: boundarySamples,
                fields: sharedFields,
                proofLogger: proofLogger
            )
            if scale == zoomScales[0] {
                triangleBoundaryTierASamplesMS = boundarySamples
                triangleMoveTierASamplesMS = segmentMoveSamples
                let triangleFields = sharedFields.merging([
                    "measurement_lane": .string("triangle_zoom"),
                    "proof_scope": .string("physical_device_gesture_engine_no_touch_to_photon")
                ]) { _, new in new }
                logInteractionPerformanceSamples(
                    event: "interaction_performance_triangle_subtitle_length_adjustment",
                    samplesMS: boundarySamples,
                    fields: triangleFields,
                    proofLogger: proofLogger
                )
                logInteractionPerformanceSamples(
                    event: "interaction_performance_triangle_subtitle_drag",
                    samplesMS: segmentMoveSamples,
                    fields: triangleFields,
                    proofLogger: proofLogger
                )

                let editModeResult = interactionPerformanceTriangleEditModeSamples(
                    segment: dragSegment,
                    sourceRows: sourceRows,
                    layout: layout,
                    viewportWidth: viewportWidth,
                    totalFrames: totalFrames
                )
                let editModeFields = triangleFields.merging([
                    "editing_mode_active": .bool(editModeResult.editingModeActive),
                    "keyboard_retention_active": .bool(editModeResult.keyboardRetentionActive),
                    "navigation_controller_publish_count": .int(editModeResult.controllerPublishCount),
                    "synchronization_publish_count": .int(editModeResult.synchronizationPublishCount),
                    "proof_scope": .string("physical_device_model_controller_no_swiftui_focus_or_touch_to_photon")
                ]) { _, new in new }
                logInteractionPerformanceSamples(
                    event: "interaction_performance_triangle_edit_mode_entry",
                    samplesMS: editModeResult.entrySamplesMS,
                    fields: editModeFields,
                    proofLogger: proofLogger
                )
                logInteractionPerformanceSamples(
                    event: "interaction_performance_triangle_edit_text_input",
                    samplesMS: editModeResult.textInputSamplesMS,
                    fields: editModeFields,
                    proofLogger: proofLogger
                )
                logInteractionPerformanceSamples(
                    event: "interaction_performance_triangle_edit_mode_subtitle_drag",
                    samplesMS: editModeResult.segmentMoveSamplesMS,
                    fields: editModeFields,
                    proofLogger: proofLogger
                )
                logInteractionPerformanceSamples(
                    event: "interaction_performance_triangle_edit_mode_subtitle_length_adjustment",
                    samplesMS: editModeResult.boundarySamplesMS,
                    fields: editModeFields,
                    proofLogger: proofLogger
                )
                let triangleSamples = [
                    boundarySamples,
                    segmentMoveSamples,
                    editModeResult.entrySamplesMS,
                    editModeResult.textInputSamplesMS,
                    editModeResult.segmentMoveSamplesMS,
                    editModeResult.boundarySamplesMS
                ]
                let trianglePassed = editModeResult.editingModeActive
                    && triangleSamples.allSatisfy { samples in
                        !samples.isEmpty
                            && samples.allSatisfy { $0.isFinite && $0 >= 0 }
                            && Self.interactionPerformancePercentile(
                                samples.sorted(),
                                percentile: 0.95
                            ) <= (1_000.0 / 120.0)
                    }
                    && subtitles == originalSubtitles
                if !trianglePassed {
                    triangleInteractionFailureCount += 1
                }
                logBetaDeviceTestAssertion(
                    "interaction_performance_triangle_editing",
                    passed: trianglePassed,
                    fields: [
                        "editing_mode_active": .bool(editModeResult.editingModeActive),
                        "sample_group_count": .int(triangleSamples.count),
                        "subtitle_document_unchanged": .bool(subtitles == originalSubtitles),
                        "frame_budget_ms": .double(1_000.0 / 120.0)
                    ],
                    proofLogger: proofLogger
                )
            }
            logInteractionPerformanceSamples(
                event: "interaction_performance_clip_drag",
                samplesMS: clipGhostSamples,
                fields: sharedFields,
                proofLogger: proofLogger
            )
            logInteractionPerformanceSamples(
                event: "interaction_performance_touch_mapping",
                samplesMS: touchSamples,
                fields: sharedFields,
                proofLogger: proofLogger
            )
        }

        let d3ZoomSweep = await runD3RetainedPlayheadZoomSweepBenchmark(
            scrubRange: (totalFrames / 4)..<(totalFrames * 3 / 4),
            totalFrames: totalFrames,
            viewportWidth: viewportWidth,
            configuration: configuration,
            proofLogger: proofLogger
        )
        if !d3ZoomSweep.passed {
            acceptanceFailureCount += 1
        }

        let tierBSeedResult = await performEditingLatencyTierBSeedCases(
            segment: dragSegment,
            sourceRows: sourceRows,
            totalFrames: totalFrames,
            triangleZoomScale: zoomScales.first ?? timelineZoomScale,
            viewportWidth: viewportWidth,
            boundaryTierASamplesMS: triangleBoundaryTierASamplesMS,
            moveTierASamplesMS: triangleMoveTierASamplesMS,
            configuration: configuration,
            proofLogger: proofLogger
        )
        let matrixResult = await performEditingLatencyRemainingCases(
            segment: dragSegment,
            sourceRows: sourceRows,
            totalFrames: totalFrames,
            triangleZoomScale: zoomScales.first ?? timelineZoomScale,
            viewportWidth: viewportWidth,
            coldTierASamplesMS: coldTimelineSamples,
            keyboardTierASamplesMS: keyboardResult.samplesMS,
            projectLoadElapsedMS: projectLoadElapsedMS,
            projectLoadTierB: projectLoadTierB,
            projectLoadTierC: projectLoadTierCAccumulator.summary,
            waveformSettled: waveformSettled,
            configuration: configuration,
            proofLogger: proofLogger
        )

        timelineZoomScale = zoomScales.first ?? timelineZoomScale
        let assertionFailureCount = (subtitleCountPassed ? 0 : 1)
            + (refreshRatePassed ? 0 : 1)
            + zoomFailureCount
            + triangleInteractionFailureCount
            + acceptanceFailureCount
        logBetaDeviceTestAssertion(
            "interaction_performance_acceptance",
            passed: assertionFailureCount == 0,
            fields: [
                "cold_timeline_p95_ms": .double(coldTimelineP95),
                "keyboard_parent_publish_count": .int(keyboardResult.controllerPublishCount),
                "post_commit_timeline_refresh_ms": .double(postCommitTimelineRefreshMS ?? -1),
                "viewport_pan_zoom_sample_count": .int(viewportPanBenchmark.zoomSampleCount),
                "viewport_pan_window_change_reduction_percent": .double(
                    viewportPanBenchmark.windowChangeReductionPercent
                ),
                "viewport_pan_p95_improvement_percent": .double(
                    viewportPanBenchmark.p95ImprovementPercent
                ),
                "zoom_failure_count": .int(zoomFailureCount),
                "d3_zoom_sweep_scale_count": .int(d3ZoomSweep.scaleCount),
                "d3_zoom_sweep_zoom_in_scale_count": .int(d3ZoomSweep.zoomInScaleCount),
                "d3_zoom_sweep_zoom_out_scale_count": .int(d3ZoomSweep.zoomOutScaleCount),
                "d3_zoom_sweep_direction_sequences_exact": .bool(d3ZoomSweep.directionSequencesExact),
                "d3_zoom_sweep_failing_scale_count": .int(d3ZoomSweep.failingScaleCount),
                "d3_zoom_sweep_warm_p95_worst_ms": .double((d3ZoomSweep.warmP95WorstMs * 100).rounded() / 100),
                "d3_zoom_sweep_mid_scrub_root_publish_total": .int(d3ZoomSweep.midScrubRootPublishTotal),
                "d3_zoom_sweep_mid_drag_selected_subtitle_publish_total": .int(d3ZoomSweep.midDragSelectedSubtitlePublishTotal),
                "d3_zoom_sweep_mid_drag_selected_nle_clip_publish_total": .int(d3ZoomSweep.midDragSelectedNLEClipPublishTotal),
                "d3_zoom_sweep_overview_deferred_selection_suppressed_total": .int(d3ZoomSweep.overviewDeferredSelectionSuppressedTotal),
                "d3_zoom_sweep_root_publish_worst_count": .int(d3ZoomSweep.rootPublishWorstCount),
                "triangle_interaction_failure_count": .int(triangleInteractionFailureCount),
                "editing_latency_case_count": .int(tierBSeedResult.caseCount + matrixResult.caseCount),
                "editing_latency_catalog_coverage_passed": .bool(
                    tierBSeedResult.caseCount + matrixResult.caseCount == EditingLatencyMatrixCatalog.caseIDs.count
                ),
                "editing_latency_open_case_count": .int(tierBSeedResult.openCaseCount + matrixResult.openCaseCount),
                "editing_latency_high_signal_case_count": .int(tierBSeedResult.highSignalCaseCount + matrixResult.highSignalCaseCount),
                "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond)
            ],
            proofLogger: proofLogger
        )
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields.merge([
            "workflow": .string("interaction_performance"),
            "elapsed_sec": .double(ProcessInfo.processInfo.systemUptime - startedUptime),
            "subtitle_count": .int(sourceSubtitleCount),
            "clip_count": .int(blocks.count),
            "zoom_sample_count": .int(zoomScales.count),
            "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond),
            "editor_viewport_windowing_enabled": .bool(viewportWindowingEnabled),
            "viewport_pan_zoom_sample_count": .int(viewportPanBenchmark.zoomSampleCount),
            "viewport_pan_window_change_reduction_percent": .double(
                viewportPanBenchmark.windowChangeReductionPercent
            ),
            "viewport_pan_p95_improvement_percent": .double(
                viewportPanBenchmark.p95ImprovementPercent
            ),
            "editing_latency_case_count": .int(tierBSeedResult.caseCount + matrixResult.caseCount),
            "editing_latency_catalog_coverage_passed": .bool(
                tierBSeedResult.caseCount + matrixResult.caseCount == EditingLatencyMatrixCatalog.caseIDs.count
            ),
            "editing_latency_open_case_count": .int(tierBSeedResult.openCaseCount + matrixResult.openCaseCount),
            "editing_latency_high_signal_case_count": .int(tierBSeedResult.highSignalCaseCount + matrixResult.highSignalCaseCount),
            "assertion_failure_count": .int(assertionFailureCount),
            "status": .string(assertionFailureCount == 0 ? "ok" : "failed")
        ]) { _, new in new }
        logAutomation("beta_device_test_interaction_performance_completed", fields: completedFields)
        proofLogger.log("beta_device_test_interaction_performance_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func waitForInteractionPerformanceWaveform(timeoutSeconds: TimeInterval) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeoutSeconds)
        while waveformLoadState.isLoading, ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return !waveformLoadState.isLoading
    }

    private func interactionPerformanceTimelineCalculationSamples(
        iterations: Int
    ) -> (samplesMS: [Double], buildProfiles: [TimelineCacheBuildProfile]) {
        var samples: [Double] = []
        var profiles: [TimelineCacheBuildProfile] = []
        samples.reserveCapacity(max(0, iterations))
        profiles.reserveCapacity(max(0, iterations))
        betaDeviceTimelineBuildProfileRecorder = { profile in
            profiles.append(profile)
        }
        defer { betaDeviceTimelineBuildProfileRecorder = nil }
        for _ in 0..<max(0, iterations) {
            timelineCache = nil
            let started = ProcessInfo.processInfo.systemUptime
            _ = timelineDerivedState()
            samples.append(Self.interactionPerformanceElapsedMS(since: started))
        }
        return (samples, profiles)
    }

    private func logInteractionPerformanceTimelineCacheProfiles(
        _ profiles: [TimelineCacheBuildProfile],
        subtitleCount: Int,
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        let stages: [(name: String, samples: [Double])] = [
            ("profiled_total", profiles.map(\.totalMilliseconds)),
            ("source_order_check", profiles.map(\.sourceOrderCheckMilliseconds)),
            ("quantization_correction", profiles.map(\.quantizationCorrectionMilliseconds)),
            ("displayed_index", profiles.map(\.displayedIndexMilliseconds)),
            ("timeline_extent", profiles.map(\.timelineExtentMilliseconds)),
            ("timeline_rows", profiles.map(\.timelineRowsMilliseconds)),
            ("overlap_detection", profiles.map(\.overlapDetectionMilliseconds)),
            ("displayed_frame_index", profiles.map(\.displayedFrameIndexMilliseconds)),
            ("timeline_frame_index", profiles.map(\.timelineFrameIndexMilliseconds)),
            ("subtitle_index_snapshot", profiles.map(\.subtitleIndexSnapshotMilliseconds)),
            ("cache_assembly", profiles.map(\.cacheAssemblyMilliseconds))
        ]
        for stage in stages {
            logInteractionPerformanceSamples(
                event: "interaction_performance_timeline_cache_substage",
                samplesMS: stage.samples,
                fields: [
                    "stage": .string(stage.name),
                    "subtitle_count": .int(subtitleCount),
                    "profile_count": .int(profiles.count),
                    "cache_mode": .string("forced_cold_rebuild")
                ],
                proofLogger: proofLogger
            )
        }
    }

    private func interactionPerformanceTimelineSpliceProbe() -> (
        timingRebuildCount: Int,
        cancelRebuildCount: Int,
        deleteRebuildCount: Int,
        addRebuildCount: Int,
        unsupportedRebuildCount: Int,
        supportedRebuildCount: Int,
        passed: Bool
    ) {
        let original = subtitles
        guard original.count >= 4 else { return (0, 0, 0, 0, 0, 0, false) }
        _ = timelineDerivedState()

        func rebuilds(_ mutation: () -> Void) -> Int {
            betaDeviceTimelineFullRebuildCount = 0
            mutation()
            _ = timelineDerivedState()
            return betaDeviceTimelineFullRebuildCount
        }

        let middle = original.count / 2
        let target = subtitles[middle]
        let fps = canvasVideoState.normalizedFPS
        let range = FrameClockSync.segmentFrameRange(for: target, fps: fps)
        let timingRebuildCount = rebuilds {
            subtitles[middle] = target.updatingTiming(
                startFrame: range.lowerBound,
                endFrame: max(range.lowerBound + 1, range.upperBound - 1),
                fps: fps
            )
        }
        let cancelRebuildCount = rebuilds { subtitles = subtitles }
        let removed = subtitles[middle]
        let deleteRebuildCount = rebuilds { subtitles.remove(at: middle) }
        let addRebuildCount = rebuilds { subtitles.insert(removed, at: middle) }
        let unsupportedRebuildCount = rebuilds { subtitles.reverse() }

        subtitles = original
        _ = timelineDerivedState()
        let supported = timingRebuildCount + cancelRebuildCount + deleteRebuildCount + addRebuildCount
        return (
            timingRebuildCount,
            cancelRebuildCount,
            deleteRebuildCount,
            addRebuildCount,
            unsupportedRebuildCount,
            supported,
            supported == 0 && unsupportedRebuildCount > 0
        )
    }

    private func interactionPerformanceKeyboardSamples(
        iterations: Int
    ) -> (samplesMS: [Double], controllerPublishCount: Int, synchronizationPublishCount: Int) {
        let controller = EditorTextInputNavigationController()
        var controllerPublishCount = 0
        let controllerToken = controller.objectWillChange.sink { _ in
            controllerPublishCount += 1
        }
        var synchronizationPublishCount = 0
        let synchronizationToken = controller.textSynchronizationStore.objectWillChange.sink { _ in
            synchronizationPublishCount += 1
        }
        var samples: [Double] = []
        samples.reserveCapacity(max(0, iterations))
        let segmentID = subtitles[subtitles.count / 2].id
        for index in 0..<max(0, iterations) {
            let text = "입력 반응성 \(index)"
            let started = ProcessInfo.processInfo.systemUptime
            controller.synchronizeTextState(
                segmentID: segmentID,
                text: text,
                selectedRange: NSRange(location: (text as NSString).length, length: 0)
            )
            samples.append(Self.interactionPerformanceElapsedMS(since: started))
        }
        withExtendedLifetime(controllerToken) {}
        withExtendedLifetime(synchronizationToken) {}
        return (samples, controllerPublishCount, synchronizationPublishCount)
    }

    private func interactionPerformanceTriangleEditModeSamples(
        segment: SubtitleSegment,
        sourceRows: [SubtitleSegment],
        layout: TimelineViewportLayout,
        viewportWidth: CGFloat,
        totalFrames: Int
    ) -> (
        entrySamplesMS: [Double],
        textInputSamplesMS: [Double],
        segmentMoveSamplesMS: [Double],
        boundarySamplesMS: [Double],
        editingModeActive: Bool,
        keyboardRetentionActive: Bool,
        controllerPublishCount: Int,
        synchronizationPublishCount: Int
    ) {
        let controller = EditorTextInputNavigationController()
        var controllerPublishCount = 0
        let controllerToken = controller.objectWillChange.sink { _ in
            controllerPublishCount += 1
        }
        var synchronizationPublishCount = 0
        let synchronizationToken = controller.textSynchronizationStore.objectWillChange.sink { _ in
            synchronizationPublishCount += 1
        }

        var entrySamples: [Double] = []
        entrySamples.reserveCapacity(24)
        var editingMode = EditorMode.normal(selectedID: segment.id)
        for index in 0..<24 {
            controller.clear()
            let text = "\(segment.text) \(index)"
            let started = ProcessInfo.processInfo.systemUptime
            editingMode = .editingTimeline(
                segmentID: segment.id,
                selectedID: segment.id,
                focusState: .pendingAcquisition
            )
            controller.prepareFastNavigationFocusAcquisition(to: segment.id)
            controller.synchronizeTextState(
                segmentID: segment.id,
                text: text,
                selectedRange: NSRange(location: (text as NSString).length, length: 0)
            )
            entrySamples.append(Self.interactionPerformanceElapsedMS(since: started))
        }

        var textInputSamples: [Double] = []
        textInputSamples.reserveCapacity(120)
        for index in 0..<120 {
            let text = "\(segment.text) 입력 \(index)"
            let started = ProcessInfo.processInfo.systemUptime
            controller.synchronizeTextState(
                segmentID: segment.id,
                text: text,
                selectedRange: NSRange(location: (text as NSString).length, length: 0)
            )
            textInputSamples.append(Self.interactionPerformanceElapsedMS(since: started))
        }

        let segmentMoveManager = SubtitleFrameTrackGestureManager()
        segmentMoveManager.beginSegmentMove(
            segmentID: segment.id,
            subtitles: sourceRows,
            videoState: videoState
        )
        var segmentMoveSamples: [Double] = []
        segmentMoveSamples.reserveCapacity(120)
        for sampleIndex in 0..<120 {
            let progress = CGFloat(sampleIndex % 40) / 39
            let targetFrame = layout.frame(
                atViewportX: viewportWidth * (0.38 + progress * 0.24),
                totalFrames: totalFrames
            )
            let started = ProcessInfo.processInfo.systemUptime
            segmentMoveManager.updateSegmentMove(
                segmentID: segment.id,
                targetStartFrame: targetFrame,
                subtitles: sourceRows,
                videoState: videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
            segmentMoveSamples.append(Self.interactionPerformanceElapsedMS(since: started))
        }
        segmentMoveManager.cancelSegmentMove()

        controller.beginBoundaryDragKeyboardPreservation(
            segmentID: segment.id,
            edge: SubtitleBoundaryEdge.end.rawValue,
            behavior: SubtitleBoundaryDragBehavior.singleEdge.rawValue
        )
        let boundaryManager = SubtitleFrameTrackGestureManager()
        boundaryManager.beginBoundaryDrag(
            segmentID: segment.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: sourceRows,
            videoState: videoState
        )
        var boundarySamples: [Double] = []
        boundarySamples.reserveCapacity(120)
        for sampleIndex in 0..<120 {
            let progress = CGFloat(sampleIndex % 40) / 39
            let targetFrame = layout.frame(
                atViewportX: viewportWidth * (0.38 + progress * 0.24),
                totalFrames: totalFrames
            )
            let started = ProcessInfo.processInfo.systemUptime
            boundaryManager.updateBoundaryDrag(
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
            boundarySamples.append(Self.interactionPerformanceElapsedMS(since: started))
        }
        boundaryManager.cancelBoundaryDrag()
        controller.endBoundaryDragKeyboardPreservation(segmentID: segment.id)

        let result = (
            entrySamplesMS: entrySamples,
            textInputSamplesMS: textInputSamples,
            segmentMoveSamplesMS: segmentMoveSamples,
            boundarySamplesMS: boundarySamples,
            editingModeActive: editingMode.isEditing && editingMode.editingTimelineSubtitleID == segment.id,
            keyboardRetentionActive: controller.isKeyboardRetentionActive,
            controllerPublishCount: controllerPublishCount,
            synchronizationPublishCount: synchronizationPublishCount
        )
        controller.clear()
        withExtendedLifetime(controllerToken) {}
        withExtendedLifetime(synchronizationToken) {}
        return result
    }

    private func interactionPerformanceZoomScales(
        totalDuration: TimeInterval,
        detailWindowDuration: TimeInterval,
        stepCount: Int
    ) -> [Double] {
        let triangleScale = TimelineZoomState.timelineEditingScaleThreshold(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindowDuration
        )
        let maximumScale = TimelineZoomState.maximumScale
        let count = max(2, stepCount)
        guard triangleScale < maximumScale else { return [maximumScale] }
        return (0..<count).map { index in
            let progress = Double(index) / Double(count - 1)
            return triangleScale * pow(maximumScale / triangleScale, progress)
        }
    }

    /// The real toolbar zoom directions the D3 sweep must exercise, and the
    /// exact displayed-percent sequence each button produces from end to end.
    enum D3ZoomSweepDirection: String {
        case zoomIn = "zoom_in"
        case zoomOut = "zoom_out"
    }

    /// `zoomIn()` from fit (displayed 0%) to maximum (displayed 100%): 22 steps.
    static let d3ZoomInDisplayedPercents: [Int] = [
        0, 5, 10, 14, 19, 24, 29, 33, 38, 43, 48,
        53, 57, 62, 67, 72, 77, 81, 86, 91, 96, 100
    ]

    /// `zoomOut()` from maximum (displayed 100%) back to fit (displayed 0%): 22
    /// steps. This is NOT the mirror of the zoomIn list — zoomOut divides from
    /// the 4_800 anchor while zoomIn multiplies from the 1.0 anchor, so the
    /// intermediate logarithmic percents differ. Both are exact button truths.
    static let d3ZoomOutDisplayedPercents: [Int] = [
        100, 95, 90, 86, 81, 76, 71, 67, 62, 57, 52,
        47, 43, 38, 33, 28, 23, 19, 14, 9, 4, 0
    ]

    /// Every actual `zoomIn()` toolbar-button step from fit scale (displayed 0%)
    /// through maximum scale (displayed 100%). Driving the real
    /// `TimelineZoomState.zoomIn()` reproduces the button exactly — 22 scales at
    /// the `d3ZoomInDisplayedPercents` percentages.
    func interactionPerformanceZoomInButtonScales() -> [Double] {
        var state = TimelineZoomState()
        var scales: [Double] = [state.scale]
        while state.scale < TimelineZoomState.maximumScale {
            let previous = state.scale
            state.zoomIn()
            guard state.scale > previous else { break }
            scales.append(state.scale)
        }
        return scales
    }

    /// Every actual `zoomOut()` toolbar-button step from maximum scale
    /// (displayed 100%) back down to fit scale (displayed 0%). Driving the real
    /// `TimelineZoomState.zoomOut()` from the maximum anchor reproduces the
    /// reverse button exactly — 22 scales at the `d3ZoomOutDisplayedPercents`
    /// percentages.
    func interactionPerformanceZoomOutButtonScales() -> [Double] {
        var state = TimelineZoomState(scale: TimelineZoomState.maximumScale)
        var scales: [Double] = [state.scale]
        while state.scale > TimelineZoomState.fitScale {
            let previous = state.scale
            state.zoomOut()
            guard state.scale < previous else { break }
            scales.append(state.scale)
        }
        return scales
    }

    struct D3RetainedPlayheadZoomSweepResult {
        let scaleCount: Int
        let zoomInScaleCount: Int
        let zoomOutScaleCount: Int
        let passed: Bool
        let directionSequencesExact: Bool
        let failingScaleCount: Int
        let warmP95WorstMs: Double
        let warmMaxWorstMs: Double
        let midScrubRootPublishTotal: Int
        // D3 selection fan-out: summed across every scale. Mid-drag selection
        // publishes must be 0 (both), the suppressed count proves the gate
        // executed, and no scale may commit more than one root video-state
        // publish (release only, redundant same-frame settle elided).
        let midDragSelectedSubtitlePublishTotal: Int
        let midDragSelectedNLEClipPublishTotal: Int
        let overviewDeferredSelectionSuppressedTotal: Int
        let rootPublishWorstCount: Int
    }

    /// PR20 D3: sweep BOTH real toolbar directions — EVERY `zoomIn()` step from
    /// fit to maximum (22 scales) and EVERY `zoomOut()` step from maximum back
    /// to fit (22 scales) — and, at each scale, drive a real global-canvas
    /// intermediate scrub (36 preview ticks + one release commit) through the
    /// actual model path. Per scale we log direction, step index, scale,
    /// displayed percent, request wall, input-to-leaf p50/p95/max, dropped
    /// intervals, Canvas body evals by surface, root publishes, seek
    /// decisions/completions, CPU/RSS/thermal and max FPS. Bounded sampling only.
    ///
    /// Acceptance fails closed unless BOTH direction sequences and counts are
    /// exact: zoomIn is exactly `d3ZoomInDisplayedPercents` (22 steps) and
    /// zoomOut is exactly `d3ZoomOutDisplayedPercents` (22 steps).
    func runD3RetainedPlayheadZoomSweepBenchmark(
        scrubRange: Range<Int>,
        totalFrames: Int,
        viewportWidth: CGFloat,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> D3RetainedPlayheadZoomSweepResult {
        let intermediateTickCount = 36
        let maxFPS = UIScreen.main.maximumFramesPerSecond
        let warmP95BudgetMS = 1_000.0 / 60.0    // 16.67
        let warmMaxBudgetMS = 1_000.0 / 30.0    // 33.33

        let originalZoom = timelineZoomScale
        let originalOffset = timelineViewportContentOffsetX
        let originalVideoState = videoState
        let originalSilentVideoState = silentVideoState
        let originalSelectedID = selectedSubtitleID
        let originallyPlaying = isPlaying

        let lower = max(0, scrubRange.lowerBound)
        let span = max(1, scrubRange.upperBound - scrubRange.lowerBound)

        let lanes: [(direction: D3ZoomSweepDirection, scales: [Double], expected: [Int])] = [
            (.zoomIn, interactionPerformanceZoomInButtonScales(), Self.d3ZoomInDisplayedPercents),
            (.zoomOut, interactionPerformanceZoomOutButtonScales(), Self.d3ZoomOutDisplayedPercents)
        ]

        var failingScaleCount = 0
        var warmP95WorstMs = 0.0
        var warmMaxWorstMs = 0.0
        var midScrubRootPublishTotal = 0
        var midDragSelectedSubtitlePublishTotal = 0
        var midDragSelectedNLEClipPublishTotal = 0
        var overviewDeferredSelectionSuppressedTotal = 0
        var rootPublishWorstCount = 0
        var zoomInScaleCount = 0
        var zoomOutScaleCount = 0
        var directionSequencesExact = true

        // rev429 visible-movement proof (geometry level; the on-device pixel proof
        // stays an OPEN physical gate). "A scale cannot pass if movement proof
        // fails": across every scale the projected retained playhead leaf X must
        // actually move over the scrub ticks (never freeze at one frame — the
        // rev428 symptom), advance monotonically, produce no blank/undefined tick,
        // land a preview seek completion, and the release must match the exact
        // frame. Folded into scalePassed → failingScaleCount below.
        var movementWorstLeafDeltaPx = Double.greatestFiniteMagnitude
        var movementMonotonicViolationTotal = 0
        var movementBlankFrameTickTotal = 0
        var movementReleaseFrameMismatchTotal = 0

        for lane in lanes {
            let measuredPercents = lane.scales.map { TimelineZoomState.displayPercent(forScale: $0) }
            let sequenceExact = lane.scales.count == 22 && measuredPercents == lane.expected
            if !sequenceExact { directionSequencesExact = false }
            switch lane.direction {
            case .zoomIn: zoomInScaleCount = lane.scales.count
            case .zoomOut: zoomOutScaleCount = lane.scales.count
            }

            for (stepIndex, scale) in lane.scales.enumerated() {
                timelineZoomScale = scale
                activeTimelineScrubPreviewFrame = nil
                editingLatencyVideoStatePublishCount = 0
                editingLatencyMidScrubVideoStatePublishCount = 0
                editingLatencyScrubSeekDecisionCount = 0
                editingLatencyScrubSeekCompletionCount = 0
                editingLatencySelectedSubtitlePublishCount = 0
                editingLatencySelectedNLEClipPublishCount = 0
                editingLatencyOverviewDeferredSelectionSuppressedCount = 0

                var tierC = EditingLatencyTierCAccumulator()
                tierC.record(
                    sample: PlaybackResourceSampler.sample(),
                    thermalState: Self.editingLatencyThermalStateLabel(ProcessInfo.processInfo.thermalState)
                )

                let probe = EditingLatencyTierBProbe(
                    caseID: "D3\(lane.direction == .zoomIn ? "IN" : "OUT")\(stepIndex)",
                    maximumFramesPerSecond: maxFPS
                )
                await probe.start()

                // rev429 leaf-movement capture: a viewport centered on the scrub
                // start so the projected playhead X advances as the finger scrubs.
                let proofZoomState = TimelineZoomState(scale: scale)
                let proofContentWidth = proofZoomState.contentWidth(fitting: viewportWidth)
                var proofViewportState = TimelineViewportState()
                proofViewportState.centerOnFrame(
                    lower,
                    totalFrames: totalFrames,
                    viewportWidth: viewportWidth,
                    contentWidth: proofContentWidth
                )
                var leafScreenXs: [CGFloat] = []
                leafScreenXs.reserveCapacity(intermediateTickCount)

                var requestWallMS: [Double] = []
                requestWallMS.reserveCapacity(intermediateTickCount)
                for tick in 0..<intermediateTickCount {
                    let progress = Double(tick) / Double(max(1, intermediateTickCount - 1))
                    let targetFrame = FrameClockSync.clampedFrame(
                        lower + Int(progress * Double(span)),
                        totalFrames: totalFrames
                    )
                    leafScreenXs.append(TimelineViewportLayout.make(
                        viewportWidth: viewportWidth,
                        currentFrame: targetFrame,
                        totalFrames: totalFrames,
                        zoomState: proofZoomState,
                        viewportState: proofViewportState,
                        followsPlaybackCentered: false,
                        usesFixedCenterPlayhead: false
                    ).playheadScreenX)
                    let expected = probe.recordInputEvent()
                    let started = ProcessInfo.processInfo.systemUptime
                    scrubTimelineNavigation(
                        toFrame: targetFrame,
                        finished: false,
                        timelineIsExpanded: true,
                        bypassesVADSnapping: true,
                        usesGlobalCanvasOverviewSeekThrottle: true
                    )
                    requestWallMS.append(max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000)
                    _ = await probe.waitForInputCommit(expectedSampleCount: expected)
                }
                // Capture the selection fan-out counters BEFORE the release tick.
                // Across the 36 intermediate overview ticks both root selection
                // publishes must be 0 while the gate suppressed real pending
                // publishes (suppressed > 0). The release publishes the final
                // selection once through the normal path, so reading these after
                // the release would fold in the expected single release publish.
                let midDragSelectedSubtitlePublishes = editingLatencySelectedSubtitlePublishCount
                let midDragSelectedClipPublishes = editingLatencySelectedNLEClipPublishCount
                let overviewSelectionSuppressed = editingLatencyOverviewDeferredSelectionSuppressedCount
                midDragSelectedSubtitlePublishTotal += midDragSelectedSubtitlePublishes
                midDragSelectedNLEClipPublishTotal += midDragSelectedClipPublishes
                overviewDeferredSelectionSuppressedTotal += overviewSelectionSuppressed
                // One final release commit (the single root publish).
                let releaseTargetFrame = FrameClockSync.clampedFrame(lower + span, totalFrames: totalFrames)
                scrubTimelineNavigation(
                    toFrame: releaseTargetFrame,
                    finished: true,
                    timelineIsExpanded: true,
                    bypassesVADSnapping: true,
                    usesGlobalCanvasOverviewSeekThrottle: true
                )

                // rev429 movement proof for this scale (computed against the exact
                // frames driven above). Release exact-frame match is read before the
                // per-scale videoState restore below.
                let releaseFrameMatched = videoState.currentFrame == releaseTargetFrame
                if !releaseFrameMatched { movementReleaseFrameMismatchTotal += 1 }
                let finiteLeafXs = leafScreenXs.filter { $0.isFinite }
                let leafBlankTickCount = leafScreenXs.count - finiteLeafXs.count
                movementBlankFrameTickTotal += leafBlankTickCount
                var leafMonotonicViolationCount = 0
                if finiteLeafXs.count >= 2 {
                    for index in 1..<finiteLeafXs.count where finiteLeafXs[index] + 0.01 < finiteLeafXs[index - 1] {
                        leafMonotonicViolationCount += 1
                    }
                }
                movementMonotonicViolationTotal += leafMonotonicViolationCount
                let leafScreenXDeltaPx = finiteLeafXs.isEmpty
                    ? 0
                    : Double((finiteLeafXs.max() ?? 0) - (finiteLeafXs.min() ?? 0))
                movementWorstLeafDeltaPx = min(movementWorstLeafDeltaPx, leafScreenXDeltaPx)
                let seekCompletionCount = editingLatencyScrubSeekCompletionCount
                let movementProofPassed = leafScreenXDeltaPx > 0
                    && leafMonotonicViolationCount == 0
                    && leafBlankTickCount == 0
                    && releaseFrameMatched
                    && seekCompletionCount > 0

                let tierB = probe.stop()
                tierC.record(
                    sample: PlaybackResourceSampler.sample(),
                    thermalState: Self.editingLatencyThermalStateLabel(ProcessInfo.processInfo.thermalState)
                )

                let midScrubPublishCount = editingLatencyMidScrubVideoStatePublishCount
                midScrubRootPublishTotal += midScrubPublishCount
                // Committed root video-state publishes across the whole sweep
                // (36 intermediate + 1 release). With the redundant same-frame
                // settle elided, a scale commits at most one root publish
                // (the exact release), so this must stay <= 1.
                let committedRootPublishCount = editingLatencyVideoStatePublishCount
                rootPublishWorstCount = max(rootPublishWorstCount, committedRootPublishCount)
                let inputLatency = tierB.inputLatency
                warmP95WorstMs = max(warmP95WorstMs, inputLatency.p95Milliseconds)
                warmMaxWorstMs = max(warmMaxWorstMs, inputLatency.maximumMilliseconds)

                let measuredPercent = TimelineZoomState.displayPercent(forScale: scale)
                let expectedPercent = stepIndex < lane.expected.count ? lane.expected[stepIndex] : -1
                let stepPercentExact = measuredPercent == expectedPercent
                // D3 selection fan-out contract for this scale: both mid-drag
                // root selection publishes are 0 AND the gate proved it executed
                // (suppressed real pending publishes). Fail closed otherwise.
                let selectionFanoutContractPassed =
                    midDragSelectedSubtitlePublishes == 0
                    && midDragSelectedClipPublishes == 0
                    && overviewSelectionSuppressed > 0
                let committedRootPublishContractPassed = committedRootPublishCount <= 1
                let scalePassed = inputLatency.p95Milliseconds <= warmP95BudgetMS
                    && inputLatency.maximumMilliseconds <= warmMaxBudgetMS
                    && midScrubPublishCount == 0
                    && stepPercentExact
                    && selectionFanoutContractPassed
                    && committedRootPublishContractPassed
                    && movementProofPassed
                if !scalePassed { failingScaleCount += 1 }

                let requestSummary = EditingLatencyDistributionSummary.make(samplesMS: requestWallMS)
                let tierCSummary = tierC.summary
                var fields: [String: AutomationLogValue] = [
                    "measurement_lane": .string("d3_retained_playhead_zoom_button_sweep"),
                    "proof_scope": .string("physical_device_global_canvas_intermediate_scrub_retained_leaf"),
                    "sweep_direction": .string(lane.direction.rawValue),
                    "sweep_direction_sequence_exact": .bool(sequenceExact),
                    "zoom_step_index": .int(stepIndex),
                    "zoom_step_count": .int(lane.scales.count),
                    "zoom_scale": .double((scale * 100).rounded() / 100),
                    "zoom_percent": .int(measuredPercent),
                    "expected_zoom_percent": .int(expectedPercent),
                    "zoom_percent_exact": .bool(stepPercentExact),
                    "intermediate_tick_count": .int(intermediateTickCount),
                    "request_wall_p50_ms": .double(requestSummary.p50Milliseconds),
                    "request_wall_p95_ms": .double(requestSummary.p95Milliseconds),
                    "request_wall_max_ms": .double(requestSummary.maximumMilliseconds),
                    "input_to_leaf_p50_ms": .double(inputLatency.p50Milliseconds),
                    "input_to_leaf_p95_ms": .double(inputLatency.p95Milliseconds),
                    "input_to_leaf_max_ms": .double(inputLatency.maximumMilliseconds),
                    "input_to_leaf_sample_count": .int(inputLatency.sampleCount),
                    "input_commit_timeout_count": .int(tierB.inputTimeoutCount),
                    "dropped_interval_count": .int(tierB.frameTiming.overBudgetCount),
                    "body_eval_count": .int(tierB.counters.bodyEvalCount),
                    "timeline_viewport_canvas_body_eval_count": .int(
                        tierB.counters.bodyEvalCountsBySurface["timelineViewportCanvas"] ?? 0
                    ),
                    "body_eval_by_surface": .string(tierB.counters.bodyEvalCountsSummary),
                    "top_body_eval_surface": .string(tierB.counters.topBodyEvalSurface),
                    "root_publish_count": .int(committedRootPublishCount),
                    "committed_root_publish_contract_passed": .bool(committedRootPublishContractPassed),
                    "mid_scrub_root_publish_count": .int(midScrubPublishCount),
                    "mid_scrub_root_publish_contract_passed": .bool(midScrubPublishCount == 0),
                    "mid_drag_selected_subtitle_publish_count": .int(midDragSelectedSubtitlePublishes),
                    "mid_drag_selected_nle_clip_publish_count": .int(midDragSelectedClipPublishes),
                    "overview_deferred_selection_suppressed_count": .int(overviewSelectionSuppressed),
                    "d3_root_selection_publish_contract_passed": .bool(selectionFanoutContractPassed),
                    "seek_decision_count": .int(editingLatencyScrubSeekDecisionCount),
                    "seek_completion_count": .int(editingLatencyScrubSeekCompletionCount),
                    // rev429 visible-movement proof (geometry level).
                    "movement_leaf_screen_x_delta_px": .double((leafScreenXDeltaPx * 100).rounded() / 100),
                    "movement_leaf_monotonic_violation_count": .int(leafMonotonicViolationCount),
                    "movement_blank_frame_tick_count": .int(leafBlankTickCount),
                    "movement_release_frame_matched": .bool(releaseFrameMatched),
                    "movement_release_target_frame": .int(releaseTargetFrame),
                    "movement_committed_frame": .int(videoState.currentFrame),
                    "movement_seek_completion_count": .int(seekCompletionCount),
                    "movement_proof_passed": .bool(movementProofPassed),
                    "cpu_percent_p50": .double(tierCSummary.cpu.p50Milliseconds),
                    "cpu_percent_p95": .double(tierCSummary.cpu.p95Milliseconds),
                    "cpu_percent_max": .double(tierCSummary.cpu.maximumMilliseconds),
                    "rss_start_bytes": .int(tierCSummary.rssStartBytes),
                    "rss_end_bytes": .int(tierCSummary.rssEndBytes),
                    "rss_peak_bytes": .int(tierCSummary.rssPeakBytes),
                    "thermal_start": .string(tierCSummary.thermalStart),
                    "thermal_end": .string(tierCSummary.thermalEnd),
                    "thermal_worst": .string(tierCSummary.thermalWorst),
                    "maximum_frames_per_second": .int(tierB.maximumFramesPerSecond),
                    "refresh_held": .bool(tierB.refreshHeld),
                    "render_spine_enabled": .bool(TimelineRenderSpinePolicy.isEnabled),
                    "warm_p95_budget_ms": .double(warmP95BudgetMS),
                    "warm_max_budget_ms": .double(warmMaxBudgetMS),
                    "scale_passed": .bool(scalePassed)
                ]
                fields.merge(tierB.frameTiming.fields) { current, _ in current }
                logAutomation("interaction_performance_d3_retained_playhead_zoom_sweep", fields: fields)
                proofLogger.log("interaction_performance_d3_retained_playhead_zoom_sweep", fields: fields)

                // Restore per-scale mutated state before the next scale.
                activeTimelineScrubPreviewFrame = nil
                videoState = originalVideoState
                silentVideoState = originalSilentVideoState
                selectedSubtitleID = originalSelectedID
            }
        }

        if isPlaying != originallyPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        timelineZoomScale = originalZoom
        timelineViewportContentOffsetX = originalOffset
        videoState = originalVideoState
        silentVideoState = originalSilentVideoState
        selectedSubtitleID = originalSelectedID
        activeTimelineScrubPreviewFrame = nil

        // rev429 playback-advance proof: the playhead must visibly advance during
        // playback in BOTH centered (content scrolls under a fixed centered
        // playhead → content offset moves) and non-centered (playhead X moves
        // across fixed content) modes. Geometry level; on-device pixel proof OPEN.
        let advanceScales = interactionPerformanceZoomInButtonScales()
        let advanceZoom = TimelineZoomState(scale: advanceScales[advanceScales.count / 2])
        let advanceContentWidth = advanceZoom.contentWidth(fitting: viewportWidth)
        var advanceViewportState = TimelineViewportState()
        advanceViewportState.centerOnFrame(
            lower,
            totalFrames: totalFrames,
            viewportWidth: viewportWidth,
            contentWidth: advanceContentWidth
        )
        var nonCenteredLeafXs: [CGFloat] = []
        var centeredContentOffsets: [CGFloat] = []
        let advanceTickCount = 24
        for tick in 0..<advanceTickCount {
            let progress = Double(tick) / Double(max(1, advanceTickCount - 1))
            let frame = FrameClockSync.clampedFrame(lower + Int(progress * Double(span)), totalFrames: totalFrames)
            nonCenteredLeafXs.append(TimelineViewportLayout.make(
                viewportWidth: viewportWidth,
                currentFrame: frame,
                totalFrames: totalFrames,
                zoomState: advanceZoom,
                viewportState: advanceViewportState,
                followsPlaybackCentered: false,
                usesFixedCenterPlayhead: false
            ).playheadScreenX)
            let playheadContentX = advanceContentWidth * CGFloat(frame) / CGFloat(max(1, totalFrames))
            centeredContentOffsets.append(TimelineViewportState.centeredPlaybackContentOffset(
                viewportWidth: viewportWidth,
                contentWidth: advanceContentWidth,
                playheadContentX: playheadContentX
            ))
        }
        func isMonotonicNonDecreasing(_ values: [CGFloat]) -> Bool {
            guard values.count >= 2 else { return false }
            for index in 1..<values.count where values[index] + 0.01 < values[index - 1] { return false }
            return true
        }
        func isMonotonicNonIncreasing(_ values: [CGFloat]) -> Bool {
            guard values.count >= 2 else { return false }
            for index in 1..<values.count where values[index] > values[index - 1] + 0.01 { return false }
            return true
        }
        let nonCenteredAdvanceDeltaPx = Double((nonCenteredLeafXs.max() ?? 0) - (nonCenteredLeafXs.min() ?? 0))
        let centeredAdvanceDeltaPx = Double((centeredContentOffsets.max() ?? 0) - (centeredContentOffsets.min() ?? 0))
        let nonCenteredAdvancePassed = nonCenteredAdvanceDeltaPx > 0 && isMonotonicNonDecreasing(nonCenteredLeafXs)
        let centeredAdvancePassed = centeredAdvanceDeltaPx > 0 && isMonotonicNonIncreasing(centeredContentOffsets)
        let movementWorstLeafDeltaResolved = movementWorstLeafDeltaPx.isFinite ? movementWorstLeafDeltaPx : 0
        let movementProofSweepPassed = movementWorstLeafDeltaResolved > 0
            && movementMonotonicViolationTotal == 0
            && movementBlankFrameTickTotal == 0
            && movementReleaseFrameMismatchTotal == 0
            && nonCenteredAdvancePassed
            && centeredAdvancePassed

        let passed = failingScaleCount == 0
            && zoomInScaleCount == 22
            && zoomOutScaleCount == 22
            && directionSequencesExact
            && midScrubRootPublishTotal == 0
            && midDragSelectedSubtitlePublishTotal == 0
            && midDragSelectedNLEClipPublishTotal == 0
            && overviewDeferredSelectionSuppressedTotal > 0
            && rootPublishWorstCount <= 1
            && movementProofSweepPassed
        logBetaDeviceTestAssertion(
            "interaction_performance_d3_retained_playhead_zoom_sweep",
            passed: passed,
            fields: [
                "zoom_in_step_count": .int(zoomInScaleCount),
                "zoom_out_step_count": .int(zoomOutScaleCount),
                "expected_zoom_step_count_per_direction": .int(22),
                "direction_sequences_exact": .bool(directionSequencesExact),
                "failing_scale_count": .int(failingScaleCount),
                "warm_p95_worst_ms": .double((warmP95WorstMs * 100).rounded() / 100),
                "warm_max_worst_ms": .double((warmMaxWorstMs * 100).rounded() / 100),
                "warm_p95_budget_ms": .double(warmP95BudgetMS),
                "warm_max_budget_ms": .double(warmMaxBudgetMS),
                "mid_scrub_root_publish_total": .int(midScrubRootPublishTotal),
                "mid_drag_selected_subtitle_publish_total": .int(midDragSelectedSubtitlePublishTotal),
                "mid_drag_selected_nle_clip_publish_total": .int(midDragSelectedNLEClipPublishTotal),
                "overview_deferred_selection_suppressed_total": .int(overviewDeferredSelectionSuppressedTotal),
                "d3_root_selection_publish_contract_passed": .bool(
                    midDragSelectedSubtitlePublishTotal == 0
                        && midDragSelectedNLEClipPublishTotal == 0
                        && overviewDeferredSelectionSuppressedTotal > 0
                ),
                "root_publish_worst_count": .int(rootPublishWorstCount),
                "committed_root_publish_contract_passed": .bool(rootPublishWorstCount <= 1),
                "render_spine_enabled": .bool(TimelineRenderSpinePolicy.isEnabled),
                "retained_playhead_presentation_proven": .bool(
                    TimelineRenderSpinePolicy.retainedPlayheadPresentationProven
                ),
                // rev429 visible-movement proof summary. Movement is proven at the
                // geometry level (projected retained leaf X / centered content
                // offset); the on-device pixel proof stays an OPEN physical gate.
                "movement_proof_sweep_passed": .bool(movementProofSweepPassed),
                "movement_worst_leaf_screen_x_delta_px": .double((movementWorstLeafDeltaResolved * 100).rounded() / 100),
                "movement_monotonic_violation_total": .int(movementMonotonicViolationTotal),
                "movement_blank_frame_tick_total": .int(movementBlankFrameTickTotal),
                "movement_release_frame_mismatch_total": .int(movementReleaseFrameMismatchTotal),
                "playback_non_centered_advance_passed": .bool(nonCenteredAdvancePassed),
                "playback_non_centered_advance_delta_px": .double((nonCenteredAdvanceDeltaPx * 100).rounded() / 100),
                "playback_centered_advance_passed": .bool(centeredAdvancePassed),
                "playback_centered_advance_offset_delta_px": .double((centeredAdvanceDeltaPx * 100).rounded() / 100)
            ],
            proofLogger: proofLogger
        )
        return D3RetainedPlayheadZoomSweepResult(
            scaleCount: zoomInScaleCount + zoomOutScaleCount,
            zoomInScaleCount: zoomInScaleCount,
            zoomOutScaleCount: zoomOutScaleCount,
            passed: passed,
            directionSequencesExact: directionSequencesExact,
            failingScaleCount: failingScaleCount,
            warmP95WorstMs: warmP95WorstMs,
            warmMaxWorstMs: warmMaxWorstMs,
            midScrubRootPublishTotal: midScrubRootPublishTotal,
            midDragSelectedSubtitlePublishTotal: midDragSelectedSubtitlePublishTotal,
            midDragSelectedNLEClipPublishTotal: midDragSelectedNLEClipPublishTotal,
            overviewDeferredSelectionSuppressedTotal: overviewDeferredSelectionSuppressedTotal,
            rootPublishWorstCount: rootPublishWorstCount
        )
    }

    private func interactionPerformanceClipFixture(
        mediaURL: URL,
        totalFrames: Int,
        fps: Double,
        clipCount: Int
    ) -> [AISSProjectMappedClip] {
        let count = max(1, clipCount)
        let framesPerClip = max(1, totalFrames / count)
        return (0..<count).map { index in
            let startFrame = index * framesPerClip
            let endFrame = index == count - 1
                ? totalFrames
                : min(totalFrames, startFrame + framesPerClip)
            return AISSProjectMappedClip(
                id: "interaction_clip_\(index)",
                order: index,
                kind: .video,
                sourceURL: mediaURL,
                displayName: "Clip \(index + 1)",
                timelineStartFrame: startFrame,
                timelineEndFrame: endFrame,
                timelineStart: FrameClockSync.time(for: startFrame, fps: fps),
                timelineEnd: FrameClockSync.time(for: endFrame, fps: fps),
                sourceFrameCount: max(1, endFrame - startFrame),
                sourceDuration: FrameClockSync.time(for: max(1, endFrame - startFrame), fps: fps),
                sourceStartFrame: startFrame,
                sourceEndFrame: endFrame,
                sourceMediaFrameCount: totalFrames,
                sourceMediaDuration: FrameClockSync.time(for: totalFrames, fps: fps),
                fps: fps,
                sourceSize: videoState.resolution,
                sourceInstanceID: "interaction_performance_source"
            )
        }
    }

    private func logInteractionPerformanceSamples(
        event: String,
        samplesMS: [Double],
        fields additionalFields: [String: AutomationLogValue],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        let sorted = samplesMS.sorted()
        var fields = additionalFields
        fields["sample_count"] = .int(sorted.count)
        fields["p50_ms"] = .double(Self.interactionPerformancePercentile(sorted, percentile: 0.50))
        fields["p95_ms"] = .double(Self.interactionPerformancePercentile(sorted, percentile: 0.95))
        fields["max_ms"] = .double(sorted.last ?? 0)
        fields["status"] = .string(sorted.isEmpty ? "failed" : "ok")
        logAutomation(event, fields: fields)
        proofLogger.log(event, fields: fields)
    }

    private static func interactionPerformanceElapsedMS(since start: TimeInterval) -> Double {
        max(0, (ProcessInfo.processInfo.systemUptime - start) * 1_000)
    }

    private static func interactionPerformancePercentile(
        _ sorted: [Double],
        percentile: Double
    ) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let rank = Int(ceil(Double(sorted.count) * min(1, max(0, percentile)))) - 1
        return sorted[min(sorted.count - 1, max(0, rank))]
    }

    private static func interactionPerformanceZoomPercent(scale: Double) -> Int {
        TimelineZoomState.displayPercent(forScale: scale)
    }
}
#endif
