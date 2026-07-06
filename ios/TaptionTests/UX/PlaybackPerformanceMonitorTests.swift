import Foundation
import Testing
@testable import Taption

struct PlaybackPerformanceMonitorTests {
    @Test func playbackPerformanceMonitorSamplesStartIntervalAndStop() {
        var monitor = PlaybackPerformanceMonitor(sampleInterval: 2.0)
        let context = PlaybackPerformanceContext(
            currentFrame: 30,
            totalFrames: 300,
            fps: 30,
            displayFPS: 120,
            observerFPS: 30
        )
        let resource = PlaybackResourceSample(
            memoryBytes: 8_000_000_000,
            availableMemoryBytes: 4_000_000_000,
            processRSSBytes: 200_000_000,
            processVirtualBytes: 500_000_000,
            processCPUPercent: 12.4
        )

        let start = monitor.start(now: 10, context: context, resource: resource)
        #expect(start?.reason == "start")
        #expect(start?.sampleIndex == 1)
        #expect(start?.elapsedMilliseconds == 0)
        #expect(start?.isPlaying == true)
        #expect(monitor.isActive)

        let tooSoon = monitor.sampleIfNeeded(now: 11, context: context, resource: resource)
        #expect(tooSoon == nil)

        let interval = monitor.sampleIfNeeded(now: 12.2, context: context, resource: resource)
        #expect(interval?.reason == "interval")
        #expect(interval?.sampleIndex == 2)
        #expect(interval?.elapsedMilliseconds == 2200)

        let stop = monitor.stop(now: 13, context: context, resource: resource)
        #expect(stop?.reason == "stop")
        #expect(stop?.sampleIndex == 3)
        #expect(stop?.isPlaying == false)
        #expect(!monitor.isActive)
    }

    @Test func playbackPerformanceMonitorDefersIntervalContextAndResourceUntilSampleIsDue() {
        var monitor = PlaybackPerformanceMonitor(sampleInterval: 2.0)
        let context = PlaybackPerformanceContext(
            currentFrame: 30,
            totalFrames: 300,
            fps: 30,
            displayFPS: 120,
            observerFPS: 120
        )
        let resource = PlaybackResourceSample(
            memoryBytes: 8_000_000_000,
            availableMemoryBytes: 4_000_000_000,
            processRSSBytes: 200_000_000,
            processVirtualBytes: 500_000_000,
            processCPUPercent: 12.4
        )
        _ = monitor.start(now: 10, context: context, resource: resource)

        var contextCallCount = 0
        var resourceCallCount = 0
        let tooSoon = monitor.sampleIfNeeded(
            now: 11,
            context: {
                contextCallCount += 1
                return context
            }(),
            resource: {
                resourceCallCount += 1
                return resource
            }()
        )
        #expect(tooSoon == nil)
        #expect(contextCallCount == 0)
        #expect(resourceCallCount == 0)

        let interval = monitor.sampleIfNeeded(
            now: 12.1,
            context: {
                contextCallCount += 1
                return context
            }(),
            resource: {
                resourceCallCount += 1
                return resource
            }()
        )
        #expect(interval?.reason == "interval")
        #expect(contextCallCount == 1)
        #expect(resourceCallCount == 1)
    }

    @Test func playbackTimelinePublishPolicySkipsPlaybackCurrentTimeOnlyTicks() {
        let current = VideoPresentationState.preview
        var next = current
        next.currentTime += 0.004

        #expect(
            !PlaybackTimelineStatePublishPolicy.shouldPublish(
                current: current,
                next: next,
                isPlaying: true,
                activeSubtitleChanged: false
            )
        )

