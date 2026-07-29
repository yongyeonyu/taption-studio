import Foundation
import Testing
@testable import Taption

/// Footer relabel repair (07-30, build 668 sweep). At build 345 the owner note
/// "Save→오른쪽으로 이동" was implemented as a RENAME, so the save button
/// shipped labeled "Move Right" and the load button shipped labeled "Save as
/// Default" while calling `onLoadUserDefault`. This suite pins the repaired
/// contract — each footer button's label key sits in the same Button call as
/// the callback it describes — so a future relabel that decouples label from
/// action fails here instead of shipping.
struct SubtitleStyleFooterButtonContractTests {
    /// Label key ↔ callback pairs, one per footer button. Each triple is
    /// (localization key, string source constant, action fragment) and all
    /// three must appear inside the SAME Button expression.
    @Test func footerButtonLabelsMatchTheirCallbacks() throws {
        let footer = try footerSource()
        let contracts: [(key: String, source: String, action: String)] = [
            (
                "subtitle_style.load_defaults",
                "AppUIStrings.subtitleStyleResetTitle",
                "draft = SubtitleStyleSettings.desktopDefault.normalized"
            ),
            (
                "subtitle_style.load_saved_default",
                "AppUIStrings.subtitleStyleLoadUserDefaultTitle",
                "draft = onLoadUserDefault().normalized"
            ),
            (
                "subtitle_style.save",
                "AppUIStrings.subtitleStyleSaveTitle",
                "onSaveUserDefault(draft.normalized)"
            )
        ]
        for contract in contracts {
            let button = try #require(
                buttonExpression(containingKey: contract.key, in: footer),
                "footer has no Button labeled by key \(contract.key)"
            )
            #expect(
                button.contains(contract.source),
                "\(contract.key) must fall back to \(contract.source)"
            )
            #expect(
                button.contains(contract.action),
                "\(contract.key) label sits on a Button whose action is not \(contract.action)"
            )
        }
    }

    /// The mislabeled 345 wiring must not come back: no "Move Right" key and
    /// no "save_as_default" key anywhere in the panel source.
    @Test func theMislabeled345KeysAreGone() throws {
        let source = try sourceFile("Taption/UI/Release/SubtitleStylePanelView.swift")
        #expect(!source.contains("subtitle_style.move_right"))
        #expect(!source.contains("subtitle_style.save_as_default"))
    }

    /// The string constants themselves state the actions: the load button's
    /// title is a LOAD phrase, the save button's title is "Save".
    @Test func footerTitleConstantsDescribeTheActions() {
        #expect(AppUIStrings.subtitleStyleLoadUserDefaultTitle == "Load Saved Default")
        #expect(AppUIStrings.subtitleStyleSaveTitle == "Save")
        #expect(AppUIStrings.subtitleStyleResetTitle == "Load Defaults")
    }

    /// The 345 note's actual intent: the save button is pinned to the footer's
    /// trailing edge — the Spacer comes after the load button and before the
    /// save button.
    @Test func saveButtonSitsAfterTheSpacerOnTheTrailingEdge() throws {
        let footer = try footerSource()
        let loadIndex = try #require(
            footer.range(of: "subtitle_style.load_saved_default")?.lowerBound
        )
        let spacerIndex = try #require(footer.range(of: "Spacer()")?.lowerBound)
        let saveIndex = try #require(
            footer.range(of: "subtitle_style.save\"")?.lowerBound
        )
        #expect(loadIndex < spacerIndex)
        #expect(spacerIndex < saveIndex)
    }

    /// Korean catalog carries the repaired labels and no longer maps the save
    /// button to the canvas "Move Right" string.
    @Test func koreanCatalogCarriesTheRepairedFooterLabels() throws {
        let strings = try repoFile("ios/Taption/Resources/ko.lproj/Localizable.strings")
        #expect(strings.contains("\"subtitle_style.save\" = \"저장\";"))
        #expect(strings.contains("\"subtitle_style.load_saved_default\" = \"저장된 기본값 불러오기\";"))
        #expect(!strings.contains("subtitle_style.move_right"))
        #expect(!strings.contains("subtitle_style.save_as_default"))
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

    /// The single `Button(uiText(key: ...` expression that carries `key`,
    /// spanning from its `Button(` to the next `Button(`/end — enough to know
    /// which action closure the label is attached to.
    private func buttonExpression(containingKey key: String, in footer: String) -> String? {
        guard let keyRange = footer.range(of: "\"\(key)\"") else { return nil }
        guard let buttonStart = footer.range(
            of: "Button(",
            options: .backwards,
            range: footer.startIndex..<keyRange.lowerBound
        ) else { return nil }
        let rest = footer[buttonStart.lowerBound...].dropFirst("Button(".count)
        let nextButton = rest.range(of: "Button(")
        return String(footer[buttonStart.lowerBound..<(nextButton?.lowerBound ?? footer.endIndex)])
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

    private func repoFile(_ relativePath: String) throws -> String {
        try String(
            contentsOf: repositoryIOSRoot()
                .deletingLastPathComponent()
                .appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
