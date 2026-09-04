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
        #expect(source.components(separatedBy: "SettingsPopupSegmentedControl(").count - 1 == 3)
        #expect(source.components(separatedBy: ".accessibilityElement(children: .contain)").count - 1 >= 3)
        #expect(source.contains(#"slider.audio_enhancement.\(identifier)"#))
        #expect(source.contains("button.audio_enhancement.run"))
        #expect(source.contains("palette.accentPrimary"))
        #expect(!source.contains(".pickerStyle(.segmented)"))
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

        for path in [
            "ios/Taption/UI/Release/Features/AISettings/AISettingsProviderModelActionsView.swift",
            "ios/Taption/UI/Release/SubtitleLearning/SubtitleLearningView.swift",
            "ios/Taption/UI/Release/SubtitleLearning/SubtitleLearningHostView.swift",
            "ios/Taption/UI/Release/SubtitleLearning/WordCorrectionNoteEditorView.swift"
        ] {
            let tabSource = try sourceText(path)
            #expect(tabSource.contains("editorInterfaceSettings.palette"))
            #expect(tabSource.contains("TaptionTypographyMetrics"))
            #expect(!tabSource.contains(".font(.caption)"))
            #expect(!tabSource.contains(".font(.caption2)"))
        }
    }

    @Test func settingsControlsResolveSharedPackagedMetricsAndThemePalette() throws {
        let metrics = try sourceText("ios/Taption/UI/Common/TaptionControlMetrics.swift")
        let components = try sourceText(
            "ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift"
        )
        let popup = try sourceText(
            "ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
        )
        let viewport = try sourceText("ios/Taption/UX/Common/PopupViewportPolicy.swift")

        #expect(metrics.contains("TaptionDesignTokens.components.settings"))
        #expect(components.contains("struct SettingsPopupDropdownLabel"))
        #expect(components.contains("editorInterfaceSettings.palette.badgeBackground"))
        #expect(components.contains("editorInterfaceSettings.palette.primaryText"))
        #expect(popup.contains("TaptionDesignTokens.components.settings"))
        #expect(viewport.contains("TaptionDesignTokenCatalog.bundled.components.settings.popup"))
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
