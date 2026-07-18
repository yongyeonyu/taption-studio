import Testing
@testable import Taption

struct EditorCanvasDebugOverridesTests {
    @Test func parsesBooleanFlagsAndForcedKeyboardMode() {
        let overrides = EditorCanvasDebugOverrides(
            environment: [
                "AISS_FORCE_KEYBOARD_LAYOUT": "1",
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_NLE_MULTICLIP_FIXTURE": "1",
                "AISS_FORCE_NLE_CLIP_MERGE_POPUP": "1",
                "AISS_FORCE_VOICE_INPUT_PANEL": "1",
                "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline"
            ]
        )

        #expect(overrides.forceKeyboardLayout)
        #expect(overrides.forceTimelineInlineEdit)
        #expect(overrides.forceNLEMulticlipFixture)
        #expect(overrides.forceNLEClipMergePopup)
        #expect(overrides.forceVoiceInputPanel)
        #expect(overrides.forcePlayheadMovementLock)
        #expect(overrides.forcedKeyboardNavigationOverlayMode == .timeline)
    }

    @Test func parsesForcedSoftwareKeyboardConnectionContractFlag() {
        let forced = EditorCanvasDebugOverrides(
            environment: ["AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT": "1"]
        )
        #expect(forced.forceSoftwareKeyboardConnectionContract)

        let unset = EditorCanvasDebugOverrides(environment: [:])
        #expect(!unset.forceSoftwareKeyboardConnectionContract)
    }

    @Test func forcedSoftwareKeyboardContractReportsNoHardwareKeyboard() {
        // Default: the coalesced GCKeyboard signal passes through unchanged.
        #expect(
            EditorCanvasDebugOverrides.resolvedHardwareKeyboardConnection(
                coalescedHardwareKeyboardPresent: true,
                forcesSoftwareKeyboardConnectionContract: false
            )
        )
        #expect(
            !EditorCanvasDebugOverrides.resolvedHardwareKeyboardConnection(
                coalescedHardwareKeyboardPresent: false,
                forcesSoftwareKeyboardConnectionContract: false
            )
        )
        // Forced fixture: hardware keyboard promotion is ignored even when the
        // simulator reports a coalesced GCKeyboard.
        #expect(
            !EditorCanvasDebugOverrides.resolvedHardwareKeyboardConnection(
                coalescedHardwareKeyboardPresent: true,
                forcesSoftwareKeyboardConnectionContract: true
            )
        )
    }

    @Test func decodesForcedEditorLayoutPreferenceFromJSON() {
        let overrides = EditorCanvasDebugOverrides(
            environment: [
                "AISS_FORCE_EDITOR_LAYOUT_PREFERENCE_JSON":
                    #"{"subtitleWidthFraction":0.42,"topHeightFraction":0.58}"#
            ]
        )

        #expect(
            overrides.forcedEditorLayoutPreference
                == EditorWidgetLayoutPreference(
                    subtitleWidthFraction: 0.42,
                    topHeightFraction: 0.58
                )
        )
    }

    @Test func ignoresInvalidDebugOverrideValues() {
        let overrides = EditorCanvasDebugOverrides(
            environment: [
                "AISS_FORCE_VIDEO_INFO_POPUP": "0",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "weird",
                "AISS_FORCE_EDITOR_LAYOUT_PREFERENCE_JSON": "{"
            ]
        )

        #expect(!overrides.forceVideoInfoPopup)
        #expect(overrides.forcedKeyboardNavigationOverlayMode == nil)
        #expect(overrides.forcedEditorLayoutPreference == nil)
    }
}
