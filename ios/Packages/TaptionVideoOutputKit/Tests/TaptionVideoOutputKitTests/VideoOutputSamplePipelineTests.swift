import AVFoundation
import XCTest
@testable import TaptionVideoOutputKit

final class VideoOutputSamplePipelineTests: XCTestCase {
    private final class Encoder: @unchecked Sendable {
        var pending: [CMSampleBuffer] = []
        var written: [CMTime] = []
        var flushes = 0
        var ready = true
        var wrongPTS = false
        var appendFails = false
        var peak = 0
        enum Failure: Error { case append }
        func submit(_ pixels: CVPixelBuffer, _ pts: CMTime, _ duration: CMTime) throws {
            var format: CMVideoFormatDescription?
            XCTAssertEqual(CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixels,
                formatDescriptionOut: &format), noErr)
            var timing = CMSampleTimingInfo(duration: duration,
                presentationTimeStamp: wrongPTS ? .zero : pts, decodeTimeStamp: .invalid)
            var sample: CMSampleBuffer?
            XCTAssertEqual(CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pixels,
                formatDescription: try XCTUnwrap(format), sampleTiming: &timing, sampleBufferOut: &sample), noErr)
            pending.append(try XCTUnwrap(sample))
            peak = max(peak, pending.count)
        }
        func pipeline(limit: Int = 2, timeout: Double = 1) -> VideoOutputSamplePipeline {
            .init(maximumQueuedFrames: limit, stallTimeout: timeout, submitFrame: submit,
                nextSample: { [self] in
                    // Require a second submission before the first callback.
                    guard pending.count >= 2 || (flushes > 0 && !pending.isEmpty) else { return nil }
                    return pending.removeFirst()
                }, finishEncoding: { [self] in flushes += 1 }, writerReady: { [self] in ready },
                appendSample: { [self] in
                    if appendFails { throw Failure.append }
                    written.append(CMSampleBufferGetPresentationTimeStamp($0))
                }, checkStatus: {})
        }
    }

    private static func pixels() throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(nil, 16, 16, kCVPixelFormatType_32BGRA, nil, &buffer), kCVReturnSuccess)
        return try XCTUnwrap(buffer)
    }

    func testSparseFramesOverlapAndFlushOnceInTimestampOrder() async throws {
        let encoder = Encoder(), pipeline = encoder.pipeline()
        let buffer = try Self.pixels()
        let frames: [Int64] = [0, 29, 125, 179]
        for frame in frames {
            try await pipeline.waitForCapacity()
            try pipeline.submit(buffer, at: CMTime(value: frame * 1_001, timescale: 60_000),
                duration: CMTime(value: 1_001, timescale: 60_000), completedTimelineFrames: Int(frame + 1))
            try pipeline.drainAvailable()
        }
        XCTAssertLessThan(encoder.written.count, frames.count)
        try await pipeline.finish()
        XCTAssertEqual(encoder.written.map(\.value), frames.map { $0 * 1_001 })
        XCTAssertEqual(encoder.flushes, 1)
        XCTAssertEqual(pipeline.metrics.submittedFrames, 4)
        XCTAssertEqual(pipeline.metrics.writtenFrames, 4)
        XCTAssertEqual(pipeline.metrics.completedTimelineFrames, 180)
        XCTAssertEqual(pipeline.metrics.peakQueuedFrames, 2)
        XCTAssertLessThanOrEqual(encoder.peak, 2)
    }

    func testWrongTimestampAndWriterFailureCannotPublishCompletion() async throws {
        for wrong in [true, false] {
            let encoder = Encoder(); encoder.wrongPTS = wrong; encoder.appendFails = !wrong
            let pipeline = encoder.pipeline()
            try pipeline.submit(Self.pixels(), at: CMTime(value: 7, timescale: 60),
                duration: CMTime(value: 1, timescale: 60), completedTimelineFrames: 8)
            do { try await pipeline.finish(); XCTFail("Corrupt/error output was accepted") }
            catch { }
            XCTAssertEqual(pipeline.metrics.completedTimelineFrames, 0)
            XCTAssertEqual(pipeline.metrics.writtenFrames, 0)
        }
    }

    func testWriterStallIsBoundedAndDoesNotConsumeOutput() async throws {
        let encoder = Encoder(); encoder.ready = false
        let pipeline = encoder.pipeline(timeout: 0)
        try pipeline.submit(Self.pixels(), at: .zero, duration: CMTime(value: 1, timescale: 60), completedTimelineFrames: 1)
        do { try await pipeline.finish(); XCTFail("Unready writer passed") }
        catch VideoOutputSamplePipeline.Failure.stalled { }
        XCTAssertEqual(pipeline.metrics.writtenFrames, 0)
        XCTAssertEqual(encoder.pending.count, 1)
    }

    func testCancelledPipelineDoesNotFlushOrAppend() async throws {
        let encoder = Encoder(); encoder.ready = false
        let pipeline = encoder.pipeline()
        let task = Task {
            try await Task.sleep(nanoseconds: 1_000_000_000)
            try await pipeline.finish()
        }
        task.cancel()
        do { try await task.value; XCTFail("Cancelled work completed") } catch is CancellationError { }
        XCTAssertEqual(encoder.flushes, 0)
        XCTAssertEqual(pipeline.metrics.writtenFrames, 0)
        // Also cancel after entry, while capacity is waiting on writer readiness.
        let waiting = Task {
            try pipeline.submit(Self.pixels(), at: .zero, duration: .zero, completedTimelineFrames: 1)
            try pipeline.submit(Self.pixels(), at: CMTime(value: 1, timescale: 60), duration: .zero, completedTimelineFrames: 2)
            try await pipeline.waitForCapacity()
        }
        try await Task.sleep(nanoseconds: 5_000_000)
        waiting.cancel()
        do { try await waiting.value; XCTFail("Cancelled wait completed") } catch is CancellationError { }
        XCTAssertEqual(pipeline.metrics.writtenFrames, 0)
    }

    func testPixelBudgetBoundsTheNumberOfFrames() {
        XCTAssertEqual(VideoOutputSamplePipeline.frameLimit(width: 1920, height: 1080), 3)
        XCTAssertEqual(VideoOutputSamplePipeline.frameLimit(width: 3840, height: 2160), 2)
        XCTAssertEqual(VideoOutputSamplePipeline.frameLimit(width: 7680, height: 4320), 1)
        XCTAssertEqual(VideoOutputSamplePipeline.frameLimit(width: Int.max, height: Int.max), 1)
    }
}
