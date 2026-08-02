import Foundation
import TaptionCoreEngine

/// The one bound that decides how long a source may be before its peaks stop
/// being persistable.
///
/// Every waveform cache used to bound its payload by
/// `WaveformPeaks.maxDisplayPoints` (96,000). That constant sizes the *display*
/// downsample, not a file, so using it as a persistence bound silently turned
/// into a media-length limit: at the 96 points/second extraction grid it refuses
/// anything longer than 16m40s. A 28-minute source (162,487 peaks) and the
/// 30-minute bench source (173,280 peaks, observed on device) were therefore
/// never written to `TaptionWaveformPeakCache`, so every reopen re-decoded for
/// 7-14 s while the rejection produced no log line at all.
///
/// The persistence bound is now stated in its own terms:
/// - a peak costs exactly `bytesPerPersistedPeak` (4) bytes in the shared
///   `TPWFPEAK2` framing, so `maximumPersistedPeakCount` is a 4.0 MiB file cap;
/// - `maximumPersistedPeakCount` covers 3h02m at the fastest (96 pps) grid,
///   4h03m at 72 pps and 6h04m at 48 pps — every realistic single-source edit —
///   while still refusing a corrupt or fabricated header instead of letting it
///   allocate without bound;
/// - the disk cache's own 96 MiB total budget already fits its 24-entry LRU at
///   this per-file cap (24 x 4.0 MiB = 96.0 MiB), so no quota needed widening.
///
/// The project-bundled asset store (`AISSProjectWaveformPeakAssetStore`) uses the
/// same number, so both persistence layers share one worst-case file size.
nonisolated enum WaveformPeakPersistenceCapPolicy {
    /// 2^20 peaks. See the type comment for the length/byte derivation.
    static let maximumPersistedPeakCount = TaptionCoreEngine.WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount

    /// Peaks are stored as IEEE-754 bit patterns in a `UInt32`.
    static let bytesPerPersistedPeak = TaptionCoreEngine.WaveformPeakPersistenceCapPolicy.bytesPerPersistedPeak

    /// Emitted whenever a persistence layer refuses a payload. The silent
    /// `return nil` is what kept the 96,000 bound alive unnoticed.
    static let rejectionEvent = TaptionCoreEngine.WaveformPeakPersistenceCapPolicy.rejectionEvent

    /// Media seconds covered by `peakCount` at a given extraction grid.
    static func coveredSeconds(
        peakCount: Int = maximumPersistedPeakCount,
        pointsPerSecond: Int
    ) -> Double {
        TaptionCoreEngine.WaveformPeakPersistenceCapPolicy.coveredSeconds(
            peakCount: peakCount,
            pointsPerSecond: pointsPerSecond
        )
    }

    /// Worst-case payload bytes for `peakCount`, excluding the small JSON header.
    static func persistedPeakBytes(peakCount: Int) -> Int {
        TaptionCoreEngine.WaveformPeakPersistenceCapPolicy.persistedPeakBytes(
            peakCount: peakCount
        )
    }

    static func exceedsCap(peakCount: Int, cap: Int = maximumPersistedPeakCount) -> Bool {
        TaptionCoreEngine.WaveformPeakPersistenceCapPolicy.exceedsCap(
            peakCount: peakCount,
            cap: cap
        )
    }

    /// Diagnostic fields for a refused payload. Callers log these instead of
    /// dropping the payload silently, so a future length regression is visible in
    /// the device log the same day it happens.
    static func rejectionFields(
        cache: String,
        peakCount: Int,
        duration: TimeInterval,
        cap: Int = maximumPersistedPeakCount,
        reason: String = "peak_count_above_cap"
    ) -> [String: AutomationLogValue] {
        [
            "cache": .string(cache),
            "peak_count": .int(peakCount),
            "peak_count_cap": .int(cap),
            "duration": .double(duration.isFinite ? duration : 0),
            "would_be_bytes": .int(persistedPeakBytes(peakCount: peakCount)),
            "reason": .string(reason),
            "status": .string("rejected")
        ]
    }
}
