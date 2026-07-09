import Foundation
import Testing
@testable import Taption

struct MemorySnapshotTests {
    private func value(_ fields: [String: AutomationLogValue], _ key: String) -> AutomationLogValue? {
        fields[key]
    }

    @Test func fieldsExposeMemoryBytesAndDerivedMegabytes() {
        let sample = PlaybackResourceSample(
            memoryBytes: 8_589_934_592,          // 8 GiB physical
            availableMemoryBytes: 4_294_967_296, // 4 GiB available
            processRSSBytes: 524_288_000,        // 500 MB resident
            processVirtualBytes: 1_073_741_824,
            processCPUPercent: 0
        )
        let fields = MemorySnapshot.fields(reason: "editor_idle", sample: sample)

        #expect(value(fields, "reason") == .string("editor_idle"))
        #expect(value(fields, "process_rss_bytes") == .int(524_288_000))
        #expect(value(fields, "process_rss_mb") == .double(500.0))
        #expect(value(fields, "available_memory_mb") == .double(4096.0))
        #expect(value(fields, "physical_memory_bytes") == .int(8_589_934_592))
    }

    @Test func fieldsCarryPressureStageMatchingTheSample() {
        let sample = PlaybackResourceSample(
            memoryBytes: 8_589_934_592,
            availableMemoryBytes: 4_294_967_296,
            processRSSBytes: 524_288_000,
            processVirtualBytes: 1_073_741_824,
            processCPUPercent: 0
        )
        let fields = MemorySnapshot.fields(reason: "editor_idle", sample: sample)
        #expect(value(fields, "pressure_stage") == .string(sample.pressureStage))
        #expect(value(fields, "pressure_stage") == .string("normal"))
    }

    @Test func criticalPressureIsReportedWhenResidentDominates() {
        // ~90% resident of physical + little available → critical.
        let sample = PlaybackResourceSample(
            memoryBytes: 4_294_967_296,          // 4 GiB physical
            availableMemoryBytes: 268_435_456,   // 256 MB available
            processRSSBytes: 3_865_470_566,      // ~90% resident
            processVirtualBytes: 5_000_000_000,
            processCPUPercent: 0
        )
        let fields = MemorySnapshot.fields(reason: "subtitle_video_export_end", sample: sample)
        #expect(value(fields, "pressure_stage") == .string("critical"))
        #expect(value(fields, "reason") == .string("subtitle_video_export_end"))
    }

    @Test func negativeOrZeroBytesClampToZeroMegabytes() {
        let sample = PlaybackResourceSample(
            memoryBytes: 0,
            availableMemoryBytes: 0,
            processRSSBytes: 0,
            processVirtualBytes: 0,
            processCPUPercent: 0
        )
        let fields = MemorySnapshot.fields(reason: "startup", sample: sample)
        #expect(value(fields, "process_rss_mb") == .double(0.0))
        #expect(value(fields, "available_memory_ratio") == .double(0.0))
    }

    @Test func captureProducesTheStandardFieldKeys() {
        // Live capture: values are environment-dependent, but the field set and
        // reason must be stable.
        let fields = MemorySnapshot.capture(reason: "unit_probe")
        #expect(value(fields, "reason") == .string("unit_probe"))
        for key in ["process_rss_bytes", "process_rss_mb", "available_memory_bytes", "pressure_stage"] {
            #expect(fields[key] != nil)
        }
    }
}
