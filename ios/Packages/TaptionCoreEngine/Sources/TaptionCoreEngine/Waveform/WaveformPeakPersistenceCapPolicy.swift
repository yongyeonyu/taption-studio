import Foundation

/// UI-free limits and sizing rules for persisted waveform peaks.
///
/// Logging field construction remains in the app adapter so this engine module
/// never depends on app diagnostics or feature-store types.
public enum WaveformPeakPersistenceCapPolicy {
    /// 2^20 peaks, or four MiB for the UInt32 persistence representation.
    public static let maximumPersistedPeakCount = 1_048_576

    /// Peaks are stored as IEEE-754 bit patterns in a UInt32.
    public static let bytesPerPersistedPeak = MemoryLayout<UInt32>.size

    public static let rejectionEvent = "waveform_peak_persistence_rejected"

    /// Media seconds covered by `peakCount` at a given extraction grid.
    public static func coveredSeconds(
        peakCount: Int = maximumPersistedPeakCount,
        pointsPerSecond: Int
    ) -> Double {
        guard pointsPerSecond > 0 else { return 0 }
        return Double(max(0, peakCount)) / Double(pointsPerSecond)
    }

    /// Worst-case payload bytes for `peakCount`, excluding the small JSON header.
    public static func persistedPeakBytes(peakCount: Int) -> Int {
        max(0, peakCount) * bytesPerPersistedPeak
    }

    public static func exceedsCap(
        peakCount: Int,
        cap: Int = maximumPersistedPeakCount
    ) -> Bool {
        peakCount > cap
    }
}
