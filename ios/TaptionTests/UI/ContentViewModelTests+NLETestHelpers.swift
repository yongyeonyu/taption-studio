import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

func hasNonnegativeOperationElapsed(_ fields: [String: AutomationLogValue]) -> Bool {
    hasNonnegativeIntegerField("operation_elapsed_ms", in: fields)
}

func makeNLESaveClip(
    id: String,
    order: Int,
    sourcePath: String,
    timelineTrackID: String = "video_track_0",
    timelineTrackOrder: Int = 0,
    startFrame: Int,
    endFrame: Int,
    sourceStartFrame: Int,
    sourceEndFrame: Int,
    sourceMediaFrameCount: Int,
    fps: Double = 30,
    sourceInstanceID: String? = nil,
    isDeleted: Bool = false
) -> AISSProjectMappedClip {
    let timelineFPS = 30.0
    let sourceFrameCount = max(1, sourceEndFrame - sourceStartFrame)
    return AISSProjectMappedClip(
        id: id,
        timelineTrackID: timelineTrackID,
        timelineTrackType: "video",
        timelineTrackOrder: timelineTrackOrder,
        order: order,
        kind: .video,
        sourceURL: URL(fileURLWithPath: sourcePath),
        displayName: URL(fileURLWithPath: sourcePath).lastPathComponent,
        timelineStartFrame: startFrame,
        timelineEndFrame: endFrame,
        timelineStart: FrameClockSync.time(for: startFrame, fps: timelineFPS),
        timelineEnd: FrameClockSync.time(for: endFrame, fps: timelineFPS),
        sourceFrameCount: sourceFrameCount,
        sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
        sourceStartFrame: sourceStartFrame,
        sourceEndFrame: sourceEndFrame,
        sourceMediaFrameCount: sourceMediaFrameCount,
        sourceMediaDuration: FrameClockSync.time(for: sourceMediaFrameCount, fps: fps),
        fps: fps,
        sourceSize: CGSize(width: 1920, height: 1080),
        sourceInstanceID: sourceInstanceID,
        isDeleted: isDeleted
    )
}

func makeNLEPhotoClip(
    id: String,
    order: Int,
    identifier: String,
    startFrame: Int,
    endFrame: Int,
    sourceStartFrame: Int = 0,
    sourceEndFrame: Int = 30,
    sourceMediaFrameCount: Int = 30,
    fps: Double = 30
) -> AISSProjectMappedClip {
    let timelineFPS = 30.0
    let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? identifier
    let sourceURL = URL(string: "ph://\(encodedIdentifier)")!
    let sourceFrameCount = max(1, sourceEndFrame - sourceStartFrame)
    return AISSProjectMappedClip(
        id: id,
        timelineTrackID: "video_track_0",
        timelineTrackType: "video",
        timelineTrackOrder: 0,
        order: order,
        kind: .video,
        sourceURL: sourceURL,
        displayName: "\(identifier).mov",
        timelineStartFrame: startFrame,
        timelineEndFrame: endFrame,
        timelineStart: FrameClockSync.time(for: startFrame, fps: timelineFPS),
        timelineEnd: FrameClockSync.time(for: endFrame, fps: timelineFPS),
        sourceFrameCount: sourceFrameCount,
        sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
        sourceStartFrame: sourceStartFrame,
        sourceEndFrame: sourceEndFrame,
        sourceMediaFrameCount: sourceMediaFrameCount,
        sourceMediaDuration: FrameClockSync.time(for: sourceMediaFrameCount, fps: fps),
        fps: fps,
        sourceSize: CGSize(width: 1920, height: 1080)
    )
}

func hasNonnegativeIntegerField(
    _ key: String,
    in fields: [String: AutomationLogValue]
) -> Bool {
    guard case .int(let elapsedMS)? = fields[key] else {
        return false
    }
    return elapsedMS >= 0
}

@MainActor
func appendNLEMetadataClip(
    to model: ContentViewModel,
    sourceName: String,
    sourceURL: URL? = nil,
    runtimeAsset: AVAsset? = nil,
    duration: TimeInterval,
    fps: Double,
    resolution: CGSize
) {
    let requestID = UUID()
    model.metadataRequestID = requestID
    model.beginPendingNLETimelineMediaOpen(
        requestID: requestID,
        source: .file(sourceURL ?? URL(fileURLWithPath: "/tmp/\(sourceName)")),
        sourceName: sourceName,
        runtimeAsset: runtimeAsset
    )
    model.applyVideoMetadata(
        VideoFileMetadata(
            duration: duration,
            fps: fps,
            resolution: resolution,
            details: .empty,
            sourceTimecode: nil
        ),
        sourceName: sourceName
    )
}

