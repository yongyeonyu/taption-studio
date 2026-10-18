import AVFoundation
import CryptoKit
import Darwin
import Photos
import XCTest
@testable import Taption

/// Opt-in physical media experiment; fixtures live in the app's Documents,
/// never in shipping resources. Ordinary suites skip when it is not provisioned.
@MainActor
final class AudioEnhancementMediaEvidenceTests: XCTestCase {
    /// Diagnostic only: vary native sample rate, retaining the production mode/mix.
    /// No shipping setting or derivative format is changed by this experiment.
    func testWebRTCNativeRateDiagnostic() throws {
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NSF922V001/native-rate-probe", isDirectory: true)
        try XCTSkipUnless(FileManager.default.fileExists(atPath: root.path), "Provision native-rate-probe WAVs")
        let inputs = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "wav" }
        XCTAssertEqual(inputs.count, 9)
        for input in inputs {
            let pcm = try AudioEnhancementPCMFile(input)
            var samples: [Int16] = []
            for start in stride(from: 0, to: pcm.frameCount, by: 32_768) {
                samples += try pcm.read(start..<min(start + 32_768, pcm.frameCount))
            }
            let source = AudioEnhancementPCM(sampleRate: pcm.sampleRate,
                channelCount: pcm.channelCount, interleavedSamples: samples)
            let token = AudioEnhancementRunCoordinator().begin()
            let settings = AudioEnhancementSettings(noiseReductionLevel: 5, speechEnhancementLevel: 5)
            let memory = try WebRTCAudioEnhancementEngine().process(source, settings: settings, run: token)
            let output = root.appendingPathComponent(input.deletingPathExtension().lastPathComponent + "-half.caf")
            let disk = try pcm.processStage(engine: .webRTCAudioProcessing,
                controls: .init(enabled: true, noiseReductionLevel: 5, speechEnhancementLevel: 5),
                to: output, scratch: root, run: token, onProgress: nil)
            var diskSamples: [Int16] = []
            for start in stride(from: 0, to: disk.frameCount, by: 32_768) {
                diskSamples += try disk.read(start..<min(start + 32_768, disk.frameCount))
            }
            XCTAssertEqual(diskSamples, memory.samples, "Native-rate memory/disk parity: \(input.lastPathComponent)")
            let latency = WebRTCAudioEnhancementEngine.latencySamples(at: pcm.sampleRate)
            let writer = try AudioEnhancementPCMFileWriter(
                root.appendingPathComponent(input.deletingPathExtension().lastPathComponent + "-wet.caf"),
                sampleRate: pcm.sampleRate, channelCount: pcm.channelCount)
            var fullWet = [Int16](repeating: 0, count: samples.count)
            for channel in 0..<pcm.channelCount {
                let mono = stride(from: channel, to: samples.count, by: pcm.channelCount).map { samples[$0] }
                let filtered = try WebRTCAPMNoiseSuppressor.process(
                    mono + Array(repeating: 0, count: latency), sampleRate: pcm.sampleRate, level: .moderate)
                for frame in 0..<pcm.frameCount {
                    fullWet[frame * pcm.channelCount + channel] = filtered[frame + latency]
                }
            }
            try writer.append(fullWet)
            writer.close()
        }
    }

    func testControlledSpeechNoiseMatrix() async throws {
        try await measureControlledSpeechNoise(levels: Array(1...10), stages: ["webrtc", "clearvoice", "combined"])
    }

    func testClearVoiceNoiseFloorRegressionMatrix() async throws {
        try await measureControlledSpeechNoise(levels: [5], stages: ["clearvoice", "combined"])
    }

    func testClearVoiceAllRawLevels() async throws {
        try await measureControlledSpeechNoise(levels: Array(1...10), stages: ["clearvoice"])
    }

    private func measureControlledSpeechNoise(levels: [Int32], stages: [String]) async throws {
        executionTimeAllowance = 3_600
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NSF922V001/fixtures", isDirectory: true)
        let manifestURL = root.appendingPathComponent("manifest.json")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: manifestURL.path),
                          "Provision NSF922V001/fixtures first")
        let manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL))
            as? [String: Any])
        let fixtures = try XCTUnwrap(manifest["fixtures"] as? [[String: Any]])
        XCTAssertEqual(fixtures.count, 14, "Twelve noisy inputs and two clean controls are required")
        for fixture in fixtures {
            let name = try XCTUnwrap(fixture["video"] as? String)
            try await measure(videoName: name, duration: 20, routes: ["files"],
                              levels: levels, stages: stages,
                              fixtureRoot: root, verifyGolden: false)
        }
    }

    func testSelectedNoiseStepsAndAllCombinations() async throws {
        executionTimeAllowance = 3_600
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NSF922V001/fixtures", isDirectory: true)
        let manifestURL = root.appendingPathComponent("manifest.json")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: manifestURL.path),
                          "Provision NSF922V001/fixtures first")
        let data = try Data(contentsOf: manifestURL)
        let manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let fixtures = try XCTUnwrap(manifest["fixtures"] as? [[String: Any]])
        let webRTC = AudioEnhancementEngineID.webRTCAudioProcessing.noiseReductionSteps.map(\.representative)
        let clearVoice = AudioEnhancementEngineID.taptionClearVoice.noiseReductionSteps.map(\.representative)
        for fixture in fixtures {
            let video = try XCTUnwrap(fixture["video"] as? String)
            for (stage, levels) in [("webrtc", webRTC), ("clearvoice", clearVoice)] {
                try await measure(videoName: video, duration: 20, routes: ["files"], levels: levels,
                                  stages: [stage], fixtureRoot: root, verifyGolden: false)
            }
            for clearLevel in clearVoice {
                try await measure(videoName: video, duration: 20, routes: ["files"], levels: webRTC,
                                  stages: ["combined"], fixtureRoot: root, verifyGolden: false,
                                  clearVoiceLevel: clearLevel)
            }
        }
    }

    func testControlledSpeechNoisePhotos() async throws {
        executionTimeAllowance = 3_600
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NSF922V001/fixtures", isDirectory: true)
        let manifestURL = root.appendingPathComponent("manifest.json")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: manifestURL.path),
                          "Provision NSF922V001/fixtures first")
        let manifest = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL))
            as? [String: Any])
        let fixtures = try XCTUnwrap(manifest["fixtures"] as? [[String: Any]])
        for fixture in fixtures {
            try await measure(videoName: try XCTUnwrap(fixture["video"] as? String), duration: 20,
                              routes: ["photos"], levels: [5],
                              stages: ["webrtc", "clearvoice", "combined"],
                              fixtureRoot: root, verifyGolden: false)
        }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let videos = PHAsset.fetchAssets(with: .video, options: options)
        var lines: [String] = []
        for fixture in fixtures where fixture["snr_db"] is NSNumber {
            let video = try XCTUnwrap(fixture["video"] as? String)
            let identifier = try String(contentsOf: root.appendingPathComponent(video + "-photo-identifier.txt"), encoding: .utf8)
            let asset = try XCTUnwrap(PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject)
            lines.append("\(identifier)\t\(URL(fileURLWithPath: video).lastPathComponent)\t\(videos.index(of: asset))")
        }
        try lines.joined(separator: "\n").write(to: root.appendingPathComponent("photos-ui-manifest.txt"), atomically: true, encoding: .utf8)
    }

    func testTwentySecondFilesAndPhotosCompleteEveryStage() async throws {
        try await measure(videoName: "fixture.mp4", duration: 20,
                          routes: ["files", "photos", "photos-composition"], levels: [1, 5, 10],
                          stages: ["webrtc", "clearvoice", "combined"])
    }

    func testLongPhotosCombinedFilterCompletes() async throws {
        executionTimeAllowance = 900
        try await measure(videoName: "long-fixture.mp4", duration: 1_250,
                          routes: ["photos"], levels: [5], stages: ["combined"])
    }

    func testTwentySecondFilesMatchesRecordedPCM() async throws {
        try await measure(videoName: "fixture.mp4", duration: 20,
                          routes: ["files"], levels: [1, 5, 10],
                          stages: ["webrtc", "clearvoice", "combined"])
    }

    func testCaptureClearVoiceV4Golden() async throws {
        try await measure(videoName: "fixture.mp4", duration: 20,
                          routes: ["files"], levels: [1, 5, 10],
                          stages: ["clearvoice", "combined"], verifyGolden: false)
    }

    func testLongFilesCombinedFilterCompletes() async throws {
        executionTimeAllowance = 900
        try await measure(videoName: "long-fixture.mp4", duration: 1_250,
                          routes: ["files"], levels: [5], stages: ["combined"])
    }

    private func measure(videoName: String, duration: Double, routes: [String],
                         levels: [Int32], stages: [String], fixtureRoot: URL? = nil,
                         verifyGolden: Bool = true, clearVoiceLevel: Int32? = nil) async throws {
        let fm = FileManager.default
        let root = fixtureRoot ?? fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VAD921C001", isDirectory: true)
        let video = root.appendingPathComponent(videoName)
        try XCTSkipUnless(fm.fileExists(atPath: video.path), "Provision VAD921C001/fixture.mp4 first")
        let originalHash = try hash(video)
        var identifier = ""
        var photoAsset: AVAsset?
        if routes.contains(where: { $0 != "files" }) {
            let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            try XCTSkipUnless(status == .authorized || status == .limited,
                              "Harness precondition: Photos read/write access is required")
            let identifierFile = root.appendingPathComponent(videoName == "fixture.mp4" ? "photo-identifier.txt" : videoName + "-photo-identifier.txt")
            identifier = (try? String(contentsOf: identifierFile, encoding: .utf8)) ?? ""
            if PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject == nil {
                try PHPhotoLibrary.shared().performChangesAndWait {
                    identifier = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: video)?
                        .placeholderForCreatedAsset?.localIdentifier ?? ""
                }
                try identifier.write(to: identifierFile, atomically: true, encoding: .utf8)
            }
            let photo = try XCTUnwrap(PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject)
            let options = PHVideoRequestOptions()
            options.version = .original
            options.isNetworkAccessAllowed = true
            photoAsset = try await withCheckedThrowingContinuation { continuation in
                PHImageManager.default().requestAVAsset(forVideo: photo, options: options) { asset, _, _ in
                    if let asset { continuation.resume(returning: asset) }
                    else { continuation.resume(throwing: AudioEnhancementError.sourceReadFailed) }
                }
            }
        }
        let photoURL = (photoAsset as? AVURLAsset)?.url
        let originalPhotoHash = try photoURL.map { try hash($0) }
        let outputRoot = root.appendingPathComponent("results-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: outputRoot, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["video": videoName, "routes": routes],
                                   options: .sortedKeys)
            .write(to: outputRoot.appendingPathComponent("input.json"))
        for route in routes {
            for level in levels {
                for stage in stages {
                    let name = clearVoiceLevel.map { "\(route)-combined-w\(level)-c\($0)" }
                        ?? "\(route)-\(stage)-\(level)"
                    let project = outputRoot.appendingPathComponent(name + ".fcpxml")
                    let model = ContentViewModel(previewMode: false)
                    model.loadedAISSProjectURL = project
                    if route != "files" {
                        let photoAsset = try XCTUnwrap(photoAsset)
                        let asset: AVAsset
                        if route == "photos-composition" {
                            let composition = AVMutableComposition()
                            for type in [AVMediaType.video, .audio] {
                                for track in try await photoAsset.loadTracks(withMediaType: type) {
                                    let destination = try XCTUnwrap(composition.addMutableTrack(
                                        withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid))
                                    try destination.insertTimeRange(try await track.load(.timeRange),
                                                                    of: track, at: .zero)
                                }
                            }
                            asset = composition
                        } else { asset = photoAsset }
                        model.selectedPhotoLibraryVideoIdentifier = identifier
                        model.audioEnhancementSessionOwner.originalAsset = asset
                        model.player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                    } else {
                        model.selectedVideoURL = video
                        model.player = AVPlayer(url: video)
                    }
                    let controls = AudioEnhancementStageControls(enabled: true,
                        noiseReductionLevel: level, speechEnhancementLevel: 5)
                    var clearControls = controls
                    clearControls.noiseReductionLevel = clearVoiceLevel ?? level
                    model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(.init(
                        webRTC: stage == "clearvoice"
                            ? .init(noiseReductionLevel: 0)
                            : controls,
                        clearVoice: stage == "webrtc" ? .init() : clearControls))
                    model.setAudioEnhancementApplyFilter(true)
                    XCTAssertNil(model.audioEnhancementSessionOwner.task,
                                 "Apply intent alone must not start processing")
                    XCTAssertNil(model.audioEnhancementSessionOwner.featureCoordinator.state.resultMetadata)
                    let start = Date()
                    let memory = Task { @MainActor in
                        var samples = MemoryPeakAccumulator()
                        var footprint: UInt64 = 0
                        repeat {
                            var info = task_vm_info_data_t()
                            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
                            let status = withUnsafeMutablePointer(to: &info) { pointer in
                                pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                                }
                            }
                            if status == KERN_SUCCESS { footprint = max(footprint, info.phys_footprint) }
                            samples.record(PlaybackResourceSampler.memoryOnlySample())
                            try? await Task.sleep(for: .milliseconds(100))
                        } while !Task.isCancelled
                        return (samples.summary, footprint)
                    }
                    let applied = await model.prepareAudioEnhancementForVAD(apply: true)
                    memory.cancel()
                    let (peak, footprint) = await memory.value
                    let measurement: [String: Any] = [
                        "samples": peak.sampleCount, "peak_footprint_bytes": footprint,
                        "start_rss_bytes": peak.startRSSBytes,
                        "peak_rss_bytes": peak.peakRSSBytes, "end_rss_bytes": peak.endRSSBytes,
                        "minimum_available_bytes": peak.minimumAvailableMemoryBytes,
                        "peak_pressure": peak.peakPressureStage,
                        "elapsed_seconds": Date().timeIntervalSince(start)
                    ]
                    try JSONSerialization.data(withJSONObject: measurement, options: .sortedKeys)
                        .write(to: outputRoot.appendingPathComponent(name + "-memory.json"))
                    print("VAD921C001 \(name) peak_rss=\(peak.peakRSSBytes) pressure=\(peak.peakPressureStage)")
                    XCTAssertTrue(applied, "\(name) failed: \(model.statusMessage)")
                    let metadata = try XCTUnwrap(model.audioEnhancementSessionOwner.featureCoordinator.state.resultMetadata)
                    XCTAssertEqual(metadata.settings.pipeline, model.audioEnhancementSessionOwner.featureCoordinator.state.pipeline,
                                   "Output must identify the requested engine controls")
                    XCTAssertEqual(metadata.output.durationSeconds, duration, accuracy: 0.05)
                    if verifyGolden { XCTAssertEqual(metadata.channelCount, 2) }
                    let source = try XCTUnwrap(model.audioEnhancementSessionOwner.sourceMediaURL)
                    guard case .restored(let restored) = AudioEnhancementAssetStore.restoreMatchingSource(
                        projectURL: project, sourceMediaURL: source) else {
                        XCTFail("\(name) derivative was not persisted"); return
                    }
                    try restored.consumeValidatedPayloadURL { payload in
                        try fm.copyItem(at: payload, to: outputRoot.appendingPathComponent(name + ".m4a"))
                    }
                    if duration == 20 && verifyGolden {
                        let pcm = try AudioEnhancementPCMFile(outputRoot.appendingPathComponent(name + ".m4a"))
                        var hasher = SHA256()
                        for start in stride(from: 0, to: pcm.frameCount, by: 4_096) {
                            let chunk = try pcm.read(start..<min(pcm.frameCount, start + 4_096))
                            chunk.withUnsafeBytes { hasher.update(bufferPointer: $0) }
                        }
                        let actual = hasher.finalize().map { String(format: "%02x", $0) }.joined()
                        XCTAssertEqual(actual, Self.alignedPCMHashes["\(stage)-\(level)"],
                                       "Streaming PCM differs from the aligned engine golden: \(name)")
                    }
                    try JSONEncoder().encode(metadata).write(to: outputRoot.appendingPathComponent(name + ".json"))
                    print("VAD921C001 \(name) seconds=\(Date().timeIntervalSince(start)) output=\(metadata.output.rms) peak=\(metadata.output.peak)")
                    model.setAudioEnhancementApplyFilter(false)
                    XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
                    model.player?.pause()
                    model.stopAudioEnhancement()
                }
            }
        }
        XCTAssertEqual(try hash(video), originalHash, "Original file was mutated")
        if let photoURL, let originalPhotoHash {
            XCTAssertEqual(try hash(photoURL), originalPhotoHash, "Original Photos asset was mutated")
        }
        print("VAD921C001 results=\(outputRoot.path)")
    }


    // Independently decoded with ffmpeg from the app outputs in
    // Reports/ALL922P002/media-golden-phase-v2-app-output. WebRTC uses the
    // phase-preserving v2 path; Clear Voice uses v4; combined uses both.
    private static let alignedPCMHashes: [String: String] = [
        "webrtc-1": "a8eed91962adda07c7bdbe8286f346ccc6435e88532e386064d08c93f49a1a03",
        "webrtc-5": "44f45dc57549774e4c5b988b2a5c59e4f3c399b74f8da93a66ae84bcf3b2aa5c",
        "webrtc-10": "11fb05e6cebe57cacd322656d6aa8bce3262568d3be2fabd5a91c6c983d78ca5",
        "clearvoice-1": "e85046f6a4df74da942912f01f5fb5568dd721696f373e15131689865f595c18",
        "clearvoice-5": "c4d53c8bc7b24896e99772beef8ae1982617376e8b4983a535c9f9b066eb3cef",
        "clearvoice-10": "445b08e26040f5515a73ca3fbf63ada919c0bf49fac773ceae315223e5519ada",
        "combined-1": "7d3dbbdf95a31161e33b1ffc59e0e0dac714c5d60370d2176c4037c6ee8f2efe",
        "combined-5": "b9f7665fb7d45f08dbc4dc4a1b475652c2c534c1c33ee2c3e26c34938055e9e2",
        "combined-10": "2da5bf4d5591bc16596c373f0915dd1e04b5dcca236dfe9a70504ce5d8c4f7e0",
    ]

    private func hash(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }
}
