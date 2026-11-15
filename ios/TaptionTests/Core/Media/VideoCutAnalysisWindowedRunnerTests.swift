@preconcurrency import AVFoundation
import Foundation
import Testing
import Photos
import os
@_spi(Tuning) import TaptionCutAnalysisKit
@testable import Taption

@Suite(.serialized)
struct VideoCutAnalysisWindowedRunnerTests {
    @MainActor
    @Test(.timeLimit(.minutes(10)), .enabled(if: FileManager.default.fileExists(
        atPath: NSHomeDirectory() + "/Documents/CUT010F378/validation-input.json"
    )))
    func ownerMotionReviewUsesOriginalFramesAndKeepsTrueCut() async throws {
        struct Input: Decodable {
            let photosID: String
            let fps: Double
            let totalFrames: Int
            let duration: Double
            let motionFrames: [Int]
            let rejectedFrames: [Int]
            let referenceFrames: [Int]
        }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CUT010F378")
        let input = try JSONDecoder().decode(Input.self, from: Data(contentsOf:
            folder.appendingPathComponent("validation-input.json")))
        #expect(input.referenceFrames.contains(2177))
        #expect(input.referenceFrames.contains(2030))
        let photo = try #require(PHAsset.fetchAssets(
            withLocalIdentifiers: [input.photosID], options: nil
        ).firstObject)
        let asset: AVAsset = try await withCheckedThrowingContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.version = .original
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestAVAsset(forVideo: photo, options: options) { asset, _, info in
                if let asset { continuation.resume(returning: asset) }
                else { continuation.resume(throwing: info?[PHImageErrorKey] as? Error
                    ?? NSError(domain: "OwnerMotionReview", code: 1)) }
            }
        }
        let review = VideoCutMotionBoundaryReview(sourceFPS: input.fps, totalFrames: input.totalFrames) { frame in
            await VideoCutBoundaryBackgroundDetector.motionVerificationSamples(
                in: asset, frame: frame, fps: input.fps, totalFrames: input.totalFrames,
                duration: input.duration
            )
        }
        var observations: [[String: Any]] = []
        var actualRejected: [Int] = []
        for frame in [2030] + input.motionFrames {
            let start = ProcessInfo.processInfo.systemUptime
            let result = await review.review(frame: frame)
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            #expect(result.status != .refinePending)
            #expect(result.frame == frame)
            if result.status == .rejected { actualRejected.append(frame) }
            observations.append([
                "frame": frame, "status": result.status.rawValue,
                "reason": result.rejectionReason?.rawValue ?? "", "elapsed_sec": elapsed
            ])
        }
        #expect(actualRejected.sorted() == input.rejectedFrames.sorted())
        let final = await review.acceptedFrames(input.referenceFrames)
        #expect(final == input.referenceFrames.filter { !input.rejectedFrames.contains($0) })
        #expect(final.contains(2030))
        #expect(!final.contains(2177))
        let verdict: [String: Any] = [
            "observations": observations, "rejected_frames": actualRejected.sorted(),
            "reference_count": input.referenceFrames.count, "accepted_frames": final,
            "full_analysis_rerun": false
        ]
        try JSONSerialization.data(withJSONObject: verdict, options: [.prettyPrinted, .sortedKeys])
            .write(to: folder.appendingPathComponent("motion-review-verdict.json"), options: .atomic)
    }

    @Test func incrementalDefaultKeepsSmallInputsAndBoundedBaselineWithinCacheLimit() {
        #expect(VideoCutAnalysisWindow.requiresWindowing(totalFrames: 107_669))
        #expect(VideoCutAnalysisWindow.requiresWindowing(totalFrames: 107_669,
            environment: ["AISS_CUT_WINDOW_MODE": "bounded"]))
        #expect(!VideoCutAnalysisWindow.requiresWindowing(totalFrames: 4_096,
            environment: ["AISS_CUT_WINDOW_MODE": "bounded"]))
        #expect(VideoCutAnalysisWindow.requiresWindowing(totalFrames: 107_669,
            environment: ["AISS_CUT_WINDOW_MODE": "invalid"]))
        #expect(!VideoCutAnalysisWindow.requiresWindowing(totalFrames: 107_669,
            environment: ["AISS_CUT_WINDOW_MODE": "whole_cache"]))
        #expect(!VideoCutAnalysisWindow.requiresWindowing(totalFrames: 4_096))
        #expect(VideoCutAnalysisWindow.requiresWindowing(totalFrames: 4_097))
        #expect(VideoCutAnalysisWindow.requiresWindowing(totalFrames: 159_291,
            environment: ["AISS_CUT_WINDOW_MODE": "whole_cache"]))
    }

    /// Opt-in evidence capture. Input identifies one owner-approved Photos asset;
    /// no library enumeration or project edits are performed.
    @MainActor
    @Test(.timeLimit(.minutes(15)), .enabled(if: FileManager.default.fileExists(
        atPath: NSHomeDirectory() + "/Documents/CUT010E377/input.json"
    )))
    func captureOwnerRecoveryRegion() async throws {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CUT010E377")
        let inputURL = folder.appendingPathComponent("input.json")
        #expect(FileManager.default.fileExists(atPath: inputURL.path))
        struct Input: Decodable { let photosID: String; let centerFrame: Int; let fps: Double }
        let input = try JSONDecoder().decode(Input.self, from: Data(contentsOf: inputURL))
        let photo = try #require(PHAsset.fetchAssets(withLocalIdentifiers: [input.photosID], options: nil).firstObject)
        let asset: AVAsset = try await withCheckedThrowingContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.version = .original
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            PHImageManager.default().requestAVAsset(forVideo: photo, options: options) { asset, _, info in
                if let asset { continuation.resume(returning: asset) }
                else { continuation.resume(throwing: info?[PHImageErrorKey] as? Error
                    ?? NSError(domain: "OwnerRecoveryRegion", code: 1)) }
            }
        }
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 32,
            kCVPixelBufferHeightKey as String: 18
        ])
        reader.add(output)
        reader.timeRange = CMTimeRange(
            start: FrameTimeQuantizer.cmTime(for: max(0, input.centerFrame - 120), fps: input.fps),
            end: FrameTimeQuantizer.cmTime(for: input.centerFrame + 121, fps: input.fps)
        )
        #expect(reader.startReading())
        var rows: [[String: Any]] = []
        while let buffer = output.copyNextSampleBuffer() {
            let pixels = try #require(CMSampleBufferGetImageBuffer(buffer))
            CVPixelBufferLockBaseAddress(pixels, .readOnly)
            let width = CVPixelBufferGetWidth(pixels), height = CVPixelBufferGetHeight(pixels)
            let stride = CVPixelBufferGetBytesPerRow(pixels)
            let base = try #require(CVPixelBufferGetBaseAddress(pixels)).assumingMemoryBound(to: UInt8.self)
            var luma: [Double] = []
            for y in 0..<height {
                for x in 0..<width {
                    let offset = y * stride + x * 4
                    luma.append((0.2126 * Double(base[offset + 2])
                        + 0.7152 * Double(base[offset + 1]) + 0.0722 * Double(base[offset])) / 255)
                }
            }
            CVPixelBufferUnlockBaseAddress(pixels, .readOnly)
            rows.append([
                "frame": FrameTimeQuantizer.frame(for: CMSampleBufferGetPresentationTimeStamp(buffer), fps: input.fps),
                "width": width, "height": height, "luma": luma
            ])
        }
        #expect(reader.status == .completed)
        #expect(rows.count >= 240)
        try JSONSerialization.data(withJSONObject: rows).write(
            to: folder.appendingPathComponent("recovery-region-luma.json"), options: .atomic
        )
        let export = try #require(AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough))
        export.timeRange = reader.timeRange
        let destination = folder.appendingPathComponent("recovery-region-\(UUID().uuidString).mov")
        try await export.export(to: destination, as: .mov)
        print("CUT010E377_REGION frames=\(rows.count) file=\(destination.lastPathComponent)")
        let bounded = AVMutableComposition()
        let boundedTrack = try #require(bounded.addMutableTrack(
            withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid
        ))
        try boundedTrack.insertTimeRange(reader.timeRange, of: track, at: .zero)
        let result = await VideoCutBoundaryBackgroundDetector.detectPreciseClipCuts(
            in: bounded, fps: input.fps, totalFrames: 241,
            duration: Double(241) / input.fps, precisionStep: 10, recoverySeedFrames: [120]
        )
        #expect(!result.frames.contains(where: { (119...121).contains($0) }))
        #expect(result.verificationResults.contains(where: {
            (119...121).contains($0.frame) && $0.rejectionReason == .transientIlluminationVeto
        }))
        let verdict: [String: Any] = [
            "source_center_frame": input.centerFrame, "source_fps": input.fps,
            "samples": rows.count, "detected_local_frames": result.frames,
            "rejections": result.verificationResults.map { ["frame": String($0.frame),
                "status": $0.status.rawValue, "reason": $0.rejectionReason?.rawValue ?? ""] }
        ]
        try JSONSerialization.data(withJSONObject: verdict).write(
            to: folder.appendingPathComponent("recovery-region-verdict.json"), options: .atomic
        )
    }

    @MainActor
    @Test(.timeLimit(.minutes(30)))
    func wholeCacheAndBoundedWindowsPreserveCutsInReversedOrder() async throws {
        let frameCount = 8_704, cuts = [2_048, 4_096, 6_144, 8_192]
        let fps = 60_000.0 / 1_001
        let url = try await Self.makeFixture(fps: fps, frameCount: frameCount, cutFrames: cuts)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let asset = AVURLAsset(url: url)
        let metadata = CutAnalysisSourceMetadata(sourceFPS: fps, totalFrames: frameCount,
            durationSeconds: Double(frameCount) / fps)
        let level = try CutAnalysisLevel(validating: 10)
        for (iteration, bounded) in [false, true, true, false].enumerated() {
            let cooldownStarted = ProcessInfo.processInfo.systemUptime
#if !targetEnvironment(simulator)
            // Sustained developer-test load can trigger an OS thermal kill.
            // Rest outside the timed interval and admit only a nominal start.
            if iteration > 0 { try await Task.sleep(for: .seconds(120)) }
            for _ in 0..<24 where ProcessInfo.processInfo.thermalState != .nominal {
                try await Task.sleep(for: .seconds(5))
            }
            try #require(ProcessInfo.processInfo.thermalState == .nominal)
#endif
            let cooldownSeconds = ProcessInfo.processInfo.systemUptime - cooldownStarted
            let startingThermalState = ProcessInfo.processInfo.thermalState.rawValue
            let collector = CutWindowCallbackRecorder()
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
            let started = ProcessInfo.processInfo.systemUptime
            let result: CutAnalysisResult
            let publish: CutBoundaryResolvedHandler = { boundary, index in
                await collector.append(frame: boundary.frame, index: index)
            }
            if bounded {
                result = try await VideoCutAnalysisWindowedRunner.analyze(
                    asset: asset, metadata: metadata, level: level, levelQualified: false,
                    pacesForInteractionAndHeat: false, cancellationToken: CutAnalysisCancellationToken(),
                    boundaryResolved: publish
                ).result
            } else {
                let analyzer = try TaptionCutAnalyzer()
                let cache = try await analyzer.prepare(source: CutAnalysisAssetSource(asset: asset, metadata: metadata))
                result = try await analyzer.analyze(prepared: cache, level: level, boundaryResolved: publish)
            }
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            sampler.cancel()
            await sampler.value
            memory.record(PlaybackResourceSampler.memoryOnlySample())
            #expect(result.detectedFrames == cuts)
            #expect(await collector.frames == cuts)
            #expect(result.detectedFrames != [2_048, 4_095, 6_144, 8_192])
            let metrics: [String: Any] = [
                "iteration": iteration + 1, "bounded": bounded, "precision": 10,
                "level_qualified": false, "fixture_frames": frameCount, "fps": fps,
                "detected_cuts": result.detectedFrames, "wall_sec": elapsed,
                "first_boundary_sec": await collector.firstPublicationElapsed ?? -1,
                "rss_sampled_peak_bytes": memory.summary.peakRSSBytes,
                "rss_samples": memory.summary.sampleCount, "rss_sample_period_ms": 50,
                "cooldown_sec": cooldownSeconds, "starting_thermal_state": startingThermalState,
                "thermal_state": ProcessInfo.processInfo.thermalState.rawValue
            ]
            let data = try JSONSerialization.data(withJSONObject: metrics, options: [.sortedKeys])
            print("CUT010E377_AB \(String(decoding: data, as: UTF8.self))")
        }
    }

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
        #expect(VideoCutAnalysisWindow.requiresWindowing(totalFrames: 120_000))
        #expect(!VideoCutAnalysisWindow.requiresWindowing(totalFrames: 120_000,
            environment: ["AISS_CUT_WINDOW_MODE": "whole_cache"]))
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
            let priorityIndex = OSAllocatedUnfairLock(initialState: 0)
            let priorities: [TaskPriority] = [.background, .userInitiated, .background]
            let windowed = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: asset, metadata: metadata, level: level,
                levelQualified: rawLevel != 0, pacesForInteractionAndHeat: false,
                cancellationToken: CutAnalysisCancellationToken(),
                contentFrames: 128, contextFrames: 64,
                priorityProvider: {
                    priorityIndex.withLock { index in
                        defer { index += 1 }
                        return priorities[index]
                    }
                },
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
            #expect(samples.map(\.requestedPriority) == priorities)
            #expect(samples.map(\.actualPriority) == priorities)
            #expect(samples.map { $0.window.ownedFrames } == [0..<128, 128..<256, 256..<384])
            #expect(samples.map { $0.result.decodedFrameCount } == [192, 256, 192])
            #expect(samples.allSatisfy { $0.wallSeconds >= 0 && $0.preparedRSSBytes > 0 })
        }
    }

    @Test func pressuredExecutionUnitsKeepVADOwnershipAndAlignedContext() throws {
        let inspection = VideoCutAnalysisInspectionPlan(
            totalFrames: 8_300, ranges: [31..<3_100, 3_400..<8_300]
        )
        let plan = try VideoCutAnalysisWindow.plan(
            totalFrames: 8_300, contextFrames: 64, inspection: inspection
        )
        var units: [VideoCutAnalysisWindow] = []
        for window in plan {
            var start = window.ownedFrames.lowerBound
            while start < window.ownedFrames.upperBound {
                let unit = window.executionUnit(
                    startingAt: start, contentFrames: 2_048, totalFrames: 8_300,
                    contextFrames: 64
                )
                units.append(unit)
                start = unit.ownedFrames.upperBound
            }
        }
        #expect(units.map(\.ownedFrames) == [31..<2_079, 2_079..<3_100,
            3_400..<4_096, 4_096..<6_144, 6_144..<8_192, 8_192..<8_300])
        let actual = units.flatMap { Array($0.ownedFrames) }
        let expected = Array(31..<3_100) + Array(3_400..<8_300)
        #expect(actual == expected)
        #expect(Set(actual).count == expected.count)
        #expect(!actual.contains(3_200))
        #expect(units.allSatisfy { $0.decodedFrames.lowerBound.isMultiple(of: 64)
            && $0.decodedFrames.count <= 2_048 + 2 * 64 + 63 })
        for unit in units {
            for frame in unit.ownedFrames {
                #expect(unit.sourceFrame(forLocalFrame: frame - unit.decodedFrames.lowerBound) == frame)
            }
            #expect(unit.sourceFrame(forLocalFrame:
                unit.ownedFrames.upperBound - unit.decodedFrames.lowerBound) == nil)
        }
    }

    @Test(.timeLimit(.minutes(10)))
    func unitsRunningSideBySidePublishTheSameCutsInTheSameOrderAsOneAtATime() async throws {
        let fps = 60_000.0 / 1_001
        let frames = 4_352
        let authoredCuts = [1_024, 2_048, 4_096]
        let url = try await Self.makeFixture(fps: fps, frameCount: frames, cutFrames: authoredCuts)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: frames, durationSeconds: Double(frames) / fps
        )
        let asset = AVURLAsset(url: url)
        let level = try CutAnalysisLevel(validating: 10)
        func run(width: Int) async throws -> (
            VideoCutAnalysisWindowedRunner.Output, [VideoCutAnalysisWindowedRunner.WindowCost],
            [Int], [Int], [Double]
        ) {
            let costs = CutWindowCostRecorder()
            let callbacks = CutWindowCallbackRecorder()
            let progressValues = OSAllocatedUnfairLock(initialState: [Double]())
            let output = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: asset, metadata: metadata, level: level,
                levelQualified: true, pacesForInteractionAndHeat: false,
                cancellationToken: CutAnalysisCancellationToken(),
                contentFrames: 1_024,
                concurrentUnitsProvider: { width },
                progress: { _, fraction in progressValues.withLock { $0.append(fraction) } },
                windowMeasured: { costs.append($0) },
                boundaryResolved: { boundary, index in
                    await callbacks.append(frame: boundary.frame, index: index)
                }
            )
            return (
                output, costs.snapshot(), await callbacks.frames, await callbacks.indices,
                progressValues.withLock { $0 }
            )
        }
        let (serial, serialCosts, serialFrames, serialIndices, _) = try await run(width: 1)
        let (wide, wideCosts, wideFrames, wideIndices, wideProgress) = try await run(width: 4)
        #expect(serial.result.detectedFrames == authoredCuts)
        #expect(wide.result.boundaries == serial.result.boundaries)
        #expect(wideFrames == serialFrames && wideFrames == authoredCuts)
        #expect(wideIndices == serialIndices)
        #expect(wide.windowCount == 5 && serial.windowCount == 5)
        #expect(wideCosts.map(\.sequence) == [1, 2, 3, 4, 5])
        #expect(wideCosts.map { $0.window.ownedFrames } == serialCosts.map { $0.window.ownedFrames })
        #expect(wide.recoverySeedFrames == serial.recoverySeedFrames)
        #expect(wide.decodedFramesIncludingContext == serial.decodedFramesIncludingContext)
        #expect(wideProgress.allSatisfy { $0 >= 0 && $0 <= 1.000_001 })
        func units(_ priority: TaskPriority, gigabytes: Double) -> Int {
            VideoCutAnalysisExecutionPolicy.concurrentUnits(
                priority: priority, physicalMemoryBytes: UInt64(gigabytes * 1_073_741_824)
            )
        }
        // Devices report slightly less than their nominal memory.
        #expect(units(.userInitiated, gigabytes: 15.5) == 4)
        #expect(units(.userInitiated, gigabytes: 7.5) == 4)
        #expect(units(.userInitiated, gigabytes: 5.6) == 2)
        #expect(units(.userInitiated, gigabytes: 3.7) == 1)
        #expect(units(.utility, gigabytes: 15.5) == 1)
        #expect(units(.background, gigabytes: 15.5) == 1)
    }

    @Test(.timeLimit(.minutes(10)))
    func pressuredRunRecoversInsideTheOriginalWindowAndKeepsAuthoredNTSCFrames() async throws {
        let fps = 60_000.0 / 1_001
        let frames = 4_352
        let authoredCuts = [1_024, 2_048, 4_096]
        let url = try await Self.makeFixture(fps: fps, frameCount: frames, cutFrames: authoredCuts)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: frames, durationSeconds: Double(frames) / fps
        )
        let asset = AVURLAsset(url: url)
        let level = try CutAnalysisLevel(validating: 10)
        let baseline = try await VideoCutAnalysisWindowedRunner.analyze(
            asset: asset, metadata: metadata, level: level,
            levelQualified: true, pacesForInteractionAndHeat: false,
            cancellationToken: CutAnalysisCancellationToken()
        )
        #expect(baseline.result.detectedFrames == authoredCuts)
        #expect(baseline.windowCount == 2)
        let costs = CutWindowCostRecorder()
        let callbacks = CutWindowCallbackRecorder()
        let progressValues = OSAllocatedUnfairLock(initialState: [Double]())
        let nextPriority = OSAllocatedUnfairLock(initialState: TaskPriority.background)
        let started = ProcessInfo.processInfo.systemUptime
        let output = try await VideoCutAnalysisWindowedRunner.analyze(
            asset: asset, metadata: metadata, level: level,
            levelQualified: true, pacesForInteractionAndHeat: false,
            cancellationToken: CutAnalysisCancellationToken(),
            priorityProvider: { nextPriority.withLock { $0 } },
            progress: { _, fraction in progressValues.withLock { $0.append(fraction) } },
            windowMeasured: { cost in
                costs.append(cost)
                // Deterministic governor recovery after the first pressured
                // unit, before the original 4,096-frame window ends.
                nextPriority.withLock { $0 = cost.sequence == 1 ? .userInitiated : .background }
            },
            boundaryResolved: { boundary, index in
                await callbacks.append(frame: boundary.frame, index: index)
            }
        )
        let samples = costs.snapshot()
        #expect(samples.map { $0.window.ownedFrames } == [0..<2_048, 2_048..<4_096, 4_096..<4_352])
        #expect(samples.map(\.sequence) == [1, 2, 3])
        #expect(samples.map(\.actualPriority) == [.background, .userInitiated, .background])
        #expect(output.result.detectedFrames == authoredCuts)
        #expect(output.result.detectedFrames == baseline.result.detectedFrames)
        // A one-frame mutation must not satisfy the original-frame oracle.
        #expect(output.result.detectedFrames != [1_024, 2_049, 4_096])
        #expect(await callbacks.frames == authoredCuts)
        #expect(await callbacks.indices == [0, 1, 2])
        #expect(output.result.sourceFPS == fps && output.result.totalFrames == frames)
        #expect(output.result.decodedFrameCount == frames)
        #expect(output.windowCount == 3)
        #expect(output.decodedFramesIncludingContext == 5_376)
        #expect(baseline.decodedFramesIncludingContext == 4_864)
        #expect(output.maximumDecodedWindowFrames <= baseline.maximumDecodedWindowFrames)
        let fractions = progressValues.withLock { $0 }
        #expect(!fractions.isEmpty)
        #expect(zip(fractions, fractions.dropFirst()).allSatisfy { $0.0 <= $0.1 })
        #expect(fractions.last == 1)
        let metrics: [String: Any] = [
            "fixture_frames": frames, "source_fps": fps, "authored_cut_frames": authoredCuts,
            "detected_cut_frames": output.result.detectedFrames,
            "baseline_decoded_frames_with_context": baseline.decodedFramesIncludingContext,
            "adaptive_decoded_frames_with_context": output.decodedFramesIncludingContext,
            "adaptive_wall_sec": ProcessInfo.processInfo.systemUptime - started,
            "priority_recovery_owned_frame": samples[1].window.ownedFrames.lowerBound,
            "physical_device_evidence": false
        ]
        print("QOP013G453_METRIC " + String(decoding: try JSONSerialization.data(
            withJSONObject: metrics, options: [.sortedKeys]
        ), as: UTF8.self))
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

    @Test func vadInspectionSkipsInteriorDecodeAndKeepsEdgeCuts() async throws {
        let fps = 30.0
        let cutFrames = [120, 330, 1024, 1680, 1920]
        let url = try await Self.makeFixture(fps: fps, frameCount: 2048, cutFrames: cutFrames)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let asset = AVURLAsset(url: url)
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: 2048, durationSeconds: 2048 / fps
        )
        let speech = [WaveformSpeechRange(start: 10, end: 57)]
        // Display step -1 (engine -8) inspects VAD edge bands only; the
        // default step also inspects each speech midpoint (frame 1024 here).
        let selected = VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: 2048, fps: fps, precisionStep: -8,
            speechRanges: speech, hasCompletedVAD: true
        )
        var runs: [[String: Any]] = []
        for gated in [false, true, true, false] {
            let start = ProcessInfo.processInfo.systemUptime
            let recorder = CutWindowCallbackRecorder()
            let output = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: asset, metadata: metadata, level: CutAnalysisLevel(validating: 5),
                levelQualified: false, pacesForInteractionAndHeat: false,
                cancellationToken: CutAnalysisCancellationToken(),
                inspection: gated ? selected : nil,
                boundaryResolved: { cut, index in await recorder.append(frame: cut.frame, index: index) }
            )
            let expected = gated ? cutFrames.filter(selected.contains) : cutFrames
            #expect(output.result.detectedFrames == expected)
            #expect(await recorder.frames == expected)
            #expect(output.result.totalFrames == metadata.totalFrames)
            #expect(output.result.sourceFPS == fps)
            #expect(output.result.decodedFrameCount == (gated ? selected.inspectedFrameCount : 2048))
            #expect(output.recoverySeedFrames.allSatisfy { !gated || selected.contains($0) })
            if gated { #expect(output.decodedFramesIncludingContext < 2048) }
            runs.append([
                "gated": gated, "wall_sec": ProcessInfo.processInfo.systemUptime - start,
                "first_boundary_sec": await recorder.firstPublicationElapsed ?? -1,
                "decoded_frames_including_context": output.decodedFramesIncludingContext,
                "inspected_frames": output.result.decodedFrameCount,
                "cuts": output.result.detectedFrames
            ])
        }
        let data = try JSONSerialization.data(withJSONObject: runs, options: [.sortedKeys])
        print("CUT011V389_ABBA " + String(decoding: data, as: UTF8.self))

        let recovery = try await VideoCutAnalysisWindowedRunner.recover(
            in: asset, fps: fps, totalFrames: 2048, duration: metadata.durationSeconds,
            precisionStep: 5, inspection: selected,
            cancellationToken: CutAnalysisCancellationToken(), recoverySeedFrames: cutFrames,
            speechRanges: speech, taskPriority: .userInitiated
        )
        #expect(!recovery.frames.contains(1024))
        #expect(recovery.frames.allSatisfy(selected.contains))
        #expect(recovery.verificationResults.allSatisfy { selected.contains($0.frame) })
        #expect(recovery.sampleCount < 2048)
        #expect(recovery.frames.contains(330))
        #expect(recovery.frames.contains(1680))
    }

    @Test(.timeLimit(.minutes(30)))
    func productLadderMeasuresFirstCutTotalCostAndAuthoredRecall() async throws {
        let fps = 30.0
        let authored = [120, 330, 1024, 1680, 1920]
        let frameCount = 2048
        let url = try await Self.makeFixture(
            fps: fps, frameCount: frameCount, cutFrames: authored
        )
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let asset = AVURLAsset(url: url)
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: frameCount,
            durationSeconds: Double(frameCount) / fps
        )
        let speech = [WaveformSpeechRange(start: 10, end: 57)]
        var rows: [[String: Any]] = []
        let steps = ClipAnalysisSettingsStore.selectablePrecisionSteps
        for (pass, displaySteps) in [steps, Array(steps.reversed())].enumerated() {
            for displayStep in displaySteps {
                let rawLevel = ClipAnalysisSettingsStore.rawPrecision(
                    forDisplayStep: displayStep
                )
                let inspection = VideoCutAnalysisInspectionPolicy.plan(
                    totalFrames: frameCount, fps: fps, precisionStep: rawLevel,
                    speechRanges: speech, hasCompletedVAD: true
                )
                let levelQualified = VideoClipAnalysisFeaturePlanPolicy.usesLevelQualifiedCache(
                    intent: .standaloneManual, rawPrecisionStep: rawLevel
                )
                let recorder = CutWindowCallbackRecorder()
                let started = ProcessInfo.processInfo.systemUptime
                let output = try await VideoCutAnalysisWindowedRunner.analyze(
                    asset: asset, metadata: metadata,
                    level: CutAnalysisLevel(validating: rawLevel),
                    levelQualified: levelQualified, pacesForInteractionAndHeat: false,
                    cancellationToken: CutAnalysisCancellationToken(),
                    contextFrames: VideoCutAnalysisWindow.contextFrames(for: inspection),
                    inspection: inspection,
                    boundaryResolved: { cut, index in
                        await recorder.append(frame: cut.frame, index: index)
                    }
                )
                let elapsed = ProcessInfo.processInfo.systemUptime - started
                let detected = output.result.detectedFrames
                #expect(output.result.decodedFrameCount == inspection.inspectedFrameCount)
                #expect(detected.allSatisfy(inspection.contains))
                #expect(await recorder.frames == detected)
                rows.append([
                    "pass": pass == 0 ? "ascending" : "descending",
                    "display_step": displayStep,
                    "sealed_raw_level": rawLevel,
                    "level_qualified_cache": levelQualified,
                    "inspected_frames": inspection.inspectedFrameCount,
                    "decoded_frames_with_context": output.decodedFramesIncludingContext,
                    "first_cut_seconds": await recorder.firstPublicationElapsed ?? -1,
                    "total_seconds": elapsed,
                    "authored_hits": authored.filter(detected.contains),
                    "extra_frames": detected.filter { !authored.contains($0) },
                    "detected_frames": detected
                ])
            }
        }
        let data = try JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys])
        print("CUT013P432_FINAL_LADDER " + String(decoding: data, as: UTF8.self))
    }

    @Test(.timeLimit(.minutes(15)))
    func levelQualifiedPreparationCandidateMeasuresProductLadderParityAndCost() async throws {
        let fps = 30.0
        let authored = [120, 330, 1024, 1680, 1920]
        let frameCount = 2048
        let url = try await Self.makeFixture(
            fps: fps, frameCount: frameCount, cutFrames: authored
        )
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let asset = AVURLAsset(url: url)
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: frameCount,
            durationSeconds: Double(frameCount) / fps
        )
        let speech = [WaveformSpeechRange(start: 10, end: 57)]
        var rows: [[String: Any]] = []
        for displayStep in ClipAnalysisSettingsStore.selectablePrecisionSteps {
            let rawLevel = ClipAnalysisSettingsStore.rawPrecision(
                forDisplayStep: displayStep
            )
            let inspection = VideoCutAnalysisInspectionPolicy.plan(
                totalFrames: frameCount, fps: fps, precisionStep: rawLevel,
                speechRanges: speech, hasCompletedVAD: true
            )
            let recorder = CutWindowCallbackRecorder()
            let started = ProcessInfo.processInfo.systemUptime
            let output = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: asset, metadata: metadata,
                level: CutAnalysisLevel(validating: rawLevel),
                levelQualified: true, pacesForInteractionAndHeat: false,
                cancellationToken: CutAnalysisCancellationToken(),
                contextFrames: VideoCutAnalysisWindow.contextFrames(for: inspection),
                inspection: inspection,
                boundaryResolved: { cut, index in
                    await recorder.append(frame: cut.frame, index: index)
                }
            )
            let detected = output.result.detectedFrames
            #expect(output.result.decodedFrameCount == inspection.inspectedFrameCount)
            #expect(detected.allSatisfy(inspection.contains))
            #expect(await recorder.frames == detected)
            rows.append([
                "display_step": displayStep,
                "sealed_raw_level": rawLevel,
                "first_cut_seconds": await recorder.firstPublicationElapsed ?? -1,
                "total_seconds": ProcessInfo.processInfo.systemUptime - started,
                "authored_hits": authored.filter(detected.contains),
                "extra_frames": detected.filter { !authored.contains($0) },
                "detected_frames": detected,
                "inspected_frames": inspection.inspectedFrameCount,
                "decoded_frames_with_context": output.decodedFramesIncludingContext
            ])
        }
        let data = try JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys])
        print("CUT013P432_LEVEL_QUALIFIED " + String(decoding: data, as: UTF8.self))
    }

    @Test(.timeLimit(.minutes(30)), .enabled(if: FileManager.default.fileExists(
        atPath: NSHomeDirectory() + "/Documents/CUT013P432/level-ladder.mp4"
    )))
    func qualifiedPreparationMatchesAllLevelPrimaryOnSixtyThreeCutFixture() async throws {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CUT013P432", isDirectory: true)
        let movie = folder.appendingPathComponent("level-ladder.mp4")
        let truthURL = folder.appendingPathComponent("level-ladder-ground-truth.json")
        let truth = try #require(
            JSONSerialization.jsonObject(with: Data(contentsOf: truthURL)) as? [String: Any]
        )
        let boundaries = try #require(truth["boundaries"] as? [[String: Any]])
        let authored = Set(boundaries.compactMap { $0["frame"] as? Int })
        #expect(authored.count == 63)
        let source = CutAnalysisAssetSource(
            asset: AVURLAsset(url: movie),
            metadata: CutAnalysisSourceMetadata(
                sourceFPS: 30, totalFrames: 2880, durationSeconds: 96
            )
        )
        let analyzer = try TaptionCutAnalyzer()
        let allLevelCache = try await analyzer.prepare(source: source)
        var rows: [[String: Any]] = []
        for displayStep in ClipAnalysisSettingsStore.selectablePrecisionSteps {
            let raw = ClipAnalysisSettingsStore.rawPrecision(forDisplayStep: displayStep)
            let level = try CutAnalysisLevel(validating: raw)
            let reference = try await analyzer.analyze(prepared: allLevelCache, level: level)
            let started = ProcessInfo.processInfo.systemUptime
            let qualifiedCache = try await analyzer.prepare(source: source, level: level)
            let preparedSeconds = ProcessInfo.processInfo.systemUptime - started
            let candidate = try await analyzer.analyze(prepared: qualifiedCache, level: level)
            let parity = candidate.detectedFrames == reference.detectedFrames
            // CUT015E: steps routed to the level-qualified plan must match
            // the all-level primary result frame for frame.
            if VideoClipAnalysisFeaturePlanPolicy.usesLevelQualifiedCache(
                intent: .standaloneManual, rawPrecisionStep: raw
            ) { #expect(parity) }
            rows.append([
                "display_step": displayStep,
                "sealed_raw_level": raw,
                "authored_hits": candidate.detectedFrames.filter(authored.contains).count,
                "extra_count": candidate.detectedFrames.filter { !authored.contains($0) }.count,
                "cut_frames": candidate.detectedFrames,
                "level_qualified_preparation_seconds": preparedSeconds,
                "level_qualified_total_seconds": ProcessInfo.processInfo.systemUptime - started,
                "parity_with_all_level_primary": parity,
                "missing_vs_all_level_primary": reference.detectedFrames.filter {
                    !candidate.detectedFrames.contains($0)
                },
                "added_vs_all_level_primary": candidate.detectedFrames.filter {
                    !reference.detectedFrames.contains($0)
                }
            ])
        }
        let data = try JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys])
        print("CUT013P432_63_CUT_PARITY " + String(decoding: data, as: UTF8.self))
    }

    @Test func shortVADContextKeepsAuthoredEdgeCuts() async throws {
        let fps = 30.0
        let url = try await Self.makeFixture(
            fps: fps, frameCount: 2048,
            cutFrames: [120, 330, 1024, 1680, 1920]
        )
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let inspection = VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: 2048, fps: fps, precisionStep: -8,
            speechRanges: [.init(start: 10, end: 57)], hasCompletedVAD: true
        )
        #expect(VideoCutAnalysisWindow.contextFrames(for: inspection) == 64)
        let fullInspection = VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: 2048, fps: fps, precisionStep: 10,
            speechRanges: [.init(start: 10, end: 57)], hasCompletedVAD: true
        )
        #expect(VideoCutAnalysisWindow.contextFrames(for: fullInspection) == 256)
        let output = try await VideoCutAnalysisWindowedRunner.analyze(
            asset: AVURLAsset(url: url),
            metadata: CutAnalysisSourceMetadata(
                sourceFPS: fps, totalFrames: 2048, durationSeconds: 2048 / fps
            ),
            level: CutAnalysisLevel(validating: 5), levelQualified: false,
            pacesForInteractionAndHeat: false,
            cancellationToken: CutAnalysisCancellationToken(),
            contextFrames: VideoCutAnalysisWindow.contextFrames(for: inspection),
            inspection: inspection
        )
        #expect(output.result.detectedFrames == [120, 330, 1680, 1920])
        #expect(output.result.decodedFrameCount == inspection.inspectedFrameCount)
        #expect(output.result.sourceFPS == fps)
    }

    @Test(.timeLimit(.minutes(15)))
    func shortVADContextKeepsCutsAtBothProductionSeams() async throws {
        let fps = 60_000.0 / 1_001
        let frames = 8_704
        let authored = [2_048, 4_096, 6_144, 8_192]
        let url = try await Self.makeFixture(
            fps: fps, frameCount: frames, cutFrames: authored
        )
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let inspection = VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: frames, fps: fps, precisionStep: -1,
            speechRanges: [
                .init(start: 67.5, end: 72),
                .init(start: 135.9, end: 140.4)
            ], hasCompletedVAD: true
        )
        #expect(inspection.skippedFrameCount > 0)
        #expect(authored.allSatisfy(inspection.contains))
        let asset = AVURLAsset(url: url)
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: frames, durationSeconds: Double(frames) / fps
        )
        for contextFrames in [256, 64] {
            let output = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: asset, metadata: metadata,
                level: CutAnalysisLevel(validating: 5), levelQualified: false,
                pacesForInteractionAndHeat: false,
                cancellationToken: CutAnalysisCancellationToken(),
                contextFrames: contextFrames, inspection: inspection
            )
            #expect(output.result.detectedFrames == authored)
            #expect(output.result.decodedFrameCount == inspection.inspectedFrameCount)
            #expect(output.result.sourceFPS == fps)
            print("QUE012P421_SEAM context=\(contextFrames) decoded=\(output.decodedFramesIncludingContext) cuts=\(output.result.detectedFrames)")
        }
    }

    @Test func cancelledVADInspectionDoesNotDecodeOrRecover() async throws {
        let token = CutAnalysisCancellationToken()
        token.cancel()
        let inspection = VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: 2048, fps: 30, precisionStep: -1,
            speechRanges: [.init(start: 10, end: 57)], hasCompletedVAD: true
        )
        do {
            _ = try await VideoCutAnalysisWindowedRunner.recover(
                in: AVURLAsset(url: URL(fileURLWithPath: "/nonexistent/cancelled.mov")),
                fps: 30, totalFrames: 2048, duration: 2048 / 30.0,
                precisionStep: 5, inspection: inspection, cancellationToken: token,
                recoverySeedFrames: [330], speechRanges: [], taskPriority: .userInitiated
            )
            Issue.record("cancelled recovery succeeded")
        } catch {
            #expect((error as? CutAnalysisError) == .cancelled)
        }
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

