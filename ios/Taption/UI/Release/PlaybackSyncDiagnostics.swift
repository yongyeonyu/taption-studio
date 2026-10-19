import Foundation

/// Counters and frame-interval samples the playback sync paths accumulate for
/// automation logs. Plain value state: none of it is published to views, so
/// grouping it changes no observation or log field name.
struct PlaybackSyncDiagnostics {
    var activeSubtitleProjectionReuseCount = 0
    var activeSubtitleSyncDiagnosticTotalCount = 0
    var activeSubtitleSyncDiagnosticFullPayloadCount = 0
    var activeSubtitleSyncDiagnosticCompactPayloadCount = 0
    var activeSubtitleBoundaryCrossingCount = 0
    var boundarySnapshotHitCount = 0
    var boundarySnapshotMissCount = 0
    var boundarySnapshotBoundaryCount = 0
    var boundarySnapshotLookupMSMax = 0.0
    var deferredTimelineCacheInvalidationCount = 0
    var deferredPlayheadSnapCandidateRefreshCount = 0
    var frameIntervalSamplesMS: [Double] = []
    var frameIntervalSampleWriteIndex = 0
    var lastFrameIntervalSampleUptime: TimeInterval?
    var latestDroppedVideoFrames = 0
    var hasLatestDroppedVideoFrames = false
    var positionPublishCount = 0
    var positionPublishSkipCount = 0
    var positionPublishCoalescedCount = 0
    var boundaryPositionPublishCoalescedCount = 0
    var boundaryPositionPublishAttemptCount = 0
    var boundaryPositionPublishSuppressedCount = 0
    var boundaryPositionPublishWindowHitCount = 0
    var boundaryPositionPublishSentCount = 0
    var visualActiveSubtitlePublishCount = 0
    var localizedBoundaryVisualTransactionCount = 0
    var visualActiveSubtitleRootPublishCount = 0
    var visualActiveSubtitleRootPublishSuppressedCount = 0
    var visualActiveSubtitleBusPublishCount = 0
    var boundaryVideoStatePublishCount = 0
    var boundaryVideoStatePublishElidedCount = 0
    var localizedBoundarySegmentCountMax = 0
    var deferredSelectedSubtitleChangeCount = 0
    var selectedSubtitlePublishCount = 0

    static let frameIntervalSampleLimit = 240

    /// Keeps the newest `frameIntervalSampleLimit` samples as a ring buffer.
    mutating func appendFrameIntervalSample(_ elapsedMS: Double) {
        if frameIntervalSamplesMS.count < Self.frameIntervalSampleLimit {
            frameIntervalSamplesMS.append(elapsedMS)
        } else {
            frameIntervalSamplesMS[frameIntervalSampleWriteIndex] = elapsedMS
            frameIntervalSampleWriteIndex =
                (frameIntervalSampleWriteIndex + 1) % Self.frameIntervalSampleLimit
        }
    }

    /// Drops the samples and the previous sample time so the next window starts
    /// clean. The dropped-frame reading is reset separately by its reader.
    mutating func clearFrameIntervalSamples() {
        frameIntervalSamplesMS.removeAll(keepingCapacity: true)
        frameIntervalSampleWriteIndex = 0
        lastFrameIntervalSampleUptime = nil
    }

    func frameIntervalP95Milliseconds() -> Double {
        let samples = frameIntervalSamplesMS.filter { $0.isFinite && $0 >= 0 }
        guard !samples.isEmpty else { return 0 }
        let ordered = samples.sorted()
        let index = max(0, min(ordered.count - 1, Int(ceil(Double(ordered.count) * 0.95)) - 1))
        return (ordered[index] * 100).rounded() / 100
    }

    func frameIntervalMaxMilliseconds() -> Double {
        let samples = frameIntervalSamplesMS.filter { $0.isFinite && $0 >= 0 }
        guard let maxValue = samples.max() else { return 0 }
        return (maxValue * 100).rounded() / 100
    }
}
