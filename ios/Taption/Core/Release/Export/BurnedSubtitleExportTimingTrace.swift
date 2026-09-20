import AVFoundation
import Foundation
import OSLog

/// Timing evidence only. Aligned timestamps do not establish content sync.
nonisolated final class BurnedSubtitleExportTimingTrace: @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.taption.studio", category: "ExportTiming")
    struct TimeValue: Encodable {
        let value: Int64
        let timescale: Int32
        let seconds: Double?
        init(_ time: CMTime) {
            value = time.value
            timescale = time.timescale
            seconds = time.isNumeric && time.seconds.isFinite ? time.seconds : nil
        }
    }

    struct Entry: Encodable {
        let stage: String
        let index: Int
        let pts: TimeValue
        let dts: TimeValue
        let duration: TimeValue
        let samples: Int
        let format: UInt32?
        let sampleRate: Double?
        let matchesFormatHint: Bool?
    }

    struct Counts: Encodable {
        var samples = 0
        var invalidPTS = 0
        var nonIncreasingPTS = 0
        var gaps = 0
        var overlaps = 0
        var invalidDurations = 0
        var formatHintMismatches = 0
        var maximumGapSeconds = 0.0
        var firstPTS: Double?
        var lastPTS: Double?
        var lastEnd: Double?
    }

    struct Segment: Encodable {
        let mediaType: String
        let trackID: Int32
        let empty: Bool
        let sourceStart: TimeValue
        let sourceDuration: TimeValue
        let targetStart: TimeValue
        let targetDuration: TimeValue
    }

    let exportID = UUID().uuidString
    private let lock = NSLock()
    private let audioTimePitchAlgorithm: String?
    private let full: Bool
    private let boundaries: [Double]
    private let segments: [Segment]
    private var counters: [String: Counts] = [:]
    private var nextCheckpoint: [String: Double] = [:]
    private var entries: [Entry] = []
    private var lastEntries: [String: Entry] = [:]
    private var omittedEntries = 0
    private var operation = (name: "setup", frame: 0, since: ProcessInfo.processInfo.systemUptime)

    init(tracks: [AVAssetTrack], audioTimePitchAlgorithm: String? = nil, full: Bool = false) {
        self.audioTimePitchAlgorithm = audioTimePitchAlgorithm
        self.full = full
        segments = tracks.flatMap { track in
            track.segments.map { segment in
                Segment(mediaType: track.mediaType.rawValue, trackID: track.trackID,
                        empty: segment.isEmpty,
                        sourceStart: TimeValue(segment.timeMapping.source.start),
                        sourceDuration: TimeValue(segment.timeMapping.source.duration),
                        targetStart: TimeValue(segment.timeMapping.target.start),
                        targetDuration: TimeValue(segment.timeMapping.target.duration))
            }
        }
        boundaries = segments.compactMap { $0.targetStart.seconds }
    }

    static func videoDuration(_ duration: CMTime, fps: Double) -> CMTime {
        if duration.isNumeric, duration > .zero { return duration }
        return FrameTimeQuantizer.frameDuration(fps: fps)
    }

    func record(_ stage: String, sample: CMSampleBuffer,
                duration: CMTime? = nil, formatHint: CMFormatDescription? = nil) {
        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
        let actualDuration = duration ?? CMSampleBufferGetDuration(sample)
        let format = CMSampleBufferGetFormatDescription(sample)
        let asbd = format.flatMap {
            CMFormatDescriptionGetMediaType($0) == kCMMediaType_Audio
                ? CMAudioFormatDescriptionGetStreamBasicDescription($0) : nil
        }
        let rate = asbd?.pointee.mSampleRate
        lock.lock()
        defer { lock.unlock() }
        var count = counters[stage, default: Counts()]
        count.samples += 1
        var anomaly = false
        if !pts.isNumeric || !pts.seconds.isFinite { count.invalidPTS += 1; anomaly = true }
        if !actualDuration.isNumeric || actualDuration <= .zero { count.invalidDurations += 1 }
        if pts.isNumeric, pts.seconds.isFinite {
            let seconds = pts.seconds
            if let previous = count.lastPTS, seconds <= previous {
                count.nonIncreasingPTS += 1
                anomaly = true
            }
            if let previousEnd = count.lastEnd {
                let gap = seconds - previousEnd
                // Accommodate one PCM sample of boundary rounding.
                let tolerance = max(1e-6, rate.map { 1 / max($0, 1) } ?? 1e-6)
                if gap > tolerance { count.gaps += 1; anomaly = true }
                if gap < -tolerance { count.overlaps += 1; anomaly = true }
                count.maximumGapSeconds = max(count.maximumGapSeconds, abs(gap))
            }
            count.firstPTS = count.firstPTS ?? seconds
            count.lastPTS = seconds
            count.lastEnd = actualDuration.isNumeric && actualDuration > .zero
                ? seconds + actualDuration.seconds : nil
        }
        let matches = formatHint.flatMap { hint in
            format.map { CMFormatDescriptionEqual(hint, otherFormatDescription: $0) }
        }
        if matches == false { count.formatHintMismatches += 1; anomaly = true }
        let entry = Entry(stage: stage, index: count.samples, pts: TimeValue(pts),
                          dts: TimeValue(CMSampleBufferGetDecodeTimeStamp(sample)),
                          duration: TimeValue(actualDuration), samples: CMSampleBufferGetNumSamples(sample),
                          format: format.map(CMFormatDescriptionGetMediaSubType),
                          sampleRate: rate.flatMap { $0.isFinite ? $0 : nil }, matchesFormatHint: matches)
        let seconds = pts.isNumeric ? pts.seconds : 0
        let checkpoint = seconds >= nextCheckpoint[stage, default: 0]
        let nearCut = boundaries.contains { abs(seconds - $0) <= 0.05 }
        if full || count.samples <= 3 || checkpoint || nearCut || anomaly {
            if entries.count < (full ? 500_000 : 5_000) { entries.append(entry) }
            else { omittedEntries += 1 }
        }
        if count.samples == 1 || checkpoint || nearCut {
            Self.logger.info("export=\(self.exportID, privacy: .public) stage=\(stage, privacy: .public) sample=\(count.samples) pts=\(seconds) duration=\(actualDuration.seconds) pcm=\(entry.samples) algorithm=\(self.audioTimePitchAlgorithm ?? "passthrough", privacy: .public)")
        }
        if checkpoint { nextCheckpoint[stage] = seconds + 10 }
        lastEntries[stage] = entry
        counters[stage] = count
    }

    func beginOperation(_ name: String, frame: Int) {
        lock.lock()
        operation = (name, frame, ProcessInfo.processInfo.systemUptime)
        lock.unlock()
    }

    /// A blocked synchronous Reader/CI/VT call cannot publish loop progress.
    /// Sample its last operation independently without per-frame file writes.
    func makeStallMonitor() -> DispatchSourceTimer {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 10, repeating: 10)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let operation = self.operation
            let submitted = self.counters["encoder_submit"]?.samples ?? 0
            let encoded = self.counters["encoder_output"]?.samples ?? 0
            let audioPTS = self.counters["writer_audio_append"]?.lastPTS ?? -1
            self.lock.unlock()
            let elapsed = ProcessInfo.processInfo.systemUptime - operation.since
            guard elapsed >= 10 else { return }
            Self.logger.error("export=\(self.exportID, privacy: .public) long_operation=\(operation.name, privacy: .public) video_frames_read=\(operation.frame) seconds=\(elapsed) submitted=\(submitted) encoded=\(encoded) audio_pts=\(audioPTS)")
        }
        timer.resume()
        return timer
    }

    func json() throws -> Data {
        struct Document: Encodable {
            let schema = "AVS920D001.timing.v1"
            let evidence = "timestamps_only_not_content_sync"
            let exportID: String
            let audioTimePitchAlgorithm: String?
            let full: Bool
            let segments: [Segment]
            let counters: [String: Counts]
            let checkpoints: [Entry]
            let lastSamples: [String: Entry]
            let omittedEntries: Int
        }
        lock.lock()
        let document = Document(exportID: exportID, audioTimePitchAlgorithm: audioTimePitchAlgorithm, full: full, segments: segments,
                                counters: counters, checkpoints: entries, lastSamples: lastEntries,
                                omittedEntries: omittedEntries)
        lock.unlock()
        return try JSONEncoder().encode(document)
    }
}
