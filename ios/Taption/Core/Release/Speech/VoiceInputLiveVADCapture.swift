import AVFoundation
#if targetEnvironment(macCatalyst)
import CoreAudio
#endif
import Foundation
#if canImport(Speech)
import Speech
#endif

enum VoiceInputLiveVADPhase: String, Equatable, Codable, Sendable {
    case ready
    case requestingPermissions
    case listening
    case transcribing
    case failed
}

enum VoiceInputLiveVADFailure: String, Error, Equatable, Codable, Sendable {
    case speechPermissionDenied
    case microphonePermissionDenied
    case onDeviceRecognitionUnavailable
    case recognizerUnavailable
    case notSupportedInSimulator
    case noSpeechDetected
    case transcriptionFailed
    case runtimeError

    var automationReason: String {
        rawValue
    }
}

struct VoiceInputLiveVADSessionState: Equatable, Sendable {
    var detectorLabel: String
    var detectedSegmentCount: Int
    var phase: VoiceInputLiveVADPhase
    var failure: VoiceInputLiveVADFailure?
}

enum VoiceInputLiveVADEvent: Sendable {
    case listening(detectorLabel: String, sourceLabel: String)
    case progress(detectedSegmentCount: Int, elapsedTime: TimeInterval)
    case completed([VoiceInputVADTranscription], detectorLabel: String, sourceLabel: String)
    case failed(VoiceInputLiveVADFailure)
    case cancelled
}

@MainActor
protocol VoiceInputLiveVADCapturing: AnyObject {
    func start(
        localeIdentifier: String?,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceInputLiveVADEvent) -> Void
    )
    func stop()
    func cancel()
}

enum VoiceInputLiveVADCapturerFactory {
    @MainActor
    static func makeFromEnvironment() -> any VoiceInputLiveVADCapturing {
        let env = ProcessInfo.processInfo.environment
        if env["AISS_MOCK_VOICE_LIVE_VAD_SEGMENTS"] != nil || env["AISS_MOCK_VOICE_LIVE_VAD_FAILURE"] != nil {
            let failure = env["AISS_MOCK_VOICE_LIVE_VAD_FAILURE"].flatMap(VoiceInputLiveVADFailure.init(rawValue:))
            let transcriptions = MockVoiceInputLiveVADCapturer.transcriptions(fromEnvironment: env)
            return MockVoiceInputLiveVADCapturer(
                transcriptions: transcriptions,
                detectorLabel: env["AISS_MOCK_VOICE_LIVE_VAD_DETECTOR"] ?? VoiceInputWebRTCVADBackend.defaultDetectorLabel,
                sourceLabel: env["AISS_MOCK_VOICE_LIVE_VAD_SOURCE"] ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
                    for: .sfSpeechRecognizerOnDevice,
                    localeIdentifier: normalizedLocaleIdentifier(env["AISS_MOCK_VOICE_LIVE_VAD_LOCALE"])
                ),
                failure: failure
            )
        }
        return LiveVoiceInputLiveVADCapturer()
    }
}

@MainActor
final class MockVoiceInputLiveVADCapturer: VoiceInputLiveVADCapturing {
    private let transcriptions: [VoiceInputVADTranscription]
    private let detectorLabel: String
    private let sourceLabel: String
    private let failure: VoiceInputLiveVADFailure?
    private var eventHandler: (@MainActor (VoiceInputLiveVADEvent) -> Void)?
    private var didStop = false

