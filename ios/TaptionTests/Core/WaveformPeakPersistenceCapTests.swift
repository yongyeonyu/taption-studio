import Foundation
import Testing
@testable import Taption

/// Waveform peak persistence cap.
///
/// Device evidence (01.06.34 / build 666 logs): a 28-minute source produced
/// 162,487 peaks and the 30-minute bench source produced 173,280 peaks, both far
/// above the old 96,000 bound, so `WaveformPeakDiskCache.store` refused them with
/// a bare `return nil`. The device log shows the consequence directly — five
/// consecutive `waveform_loaded cache_hit=false cache_source=extracted
/// peak_count=173280` entries at 7.2 s, 14.4 s, 10.0 s, 10.1 s and 11.0 s.
///
/// These tests pin both directions: payloads a real long source produces are
/// persisted and restored byte-exact, and a payload above the new cap is refused
/// *and* logged. Reverting the cap to `WaveformPeaks.maxDisplayPoints` fails the
/// round-trip tests.
@Suite(.serialized)
struct WaveformPeakPersistenceCapTests {

    // MARK: - Fixtures

    /// Deterministic peaks inside the codec's `[0, 1]` clamp so a round trip is
    /// bit-exact rather than approximately equal.
    private func peaks(_ count: Int) -> [Float] {
        (0..<count).map { Float(($0 % 977)) / 1000.0 }
    }

    private func uniqueKey(_ label: String) -> String {
        "waveform_persistence_cap_test|\(label)|\(UUID().uuidString)"
    }

    private func removeCachedFile(for key: String) {
        guard let url = WaveformPeakDiskCache.files.fileURL(for: key) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - The cap in media terms

    @Test func persistedCapCoversLongFormMediaAtEveryExtractionGrid() {
        let cap = WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount

        // The owner's 1,692 s source and the 1,805 s bench source, both observed
        // on device, must now fit.
        #expect(cap > 162_487)
        #expect(cap > 173_280)

        // 96 / 72 / 48 points-per-second are the only extraction grids
        // (`DeviceResourceManager.waveformExtractionPointsPerSecond`).
        #expect(WaveformPeakPersistenceCapPolicy.coveredSeconds(pointsPerSecond: 96) >= 3 * 3_600)
        #expect(WaveformPeakPersistenceCapPolicy.coveredSeconds(pointsPerSecond: 72) >= 4 * 3_600)
        #expect(WaveformPeakPersistenceCapPolicy.coveredSeconds(pointsPerSecond: 48) >= 6 * 3_600)

        // Still bounded: a corrupt or fabricated header cannot allocate freely.
        #expect(WaveformPeakPersistenceCapPolicy.exceedsCap(peakCount: cap + 1))
        #expect(WaveformPeakPersistenceCapPolicy.exceedsCap(peakCount: cap) == false)
    }

    @Test func persistedPeakCostsFourBytesAndFitsTheExistingDiskBudget() {
        #expect(WaveformPeakPersistenceCapPolicy.bytesPerPersistedPeak == 4)

        let cap = WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount
        let worstCasePayloadBytes = WaveformPeakPersistenceCapPolicy.persistedPeakBytes(peakCount: cap)
        #expect(worstCasePayloadBytes == 4_194_304)

        // The peak cache's existing LRU budget (24 files / 96 MiB) already sizes
        // exactly to the new per-file cap, so no quota change was required.
        #expect(WaveformPeakDiskCache.files.maximumStoredFiles == 24)
        #expect(WaveformPeakDiskCache.files.maximumStoredBytes == 96 * 1024 * 1024)
        #expect(
            worstCasePayloadBytes * WaveformPeakDiskCache.files.maximumStoredFiles
                <= WaveformPeakDiskCache.files.maximumStoredBytes
        )
    }

