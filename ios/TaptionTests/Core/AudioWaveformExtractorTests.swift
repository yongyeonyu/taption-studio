import AVFoundation
import XCTest
@testable import Taption

final class AudioWaveformExtractorTests: XCTestCase {
    private final class ProgressRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [WaveformPeakResult] = []

        func append(_ waveform: WaveformPeakResult) {
            lock.lock()
            storage.append(waveform)
            lock.unlock()
        }

        var snapshots: [WaveformPeakResult] {
            lock.lock()
            let value = storage
            lock.unlock()
            return value
        }
    }

    func testLoadKeepsCompositionSilenceAtItsTimelinePosition() async throws {
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("waveform-gap-\(UUID().uuidString)")
            .appendingPathExtension("m4a")
        defer { try? FileManager.default.removeItem(at: audioURL) }
        try makeToneAudio(at: audioURL, duration: 1)

        let sourceAsset = AVURLAsset(url: audioURL)
        let sourceTracks = try await sourceAsset.loadTracks(withMediaType: .audio)
        let sourceTrack = try XCTUnwrap(sourceTracks.first)
        let sourceRange = try await sourceTrack.load(.timeRange)
        let composition = AVMutableComposition()
        let compositionTrack = try XCTUnwrap(
            composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        )
        try compositionTrack.insertTimeRange(
            sourceRange,
            of: sourceTrack,
            at: CMTime(seconds: 2, preferredTimescale: 600)
        )

        let result = await AudioWaveformExtractor.load(from: composition)

        XCTAssertEqual(result.duration, 3, accuracy: 0.05)
        XCTAssertFalse(result.waveform.isEmpty)
        let silentPrefixEnd = min(
            result.waveform.count,
            Int(Double(result.waveform.count) * (1.75 / result.duration))
        )
        XCTAssertEqual(
            result.waveform.prefix(silentPrefixEnd).max() ?? 0,
            0,
            accuracy: 0.0001,
            "The two-second composition gap must remain at the start of the video timeline."
        )
        XCTAssertGreaterThan(
            result.waveform.suffix(from: silentPrefixEnd).max() ?? 0,
            0.1,
            "Decoded audio must remain at its presentation timestamp instead of being collapsed to time zero."
        )
    }

    func testPCMOutputSettingsAvoidTrackConversionKeys() {
        let settings = AudioWaveformExtractor.pcmOutputSettings()

        XCTAssertEqual(settings[AVFormatIDKey] as? UInt32, kAudioFormatLinearPCM)
        XCTAssertEqual(settings[AVLinearPCMBitDepthKey] as? Int, 16)
        XCTAssertEqual(settings[AVLinearPCMIsFloatKey] as? Bool, false)
        XCTAssertNil(settings[AVSampleRateKey], "sample-rate conversion can trigger unsupported reader output paths")
        XCTAssertNil(settings[AVNumberOfChannelsKey], "forced mono downmix should not happen inside the fragile reader output init path")
    }

    func testPriorityFrameWindowPublishesTimelineTailBeforeFullDecode() async throws {
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("waveform-priority-\(UUID().uuidString)")
            .appendingPathExtension("m4a")
        defer { try? FileManager.default.removeItem(at: audioURL) }
        try makeToneAudio(at: audioURL, duration: 3)

        let recorder = ProgressRecorder()
        let result = await AudioWaveformExtractor.load(
            from: AVURLAsset(url: audioURL),
            framesPerSecondHint: 30,
            extractionPolicyOverride: .init(pointsPerSecond: 100, frameStride: 1),
            priorityFrameWindow: .init(
                startFrame: 60,
                endFrame: 90,
                framesPerSecond: 30
            ),
            progressHandler: { waveform in
                recorder.append(waveform)
            }
        )

        let first = try XCTUnwrap(recorder.snapshots.first)
        let prefixEnd = max(1, Int(Double(first.waveform.count) * 0.60))
        XCTAssertEqual(first.waveform.prefix(prefixEnd).max() ?? 0, 0, accuracy: 0.0001)
        XCTAssertGreaterThan(first.waveform.suffix(from: prefixEnd).max() ?? 0, 0.1)
        XCTAssertGreaterThan(result.waveform.prefix(prefixEnd).max() ?? 0, 0.1)
    }

    func testPriorityFrameWindowClampsToCanonicalTimelineEnd() throws {
        let window = try XCTUnwrap(
            AudioWaveformExtractor.priorityFrameWindow(
                centerFrame: 103_849,
                totalFrames: 103_849,
                framesPerSecond: 60_000.0 / 1_001.0,
                windowFrameCount: 960
            )
        )

        XCTAssertEqual(window.startFrame, 102_889)
        XCTAssertEqual(window.endFrame, 103_849)
        XCTAssertEqual(window.framesPerSecond, 60_000.0 / 1_001.0, accuracy: 0.000_001)
    }

    func testSamplesPerPointUsesDesktopPointsPerSecondAtActualReaderSampleRate() {
        XCTAssertEqual(AudioWaveformExtractor.samplesPerPoint(sampleRate: 2_000), 20)
        XCTAssertEqual(AudioWaveformExtractor.samplesPerPoint(sampleRate: 48_000), 480)
        XCTAssertEqual(AudioWaveformExtractor.samplesPerPoint(sampleRate: 48_000, pointsPerSecond: 48), 1_000)
    }

    func testPointCountIncludesTheFinalFractionalPeakBucket() {
        let duration = FrameTimeQuantizer.time(
            for: 103_849,
            fps: 60_000.0 / 1_001.0
        )

        XCTAssertEqual(
            AudioWaveformExtractor.waveformPointCount(
                duration: duration,
                pointsPerSecond: 96
            ),
            166_325
        )
    }

    func testRationalSampleMappingDoesNotAccumulateAt16k96PPS() {
        var peaks = Array(repeating: Float.zero, count: 1_001)
        var sampleIndex = 48_048
        let pulse = Array(repeating: Int16.max, count: 160)

        pulse.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendTimelineMappedLinearPCMSamples(
                samples,
                channelCount: 1,
                into: &peaks,
                sampleIndex: &sampleIndex,
                sampleRate: 16_000,
                pointsPerSecond: 96
            )
        }

        XCTAssertEqual(
            AudioWaveformExtractor.timelinePeakIndex(
                sampleIndex: 48_048,
                sampleRate: 16_000,
                pointsPerSecond: 96
            ),
            288
        )
        XCTAssertGreaterThan(peaks[288], 0.99)
        XCTAssertEqual(peaks[287], 0)
    }

    func testAppendLinearPCMSamplesUsesFramePeaksAcrossChannels() {
        var peaks = Array(repeating: Float(0), count: 4)
        var sampleIndex = 0
        let stereoFrames: [Int16] = [
            1_000, -12_000,
            8_000, 2_000,
            500, -500,
            16_000, -3_000
        ]

        stereoFrames.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 2,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 1
            )
        }

        XCTAssertEqual(sampleIndex, 4)
        XCTAssertEqual(peaks.count, 4)
        XCTAssertEqual(peaks[0], abs(Float(-12_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(8_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[2], abs(Float(500) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[3], abs(Float(16_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testAppendLinearPCMSamplesUsesVectorizedBucketPeakAcrossStereoFrames() {
        var peaks = Array(repeating: Float(0), count: 2)
        var sampleIndex = 0
        let stereoFrames: [Int16] = [
            1_000, -2_000,
            -9_000, 300,
            4_000, -5_000,
            -1_000, 16_000
        ]

        stereoFrames.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 2,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 2
            )
        }

        XCTAssertEqual(sampleIndex, 4)
        XCTAssertEqual(peaks[0], abs(Float(-9_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(16_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testAppendLinearPCMSamplesSkipsFramesWhenStrideIsRaised() {
        var peaks = Array(repeating: Float(0), count: 2)
        var sampleIndex = 0
        let monoFrames: [Int16] = [
            2_000,
            12_000,
            4_000,
            16_000
        ]

        monoFrames.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 1,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 2,
                frameStride: 2
            )
        }

        XCTAssertEqual(sampleIndex, 4)
        XCTAssertEqual(peaks[0], abs(Float(2_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(4_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testAppendLinearPCMSamplesKeepsStridedStereoFramesOutOfSkippedBuckets() {
        var peaks = Array(repeating: Float(0), count: 2)
        var sampleIndex = 0
        let stereoFrames: [Int16] = [
            2_000, -1_000,
            30_000, -30_000,
            -12_000, 4_000,
            22_000, -22_000,
            -6_000, 1_000,
            25_000, -25_000,
            8_000, -18_000,
            27_000, -27_000
        ]

        stereoFrames.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 2,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 4,
                frameStride: 2
            )
        }

        XCTAssertEqual(sampleIndex, 8)
        XCTAssertEqual(peaks[0], abs(Float(-12_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(-18_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testAppendLinearPCMSamplesContinuesPartialBucketAcrossBuffers() {
        var peaks = Array(repeating: Float(0), count: 2)
        var sampleIndex = 0
        let firstBuffer: [Int16] = [1_000, -2_000]
        let secondBuffer: [Int16] = [8_000, -4_000, 3_000, -12_000]

        firstBuffer.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 1,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 3
            )
        }
        secondBuffer.withUnsafeBufferPointer { samples in
            AudioWaveformExtractor.appendLinearPCMSamples(
                samples,
                channelCount: 1,
                into: &peaks,
                sampleIndex: &sampleIndex,
                samplesPerPoint: 3
            )
        }

        XCTAssertEqual(sampleIndex, 6)
        XCTAssertEqual(peaks[0], abs(Float(8_000) / Float(Int16.max)), accuracy: 0.0001)
        XCTAssertEqual(peaks[1], abs(Float(-12_000) / Float(Int16.max)), accuracy: 0.0001)
    }

    func testTimelineSampleIndexUsesPresentationTimeAndFallsBackForInvalidTime() {
        XCTAssertEqual(
            AudioWaveformExtractor.timelineSampleIndex(
                presentationTime: CMTime(seconds: 2.5, preferredTimescale: 600),
                sampleRate: 48_000,
                fallback: 17
            ),
            120_000
        )
        XCTAssertEqual(
            AudioWaveformExtractor.timelineSampleIndex(
                presentationTime: .invalid,
                sampleRate: 48_000,
                fallback: 17
            ),
            17
        )
    }

    func testTimelineAlignedMonoSamplesPreserveGapInsteadOfCollapsingAudio() {
        var timelineSamples: [Int16] = [1_000, 2_000]

        AudioWaveformExtractor.appendTimelineAlignedMonoSamples(
            [3_000, 4_000],
            startingAt: 5,
            into: &timelineSamples
        )

        XCTAssertEqual(timelineSamples, [1_000, 2_000, 0, 0, 0, 3_000, 4_000])
    }

    func testTimelineAlignedMonoSamplesDiscardTimestampOverlap() {
        var timelineSamples: [Int16] = [1_000, 2_000, 3_000]

        AudioWaveformExtractor.appendTimelineAlignedMonoSamples(
            [9_000, 4_000, 5_000],
            startingAt: 2,
            into: &timelineSamples
        )

        XCTAssertEqual(timelineSamples, [1_000, 2_000, 3_000, 4_000, 5_000])
    }

    func testCurrentExtractionPolicyUsesDeviceProfileTuning() {
        let profile = DeviceResourceProfile(
            idiom: .phone,
            systemVersion: "18.0",
            physicalMemoryBytes: 3_000_000_000,
            processorCount: 6,
            activeProcessorCount: 3,
            lowPowerModeEnabled: false,
            thermalState: .nominal,
            performanceTier: .low,
            preferredPreviewMaximumResolution: .zero,
            preferredWaveformResolution: .low,
            preferredForwardBufferDuration: 0.45,
            deferredMetadataLoadDelayNanoseconds: 180_000_000,
            deferredWaveformLoadDelayNanoseconds: 650_000_000,
            waveformExtractionPointsPerSecond: 48,
            waveformExtractionFrameStride: 4
        )

        let policy = AudioWaveformExtractor.currentExtractionPolicy(profile: profile)

        XCTAssertEqual(policy.pointsPerSecond, 48)
        XCTAssertEqual(policy.frameStride, 4)
    }

    func testParallelWaveformDecodeLeavesInteractiveCoresAvailable() {
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.workerCount(
                duration: 1_692,
                activeProcessorCount: 8,
                adaptiveWorkerCount: 3
            ),
            3
        )
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.workerCount(
                duration: 1_692,
                activeProcessorCount: 4,
                adaptiveWorkerCount: 3
            ),
            2
        )
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.workerCount(
                duration: 1_692,
                activeProcessorCount: 8,
                adaptiveWorkerCount: 1
            ),
            1
        )
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.workerCount(
                duration: 10,
                activeProcessorCount: 8,
                adaptiveWorkerCount: 8
            ),
            1
        )
        XCTAssertGreaterThan(
            WaveformParallelDecodeResponsivenessPolicy.interactionProbeBufferStride,
            0
        )
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.queueQoSLabel(
                for: .utility,
                coldDecodeBoostEnabled: false
            ),
            "utility"
        )
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.queueQoSLabel(
                for: .background,
                coldDecodeBoostEnabled: true
            ),
            "background"
        )
    }

    func testColdDecodeQoSBoostPrefersUserInitiatedUnlessStressed() {
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.queueQoS(
                for: .utility,
                coldDecodeBoostEnabled: true
            ),
            .userInitiated
        )
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.queueQoS(
                for: .utility,
                coldDecodeBoostEnabled: false
            ),
            .utility
        )
        // The governor's stressed budget (background priority) always wins over
        // the boost: thermal/low-power/inactive decode stays on background QoS.
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.queueQoS(
                for: .background,
                coldDecodeBoostEnabled: true
            ),
            .background
        )
        XCTAssertEqual(
            WaveformParallelDecodeResponsivenessPolicy.queueQoSLabel(
                for: .utility,
                coldDecodeBoostEnabled: true
            ),
            "user_initiated"
        )
    }

    func testWaveformFractionPublishPolicyThrottlesByDeltaAndInterval() {
        var state = WaveformFractionPublishState()

        XCTAssertFalse(
            WaveformFractionPublishPolicy.shouldPublish(fraction: 0.005, now: 100, state: &state),
            "below the 1% delta no fraction publishes"
        )
        XCTAssertTrue(
            WaveformFractionPublishPolicy.shouldPublish(fraction: 0.02, now: 100, state: &state)
        )
        XCTAssertFalse(
            WaveformFractionPublishPolicy.shouldPublish(fraction: 0.10, now: 100.1, state: &state),
            "a publish within 250ms of the last one is throttled"
        )
        XCTAssertFalse(
            WaveformFractionPublishPolicy.shouldPublish(fraction: 0.025, now: 100.4, state: &state),
            "less than 1% above the last published fraction is throttled"
        )
        XCTAssertTrue(
            WaveformFractionPublishPolicy.shouldPublish(fraction: 0.10, now: 100.3, state: &state)
        )
        XCTAssertEqual(state.lastPublishedFraction, 0.10, accuracy: 0.000_001)
    }

    func testWaveformFractionDisplayFractionStaysBelowOne() {
        XCTAssertEqual(
            WaveformFractionPublishPolicy.displayFraction(coveredSeconds: 30, totalDuration: 60),
            0.5,
            accuracy: 0.000_001
        )
        // The parallel chunk tail overlap can report slightly past the total.
        XCTAssertEqual(
            WaveformFractionPublishPolicy.displayFraction(coveredSeconds: 60.3, totalDuration: 60),
            WaveformFractionPublishPolicy.maximumDisplayFraction,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            WaveformFractionPublishPolicy.displayFraction(coveredSeconds: 5, totalDuration: 0),
            0
        )
    }

    func testParallelColdDecodeMatchesSerialOutputAndPublishesFractions() async throws {
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("waveform-parallel-equality-\(UUID().uuidString)")
            .appendingPathExtension("m4a")
        defer { try? FileManager.default.removeItem(at: audioURL) }
        try makeToneAudio(at: audioURL, duration: 60)

        let fractions = FractionRecorder()
        AudioWaveformExtractor.parallelDecodeChunkCountOverrideForTesting = 4
        let parallelStart = Date()
        let parallel = await AudioWaveformExtractor.load(
            from: AVURLAsset(url: audioURL),
            progressFractionHandler: { fractions.append($0) }
        )
        let parallelElapsed = Date().timeIntervalSince(parallelStart)

        AudioWaveformExtractor.parallelDecodeChunkCountOverrideForTesting = 1
        let serialStart = Date()
        let serial = await AudioWaveformExtractor.load(from: AVURLAsset(url: audioURL))
        let serialElapsed = Date().timeIntervalSince(serialStart)
        AudioWaveformExtractor.parallelDecodeChunkCountOverrideForTesting = nil

        XCTAssertFalse(parallel.waveform.isEmpty)
        XCTAssertEqual(parallel.duration, serial.duration, accuracy: 0.001)
        XCTAssertEqual(parallel.waveform.count, serial.waveform.count)
        // Chunk 1 decodes from the stream start and is bit-identical to the
        // serial pass. Chunks that seek mid-stream re-prime the AAC decoder's
        // MDCT overlap chain, which leaves an LSB-level PCM difference near
        // and after the seam (measured max 0.0018 of full scale on a 60s tone,
        // ~2% of peaks affected — far below one display pixel). Positions are
        // PTS-anchored, so the tolerance is amplitude-only; any index shift
        // would blow through it immediately.
        var identicalCount = 0
        var maxDifference: Float = 0
        for index in 0..<serial.waveform.count {
            let difference = abs(serial.waveform[index] - parallel.waveform[index])
            if difference == 0 { identicalCount += 1 }
            maxDifference = max(maxDifference, difference)
        }
        XCTAssertLessThanOrEqual(
            maxDifference,
            0.004,
            "parallel peaks must stay within the AAC mid-stream priming tolerance of the serial peaks"
        )
        XCTAssertGreaterThanOrEqual(
            Double(identicalCount),
            Double(serial.waveform.count) * 0.9,
            "the overwhelming majority of peaks must be bit-identical; broad drift means a real regression"
        )

        let recordedFractions = fractions.snapshots
        XCTAssertFalse(recordedFractions.isEmpty, "the cold decode must report numeric progress")
        XCTAssertEqual(
            recordedFractions,
            recordedFractions.sorted(),
            "aggregated chunk progress must be monotonic"
        )
        XCTAssertTrue(recordedFractions.allSatisfy { $0 > 0 && $0 < 1 })

        // Simulator timing is logged for the report only; the device A/B runs
        // through the AISS_WAVEFORM_PARALLEL_DECODE kill switch.
        print(
            String(
                format: "waveform_parallel_equality elapsed serial=%.3fs parallel(4)=%.3fs",
                serialElapsed,
                parallelElapsed
            )
        )
    }

    private final class FractionRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [Double] = []

        func append(_ fraction: Double) {
            lock.lock()
            storage.append(fraction)
            lock.unlock()
        }

        var snapshots: [Double] {
            lock.lock()
            let value = storage
            lock.unlock()
            return value
        }
    }

    func testWaveformProgressPublishPolicyCapsDenseLongRunningSnapshots() {
        var state = WaveformProgressPublishState(startUptime: 100)
        var publishedFractions: [Double] = []

        for step in 1...1_000 {
            let now = 100 + (Double(step) * 0.12)
            if WaveformProgressPublishPolicy.shouldPublish(
                totalPeakCount: 1_000,
                completedPeakCount: step,
                now: now,
                state: &state
            ) {
                publishedFractions.append(Double(step) / 1_000)
            }
        }

        XCTAssertLessThanOrEqual(
            publishedFractions.count,
            WaveformProgressPublishPolicy.maximumPublishCount
        )
        // Owner: the cap is intentionally 24 now — the old 0.75s/2s throttles
        // made waveform loading FEEL slow, so partials publish early and
        // often. The policy constant above is the contract; no second
        // literal ceiling.
        XCTAssertGreaterThan(publishedFractions.count, 0)
        XCTAssertTrue(publishedFractions.allSatisfy { $0 < WaveformProgressPublishPolicy.nearCompletionFraction })
        XCTAssertGreaterThanOrEqual(
            publishedFractions.last ?? 0,
            WaveformProgressPublishPolicy.minimumFractionDelta
        )
    }

    func testWaveformProgressPublishPolicyLeavesNearCompleteSnapshotForFinalLoadedResult() {
        var state = WaveformProgressPublishState(startUptime: 0)

        let shouldPublish = WaveformProgressPublishPolicy.shouldPublish(
            totalPeakCount: 1_000,
            completedPeakCount: 990,
            now: 10,
            state: &state
        )

        XCTAssertFalse(shouldPublish)
        XCTAssertEqual(state.publishCount, 0)
    }

    func testCombinedWaveformKeepsEmptySpeechWhenVADDetectorFails() {
        let result = AudioWaveformSpeechExtractor.speechResultForCombinedWaveform(
            fromMonoPCMInt16: [1, 2, 3],
            sampleRate: 16_000,
            durationLimit: 3.25,
            sensitivitySettings: .default,
            detectSpeechRanges: { _, _, _, _, _, _ in
                throw VoiceInputWebRTCVADStreamError.invalidFrame
            }
        )

        XCTAssertTrue(result.speechRanges.isEmpty)
        XCTAssertEqual(result.duration, 3.25, accuracy: 0.0001)
        XCTAssertEqual(result.detectorLabel, VoiceInputWebRTCVADBackend.defaultDetectorLabel)
        XCTAssertEqual(result.detectorSource, VoiceInputWebRTCVADBackend.detectorSource)
        XCTAssertEqual(result.failureDescription, "vad_detector_failed")
    }

    func testCombinedWaveformPassesOriginalPCMAndOneNoiseSuppressionRequestToDetector() {
        let samples: [Int16] = [101, -202, 303]
        var capturedSamples: [Int16] = []
        var capturedNoiseSuppression = false
        var capturedStrategy: AudioSpeechRegionFusionStrategy?

        let result = AudioWaveformSpeechExtractor.speechResultForCombinedWaveform(
            fromMonoPCMInt16: samples,
            sampleRate: 16_000,
            durationLimit: 1,
            sensitivitySettings: .default,
            noiseSuppressionEnabled: true,
            fusionStrategy: .adaptiveHysteresisZCRV1,
            detectSpeechRanges: { samples, _, duration, settings, noiseSuppressionEnabled, strategy in
                capturedSamples = samples
                capturedNoiseSuppression = noiseSuppressionEnabled
                capturedStrategy = strategy
                return AudioSpeechRegionExtractionResult(
                    speechRanges: [],
                    duration: duration,
                    detectorLabel: AudioSpeechRegionExtractor.detectorLabel(
                        noiseSuppressionEnabled: noiseSuppressionEnabled
                    ),
                    detectorSource: AudioSpeechRegionExtractor.detectorSource(
                        noiseSuppressionEnabled: noiseSuppressionEnabled
                    ),
                    provenance: AudioSpeechRegionExtractor.provenance(
                        sensitivitySettings: settings,
                        noiseSuppressionEnabled: noiseSuppressionEnabled,
                        fusionStrategy: strategy
                    )
                )
            }
        )

        XCTAssertEqual(capturedSamples, samples)
        XCTAssertTrue(capturedNoiseSuppression)
        XCTAssertEqual(capturedStrategy, .adaptiveHysteresisZCRV1)
        XCTAssertEqual(result.provenance.strategyID, "webrtc_adaptive_dsp_conservative")
        XCTAssertTrue(result.provenance.components.contains { $0.engineID == "webrtc-audio-processing" })
    }

    private func makeToneAudio(
        at url: URL,
        duration: TimeInterval,
        sampleRate: Double = 44_100
    ) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let format = try XCTUnwrap(
            AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        )
        let frameCount = AVAudioFrameCount(max(1, Int(duration * sampleRate)))
        let buffer = try XCTUnwrap(
            AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)
        )
        buffer.frameLength = frameCount
        if let channel = buffer.floatChannelData?[0] {
            for frame in 0..<Int(frameCount) {
                channel[frame] = Float(
                    sin(2 * Double.pi * 440 * Double(frame) / sampleRate) * 0.2
                )
            }
        }
        try file.write(from: buffer)
    }
}