    init(
        transcriptions: [VoiceInputVADTranscription],
        detectorLabel: String = "WebRTC VAD (BSD)",
        sourceLabel: String? = nil,
        failure: VoiceInputLiveVADFailure? = nil
    ) {
        self.transcriptions = transcriptions
        self.detectorLabel = detectorLabel
        self.sourceLabel = sourceLabel ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: Locale.current.identifier
        )
        self.failure = failure
    }

    func start(
        localeIdentifier: String?,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceInputLiveVADEvent) -> Void
    ) {
        let _ = microphoneGainDecibels
        self.eventHandler = eventHandler
        didStop = false
        eventHandler(.listening(detectorLabel: detectorLabel, sourceLabel: sourceLabel))
        let elapsedTime = transcriptions.map(\.segment.endTime).max() ?? 0
        eventHandler(
            .progress(
                detectedSegmentCount: transcriptions.count,
                elapsedTime: elapsedTime
            )
        )
    }

    func stop() {
        guard !didStop else { return }
        didStop = true

        let eventHandler = self.eventHandler
        self.eventHandler = nil

        if let failure {
            eventHandler?(.failed(failure))
            return
        }

        guard !transcriptions.isEmpty else {
            eventHandler?(.failed(.noSpeechDetected))
            return
        }

        eventHandler?(.completed(transcriptions, detectorLabel: detectorLabel, sourceLabel: sourceLabel))
    }

    func cancel() {
        let eventHandler = self.eventHandler
        self.eventHandler = nil
        didStop = false
        eventHandler?(.cancelled)
    }

    static func transcriptions(fromEnvironment env: [String: String]) -> [VoiceInputVADTranscription] {
        let detectorSource = env["AISS_MOCK_VOICE_LIVE_VAD_DETECTOR_SOURCE"] ?? VoiceInputWebRTCVADBackend.mockDetectorSource
        let sourceLabel = env["AISS_MOCK_VOICE_LIVE_VAD_SOURCE"] ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: normalizedLocaleIdentifier(env["AISS_MOCK_VOICE_LIVE_VAD_LOCALE"])
        )

        if let raw = env["AISS_MOCK_VOICE_LIVE_VAD_SEGMENTS"] {
            let entries = raw.split(separator: "|").map(String.init)
            let transcriptions = entries.enumerated().compactMap { _, entry -> VoiceInputVADTranscription? in
                let pieces = entry.split(separator: ":", maxSplits: 1).map(String.init)
                guard pieces.count == 2 else { return nil }
                let rangePieces = pieces[0].split(separator: "-", maxSplits: 1).map(String.init)
                guard rangePieces.count == 2,
                      let start = Double(rangePieces[0]),
                      let end = Double(rangePieces[1]) else {
                    return nil
                }
                let text = normalizedTranscript(pieces[1])
                let segment = VoiceInputVADSegment(startTime: start, endTime: end, detectorSource: detectorSource)
                let chunk = AppleSpeechTranscriptionChunk(
                    startTime: start,
                    endTime: end,
                    text: text,
                    isFinal: true,
                    confidence: nil,
                    speaker: nil,
                    backend: .sfSpeechRecognizerOnDevice,
                    localeIdentifier: normalizedLocaleIdentifier(env["AISS_MOCK_VOICE_LIVE_VAD_LOCALE"])
                )
                return VoiceInputVADTranscription(segment: segment, chunks: text.isEmpty ? [] : [chunk])
            }
            if !transcriptions.isEmpty {
                return transcriptions
            }
        }

        let fallbackText = normalizedTranscript(env["AISS_MOCK_VOICE_LIVE_VAD_TEXT"] ?? "Mock live voice subtitle")
        let segment = VoiceInputVADSegment(startTime: 0.35, endTime: 1.35, detectorSource: detectorSource)
        let chunk = AppleSpeechTranscriptionChunk(
            startTime: 0.35,
            endTime: 1.35,
            text: fallbackText,
            isFinal: true,
            confidence: nil,
            speaker: nil,
            backend: .sfSpeechRecognizerOnDevice,
            localeIdentifier: normalizedLocaleIdentifier(env["AISS_MOCK_VOICE_LIVE_VAD_LOCALE"])
        )
        let _ = sourceLabel
        return [VoiceInputVADTranscription(segment: segment, chunks: fallbackText.isEmpty ? [] : [chunk])]
    }
}

