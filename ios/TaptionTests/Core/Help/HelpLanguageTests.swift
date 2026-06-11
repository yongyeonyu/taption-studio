import Testing
import Foundation
@testable import Taption

struct HelpLanguageTests {
    private let legalTopicIDs: Set<String> = [
        "help-privacy-policy",
        "help-open-source-licenses"
    ]

    @Test func helpLanguagesCoverMajorLanguagesIncludingChinese() {
        let languageIDs = HelpLanguage.allCases.map(\.id)

        #expect(languageIDs == ["en", "ko", "ja", "es", "fr", "de", "pt", "hi", "zh-Hans"])
    }

    @Test func helpLanguageMenuLabelsStayNonEmpty() {
        for language in HelpLanguage.allCases {
            #expect(!language.menuTitle.isEmpty)
            #expect(!language.shortLabel.isEmpty)
            #expect(!language.helpScreenTitle.isEmpty)
            #expect(!language.helpScreenSubtitle.isEmpty)
        }
    }

    @Test func nonEnglishLanguagesProvideImmediateHelpPreviewShell() {
        for language in HelpLanguage.allCases where language != .korean {
            let localizedTopics = language.immediateLocalizedTopics(from: HelpContent.topics)

            #expect(localizedTopics.count == HelpContent.topics.count)
            #expect(localizedTopics.map(\.id) == HelpContent.topics.map(\.id))
            #expect(localizedTopics.map(\.title) != HelpContent.topicTitles)

            for (localizedTopic, sourceTopic) in zip(localizedTopics, HelpContent.topics) {
                #expect(!localizedTopic.summary.isEmpty)
                if language != .english && language != .korean {
                    #expect(localizedTopic.summary != sourceTopic.summary)
                }
                #expect(localizedTopic.slides.count == sourceTopic.slides.count)
                #expect(localizedTopic.slides.map(\.id) == sourceTopic.slides.map(\.id))
                for (locSlide, srcSlide) in zip(localizedTopic.slides, sourceTopic.slides) {
                    #expect(locSlide.imageName == srcSlide.imageName)
                    if !legalTopicIDs.contains(sourceTopic.id) {
                        #expect(locSlide.description != srcSlide.description)
                    }
                }
            }
        }
    }

    @Test func helpLanguageResolvesFromSpeechRecognitionLocaleSetting() {
        #expect(HelpLanguage.resolved(forVoiceInputLocaleIdentifier: "ko-KR") == .korean)
        #expect(HelpLanguage.resolved(forVoiceInputLocaleIdentifier: "ja-JP") == .japanese)
        #expect(HelpLanguage.resolved(forVoiceInputLocaleIdentifier: "zh-Hans") == .chineseSimplified)
        #expect(HelpLanguage.resolved(forVoiceInputLocaleIdentifier: "zh_CN") == .chineseSimplified)
        #expect(HelpLanguage.resolved(forVoiceInputLocaleIdentifier: "cmn-Hans-CN") == .chineseSimplified)
        #expect(
            HelpLanguage.resolved(
                forVoiceInputLocaleIdentifier: nil,
                deviceLocaleIdentifier: "pt-BR"
            ) == .portuguese
        )
        #expect(
            HelpLanguage.resolved(
                forVoiceInputLocaleIdentifier: "",
                deviceLocaleIdentifier: "fr-FR"
            ) == .french
        )
    }

    @Test func helpTranslationCachePersistsTranslatedTopicsByLanguageAndSourceSignature() throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let sourceTopics = [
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
        let translatedTopics = [
            HelpTopic(
                id: "quick-start",
                title: "빠른 시작",
                summary: "번역된 요약",
                slides: [
                    HelpSlide(
                        id: "quick-start-slide-1",
                        imageName: "help_sample",
                        description: "파일을 여세요."
                    )
                ]
            )
        ]

        HelpTranslationCache.store(
            translatedTopics,
            for: .english,
            sourceTopics: sourceTopics,
            rootDirectory: rootDirectory
        )

        #expect(
            HelpTranslationCache.cachedTopics(
                for: .english,
                sourceTopics: sourceTopics,
                rootDirectory: rootDirectory
            ) == translatedTopics
        )
        #expect(
            FileManager.default.fileExists(
                atPath: HelpTranslationCache.cacheURL(
                    for: .english,
                    sourceTopics: sourceTopics,
                    rootDirectory: rootDirectory
                ).path
            )
        )
    }

    @Test func helpTranslationCacheInvalidatesWhenSourceTextChanges() throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let sourceTopic = HelpTopic(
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
        let translatedTopic = HelpTopic(
            id: "quick-start",
            title: "빠른 시작",
            summary: "번역된 요약",
            slides: [
                HelpSlide(
                    id: "quick-start-slide-1",
                    imageName: "help_sample",
                    description: "파일을 여세요."
                )
            ]
        )

        HelpTranslationCache.store(
            [translatedTopic],
            for: .english,
            sourceTopics: [sourceTopic],
            rootDirectory: rootDirectory
        )

        let changedSourceTopic = HelpTopic(
            id: sourceTopic.id,
            title: sourceTopic.title,
            summary: "Changed source summary",
            slides: sourceTopic.slides
        )

        #expect(
            HelpTranslationCache.cachedTopics(
                for: .english,
                sourceTopics: [changedSourceTopic],
                rootDirectory: rootDirectory
            ) == nil
        )
    }
}