/// Opt-in source validation. The caller supplies a read-only original through
/// the test-run environment; ordinary CI never opens private media.
@Suite(.serialized)
struct VideoCutAnalysisExternalSourceTests {
    private static let sourceKey = "TAPTION_CUT_VALIDATION_MOVIE"
    private static let frameCountKey = "TAPTION_CUT_VALIDATION_FRAMES"
    private static let fpsKey = "TAPTION_CUT_VALIDATION_FPS"

    /// Opt-in check that units running side by side publish exactly what a
    /// one-at-a-time run publishes on a real movie. The source is read only.
    @Test(.timeLimit(.minutes(180)), .enabled(if: ProcessInfo.processInfo.environment[
        "TAPTION_CUT_SIDE_BY_SIDE_BENCH"
    ] == "1"))
    func realMovieSideBySideUnitsPublishTheSameCutsAsOneAtATime() async throws {
        let path = try #require(ProcessInfo.processInfo.environment[Self.sourceKey])
        let frames = try #require(Int(ProcessInfo.processInfo.environment[Self.frameCountKey] ?? ""))
        let fps = try #require(Double(ProcessInfo.processInfo.environment[Self.fpsKey] ?? ""))
        let rawLevel = Int(ProcessInfo.processInfo.environment["TAPTION_CUT_VALIDATION_LEVEL"] ?? "") ?? 9
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: frames, durationSeconds: Double(frames) / fps
        )
        var runs: [[String: Any]] = []
        var reference: (cuts: [CutBoundary], published: [Int], seeds: [Int], windows: [Range<Int>])?
        for width in [1, VideoCutAnalysisExecutionPolicy.maximumConcurrentUnits] {
            let collector = CutWindowCallbackRecorder()
            let costs = CutWindowCostRecorder()
            let started = ProcessInfo.processInfo.systemUptime
            let output = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: asset, metadata: metadata, level: CutAnalysisLevel(validating: rawLevel),
                levelQualified: false, pacesForInteractionAndHeat: false,
                cancellationToken: CutAnalysisCancellationToken(),
                concurrentUnitsProvider: { width },
                windowMeasured: { costs.append($0) },
                boundaryResolved: { cut, index in
                    await collector.append(frame: cut.frame, index: index)
                }
            )
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            let published = await collector.frames
            let windows = costs.snapshot().map { $0.window.ownedFrames }
            #expect(published == output.result.detectedFrames)
            #expect(await collector.indices == Array(published.indices))
            #expect(output.result.totalFrames == frames)
            if let reference {
                #expect(output.result.boundaries == reference.cuts)
                #expect(published == reference.published)
                #expect(output.recoverySeedFrames == reference.seeds)
                #expect(windows == reference.windows)
            } else {
                #expect(!published.isEmpty)
                reference = (output.result.boundaries, published, output.recoverySeedFrames, windows)
            }
            runs.append([
                "width": width, "wall_sec": elapsed, "window_count": output.windowCount,
                "cut_count": published.count, "seed_count": output.recoverySeedFrames.count,
                "peak_prepared_rss_bytes": costs.snapshot().map(\.preparedRSSBytes).max() ?? 0,
                "cuts": published
            ])
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "source_frames": frames, "source_fps": fps, "level": rawLevel, "runs": runs,
            "scope": "real-media simulator primary cut analysis; pacing, recovery, editor and device excluded"
        ] as [String: Any], options: [.sortedKeys])
        print("CUT_SIDE_BY_SIDE_VERDICT " + String(decoding: data, as: UTF8.self))
    }

    /// Opt-in queue-speed comparison on the same real movie. The provided
    /// source is read only; no user project or queue is opened.
    @MainActor
    @Test(.timeLimit(.minutes(60)), .enabled(if: ProcessInfo.processInfo.environment[
        "TAPTION_QUE012P421_BENCH"
    ] == "1"))
    func realMovieVADInspectionKeepsInspectedCutFrames() async throws {
        let path = try #require(ProcessInfo.processInfo.environment[Self.sourceKey])
        let frames = try #require(Int(ProcessInfo.processInfo.environment[Self.frameCountKey] ?? ""))
        let fps = try #require(Double(ProcessInfo.processInfo.environment[Self.fpsKey] ?? ""))
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let duration = CMTimeGetSeconds(try await asset.load(.duration))
        let frameDuration = Double(frames) / fps
        #expect(abs(duration - frameDuration) < 0.25)

        let vadStarted = ProcessInfo.processInfo.systemUptime
        let vad = await AudioSpeechRegionExtractor.load(from: asset, framesPerSecondHint: fps)
        let vadSeconds = ProcessInfo.processInfo.systemUptime - vadStarted
        #expect(vad.failureDescription == nil)
        let speech = vad.speechRanges.compactMap { range -> WaveformSpeechRange? in
            let end = min(range.end, frameDuration)
            return range.start < end ? WaveformSpeechRange(start: range.start, end: end) : nil
        }
        let inspection = VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: frames, fps: fps, precisionStep: 0,
            speechRanges: speech, hasCompletedVAD: vad.failureDescription == nil
        )
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: frames, durationSeconds: frameDuration
        )
        var runs: [[String: Any]] = []
        var reference: [Int]?
        var gatedReference: [Int]?
        let gates = inspection.skippedFrameCount > 0 ? [false, true, true, false] : [false]
        for (iteration, gated) in gates.enumerated() {
            let collector = CutWindowCallbackRecorder()
            var memory = MemoryPeakAccumulator()
            memory.record(PlaybackResourceSampler.memoryOnlySample())
            let sampler = Task { @MainActor in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard !Task.isCancelled else { break }
                    memory.record(PlaybackResourceSampler.memoryOnlySample())
                }
            }
            defer { sampler.cancel() }
            let started = ProcessInfo.processInfo.systemUptime
            let output = try await VideoCutAnalysisWindowedRunner.analyze(
                asset: asset, metadata: metadata, level: CutAnalysisLevel(validating: 0),
                levelQualified: true, pacesForInteractionAndHeat: false,
                cancellationToken: CutAnalysisCancellationToken(),
                contextFrames: gated
                    ? VideoCutAnalysisWindow.contextFrames(for: inspection)
                    : VideoCutAnalysisWindow.contextFrameCount,
                inspection: gated ? inspection : nil,
                boundaryResolved: { cut, index in
                    await collector.append(frame: cut.frame, index: index)
                }
            )
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            sampler.cancel()
            await sampler.value
            memory.record(PlaybackResourceSampler.memoryOnlySample())
            let cuts = output.result.detectedFrames
            #expect(await collector.frames == cuts)
            #expect(output.result.sourceFPS == fps)
            #expect(output.result.totalFrames == frames)
            if gated {
                #expect(cuts.allSatisfy(inspection.contains))
                if let gatedReference { #expect(cuts == gatedReference) }
                else { gatedReference = cuts }
            } else if let reference { #expect(cuts == reference) }
            else { reference = cuts }
            runs.append([
                "iteration": iteration + 1, "gated": gated,
                "context_frames": gated ? 64 : VideoCutAnalysisWindow.contextFrameCount,
                "wall_sec": elapsed,
                "first_backend_boundary_sec": await collector.firstPublicationElapsed ?? -1,
                "decoded_frames_including_context": output.decodedFramesIncludingContext,
                "inspected_frames": output.result.decodedFrameCount,
                "peak_rss_bytes": memory.summary.peakRSSBytes,
                "cuts": cuts
            ])
        }
        let baselineInspectedCuts = (reference ?? []).filter(inspection.contains)
        #expect(!baselineInspectedCuts.isEmpty)
        if inspection.skippedFrameCount > 0 {
            #expect(gatedReference == baselineInspectedCuts)
        }
        let verdict: [String: Any] = [
            "source_frames": frames, "source_fps": fps,
            "source_duration_sec": duration,
            "vad_sec": vadSeconds,
            "vad_failure": vad.failureDescription ?? "",
            "vad_range_count": speech.count,
            "effective_vad_applied": inspection.skippedFrameCount > 0,
            "inspected_frames": inspection.inspectedFrameCount,
            "skipped_frames": inspection.skippedFrameCount,
            "baseline_inspected_cuts": baselineInspectedCuts,
            "runs": runs,
            "scope": "real-media simulator primary cut analysis; pacing, recovery, editor and device excluded"
        ]
        let data = try JSONSerialization.data(withJSONObject: verdict, options: [.sortedKeys])
        print("QUE012P421_REAL_ABBA " + String(decoding: data, as: UTF8.self))
    }

    @Test(.timeLimit(.minutes(3)), .enabled(if: ProcessInfo.processInfo.environment[Self.sourceKey] != nil))
    func externallyProvidedMovieDecodesAnOriginalFrame() async throws {
        let path = try #require(ProcessInfo.processInfo.environment[Self.sourceKey])
        let frames = try #require(Int(ProcessInfo.processInfo.environment[Self.frameCountKey] ?? ""))
        let fps = try #require(Double(ProcessInfo.processInfo.environment[Self.fpsKey] ?? ""))
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let duration = CMTimeGetSeconds(try await asset.load(.duration))
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(abs(duration - Double(frames) / fps) < 0.25)

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        #expect(reader.canAdd(output))
        reader.add(output)
        #expect(reader.startReading())
        let sample = output.copyNextSampleBuffer()
        #expect(sample != nil)
        #expect(sample.map { CMSampleBufferGetImageBuffer($0) != nil } == true)
        reader.cancelReading()
        print("SIM012V418_ACCESS duration=\(duration) frames=\(frames) fps=\(fps) first_frame_decoded=\(sample != nil)")
    }

    @Test(.timeLimit(.minutes(10)), .enabled(if: ProcessInfo.processInfo.environment[Self.sourceKey] != nil))
    func externallyProvidedMovieReviewsReportedMotionFalsePositive() async throws {
        let path = try #require(ProcessInfo.processInfo.environment[Self.sourceKey])
        let frames = try #require(Int(ProcessInfo.processInfo.environment[Self.frameCountKey] ?? ""))
        let fps = try #require(Double(ProcessInfo.processInfo.environment[Self.fpsKey] ?? ""))
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let duration = CMTimeGetSeconds(try await asset.load(.duration))
        let review = VideoCutMotionBoundaryReview(sourceFPS: fps, totalFrames: frames) { frame in
            await VideoCutBoundaryBackgroundDetector.motionVerificationSamples(
                in: asset, frame: frame, fps: fps, totalFrames: frames,
                duration: duration
            )
        }
        let realCut = await review.review(frame: 2030)
        let reportedFalseCut = await review.review(frame: 2177)
        let results: [String: Any] = [
            "2030": ["status": realCut.status.rawValue,
                     "reason": realCut.rejectionReason?.rawValue ?? ""],
            "2177": ["status": reportedFalseCut.status.rawValue,
                     "reason": reportedFalseCut.rejectionReason?.rawValue ?? ""]
        ]
        let data = try JSONSerialization.data(withJSONObject: results, options: [.sortedKeys])
        print("SIM012V418_MOTION " + String(decoding: data, as: UTF8.self))
        #expect(realCut.status != .rejected)
        #expect(reportedFalseCut.status == .rejected)
    }

    @MainActor
    @Test(.timeLimit(.minutes(120)), .enabled(if: ProcessInfo.processInfo.environment["TAPTION_CUT_VALIDATION_FULL"] == "1"))
    func externallyProvidedMovieKeepsOriginalCutFrames() async throws {
        let path = try #require(ProcessInfo.processInfo.environment[Self.sourceKey])
        let frames = try #require(Int(ProcessInfo.processInfo.environment[Self.frameCountKey] ?? ""))
        let fps = try #require(Double(ProcessInfo.processInfo.environment[Self.fpsKey] ?? ""))
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let duration = CMTimeGetSeconds(try await asset.load(.duration))
        let metadata = CutAnalysisSourceMetadata(
            sourceFPS: fps, totalFrames: frames, durationSeconds: duration
        )
        let collector = CutWindowCallbackRecorder()
        var memory = MemoryPeakAccumulator()
        memory.record(PlaybackResourceSampler.memoryOnlySample())
        let sampler = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { break }
                memory.record(PlaybackResourceSampler.memoryOnlySample())
            }
        }
        defer { sampler.cancel() }

        let started = ProcessInfo.processInfo.systemUptime
        let output = try await VideoCutAnalysisWindowedRunner.analyze(
            asset: asset, metadata: metadata, level: CutAnalysisLevel(validating: 10),
            levelQualified: true, pacesForInteractionAndHeat: false,
            cancellationToken: CutAnalysisCancellationToken(),
            windowMeasured: { cost in
                print("SIM012V418_WINDOW sequence=\(cost.sequence) wall_sec=\(cost.wallSeconds) rss_bytes=\(cost.preparedRSSBytes)")
            },
            boundaryResolved: { cut, index in
                await collector.append(frame: cut.frame, index: index)
            }
        )
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        sampler.cancel()
        await sampler.value
        memory.record(PlaybackResourceSampler.memoryOnlySample())

        #expect(output.result.sourceFPS == fps)
        #expect(output.result.totalFrames == frames)
        #expect(output.result.decodedFrameCount == frames)
        #expect(await collector.frames == output.result.detectedFrames)
        #expect(await collector.indices == Array(output.result.detectedFrames.indices))
        #expect(!output.result.detectedFrames.isEmpty)
        let result: [String: Any] = [
            "source_fps": fps, "source_frames": frames, "duration_seconds": duration,
            "precision": 10, "content_frames": VideoCutAnalysisWindow.contentFrameCount,
            "window_count": output.windowCount,
            "decoded_frames_with_context": output.decodedFramesIncludingContext,
            "detected_frames": output.result.detectedFrames,
            "first_backend_boundary_seconds": await collector.firstPublicationElapsed ?? -1,
            "total_seconds": elapsed,
            "peak_sampled_rss_bytes": memory.summary.peakRSSBytes,
            "rss_sample_count": memory.summary.sampleCount,
            "thermal_state": ProcessInfo.processInfo.thermalState.rawValue,
            "scope": "simulator bounded primary analyzer; no conditional recovery or editor publication"
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        print("SIM012V418_FULL " + String(decoding: data, as: UTF8.self))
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
