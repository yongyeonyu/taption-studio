import Foundation
import Testing
@testable import Taption

struct AppUILocalizationTests {
    @Test func englishLocalizationReturnsSourceText() {
        #expect(AppUILocalization.english.text(AppUIStrings.settingsMenuTitle) == AppUIStrings.settingsMenuTitle)
    }

    @Test func debugPrintBundles() {
        print("--- DEBUG BUNDLES ---")
        print("Bundle.main: \(Bundle.main.bundlePath)")
        for b in Bundle.allBundles {
            if let ident = b.bundleIdentifier {
                print("Bundle: \(ident) at \(b.bundlePath)")
            } else {
                print("Bundle: (no id) at \(b.bundlePath)")
            }
            if let path = b.path(forResource: "ko", ofType: "lproj") {
                print("  -> Has ko.lproj at: \(path)")
            }
        }
        print("---------------------")
    }

    @Test func koreanLocalizationReturnsBundledMenuTranslation() {
        let localization = AppUILocalization(language: .korean)

        #expect(localization.text(AppUIStrings.settingsMenuTitle) == "설정")
        #expect(localization.text(AppUIStrings.helpMenuTitle) == "도움말")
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
                AppUIStrings.subtitleAutosaveRecoveryDetailTemplate,
                replacements: [
                    "{sourceDisplayName}": "sample.srt",
                    "{savedAt}": "2026-05-31 12:34:56"
                ]
            ) == "sample.srt의 미저장 자막 백업(2026-05-31 12:34:56)을 찾았습니다. 지금 복구할까요?"
        )
        #expect(
            localization.text(
                AppUIStrings.subtitleStyleSpeakerAvatarImportFailedTemplate,
                replacements: ["{reason}": "permission denied"]
            ) == "아바타 가져오기에 실패했습니다: permission denied"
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
