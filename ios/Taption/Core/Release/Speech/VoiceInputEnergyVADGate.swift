import Foundation

struct VoiceInputEnergyVADGate: Sendable {
    let threshold: Float
    let releaseThreshold: Float
    let minimumSpeechDuration: TimeInterval
    let silenceHoldDuration: TimeInterval
    let leadingPadding: TimeInterval
    let trailingPadding: TimeInterval
    let leadingSupportMaximumDuration: TimeInterval

    private var pendingSpeechStart: TimeInterval?
    private var pendingEvidenceEndTime: TimeInterval?
    private var activeSpeechStart: TimeInterval?
    private var lastDetectedSpeechTime: TimeInterval?

    init(
        threshold: Float = 0.015,
        releaseThreshold: Float? = nil,
        minimumSpeechDuration: TimeInterval = 0.18,
        silenceHoldDuration: TimeInterval = 0.28,
        leadingPadding: TimeInterval = 0.06,
        trailingPadding: TimeInterval = 0.10,
        leadingSupportMaximumDuration: TimeInterval = 0
    ) {
        let resolvedThreshold = max(0.001, threshold.isFinite ? threshold : 0.015)
        let requestedReleaseThreshold = releaseThreshold.flatMap { $0.isFinite ? $0 : nil }
            ?? resolvedThreshold
        self.threshold = resolvedThreshold
        self.releaseThreshold = min(
            resolvedThreshold,
            max(0.001, requestedReleaseThreshold)
        )
        self.minimumSpeechDuration = max(0.1, minimumSpeechDuration.isFinite ? minimumSpeechDuration : 0.18)
        self.silenceHoldDuration = max(0.12, silenceHoldDuration.isFinite ? silenceHoldDuration : 0.28)
        self.leadingPadding = max(0, leadingPadding.isFinite ? leadingPadding : 0.06)
        self.trailingPadding = max(0, trailingPadding.isFinite ? trailingPadding : 0.10)
        self.leadingSupportMaximumDuration = max(
            0,
            leadingSupportMaximumDuration.isFinite ? leadingSupportMaximumDuration : 0
        )
    }

    mutating func consume(
        amplitude: Float,
        supportDetected: Bool = false,
        bufferStartTime: TimeInterval,
        bufferEndTime: TimeInterval,
        detectorSource: String
    ) -> VoiceInputVADSegment? {
        let clampedAmplitude = amplitude.isFinite ? max(0, amplitude) : 0
        let safeStart = max(0, bufferStartTime.isFinite ? bufferStartTime : 0)
        let safeEnd = max(safeStart, bufferEndTime.isFinite ? bufferEndTime : safeStart)

        if let activeSpeechStart, let lastDetectedSpeechTime {
            if clampedAmplitude > releaseThreshold {
                self.lastDetectedSpeechTime = safeEnd
                return nil
            }
            if safeStart - lastDetectedSpeechTime >= silenceHoldDuration {
                return finishSegment(
                    startTime: activeSpeechStart,
                    endTime: lastDetectedSpeechTime + trailingPadding,
                    detectorSource: detectorSource
                )
            }
            return nil
        }

        if clampedAmplitude > threshold {
            if pendingSpeechStart == nil {
                pendingSpeechStart = safeStart
            }
            pendingEvidenceEndTime = safeEnd
            lastDetectedSpeechTime = safeEnd

            if let pendingSpeechStart,
               safeEnd - pendingSpeechStart >= minimumSpeechDuration {
                activeSpeechStart = max(0, pendingSpeechStart - leadingPadding)
            }
            return nil
        }

        if supportDetected,
           leadingSupportMaximumDuration > 0,
           clampedAmplitude > releaseThreshold {
            let rollingSupportStart = max(
                safeStart,
                safeEnd - leadingSupportMaximumDuration
            )
            pendingSpeechStart = max(
                pendingSpeechStart ?? rollingSupportStart,
                rollingSupportStart
            )
            pendingEvidenceEndTime = safeEnd
            return nil
        }

        if let pendingEvidenceEndTime,
           pendingSpeechStart != nil,
           safeEnd - pendingEvidenceEndTime >= silenceHoldDuration {
            self.pendingSpeechStart = nil
            self.pendingEvidenceEndTime = nil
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
            pendingEvidenceEndTime = nil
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
        pendingEvidenceEndTime = nil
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
