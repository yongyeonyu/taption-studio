import Foundation
import Testing
@testable import Taption

/// Style defaults remain inside the style panel. The Home footer owns the
/// subtitle-only and video export destinations beside Save.
struct SubtitleStyleFooterButtonContractTests {
    @Test func footerButtonLabelsMatchTheirCallbacks() throws {
        let footer = try footerSource()
        #expect(footer.contains("AppUIStrings.subtitleStyleResetTitle"))
        #expect(footer.contains("draft = SubtitleStyleSettings.desktopDefault.normalized"))
        #expect(footer.contains("AppUIStrings.subtitleStyleMyDefaultsTitle"))
        #expect(footer.contains("AppUIStrings.subtitleStyleLoadUserDefaultTitle"))
        #expect(footer.contains("let loaded = onLoadUserDefault().normalized"))
        #expect(footer.contains("AppUIStrings.subtitleStyleSaveAsUserDefaultTitle"))
        #expect(footer.contains("onSaveUserDefault(Self.userDefaultSettings("))
        #expect(footer.contains("draft: draft, subtitleSaveFormat: draftSubtitleSaveFormat"))
        // UXD015H C15: the applying-and-closing Save says so ("Save & Close").
        #expect(footer.contains("uxd.c3.style.save_and_close"))
        #expect(footer.contains("onApply(draft.normalized)"))
        #expect(!footer.contains("square.and.arrow.up"))
        #expect(!footer.contains("isFooterExportMenuPresented"))
    }

    @Test func obsoletePresetAndMoveRightFooterWiringIsGone() throws {
        let source = try sourceFile("Taption/UI/Release/SubtitleStylePanelView.swift")
        #expect(!source.contains("subtitle_style.move_right"))
        let footer = try footerSource()
        #expect(!footer.contains("presetsButton"))
    }

    @Test func footerTitleConstantsDescribeTheActions() {
        #expect(AppUIStrings.subtitleStyleResetTitle == "Reset")
        #expect(AppUIStrings.subtitleStyleMyDefaultsTitle == "My Defaults")
        #expect(AppUIStrings.subtitleStyleLoadUserDefaultTitle == "Load My Defaults")
        #expect(AppUIStrings.subtitleStyleSaveAsUserDefaultTitle == "Save as My Default")
        #expect(AppUIStrings.subtitleStyleSaveTitle == "Save")
    }

