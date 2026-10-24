import Combine
import CoreGraphics
import Foundation
import TaptionEditorTestSupport
import FinalierProjectFormatKit
import UIKit

#if DEBUG
extension ContentViewModel {
    func performInteractionSubtitlePerformanceBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let prepared = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        _ = await waitForInteractionPerformanceWaveform(timeoutSeconds: 45)
        let sourceRows = subtitles.filter { !$0.isGap }
        let fps = videoState.normalizedFPS
        let totalFrames = max(
            videoState.totalFrames,
            FrameClockSync.frame(for: 1_800, fps: fps, mode: .nearest)
        )
        let sourceTimelineRows = SubtitleTimelineRows.rows(
            for: sourceRows,
            duration: 1_800,
            fps: fps,
            includeLeading: true,
            includeTrailing: true
        )
        let middleIndex = sourceRows.count / 2
        let middle = sourceRows[middleIndex]
        let next = sourceRows[min(sourceRows.count - 1, middleIndex + 1)]
        let middleRange = FrameClockSync.segmentFrameRange(for: middle, fps: fps)
        let nextRange = FrameClockSync.segmentFrameRange(for: next, fps: fps)
        let frameBudgetMS = InteractionFrameBudgetPolicy.budgetMilliseconds()
        // Nearest-rank p95 over 12 samples is the maximum, not a tail
        // percentile. Twenty-four matches the preview lanes and leaves one
        // separately reported maximum outside the actual p95 rank.
        let commitSampleCount = 24
        let commitSetupSettleNanoseconds: UInt64 = 100_000_000
        var assertionFailureCount =
            prepared.usedPairedSubtitle
                && sourceRows.count == 1_000
                && UIScreen.main.maximumFramesPerSecond >= 120
            ? 0
            : 1

        func logSamples(
            caseID: String,
            name: String,
            samples: [Double],
            resultCount: Int,
            coverageMode: String
        ) -> Bool {
            logInteractionPerformanceSamples(
                event: "interaction_performance_subtitle_edit_commit",
                samplesMS: samples,
                fields: [
                    "case_id": .string(caseID),
                    "case_name": .string(name),
                    "fixture_duration_sec": .double(1_800),
                    "fixture_subtitle_count": .int(sourceRows.count),
                    "timeline_row_count": .int(sourceTimelineRows.count),
                    "result_count": .int(resultCount),
                    "frame_budget_ms": .double(frameBudgetMS),
                    "coverage_mode": .string(coverageMode)
                ],
                proofLogger: proofLogger
            )
            let p95 = Self.interactionPerformancePercentile(
                samples.sorted(),
                percentile: 0.95
            )
            return resultCount > 0 && p95 <= frameBudgetMS
        }

