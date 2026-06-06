import Foundation
import Testing
@testable import Taption

@MainActor
struct HelpScreenViewTests {
    private let sampleTopics = [
        HelpTopic(
            id: "quick-start",
            title: "Quick Start",
            summary: "Source summary",
            slides: [
                HelpSlide(
                    id: "quick-start-slide-1",
                    imageName: "help_sample",
                    description: "Open a file."
                )
            ]
        )
    ]

    @Test func englishHelpUsesSourceTopicsWithoutTranslationTask() {
        let plan = HelpScreenView.translationDisplayPlan(
            for: .english,
            topics: sampleTopics,
            translatedTopicCache: [:]
        )

        #expect(plan.proofState == .englishSource)
        #expect(plan.displayedTopics == sampleTopics)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
    }

    @Test func nonEnglishHelpPrefersInMemoryCacheBeforeAnyFallback() {
        let cachedTopics = [
            HelpTopic(
                id: "quick-start",
                title: "빠른 시작",
                summary: "메모리 캐시",
                slides: [
                    HelpSlide(
                        id: "quick-start-slide-1",
                        imageName: "help_sample",
                        description: "파일을 여세요."
                    )
                ]
            )
        ]

        let plan = HelpScreenView.translationDisplayPlan(
            for: .korean,
            topics: sampleTopics,
            translatedTopicCache: [.korean: cachedTopics]
        )

        #expect(plan.proofState == .inMemoryCache)
        #expect(plan.displayedTopics == cachedTopics)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
    }

    @Test func nonEnglishHelpFallsBackToPersistedCacheBeforeImmediatePreview() throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let persistedTopics = [
            HelpTopic(
                id: "quick-start",
                title: "Inicio rapido",
                summary: "Cache persistente",
                slides: [
                    HelpSlide(
                        id: "quick-start-slide-1",
                        imageName: "help_sample",
                        description: "Abre un archivo."
                    )
                ]
            )
        ]

        HelpTranslationCache.store(
            persistedTopics,
            for: .spanish,
            sourceTopics: sampleTopics,
            rootDirectory: rootDirectory
        )

        let plan = HelpScreenView.translationDisplayPlan(
            for: .spanish,
            topics: sampleTopics,
            translatedTopicCache: [:],
            cacheRootDirectory: rootDirectory
        )

        #expect(plan.proofState == .persistedCache)
        #expect(plan.displayedTopics == persistedTopics)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
    }

    @Test func nonEnglishHelpUsesImmediatePreviewWhenNoCacheExists() {
        let plan = HelpScreenView.translationDisplayPlan(
            for: .japanese,
            topics: sampleTopics,
            translatedTopicCache: [:]
        )

        #expect(plan.proofState == .immediateLocalizedPreview)
        #expect(plan.pendingTranslationLanguage == .japanese)
        #expect(plan.needsTranslationTask)
        #expect(plan.displayedTopics.map(\.id) == sampleTopics.map(\.id))
        #expect(plan.displayedTopics != sampleTopics)
    }

    @Test func translationTaskSuccessPromotesDisplayedTopicsToTranslatedResult() {
        let plan = HelpScreenView.translationTaskCompletionPlan(
            for: .korean,
            topics: sampleTopics,
            translatedValues: [
                "topic.quick-start.title": "빠른 시작",
                "topic.quick-start.summary": "번역된 요약",
                "slide.quick-start-slide-1.description": "파일을 여세요."
            ]
        )

        #expect(plan.proofState == .translatedTaskResult)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
        #expect(plan.displayedTopics.first?.title == "빠른 시작")
        #expect(plan.displayedTopics.first?.summary == "번역된 요약")
        #expect(plan.displayedTopics.first?.slides.first?.description == "파일을 여세요.")
    }

    @Test func translationFailureFallsBackToImmediatePreviewShell() {
        let plan = HelpScreenView.translationFailurePlan(
            for: .korean,
            topics: sampleTopics
        )

        #expect(plan.proofState == .immediateLocalizedPreview)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
        #expect(plan.displayedTopics.map(\.id) == sampleTopics.map(\.id))
        #expect(plan.displayedTopics != sampleTopics)
    }
}
