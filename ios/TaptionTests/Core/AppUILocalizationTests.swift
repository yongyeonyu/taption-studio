import Foundation
import Testing
@testable import Taption

struct AppUILocalizationTests {
    @Test func englishLocalizationReturnsSourceText() {
        #expect(AppUILocalization.english.text(AppUIStrings.settingsMenuTitle) == AppUIStrings.settingsMenuTitle)
    }

    @Test func koreanLocalizationReturnsBundledMenuTranslation() {
        let localization = AppUILocalization(language: .korean)

        #expect(localization.text(AppUIStrings.settingsMenuTitle) == "설정")
        #expect(localization.text(AppUIStrings.helpMenuTitle) == "도움말")
    }

    @Test func everySupportedInterfaceLanguageLocalizesTheChapterSurface() {
        for language in HelpLanguage.allCases where language != .english {
            let localization = AppUILocalization(language: language)
            for source in [
                AppUIStrings.youTubeChaptersMenuTitle,
                AppUIStrings.chapterListTitle,
                AppUIStrings.chapterListEmptyMessage,
                AppUIStrings.chapterListAddAtPlayheadTitle,
                AppUIStrings.chapterDefaultTitlePrefix,
                AppUIStrings.chapterExportCopyTitle,
                AppUIStrings.chapterExportCloseTitle,
                AppUIStrings.markerChapterFieldTitle,
                AppUIStrings.markerChapterPlaceholder
            ] {
                #expect(
                    localization.text(source) != source,
                    Comment(rawValue: "Missing chapter localization for \(language.rawValue): \(source)")
                )
            }
        }
    }

    @Test func emptyEditorMessagesUseShortEnglishAndKoreanCopy() {
        let korean = AppUILocalization(language: .korean)

        #expect(AppUIStrings.emptySubtitlesMessage == "No Captions")
        #expect(AppUIStrings.emptyVideoMessage == "No Video")
        #expect(korean.text(AppUIStrings.emptySubtitlesMessage) == "자막이 없습니다.")
        #expect(korean.text(AppUIStrings.emptyVideoMessage) == "영상이 없습니다.")
    }

    @Test func accentThemeNamesUseApprovedEnglishAndKoreanNames() {
        let korean = AppUILocalization(language: .korean)
        let names: [(String, String)] = [
            (AppUIStrings.settingsAccentThemeBlueTitle, "황금 일식"),
            (AppUIStrings.settingsAccentThemeOrangeTitle, "시트러스 전류"),
            (AppUIStrings.settingsAccentThemeGreenTitle, "에메랄드 축제"),
            (AppUIStrings.settingsAccentThemeYellowTitle, "빙하의 일출"),
            (AppUIStrings.settingsAccentThemeVioletNoirTitle, "민트 주조소"),
            (AppUIStrings.settingsAccentThemeArcticBlueTitle, "상아빛 나침반"),
            (AppUIStrings.settingsAccentThemeRosePaperTitle, "난초빛 편지"),
            (AppUIStrings.settingsAccentThemeSageStudioTitle, "정원의 작업실"),
            (AppUIStrings.settingsAccentThemeWarmSandTitle, "남빛 도자기"),
            (AppUIStrings.settingsAccentThemeLavenderFogTitle, "초롱꽃 양피지"),
            (AppUIStrings.settingsAccentThemeAuroraContrastTitle, "황금 지평선"),
            (AppUIStrings.settingsAccentThemeFluorescentSplitTitle, "라임 등불"),
            (AppUIStrings.settingsAccentThemeNeonSplitTitle, "자외선 파도"),
            (AppUIStrings.settingsAccentThemeMonoContrastTitle, "민트 기념비"),
            (AppUIStrings.settingsAccentThemeCobaltSplitTitle, "코발트 시장"),
            (AppUIStrings.settingsAccentThemeWatercolorSplitTitle, "비에 씻긴 흙빛"),
            (AppUIStrings.settingsAccentThemeAmberShieldLightTitle, "사프란 화롯불"),
            (AppUIStrings.settingsAccentThemeAmberShieldDarkTitle, "진홍 불씨"),
            (AppUIStrings.settingsAccentThemeBlueprintDarkTitle, "건축가의 밤"),
            (AppUIStrings.settingsAccentThemeElectricLimeDarkTitle, "전류의 숲"),
            (AppUIStrings.settingsAccentThemeNeonPulseDarkTitle, "네온 성운"),
            (AppUIStrings.settingsAccentThemePastelMonoLightTitle, "은빛 종이"),
            (AppUIStrings.settingsAccentThemeHanjiWarmLightTitle, "한지의 잔광"),
            (AppUIStrings.settingsAccentThemeForestCanopyLightTitle, "숲의 아침"),
            (AppUIStrings.settingsAccentThemeMoonlitSeaSplitTitle, "달빛 피오르"),
            (AppUIStrings.settingsAccentThemePastelSkySplitTitle, "유리빛 항구"),
            (AppUIStrings.settingsAccentThemeDesertSunSplitTitle, "사막의 태양"),
            (AppUIStrings.settingsAccentThemeVelvetSignalDarkTitle, "벨벳 신호"),
            (AppUIStrings.settingsAccentThemeCopperNocturneDarkTitle, "구리빛 야상곡"),
            (AppUIStrings.settingsAccentThemeEvergreenCinemaDarkTitle, "상록의 극장"),
            (AppUIStrings.settingsAccentThemePorcelainArcadeLightTitle, "도자기 회랑"),
            (AppUIStrings.settingsAccentThemeMintLedgerLightTitle, "민트 장부"),
            (AppUIStrings.settingsAccentThemeApricotGalleryLightTitle, "살구빛 화랑"),
            (AppUIStrings.settingsAccentThemeMidnightMosaicSplitTitle, "자정의 모자이크"),
            (AppUIStrings.settingsAccentThemeEclipseGardenSplitTitle, "일식의 정원"),
            (AppUIStrings.settingsAccentThemeGraphiteLagoonSplitTitle, "흑연빛 석호")
        ]
        for (english, koreanName) in names {
            #expect(AppUILocalization.english.text(english) == english)
            #expect(korean.text(english) == koreanName)
        }
    }

    /// Owner (build 39) renamed both labels in the per-speaker style editor, so
    /// the Korean catalog has to carry them instead of falling back to English.
    @Test func speakerIconStyleEditorCarriesKoreanCopy() {
        let korean = AppUILocalization(language: .korean)

        #expect(korean.text(AppUIStrings.subtitleStyleSpeakerPrefixStyleTitle) == "접두어 스타일")
        #expect(korean.text(AppUIStrings.subtitleStyleSpeakerPrefixStyleResetTitle) == "재설정")
    }

    @Test func keyedLocalizationPrefersExplicitKeyOverride() {
        let localization = AppUILocalization(language: .korean)

        #expect(
            localization.text(key: "menu.video", source: AppUIStrings.openVideoMenuTitle) == "앨범"
        )
        #expect(localization.text(AppUIStrings.videoMenuTitle) == "앨범")
    }

    @Test func localizationFallsBackToSourceWhenKeyIsMissing() {
        let localization = AppUILocalization(language: .korean)

        #expect(
            localization.text(key: "missing.translation.key", source: AppUIStrings.settingsMenuTitle) == "설정"
        )
    }

    @Test func templateReplacementsResolveKnownPlaceholders() {
        let localization = AppUILocalization(language: .korean)

        #expect(
            localization.text(
                AppUIStrings.subtitleImportRepairDetailTemplate,
                replacements: ["{count}": "3"]
            ) == "3개의 자막 시간 오류를 찾아 자동으로 수정했습니다."
        )
        #expect(
            localization.text(
                AppUIStrings.subtitleStyleSpeakerAvatarImportFailedTemplate,
                replacements: ["{reason}": "permission denied"]
            ) == "아바타 가져오기에 실패했습니다: permission denied"
        )
        #expect(
            localization.text(
                AppUIStrings.speakerAvatarPackMissingWarningTemplate,
                replacements: ["{count}": "2"]
            ) == "누락된 아바타 팩: 2개. 대신 Tapty를 사용했습니다."
        )
    }

    @Test @MainActor func directAvatarImportValidationFailureUsesLocalizedDetailedReason() {
        let korean = AppUILocalization(language: .korean)

        #expect(
            SpeakerAvatarImageSheetIssueText.importFailureReason(
                SpeakerAvatarPackValidationError.invalidDimensions(
                    .talking,
                    width: 900,
                    height: 1200
                ),
                localization: korean
            ) == "시트는 1800 × 1800이어야 합니다. 현재 900 × 1200입니다."
        )
        #expect(
            SpeakerAvatarImageSheetIssueText.importFailureReason(
                SpeakerAvatarPackValidationError.missingRequiredTile(
                    .talking,
                    tile: 1
                ),
                localization: korean
            ) == "필수 타일(1)이 비어 있습니다."
        )
    }

    @Test func templateReplacementsHandlePlaceholderCaseDrift() {
        let localization = AppUILocalization(language: .korean)

        #expect(
            localization.text(
                AppUIStrings.subtitleImportRepairDetailTemplate,
                replacements: ["{Count}": "3"]
            ) == "3개의 자막 시간 오류를 찾아 자동으로 수정했습니다."
        )
    }

    @Test func dynamicRuleCountPrefersSpecificCopyOverGenericInterpolation() {
        let korean = AppUILocalization(language: .korean)

        for count in [0, 1, 42, 1234] {
            let source = "Rules (\(count))"
            #expect(korean.text(source) == "규칙 (\(count))")
            #expect(AppUILocalization.english.text(source) == source)
            #expect(
                korean.text("Rules ({value1})", replacements: ["{value1}": String(count)])
                    == "규칙 (\(count))"
            )
        }
    }

    @Test func genericInterpolationPreservesUnknownAndAlreadyLocalizedCopy() {
        let korean = AppUILocalization(language: .korean)

        #expect(korean.text("alpha beta") == "alpha beta")
        #expect(korean.text("규칙 (42)") == "규칙 (42)")
        #expect(AppUILocalization.english.text("alpha beta") == "alpha beta")
    }
}