let automationEventPollIntervalNanoseconds: UInt64 = 25_000_000

/// Converts a policy deadline into an attempt budget for `waitForAutomationEvent`.
/// Waits that gate on a shipping policy must be sized from that policy's constants
/// rather than a hand-copied number, so raising a grace period cannot silently
/// leave the wait expiring before the behaviour it asserts can happen.
func automationEventAttempts(coveringNanoseconds deadlineNanoseconds: UInt64) -> Int {
    let polls = (deadlineNanoseconds + automationEventPollIntervalNanoseconds - 1)
        / automationEventPollIntervalNanoseconds
    // Half a second of slack for scheduling and logging past the deadline itself.
    return Int(polls) + 20
}

func waitForAutomationEvent(
    _ recorder: AutomationEventRecorder,
    named eventName: String,
    attempts: Int = 80
) async -> Bool {
    await waitForAutomationEvent(
        recorder,
        matching: { event, _ in event == eventName },
        attempts: attempts
    )
}

func waitForAutomationEvent(
    _ recorder: AutomationEventRecorder,
    matching predicate: @escaping (String, [String: AutomationLogValue]) -> Bool,
    attempts: Int = 80
) async -> Bool {
    for _ in 0..<attempts {
        if recorder.events.contains(where: { event, fields in
            predicate(event, fields)
        }) {
            return true
        }
        try? await Task.sleep(nanoseconds: automationEventPollIntervalNanoseconds)
    }
    return false
}

actor BurnedExportProgressRecorder {
    private var samples: [Double] = []

    func append(_ sample: Double) {
        samples.append(sample)
    }

    func hasSamples() -> Bool {
        !samples.isEmpty
    }
}

func temporaryNLEVideoURL(filename: String) -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("ContentViewModelNLEMultisourceTests", isDirectory: true)
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
        .appendingPathComponent(filename)
}

func makeTinyNLEVideo(
    at url: URL,
    width: Int = 160,
    height: Int = 90,
    frameRate: Int32 = 30,
    frameCount: Int
) async throws {
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try? FileManager.default.removeItem(at: url)

    let videoWriter = try TinyVideoFixtureWriter(
        outputURL: url,
        width: width,
        height: height
    )

    #expect(videoWriter.canAddInput)
    videoWriter.addInput()
    #expect(videoWriter.startWriting())
    videoWriter.startSession()

    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        let queue = DispatchQueue(label: "ContentViewModelNLEMultisourceTests.writer")
        videoWriter.requestMediaDataWhenReady(on: queue) {
            guard !videoWriter.hasFinished else { return }

            while videoWriter.canAppendMoreFrames(until: frameCount) {
                do {
                    let currentFrame = videoWriter.currentFrame
                    let pixelBuffer = try makeNLEPixelBuffer(width: width, height: height, frame: currentFrame)
                    try videoWriter.append(
                        pixelBuffer,
                        frame: currentFrame,
                        frameRate: frameRate,
                        appendFailure: ContentViewModelNLEVideoError.appendFailed
                    )
                    videoWriter.advanceFrame()
                } catch {
                    videoWriter.markDidFinish()
                    videoWriter.markAsFinished()
                    videoWriter.cancelWriting()
                    continuation.resume(throwing: error)
                    return
                }
            }

            guard videoWriter.hasWrittenAllFrames(frameCount) else { return }
            videoWriter.markDidFinish()
            videoWriter.markAsFinished()
            videoWriter.finishWriting {
                if videoWriter.status == .completed {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: videoWriter.error ?? ContentViewModelNLEVideoError.finishFailed)
                }
            }
        }
    }
}

func makeNLEPixelBuffer(width: Int, height: Int, frame: Int) throws -> CVPixelBuffer {
    var pixelBuffer: CVPixelBuffer?
    let status = CVPixelBufferCreate(
        kCFAllocatorDefault,
        width,
        height,
        kCVPixelFormatType_32BGRA,
        [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ] as CFDictionary,
        &pixelBuffer
    )
    guard status == kCVReturnSuccess, let pixelBuffer else {
        throw ContentViewModelNLEVideoError.pixelBufferFailed
    }

    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
    guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
        throw ContentViewModelNLEVideoError.pixelBufferFailed
    }
    let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
    let byteCount = bytesPerRow * height
    memset(baseAddress, Int32((frame * 23) % 255), byteCount)
    return pixelBuffer
}

enum ContentViewModelNLEVideoError: Error {
    case appendFailed
    case finishFailed
    case pixelBufferFailed
}
