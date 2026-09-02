import AVFoundation
import CryptoKit
import XCTest
@testable import Taption

final class AudioEnhancementALACDerivativeStoreTests: XCTestCase {
    func testRenderPublishesALACReadbackAndPreservesOriginalMedia() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        let destinationURL = directory.appendingPathComponent("filtered.m4a")
        let originalData = Data("original-media-contents".utf8)
        try originalData.write(to: sourceURL, options: .atomic)
        let source = try Self.snapshot(mediaURL: sourceURL, revision: 19)
        let token = AudioEnhancementRunCoordinator().begin()

        let derivative = try AudioEnhancementALACDerivativeStore().render(
            source: source,
            destinationURL: destinationURL,
            run: token
        )

        XCTAssertEqual(derivative.url, destinationURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: destinationURL.path))
        XCTAssertEqual(try Data(contentsOf: sourceURL), originalData)
        XCTAssertEqual(derivative.metadata.schema, AudioEnhancementDerivativeMetadata.currentSchema)
        XCTAssertEqual(derivative.metadata.engineID, .webRTCAudioProcessing)
        XCTAssertEqual(derivative.metadata.engineVersion, AudioEnhancementEngineID.webRTCAudioProcessing.version)
        XCTAssertEqual(derivative.metadata.settings, .init())
        XCTAssertEqual(derivative.metadata.outputCodec, .alac)
        XCTAssertEqual(derivative.metadata.outputContainer, .m4a)
        XCTAssertEqual(derivative.metadata.channelCount, 1)
        XCTAssertEqual(derivative.metadata.channelLayout, source.channelLayout)
        XCTAssertEqual(derivative.metadata.algorithmicDelayFrames, 0)
        XCTAssertEqual(derivative.metadata.input.sampleCount, source.pcm.interleavedSamples.count)
        XCTAssertEqual(derivative.metadata.output.sampleCount, source.pcm.interleavedSamples.count)
        XCTAssertEqual(derivative.metadata.projectRevision, 19)
        XCTAssertEqual(derivative.metadata.audioTrackIdentity, "track-1")
        XCTAssertEqual(derivative.metadata.originalMediaSHA256.count, 64)
        XCTAssertEqual(derivative.metadata.derivativeSHA256.count, 64)
        XCTAssertGreaterThanOrEqual(derivative.metadata.processingElapsedMilliseconds, 0)

        let file = try AVAudioFile(forReading: destinationURL)
        XCTAssertEqual(file.fileFormat.streamDescription.pointee.mFormatID, kAudioFormatAppleLossless)
        XCTAssertEqual(file.fileFormat.channelCount, 1)
        XCTAssertEqual(file.length, AVAudioFramePosition(source.pcm.interleavedSamples.count))
        let header = try Data(contentsOf: destinationURL).prefix(12)
        XCTAssertGreaterThanOrEqual(header.count, 8)
        XCTAssertEqual(Data(header[4..<8]), Data("ftyp".utf8))
    }

    func testRenderPreservesStereoChannelCountAndFrameLength() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        let destinationURL = directory.appendingPathComponent("filtered.m4a")
        try Data("original-media-contents".utf8).write(to: sourceURL, options: .atomic)
        let source = try Self.snapshot(mediaURL: sourceURL, revision: 20, channelCount: 2)
        let token = AudioEnhancementRunCoordinator().begin()

        let derivative = try AudioEnhancementALACDerivativeStore().render(
            source: source,
            destinationURL: destinationURL,
            run: token
        )

        XCTAssertEqual(derivative.metadata.channelCount, 2)
        XCTAssertEqual(derivative.metadata.input.sampleCount, 3_214)
        XCTAssertEqual(derivative.metadata.output.sampleCount, 3_214)
        XCTAssertEqual(derivative.metadata.output.durationSeconds, 1_607.0 / 16_000.0, accuracy: 0.000_001)

        let file = try AVAudioFile(forReading: destinationURL)
        XCTAssertEqual(file.fileFormat.channelCount, 2)
        XCTAssertEqual(file.length, 1_607)
    }

    func testCancellationLeavesExistingDestinationAndRemovesPartialOutput() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        let destinationURL = directory.appendingPathComponent("filtered.m4a")
        try Data("original".utf8).write(to: sourceURL, options: .atomic)
        let existing = Data("existing-derivative".utf8)
        try existing.write(to: destinationURL, options: .atomic)
        let coordinator = AudioEnhancementRunCoordinator()
        let token = coordinator.begin()
        token.cancel()

        XCTAssertThrowsError(
            try AudioEnhancementALACDerivativeStore().render(
                source: try Self.snapshot(mediaURL: sourceURL, revision: 1),
                destinationURL: destinationURL,
                run: token
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .cancelled)
        }
        XCTAssertEqual(try Data(contentsOf: destinationURL), existing)
        XCTAssertTrue(Self.partialFiles(in: directory).isEmpty)
    }

    func testStaleGenerationCannotPublishAReplacement() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        let destinationURL = directory.appendingPathComponent("filtered.m4a")
        try Data("original".utf8).write(to: sourceURL, options: .atomic)
        let coordinator = AudioEnhancementRunCoordinator()
        let staleToken = coordinator.begin()
        _ = coordinator.begin()

        XCTAssertThrowsError(
            try AudioEnhancementALACDerivativeStore().render(
                source: try Self.snapshot(mediaURL: sourceURL, revision: 2),
                destinationURL: destinationURL,
                run: staleToken
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .staleGeneration)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destinationURL.path))
        XCTAssertTrue(Self.partialFiles(in: directory).isEmpty)
    }

    func testSourceMutationAfterProcessingDoesNotPublish() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        let destinationURL = directory.appendingPathComponent("filtered.m4a")
        try Data("original".utf8).write(to: sourceURL, options: .atomic)
        let token = AudioEnhancementRunCoordinator().begin()

        XCTAssertThrowsError(
            try AudioEnhancementALACDerivativeStore().render(
                source: try Self.snapshot(mediaURL: sourceURL, revision: 3),
                destinationURL: destinationURL,
                run: token,
                onProgress: { _ in
                    try? Data("source-mutated".utf8).write(to: sourceURL, options: .atomic)
                }
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .sourceChangedDuringRun)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destinationURL.path))
        XCTAssertTrue(Self.partialFiles(in: directory).isEmpty)
    }

    func testOriginalMediaCannotBeUsedAsDerivativeDestination() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        try Data("original".utf8).write(to: sourceURL, options: .atomic)

        XCTAssertThrowsError(
            try AudioEnhancementALACDerivativeStore().render(
                source: try Self.snapshot(mediaURL: sourceURL, revision: 4),
                destinationURL: sourceURL,
                run: AudioEnhancementRunCoordinator().begin()
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .destinationIsOriginal)
        }
    }

    func testSnapshotHashMismatchCannotPublishStalePCM() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        let destinationURL = directory.appendingPathComponent("filtered.m4a")
        try Data("original".utf8).write(to: sourceURL, options: .atomic)
        let staleSnapshot = try Self.snapshot(mediaURL: sourceURL, revision: 5)
        try Data("replacement".utf8).write(to: sourceURL, options: .atomic)

        XCTAssertThrowsError(
            try AudioEnhancementALACDerivativeStore().render(
                source: staleSnapshot,
                destinationURL: destinationURL,
                run: AudioEnhancementRunCoordinator().begin()
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .sourceChangedDuringRun)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destinationURL.path))
    }

    func testHardLinkToOriginalCannotBeUsedAsDerivativeDestination() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        let destinationURL = directory.appendingPathComponent("filtered.m4a")
        try Data("original".utf8).write(to: sourceURL, options: .atomic)
        try FileManager.default.linkItem(at: sourceURL, to: destinationURL)

        XCTAssertThrowsError(
            try AudioEnhancementALACDerivativeStore().render(
                source: try Self.snapshot(mediaURL: sourceURL, revision: 6),
                destinationURL: destinationURL,
                run: AudioEnhancementRunCoordinator().begin()
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .destinationIsOriginal)
        }
        XCTAssertEqual(try Data(contentsOf: sourceURL), Data("original".utf8))
    }

    func testChannelLayoutMustMatchTheRenderedPCM() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        let destinationURL = directory.appendingPathComponent("filtered.m4a")
        try Data("original".utf8).write(to: sourceURL, options: .atomic)
        let stereo = try Self.snapshot(mediaURL: sourceURL, revision: 7, channelCount: 2)
        let mismatched = AudioEnhancementSourceSnapshot(
            mediaURL: stereo.mediaURL,
            mediaIdentity: stereo.mediaIdentity,
            audioTrackIdentity: stereo.audioTrackIdentity,
            projectRevision: stereo.projectRevision,
            originalMediaSHA256: stereo.originalMediaSHA256,
            channelLayout: AudioEnhancementChannelLayout(
                channelCount: 1,
                layoutTag: 0x0064_0001,
                channelBitmap: 0,
                orderedChannelLabels: [3]
            ),
            pcm: stereo.pcm
        )

        XCTAssertThrowsError(
            try AudioEnhancementALACDerivativeStore().render(
                source: mismatched,
                destinationURL: destinationURL,
                run: AudioEnhancementRunCoordinator().begin()
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .invalidChannelLayout)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destinationURL.path))
    }

    func testConcurrentRendersToOneDestinationKeepTaskOwnedPartialsIsolated() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.media")
        let destinationURL = directory.appendingPathComponent("filtered.m4a")
        try Data("original".utf8).write(to: sourceURL, options: .atomic)
        let source = try Self.snapshot(
            mediaURL: sourceURL,
            revision: 8,
            frameCount: 64_000
        )
        let group = DispatchGroup()
        let results = ConcurrentRenderResults()

        for _ in 0..<2 {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                defer { group.leave() }
                do {
                    _ = try AudioEnhancementALACDerivativeStore().render(
                        source: source,
                        destinationURL: destinationURL,
                        run: AudioEnhancementRunCoordinator().begin()
                    )
                    results.recordSuccess()
                } catch {
                    results.recordFailure(error)
                }
            }
        }

        XCTAssertEqual(group.wait(timeout: .now() + 20), .success)
        XCTAssertEqual(results.snapshot().successCount, 2)
        XCTAssertTrue(results.snapshot().failures.isEmpty, results.snapshot().failures.joined())
        XCTAssertTrue(Self.partialFiles(in: directory).isEmpty)
        XCTAssertNoThrow(try AVAudioFile(forReading: destinationURL))
    }

    private static func snapshot(
        mediaURL: URL,
        revision: UInt64,
        channelCount: Int = 1,
        frameCount: Int = 1_607
    ) throws -> AudioEnhancementSourceSnapshot {
        let sourceData = try Data(contentsOf: mediaURL)
        let originalMediaSHA256 = SHA256.hash(data: sourceData)
            .map { String(format: "%02x", $0) }
            .joined()
        return AudioEnhancementSourceSnapshot(
            mediaURL: mediaURL,
            mediaIdentity: "file|original.media|fixture",
            audioTrackIdentity: "track-1",
            projectRevision: revision,
            originalMediaSHA256: originalMediaSHA256,
            channelLayout: AudioEnhancementChannelLayout(
                channelCount: channelCount,
                layoutTag: channelCount == 1 ? 0x0064_0001 : 0x0065_0002,
                channelBitmap: 0,
                orderedChannelLabels: channelCount == 1 ? [3] : [1, 2]
            ),
            pcm: AudioEnhancementPCM(
                sampleRate: 16_000,
                channelCount: channelCount,
                interleavedSamples: (0..<frameCount).flatMap { index in
                    (0..<channelCount).map { channel in
                        Int16(channel == 0
                            ? (index.isMultiple(of: 3) ? 8_500 : -6_000)
                            : (index.isMultiple(of: 5) ? -4_500 : 3_000))
                    }
                }
            )
        )
    }

    private static func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("taption-audio-enhancement-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        return directory
    }

    private static func partialFiles(in directory: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ))?.filter { $0.lastPathComponent.contains(".partial.") } ?? []
    }

    private final class ConcurrentRenderResults: @unchecked Sendable {
        private let lock = NSLock()
        private var successCount = 0
        private var failures: [String] = []

        func recordSuccess() {
            lock.lock()
            successCount += 1
            lock.unlock()
        }

        func recordFailure(_ error: Error) {
            lock.lock()
            failures.append(String(describing: error))
            lock.unlock()
        }

        func snapshot() -> (successCount: Int, failures: [String]) {
            lock.lock()
            defer { lock.unlock() }
            return (successCount, failures)
        }
    }
}
