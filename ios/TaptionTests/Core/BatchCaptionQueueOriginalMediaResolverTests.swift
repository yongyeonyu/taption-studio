import Foundation
import Testing
@testable import Taption

struct BatchCaptionQueueOriginalMediaResolverTests {
    typealias Resolver = BatchCaptionQueueOriginalMediaResolver

    @Test func candidateMatchingKeepsFullCameraStemAndRequiresSiblingMP4() {
        let folder = URL(fileURLWithPath: "/media", isDirectory: true)
        let proxy = folder.appendingPathComponent("DJI_0075_D.LrV")
        let matching = folder.appendingPathComponent("dji_0075_d.MP4")
        let wrongStem = folder.appendingPathComponent("DJI_0075.mp4")
        let wrongExtension = folder.appendingPathComponent("DJI_0075_D.mov")
        let otherFolder = folder.appendingPathComponent("camera2", isDirectory: true)
            .appendingPathComponent("DJI_0075_D.mp4")

        #expect(Resolver.candidateURLs(
            for: proxy,
            in: [wrongStem, matching, otherFolder, wrongExtension]
        ) == [matching])
    }

    @Test func candidateMatchingRejectsNonProxyExtensions() {
        let folder = URL(fileURLWithPath: "/media", isDirectory: true)
        let urls = [folder.appendingPathComponent("clip.mp4")]

        #expect(Resolver.candidateURLs(
            for: folder.appendingPathComponent("clip.mov"), in: urls
        ).isEmpty)
    }

    @Test func resolveRequiresProxyAndReportsMissingOrAmbiguousOriginal() throws {
        let proxy = descriptor("/media/DJI_0075_D.LRF", fps: 30, width: 640, height: 360)
        let original = descriptor("/media/DJI_0075_D.mp4", fps: 30, width: 3840, height: 2160)
        let secondSpelling = descriptor("/media/dji_0075_d.MP4", fps: 30, width: 3840, height: 2160)

        #expect(throws: Resolver.Rejection.missingOriginal) {
            try Resolver.resolve(proxy: proxy, candidates: [])
        }
        #expect(throws: Resolver.Rejection.ambiguousOriginal) {
            try Resolver.resolve(proxy: proxy, candidates: [original, secondSpelling])
        }
        #expect(throws: Resolver.Rejection.notProxy) {
            try Resolver.resolve(
                proxy: descriptor("/media/DJI_0075_D.mp4", fps: 30, width: 640, height: 360),
                candidates: [original]
            )
        }
    }

    @Test func resolveAcceptsLowerResolutionProxyAndOneFrameDurationDifference() throws {
        let proxy = descriptor("/media/clip.lrf", duration: 10, fps: 30, width: 640, height: 360)
        let original = descriptor("/media/CLIP.MP4", duration: 10 + 1.0 / 60, fps: 60,
                                  width: 3840, height: 2160)

        #expect(try Resolver.resolve(proxy: proxy, candidates: [original]) == original)
    }

    @Test func resolveRejectsDurationOutsideOneFrameTolerance() {
        let proxy = descriptor("/media/clip.lrv", duration: 10, fps: 30, width: 640, height: 360)
        let original = descriptor("/media/clip.mp4", duration: 10.04, fps: 60,
                                  width: 3840, height: 2160)

        #expect(throws: Resolver.Rejection.incompatibleDuration) {
            try Resolver.resolve(proxy: proxy, candidates: [original])
        }
    }

    @Test func resolveRejectsInvalidMediaDescriptors() {
        let proxy = descriptor("/media/clip.lrf", fps: 30, width: 640, height: 360)
        let invalidFPS = descriptor("/media/clip.mp4", fps: .infinity, width: 3840, height: 2160)
        let invalidDimensions = descriptor("/media/clip.mp4", fps: 60, width: 0, height: 2160)
        let invalidDuration = descriptor("/media/clip.lrf", duration: 0, fps: 30,
                                         width: 640, height: 360)

        #expect(throws: Resolver.Rejection.invalidMedia) {
            try Resolver.resolve(proxy: proxy, candidates: [invalidFPS])
        }
        #expect(throws: Resolver.Rejection.invalidMedia) {
            try Resolver.resolve(proxy: proxy, candidates: [invalidDimensions])
        }
        #expect(throws: Resolver.Rejection.invalidMedia) {
            try Resolver.resolve(proxy: invalidDuration, candidates: [])
        }
    }

    @Test func mapsThirtyToSixtyWithoutChangingCutTime() throws {
        #expect(try Resolver.mapSourceFrames(
            start: 0, end: 600, proxyFPS: 30, originalFPS: 60
        ) == 0..<1200)
    }

    @Test func mapsNTSCFrameRatesUsingTheirExactRationalRatio() throws {
        #expect(try Resolver.mapSourceFrames(
            start: 3_000,
            end: 9_000,
            proxyFPS: 30_000.0 / 1_001.0,
            originalFPS: 60_000.0 / 1_001.0
        ) == 6_000..<18_000)
    }

    @Test func rejectsCutBoundaryThatWouldNeedRounding() {
        #expect(throws: Resolver.Rejection.unrepresentableCut) {
            try Resolver.mapSourceFrames(start: 1, end: 2, proxyFPS: 30, originalFPS: 25)
        }
    }

    @Test func rejectsInvalidOrOverflowingFrameRanges() {
        #expect(throws: Resolver.Rejection.invalidMedia) {
            try Resolver.mapSourceFrames(start: 0, end: 1, proxyFPS: .nan, originalFPS: 60)
        }
        #expect(throws: Resolver.Rejection.unrepresentableCut) {
            try Resolver.mapSourceFrames(start: 3, end: 3, proxyFPS: 30, originalFPS: 60)
        }
        #expect(throws: Resolver.Rejection.unrepresentableCut) {
            try Resolver.mapSourceFrames(start: 0, end: .max, proxyFPS: 1, originalFPS: 240)
        }
    }

    private func descriptor(
        _ path: String,
        duration: Double = 10,
        fps: Double,
        width: Int,
        height: Int
    ) -> Resolver.MediaDescriptor {
        Resolver.MediaDescriptor(
            url: URL(fileURLWithPath: path), duration: duration, fps: fps, width: width, height: height
        )
    }
}
