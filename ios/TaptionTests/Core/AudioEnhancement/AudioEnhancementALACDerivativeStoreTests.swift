import AVFoundation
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
        let source = Self.snapshot(mediaURL: sourceURL, revision: 19)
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
        XCTAssertEqual(derivative.metadata.outputCodec, .alac)
        XCTAssertEqual(derivative.metadata.outputContainer, .m4a)
        XCTAssertEqual(derivative.metadata.channelCount, 1)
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
                source: Self.snapshot(mediaURL: sourceURL, revision: 1),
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
                source: Self.snapshot(mediaURL: sourceURL, revision: 2),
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
                source: Self.snapshot(mediaURL: sourceURL, revision: 3),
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
                source: Self.snapshot(mediaURL: sourceURL, revision: 4),
                destinationURL: sourceURL,
                run: AudioEnhancementRunCoordinator().begin()
            )
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .destinationIsOriginal)
        }
    }

    private static func snapshot(mediaURL: URL, revision: UInt64) -> AudioEnhancementSourceSnapshot {
        AudioEnhancementSourceSnapshot(
            mediaURL: mediaURL,
            audioTrackIdentity: "track-1",
            projectRevision: revision,
            pcm: AudioEnhancementPCM(
                sampleRate: 16_000,
                channelCount: 1,
                interleavedSamples: (0..<1_607).map { index in
                    Int16(index.isMultiple(of: 3) ? 8_500 : -6_000)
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
}
