import AVFoundation
import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

final class AutomationEventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [(String, [String: AutomationLogValue])] = []

    func append(_ event: String, fields: [String: AutomationLogValue]) {
        lock.lock()
        storage.append((event, fields))
        lock.unlock()
    }

    var events: [(String, [String: AutomationLogValue])] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

final class RemoveAdsEntitlementRestoreProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let result: RemoveAdsStoreKitResult
    private var count = 0

    init(result: RemoveAdsStoreKitResult) {
        self.result = result
    }

    func restoreTask() -> Task<RemoveAdsStoreKitResult, Never> {
        lock.lock()
        count += 1
        let restoreResult = result
        lock.unlock()
        return Task { restoreResult }
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

final class RemoveAdsProductLoadProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let result: RemoveAdsStoreKitProductLoadResult
    private var count = 0

    init(result: RemoveAdsStoreKitProductLoadResult) {
        self.result = result
    }

    func loadTask() -> Task<RemoveAdsStoreKitProductLoadResult, Never> {
        lock.lock()
        count += 1
        let loadResult = result
        lock.unlock()
        return Task { loadResult }
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

final class RemoveAdsPurchaseProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let result: RemoveAdsStoreKitResult
    private var count = 0

    init(result: RemoveAdsStoreKitResult) {
        self.result = result
    }

    func purchaseTask() -> Task<RemoveAdsStoreKitResult, Never> {
        lock.lock()
        count += 1
        let purchaseResult = result
        lock.unlock()
        return Task { purchaseResult }
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

final class RemoveAdsTransactionUpdateProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: AsyncStream<RemoveAdsStoreKitResult>.Continuation?

    func stream() -> AsyncStream<RemoveAdsStoreKitResult> {
        AsyncStream { continuation in
            lock.lock()
            self.continuation = continuation
            lock.unlock()
        }
    }

    func yield(_ result: RemoveAdsStoreKitResult) {
        lock.lock()
        let continuation = continuation
        lock.unlock()
        continuation?.yield(result)
    }
}

final class SuspendedAdMobAdServingProbe: AdMobAdServing, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<AdMobAdapterResult, Never>?
    private var pendingRequest: AdMobAdapterRequest?
    private var showCount = 0

    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        PlaceholderAdMobAdapter.immediateShowResult(for: request)
    }

    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        await withCheckedContinuation { continuation in
            lock.withLock {
                showCount += 1
                pendingRequest = request
                self.continuation = continuation
            }
        }
    }

    nonisolated func completeShow() {
        var continuationToResume: CheckedContinuation<AdMobAdapterResult, Never>?
        var requestToComplete: AdMobAdapterRequest?
        lock.withLock {
            continuationToResume = continuation
            requestToComplete = pendingRequest
            self.continuation = nil
            pendingRequest = nil
        }

        guard let continuation = continuationToResume, let request = requestToComplete else { return }
        continuation.resume(returning: PlaceholderAdMobAdapter.immediateShowResult(for: request))
    }

    nonisolated var showCallCount: Int {
        lock.withLock { showCount }
    }
}

struct ImmediateAdMobAdServingProbe: AdMobAdServing, Sendable {
    let showStatus: AdMobAdapterResultStatus
    let showMessage: String

    init(
        showStatus: AdMobAdapterResultStatus,
        showMessage: String = "Injected test result."
    ) {
        self.showStatus = showStatus
        self.showMessage = showMessage
    }

    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.shouldShowAd,
                request.format,
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        if !snapshot.0 || snapshot.1 == .none {
            return AdMobAdapterResult(
                status: .skipped,
                provider: snapshot.2,
                placement: snapshot.3,
                format: snapshot.1,
                adUnitID: snapshot.4,
                requiredWatchSeconds: snapshot.5,
                message: "Injected skipped result."
            )
        }
        return AdMobAdapterResult(
            status: .ready,
            provider: snapshot.2,
            placement: snapshot.3,
            format: snapshot.1,
            adUnitID: snapshot.4,
            requiredWatchSeconds: snapshot.5,
            message: "Injected ready result."
        )
    }

    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.format,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        return AdMobAdapterResult(
            status: showStatus,
            provider: snapshot.0,
            placement: snapshot.1,
            format: snapshot.2,
            adUnitID: snapshot.3,
            requiredWatchSeconds: snapshot.4,
            message: showMessage
        )
    }
}

