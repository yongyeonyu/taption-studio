import AVFoundation
import Foundation
import TaptionSpeechPolicy
#if canImport(Speech)
import Speech
#endif

enum VoiceInputPlaceholderPolicy {
    static let placeholderSource = "voice_input_pending"
    static let recognizedTranscriptSource = "voice_input_recognized"
    static let whisperRecognizedTranscriptSource = "WhisperKit Progressive Draft"

    static func isPendingPlaceholder(_ segment: SubtitleSegment) -> Bool {
        guard !segment.isGap else { return false }
        return segment.source == placeholderSource || segment.text == AppUIStrings.voiceInputPendingText
    }

    static func isRecognizedTranscript(_ segment: SubtitleSegment) -> Bool {
        guard !segment.isGap else { return false }
        return segment.source == recognizedTranscriptSource
            || segment.source == whisperRecognizedTranscriptSource
    }
}

enum VoiceSegmentSpeechInputPhase: String, Equatable, Codable, Sendable {
    case ready
    case requestingPermissions
    case listening
    case finalizing
    case review
    case failed
}

enum VoiceSegmentSpeechInputFailure: String, Equatable, Codable, Sendable {
    case speechPermissionDenied
    case microphonePermissionDenied
    case onDeviceRecognitionUnavailable
    case recognizerUnavailable
    case notSupportedInSimulator
    case noSpeechDetected
    case runtimeError

    var automationReason: String {
        rawValue
    }
}

struct VoiceSegmentSpeechInputSessionState: Equatable, Sendable {
    let segmentID: UUID
    let segmentIndex: Int
    let segmentRangeText: String
    let durationText: String
    let placeholderText: String
    let currentSubtitleText: String
    var transcript: String
    var phase: VoiceSegmentSpeechInputPhase
    var sourceLabel: String?
    var failure: VoiceSegmentSpeechInputFailure?
    var recordingStartedUptime: TimeInterval?
    var microphoneWaveformLevels: [Float]
    var transcriptPresentationRevision = 0
    /// R8 — sustained input-quality warning surfaced on the mic icon.
    var recordingQuality: VoiceInputRecordingQuality = .ok

    var presentsTranscriptInEditor: Bool {
        switch phase {
        case .listening, .finalizing, .review:
            return true
        case .ready, .requestingPermissions, .failed:
            return false
        }
    }
}

enum VoiceSegmentSpeechInputEvent: Sendable {
    case listening(sourceLabel: String)
    case transcript(String)
    case microphoneLevel(Float, isSpeechActive: Bool)
    case microphoneQuality(VoiceInputRecordingQuality)
    case finalTranscript(String, sourceLabel: String)
    case failed(VoiceSegmentSpeechInputFailure)
    case cancelled
}

