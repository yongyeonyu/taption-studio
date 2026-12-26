import Foundation
import Testing
import Translation
@testable import Taption

@MainActor
@Suite("Auto Caption translation coordinator")
struct AutoCaptionTranslationCoordinatorTests {
    @Test func invalidRequestFailsWithoutCreatingATranslationSession() async {
        let coordinator = AutoCaptionTranslationCoordinator()
        let request = SubtitleTranslationRunRequest(
            sourceSegments: [],
            sourceRevision: 1,
            sourceLanguage: .init(languageTag: "ko", origin: .appleDetection),
            targetLanguageTags: ["en"],
            outputStyle: .translatedOnly,
            providerID: .apple
        )
        let result = await coordinator.run(request)
        #expect(result.tracks.isEmpty)
        #expect(result.failures["request"] == .noSourceSubtitles)
        #expect(coordinator.presentation.phase == .failed(.noSourceSubtitles))
        #expect(coordinator.translationConfiguration == nil)
    }

    @Test func validationRejectsDuplicateSourceTargetAndRemoteProvider() {
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕")
        let base = SubtitleSourceLanguageProvenance(
            languageTag: "ko",
            origin: .recognitionMetadata
        )
        #expect(SubtitleTranslationRunRequest(
            sourceSegments: [source],
            sourceRevision: 1,
            sourceLanguage: base,
            targetLanguageTags: ["en", "EN"],
            outputStyle: .translatedOnly,
            providerID: .apple
        ).validationError() == .invalidTargets)
        #expect(SubtitleTranslationRunRequest(
            sourceSegments: [source],
            sourceRevision: 1,
            sourceLanguage: base,
            targetLanguageTags: ["ko"],
            outputStyle: .translatedOnly,
            providerID: .apple
        ).validationError() == .sourceTargetMatch)
        #expect(SubtitleTranslationRunRequest(
            sourceSegments: [source],
            sourceRevision: 1,
            sourceLanguage: base,
            targetLanguageTags: ["   "],
            outputStyle: .translatedOnly,
            providerID: .apple
        ).validationError() == .invalidTargets)
        #expect(SubtitleTranslationRunRequest(
            sourceSegments: [source],
            sourceRevision: 1,
            sourceLanguage: base,
            targetLanguageTags: ["en"],
            outputStyle: .translatedOnly,
            providerID: .openAI
        ).validationError() == .providerUnavailable)
    }

    @Test func cancellationInvalidatesTheRunBeforeAnotherTargetStarts() async throws {
        let coordinator = AutoCaptionTranslationCoordinator(
            languageAvailabilityChecker: { _, _ in .installed }
        )
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕")
        let request = SubtitleTranslationRunRequest(
            sourceSegments: [source],
            sourceRevision: 7,
            sourceLanguage: .init(
                languageTag: "ko",
                origin: .recognitionMetadata
            ),
            targetLanguageTags: ["en", "ja"],
            outputStyle: .translatedOnly,
            providerID: .apple
        )
        let run = Task { await coordinator.run(request) }
        for _ in 0..<100 where coordinator.translationConfiguration == nil {
            await Task.yield()
        }
        #expect(coordinator.translationConfiguration != nil)

        coordinator.cancel()
        let result = await run.value
        #expect(result.tracks.isEmpty)
        #expect(result.failures.values.contains(.cancelled))
        #expect(coordinator.presentation.phase == .cancelled)
        #expect(coordinator.presentation.generationID == nil)
        #expect(coordinator.translationConfiguration == nil)
        for _ in 0..<10 {
            await Task.yield()
        }
        #expect(coordinator.translationConfiguration == nil)
    }

    @Test func staleSourceCancellationPreservesItsFailureReason() async throws {
        let coordinator = AutoCaptionTranslationCoordinator(
            languageAvailabilityChecker: { _, _ in .installed }
        )
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕")
        let request = SubtitleTranslationRunRequest(
            sourceSegments: [source],
            sourceRevision: 7,
            sourceLanguage: .init(
                languageTag: "ko",
                origin: .recognitionMetadata
            ),
            targetLanguageTags: ["en"],
            outputStyle: .translatedOnly,
            providerID: .apple
        )
        let run = Task { await coordinator.run(request) }
        for _ in 0..<100 where coordinator.translationConfiguration == nil {
            await Task.yield()
        }
        #expect(coordinator.translationConfiguration != nil)

        coordinator.cancel(reason: .staleSource)
        let result = await run.value
        #expect(result.tracks.isEmpty)
        #expect(result.failures["en"] == .staleSource)
        #expect(coordinator.presentation.phase == .failed(.staleSource))
        #expect(coordinator.translationConfiguration == nil)
    }

    @Test func replacedRunCannotFinishTheCurrentBackgroundLease() async throws {
        let continuedAnalysisCoordinator = ContinuedAnalysisTaskCoordinator()
        let coordinator = AutoCaptionTranslationCoordinator(
            continuedAnalysisCoordinator: continuedAnalysisCoordinator,
            languageAvailabilityChecker: { _, _ in .installed }
        )
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕")
        let request = SubtitleTranslationRunRequest(
            sourceSegments: [source],
            sourceRevision: 7,
            sourceLanguage: .init(
                languageTag: "ko",
                origin: .recognitionMetadata
            ),
            targetLanguageTags: ["en"],
            outputStyle: .translatedOnly,
            providerID: .apple
        )

        let firstRun = Task { await coordinator.run(request) }
        for _ in 0..<100 where coordinator.translationConfiguration == nil {
            await Task.yield()
        }
        let firstGenerationID = try #require(coordinator.presentation.generationID)

        let secondRun = Task { await coordinator.run(request) }
        for _ in 0..<100 where
            coordinator.presentation.generationID == firstGenerationID
                || coordinator.translationConfiguration == nil {
            await Task.yield()
        }
        _ = await firstRun.value
        #expect(continuedAnalysisCoordinator.isActive)

        coordinator.cancel()
        _ = await secondRun.value
        #expect(!continuedAnalysisCoordinator.isActive)
    }

    @Test func unsupportedLanguagePairFailsImmediatelyWithoutRequestingSession() async {
        let coordinator = AutoCaptionTranslationCoordinator(
            languageAvailabilityChecker: { _, _ in .unsupported }
        )
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕")
        let request = SubtitleTranslationRunRequest(
            sourceSegments: [source],
            sourceRevision: 7,
            sourceLanguage: .init(languageTag: "ko", origin: .recognitionMetadata),
            targetLanguageTags: ["en"],
            outputStyle: .translatedOnly,
            providerID: .apple
        )
        let result = await coordinator.run(request)
        #expect(result.tracks.isEmpty)
        #expect(result.failures["en"] == .providerUnavailable)
        #expect(coordinator.presentation.phase == .failed(.providerUnavailable))
        #expect(coordinator.translationConfiguration == nil)
    }
}