final class SequencedAdMobAdServingProbe: AdMobAdServing, @unchecked Sendable {
    private let lock = NSLock()
    private var remainingStatuses: [AdMobAdapterResultStatus]
    private(set) var shownRequests: [AdMobAdapterRequest] = []

    init(statuses: [AdMobAdapterResultStatus]) {
        self.remainingStatuses = statuses
    }

    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.format,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        return AdMobAdapterResult(
            status: .ready,
            provider: snapshot.0,
            placement: snapshot.1,
            format: snapshot.2,
            adUnitID: snapshot.3,
            requiredWatchSeconds: snapshot.4,
            message: "Injected ready result."
        )
    }

    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.format,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        let status = lock.withLock {
            shownRequests.append(request)
            return remainingStatuses.isEmpty ? .completed : remainingStatuses.removeFirst()
        }
        return AdMobAdapterResult(
            status: status,
            provider: snapshot.0,
            placement: snapshot.1,
            format: snapshot.2,
            adUnitID: snapshot.3,
            requiredWatchSeconds: snapshot.4,
            message: "Injected sequenced result."
        )
    }

    var requests: [AdMobAdapterRequest] {
        lock.withLock { shownRequests }
    }
}

final class ScriptedAdMobAdServingProbe: AdMobAdServing, @unchecked Sendable {
    struct ScriptedResult: Sendable {
        let status: AdMobAdapterResultStatus
        let message: String
    }

    private let lock = NSLock()
    private var remainingResults: [ScriptedResult]
    private(set) var shownRequests: [AdMobAdapterRequest] = []

    init(results: [ScriptedResult]) {
        self.remainingResults = results
    }

    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.format,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        return AdMobAdapterResult(
            status: .ready,
            provider: snapshot.0,
            placement: snapshot.1,
            format: snapshot.2,
            adUnitID: snapshot.3,
            requiredWatchSeconds: snapshot.4,
            message: "Injected ready result."
        )
    }

    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        let snapshot = await MainActor.run {
            (
                request.adUnit?.provider ?? .placeholder,
                request.placement,
                request.format,
                request.adUnit?.adUnitID ?? "",
                request.requiredWatchSeconds
            )
        }
        let result = lock.withLock {
            shownRequests.append(request)
            return remainingResults.isEmpty
                ? ScriptedResult(status: .completed, message: "Injected default completed result.")
                : remainingResults.removeFirst()
        }
        return AdMobAdapterResult(
            status: result.status,
            provider: snapshot.0,
            placement: snapshot.1,
            format: snapshot.2,
            adUnitID: snapshot.3,
            requiredWatchSeconds: snapshot.4,
            message: result.message
        )
    }

    var requests: [AdMobAdapterRequest] {
        lock.withLock { shownRequests }
    }
}

actor WaveformSpeechRegionLoadInvocationProbe {
    private var requestIDs: [UUID] = []

    func record(_ requestID: UUID) {
        requestIDs.append(requestID)
    }

    func recordedRequestIDs() -> [UUID] {
        requestIDs
    }
}

@MainActor
final class VoiceSegmentSpeechTranscriberProbe: VoiceSegmentSpeechTranscribing {
    private(set) var startCallCount = 0
    private(set) var stopCallCount = 0
    private(set) var cancelCallCount = 0
    private(set) var requestedRecordingFormats: [VoiceSegmentSpeechRecordingFormat] = []
    private(set) var requestedRecordingQualities: [VoiceSegmentSpeechRecordingQuality] = []
    private(set) var requestedMicrophoneGainDecibels: [Double] = []
    private(set) var requestedLocaleIdentifiers: [String?] = []
    private var eventHandler: (@MainActor (VoiceSegmentSpeechInputEvent) -> Void)?
    private var latestRecordingFileURL: URL?

