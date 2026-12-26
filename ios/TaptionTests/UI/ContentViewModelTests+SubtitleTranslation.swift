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

    @Test func effectivePresentationSnapshotOverlaysActiveTrackWithoutMutatingSource() throws {
        let model = ContentViewModel(previewMode: false)
        let source = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "원문",
                speaker: "화자 1",
                speakerLineAssignments: ["화자 1"],
                speakerAvatarLinePerformances: [.init(animationSeed: 1)]
            ),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        ]
        model.subtitles = source
        model.setSubtitleTranslationEnabled(true)
        model.setSubtitleTranslationOutputStyle(.translationAndOriginal)
        #expect(model.addSubtitleTranslationTarget("en"))
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: source,
            sourceRevision: model.subtitleSourceRevision,
            sourceLanguage: .init(
                languageTag: "ko",
                origin: .importMetadata
            ),
            targetLanguageTag: "en",
            providerID: .apple,
            outputStyle: .translationAndOriginal,
            responses: [
                .init(
                    clientIdentifier: source[0].id.uuidString,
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

        let snapshot = model.effectiveSubtitlePresentationSnapshot(for: source)

        #expect(snapshot.sourceRevision == model.subtitleSourceRevision)
        #expect(snapshot.translationTrackID == track.id)
        #expect(snapshot.outputStyle == .translationAndOriginal)
        #expect(snapshot.translatedCueCount == 1)
        #expect(snapshot.subtitles[0].text == "Translation\n(원문)")
        #expect(snapshot.subtitles[0].id == source[0].id)
        #expect(snapshot.subtitles[0].start == source[0].start)
        #expect(snapshot.subtitles[0].end == source[0].end)
        #expect(snapshot.subtitles[0].speaker == source[0].speaker)
        #expect(
            snapshot.subtitles[0].speakerAvatarLinePerformances
                == source[0].speakerAvatarLinePerformances
        )
        #expect(snapshot.subtitles[1] == source[1])
        #expect(model.subtitles == source)
    }

    @Test func effectivePresentationSegmentFailsClosedAfterSourceRevisionChanges() throws {
        let model = ContentViewModel(previewMode: false)
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        model.subtitles = [source]
        model.setSubtitleTranslationEnabled(true)
        #expect(model.addSubtitleTranslationTarget("en"))
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: model.subtitleSourceRevision,
            sourceLanguage: .init(
                languageTag: "ko",
                origin: .importMetadata
            ),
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
        #expect(
            model.effectiveSubtitlePresentationSegment(source).text
                == "Translation"
        )

        model.subtitles[0] = source.updatingText("수정")
        #expect(
            model.effectiveSubtitlePresentationSegment(model.subtitles[0]).text
                == "수정"
        )
        #expect(
            model.effectiveSubtitlePresentationSnapshot(for: model.subtitles)
                .translationTrackID == nil
        )
    }

    @Test func effectivePresentationSegmentFailsClosedWhenSourceMetadataChanges() throws {
        let model = ContentViewModel(previewMode: false)
        let source = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "원문",
            source: "imported"
        )
        model.subtitles = [source]
        model.setSubtitleTranslationEnabled(true)
        #expect(model.addSubtitleTranslationTarget("en"))
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: model.subtitleSourceRevision,
            sourceLanguage: .init(
                languageTag: "ko",
                origin: .importMetadata
            ),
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

        let metadataChanged = source.updatingText(
            source.text,
            source: "different-source"
        )
        #expect(
            model.effectiveSubtitlePresentationSegment(metadataChanged)
                == metadataChanged
        )
    }

    @Test func effectivePresentationSnapshotIsFrozenBeforeSourceMutation() throws {
        let model = ContentViewModel(previewMode: false)
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        model.subtitles = [source]
        model.setSubtitleTranslationEnabled(true)
        #expect(model.addSubtitleTranslationTarget("en"))
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: model.subtitleSourceRevision,
            sourceLanguage: .init(
                languageTag: "ko",
                origin: .importMetadata
            ),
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

        let frozen = model.effectiveSubtitlePresentationSubtitles(
            for: model.subtitles
        )
        model.subtitles[0] = source.updatingText("수정")

        #expect(frozen[0].text == "Translation")
        #expect(model.effectiveSubtitlePresentationSubtitles(for: model.subtitles)
            == model.subtitles)
    }

    @Test func effectivePresentationFallsBackWhenTranslationIsDisabled() throws {
        let model = ContentViewModel(previewMode: false)
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        model.subtitles = [source]
        model.setSubtitleTranslationEnabled(true)
        #expect(model.addSubtitleTranslationTarget("en"))
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: model.subtitleSourceRevision,
            sourceLanguage: .init(
                languageTag: "ko",
                origin: .importMetadata
            ),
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
        model.setSubtitleTranslationEnabled(false)

        #expect(
            model.effectiveSubtitlePresentationSubtitles(for: model.subtitles)
                == model.subtitles
        )
    }

    @Test func staleResultIsRejectedAndSixthTargetIsAccepted() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        ]
        model.setSubtitleTranslationEnabled(true)
        for tag in ["en", "ja", "fr", "de", "es", "pt"] {
            #expect(model.addSubtitleTranslationTarget(tag))
        }
        let stale = SubtitleTranslationRunResult(
            generationID: UUID(),
            sourceRevision: model.subtitleSourceRevision - 1,
            tracks: [],
            failures: [:]
        )
        #expect(!model.installSubtitleTranslationRunResult(stale))
    }

    @Test func inFlightTranslationRebasesOntoConcurrentTimingAndSpeakerEdits() throws {
        let model = ContentViewModel(previewMode: false)
        let source = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "원문",
            speaker: "00"
        )
        model.subtitles = [source]
        model.setSubtitleTranslationEnabled(true)
        #expect(model.addSubtitleTranslationTarget("en"))
        let requestRevision = model.subtitleSourceRevision
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: requestRevision,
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

        let foregroundEdit = source
            .updatingTiming(start: 0.25, end: 1.25)
            .updatingSpeaker("01")
        model.subtitles = [foregroundEdit]

        #expect(model.installSubtitleTranslationRunResult(.init(
            generationID: UUID(),
            sourceRevision: requestRevision,
            tracks: [track],
            failures: [:]
        )))
        let active = try #require(model.subtitleTranslationState.activeTrack)
        #expect(active.sourceRevision == model.subtitleSourceRevision)
        #expect(active.cues.first?.sourceSegment == foregroundEdit)
        #expect(model.activeSubtitleTranslationSegments()?.first?.text == "Translation")
        #expect(model.subtitles == [foregroundEdit])
    }

    @Test func inFlightTranslationRejectsConcurrentTextEditWithoutOverwritingIt() throws {
        let model = ContentViewModel(previewMode: false)
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        model.subtitles = [source]
        model.setSubtitleTranslationEnabled(true)
        #expect(model.addSubtitleTranslationTarget("en"))
        let requestRevision = model.subtitleSourceRevision
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: requestRevision,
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
        let foregroundEdit = source.updatingText("사용자 수정")
        model.subtitles = [foregroundEdit]

        #expect(!model.installSubtitleTranslationRunResult(.init(
            generationID: UUID(),
            sourceRevision: requestRevision,
            tracks: [track],
            failures: [:]
        )))
        #expect(model.subtitleTranslationState.tracks.isEmpty)
        #expect(model.subtitles == [foregroundEdit])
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

    @Test func installingTranslationTracksAutosavesToProjectAndEnablesExportMenu() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("trnsrt-autosave-\(UUID().uuidString)", isDirectory: true)
        let projectURL = tempRoot.appendingPathComponent("BMW 740 리뷰.finalier", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        try FileManager.default.createDirectory(at: projectURL, withIntermediateDirectories: true)

        let model = ContentViewModel(previewMode: false)
        model.loadedAISSProjectURL = projectURL
        let source = SubtitleSegment(index: 1, start: 0, end: 1.5, text: "안녕하세요")
        model.subtitles = [source]
        model.setSubtitleTranslationEnabled(true)
        model.setSubtitleTranslationOutputStyle(.translationAndOriginal)
        for tag in ["ja", "en"] {
            #expect(model.addSubtitleTranslationTarget(tag))
        }
        #expect(!model.hasExportableSubtitleTranslationTracks)

        let jaTrack = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: model.subtitleSourceRevision,
            sourceLanguage: .init(languageTag: "ko", origin: .importMetadata),
            targetLanguageTag: "ja",
            providerID: .apple,
            outputStyle: .translationAndOriginal,
            responses: [.init(clientIdentifier: source.id.uuidString, translatedText: "こんにちは")]
        ))
        let enTrack = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: [source],
            sourceRevision: model.subtitleSourceRevision,
            sourceLanguage: .init(languageTag: "ko", origin: .importMetadata),
            targetLanguageTag: "en",
            providerID: .apple,
            outputStyle: .translationAndOriginal,
            responses: [.init(clientIdentifier: source.id.uuidString, translatedText: "Hello")]
        ))

        #expect(model.installSubtitleTranslationRunResult(.init(
            generationID: UUID(),
            sourceRevision: model.subtitleSourceRevision,
            tracks: [jaTrack, enTrack],
            failures: [:]
        )))
        #expect(model.hasExportableSubtitleTranslationTracks)
        #expect(!model.hasUnsavedSubtitleTranslationChanges)

        let restored = try #require(SubtitleTranslationTrackStore.restore(projectURL: projectURL))
        #expect(restored.tracks.count == 2)

        // Fallback to project stem when no video is loaded.
        let plans = try model.subtitleTranslationSRTPlans(displayLocaleIdentifier: "ko")
        #expect(plans.map(\.filename) == ["BMW 740 리뷰_일본어.srt", "BMW 740 리뷰_영어.srt"])
    }

    @Test func runRequestOrErrorReportsSourceTargetMatchClearly() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕")]
        model.applyEditorInterfaceSettings(
            EditorInterfaceSettings(voiceInputLocaleIdentifier: "ko-KR")
        )
        model.setSubtitleTranslationEnabled(true)
        #expect(model.addSubtitleTranslationTarget("ko"))

        switch model.subtitleTranslationRunRequestOrError() {
        case .success:
            Issue.record("Expected sourceTargetMatch error for ko-KR vs ko")
        case .failure(let error):
            #expect(error == .sourceTargetMatch)
        }
    }
}
