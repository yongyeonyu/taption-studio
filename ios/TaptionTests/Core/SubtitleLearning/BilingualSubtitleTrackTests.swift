import Testing
@testable import Taption

private struct MockTranslateStage: TextEnhancementStage {
    let label = "mock_translate"
    let prefix: String
    func enhance(_ text: String, language: String?) async -> String { prefix + text }
}

struct BilingualSubtitleTrackTests {
    @Test @MainActor func staleTranslationCannotInstallAfterSubtitleEdit() {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        let sourceRevision = model.subtitleSourceRevision
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "new")]
        let installed = model.installPreparedBilingualSubtitleTrack(
            [BilingualCaption(id: UUID(), start: 0, end: 1, sourceText: "old", translatedText: "이전")],
            sourceRevision: sourceRevision,
            targetLanguage: "kor"
        )
        #expect(!installed)
    }

    @Test func buildPairsSourceWithTranslationPreservingTiming() async {
        let captions = [
            SourceCaption(start: 0.0, end: 2.0, text: "Hello"),
            SourceCaption(start: 2.0, end: 4.0, text: "World")
        ]
        let track = await BilingualSubtitleTrackBuilder.build(
            captions, using: MockTranslateStage(prefix: "[t] "), sourceLanguage: "eng"
        )
        #expect(track.count == 2)
        #expect(track[0].sourceText == "Hello")
        #expect(track[0].translatedText == "[t] Hello")
        #expect(track[0].start == 0.0 && track[0].end == 2.0)
    }

    @Test func bilingualSRTStacksSourceAboveTranslation() {
        let captions = [
            BilingualCaption(id: UUID(), start: 1.0, end: 2.5, sourceText: "Hello", translatedText: "안녕")
        ]
        let srt = BilingualSubtitleTrackBuilder.bilingualSRT(captions)
        #expect(srt.contains("00:00:01,000 --> 00:00:02,500"))
        #expect(srt.contains("Hello\n안녕"))
    }

    @Test func identityTranslationOmitsDuplicateLine() {
        // An unavailable/disabled translation path can return identity; the SRT
        // then carries only the source line, not a duplicate.
        let captions = [
            BilingualCaption(id: UUID(), start: 0, end: 1, sourceText: "same", translatedText: "same")
        ]
        let srt = BilingualSubtitleTrackBuilder.bilingualSRT(captions)
        let occurrences = srt.components(separatedBy: "same").count - 1
        #expect(occurrences == 1)
    }

    @Test func srtTimecodeFormatsHoursMinutesSecondsMillis() {
        #expect(BilingualSubtitleTrackBuilder.srtTimecode(3661.5) == "01:01:01,500")
        #expect(BilingualSubtitleTrackBuilder.srtTimecode(0) == "00:00:00,000")
    }

    @Test func adapterSkipsGapSegments() async {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "a"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true),
            SubtitleSegment(index: 3, start: 2, end: 3, text: "b")
        ]
        let track = await BilingualSubtitleTrackBuilder.build(
            segments: segments, using: MockTranslateStage(prefix: ""), sourceLanguage: nil
        )
        #expect(track.map(\.sourceText) == ["a", "b"])
    }
}