nonisolated enum VoiceInputMicrophoneWaveformPolicy {
    static let sampleLimit = 36
    static let minimumUIUpdateInterval: TimeInterval = 0.08
    static let placeholderLevels: [Float] = Array(repeating: 0.08, count: 24)

    static func appending(level: Float, to levels: [Float]) -> [Float] {
        var updated = levels
        updated.append(clampedLevel(level))
        if updated.count > sampleLimit {
            updated.removeFirst(updated.count - sampleLimit)
        }
        return updated
    }

    static func clampedLevel(_ level: Float) -> Float {
        guard level.isFinite else { return 0 }
        return min(1, max(0, level))
    }

    static func gainMultiplier(for decibels: Double) -> Float {
        let resolved = decibels.isFinite ? decibels : EditorInterfaceSettings.defaultVoiceInputMicrophoneGainDecibels
        let clamped = min(
            max(resolved, EditorInterfaceSettings.minimumVoiceInputMicrophoneGainDecibels),
            EditorInterfaceSettings.maximumVoiceInputMicrophoneGainDecibels
        )
        return Float(pow(10, clamped / 20))
    }

    static func elapsedText(startedUptime: TimeInterval?, currentUptime: TimeInterval) -> String {
        guard let startedUptime, startedUptime.isFinite, currentUptime.isFinite else {
            return "00:00"
        }
        let elapsed = max(0, Int((currentUptime - startedUptime).rounded(.down)))
        return String(format: "%02d:%02d", elapsed / 60, elapsed % 60)
    }

    /// Raw linear RMS + peak amplitude of a buffer, in one pass. Peak feeds the
    /// R8 clipping check; RMS feeds both the cosmetic meter and the low-volume
    /// check. Measured after gain is applied, so it reflects the recorded signal.
    static func rawAmplitude(from buffer: AVAudioPCMBuffer) -> (rms: Float, peak: Float) {
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0, let channelData = buffer.floatChannelData else { return (0, 0) }

        let channelCount = max(1, Int(buffer.format.channelCount))
        var sum: Float = 0
        var peak: Float = 0
        var count = 0
        for channel in 0..<channelCount {
            let samples = channelData[channel]
            for index in 0..<frameLength {
                let sample = samples[index]
                sum += sample * sample
                peak = max(peak, abs(sample))
                count += 1
            }
        }
        guard count > 0 else { return (0, 0) }
        return (sqrt(sum / Float(count)), min(1, peak))
    }

    /// The cosmetic 0...1 meter height from a raw RMS value.
    static func displayLevel(fromRMS rms: Float) -> Float {
        clampedLevel(pow(min(1, rms * 25.0), 0.65))
    }

    static func applyGain(to buffer: AVAudioPCMBuffer, decibels: Double) {
        let multiplier = gainMultiplier(for: decibels)
        guard abs(multiplier - 1) > 0.0001 else { return }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0, let channelData = buffer.floatChannelData else { return }

        let channelCount = max(1, Int(buffer.format.channelCount))
        for channel in 0..<channelCount {
            let samples = channelData[channel]
            for index in 0..<frameLength {
                samples[index] = min(1, max(-1, samples[index] * multiplier))
            }
        }
    }
}

enum VoiceSegmentSpeechRecordingFormat: String, Equatable, Sendable {
    case m4a
    case wav

    var fileExtension: String {
        switch self {
        case .m4a:
            return "m4a"
        case .wav:
            return "wav"
        }
    }
}

enum VoiceSegmentSpeechRecordingQuality: String, Equatable, Sendable {
    case low
    case standard
    case high
}

@MainActor
protocol VoiceSegmentSpeechTranscribing: AnyObject {
    func start(
        localeIdentifier: String?,
        recordingFormat: VoiceSegmentSpeechRecordingFormat,
        recordingQuality: VoiceSegmentSpeechRecordingQuality,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceSegmentSpeechInputEvent) -> Void
    )
    func stop()
    func cancel()
    func consumeLatestRecordingFileURL() -> URL?
}

enum VoiceSegmentSpeechTranscriberFactory {
    @MainActor
    static func makeFromEnvironment() -> any VoiceSegmentSpeechTranscribing {
        let env = ProcessInfo.processInfo.environment
        if let transcript = env["AISS_MOCK_VOICE_INPUT_TRANSCRIPT"] {
            let localeIdentifier = env["AISS_MOCK_VOICE_INPUT_LOCALE"]
            let failure = env["AISS_MOCK_VOICE_INPUT_FAILURE"].flatMap(VoiceSegmentSpeechInputFailure.init(rawValue:))
            return MockVoiceSegmentSpeechTranscriber(
                transcript: transcript,
                localeIdentifier: localeIdentifier,
                failure: failure
            )
        }
        return LiveVoiceSegmentSpeechTranscriber()
    }
}

private enum VoiceSegmentSpeechInputSourceLabel {
    static func label(for backend: AppleSpeechAutoCaptionBackend, localeIdentifier: String?) -> String {
        SpeechAutoCaptionSegmentMapper.sourceLabel(for: backend, localeIdentifier: localeIdentifier)
    }
}

@MainActor
final class MockVoiceSegmentSpeechTranscriber: VoiceSegmentSpeechTranscribing {
    private let transcript: String
    private let localeIdentifier: String?
    private let failure: VoiceSegmentSpeechInputFailure?
    private var eventHandler: (@MainActor (VoiceSegmentSpeechInputEvent) -> Void)?
    private var didStop = false
    private var activeRecordingFormat: VoiceSegmentSpeechRecordingFormat = .m4a
    private var levelTimer: Timer?
    private var latestRecordingFileURL: URL?

