import AVFoundation
import CoreGraphics
import TaptionVideoOutputKit
import Testing
@testable import Taption

@Suite(.serialized)
struct SubtitleVideoExportPipelineTests {
    private func buffer(width: Int = 640, height: Int = 360) throws -> CVPixelBuffer {
        var pixels: CVPixelBuffer?
        #expect(CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA,
            SubtitleVideoExportRenderBuffers.pixelBufferAttributes(width: width, height: height) as CFDictionary,
            &pixels) == kCVReturnSuccess)
        return try #require(pixels)
    }
    private func bytes(_ pixels: CVPixelBuffer) throws -> [UInt8] {
        #expect(CVPixelBufferLockBaseAddress(pixels, .readOnly) == kCVReturnSuccess)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        let base = try #require(CVPixelBufferGetBaseAddress(pixels)).assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidth(pixels), stride = CVPixelBufferGetBytesPerRow(pixels)
        return (0..<CVPixelBufferGetHeight(pixels)).flatMap {
            Array(UnsafeBufferPointer(start: base + $0 * stride, count: width * 4))
        }
    }

    @Test func directPixelsMatchLegacyImageBlitAndClearGaps() throws {
        let direct = try buffer(), legacy = try buffer()
        var settings = SubtitleStyleSettings.desktopDefault
        settings.alignment = .left
        settings.textColorHex = "#F051A4"
        for decorated in [false, true] {
            settings.isBackgroundEnabled = decorated
            settings.backgroundOpacityPercent = 45
            settings.isShadowEnabled = decorated
            for text in ["Left L → 자막", "First line\n두 번째 줄"] {
                let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: text)
                let cue = SubtitleVideoExportRenderer.renderedCue(for: segment, settings: settings)
                let image = try SubtitleVideoExportRenderer.makeOverlayImage(cue: cue, width: 640, height: 360, settings: settings)
                #expect(SubtitleVideoExportRenderBuffers.clearPixelBuffer(legacy, image: image))
                #expect(try SubtitleVideoExportRenderer.drawOverlay(into: direct, cue: cue, settings: settings))
                let expected = try bytes(legacy), actual = try bytes(direct)
                #expect(expected.contains(where: { $0 > 0 }))
                #expect(actual == expected)
                #expect(try SubtitleVideoExportRenderer.drawOverlay(into: direct, cue: nil, settings: settings))
                let clear = try bytes(direct)
                #expect(clear.allSatisfy { $0 == 0 })
                #expect(clear != expected) // Negative control: a dropped cue must fail parity.
            }
        }
    }

    @Test func directRasterBenchmarkUsesSameChangingCaptions() throws {
        let settings = SubtitleStyleSettings.desktopDefault
        for width in [1280, 3840] {
            let height = width * 9 / 16
            let direct = try buffer(width: width, height: height), legacy = try buffer(width: width, height: height)
            var timings = [[Double]]()
            for round in 0..<5 {
                var pair = [Double](repeating: 0, count: 2)
                for directFirst in [round % 2 == 0, round % 2 != 0] {
                    let started = ProcessInfo.processInfo.systemUptime
                    for frame in 0..<8 {
                        let cue = SubtitleVideoExportRenderer.renderedCue(for:
                            .init(index: frame, start: 0, end: 1, text: "Caption \(frame) · 자막 출력 비교"), settings: settings)
                        if directFirst {
                            #expect(try SubtitleVideoExportRenderer.drawOverlay(into: direct, cue: cue, settings: settings))
                        } else {
                            let image = try SubtitleVideoExportRenderer.makeOverlayImage(cue: cue,
                                width: width, height: height, settings: settings)
                            #expect(SubtitleVideoExportRenderBuffers.clearPixelBuffer(legacy, image: image))
                        }
                    }
                    pair[directFirst ? 1 : 0] = (ProcessInfo.processInfo.systemUptime - started) * 1_000
                }
                if round > 0 { timings.append(pair) }
            }
            #expect(try bytes(direct) == bytes(legacy))
            print("QEP014A474_RASTER_MS width=\(width) legacy_direct=\(timings)")
        }
    }

    @Test func directPixelCoordinatesAndPremultipliedChannelsHaveIndependentOracle() throws {
        let pixels = try buffer(width: 16, height: 16)
        #expect(SubtitleVideoExportRenderBuffers.drawPixelBuffer(pixels) { context in
            context.setFillColor(CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [1, 0, 0, 0.5])!)
            context.fill(CGRect(x: 0, y: 8, width: 8, height: 8))
        })
        let actual = try bytes(pixels)
        #expect(actual[0] == 0 && actual[1] == 0)
        #expect((127...128).contains(actual[2]) && (127...128).contains(actual[3]))
        #expect(actual[(15 * 16) * 4 + 3] == 0)
        #expect(actual[15 * 4 + 3] == 0)
    }
}
