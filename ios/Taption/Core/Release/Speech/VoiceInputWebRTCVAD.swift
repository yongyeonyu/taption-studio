import AVFoundation
import Foundation

nonisolated enum VoiceInputWebRTCVADBackend {
    nonisolated static let defaultDetectorLabel = "WebRTC VAD (BSD)"
    nonisolated static let detectorSource = "webrtc_vad_bsd"
    static let mockDetectorSource = "mock_webrtc_vad_bsd"
    static let defaultMode = 2
    static let defaultFrameDurationMilliseconds = 20
    static let supportedSampleRates = [8_000, 16_000, 32_000, 48_000]

    static func preferredSampleRate(for inputSampleRate: Double) -> Int {
        let rounded = Int(inputSampleRate.rounded())
        if supportedSampleRates.contains(rounded) {
            return rounded
        }
        return 48_000
    }
}

nonisolated enum VoiceInputWebRTCVADStreamError: Error {
    case detectorCreateFailed
    case detectorReleased
    case invalidFrame
    case converterCreateFailed
    case converterFailed
}

nonisolated struct VoiceInputSpeechDecisionSegmenter {
    let minimumSpeechDuration: TimeInterval
    let silenceHoldDuration: TimeInterval
    let leadingPadding: TimeInterval
    let trailingPadding: TimeInterval

    private var pendingSpeechStart: TimeInterval?
    private var activeSpeechStart: TimeInterval?
    private var lastDetectedSpeechTime: TimeInterval?

    init(
        minimumSpeechDuration: TimeInterval = 0.18,
        silenceHoldDuration: TimeInterval = 0.28,
        leadingPadding: TimeInterval = 0.06,
        trailingPadding: TimeInterval = 0.10
    ) {
        self.minimumSpeechDuration = max(0.1, minimumSpeechDuration.isFinite ? minimumSpeechDuration : 0.18)
        self.silenceHoldDuration = max(0.12, silenceHoldDuration.isFinite ? silenceHoldDuration : 0.28)
        self.leadingPadding = max(0, leadingPadding.isFinite ? leadingPadding : 0.06)
        self.trailingPadding = max(0, trailingPadding.isFinite ? trailingPadding : 0.10)
    }

    mutating func consume(
        isSpeechDetected: Bool,
        bufferStartTime: TimeInterval,
        bufferEndTime: TimeInterval,
        detectorSource: String
    ) -> VoiceInputVADSegment? {
        let safeStart = max(0, bufferStartTime.isFinite ? bufferStartTime : 0)
        let safeEnd = max(safeStart, bufferEndTime.isFinite ? bufferEndTime : safeStart)

        if isSpeechDetected {
            if pendingSpeechStart == nil {
                pendingSpeechStart = safeStart
            }
            lastDetectedSpeechTime = safeEnd

            if activeSpeechStart == nil,
               let pendingSpeechStart,
               safeEnd - pendingSpeechStart >= minimumSpeechDuration {
                activeSpeechStart = max(0, pendingSpeechStart - leadingPadding)
            }
            return nil
        }

        if let activeSpeechStart, let lastDetectedSpeechTime {
            if safeStart - lastDetectedSpeechTime >= silenceHoldDuration {
                return finishSegment(
                    startTime: activeSpeechStart,
                    endTime: lastDetectedSpeechTime + trailingPadding,
                    detectorSource: detectorSource
                )
            }
            return nil
        }

        if let lastDetectedSpeechTime,
           pendingSpeechStart != nil,
           safeEnd - lastDetectedSpeechTime >= silenceHoldDuration {
            self.pendingSpeechStart = nil
            self.lastDetectedSpeechTime = nil
        }

        return nil
    }

    mutating func finalize(
        at sessionEndTime: TimeInterval,
        detectorSource: String
    ) -> VoiceInputVADSegment? {
        let safeEnd = max(0, sessionEndTime.isFinite ? sessionEndTime : 0)
        guard let activeSpeechStart else {
            pendingSpeechStart = nil
            lastDetectedSpeechTime = nil
            return nil
        }

        let lastSpeechEnd = max(lastDetectedSpeechTime ?? activeSpeechStart, safeEnd)
        return finishSegment(
            startTime: activeSpeechStart,
            endTime: lastSpeechEnd + trailingPadding,
            detectorSource: detectorSource
        )
    }

    private mutating func finishSegment(
        startTime: TimeInterval,
        endTime: TimeInterval,
        detectorSource: String
    ) -> VoiceInputVADSegment? {
        let normalizedStart = max(0, startTime)
        let normalizedEnd = max(normalizedStart, endTime)

        pendingSpeechStart = nil
        activeSpeechStart = nil
        lastDetectedSpeechTime = nil

        guard normalizedEnd - normalizedStart >= minimumSpeechDuration else {
            return nil
        }

        return VoiceInputVADSegment(
            startTime: normalizedStart,
            endTime: normalizedEnd,
            detectorSource: detectorSource,
            confidence: nil
        )
    }
}

