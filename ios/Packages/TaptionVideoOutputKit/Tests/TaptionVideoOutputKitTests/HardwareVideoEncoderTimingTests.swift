import AVFoundation
import CoreVideo
import VideoToolbox
import XCTest
@testable import TaptionVideoOutputKit

final class HardwareVideoEncoderTimingTests: XCTestCase {
    func testFractionalRateFormatHintMatchesActualSession() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Requires a physical hardware encoder; simulator rejection is not timing proof.")
        #else
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary
        let encoder = try HardwareVideoEncoder(
            codec: kCMVideoCodecType_HEVC, width: 320, height: 180,
            averageBitRate: 1_000_000, frameRate: 60_000.0 / 1_001,
            profileLevel: kVTProfileLevel_HEVC_Main_AutoLevel as String,
            colorSpace: .bt709, sourceImageBufferAttributes: attributes
        )
        try encoder.prepareFormatHint(width: 320, height: 180, sourceImageBufferAttributes: attributes)
        let hint = try XCTUnwrap(encoder.formatDescription)
        var buffer: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA,
                                          attributes, &buffer), kCVReturnSuccess)
        let pixels = try XCTUnwrap(buffer)
        CVPixelBufferLockBaseAddress(pixels, [])
        memset(CVPixelBufferGetBaseAddress(pixels), 0, CVPixelBufferGetBytesPerRow(pixels) * 180)
        CVPixelBufferUnlockBaseAddress(pixels, [])
        for frame in 0..<120 {
            let pts = CMTime(value: Int64(frame) * 1_001, timescale: 60_000)
            let duration = CMTime(value: 1_001, timescale: 60_000)
            let sample = try encoder.encode(pixelBuffer: pixels, presentationTime: pts, duration: duration)
            XCTAssertEqual(CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(sample), pts), 0)
            XCTAssertEqual(CMTimeCompare(CMSampleBufferGetDuration(sample), duration), 0)
            let actual = try XCTUnwrap(CMSampleBufferGetFormatDescription(sample))
            XCTAssertTrue(CMFormatDescriptionEqual(hint, otherFormatDescription: actual),
                          "Format hint differs from the actual compression session at frame \(frame)")
        }
        try encoder.completeFrames()
        #endif
    }
    /// A failed `VTCompressionSessionCreate` leaves no session; releasing the
    /// half-built encoder must not crash `deinit` (the app maps the throw to
    /// the localized "hardware encoder unavailable" result).
    func testFailedSessionCreationThrowsInsteadOfCrashingInDeinit() {
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary
        XCTAssertThrowsError(try HardwareVideoEncoder(
            codec: 0x7A7A7A7A, width: 320, height: 180,
            averageBitRate: 1_000_000, frameRate: 30,
            profileLevel: kVTProfileLevel_HEVC_Main_AutoLevel as String,
            colorSpace: .bt709, sourceImageBufferAttributes: attributes
        ))
    }
}