    init(
        transcript: String,
        localeIdentifier: String? = nil,
        failure: VoiceSegmentSpeechInputFailure? = nil
    ) {
        self.transcript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        self.localeIdentifier = localeIdentifier
        self.failure = failure
    }

    func start(
        localeIdentifier: String?,
        recordingFormat: VoiceSegmentSpeechRecordingFormat,
        recordingQuality: VoiceSegmentSpeechRecordingQuality,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceSegmentSpeechInputEvent) -> Void
    ) {
        self.eventHandler = eventHandler
        didStop = false
        activeRecordingFormat = recordingFormat
        latestRecordingFileURL = nil

        if let failure {
            eventHandler(.failed(failure))
            self.eventHandler = nil
            return
        }

        let resolvedLocale = normalizedLocaleIdentifier(localeIdentifier ?? self.localeIdentifier)
        let sourceLabel = VoiceSegmentSpeechInputSourceLabel.label(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: resolvedLocale
        )
        eventHandler(.listening(sourceLabel: sourceLabel))

        if !transcript.isEmpty {
            eventHandler(.transcript(transcript))
        }

        levelTimer?.invalidate()
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                guard !self.didStop, self.eventHandler != nil else { return }
                let base = 0.35 + 0.25 * sin(Date().timeIntervalSince1970 * 4.5)
                let noise = Double.random(in: -0.15...0.15)
                let level = Float(max(0.05, min(0.85, base + noise)))
                self.eventHandler?(.microphoneLevel(level, isSpeechActive: false))
            }
        }
    }

    func stop() {
        guard !didStop else { return }
        levelTimer?.invalidate()
        levelTimer = nil
        didStop = true
        let transcript = transcript
        let sourceLabel = VoiceSegmentSpeechInputSourceLabel.label(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: normalizedLocaleIdentifier(localeIdentifier)
        )
        let eventHandler = self.eventHandler
        self.eventHandler = nil
        if transcript.isEmpty {
            eventHandler?(.failed(.noSpeechDetected))
        } else {
            var leasedFileURL: URL?
            if let fileURL = VoiceScriptTemporaryRecordingStore.makeTemporaryURL(
                format: activeRecordingFormat
            ) {
                TaptionManagedCacheTransactionCoordinator.beginActiveStorage(fileURL)
                leasedFileURL = fileURL
                try? transcript.data(using: .utf8)?.write(to: fileURL)
                latestRecordingFileURL = fileURL
            } else {
                latestRecordingFileURL = nil
            }
            eventHandler?(.finalTranscript(transcript, sourceLabel: sourceLabel))
            if let leasedFileURL {
                TaptionManagedCacheTransactionCoordinator.endActiveStorage(leasedFileURL)
            }
        }
    }

    func cancel() {
        levelTimer?.invalidate()
        levelTimer = nil
        let eventHandler = self.eventHandler
        self.eventHandler = nil
        didStop = false
        eventHandler?(.cancelled)
    }

    deinit {
        levelTimer?.invalidate()
    }

    func consumeLatestRecordingFileURL() -> URL? {
        defer { latestRecordingFileURL = nil }
        return latestRecordingFileURL
    }
}

@MainActor
final class LiveVoiceSegmentSpeechTranscriber: NSObject, VoiceSegmentSpeechTranscribing {
    private var audioEngine: AVAudioEngine?
    private var audioRecorder: AVAudioRecorder?
    #if canImport(Speech)
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    #endif
    private var eventHandler: (@MainActor (VoiceSegmentSpeechInputEvent) -> Void)?
    private var latestTranscript = ""
    private var activeSourceLabel = VoiceSegmentSpeechInputSourceLabel.label(
        for: .sfSpeechRecognizerOnDevice,
        localeIdentifier: nil
    )
    private var isStopping = false
    private var isCancelled = false
    private var activeLocaleIdentifier: String?
    private var activeRecordingFormat: VoiceSegmentSpeechRecordingFormat = .m4a
    private var activeRecordingQuality: VoiceSegmentSpeechRecordingQuality = .standard
    private var activeMicrophoneGainDecibels = EditorInterfaceSettings.defaultVoiceInputMicrophoneGainDecibels
    private var activeRecordingFileURL: URL?
    private var latestRecordingFileURL: URL?
    private var sessionGeneration = 0

