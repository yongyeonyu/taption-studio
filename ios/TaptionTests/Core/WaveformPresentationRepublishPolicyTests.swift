import XCTest
@testable import Taption

/// Pins the waveform presentation publish contract (660):
/// one real change publishes exactly once, and a provably identical restatement
/// publishes zero times. `WaveformPanelView` rebuilds its entire body — clip
/// strip blocks, GPU scene configuration, retained page and the accessibility
/// sentinel — on every publish, so a restatement is pure waste.
final class WaveformPresentationRepublishPolicyTests: XCTestCase {

    private func makeCache(
        peaks: [Float],
        sourceID: String = "unit.mov",
        duration: TimeInterval = 4
    ) -> WaveformLowResolutionCache {
        WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: duration,
            fps: 30,
            sourceID: sourceID,
            maxLevels: 3
        )
    }

    func testSharesStorageProvesIdentityOnlyForOneBuffer() {
        let peaks: [Float] = [0, 0.5, 1, 0.25]
        let alias = peaks
        let copy = peaks.map { $0 }

        XCTAssertTrue(WaveformPresentationRepublishPolicy.sharesStorage(peaks, alias))
        // Equal contents in a different buffer are deliberately "unproven":
        // the policy never pays an O(n) element comparison.
        XCTAssertFalse(WaveformPresentationRepublishPolicy.sharesStorage(peaks, copy))
        XCTAssertTrue(WaveformPresentationRepublishPolicy.sharesStorage([], []))
        XCTAssertFalse(WaveformPresentationRepublishPolicy.sharesStorage(peaks, []))
        XCTAssertFalse(
            WaveformPresentationRepublishPolicy.sharesStorage(peaks, Array(peaks.dropLast()))
        )
    }

    func testIdenticalRestatementIsProvablyIdentical() {
        let peaks: [Float] = [0, 0.5, 1, 0.25, 0.75, 0.1]
        let cache = makeCache(peaks: peaks)
        let loadState = WaveformLoadState.loaded(
            requestID: UUID(),
            peakCount: peaks.count,
            cacheLevelCount: cache.levels.count
        )

        XCTAssertTrue(
            WaveformPresentationRepublishPolicy.isProvablyIdentical(
                currentPeaks: peaks,
                currentCache: cache,
                currentLoadState: loadState,
                nextPeaks: peaks,
                nextCache: cache,
                nextLoadState: loadState
            )
        )
    }

    func testAnyRealChangeFailsClosedIntoAPublish() {
        let peaks: [Float] = [0, 0.5, 1, 0.25, 0.75, 0.1]
        let cache = makeCache(peaks: peaks)
        let requestID = UUID()
        let loadState = WaveformLoadState.loaded(
            requestID: requestID,
            peakCount: peaks.count,
            cacheLevelCount: cache.levels.count
        )

        // Different load state.
        XCTAssertFalse(
            WaveformPresentationRepublishPolicy.isProvablyIdentical(
                currentPeaks: peaks,
                currentCache: cache,
                currentLoadState: loadState,
                nextPeaks: peaks,
                nextCache: cache,
                nextLoadState: .loading(requestID: requestID)
            )
        )
        // Different descriptor (duration moved, same peaks buffer).
        XCTAssertFalse(
            WaveformPresentationRepublishPolicy.isProvablyIdentical(
                currentPeaks: peaks,
                currentCache: cache,
                currentLoadState: loadState,
                nextPeaks: peaks,
                nextCache: cache.updatingDescriptor(duration: 9),
                nextLoadState: loadState
            )
        )
        // Different peak buffer with equal contents still publishes.
        XCTAssertFalse(
            WaveformPresentationRepublishPolicy.isProvablyIdentical(
                currentPeaks: peaks,
                currentCache: cache,
                currentLoadState: loadState,
                nextPeaks: peaks.map { $0 },
                nextCache: cache,
                nextLoadState: loadState
            )
        )
        // Different cache level shape.
        XCTAssertFalse(
            WaveformPresentationRepublishPolicy.isProvablyIdentical(
                currentPeaks: peaks,
                currentCache: cache,
                currentLoadState: loadState,
                nextPeaks: peaks,
                nextCache: .empty,
                nextLoadState: loadState
            )
        )
    }

    @MainActor
    func testStorePublishesOnceForARealChangeAndNeverForARestatement() {
        let store = WaveformPresentationStore(
            state: WaveformPresentationState(peaks: [], cache: .empty, loadState: .idle)
        )
        store.resetPublishLedgerForTesting()

        let peaks: [Float] = [0, 0.5, 1, 0.25, 0.75, 0.1]
        let cache = makeCache(peaks: peaks)
        let loadState = WaveformLoadState.loaded(
            requestID: UUID(),
            peakCount: peaks.count,
            cacheLevelCount: cache.levels.count
        )

        store.replace(peaks: peaks, cache: cache, loadState: loadState)
        XCTAssertEqual(store.publishLedger.publishCount, 1)
        XCTAssertEqual(store.publishLedger.suppressedRepublishCount, 0)
        XCTAssertEqual(store.state.peaks.count, peaks.count)

        // Three restatements of exactly the resident presentation.
        for _ in 0..<3 {
            store.replace(
                peaks: store.state.peaks,
                cache: store.state.cache,
                loadState: store.state.loadState
            )
        }
        XCTAssertEqual(store.publishLedger.publishCount, 1)
        XCTAssertEqual(store.publishLedger.suppressedRepublishCount, 3)

        // A real change still publishes.
        store.replace(peaks: [], cache: .empty, loadState: .empty(requestID: UUID()))
        XCTAssertEqual(store.publishLedger.publishCount, 2)
        XCTAssertTrue(store.state.peaks.isEmpty)
    }

    /// The load-state setter round-trips peaks/cache through the store, so it
    /// must keep the shared buffer and publish exactly once per state move.
    @MainActor
    func testLoadStateOnlyWriteKeepsPeaksBufferAndPublishesOnce() {
        let peaks: [Float] = [0, 0.5, 1, 0.25, 0.75, 0.1]
        let cache = makeCache(peaks: peaks)
        let store = WaveformPresentationStore(
            state: WaveformPresentationState(
                peaks: peaks,
                cache: cache,
                loadState: .loaded(
                    requestID: UUID(),
                    peakCount: peaks.count,
                    cacheLevelCount: cache.levels.count
                )
            )
        )
        store.resetPublishLedgerForTesting()

        store.replace(
            peaks: store.state.peaks,
            cache: store.state.cache,
            loadState: .cancelled(requestID: UUID())
        )

        XCTAssertEqual(store.publishLedger.publishCount, 1)
        XCTAssertEqual(store.state.peaks.count, peaks.count)
        XCTAssertTrue(
            WaveformPresentationRepublishPolicy.sharesStorage(store.state.peaks, peaks),
            "The load-state-only write must not reallocate the peak buffer"
        )
    }
}
