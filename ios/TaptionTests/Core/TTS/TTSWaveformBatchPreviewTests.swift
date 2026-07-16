import Foundation
import Testing
@testable import Taption

struct TTSWaveformProvenanceTests {
    private func seg(_ index: Int, _ start: Double, _ end: Double, gap: Bool = false) -> SubtitleSegment {
        SubtitleSegment(index: index, start: start, end: end, text: gap ? "" : "x", isGap: gap)
    }

    @Test func classifiesHumanVsSyntheticAndOmitsGaps() {
        let a = seg(1, 0, 1)
        let g = seg(2, 1, 2, gap: true)
        let b = seg(3, 2, 3)
        let regions = TTSWaveformProvenanceClassifier.regions(segments: [a, g, b], syntheticSegmentIDs: [b.id])
        #expect(regions.count == 2) // gap omitted
        #expect(regions.first { $0.segmentID == a.id }?.provenance == .human)
        #expect(regions.first { $0.segmentID == b.id }?.provenance == .synthetic)
    }

    @Test func hitTestFindsRegionAtTime() {
        let a = seg(1, 0, 1)
        let b = seg(2, 2, 3)
        let regions = TTSWaveformProvenanceClassifier.regions(segments: [a, b], syntheticSegmentIDs: [b.id])
        #expect(TTSWaveformProvenanceClassifier.region(at: 0.5, in: regions)?.segmentID == a.id)
        #expect(TTSWaveformProvenanceClassifier.region(at: 1.5, in: regions) == nil) // between rows
    }

    @Test func reRecordTargetOnlyMatchesSyntheticRegions() {
        let a = seg(1, 0, 1) // human
        let b = seg(2, 1, 2) // synthetic
        let regions = TTSWaveformProvenanceClassifier.regions(segments: [a, b], syntheticSegmentIDs: [b.id])
        #expect(TTSWaveformProvenanceClassifier.reRecordTarget(at: 0.5, in: regions) == nil)
        #expect(TTSWaveformProvenanceClassifier.reRecordTarget(at: 1.5, in: regions)?.segmentID == b.id)
    }
}

struct BatchDubbingExpansionTests {
    @Test func disabledProducesNoTracks() {
        #expect(BatchDubbingExpansion.tracks(for: BatchDubbingOptions(isEnabled: false)).isEmpty)
    }

    @Test func sourceLanguageOnlyWhenNoTargets() {
        let specs = BatchDubbingExpansion.tracks(for: BatchDubbingOptions(isEnabled: true, coverage: .full))
        #expect(specs.count == 1)
        #expect(specs[0].targetLanguage == nil)
        #expect(specs[0].coverage == .full)
    }

    @Test func oneTrackPerTargetLanguageDeduped() {
        let options = BatchDubbingOptions(isEnabled: true, coverage: .full, targetLanguages: ["en-US", "ko-KR", "EN-US"])
        let specs = BatchDubbingExpansion.tracks(for: options)
        #expect(specs.count == 2) // "EN-US" collapses with "en-US"
        #expect(specs.map(\.targetLanguage) == ["en-US", "ko-KR"])
    }

    @Test func fillGapsCoverageThreadsRecordedIDs() {
        let id = UUID()
        let options = BatchDubbingOptions(isEnabled: true, coverage: .fillGaps)
        let specs = BatchDubbingExpansion.tracks(for: options, recordedSegmentIDs: [id])
        #expect(specs[0].coverage == .fillGaps(recordedSegmentIDs: [id]))
    }
}

struct TTSPreviewRequestBuilderTests {
    @Test func splitsSentencesWhenNoIPA() {
        let requests = TTSPreviewRequestBuilder.requests(
            text: "Hi there. Really?", voiceID: "v", languageBCP47: "en-US"
        )
        #expect(requests.count == 2)
        #expect(requests[1].pitchMultiplier > requests[0].pitchMultiplier) // question rises
    }

    @Test func keepsSingleUtteranceWhenIPAPresent() {
        let dict = PronunciationDictionary(rules: [PronunciationRule(term: "Taption", ipa: "ˈtæpʃən")])
        let requests = TTSPreviewRequestBuilder.requests(
            text: "Use Taption. Now?", voiceID: "v", languageBCP47: "en-US",
            pronunciation: dict
        )
        #expect(requests.count == 1)
        #expect(requests[0].ipaSpans.count == 1)
    }

    @Test func appliesRateFitForTimingRehearsal() {
        let fitter = TTSRateFitter(estimator: TTSDurationEstimator(latinCharactersPerSecond: 10, cjkCharactersPerSecond: 5))
        let natural = TTSPreviewRequestBuilder.requests(
            text: "abcdefghij", voiceID: "v", languageBCP47: "en-US", applyProsody: false
        )
        let fitted = TTSPreviewRequestBuilder.requests(
            text: "abcdefghij", voiceID: "v", languageBCP47: "en-US", applyProsody: false,
            rateFitter: fitter, targetDuration: 0.5 // must speed up
        )
        #expect(fitted[0].rate > natural[0].rate)
    }

    @Test func emptyTextYieldsNoRequests() {
        #expect(TTSPreviewRequestBuilder.requests(text: "   ", voiceID: nil, languageBCP47: nil).isEmpty)
    }
}
