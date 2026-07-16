import Testing
@testable import Taption

struct EditorWidgetHostInteractionFencePolicyTests {
    @Test func flagDefaultsToOffAndRejectsUnknownSpellings() {
        #expect(EditorWidgetHostInteractionFencePolicy.defaultIsEnabled == false)
        #expect(EditorWidgetHostInteractionFencePolicy.isEnabled(rawValue: "unexpected") == false)
        #expect(EditorWidgetHostInteractionFencePolicy.isEnabled(rawValue: "") == false)
    }

    @Test func flagParsesEnableAndDisableSpellings() {
        for rawValue in ["1", "true", "YES", "On"] {
            #expect(EditorWidgetHostInteractionFencePolicy.isEnabled(rawValue: rawValue))
        }
        for rawValue in ["0", "false", "NO", "Off"] {
            #expect(!EditorWidgetHostInteractionFencePolicy.isEnabled(rawValue: rawValue))
        }
    }

    @Test func timelineSurfacesKeepTheFullInteractionFence() {
        #expect(EditorWidgetHostInteractionFencePolicy.fence(for: .waveform) == .interactionReader)
        #expect(EditorWidgetHostInteractionFencePolicy.fence(for: .subtitleSegments) == .interactionReader)
    }

    @Test func subtitleEditorDistillsTheEditingGateOnly() {
        #expect(EditorWidgetHostInteractionFencePolicy.fence(for: .subtitleEditor) == .editingGateReader)
    }

    @Test func nonConsumingWidgetsLeaveTheFence() {
        let none = EditorWidgetHostInteractionFencePolicy.Fence.none
        #expect(EditorWidgetHostInteractionFencePolicy.fence(for: .videoPlayer) == none)
        #expect(EditorWidgetHostInteractionFencePolicy.fence(for: .bottomMenu) == none)
        #expect(EditorWidgetHostInteractionFencePolicy.fence(for: .keyboardEditBar) == none)
    }

    @Test func editingGateDependencyTracksDurationAndDetailWindow() {
        let baseline = TimelineEditingGateDependencyKey(
            totalDuration: 1_800,
            detailWindowDuration: 8
        )

        #expect(
            baseline != TimelineEditingGateDependencyKey(
                totalDuration: 600,
                detailWindowDuration: 8
            )
        )
        #expect(
            baseline != TimelineEditingGateDependencyKey(
                totalDuration: 1_800,
                detailWindowDuration: 12
            )
        )
    }
}