    func start(
        localeIdentifier: String?,
        recordingFormat: VoiceSegmentSpeechRecordingFormat,
        recordingQuality: VoiceSegmentSpeechRecordingQuality,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceSegmentSpeechInputEvent) -> Void
    ) {
        startCallCount += 1
        requestedLocaleIdentifiers.append(localeIdentifier)
        requestedRecordingFormats.append(recordingFormat)
        requestedRecordingQualities.append(recordingQuality)
        requestedMicrophoneGainDecibels.append(microphoneGainDecibels)
        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("voice-segment-probe-\(UUID().uuidString).\(recordingFormat.fileExtension)")
        try? Data("probe".utf8).write(to: tempURL)
        latestRecordingFileURL = tempURL
        self.eventHandler = eventHandler
    }

    func stop() {
        stopCallCount += 1
    }

    func cancel() {
        cancelCallCount += 1
        let eventHandler = self.eventHandler
        self.eventHandler = nil
        eventHandler?(.cancelled)
    }

    func emit(_ event: VoiceSegmentSpeechInputEvent) {
        eventHandler?(event)
    }

    func consumeLatestRecordingFileURL() -> URL? {
        defer { latestRecordingFileURL = nil }
        return latestRecordingFileURL
    }
}

@MainActor
final class VoiceInputLiveVADCapturerProbe: VoiceInputLiveVADCapturing {
    private(set) var startCallCount = 0
    private(set) var stopCallCount = 0
    private(set) var cancelCallCount = 0
    private(set) var requestedLocaleIdentifiers: [String?] = []
    private(set) var requestedMicrophoneGainDecibels: [Double] = []
    private var eventHandler: (@MainActor (VoiceInputLiveVADEvent) -> Void)?

    func start(
        localeIdentifier: String?,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceInputLiveVADEvent) -> Void
    ) {
        startCallCount += 1
        requestedLocaleIdentifiers.append(localeIdentifier)
        requestedMicrophoneGainDecibels.append(microphoneGainDecibels)
        self.eventHandler = eventHandler
    }

    func stop() {
        stopCallCount += 1
    }

    func cancel() {
        cancelCallCount += 1
        let eventHandler = self.eventHandler
        self.eventHandler = nil
        eventHandler?(.cancelled)
    }

    func emit(_ event: VoiceInputLiveVADEvent) {
        eventHandler?(event)
    }
}

@MainActor
func waitForViewModelTasks() async {
    for _ in 0..<12 {
        await Task.yield()
    }
    try? await Task.sleep(nanoseconds: 120_000_000)
}

