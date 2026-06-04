import Foundation
import Testing
@testable import Taption

struct AppUILocalizationTests {
    @Test func englishLocalizationReturnsSourceText() {
        #expect(AppUILocalization.english.text(AppUIStrings.settingsMenuTitle) == AppUIStrings.settingsMenuTitle)
    }

    @Test func appUITranslationCatalogIncludesVideoInfoStrings() {
        let sources = AppUITranslationCatalog.entries.map(\.source)

        #expect(sources.contains(AppUIStrings.videoInfoTitle))
        #expect(sources.contains(AppUIStrings.videoInfoFileSizeTitle))
        #expect(sources.contains(AppUIStrings.videoInfoUnavailableValue))
        #expect(sources.contains(AppUIStrings.exportAdGateTitle))
        #expect(sources.contains(AppUIStrings.voiceInputSpeechPanelTitle))
        #expect(sources.contains(AppUIStrings.settingsDiamondHandlePositionBothTitle))
        #expect(sources.contains(AppUIStrings.settingsWaveformFloorTitle))
        #expect(sources.contains(AppUIStrings.settingsWaveformResolutionTitle))
        #expect(sources.contains(AppUIStrings.settingsTrackpadHorizontalSensitivityTitle))
        #expect(sources.contains(AppUIStrings.subtitleVideoExportPresetUHDTitle))
        #expect(sources.contains(AppUIStrings.subtitleImportRepairTitle))
        #expect(sources.contains(AppUIStrings.subtitleImportRepairDetailTemplate))
        #expect(sources.contains(AppUIStrings.subtitleAutosaveRecoveryTitle))
        #expect(sources.contains(AppUIStrings.subtitleAutosaveRecoveryDetailTemplate))
        #expect(sources.contains(AppUIStrings.voiceInputLiveVADDetectorDefaultLabel))
        #expect(sources.contains(AppUIStrings.subtitleStyleSpeakerAvatarImportFailedTemplate))
        #expect(sources.contains(AppUIStrings.subtitleStyleSpeakerAvatarSaveFailedTemplate))
    }

    @Test func bundledKoreanMenuSeedFiltersToKnownNonEmptySourceStrings() throws {
        let data = try #require(
            """
            {
              "schemaVersion": 1,
              "languageID": "ko",
              "namespace": "menu.settings",
              "entries": [
                { "key": "menu.settings", "source": "Settings", "target": "설정" },
                { "key": "menu.unknown", "source": "Unknown Source", "target": "미사용" },
                { "key": "menu.empty", "source": "Help", "target": "   " }
              ]
            }
            """.data(using: .utf8)
        )

        let values = AppUIBundledTranslationSource.values(
            from: data,
            for: .korean,
            sourceStrings: [
                AppUIStrings.settingsMenuTitle,
                AppUIStrings.helpMenuTitle
            ]
        )

