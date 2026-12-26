import AVFoundation
import Foundation
import XCTest
@testable import Taption

final class BackgroundBurnedExportRuntimeTests: XCTestCase {
    func testCommittedChunkResumesThroughContinuousAudioAndMP4Assembly() async throws {
        try await assertCommittedChunkResumes(
            outputFormat: .mp4,
            frameCount: 720,
            frameRateNumerator: 60_000,
            frameRateDenominator: 1_001
        )
    }

    func testCommittedChunkResumesThroughContinuousAudioAndMOVAssembly() async throws {
        try await assertCommittedChunkResumes(outputFormat: .mov)
    }

    #if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
    func testCommittedChunkResumesThroughContinuousOpusAndWebMAV1Assembly() async throws {
        try await assertCommittedChunkResumes(outputFormat: .webmAV1)
    }
    #else
    func testCommittedChunkResumesThroughContinuousOpusAndWebMAV1Assembly() throws {
        throw XCTSkip("The AV1 and WebM codec packages are not linked into this build.")
    }
    #endif

    func testCachedURLAssetsReusesSingleAssetAcross178ClipsSharingOneSource() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("background-burned-asset-cache-\(UUID().uuidString)", isDirectory: true)
        let inputsURL = rootURL.appendingPathComponent("inputs", isDirectory: true)
        try FileManager.default.createDirectory(at: inputsURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let primaryURL = inputsURL.appendingPathComponent("primary.mov")
        let secondaryURL = inputsURL.appendingPathComponent("secondary.mov")
        try Data([1, 2, 3, 4]).write(to: primaryURL)
        try Data([5, 6, 7, 8]).write(to: secondaryURL)
        let nonStandardPrimaryURL = inputsURL
            .appendingPathComponent(".")
            .appendingPathComponent("primary.mov")

        let dummyDigest = String(repeating: "a", count: 64)
        let mediaAssets = [
            BackgroundBurnedExportMediaAsset(
                sourceIdentifier: "primary",
                clipIDs: (0..<178).map { "primary-\($0)" },
                relativePath: "inputs/primary.mov",
                byteCount: 4,
                sha256: dummyDigest
            ),
            BackgroundBurnedExportMediaAsset(
                sourceIdentifier: "secondary",
                clipIDs: ["secondary-0", "secondary-1"],
                relativePath: "inputs/secondary.mov",
                byteCount: 4,
                sha256: dummyDigest
            )
        ]

        var clips: [AISSProjectMappedClip] = (0..<178).map { index in
            let url = index == 5 ? nonStandardPrimaryURL : primaryURL
            return AISSProjectMappedClip(
                id: "primary-\(index)",
                order: index,
                kind: .video,
                sourceURL: url,
                displayName: "primary.mov",
                timelineStartFrame: index * 10,
                timelineEndFrame: (index + 1) * 10,
                timelineStart: Double(index) * 10.0 / 30.0,
                timelineEnd: Double(index + 1) * 10.0 / 30.0,
                sourceFrameCount: 10,
                sourceDuration: 10.0 / 30.0,
                fps: 30,
                sourceSize: nil
            )
        }
        for index in 0..<2 {
            clips.append(
                AISSProjectMappedClip(
                    id: "secondary-\(index)",
                    order: 178 + index,
                    kind: .video,
                    sourceURL: secondaryURL,
                    displayName: "secondary.mov",
                    timelineStartFrame: (178 + index) * 10,
                    timelineEndFrame: (179 + index) * 10,
                    timelineStart: Double(178 + index) * 10.0 / 30.0,
                    timelineEnd: Double(179 + index) * 10.0 / 30.0,
                    sourceFrameCount: 10,
                    sourceDuration: 10.0 / 30.0,
                    fps: 30,
                    sourceSize: nil
                )
            )
        }

        let snapshot = BackgroundBurnedExportSnapshot(
            projectIdentifier: "fixture:cache",
            projectGeneration: "gen-1",
            projectDisplayName: "Cache fixture",
            sourceDisplayName: "primary.mov",
            mediaAssets: mediaAssets,
            clips: clips,
            frameRateNumerator: 30,
            frameRateDenominator: 1,
            totalFrameCount: 1_800,
            subtitles: [],
            styleSettings: SubtitleStyleSettings(),
            canvasSettings: .default,
            presentationReferenceWidth: 1_024,
            outputFormat: .mp4,
            renderResources: .init()
        )

        let cached = try BackgroundBurnedExportRuntime.cachedURLAssets(
            for: snapshot,
            jobDirectory: rootURL
        )
        XCTAssertEqual(cached.qualityAssets.count, 2)
        XCTAssertEqual(cached.assetsByCanonicalURL.count, 2)
        XCTAssertTrue(cached.qualityAssets[0] !== cached.qualityAssets[1])

        let primaryCanonical = primaryURL.standardizedFileURL.resolvingSymlinksInPath()
        let secondaryCanonical = secondaryURL.standardizedFileURL.resolvingSymlinksInPath()
        XCTAssertTrue(cached.assetsByCanonicalURL[primaryCanonical] === cached.qualityAssets[0])
        XCTAssertTrue(cached.assetsByCanonicalURL[secondaryCanonical] === cached.qualityAssets[1])

        for clip in clips {
            let clipCanonical = try XCTUnwrap(clip.sourceURL)
                .standardizedFileURL
                .resolvingSymlinksInPath()
            let resolved = try XCTUnwrap(cached.assetsByCanonicalURL[clipCanonical])
            if clip.id.hasPrefix("primary-") {
                XCTAssertTrue(resolved === cached.qualityAssets[0])
            } else {
                XCTAssertTrue(resolved === cached.qualityAssets[1])
            }
        }

        // Negative control: missing clip file must throw .missingInput.
        let missingClip = AISSProjectMappedClip(
            id: "missing-0",
            order: 180,
            kind: .video,
            sourceURL: inputsURL.appendingPathComponent("does-not-exist.mov"),
            displayName: "does-not-exist.mov",
            timelineStartFrame: 1_800,
            timelineEndFrame: 1_810,
            timelineStart: 60,
            timelineEnd: 60 + 10.0 / 30.0,
            sourceFrameCount: 10,
            sourceDuration: 10.0 / 30.0,
            fps: 30,
            sourceSize: nil
        )
        let missingSnapshot = BackgroundBurnedExportSnapshot(
            projectIdentifier: "fixture:missing",
            projectGeneration: "gen-1",
            projectDisplayName: "Missing fixture",
            sourceDisplayName: "does-not-exist.mov",
            mediaAssets: mediaAssets,
            clips: [missingClip],
            frameRateNumerator: 30,
            frameRateDenominator: 1,
            totalFrameCount: 10,
            subtitles: [],
            styleSettings: SubtitleStyleSettings(),
            canvasSettings: .default,
            presentationReferenceWidth: 1_024,
            outputFormat: .mp4,
            renderResources: .init()
        )
        XCTAssertThrowsError(
            try BackgroundBurnedExportRuntime.cachedURLAssets(
                for: missingSnapshot,
                jobDirectory: rootURL
            )
        ) { error in
            XCTAssertEqual(error as? BackgroundBurnedExportRuntimeError, .missingInput)
        }
    }

