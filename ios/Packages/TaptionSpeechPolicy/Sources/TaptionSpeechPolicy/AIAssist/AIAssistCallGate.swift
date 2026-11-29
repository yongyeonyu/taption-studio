import Foundation

// AIASST1128: client-side mirror of the relay's credit guard. The relay
// (Cloudflare Worker) stays the authority; this gate only stops requests the
// relay would refuse anyway, so a refused call never leaves the device.
// Order mirrors BOKKI trip-relay `ai-gate.js`: cooldown → input size → daily
// → per-minute → one in flight. A daily slot is charged only on success.

public enum AIAssistFeature: String, Equatable, Hashable, Sendable, CaseIterable, Codable {
    case contextCorrection = "context_correction"
    case speakerTone = "speaker_tone"
    case marginMemo = "margin_memo"
    case highlightScan = "highlight_scan"
    case cloudTranscription = "cloud_transcription"
}

public struct AIAssistQuota: Equatable, Sendable {
    public let dailyRequests: Int
    public let perMinute: Int
    public let maxInputCharacters: Int

    public init(dailyRequests: Int, perMinute: Int, maxInputCharacters: Int) {
        self.dailyRequests = dailyRequests
        self.perMinute = perMinute
        self.maxInputCharacters = maxInputCharacters
    }

    /// Starting values. The relay sends its live limits; the app adopts the
    /// smaller of the two so a stale build cannot exceed the server.
    public static func standard(for feature: AIAssistFeature) -> AIAssistQuota {
        switch feature {
        case .contextCorrection: AIAssistQuota(dailyRequests: 60, perMinute: 6, maxInputCharacters: 12_000)
        case .speakerTone: AIAssistQuota(dailyRequests: 20, perMinute: 3, maxInputCharacters: 24_000)
        case .marginMemo: AIAssistQuota(dailyRequests: 40, perMinute: 6, maxInputCharacters: 6_000)
        case .highlightScan: AIAssistQuota(dailyRequests: 10, perMinute: 2, maxInputCharacters: 40_000)
        // Characters here mean seconds of audio.
        case .cloudTranscription: AIAssistQuota(dailyRequests: 6, perMinute: 1, maxInputCharacters: 1_800)
        }
    }

    public func capped(by server: AIAssistQuota?) -> AIAssistQuota {
        guard let server else { return self }
        return AIAssistQuota(
            dailyRequests: min(dailyRequests, server.dailyRequests),
            perMinute: min(perMinute, server.perMinute),
            maxInputCharacters: min(maxInputCharacters, server.maxInputCharacters)
        )
    }
}

public enum AIAssistDenial: Equatable, Sendable {
    case coolingDown(until: Date)
    case inputTooLarge(limit: Int)
    case dailyLimitReached
    case rateLimited(retryAfter: TimeInterval)
    case busy
}

public struct AIAssistTicket: Equatable, Hashable, Sendable {
    public let feature: AIAssistFeature
    public let serial: Int
    public let startedAt: Date
}

public enum AIAssistGateDecision: Equatable, Sendable {
    case allowed(AIAssistTicket)
    case denied(AIAssistDenial)
}

public enum AIAssistSettlement: Equatable, Sendable {
    /// The relay answered and charged the call.
    case succeeded
    /// Nothing was charged (network failure, cancel, rejected output).
    case failedUncharged
    /// The relay paused this feature (budget pause or 429); stop until then.
    case pausedByServer(until: Date)
}

public struct AIAssistCallGate: Equatable, Sendable {
    public private(set) var dayIndex: Int?
    public private(set) var dailyCounts: [AIAssistFeature: Int] = [:]
    private var minuteStarts: [AIAssistFeature: [Date]] = [:]
    private var inFlight: [AIAssistFeature: Int] = [:]
    private var cooldownUntil: [AIAssistFeature: Date] = [:]
    private var serverQuotas: [AIAssistFeature: AIAssistQuota] = [:]
    private var nextSerial = 1
    public let utcOffsetSeconds: Int

    public init(utcOffsetSeconds: Int = 0) {
        self.utcOffsetSeconds = utcOffsetSeconds
    }

    public func quota(for feature: AIAssistFeature) -> AIAssistQuota {
        AIAssistQuota.standard(for: feature).capped(by: serverQuotas[feature])
    }

    public mutating func adoptServerQuota(_ quota: AIAssistQuota, for feature: AIAssistFeature) {
        serverQuotas[feature] = quota
    }

    public func remainingToday(_ feature: AIAssistFeature, now: Date) -> Int {
        let used = day(of: now) == dayIndex ? (dailyCounts[feature] ?? 0) : 0
        return max(0, quota(for: feature).dailyRequests - used)
    }

    public mutating func admit(
        _ feature: AIAssistFeature,
        inputSize: Int,
        now: Date
    ) -> AIAssistGateDecision {
        rollDay(now)
        if let until = cooldownUntil[feature] {
            if until > now { return .denied(.coolingDown(until: until)) }
            cooldownUntil[feature] = nil
        }
        let quota = quota(for: feature)
        if inputSize > quota.maxInputCharacters { return .denied(.inputTooLarge(limit: quota.maxInputCharacters)) }
        // Calls in flight count against the day so parallel starts cannot overrun it.
        let reserved = (dailyCounts[feature] ?? 0) + (inFlight[feature] ?? 0)
        if reserved >= quota.dailyRequests { return .denied(.dailyLimitReached) }
        let windowStart = now.addingTimeInterval(-60)
        let recent = (minuteStarts[feature] ?? []).filter { $0 > windowStart }
        minuteStarts[feature] = recent
        if recent.count >= quota.perMinute, let oldest = recent.first {
            return .denied(.rateLimited(retryAfter: max(1, oldest.addingTimeInterval(60).timeIntervalSince(now))))
        }
        if (inFlight[feature] ?? 0) > 0 { return .denied(.busy) }

        inFlight[feature, default: 0] += 1
        minuteStarts[feature, default: []].append(now)
        let ticket = AIAssistTicket(feature: feature, serial: nextSerial, startedAt: now)
        nextSerial += 1
        return .allowed(ticket)
    }

    public mutating func settle(_ ticket: AIAssistTicket, _ outcome: AIAssistSettlement, now: Date) {
        guard (inFlight[ticket.feature] ?? 0) > 0 else { return }
        inFlight[ticket.feature, default: 0] -= 1
        rollDay(now)
        switch outcome {
        case .succeeded:
            dailyCounts[ticket.feature, default: 0] += 1
        case .failedUncharged:
            break
        case .pausedByServer(let until):
            cooldownUntil[ticket.feature] = max(until, cooldownUntil[ticket.feature] ?? until)
        }
    }

    private func day(of date: Date) -> Int {
        Int(((date.timeIntervalSince1970 + Double(utcOffsetSeconds)) / 86_400).rounded(.down))
    }

    private mutating func rollDay(_ now: Date) {
        let today = day(of: now)
        if dayIndex != today {
            dayIndex = today
            dailyCounts = [:]
        }
    }
}
