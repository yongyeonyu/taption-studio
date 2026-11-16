import Foundation
import Testing
@testable import Taption

/// Owner 2026-07-29 for the Auto Caption (자동 자막) panel:
///
/// 1. "모델을 전부 하나로 모으고" — ONE model list instead of a primary group
///    plus a separate STT2 Turbo group.
/// 2. "선택한 순서로 STT1 / STT2" — the slot follows selection order.
/// 3. Delete the trailing "STT2 Turbo Whisper..." section text, the duplicated
///    "자동 자막" (Auto Caption) section title, and the "Use STT2" switch.
/// 4. The cross-validation switch stays — owner 2026-08-04 item 3 renamed it
///    from "전체 STT2 비교" to "STT2 교차 검증".
///
/// The slot arithmetic is pinned by `SpeechRecognitionModelSlotOrderPolicyTests`.
/// This file pins the panel itself, because the deletions and the single-list
/// wiring live in the view body — a correct policy with the old body would still
/// show both groups and both switches.
struct AutoCaptionPanelUnifiedModelListSourceTests {
    private static let panelPath = "Taption/UI/Common/SharedEditorBottomMenuSTTViews.swift"

    @Test func autoCaptionPanelRendersExactlyOneModelListCoveringEveryModel() throws {
        let body = try popupBody()

        // Exactly one list, and it is the unified catalog.
        #expect(body.contains("WhisperRecognitionModelCatalog.unifiedDescriptors"))
        #expect(!body.contains("WhisperRecognitionModelCatalog.primaryDescriptors"))
        #expect(countOccurrences(of: "ForEach(WhisperRecognitionModelCatalog", in: body) == 1)

        // The separate hard-coded Turbo row is gone.
        #expect(!body.contains("stt2ModelRow"))
        #expect(!body.contains("\"Large V3 Turbo\""))

        // Rows are keyed to their model so XCUI can judge slot assignment.
        #expect(body.contains("\"row.stt_model.\\(descriptor.id.rawValue)\""))
        #expect(body.contains("slotBadge: state.slot(for: descriptor.id)?.rawValue"))
        #expect(body.contains("isSelected: state.slot(for: descriptor.id) != nil"))
    }

    @Test func installedModelRowsExposeTheirRecordedSize() throws {
        let body = try popupBody()

        #expect(body.contains("installInfo: state.modelInstallInfosByID[descriptor.id]"))
        #expect(body.contains("installInfo?.installedSizeText"))
    }

    @Test func autoCaptionPanelDropsTheThreeOwnerRemovedStringsAndKeepsFullComparison() throws {
        let body = try popupBody()

        // 1) trailing "STT2 Turbo Whisper.." section text
        #expect(!body.contains("STT2 Turbo Whisper"))
        // 2) duplicated Auto Caption section title inside the panel body
        #expect(!body.contains("sectionTitle(appUILocalization.text(key: \"menu.stt\""))
        // 3) "Use STT2" switch
        #expect(!body.contains("\"Use STT2\""))
        #expect(!body.contains("toggle.stt_popup.use_stt2"))

        // 4) The cross-validation switch stays, and stays identifiable for XCUI.
        #expect(body.contains("AppUIStrings.sttSTT2CrossValidationTitle"))
        #expect(!body.contains("\"Full STT2 Comparison\""))
        #expect(body.contains("toggle.stt_popup.full_stt2_comparison"))

        // The panel names its function once, in its header. UXD015H T8: the popup
        // header and the first tab already read "자동 자막", so this row carries
        // the function name (uxd.c1.autocaption.section_title) instead of repeating
        // the menu title (the old pin required the repeated menu.stt Text).
        #expect(body.contains("key: \"uxd.c1.autocaption.section_title\""))
        #expect(!body.contains("Text(appUILocalization.text(key: \"menu.stt\""))
    }

    /// The removed key stays in the shared catalog: other screens may use it,
    /// and deleting a localization key breaks every consumer at once.
    @Test func removedPanelTextKeepsItsSharedLocalizationEntries() throws {
        let autoCaptionTitle = AppUIStrings.sttMenuTitle
        #expect(autoCaptionTitle == "Auto Caption")

        let phoneMenu = try sourceFile("Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift")
        #expect(phoneMenu.contains("menu.stt"))
    }

    @Test func recognitionLaneReadsTheSTT2SlotInsteadOfTheFixedTurboCandidate() throws {
        let execution = try sourceFile(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        #expect(
            execution.contains(
                "let stt2ModelID = whisperRecognitionMenuState.stt2ModelID ?? candidate.runtimeModelID"
            )
        )
        #expect(execution.contains("candidateModelID: stt2ModelID"))
        #expect(execution.contains("guard stt2ModelID != primaryModelID else {"))
        #expect(execution.contains("modelID: stt2ModelID,"))
        // No new model or repository is introduced by the slot change.
        #expect(!execution.contains("modelRepository:"))
    }

    @Test func autoCaptionAndSettingsFollowSubtitleStyleTitleThenTabsHierarchy() throws {
        let autoCaption = try sourceFile("Taption/UI/Release/WaveformVADRunPopupView.swift")
        let settings = try sourceFile(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
        )
        let subtitleStyle = try sourceFile("Taption/UI/Release/SubtitleStylePanelView.swift")

        let autoTitle = try #require(autoCaption.range(of: "header\n                    tabBar"))
        let autoScroll = try #require(autoCaption.range(of: "ScrollView(.vertical"))
        #expect(autoTitle.lowerBound < autoScroll.lowerBound)
        #expect(!autoCaption.contains("autoCaptionMenuDescription"))

        let settingsTitle = try #require(settings.range(of: "header\n\n                    CompactPopupSegmentedControl"))
        let settingsScroll = try #require(settings.range(of: "ScrollView {"))
        #expect(settingsTitle.lowerBound < settingsScroll.lowerBound)
        #expect(!settings.contains(".frame(height: Metrics.headerHeight"))

        let styleTitle = try #require(subtitleStyle.range(of: "header\n                styleTabs"))
        let styleContent = try #require(subtitleStyle.range(of: "tabContentContainer("))
        #expect(styleTitle.lowerBound < styleContent.lowerBound)
    }

    // MARK: - Helpers

    /// Code only. Comments naming a removed string must not satisfy — or
    /// falsify — an assertion about what the panel renders.
    private func popupBody() throws -> String {
        let source = try sourceFile(Self.panelPath)
        let slice = try sourceSlice(
            source,
            from: "struct STTRecognitionPopupView: View {",
            to: "private struct STTPopupGuidance"
        )
        return slice
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private func countOccurrences(of needle: String, in haystack: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        var count = 0
        var searchRange = haystack.startIndex..<haystack.endIndex
        while let found = haystack.range(of: needle, range: searchRange) {
            count += 1
            searchRange = found.upperBound..<haystack.endIndex
        }
        return count
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: sourceURL, encoding: .utf8)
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
}
