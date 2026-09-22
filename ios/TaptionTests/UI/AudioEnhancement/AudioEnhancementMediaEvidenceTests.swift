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

    func testLongFilesCombinedFilterCompletes() async throws {
        executionTimeAllowance = 900
        try await measure(videoName: "long-fixture.mp4", duration: 1_250,
                          routes: ["files"], levels: [5], stages: ["combined"])
    }

    private func measure(videoName: String, duration: Double, routes: [String],
                         levels: [Int32], stages: [String]) async throws {
        let fm = FileManager.default
        let root = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VAD921C001", isDirectory: true)
        let video = root.appendingPathComponent(videoName)
        try XCTSkipUnless(fm.fileExists(atPath: video.path), "Provision VAD921C001/fixture.mp4 first")
        let originalHash = try hash(video)
        var identifier = ""
        var photoAsset: AVAsset?
        if routes.contains(where: { $0 != "files" }) {
            let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            XCTAssertTrue(status == .authorized || status == .limited, "Photos read/write access is required")
            guard status == .authorized || status == .limited else { return }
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
        for route in routes {
            for level in levels {
                for stage in stages {
                    let name = "\(route)-\(stage)-\(level)"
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
                    model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(.init(
                        webRTC: stage == "clearvoice"
                            ? .init(noiseReductionLevel: 0)
                            : controls,
                        clearVoice: stage == "webrtc" ? .init() : controls))
                    model.setAudioEnhancementApplyFilter(true)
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
                    XCTAssertEqual(metadata.output.durationSeconds, duration, accuracy: 0.05)
                    XCTAssertEqual(metadata.channelCount, 2)
                    let source = try XCTUnwrap(model.audioEnhancementSessionOwner.sourceMediaURL)
                    guard case .restored(let restored) = AudioEnhancementAssetStore.restoreMatchingSource(
                        projectURL: project, sourceMediaURL: source) else {
                        XCTFail("\(name) derivative was not persisted"); return
                    }
                    try restored.consumeValidatedPayloadURL { payload in
                        try fm.copyItem(at: payload, to: outputRoot.appendingPathComponent(name + ".m4a"))
                    }
                    if duration == 20 {
                        let pcm = try AudioEnhancementPCMFile(outputRoot.appendingPathComponent(name + ".m4a"))
                        var hasher = SHA256()
                        for start in stride(from: 0, to: pcm.frameCount, by: 4_096) {
                            let chunk = try pcm.read(start..<min(pcm.frameCount, start + 4_096))
                            chunk.withUnsafeBytes { hasher.update(bufferPointer: $0) }
                        }
                        let actual = hasher.finalize().map { String(format: "%02x", $0) }.joined()
                        XCTAssertEqual(actual, Self.build237PCMHashes["\(stage)-\(level)"],
                                       "Streaming PCM differs from immutable build 237 golden: \(name)")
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


    // Recorded from build 237 and independently decoded with ffmpeg before this refactor.
    private static let build237PCMHashes: [String: String] = [
        "webrtc-1": "96eb76507b9eed8846192746c157df973fc9f9f34680374a22bfd9977a051aa2",
        "webrtc-5": "be07ef026bb9682d4648b4cdf1c0db4bb5b67d872a20d6ae8eb5eee683bd6dfa",
        "webrtc-10": "9d04603a26f19071ff9a307943f0548a7690b8d83188bbe1a9df928ff4031161",
        "clearvoice-1": "e85046f6a4df74da942912f01f5fb5568dd721696f373e15131689865f595c18",
        "clearvoice-5": "11b6520737b4fcc97739c741201a11491a770e6dec6fc7a1e0f12748e5b1d2c5",
        "clearvoice-10": "3d2dfed26aac751a56649a4c57159bea2fc55f6b6c6b4aba422d5b2c156cb6f2",
        "combined-1": "2d8db23c08e7a01247f8b350f0d5d21d4a409023395595bd44c5c3a62ac2ac16",
        "combined-5": "647f958fe4eb0a124cef9587062ae0c83d3240e8844af37aa37474ad5775c226",
        "combined-10": "0f019c288110f46ab7ad81af085c79472376e3377b28e003cff0c8f0795c9d91",
    ]

    private func hash(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }
}
