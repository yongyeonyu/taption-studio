import Testing
import Foundation
@testable import iPadSubtitleEditor

struct HelpLanguageTests {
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
        for language in HelpLanguage.allCases where language != .english {
            let localizedTopics = language.immediateLocalizedTopics(from: HelpContent.topics)

            #expect(localizedTopics.count == HelpContent.topics.count)
            #expect(localizedTopics.map(\.id) == HelpContent.topics.map(\.id))
            #expect(localizedTopics.map(\.title) != HelpContent.topicTitles)

            for (localizedTopic, sourceTopic) in zip(localizedTopics, HelpContent.topics) {
                #expect(!localizedTopic.summary.isEmpty)
                #expect(localizedTopic.summary != sourceTopic.summary)
                #expect(localizedTopic.sections.map(\.id) == sourceTopic.sections.map(\.id))
                #expect(localizedTopic.sections.map(\.title) != sourceTopic.sections.map(\.title))
                #expect(localizedTopic.sections.map(\.items) == sourceTopic.sections.map(\.items))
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
                sections: [
                    HelpSection(
                        id: "quick-start-how-to",
                        title: "How To Use",
                        items: ["Open a file."]
                    )
                ]
            )
        ]
        let translatedTopics = [
            HelpTopic(
                id: "quick-start",
                title: "빠른 시작",
                summary: "번역된 요약",
                sections: [
                    HelpSection(
                        id: "quick-start-how-to",
                        title: "사용 방법",
                        items: ["파일을 여세요."]
                    )
                ]
            )
        ]

        HelpTranslationCache.store(
            translatedTopics,
            for: .korean,
            sourceTopics: sourceTopics,
            rootDirectory: rootDirectory
        )

        #expect(
            HelpTranslationCache.cachedTopics(
                for: .korean,
                sourceTopics: sourceTopics,
                rootDirectory: rootDirectory
            ) == translatedTopics
        )
        #expect(
            FileManager.default.fileExists(
                atPath: HelpTranslationCache.cacheURL(
                    for: .korean,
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
            sections: [
                HelpSection(
                    id: "quick-start-how-to",
                    title: "How To Use",
                    items: ["Open a file."]
                )
            ]
        )
        let translatedTopic = HelpTopic(
            id: "quick-start",
            title: "빠른 시작",
            summary: "번역된 요약",
            sections: [
                HelpSection(
                    id: "quick-start-how-to",
                    title: "사용 방법",
                    items: ["파일을 여세요."]
                )
            ]
        )

        HelpTranslationCache.store(
            [translatedTopic],
            for: .korean,
            sourceTopics: [sourceTopic],
            rootDirectory: rootDirectory
        )

        let changedSourceTopic = HelpTopic(
            id: sourceTopic.id,
            title: sourceTopic.title,
            summary: "Changed source summary",
            sections: sourceTopic.sections
        )

        #expect(
            HelpTranslationCache.cachedTopics(
                for: .korean,
                sourceTopics: [changedSourceTopic],
                rootDirectory: rootDirectory
            ) == nil
        )
    }
}