@MainActor
final class LiveVoiceInputLiveVADCapturer: NSObject, VoiceInputLiveVADCapturing {
    private var audioEngine: AVAudioEngine?
    private var recordingURL: URL?
    private var eventHandler: (@MainActor (VoiceInputLiveVADEvent) -> Void)?
    private var activeLocaleIdentifier: String?
    private var isStopping = false
    private var isCancelled = false
    /// Identifies one capture session so a finalize that outlives cancel +
    /// restart cannot tear down or report into the newer session.
    private var sessionID = UUID()
    private var detectedSegments: [VoiceInputVADSegment] = []
    private var activeDetectorLabel = VoiceInputWebRTCVADBackend.defaultDetectorLabel
    private var activeMicrophoneGainDecibels = EditorInterfaceSettings.defaultVoiceInputMicrophoneGainDecibels
    // Owns the per-buffer pipeline (file write, PCM conversion, VAD) confined to
    // its own serial queue so recording + DSP stay off the main actor.
    private var processor: LiveVoiceInputLiveVADProcessor?
    // Restore only after this capturer changed the shared category. Even
    // an idle editor owns a capturer, and another session may be playing.
    private var needsPlaybackRestoration = false
    private let restorePlaybackSession: @MainActor @Sendable () -> Void

    init(restorePlaybackSession: @escaping @MainActor @Sendable () -> Void = {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        AudioSessionManager.activatePlaybackSession()
    }) {
        self.restorePlaybackSession = restorePlaybackSession
        super.init()
    }

