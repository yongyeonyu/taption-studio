import Testing
import Foundation
@testable import Taption

@MainActor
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

    @Test func helpUsesEnglishBaseKoreanAuthoringAndNAEnglishPreview() {
        let sourceTopics = HelpContent.topics
        #expect(HelpLanguage.english.immediateLocalizedTopics(from: sourceTopics) == sourceTopics)

        let koreanTopics = HelpLanguage.korean.immediateLocalizedTopics(from: sourceTopics)
        #expect(koreanTopics.map(\.id) == sourceTopics.map(\.id))
        #expect(koreanTopics.map(\.title) != sourceTopics.map(\.title))

        for language in HelpLanguage.allCases
        where language != .english && language != .korean {
            #expect(language.needsTranslation)
            #expect(language.immediateLocalizedTopics(from: sourceTopics) == sourceTopics)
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
            for: .japanese,
            sourceTopics: sourceTopics,
            rootDirectory: rootDirectory
        )
        let cacheURL = HelpTranslationCache.cacheURL(
            for: .japanese,
            sourceTopics: sourceTopics,
            rootDirectory: rootDirectory
        )
        let compressed = try Data(contentsOf: cacheURL)
        #expect(TaptionGzip.compatibleStorageFormat(of: compressed) == .versioned)

        #expect(
            HelpTranslationCache.cachedTopics(
                for: .japanese,
                sourceTopics: sourceTopics,
                rootDirectory: rootDirectory
            ) == translatedTopics
        )
        #expect(
            FileManager.default.fileExists(
                atPath: HelpTranslationCache.cacheURL(
                    for: .japanese,
                    sourceTopics: sourceTopics,
                    rootDirectory: rootDirectory
                ).path
            )
        )

        let legacyPayload = try #require(
            TaptionGzip.decodeCompatible(
                compressed,
                maximumOutputByteCount: 16 * 1_024 * 1_024,
                allowsRaw: false
            )
        )
        try legacyPayload.write(to: cacheURL, options: .atomic)
        #expect(
            HelpTranslationCache.cachedTopics(
                for: .japanese,
                sourceTopics: sourceTopics,
                rootDirectory: rootDirectory
            ) == translatedTopics
        )
        #expect(
            TaptionGzip.compatibleStorageFormat(
                of: try Data(contentsOf: cacheURL)
            ) == .versioned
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
            for: .japanese,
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
                for: .japanese,
                sourceTopics: [changedSourceTopic],
                rootDirectory: rootDirectory
            ) == nil
        )
    }
}
