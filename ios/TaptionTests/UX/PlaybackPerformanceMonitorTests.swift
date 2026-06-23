import Foundation
import Testing
@testable import Taption

struct PlaybackPerformanceMonitorTests {
    @Test func playbackPublishPolicySkipsPlayingTimeOnlyTicks() {
        let current = VideoPresentationState(
            currentTime: 1.0,
            duration: 10,
            currentFrame: 30,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "clip.mov"
        )
        var next = current
        next.currentTime = 1.01

        #expect(!PlaybackTimelineStatePublishPolicy.shouldPublish(
            current: current,
            next: next,
            isPlaying: true,
            activeSubtitleChanged: false
        ))
        #expect(PlaybackTimelineStatePublishPolicy.shouldPublish(
            current: current,
            next: next,
            isPlaying: false,
            activeSubtitleChanged: false
        ))
    }

    @Test func playbackPublishPolicyKeepsVisibleFrameAndSubtitleChanges() {
        let current = VideoPresentationState(
            currentTime: 1.0,
            duration: 10,
            currentFrame: 30,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "clip.mov"
        )
        var nextFrame = current
        nextFrame.currentTime = 1.02
        nextFrame.currentFrame = 31

        #expect(PlaybackTimelineStatePublishPolicy.shouldPublish(
            current: current,
            next: nextFrame,
            isPlaying: true,
            activeSubtitleChanged: false
        ))
        #expect(PlaybackTimelineStatePublishPolicy.shouldPublish(
            current: current,
            next: current,
            isPlaying: true,
            activeSubtitleChanged: true
        ))
    }

    @Test func playbackPerformanceSamplingSkipsActiveSubtitleTransitionTick() {
        #expect(PlaybackPerformanceSamplingPolicy.shouldSampleInterval(
            isPlaying: true,
            activeSubtitleChanged: false
        ))
        #expect(!PlaybackPerformanceSamplingPolicy.shouldSampleInterval(
            isPlaying: false,
            activeSubtitleChanged: false
        ))
        #expect(!PlaybackPerformanceSamplingPolicy.shouldSampleInterval(
            isPlaying: true,
            activeSubtitleChanged: true
        ))
    }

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

        var intervalSampleCount = 0
        func countedResource() -> PlaybackResourceSample {
            intervalSampleCount += 1
            return resource
        }

        var intervalContextCount = 0
        func countedContext() -> PlaybackPerformanceContext {
            intervalContextCount += 1
            return context
        }

        let tooSoon = monitor.sampleIfNeeded(now: 11, context: countedContext(), resource: countedResource())
        #expect(tooSoon == nil)
        #expect(intervalContextCount == 0)
        #expect(intervalSampleCount == 0)

        let interval = monitor.sampleIfNeeded(now: 12.2, context: countedContext(), resource: countedResource())
        #expect(interval?.reason == "interval")
        #expect(interval?.sampleIndex == 2)
        #expect(interval?.elapsedMilliseconds == 2200)
        #expect(intervalContextCount == 1)
        #expect(intervalSampleCount == 1)

        let stop = monitor.stop(now: 13, context: context, resource: resource)
        #expect(stop?.reason == "stop")
        #expect(stop?.sampleIndex == 3)
        #expect(stop?.isPlaying == false)
        #expect(!monitor.isActive)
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
        #expect(fields["render_backend"] == .string("swiftui"))
        #expect(fields["process_cpu_percent"] == .double(6.5))
        #expect(fields["memory_bytes"] == .int(10_000_000_000))
        #expect(fields["available_memory_bytes"] == .int(5_000_000_000))
        #expect(fields["process_rss_bytes"] == .int(1_000_000_000))
        #expect(fields["pressure_stage"] == .string("normal"))
        #expect(fields["source"] == .string("ios_mach"))
        #expect(fields["status"] == .string("ok"))
    }
}