    func start(
        localeIdentifier: String?,
        recordingFormat: VoiceSegmentSpeechRecordingFormat,
        recordingQuality: VoiceSegmentSpeechRecordingQuality,
        microphoneGainDecibels: Double,
        eventHandler: @escaping @MainActor (VoiceSegmentSpeechInputEvent) -> Void
    ) {
        cancelActiveSession(shouldNotifyCancelled: false)
        sessionGeneration &+= 1
        let generation = sessionGeneration
        self.eventHandler = eventHandler
        self.latestTranscript = ""
        self.isStopping = false
        self.isCancelled = false
        self.activeLocaleIdentifier = normalizedLocaleIdentifier(localeIdentifier)
        self.activeRecordingFormat = recordingFormat
        self.activeRecordingQuality = recordingQuality
        self.activeMicrophoneGainDecibels = microphoneGainDecibels
        self.activeRecordingFileURL = nil
        self.latestRecordingFileURL = nil
        self.activeSourceLabel = VoiceSegmentSpeechInputSourceLabel.label(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: activeLocaleIdentifier
        )

        #if targetEnvironment(simulator)
        finish(with: .failed(.notSupportedInSimulator), notify: true)
        #else
        #if canImport(Speech)
        Task { @MainActor in
            await startLiveSession(generation: generation)
        }
        #else
        finish(with: .failed(.recognizerUnavailable), notify: true)
        #endif
        #endif
    }

    func stop() {
        guard eventHandler != nil else { return }
        isStopping = true
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioRecorder?.stop()
        #if canImport(Speech)
        recognitionRequest?.endAudio()
        #endif
        if latestTranscript.isEmpty {
            finish(with: .failed(.noSpeechDetected), notify: true)
        } else {
            finish(
                with: .finalTranscript(latestTranscript, sourceLabel: activeSourceLabel),
                notify: true
            )
        }
    }

    func cancel() {
        sessionGeneration &+= 1
        cancelActiveSession(shouldNotifyCancelled: true)
    }

    func consumeLatestRecordingFileURL() -> URL? {
        defer { latestRecordingFileURL = nil }
        return latestRecordingFileURL
    }

    deinit {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioRecorder?.stop()
        if let fileURL = activeRecordingFileURL {
            try? FileManager.default.removeItem(at: fileURL)
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(fileURL)
        }
        #if canImport(Speech)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        #endif
    }

