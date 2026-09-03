import Foundation
import Testing

@Suite("Menu style consistency")
struct MenuStyleConsistencyTests {
    @Test func noiseFilterUsesSharedPopupCardsAndFooterActions() throws {
        let source = try sourceText(
            "ios/Taption/UI/Release/Features/AudioEnhancement/AudioEnhancementView.swift"
        )

        #expect(source.components(separatedBy: "SettingsPopupCard {").count - 1 == 4)
        #expect(source.contains("SettingsPopupFooterActionButton("))
        #expect(!source.contains(".buttonStyle(.borderedProminent)"))
        #expect(!source.contains("palette.panelBackgroundAlt"))
    }

    @Test func aiSettingsUsesSharedSettingsCardsAndSpacing() throws {
        let source = try sourceText(
            "ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+AISettings.swift"
        )

        #expect(source.components(separatedBy: "SettingsPopupCard {").count - 1 >= 2)
        #expect(source.contains("TaptionPopupMetrics.rowSpacing"))
        #expect(!source.contains(".padding(.horizontal, EditorSettingsPopupView.Metrics.panelPadding)"))
    }

    private func sourceText(_ relativePath: String) throws -> String {
        let testsDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let repositoryRoot = testsDirectory
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: repositoryRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
