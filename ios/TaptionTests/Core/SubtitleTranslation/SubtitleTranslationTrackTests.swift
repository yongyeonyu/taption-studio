import Foundation
import Testing
@testable import Taption

@Suite("Subtitle translation tracks")
struct SubtitleTranslationTrackTests {
    @Test func translatedOnlyAcceptsFiveTargetsAndRejectsTheSixth() {
        var state = SubtitleTranslationProjectState.initial
        state.isEnabled = true
        for tag in ["en", "ja", "fr", "de", "es"] {
            let didAdd = state.addTargetLanguage(tag)
            #expect(didAdd)
        }
        let didAddSixth = state.addTargetLanguage("pt")
        let didAddDuplicate = state.addTargetLanguage("EN")
        #expect(!didAddSixth)
        #expect(!didAddDuplicate)
        #expect(state.targetLanguageTags == ["en", "ja", "fr", "de", "es"])

        state.setOutputStyle(.translationAndOriginal)
        #expect(state.targetLanguageTags == ["en"])
        let didAddSecondBilingualTarget = state.addTargetLanguage("ja")
        #expect(!didAddSecondBilingualTarget)
    }

    @Test func outOfOrderResponsesMapByStableIDAndIdenticalNamesSucceed() throws {
        let source = makeSegments()
        let responses = [
            AppleSubtitleTranslationBatchItem(
                clientIdentifier: source[1].id.uuidString,
                translatedText: "Taption"
            ),
            AppleSubtitleTranslationBatchItem(
                clientIdentifier: source[0].id.uuidString,
                translatedText: "안녕하세요"
            )
        ]
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: source,
            sourceRevision: 7,
            sourceLanguage: .init(languageTag: "en-US", origin: .recognitionMetadata),
            targetLanguageTag: "ko-KR",
            providerID: .apple,
            outputStyle: .translatedOnly,
            responses: responses
        ))

        #expect(track.cues.map(\.translatedText) == ["안녕하세요", "Taption"])
        #expect(track.validates(sourceSegments: source, sourceRevision: 7))
        #expect(track.cues[1].requestSucceeded)

        let duplicate = responses + [responses[0]]
        #expect(SubtitleTranslationTrackBuilder.build(
            sourceSegments: source,
            sourceRevision: 7,
            sourceLanguage: .init(languageTag: "en", origin: .recognitionMetadata),
            targetLanguageTag: "ko",
            providerID: .apple,
            outputStyle: .translatedOnly,
            responses: duplicate
        ) == nil)
    }

    @Test func bilingualPresentationIsTargetFirstAndPreservesFrameSpeakerAndAvatarTruth() throws {
        let source = makeSegments()
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: source,
            sourceRevision: 9,
            sourceLanguage: .init(languageTag: "ko", origin: .importMetadata),
            targetLanguageTag: "en",
            providerID: .apple,
            outputStyle: .translationAndOriginal,
            responses: [
                .init(
                    clientIdentifier: source[0].id.uuidString,
                    translatedText: "Hello\nthere"
                ),
                .init(
                    clientIdentifier: source[1].id.uuidString,
                    translatedText: "Taption"
                )
            ]
        ))
        let presented = try #require(track.presentationSegments())
        #expect(presented[0].text == "Hello there\n(Hello)")
        #expect(presented[0].id == source[0].id)
        #expect(presented[0].start == source[0].start)
        #expect(presented[0].end == source[0].end)
        #expect(presented[0].speaker == source[0].speaker)
        #expect(presented[0].speakerLineAssignments == source[0].speakerLineAssignments)
        #expect(presented[0].speakerAvatarLinePerformances == source[0].speakerAvatarLinePerformances)
        #expect(presented[1].text == "Taption\n(Taption)")
    }

    @Test func anySourceMutationStalesTheTrackWithoutChangingCanonicalText() throws {
        let source = makeSegments()
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: source,
            sourceRevision: 2,
            sourceLanguage: .init(languageTag: "en", origin: .appleDetection),
            targetLanguageTag: "ko",
            providerID: .apple,
            outputStyle: .translatedOnly,
            responses: source.map {
                .init(clientIdentifier: $0.id.uuidString, translatedText: "번역 \($0.index)")
            }
        ))
        var edited = source
        edited[0] = edited[0].updatingText("Changed")
        #expect(!track.validates(sourceSegments: edited, sourceRevision: 3))
        #expect(source.map(\.text) == ["Hello", "Taption"])
    }

    @Test func blankNonGapRowsAreExcludedConsistentlyAndWrongStyleCannotInstall() throws {
        let source = makeSegments() + [
            SubtitleSegment(index: 3, start: 5, end: 6, text: "   ")
        ]
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: source,
            sourceRevision: 3,
            sourceLanguage: .init(languageTag: "en", origin: .importMetadata),
            targetLanguageTag: "ko",
            providerID: .apple,
            outputStyle: .translatedOnly,
            responses: makeSegments().map {
                .init(
                    clientIdentifier: $0.id.uuidString,
                    translatedText: "번역 \($0.index)"
                )
            }
        ))

        #expect(track.validates(sourceSegments: source, sourceRevision: 3))
        #expect(track.matchesSourceSegmentsIgnoringRevision(source))

        var incompatibleState = SubtitleTranslationProjectState.initial
        incompatibleState.isEnabled = true
        incompatibleState.setOutputStyle(.translationAndOriginal)
        incompatibleState.targetLanguageTags = ["ko"]
        let installedWrongStyle = incompatibleState.install(track)
        #expect(!installedWrongStyle)
    }

    private func makeSegments() -> [SubtitleSegment] {
        [
            SubtitleSegment(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                index: 1,
                start: 1.25,
                end: 2.5,
                text: "Hello",
                speaker: "Speaker 1",
                speakerLineAssignments: ["Speaker 1"],
                source: "fixture"
            ),
            SubtitleSegment(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
                index: 2,
                start: 3,
                end: 4.75,
                text: "Taption",
                speaker: "Speaker 2",
                source: "fixture"
            )
        ]
    }
}
