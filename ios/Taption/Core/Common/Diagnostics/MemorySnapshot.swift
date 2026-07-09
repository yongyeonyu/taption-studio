import Foundation

/// On-demand process-memory snapshot for the performance loop.
///
/// `PlaybackPerformanceMonitor` only samples memory while playback is running.
/// To measure how "light" the app is at other moments — editor idle, edit-mode
/// entry, before/after an export — this core reuses the proven
/// `PlaybackResourceSampler` (mach `task_info` / `host_statistics64`) and turns a
/// sample into a standardized `memory_snapshot` log field set that can be emitted
/// anywhere via `AutomationLogger` / `logAutomation`.
///
/// The `fields(reason:sample:)` builder is pure (device-free testable); only
/// `capture(reason:)` touches the live process.
enum MemorySnapshot {
    /// The canonical automation event name for a memory snapshot.
    static let eventName = "memory_snapshot"

    private static let bytesPerMB = 1_048_576.0

    /// Builds the standardized log fields for a resource sample plus a `reason`
    /// label (e.g. `"editor_idle"`, `"subtitle_video_export_end"`). Pure.
    static func fields(reason: String, sample: PlaybackResourceSample) -> [String: AutomationLogValue] {
        [
            "reason": .string(reason),
            "process_rss_bytes": .int(sample.processRSSBytes),
            "process_rss_mb": .double(megabytes(sample.processRSSBytes)),
            "process_virtual_bytes": .int(sample.processVirtualBytes),
            "available_memory_bytes": .int(sample.availableMemoryBytes),
            "available_memory_mb": .double(megabytes(sample.availableMemoryBytes)),
            "physical_memory_bytes": .int(sample.memoryBytes),
            "process_resident_ratio": .double(rounded(sample.processResidentRatio)),
            "available_memory_ratio": .double(rounded(sample.availableMemoryRatio)),
            "pressure_stage": .string(sample.pressureStage)
        ]
    }

    /// Samples the live process memory and builds the log fields.
    static func capture(reason: String) -> [String: AutomationLogValue] {
        fields(reason: reason, sample: PlaybackResourceSampler.memoryOnlySample())
    }

    private static func megabytes(_ bytes: Int) -> Double {
        (Double(max(0, bytes)) / bytesPerMB * 10).rounded() / 10
    }

    private static func rounded(_ ratio: Double) -> Double {
        (max(0, min(1, ratio)) * 1000).rounded() / 1000
    }
}
