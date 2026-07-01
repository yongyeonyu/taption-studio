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

    @Test func pressureStageMatchesDesktopLikeThresholds() {
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 5_000_000_000,
                availableMemoryRatio: 0.50,
                processResidentRatio: 0.20
            ) == "normal"
        )
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 2_000_000_000,
                availableMemoryRatio: 0.18,
                processResidentRatio: 0.20
            ) == "warning"
        )
        #expect(
            PlaybackResourceSample.pressureStage(
                availableMemoryBytes: 1_000_000_000,
                availableMemoryRatio: 0.08,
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
}
