import Foundation
import Testing
@testable import iPadSubtitleEditor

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
        #expect(sources.contains(AppUIStrings.subtitleVideoExportPresetUHDTitle))
        #expect(sources.contains(AppUIStrings.subtitleImportRepairTitle))
        #expect(sources.contains(AppUIStrings.subtitleImportRepairDetailTemplate))
        #expect(sources.contains(AppUIStrings.subtitleAutosaveRecoveryTitle))
        #expect(sources.contains(AppUIStrings.subtitleAutosaveRecoveryDetailTemplate))
        #expect(sources.contains(AppUIStrings.voiceInputLiveVADDetectorDefaultLabel))
        #expect(sources.contains(AppUIStrings.subtitleStyleSpeakerAvatarImportFailedTemplate))
        #expect(sources.contains(AppUIStrings.subtitleStyleSpeakerAvatarSaveFailedTemplate))
    }

    @Test func appUILocalizationFormatsTemplateReplacements() {
        let localization = AppUILocalization(
            language: .korean,
            valuesBySource: [
                AppUIStrings.subtitleImportRepairDetailTemplate:
                    "{count}개의 자막 시간 오류를 찾았습니다. 지금 수정할까요?",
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
            ) == "3개의 자막 시간 오류를 찾았습니다. 지금 수정할까요?"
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
                    "{Count}개의 자막 시간 오류를 찾았습니다. 지금 수정할까요?"
            ]
        )

        #expect(
            localization.text(
                AppUIStrings.subtitleImportRepairDetailTemplate,
                replacements: ["{count}": "3"]
            ) == "3개의 자막 시간 오류를 찾았습니다. 지금 수정할까요?"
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