    func start(
        localeIdentifier: String?,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceInputLiveVADEvent) -> Void
    ) {
        cancelActiveSession(shouldNotifyCancelled: false)
        self.sessionID = UUID()
        self.eventHandler = eventHandler
        self.activeLocaleIdentifier = normalizedLocaleIdentifier(localeIdentifier)
        self.activeMicrophoneGainDecibels = microphoneGainDecibels
        self.isStopping = false
        self.isCancelled = false
        self.detectedSegments = []
        self.activeDetectorLabel = VoiceInputWebRTCVADBackend.defaultDetectorLabel
        self.processor = nil

        #if targetEnvironment(simulator)
        finish(with: .failed(.notSupportedInSimulator), notify: true)
        #else
        Task { @MainActor in
            await startLiveCapture()
        }
        #endif
    }

    func stop() {
        guard eventHandler != nil else { return }
        guard !isStopping else { return }
        isStopping = true
        stopAudioCapture()

        Task { @MainActor in
            await finalizeCapture()
        }
    }

    func cancel() {
        cancelActiveSession(shouldNotifyCancelled: true)
    }

    deinit {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
        processor?.cancel()
        processor = nil
        if let recordingURL {
            try? FileManager.default.removeItem(at: recordingURL)
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(recordingURL)
        }
        if needsPlaybackRestoration {
            Task { @MainActor [restorePlaybackSession] in restorePlaybackSession() }
        }
    }

    private func startLiveCapture() async {
        guard await speechAuthorizationGranted() else {
            finish(with: .failed(.speechPermissionDenied), notify: true)
            return
        }
        guard await microphonePermissionGranted() else {
            finish(with: .failed(.microphonePermissionDenied), notify: true)
            return
        }

        #if canImport(Speech)
        guard let recognizer = resolvedRecognizer(localeIdentifier: activeLocaleIdentifier) else {
            finish(with: .failed(.recognizerUnavailable), notify: true)
            return
        }
        guard recognizer.isAvailable else {
            finish(with: .failed(.recognizerUnavailable), notify: true)
            return
        }
        guard recognizer.supportsOnDeviceRecognition else {
            finish(with: .failed(.onDeviceRecognitionUnavailable), notify: true)
            return
        }
        #else
        finish(with: .failed(.recognizerUnavailable), notify: true)
        return
        #endif

        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers])
            needsPlaybackRestoration = true
            try audioSession.setPreferredSampleRate(48_000)
            try audioSession.setPreferredInputNumberOfChannels(1)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            finish(with: .failed(.runtimeError), notify: true)
            return
        }

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        let converter: VoiceInputPCMInt16MonoConverter
        let detector: VoiceInputWebRTCVADStream
        do {
            let detectorSampleRate = VoiceInputWebRTCVADBackend.preferredSampleRate(for: format.sampleRate)
            converter = try VoiceInputPCMInt16MonoConverter(
                sourceFormat: format,
                targetSampleRate: Double(detectorSampleRate)
            )
            detector = try VoiceInputWebRTCVADStream(sampleRate: detectorSampleRate)
        } catch {
            finish(with: .failed(.runtimeError), notify: true)
            return
        }
        self.activeDetectorLabel = detector.detectorLabel

        let recordingFile: AVAudioFile
        let recordingURL = Self.makeRecordingURL()
        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(recordingURL)
        do {
            recordingFile = try AVAudioFile(
                forWriting: recordingURL,
                settings: format.settings,
                commonFormat: format.commonFormat,
                interleaved: format.isInterleaved
            )
            self.recordingURL = recordingURL
        } catch {
            try? FileManager.default.removeItem(at: recordingURL)
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(recordingURL)
            finish(with: .failed(.runtimeError), notify: true)
            return
        }

        let processor = LiveVoiceInputLiveVADProcessor(
            owner: self,
            recordingFile: recordingFile,
            converter: converter,
            detector: detector,
            gainDecibels: activeMicrophoneGainDecibels,
            sampleRate: format.sampleRate
        )
        self.processor = processor

        inputNode.removeTap(onBus: 0)
        // The tap fires on the audio render thread ~tens of times/sec. Forward
        // each buffer to the processor, which hops it onto its own serial queue
        // for file write + PCM conversion + VAD. Only coalesced progress/failure
        // events are marshalled back to the main actor from there.
        inputNode.installTap(onBus: 0, bufferSize: 1_024, format: format) { [weak processor] buffer, _ in
            processor?.process(buffer: buffer)
        }

        do {
            engine.prepare()
            try engine.start()
            audioEngine = engine
            let sourceLabel = SpeechAutoCaptionSegmentMapper.sourceLabel(
                for: .sfSpeechRecognizerOnDevice,
                localeIdentifier: activeLocaleIdentifier
            )
            eventHandler?(.listening(detectorLabel: activeDetectorLabel, sourceLabel: sourceLabel))
        } catch {
            inputNode.removeTap(onBus: 0)
            finish(with: .failed(.runtimeError), notify: true)
        }
    }

    /// Coalesced streaming progress reported by the off-actor processor. Runs on
    /// the main actor; a nil `eventHandler` (session already ended) is a no-op.
    fileprivate func handleStreamingProgress(detectedSegmentCount: Int, elapsedTime: TimeInterval) {
        guard !isCancelled else { return }
        eventHandler?(.progress(detectedSegmentCount: detectedSegmentCount, elapsedTime: elapsedTime))
    }

    /// A fatal per-buffer error (file write / conversion / VAD) surfaced by the
    /// off-actor processor. Runs on the main actor.
    fileprivate func handleProcessingFailure() {
        guard eventHandler != nil else { return }
        finish(with: .failed(.runtimeError), notify: true)
    }

    private func emitFinalProgress(detectedSegmentCount: Int, elapsedTime: TimeInterval) {
        let eventHandler = self.eventHandler
        Task { @MainActor in
            eventHandler?(.progress(detectedSegmentCount: detectedSegmentCount, elapsedTime: elapsedTime))
        }
    }

    private func stopAudioCapture() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
    }

    private func finalizeCapture() async {
        guard let processor = self.processor else { return }
        let capturedSessionID = sessionID

        // finalizeSegments runs on the processor's serial queue, so it is
        // ordered strictly after every streaming buffer write + VAD consume.
        let finalized: (segments: [VoiceInputVADSegment], duration: TimeInterval)
        do {
            finalized = try await processor.finalizeSegments()
        } catch {
            guard sessionID == capturedSessionID else { return }
            finish(with: .failed(.runtimeError), notify: true)
            return
        }

        // The session may have been cancelled or replaced while finalize drained the queue.
        guard sessionID == capturedSessionID, eventHandler != nil, !isCancelled else { return }

        self.detectedSegments = finalized.segments
        emitFinalProgress(
            detectedSegmentCount: finalized.segments.count,
            elapsedTime: finalized.duration
        )

        guard !detectedSegments.isEmpty else {
            finish(with: .failed(.noSpeechDetected), notify: true)
            return
        }

        do {
            let transcriptions = try await transcribeRecording()
            guard sessionID == capturedSessionID else { return }
            guard transcriptions.contains(where: { !$0.chunks.isEmpty }) else {
                finish(with: .failed(.noSpeechDetected), notify: true)
                return
            }
            let sourceLabel = SpeechAutoCaptionSegmentMapper.sourceLabel(
                for: .sfSpeechRecognizerOnDevice,
                localeIdentifier: activeLocaleIdentifier
            )
            finish(
                with: .completed(
                    transcriptions,
                    detectorLabel: activeDetectorLabel,
                    sourceLabel: sourceLabel
                ),
                notify: true
            )
        } catch let failure as VoiceInputLiveVADFailure {
            guard sessionID == capturedSessionID else { return }
            finish(with: .failed(failure), notify: true)
        } catch {
            guard sessionID == capturedSessionID else { return }
            finish(with: .failed(.transcriptionFailed), notify: true)
        }
    }

    private func transcribeRecording() async throws -> [VoiceInputVADTranscription] {
        guard let recordingURL else {
            throw VoiceInputLiveVADFailure.runtimeError
        }

        #if canImport(Speech)
        guard let recognizer = resolvedRecognizer(localeIdentifier: activeLocaleIdentifier) else {
            throw VoiceInputLiveVADFailure.recognizerUnavailable
        }
        guard recognizer.isAvailable else {
            throw VoiceInputLiveVADFailure.recognizerUnavailable
        }
        guard recognizer.supportsOnDeviceRecognition else {
            throw VoiceInputLiveVADFailure.onDeviceRecognitionUnavailable
        }

        let request = SFSpeechURLRecognitionRequest(url: recordingURL)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false

        let result = try await recognizeFinalResult(
            recognizer: recognizer,
            request: request
        )
        let chunks = Self.chunks(
            from: result,
            localeIdentifier: activeLocaleIdentifier
        )
        return VoiceInputLiveVADTranscriptionAssembler.transcriptions(
            segments: detectedSegments,
            chunks: chunks
        )
        #else
        throw VoiceInputLiveVADFailure.recognizerUnavailable
        #endif
    }

    #if canImport(Speech)
    private func recognizeFinalResult(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechURLRecognitionRequest
    ) async throws -> SFSpeechRecognitionResult {
        try await withCheckedThrowingContinuation { continuation in
            var hasResumed = false
            var recognitionTask: SFSpeechRecognitionTask?
            recognitionTask = recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal, !hasResumed {
                    hasResumed = true
                    recognitionTask?.cancel()
                    continuation.resume(returning: result)
                    return
                }

                if let error, !hasResumed {
                    hasResumed = true
                    recognitionTask?.cancel()
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    #endif

    private func cancelActiveSession(shouldNotifyCancelled: Bool) {
        guard eventHandler != nil || audioEngine != nil else { return }
        isCancelled = true
        stopAudioCapture()
        finish(with: .cancelled, notify: shouldNotifyCancelled)
    }

    private func finish(with event: VoiceInputLiveVADEvent, notify: Bool) {
        stopAudioCapture()
        if needsPlaybackRestoration {
            needsPlaybackRestoration = false
            restorePlaybackSession()
        }

        let eventHandler = self.eventHandler
        self.eventHandler = nil
        self.processor?.cancel()
        self.processor = nil
        cleanupRecordingFile()
        self.activeLocaleIdentifier = nil
        self.isStopping = false
        self.isCancelled = false
        self.detectedSegments = []
        self.activeDetectorLabel = VoiceInputWebRTCVADBackend.defaultDetectorLabel

        if notify {
            eventHandler?(event)
        }
    }

    private func cleanupRecordingFile() {
        if let recordingURL {
            try? FileManager.default.removeItem(at: recordingURL)
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(recordingURL)
        }
        recordingURL = nil
    }

    private static func makeRecordingURL() -> URL {
        let root = TaptionTemporaryWorkspace.voiceDirectory()
            .appendingPathComponent("LiveVAD", isDirectory: true)
        try? TaptionTemporaryWorkspace.ensureDirectory(root)
        return root
            .appendingPathComponent("voice-live-vad-\(UUID().uuidString)")
            .appendingPathExtension("caf")
    }
    #if canImport(Speech)
    private static func chunks(
        from result: SFSpeechRecognitionResult,
        localeIdentifier: String?
    ) -> [AppleSpeechTranscriptionChunk] {
        result.bestTranscription.segments.compactMap { segment in
            let text = normalizedTranscript(segment.substring)
            guard !text.isEmpty else { return nil }
            let startTime = max(0, segment.timestamp)
            let endTime = max(startTime + 0.05, segment.timestamp + segment.duration)
            return AppleSpeechTranscriptionChunk(
                startTime: startTime,
                endTime: endTime,
                text: text,
                isFinal: true,
                confidence: Double(segment.confidence),
                speaker: nil,
                backend: .sfSpeechRecognizerOnDevice,
                localeIdentifier: localeIdentifier
            )
        }
    }
    #endif
}

/// Owns the per-buffer capture pipeline (gain, file write, PCM conversion, VAD)
/// for a single live session. Every buffer is processed on a private serial
/// queue, so disk I/O and DSP stay off both the audio render thread and the main
/// actor. All mutable state below is confined to `queue`; only small, coalesced
/// progress/failure events hop back to the main-actor `owner`.
nonisolated final class LiveVoiceInputLiveVADProcessor: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.taption.voiceInput.liveVAD.processing")
    private let recordingFile: AVAudioFile
    private let converter: VoiceInputPCMInt16MonoConverter
    private let detector: VoiceInputWebRTCVADStream
    private let gainDecibels: Double
    private let sampleRate: Double
    private weak var owner: LiveVoiceInputLiveVADCapturer?

    // Queue-confined mutable state.
    private var recordedDuration: TimeInterval = 0
    private var lastProgressEmission: TimeInterval = 0
    private var detectedSegments: [VoiceInputVADSegment] = []
    private var isCancelled = false
    private var didFail = false

    init(
        owner: LiveVoiceInputLiveVADCapturer?,
        recordingFile: AVAudioFile,
        converter: VoiceInputPCMInt16MonoConverter,
        detector: VoiceInputWebRTCVADStream,
        gainDecibels: Double,
        sampleRate: Double
    ) {
        self.owner = owner
        self.recordingFile = recordingFile
        self.converter = converter
        self.detector = detector
        self.gainDecibels = gainDecibels
        self.sampleRate = sampleRate
    }

    /// Called from the audio render thread for every tap buffer. Hops the buffer
    /// onto the serial queue and returns immediately.
    func process(buffer: AVAudioPCMBuffer) {
        guard let copiedBuffer = VoiceInputAudioBufferSnapshot.copy(buffer) else {
            queue.async { [weak self] in self?.reportFailure() }
            return
        }
        let transfer = LiveVoiceInputAudioBufferTransfer(copiedBuffer)
        queue.async { [weak self] in
            self?.handle(buffer: transfer.buffer)
        }
    }

    /// Stops further buffer processing. Safe to call from any thread.
    func cancel() {
        queue.async { [weak self] in
            self?.isCancelled = true
        }
    }

    /// Flushes the detector and returns the accumulated segments plus recorded
    /// duration. Ordered strictly after every enqueued `process(buffer:)` because
    /// it runs on the same serial queue.
    func finalizeSegments() async throws -> (segments: [VoiceInputVADSegment], duration: TimeInterval) {
        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<(segments: [VoiceInputVADSegment], duration: TimeInterval), Error>) in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: (segments: [], duration: 0))
                    return
                }
                do {
                    let finalized = try self.detector.finalize(at: self.recordedDuration)
                    if !finalized.isEmpty {
                        self.detectedSegments.append(contentsOf: finalized)
                    }
                    continuation.resume(
                        returning: (segments: self.detectedSegments, duration: self.recordedDuration)
                    )
                } catch {
                    continuation.resume(throwing: VoiceInputLiveVADFailure.runtimeError)
                }
            }
        }
    }

    private func handle(buffer: AVAudioPCMBuffer) {
        guard !isCancelled, !didFail else { return }
        VoiceInputMicrophoneWaveformPolicy.applyGain(to: buffer, decibels: gainDecibels)
        do {
            try recordingFile.write(from: buffer)
        } catch {
            reportFailure()
            return
        }

        let bufferStart = recordedDuration
        let bufferDuration = Double(buffer.frameLength) / sampleRate
        let bufferEnd = bufferStart + bufferDuration
        recordedDuration = bufferEnd

        do {
            let samples = try converter.convert(buffer: buffer)
            let segments = try detector.consume(samples: samples)
            if !segments.isEmpty {
                detectedSegments.append(contentsOf: segments)
                emitProgress()
                return
            }
        } catch {
            reportFailure()
            return
        }

        if bufferEnd - lastProgressEmission >= 0.25 {
            emitProgress()
        }
    }

    private func emitProgress() {
        let segmentCount = detectedSegments.count
        let elapsedTime = recordedDuration
        lastProgressEmission = elapsedTime
        let owner = self.owner
        Task { @MainActor [weak owner] in
            owner?.handleStreamingProgress(
                detectedSegmentCount: segmentCount,
                elapsedTime: elapsedTime
            )
        }
    }

    private func reportFailure() {
        guard !didFail else { return }
        didFail = true
        let owner = self.owner
        Task { @MainActor [weak owner] in
            owner?.handleProcessingFailure()
        }
    }
}

