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
        #expect(ScissorsTintPolicy.color(for: .subtitle) == Color.blue)
        // Clip yellow is the canonical clip-selection stroke color.
        #expect(ScissorsTintPolicy.color(for: .clip) == NLEClipStripVisualStyle.selectedClipBoxStroke)
        #expect(ScissorsTintPolicy.color(for: .clip) == Color.yellow)
    }
}
