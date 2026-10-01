import AVFoundation
import CoreVideo
import Foundation
import Testing
@testable import Taption

struct CameraProxyVideoAssetTests {
    @Test func mp4ProxyHeaderAddsMIMEOverrideAndPreservesOptions() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let supplied: [String: Any] = [
            AVURLAssetPreferPreciseDurationAndTimingKey: false,
            AVURLAssetReferenceRestrictionsKey: NSNumber(value: 0),
            AVURLAssetOverrideMIMETypeKey: "video/quicktime"
        ]

        for (index, fileExtension) in ["lrf", "lrv", "LRF", "LRV"].enumerated() {
            // Case-insensitive volumes treat camera.lrf and camera.LRF as one
            // file. Distinct stems preserve extension-case coverage everywhere.
            let url = try fixture.write("camera-\(index).\(fileExtension)", bytes: Self.mp4Header)
            let resolved = try #require(CameraProxyVideoAsset.resolvedOptions(url: url, options: supplied))

            #expect(resolved[AVURLAssetOverrideMIMETypeKey] as? String == "video/mp4")
            #expect(resolved[AVURLAssetPreferPreciseDurationAndTimingKey] as? Bool == false)
            #expect(resolved[AVURLAssetReferenceRestrictionsKey] as? NSNumber == NSNumber(value: 0))
            #expect(resolved.count == supplied.count)
            #expect(supplied[AVURLAssetOverrideMIMETypeKey] as? String == "video/quicktime")
            #expect(CameraProxyVideoAsset.make(url: url, options: supplied).url == url)
        }
    }

    @Test func mp4ProxyWithDefaultOptionsKeepsOriginalURLAndBytes() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let url = try fixture.write("original.LRF", bytes: Self.mp4Header)

        let optionInputs: [[String: Any]?] = [nil, [:]]
        for supplied in optionInputs {
            let resolved = try #require(CameraProxyVideoAsset.resolvedOptions(url: url, options: supplied))
            #expect(resolved.count == 1)
            #expect(resolved[AVURLAssetOverrideMIMETypeKey] as? String == "video/mp4")
        }
        #expect(CameraProxyVideoAsset.make(url: url).url == url)
        #expect(try Data(contentsOf: url) == Self.mp4Header)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path) == ["original.LRF"])
    }

    @Test func invalidProxyHeadersDoNotReceiveMIMEOverride() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let invalidHeaders = [
            Data(),
            Data([0, 0, 0, 24] + Array("fty".utf8)),
            Data("ftypisom0000".utf8),
            Data([0x1A, 0x45, 0xDF, 0xA3] + Array(repeating: UInt8(0), count: 8)),
            Data(repeating: 0, count: 12) + Self.mp4Header
        ]
        let supplied: [String: Any] = [
            AVURLAssetPreferPreciseDurationAndTimingKey: true,
            AVURLAssetOverrideMIMETypeKey: "video/quicktime"
        ]

        for fileExtension in ["lrf", "lrv"] {
            for (index, bytes) in invalidHeaders.enumerated() {
                let url = try fixture.write("invalid-\(index).\(fileExtension)", bytes: bytes)
                #expect(CameraProxyVideoAsset.resolvedOptions(url: url) == nil)
                let resolved = try #require(CameraProxyVideoAsset.resolvedOptions(url: url, options: supplied))
                #expect(resolved[AVURLAssetOverrideMIMETypeKey] as? String == "video/quicktime")
                #expect(resolved[AVURLAssetPreferPreciseDurationAndTimingKey] as? Bool == true)
                #expect(resolved.count == supplied.count)
                #expect(CameraProxyVideoAsset.make(url: url).url == url)
                #expect(try Data(contentsOf: url) == bytes)
            }
        }
    }

    @Test func missingProxyFileDoesNotReceiveMIMEOverride() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let url = fixture.root.appendingPathComponent("missing.lrf")
        let supplied: [String: Any] = [AVURLAssetPreferPreciseDurationAndTimingKey: false]

        #expect(CameraProxyVideoAsset.resolvedOptions(url: url) == nil)
        let resolved = try #require(CameraProxyVideoAsset.resolvedOptions(url: url, options: supplied))
        #expect(resolved.count == 1)
        #expect(resolved[AVURLAssetPreferPreciseDurationAndTimingKey] as? Bool == false)
        #expect(resolved[AVURLAssetOverrideMIMETypeKey] == nil)
        #expect(CameraProxyVideoAsset.make(url: url).url == url)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func nonProxyAndNonFileURLsPreserveOptions() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let supplied: [String: Any] = [
            AVURLAssetPreferPreciseDurationAndTimingKey: false,
            AVURLAssetOverrideMIMETypeKey: "video/quicktime"
        ]
        var urls = try ["camera.mp4", "camera.mov", "camera.m4v", "camera.bin", "camera.lrf.backup", "camera"].map {
            try fixture.write($0, bytes: Self.mp4Header)
        }
        urls.append(try #require(URL(string: "https://example.invalid/camera.lrf")))
        urls.append(try #require(URL(string: "https://example.invalid/camera.LRV")))

        for url in urls {
            #expect(CameraProxyVideoAsset.resolvedOptions(url: url) == nil)
            let resolved = try #require(CameraProxyVideoAsset.resolvedOptions(url: url, options: supplied))
            #expect(resolved[AVURLAssetOverrideMIMETypeKey] as? String == "video/quicktime")
            #expect(resolved[AVURLAssetPreferPreciseDurationAndTimingKey] as? Bool == false)
            #expect(resolved.count == supplied.count)
            #expect(CameraProxyVideoAsset.make(url: url, options: supplied).url == url)
        }
    }

    @Test func renamedTinyMP4RetainsTracksDurationAndMetadata() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let sourceURL = fixture.root.appendingPathComponent("tiny.mp4")
        try await Self.makeTinyMP4(at: sourceURL)
        let originalBytes = try Data(contentsOf: sourceURL)
        let baseline = AVURLAsset(url: sourceURL)
        let baselineTracks = try await baseline.loadTracks(withMediaType: .video)
        let baselineDuration = try await baseline.load(.duration)
        #expect(baselineTracks.count == 1)
        #expect(baselineDuration.seconds > 0)

        for fileExtension in ["LRF", "LRV"] {
            let proxyURL = fixture.root.appendingPathComponent("tiny.\(fileExtension)")
            try FileManager.default.copyItem(at: sourceURL, to: proxyURL)
            let asset = CameraProxyVideoAsset.make(
                url: proxyURL,
                options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
            )
            let tracks = try await asset.loadTracks(withMediaType: .video)
            let track = try #require(tracks.first)
            let duration = try await asset.load(.duration)
            let naturalSize = try await track.load(.naturalSize)
            #expect(asset.url == proxyURL)
            #expect(tracks.count == 1)
            #expect(abs(duration.seconds - baselineDuration.seconds) < 0.000001)
            #expect(duration.seconds > 0)
            #expect(naturalSize == CGSize(width: 64, height: 64))

            let inspection = try await MediaCompatibilityInspector.inspect(url: proxyURL)
            #expect(inspection.codec == .h264)
            #expect(inspection.width == 64)
            #expect(inspection.height == 64)
            #expect(abs(inspection.durationSeconds - baselineDuration.seconds) < 0.000001)
            let metadata = await VideoFileMetadata.load(from: proxyURL)
            #expect(abs(metadata.duration - baselineDuration.seconds) < 0.000001)
            #expect(metadata.resolution == CGSize(width: 64, height: 64))
            #expect(try Data(contentsOf: proxyURL) == originalBytes)
        }
        #expect(try Data(contentsOf: sourceURL) == originalBytes)
    }

    private static let mp4Header = Data([0, 0, 0, 24] + Array("ftypisom".utf8))

    private struct Fixture {
        let root: URL

        init() throws {
            root = FileManager.default.temporaryDirectory
                .appendingPathComponent("CameraProxyVideoAssetTests-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        }

        func write(_ filename: String, bytes: Data) throws -> URL {
            let url = root.appendingPathComponent(filename)
            try bytes.write(to: url)
            return url
        }
    }

    private static func makeTinyMP4(at url: URL) async throws {
        let videoWriter = try TinyVideoFixtureWriter(outputURL: url, width: 64, height: 64)
        guard videoWriter.canAddInput else { throw FixtureError.inputRejected }
        videoWriter.addInput()
        guard videoWriter.startWriting() else {
            throw videoWriter.error ?? FixtureError.startFailed
        }
        videoWriter.startSession()

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            videoWriter.requestMediaDataWhenReady(
                on: DispatchQueue(label: "CameraProxyVideoAssetTests.writer")
            ) {
                guard !videoWriter.hasFinished else { return }
                while videoWriter.canAppendMoreFrames(until: 4) {
                    do {
                        let pixelBuffer = try Self.makePixelBuffer()
                        try videoWriter.append(
                            pixelBuffer,
                            frame: videoWriter.currentFrame,
                            frameRate: 10,
                            appendFailure: FixtureError.appendFailed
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
                guard videoWriter.hasWrittenAllFrames(4) else { return }
                videoWriter.markDidFinish()
                videoWriter.markAsFinished()
                videoWriter.finishWriting {
                    if videoWriter.status == .completed {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: videoWriter.error ?? FixtureError.finishFailed)
                    }
                }
            }
        }
    }

    private static func makePixelBuffer() throws -> CVPixelBuffer {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault, 64, 64, kCVPixelFormatType_32BGRA, nil, &pixelBuffer
        )
        guard status == kCVReturnSuccess, let pixelBuffer else { throw FixtureError.pixelBufferFailed }
        guard CVPixelBufferLockBaseAddress(pixelBuffer, []) == kCVReturnSuccess else {
            throw FixtureError.pixelBufferFailed
        }
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw FixtureError.pixelBufferFailed
        }
        baseAddress.initializeMemory(
            as: UInt8.self,
            repeating: 0,
            count: CVPixelBufferGetBytesPerRow(pixelBuffer) * CVPixelBufferGetHeight(pixelBuffer)
        )
        return pixelBuffer
    }

    private enum FixtureError: Error {
        case inputRejected, startFailed, appendFailed, finishFailed, pixelBufferFailed
    }
}