/// Audio-tap buffers may be reused as soon as the render callback returns.
/// Copy the bytes synchronously so the serial DSP queue owns a stable value.
nonisolated enum VoiceInputAudioBufferSnapshot {
    static func copy(_ source: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(
            pcmFormat: source.format,
            frameCapacity: source.frameLength
        ) else { return nil }
        copy.frameLength = source.frameLength
        let sourceBuffers = UnsafeMutableAudioBufferListPointer(source.mutableAudioBufferList)
        let destinationBuffers = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        guard sourceBuffers.count == destinationBuffers.count else { return nil }
        for index in sourceBuffers.indices {
            guard let sourceData = sourceBuffers[index].mData,
                  let destinationData = destinationBuffers[index].mData else { return nil }
            let byteCount = Int(sourceBuffers[index].mDataByteSize)
            memcpy(destinationData, sourceData, byteCount)
            destinationBuffers[index].mDataByteSize = UInt32(byteCount)
        }
        return copy
    }
}

/// The transfer owns a unique copied PCM buffer; no other queue mutates it.
private nonisolated final class LiveVoiceInputAudioBufferTransfer: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer

    init(_ buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }
}

enum VoiceInputLiveVADTranscriptionAssembler {
    static func transcriptions(
        segments: [VoiceInputVADSegment],
        chunks: [AppleSpeechTranscriptionChunk]
    ) -> [VoiceInputVADTranscription] {
        let orderedChunks = chunks.sorted { lhs, rhs in
            if lhs.startTime != rhs.startTime { return lhs.startTime < rhs.startTime }
            if lhs.endTime != rhs.endTime { return lhs.endTime < rhs.endTime }
            return lhs.text < rhs.text
        }

        return segments.map { segment in
            VoiceInputVADTranscription(
                segment: segment,
                chunks: orderedChunks.filter { overlaps(segment: segment, chunk: $0) }
            )
        }
    }