    private func assertCommittedChunkResumes(
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        frameCount: Int = 360,
        frameRateNumerator: Int32 = 30,
        frameRateDenominator: Int32 = 1
    ) async throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("The export runtime test requires hardware video encoding on iPad.")
        #endif

        executionTimeAllowance = 180
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("background-burned-runtime-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let fixtureURL = try await makeCFRAVFixture(
            directoryURL: rootURL,
            frameCount: frameCount,
            frameRateNumerator: frameRateNumerator,
            frameRateDenominator: frameRateDenominator
        )

        let jobID = UUID()
        let store = BackgroundBurnedExportJobStore(
            rootURL: rootURL.appendingPathComponent("jobs", isDirectory: true)
        )
        let stagingDirectory = try await store.createStagingDirectory(jobID: jobID)
        let media = try await store.copyInput(
            from: fixtureURL,
            jobID: jobID,
            sourceIdentifier: "bundled-burned-export-fixture",
            clipIDs: []
        )
        let outputProfileIdentifier = outputFormat == .webmAV1
            ? MediaCodecAV1OutputProfile.main8Bit420SDR.rawValue
            : ""
        let draftSnapshot = BackgroundBurnedExportSnapshot(
            jobID: jobID,
            projectIdentifier: "fixture:\(jobID.uuidString)",
            projectGeneration: media.sha256,
            projectDisplayName: "Background export fixture",
            sourceDisplayName: fixtureURL.lastPathComponent,
            standaloneMedia: media,
            frameRateNumerator: Int64(frameRateNumerator),
            frameRateDenominator: Int64(frameRateDenominator),
            totalFrameCount: frameCount,
            subtitles: [SubtitleSegment(index: 0, start: 0.5, end: 3, text: "Resume check")],
            styleSettings: SubtitleStyleSettings(),
            canvasSettings: .default,
            presentationReferenceWidth: 640,
            outputFormat: outputFormat,
            outputProfileIdentifier: outputProfileIdentifier,
            renderResources: .init()
        )
        let source = try await BackgroundBurnedExportRuntime.makeSource(
            snapshot: draftSnapshot,
            jobDirectory: stagingDirectory
        )
        let outputConfiguration = try await BurnedSubtitleVideoExportRenderer
            .resolveBackgroundOutputConfiguration(
                source: source,
                outputFormat: outputFormat,
                fallbackBaseName: fixtureURL.lastPathComponent,
                fps: Double(frameRateNumerator) / Double(frameRateDenominator),
                canvasSettings: .default,
                presentationReferenceWidth: 640,
                outputProfileIdentifier: outputProfileIdentifier
            )
        let snapshot = draftSnapshot.replacingOutputConfiguration(outputConfiguration)
        let initialJob = try await store.createJob(snapshot: snapshot)
        let checkpointGate = BackgroundBurnedExportCheckpointGate()
        let interruptedRun = Task {
            try await BackgroundBurnedExportRuntime.run(
                job: initialJob,
                store: store
            ) { update in
                await checkpointGate.observe(update)
            }
        }

