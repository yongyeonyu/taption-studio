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

struct MemoryPeakSummary: Equatable, Sendable {
    let sampleCount: Int
    let startRSSBytes: Int
    let peakRSSBytes: Int
    let endRSSBytes: Int
    let minimumAvailableMemoryBytes: Int
    let peakPressureStage: String
}

/// Pure accumulator used by device automation to retain a real peak instead of
/// inferring it from start/end snapshots.
struct MemoryPeakAccumulator: Equatable, Sendable {
    private(set) var sampleCount = 0
    private(set) var startRSSBytes = 0
    private(set) var peakRSSBytes = 0
    private(set) var endRSSBytes = 0
    private(set) var minimumAvailableMemoryBytes = 0
    private(set) var peakPressureStage = "normal"

    mutating func record(_ sample: PlaybackResourceSample) {
        if sampleCount == 0 {
            startRSSBytes = sample.processRSSBytes
            minimumAvailableMemoryBytes = sample.availableMemoryBytes
        } else {
            minimumAvailableMemoryBytes = min(
                minimumAvailableMemoryBytes,
                sample.availableMemoryBytes
            )
        }
        sampleCount += 1
        peakRSSBytes = max(peakRSSBytes, sample.processRSSBytes)
        endRSSBytes = sample.processRSSBytes
        if Self.pressureRank(sample.pressureStage) > Self.pressureRank(peakPressureStage) {
            peakPressureStage = sample.pressureStage
        }
    }

    var summary: MemoryPeakSummary {
        MemoryPeakSummary(
            sampleCount: sampleCount,
            startRSSBytes: startRSSBytes,
            peakRSSBytes: peakRSSBytes,
            endRSSBytes: endRSSBytes,
            minimumAvailableMemoryBytes: minimumAvailableMemoryBytes,
            peakPressureStage: peakPressureStage
        )
    }

    func fields(prefix: String = "memory") -> [String: AutomationLogValue] {
        let megabytes = Double(max(0, peakRSSBytes)) / 1_048_576.0
        return [
            "\(prefix)_sample_count": .int(sampleCount),
            "\(prefix)_rss_start_bytes": .int(startRSSBytes),
            "\(prefix)_rss_peak_bytes": .int(peakRSSBytes),
            "\(prefix)_rss_peak_mb": .double((megabytes * 10).rounded() / 10),
            "\(prefix)_rss_end_bytes": .int(endRSSBytes),
            "\(prefix)_available_min_bytes": .int(minimumAvailableMemoryBytes),
            "\(prefix)_pressure_peak_stage": .string(peakPressureStage)
        ]
    }

    private static func pressureRank(_ stage: String) -> Int {
        switch stage {
        case "critical": return 2
        case "warning": return 1
        default: return 0
        }
    }
}
