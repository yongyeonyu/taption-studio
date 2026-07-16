import Foundation

/// Centralized configuration for debug/force flags used throughout the UI.
/// Reads the process environment once and exposes typed properties.
struct KeyboardConfig {
    static let shared = KeyboardConfig()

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
    let forcedEditorSettingsCategoryRawValue: String?
    let forceVideoAnalysisPopup: Bool
    let forceVoiceInputPanel: Bool
    let forceVoiceInputSpeechPanel: Bool
    let forceVideoFrameJumpPopup: Bool
    let forceVideoInfoPopup: Bool
    let forcePlayheadMovementLock: Bool
    let forceSyntheticTimelineSameSegmentBlur: Bool
    let forcedKeyboardNavigationOverlayMode: KeyboardNavigationOverlayMode?
    let forcedEditorLayoutPreference: EditorWidgetLayoutPreference?

    private init() {
        let env = ProcessInfo.processInfo.environment
        self.forceKeyboardLayout = KeyboardConfig.boolFlag("AISS_FORCE_KEYBOARD_LAYOUT", in: env)
        self.forceTimelineInlineEdit = KeyboardConfig.boolFlag("AISS_FORCE_TIMELINE_INLINE_EDIT", in: env)
        self.forceSubtitleEditorInlineEdit = KeyboardConfig.boolFlag("AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT", in: env)
        self.forceVoiceInputLiveVADPanel = KeyboardConfig.boolFlag("AISS_FORCE_VOICE_LIVE_VAD_PANEL", in: env)
        self.forceSubtitleSplitPopup = KeyboardConfig.boolFlag("AISS_FORCE_SUBTITLE_SPLIT_POPUP", in: env)
        self.forceSilencePlayheadAddPopup = KeyboardConfig.boolFlag("AISS_FORCE_SILENCE_PLAYHEAD_ADD_POPUP", in: env)
        self.forceSubtitleMergePopup = KeyboardConfig.boolFlag("AISS_FORCE_SUBTITLE_MERGE_POPUP", in: env)
        self.forceNLEMulticlipFixture = KeyboardConfig.boolFlag("AISS_FORCE_NLE_MULTICLIP_FIXTURE", in: env)
        self.forceNLEClipMergePopup = KeyboardConfig.boolFlag("AISS_FORCE_NLE_CLIP_MERGE_POPUP", in: env)
        self.forceSegmentLongPressMergePopup = KeyboardConfig.boolFlag("AISS_FORCE_SEGMENT_LONG_PRESS_MERGE_POPUP", in: env)
        self.forceSegmentSelectionPopup = KeyboardConfig.boolFlag("AISS_FORCE_SEGMENT_SELECTION_POPUP", in: env)
        self.forceSubtitleStylePopup = KeyboardConfig.boolFlag("AISS_FORCE_SUBTITLE_STYLE_POPUP", in: env)
        self.forceEditorSettingsPopup = KeyboardConfig.boolFlag("AISS_FORCE_EDITOR_SETTINGS_POPUP", in: env)
        self.forcedEditorSettingsCategoryRawValue = env["AISS_FORCE_EDITOR_SETTINGS_CATEGORY"]?.lowercased()
        self.forceVideoAnalysisPopup = KeyboardConfig.boolFlag("AISS_FORCE_VIDEO_ANALYSIS_POPUP", in: env)
        self.forceVoiceInputPanel = KeyboardConfig.boolFlag("AISS_FORCE_VOICE_INPUT_PANEL", in: env)
        self.forceVoiceInputSpeechPanel = KeyboardConfig.boolFlag("AISS_FORCE_VOICE_SPEECH_PANEL", in: env)
        self.forceVideoFrameJumpPopup = KeyboardConfig.boolFlag("AISS_FORCE_VIDEO_FRAME_JUMP_POPUP", in: env)
        self.forceVideoInfoPopup = KeyboardConfig.boolFlag("AISS_FORCE_VIDEO_INFO_POPUP", in: env)
        self.forcePlayheadMovementLock = KeyboardConfig.boolFlag("AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK", in: env)
        self.forceSyntheticTimelineSameSegmentBlur = KeyboardConfig.boolFlag("AISS_FORCE_SYNTHETIC_TIMELINE_SAME_SEGMENT_BLUR", in: env)
        self.forcedKeyboardNavigationOverlayMode = KeyboardNavigationOverlayMode(forcedEnvironmentValue: env["AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE"])
        self.forcedEditorLayoutPreference = KeyboardConfig.layoutPreference(json: env["AISS_FORCE_EDITOR_LAYOUT_PREFERENCE_JSON"])
    }

    private static func boolFlag(_ key: String, in environment: [String: String]) -> Bool {
        environment[key] == "1"
    }

    private static func layoutPreference(json: String?) -> EditorWidgetLayoutPreference? {
        guard let json,
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(EditorWidgetLayoutPreference.self, from: data) else { return nil }
        return decoded
    }
}