    @Test func styleSaveButtonSitsAfterTheSpacerOnTheTrailingEdge() throws {
        let footer = try footerSource()
        let defaultsIndex = try #require(footer.range(of: "TaptionPopupMenu(")?.lowerBound)
        let spacerIndex = try #require(footer.range(of: "Spacer()")?.lowerBound)
        let saveIndex = try #require(
            footer.range(of: "key: \"uxd.c3.style.save_and_close\"")?.lowerBound
        )
        #expect(defaultsIndex < spacerIndex)
        #expect(spacerIndex < saveIndex)
    }

    @Test func homeFooterOwnsExportImmediatelyAfterSave() throws {
        let packageSource = try sourceFile(
            "Packages/TaptionBottomMenuKit/Sources/TaptionBottomMenuKit/BottomMenuCatalog.swift"
        )
        let leftItems = try sourceSlice(
            packageSource,
            from: "public static let leftItemIDs",
            to: "public static let rightItemIDs"
        )
        let saveIndex = try #require(leftItems.range(of: ".save")?.lowerBound)
        let exportIndex = try #require(leftItems.range(of: ".subtitleExport")?.lowerBound)
        #expect(saveIndex < exportIndex)

        let padSource = try sourceFile(
            "Taption/UI/Release/Pad/PadBottomMenuBarView.swift"
        )
        #expect(padSource.contains("case .subtitleExport:"))
        #expect(padSource.contains("action: onSubtitleStyleExport"))
        #expect(padSource.contains("AppUIStrings.subtitleStyleFooterExportAccessibilityTitle"))
    }

    @Test func homeFooterExportMenuHasExactlyTheApprovedDestinations() throws {
        let source = try sourceFile(
            "Taption/UI/Release/SubtitleStylePanelView+Export.swift"
        )
        #expect(SubtitleStyleFooterExportDestination.allCases == [
            .transparentMOV,
            .videoWithSubtitles,
            .smartCutVideo,
            .srt,
            .translatedSRT,
            .webVTT,
            .transcriptText,
            .transcriptMarkdown,
            .qcReportCSV,
            .qcReportText
        ])
        #expect(source.contains("struct SubtitleStyleFooterExportPopupView: View"))
        #expect(source.contains("AppUIStrings.subtitleStyleExportTransparentMOVTitle"))
        #expect(source.contains("AppUIStrings.subtitleStyleExportVideoTitle"))
        #expect(source.contains("AppUIStrings.subtitleStyleExportSRTTitle"))
        #expect(source.contains("AppUIStrings.subtitleStyleExportTranslatedSRTTitle"))
        #expect(source.contains("AppUIStrings.subtitleStyleExportWebVTTTitle"))
        #expect(source.contains("onExport(.transparentMOV)"))
        #expect(source.contains("onExport(.videoWithSubtitles)"))
        #expect(source.contains("onExport(.srt)"))
        #expect(source.contains("onExport(.translatedSRT)"))
        #expect(source.contains("button.subtitle_style.footer_export.srt"))
        #expect(source.contains("button.subtitle_style.footer_export.translatedSRT"))
        #expect(source.contains("button.subtitle_style.footer_export.webvtt"))
        #expect(source.contains("systemImage: \"doc.text\""))
        let transparentIndex = try #require(source.range(of: "onExport(.transparentMOV)")?.lowerBound)
        let videoIndex = try #require(source.range(of: "onExport(.videoWithSubtitles)")?.lowerBound)
        let smartCutIndex = try #require(source.range(of: "onExport(.smartCutVideo)")?.lowerBound)
        let srtIndex = try #require(source.range(of: "onExport(.srt)")?.lowerBound)
        let translatedSRTIndex = try #require(source.range(of: "onExport(.translatedSRT)")?.lowerBound)
        let webVTTIndex = try #require(source.range(of: "onExport(.webVTT)")?.lowerBound)
        let transcriptIndex = try #require(source.range(of: "onExport(.transcriptText)")?.lowerBound)
        let qcIndex = try #require(source.range(of: "onExport(.qcReportCSV)")?.lowerBound)
        #expect(srtIndex < translatedSRTIndex)
        #expect(translatedSRTIndex < webVTTIndex)
        #expect(webVTTIndex < transcriptIndex)
        #expect(transcriptIndex < qcIndex)
        #expect(source.contains("button.subtitle_style.footer_export.transcriptMarkdown"))
        #expect(source.contains("button.subtitle_style.footer_export.qcReportText"))
        #expect(source.contains("AppUIStrings.subtitleStyleExportSmartCutTitle"))
        #expect(transparentIndex < videoIndex)
        #expect(videoIndex < smartCutIndex)
        #expect(smartCutIndex < srtIndex)
        #expect(srtIndex < webVTTIndex)
        #expect(source.contains("ProjectMenuPopupPlacement.cardWidth"))
        #expect(source.contains("ProjectMenuPopupPlacement.leadingInset"))
        #expect(source.contains("ProjectMenuPopupPlacement.bottomInset"))
        #expect(source.contains("STTPopupCommandButton("))

        let popups = try sourceFile("Taption/UI/Release/EditorCanvasView+Popups.swift")
        #expect(popups.contains("if isSubtitleStyleExportPopupPresented"))
        #expect(popups.contains("SubtitleStyleFooterExportPopupView("))
        #expect(popups.contains("onSaveAndExportSubtitleStyle("))
    }

    @Test func footerExportRoutesThroughTheSaveCompletionTransaction() throws {
        let contentView = try sourceFile("Taption/ContentView.swift")
        let exportClosure = try sourceSlice(
            contentView,
            from: "onSaveAndExportSubtitleStyle: { destination",
            to: "onLoadSubtitleStyleUserSettings:"
        )
        let formatIndex = try #require(
            exportClosure.range(of: "model.applyEditorInterfaceSettings(")?.lowerBound
        )
        let transactionIndex = try #require(
            exportClosure.range(of: "model.requestSubtitleStyleFooterExport(")?.lowerBound
        )
        #expect(formatIndex < transactionIndex)

        let modelSource = try sourceFile(
            "Taption/UI/Release/ContentViewModel+ExportVideo.swift"
        )
        let transaction = try sourceSlice(
            modelSource,
            from: "func requestSubtitleStyleFooterExport(",
            to: "func requestVideoWithSubtitlesExport("
        )
        let saveIndex = try #require(
            transaction.range(of: "await self.saveCurrentProjectAsFCPXMLForSaveAction(")?.lowerBound
        )
        let transparentIndex = try #require(
            transaction.range(of: "self.requestSubtitleVideoExport(")?.lowerBound
        )
        let burnedIndex = try #require(
            transaction.range(of: "self.requestVideoWithSubtitlesExport(")?.lowerBound
        )
        #expect(saveIndex < transparentIndex)
        #expect(saveIndex < burnedIndex)

        let srtBranchIndex = try #require(
            transaction.range(of: "if destination == .srt")?.lowerBound
        )
        let videoGuardIndex = try #require(
            transaction.range(of: "guard isVideoLoaded")?.lowerBound
        )
        let srtRequestIndex = try #require(
            transaction.range(of: "requestSubtitleSRTExport(requestSource: \"main_footer_export_menu\")")?.lowerBound
        )
        #expect(srtBranchIndex < videoGuardIndex)
        #expect(srtRequestIndex < videoGuardIndex)
    }

    @Test func koreanCatalogCarriesTheRepairedFooterLabels() throws {
        let strings = try repoFile("ios/Taption/Resources/ko.lproj/Localizable.strings")
        #expect(strings.contains("\"subtitle_style.save\" = \"저장\";"))
        #expect(strings.contains("\"subtitle_style.load_defaults\" = \"초기화\";"))
        #expect(strings.contains("\"subtitle_style.load_saved_default\" = \"내 기본값 불러오기\";"))
        #expect(strings.contains("\"subtitleStyleMyDefaultsTitle\" = \"내 기본값\";"))
        #expect(strings.contains("\"subtitleStyleSaveAsUserDefaultTitle\" = \"내 기본값으로 저장\";"))
        #expect(strings.contains("\"subtitleStyleExportSRTTitle\" = \"SRT 자막 내보내기\";"))
        #expect(strings.contains("\"subtitleStyleExportWebVTTTitle\" = \"WebVTT 자막 내보내기\";"))
        #expect(!strings.contains("subtitle_style.move_right"))
    }

    // MARK: - Helpers

    /// The `var footer` body, up to the next `var`/`func` declaration.
    private func footerSource() throws -> String {
        let source = try sourceFile("Taption/UI/Release/SubtitleStylePanelView.swift")
        let start = try #require(source.range(of: "var footer: some View {"))
        let tail = source[start.upperBound...]
        let end = tail.range(of: "\n    nonisolated static let")
            ?? tail.range(of: "\n    var ")
        return String(tail[..<(end?.lowerBound ?? tail.endIndex)])
    }

    private func repositoryIOSRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        try String(
            contentsOf: repositoryIOSRoot().appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }

    private func repoFile(_ relativePath: String) throws -> String {
        try String(
            contentsOf: repositoryIOSRoot()
                .deletingLastPathComponent()
                .appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
