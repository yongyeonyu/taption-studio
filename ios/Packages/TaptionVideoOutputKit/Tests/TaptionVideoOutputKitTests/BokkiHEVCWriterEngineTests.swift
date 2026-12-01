import AVFoundation
import CoreVideo
import Testing
import VideoToolbox
@testable import TaptionVideoOutputKit

/// CANVENC1201: FINALiER's final HEVC output follows the BOKKI Encoder writer
/// rule copied in `BokkiHEVCWriterEngine`.
struct BokkiHEVCWriterEngineTests {
    @Test func bitrateIsTheBokkiEncoderSizedWriterFormula() {
        // max(2_000_000, Int(Double(width * height) * frameRate * 0.25))
        #expect(BokkiHEVCWriterEngine.targetBitrate(width: 1_920, height: 1_080, frameRate: 30) == 15_552_000)
        #expect(BokkiHEVCWriterEngine.targetBitrate(width: 1_080, height: 1_080, frameRate: 24) == 6_998_400)
        #expect(BokkiHEVCWriterEngine.targetBitrate(width: 320, height: 180, frameRate: 30) == 2_000_000)
        // Out-of-range rates fall back to 30 like BOKKI Encoder.
        #expect(BokkiHEVCWriterEngine.targetBitrate(width: 1_920, height: 1_080, frameRate: .nan) == 15_552_000)
        #expect(BokkiHEVCWriterEngine.maxKeyFrameInterval(frameRate: 29.97) == 30)
        #expect(BokkiHEVCWriterEngine.maxKeyFrameInterval(frameRate: 60) == 60)
    }

    @Test func hevcOutputQualityUsesTheBokkiBitrateAndH264KeepsItsPolicy() {
        let hevc = TaptionVideoOutputQualityResolver.resolve(
            sourceProfiles: [],
            renderWidth: 1_920,
            renderHeight: 1_080,
            fps: 30,
            outputCodecOverride: .hevc
        )
        #expect(hevc.averageBitRate == 15_552_000)

        let h264 = TaptionVideoOutputQualityResolver.resolve(
            sourceProfiles: [],
            renderWidth: 1_920,
            renderHeight: 1_080,
            fps: 30,
            outputCodecOverride: .h264
        )
        let policyBase = HEVCExportBitratePolicy.parameters(
            width: 1_920, height: 1_080, fps: 30, tier: .high, isHDR: false
        ).averageBitRateBitsPerSecond
        #expect(h264.averageBitRate == policyBase)
        #expect(h264.averageBitRate != hevc.averageBitRate)
    }

    @Test func aHigherBitrateSourceStillSetsTheFloor() {
        let source = TaptionVideoOutputSourceProfile(
            codec: "HEVC / H.265", bitrate: 40_000_000,
            colorPrimaries: "BT.709", transferFunction: "BT.709", hdrSummary: "SDR",
            bitDepth: 8, chromaSubsampling: "4:2:0", pixelFormat: "420v",
            resolutionWidth: 1_920, resolutionHeight: 1_080, fps: 30
        )
        let quality = TaptionVideoOutputQualityResolver.resolve(
            sourceProfiles: [source], renderWidth: 1_920, renderHeight: 1_080, fps: 30
        )
        #expect(quality.averageBitRate == 40_000_000)
    }

    /// Encodes 91 frames at 30 fps and reads the sync samples. With the BOKKI
    /// rule every second starts a keyframe; a three-second control session
    /// must give fewer, or this measurement could not fail. Every output sample keeps
    /// its input presentation time and duration (frame boundaries).
    @Test(.enabled(if: !BokkiHEVCWriterEngineTests.isSimulator, "Needs a hardware HEVC encoder"))
    func oneKeyframePerSecondAndFrameBoundariesKept() throws {
        let interval = BokkiHEVCWriterEngine.maxKeyFrameInterval(frameRate: 30)
        let bokki = try Self.encodedSyncFrames(maxKeyFrameInterval: interval)
        #expect(bokki.readback == 30)
        #expect(bokki.syncFrames.first == 0)
        let gaps = zip(bokki.syncFrames, bokki.syncFrames.dropFirst()).map { $1 - $0 }
        #expect(gaps.allSatisfy { $0 <= 30 }, "sync frames \(bokki.syncFrames)")
        #expect(bokki.syncFrames.count >= 4, "sync frames \(bokki.syncFrames)")
        #expect(bokki.boundariesKept)

        // Negative control: a three-second interval on the same content must
        // give fewer keyframes, or the sync-sample reading measures nothing.
        // (With no interval at all the macOS encoder already happens to key
        // about once a second, so an unset session cannot serve as control.)
        let control = try Self.encodedSyncFrames(maxKeyFrameInterval: 90)
        #expect(control.readback == 90)
        #expect(
            control.syncFrames.count < bokki.syncFrames.count,
            "control \(control.syncFrames) bokki \(bokki.syncFrames)"
        )
    }

    static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    private static func encodedSyncFrames(
        maxKeyFrameInterval: Int?
    ) throws -> (syncFrames: [Int], readback: Int?, boundariesKept: Bool) {
        let width = 320, height = 180, frameCount = 91
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary
        let encoder = try HardwareVideoEncoder(
            codec: kCMVideoCodecType_HEVC, width: width, height: height,
            averageBitRate: 1_000_000, frameRate: 30,
            profileLevel: kVTProfileLevel_HEVC_Main_AutoLevel as String,
            colorSpace: .bt709, sourceImageBufferAttributes: attributes,
            maxKeyFrameInterval: maxKeyFrameInterval
        )
        var buffer: CVPixelBuffer?
        guard CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes, &buffer)
                == kCVReturnSuccess, let pixels = buffer else {
            throw CocoaError(.featureUnsupported)
        }
        var syncFrames: [Int] = []
        var boundariesKept = true
        for frame in 0..<frameCount {
            // A slowly moving bar so the encoder sees real content.
            CVPixelBufferLockBaseAddress(pixels, [])
            let base = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
            let rowBytes = CVPixelBufferGetBytesPerRow(pixels)
            for row in 0..<height {
                for column in 0..<width {
                    let value: UInt8 = abs(column - frame * 3 % width) < 12 ? 255 : 40
                    let pixel = base + row * rowBytes + column * 4
                    pixel[0] = value; pixel[1] = value; pixel[2] = value; pixel[3] = 255
                }
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            let pts = CMTime(value: Int64(frame), timescale: 30)
            let duration = CMTime(value: 1, timescale: 30)
            let sample = try encoder.encode(pixelBuffer: pixels, presentationTime: pts, duration: duration)
            if CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(sample), pts) != 0
                || CMTimeCompare(CMSampleBufferGetDuration(sample), duration) != 0 {
                boundariesKept = false
            }
            let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[CFString: Any]]
            let notSync = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false
            if !notSync { syncFrames.append(frame) }
        }
        try encoder.completeFrames()
        return (syncFrames, encoder.maxKeyFrameIntervalReadback, boundariesKept)
    }
}