nonisolated final class VoiceInputPCMInt16MonoConverter {
    private let targetFormat: AVAudioFormat
    private let converter: AVAudioConverter?

    init(
        sourceFormat: AVAudioFormat,
        targetSampleRate: Double
    ) throws {
        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: targetSampleRate,
            channels: 1,
            interleaved: false
        ) else {
            throw VoiceInputWebRTCVADStreamError.converterCreateFailed
        }

        self.targetFormat = targetFormat

        if sourceFormat.sampleRate == targetFormat.sampleRate,
           sourceFormat.channelCount == targetFormat.channelCount,
           sourceFormat.commonFormat == targetFormat.commonFormat,
           sourceFormat.isInterleaved == targetFormat.isInterleaved {
            self.converter = nil
            return
        }

        guard let converter = AVAudioConverter(from: sourceFormat, to: targetFormat) else {
            throw VoiceInputWebRTCVADStreamError.converterCreateFailed
        }
        self.converter = converter
    }

    func convert(buffer: AVAudioPCMBuffer) throws -> [Int16] {
        if converter == nil {
            return Self.extractSamples(from: buffer)
        }

        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(max(1, ceil(Double(buffer.frameLength) * ratio) + 8))
        guard let outputBuffer = AVAudioPCMBuffer(
            pcmFormat: targetFormat,
            frameCapacity: capacity
        ) else {
            throw VoiceInputWebRTCVADStreamError.converterCreateFailed
        }

        let input = VoiceInputPCMBufferReference(buffer)
        var didFeedInput = false
        var error: NSError?
        let status = converter?.convert(to: outputBuffer, error: &error) { _, outStatus in
            if didFeedInput {
                outStatus.pointee = .noDataNow
                return nil
            }
            didFeedInput = true
            outStatus.pointee = .haveData
            return input.buffer
        } ?? .error

        if error != nil || status == .error {
            throw VoiceInputWebRTCVADStreamError.converterFailed
        }

        return Self.extractSamples(from: outputBuffer)
    }

    private static func extractSamples(from buffer: AVAudioPCMBuffer) -> [Int16] {
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0,
              let channel = buffer.int16ChannelData?.pointee else {
            return []
        }
        return Array(UnsafeBufferPointer(start: channel, count: frameCount))
    }
}

/// `AVAudioConverter` invokes its input block synchronously during `convert`.
/// Keep the SDK's unchecked Sendable boundary scoped to that call.
private nonisolated final class VoiceInputPCMBufferReference: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer

    init(_ buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }
}