    @Test func encodedPayloadScalesAtFourBytesPerPeakPlusASmallHeader() {
        let schema = "taption.waveform.peak_cache.test"
        let key = "timeline_pts_v2|file|/Documents/source.mp4|1483920312|1769040000"

        var overheads: [Int] = []
        for count in [96_000, 162_487, 345_600] {
            let payload = WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: peaks(count), duration: Double(count) / 96.0),
                key: key,
                schema: schema,
                maximumPeakCount: WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount
            )
            let bytes = try! #require(payload).count
            let overhead = bytes - count * 4
            // magic (9) + header length (4) + a short JSON header.
            #expect(overhead >= 13)
            #expect(overhead <= 1_024)
            overheads.append(overhead)
        }
        // Overhead is header-only: it does not grow with the peak count.
        #expect(abs(overheads[2] - overheads[0]) <= 32)
    }

    // MARK: - Round trip above the old cap

    @Test func diskCacheRoundTripsTheOwnerSourceTheOldCapRefused() {
        let key = uniqueKey("owner_28min")
        defer { removeCachedFile(for: key) }

        let original = WaveformPeakResult(waveform: peaks(162_487), duration: 1_692.6166666666666)
        WaveformPeakDiskCache.store(original, for: key)

        let restored = WaveformPeakDiskCache.load(for: key)
        #expect(restored?.waveform.count == 162_487)
        #expect(restored?.duration == original.duration)
        #expect(restored?.waveform == original.waveform)
    }

    @Test func diskCacheRoundTripsOneHourOfPeaks() {
        let key = uniqueKey("one_hour")
        defer { removeCachedFile(for: key) }

        let original = WaveformPeakResult(waveform: peaks(345_600), duration: 3_600)
        WaveformPeakDiskCache.store(original, for: key)

        let restored = WaveformPeakDiskCache.load(for: key)
        #expect(restored?.waveform.count == 345_600)
        #expect(restored?.duration == 3_600)
        #expect(restored?.waveform == original.waveform)
    }

    @Test func diskCacheCompressesNewPayloadAndMigratesValidatedLegacyPayload() throws {
        let key = uniqueKey("gzip_migration")
        defer { removeCachedFile(for: key) }
        let original = WaveformPeakResult(
            waveform: peaks(2_000),
            duration: 20
        )

        WaveformPeakDiskCache.store(original, for: key)
        let url = try #require(WaveformPeakDiskCache.files.fileURL(for: key))
        let compressed = try Data(contentsOf: url)
        #expect(TaptionGzip.compatibleStorageFormat(of: compressed) == .versioned)
        let storedPayload = try #require(
            try WaveformPeakDiskCache.files.payload(
                for: key,
                maximumExpandedByteCount: WaveformPeakDiskCache.files.maximumStoredBytes
            )
        )

        try storedPayload.data.write(to: url, options: .atomic)
        #expect(
            TaptionGzip.compatibleStorageFormat(of: try Data(contentsOf: url))
                == .raw
        )
        #expect(WaveformPeakDiskCache.load(for: key) == original)
        #expect(
            TaptionGzip.compatibleStorageFormat(of: try Data(contentsOf: url))
                == .versioned
        )
    }

    // MARK: - Refusal is loud

    @Test func diskCacheRefusesAndLogsPayloadsAboveTheCap() throws {
        let key = uniqueKey("above_cap")
        defer { removeCachedFile(for: key) }

        let cap = WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount
        let logURL = AutomationLogger.shared.logURL
        AutomationLogger.shared.flush()
        let bytesBefore = (try? Data(contentsOf: logURL))?.count ?? 0

        WaveformPeakDiskCache.store(
            WaveformPeakResult(waveform: peaks(cap + 1), duration: 20_000),
            for: key
        )

        // Nothing durable was written.
        #expect(WaveformPeakDiskCache.load(for: key) == nil)
        if let url = WaveformPeakDiskCache.files.fileURL(for: key) {
            #expect(FileManager.default.fileExists(atPath: url.path) == false)
        }

        // And the refusal is visible in the device log instead of silent.
        AutomationLogger.shared.flush()
        let after = (try? Data(contentsOf: logURL)) ?? Data()
        let appended = String(
            data: after.suffix(max(0, after.count - bytesBefore)),
            encoding: .utf8
        ) ?? ""
        #expect(appended.contains(WaveformPeakPersistenceCapPolicy.rejectionEvent))
        #expect(appended.contains("\"peak_count\":\(cap + 1)"))
        #expect(appended.contains("waveform_peak_disk_cache"))
    }

    @Test func rejectionFieldsNameTheCapAndTheCost() {
        let fields = WaveformPeakPersistenceCapPolicy.rejectionFields(
            cache: "waveform_peak_disk_cache",
            peakCount: 2_000_000,
            duration: 20_833
        )
        #expect(fields["peak_count"] == .int(2_000_000))
        #expect(fields["peak_count_cap"] == .int(1_048_576))
        #expect(fields["would_be_bytes"] == .int(8_000_000))
        #expect(fields["status"] == .string("rejected"))
        #expect(fields["reason"] == .string("peak_count_above_cap"))
    }

    // MARK: - Both persistence layers share one bound

    @Test func projectBundleAssetSharesTheSamePersistenceCap() {
        #expect(
            AISSProjectWaveformPeakAssetStore.maximumPeakCount
                == WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount
        )
        #expect(
            AISSProjectSourceWaveformPeakAssetStore.maximumPeakCount
                == WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount
        )
    }
}
