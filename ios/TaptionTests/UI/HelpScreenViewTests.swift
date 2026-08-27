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

    @Test func koreanHelpUsesAuthoredCatalogWithoutTranslationTask() {
        let plan = HelpScreenView.translationDisplayPlan(
            for: .korean,
            topics: sampleTopics,
            translatedTopicCache: [:]
        )

        #expect(plan.proofState == .immediateLocalizedPreview)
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
            for: .japanese,
            topics: sampleTopics,
            translatedTopicCache: [.japanese: cachedTopics]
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
        #expect(plan.displayedTopics == sampleTopics)
    }

    @Test func translationTaskSuccessPromotesDisplayedTopicsToTranslatedResult() {
        let plan = HelpScreenView.translationTaskCompletionPlan(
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

    @Test func translationTaskKeepsLegalTopicsInReviewedSourceLanguage() throws {
        let legalTopic = HelpTopic(
            id: "help-privacy-policy",
            title: "Privacy Policy",
            summary: "Reviewed summary",
            slides: [
                HelpSlide(
                    id: "help-privacy-policy-slide-1",
                    imageName: nil,
                    description: "Reviewed legal text"
                )
            ]
        )

        let plan = HelpScreenView.translationTaskCompletionPlan(
            topics: sampleTopics + [legalTopic],
            translatedValues: [
                "topic.quick-start.title": "クイックスタート",
                "topic.help-privacy-policy.title": "機械翻訳された規約",
                "topic.help-privacy-policy.summary": "機械翻訳された概要",
                "slide.help-privacy-policy-slide-1.description": "機械翻訳された本文"
            ]
        )
        let displayedLegalTopic = try #require(
            plan.displayedTopics.first(where: { $0.id == legalTopic.id })
        )

        #expect(plan.displayedTopics.first?.title == "クイックスタート")
        #expect(displayedLegalTopic == legalTopic)
    }

    @Test func translationFailureFallsBackToImmediatePreviewShell() {
        let plan = HelpScreenView.translationFailurePlan(
            for: .japanese,
            topics: sampleTopics
        )

        #expect(plan.proofState == .immediateLocalizedPreview)
        #expect(plan.pendingTranslationLanguage == nil)
        #expect(plan.needsTranslationTask == false)
        #expect(plan.displayedTopics.map(\.id) == sampleTopics.map(\.id))
        #expect(plan.displayedTopics == sampleTopics)
    }

    // MARK: - Slide image render decision (missing-asset-safe fallback)

    // A slide whose asset is present renders its image.
    @Test func resolvedSlideImageNameReturnsNameWhenAssetExists() {
        let slide = HelpSlide(id: "s", imageName: "help_sample", description: "Open a file.")

        let resolved = HelpScreenView.resolvedSlideImageName(
            for: slide,
            assetExists: { $0 == "help_sample" }
        )

        #expect(resolved == "help_sample")
    }

    // A slide with no imageName renders no image, even if "everything exists".
    @Test func resolvedSlideImageNameIsNilWhenImageNameIsNil() {
        let slide = HelpSlide(id: "s", imageName: nil, description: "Legal text.")

        let resolved = HelpScreenView.resolvedSlideImageName(
            for: slide,
            assetExists: { _ in true }
        )

        #expect(resolved == nil)
    }

    // The core guarantee: a slide names an asset Dex has NOT captured yet, so the
    // asset is missing and the slide must fall back to text-only (return nil).
    @Test func resolvedSlideImageNameIsNilWhenAssetMissing() {
        let slide = HelpSlide(
            id: "s",
            imageName: "help_not_captured_yet",
            description: "Pinch to zoom."
        )

        let resolved = HelpScreenView.resolvedSlideImageName(
            for: slide,
            assetExists: { _ in false }
        )

        #expect(resolved == nil)
    }

    // Empty or whitespace-only names never resolve to an image.
    @Test func resolvedSlideImageNameIsNilForEmptyOrWhitespaceName() {
        for raw in ["", "   ", "\n\t"] {
            let slide = HelpSlide(id: "s", imageName: raw, description: "d")

            let resolved = HelpScreenView.resolvedSlideImageName(
                for: slide,
                assetExists: { _ in true }
            )

            #expect(resolved == nil)
        }
    }

    // The lookup is performed against the trimmed name.
    @Test func resolvedSlideImageNameTrimsWhitespaceBeforeLookup() {
        var lookedUp: [String] = []
        let slide = HelpSlide(id: "s", imageName: "  help_sample  ", description: "d")

        let resolved = HelpScreenView.resolvedSlideImageName(
            for: slide,
            assetExists: { name in
                lookedUp.append(name)
                return name == "help_sample"
            }
        )

        #expect(resolved == "help_sample")
        #expect(lookedUp == ["help_sample"])
    }

    @Test func detailedVersionGroupsExposeStableAccessibleHierarchyWithoutHeaderButton() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/UI/Release/Components/Help/HelpScreenView.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        #expect(source.contains(".accessibilityAddTraits(.isHeader)"))
        #expect(source.contains("ForEach(groups)"))
        #expect(source.contains("heading.help.version_details.\\(group.kind.rawValue)"))
        #expect(source.contains("group.help.version_details.\\(group.kind.rawValue)"))
        #expect(source.contains("row.help.version_details.\\(entry.id)"))
        #expect(source.contains(".accessibilityElement(children: .combine)"))
        #expect(source.contains(".accessibilityAction(.escape)"))
        #expect(source.contains(".onTapGesture(perform: onDismiss)"))
        #expect(source.contains(".accessibilityHidden(true)"))
        #expect(source.contains("ViewThatFits(in: .horizontal)"))
        #expect(source.contains("ScrollView"))
        #expect(source.contains("private var versionRowLeadingInset: CGFloat"))
        #expect(source.contains(".padding(.leading, versionRowLeadingInset)"))
        #expect(source.contains("horizontalSizeClass == .compact ? 340 : 520"))
        #expect(!source.contains("button.help.version_details.done"))
        #expect(!source.contains("HelpVersionDetailsView(entries:"))
    }

    @Test func openSourceTabsKeepIndependentDocumentScrollHostsMounted() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/UI/Release/Components/Help/HelpLegalDocumentViews.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        #expect(source.contains("ForEach(catalog.components)"))
        #expect(source.contains(".allowsHitTesting(isSelected)"))
        #expect(source.contains(".accessibilityHidden(!isSelected)"))
    }
}
