import TaptionCoreEngine

/// Compile-only external-client fixture for the frozen XCFramework contract.
/// The build script typechecks this file against each framework slice, never
/// the local package module or an `@testable` import.
func verifyTaptionCoreEngineBinaryConsumer() {
    let result = WaveformPeaks.downsample(
        [-1, 0.5, 0.25, -0.75],
        sampleRate: 4,
        pointsPerSecond: 2,
        duration: 1
    )
    _ = result.duration
    _ = result.waveform
    _ = WaveformPeaks.normalize(result.waveform)
    _ = WaveformPeaks.displayDownsample(result.waveform, maxPoints: 1)
    _ = WaveformPeakPersistenceCapPolicy.persistedPeakBytes(peakCount: 2)
    _ = PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 29.97, displayFPS: 120)
    let rate = FrameTimeQuantizer.rate(for: 29.97)
    _ = FrameTimeQuantizer.frame(for: 1, rate: rate)
    let intervals = TimelineIntervalIndex([(id: 1, start: 0, end: 10)])
    _ = intervals.first(containing: 5)
    _ = InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120)
    _ = AdaptiveCacheByteAllocationPolicy.byteLimit(
        for: .waveformPeaks,
        totalBudgetBytes: 10_000
    )
    _ = SubtitleRippleTimingPolicy.move(
        currentStartFrame: 10,
        currentEndFrame: 20,
        requestedStartFrame: 15
    )
    var smoother = SubtitleDragFrameSmoother.wholeSegmentMove()
    smoother.reset(anchorFrame: 10)
    _ = smoother.filteredFrame(12)
    let snapCandidates = [
        SubtitleSnapFrameCandidate(frame: 10, kind: "subtitle")
    ]
    _ = SubtitleFrameSnapping.resolve(
        requestedFrame: 9,
        candidates: snapCandidates,
        minimumFrame: 0,
        maximumFrame: 20,
        thresholdFrames: 2
    )
    _ = SubtitleFrameSnapping.deduplicatedCandidateOffsets(snapCandidates)
    let carryOverBudget = SubtitleTimelineStaticSurfaceCarryOverPolicy
        .carryOverByteBudget(roleByteLimit: 8_000_000)
    _ = SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
        keysMatch: true,
        isFirstResolvePass: true,
        byteBudget: carryOverBudget
    )
    _ = SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
        byteCount: 1_000,
        byteBudget: carryOverBudget
    )
    _ = TaptionCoreEngineVersion.contractTag
}
