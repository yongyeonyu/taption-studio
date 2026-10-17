import Foundation
import TaptionBottomMenuKit
import Testing
import UIKit
@testable import Taption

/// UXD015H lane C1 (bottom-menu labels, popup command rows, Settings safety).
/// New behavior contracts only; the older owner pins stay in their own files.
struct UXDC1AffordanceTests {
    // MARK: - B1 bottom-menu labels

    @Test func iPadTitleSitsUnderTheLiftedIconInsideTheFortyFourPointBand() {
        let band: CGFloat = 44
        let center = band / 2
        let iconTop = center - BottomMenuItemPresentation.padTitleIconLift - 22.5 / 2
        let titleBottom = center
            + BottomMenuItemPresentation.padTitleCenterOffsetY
            + BottomMenuItemPresentation.padTitleFontSize / 2
        let underlineTop = band - 5 - BottomMenuItemPresentation.activeUnderlineThickness
        #expect(iconTop >= 0)
        #expect(titleBottom <= underlineTop + 0.5)
        #expect(BottomMenuItemPresentation.padTitleFontSize
            == TaptionTypographyMetrics.compactPreviewFontSize)
    }

    @Test func phoneTabStackFitsTheFortyFourPointBandAboveTheHomeIndicatorZone() {
        let content = BottomMenuItemPresentation.belowIconGlyphSize
            + BottomMenuItemPresentation.belowIconTitleSpacing
            + BottomMenuItemPresentation.belowIconTitleFontSize * 1.2
        // 44 pt hit frame is centred on the old icon; lifted content must leave the
        // bottom ~10 pt (home-indicator zone) clear and stay inside the frame top.
        let top = (44 - content) / 2 - BottomMenuItemPresentation.belowIconLift
        let bottom = top + content
        #expect(top >= -4)
        #expect(bottom <= 44 - 10 + 4)
        #expect(BottomMenuItemPresentation.belowIconTitleFontSize
            == TaptionTypographyMetrics.metadataFontSize)
    }

    @Test func iPadTitleCaptionsDoNotCollideWithTheirMeasuredNeighbours() {
        let titles: [BottomMenuItemID: String] = [
            .exit: AppUIStrings.editorHomeMenuTitle,
            .openFiles: AppUIStrings.openFilesMenuTitle,
            .openVideo: AppUIStrings.openVideoMenuTitle,
            .openProject: AppUIStrings.projectMenuTitle,
            .save: AppUIStrings.saveMenuTitle,
            .subtitleExport: AppUIStrings.subtitleStyleFooterExportAccessibilityTitle,
            .voice: AppUIStrings.voiceMenuTitle,
            .youTubeChapters: AppUIStrings.youTubeChaptersMenuTitle,
            .style: AppUIStrings.styleMenuTitle,
            .stt: AppUIStrings.sttMenuTitle,
            .settings: AppUIStrings.settingsMenuTitle,
            .help: AppUIStrings.helpMenuTitle
        ]
        let font = UIFont.systemFont(ofSize: BottomMenuItemPresentation.padTitleFontSize)
        let groups = [
            PadBottomMenuCatalog.leftItemIDs,
            PadBottomMenuCatalog.visibleRightItemIDs(showsVoiceMenu: true)
        ]
        let gap = PadBottomMenuOpticalSpacing.resolvedVisibleGap(groups: groups)
        for language in [AppUILocalization.english, AppUILocalization(language: .korean)] {
            func shown(_ id: BottomMenuItemID) -> CGFloat {
                let text = language.text(titles[id] ?? "")
                let natural = (text as NSString).size(withAttributes: [.font: font]).width
                // The caption shrinks (down to the scale floor) before it truncates,
                // so its shown width never exceeds the frame.
                return min(natural, BottomMenuItemPresentation.padTitleMaxWidth)
            }
            for ids in groups {
                for index in ids.indices.dropFirst() {
                    let previous = ids[index - 1]
                    let current = ids[index]
                    let pitch = (PadBottomMenuOpticalSpacing.metrics(for: previous).layoutWidth
                        + PadBottomMenuOpticalSpacing.metrics(for: current).layoutWidth) / 2
                        + PadBottomMenuOpticalSpacing.spacerWidth(
                            from: previous, to: current, visibleGap: gap
                        )
                    #expect(
                        shown(previous) / 2 + shown(current) / 2 <= pitch,
                        "\(previous.rawValue)->\(current.rawValue) \(shown(previous)) \(shown(current)) pitch \(pitch)"
                    )
                }
            }
        }
        // The longest English titles are not forced below the 0.8 scale floor.
        let long = UIFont.systemFont(ofSize: BottomMenuItemPresentation.padTitleFontSize)
        for source in [AppUIStrings.subtitleStyleFooterExportAccessibilityTitle, AppUIStrings.sttMenuTitle] {
            let natural = (source as NSString).size(withAttributes: [.font: long]).width
            #expect(natural * BottomMenuItemPresentation.titleMinimumScaleFactor
                <= BottomMenuItemPresentation.padTitleMaxWidth, "\(source)")
        }
    }

    @Test func bottomMenuNavigationHintCoversOpeningItemsButNotImmediateSave() {
        #expect(!BottomMenuNavigationHint.opensDestination(.save))
        for itemID in PadBottomMenuCatalog.visibleItemIDs(showsVoiceMenu: true)
        where itemID != .save {
            #expect(BottomMenuNavigationHint.opensDestination(itemID))
        }
        #expect(
            BottomMenuNavigationHint.text(
                title: "Project",
                localization: AppUILocalization.english
            ) == "Opens Project"
        )
    }

    @Test func iPadAndPhoneBarsShowTitlesAndAttachTooltipPlusHint() throws {
        let pad = try Self.sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")
        let phone = try Self.sourceText("Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift")
        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")

        #expect(pad.contains("titlePlacement: .belowIconKeepingLayout,\n            action: action"))
        #expect(pad.contains("button.youtube_chapters"))
        #expect(pad.contains("itemID: .openProject,\n            title: uiText(AppUIStrings.projectMenuTitle)"))
        #expect(phone.contains("titlePlacement: .belowIcon,\n            action: action"))
        #expect(phone.contains("BottomMenuNavigationHint.text("))
        #expect(shared.contains("height: BottomMenuItemPresentation.belowIconGlyphSize"))
        // The size is passed into the Text itself: an outer .font() would lose to
        // the Text's own font.
        #expect(shared.contains("iconTitleText(size: BottomMenuItemPresentation.padTitleFontSize)"))
        #expect(shared.contains("iconTitleText(size: BottomMenuItemPresentation.belowIconTitleFontSize)"))
        #expect(shared.contains(".help(title)"))
        #expect(shared.contains(".accessibilityHint("))
        // The optical icon spacing still comes from the icon alone.
        #expect(pad.contains("PadBottomMenuOpticalSpacing.spacerWidth"))
    }

    @Test func modelRowShowsLocalizedActionsOnlyWhenTheyApply() throws {
        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let row = try Self.sourceSlice(
            in: shared,
            from: "struct STTManagedModelRow: View {",
            to: "struct STTPopupCommandButton"
        )
        #expect(!row.contains("title: \"Cancel\""))
        #expect(!row.contains("title: \"Delete\""))
        #expect(!row.contains("title: hasUpdate ? \"Update\" : \"Download\""))
        #expect(row.contains("appUILocalization.text(hasUpdate ? \"Update\" : \"Download\")"))
        #expect(row.contains("appUILocalization.text(\"Cancel\")"))
        #expect(row.contains("appUILocalization.text(\"Delete\")"))
        #expect(row.contains("if canDownload && !isDownloading && (!isInstalled || hasUpdate) {"))
        #expect(row.contains("if isDownloading {"))
        #expect(row.contains("if canDelete && isInstalled {"))
        #expect(row.contains("uxd.c1.stt.row_hint"))
    }

    @Test func autoCaptionTabNamesItsFunctionInsteadOfRepeatingThePopupTitle() throws {
        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let header = try Self.sourceSlice(
            in: shared,
            from: "private var header: some View {",
            to: "private var modelRows: some View {"
        )
        #expect(header.contains("uxd.c1.autocaption.section_title"))
        #expect(!header.contains(
            "Text(appUILocalization.text(key: \"menu.stt\", source: AppUIStrings.sttMenuTitle))"
        ))
        let rows = try Self.sourceSlice(
            in: shared,
            from: "private var modelRows: some View {",
            to: "/// This tab's individual start"
        )
        #expect(rows.contains("uxd.c1.stt.slot_helper"))
        #expect(rows.contains("TaptionTypographyMetrics.metadataFontSize"))
    }

    // MARK: - B7 popup command rows

    @Test func popupActionRowsKeepTheirOwnIconAndDropTheLeadingChevron() throws {
        let menu = try Self.sourceText("Taption/UI/Common/TaptionPopupMenu.swift")
        let style = try Self.sourceSlice(
            in: menu,
            from: "private struct TaptionPopupMenuActionStyle: PrimitiveButtonStyle {",
            to: "private struct TaptionPopupMenuMessageStyle: ViewModifier {"
        )
        #expect(!style.contains("\"chevron.right\""))
        #expect(!style.contains(".labelStyle(.titleOnly)"))
        #expect(style.contains("TaptionPopupMenuActionLabelStyle(showsOwnIcon: roleSymbol == nil)"))
        #expect(style.contains("destructive ? \"trash\""))
        #expect(style.contains("TaptionButtonFamily.listRowAction.metrics.horizontalPadding"))
        #expect(!style.contains(".padding(.horizontal, TaptionPopupMetrics.rowSpacing)"))
    }

    @Test func commandRowInsetIsTheTwelvePointListRowTokenAndNavigationAddsAChevron() throws {
        #expect(TaptionButtonFamily.listRowAction.metrics.horizontalPadding == 12)
        let metrics = try Self.sourceText("Taption/UI/Common/TaptionControlMetrics.swift")
        let row = try Self.sourceSlice(
            in: metrics,
            from: "struct TaptionPopupCommandRow: View {",
            to: "private var foregroundColor: Color {"
        )
        #expect(row.contains("TaptionButtonFamily.listRowAction.metrics.horizontalPadding"))
        #expect(!row.contains(".padding(.horizontal, TaptionPopupMetrics.rowSpacing)"))
        #expect(row.contains("opensDestinationHint"))
        #expect(row.contains("Image(systemName: \"chevron.right\")"))
        // An action row's own icon is still drawn from systemImage.
        #expect(row.contains("Image(systemName: systemImage)"))

        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        for actionID in ["subtitleExport", "projectExport", "exit", "settings", "help"] {
            let slice = try Self.sourceSlice(
                in: shared,
                from: "case .\(actionID):\n            commandRow(",
                to: "action:"
            )
            #expect(slice.contains("opensDestination: true"), "\(actionID)")
        }
        for actionID in ["save", "openVideo", "projectOpen", "projectImport"] {
            let slice = try Self.sourceSlice(
                in: shared,
                from: "case .\(actionID):\n            commandRow(",
                to: "action:"
            )
            #expect(!slice.contains("opensDestination: true"), "\(actionID)")
        }
    }

    // MARK: - B2 Settings safety and hierarchy

    @Test func settingsHeaderCarriesA44PointCloseThatUsesTheScrimDismissPath() throws {
        let main = try Self.sourceText("Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift")
        #expect(main.contains("onDismiss: requestDismiss"))
        let header = try Self.sourceSlice(in: main, from: "    var header: some View {", to: "    var footer: some View {")
        #expect(header.contains("Button(action: requestDismiss)"))
        #expect(header.contains("button.settings.close"))
        #expect(header.contains("TaptionControlMetrics.minimumTouchTargetHeight"))
        let helpers = try Self.sourceSlice(in: main, from: "    var hasUnsavedSettingsChanges: Bool {", to: "    func cancelAndDismiss() {")
        #expect(helpers.contains("isSaveConfirmationPresented = true"))
        #expect(helpers.contains("onDismiss()"))
        #expect(EditorSettingsPopupView.Metrics.detailButtonHitSize == 44)
        #expect(EditorSettingsPopupView.Metrics.detailButtonHitInset * 2 + EditorSettingsPopupView.Metrics.detailButtonSize == 44)
        #expect(main.contains("label.settings.save_state"))
        #expect(main.contains("uxd.c1.settings.save_hint"))
    }

    @Test func settingsPanelKeepsItsChromeInsideThePanelWidth() throws {
        let main = try Self.sourceText("Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift")
        #expect(main.contains("width: popupLayout.panelSize.width - popupLayout.panelInset * 2,"))
    }

    @Test func factoryResetAsksBeforeResettingInsideTheSettingsView() throws {
        let main = try Self.sourceText("Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift")
        let release = try Self.sourceText("Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift")
        let button = try Self.sourceSlice(
            in: release,
            from: "isFactoryResetConfirmationPresented = true",
            to: "button.settings.factory_reset\")"
        )
        #expect(!button.contains("onFactoryReset()"))
        #expect(main.contains("isPresented: $isFactoryResetConfirmationPresented"))
        let confirm = try Self.sourceSlice(
            in: main,
            from: "isPresented: $isFactoryResetConfirmationPresented",
            to: ".taptionTextPromptMenu("
        )
        #expect(confirm.contains("role: .destructive"))
        #expect(confirm.contains("performFactoryReset()"))
        #expect(confirm.contains("role: .cancel"))
        #expect(confirm.contains("uxd.c1.settings.factory_reset_message"))
        #expect(main.contains("func performFactoryReset() {\n        onFactoryReset()"))
    }

    @Test func settingsHierarchyAndSpacingFollowTheTypeScaleAndFourPointGrid() throws {
        let components = try Self.sourceText("Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift")
        let label = try Self.sourceSlice(in: components, from: "struct SettingsPopupSectionLabel: View {", to: "private struct SettingsPopupValueChrome")
        // UXD015H B0 replaced the borrowed 16 pt menu-bar size with the dedicated
        // section-title token (same 16 pt, one step above the 14 pt row titles).
        #expect(label.contains("TaptionTypographyMetrics.sectionTitleFontSize"))
        #expect(!label.contains("titleFontSize"))
        #expect(TaptionTypographyMetrics.sectionTitleFontSize > EditorSettingsPopupView.Metrics.titleFontSize)
        #expect(components.contains(".padding(TaptionDesignMetrics.standardSpacing)"))
        #expect(components.contains(".padding(.horizontal, TaptionPopupMetrics.contentPadding)"))
        #expect(!components.contains(".padding(.horizontal, 28)"))
        #expect(EditorSettingsPopupView.Metrics.footerButtonHeight == 36)

        let release = try Self.sourceText("Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift")
        for offGrid in ["spacing: 5)", "spacing: 7)", "spacing: 10)"] {
            #expect(!release.contains(offGrid), "\(offGrid)")
        }
        let storage = try Self.sourceSlice(in: release, from: "    var temporaryStorageRow: some View {", to: "    var modelStorageUsageDisplayText: String {")
        #expect(storage.contains("storageActionButton("))
        #expect(!storage.contains(".frame(height: Metrics.footerButtonHeight)"))
        #expect(storage.contains(".multilineTextAlignment(.trailing)"))
        let button = try Self.sourceSlice(in: release, from: "    private func storageActionButton(", to: "    var temporaryStorageRow: some View {")
        #expect(button.contains(".fixedSize(horizontal: false, vertical: true)"))
        #expect(button.contains(".frame(minHeight: Metrics.footerButtonHeight)"))
    }

    // MARK: - Localization source

    @Test func uxdC1CatalogAuthorsEnglishAndKoreanForEveryKeyWithParity() throws {
        let entries = try Self.catalogEntries()
        #expect(!entries.isEmpty)
        var seen = Set<String>()
        for entry in entries {
            let key = try #require(entry["key"] as? String)
            #expect(key.hasPrefix("uxd.c1."))
            #expect(seen.insert(key).inserted)
            let eng = try #require(entry["eng"] as? String)
            let kor = try #require(entry["kor"] as? String)
            #expect(!eng.isEmpty && eng != "N/A")
            #expect(!kor.isEmpty && kor != "N/A")
            #expect(Self.placeholders(in: eng) == Self.placeholders(in: kor))
            #expect(entry["source"] as? String == eng)
            for other in ["jpn", "spa", "fra", "deu", "por", "hin", "zho"] {
                #expect(entry[other] as? String == "N/A")
            }
        }
    }

    @Test func uxdC1KeysResolveToTheAuthoredEnglishAndKoreanAtRuntime() throws {
        let korean = AppUILocalization(language: .korean)
        let english = AppUILocalization.english
        for entry in try Self.catalogEntries() {
            let key = try #require(entry["key"] as? String)
            let eng = try #require(entry["eng"] as? String)
            let kor = try #require(entry["kor"] as? String)
            #expect(english.text(key: key, source: eng) == eng, "\(key) eng")
            #expect(korean.text(key: key, source: eng) == kor, "\(key) kor")
        }
        #expect(
            BottomMenuNavigationHint.text(title: "프로젝트", localization: korean) == "프로젝트 열기"
        )
    }

    @Test func everyUxdC1KeyUsedInSwiftHasACatalogEntry() throws {
        let known = Set(try Self.catalogEntries().compactMap { $0["key"] as? String })
        let root = Self.iosRoot.appendingPathComponent("Taption")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        let pattern = try NSRegularExpression(pattern: "\"(uxd\\.c1\\.[A-Za-z0-9_.]+)\"")
        var used = Set<String>()
        while let url = files?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let text = try String(contentsOf: url, encoding: .utf8)
            let range = NSRange(text.startIndex..., in: text)
            for match in pattern.matches(in: text, range: range) {
                if let r = Range(match.range(at: 1), in: text) { used.insert(String(text[r])) }
            }
        }
        #expect(!used.isEmpty)
        #expect(used.subtracting(known).isEmpty)
    }

    // MARK: - Helpers

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func catalogEntries() throws -> [[String: Any]] {
        let url = iosRoot
            .deletingLastPathComponent()
            .appendingPathComponent("Language/screens/uxd_c1.json")
        let data = try Data(contentsOf: url)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try #require(object["entries"] as? [[String: Any]])
    }

    private static func placeholders(in text: String) -> [String] {
        let pattern = try? NSRegularExpression(pattern: "\\{[A-Za-z0-9_]+\\}")
        let range = NSRange(text.startIndex..., in: text)
        return (pattern?.matches(in: text, range: range) ?? [])
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    private static func sourceText(_ path: String) throws -> String {
        try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private static func sourceSlice(
        in source: String,
        from start: String,
        to end: String
    ) throws -> String {
        let startRange = try #require(source.range(of: start))
        let endRange = try #require(
            source.range(of: end, range: startRange.upperBound..<source.endIndex)
        )
        return String(source[startRange.lowerBound..<endRange.lowerBound])
    }
}
