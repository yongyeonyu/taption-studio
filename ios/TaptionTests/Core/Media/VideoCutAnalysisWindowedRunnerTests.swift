@preconcurrency import AVFoundation
import Foundation
import Testing
@_spi(Tuning) import TaptionCutAnalysisKit
@testable import Taption

@Suite(.serialized)
struct VideoCutAnalysisWindowedRunnerTests {
    @MainActor
    @Test(.timeLimit(.minutes(15)))
    func productionWindowSizesKeepAuthoredCutsAcrossBothSeams() async throws {
        let frameCount = 8_704
        let authoredCuts = [2_048, 4_096, 6_144, 8_192]
        let fps = 60_000.0 / 1_001
        let url = try await Self.makeFixture(
            fps: fps, frameCount: frameCount, cutFrames: authoredCuts
        )
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: frameCount,
            durationSeconds: Double(frameCount) * 1_001 / 60_000
        )
        let asset = AVURLAsset(url: url)
#if targetEnvironment(simulator)
        let isPhysicalDevice = false
#else
        let isPhysicalDevice = true
#endif
        // Reverse the order on the second pair; allocator/codec
        // warming must not silently become a claimed window-size improvement.
        for (iteration, contentFrames) in [4_096, 8_192, 8_192, 4_096].enumerated() {
            var memory = MemoryPeakAccumulator()
            memory.record(PlaybackResourceSampler.memoryOnlySample())
            let sampler = Task { @MainActor in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(50))
                    guard !Task.isCancelled else { break }
                    memory.record(PlaybackResourceSampler.memoryOnlySample())
                }
            }
            defer { sampler.cancel() }
            let collector = CutWindowCallbackRecorder()
            let costs = CutWindowCostRecorder()
            let started = ProcessInfo.processInfo.systemUptime
            let output = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: asset, metadata: metadata,
                level: CutAnalysisLevel(validating: 10), levelQualified: true,
                pacesForInteractionAndHeat: false,
                cancellationToken: CutAnalysisCancellationToken(),
                contentFrames: contentFrames,
                windowMeasured: { cost in
                    costs.append(cost)
                    print("OPT010B371_WINDOW frames=\(contentFrames) sequence=\(cost.sequence) wall_sec=\(cost.wallSeconds)")
                },
                boundaryResolved: { boundary, index in
                    await collector.append(frame: boundary.frame, index: index)
                }
            )
            let wallSeconds = ProcessInfo.processInfo.systemUptime - started
            sampler.cancel()
            await sampler.value
            memory.record(PlaybackResourceSampler.memoryOnlySample())
            let samples = costs.snapshot()
            #expect(output.result.detectedFrames == authoredCuts)
            #expect(await collector.frames == authoredCuts)
            #expect(await collector.indices == [0, 1, 2, 3])
            // Independent one-frame mutation: this must fail exact-frame parity.
            #expect(output.result.detectedFrames != [2_048, 4_095, 6_144, 8_192])
            #expect(output.result.totalFrames == frameCount)
            #expect(output.result.sourceFPS == fps)
            #expect(output.windowCount == (contentFrames == 4_096 ? 3 : 2))
            #expect(output.decodedFramesIncludingContext == (contentFrames == 4_096 ? 9_728 : 9_216))
            #expect(samples.count == output.windowCount)
            #expect(samples.allSatisfy { $0.window.ownedFrames.count <= contentFrames })
            #expect(memory.summary.sampleCount > 2)
            let metrics: [String: Any] = [
                "iteration": iteration + 1, "content_frames": contentFrames,
                "fixture_frames": frameCount, "fps": fps, "authored_cuts": authoredCuts,
                "detected_cuts": output.result.detectedFrames,
                "wall_sec": wallSeconds,
                "first_boundary_sec": await collector.firstPublicationElapsed ?? -1,
                "window_count": output.windowCount,
                "decoded_frames_with_context": output.decodedFramesIncludingContext,
                "maximum_window_frames": output.maximumDecodedWindowFrames,
                "window_wall_sec": samples.map(\.wallSeconds),
                "prepared_rss_sample_bytes": samples.map(\.preparedRSSBytes),
                "rss_start_bytes": memory.summary.startRSSBytes,
                "rss_sampled_peak_bytes": memory.summary.peakRSSBytes,
                "rss_end_bytes": memory.summary.endRSSBytes,
                "rss_sample_count": memory.summary.sampleCount,
                "rss_sample_period_ms": 50,
                "thermal_state": ProcessInfo.processInfo.thermalState.rawValue,
                "physical_device_evidence": isPhysicalDevice
            ]
            let data = try JSONSerialization.data(withJSONObject: metrics, options: [.sortedKeys])
            print("OPT010B371_METRIC " + String(decoding: data, as: UTF8.self))
        }
    }

    @Test func experimentalWindowSizeRequiresTheExplicitSupportedValue() {
        for environment in [[:], ["AISS_CUT_WINDOW_FRAMES": "4096"],
                            ["AISS_CUT_WINDOW_FRAMES": "120000"], ["AISS_CUT_WINDOW_FRAMES": "invalid"]] {
            #expect(VideoCutAnalysisWindow.configuredContentFrames(environment: environment) == 4_096)
        }
        #expect(VideoCutAnalysisWindow.configuredContentFrames(
            environment: ["AISS_CUT_WINDOW_FRAMES": "8192"]
        ) == 8_192)
    }

    @Test func largerWindowCandidateReducesContextWorkWithoutLosingFrameOwnership() throws {
        let baseline = try VideoCutAnalysisWindow.plan(totalFrames: 159_291)
        let candidate = try VideoCutAnalysisWindow.plan(totalFrames: 159_291, contentFrames: 8_192)
        #expect(baseline.reduce(0) { $0 + $1.decodedFrames.count } == 178_747)
        #expect(candidate.reduce(0) { $0 + $1.decodedFrames.count } == 169_019)
        #expect(candidate.count == 20)
        #expect(candidate.allSatisfy { $0.decodedFrames.count <= 8_704 })
        for frame in [1, 8_191, 8_192, 8_193, 16_383, 16_384, 159_290] {
            #expect(candidate.compactMap {
                $0.sourceFrame(forLocalFrame: frame - $0.decodedFrames.lowerBound)
            } == [frame])
        }
        #expect(candidate.reduce(0) { $0 + $1.ownedFrames.count } == 159_291)
    }

    @Test func longIPadSourceUsesBoundedWindowsWithoutDroppingFrames() throws {
        #expect(!VideoCutAnalysisWindow.requiresWindowing(totalFrames: 120_000))
        #expect(VideoCutAnalysisWindow.requiresWindowing(totalFrames: 120_001))
        let windows = try VideoCutAnalysisWindow.plan(totalFrames: 159_291)
        #expect(windows.count == 39)
        #expect(windows.first?.ownedFrames.lowerBound == 0)
        #expect(windows.last?.ownedFrames.upperBound == 159_291)
        #expect(windows.reduce(0) { $0 + $1.ownedFrames.count } == 159_291)
        #expect(windows.allSatisfy { $0.decodedFrames.count <= 4_608 })
        #expect(windows.allSatisfy { $0.decodedFrames.lowerBound.isMultiple(of: 64) })
        for (left, right) in zip(windows, windows.dropFirst()) {
            #expect(left.ownedFrames.upperBound == right.ownedFrames.lowerBound)
            #expect(left.decodedFrames.upperBound > right.ownedFrames.lowerBound)
            #expect(right.decodedFrames.lowerBound < left.ownedFrames.upperBound)
        }
    }

    @Test func seamOwnershipKeepsAdjacentCutsAndRejectsContextDuplicates() throws {
        let windows = try VideoCutAnalysisWindow.plan(totalFrames: 8_300)
        // Independent source-frame expectations, including the exact seam.
        for sourceFrame in [1, 4_095, 4_096, 4_097, 8_191, 8_192, 8_299] {
            let owners = windows.compactMap {
                $0.sourceFrame(forLocalFrame: sourceFrame - $0.decodedFrames.lowerBound)
            }
            #expect(owners == [sourceFrame])
        }
        #expect(windows.flatMap { window in
            [0, 8_300].compactMap {
                window.sourceFrame(forLocalFrame: $0 - window.decodedFrames.lowerBound)
            }
        }.isEmpty)
        #expect(windows[1].sourceFrame(forLocalFrame: 1) == nil)
    }

    @Test func hugeSourcePlanningDoesNotMaterializeEveryWindow() throws {
        let windows = try VideoCutAnalysisWindow.plan(totalFrames: Int.max)
        #expect(windows.count == (Int.max - 1) / 4_096 + 1)
        #expect(windows.first?.ownedFrames.lowerBound == 0)
        #expect(windows.last?.ownedFrames.upperBound == Int.max)
        #expect(try #require(windows.last).decodedFrames.count <= 4_608)
    }

    @Test func ntscWindowTimesKeepTheExactSourceFrameClock() throws {
        let time = try VideoCutAnalysisWindow.time(frame: 159_291, fps: 60_000.0 / 1_001)
        #expect(time.value == 159_450_291)
        #expect(time.timescale == 60_000)
        let oneFrame = try VideoCutAnalysisWindow.time(frame: 1, fps: 60_000.0 / 1_001)
        #expect(oneFrame.value == 1_001)
        #expect(throws: CutAnalysisError.self) {
            try VideoCutAnalysisWindow.time(frame: 1, fps: .nan)
        }
        #expect(throws: CutAnalysisError.self) {
            try VideoCutAnalysisWindow.plan(totalFrames: 159_291, contentFrames: 120_000)
        }
    }

    @Test func cancelledLongSourceDoesNotStartReadingOrPublishCuts() async throws {
        let token = CutAnalysisCancellationToken()
        token.cancel()
        do {
            _ = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: AVURLAsset(url: URL(fileURLWithPath: "/nonexistent/cancelled.mov")),
                metadata: CutAnalysisSourceMetadata(
                    sourceFPS: 60, totalFrames: 159_291, durationSeconds: 2_654.85
                ),
                level: CutAnalysisLevel(validating: 0), levelQualified: true,
                pacesForInteractionAndHeat: false, cancellationToken: token,
                boundaryResolved: { _, _ in Issue.record("cancelled run published a cut") }
            )
            Issue.record("cancelled run succeeded")
        } catch {
            #expect((error as? CutAnalysisError) == .cancelled)
        }
    }

    @Test func encodedCutsCrossWindowSeamsAtTheirOriginalFrames() async throws {
        let url = try await Self.makeFixture(fps: 60_000.0 / 1_001)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: 60_000.0 / 1_001, totalFrames: 384,
            durationSeconds: 384 * 1_001.0 / 60_000
        )
        let asset = AVURLAsset(url: url)
        let analyzer = try TaptionCutAnalyzer()
        let cache = try await analyzer.prepare(
            source: CutAnalysisAssetSource(asset: asset, metadata: metadata)
        )
        for rawLevel in [-10, 0, 10] {
            let level = try CutAnalysisLevel(validating: rawLevel)
            let baseline = try await analyzer.analyze(prepared: cache, level: level)
            // Lower precision may deliberately omit a cut. Keep parity at each
            // level and independent positive ground truth at maximum precision.
            #expect(Set(baseline.detectedFrames).isSubset(of: [128, 256]))
            if rawLevel == 10 { #expect(baseline.detectedFrames == [128, 256]) }
            let collector = CutWindowCallbackRecorder()
            let costs = CutWindowCostRecorder()
            let windowed = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: asset, metadata: metadata, level: level,
                levelQualified: rawLevel != 0, pacesForInteractionAndHeat: false,
                cancellationToken: CutAnalysisCancellationToken(),
                contentFrames: 128, contextFrames: 64,
                windowMeasured: { costs.append($0) },
                boundaryResolved: { boundary, index in
                    await collector.append(frame: boundary.frame, index: index)
                }
            )
            #expect(windowed.result.detectedFrames == baseline.detectedFrames)
            #expect(windowed.result.totalFrames == 384)
            #expect(windowed.result.decodedFrameCount == 384)
            #expect(windowed.result.sourceFPS == metadata.sourceFPS)
            #expect(windowed.maximumDecodedWindowFrames <= 256)
            #expect(await collector.frames == baseline.detectedFrames)
            #expect(await collector.indices == Array(baseline.detectedFrames.indices))
            let samples = costs.snapshot()
            #expect(samples.map(\.sequence) == [1, 2, 3])
            #expect(samples.map { $0.window.ownedFrames } == [0..<128, 128..<256, 256..<384])
            #expect(samples.map { $0.result.decodedFrameCount } == [192, 256, 192])
            #expect(samples.allSatisfy { $0.wallSeconds >= 0 && $0.preparedRSSBytes > 0 })
        }
    }

    @Test func missingSamplesAtWindowStartsPreserveOriginalCutFrames() async throws {
        let url = try await Self.makeFixture(fps: 60_000.0 / 1_001, omittedFrames: [64, 192])
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let result = try await VideoCutAnalysisWindowedRunner.analyze(
            asset: AVURLAsset(url: url),
            metadata: CutAnalysisSourceMetadata(
                sourceFPS: 60_000.0 / 1_001, totalFrames: 384,
                durationSeconds: 384 * 1_001.0 / 60_000
            ),
            level: CutAnalysisLevel(validating: 10), levelQualified: true,
            pacesForInteractionAndHeat: false,
            cancellationToken: CutAnalysisCancellationToken(),
            contentFrames: 128, contextFrames: 64
        )
        #expect(result.result.detectedFrames == [128, 256])
        #expect(result.result.decodedFrameCount == 384)
    }

    @Test func nonzeroTrackStartUsesTheOriginalFirstPresentationClock() async throws {
        let url = try await Self.makeFixture(fps: 30)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let shifted = AVMutableComposition()
        let target = try #require(shifted.addMutableTrack(
            withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid
        ))
        try target.insertTimeRange(
            CMTimeRange(start: .zero, duration: CMTime(value: 384, timescale: 30)),
            of: track, at: CMTime(value: 1, timescale: 1)
        )
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: 30, totalFrames: 414, durationSeconds: 13.8
        )
        let level = try CutAnalysisLevel(validating: 10)
        let baseline = try await TaptionCutAnalyzer().analyze(
            source: CutAnalysisAssetSource(asset: shifted, metadata: metadata), level: level
        )
        // The composition includes the initial one-second empty edit. Its
        // reader emits that gap, so the two authored cuts are at 158 and 286.
        #expect(baseline.detectedFrames.contains(158))
        #expect(baseline.detectedFrames.contains(286))
        #expect(Set(baseline.detectedFrames).isSubset(of: [30, 158, 286]))
        let result = try await VideoCutAnalysisWindowedRunner.analyze(
            asset: shifted, metadata: metadata, level: level, levelQualified: true,
            pacesForInteractionAndHeat: false,
            cancellationToken: CutAnalysisCancellationToken(),
            contentFrames: 128, contextFrames: 64
        )
        #expect(result.result.detectedFrames == baseline.detectedFrames)
    }

    @Test func cancellationAfterFirstWindowStopsLaterPublication() async throws {
        let url = try await Self.makeFixture(fps: 30)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let token = CutAnalysisCancellationToken()
        let collector = CutWindowCallbackRecorder()
        do {
            _ = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: AVURLAsset(url: url),
                metadata: CutAnalysisSourceMetadata(
                    sourceFPS: 30, totalFrames: 384, durationSeconds: 12.8
                ),
                level: CutAnalysisLevel(validating: 10), levelQualified: true,
                pacesForInteractionAndHeat: false, cancellationToken: token,
                contentFrames: 128, contextFrames: 64,
                boundaryResolved: { boundary, index in
                    await collector.append(frame: boundary.frame, index: index)
                    token.cancel()
                }
            )
            Issue.record("cancelled run succeeded")
        } catch {
            #expect((error as? CutAnalysisError) == .cancelled)
        }
        #expect(await collector.frames == [128])
    }

    private static func makeFixture(
        fps: Double, omittedFrames: Set<Int> = [], frameCount: Int = 384,
        cutFrames: [Int] = [128, 256]
    ) async throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("cut-windows-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("cuts.mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 160, AVVideoHeightKey: 96,
            AVVideoCompressionPropertiesKey: [AVVideoMaxKeyFrameIntervalKey: 30]
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 160,
                kCVPixelBufferHeightKey as String: 96
            ]
        )
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<frameCount {
            if omittedFrames.contains(frame) { continue }
            while !input.isReadyForMoreMediaData {
                try Task.checkCancellation()
                guard writer.status == .writing else {
                    throw writer.error ?? NSError(domain: "fixture", code: 1)
                }
                try await Task.sleep(for: .milliseconds(2))
            }
            var buffer: CVPixelBuffer?
            let status = CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool), &buffer)
            #expect(status == kCVReturnSuccess)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            let base = try #require(CVPixelBufferGetBaseAddress(pixels))
                .assumingMemoryBound(to: UInt8.self)
            let rowBytes = CVPixelBufferGetBytesPerRow(pixels)
            let scene = cutFrames.filter { $0 <= frame }.count % 3
            for y in 0..<96 {
                for x in 0..<160 {
                    let offset = y * rowBytes + x * 4
                    let value: UInt8 = ((x / (5 + scene * 3) + y / (7 + scene * 2)) % 2 == 0)
                        ? UInt8(30 + scene * 40) : UInt8(225 - scene * 30)
                    base[offset] = scene == 0 ? value : UInt8(255 - value)
                    base[offset + 1] = scene == 1 ? value : UInt8(value / 3)
                    base[offset + 2] = scene == 2 ? value : UInt8(value / 4)
                    base[offset + 3] = 255
                }
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            #expect(adaptor.append(
                pixels, withPresentationTime: try VideoCutAnalysisWindow.time(frame: frame, fps: fps)
            ))
        }
        writer.endSession(atSourceTime: try VideoCutAnalysisWindow.time(frame: frameCount, fps: fps))
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)
        if let error = writer.error { throw error }
        return url
    }
}

private actor CutWindowCallbackRecorder {
    private let startedAt = ProcessInfo.processInfo.systemUptime
    var frames: [Int] = []
    var indices: [Int] = []
    var firstPublicationElapsed: TimeInterval?
    func append(frame: Int, index: Int) {
        if firstPublicationElapsed == nil {
            firstPublicationElapsed = ProcessInfo.processInfo.systemUptime - startedAt
        }
        frames.append(frame)
        indices.append(index)
    }
}

private final class CutWindowCostRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [VideoCutAnalysisWindowedRunner.WindowCost] = []
    func append(_ value: VideoCutAnalysisWindowedRunner.WindowCost) {
        lock.lock()
        defer { lock.unlock() }
        values.append(value)
    }
    func snapshot() -> [VideoCutAnalysisWindowedRunner.WindowCost] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}
