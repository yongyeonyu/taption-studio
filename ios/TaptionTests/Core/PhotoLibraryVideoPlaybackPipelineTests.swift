import AVFoundation
import Photos
import Testing
import UIKit
@testable import Taption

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

    @Test func photoLibraryIdentifierCandidatesNormalizeProjectURLForms() {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
            ?? identifier

        #expect(PhotoLibraryVideoPlaybackPipeline.candidateLocalIdentifiers(from: identifier) == [identifier])
        #expect(PhotoLibraryVideoPlaybackPipeline.candidateLocalIdentifiers(from: encodedIdentifier).contains(identifier))
        #expect(PhotoLibraryVideoPlaybackPipeline.candidateLocalIdentifiers(from: "ph://\(identifier)").contains(identifier))
        #expect(PhotoLibraryVideoPlaybackPipeline.candidateLocalIdentifiers(from: "ph://\(encodedIdentifier)").contains(identifier))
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
            preferredForwardBufferDuration: 0.45,
            deferredMetadataLoadDelayNanoseconds: 80_000_000,
            deferredWaveformLoadDelayNanoseconds: 260_000_000,
            waveformExtractionPointsPerSecond: 96,
            waveformExtractionFrameStride: 1
        )

        #expect(PhotoLibraryVideoPlaybackPipeline.preferredDeliveryMode(profile: phoneProfile) == .fastFormat)
        #expect(PhotoLibraryVideoPlaybackPipeline.preferredDeliveryMode(profile: mediumPadProfile) == .fastFormat)
        #expect(PhotoLibraryVideoPlaybackPipeline.preferredDeliveryMode(profile: highPadProfile) == .automatic)
    }

    @Test func resolvedPlaybackAssetCacheReusesThenExpiresExactAsset() {
        var uptime: TimeInterval = 10
        let cache = PhotoLibraryVideoPlaybackAssetMemoryCache(
            countLimit: 2,
            maximumEntryAge: 5,
            uptime: { uptime }
        )
        let avAsset = AVMutableComposition()
        let playbackAsset = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "  photo-id  ",
            displayName: "Example.mov",
            asset: avAsset
        )

        cache.insert(playbackAsset)
        #expect(cache.value(for: "photo-id")?.asset === avAsset)

        uptime = 15
        #expect(cache.value(for: " photo-id ")?.displayName == "Example.mov")

        uptime = 15.001
        #expect(cache.value(for: "photo-id") == nil)
    }

    @Test func resolvedPlaybackAssetCacheRejectsEmptyIdentifiersAndCanPurge() {
        let cache = PhotoLibraryVideoPlaybackAssetMemoryCache()
        let playbackAsset = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: " ",
            displayName: "Example.mov",
            asset: AVMutableComposition()
        )

        cache.insert(playbackAsset)
        #expect(cache.value(for: " ") == nil)

        let retained = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "photo-id",
            displayName: "Retained.mov",
            asset: AVMutableComposition()
        )
        cache.insert(retained)
        #expect(cache.value(for: "photo-id") != nil)
        cache.removeAll()
        #expect(cache.value(for: "photo-id") == nil)
    }
}
