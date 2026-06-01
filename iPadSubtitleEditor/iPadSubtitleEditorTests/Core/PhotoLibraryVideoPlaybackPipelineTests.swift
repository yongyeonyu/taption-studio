import Photos
import Testing
import UIKit
@testable import iPadSubtitleEditor

struct PhotoLibraryVideoPlaybackPipelineTests {
    @Test func missingIdentifierFailsBeforePhotoLibraryLookup() async {
        await expectMissingIdentifier(nil)
        await expectMissingIdentifier("")
    }

    private func expectMissingIdentifier(_ localIdentifier: String?) async {
        do {
            _ = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: localIdentifier)
            Issue.record("Expected missing Photos identifier to fail before playback pipeline load.")
        } catch let error as PhotoLibraryVideoPlaybackPipelineError {
            #expect(error == .missingIdentifier)
            #expect(error.localizedDescription == "Photos video identifier is unavailable.")
        } catch {
            Issue.record("Unexpected error: \(error.localizedDescription)")
        }
    }

    @Test func phoneAndNonHighProfilesPreferFastPhotoDelivery() {
        let phoneProfile = DeviceResourceProfile(
            idiom: .phone,
            systemVersion: "18.0",
            physicalMemoryBytes: 3_000_000_000,
            processorCount: 6,
            activeProcessorCount: 4,
            lowPowerModeEnabled: false,
            thermalState: .nominal,
            performanceTier: .medium,
            preferredPreviewMaximumResolution: .zero,
            preferredWaveformResolution: .standard,
            preferredForwardBufferDuration: 0.35,
            deferredMetadataLoadDelayNanoseconds: 120_000_000,
            deferredWaveformLoadDelayNanoseconds: 420_000_000,
            waveformExtractionPointsPerSecond: 72,
            waveformExtractionFrameStride: 2
        )
        let mediumPadProfile = DeviceResourceProfile(
            idiom: .pad,
            systemVersion: "18.0",
            physicalMemoryBytes: 5_000_000_000,
            processorCount: 8,
            activeProcessorCount: 4,
            lowPowerModeEnabled: false,
            thermalState: .nominal,
            performanceTier: .medium,
            preferredPreviewMaximumResolution: .zero,
            preferredWaveformResolution: .standard,
            preferredForwardBufferDuration: 0.35,
            deferredMetadataLoadDelayNanoseconds: 120_000_000,
            deferredWaveformLoadDelayNanoseconds: 420_000_000,
            waveformExtractionPointsPerSecond: 72,
            waveformExtractionFrameStride: 2
        )
        let highPadProfile = DeviceResourceProfile(
            idiom: .pad,
            systemVersion: "18.0",
            physicalMemoryBytes: 12_000_000_000,
            processorCount: 10,
            activeProcessorCount: 8,
            lowPowerModeEnabled: false,
            thermalState: .nominal,
            performanceTier: .high,
            preferredPreviewMaximumResolution: .zero,
            preferredWaveformResolution: .high,
            preferredForwardBufferDuration: 0.25,
            deferredMetadataLoadDelayNanoseconds: 80_000_000,
            deferredWaveformLoadDelayNanoseconds: 260_000_000,
            waveformExtractionPointsPerSecond: 96,
            waveformExtractionFrameStride: 1
        )

        #expect(PhotoLibraryVideoPlaybackPipeline.preferredDeliveryMode(profile: phoneProfile) == .fastFormat)
        #expect(PhotoLibraryVideoPlaybackPipeline.preferredDeliveryMode(profile: mediumPadProfile) == .fastFormat)
        #expect(PhotoLibraryVideoPlaybackPipeline.preferredDeliveryMode(profile: highPadProfile) == .automatic)
    }
}