    #if canImport(Speech)
    private func startLiveSession(generation: Int) async {
        guard generation == sessionGeneration, eventHandler != nil else { return }
        guard await speechAuthorizationGranted() else {
            guard generation == sessionGeneration, eventHandler != nil else { return }
            finish(with: .failed(.speechPermissionDenied), notify: true)
            return
        }
        guard generation == sessionGeneration, eventHandler != nil else { return }
        guard await microphonePermissionGranted() else {
            guard generation == sessionGeneration, eventHandler != nil else { return }
            finish(with: .failed(.microphonePermissionDenied), notify: true)
            return
        }
        guard generation == sessionGeneration, eventHandler != nil else { return }

        let recognizer = resolvedRecognizer(localeIdentifier: activeLocaleIdentifier)
        guard let recognizer else {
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

        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            finish(with: .failed(.runtimeError), notify: true)
            return
        }

        do {
            try startTemporaryAudioRecording()
        } catch {
            finish(with: .failed(.runtimeError), notify: true)
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        recognitionRequest = request

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        // Coalesce the cosmetic level meter to ~25 Hz. The tap fires per audio
        // buffer (tens of Hz), so this gate — evaluated on the audio thread with
        // a last-emit timestamp — keeps the main-actor hop from flooding while
        // the recognition append below stays on every buffer. Mirrors the
        // simulated transcriber's ~10 Hz metering cadence.
        var lastMicrophoneLevelEmit: CFAbsoluteTime = 0
        // R8 — quality monitor state lives here, mutated only on the audio thread
        // (same pattern as lastMicrophoneLevelEmit); only the smoothed verdict
        // hops to the main actor, and only when it changes.
        var qualityMonitor = VoiceInputRecordingQualityMonitor()
        var lastEmittedQuality: VoiceInputRecordingQuality = .ok
        let microphoneGainDecibels = activeMicrophoneGainDecibels
        inputNode.installTap(onBus: 0, bufferSize: 1_024, format: format) { [weak self] buffer, _ in
            let gain = microphoneGainDecibels
            VoiceInputMicrophoneWaveformPolicy.applyGain(to: buffer, decibels: gain)
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastMicrophoneLevelEmit >= 0.04 {
                lastMicrophoneLevelEmit = now
                let amplitude = VoiceInputMicrophoneWaveformPolicy.rawAmplitude(from: buffer)
                let microphoneLevel = VoiceInputMicrophoneWaveformPolicy.displayLevel(fromRMS: amplitude.rms)
                let isSpeechActive = amplitude.rms
                    >= VoiceInputRecordingQualityPolicy.lowVolumeRMSThreshold
                let quality = qualityMonitor.ingest(rms: amplitude.rms, peak: amplitude.peak)
                let qualityChanged = quality != lastEmittedQuality
                lastEmittedQuality = quality
                Task { @MainActor [weak self] in
                    guard let self,
                          self.sessionGeneration == generation,
                          !self.isCancelled,
                          self.eventHandler != nil else { return }
                    self.eventHandler?(.microphoneLevel(
                        microphoneLevel,
                        isSpeechActive: isSpeechActive
                    ))
                    if qualityChanged {
                        self.eventHandler?(.microphoneQuality(quality))
                    }
                }
            }
            self?.recognitionRequest?.append(buffer)
        }

        do {
            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                Task { @MainActor in
                    guard self.sessionGeneration == generation,
                          self.eventHandler != nil else { return }
                    self.handleRecognitionCallback(
                        result: result,
                        error: error,
                        generation: generation
                    )
                }
            }
            engine.prepare()
            try engine.start()
            guard generation == sessionGeneration, eventHandler != nil else {
                engine.stop()
                inputNode.removeTap(onBus: 0)
                return
            }
            audioEngine = engine
            eventHandler?(.listening(sourceLabel: activeSourceLabel))
        } catch {
            inputNode.removeTap(onBus: 0)
            finish(with: .failed(.runtimeError), notify: true)
        }
    }

    private func handleRecognitionCallback(
        result: SFSpeechRecognitionResult?,
        error: Error?,
        generation: Int
    ) {
        guard generation == sessionGeneration, !isCancelled, eventHandler != nil else { return }

        if let result {
            let normalizedTranscript = normalizedTranscript(result.bestTranscription.formattedString)
            if !normalizedTranscript.isEmpty, normalizedTranscript != latestTranscript {
                latestTranscript = normalizedTranscript
                eventHandler?(.transcript(normalizedTranscript))
            }

            if result.isFinal {
                if normalizedTranscript.isEmpty {
                    finish(with: .failed(.noSpeechDetected), notify: true)
                } else {
                    finish(
                        with: .finalTranscript(normalizedTranscript, sourceLabel: activeSourceLabel),
                        notify: true
                    )
                }
            }
            return
        }

        guard error != nil else { return }
        if isStopping, !latestTranscript.isEmpty {
            finish(
                with: .finalTranscript(latestTranscript, sourceLabel: activeSourceLabel),
                notify: true
            )
            return
        }
        finish(with: .failed(latestTranscript.isEmpty ? .noSpeechDetected : .runtimeError), notify: true)
    }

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

    private func startTemporaryAudioRecording() throws {
        guard let fileURL = VoiceScriptTemporaryRecordingStore.makeTemporaryURL(
            format: activeRecordingFormat
        ) else {
            throw VoiceScriptTemporaryRecordingError.createFileURLFailed
        }
        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(fileURL)
        do {
            let recorder = try AVAudioRecorder(
                url: fileURL,
                settings: VoiceScriptTemporaryRecordingStore.recordingSettings(
                    for: activeRecordingFormat,
                    quality: activeRecordingQuality
                )
            )
            recorder.prepareToRecord()
            guard recorder.record() else {
                throw VoiceScriptTemporaryRecordingError.recordStartFailed
            }
            audioRecorder = recorder
            activeRecordingFileURL = fileURL
        } catch {
            try? FileManager.default.removeItem(at: fileURL)
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(fileURL)
            throw error
        }
    }