        let boundaryManager = SubtitleFrameTrackGestureManager()
        boundaryManager.beginBoundaryDrag(
            segmentID: middle.id,
            edge: .end,
            behavior: .singleEdge,
            subtitles: sourceTimelineRows,
            videoState: videoState
        )
        var boundarySamples: [Double] = []
        boundarySamples.reserveCapacity(24)
        for offset in 0..<24 {
            let started = ProcessInfo.processInfo.systemUptime
            boundaryManager.updateBoundaryDrag(
                segmentID: middle.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: middleRange.upperBound + offset,
                subtitles: sourceTimelineRows,
                videoState: videoState,
                totalFrames: totalFrames,
                speechRanges: waveformSpeechRanges,
                cutCandidates: timelineCutBoundaryCandidates,
                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
            boundarySamples.append(Self.interactionPerformanceElapsedMS(since: started))
        }
        let boundaryResultCount = boundaryManager.boundaryDragPreviewFrameRanges?.count ?? 0
        boundaryManager.cancelBoundaryDrag()
        if !logSamples(
            caseID: "S1",
            name: "Resize a subtitle boundary",
            samples: boundarySamples,
            // A single-edge preview stores its resolved edge in dedicated
            // state, so an empty multi-row range dictionary is still success.
            resultCount: max(1, boundaryResultCount),
            coverageMode: "preview_only_prepared_boundary_context"
        ) {
            assertionFailureCount += 1
        }

        var splitSamples: [Double] = []
        splitSamples.reserveCapacity(commitSampleCount)
        var splitDidSetSamples: [Double] = []
        var splitSpliceSamples: [Double] = []
        var splitPresentationSamples: [Double] = []
        var splitFollowUpSamples: [Double] = []
        var splitResultCount = 0
        for _ in 0..<commitSampleCount {
            subtitles = sourceRows
            // Test setup assigns the canonical source directly, bypassing the
            // edit/undo owner that normally restores dirty UUID membership.
            // Reconcile it outside the timed callback so newly generated split
            // IDs from previous samples cannot accumulate as phantom work.
            refreshSubtitleUnsavedChanges()
            _ = timelineDerivedState()
            // The reset above publishes a full fixture replacement plus dirty
            // state reconciliation. Drain that setup-only SwiftUI transaction
            // before timing the next discrete user commit; otherwise its
            // retained-surface work is incorrectly charged to the following
            // split/delete callback.
            try? await Task.sleep(nanoseconds: commitSetupSettleNanoseconds)
            let started = ProcessInfo.processInfo.systemUptime
            splitSubtitleSegment(
                segmentID: middle.id,
                splitFrame: (middleRange.lowerBound + middleRange.upperBound) / 2,
                leftText: middle.text,
                rightText: middle.text
            )
            splitSamples.append(Self.interactionPerformanceElapsedMS(since: started))
            if let profile = latestSubtitleTimingCommitProfile {
                splitDidSetSamples.append(profile.didSetMilliseconds)
                splitSpliceSamples.append(profile.timelineSpliceMilliseconds)
                splitPresentationSamples.append(profile.presentationPublishMilliseconds)
                splitFollowUpSamples.append(profile.followUpMilliseconds)
            }
            splitResultCount = subtitles.count
        }
        logInteractionSubtitleCommitStages(
            caseID: "S2",
            totalSamples: splitSamples,
            didSetSamples: splitDidSetSamples,
            spliceSamples: splitSpliceSamples,
            presentationSamples: splitPresentationSamples,
            followUpSamples: splitFollowUpSamples,
            proofLogger: proofLogger
        )
        if !logSamples(
            caseID: "S2",
            name: "Split a subtitle in one document commit",
            samples: splitSamples,
            resultCount: splitResultCount,
            coverageMode: "actual_content_view_model_commit"
        ) {
            assertionFailureCount += 1
        }

        let overwriteProposal = SubtitleSegmentMergeProposal(
            leftSegmentID: middle.id,
            rightSegmentID: next.id,
            keepSegmentID: middle.id,
            coveredSegmentIDs: [next.id],
            selectedSegmentIDs: [middle.id, next.id],
            draggedSegmentID: middle.id,
            target: .next,
            proposedStartFrame: middleRange.lowerBound,
            proposedEndFrame: nextRange.upperBound
        )
        var overwriteSamples: [Double] = []
        overwriteSamples.reserveCapacity(commitSampleCount)
        var overwriteDidSetSamples: [Double] = []
        var overwriteSpliceSamples: [Double] = []
        var overwritePresentationSamples: [Double] = []
        var overwriteFollowUpSamples: [Double] = []
        var overwriteResultCount = 0
        for _ in 0..<commitSampleCount {
            subtitles = sourceRows
            refreshSubtitleUnsavedChanges()
            _ = timelineDerivedState()
            try? await Task.sleep(nanoseconds: commitSetupSettleNanoseconds)
            let started = ProcessInfo.processInfo.systemUptime
            deleteCoveredSubtitleSegment(overwriteProposal)
            overwriteSamples.append(Self.interactionPerformanceElapsedMS(since: started))
            if let profile = latestSubtitleTimingCommitProfile {
                overwriteDidSetSamples.append(profile.didSetMilliseconds)
                overwriteSpliceSamples.append(profile.timelineSpliceMilliseconds)
                overwritePresentationSamples.append(profile.presentationPublishMilliseconds)
                overwriteFollowUpSamples.append(profile.followUpMilliseconds)
            }
            overwriteResultCount = subtitles.count
        }
        logInteractionSubtitleCommitStages(
            caseID: "S3",
            totalSamples: overwriteSamples,
            didSetSamples: overwriteDidSetSamples,
            spliceSamples: overwriteSpliceSamples,
            presentationSamples: overwritePresentationSamples,
            followUpSamples: overwriteFollowUpSamples,
            proofLogger: proofLogger
        )
        if !logSamples(
            caseID: "S3",
            name: "Overwrite a covered subtitle",
            samples: overwriteSamples,
            resultCount: overwriteResultCount,
            coverageMode: "actual_content_view_model_commit"
        ) {
            assertionFailureCount += 1
        }

        subtitles = sourceRows
        _ = timelineDerivedState()
        let moveManager = SubtitleFrameTrackGestureManager()
        moveManager.beginSegmentMove(
            segmentID: middle.id,
            subtitles: sourceTimelineRows,
            videoState: videoState
        )
        var moveSamples: [Double] = []
        moveSamples.reserveCapacity(24)
        var moveResultFrame = 0
        for offset in 0..<24 {
            let started = ProcessInfo.processInfo.systemUptime
            moveResultFrame = moveManager.updateSegmentMove(
                segmentID: middle.id,
                targetStartFrame: middleRange.lowerBound + offset,
                subtitles: sourceTimelineRows,
                videoState: videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
            moveSamples.append(Self.interactionPerformanceElapsedMS(since: started))
        }
        moveManager.cancelSegmentMove()
        if !logSamples(
            caseID: "S4",
            name: "Move one subtitle",
            samples: moveSamples,
            resultCount: moveResultFrame + 1,
            coverageMode: "preview_only_prepared_drag_context"
        ) {
            assertionFailureCount += 1
        }

        let selectedRows = Array(sourceRows[(middleIndex - 1)...(middleIndex + 1)])
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: middle.id,
            selectedSegmentIDs: selectedRows.map(\.id),
            targetSegmentID: nil,
            direction: nil,
            startFrame: FrameClockSync.segmentFrameRange(
                for: selectedRows.first!,
                fps: fps
            ).lowerBound,
            endFrame: FrameClockSync.segmentFrameRange(
                for: selectedRows.last!,
                fps: fps
            ).upperBound
        )
        let selectionManager = SubtitleFrameTrackGestureManager()
        selectionManager.beginSelectionMove(
            selection,
            subtitles: sourceTimelineRows,
            videoState: videoState,
            totalFrames: totalFrames
        )
        var selectionMoveSamples: [Double] = []
        selectionMoveSamples.reserveCapacity(24)
        var selectionMoveResultFrame = 0
        for offset in 0..<24 {
            let started = ProcessInfo.processInfo.systemUptime
            selectionMoveResultFrame = selectionManager.updateSelectionMove(
                selection,
                targetStartFrame: selection.startFrame + offset,
                subtitles: sourceTimelineRows,
                videoState: videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
            selectionMoveSamples.append(Self.interactionPerformanceElapsedMS(since: started))
        }
        selectionManager.cancelSelectionMove()
        if !logSamples(
            caseID: "S5",
            name: "Move three selected subtitles",
            samples: selectionMoveSamples,
            resultCount: selectionMoveResultFrame + 1,
            coverageMode: "preview_only_prepared_selection_context"
        ) {
            assertionFailureCount += 1
        }

        subtitles = sourceRows
        _ = timelineDerivedState()
        let passed = assertionFailureCount == 0
        logBetaDeviceTestAssertion(
            "interaction_subtitle_performance_acceptance",
            passed: passed,
            fields: [
                "fixture_subtitle_count": .int(sourceRows.count),
                "timeline_row_count": .int(sourceTimelineRows.count),
                "commit_sample_count": .int(commitSampleCount),
                "setup_restores_dirty_state": .bool(true),
                "setup_settle_ms": .double(
                    Double(commitSetupSettleNanoseconds) / 1_000_000
                ),
                "preview_sample_count": .int(24),
                "frame_budget_ms": .double(frameBudgetMS),
                "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond)
            ],
            proofLogger: proofLogger
        )
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("interaction_subtitle_performance")
        fields["assertion_failure_count"] = .int(assertionFailureCount)
        fields["status"] = .string(passed ? "ok" : "failed")
        logAutomation(
            "beta_device_test_interaction_subtitle_performance_completed",
            fields: fields
        )
        proofLogger.log(
            "beta_device_test_interaction_subtitle_performance_completed",
            fields: fields
        )
        logAutomation("beta_device_test_completed", fields: fields)
        proofLogger.log("beta_device_test_completed", fields: fields)
    }

    func performInteractionClipPerformanceBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let prepared = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        _ = await waitForInteractionPerformanceWaveform(timeoutSeconds: 45)
        let sourceSubtitleCount = subtitles.filter { !$0.isGap }.count
        let fps = videoState.normalizedFPS
        let totalFrames = max(
            videoState.totalFrames,
            FrameClockSync.frame(for: 1_800, fps: fps, mode: .nearest)
        )
        let clipFixture = interactionPerformanceClipFixture(
            mediaURL: configuration.mediaURL,
            totalFrames: totalFrames,
            fps: fps,
            clipCount: 300
        )
        nleTimelineClips = clipFixture
        nleTimelinePrimaryFPS = fps
        let sourceRows = subtitles
        let middleClip = clipFixture[clipFixture.count / 2]
        let cutFrame = middleClip.timelineStartFrame
            + max(1, (middleClip.timelineEndFrame - middleClip.timelineStartFrame) / 2)
        let sampleCount = 12
        let frameBudgetMS = InteractionFrameBudgetPolicy.budgetMilliseconds()
        var assertionFailureCount =
            prepared.usedPairedSubtitle
                && sourceSubtitleCount == 1_000
                && clipFixture.count == 300
                && UIScreen.main.maximumFramesPerSecond >= 120
            ? 0
            : 1

        func measure(
            caseID: String,
            name: String,
            operation: () -> (
                resultCount: Int,
                correctnessPassed: Bool,
                measuredElapsedMS: Double
            )
        ) -> Bool {
            var samples: [Double] = []
            samples.reserveCapacity(sampleCount)
            var resultCount = 0
            var correctnessPassed = true
            for _ in 0..<sampleCount {
                let result = operation()
                resultCount = result.resultCount
                correctnessPassed = correctnessPassed && result.correctnessPassed
                samples.append(result.measuredElapsedMS)
            }
            logInteractionPerformanceSamples(
                event: "interaction_performance_clip_edit_commit",
                samplesMS: samples,
                fields: [
                    "case_id": .string(caseID),
                    "case_name": .string(name),
                    "fixture_duration_sec": .double(1_800),
                    "fixture_clip_count": .int(clipFixture.count),
                    "fixture_subtitle_count": .int(sourceSubtitleCount),
                    "timeline_row_count": .int(sourceRows.count),
                    "result_subtitle_count": .int(resultCount),
                    "correctness_passed": .bool(correctnessPassed),
                    "frame_budget_ms": .double(frameBudgetMS),
                    "coverage_mode": .string(
                        "planner_plus_source_anchored_subtitle_remap_300_clips_1000_subtitles"
                    ),
                    "timing_scope": .string(
                        "planner_and_subtitle_remap_excludes_correctness_validation"
                    )
                ],
                proofLogger: proofLogger
            )
            let p95 = Self.interactionPerformancePercentile(samples.sorted(), percentile: 0.95)
            return resultCount > 0 && correctnessPassed && p95 <= frameBudgetMS
        }

        func clipsAreGaplessAndValid(_ clips: [AISSProjectMappedClip]) -> Bool {
            let ordered = clips.sorted { $0.order < $1.order }
            guard ordered.allSatisfy({ $0.timelineEndFrame > $0.timelineStartFrame }) else {
                return false
            }
            return zip(ordered, ordered.dropFirst()).allSatisfy {
                $0.timelineEndFrame == $1.timelineStartFrame
            }
        }

        func subtitlesAreFrameValid(_ rows: [SubtitleSegment], totalFrames: Int) -> Bool {
            rows.allSatisfy {
                let range = FrameClockSync.segmentFrameRange(for: $0, fps: fps)
                return range.lowerBound >= 0
                    && range.upperBound >= range.lowerBound
                    && range.upperBound <= max(1, totalFrames)
            }
        }

        if !measure(caseID: "I1", name: "Trim a clip and ripple subtitles", operation: {
            let started = ProcessInfo.processInfo.systemUptime
            guard let result = NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: middleClip.id,
                edge: .trailing,
                direction: .shorten,
                frameDelta: 1,
                in: clipFixture,
                timelineFPS: fps,
                minimumFrameCount: 1
            ) else {
                return (0, false, Self.interactionPerformanceElapsedMS(since: started))
            }
            let recomputed = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: clipFixture,
                updatedClips: result.clips,
                subtitles: sourceRows,
                fps: fps
            )
            let measuredElapsedMS = Self.interactionPerformanceElapsedMS(since: started)
            let adjusted = result.clips.first { $0.id == middleClip.id }
            return (
                recomputed.count,
                result.clips.count == clipFixture.count
                    && adjusted?.timelineEndFrame == middleClip.timelineEndFrame - 1
                    && clipsAreGaplessAndValid(result.clips)
                    && subtitlesAreFrameValid(recomputed, totalFrames: totalFrames - 1),
                measuredElapsedMS
            )
        }) {
            assertionFailureCount += 1
        }
        if !measure(caseID: "I2", name: "Cut a clip and split crossing subtitles", operation: {
            let started = ProcessInfo.processInfo.systemUptime
            guard let result = NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: middleClip.id,
                at: cutFrame,
                in: clipFixture,
                timelineFPS: fps,
                minimumSideFrames: 1
            ) else {
                return (0, false, Self.interactionPerformanceElapsedMS(since: started))
            }
            let recomputed = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: clipFixture,
                updatedClips: result.clips,
                subtitles: sourceRows,
                fps: fps
            )
            let measuredElapsedMS = Self.interactionPerformanceElapsedMS(since: started)
            let left = result.clips.first { $0.id == middleClip.id }
            let right = result.clips.first { $0.id == result.rightClipID }
            return (
                recomputed.count,
                result.clips.count == clipFixture.count + 1
                    && left?.timelineEndFrame == cutFrame
                    && right?.timelineStartFrame == cutFrame
                    && clipsAreGaplessAndValid(result.clips)
                    && subtitlesAreFrameValid(recomputed, totalFrames: totalFrames),
                measuredElapsedMS
            )
        }) {
            assertionFailureCount += 1
        }
        let splitFixtureForJoin = NLEMulticlipTimelinePlanner.splittingClip(
            targetClipID: middleClip.id,
            at: cutFrame,
            in: clipFixture,
            timelineFPS: fps,
            minimumSideFrames: 1
        )
        if !measure(caseID: "I3", name: "Join adjacent split clips", operation: {
            let started = ProcessInfo.processInfo.systemUptime
            guard let split = splitFixtureForJoin,
                  let joined = NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                clipID: split.rightClipID,
                direction: .previous,
                in: split.clips,
                timelineFPS: fps
            ) else {
                return (0, false, Self.interactionPerformanceElapsedMS(since: started))
            }
            let recomputed = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: split.clips,
                updatedClips: joined.clips,
                subtitles: sourceRows,
                fps: fps
            )
            let measuredElapsedMS = Self.interactionPerformanceElapsedMS(since: started)
            let restored = joined.clips.first { $0.id == middleClip.id }
            return (
                recomputed.count,
                joined.clips.count == clipFixture.count
                    && restored?.timelineStartFrame == middleClip.timelineStartFrame
                    && restored?.timelineEndFrame == middleClip.timelineEndFrame
                    && restored?.sourceStartFrame == middleClip.sourceStartFrame
                    && restored?.sourceEndFrame == middleClip.sourceEndFrame
                    && clipsAreGaplessAndValid(joined.clips)
                    && subtitlesAreFrameValid(recomputed, totalFrames: totalFrames),
                measuredElapsedMS
            )
        }) {
            assertionFailureCount += 1
        }
        if !measure(caseID: "I4", name: "Move a clip and carry subtitles", operation: {
            let started = ProcessInfo.processInfo.systemUptime
            guard let result = NLEMulticlipTimelinePlanner.movingClip(
                clipID: middleClip.id,
                toSameTrackIndex: 0,
                in: clipFixture,
                timelineFPS: fps
            ) else {
                return (0, false, Self.interactionPerformanceElapsedMS(since: started))
            }
            let recomputed = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: clipFixture,
                updatedClips: result.clips,
                subtitles: sourceRows,
                fps: fps
            )
            let measuredElapsedMS = Self.interactionPerformanceElapsedMS(since: started)
            let moved = result.clips.min { $0.order < $1.order }
            return (
                recomputed.count,
                result.clips.count == clipFixture.count
                    && moved?.id == middleClip.id
                    && moved?.timelineStartFrame == 0
                    && moved?.sourceStartFrame == middleClip.sourceStartFrame
                    && moved?.sourceEndFrame == middleClip.sourceEndFrame
                    && clipsAreGaplessAndValid(result.clips)
                    && subtitlesAreFrameValid(recomputed, totalFrames: totalFrames),
                measuredElapsedMS
            )
        }) {
            assertionFailureCount += 1
        }

        let passed = assertionFailureCount == 0
        logBetaDeviceTestAssertion(
            "interaction_clip_performance_acceptance",
            passed: passed,
            fields: [
                "fixture_clip_count": .int(clipFixture.count),
                "fixture_subtitle_count": .int(sourceSubtitleCount),
                "sample_count_per_case": .int(sampleCount),
                "requires_exact_result_correctness": .bool(true),
                "frame_budget_ms": .double(frameBudgetMS),
                "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond)
            ],
            proofLogger: proofLogger
        )
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("interaction_clip_performance")
        fields["assertion_failure_count"] = .int(assertionFailureCount)
        fields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_interaction_clip_performance_completed", fields: fields)
        proofLogger.log("beta_device_test_interaction_clip_performance_completed", fields: fields)
        logAutomation("beta_device_test_completed", fields: fields)
        proofLogger.log("beta_device_test_completed", fields: fields)
    }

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
        let projectLoadProbe = makeEditingLatencyTierBProbe(
            caseID: "project_load"
        )
        await projectLoadProbe.start()
        let projectLoadExpectedSampleCount = projectLoadProbe.recordInputEvent()
        let projectLoadStartedUptime = ProcessInfo.processInfo.systemUptime
        let prepared = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        projectLoadProbe.bindInputToPresentationGeneration(
            inputGeneration: projectLoadExpectedSampleCount,
            targetInputPublicationGeneration:
                TimelineInputFramePresentationTransaction.shared.generation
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
        // Decision (2026-10-24, Q3 = A): "240 Hz" is a per-frame *time* budget,
        // not a cadence claim. The three budgets below are the verifiable
        // figures; the panel refresh rate is hardware context only. This gate
        // keeps its original value — it asserts the panel is fast enough for the
        // measurement to be meaningful, never that a cadence was reached.
        let displayRefreshHz = UIScreen.main.maximumFramesPerSecond
        let hardwareRefreshContextPassed = displayRefreshHz >= 120
        let frameBudgetMS = InteractionFrameBudgetPolicy.budgetMilliseconds()
        let displayFrameBudgetMS = InteractionFrameBudgetPolicy.visiblePresentationMilliseconds
        let stallBudgetMS = InteractionFrameBudgetPolicy.stallMilliseconds
        let viewportWindowingEnabled = EditorViewportWindowingFeature.isEnabled

        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields.merge([
            "workflow": .string("interaction_performance"),
            "fixture_duration_sec": .double(configuration.duration),
            "subtitle_count": .int(sourceSubtitleCount),
            "expected_subtitle_count": .int(1_000),
            "waveform_settled": .bool(waveformSettled),
            "maximum_frames_per_second": .int(displayRefreshHz),
            "frame_budget_target_hz": .int(InteractionFrameBudgetPolicy.targetRefreshHz),
            "frame_budget_ms": .double(frameBudgetMS),
            "display_frame_budget_ms": .double(displayFrameBudgetMS),
            "stall_budget_ms": .double(stallBudgetMS),
            "frame_budget_source": .string(InteractionFrameBudgetPolicy.budgetSource()),
            "editor_viewport_windowing_enabled": .bool(viewportWindowingEnabled),
            "stage": .string("started")
        ]) { _, new in new }
        logAutomation("beta_device_test_interaction_performance_started", fields: startedFields)
        proofLogger.log("beta_device_test_interaction_performance_started", fields: startedFields)

        logBetaDeviceTestAssertion(
            "interaction_performance_fixture",
            passed: subtitleCountPassed && hardwareRefreshContextPassed,
            fields: [
                "paired_subtitle_used": .bool(prepared.usedPairedSubtitle),
                "subtitle_count": .int(sourceSubtitleCount),
                "duration_sec": .double(videoState.duration),
                "maximum_frames_per_second": .int(displayRefreshHz),
                "frame_budget_ms": .double(frameBudgetMS),
                "display_frame_budget_ms": .double(displayFrameBudgetMS),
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
        let synchronousInputBudgetMS =
            InteractionFrameBudgetPolicy.budgetMilliseconds()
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

        var acceptanceFailureCount =
            coldTimelineP95 <= synchronousInputBudgetMS ? 0 : 1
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

        // Owner-requested 0...50% overview proof. This drives the product
        // interaction store so the real timeline receives each input. Tier B
        // resolves only after the mounted retained subtitle surface advances
        // beyond the generation captured before that input; display cadence by
        // itself is diagnostic and cannot pass the lane.
        let originalLowZoomProbeScale = timelineInteraction.zoomState.scale
        let originalLowZoomProbeViewport = timelineInteraction.viewportState
        let lowZoomProbeScale = pow(TimelineZoomState.maximumScale, 0.50)
        timelineInteraction.zoomToScale(
            lowZoomProbeScale,
            probeSource: "beta_device_test.low_zoom"
        )
        timelineInteraction.viewportState = TimelineViewportState(contentOffsetX: 0)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let lowZoomProbe = makeEditingLatencyTierBProbe(caseID: "LZ1")
        await lowZoomProbe.start()
        var lowZoomTierASamplesMS: [Double] = []
        lowZoomTierASamplesMS.reserveCapacity(48)
        for index in 0..<48 {
            let expected = lowZoomProbe.recordInputEvent()
            let sampleStarted = ProcessInfo.processInfo.systemUptime
            timelineInteraction.viewportState = TimelineViewportState(
                contentOffsetX: -CGFloat(index + 1) * 640
            )
            lowZoomTierASamplesMS.append(Self.interactionPerformanceElapsedMS(since: sampleStarted))
            lowZoomProbe.bindInputToPresentationGeneration(
                inputGeneration: expected,
                targetInputPublicationGeneration:
                    TimelineInputFramePresentationTransaction.shared.generation
            )
            _ = await lowZoomProbe.waitForInputCommit(expectedSampleCount: expected)
        }
        let lowZoomTierB = lowZoomProbe.stop()
        timelineInteraction.zoomToScale(
            originalLowZoomProbeScale,
            probeSource: "beta_device_test.low_zoom_restore"
        )
        timelineInteraction.viewportState = originalLowZoomProbeViewport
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
            timelineInteraction.zoomToScale(
                scale,
                probeSource: "beta_device_test.performance_scale"
            )
            let layout = TimelineViewportLayout.make(
                viewportWidth: viewportWidth,
                currentFrame: dragRange.upperBound,
                totalFrames: totalFrames,
                zoomState: TimelineZoomState(scale: scale)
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
                && Self.interactionPerformancePercentile(boundarySamples.sorted(), percentile: 0.50) <= synchronousInputBudgetMS
                && Self.interactionPerformancePercentile(boundarySamples.sorted(), percentile: 0.95) <= synchronousInputBudgetMS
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
                            ) <= synchronousInputBudgetMS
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
                        "frame_budget_ms": .double(InteractionFrameBudgetPolicy.budgetMilliseconds())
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
            sourceRows: sourceRows,
            totalFrames: totalFrames,
            triangleZoomScale: zoomScales.first ?? timelineZoomScale,
            coldTierASamplesMS: coldTimelineSamples,
            keyboardTierASamplesMS: keyboardResult.samplesMS,
            projectLoadElapsedMS: projectLoadElapsedMS,
            projectLoadTierB: projectLoadTierB,
            projectLoadTierC: projectLoadTierCAccumulator.summary,
            waveformSettled: waveformSettled,
            configuration: configuration,
            proofLogger: proofLogger
        )

        timelineInteraction.zoomToScale(
            zoomScales.first ?? timelineInteraction.zoomState.scale,
            probeSource: "beta_device_test.performance_settle"
        )
        let assertionFailureCount = (subtitleCountPassed ? 0 : 1)
            + (hardwareRefreshContextPassed ? 0 : 1)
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
                "d3_zero_zoom_scale_count": .int(d3ZoomSweep.zeroZoomScaleCount),
                "d3_zero_zoom_p95_worst_ms": .double(
                    (d3ZoomSweep.zeroZoomP95WorstMs * 100).rounded() / 100
                ),
                "d3_zero_zoom_max_worst_ms": .double(
                    (d3ZoomSweep.zeroZoomMaxWorstMs * 100).rounded() / 100
                ),
                "d3_zero_zoom_one_frame_budget_passed": .bool(
                    d3ZoomSweep.zeroZoomOneFrameBudgetPassed
                ),
                "d3_model_route_scale_count": .int(d3ZoomSweep.directTouchScaleCount),
                "d3_model_route_all_scales_passed": .bool(
                    d3ZoomSweep.directTouchAllScalesPassed
                ),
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

    /// Physical-device performance lane for an actual saved Taption project.
    ///
    /// Unlike `interaction_global_drag_performance`, this does not manufacture
    /// a 30-minute black media/1,000-subtitle/300-clip document. The staged
    /// FCPXML and its sibling `.assets` directory are hash-validated and opened
    /// through the shipped project-open path. The project sidecar supplies the
    /// expected subtitle/clip/media identity, and the lane waits until the
    /// Photos-backed AVPlayer item is ready before measuring exact 0/50/100%
    /// navigation. UIKit touch injection remains a separate XCUI proof.
    func performInteractionProjectDragPerformanceBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let projectURL = configuration.mediaURL
        let assetState: TaptionFCPXMLProjectAssetState?
        let expectedPackageClipCount: Int
        let assetValidationError: String?
        do {
            let opened = try FinalierProjectStore.open(url: projectURL)
            assetState = FinalierDocumentMapper.assetState(from: opened.decoded)
            expectedPackageClipCount = opened.decoded.timeline.clips.count
            assetValidationError = nil
        } catch {
            assetState = nil
            expectedPackageClipCount = 0
            assetValidationError = error.localizedDescription
        }

        let expectedSubtitleCount = assetState?.editEnvironment.editor?.subtitleSegmentCount ?? 0
        let expectedClipCount = expectedPackageClipCount
        let expectedMediaTotalFrames = assetState?.cutEvidenceTotalFrames ?? 0
        let expectedPhotoIdentifier = assetState?.editEnvironment.media?.photoLibraryIdentifier ?? ""
        let expectedPrefix = configuration.requiredMediaFilenamePrefix?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let projectFilenameMatched = expectedPrefix.map {
            projectURL.lastPathComponent.hasPrefix($0)
        } ?? true
        let projectOpened = assetState != nil
            && projectFilenameMatched
            && loadFinalierProject(from: projectURL)

        let runtimeDeadline = ProcessInfo.processInfo.systemUptime + 90
        while projectOpened,
              ProcessInfo.processInfo.systemUptime < runtimeDeadline {
            let itemReady = player?.currentItem?.status == .readyToPlay
            let documentReady = subtitles.filter { !$0.isGap }.count == expectedSubtitleCount
                && nleTimelineClips.count == expectedClipCount
                && videoState.totalFrames == expectedMediaTotalFrames
            let photoRuntimeReady = expectedPhotoIdentifier.isEmpty
                || (
                    selectedPhotoLibraryVideoIdentifier == expectedPhotoIdentifier
                    && nleRuntimeAssetByClipID.count >= expectedClipCount
                )
            if itemReady && documentReady && photoRuntimeReady {
                break
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }

        let playerItemStatus: String
        switch player?.currentItem?.status {
        case .readyToPlay?:
            playerItemStatus = "ready_to_play"
        case .failed?:
            playerItemStatus = "failed"
        case .unknown?:
            playerItemStatus = "unknown"
        case nil:
            playerItemStatus = "missing"
        @unknown default:
            playerItemStatus = "unknown_future"
        }

        let sourceRows = subtitles.filter { !$0.isGap }
        let actualSubtitleCount = sourceRows.count
        let actualClipCount = nleTimelineClips.count
        let allSubtitleTextPresent = sourceRows.allSatisfy {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let photoIdentifierMatched = !expectedPhotoIdentifier.isEmpty
            && selectedPhotoLibraryVideoIdentifier == expectedPhotoIdentifier
        let runtimeAssetsAttached = nleRuntimeAssetByClipID.count >= expectedClipCount
        let fixturePassed = projectOpened
            && expectedSubtitleCount > 0
            && expectedClipCount > 0
            && expectedMediaTotalFrames > 0
            && actualSubtitleCount == expectedSubtitleCount
            && actualClipCount == expectedClipCount
            && videoState.totalFrames == expectedMediaTotalFrames
            && allSubtitleTextPresent
            && photoIdentifierMatched
            && runtimeAssetsAttached
            && playerItemStatus == "ready_to_play"
            && UIScreen.main.maximumFramesPerSecond >= 120

        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields.merge([
            "workflow": .string("interaction_project_drag_performance"),
            "project_filename": .string(projectURL.lastPathComponent),
            "project_assets_validated": .bool(assetState != nil),
            "project_asset_validation_error": .string(assetValidationError ?? ""),
            "project_filename_matched": .bool(projectFilenameMatched),
            "expected_subtitle_count": .int(expectedSubtitleCount),
            "subtitle_count": .int(actualSubtitleCount),
            "expected_clip_count": .int(expectedClipCount),
            "clip_count": .int(actualClipCount),
            "expected_media_total_frames": .int(expectedMediaTotalFrames),
            "media_total_frames": .int(videoState.totalFrames),
            "timeline_total_frames": .int(timelineTotalFrames),
            "subtitle_text_all_present": .bool(allSubtitleTextPresent),
            "photo_identifier_matched": .bool(photoIdentifierMatched),
            "runtime_asset_count": .int(nleRuntimeAssetByClipID.count),
            "runtime_assets_attached": .bool(runtimeAssetsAttached),
            "player_item_status": .string(playerItemStatus),
            "source_name": .string(videoState.sourceName),
            "source_width": .int(Int(videoState.resolution.width.rounded())),
            "source_height": .int(Int(videoState.resolution.height.rounded())),
            "source_fps": .double(videoState.normalizedFPS),
            "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond),
            "nle_seek_preview_playback_active": .bool(
                nleSeekOptimizedPreviewRuntimeState.playbackUsesCache
            ),
            "nle_seek_preview_eligible_source_count": .int(
                nleSeekOptimizedPreviewRuntimeState.eligibleSourceCount
            ),
            "nle_seek_preview_cached_source_count": .int(
                nleSeekOptimizedPreviewRuntimeState.cachedSourceCount
            ),
            "nle_seek_preview_cached_clip_count": .int(
                nleSeekOptimizedPreviewRuntimeState.cachedClipCount
            ),
            "nle_seek_preview_generation_request_count": .int(
                nleSeekOptimizedPreviewRuntimeState
                    .generationRequestCount
            ),
            "nle_seek_preview_generation_status": .string(
                nleSeekOptimizedPreviewRuntimeState.generationStatus
            ),
            "stage": .string("started")
        ]) { _, new in new }
        logAutomation("beta_device_test_interaction_project_drag_performance_started", fields: startedFields)
        proofLogger.log("beta_device_test_interaction_project_drag_performance_started", fields: startedFields)
        logBetaDeviceTestAssertion(
            "interaction_project_drag_performance_fixture",
            passed: fixturePassed,
            fields: startedFields,
            proofLogger: proofLogger
        )

        guard fixturePassed else {
            var failedFields = startedFields
            failedFields["assertion_failure_count"] = .int(1)
            failedFields["status"] = .string("failed")
            logAutomation("beta_device_test_completed", fields: failedFields)
            proofLogger.log("beta_device_test_completed", fields: failedFields)
            return
        }

        // Touch-down memory barrier: retain the complete subtitle arrays,
        // frame indexes, clip array/index and existing waveform cache before
        // the first measured input. These are the same stores product gestures
        // use; there is no per-tick document decode or projection rebuild.
        prepareTimelineNavigationMemorySnapshot()
        let navigationCache = timelineDerivedState()
        if nleSyncedClipIndex == nil {
            nleSyncedClipIndex = NLEMulticlipTimelinePlanner.SyncedClipIndex(
                clips: nleTimelineClips
            )
        }
        let clipIndex = nleSyncedClipIndex
        let memorySnapshotPassed =
            navigationCache.displayedSubtitles.count == expectedSubtitleCount
            && navigationCache.displayedSubtitleFrameIndex.segmentCount == expectedSubtitleCount
            && navigationCache.timelineSubtitleFrameIndex.segmentCount
                == navigationCache.timelineSubtitles.count
            && clipIndex?.clipCount == expectedClipCount
            && timelineCache != nil
        logBetaDeviceTestAssertion(
            "interaction_project_drag_performance_memory_snapshot",
            passed: memorySnapshotPassed,
            fields: [
                "subtitle_array_count": .int(navigationCache.displayedSubtitles.count),
                "displayed_subtitle_index_count": .int(
                    navigationCache.displayedSubtitleFrameIndex.segmentCount
                ),
                "timeline_subtitle_array_count": .int(navigationCache.timelineSubtitles.count),
                "timeline_subtitle_index_count": .int(
                    navigationCache.timelineSubtitleFrameIndex.segmentCount
                ),
                "clip_array_count": .int(nleTimelineClips.count),
                "clip_index_count": .int(clipIndex?.clipCount ?? 0),
                "waveform_peak_count": .int(waveformPeaks.count),
                "waveform_cache_level_count": .int(waveformCache.levels.count),
                "waveform_loading": .bool(waveformLoadState.isLoading),
                "timeline_cache_ready": .bool(timelineCache != nil),
                "status": .string(memorySnapshotPassed ? "ok" : "failed")
            ],
            proofLogger: proofLogger
        )

        let originalZoom = timelineInteraction.zoomState.scale
        let originalViewport = timelineInteraction.viewportState
        let originalVideoState = videoState
        let originalSilentVideoState = silentVideoState
        let originalSelectedSubtitleID = selectedSubtitleID
        let originalSelectedClipID = selectedNLEClipID
        let totalFrames = max(1, editableTimelineTotalFrames)
        let tickCount = 120
        let frameBudgetMS = InteractionFrameBudgetPolicy.budgetMilliseconds()
        let displayFrameBudgetMS = (
            InteractionFrameBudgetPolicy.displayFrameMilliseconds() * 100
        ).rounded(.up) / 100
        let stallBudgetMS = InteractionFrameBudgetPolicy.stallMilliseconds
        let releaseSeekCompletionBudgetMS = 100.0
        let initialWaveformWasLoading = waveformLoadState.isLoading

        struct Lane {
            let percent: Int
            let phase: String
        }
        let settledWaveform = await waitForInteractionPerformanceWaveform(timeoutSeconds: 90)
        let waveformPhase = settledWaveform ? "waveform_settled" : "waveform_timeout"
        let lanes = [
            Lane(percent: 50, phase: "\(waveformPhase)_0"),
            Lane(percent: 0, phase: waveformPhase),
            Lane(percent: 50, phase: "\(waveformPhase)_1"),
            Lane(percent: 50, phase: "\(waveformPhase)_2"),
            Lane(percent: 100, phase: waveformPhase)
        ]
        var failingLaneCount = 0
        var decoderSettleOverBudgetLaneCount = 0
        var fiftyPercentP95WorstMS = 0.0
        var fiftyPercentMaxWorstMS = 0.0
        var fiftyPercentLaneCount = 0
        var capturedFiftyPercentSnapshot = false

        for lane in lanes {
            videoState = originalVideoState
            silentVideoState = originalSilentVideoState
            selectedSubtitleID = originalSelectedSubtitleID
            selectedNLEClipID = originalSelectedClipID
            activeTimelineScrubPreviewFrame = nil
            let scale = TimelineZoomState.scale(forDisplayPercent: lane.percent)
            // Set the persisted model truth, not only the interaction store.
            // Otherwise the normal 200 ms workspace propagation can restore
            // the previous value halfway through a measured lane.
            timelineZoomScale = scale
            timelineInteraction.viewportState = TimelineViewportState()
            prepareTimelineNavigationMemorySnapshot()
            try? await Task.sleep(nanoseconds: 250_000_000)
            let observedZoomScale = timelineInteraction.zoomState.scale
            let observedZoomPercent = TimelineZoomState.displayPercent(
                forScale: observedZoomScale
            )
            let zoomExact = observedZoomPercent == lane.percent
                && abs(observedZoomScale - scale) <= 0.000_001

            // One full-width direct drag at the current zoom. At fit this is
            // the complete project; at 50% it is exactly one visible viewport,
            // matching the physical finger route instead of teleporting across
            // half the document per lane.
            let viewportWidth = max(1, UIScreen.main.bounds.width)
            let contentWidth = TimelineZoomState(scale: observedZoomScale)
                .contentWidth(fitting: viewportWidth)
            let viewportFrameSpan = min(
                totalFrames,
                max(
                    1,
                    Int(
                        ceil(
                            Double(totalFrames)
                                * Double(viewportWidth / max(1, contentWidth))
                        )
                    )
                )
            )
            let centerFrame = totalFrames / 2
            var lowerFrame = max(0, centerFrame - viewportFrameSpan / 2)
            var upperFrame = min(totalFrames, lowerFrame + viewportFrameSpan)
            if upperFrame - lowerFrame < viewportFrameSpan {
                lowerFrame = max(0, upperFrame - viewportFrameSpan)
            }
            upperFrame = max(lowerFrame + 1, upperFrame)
            let span = upperFrame - lowerFrame

            // Begin from the frame already under the user's finger. The former
            // harness charged a synthetic jump from the previous lane to the
            // first sample, which forced a cold materialization-window rebuild
            // at tick zero. A real one-screen drag starts from the currently
            // presented viewport, so settle that exact start frame before
            // arming the measured interval.
            await withCheckedContinuation { continuation in
                scrubTimelineNavigation(
                    toFrame: lowerFrame,
                    finished: true,
                    timelineIsExpanded: true,
                    bypassesVADSnapping: true,
                    usesGlobalCanvasOverviewSeekThrottle: true,
                    seekCompletionHandler: { _ in
                        continuation.resume()
                    }
                )
            }
            // The model release above owns the one product AVPlayer seek.
            // Await its decoder completion. This synthetic lane setup then
            // performs a root `videoState` publish that a real continuous drag
            // does not: Instruments showed its SwiftUI graph/layout cleanup
            // extending into the first measured ticks even though the retained
            // timeline transform had already settled. Drain that setup-only
            // transaction before arming the measurement so the result covers
            // product drag frames, not the harness's teleport between lanes.
            // This pause exists only in the DEBUG physical probe; shipping
            // gestures receive every input immediately.
            try? await Task.sleep(nanoseconds: 500_000_000)

            // The real UIKit pan recognizer publishes `.began` before its first
            // `.changed` frame. Arm the model-only benchmark at the settled
            // start frame as the equivalent touch-down so retained transcript,
            // playhead, and translation-driver lifecycle work is complete
            // before the first measured movement. Without this explicit arm,
            // the synthetic lane charged gesture-start setup to tick zero even
            // though the shipping recognizer performs it at touch-down.
            let gestureArmCaseID =
                "actual_project_\(lane.percent)_\(lane.phase)_gesture_arm"
            EditingLatencyInstrumentation.shared.beginCase(gestureArmCaseID)
            let gestureArmStarted = ProcessInfo.processInfo.systemUptime
            let gestureArmPresentationBefore =
                TimelineRetainedContentPresentationProbe.shared.snapshot(
                    surfaceRole: "subtitle_frame_track"
                )
            PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
            scrubTimelineNavigation(
                toFrame: lowerFrame,
                finished: false,
                timelineIsExpanded: true,
                bypassesVADSnapping: true,
                usesGlobalCanvasOverviewSeekThrottle: true
            )
            let subtitlePresentationSetupExpectedOffsetX = TimelineViewportLayout.make(
                viewportWidth: viewportWidth,
                currentFrame: lowerFrame,
                totalFrames: totalFrames,
                zoomState: TimelineZoomState(scale: observedZoomScale),
                displayScale: UIScreen.main.scale
            ).contentOffsetX
            let subtitlePresentationSetupTolerancePX =
                1 / max(1, UIScreen.main.scale)
            let subtitlePresentationSetupStarted =
                ProcessInfo.processInfo.systemUptime
            let subtitlePresentationSetupDeadline =
                subtitlePresentationSetupStarted + 0.25
            var subtitlePresentationSetupSnapshot =
                TimelineRetainedContentPresentationProbe.shared.snapshot(
                    surfaceRole: "subtitle_frame_track"
                )
            while (
                subtitlePresentationSetupSnapshot.sampleCount == 0
                    || abs(
                        subtitlePresentationSetupSnapshot.appliedOffsetX
                            - subtitlePresentationSetupExpectedOffsetX
                    ) > subtitlePresentationSetupTolerancePX
            ),
            ProcessInfo.processInfo.systemUptime < subtitlePresentationSetupDeadline {
                try? await Task.sleep(nanoseconds: 1_000_000)
                subtitlePresentationSetupSnapshot =
                    TimelineRetainedContentPresentationProbe.shared.snapshot(
                        surfaceRole: "subtitle_frame_track"
                    )
            }
            let gestureArmPresentationAfter =
                TimelineRetainedContentPresentationProbe.shared.snapshot(
                    surfaceRole: "subtitle_frame_track"
                )
            let gestureArmCounters =
                EditingLatencyInstrumentation.shared.endCase(gestureArmCaseID)
            let gestureArmElapsedMS = max(
                0,
                ProcessInfo.processInfo.systemUptime - gestureArmStarted
            ) * 1_000
            let gestureArmTransformDelta =
                gestureArmPresentationAfter.sampleCount
                    >= gestureArmPresentationBefore.sampleCount
                ? gestureArmPresentationAfter.sampleCount
                    - gestureArmPresentationBefore.sampleCount
                : 0
            let gestureArmMismatchDelta =
                gestureArmPresentationAfter.layerMismatchCount
                    >= gestureArmPresentationBefore.layerMismatchCount
                ? gestureArmPresentationAfter.layerMismatchCount
                    - gestureArmPresentationBefore.layerMismatchCount
                : 0

            editingLatencyVideoStatePublishCount = 0
            editingLatencyMidScrubVideoStatePublishCount = 0
            editingLatencyScrubSeekDecisionCount = 0
            editingLatencyScrubSeekCompletionCount = 0
            editingLatencySelectedSubtitlePublishCount = 0
            editingLatencySelectedNLEClipPublishCount = 0
            editingLatencyOverviewDeferredSelectionSuppressedCount = 0
            playbackController.resetScrubSeekDecoderDebugSnapshot()
            let timelineRebuildCountBefore = betaDeviceTimelineFullRebuildCount

            var tierC = EditingLatencyTierCAccumulator()
            tierC.record(
                sample: PlaybackResourceSampler.sample(),
                thermalState: Self.editingLatencyThermalStateLabel(
                    ProcessInfo.processInfo.thermalState
                )
            )
            let probe = makeEditingLatencyTierBProbe(
                caseID: "actual_project_\(lane.percent)_\(lane.phase)"
            )
            // The probe's two display-settle frames now observe an already
            // armed gesture, matching the product touch-down/movement order.
            await probe.start()
            let retainedSubtitlePresentationBefore =
                TimelineRetainedContentPresentationProbe.shared.snapshot(
                    surfaceRole: "subtitle_frame_track"
                )
            let subtitlePresentationSetupElapsedMS = max(
                0,
                ProcessInfo.processInfo.systemUptime
                    - subtitlePresentationSetupStarted
            ) * 1_000
            let subtitlePresentationSetupOffsetErrorPX = abs(
                retainedSubtitlePresentationBefore.appliedOffsetX
                    - subtitlePresentationSetupExpectedOffsetX
            )
            let subtitlePresentationSetupSettled =
                retainedSubtitlePresentationBefore.sampleCount > 0
                && subtitlePresentationSetupOffsetErrorPX
                    <= subtitlePresentationSetupTolerancePX

            var requestWallSamplesMS: [Double] = []
            requestWallSamplesMS.reserveCapacity(tickCount)
            var measuredTargetFrames: [Int] = []
            measuredTargetFrames.reserveCapacity(tickCount)
            var subtitleBoundaryCrossedByTick: [Bool] = []
            subtitleBoundaryCrossedByTick.reserveCapacity(tickCount)
            var previewSeekPerformedByTick: [Bool] = []
            previewSeekPerformedByTick.reserveCapacity(tickCount)
            var decoderCompletionByTick: [Bool] = []
            decoderCompletionByTick.reserveCapacity(tickCount)
            var decoderCompletionLatencyByTickMS: [Double] = []
            decoderCompletionLatencyByTickMS.reserveCapacity(tickCount)
            var previousMeasuredSubtitleID: UUID?
            var activeSubtitleSampleCount = 0
            var blankActiveSubtitleSampleCount = 0
            var clipCoveredSampleCount = 0
            var expectedClipCoveredSampleCount = 0
            var firstInputCounters = EditingLatencyCounterSnapshot.empty
            var firstInputRetainedTransformDelta: UInt64 = 0
            var firstInputRetainedMismatchDelta: UInt64 = 0
            var firstInputRetainedOffsetErrorPX = 0.0
            for tick in 0..<tickCount {
                let progress = Double(tick + 1) / Double(max(1, tickCount))
                let targetFrame = FrameClockSync.clampedFrame(
                    lowerFrame + Int(progress * Double(span)),
                    totalFrames: totalFrames
                )
                measuredTargetFrames.append(targetFrame)
                let measuredProjection = navigationCache.timelineSubtitleFrameIndex
                    .activeSegmentProjection(currentFrame: targetFrame)
                let measuredSubtitleID = measuredProjection?.segment.isGap == false
                    ? measuredProjection?.id
                    : nil
                subtitleBoundaryCrossedByTick.append(
                    tick > 0 && measuredSubtitleID != previousMeasuredSubtitleID
                )
                previousMeasuredSubtitleID = measuredSubtitleID
                if let projection = measuredProjection,
                   !projection.segment.isGap {
                    activeSubtitleSampleCount += 1
                    if projection.segment.text
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .isEmpty {
                        blankActiveSubtitleSampleCount += 1
                    }
                }
                // A timeline duration is an end boundary, while clip ranges
                // are end-exclusive. At fit zoom the final input can therefore
                // land exactly on the project tail without a containing clip.
                // Compare actual index coverage with that domain truth instead
                // of falsely requiring 120/120 clip hits.
                if targetFrame < nleTimelineTotalFrames {
                    expectedClipCoveredSampleCount += 1
                }
                if clipIndex?.syncedClipID(at: targetFrame) != nil {
                    clipCoveredSampleCount += 1
                }

                let firstInputCountersBefore = tick == 0
                    ? probe.counterSnapshot()
                    : .empty
                let firstInputPresentationBefore = tick == 0
                    ? TimelineRetainedContentPresentationProbe.shared.snapshot(
                        surfaceRole: "subtitle_frame_track"
                    )
                    : nil
                let decoderBefore =
                    playbackController.scrubSeekDecoderDebugSnapshot()
                let expectedSampleCount = probe.recordInputEvent()
                let requestStarted = ProcessInfo.processInfo.systemUptime
                let seekCompletionCountBefore = editingLatencyScrubSeekCompletionCount
                scrubTimelineNavigation(
                    toFrame: targetFrame,
                    finished: false,
                    timelineIsExpanded: true,
                    bypassesVADSnapping: true,
                    usesGlobalCanvasOverviewSeekThrottle: true
                )
                previewSeekPerformedByTick.append(
                    editingLatencyScrubSeekCompletionCount > seekCompletionCountBefore
                )
                requestWallSamplesMS.append(
                    max(0, ProcessInfo.processInfo.systemUptime - requestStarted) * 1_000
                )
                probe.bindInputToPresentationGeneration(
                    inputGeneration: expectedSampleCount,
                    targetInputPublicationGeneration:
                        TimelineInputFramePresentationTransaction.shared
                            .generation
                )
                _ = await probe.waitForInputCommit(
                    expectedSampleCount: expectedSampleCount
                )
                let decoderAfter =
                    playbackController.scrubSeekDecoderDebugSnapshot()
                decoderCompletionByTick.append(
                    decoderAfter.completionCount
                        > decoderBefore.completionCount
                )
                decoderCompletionLatencyByTickMS.append(
                    decoderAfter.lastCompletionLatencyMilliseconds
                )
                if tick == 0, let firstInputPresentationBefore {
                    firstInputCounters = probe.counterSnapshot().delta(
                        since: firstInputCountersBefore
                    )
                    let firstInputPresentationAfter =
                        TimelineRetainedContentPresentationProbe.shared.snapshot(
                            surfaceRole: "subtitle_frame_track"
                        )
                    firstInputRetainedTransformDelta =
                        firstInputPresentationAfter.sampleCount
                            >= firstInputPresentationBefore.sampleCount
                        ? firstInputPresentationAfter.sampleCount
                            - firstInputPresentationBefore.sampleCount
                        : 0
                    firstInputRetainedMismatchDelta =
                        firstInputPresentationAfter.layerMismatchCount
                            >= firstInputPresentationBefore.layerMismatchCount
                        ? firstInputPresentationAfter.layerMismatchCount
                            - firstInputPresentationBefore.layerMismatchCount
                        : 0
                    let firstInputExpectedOffsetX = TimelineViewportLayout.make(
                        viewportWidth: viewportWidth,
                        currentFrame: targetFrame,
                        totalFrames: totalFrames,
                        zoomState: TimelineZoomState(scale: observedZoomScale),
                        displayScale: UIScreen.main.scale
                    ).contentOffsetX
                    firstInputRetainedOffsetErrorPX = abs(
                        firstInputPresentationAfter.appliedOffsetX
                            - firstInputExpectedOffsetX
                    )
                }
            }

            let midScrubRootPublishCount = editingLatencyMidScrubVideoStatePublishCount
            let midDragSelectedSubtitlePublishCount =
                editingLatencySelectedSubtitlePublishCount
            let midDragSelectedClipPublishCount =
                editingLatencySelectedNLEClipPublishCount
            let deferredSelectionSuppressedCount =
                editingLatencyOverviewDeferredSelectionSuppressedCount
            let releaseTargetFrame = FrameClockSync.clampedFrame(
                upperFrame,
                totalFrames: totalFrames
            )
            // Stop the live-movement probe before finger-up. The exact
            // release seek can legitimately make the video decoder miss a
            // presentation interval, but that is not a dropped drag frame.
            // Measure that random-access handoff separately and await it so it
            // cannot leak into the following zoom lane.
            let retainedSubtitlePresentationBeforeRelease =
                TimelineRetainedContentPresentationProbe.shared.snapshot(
                    surfaceRole: "subtitle_frame_track"
                )
            let tierB = probe.stop()
            // The release completion is delivered from AVFoundation's callback
            // context on every route except the inline ones, so an awaiting
            // main-actor caller cannot observe it until the main run loop turns.
            // Measure that occupancy across the wait: it is the only way to tell
            // a slow decoder from a blocked main thread, and build 653's
            // 5292.835 ms release lived entirely in this window while its
            // decoder completion measured 7.39 ms. Never restart a window
            // another owner armed; report no observation instead of stealing
            // theirs.
            let releaseStallProbeArmed = !MainActorStallProbe.shared.isArmed
            if releaseStallProbeArmed {
                MainActorStallProbe.shared.begin()
            }
            let releaseSeekStarted = ProcessInfo.processInfo.systemUptime
            var releaseRequestReturnedUptime = releaseSeekStarted
            var releaseImmediateCommittedFrame = videoState.currentFrame
            let releaseSeekCompleted: Bool = await withCheckedContinuation { continuation in
                scrubTimelineNavigation(
                    toFrame: releaseTargetFrame,
                    finished: true,
                    timelineIsExpanded: true,
                    bypassesVADSnapping: true,
                    usesGlobalCanvasOverviewSeekThrottle: true,
                    seekCompletionHandler: { completed in
                        continuation.resume(returning: completed)
                    }
                )
                // The retained timeline and model commit synchronously on
                // finger-up. AVPlayer may still be decoding the same exact
                // long-GOP frame off-main; capture both facts separately.
                releaseImmediateCommittedFrame = videoState.currentFrame
                PerformanceInteractionIntervalRecorder.shared.end(.scrub)
                releaseRequestReturnedUptime =
                    ProcessInfo.processInfo.systemUptime
            }
            let releaseObservedUptime = ProcessInfo.processInfo.systemUptime
            let releaseStallSnapshot = releaseStallProbeArmed
                ? MainActorStallProbe.shared.end()
                : MainActorStallSnapshot()
            let releaseRequestWallMS = max(
                0,
                releaseRequestReturnedUptime - releaseSeekStarted
            ) * 1_000
            let releaseSeekCompletionMS = max(
                0,
                releaseObservedUptime - releaseSeekStarted
            ) * 1_000
            let releaseDecoderSnapshot =
                playbackController.scrubSeekDecoderDebugSnapshot()
            let releaseSettle =
                playbackController.terminalScrubSeekSettleSnapshot()
            // Fail closed: the stage record only replaces the conflated wall
            // measurement when this release actually filled it in and AVPlayer
            // reported the decode finished. An unfilled record reads as zero,
            // which must never be mistaken for a fast release.
            let releaseSettleStageObserved =
                releaseSettle.hasObservation
                && releaseSettle.observedDecoderCompletion
                && releaseSettle.completed
            let releaseDecoderSettleMS = releaseSettleStageObserved
                ? releaseSettle.decoderSettleMilliseconds
                : releaseSeekCompletionMS
            let releaseMainActorPublishMS = releaseSettle.isDelivered
                ? releaseSettle.mainActorPublishMilliseconds(
                    observedUptime: releaseObservedUptime
                )
                : 0
            let releaseImmediateFrameMatched =
                releaseImmediateCommittedFrame == releaseTargetFrame
            let releaseFrameMatched =
                releaseImmediateFrameMatched
                && videoState.currentFrame == releaseTargetFrame
            let retainedSubtitlePresentationAfterRelease =
                TimelineRetainedContentPresentationProbe.shared.snapshot(
                    surfaceRole: "subtitle_frame_track"
                )
            let retainedSubtitlePresentationSampleDelta =
                retainedSubtitlePresentationBeforeRelease.sampleCount
                    >= retainedSubtitlePresentationBefore.sampleCount
                ? retainedSubtitlePresentationBeforeRelease.sampleCount
                    - retainedSubtitlePresentationBefore.sampleCount
                : 0
            let retainedSubtitlePresentationReverseDelta =
                retainedSubtitlePresentationBeforeRelease.reverseDirectionCount
                    >= retainedSubtitlePresentationBefore.reverseDirectionCount
                ? retainedSubtitlePresentationBeforeRelease.reverseDirectionCount
                    - retainedSubtitlePresentationBefore.reverseDirectionCount
                : 0
            let retainedSubtitlePresentationMismatchDelta =
                retainedSubtitlePresentationBeforeRelease.layerMismatchCount
                    >= retainedSubtitlePresentationBefore.layerMismatchCount
                ? retainedSubtitlePresentationBeforeRelease.layerMismatchCount
                    - retainedSubtitlePresentationBefore.layerMismatchCount
                : 0
            let retainedSubtitlePresentationOffsetDelta = abs(
                retainedSubtitlePresentationBeforeRelease.appliedOffsetX
                    - retainedSubtitlePresentationBefore.appliedOffsetX
            )
            let retainedSubtitleReleaseSampleDelta =
                retainedSubtitlePresentationAfterRelease.sampleCount
                    >= retainedSubtitlePresentationBeforeRelease.sampleCount
                ? retainedSubtitlePresentationAfterRelease.sampleCount
                    - retainedSubtitlePresentationBeforeRelease.sampleCount
                : 0
            let retainedSubtitleReleaseReverseDelta =
                retainedSubtitlePresentationAfterRelease.reverseDirectionCount
                    >= retainedSubtitlePresentationBeforeRelease.reverseDirectionCount
                ? retainedSubtitlePresentationAfterRelease.reverseDirectionCount
                    - retainedSubtitlePresentationBeforeRelease.reverseDirectionCount
                : 0
            let retainedSubtitleReleaseMismatchDelta =
                retainedSubtitlePresentationAfterRelease.layerMismatchCount
                    >= retainedSubtitlePresentationBeforeRelease.layerMismatchCount
                ? retainedSubtitlePresentationAfterRelease.layerMismatchCount
                    - retainedSubtitlePresentationBeforeRelease.layerMismatchCount
                : 0
            let retainedSubtitleReleaseExpectedOffsetX = TimelineViewportLayout.make(
                viewportWidth: viewportWidth,
                currentFrame: releaseTargetFrame,
                totalFrames: totalFrames,
                zoomState: TimelineZoomState(scale: observedZoomScale),
                displayScale: UIScreen.main.scale
            ).contentOffsetX
            let retainedSubtitleReleaseOffsetErrorPX = abs(
                retainedSubtitlePresentationAfterRelease.appliedOffsetX
                    - retainedSubtitleReleaseExpectedOffsetX
            )
            let retainedSubtitleReleasePresentationPassed =
                !TimelineRetainedContentPresentationPolicy.isProven
                || (
                    retainedSubtitleReleaseReverseDelta == 0
                    && retainedSubtitleReleaseMismatchDelta == 0
                    && retainedSubtitleReleaseOffsetErrorPX
                        <= subtitlePresentationSetupTolerancePX
                )
            let retainedSubtitlePresentationRequired =
                TimelineRetainedContentPresentationPolicy.isProven
                && contentWidth > viewportWidth + 1
            let retainedSubtitlePresentationSetupPassed =
                !TimelineRetainedContentPresentationPolicy.isProven
                || subtitlePresentationSetupSettled
            let retainedSubtitlePresentationPassed =
                !retainedSubtitlePresentationRequired
                || (
                    retainedSubtitlePresentationSampleDelta >= UInt64(tickCount)
                    && retainedSubtitlePresentationOffsetDelta >= viewportWidth * 0.5
                    && retainedSubtitlePresentationReverseDelta == 0
                    && retainedSubtitlePresentationMismatchDelta == 0
                )
            tierC.record(
                sample: PlaybackResourceSampler.sample(),
                thermalState: Self.editingLatencyThermalStateLabel(
                    ProcessInfo.processInfo.thermalState
                )
            )

            let inputLatency = tierB.inputLatency
            let rawInputLatency = tierB.inputLatencySamplesMilliseconds
            let slowInputIndices = rawInputLatency.indices.filter {
                rawInputLatency[$0] > displayFrameBudgetMS
            }
            let slowInputBoundaryCount = slowInputIndices.reduce(into: 0) { count, index in
                if index < subtitleBoundaryCrossedByTick.count,
                   subtitleBoundaryCrossedByTick[index] {
                    count += 1
                }
            }
            let slowInputSeekCount = slowInputIndices.reduce(into: 0) { count, index in
                if index < previewSeekPerformedByTick.count,
                   previewSeekPerformedByTick[index] {
                    count += 1
                }
            }
            let slowInputDecoderCompletionCount =
                slowInputIndices.reduce(into: 0) { count, index in
                    if index < decoderCompletionByTick.count,
                       decoderCompletionByTick[index] {
                        count += 1
                    }
                }
            let slowInputSamples = slowInputIndices.prefix(16).map { index in
                let frame = index < measuredTargetFrames.count
                    ? measuredTargetFrames[index]
                    : -1
                let boundary = index < subtitleBoundaryCrossedByTick.count
                    && subtitleBoundaryCrossedByTick[index]
                let seek = index < previewSeekPerformedByTick.count
                    && previewSeekPerformedByTick[index]
                let decoderCompletion = index < decoderCompletionByTick.count
                    && decoderCompletionByTick[index]
                let decoderLatency = index < decoderCompletionLatencyByTickMS.count
                    ? decoderCompletionLatencyByTickMS[index]
                    : 0
                return "\(index):\(frame):\(String(format: "%.2f", rawInputLatency[index]))"
                    + ":b\(boundary ? 1 : 0):s\(seek ? 1 : 0)"
                    + ":d\(decoderCompletion ? 1 : 0)"
                    + ":dl\(String(format: "%.2f", decoderLatency))"
            }.joined(separator: ",")
            let maximumInputIndex = rawInputLatency.indices.max {
                rawInputLatency[$0] < rawInputLatency[$1]
            }
            let requestSummary = EditingLatencyDistributionSummary.make(
                samplesMS: requestWallSamplesMS
            )
            let firstInputRequestWallMS = requestWallSamplesMS.first ?? 0
            let firstInputDisplayLatencyMS = rawInputLatency.first ?? 0
            let firstInputStartedAfterPreviousDisplayMS =
                tierB.inputStartedAfterPreviousDisplaySamplesMilliseconds.first ?? 0
            let firstInputResolvedDisplayIntervalMS =
                tierB.inputResolvedDisplayIntervalSamplesMilliseconds.first ?? 0
            let firstInputPerformedPreviewSeek =
                previewSeekPerformedByTick.first ?? false
            let tierCSummary = tierC.summary
            let timelineRebuildDelta = max(
                0,
                betaDeviceTimelineFullRebuildCount - timelineRebuildCountBefore
            )
            let dragPathPassed =
                zoomExact
                && retainedSubtitlePresentationSetupPassed
                && inputLatency.sampleCount == tickCount
                && requestSummary.p95Milliseconds <= frameBudgetMS
                && requestSummary.maximumMilliseconds <= stallBudgetMS
                && EditingLatencyPresentationAcceptancePolicy.passes(
                    p95Milliseconds: inputLatency.p95Milliseconds,
                    maximumMilliseconds: inputLatency.maximumMilliseconds,
                    displayFrameBudgetMilliseconds: displayFrameBudgetMS,
                    stallBudgetMilliseconds: stallBudgetMS,
                    timeoutCount: tierB.inputTimeoutCount,
                    overBudgetCount: tierB.inputPresentationOverBudgetCount,
                    generationMatched:
                        tierB.displayBoundaryGenerationMatched
                )
                && midScrubRootPublishCount == 0
                && midDragSelectedSubtitlePublishCount == 0
                && midDragSelectedClipPublishCount == 0
                && deferredSelectionSuppressedCount > 0
                && editingLatencyVideoStatePublishCount <= 1
                && timelineRebuildDelta == 0
                && activeSubtitleSampleCount > 0
                && blankActiveSubtitleSampleCount == 0
                && expectedClipCoveredSampleCount > 0
                && clipCoveredSampleCount == expectedClipCoveredSampleCount
                && retainedSubtitlePresentationPassed
            let releaseCommitPassed =
                releaseFrameMatched
                && releaseSeekCompleted
            // The budget judges decoder settle, which is finger-up until the
            // exact release frame is decoded. Delivery and main-actor
            // scheduling are reported beside it instead of inside it.
            let releaseDecoderSettleBudgetPassed =
                releaseCommitPassed
                && releaseDecoderSettleMS <= releaseSeekCompletionBudgetMS
            let lanePassed =
                dragPathPassed
                && releaseCommitPassed
                && retainedSubtitleReleasePresentationPassed
                && subtitles.filter { !$0.isGap }.count == expectedSubtitleCount
                && nleTimelineClips.count == expectedClipCount
                && player?.currentItem?.status == .readyToPlay
            if !lanePassed {
                failingLaneCount += 1
            }
            if !releaseDecoderSettleBudgetPassed {
                decoderSettleOverBudgetLaneCount += 1
            }
            if lane.percent == 50 {
                fiftyPercentLaneCount += 1
                fiftyPercentP95WorstMS = max(
                    fiftyPercentP95WorstMS,
                    inputLatency.p95Milliseconds
                )
                fiftyPercentMaxWorstMS = max(
                    fiftyPercentMaxWorstMS,
                    inputLatency.maximumMilliseconds
                )
            }

            let fields: [String: AutomationLogValue] = [
                "proof_scope": .string(
                    "physical_device_actual_project_model_route_plus_display_link"
                ),
                "product_touch_injection_exercised": .bool(false),
                "content_translation_acknowledged": .bool(
                    retainedSubtitlePresentationPassed
                ),
                // Kept explicit so older report readers do not misinterpret
                // the isolated SwiftUI translation driver as the retired
                // UIHostingController CALayer route.
                "calayer_presentation_acknowledged": .bool(false),
                "retained_subtitle_transform_required": .bool(
                    retainedSubtitlePresentationRequired
                ),
                "retained_subtitle_transform_applied_count": .int(
                    Int(min(retainedSubtitlePresentationSampleDelta, UInt64(Int.max)))
                ),
                "retained_subtitle_transform_offset_delta_px": .double(
                    Double(retainedSubtitlePresentationOffsetDelta)
                ),
                "retained_subtitle_transform_reverse_count": .int(
                    Int(min(retainedSubtitlePresentationReverseDelta, UInt64(Int.max)))
                ),
                "retained_subtitle_transform_layer_mismatch_count": .int(
                    Int(min(retainedSubtitlePresentationMismatchDelta, UInt64(Int.max)))
                ),
                "retained_subtitle_transform_passed": .bool(
                    retainedSubtitlePresentationPassed
                ),
                "retained_subtitle_setup_expected_offset_x": .double(
                    Double(subtitlePresentationSetupExpectedOffsetX)
                ),
                "retained_subtitle_setup_applied_offset_x": .double(
                    Double(retainedSubtitlePresentationBefore.appliedOffsetX)
                ),
                "retained_subtitle_setup_offset_error_px": .double(
                    Double(subtitlePresentationSetupOffsetErrorPX)
                ),
                "retained_subtitle_setup_tolerance_px": .double(
                    Double(subtitlePresentationSetupTolerancePX)
                ),
                "retained_subtitle_setup_elapsed_ms": .double(
                    subtitlePresentationSetupElapsedMS
                ),
                "retained_subtitle_setup_settled": .bool(
                    subtitlePresentationSetupSettled
                ),
                "retained_subtitle_release_transform_applied_count": .int(
                    Int(min(retainedSubtitleReleaseSampleDelta, UInt64(Int.max)))
                ),
                "retained_subtitle_release_transform_reverse_count": .int(
                    Int(min(retainedSubtitleReleaseReverseDelta, UInt64(Int.max)))
                ),
                "retained_subtitle_release_transform_layer_mismatch_count": .int(
                    Int(min(retainedSubtitleReleaseMismatchDelta, UInt64(Int.max)))
                ),
                "retained_subtitle_release_expected_offset_x": .double(
                    Double(retainedSubtitleReleaseExpectedOffsetX)
                ),
                "retained_subtitle_release_applied_offset_x": .double(
                    Double(retainedSubtitlePresentationAfterRelease.appliedOffsetX)
                ),
                "retained_subtitle_release_offset_error_px": .double(
                    Double(retainedSubtitleReleaseOffsetErrorPX)
                ),
                "retained_subtitle_release_presentation_passed": .bool(
                    retainedSubtitleReleasePresentationPassed
                ),
                "project_filename": .string(projectURL.lastPathComponent),
                "source_name": .string(videoState.sourceName),
                "subtitle_count": .int(actualSubtitleCount),
                "clip_count": .int(actualClipCount),
                "zoom_percent": .int(lane.percent),
                "zoom_scale": .double(scale),
                "observed_zoom_percent": .int(observedZoomPercent),
                "observed_zoom_scale": .double(observedZoomScale),
                "zoom_exact": .bool(zoomExact),
                "measurement_phase": .string(lane.phase),
                "gesture_arm_scope": .string(
                    "model_route_equivalent_not_physical_touch"
                ),
                "gesture_arm_elapsed_ms": .double(gestureArmElapsedMS),
                "gesture_arm_body_eval_count": .int(
                    gestureArmCounters.bodyEvalCount
                ),
                "gesture_arm_body_eval_by_surface": .string(
                    gestureArmCounters.bodyEvalCountsSummary
                ),
                "gesture_arm_main_hop_count": .int(
                    gestureArmCounters.mainHopCount
                ),
                "gesture_arm_retained_transform_applied_count": .int(
                    Int(gestureArmTransformDelta)
                ),
                "gesture_arm_retained_transform_layer_mismatch_count": .int(
                    Int(gestureArmMismatchDelta)
                ),
                "tick_count": .int(tickCount),
                "viewport_width": .double(Double(viewportWidth)),
                "content_width": .double(Double(contentWidth)),
                "viewport_frame_span": .int(viewportFrameSpan),
                "sweep_lower_frame": .int(lowerFrame),
                "sweep_upper_frame": .int(upperFrame),
                "sweep_frame_span": .int(span),
                "request_wall_p50_ms": .double(requestSummary.p50Milliseconds),
                "request_wall_p95_ms": .double(requestSummary.p95Milliseconds),
                "request_wall_max_ms": .double(requestSummary.maximumMilliseconds),
                "first_input_request_wall_ms": .double(
                    firstInputRequestWallMS
                ),
                "input_to_target_generation_p50_ms": .double(
                    inputLatency.p50Milliseconds
                ),
                "input_to_target_generation_p95_ms": .double(
                    inputLatency.p95Milliseconds
                ),
                "input_to_target_generation_max_ms": .double(
                    inputLatency.maximumMilliseconds
                ),
                "input_to_target_generation_sample_count": .int(
                    inputLatency.sampleCount
                ),
                "first_input_to_target_generation_ms": .double(
                    firstInputDisplayLatencyMS
                ),
                "presentation_generation_source": .string(
                    tierB.presentationGenerationSource.isEmpty
                        ? "unavailable"
                        : tierB.presentationGenerationSource
                ),
                "presentation_generation_unavailable_count": .int(
                    tierB.presentationGenerationUnavailableCount
                ),
                "input_bound_generation_unavailable_count": .int(
                    tierB.inputBoundGenerationUnavailableCount
                ),
                "presentation_generation_acknowledged_count": .int(
                    tierB.displayBoundaryAcknowledgedGenerationCount
                ),
                "presentation_generation_unacknowledged_count": .int(
                    tierB.unacknowledgedGenerationCount
                ),
                "first_input_started_after_previous_display_ms": .double(
                    firstInputStartedAfterPreviousDisplayMS
                ),
                "first_input_resolved_display_interval_ms": .double(
                    firstInputResolvedDisplayIntervalMS
                ),
                "first_input_missed_display_interval": .bool(
                    firstInputResolvedDisplayIntervalMS > displayFrameBudgetMS
                ),
                "first_input_performed_preview_seek": .bool(
                    firstInputPerformedPreviewSeek
                ),
                "first_input_body_eval_count": .int(
                    firstInputCounters.bodyEvalCount
                ),
                "first_input_body_eval_by_surface": .string(
                    firstInputCounters.bodyEvalCountsSummary
                ),
                "first_input_main_hop_count": .int(
                    firstInputCounters.mainHopCount
                ),
                "first_input_retained_transform_applied_count": .int(
                    Int(firstInputRetainedTransformDelta)
                ),
                "first_input_retained_transform_layer_mismatch_count": .int(
                    Int(firstInputRetainedMismatchDelta)
                ),
                "first_input_retained_offset_error_px": .double(
                    firstInputRetainedOffsetErrorPX
                ),
                "input_commit_timeout_count": .int(tierB.inputTimeoutCount),
                "slow_input_sample_count": .int(slowInputIndices.count),
                "slow_input_boundary_count": .int(slowInputBoundaryCount),
                "slow_input_preview_seek_count": .int(slowInputSeekCount),
                "slow_input_decoder_completion_count": .int(
                    slowInputDecoderCompletionCount
                ),
                "slow_input_samples": .string(slowInputSamples),
                "maximum_input_tick_index": .int(maximumInputIndex ?? -1),
                "maximum_input_target_frame": .int(
                    maximumInputIndex.flatMap { index in
                        index < measuredTargetFrames.count
                            ? measuredTargetFrames[index]
                            : nil
                    } ?? -1
                ),
                "maximum_input_crossed_subtitle_boundary": .bool(
                    maximumInputIndex.map { index in
                        index < subtitleBoundaryCrossedByTick.count
                            && subtitleBoundaryCrossedByTick[index]
                    } ?? false
                ),
                "maximum_input_performed_preview_seek": .bool(
                    maximumInputIndex.map { index in
                        index < previewSeekPerformedByTick.count
                            && previewSeekPerformedByTick[index]
                    } ?? false
                ),
                "maximum_input_observed_decoder_completion": .bool(
                    maximumInputIndex.map { index in
                        index < decoderCompletionByTick.count
                            && decoderCompletionByTick[index]
                    } ?? false
                ),
                "maximum_input_decoder_completion_latency_ms": .double(
                    maximumInputIndex.map { index in
                        index < decoderCompletionLatencyByTickMS.count
                            ? decoderCompletionLatencyByTickMS[index]
                            : 0
                    } ?? 0
                ),
                "dropped_interval_count": .int(
                    tierB.inputPresentationOverBudgetCount
                ),
                "raw_cadisplaylink_over_budget_interval_count": .int(
                    tierB.frameTiming.overBudgetCount
                ),
                "body_eval_count": .int(tierB.counters.bodyEvalCount),
                "body_eval_by_surface": .string(
                    tierB.counters.bodyEvalCountsSummary
                ),
                "top_body_eval_surface": .string(
                    tierB.counters.topBodyEvalSurface
                ),
                "main_hop_count": .int(tierB.counters.mainHopCount),
                "allocated_main_hop_count": .int(
                    tierB.counters.allocatedMainHopCount
                ),
                "main_hops_per_tick": .double(
                    tierB.mainHopsPerTick(inputTickCount: tickCount)
                ),
                "allocated_main_hop_ratio": .double(
                    tierB.allocatedMainHopRatio
                ),
                "root_publish_count": .int(editingLatencyVideoStatePublishCount),
                "mid_scrub_root_publish_count": .int(midScrubRootPublishCount),
                "mid_drag_selected_subtitle_publish_count": .int(
                    midDragSelectedSubtitlePublishCount
                ),
                "mid_drag_selected_nle_clip_publish_count": .int(
                    midDragSelectedClipPublishCount
                ),
                "overview_deferred_selection_suppressed_count": .int(
                    deferredSelectionSuppressedCount
                ),
                "timeline_full_rebuild_count": .int(timelineRebuildDelta),
                "active_subtitle_sample_count": .int(activeSubtitleSampleCount),
                "blank_active_subtitle_sample_count": .int(
                    blankActiveSubtitleSampleCount
                ),
                "clip_covered_sample_count": .int(clipCoveredSampleCount),
                "expected_clip_covered_sample_count": .int(
                    expectedClipCoveredSampleCount
                ),
                "release_immediate_frame_matched": .bool(
                    releaseImmediateFrameMatched
                ),
                "release_frame_matched": .bool(releaseFrameMatched),
                "release_target_frame": .int(releaseTargetFrame),
                "release_immediate_committed_frame": .int(
                    releaseImmediateCommittedFrame
                ),
                "release_committed_frame": .int(videoState.currentFrame),
                "release_seek_completed": .bool(releaseSeekCompleted),
                // Kept for existing report parsers. It is finger-up until an
                // awaiting main actor observed the completion, so it sums the
                // four stages emitted below.
                "release_seek_completion_ms": .double(releaseSeekCompletionMS),
                "release_request_wall_ms": .double(releaseRequestWallMS),
                "release_terminal_route": .string(releaseSettle.route.rawValue),
                "release_terminal_route_delivers_inline": .bool(
                    releaseSettle.route.deliversInline
                ),
                // Which input refused reuse of the completed decode.
                // `unobserved` means the probe never armed, so the lane cannot
                // judge the refusal at all.
                "release_reuse_rejection": .string(
                    releaseSettle.reuseRejection?.rawValue ?? "unobserved"
                ),
                // True only when a finished decode of this exact release frame
                // was passed over because a newer decode was running.
                "release_reuse_completed_decode_matched_terminal": .bool(
                    releaseSettle.completedDecodeMatchedTerminal
                ),
                "release_settle_stage_observed": .bool(
                    releaseSettleStageObserved
                ),
                "release_decoder_settle_ms": .double(releaseDecoderSettleMS),
                "release_decoder_duration_ms": .double(
                    releaseSettle.decoderDurationMilliseconds
                ),
                "release_completion_delivery_ms": .double(
                    releaseSettle.completionDeliveryMilliseconds
                ),
                "release_handler_latency_ms": .double(
                    releaseSettle.handlerLatencyMilliseconds
                ),
                "release_main_actor_publish_ms": .double(
                    releaseMainActorPublishMS
                ),
                "release_main_actor_observed": .bool(releaseStallProbeArmed),
                "release_main_actor_pass_count": .int(
                    releaseStallSnapshot.passCount
                ),
                "release_main_actor_busy_max_ms": .double(
                    releaseStallSnapshot.busyMaxMilliseconds
                ),
                "release_main_actor_busy_total_ms": .double(
                    releaseStallSnapshot.busyTotalMilliseconds
                ),
                "release_main_actor_stall_pass_count": .int(
                    releaseStallSnapshot.stallPassCount
                ),
                "release_main_actor_worst_attribution": .string(
                    releaseStallSnapshot.worstAttribution
                ),
                "release_last_decoder_completion_latency_ms": .double(
                    releaseDecoderSnapshot.lastCompletionLatencyMilliseconds
                ),
                "release_scrub_seek_issued_count": .int(
                    releaseDecoderSnapshot.issuedCount
                ),
                "release_scrub_seek_completion_count": .int(
                    releaseDecoderSnapshot.completionCount
                ),
                "release_completed_seek_reuse_count": .int(
                    releaseDecoderSnapshot.completedSeekReuseCount
                ),
                "release_terminal_preempt_count": .int(
                    releaseDecoderSnapshot.terminalPreemptCount
                ),
                "release_terminal_wait_for_active_count": .int(
                    releaseDecoderSnapshot.terminalWaitForActiveCount
                ),
                "release_terminal_new_issue_count": .int(
                    releaseDecoderSnapshot.terminalNewIssueCount
                ),
                // Opt-in release-seek priming A/B (`AISS_RELEASE_SEEK_PRIMING`).
                // With the flag off these are all zero and the route stays one
                // of the four legacy values, so an unchanged lane is provable.
                "release_seek_priming_enabled": .bool(
                    TimelineReleaseSeekPrimingPolicy.isEnabled
                ),
                "release_seek_priming_issued_count": .int(
                    releaseDecoderSnapshot.primingIssuedCount
                ),
                "release_seek_priming_hit_count": .int(
                    releaseDecoderSnapshot.primingHitCount
                ),
                "release_seek_priming_wasted_count": .int(
                    releaseDecoderSnapshot.primingWastedCount
                ),
                "release_seek_priming_preempted_active_count": .int(
                    releaseDecoderSnapshot.primingPreemptedActiveCount
                ),
                "release_seek_completion_budget_ms": .double(
                    releaseSeekCompletionBudgetMS
                ),
                "drag_path_passed": .bool(dragPathPassed),
                "release_commit_passed": .bool(releaseCommitPassed),
                // Compatibility key retained for existing report parsers.
                // It now means decoder settle only, not immediate UI commit.
                "release_seek_budget_passed": .bool(
                    releaseDecoderSettleBudgetPassed
                ),
                "release_decoder_settle_budget_passed": .bool(
                    releaseDecoderSettleBudgetPassed
                ),
                "waveform_loading": .bool(waveformLoadState.isLoading),
                "waveform_peak_count": .int(waveformPeaks.count),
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
                "frame_budget_target_hz": .int(
                    InteractionFrameBudgetPolicy.targetRefreshHz
                ),
                "frame_budget_ms": .double(frameBudgetMS),
                "display_frame_budget_ms": .double(displayFrameBudgetMS),
                "stall_budget_ms": .double(stallBudgetMS),
                "lane_passed": .bool(lanePassed)
            ]
            logAutomation("interaction_project_drag_performance_zoom", fields: fields)
            proofLogger.log("interaction_project_drag_performance_zoom", fields: fields)
            logBetaDeviceTestAssertion(
                "interaction_project_drag_\(lane.percent)_\(lane.phase)",
                passed: lanePassed,
                fields: fields,
                proofLogger: proofLogger
            )

            if lane.percent == 50, !capturedFiftyPercentSnapshot {
                capturedFiftyPercentSnapshot = true
                let visualProofFrame = FrameClockSync.clampedFrame(
                    lowerFrame + span / 2,
                    totalFrames: totalFrames
                )
                // Pixel proof must distinguish an actually translated timeline
                // from a model/layer command that was later neutralized by host
                // layout. Return to the lane start, capture it, then keep the
                // scrub open while capturing the midpoint. Release-only motion
                // cannot pass this pair.
                await withCheckedContinuation { continuation in
                    scrubTimelineNavigation(
                        toFrame: lowerFrame,
                        finished: true,
                        timelineIsExpanded: true,
                        bypassesVADSnapping: true,
                        usesGlobalCanvasOverviewSeekThrottle: true,
                        seekCompletionHandler: { _ in continuation.resume() }
                    )
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
                await captureBetaDeviceTestVisualSnapshot(
                    label: "actual_how_to_project_50_percent_drag_before",
                    configuration: configuration,
                    proofLogger: proofLogger
                )
                scrubTimelineNavigation(
                    toFrame: visualProofFrame,
                    finished: false,
                    timelineIsExpanded: true,
                    bypassesVADSnapping: true,
                    usesGlobalCanvasOverviewSeekThrottle: true
                )
                try? await Task.sleep(nanoseconds: 50_000_000)
                await captureBetaDeviceTestVisualSnapshot(
                    label: "actual_how_to_project_50_percent_drag_mid",
                    configuration: configuration,
                    proofLogger: proofLogger
                )
                scrubTimelineNavigation(
                    toFrame: visualProofFrame,
                    finished: true,
                    timelineIsExpanded: true,
                    bypassesVADSnapping: true,
                    usesGlobalCanvasOverviewSeekThrottle: true
                )
                try? await Task.sleep(nanoseconds: 100_000_000)
                await captureBetaDeviceTestVisualSnapshot(
                    label: "actual_how_to_project_50_percent",
                    configuration: configuration,
                    proofLogger: proofLogger
                )
            }
        }

        // The owner's absolute contract includes AVPlayer playback, not only
        // synthetic drag publishes. Keep the actual How-to project at 50%,
        // start the product playback route, and prove the mounted subtitle
        // content-translation driver receives and applies the same per-display
        // transform while the retained player frame advances. The paired
        // snapshots below remain the render-server/pixel movement proof.
        let playbackProbeScale = TimelineZoomState.scale(forDisplayPercent: 50)
        timelineZoomScale = playbackProbeScale
        timelineInteraction.viewportState = TimelineViewportState()
        let playbackProbeStartFrame = totalFrames / 2
        await withCheckedContinuation { continuation in
            scrubTimelineNavigation(
                toFrame: playbackProbeStartFrame,
                finished: true,
                timelineIsExpanded: true,
                bypassesVADSnapping: true,
                usesGlobalCanvasOverviewSeekThrottle: true,
                seekCompletionHandler: { _ in continuation.resume() }
            )
        }
        try? await Task.sleep(nanoseconds: 100_000_000)
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        let playbackPresentationBefore =
            TimelineRetainedContentPresentationProbe.shared.snapshot(
                surfaceRole: "subtitle_frame_track"
            )
        await captureBetaDeviceTestVisualSnapshot(
            label: "actual_how_to_project_50_percent_playback_before",
            configuration: configuration,
            proofLogger: proofLogger
        )
        // Playback deliberately advances `silentVideoState` so the root
        // ContentView does not invalidate at 120 Hz. `videoState` is the
        // last committed position until playback stops. Prove both halves of
        // that contract: live AVPlayer progress while playing, then the exact
        // committed project frame after the stop transition.
        let playbackFrameBefore = silentVideoState.currentFrame
        togglePlayback(preservingSelectionForEditing: true)
        let playbackStarted = isPlaying
        try? await Task.sleep(nanoseconds: 750_000_000)
        await captureBetaDeviceTestVisualSnapshot(
            label: "actual_how_to_project_50_percent_playback_mid",
            configuration: configuration,
            proofLogger: proofLogger
        )
        try? await Task.sleep(nanoseconds: 1_250_000_000)
        let playbackPresentationAfter =
            TimelineRetainedContentPresentationProbe.shared.snapshot(
                surfaceRole: "subtitle_frame_track"
            )
        let playbackFrameAfter = silentVideoState.currentFrame
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        let playbackCommittedFrameAfterStop = videoState.currentFrame
        let playbackLiveFrameAfterStop = silentVideoState.currentFrame
        let playbackPresentationSampleDelta =
            playbackPresentationAfter.sampleCount >= playbackPresentationBefore.sampleCount
            ? playbackPresentationAfter.sampleCount - playbackPresentationBefore.sampleCount
            : 0
        let playbackPresentationReverseDelta =
            playbackPresentationAfter.reverseDirectionCount
                >= playbackPresentationBefore.reverseDirectionCount
            ? playbackPresentationAfter.reverseDirectionCount
                - playbackPresentationBefore.reverseDirectionCount
            : 0
        let playbackPresentationMismatchDelta =
            playbackPresentationAfter.layerMismatchCount
                >= playbackPresentationBefore.layerMismatchCount
            ? playbackPresentationAfter.layerMismatchCount
                - playbackPresentationBefore.layerMismatchCount
            : 0
        let playbackPresentationOffsetDelta = abs(
            playbackPresentationAfter.appliedOffsetX
                - playbackPresentationBefore.appliedOffsetX
        )
        let playbackFrameDelta = max(0, playbackFrameAfter - playbackFrameBefore)
        let playbackCommitFrameError = abs(
            playbackCommittedFrameAfterStop - playbackLiveFrameAfterStop
        )
        // Build 653 reported this whole conjunction as one `false`, so the
        // report could not say WHICH half failed. Each term is now named and
        // the failing ones are listed in the record.
        // ProMotion reports its hardware ceiling through
        // `maximumFramesPerSecond`, not the cadence iOS actually selected for
        // this playback window. Requiring 120 transforms on a dynamically
        // throttled 80/90 Hz interval therefore rejects a healthy surface.
        //
        // The separated counters provide the exact coverage invariant we
        // need: every live retained-host tick must either apply a changed
        // translation or explicitly skip a byte-identical offset. Keep a
        // minimum observation window so a silent/short clock cannot pass.
        let playbackRequiredLiveTickCount = UInt64(
            min(60, max(30, Int(videoState.normalizedFPS.rounded())))
        )
        let playbackRequiredFrameDelta = max(
            1,
            Int(videoState.normalizedFPS.rounded())
        )
        var playbackFailedGateTerms: [String] = []
        if !playbackStarted { playbackFailedGateTerms.append("playback_started") }
        if playbackFrameDelta < playbackRequiredFrameDelta {
            playbackFailedGateTerms.append("playback_frame_delta")
        }
        if playbackCommitFrameError > 1 {
            playbackFailedGateTerms.append("playback_commit_frame_error")
        }
        // Which link actually moved the surface during playback. A live tick
        // count near the display rate with a live transform count near zero
        // means the clock ticked with an unchanged sampled offset; a live tick
        // count near zero means the playing clock never reached this host.
        let playbackLiveTickDelta = Self.interactionPerformanceCounterDelta(
            after: playbackPresentationAfter.liveTickCallCount,
            before: playbackPresentationBefore.liveTickCallCount
        )
        let playbackLiveTransformDelta = Self.interactionPerformanceCounterDelta(
            after: playbackPresentationAfter.liveTransformCount,
            before: playbackPresentationBefore.liveTransformCount
        )
        let playbackSettleTransformDelta = Self.interactionPerformanceCounterDelta(
            after: playbackPresentationAfter.settleTransformCount,
            before: playbackPresentationBefore.settleTransformCount
        )
        let playbackUnchangedOffsetSkipDelta =
            Self.interactionPerformanceCounterDelta(
                after: playbackPresentationAfter.unchangedOffsetSkipCount,
                before: playbackPresentationBefore.unchangedOffsetSkipCount
            )
        let playbackAccountedLiveTickCount =
            playbackLiveTransformDelta + playbackUnchangedOffsetSkipDelta
        if playbackLiveTickDelta < playbackRequiredLiveTickCount {
            playbackFailedGateTerms.append("retained_live_tick_count")
        }
        if playbackAccountedLiveTickCount < playbackLiveTickDelta {
            playbackFailedGateTerms.append("retained_live_tick_coverage")
        }
        if playbackPresentationSampleDelta < playbackLiveTransformDelta {
            playbackFailedGateTerms.append("retained_transform_sample_count")
        }
        if playbackPresentationOffsetDelta < 25 {
            playbackFailedGateTerms.append("retained_transform_offset_delta")
        }
        if playbackPresentationReverseDelta != 0 {
            playbackFailedGateTerms.append("retained_transform_reverse")
        }
        if playbackPresentationMismatchDelta != 0 {
            playbackFailedGateTerms.append("retained_transform_layer_mismatch")
        }
        let playbackPresentationPassed = playbackFailedGateTerms.isEmpty
        let playbackFields: [String: AutomationLogValue] = [
            "project_filename": .string(projectURL.lastPathComponent),
            "zoom_percent": .int(50),
            "playback_started": .bool(playbackStarted),
            "playback_frame_before": .int(playbackFrameBefore),
            "playback_frame_after": .int(playbackFrameAfter),
            "playback_frame_delta": .int(playbackFrameDelta),
            "playback_committed_frame_after_stop": .int(
                playbackCommittedFrameAfterStop
            ),
            "playback_live_frame_after_stop": .int(playbackLiveFrameAfterStop),
            "playback_commit_frame_error": .int(playbackCommitFrameError),
            "content_translation_acknowledged": .bool(
                playbackPresentationPassed
            ),
            // HONESTY BOUND: this field is a literal, not a measurement. No
            // code path in the app sets it true, because this lane drives the
            // shipped view-model route and reads the retained host's applied
            // transform counters; it never injects UIKit touches and never
            // reads a CALayer/CAMetalLayer presentation acknowledgement. Read
            // it as "not instrumented", never as "the surface failed to
            // present".
            "calayer_presentation_acknowledged": .bool(false),
            "calayer_presentation_ack_instrumented": .bool(false),
            "playback_presentation_failed_gate_terms": .string(
                playbackFailedGateTerms.joined(separator: ",")
            ),
            "playback_required_live_tick_count": .int(
                Int(min(playbackRequiredLiveTickCount, UInt64(Int.max)))
            ),
            "retained_subtitle_live_tick_call_count": .int(
                Int(min(playbackLiveTickDelta, UInt64(Int.max)))
            ),
            "retained_subtitle_accounted_live_tick_count": .int(
                Int(min(playbackAccountedLiveTickCount, UInt64(Int.max)))
            ),
            "retained_subtitle_live_transform_count": .int(
                Int(min(playbackLiveTransformDelta, UInt64(Int.max)))
            ),
            "retained_subtitle_settle_transform_count": .int(
                Int(min(playbackSettleTransformDelta, UInt64(Int.max)))
            ),
            "retained_subtitle_unchanged_offset_skip_count": .int(
                Int(min(playbackUnchangedOffsetSkipDelta, UInt64(Int.max)))
            ),
            "retained_subtitle_transform_applied_count": .int(
                Int(min(playbackPresentationSampleDelta, UInt64(Int.max)))
            ),
            "retained_subtitle_transform_offset_delta_px": .double(
                Double(playbackPresentationOffsetDelta)
            ),
            "retained_subtitle_transform_reverse_count": .int(
                Int(min(playbackPresentationReverseDelta, UInt64(Int.max)))
            ),
            "retained_subtitle_transform_layer_mismatch_count": .int(
                Int(min(playbackPresentationMismatchDelta, UInt64(Int.max)))
            ),
            "subtitle_text_all_present": .bool(allSubtitleTextPresent),
            "status": .string(playbackPresentationPassed ? "ok" : "failed")
        ]
        logAutomation(
            "interaction_project_playback_retained_subtitle_sync",
            fields: playbackFields
        )
        proofLogger.log(
            "interaction_project_playback_retained_subtitle_sync",
            fields: playbackFields
        )
        logBetaDeviceTestAssertion(
            "interaction_project_playback_retained_subtitle_sync",
            passed: playbackPresentationPassed,
            fields: playbackFields,
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "actual_how_to_project_50_percent_playback",
            configuration: configuration,
            proofLogger: proofLogger
        )

        // ------------------------------------------------------------------
        // A-2 (contracts 3 and 4). The drag path proved per-lane frame identity
        // on 661; playback and seek were never verified. Both gates below read
        // the ledger's OWN counters, so a gate can never disagree with the
        // `timeline_drag_surface_frame_sync` /
        // `timeline_seek_settle_frame_sync` records the same run emitted.
        // ------------------------------------------------------------------
        let (
            boundaryCrossingDelta,
            boundaryCrossingFields
        ) = await measureInteractionProjectPlaybackBoundaryLaneSync()
        let boundaryCrossingPassed =
            boundaryCrossingDelta.boundaryCrossingCount
                >= Self.interactionProjectRequiredBoundaryCrossings
            && boundaryCrossingDelta.boundaryCrossingOverToleranceCount == 0
            && boundaryCrossingDelta.boundaryCrossingWindowTimeoutCount == 0
        logAutomation(
            "interaction_project_playback_boundary_lane_sync",
            fields: boundaryCrossingFields
        )
        proofLogger.log(
            "interaction_project_playback_boundary_lane_sync",
            fields: boundaryCrossingFields
        )
        logBetaDeviceTestAssertion(
            "interaction_project_playback_boundary_lane_sync",
            passed: boundaryCrossingPassed,
            fields: boundaryCrossingFields,
            proofLogger: proofLogger
        )

        let (
            seekSettleDelta,
            seekSettleFields
        ) = await measureInteractionProjectSeekSettleLaneSync()
        let seekSettlePassed =
            seekSettleDelta.seekSettleCount
                >= Self.interactionProjectRequiredSeekSettles
            && seekSettleDelta.seekSettleTimeoutCount == 0
            && seekSettleDelta.seekSettleSettledCount
                + seekSettleDelta.seekSettleAlreadyAtTargetCount
                >= seekSettleDelta.seekSettleCount
        logAutomation(
            "interaction_project_seek_settle_lane_sync",
            fields: seekSettleFields
        )
        proofLogger.log(
            "interaction_project_seek_settle_lane_sync",
            fields: seekSettleFields
        )
        logBetaDeviceTestAssertion(
            "interaction_project_seek_settle_lane_sync",
            passed: seekSettlePassed,
            fields: seekSettleFields,
            proofLogger: proofLogger
        )

        timelineZoomScale = originalZoom
        timelineInteraction.viewportState = originalViewport
        videoState = originalVideoState
        silentVideoState = originalSilentVideoState
        selectedSubtitleID = originalSelectedSubtitleID
        selectedNLEClipID = originalSelectedClipID
        activeTimelineScrubPreviewFrame = nil
        seek(
            toFrame: originalVideoState.currentFrame,
            exact: true,
            clearsSelection: false
        )

        let passed = memorySnapshotPassed
            && lanes.count == 5
            && fiftyPercentLaneCount == 3
            && failingLaneCount == 0
            && playbackPresentationPassed
            && boundaryCrossingPassed
            && seekSettlePassed
        logBetaDeviceTestAssertion(
            "interaction_project_drag_performance_acceptance",
            passed: passed,
            fields: [
                "lane_count": .int(lanes.count),
                "failing_lane_count": .int(failingLaneCount),
                "decoder_settle_over_budget_lane_count": .int(
                    decoderSettleOverBudgetLaneCount
                ),
                "fifty_percent_lane_count": .int(fiftyPercentLaneCount),
                "fifty_percent_p95_worst_ms": .double(fiftyPercentP95WorstMS),
                "fifty_percent_max_worst_ms": .double(fiftyPercentMaxWorstMS),
                "frame_budget_target_hz": .int(
                    InteractionFrameBudgetPolicy.targetRefreshHz
                ),
                "frame_budget_ms": .double(frameBudgetMS),
                "initial_waveform_was_loading": .bool(initialWaveformWasLoading),
                "waveform_settled_before_warm_lanes": .bool(settledWaveform),
                "actual_project_assets_validated": .bool(assetState != nil),
                "actual_photo_video_ready": .bool(
                    player?.currentItem?.status == .readyToPlay
                ),
                "actual_subtitle_count": .int(actualSubtitleCount),
                "actual_clip_count": .int(actualClipCount),
                "playback_retained_subtitle_sync_passed": .bool(
                    playbackPresentationPassed
                ),
                "playback_boundary_lane_sync_passed": .bool(
                    boundaryCrossingPassed
                ),
                "playback_boundary_crossing_count": .int(
                    boundaryCrossingDelta.boundaryCrossingCount
                ),
                "playback_boundary_crossing_over_tolerance_count": .int(
                    boundaryCrossingDelta.boundaryCrossingOverToleranceCount
                ),
                "seek_settle_lane_sync_passed": .bool(seekSettlePassed),
                "seek_settle_count": .int(seekSettleDelta.seekSettleCount),
                "seek_settle_timeout_count": .int(
                    seekSettleDelta.seekSettleTimeoutCount
                ),
                "status": .string(passed ? "ok" : "failed")
            ],
            proofLogger: proofLogger
        )

        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields.merge([
            "workflow": .string("interaction_project_drag_performance"),
            "elapsed_sec": .double(ProcessInfo.processInfo.systemUptime - startedUptime),
            "project_filename": .string(projectURL.lastPathComponent),
            "subtitle_count": .int(actualSubtitleCount),
            "clip_count": .int(actualClipCount),
            "failing_lane_count": .int(failingLaneCount),
            "decoder_settle_over_budget_lane_count": .int(
                decoderSettleOverBudgetLaneCount
            ),
            "fifty_percent_p95_worst_ms": .double(fiftyPercentP95WorstMS),
            "fifty_percent_max_worst_ms": .double(fiftyPercentMaxWorstMS),
            "playback_retained_subtitle_sync_passed": .bool(
                playbackPresentationPassed
            ),
            "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond),
            "nle_seek_preview_playback_active": .bool(
                nleSeekOptimizedPreviewRuntimeState.playbackUsesCache
            ),
            "nle_seek_preview_eligible_source_count": .int(
                nleSeekOptimizedPreviewRuntimeState.eligibleSourceCount
            ),
            "nle_seek_preview_cached_source_count": .int(
                nleSeekOptimizedPreviewRuntimeState.cachedSourceCount
            ),
            "nle_seek_preview_cached_clip_count": .int(
                nleSeekOptimizedPreviewRuntimeState.cachedClipCount
            ),
            "nle_seek_preview_generation_request_count": .int(
                nleSeekOptimizedPreviewRuntimeState
                    .generationRequestCount
            ),
            "nle_seek_preview_completed_source_count": .int(
                nleSeekOptimizedPreviewRuntimeState.completedSourceCount
            ),
            "nle_seek_preview_failed_source_count": .int(
                nleSeekOptimizedPreviewRuntimeState.failedSourceCount
            ),
            "nle_seek_preview_generation_status": .string(
                nleSeekOptimizedPreviewRuntimeState.generationStatus
            ),
            "assertion_failure_count": .int(passed ? 0 : 1),
            "status": .string(passed ? "ok" : "failed")
        ]) { _, new in new }
        logAutomation(
            "beta_device_test_interaction_project_drag_performance_completed",
            fields: completedFields
        )
        proofLogger.log(
            "beta_device_test_interaction_project_drag_performance_completed",
            fields: completedFields
        )
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    func performInteractionGlobalDragPerformanceBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let prepared = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        let waveformSettled = await waitForInteractionPerformanceWaveform(timeoutSeconds: 45)
        let sourceSubtitleCount = subtitles.filter { !$0.isGap }.count
        let fixturePassed = prepared.usedPairedSubtitle
            && sourceSubtitleCount == 1_000
            && UIScreen.main.maximumFramesPerSecond >= 120

        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields.merge([
            "workflow": .string("interaction_global_drag_performance"),
            "fixture_duration_sec": .double(configuration.duration),
            "subtitle_count": .int(sourceSubtitleCount),
            "expected_subtitle_count": .int(1_000),
            "waveform_settled": .bool(waveformSettled),
            "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond),
            "stage": .string("started")
        ]) { _, new in new }
        logAutomation("beta_device_test_interaction_global_drag_performance_started", fields: startedFields)
        proofLogger.log("beta_device_test_interaction_global_drag_performance_started", fields: startedFields)

        logBetaDeviceTestAssertion(
            "interaction_global_drag_performance_fixture",
            passed: fixturePassed,
            fields: [
                "paired_subtitle_used": .bool(prepared.usedPairedSubtitle),
                "subtitle_count": .int(sourceSubtitleCount),
                "duration_sec": .double(videoState.duration),
                "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond),
                "waveform_settled": .bool(waveformSettled)
            ],
            proofLogger: proofLogger
        )

        guard fixturePassed else {
            var failedFields = startedFields
            failedFields["assertion_failure_count"] = .int(1)
            failedFields["status"] = .string("failed")
            logAutomation("beta_device_test_completed", fields: failedFields)
            proofLogger.log("beta_device_test_completed", fields: failedFields)
            return
        }

        let fps = videoState.normalizedFPS
        let totalFrames = max(
            videoState.totalFrames,
            FrameClockSync.frame(for: 1_800, fps: fps, mode: .nearest)
        )
        let clipFixture = interactionPerformanceClipFixture(
            mediaURL: configuration.mediaURL,
            totalFrames: totalFrames,
            fps: fps,
            clipCount: 300
        )
        nleTimelineClips = clipFixture
        nleTimelinePrimaryFPS = fps
        let sourceRows = timelineSubtitles
        let viewportWidth: CGFloat = 1_024

        // Give the fixture's first document/layout publication a bounded warm
        // settle before measuring the 44 scale-specific drag lanes.
        try? await Task.sleep(nanoseconds: 250_000_000)
        let viewportPanBenchmark = runTimelineViewportPanPerformanceBenchmark(
            sourceRows: sourceRows,
            totalFrames: totalFrames,
            viewportWidth: viewportWidth,
            proofLogger: proofLogger
        )
        let d3ZoomSweep = await runD3RetainedPlayheadZoomSweepBenchmark(
            scrubRange: (totalFrames / 4)..<(totalFrames * 3 / 4),
            totalFrames: totalFrames,
            viewportWidth: viewportWidth,
            proofLogger: proofLogger
        )
        let passed = viewportPanBenchmark.passed && d3ZoomSweep.passed
        logBetaDeviceTestAssertion(
            "interaction_global_drag_performance_acceptance",
            passed: passed,
            fields: [
                "viewport_pan_zoom_sample_count": .int(viewportPanBenchmark.zoomSampleCount),
                "viewport_pan_window_change_reduction_percent": .double(
                    viewportPanBenchmark.windowChangeReductionPercent
                ),
                "viewport_pan_p95_improvement_percent": .double(
                    viewportPanBenchmark.p95ImprovementPercent
                ),
                "d3_zoom_sweep_scale_count": .int(d3ZoomSweep.scaleCount),
                "d3_zoom_sweep_failing_scale_count": .int(d3ZoomSweep.failingScaleCount),
                "d3_zoom_sweep_warm_p95_worst_ms": .double(
                    (d3ZoomSweep.warmP95WorstMs * 100).rounded() / 100
                ),
                "d3_zero_zoom_scale_count": .int(d3ZoomSweep.zeroZoomScaleCount),
                "d3_zero_zoom_p95_worst_ms": .double(
                    (d3ZoomSweep.zeroZoomP95WorstMs * 100).rounded() / 100
                ),
                "d3_zero_zoom_max_worst_ms": .double(
                    (d3ZoomSweep.zeroZoomMaxWorstMs * 100).rounded() / 100
                ),
                "d3_zero_zoom_one_frame_budget_passed": .bool(
                    d3ZoomSweep.zeroZoomOneFrameBudgetPassed
                ),
                "d3_model_route_scale_count": .int(d3ZoomSweep.directTouchScaleCount),
                "d3_model_route_all_scales_passed": .bool(
                    d3ZoomSweep.directTouchAllScalesPassed
                ),
                "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond)
            ],
            proofLogger: proofLogger
        )

        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields.merge([
            "workflow": .string("interaction_global_drag_performance"),
            "elapsed_sec": .double(ProcessInfo.processInfo.systemUptime - startedUptime),
            "subtitle_count": .int(sourceSubtitleCount),
            "clip_count": .int(clipFixture.count),
            "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond),
            "assertion_failure_count": .int(passed ? 0 : 1),
            "status": .string(passed ? "ok" : "failed")
        ]) { _, new in new }
        logAutomation("beta_device_test_interaction_global_drag_performance_completed", fields: completedFields)
        proofLogger.log("beta_device_test_interaction_global_drag_performance_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    // MARK: - A-2 contracts 3 and 4

    /// Playback boundary crossings the representative-project lane requires
    /// before its verdict means anything. A run that observed zero crossings
    /// proved nothing about playback and fails closed.
    static let interactionProjectRequiredBoundaryCrossings = 2
    /// Timeline tap release, `>>`, `<<` and an explicit frame jump.
    static let interactionProjectRequiredSeekSettles = 4

    /// Contract 3: park just before a subtitle boundary, play across several of
    /// them, and read the ledger's ±2-tick crossing windows.
    ///
    /// The start frame is chosen from the real subtitle boundaries instead of a
    /// fixed midpoint: a probe that happens to play inside one long subtitle
    /// crosses nothing and would report a vacuous pass.
    private func measureInteractionProjectPlaybackBoundaryLaneSync() async -> (
        delta: TimelineLaneFrameSyncPlaybackSeekSnapshot,
        fields: [String: AutomationLogValue]
    ) {
        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        let baseline = ledger.playbackSeekVerificationSnapshot
        let fps = videoState.normalizedFPS
        let preRollFrames = max(1, Int((fps * 0.4).rounded()))
        let boundaryFrames = subtitles
            .filter { !$0.isGap }
            .map { FrameClockSync.frame(for: $0.start, fps: fps, mode: .nearest) }
            .filter { $0 > preRollFrames + 1 }
            .sorted()
        let startFrame = boundaryFrames.first.map { $0 - preRollFrames }
            ?? max(0, videoState.currentFrame)
        await withCheckedContinuation { continuation in
            scrubTimelineNavigation(
                toFrame: startFrame,
                finished: true,
                timelineIsExpanded: true,
                bypassesVADSnapping: true,
                seekCompletionHandler: { _ in continuation.resume() }
            )
        }
        try? await Task.sleep(nanoseconds: 200_000_000)
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        let startedUptime = ProcessInfo.processInfo.systemUptime
        togglePlayback(preservingSelectionForEditing: true)
        let playbackStarted = isPlaying
        var delta = ledger.playbackSeekVerificationSnapshot
            .delta(since: baseline)
        // Bounded: stop as soon as the required crossings happened so the lane
        // does not pay 8 s on a densely subtitled project.
        while ProcessInfo.processInfo.systemUptime - startedUptime < 8,
              delta.boundaryCrossingCount
                < Self.interactionProjectRequiredBoundaryCrossings {
            try? await Task.sleep(nanoseconds: 200_000_000)
            delta = ledger.playbackSeekVerificationSnapshot
                .delta(since: baseline)
        }
        let playbackElapsedSeconds =
            ProcessInfo.processInfo.systemUptime - startedUptime
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        // The last armed window still needs its post-crossing half.
        try? await Task.sleep(nanoseconds: 300_000_000)
        delta = ledger.playbackSeekVerificationSnapshot.delta(since: baseline)
        let fields: [String: AutomationLogValue] = [
            "playback_started": .bool(playbackStarted),
            "playback_start_frame": .int(startFrame),
            "playback_elapsed_sec": .double(
                (playbackElapsedSeconds * 100).rounded() / 100
            ),
            "required_boundary_crossing_count": .int(
                Self.interactionProjectRequiredBoundaryCrossings
            ),
            "playback_boundary_crossing_count": .int(
                delta.boundaryCrossingCount
            ),
            "playback_boundary_crossing_window_complete_count": .int(
                delta.boundaryCrossingWindowCompletedCount
            ),
            "playback_boundary_crossing_window_timeout_count": .int(
                delta.boundaryCrossingWindowTimeoutCount
            ),
            "playback_boundary_crossing_over_tolerance_count": .int(
                delta.boundaryCrossingOverToleranceCount
            ),
            "playback_boundary_crossing_lane_span": .int(
                delta.lastBoundaryCrossingSpan
            ),
            "playback_boundary_crossing_lane_span_max_session": .int(
                delta.boundaryCrossingSpanMax
            ),
            "playback_boundary_crossing_window_tick_radius": .int(
                TimelinePlaybackBoundaryCrossingSyncPolicy.windowTickRadius
            ),
            "playback_boundary_crossing_allowed_frame_span": .int(
                TimelinePlaybackBoundaryCrossingSyncPolicy.allowedFrameSpan
            ),
            // Contract 3's video side while playing. HONESTY BOUND: the
            // video-preview LANE is excluded during playback because no seek is
            // issued, so this is the AVPlayer timebase frame the playback tick
            // observed, compared against the retained lanes. It is reported,
            // never gated: the observation and the lane extrapolation are two
            // different clocks.
            "playback_observed_player_sample_count": .int(
                delta.observedPlayerFrameSampleCount
            ),
            "playback_observed_player_lane_delta_frames_max": .int(
                delta.observedPlayerFrameLaneDeltaMax
            ),
            "playback_observed_player_frame_semantics": .string(
                "avplayer_timebase_sample_not_displayed_frame"
            ),
            "status": .string(
                delta.boundaryCrossingCount
                    >= Self.interactionProjectRequiredBoundaryCrossings
                    && delta.boundaryCrossingOverToleranceCount == 0
                    && delta.boundaryCrossingWindowTimeoutCount == 0
                    ? "ok"
                    : "failed"
            )
        ]
        return (delta, fields)
    }

    /// Contract 4: timeline tap release, `>>`, `<<` and an explicit frame jump.
    /// Each opens exactly one settle window in the ledger and emits exactly one
    /// `timeline_seek_settle_frame_sync` record.
    private func measureInteractionProjectSeekSettleLaneSync() async -> (
        delta: TimelineLaneFrameSyncPlaybackSeekSnapshot,
        fields: [String: AutomationLogValue]
    ) {
        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        let baseline = ledger.playbackSeekVerificationSnapshot
        let fps = videoState.normalizedFPS
        let totalFrames = max(1, editableTimelineTotalFrames)
        let tapFrame = min(
            totalFrames - 1,
            max(0, videoState.currentFrame + max(1, Int((fps * 2).rounded())))
        )
        // 1) The product timeline tap/scrub-release path.
        await withCheckedContinuation { continuation in
            scrubTimelineNavigation(
                toFrame: tapFrame,
                finished: true,
                timelineIsExpanded: true,
                bypassesVADSnapping: true,
                seekCompletionHandler: { _ in continuation.resume() }
            )
        }
        try? await Task.sleep(nanoseconds: 250_000_000)
        // 2) `>>` and 3) `<<`, the shipped selection-independent transport.
        jumpToNextBoundary()
        try? await Task.sleep(nanoseconds: 250_000_000)
        jumpToPreviousBoundary()
        try? await Task.sleep(nanoseconds: 250_000_000)
        // 4) An explicit frame jump, which carries no seek completion handler
        //    and therefore has no decoder settle to report.
        jumpToFrame(
            min(
                totalFrames - 1,
                max(0, videoState.currentFrame + max(1, Int(fps.rounded())))
            )
        )
        try? await Task.sleep(nanoseconds: 400_000_000)
        let delta = ledger.playbackSeekVerificationSnapshot
            .delta(since: baseline)
        let fields: [String: AutomationLogValue] = [
            "required_seek_settle_count": .int(
                Self.interactionProjectRequiredSeekSettles
            ),
            "seek_settle_count": .int(delta.seekSettleCount),
            "seek_settle_settled_count": .int(delta.seekSettleSettledCount),
            "seek_settle_already_at_target_count": .int(
                delta.seekSettleAlreadyAtTargetCount
            ),
            "seek_settle_timeout_count": .int(delta.seekSettleTimeoutCount),
            "seek_settle_superseded_count": .int(
                delta.seekSettleSupersededCount
            ),
            "seek_settle_skipped_while_playing_count": .int(
                delta.seekSettleSkippedWhilePlayingCount
            ),
            // A settled window means every compared lane recorded AFTER the
            // seek and landed on the target, so its lane span is 0 by
            // construction. This carries the session-wide worst case for the
            // device read.
            "seek_settle_lane_span_max_session": .int(
                delta.seekSettleLaneSpanMax
            ),
            "seek_settle_lane_ms_max_session": .double(
                delta.seekSettleLaneMsMax
            ),
            "seek_settle_allowed_frame_span": .int(
                TimelineSeekSettleFrameSyncPolicy.allowedFrameSpan
            ),
            "seek_settle_deadline_sec": .double(
                TimelineSeekSettleFrameSyncPolicy.settleDeadline
            ),
            "status": .string(
                delta.seekSettleCount
                    >= Self.interactionProjectRequiredSeekSettles
                    && delta.seekSettleTimeoutCount == 0
                    && delta.seekSettleSettledCount
                        + delta.seekSettleAlreadyAtTargetCount
                        >= delta.seekSettleCount
                    ? "ok"
                    : "failed"
            )
        ]
        return (delta, fields)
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
        let zeroZoomScaleCount: Int
        let zeroZoomP95WorstMs: Double
        let zeroZoomMaxWorstMs: Double
        let zeroZoomOneFrameBudgetPassed: Bool
        let directTouchScaleCount: Int
        let directTouchAllScalesPassed: Bool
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
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> D3RetainedPlayheadZoomSweepResult {
        let intermediateTickCount = 36
        let maxFPS = UIScreen.main.maximumFramesPerSecond
        // Owner 2026-07-25: the interaction budget is the explicit 240 Hz target
        // (4.166 ms), not one frame of whatever the panel can present.
        let oneFrameBudgetMS = InteractionFrameBudgetPolicy.budgetMilliseconds()
        let warmP95BudgetMS = oneFrameBudgetMS // 4.166 at every zoom
        let warmMaxBudgetMS = InteractionFrameBudgetPolicy.stallMilliseconds // 33.33

        let originalZoom = timelineInteraction.zoomState.scale
        let originalViewportState = timelineInteraction.viewportState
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
        var zeroZoomScaleCount = 0
        var zeroZoomP95WorstMs = 0.0
        var zeroZoomMaxWorstMs = 0.0
        var zeroZoomOneFrameBudgetPassed = true
        var directTouchScaleCount = 0
        var zoomInScaleCount = 0
        var zoomOutScaleCount = 0
        var directionSequencesExact = true

        // Geometry-level movement proof for the shipped fixed-center route. The
        // playhead must remain centered while the content projection translates
        // monotonically beneath it. Pixel presentation remains a separate gate.
        var movementWorstLeafDeltaPx = 0.0
        var movementWorstContentOffsetDeltaPx = Double.greatestFiniteMagnitude
        var movementLeafMonotonicViolationTotal = 0
        var movementContentMonotonicViolationTotal = 0
        var movementBlankFrameTickTotal = 0
        var movementContentBlankTickTotal = 0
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
                timelineInteraction.zoomToScale(
                    scale,
                    probeSource: "beta_device_test.d3_\(lane.direction.rawValue)"
                )
                activeTimelineScrubPreviewFrame = nil
                // Measure a warm drag after the same local-store scale change
                // used by product zoom buttons. The settle boundary excludes
                // one-time render-window materialization from the drag budget;
                // zoom transition cost remains a separate lane.
                try? await Task.sleep(nanoseconds: 250_000_000)
                editingLatencyVideoStatePublishCount = 0
                editingLatencyMidScrubVideoStatePublishCount = 0
                editingLatencyScrubSeekDecisionCount = 0
                editingLatencyScrubSeekCompletionCount = 0
                editingLatencySelectedSubtitlePublishCount = 0
                editingLatencySelectedNLEClipPublishCount = 0
                editingLatencyOverviewDeferredSelectionSuppressedCount = 0
                editingLatencyScrubStageProbe.reset()

                var tierC = EditingLatencyTierCAccumulator()
                tierC.record(
                    sample: PlaybackResourceSampler.sample(),
                    thermalState: Self.editingLatencyThermalStateLabel(ProcessInfo.processInfo.thermalState)
                )

                let probe = makeEditingLatencyTierBProbe(
                    caseID: "D3\(lane.direction == .zoomIn ? "IN" : "OUT")\(stepIndex)",
                    maximumFramesPerSecond: maxFPS
                )
                // The shipped timeline gesture begins the scrub interaction
                // interval at touch-down and ends it on release. D3 calls the
                // view-model entry point directly, so mirror that lifecycle
                // here; otherwise waveform/cut workers keep competing with the
                // render clock and the device lane measures an impossible
                // internal-call state rather than the product interaction.
                PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
                await probe.start()

                // Product-route geometry capture. This invokes the shipped
                // view-model route on a physical device, but it does not inject
                // UIKit touch events or acknowledge the CALayer presentation.
                let proofZoomState = TimelineZoomState(scale: scale)
                let proofContentWidth = proofZoomState.contentWidth(fitting: viewportWidth)
                var leafScreenXs: [CGFloat] = []
                leafScreenXs.reserveCapacity(intermediateTickCount)
                var contentOffsetXs: [CGFloat] = []
                contentOffsetXs.reserveCapacity(intermediateTickCount)

                var requestWallMS: [Double] = []
                requestWallMS.reserveCapacity(intermediateTickCount)
                for tick in 0..<intermediateTickCount {
                    let progress = Double(tick) / Double(max(1, intermediateTickCount - 1))
                    let targetFrame = FrameClockSync.clampedFrame(
                        lower + Int(progress * Double(span)),
                        totalFrames: totalFrames
                    )
                    let layout = TimelineViewportLayout.make(
                        viewportWidth: viewportWidth,
                        currentFrame: targetFrame,
                        totalFrames: totalFrames,
                        zoomState: proofZoomState
                    )
                    leafScreenXs.append(layout.playheadScreenX)
                    contentOffsetXs.append(layout.contentOffsetX)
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
                    probe.bindInputToPresentationGeneration(
                        inputGeneration: expected,
                        targetInputPublicationGeneration:
                            TimelineInputFramePresentationTransaction.shared
                                .generation
                    )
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
                let intermediateScrubStageSnapshot = editingLatencyScrubStageProbe.snapshot
                // One final release commit (the single root publish).
                let releaseTargetFrame = FrameClockSync.clampedFrame(lower + span, totalFrames: totalFrames)
                scrubTimelineNavigation(
                    toFrame: releaseTargetFrame,
                    finished: true,
                    timelineIsExpanded: true,
                    bypassesVADSnapping: true,
                    usesGlobalCanvasOverviewSeekThrottle: true
                )
                let combinedScrubStageSnapshot = editingLatencyScrubStageProbe.snapshot
                let releaseScrubStageSnapshot = EditingLatencyScrubStageSnapshot(
                    preflightMilliseconds: Array(combinedScrubStageSnapshot.preflightMilliseconds.dropFirst(
                        intermediateScrubStageSnapshot.preflightMilliseconds.count
                    )),
                    liveSurfaceMilliseconds: Array(combinedScrubStageSnapshot.liveSurfaceMilliseconds.dropFirst(
                        intermediateScrubStageSnapshot.liveSurfaceMilliseconds.count
                    )),
                    seekDecisionMilliseconds: Array(combinedScrubStageSnapshot.seekDecisionMilliseconds.dropFirst(
                        intermediateScrubStageSnapshot.seekDecisionMilliseconds.count
                    )),
                    seekDispatchMilliseconds: Array(combinedScrubStageSnapshot.seekDispatchMilliseconds.dropFirst(
                        intermediateScrubStageSnapshot.seekDispatchMilliseconds.count
                    )),
                    finalizationMilliseconds: Array(combinedScrubStageSnapshot.finalizationMilliseconds.dropFirst(
                        intermediateScrubStageSnapshot.finalizationMilliseconds.count
                    )),
                    totalMilliseconds: Array(combinedScrubStageSnapshot.totalMilliseconds.dropFirst(
                        intermediateScrubStageSnapshot.totalMilliseconds.count
                    ))
                )
                let intermediateStageCounts = [
                    intermediateScrubStageSnapshot.preflightMilliseconds.count,
                    intermediateScrubStageSnapshot.liveSurfaceMilliseconds.count,
                    intermediateScrubStageSnapshot.seekDecisionMilliseconds.count,
                    intermediateScrubStageSnapshot.seekDispatchMilliseconds.count,
                    intermediateScrubStageSnapshot.finalizationMilliseconds.count,
                    intermediateScrubStageSnapshot.totalMilliseconds.count
                ]
                let releaseStageCounts = [
                    releaseScrubStageSnapshot.preflightMilliseconds.count,
                    releaseScrubStageSnapshot.liveSurfaceMilliseconds.count,
                    releaseScrubStageSnapshot.seekDecisionMilliseconds.count,
                    releaseScrubStageSnapshot.seekDispatchMilliseconds.count,
                    releaseScrubStageSnapshot.finalizationMilliseconds.count,
                    releaseScrubStageSnapshot.totalMilliseconds.count
                ]
                let scrubStageMeasurementValid = EditingLatencyScrubStageProbe.isEnabled
                    && intermediateStageCounts.allSatisfy { $0 == intermediateTickCount }
                    && releaseStageCounts.allSatisfy { $0 == 1 }

                // rev429 movement proof for this scale (computed against the exact
                // frames driven above). Release exact-frame match is read before the
                // per-scale videoState restore below.
                let releaseFrameMatched = videoState.currentFrame == releaseTargetFrame
                if !releaseFrameMatched { movementReleaseFrameMismatchTotal += 1 }
                let finiteLeafXs = leafScreenXs.filter { $0.isFinite }
                let leafBlankTickCount = leafScreenXs.count - finiteLeafXs.count
                movementBlankFrameTickTotal += leafBlankTickCount
                let leafScreenXDeltaPx = finiteLeafXs.isEmpty
                    ? 0
                    : Double((finiteLeafXs.max() ?? 0) - (finiteLeafXs.min() ?? 0))
                movementWorstLeafDeltaPx = max(movementWorstLeafDeltaPx, leafScreenXDeltaPx)
                var leafMonotonicViolationCount = 0
                if finiteLeafXs.count >= 2 {
                    for index in 1..<finiteLeafXs.count
                    where finiteLeafXs[index] + 0.01 < finiteLeafXs[index - 1] {
                        leafMonotonicViolationCount += 1
                    }
                }
                movementLeafMonotonicViolationTotal += leafMonotonicViolationCount
                let finiteContentOffsets = contentOffsetXs.filter { $0.isFinite }
                let contentBlankTickCount = contentOffsetXs.count - finiteContentOffsets.count
                movementContentBlankTickTotal += contentBlankTickCount
                var contentMonotonicViolationCount = 0
                if finiteContentOffsets.count >= 2 {
                    for index in 1..<finiteContentOffsets.count
                    where finiteContentOffsets[index] > finiteContentOffsets[index - 1] + 0.01 {
                        contentMonotonicViolationCount += 1
                    }
                }
                movementContentMonotonicViolationTotal += contentMonotonicViolationCount
                let contentOffsetDeltaPx = finiteContentOffsets.isEmpty
                    ? 0
                    : Double((finiteContentOffsets.max() ?? 0) - (finiteContentOffsets.min() ?? 0))
                movementWorstContentOffsetDeltaPx = min(
                    movementWorstContentOffsetDeltaPx,
                    contentOffsetDeltaPx
                )
                let seekCompletionCount = editingLatencyScrubSeekCompletionCount
                let fixedCenterPlayheadXPassed = leafScreenXDeltaPx <= 0.5
                let contentTranslationPassed = contentOffsetDeltaPx > 0
                    && contentMonotonicViolationCount == 0
                    && contentBlankTickCount == 0
                let movementProofPassed = fixedCenterPlayheadXPassed
                    && contentTranslationPassed
                    && leafBlankTickCount == 0
                    && releaseFrameMatched
                    && seekCompletionCount > 0

                let tierB = probe.stop()
                PerformanceInteractionIntervalRecorder.shared.end(.scrub)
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
                let isZeroZoom = measuredPercent == 0
                if isZeroZoom {
                    zeroZoomScaleCount += 1
                    zeroZoomP95WorstMs = max(
                        zeroZoomP95WorstMs,
                        inputLatency.p95Milliseconds
                    )
                    zeroZoomMaxWorstMs = max(
                        zeroZoomMaxWorstMs,
                        inputLatency.maximumMilliseconds
                    )
                    zeroZoomOneFrameBudgetPassed =
                        zeroZoomOneFrameBudgetPassed
                        && inputLatency.p95Milliseconds <= oneFrameBudgetMS
                }
                // D3 selection fan-out contract for this scale: both mid-drag
                // root selection publishes are 0 AND the gate proved it executed
                // (suppressed real pending publishes). Fail closed otherwise.
                let selectionFanoutContractPassed =
                    midDragSelectedSubtitlePublishes == 0
                    && midDragSelectedClipPublishes == 0
                    && overviewSelectionSuppressed > 0
                let committedRootPublishContractPassed = committedRootPublishCount <= 1
                let productFixedCenterPlayheadEnabled =
                    FixedCenterPlayheadScrollPolicy.usesFixedCenter(
                        contentWidth: proofContentWidth,
                        viewportWidth: viewportWidth
                    )
                // Owner 2026-07-25 absolute contract: every zoom scale must run
                // the fixed-center playhead route; a legacy touch-mapped scale
                // is a contract failure, not a pass condition.
                if productFixedCenterPlayheadEnabled {
                    directTouchScaleCount += 1
                }
                let zeroZoomBudgetPassed =
                    !isZeroZoom || inputLatency.p95Milliseconds <= oneFrameBudgetMS
                let generationPresentationPassed =
                    tierB.passesVisiblePresentation(
                        expectedInputCount: intermediateTickCount
                    )
                let scalePassed = generationPresentationPassed
                    && inputLatency.p95Milliseconds <= warmP95BudgetMS
                    && inputLatency.maximumMilliseconds <= warmMaxBudgetMS
                    && zeroZoomBudgetPassed
                    && TimelineRenderSpinePolicy.isEnabled
                    && TimelineRenderSpinePolicy.retainedPlayheadPresentationProven
                    && productFixedCenterPlayheadEnabled
                    && midScrubPublishCount == 0
                    && stepPercentExact
                    && selectionFanoutContractPassed
                    && committedRootPublishContractPassed
                    && scrubStageMeasurementValid
                    && movementProofPassed
                if !scalePassed { failingScaleCount += 1 }

                let requestSummary = EditingLatencyDistributionSummary.make(samplesMS: requestWallMS)
                let tierCSummary = tierC.summary
                var fields: [String: AutomationLogValue] = [
                    "measurement_lane": .string("d3_retained_playhead_zoom_button_sweep"),
                    "proof_scope": .string("physical_device_model_route_plus_geometry_projection"),
                    "movement_geometry_projection_schema": .string(
                        "fixed_center_content_projection_v2"
                    ),
                    "movement_proof_scope": .string("model_geometry_projection"),
                    "product_touch_injection_exercised": .bool(false),
                    "calayer_presentation_acknowledged": .bool(false),
                    "retained_layer_offset_readback_exercised": .bool(false),
                    "input_latency_measurement": .string(
                        "input_to_retained_surface_generation_at_display_boundary"
                    ),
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
                    "input_to_target_generation_p50_ms": .double(inputLatency.p50Milliseconds),
                    "input_to_target_generation_p95_ms": .double(inputLatency.p95Milliseconds),
                    "input_to_target_generation_max_ms": .double(inputLatency.maximumMilliseconds),
                    "input_to_target_generation_sample_count": .int(inputLatency.sampleCount),
                    "presentation_generation_source": .string(
                        tierB.presentationGenerationSource.isEmpty
                            ? "unavailable"
                            : tierB.presentationGenerationSource
                    ),
                    "presentation_generation_unavailable_count": .int(
                        tierB.presentationGenerationUnavailableCount
                    ),
                    "input_bound_generation_unavailable_count": .int(
                        tierB.inputBoundGenerationUnavailableCount
                    ),
                    "presentation_generation_acknowledged_count": .int(
                        tierB.displayBoundaryAcknowledgedGenerationCount
                    ),
                    "presentation_generation_unacknowledged_count": .int(
                        tierB.unacknowledgedGenerationCount
                    ),
                    "generation_presentation_passed": .bool(
                        generationPresentationPassed
                    ),
                    "input_commit_timeout_count": .int(tierB.inputTimeoutCount),
                    "dropped_interval_count": .int(
                        tierB.inputPresentationOverBudgetCount
                    ),
                    "raw_cadisplaylink_over_budget_interval_count": .int(
                        tierB.frameTiming.overBudgetCount
                    ),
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
                    // Fixed-center geometry proof. The playhead stays centered
                    // while the projected content moves beneath it.
                    "movement_leaf_screen_x_delta_px": .double((leafScreenXDeltaPx * 100).rounded() / 100),
                    "movement_leaf_monotonic_violation_count": .int(leafMonotonicViolationCount),
                    "fixed_center_playhead_x_delta_px": .double((leafScreenXDeltaPx * 100).rounded() / 100),
                    "fixed_center_playhead_x_passed": .bool(fixedCenterPlayheadXPassed),
                    "movement_content_offset_delta_px": .double((contentOffsetDeltaPx * 100).rounded() / 100),
                    "movement_content_offset_monotonic_violation_count": .int(contentMonotonicViolationCount),
                    "movement_content_blank_tick_count": .int(contentBlankTickCount),
                    "movement_content_translation_passed": .bool(contentTranslationPassed),
                    "movement_blank_frame_tick_count": .int(leafBlankTickCount),
                    "movement_release_frame_matched": .bool(releaseFrameMatched),
                    "movement_release_target_frame": .int(releaseTargetFrame),
                    "movement_committed_frame": .int(videoState.currentFrame),
                    "movement_seek_completion_count": .int(seekCompletionCount),
                    "movement_proof_passed": .bool(movementProofPassed),
                    "scrub_stage_enabled": .bool(EditingLatencyScrubStageProbe.isEnabled),
                    "scrub_stage_expected_intermediate_sample_count": .int(intermediateTickCount),
                    "scrub_stage_intermediate_sample_count": .int(
                        intermediateScrubStageSnapshot.totalMilliseconds.count
                    ),
                    "scrub_stage_expected_release_sample_count": .int(1),
                    "scrub_stage_release_sample_count": .int(
                        releaseScrubStageSnapshot.totalMilliseconds.count
                    ),
                    "scrub_stage_measurement_valid": .bool(scrubStageMeasurementValid),
                    "scrub_stage_input_generation_joined": .bool(false),
                    "scrub_stage_attribution_scope": .string(
                        "ordered_per_scale_samples_not_input_generation_joined"
                    ),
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
                    "product_scrub_interaction_lifecycle_mirrored": .bool(true),
                    "product_zoom_store_settle_ms": .int(250),
                    "warm_p95_budget_ms": .double(warmP95BudgetMS),
                    "frame_budget_target_hz": .int(InteractionFrameBudgetPolicy.targetRefreshHz),
                    "frame_budget_source": .string(InteractionFrameBudgetPolicy.budgetSource()),
                    "display_frame_ms": .double(InteractionFrameBudgetPolicy.displayFrameMilliseconds()),
                    "warm_max_budget_ms": .double(warmMaxBudgetMS),
                    "zero_zoom_one_frame_budget_ms": .double(oneFrameBudgetMS),
                    "zero_zoom_one_frame_budget_passed": .bool(zeroZoomBudgetPassed),
                    "product_fixed_center_playhead_enabled": .bool(productFixedCenterPlayheadEnabled),
                    "fixed_center_geometry_projection_passed": .bool(movementProofPassed),
                    "content_translation_projection_passed": .bool(contentTranslationPassed),
                    "model_route_geometry_sync_schema": .string(
                        "fixed_center_content_projection_v2"
                    ),
                    "model_route_geometry_sync_passed": .bool(movementProofPassed),
                    "scale_passed": .bool(scalePassed)
                ]
                fields.merge(editingLatencyScrubStageFields(
                    snapshot: intermediateScrubStageSnapshot,
                    prefix: "scrub_stage_intermediate"
                )) { current, _ in current }
                fields.merge(editingLatencyScrubStageFields(
                    snapshot: releaseScrubStageSnapshot,
                    prefix: "scrub_stage_release"
                )) { current, _ in current }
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
        timelineInteraction.zoomToScale(
            originalZoom,
            probeSource: "beta_device_test.d3_restore"
        )
        timelineInteraction.viewportState = originalViewportState
        videoState = originalVideoState
        silentVideoState = originalSilentVideoState
        selectedSubtitleID = originalSelectedID
        activeTimelineScrubPreviewFrame = nil

        // Playback geometry projection check for the unconditional fixed-center
        // product route. This does not start AVPlayer or inspect a layer
        // presentation; actual playback remains a separate physical/UI proof.
        let advanceScales = interactionPerformanceZoomInButtonScales()
        let advanceZoom = TimelineZoomState(scale: advanceScales[advanceScales.count / 2])
        var fixedCenterLeafXs: [CGFloat] = []
        var fixedCenterContentOffsets: [CGFloat] = []
        let advanceTickCount = 24
        for tick in 0..<advanceTickCount {
            let progress = Double(tick) / Double(max(1, advanceTickCount - 1))
            let frame = FrameClockSync.clampedFrame(lower + Int(progress * Double(span)), totalFrames: totalFrames)
            let layout = TimelineViewportLayout.make(
                viewportWidth: viewportWidth,
                currentFrame: frame,
                totalFrames: totalFrames,
                zoomState: advanceZoom
            )
            fixedCenterLeafXs.append(layout.playheadScreenX)
            fixedCenterContentOffsets.append(layout.contentOffsetX)
        }
        func isMonotonicNonIncreasing(_ values: [CGFloat]) -> Bool {
            guard values.count >= 2 else { return false }
            for index in 1..<values.count where values[index] > values[index - 1] + 0.01 { return false }
            return true
        }
        let fixedCenterLeafDeltaPx = Double(
            (fixedCenterLeafXs.max() ?? 0) - (fixedCenterLeafXs.min() ?? 0)
        )
        let fixedCenterContentOffsetDeltaPx = Double(
            (fixedCenterContentOffsets.max() ?? 0) - (fixedCenterContentOffsets.min() ?? 0)
        )
        let fixedCenterLeafPassed = fixedCenterLeafDeltaPx <= 0.5
        let fixedCenterContentPassed = fixedCenterContentOffsetDeltaPx > 0
            && isMonotonicNonIncreasing(fixedCenterContentOffsets)
        let movementWorstLeafDeltaResolved = movementWorstLeafDeltaPx.isFinite ? movementWorstLeafDeltaPx : 0
        let movementWorstContentOffsetDeltaResolved = movementWorstContentOffsetDeltaPx.isFinite
            ? movementWorstContentOffsetDeltaPx
            : 0
        let movementProofSweepPassed = movementWorstLeafDeltaResolved <= 0.5
            && movementWorstContentOffsetDeltaResolved > 0
            && movementContentMonotonicViolationTotal == 0
            && movementBlankFrameTickTotal == 0
            && movementContentBlankTickTotal == 0
            && movementReleaseFrameMismatchTotal == 0
            && fixedCenterLeafPassed
            && fixedCenterContentPassed

        let passed = failingScaleCount == 0
            && zoomInScaleCount == 22
            && zoomOutScaleCount == 22
            && zeroZoomScaleCount == 2
            && zeroZoomOneFrameBudgetPassed
            && directTouchScaleCount == 44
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
                "frame_budget_target_hz": .int(InteractionFrameBudgetPolicy.targetRefreshHz),
                "frame_budget_source": .string(InteractionFrameBudgetPolicy.budgetSource()),
                "display_frame_ms": .double(InteractionFrameBudgetPolicy.displayFrameMilliseconds()),
                "warm_max_budget_ms": .double(warmMaxBudgetMS),
                "zero_zoom_scale_count": .int(zeroZoomScaleCount),
                "zero_zoom_expected_scale_count": .int(2),
                "zero_zoom_p95_worst_ms": .double((zeroZoomP95WorstMs * 100).rounded() / 100),
                "zero_zoom_max_worst_ms": .double((zeroZoomMaxWorstMs * 100).rounded() / 100),
                "zero_zoom_one_frame_budget_ms": .double(oneFrameBudgetMS),
                "zero_zoom_one_frame_budget_passed": .bool(zeroZoomOneFrameBudgetPassed),
                "model_route_scale_count": .int(directTouchScaleCount),
                "model_route_expected_scale_count": .int(44),
                "model_route_all_scales_passed": .bool(directTouchScaleCount == 44),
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
                "movement_geometry_projection_schema": .string(
                    "fixed_center_content_projection_v2"
                ),
                "movement_proof_scope": .string("model_geometry_projection"),
                "retained_layer_offset_readback_exercised": .bool(false),
                "movement_geometry_projection_sweep_passed": .bool(movementProofSweepPassed),
                "product_touch_injection_exercised": .bool(false),
                "calayer_presentation_acknowledged": .bool(false),
                "avplayer_timebase_exercised": .bool(false),
                "input_latency_measurement": .string(
                    "input_to_retained_surface_generation_at_display_boundary"
                ),
                "movement_worst_leaf_screen_x_delta_px": .double((movementWorstLeafDeltaResolved * 100).rounded() / 100),
                "movement_worst_leaf_screen_x_delta_semantics": .string(
                    "deprecated_alias_of_movement_worst_fixed_center_playhead_x_delta_px"
                ),
                "movement_worst_fixed_center_playhead_x_delta_px": .double(
                    (movementWorstLeafDeltaResolved * 100).rounded() / 100
                ),
                "movement_worst_content_offset_delta_px": .double(
                    (movementWorstContentOffsetDeltaResolved * 100).rounded() / 100
                ),
                "movement_monotonic_violation_total": .int(
                    movementLeafMonotonicViolationTotal
                ),
                "movement_content_offset_monotonic_violation_total": .int(
                    movementContentMonotonicViolationTotal
                ),
                "movement_blank_frame_tick_total": .int(movementBlankFrameTickTotal),
                "movement_content_blank_tick_total": .int(movementContentBlankTickTotal),
                "movement_release_frame_mismatch_total": .int(movementReleaseFrameMismatchTotal),
                "playback_fixed_center_x_passed": .bool(fixedCenterLeafPassed),
                "playback_fixed_center_x_delta_px": .double(
                    (fixedCenterLeafDeltaPx * 100).rounded() / 100
                ),
                "playback_content_translation_passed": .bool(fixedCenterContentPassed),
                "playback_content_offset_delta_px": .double(
                    (fixedCenterContentOffsetDeltaPx * 100).rounded() / 100
                )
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
            rootPublishWorstCount: rootPublishWorstCount,
            zeroZoomScaleCount: zeroZoomScaleCount,
            zeroZoomP95WorstMs: zeroZoomP95WorstMs,
            zeroZoomMaxWorstMs: zeroZoomMaxWorstMs,
            zeroZoomOneFrameBudgetPassed: zeroZoomOneFrameBudgetPassed,
            directTouchScaleCount: directTouchScaleCount,
            directTouchAllScalesPassed: directTouchScaleCount == 44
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

    private func logInteractionSubtitleCommitStages(
        caseID: String,
        totalSamples: [Double],
        didSetSamples: [Double],
        spliceSamples: [Double],
        presentationSamples: [Double],
        followUpSamples: [Double],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        func p95(_ samples: [Double]) -> Double {
            Self.interactionPerformancePercentile(samples.sorted(), percentile: 0.95)
        }
        let fields: [String: AutomationLogValue] = [
            "case_id": .string(caseID),
            "sample_count": .int(totalSamples.count),
            "total_p95_ms": .double(p95(totalSamples)),
            "did_set_p95_ms": .double(p95(didSetSamples)),
            "timeline_splice_p95_ms": .double(p95(spliceSamples)),
            "presentation_publish_p95_ms": .double(p95(presentationSamples)),
            "follow_up_p95_ms": .double(p95(followUpSamples)),
            "status": .string(didSetSamples.count == totalSamples.count ? "ok" : "incomplete")
        ]
        logAutomation("interaction_performance_subtitle_commit_stages", fields: fields)
        proofLogger.log("interaction_performance_subtitle_commit_stages", fields: fields)
    }

    private static func interactionPerformanceElapsedMS(since start: TimeInterval) -> Double {
        max(0, (ProcessInfo.processInfo.systemUptime - start) * 1_000)
    }

    /// Monotonic counter delta. A surface that remounted mid-measurement
    /// restarts its counters, so a decreasing pair reports `0` instead of an
    /// impossible wrapped value.
    private static func interactionPerformanceCounterDelta(
        after: UInt64,
        before: UInt64
    ) -> UInt64 {
        after >= before ? after - before : 0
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
