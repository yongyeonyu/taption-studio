import Foundation

struct PlaybackPerformanceContext: Equatable, Sendable {
    let currentFrame: Int
    let totalFrames: Int
    let fps: Double
    let displayFPS: Int
    let observerFPS: Int
}

struct PlaybackPerformanceEvent: Equatable, Sendable {
    let reason: String
    let sessionID: UUID
    let sampleIndex: Int
    let elapsedMilliseconds: Int
    let isPlaying: Bool
    let context: PlaybackPerformanceContext
    let resource: PlaybackResourceSample

    var fields: [String: AutomationLogValue] {
        [
            "session_id": .string(sessionID.uuidString),
            "reason": .string(reason),
            "sample_index": .int(sampleIndex),
            "elapsed_ms": .int(elapsedMilliseconds),
            "is_playing": .bool(isPlaying),
            "current_frame": .int(context.currentFrame),
            "total_frames": .int(context.totalFrames),
            "fps": .double(round2(context.fps)),
            "display_fps": .int(context.displayFPS),
            "observer_fps": .int(context.observerFPS),
            "dropped_video_frames": .int(0),
            "frame_drop_counter_source": .string("playback_performance_baseline"),
            "process_cpu_percent": .double(round2(resource.processCPUPercent)),
            "memory_bytes": .int(resource.memoryBytes),
            "available_memory_bytes": .int(resource.availableMemoryBytes),
            "available_memory_ratio": .double(round4(resource.availableMemoryRatio)),
            "process_rss_bytes": .int(resource.processRSSBytes),
            "process_virtual_bytes": .int(resource.processVirtualBytes),
            "process_resident_ratio": .double(round4(resource.processResidentRatio)),
            "pressure_stage": .string(resource.pressureStage),
            "source": .string("ios_mach"),
            "status": .string("ok")
        ]
    }

    private func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    private func round4(_ value: Double) -> Double {
        (value * 10_000).rounded() / 10_000
    }
}

struct PlaybackVSyncFrameTimingSnapshot: Equatable, Sendable {
    let sampleCount: Int
    let frameTimeP95Milliseconds: Double
    let frameTimeMaxMilliseconds: Double
    let targetFrameTimeMilliseconds: Double
    let overBudgetCount: Int
    let jitterMilliseconds: Double

    var fields: [String: AutomationLogValue] {
        [
            "is_c170_cadisplaylink_frame_timing_active": .bool(true),
            "vsync_frame_interval_source": .string("cadisplaylink_target_timestamp"),
            "vsync_frame_sample_count": .int(max(0, sampleCount)),
            "vsync_frame_interval_p95_ms": .double(frameTimeP95Milliseconds),
            "vsync_frame_interval_max_ms": .double(frameTimeMaxMilliseconds),
            "vsync_expected_interval_ms": .double(targetFrameTimeMilliseconds),
            "vsync_frame_interval_jitter_ms": .double(jitterMilliseconds),
            "vsync_dropped_frame_count": .int(max(0, overBudgetCount)),
            "vsync_dropped_frame_counter_source": .string("inferred_from_tick_interval")
        ]
    }
}

struct PlaybackVSyncFrameTimingAccumulator: Equatable, Sendable {
    private var lastTimestamp: TimeInterval?
    private var samplesMS: [Double] = []
    private let sampleLimit: Int

    init(sampleLimit: Int = 240) {
        self.sampleLimit = max(2, sampleLimit)
    }

    mutating func record(timestamp: TimeInterval) {
        guard timestamp.isFinite, timestamp >= 0 else { return }
        defer { lastTimestamp = timestamp }
        guard let previous = lastTimestamp else { return }
        let elapsedMS = (timestamp - previous) * 1_000
        guard elapsedMS.isFinite, elapsedMS >= 0 else { return }
        samplesMS.append(elapsedMS)
        if samplesMS.count > sampleLimit {
            samplesMS.removeFirst(samplesMS.count - sampleLimit)
        }
    }

    mutating func consumeSnapshot(preferredDisplayFPS: Int) -> PlaybackVSyncFrameTimingSnapshot {
        let snapshot = self.snapshot(preferredDisplayFPS: preferredDisplayFPS)
        samplesMS.removeAll(keepingCapacity: true)
        return snapshot
    }

    mutating func reset() {
        lastTimestamp = nil
        samplesMS.removeAll(keepingCapacity: true)
    }

