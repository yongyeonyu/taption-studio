import Foundation
import Testing

@Suite("Menu style consistency")
struct MenuStyleConsistencyTests {
    @Test func noiseFilterUsesSharedPopupCardsAndFooterActions() throws {
        let source = try sourceText(
            "ios/Taption/UI/Release/Features/AudioEnhancement/AudioEnhancementView.swift"
        )

        // Four shared cards render: the description card, one card per engine
        // and the details card. The two engine cards come from `engineCard`,
        // which holds the only `SettingsPopupCard` literal for them, so the
        // literal count is three and the mount sites have to be checked too.
        #expect(source.components(separatedBy: "SettingsPopupCard {").count - 1 == 3)
        #expect(source.contains("engineCard(.webRTCAudioProcessing"))
        #expect(source.contains("engineCard(.taptionClearVoice"))
        #expect(source.contains("SettingsPopupFooterActionButton("))
        // Levels are shared sliders (1...10, default 5). The Original/Filtered
        // preview picker was replaced by the Apply voice filter toggle
        // (e3f43931a), so no segmented control remains in this tab.
        #expect(source.components(separatedBy: "SettingsPopupSegmentedControl(").count - 1 == 0)
        // `levelSlider` takes the 1...10 range from its callers; the system
        // Slider itself (class-3 exception, structure unchanged) is pinned here.
        #expect(source.contains("Slider(value: value, in: range, step: 1)"))
        #expect(source.contains("range: 1...10"))
        #expect(source.components(separatedBy: ".accessibilityElement(children: .contain)").count - 1 >= 2)
        #expect(source.contains(#"slider.audio_enhancement.\(identifier)"#))
        // No manual Run affordance: VAD starts the enabled pipeline, so while
        // the filters run the only footer action is the shared cancel button.
        #expect(source.contains("button.audio_enhancement.cancel"))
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
            "ios/Taption/UI/Release/Features/SubtitleLearning/SubtitleLearningView.swift",
            "ios/Taption/UI/Release/Features/SubtitleLearning/SubtitleLearningHostView.swift",
            "ios/Taption/UI/Release/Features/SubtitleLearning/WordCorrectionNoteEditorView.swift"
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
