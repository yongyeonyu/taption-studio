import Testing
@testable import iPadSubtitleEditor

struct HelpLanguageTests {
    @Test func helpLanguagesCoverMajorLanguagesWithoutChinese() {
        let languageIDs = HelpLanguage.allCases.map(\.id)

        #expect(languageIDs == ["en", "ko", "ja", "es", "fr", "de", "pt", "hi"])
        #expect(!languageIDs.contains("zh"))
        #expect(!languageIDs.contains("zh-Hans"))
        #expect(!languageIDs.contains("zh-Hant"))
    }

    @Test func helpLanguageMenuLabelsStayNonEmpty() {
        for language in HelpLanguage.allCases {
            #expect(!language.menuTitle.isEmpty)
            #expect(!language.shortLabel.isEmpty)
            #expect(!language.helpScreenTitle.isEmpty)
            #expect(!language.helpScreenSubtitle.isEmpty)
        }
    }
}
