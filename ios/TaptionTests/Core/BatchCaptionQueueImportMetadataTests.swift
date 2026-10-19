import AVFoundation
import Foundation
import Testing
@testable import Taption

struct BatchCaptionQueueImportMetadataTests {
    @Test func fastMetadataPreservesExactSourceTiming() async {
        let expected = Self.metadata
        let result = await BatchCaptionQueueImportMetadata.load(from: Self.asset,
            timeoutNanoseconds: 1_000_000_000, read: { _ in expected })
        #expect(result?.metadata.duration == expected.metadata.duration)
        #expect(result?.metadata.fps == expected.metadata.fps)
        #expect(result?.metadata.resolution == expected.metadata.resolution)
        #expect(result?.hasVideoTrack == true)
    }

    @Test func unresolvedMetadataStaysUnresolved() async {
        let result = await BatchCaptionQueueImportMetadata.load(from: Self.asset,
            timeoutNanoseconds: 1_000_000_000, read: { _ in nil })
        #expect(result == nil)
    }

    @Test(.tags(.timingSensitive)) func timeoutCancelsPendingMetadataRead() async {
        let probe = Probe()
        let started = ContinuousClock.now
        let result = await BatchCaptionQueueImportMetadata.load(from: Self.asset,
            timeoutNanoseconds: 20_000_000, read: { _ in
                await probe.markStarted()
                do { try await Task.sleep(nanoseconds: 2_000_000_000); return Self.metadata }
                catch { await probe.markCancelled(); return nil }
            })
        #expect(result == nil)
        #expect(await probe.cancelled)
        #expect(ContinuousClock.now - started < .seconds(1))
    }

    @Test func callerCancellationCancelsPendingMetadataRead() async {
        let probe = Probe()
        let task = Task {
            await BatchCaptionQueueImportMetadata.load(from: Self.asset,
                timeoutNanoseconds: 5_000_000_000, read: { _ in
                    await probe.markStarted()
                    do { try await Task.sleep(nanoseconds: 5_000_000_000); return Self.metadata }
                    catch { await probe.markCancelled(); return nil }
                })
        }
        await probe.waitUntilStarted()
        task.cancel()
        let result = await task.value
        #expect(result == nil)
        #expect(await probe.cancelled)
    }

    private static var asset: AVURLAsset {
        AVURLAsset(url: URL(fileURLWithPath: "/tmp/queue-import-metadata.mp4"))
    }

    private static var metadata: VideoFileCoreMetadataLoadResult {
        .init(metadata: .init(duration: 3.003, fps: 30_000.0 / 1_001.0,
            resolution: .init(width: 1280, height: 720), details: .empty, sourceTimecode: nil),
            hasVideoTrack: true, timings: [])
    }

    private actor Probe {
        var cancelled = false
        private var started = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func markStarted() {
            started = true
            for waiter in waiters { waiter.resume() }
            waiters.removeAll()
        }

        func waitUntilStarted() async {
            if started { return }
            await withCheckedContinuation { waiters.append($0) }
        }

        func markCancelled() { cancelled = true }
    }
}
