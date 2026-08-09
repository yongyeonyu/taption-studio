import Foundation
import NaturalLanguage

nonisolated enum SpeakerAvatarExpressionAnalyzer {
    static let analyzerVersion = "apple-natural-language-v1"
    static let automaticConfidenceThreshold = 0.62

    private struct Candidate {
        let tile: Int
        let keywords: [String]
    }

    /// Only the approved core ten expression tiles participate in automatic
    /// selection. The remaining fifteen remain available to manual selection.
    private static let candidates: [Candidate] = [
        Candidate(tile: 2, keywords: ["happy", "great", "wonderful", "기뻐", "좋아", "최고", "행복", "嬉しい", "feliz"]),
        Candidate(tile: 3, keywords: ["haha", "lol", "laugh", "하하", "ㅋㅋ", "웃", "笑", "jaja"]),
        Candidate(tile: 4, keywords: ["love", "dear", "heart", "사랑", "좋아해", "고마워", "愛", "amor"]),
        Candidate(tile: 5, keywords: ["you can", "good luck", "cheer", "힘내", "화이팅", "응원", "頑張", "ánimo"]),
        Candidate(tile: 6, keywords: ["yes", "right", "agree", "exactly", "맞아", "그래", "동의", "はい", "sí"]),
        Candidate(tile: 7, keywords: ["think", "maybe", "wonder", "생각", "아마", "글쎄", "考", "quizá"]),
        Candidate(tile: 8, keywords: ["wow", "really", "unbelievable", "놀라", "정말", "세상에", "びっくり", "sorpresa"]),
        Candidate(tile: 9, keywords: ["sad", "sorry", "miss", "슬퍼", "속상", "미안", "悲", "triste"]),
        Candidate(tile: 10, keywords: ["angry", "hate", "furious", "화나", "짜증", "싫어", "怒", "enoj"]),
        Candidate(tile: 1, keywords: ["hello", "welcome", "thanks", "안녕", "반가", "감사", "こんにちは", "gracias"])
    ]

    static func analyze(
        text: String,
        voiceEnvelope: SpeakerAvatarVoiceEnvelope?,
        segmentDurationFrames: Int,
        fps: Double
    ) -> SpeakerAvatarAIExpression? {
        let normalizedText = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !normalizedText.isEmpty else { return nil }

        var scored = candidates.map { candidate in
            (candidate: candidate, score: lexicalScore(candidate, in: normalizedText))
        }
        applyNaturalLanguageScores(to: &scored, text: normalizedText, envelope: voiceEnvelope)
        applyVoiceToneScores(to: &scored, envelope: voiceEnvelope)
        if normalizedText.contains("!") {
            boost(tile: 8, by: 0.12, scores: &scored)
            boost(tile: 2, by: 0.05, scores: &scored)
        }
        if normalizedText.contains("?") {
            boost(tile: 7, by: 0.10, scores: &scored)
        }

        guard let winner = scored.max(by: { $0.score < $1.score }),
              winner.score >= automaticConfidenceThreshold else {
            return nil
        }
        let safeFPS = FrameTimeQuantizer.normalizeFPS(fps)
        let totalFrames = max(1, segmentDurationFrames)
        let highlightFrames = min(
            totalFrames,
            max(1, Int((safeFPS * 0.8).rounded()))
        )
        let start = max(0, min(totalFrames - highlightFrames, Int(Double(totalFrames) * 0.35)))
        return SpeakerAvatarAIExpression(
            selection: SpeakerAvatarTileSelection(
                pack: .expression,
                tile: winner.candidate.tile
            ),
            confidence: min(1, winner.score),
            highlightStartFrameOffset: start,
            highlightDurationFrames: highlightFrames,
            detectedLanguage: NLLanguageRecognizer.dominantLanguage(for: normalizedText)?.rawValue,
            analyzerVersion: analyzerVersion
        )
    }

    private static func lexicalScore(_ candidate: Candidate, in text: String) -> Double {
        let matches = candidate.keywords.reduce(0) { partial, keyword in
            partial + (text.contains(keyword) ? 1 : 0)
        }
        guard matches > 0 else { return 0 }
        return min(0.88, 0.66 + (Double(matches - 1) * 0.08))
    }

    /// Apple's on-device Natural Language sentiment model supplies the semantic
    /// signal. Keyword matches then distinguish nearby emotions, while the
    /// voice envelope breaks negative/high-energy ties between sadness and
    /// anger without sending subtitle or audio data off-device.
    private static func applyNaturalLanguageScores(
        to scores: inout [(candidate: Candidate, score: Double)],
        text: String,
        envelope: SpeakerAvatarVoiceEnvelope?
    ) {
        guard let firstIndex = text.indices.first else { return }
        let tagger = NLTagger(tagSchemes: [.sentimentScore])
        tagger.string = text
        let (tag, _) = tagger.tag(
            at: firstIndex,
            unit: .paragraph,
            scheme: .sentimentScore
        )
        guard let rawValue = tag?.rawValue,
              let sentiment = Double(rawValue),
              sentiment.isFinite else { return }
        if sentiment >= 0.55 {
            setMinimum(
                tile: 2,
                score: min(0.86, 0.62 + (sentiment * 0.22)),
                scores: &scores
            )
        } else if sentiment <= -0.55 {
            let highEnergy = (envelope?.meanEnergy ?? 0) >= 0.5
            setMinimum(
                tile: highEnergy ? 10 : 9,
                score: min(0.86, 0.62 + (abs(sentiment) * 0.22)),
                scores: &scores
            )
        }
    }

    private static func applyVoiceToneScores(
        to scores: inout [(candidate: Candidate, score: Double)],
        envelope: SpeakerAvatarVoiceEnvelope?
    ) {
        guard let envelope, !envelope.samples.isEmpty else { return }
        let mean = envelope.meanEnergy
        let peak = envelope.peakEnergy
        let variation = envelope.variation
        if peak > 0.82, variation > 0.15 {
            boost(tile: 8, by: 0.24, scores: &scores)
        }
        if mean > 0.62, variation > 0.12 {
            boost(tile: 2, by: 0.18, scores: &scores)
            boost(tile: 10, by: 0.12, scores: &scores)
        }
        if mean < 0.22, peak < 0.48 {
            boost(tile: 9, by: 0.16, scores: &scores)
            boost(tile: 7, by: 0.10, scores: &scores)
        }
    }

    private static func boost(
        tile: Int,
        by amount: Double,
        scores: inout [(candidate: Candidate, score: Double)]
    ) {
        guard let index = scores.firstIndex(where: { $0.candidate.tile == tile }) else { return }
        scores[index].score += amount
    }

    private static func setMinimum(
        tile: Int,
        score: Double,
        scores: inout [(candidate: Candidate, score: Double)]
    ) {
        guard let index = scores.firstIndex(where: { $0.candidate.tile == tile }) else { return }
        scores[index].score = max(scores[index].score, score)
    }
}
