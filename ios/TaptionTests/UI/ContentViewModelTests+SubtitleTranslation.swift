import Foundation
import Testing
@testable import Taption

@MainActor
@Suite("ContentViewModel subtitle translation bridge")
struct ContentViewModelSubtitleTranslationTests {
    @Test func sourceLanguagePrefersPinnedRecognitionThenImportProvenance() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        ]
        var state = model.subtitleTranslationState
        state.sourceLanguage = SubtitleSourceLanguageProvenance(
            languageTag: "ko",
            origin: .importMetadata
        )
        model.subtitleTranslationState = state

        model.applyEditorInterfaceSettings(
            EditorInterfaceSettings(voiceInputLocaleIdentifier: nil)
        )
        #expect(
            model.effectiveSubtitleTranslationSourceLanguage
                == SubtitleSourceLanguageProvenance(
                    languageTag: "ko",
                    origin: .importMetadata
                )
        )

        model.applyEditorInterfaceSettings(
            EditorInterfaceSettings(voiceInputLocaleIdentifier: "en-US")
        )
        #expect(
            model.effectiveSubtitleTranslationSourceLanguage
                == SubtitleSourceLanguageProvenance(
                    languageTag: "en-US",
                    origin: .recognitionMetadata
                )
        )
    }

    @Test func activeTrackOverlaysTextOnlyAndSourceEditStalesIt() throws {
        let model = ContentViewModel(previewMode: false)
        let source = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "원문", speaker: "화자 1"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        ]
        model.subtitles = source
        model.setSubtitleTranslationEnabled(true)
        #expect(model.addSubtitleTranslationTarget("en"))
        let revision = model.subtitleSourceRevision
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: source,
            sourceRevision: revision,
            sourceLanguage: .init(languageTag: "ko", origin: .importMetadata),
            targetLanguageTag: "en",
            providerID: .apple,
            outputStyle: .translatedOnly,
            responses: [
                .init(clientIdentifier: source[0].id.uuidString, translatedText: "Source")
            ]
        ))
        let result = SubtitleTranslationRunResult(
            generationID: UUID(),
            sourceRevision: revision,
            tracks: [track],
            failures: [:]
        )
        #expect(model.installSubtitleTranslationRunResult(result))
        let presented = model.subtitlesApplyingPreparedBilingualTrack(model.subtitles)
        #expect(presented.map(\.id) == source.map(\.id))
        #expect(presented[0].text == "Source")
        #expect(presented[0].start == source[0].start)
        #expect(presented[0].speaker == source[0].speaker)
        #expect(presented[1].isGap)
        #expect(model.subtitles[0].text == "원문")

        model.subtitles[0] = model.subtitles[0].updatingText("수정")
        #expect(model.activeSubtitleTranslationSegments() == nil)
        let allTracksAreStale = model.subtitleTranslationState.tracks
            .allSatisfy { $0.isStale }
        #expect(allTracksAreStale)
    }

    @Test func staleResultAndSixthTargetAreRejected() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        ]
        model.setSubtitleTranslationEnabled(true)
        for tag in ["en", "ja", "fr", "de", "es"] {
            #expect(model.addSubtitleTranslationTarget(tag))
        }
        #expect(!model.addSubtitleTranslationTarget("pt"))
        let stale = SubtitleTranslationRunResult(
            generationID: UUID(),
            sourceRevision: model.subtitleSourceRevision - 1,
            tracks: [],
            failures: [:]
        )
        #expect(!model.installSubtitleTranslationRunResult(stale))
    }

    @Test func filenameUsesSelectedAppLanguageAndPreservesMediaStem() throws {
        let model = ContentViewModel(previewMode: false)
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/My Video FINAL.MOV")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 1,
            currentFrame: 0,
            totalFrames: 30,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "My Video FINAL.MOV"
        )
        model.subtitles = [source]
        model.setSubtitleTranslationEnabled(true)
        #expect(model.addSubtitleTranslationTarget("en"))
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: model.subtitleSourceRevision,
            sourceLanguage: .init(languageTag: "ko", origin: .importMetadata),
            targetLanguageTag: "en",
            providerID: .apple,
            outputStyle: .translatedOnly,
            responses: [
                .init(
                    clientIdentifier: source.id.uuidString,
                    translatedText: "Translation"
                )
            ]
        ))
        #expect(model.installSubtitleTranslationRunResult(.init(
            generationID: UUID(),
            sourceRevision: model.subtitleSourceRevision,
            tracks: [track],
            failures: [:]
        )))

        let plans = try model.subtitleTranslationSRTPlans(
            displayLocaleIdentifier: "ko"
        )
        #expect(plans.map(\.filename) == ["My Video FINAL_영어.srt"])
    }

    @Test func translationPreferenceAndTrackChangesParticipateInDirtyState() throws {
        let model = ContentViewModel(previewMode: false)
        #expect(!model.hasUnsavedSubtitleTranslationChanges)
        model.setSubtitleTranslationEnabled(true)
        #expect(model.hasUnsavedSubtitleTranslationChanges)

        model.savedSubtitleTranslationState = model.subtitleTranslationState
        model.hasUnsavedSubtitleTranslationChanges = false
        #expect(model.addSubtitleTranslationTarget("ja"))
        #expect(model.hasUnsavedSubtitleTranslationChanges)
    }
}
