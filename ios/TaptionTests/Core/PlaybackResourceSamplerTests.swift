import Testing
@testable import Taption

struct PlaybackResourceSamplerTests {
    @Test func resourceSampleUsesNonNegativeRuntimeValues() {
        let sample = PlaybackResourceSampler.sample()

        #expect(sample.memoryBytes >= 0)
        #expect(sample.availableMemoryBytes >= 0)
        #expect(sample.processRSSBytes >= 0)
        #expect(sample.processVirtualBytes >= 0)
        #expect(sample.processCPUPercent >= 0)
        #expect(sample.availableMemoryRatio >= 0)
        #expect(sample.availableMemoryRatio <= 1)
        #expect(["normal", "warning", "critical"].contains(sample.pressureStage))
    }

    @Test func memoryOnlySampleSkipsThreadCPUScanForStartupCriticalPaths() {
        let sample = PlaybackResourceSampler.memoryOnlySample()

        #expect(sample.memoryBytes >= 0)
        #expect(sample.availableMemoryBytes >= 0)
        #expect(sample.processRSSBytes >= 0)
        #expect(sample.processVirtualBytes >= 0)
        #expect(sample.processCPUPercent == 0)
        #expect(["normal", "warning", "critical"].contains(sample.pressureStage))
    }

    @Test func pressureStageUsesIOSHeadroomInsteadOfDesktopAbsoluteThresholds() {
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 5_000_000_000,
                availableMemoryRatio: 0.50,
                processResidentRatio: 0.20
            ) == "normal"
        )
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 450_000_000,
                availableMemoryRatio: 0.06,
                processResidentRatio: 0.20
            ) == "warning"
        )
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 220_000_000,
                availableMemoryRatio: 0.025,
                processResidentRatio: 0.20
            ) == "critical"
        )
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 5_000_000_000,
                availableMemoryRatio: 0.50,
                processResidentRatio: 0.80
            ) == "critical"
        )
    }

    @Test func loggedIPadHeadroomDoesNotSelfTriggerCacheShedding() {
        // TaptionLogs-20260726-213121: the app RSS was only ~340 MB on an
        // 8 GB iPad while 1.63 GB remained available. This is usable iOS
        // headroom, not a reason for the app to enter its purge/rebuild loop.
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 1_631_657_984,
                availableMemoryRatio: 0.207,
                processResidentRatio: 0.0431
            ) == "normal"
        )
    }

    @Test func unavailableHostMemoryMeasurementDoesNotInventCriticalPressure() {
        // `host_statistics64` may fail transiently and returns zero through the
        // sampler's fail-closed byte API. A missing periodic measurement must
        // not purge caches; kernel pressure and UIKit warnings remain the
        // authoritative escalation sources.
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 0,
                availableMemoryRatio: 0,
                processResidentRatio: 0.0431
            ) == "normal"
        )
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 0,
                availableMemoryRatio: 0,
                processResidentRatio: 0.50
            ) == "critical"
        )
    }
}
