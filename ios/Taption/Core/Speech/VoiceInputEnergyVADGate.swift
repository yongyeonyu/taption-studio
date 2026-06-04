import Foundation

struct VoiceInputEnergyVADGate: Sendable {
    let threshold: Float
    let minimumSpeechDuration: TimeInterval
    let silenceHoldDuration: TimeInterval
    let leadingPadding: TimeInterval
    let trailingPadding: TimeInterval

    private var pendingSpeechStart: TimeInterval?
    private var activeSpeechStart: TimeInterval?
    private var lastDetectedSpeechTime: TimeInterval?

    init(
        threshold: Float = 0.015,
        minimumSpeechDuration: TimeInterval = 0.18,
        silenceHoldDuration: TimeInterval = 0.28,
        leadingPadding: TimeInterval = 0.06,
        trailingPadding: TimeInterval = 0.10
    ) {
        self.threshold = max(0.001, threshold.isFinite ? threshold : 0.015)
        self.minimumSpeechDuration = max(0.1, minimumSpeechDuration.isFinite ? minimumSpeechDuration : 0.18)
        self.silenceHoldDuration = max(0.12, silenceHoldDuration.isFinite ? silenceHoldDuration : 0.28)
        self.leadingPadding = max(0, leadingPadding.isFinite ? leadingPadding : 0.06)
        self.trailingPadding = max(0, trailingPadding.isFinite ? trailingPadding : 0.10)
    }

    mutating func consume(
        amplitude: Float,
        bufferStartTime: TimeInterval,
        bufferEndTime: TimeInterval,
        detectorSource: String
    ) -> VoiceInputVADSegment? {
        let clampedAmplitude = amplitude.isFinite ? max(0, amplitude) : 0
        let safeStart = max(0, bufferStartTime.isFinite ? bufferStartTime : 0)
        let safeEnd = max(safeStart, bufferEndTime.isFinite ? bufferEndTime : safeStart)

        if clampedAmplitude >= threshold {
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
