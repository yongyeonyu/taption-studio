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

    @Test func accentThemeNamesUseNeutralColorLabelsInsteadOfRacingTeams() {
        let englishNames = [
            AppUIStrings.settingsAccentThemeAmberShieldDarkTitle,
            AppUIStrings.settingsAccentThemeAmberShieldLightTitle,
            AppUIStrings.settingsAccentThemeCobaltSplitTitle,
            AppUIStrings.settingsAccentThemeGreenTitle,
            AppUIStrings.settingsAccentThemeLavenderFogTitle,
            AppUIStrings.settingsAccentThemeMonoContrastTitle,
            AppUIStrings.settingsAccentThemeRosePaperTitle,
            AppUIStrings.settingsAccentThemeSageStudioTitle,
            AppUIStrings.settingsAccentThemeWarmSandTitle
        ]
        #expect(
            englishNames == [
                "Signal Red",
                "Warm Red",
                "Cobalt Split",
                "Emerald Green",
                "Lavender Blue",
                "Teal Split",
                "Rose Pink",
                "Sage Green",
                "Deep Navy"
            ]
        )

        let korean = AppUILocalization(language: .korean)
        #expect(korean.text(AppUIStrings.settingsAccentThemeAmberShieldDarkTitle) == "시그널 레드")
        #expect(korean.text(AppUIStrings.settingsAccentThemeGreenTitle) == "에메랄드 그린")
        #expect(korean.text(AppUIStrings.settingsAccentThemeMonoContrastTitle) == "틸 반반")
        #expect(korean.text(AppUIStrings.settingsAccentThemeWarmSandTitle) == "딥 네이비")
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
            ) == "필수 타일 1이 비어 있습니다."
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
}
