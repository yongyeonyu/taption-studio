import Foundation
import Testing
@testable import Taption

/// The project save transaction and app-level defaults are separate actions.
/// Reset/Load only replace the draft, Save as My Default only updates the app
/// default, and the trailing Save is the only footer action that applies the
/// project.
struct SubtitleStyleFooterButtonContractTests {
    @Test func footerButtonLabelsMatchTheirCallbacks() throws {
        let footer = try footerSource()
        #expect(footer.contains("AppUIStrings.subtitleStyleResetTitle"))
        #expect(footer.contains("draft = SubtitleStyleSettings.desktopDefault.normalized"))
        #expect(footer.contains("AppUIStrings.subtitleStyleMyDefaultsTitle"))
        #expect(footer.contains("AppUIStrings.subtitleStyleLoadUserDefaultTitle"))
        #expect(footer.contains("let loaded = onLoadUserDefault().normalized"))
        #expect(footer.contains("AppUIStrings.subtitleStyleSaveAsUserDefaultTitle"))
        #expect(footer.contains("onSaveUserDefault(draft.normalized)"))
        #expect(footer.contains("AppUIStrings.subtitleStyleSaveTitle"))
        #expect(footer.contains("onApply(draft.normalized)"))
        #expect(footer.contains("Image(systemName: \"square.and.arrow.up\")"))
        #expect(footer.contains("isFooterExportMenuPresented = true"))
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

    @Test func saveButtonSitsAfterTheSpacerOnTheTrailingEdge() throws {
        let footer = try footerSource()
        let defaultsIndex = try #require(footer.range(of: "Menu {")?.lowerBound)
        let spacerIndex = try #require(footer.range(of: "Spacer()")?.lowerBound)
        let saveIndex = try #require(
            footer.range(of: "Button(uiText(AppUIStrings.subtitleStyleSaveTitle))")?.lowerBound
        )
        #expect(defaultsIndex < spacerIndex)
        #expect(spacerIndex < saveIndex)
        let exportIndex = try #require(
            footer.range(of: "Image(systemName: \"square.and.arrow.up\")")?.lowerBound
        )
        #expect(saveIndex < exportIndex)
    }

    @Test func footerExportMenuHasExactlyTheTwoApprovedDestinations() throws {
        let source = try sourceFile(
            "Taption/UI/Release/SubtitleStylePanelView+Export.swift"
        )
        #expect(SubtitleStyleFooterExportDestination.allCases == [
            .transparentMOV,
            .videoWithSubtitles
        ])
        #expect(source.contains("AppUIStrings.subtitleStyleExportTransparentMOVTitle"))
        #expect(source.contains("AppUIStrings.subtitleStyleExportVideoTitle"))
        #expect(source.contains("onSaveAndExport(destination, snapshot, saveFormat)"))
        #expect(source.contains("ProjectMenuPopupPlacement.cardWidth"))
        #expect(source.contains("ProjectMenuPopupPlacement.leadingInset"))
        #expect(source.contains("ProjectMenuPopupPlacement.bottomInset"))
        #expect(source.contains("STTPopupCommandButton("))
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
    }

    @Test func koreanCatalogCarriesTheRepairedFooterLabels() throws {
        let strings = try repoFile("ios/Taption/Resources/ko.lproj/Localizable.strings")
        #expect(strings.contains("\"subtitle_style.save\" = \"저장\";"))
        #expect(strings.contains("\"subtitle_style.load_defaults\" = \"초기화\";"))
        #expect(strings.contains("\"subtitle_style.load_saved_default\" = \"내 기본값 불러오기\";"))
        #expect(strings.contains("\"subtitleStyleMyDefaultsTitle\" = \"내 기본값\";"))
        #expect(strings.contains("\"subtitleStyleSaveAsUserDefaultTitle\" = \"내 기본값으로 저장\";"))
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
