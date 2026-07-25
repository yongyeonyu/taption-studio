#if DEBUG
import CoreGraphics
import Foundation
import UIKit

struct TimelineViewportPanBenchmarkResult {
    let passed: Bool
    let zoomSampleCount: Int
    let baselineWindowChangeCount: Int
    let candidateWindowChangeCount: Int
    let baselineP95MS: Double
    let candidateP95MS: Double

    var windowChangeReductionPercent: Double {
        guard baselineWindowChangeCount > 0 else { return 0 }
        return max(
            0,
            (1 - Double(candidateWindowChangeCount) / Double(baselineWindowChangeCount)) * 100
        )
    }

    var p95ImprovementPercent: Double {
        guard baselineP95MS > 0 else { return 0 }
        return (baselineP95MS - candidateP95MS) / baselineP95MS * 100
    }
}

extension ContentViewModel {
    /// Same-device A/B for the complete pure viewport/materialization pipeline.
    /// Eleven logarithmic zoom samples cover the owner-visible 0...100% scale.
    func runTimelineViewportPanPerformanceBenchmark(
        sourceRows: [SubtitleSegment],
        totalFrames: Int,
        viewportWidth: CGFloat,
        proofLogger: BetaDeviceTestFileEventLogger
    ) -> TimelineViewportPanBenchmarkResult {
        let rows = sourceRows
            .filter { !$0.isGap }
            .sorted {
                if $0.start == $1.start { return $0.index < $1.index }
                return $0.start < $1.start
            }
        let fps = canvasVideoState.normalizedFPS
        let frameRanges = rows.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let resolvedTotalFrames = max(1, totalFrames)
        let zoomPercents = Array(stride(from: 0, through: 100, by: 10))
        var allBaselineSamples: [Double] = []
        var allCandidateSamples: [Double] = []
        var baselineWindowChangeCount = 0
        var candidateWindowChangeCount = 0
        var coverageFailureCount = 0
        var checksum = 0
        let frameBudgetMS = InteractionFrameBudgetPolicy.budgetMilliseconds()

        func elapsedMS(since start: TimeInterval) -> Double {
            max(0, (ProcessInfo.processInfo.systemUptime - start) * 1_000)
        }

        func percentile(_ samples: [Double], _ value: Double) -> Double {
            let sorted = samples.sorted()
            guard !sorted.isEmpty else { return 0 }
            let rank = Int(ceil(Double(sorted.count) * value)) - 1
            return sorted[min(sorted.count - 1, max(0, rank))]
        }

        func materializeChecksum(for frameRange: ClosedRange<Int>) -> (Int, Int) {
            guard let indexRange = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
                count: rows.count,
                lowerBoundFrame: frameRange.lowerBound,
                upperBoundFrame: frameRange.upperBound,
                startFrameAt: { frameRanges[$0].lowerBound },
                endFrameAt: { frameRanges[$0].upperBound }
            ) else {
                return (0, 0)
            }
            var localChecksum = 0
            for index in indexRange {
                localChecksum &+= rows[index].id.hashValue
            }
            return (indexRange.count, localChecksum)
        }

