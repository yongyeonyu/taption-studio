import CoreGraphics
import CoreVideo
import FinalierDecorKit
import Foundation
import TaptionVideoOutputKit
import Testing
@testable import Taption

/// DECVID1214: the transparent subtitle video draws the decoration under the
/// subtitles. Its frame loop appends a frame only when what it shows changes,
/// so the decoration must be part of that "what it shows" and of the frames
/// the loop stops at.
@MainActor
struct DecorTransparentVideoTests {
    private func item(_ id: String, _ range: Range<Int>, animation: DecorAnimation = .none) -> DecorItem {
        DecorItem(
            id: id, startFrame: range.lowerBound, endFrameExclusive: range.upperBound,
            animation: animation,
            content: .text(DecorTextSticker(text: "와!", fontSize: 400, fill: .solid("#FF0000")))
        ).normalized()
    }

    private func overlay(_ items: [DecorItem]) throws -> DecorExportOverlay {
        try #require(DecorExportOverlay(
            document: DecorDocument(items: items), fps: 30, renderSize: CGSize(width: 320, height: 180)))
    }

    /// The loop as the renderer runs it: evaluate a frame, append when the
    /// content signature changes, jump to the next frame. No subtitles here,
    /// so the subtitle schedule alone would jump straight to the end.
    private func appendedFrames(_ overlay: DecorExportOverlay?, totalFrames: Int) -> [Int: String] {
        let subtitleSchedule = SubtitleVideoExportEvaluationSchedule(
            boundaries: [], totalFrames: totalFrames, animates: false)
        var appended: [Int: String] = [:]
        var last: String?
        var frame = 0
        while frame < totalFrames {
            let signature = SubtitleVideoExportDecorSchedule.contentSignature(
                cueSignature: "", decorKey: overlay?.appearanceKey(atFrame: frame) ?? "")
            if last != signature {
                appended[frame] = signature
                last = signature
            }
            frame = SubtitleVideoExportDecorSchedule.nextFrame(
                after: frame,
                subtitleNextFrame: subtitleSchedule.nextFrame(after: frame, hasVisibleCue: false),
                decorOverlay: overlay)
        }
        return appended
    }

    @Test func aStickerAloneAppendsFramesWhereItAppearsAndDisappears() throws {
        let frames = appendedFrames(try overlay([item("a", 10..<40)]), totalFrames: 100)
        #expect(frames.keys.sorted() == [0, 10, 40])
        #expect(frames[0] == "")
        #expect(frames[10]?.contains("a") == true)
        #expect(frames[40] == "")
    }

    @Test func withoutDecorationTheScheduleIsUnchanged() {
        let schedule = SubtitleVideoExportEvaluationSchedule(boundaries: [30, 60], totalFrames: 100, animates: false)
        for frame in [0, 29, 30, 59, 60, 99] {
            let subtitleNext = schedule.nextFrame(after: frame, hasVisibleCue: true)
            #expect(SubtitleVideoExportDecorSchedule.nextFrame(
                after: frame, subtitleNextFrame: subtitleNext, decorOverlay: nil) == subtitleNext)
        }
        #expect(SubtitleVideoExportDecorSchedule.contentSignature(cueSignature: "cue", decorKey: "") == "cue")
        #expect(SubtitleVideoExportDecorSchedule.contentSignature(cueSignature: "cue", decorKey: "a") != "cue")
    }

    @Test func aMovingStickerIsEvaluatedEveryFrameAndAStillOneIsNot() throws {
        let looping = try overlay([item("a", 0..<30, animation: DecorAnimation(loop: .float))])
        #expect(looping.nextChangeFrame(after: 5) == 6)
        #expect(appendedFrames(looping, totalFrames: 40).count >= 30)

        let still = try overlay([item("a", 0..<30)])
        #expect(still.nextChangeFrame(after: 5) == 30)
        #expect(appendedFrames(still, totalFrames: 40).keys.sorted() == [0, 30])
    }

    @Test func anExitAnimationStartsBeingEvaluatedWhenItBegins() throws {
        let exit = DecorAnimation(exit: .fade, exitFrames: 6)
        let sticker = item("a", 0..<60, animation: exit)
        let overlay = try overlay([sticker])
        let exitStart = try #require((0..<60).first { !DecorExportOverlay.isStill(sticker, atFrame: $0, fps: 30) && $0 > 20 })
        // Resting frames jump straight to the frame the exit starts moving.
        #expect(overlay.nextChangeFrame(after: 20) == exitStart)
        #expect(overlay.nextChangeFrame(after: exitStart) == exitStart + 1)
    }

    @Test func theDecorationIsDrawnUprightUnderTheSubtitles() throws {
        // An image whose top row is opaque and the rest clear.
        let size = 8
        let source = try #require(CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        source.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        source.fill(CGRect(x: 0, y: size - 1, width: size, height: 1)) // unflipped: top row
        let image = try #require(source.makeImage())

        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, size, size, kCVPixelFormatType_32BGRA, nil, &buffer)
        let pixelBuffer = try #require(buffer)
        #expect(SubtitleVideoExportRenderBuffers.drawPixelBuffer(pixelBuffer) { context in
            SubtitleVideoExportRenderer.drawDecor(image, into: context, width: size, height: size)
        })
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        let base = try #require(CVPixelBufferGetBaseAddress(pixelBuffer)).assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRow(pixelBuffer)
        // Memory row 0 is the top of the video frame; alpha is byte 3 (BGRA).
        #expect(base[3] == 255)
        #expect(base[(size - 1) * stride + 3] == 0)
    }

    @Test func decorOnlyProjectProducesFullVideoFramePlan() throws {
        let plan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: [],
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: 1920,
            loadedVideoHeight: 1080,
            loadedVideoDuration: 10.0,
            sourceDisplayName: "clip.mov",
            fallbackBaseName: "clip",
            fps: 30,
            hasDecor: true
        )
        #expect(plan.duration == 10.0)
        #expect(plan.totalFrames == 300)
    }

    @Test func emptyProjectWithoutSubtitlesOrDecorIsStillRefused() {
        #expect(throws: SubtitleVideoExportValidationError.noSubtitles) {
            _ = try SubtitleVideoExportRenderer.makePlan(
                subtitles: [],
                settings: .desktopDefault,
                outputFormat: .mov,
                widthMode: .matchLoadedVideo,
                customWidth: nil,
                loadedVideoWidth: 1920,
                loadedVideoHeight: 1080,
                loadedVideoDuration: 10.0,
                sourceDisplayName: "clip.mov",
                fallbackBaseName: "clip",
                fps: 30,
                hasDecor: false
            )
        }
    }
}