        #expect(values[AppUIStrings.settingsMenuTitle] == "설정")
        #expect(values[AppUIStrings.helpMenuTitle] == nil)
        #expect(values["Unknown Source"] == nil)
    }

    @Test func bundledKoreanMenuSeedIsIgnoredForEnglish() throws {
        let data = try #require(
            """
            {
              "schemaVersion": 1,
              "languageID": "ko",
              "namespace": "menu.settings",
              "entries": [
                { "key": "menu.settings", "source": "Settings", "target": "설정" }
              ]
            }
            """.data(using: .utf8)
        )

        let values = AppUIBundledTranslationSource.values(
            from: data,
            for: .english,
            sourceStrings: [AppUIStrings.settingsMenuTitle]
        )

        #expect(values.isEmpty)
    }

    @Test func bundledKoreanMainMenuSeedOverridesLegacyMenuEntries() throws {
        let legacyData = try #require(
            """
            {
              "schemaVersion": 1,
              "languageID": "ko",
              "namespace": "menu.settings",
              "entries": [
                { "key": "menu.save", "source": "Save", "target": "저장" },
                { "key": "menu.exit", "source": "Exit", "target": "나가기" }
              ]
            }
            """.data(using: .utf8)
        )
        let mainMenuData = try #require(
            """
            {
              "schemaVersion": 1,
              "languageID": "ko",
              "namespace": "main.menu",
              "entries": [
                { "key": "menu.file", "source": "File", "target": "파일" },
                { "key": "menu.video", "source": "Video", "target": "앨범" },
                { "key": "menu.exit", "source": "Exit", "target": "종료" }
              ]
            }
            """.data(using: .utf8)
        )

        let seed = AppUIBundledTranslationSource.mergedSeed(
            from: [legacyData, mainMenuData],
            for: .korean,
            sourceStrings: [
                AppUIStrings.openFilesMenuTitle,
                AppUIStrings.openVideoMenuTitle,
                AppUIStrings.saveMenuTitle,
                AppUIStrings.exitMenuTitle
            ]
        )

        #expect(seed.valuesBySource[AppUIStrings.openFilesMenuTitle] == "파일")
        #expect(seed.valuesBySource[AppUIStrings.openVideoMenuTitle] == "앨범")
        #expect(seed.valuesBySource[AppUIStrings.saveMenuTitle] == "저장")
        #expect(seed.valuesBySource[AppUIStrings.exitMenuTitle] == "종료")
        #expect(seed.valuesByKey["menu.video"] == "앨범")
        #expect(seed.valuesByKey["menu.exit"] == "종료")
    }

    @Test func keyedLocalizationPrefersMainMenuOverrideOverSharedSourceText() {
        let localization = AppUILocalization(
            language: .korean,
            valuesBySource: [AppUIStrings.videoMenuTitle: "비디오"],
            valuesByKey: ["menu.video": "앨범"]
        )

        #expect(
            localization.text(key: "menu.video", source: AppUIStrings.openVideoMenuTitle) == "앨범"
        )
        #expect(localization.text(AppUIStrings.videoMenuTitle) == "비디오")
    }

    @Test func appUILocalizationFormatsTemplateReplacements() {
        let localization = AppUILocalization(
            language: .korean,
            valuesBySource: [
                AppUIStrings.subtitleImportRepairDetailTemplate:
                    "{count}개의 자막 시간 오류를 찾아 자동으로 수정했습니다.",
                AppUIStrings.subtitleAutosaveRecoveryDetailTemplate:
                    "{sourceDisplayName}의 미저장 자막 백업({savedAt})을 찾았습니다. 지금 복구할까요?",
                AppUIStrings.subtitleStyleSpeakerAvatarImportFailedTemplate:
                    "아바타 가져오기에 실패했습니다: {reason}"
            ]
        )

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

    @Test func appUILocalizationFormatsTemplateReplacementsWhenPlaceholderCaseDrifts() {
        let localization = AppUILocalization(
            language: .korean,
            valuesBySource: [
                AppUIStrings.subtitleImportRepairDetailTemplate:
                    "{Count}개의 자막 시간 오류를 찾아 자동으로 수정했습니다."
            ]
        )

        #expect(
            localization.text(
                AppUIStrings.subtitleImportRepairDetailTemplate,
                replacements: ["{count}": "3"]
            ) == "3개의 자막 시간 오류를 찾아 자동으로 수정했습니다."
        )
    }

    @Test func appUITranslationCachePersistsByLanguageAndSourceSignature() throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let sourceStrings = [
            AppUIStrings.settingsMenuTitle,
            AppUIStrings.settingsRecordingQualityTitle
        ]
        let translatedValues = [
            AppUIStrings.settingsMenuTitle: "설정",
            AppUIStrings.settingsRecordingQualityTitle: "음성 녹음 품질"
        ]

        AppUITranslationCache.store(
            valuesBySource: translatedValues,
            for: .korean,
            sourceStrings: sourceStrings,
            rootDirectory: rootDirectory
        )

        let cached = try #require(
            AppUITranslationCache.cachedLocalization(
                for: .korean,
                sourceStrings: sourceStrings,
                rootDirectory: rootDirectory
            )
        )

        #expect(cached.language == .korean)
        #expect(cached.text(AppUIStrings.settingsMenuTitle) == "설정")
        #expect(cached.text(AppUIStrings.settingsRecordingQualityTitle) == "음성 녹음 품질")
        #expect(
            FileManager.default.fileExists(
                atPath: AppUITranslationCache.cacheURL(
                    for: .korean,
                    sourceStrings: sourceStrings,
                    rootDirectory: rootDirectory
                ).path
            )
        )
    }

    @Test func appUITranslationCacheInvalidatesWhenSourceListChanges() throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let sourceStrings = [AppUIStrings.settingsMenuTitle]
        AppUITranslationCache.store(
            valuesBySource: [AppUIStrings.settingsMenuTitle: "설정"],
            for: .korean,
            sourceStrings: sourceStrings,
            rootDirectory: rootDirectory
        )

        #expect(
            AppUITranslationCache.cachedLocalization(
                for: .korean,
                sourceStrings: sourceStrings + [AppUIStrings.helpMenuTitle],
                rootDirectory: rootDirectory
            ) == nil
        )
    }
}