    func snapshot(preferredDisplayFPS: Int) -> PlaybackVSyncFrameTimingSnapshot {
        let sanitizedSamples = samplesMS.filter { $0.isFinite && $0 >= 0 }
        let targetMS = Self.targetFrameTimeMilliseconds(preferredDisplayFPS: preferredDisplayFPS)
        let overBudgetThreshold = targetMS * 1.5
        return PlaybackVSyncFrameTimingSnapshot(
            sampleCount: sanitizedSamples.count,
            frameTimeP95Milliseconds: Self.percentile95(sanitizedSamples),
            frameTimeMaxMilliseconds: Self.maxRounded(sanitizedSamples),
            targetFrameTimeMilliseconds: targetMS,
            overBudgetCount: sanitizedSamples.filter { $0 > overBudgetThreshold }.count,
            jitterMilliseconds: Self.jitter(sanitizedSamples, targetMilliseconds: targetMS)
        )
    }

    private static func targetFrameTimeMilliseconds(preferredDisplayFPS: Int) -> Double {
        let fps = max(1, preferredDisplayFPS)
        return round2(1_000 / Double(fps))
    }

    private static func percentile95(_ samples: [Double]) -> Double {
        guard !samples.isEmpty else { return 0 }
        let ordered = samples.sorted()
        let index = max(0, min(ordered.count - 1, Int(ceil(Double(ordered.count) * 0.95)) - 1))
        return round2(ordered[index])
    }

    private static func maxRounded(_ samples: [Double]) -> Double {
        guard let maxValue = samples.max() else { return 0 }
        return round2(maxValue)
    }

    private static func jitter(_ samples: [Double], targetMilliseconds: Double) -> Double {
        guard let maxValue = samples.max() else { return 0 }
        return round2(max(0, maxValue - targetMilliseconds))
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

enum PlaybackPerformanceSamplingPolicy {
    static func shouldSampleInterval(
        isPlaying: Bool,
        activeSubtitleChanged: Bool
    ) -> Bool {
        isPlaying && !activeSubtitleChanged
    }
}

enum PlaybackTimelineStatePublishPolicy {
    static func shouldPublish(
        current: VideoPresentationState,
        next: VideoPresentationState,
        isPlaying: Bool,
        activeSubtitleChanged: Bool
    ) -> Bool {
        if activeSubtitleChanged {
            return true
        }
        if current.currentFrame != next.currentFrame ||
            current.totalFrames != next.totalFrames ||
            current.duration != next.duration ||
            current.fps != next.fps ||
            current.resolution != next.resolution ||
            current.sourceName != next.sourceName ||
            current.details != next.details ||
            current.sourceTimecode != next.sourceTimecode {
            return true
        }
        return !isPlaying && current.currentTime != next.currentTime
    }
}

struct PlaybackPerformanceMonitor: Equatable, Sendable {
    var sampleInterval: TimeInterval
    private(set) var sessionID: UUID?
    private(set) var sampleIndex = 0
    private var startedAt: TimeInterval = 0
    private var lastSampleAt: TimeInterval?

    init(sampleInterval: TimeInterval = 2.0) {
        self.sampleInterval = max(0.5, sampleInterval)
    }

    var isActive: Bool {
        sessionID != nil
    }

    mutating func start(
        now: TimeInterval,
        context: PlaybackPerformanceContext,
        resource: PlaybackResourceSample
    ) -> PlaybackPerformanceEvent? {
        guard sessionID == nil else { return nil }
        sessionID = UUID()
        startedAt = now
        sampleIndex = 0
        lastSampleAt = nil
        return makeEvent(reason: "start", isPlaying: true, now: now, context: context, resource: resource)
    }

    mutating func sampleIfNeeded(
        now: TimeInterval,
        context: @autoclosure () -> PlaybackPerformanceContext,
        resource: @autoclosure () -> PlaybackResourceSample
    ) -> PlaybackPerformanceEvent? {
        guard sessionID != nil else { return nil }
        if let lastSampleAt, now - lastSampleAt < sampleInterval {
            return nil
        }
        return makeEvent(reason: "interval", isPlaying: true, now: now, context: context(), resource: resource())
    }

    mutating func stop(
        now: TimeInterval,
        context: PlaybackPerformanceContext,
        resource: PlaybackResourceSample
    ) -> PlaybackPerformanceEvent? {
        guard sessionID != nil else { return nil }
        let event = makeEvent(reason: "stop", isPlaying: false, now: now, context: context, resource: resource)
        reset()
        return event
    }

    mutating func reset() {
        sessionID = nil
        sampleIndex = 0
        startedAt = 0
        lastSampleAt = nil
    }

    private mutating func makeEvent(
        reason: String,
        isPlaying: Bool,
        now: TimeInterval,
        context: PlaybackPerformanceContext,
        resource: PlaybackResourceSample
    ) -> PlaybackPerformanceEvent {
        let id = sessionID ?? UUID()
        sessionID = id
        sampleIndex += 1
        lastSampleAt = now
        return PlaybackPerformanceEvent(
            reason: reason,
            sessionID: id,
            sampleIndex: sampleIndex,
            elapsedMilliseconds: max(0, Int(((now - startedAt) * 1000).rounded())),
            isPlaying: isPlaying,
            context: context,
            resource: resource
        )
    }
}