    private static func overlaps(
        segment: VoiceInputVADSegment,
        chunk: AppleSpeechTranscriptionChunk
    ) -> Bool {
        let overlapStart = max(segment.startTime, chunk.startTime)
        let overlapEnd = min(segment.endTime, chunk.endTime)
        if overlapEnd > overlapStart {
            return true
        }
        let midpoint = chunk.startTime + ((chunk.endTime - chunk.startTime) / 2)
        return midpoint >= segment.startTime && midpoint <= segment.endTime
    }
}

#if canImport(Speech)
private func resolvedRecognizer(localeIdentifier: String?) -> SFSpeechRecognizer? {
    if let localeIdentifier, let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier)) {
        return recognizer
    }
    return SFSpeechRecognizer()
}

private func speechAuthorizationGranted() async -> Bool {
    await SpeechPermissionService.requestSpeechRecognitionPermission()
}
#endif

private func microphonePermissionGranted() async -> Bool {
    await SpeechPermissionService.requestMicrophonePermission()
}

private func normalizedLocaleIdentifier(_ localeIdentifier: String?) -> String? {
    let trimmed = localeIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines)
    if let trimmed, !trimmed.isEmpty {
        return trimmed
    }
    let current = Locale.current.identifier.trimmingCharacters(in: .whitespacesAndNewlines)
    return current.isEmpty ? nil : current
}

private func normalizedTranscript(_ transcript: String) -> String {
    transcript
        .replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
        .split(separator: "\n", omittingEmptySubsequences: false)
        .map { line in
            line.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
}
