import AVFoundation
import Foundation

/// One serial producer with bounded hardware work in flight. Submitted pixels
/// stay immutable until their matching sample has been accepted by the writer.
public nonisolated final class VideoOutputSamplePipeline: @unchecked Sendable {
    public struct Metrics: Sendable {
        public var submittedFrames = 0
        public var writtenFrames = 0
        public var peakQueuedFrames = 0
        public var completedTimelineFrames = 0
        public var submitSeconds = 0.0
        public var muxSeconds = 0.0
        public var encoderWaitSeconds = 0.0
        public var writerWaitSeconds = 0.0
        public var finishSeconds = 0.0
    }

    public enum Failure: Error { case stalled, unexpectedSample, writer(String) }

    /// Keep at most 64 MiB of input pixels in flight, with a single-frame floor
    /// for larger canvases. The encoder's internal allocations are additional.
    public static func frameLimit(width: Int, height: Int) -> Int {
        let bytes = Double(max(1, width)) * Double(max(1, height)) * 4
        return max(1, min(3, Int(min(3, (64 * 1_024 * 1_024) / bytes))))
    }

    private struct Pending {
        let pixels: CVPixelBuffer
        let time: CMTime
        let completedFrames: Int
    }
    private var pending: [Pending] = []
    public private(set) var metrics = Metrics()
    private let limit: Int
    private let stallTimeout: TimeInterval
    private let submitFrame: (CVPixelBuffer, CMTime, CMTime) throws -> Void
    private let nextSample: () throws -> CMSampleBuffer?
    private let finishEncoding: () throws -> Void
    private let writerReady: () -> Bool
    private let appendSample: (CMSampleBuffer) throws -> Void
    private let checkStatus: () throws -> Void

    public init(maximumQueuedFrames: Int, stallTimeout: TimeInterval = 60,
                submitFrame: @escaping (CVPixelBuffer, CMTime, CMTime) throws -> Void,
                nextSample: @escaping () throws -> CMSampleBuffer?,
                finishEncoding: @escaping () throws -> Void,
                writerReady: @escaping () -> Bool,
                appendSample: @escaping (CMSampleBuffer) throws -> Void,
                checkStatus: @escaping () throws -> Void) {
        limit = max(1, maximumQueuedFrames)
        self.stallTimeout = max(0, stallTimeout)
        self.submitFrame = submitFrame
        self.nextSample = nextSample
        self.finishEncoding = finishEncoding
        self.writerReady = writerReady
        self.appendSample = appendSample
        self.checkStatus = checkStatus
    }

    public convenience init(encoder: HardwareVideoEncoder, input: AVAssetWriterInput,
                            writer: AVAssetWriter, maximumQueuedFrames: Int) {
        self.init(maximumQueuedFrames: maximumQueuedFrames,
            submitFrame: { try encoder.submit(pixelBuffer: $0, presentationTime: $1, duration: $2) },
            nextSample: { try encoder.takeNextEncodedSampleIfAvailable() },
            finishEncoding: { try encoder.completeFrames() },
            writerReady: { input.isReadyForMoreMediaData },
            appendSample: { sample in
                guard input.append(sample) else {
                    throw Failure.writer(writer.error?.localizedDescription ?? "Frame append failed.")
                }
            }, checkStatus: {
                guard writer.status == .writing else {
                    throw Failure.writer(writer.error?.localizedDescription ?? "Video writer stopped.")
                }
            })
    }

    /// Call before allocating the next buffer, so preparation is bounded too.
    public func waitForCapacity() async throws {
        try drainAvailable()
        try await waitWhile { self.pending.count >= self.limit }
    }

    public func submit(_ pixels: CVPixelBuffer, at time: CMTime, duration: CMTime,
                       completedTimelineFrames: Int) throws {
        try Task.checkCancellation()
        try checkStatus()
        guard pending.count < limit else { throw Failure.stalled }
        let started = ProcessInfo.processInfo.systemUptime
        try submitFrame(pixels, time, duration)
        pending.append(.init(pixels: pixels, time: time, completedFrames: completedTimelineFrames))
        metrics.submitSeconds += ProcessInfo.processInfo.systemUptime - started
        metrics.submittedFrames += 1
        metrics.peakQueuedFrames = max(metrics.peakQueuedFrames, pending.count)
    }

    public func drainAvailable() throws {
        try Task.checkCancellation()
        try checkStatus()
        while !pending.isEmpty, writerReady(), let sample = try nextSample() {
            // Alpha output disables frame reordering. Do not mux a changed PTS
            // or publish progress for a different frame after a callback error.
            guard CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(sample), pending[0].time) == 0 else {
                throw Failure.unexpectedSample
            }
            let started = ProcessInfo.processInfo.systemUptime
            try appendSample(sample)
            let completed = pending.removeFirst()
            metrics.muxSeconds += ProcessInfo.processInfo.systemUptime - started
            metrics.writtenFrames += 1
            metrics.completedTimelineFrames = max(metrics.completedTimelineFrames, completed.completedFrames)
            try Task.checkCancellation()
            try checkStatus()
        }
    }

    public func finish() async throws {
        try Task.checkCancellation()
        let started = ProcessInfo.processInfo.systemUptime
        try finishEncoding()
        try drainAvailable()
        try await waitWhile { !self.pending.isEmpty }
        metrics.finishSeconds += ProcessInfo.processInfo.systemUptime - started
    }

    private func waitWhile(_ blocked: () -> Bool) async throws {
        var lastProgress = ProcessInfo.processInfo.systemUptime
        while blocked() {
            try Task.checkCancellation()
            try checkStatus()
            let before = pending.count
            try drainAvailable()
            if !blocked() { return }
            let now = ProcessInfo.processInfo.systemUptime
            if pending.count < before { lastProgress = now }
            guard now - lastProgress < stallTimeout else { throw Failure.stalled }
            let waitingForWriter = !writerReady()
            try await Task.sleep(nanoseconds: 100_000)
            let elapsed = ProcessInfo.processInfo.systemUptime - now
            if waitingForWriter { metrics.writerWaitSeconds += elapsed }
            else { metrics.encoderWaitSeconds += elapsed }
        }
    }
}
