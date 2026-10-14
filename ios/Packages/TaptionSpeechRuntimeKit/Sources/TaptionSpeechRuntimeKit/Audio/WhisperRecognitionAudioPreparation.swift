@preconcurrency import AVFoundation
import Foundation

public struct WhisperRecognitionAudioPreparationProgress: Equatable, Sendable {
    public enum Stage: String, Sendable {
        case extracting, measuring, processing
    }
    public let stage: Stage
    public let fraction: Double?
    public let attempt: Int

    public init(stage: Stage, fraction: Double?, attempt: Int = 1) {
        self.stage = stage
        self.fraction = fraction
        self.attempt = attempt
    }
}

public struct WhisperRecognitionAudioPreparationMetrics: Equatable, Sendable {
    public let extractionSeconds: TimeInterval
    public let measurementSeconds: TimeInterval
    public let processingSeconds: TimeInterval
    public let reusedDecodedMeasurements: Bool
}

/// One extraction attempt owns this reporter. Publish only measured percent
/// changes, so a long source cannot enqueue one UI task for every audio packet.
final class WhisperRecognitionAudioPreparationReporter {
    typealias Progress = WhisperRecognitionAudioPreparationProgress
    let receive: (@Sendable (Progress) -> Void)?
    let attempt: Int
    private var stage: Progress.Stage?
    private var startedAt = ProcessInfo.processInfo.systemUptime
    private var elapsed: [Progress.Stage: TimeInterval] = [:]
    private var lastPercent: Int?

    init(attempt: Int, receive: (@Sendable (Progress) -> Void)?) {
        self.attempt = attempt
        self.receive = receive
    }

    func begin(_ next: Progress.Stage) {
        finish()
        stage = next
        startedAt = ProcessInfo.processInfo.systemUptime
        lastPercent = nil
        receive?(.init(stage: next, fraction: nil, attempt: attempt))
    }

    func advance(completed: Double, total: Double) {
        guard let stage, total.isFinite, total > 0, completed.isFinite else { return }
        let percent = Int((min(1, max(0, completed / total)) * 100).rounded(.down))
        guard percent != lastPercent else { return }
        lastPercent = percent
        receive?(.init(stage: stage, fraction: Double(percent) / 100, attempt: attempt))
    }

    func finish() {
        guard let stage else { return }
        elapsed[stage, default: 0] += max(0, ProcessInfo.processInfo.systemUptime - startedAt)
        self.stage = nil
    }

    func metrics(reusedMeasurements: Bool) -> WhisperRecognitionAudioPreparationMetrics {
        finish()
        return .init(extractionSeconds: elapsed[.extracting, default: 0],
                     measurementSeconds: elapsed[.measuring, default: 0],
                     processingSeconds: elapsed[.processing, default: 0],
                     reusedDecodedMeasurements: reusedMeasurements)
    }
}

/// Measure the exact signed 16-bit PCM handed to the writer. Unusual buffers,
/// trim attachments, timestamp gaps or writer frame-count changes fall back to
/// measuring the completed file; they must never change the gain calculation.
struct WhisperRecognitionDecodedPCMMeasurement {
    private var sumSquares = 0.0
    private var peak = 0.0
    private var sampleCount = 0
    private var valid = true
    private var nextTime: Double?

    mutating func append(_ sample: CMSampleBuffer) {
        guard valid else { return }
        guard let description = CMSampleBufferGetFormatDescription(sample),
              let pointer = CMAudioFormatDescriptionGetStreamBasicDescription(description),
              let data = CMSampleBufferGetDataBuffer(sample) else { valid = false; return }
        let format = pointer.pointee
        let count = CMSampleBufferGetNumSamples(sample)
        let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        guard format.mFormatID == kAudioFormatLinearPCM,
              format.mSampleRate == 16_000, format.mChannelsPerFrame == 1,
              format.mBitsPerChannel == 16, format.mBytesPerFrame == 2,
              format.mFormatFlags & kAudioFormatFlagIsSignedInteger != 0,
              format.mFormatFlags & (kAudioFormatFlagIsFloat | kAudioFormatFlagIsBigEndian) == 0,
              count > 0, count <= Int.max / 2, time.isFinite,
              abs(time - (nextTime ?? 0)) < 0.5 / 16_000,
              CMGetAttachment(sample, key: kCMSampleBufferAttachmentKey_TrimDurationAtStart,
                              attachmentModeOut: nil) == nil,
              CMGetAttachment(sample, key: kCMSampleBufferAttachmentKey_TrimDurationAtEnd,
                              attachmentModeOut: nil) == nil else { valid = false; return }
        var length = 0, total = 0
        var bytes: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(data, atOffset: 0, lengthAtOffsetOut: &length,
                                         totalLengthOut: &total, dataPointerOut: &bytes) == kCMBlockBufferNoErr,
              length == count * 2, total == length, let bytes else { valid = false; return }
        let raw = UnsafeRawPointer(bytes)
        for index in 0..<count {
            let integer = raw.loadUnaligned(fromByteOffset: index * 2, as: Int16.self)
            let value = Double(Int16(littleEndian: integer)) / 32_768
            sumSquares += value * value
            peak = max(peak, abs(value))
        }
        sampleCount += count
        nextTime = time + Double(count) / 16_000
    }

    func validatedMetrics(at url: URL) -> WhisperRecognitionSampleMetrics? {
        guard valid, sampleCount > 0,
              let file = try? AVAudioFile(forReading: url),
              file.length == sampleCount,
              file.fileFormat.sampleRate == 16_000, file.fileFormat.channelCount == 1,
              file.fileFormat.commonFormat == .pcmFormatInt16 else { return nil }
        return .init(rms: sqrt(sumSquares / Double(sampleCount)), peak: peak, sampleCount: sampleCount)
    }
}
