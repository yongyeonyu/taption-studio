import Foundation

struct PlaybackPerformanceContext: Equatable, Sendable {
    let currentFrame: Int
    let totalFrames: Int
    let fps: Double
    let displayFPS: Int
    let observerFPS: Int
    var renderBackend: String = TimelineRenderPerformanceTuning.timelineRenderBackend.rawValue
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
            "render_backend": .string(context.renderBackend),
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
