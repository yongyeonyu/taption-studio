import SwiftUI
import Testing
@testable import Taption

struct ScissorsTintPolicyTests {
    @Test func subtitleTargetIsBlueAndClipTargetIsYellow() {
        #expect(ScissorsTintPolicy.tint(for: .subtitle) == .subtitleBlue)
        #expect(ScissorsTintPolicy.tint(for: .clip) == .clipYellow)
    }

    @Test func cutButtonTintRolesMapToTheSameBuckets() {
        #expect(ScissorsTintPolicy.tint(for: .subtitleCut) == .subtitleBlue)
        #expect(ScissorsTintPolicy.tint(for: .clipCut) == .clipYellow)
        #expect(ScissorsTintPolicy.tint(for: .neutral) == nil)
    }

    @Test @MainActor func resolvedColorsFollowTheEditorConvention() {
        let theme = EditorAccentThemeRuntime.currentTheme
        #expect(ScissorsTintPolicy.color(for: .subtitle) == theme.subtitleCutTint)
        // Clip emphasis follows the active theme's canonical selection role.
        #expect(ScissorsTintPolicy.color(for: .clip) == NLEClipStripVisualStyle.selectedClipBoxStroke)
        #expect(ScissorsTintPolicy.color(for: .clip) == theme.clipEmphasis)
    }
}
