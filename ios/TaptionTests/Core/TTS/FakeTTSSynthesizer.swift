import Foundation
@testable import Taption

/// Deterministic in-memory synthesizer for exercising the TTS planners without
/// AVFoundation. `measuredDuration` is a linear function of character count and
/// utterance rate, so tests can assert exact timings.
actor FakeTTSSynthesizer: TTSSynthesizing {
    /// Seconds per character at the default rate (0.5). Immutable so the
    /// `nonisolated` duration predictor can read it.
    let secondsPerCharacterAtDefaultRate: Double
    private(set) var synthesized: [TTSSynthesisRequest] = []
    private(set) var previewed: [TTSSynthesisRequest] = []
    private(set) var stopCount = 0

    init(secondsPerCharacterAtDefaultRate: Double = 0.1) {
        self.secondsPerCharacterAtDefaultRate = secondsPerCharacterAtDefaultRate
    }

    /// The duration the fake will report for a request — exposed so tests can
    /// predict planner behavior without repeating the formula.
    nonisolated func predictedDuration(for request: TTSSynthesisRequest) -> TimeInterval {
        let chars = Double(request.text.trimmingCharacters(in: .whitespacesAndNewlines).count)
        // Higher rate → shorter duration; guard against a zero rate.
        let rateFactor = Double(max(request.rate, 0.05)) / Double(TTSSynthesisRequest.defaultRate)
        return chars * secondsPerCharacterAtDefaultRate / rateFactor
    }

    func synthesize(_ request: TTSSynthesisRequest) async throws -> TTSSynthesisResult {
        let trimmed = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TTSSynthesisError.emptyText }
        synthesized.append(request)
        return TTSSynthesisResult(
            audioFileURL: URL(fileURLWithPath: "/tmp/fake-\(synthesized.count).caf"),
            measuredDuration: predictedDuration(for: request),
            voiceID: request.voiceID
        )
    }

    func speakPreview(_ request: TTSSynthesisRequest) async throws {
        let trimmed = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TTSSynthesisError.emptyText }
        previewed.append(request)
    }

    func stopPreview() {
        stopCount += 1
    }
}