    private func cancelActiveSession(shouldNotifyCancelled: Bool) {
        guard eventHandler != nil || audioEngine != nil else { return }
        isCancelled = true
        finish(with: .cancelled, notify: shouldNotifyCancelled)
    }

    private func finish(with event: VoiceSegmentSpeechInputEvent, notify: Bool) {
        sessionGeneration &+= 1
        let leasedRecordingFileURL = activeRecordingFileURL
        let shouldKeepRecordingFile: Bool
        switch event {
        case .finalTranscript:
            shouldKeepRecordingFile = true
        case .listening, .transcript, .microphoneLevel, .microphoneQuality, .failed, .cancelled:
            shouldKeepRecordingFile = false
        }

        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
        audioRecorder?.stop()
        audioRecorder = nil
        if shouldKeepRecordingFile,
           let fileURL = activeRecordingFileURL,
           VoiceScriptTemporaryRecordingStore.fileHasContent(fileURL) {
            latestRecordingFileURL = fileURL
        } else if let fileURL = activeRecordingFileURL {
            try? FileManager.default.removeItem(at: fileURL)
            latestRecordingFileURL = nil
        }
        activeRecordingFileURL = nil
        #if canImport(Speech)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        #endif
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        AudioSessionManager.activatePlaybackSession()

        let handler = eventHandler
        eventHandler = nil
        latestTranscript = ""
        isStopping = false
        isCancelled = false
        activeLocaleIdentifier = nil

        if notify {
            handler?(event)
        }
        if let leasedRecordingFileURL {
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(leasedRecordingFileURL)
        }
    }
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

private enum VoiceScriptTemporaryRecordingStore {
    static func makeTemporaryURL(format: VoiceSegmentSpeechRecordingFormat) -> URL? {
        let root = TaptionTemporaryWorkspace.voiceDirectory()
            .appendingPathComponent("Script", isDirectory: true)
        do {
            try TaptionTemporaryWorkspace.ensureDirectory(root)
        } catch {
            return nil
        }
        let filename = "segment-\(UUID().uuidString).\(format.fileExtension)"
        return root.appendingPathComponent(filename)
    }

    static func recordingSettings(
        for format: VoiceSegmentSpeechRecordingFormat,
        quality: VoiceSegmentSpeechRecordingQuality
    ) -> [String: Any] {
        switch format {
        case .m4a:
            return [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate(for: quality),
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: aacBitRate(for: quality),
                AVEncoderAudioQualityKey: aacEncoderQuality(for: quality).rawValue
            ]
        case .wav:
            return [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sampleRate(for: quality),
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: linearPCMBitDepth(for: quality),
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false
            ]
        }
    }

    private static func sampleRate(for quality: VoiceSegmentSpeechRecordingQuality) -> Double {
        switch quality {
        case .low:
            return 22_050
        case .standard:
            return 44_100
        case .high:
            return 48_000
        }
    }

    private static func aacBitRate(for quality: VoiceSegmentSpeechRecordingQuality) -> Int {
        switch quality {
        case .low:
            return 48_000
        case .standard:
            return 96_000
        case .high:
            return 128_000
        }
    }

    private static func aacEncoderQuality(for quality: VoiceSegmentSpeechRecordingQuality) -> AVAudioQuality {
        switch quality {
        case .low:
            return .medium
        case .standard:
            return .high
        case .high:
            return .max
        }
    }

    private static func linearPCMBitDepth(for quality: VoiceSegmentSpeechRecordingQuality) -> Int {
        switch quality {
        case .high:
            return 24
        case .low, .standard:
            return 16
        }
    }

    static func fileHasContent(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
              let fileSize = values.fileSize else {
            return false
        }
        return fileSize > 0
    }
}

private enum VoiceScriptTemporaryRecordingError: Error {
    case createFileURLFailed
    case recordStartFailed
}