        #expect(
            PlaybackTimelineStatePublishPolicy.shouldPublish(
                current: current,
                next: next,
                isPlaying: false,
                activeSubtitleChanged: false
            )
        )
    }

    @Test func playbackTimelinePublishPolicyKeepsFrameAndSubtitleChangesVisible() {
        let current = VideoPresentationState.preview
        var next = current
        next.currentFrame += 1
        next.currentTime += 0.004

        #expect(
            PlaybackTimelineStatePublishPolicy.shouldPublish(
                current: current,
                next: next,
                isPlaying: true,
                activeSubtitleChanged: false
            )
        )

        #expect(
            PlaybackTimelineStatePublishPolicy.shouldPublish(
                current: current,
                next: current,
                isPlaying: true,
                activeSubtitleChanged: true
            )
        )
    }

    @Test func playbackPerformanceEventFieldsUseAutomationLogKeys() {
        var monitor = PlaybackPerformanceMonitor(sampleInterval: 2.0)
        let context = PlaybackPerformanceContext(
            currentFrame: 42,
            totalFrames: 240,
            fps: 29.97,
            displayFPS: 60,
            observerFPS: 30
        )
        let resource = PlaybackResourceSample(
            memoryBytes: 10_000_000_000,
            availableMemoryBytes: 5_000_000_000,
            processRSSBytes: 1_000_000_000,
            processVirtualBytes: 2_000_000_000,
            processCPUPercent: 6.5
        )
        let fields = monitor.start(now: 0, context: context, resource: resource)?.fields ?? [:]

        #expect(fields["reason"] == .string("start"))
        #expect(fields["current_frame"] == .int(42))
        #expect(fields["total_frames"] == .int(240))
        #expect(fields["fps"] == .double(29.97))
        #expect(fields["display_fps"] == .int(60))
        #expect(fields["observer_fps"] == .int(30))
        #expect(fields["dropped_video_frames"] == .int(0))
        #expect(fields["frame_drop_counter_source"] == .string("playback_performance_baseline"))
        #expect(fields["process_cpu_percent"] == .double(6.5))
        #expect(fields["memory_bytes"] == .int(10_000_000_000))
        #expect(fields["available_memory_bytes"] == .int(5_000_000_000))
        #expect(fields["process_rss_bytes"] == .int(1_000_000_000))
        #expect(fields["pressure_stage"] == .string("normal"))
        #expect(fields["source"] == .string("ios_mach"))
        #expect(fields["status"] == .string("ok"))
    }

    @Test func vsyncFrameTimingAccumulatorReportsCADisplayLinkBudgetFields() {
        var accumulator = PlaybackVSyncFrameTimingAccumulator()
        accumulator.record(timestamp: 0.000)
        accumulator.record(timestamp: 0.0083)
        accumulator.record(timestamp: 0.0166)
        accumulator.record(timestamp: 0.0416)
        accumulator.record(timestamp: 0.0499)

        let snapshot = accumulator.consumeSnapshot(preferredDisplayFPS: 120)
        #expect(snapshot.sampleCount == 4)
        #expect(snapshot.frameTimeP95Milliseconds == 25.0)
        #expect(snapshot.frameTimeMaxMilliseconds == 25.0)
        #expect(snapshot.targetFrameTimeMilliseconds == 8.33)
        #expect(snapshot.overBudgetCount == 1)
        #expect(snapshot.jitterMilliseconds == 16.67)
        #expect(snapshot.fields["is_c170_cadisplaylink_frame_timing_active"] == .bool(true))
        #expect(snapshot.fields["vsync_frame_interval_source"] == .string("cadisplaylink_target_timestamp"))
        #expect(snapshot.fields["vsync_frame_sample_count"] == .int(4))
        #expect(snapshot.fields["vsync_dropped_frame_count"] == .int(1))
        #expect(snapshot.fields["vsync_dropped_frame_counter_source"] == .string("inferred_from_tick_interval"))

        let consumed = accumulator.snapshot(preferredDisplayFPS: 120)
        #expect(consumed.sampleCount == 0)
        #expect(consumed.frameTimeP95Milliseconds == 0)
        #expect(consumed.overBudgetCount == 0)
        #expect(consumed.jitterMilliseconds == 0)
    }
}