@MainActor
func waitForViewModelTasks(until condition: @MainActor () -> Bool) async {
    for _ in 0..<300 {
        if condition() {
            return
        }
        await Task.yield()
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
}

extension ContentViewModelTests {
    func makePairedFixture(
        stem: String,
        videoExtension: String = "mp4"
    ) throws -> (directory: URL, videoURL: URL, srtURL: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appending(path: "\(stem).\(videoExtension)")
        let srtURL = directory.appending(path: "\(stem).srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Hello from SRT
        
        """.write(to: srtURL, atomically: true, encoding: .utf8)
        return (directory, videoURL, srtURL)
    }

    func makeTextFixture(stem: String) throws -> (directory: URL, textURL: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let textURL = directory.appending(path: "\(stem).txt")
        try """
        Line one
        
          Line two
        
        Line three
        """.write(to: textURL, atomically: true, encoding: .utf8)
        return (directory, textURL)
    }

    func makeAISSProjectFixture() throws -> (projectURL: URL, finalSRTURL: URL, stt1URL: URL, stt2URL: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let subtitlesDirectory = directory
            .appending(path: "Project Fixture.assets", directoryHint: .isDirectory)
            .appending(path: "subtitles", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: subtitlesDirectory, withIntermediateDirectories: true)

        let projectURL = directory.appending(path: "Project Fixture.aissproj")
        let finalSRTURL = subtitlesDirectory.appending(path: "final.srt")
        let stt1URL = subtitlesDirectory.appending(path: "stt1.srt")
        let stt2URL = subtitlesDirectory.appending(path: "stt2.srt")

        try """
        {
          "project_name": "Project Fixture",
          "mode": "single",
          "video": {
            "primary_path": "project_video.mp4",
            "media_kind": "video",
            "duration_sec": 2,
            "primary_fps": 30,
            "total_frames": 60,
            "width": 640,
            "height": 360
          },
          "timeline": {
            "total_duration": 2,
            "timebase": {
              "primary_fps": 30,
              "total_frames": 60
            },
            "tracks": []
          },
          "subtitles": {
            "srt_path": "Project Fixture.assets/subtitles/final.srt",
            "storage": "external_srt",
            "segment_count": 2,
            "external_tracks": {
              "final": {
                "key": "final",
                "path": "Project Fixture.assets/subtitles/final.srt",
                "format": "srt",
                "source": "FINAL",
                "segment_count": 2
              }
            }
          },
          "asset_storage": {
            "mode": "external_srt",
            "base_dir": "Project Fixture.assets",
            "timebase": {
              "unit": "frame",
              "primary_fps": 30
            },
            "tracks": {
              "final": {
                "key": "final",
                "path": "Project Fixture.assets/subtitles/final.srt",
                "format": "srt",
                "source": "FINAL",
                "segment_count": 2
              },
              "stt_stt1": {
                "key": "stt_stt1",
                "path": "Project Fixture.assets/subtitles/stt1.srt",
                "format": "srt",
                "source": "STT1",
                "segment_count": 1
              },
              "stt_stt2": {
                "key": "stt_stt2",
                "path": "Project Fixture.assets/subtitles/stt2.srt",
                "format": "srt",
                "source": "STT2",
                "segment_count": 1
              }
            }
          },
          "editor_state": {
            "media_files": ["project_video.mp4"],
            "stt": {
              "external_tracks": {
                "STT1": {
                  "key": "stt_stt1",
                  "path": "Project Fixture.assets/subtitles/stt1.srt",
                  "format": "srt",
                  "source": "STT1",
                  "segment_count": 1
                },
                "STT2": {
                  "key": "stt_stt2",
                  "path": "Project Fixture.assets/subtitles/stt2.srt",
                  "format": "srt",
                  "source": "STT2",
                  "segment_count": 1
                }
              }
            },
            "workspace": {
              "last_playhead": 0.5
            }
          }
        }
        """.write(to: projectURL, atomically: true, encoding: .utf8)

        try """
        1
        00:00:00,000 --> 00:00:01,000
        Project final one
        
        2
        00:00:01,000 --> 00:00:02,000
        Project final two
        
        """.write(to: finalSRTURL, atomically: true, encoding: .utf8)
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Project STT1 candidate
        
        """.write(to: stt1URL, atomically: true, encoding: .utf8)
        try """
        1
        00:00:00,500 --> 00:00:01,500
        Project STT2 candidate
        
        """.write(to: stt2URL, atomically: true, encoding: .utf8)

        return (projectURL, finalSRTURL, stt1URL, stt2URL)
    }

    func makeAutosaveDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }

    func makeLocalProjectStore() -> (directory: URL, store: LocalAISSProjectStore) {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: "project", directoryHint: .isDirectory)
        return (directory, LocalAISSProjectStore(projectDirectoryURL: directory))
    }

    func autosaveFiles(in directory: URL) -> (srtURL: URL?, metadataURL: URL?) {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        let srtURL = urls.first(where: { $0.pathExtension == "srt" })
        let metadataURL = urls.first(where: { $0.pathExtension == "json" && !$0.lastPathComponent.contains(".env.json") })
        return (srtURL, metadataURL)
    }

    func loadAutosaveMetadata(from url: URL) throws -> SubtitleAutosaveBackupMetadata {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SubtitleAutosaveBackupMetadata.self, from: data)
    }
}

@MainActor
final class RecordingAppExitRequester: AppExitRequesting {
    private(set) var didRequestExit = false

    func requestAppExit() {
        didRequestExit = true
    }
}
