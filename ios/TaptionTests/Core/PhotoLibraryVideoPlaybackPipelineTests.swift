import AVFoundation
import Photos
import Testing
import UIKit
@testable import Taption

struct PhotoLibraryVideoPlaybackPipelineTests {
    private actor InvocationCounter {
        private var count = 0

        func increment() {
            count += 1
        }

        func value() -> Int {
            count
        }
    }

    private enum CoordinatorTestError: Error {
        case failed
    }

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

    @Test func resolvedPlaybackAssetCacheRejectsOversizeAndAppliesLiveZeroByteCap() {
        var byteLimit = 200_000
        let cache = PhotoLibraryVideoPlaybackAssetMemoryCache(
            byteLimitProvider: { byteLimit }
        )
        let playbackAsset = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "photo-id",
            displayName: "Example.mov",
            asset: AVMutableComposition()
        )

        cache.insert(playbackAsset)
        #expect(cache.value(for: "photo-id") == nil)

        byteLimit = 300_000
        cache.insert(playbackAsset)
        #expect(cache.value(for: "photo-id") != nil)

        byteLimit = 0
        cache.applyAdaptiveCacheBudget(.none)
        #expect(cache.value(for: "photo-id") == nil)
    }

    @Test @MainActor
    func simultaneousPlaybackAssetLoadsShareOneProducer() async throws {
        let coordinator = PhotoLibraryVideoPlaybackAssetLoadCoordinator()
        let invocations = InvocationCounter()

        async let first = coordinatedLoad(
            coordinator: coordinator,
            localIdentifier: "photo-id"
        ) {
            await invocations.increment()
            try await Task.sleep(nanoseconds: 50_000_000)
            return makePreparedAsset(displayName: "First.mov")
        }
        async let second = coordinatedLoad(
            coordinator: coordinator,
            localIdentifier: " photo-id "
        ) {
            await invocations.increment()
            try await Task.sleep(nanoseconds: 50_000_000)
            return makePreparedAsset(displayName: "Second.mov")
        }
        let (firstResult, secondResult) = try await (first, second)
        let invocationCount = await invocations.value()

        #expect(invocationCount == 1)
        #expect(
            [firstResult.reusedInFlight, secondResult.reusedInFlight]
                .filter { $0 }
                .count == 1
        )
        let reusedTheSameAsset =
            firstResult.prepared.value.asset === secondResult.prepared.value.asset
        let reusedTheSameName =
            firstResult.prepared.value.displayName == secondResult.prepared.value.displayName
        #expect(reusedTheSameAsset)
        #expect(reusedTheSameName)
    }

    @Test @MainActor
    func failedPlaybackAssetProducerDoesNotPoisonNextLoad() async throws {
        let coordinator = PhotoLibraryVideoPlaybackAssetLoadCoordinator()
        let invocations = InvocationCounter()

        do {
            _ = try await coordinatedLoad(
                coordinator: coordinator,
                localIdentifier: "photo-id"
            ) {
                await invocations.increment()
                throw CoordinatorTestError.failed
            }
            Issue.record("Expected the first coordinated load to fail.")
        } catch CoordinatorTestError.failed {
            // Expected.
        }

        let recovered = try await coordinatedLoad(
            coordinator: coordinator,
            localIdentifier: "photo-id"
        ) {
            await invocations.increment()
            return makePreparedAsset(displayName: "Recovered.mov")
        }
        let invocationCount = await invocations.value()

        #expect(invocationCount == 2)
        #expect(!recovered.reusedInFlight)
        let recoveredDisplayName = recovered.prepared.value.displayName
        #expect(recoveredDisplayName == "Recovered.mov")
    }

    @MainActor
    private func coordinatedLoad(
        coordinator: PhotoLibraryVideoPlaybackAssetLoadCoordinator,
        localIdentifier: String,
        operation: @escaping @MainActor @Sendable () async throws
            -> PhotoLibraryVideoPlaybackPreparedAsset
    ) async throws -> PhotoLibraryVideoPlaybackCoordinatedLoad {
        if let prepared = try await coordinator
            .preparedAssetIfInFlightOrClaimProducer(
                localIdentifier: localIdentifier
            ) {
            return PhotoLibraryVideoPlaybackCoordinatedLoad(
                prepared: prepared,
                reusedInFlight: true
            )
        }

        do {
            let prepared = try await operation()
            coordinator.finish(
                localIdentifier: localIdentifier,
                result: .success(prepared)
            )
            return PhotoLibraryVideoPlaybackCoordinatedLoad(
                prepared: prepared,
                reusedInFlight: false
            )
        } catch {
            coordinator.finish(
                localIdentifier: localIdentifier,
                result: .failure(error)
            )
            throw error
        }
    }

    private func makePreparedAsset(
        displayName: String
    ) -> PhotoLibraryVideoPlaybackPreparedAsset {
        PhotoLibraryVideoPlaybackPreparedAsset(
            value: PhotoLibraryVideoPlaybackAsset(
                localIdentifier: "photo-id",
                displayName: displayName,
                asset: AVMutableComposition()
            ),
            resourceLookupElapsedMilliseconds: 1,
            assetPrepareElapsedMilliseconds: 2,
            preferredDeliveryModeRaw: PHVideoRequestOptionsDeliveryMode.automatic.rawValue
        )
    }
}
