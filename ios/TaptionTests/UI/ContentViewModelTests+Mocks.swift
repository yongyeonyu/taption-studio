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
    private var eventHandlers: [(@MainActor (VoiceSegmentSpeechInputEvent) -> Void)] = []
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
        eventHandlers.append(eventHandler)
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

    func emit(_ event: VoiceSegmentSpeechInputEvent, startCallIndex: Int) {
        guard eventHandlers.indices.contains(startCallIndex) else { return }
        eventHandlers[startCallIndex](event)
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

    func autosaveFiles(in directory: URL) -> (srtURL: URL?, metadataURL: URL?, envURL: URL?) {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        let srtURL = urls.first(where: { $0.pathExtension == "srt" })
        let metadataURL = urls.first(where: { $0.pathExtension == "json" && !$0.lastPathComponent.contains(".env.json") })
        let envURL = urls.first(where: { $0.pathExtension == "json" && $0.lastPathComponent.contains(".env.json") })
        return (srtURL, metadataURL, envURL)
    }

    func loadAutosaveMetadata(from url: URL) throws -> SubtitleAutosaveBackupMetadata {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SubtitleAutosaveBackupMetadata.self, from: data)
    }

    func loadAutosaveEnvironment(from url: URL) throws -> SubtitleAutosaveBackupEnvironment {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SubtitleAutosaveBackupEnvironment.self, from: data)
    }
}

@MainActor
final class RecordingAppExitRequester: AppExitRequesting {
    private(set) var didRequestExit = false

    func requestAppExit() {
        didRequestExit = true
    }
}