nonisolated final class VoiceInputWebRTCVADStream {
    let sampleRate: Int
    let frameSampleCount: Int
    let detectorLabel: String
    let detectorSource: String

    private var handle: UnsafeMutableRawPointer?
    private var pendingSamples: [Int16] = []
    private var processedSamples = 0
    private var segmenter: VoiceInputSpeechDecisionSegmenter

    init(
        sampleRate: Int,
        mode: Int = VoiceInputWebRTCVADBackend.defaultMode,
        detectorLabel: String = "WebRTC VAD (BSD)",
        detectorSource: String = VoiceInputWebRTCVADBackend.detectorSource,
        frameDurationMilliseconds: Int = VoiceInputWebRTCVADBackend.defaultFrameDurationMilliseconds,
        minimumSpeechDuration: TimeInterval = 0.18,
        silenceHoldDuration: TimeInterval = 0.28,
        leadingPadding: TimeInterval = 0.06,
        trailingPadding: TimeInterval = 0.10
    ) throws {
        guard VoiceInputWebRTCVADBackend.supportedSampleRates.contains(sampleRate) else {
            throw VoiceInputWebRTCVADStreamError.detectorCreateFailed
        }

        let frameSampleCount = (sampleRate * frameDurationMilliseconds) / 1_000
        guard frameSampleCount > 0 else {
            throw VoiceInputWebRTCVADStreamError.detectorCreateFailed
        }

        guard let handle = AISSVoiceInputWebRTCVADCreate(Int32(sampleRate), Int32(mode)) else {
            throw VoiceInputWebRTCVADStreamError.detectorCreateFailed
        }

        self.sampleRate = sampleRate
        self.frameSampleCount = frameSampleCount
        self.detectorLabel = detectorLabel
        self.detectorSource = detectorSource
        self.handle = handle
        self.segmenter = VoiceInputSpeechDecisionSegmenter(
            minimumSpeechDuration: minimumSpeechDuration,
            silenceHoldDuration: silenceHoldDuration,
            leadingPadding: leadingPadding,
            trailingPadding: trailingPadding
        )
    }

    deinit {
        if let handle {
            AISSVoiceInputWebRTCVADDestroy(handle)
        }
    }

    func consume(samples: [Int16]) throws -> [VoiceInputVADSegment] {
        guard !samples.isEmpty else { return [] }
        pendingSamples.append(contentsOf: samples)

        var segments: [VoiceInputVADSegment] = []
        while pendingSamples.count >= frameSampleCount {
            let frame = Array(pendingSamples.prefix(frameSampleCount))
            pendingSamples.removeFirst(frameSampleCount)

            let frameStart = processedDuration
            let frameEnd = Double(processedSamples + frameSampleCount) / Double(sampleRate)
            processedSamples += frameSampleCount

            if let segment = try processFrame(
                frame,
                bufferStartTime: frameStart,
                bufferEndTime: frameEnd
            ) {
                segments.append(segment)
            }
        }

        return segments
    }

    func finalize(at sessionEndTime: TimeInterval) throws -> [VoiceInputVADSegment] {
        var segments: [VoiceInputVADSegment] = []

        if !pendingSamples.isEmpty {
            let remainingCount = pendingSamples.count
            let frameStart = processedDuration
            let actualEnd = frameStart + (Double(remainingCount) / Double(sampleRate))
            var paddedFrame = pendingSamples
            if remainingCount < frameSampleCount {
                paddedFrame.append(contentsOf: repeatElement(0, count: frameSampleCount - remainingCount))
            }
            pendingSamples.removeAll(keepingCapacity: true)
            processedSamples += remainingCount

            if let segment = try processFrame(
                paddedFrame,
                bufferStartTime: frameStart,
                bufferEndTime: actualEnd
            ) {
                segments.append(segment)
            }
        }

        let finalEndTime = max(sessionEndTime, processedDuration)
        if let finalSegment = segmenter.finalize(at: finalEndTime, detectorSource: detectorSource) {
            segments.append(finalSegment)
        }

        return segments
    }

    private var processedDuration: TimeInterval {
        Double(processedSamples) / Double(sampleRate)
    }

    private func processFrame(
        _ frame: [Int16],
        bufferStartTime: TimeInterval,
        bufferEndTime: TimeInterval
    ) throws -> VoiceInputVADSegment? {
        guard let handle else {
            throw VoiceInputWebRTCVADStreamError.detectorReleased
        }

        let result = frame.withUnsafeBufferPointer { bufferPointer in
            AISSVoiceInputWebRTCVADProcess(handle, bufferPointer.baseAddress, bufferPointer.count)
        }
        guard result >= 0 else {
            throw VoiceInputWebRTCVADStreamError.invalidFrame
        }

        return segmenter.consume(
            isSpeechDetected: result > 0,
            bufferStartTime: bufferStartTime,
            bufferEndTime: bufferEndTime,
            detectorSource: detectorSource
        )
    }
}