        let firstCheckpoint = await checkpointGate.waitForFirstCheckpoint()
        XCTAssertEqual(firstCheckpoint.completedChunks.count, 1)
        interruptedRun.cancel()
        await checkpointGate.release()
        do {
            _ = try await interruptedRun.value
            XCTFail("Cancellation after a committed chunk must stop the current run.")
        } catch is CancellationError {
        }

        var resumedJob = try await store.loadJob(jobID)
        XCTAssertEqual(resumedJob.completedChunks.count, 1)
        XCTAssertNil(resumedJob.inFlightRange)
        resumedJob.executionGeneration = UUID()
        resumedJob.resumeCount += 1
        resumedJob.stopReason = nil
        resumedJob.phase = .renderingVideo
        resumedJob.phaseProgress = 0
        try await store.save(resumedJob)

        let completed: BackgroundBurnedExportJob
        do {
            completed = try await BackgroundBurnedExportRuntime.run(
                job: resumedJob,
                store: store
            ) { _ in }
        } catch {
            AutomationLogger.shared.flush()
            var diagnostics = ["error=\(error)"]
            if let failedJob = try? await store.loadJob(jobID) {
                diagnostics.append(
                    "phase=\(failedJob.phase.rawValue) completedFrames=\(failedJob.completedFrameCount) "
                        + "audioComplete=\(failedJob.audioStageComplete) "
                        + "audioArtifact=\(failedJob.audioArtifact?.relativePath ?? "none") "
                        + "outputArtifact=\(failedJob.outputArtifact?.relativePath ?? "none")"
                )
            }
            if let logData = try? Data(contentsOf: AutomationLogger.shared.logURL) {
                let recentExportEvents = String(decoding: logData, as: UTF8.self)
                    .split(separator: "\n")
                    .filter { $0.contains("background_burned_") }
                    .suffix(20)
                diagnostics.append(contentsOf: recentExportEvents.map(String.init))
            }
            if let jobDirectory = try? await store.jobDirectoryURL(for: jobID) {
                let filename = "render-\(resumedJob.completedFrameCount)-"
                    + "\(resumedJob.executionGeneration.uuidString).json"
                let traceURL = jobDirectory
                    .appendingPathComponent("diagnostics", isDirectory: true)
                    .appendingPathComponent(filename)
                if let data = try? Data(contentsOf: traceURL),
                   let trace = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let counters = trace["counters"] as? [String: [String: Any]] {
                    let stages = ["reader_video", "encoder_submit", "encoder_output", "writer_video_append"]
                    for stage in stages {
                        guard let values = counters[stage] else { continue }
                        diagnostics.append(
                            "timing_\(stage)=samples:\(values["samples"] as? Int ?? -1) "
                                + "firstPTS:\(values["firstPTS"] as? Double ?? -1) "
                                + "lastPTS:\(values["lastPTS"] as? Double ?? -1) "
                                + "lastEnd:\(values["lastEnd"] as? Double ?? -1)"
                        )
                    }
                }
            }
            let remainingRanges = BackgroundBurnedExportChunkPlanner.ranges(
                totalFrameCount: frameCount,
                frameRateNumerator: Int64(frameRateNumerator),
                frameRateDenominator: Int64(frameRateDenominator)
            )
            if let range = remainingRanges.dropFirst(resumedJob.completedChunks.count).first,
               let probe = try? await probeSourceVideoRange(
                   at: fixtureURL,
                   range: range,
                   frameRateNumerator: frameRateNumerator,
                   frameRateDenominator: frameRateDenominator
               ) {
                diagnostics.append("fixture_source_range_probe=\(probe)")
            }
            throw NSError(
                domain: "BGR920A001.BackgroundBurnedExportRuntimeTests",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: diagnostics.joined(separator: "\n"),
                    NSUnderlyingErrorKey: error
                ]
            )
        }

        let expectedRanges = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: frameCount,
            frameRateNumerator: Int64(frameRateNumerator),
            frameRateDenominator: Int64(frameRateDenominator)
        )
        XCTAssertEqual(completed.phase, .delivering)
        XCTAssertEqual(completed.completedChunks.map(\.range), expectedRanges)
        XCTAssertTrue(completed.audioStageComplete)
        XCTAssertEqual(
            completed.audioArtifact?.formatSignature,
            snapshot.outputConfiguration?.audioFormatSignature
        )
        let outputArtifact = try XCTUnwrap(completed.outputArtifact)
        let outputURL = try await store.resolveArtifactURL(outputArtifact, jobID: jobID)
        if outputFormat == .webmAV1 {
            XCTAssertEqual(outputURL.pathExtension, "webm")
            XCTAssertEqual(outputArtifact.formatSignature, snapshot.outputConfiguration?.videoFormatSignature)
            let opusArtifact = try XCTUnwrap(completed.audioArtifact)
            XCTAssertEqual(URL(fileURLWithPath: opusArtifact.relativePath).pathExtension, "opuspack")
            let handle = try FileHandle(forReadingFrom: outputURL)
            defer { try? handle.close() }
            XCTAssertEqual(try handle.read(upToCount: 4), Data([0x1A, 0x45, 0xDF, 0xA3]))
            let outputByteCount = try XCTUnwrap(
                FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber
            ).intValue
            XCTAssertGreaterThan(outputByteCount, 0)
            return
        }

        XCTAssertEqual(outputURL.pathExtension, outputFormat == .mp4 ? "mp4" : "mov")
        let outputAsset = AVURLAsset(url: outputURL)
        let tracks = try await outputAsset.load(.tracks)
        let videoTrack = try XCTUnwrap(tracks.first { $0.mediaType == .video })
        let audioTrack = try XCTUnwrap(tracks.first { $0.mediaType == .audio })
        let decodedFrameMarkers = try await decodeFrameMarkers(in: outputAsset, track: videoTrack)
        XCTAssertEqual(decodedFrameMarkers.count, frameCount)
        XCTAssertEqual(decodedFrameMarkers, Array(0..<frameCount))
        let videoDuration = try await outputAsset.load(.duration).seconds
        let audioTrackDuration = try await audioTrack.load(.timeRange).duration.seconds
        let audioReadback = try await decodePulseAudio(in: outputAsset, track: audioTrack)
        let frameDuration = Double(frameRateDenominator) / Double(frameRateNumerator)
        let expectedDuration = Double(frameCount) * frameDuration
        let audioTolerance = frameDuration + 1.0 / 48_000.0
        XCTAssertEqual(videoDuration, expectedDuration, accuracy: frameDuration)
        XCTAssertEqual(
            audioReadback.duration,
            expectedDuration,
            accuracy: audioTolerance,
            "Decoded PCM duration differs; compressed track timeRange is \(audioTrackDuration)s."
        )
        XCTAssertEqual(audioReadback.pulseOnsets.count, 12)
        for (index, pulseOnset) in audioReadback.pulseOnsets.enumerated() {
            XCTAssertEqual(pulseOnset, Double(index), accuracy: audioTolerance)
        }
    }

    private func makeCFRAVFixture(
        directoryURL: URL,
        frameCount: Int,
        frameRateNumerator: Int32,
        frameRateDenominator: Int32
    ) async throws -> URL {
        let width = 320
        let height = 180
        let videoURL = directoryURL.appendingPathComponent("cfr-video.mp4")
        let outputURL = directoryURL.appendingPathComponent("cfr-audio-video.mov")
        let writer = try AVAssetWriter(outputURL: videoURL, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoMaxKeyFrameIntervalKey: Int(
                        (Double(frameRateNumerator) / Double(frameRateDenominator)).rounded()
                    ),
                    AVVideoAllowFrameReorderingKey: false
                ]
            ]
        )
        input.mediaTimeScale = frameRateNumerator
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        guard writer.canAdd(input) else { throw CocoaError(.fileWriteUnknown) }
        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool else { throw CocoaError(.fileWriteUnknown) }
        for frame in 0..<frameCount {
            try Task.checkCancellation()
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed {
                    throw writer.error ?? CocoaError(.fileWriteUnknown)
                }
                try await Task.sleep(nanoseconds: 1_000_000)
            }
            var buffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess,
                  let buffer else {
                throw CocoaError(.fileWriteUnknown)
            }
            CVPixelBufferLockBaseAddress(buffer, [])
            guard let baseAddress = CVPixelBufferGetBaseAddress(buffer) else {
                CVPixelBufferUnlockBaseAddress(buffer, [])
                throw CocoaError(.fileWriteUnknown)
            }
            let pixels = baseAddress.assumingMemoryBound(to: UInt8.self)
            let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
            let shade = UInt8(frame % 220 + 20)
            for y in 0..<height {
                for x in 0..<width {
                    let offset = y * bytesPerRow + x * 4
                    pixels[offset] = shade
                    pixels[offset + 1] = UInt8((x + frame) % 255)
                    pixels[offset + 2] = UInt8((y * 2 + frame) % 255)
                    pixels[offset + 3] = 255
                }
            }
            writeFrameMarker(frame, into: pixels, bytesPerRow: bytesPerRow)
            CVPixelBufferUnlockBaseAddress(buffer, [])
            let presentationTime = CMTime(
                value: CMTimeValue(frame * Int(frameRateDenominator)),
                timescale: frameRateNumerator
            )
            guard adaptor.append(buffer, withPresentationTime: presentationTime) else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
        }
        input.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting { continuation.resume() }
        }
        guard writer.status == .completed else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }

        let audioURL = directoryURL.appendingPathComponent("pulse-audio.wav")
        try writePulseAudioWAV(
            at: audioURL,
            frameCount: frameCount,
            frameRateNumerator: frameRateNumerator,
            frameRateDenominator: frameRateDenominator,
            sampleRate: 48_000
        )
        let videoAsset = AVURLAsset(url: videoURL)
        let videoTracks = try await videoAsset.loadTracks(withMediaType: .video)
        let sourceVideoTrack = try XCTUnwrap(videoTracks.first)
        let audioAsset = AVURLAsset(url: audioURL)
        let audioTracks = try await audioAsset.loadTracks(withMediaType: .audio)
        let sourceAudioTrack = try XCTUnwrap(audioTracks.first)
        let composition = AVMutableComposition()
        let outputVideoTrack = try XCTUnwrap(
            composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        )
        let outputAudioTrack = try XCTUnwrap(
            composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        )
        let duration = CMTime(
            value: CMTimeValue(frameCount * Int(frameRateDenominator)),
            timescale: frameRateNumerator
        )
        let timeRange = CMTimeRange(start: .zero, duration: duration)
        try outputVideoTrack.insertTimeRange(timeRange, of: sourceVideoTrack, at: .zero)
        try outputAudioTrack.insertTimeRange(timeRange, of: sourceAudioTrack, at: .zero)

        let exportSession = try XCTUnwrap(
            AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough)
        )
        try await exportSession.export(to: outputURL, as: .mov)
        return outputURL
    }

    private func writePulseAudioWAV(
        at url: URL,
        frameCount: Int,
        frameRateNumerator: Int32,
        frameRateDenominator: Int32,
        sampleRate: Int
    ) throws {
        let sampleCount = Int(
            (Double(frameCount) * Double(sampleRate) * Double(frameRateDenominator)
                / Double(frameRateNumerator)).rounded()
        )
        let payloadSize = sampleCount * MemoryLayout<Int16>.size
        var data = Data(count: 44 + payloadSize)
        data.withUnsafeMutableBytes { rawBuffer in
            let bytes = rawBuffer.bindMemory(to: UInt8.self)
            func writeUInt16(_ value: UInt16, at offset: Int) {
                bytes[offset] = UInt8(truncatingIfNeeded: value)
                bytes[offset + 1] = UInt8(truncatingIfNeeded: value >> 8)
            }
            func writeUInt32(_ value: UInt32, at offset: Int) {
                for byte in 0..<4 {
                    bytes[offset + byte] = UInt8(truncatingIfNeeded: value >> (byte * 8))
                }
            }
            for (offset, byte) in Array("RIFF".utf8).enumerated() { bytes[offset] = byte }
            writeUInt32(UInt32(payloadSize + 36), at: 4)
            for (offset, byte) in Array("WAVEfmt ".utf8).enumerated() { bytes[8 + offset] = byte }
            writeUInt32(16, at: 16)
            writeUInt16(1, at: 20)
            writeUInt16(1, at: 22)
            writeUInt32(UInt32(sampleRate), at: 24)
            writeUInt32(UInt32(sampleRate * MemoryLayout<Int16>.size), at: 28)
            writeUInt16(UInt16(MemoryLayout<Int16>.size), at: 32)
            writeUInt16(UInt16(MemoryLayout<Int16>.size * 8), at: 34)
            for (offset, byte) in Array("data".utf8).enumerated() { bytes[36 + offset] = byte }
            writeUInt32(UInt32(payloadSize), at: 40)
            for sample in 0..<sampleCount {
                let sampleInPulse = sample % sampleRate
                let pulseStart = sample - sampleInPulse
                let hasCompletePulse = pulseStart + sampleRate / 10 <= sampleCount
                let value: Int16
                if hasCompletePulse && sampleInPulse < sampleRate / 10 {
                    let phase = 2 * Double.pi * 1_000 * Double(sampleInPulse) / Double(sampleRate)
                    value = Int16(sin(phase) * 12_000)
                } else {
                    value = 0
                }
                let encoded = UInt16(bitPattern: value)
                writeUInt16(encoded, at: 44 + sample * MemoryLayout<Int16>.size)
            }
        }
        try data.write(to: url, options: .atomic)
    }

    private func decodeFrameMarkers(in asset: AVAsset, track: AVAssetTrack) async throws -> [Int] {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
        )
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw BackgroundBurnedExportRuntimeError.outputValidationFailed }
        reader.add(output)
        guard reader.startReading() else {
            throw reader.error ?? BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        var markers: [Int] = []
        while let sample = output.copyNextSampleBuffer() {
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sample),
                  CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly) == kCVReturnSuccess else {
                throw BackgroundBurnedExportRuntimeError.outputValidationFailed
            }
            defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
            guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
                throw BackgroundBurnedExportRuntimeError.outputValidationFailed
            }
            let width = CVPixelBufferGetWidth(pixelBuffer)
            let height = CVPixelBufferGetHeight(pixelBuffer)
            let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
            let pixels = baseAddress.assumingMemoryBound(to: UInt8.self)
            var marker = 0
            for bit in 0..<10 {
                let sourceX = 8 + bit * 16 + 4
                let x = min(width - 1, sourceX * width / 320)
                let y = min(height - 1, 12 * height / 180)
                let offset = y * bytesPerRow + x * 4
                let luminance = (Int(pixels[offset]) + Int(pixels[offset + 1]) + Int(pixels[offset + 2])) / 3
                if luminance > 128 {
                    marker |= 1 << bit
                }
            }
            markers.append(marker)
        }
        guard reader.status == .completed else {
            throw reader.error ?? BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        return markers
    }

    private func probeSourceVideoRange(
        at url: URL,
        range: BackgroundBurnedExportFrameRange,
        frameRateNumerator: Int32,
        frameRateDenominator: Int32
    ) async throws -> String {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
        )
        output.alwaysCopiesSampleData = true
        guard reader.canAdd(output) else {
            throw BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        reader.add(output)
        let start = CMTime(
            value: CMTimeValue(range.startFrame * Int(frameRateDenominator)),
            timescale: frameRateNumerator
        )
        let end = CMTime(
            value: CMTimeValue(range.endFrame * Int(frameRateDenominator)),
            timescale: frameRateNumerator
        )
        reader.timeRange = CMTimeRange(start: start, duration: CMTimeSubtract(end, start))
        guard reader.startReading() else {
            throw reader.error ?? BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        var timestamps: [String] = []
        while let sample = output.copyNextSampleBuffer() {
            let pts = CMSampleBufferGetPresentationTimeStamp(sample)
            timestamps.append("\(pts.value)/\(pts.timescale)=\(String(format: "%.9f", pts.seconds))")
        }
        guard reader.status == .completed else {
            throw reader.error ?? BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        return "range=\(range.startFrame)-\(range.endFrame) count=\(timestamps.count) "
            + "first=\(timestamps.prefix(4)) last=\(timestamps.suffix(4))"
    }

    private func writeFrameMarker(_ frame: Int, into pixels: UnsafeMutablePointer<UInt8>, bytesPerRow: Int) {
        for bit in 0..<10 {
            let shade: UInt8 = frame & (1 << bit) == 0 ? 0 : 255
            let xRange = (8 + bit * 16)..<(8 + bit * 16 + 8)
            for y in 8..<16 {
                for x in xRange {
                    let offset = y * bytesPerRow + x * 4
                    pixels[offset] = shade
                    pixels[offset + 1] = shade
                    pixels[offset + 2] = shade
                    pixels[offset + 3] = 255
                }
            }
        }
    }

    private func decodePulseAudio(
        in asset: AVAsset,
        track: AVAssetTrack
    ) async throws -> (duration: Double, pulseOnsets: [Double]) {
        let sampleRate = 48_000
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderAudioMixOutput(
            audioTracks: [track],
            audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
        )
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw BackgroundBurnedExportRuntimeError.outputValidationFailed }
        reader.add(output)
        guard reader.startReading() else {
            throw reader.error ?? BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        var samples: [Int16] = []
        while let sampleBuffer = output.copyNextSampleBuffer() {
            guard let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                throw BackgroundBurnedExportRuntimeError.outputValidationFailed
            }
            let byteCount = CMBlockBufferGetDataLength(dataBuffer)
            guard byteCount > 0, byteCount.isMultiple(of: MemoryLayout<Int16>.size) else {
                throw BackgroundBurnedExportRuntimeError.outputValidationFailed
            }
            var data = Data(repeating: 0, count: byteCount)
            let copyStatus = data.withUnsafeMutableBytes { destination in
                CMBlockBufferCopyDataBytes(
                    dataBuffer,
                    atOffset: 0,
                    dataLength: byteCount,
                    destination: destination.baseAddress!
                )
            }
            guard copyStatus == kCMBlockBufferNoErr else {
                throw BackgroundBurnedExportRuntimeError.outputValidationFailed
            }
            data.withUnsafeBytes { rawBuffer in
                let values = rawBuffer.bindMemory(to: Int16.self)
                samples.append(contentsOf: values.map(Int16.init(littleEndian:)))
            }
        }
        guard reader.status == .completed, !samples.isEmpty else {
            throw reader.error ?? BackgroundBurnedExportRuntimeError.outputValidationFailed
        }

        let windowSize = sampleRate / 200
        var pulseOnsets: [Double] = []
        var pulseActive = false
        for start in stride(from: 0, to: samples.count, by: windowSize) {
            let end = min(samples.count, start + windowSize)
            let meanSquare = samples[start..<end].reduce(into: 0.0) { sum, sample in
                let value = Double(sample)
                sum += value * value
            } / Double(end - start)
            let isPulse = sqrt(meanSquare) >= 1_500
            if isPulse && !pulseActive {
                pulseOnsets.append(Double(start) / Double(sampleRate))
            }
            pulseActive = isPulse
        }
        return (Double(samples.count) / Double(sampleRate), pulseOnsets)
    }
}

private actor BackgroundBurnedExportCheckpointGate {
    private var firstCheckpoint: BackgroundBurnedExportJob?
    private var arrivalContinuation: CheckedContinuation<BackgroundBurnedExportJob, Never>?
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func observe(_ job: BackgroundBurnedExportJob) async {
        guard firstCheckpoint == nil, !job.completedChunks.isEmpty else { return }
        firstCheckpoint = job
        arrivalContinuation?.resume(returning: job)
        arrivalContinuation = nil
        await withCheckedContinuation { continuation in
            releaseContinuation = continuation
        }
    }

    func waitForFirstCheckpoint() async -> BackgroundBurnedExportJob {
        if let firstCheckpoint { return firstCheckpoint }
        return await withCheckedContinuation { continuation in
            arrivalContinuation = continuation
        }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}