        for zoomPercent in zoomPercents {
            let progress = Double(zoomPercent) / 100
            let scale = pow(TimelineZoomState.maximumScale, progress)
            let zoomState = TimelineZoomState(scale: scale)
            let contentWidth = zoomState.contentWidth(fitting: viewportWidth)
            let maximumTranslation = max(0, contentWidth - viewportWidth)
            var viewportState = TimelineViewportState()
            viewportState.beginPan(resolvedContentOffsetX: 0)
            let candidateCache = SubtitleSegmentMaterializationWindowCache()
            var previousBaselineRange: ClosedRange<Int>?
            var previousCandidateRange: ClosedRange<Int>?
            var baselineSamples: [Double] = []
            var candidateSamples: [Double] = []
            baselineSamples.reserveCapacity(240)
            candidateSamples.reserveCapacity(240)

            for sampleIndex in 0..<240 {
                let phase = Double(sampleIndex % 120) / 119
                let triangleProgress = sampleIndex % 240 < 120 ? phase : 1 - phase
                let translationX = -CGFloat(triangleProgress) * maximumTranslation
                viewportState.updatePan(
                    translationX: translationX,
                    viewportWidth: viewportWidth,
                    contentWidth: contentWidth,
                    playheadContentX: contentWidth / 2
                )
                let layout = TimelineViewportLayout.make(
                    viewportWidth: viewportWidth,
                    currentFrame: resolvedTotalFrames / 2,
                    totalFrames: resolvedTotalFrames,
                    zoomState: zoomState,
                    viewportState: viewportState,
                    followsPlaybackCentered: false,
                    usesFixedCenterPlayhead: false
                )
                let visibleRange = layout.visibleFrameRange(totalFrames: resolvedTotalFrames)

                let baselineStarted = ProcessInfo.processInfo.systemUptime
                let baselineRange = SubtitleSegmentRenderWindow.materializationFrameRange(
                    for: layout,
                    totalFrames: resolvedTotalFrames,
                    isMovementInFlight: true
                )
                if baselineRange != previousBaselineRange {
                    let materialized = materializeChecksum(for: baselineRange)
                    checksum &+= materialized.1
                    baselineWindowChangeCount += 1
                    previousBaselineRange = baselineRange
                }
                baselineSamples.append(elapsedMS(since: baselineStarted))

                let candidateStarted = ProcessInfo.processInfo.systemUptime
                let showsBlocks = SegmentTimelineLowZoomBlockVisibilityPolicy.showsBlocks(
                    zoomPercent: zoomState.displayPercent
                )
                let allowsTimelineEditing = showsBlocks && zoomState.allowsTimelineEditing(
                    totalDuration: Double(resolvedTotalFrames) / max(fps, 0.001),
                    detailWindowDuration: editorInterfaceSettings.zoomWindowDurationSeconds
                )
                let usesFullRange = SegmentTimelineLowZoomStableRenderWindowPolicy
                    .usesFullRangeRenderWindow(
                        showsBlocks: showsBlocks,
                        allowsTimelineEditing: allowsTimelineEditing,
                        isPinchInteractionActive: false,
                        contentWidth: contentWidth,
                        cacheSheddingLevel: .none
                    )
                let candidateRange = usesFullRange
                    ? 0...resolvedTotalFrames
                    : candidateCache.resolve(
                        layout: layout,
                        totalFrames: resolvedTotalFrames,
                        isMovementInFlight: true
                    )
                if candidateRange != previousCandidateRange {
                    let materialized = materializeChecksum(for: candidateRange)
                    checksum &+= materialized.1
                    candidateWindowChangeCount += 1
                    previousCandidateRange = candidateRange
                }
                candidateSamples.append(elapsedMS(since: candidateStarted))

                if candidateRange.lowerBound > visibleRange.lowerBound
                    || candidateRange.upperBound < visibleRange.upperBound {
                    coverageFailureCount += 1
                }
            }
            viewportState.endPan(
                translationX: -maximumTranslation,
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                playheadContentX: contentWidth / 2
            )

            allBaselineSamples.append(contentsOf: baselineSamples)
            allCandidateSamples.append(contentsOf: candidateSamples)
            let fields: [String: AutomationLogValue] = [
                "zoom_percent": .int(zoomPercent),
                "zoom_scale": .double(scale),
                "tick_count": .int(240),
                "subtitle_count": .int(rows.count),
                "baseline_p50_ms": .double(percentile(baselineSamples, 0.50)),
                "baseline_p95_ms": .double(percentile(baselineSamples, 0.95)),
                "candidate_p50_ms": .double(percentile(candidateSamples, 0.50)),
                "candidate_p95_ms": .double(percentile(candidateSamples, 0.95)),
                "candidate_uses_product_low_zoom_branch": .bool(true),
                "coverage_failure_count": .int(coverageFailureCount),
                "checksum": .int(checksum)
            ]
            AutomationLogger.shared.log(
                "interaction_performance_viewport_pan_ab",
                fields: fields
            )
            proofLogger.log(
                "interaction_performance_viewport_pan_ab",
                fields: fields
            )
        }

        let baselineP95 = percentile(allBaselineSamples, 0.95)
        let candidateP95 = percentile(allCandidateSamples, 0.95)
        let passed = rows.count == 1_000
            && zoomPercents.count == 11
            && coverageFailureCount == 0
            && candidateWindowChangeCount < baselineWindowChangeCount
            && candidateP95 <= frameBudgetMS
        let result = TimelineViewportPanBenchmarkResult(
            passed: passed,
            zoomSampleCount: zoomPercents.count,
            baselineWindowChangeCount: baselineWindowChangeCount,
            candidateWindowChangeCount: candidateWindowChangeCount,
            baselineP95MS: baselineP95,
            candidateP95MS: candidateP95
        )
        let summaryFields: [String: AutomationLogValue] = [
            "status": .string(passed ? "ok" : "failed"),
            "zoom_sample_count": .int(result.zoomSampleCount),
            "tick_count_per_zoom": .int(240),
            "subtitle_count": .int(rows.count),
            "baseline_window_change_count": .int(result.baselineWindowChangeCount),
            "candidate_window_change_count": .int(result.candidateWindowChangeCount),
            "window_change_reduction_percent": .double(result.windowChangeReductionPercent),
            "baseline_p95_ms": .double(result.baselineP95MS),
            "candidate_p95_ms": .double(result.candidateP95MS),
            "candidate_p95_budget_ms": .double(frameBudgetMS),
            "candidate_p95_budget_passed": .bool(candidateP95 <= frameBudgetMS),
            "candidate_uses_product_low_zoom_branch": .bool(true),
            "p95_improvement_percent": .double(result.p95ImprovementPercent),
            "coverage_failure_count": .int(coverageFailureCount),
            "maximum_frames_per_second": .int(UIScreen.main.maximumFramesPerSecond)
        ]
        AutomationLogger.shared.log(
            "interaction_performance_viewport_pan_ab_completed",
            fields: summaryFields
        )
        proofLogger.log(
            "interaction_performance_viewport_pan_ab_completed",
            fields: summaryFields
        )
        return result
    }
}
#endif
