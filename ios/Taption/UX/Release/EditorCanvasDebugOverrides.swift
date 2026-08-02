import Foundation

nonisolated struct EditorCanvasDebugOverrides: Equatable, Sendable {
    let forceKeyboardLayout: Bool
    let forceTimelineInlineEdit: Bool
    let forceSubtitleEditorInlineEdit: Bool
    let forceVoiceInputLiveVADPanel: Bool
    let forceSubtitleSplitPopup: Bool
    let forceSilencePlayheadAddPopup: Bool
    let forceSubtitleMergePopup: Bool
    let forceNLEMulticlipFixture: Bool
    let forceNLEClipMergePopup: Bool
    let forceSegmentLongPressMergePopup: Bool
    let forceSegmentSelectionPopup: Bool
    let forceSubtitleStylePopup: Bool
    let forceEditorSettingsPopup: Bool
    let forceVoiceInputPanel: Bool
    let forceVoiceInputSpeechPanel: Bool
    let forceVideoFrameJumpPopup: Bool
    let forceVideoInfoPopup: Bool
    let forcePlayheadMovementLock: Bool
    /// ui358 XCUI fixture support (test-only). The simulator reports a coalesced
    /// `GCKeyboard` — and physical `UIPress` fallbacks fire — even with the
    /// hardware keyboard preference OFF, which promotes the editor to
    /// hardware-keyboard mode and suppresses the software keyboard the two
    /// edit-mode keyboard contracts must drive. When this flag is set, hardware
    /// keyboard promotion is ignored so the on-screen software keyboard
    /// materializes. Production/default behavior is unchanged (flag unset).
    let forceSoftwareKeyboardConnectionContract: Bool
    let forcedKeyboardNavigationOverlayMode: KeyboardNavigationOverlayMode?
    let forcedEditorLayoutPreference: EditorWidgetLayoutPreference?

    static let current = EditorCanvasDebugOverrides(
        environment: ProcessInfo.processInfo.environment
    )

    init(environment: [String: String]) {
        forceKeyboardLayout = Self.boolFlag("AISS_FORCE_KEYBOARD_LAYOUT", in: environment)
        forceTimelineInlineEdit = Self.boolFlag("AISS_FORCE_TIMELINE_INLINE_EDIT", in: environment)
        forceSubtitleEditorInlineEdit = Self.boolFlag("AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT", in: environment)
        forceVoiceInputLiveVADPanel = Self.boolFlag("AISS_FORCE_VOICE_LIVE_VAD_PANEL", in: environment)
        forceSubtitleSplitPopup = Self.boolFlag("AISS_FORCE_SUBTITLE_SPLIT_POPUP", in: environment)
        forceSilencePlayheadAddPopup = Self.boolFlag("AISS_FORCE_SILENCE_PLAYHEAD_ADD_POPUP", in: environment)
        forceSubtitleMergePopup = Self.boolFlag("AISS_FORCE_SUBTITLE_MERGE_POPUP", in: environment)
        forceNLEMulticlipFixture = Self.boolFlag("AISS_FORCE_NLE_MULTICLIP_FIXTURE", in: environment)
        forceNLEClipMergePopup = Self.boolFlag("AISS_FORCE_NLE_CLIP_MERGE_POPUP", in: environment)
        forceSegmentLongPressMergePopup = Self.boolFlag("AISS_FORCE_SEGMENT_LONG_PRESS_MERGE_POPUP", in: environment)
        forceSegmentSelectionPopup = Self.boolFlag("AISS_FORCE_SEGMENT_SELECTION_POPUP", in: environment)
        forceSubtitleStylePopup = Self.boolFlag("AISS_FORCE_SUBTITLE_STYLE_POPUP", in: environment)
        forceEditorSettingsPopup = Self.boolFlag("AISS_FORCE_EDITOR_SETTINGS_POPUP", in: environment)
        forceVoiceInputPanel = Self.boolFlag("AISS_FORCE_VOICE_INPUT_PANEL", in: environment)
        forceVoiceInputSpeechPanel = Self.boolFlag("AISS_FORCE_VOICE_SPEECH_PANEL", in: environment)
        forceVideoFrameJumpPopup = Self.boolFlag("AISS_FORCE_VIDEO_FRAME_JUMP_POPUP", in: environment)
        forceVideoInfoPopup = Self.boolFlag("AISS_FORCE_VIDEO_INFO_POPUP", in: environment)
        forcePlayheadMovementLock = Self.boolFlag("AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK", in: environment)
        forceSoftwareKeyboardConnectionContract = Self.boolFlag(
            "AISS_FORCE_SOFTWARE_KEYBOARD_CONNECTION_CONTRACT",
            in: environment
        )
        forcedKeyboardNavigationOverlayMode = KeyboardNavigationOverlayMode(
            forcedEnvironmentValue: environment["AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE"]
        )
        forcedEditorLayoutPreference = Self.layoutPreference(
            json: environment["AISS_FORCE_EDITOR_LAYOUT_PREFERENCE_JSON"]
        )
    }

    /// Resolves whether editor input routing should suppress the software
    /// keyboard. A GameController connection alone is intentionally not an
    /// input here: pointer-only accessories may be registered as
    /// `GCKeyboard` on iPadOS. Only observed keyboard activity can promote
    /// this routing state.
    nonisolated static func resolvedHardwareKeyboardConnection(
        observedKeyboardActivity: Bool,
        forcesSoftwareKeyboardConnectionContract: Bool
    ) -> Bool {
        forcesSoftwareKeyboardConnectionContract ? false : observedKeyboardActivity
    }

    private static func boolFlag(_ key: String, in environment: [String: String]) -> Bool {
        environment[key] == "1"
    }

    private static func layoutPreference(json: String?) -> EditorWidgetLayoutPreference? {
        guard let json,
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(EditorWidgetLayoutPreference.self, from: data) else {
            return nil
        }
        return decoded
    }
}
