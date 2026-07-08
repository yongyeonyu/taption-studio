# Project Structure Map

Last updated: 2026-06-12

This document defines the layout of the repository, key directories, layer rules, and structural split policies.

---

## 1. Directory Tree

```
taption/
├── AGENTS.md                   # Root-level bootstrap and operating rules for agents
├── README.md
├── ios/                        # iOS App Workspace (SwiftUI / Xcode)
│   ├── taption.xcodeproj
│   ├── Taption/                # App source root
│   │   ├── TaptionApp.swift
│   │   ├── ContentView.swift
│   │   ├── Core/
│   │   │   ├── Common/
│   │   │   │   ├── Export/         # SubtitleVideoExportRenderer, export geometry, progress
│   │   │   │   ├── Files/          # PairedFileResolver, CompanionFolderAccessStore
│   │   │   │   ├── Help/           # HelpContent, NotionPublicHelpLoader
│   │   │   │   ├── Monetization/   # AdMob, StoreKit, MonetizationManager, FeatureAccessResolver
│   │   │   │   ├── Privacy/        # PrivacyPermissionCopy
│   │   │   │   ├── Project/        # AISS project read/write, RecentProjectStore, AutosaveBackupStore
│   │   │   │   ├── SRT/            # SRTParser, SRTFormatter, SRTExport, SpeakerColorCodec, MetadataSidecar
│   │   │   │   └── Utilities/      # AppEnvironment, AppUILocalization, AppUIStrings, DeviceResourceManager,
│   │   │   │                       # TaptionOrientationPolicy, CustomFontLibrary, SpeakerAvatarLibrary,
│   │   │   │                       # EditorInterfaceSettingsStore, SubtitleStyleUserSettingsStore,
│   │   │   │                       # SubtitleTimeEditing, TimelineRenderPerformanceTuning
│   │   │   └── Release/
│   │   │       ├── Media/          # AudioWaveformExtractor, WaveformAsyncLoader, WaveformPeaks,
│   │   │       │                   # WaveformSpeechRegionAsyncLoader, WaveformLowResolutionCache,
│   │   │       │                   # AudioSessionManager, AudioSessionVolumeObserver,
│   │   │       │                   # AudioSpeechRegionExtractor, WaveformVADSensitivitySettings,
│   │   │       │                   # PhotoLibraryVideoPlaybackPipeline, PhotoLibraryVideoSavePipeline,
│   │   │       │                   # VideoFileMetadata, VideoPresentationState
│   │   │       ├── Speech/         # VoiceInputLiveVADCapture, VoiceInputWebRTCVAD,
│   │   │       │                   # VoiceInputEnergyVADGate, VoiceInputVADSegmentMapper,
│   │   │       │                   # VoiceSegmentSpeechInput, AppleSpeechAutoCaptionPlan
│   │   │       └── Subtitles/      # SubtitleLineDisplayPolicy, SubtitleTextPolicy
│   │   ├── UX/
│   │   │   ├── Common/
│   │   │   │   ├── PlaybackSync/   # PlaybackSubtitleSync, SubtitleListAutoHighlight, TimelinePlayerSync
│   │   │   │   ├── EditorChromePalette.swift
│   │   │   │   ├── EditorInterfaceSettings.swift  (+Environment)
│   │   │   │   ├── EditorTextScaleMetrics.swift
│   │   │   │   ├── EditorWidgetLayout.swift
│   │   │   │   ├── PlayheadVisualState.swift
│   │   │   │   ├── SpeakerPresentation.swift
│   │   │   │   ├── SubtitleSpeakerSavePromptState.swift
│   │   │   │   └── VoiceInputLocaleCatalog.swift
│   │   │   ├── Beta/
│   │   │   │   └── AdminGestureSequencePolicy.swift
│   │   │   └── Release/
│   │   │       ├── # Boundary / Drag
│   │   │       ├── SubtitleBoundaryAdjustment+Common.swift
│   │   │       ├── SubtitleBoundaryAdjustment+Paired.swift
│   │   │       ├── SubtitleBoundaryAdjustment+SelectionMove.swift
│   │   │       ├── SubtitleBoundaryAdjustment+SingleEdge.swift
│   │   │       ├── SubtitleBoundaryDragging.swift
│   │   │       ├── SubtitleBoundaryHandleVisualPolicy.swift
│   │   │       ├── SubtitleBoundarySnapping.swift
│   │   │       ├── SubtitleDragFrameSmoothing.swift
│   │   │       ├── SubtitleSegmentDragPreviewPolicy.swift
│   │   │       ├── SubtitleSegmentLongPressMergeGesturePolicy.swift
│   │   │       ├── SubtitleSegmentMergeProposal.swift
│   │   │       ├── # Editor State
│   │   │       ├── SubtitleEditHistory.swift
│   │   │       ├── SubtitleEditHistoryFocusResolver.swift
│   │   │       ├── SubtitleEditorPanelLayoutMetrics.swift
│   │   │       ├── SubtitleEditorRowColorPolicy.swift
│   │   │       ├── SubtitleEditorScrollFollowPolicy.swift
│   │   │       ├── SubtitleEditorTapGesturePolicy.swift
│   │   │       ├── SubtitleSegmentEditingPresentationPolicy.swift
│   │   │       ├── SubtitleSegmentSelectionActionState.swift
│   │   │       ├── SubtitleUnsavedChangeState.swift
│   │   │       ├── # Slice / Split
│   │   │       ├── SubtitleSegmentSliceGesture.swift
│   │   │       ├── SubtitleSegmentSplitPreview.swift
│   │   │       ├── SubtitleSplitDraftState.swift
│   │   │       ├── SubtitleTextSlice.swift
│   │   │       ├── # Timeline / Viewport
│   │   │       ├── SubtitleTimelineRows.swift
│   │   │       ├── SubtitleTimelineNavigationFocus.swift
│   │   │       ├── TimelineRulerTickPolicy.swift
│   │   │       ├── TimelineScrubSeekCoalescer.swift
│   │   │       ├── TimelineSubtitleSegmentTouchSelectionPolicy.swift
│   │   │       ├── TimelineTrackpadCompletionPolicy.swift
│   │   │       ├── TimelineTrackpadDotPattern.swift
│   │   │       ├── TimelineTrackpadEditTarget.swift
│   │   │       ├── TimelineTrackpadGesturePolicy.swift
│   │   │       ├── TimelineTrackpadSurfaceLayout.swift
│   │   │       ├── TimelineViewportState.swift
│   │   │       ├── TimelineZoomState.swift
│   │   │       ├── # Overlay / Presentation
│   │   │       ├── SubtitleGlobalCanvasSnapshot.swift
│   │   │       ├── SubtitleOverlayPresentationMetrics.swift
│   │   │       ├── DiamondHandlePresentationPolicy.swift
│   │   │       ├── TouchWidgetPopupRouting.swift
│   │   │       ├── # Playback
│   │   │       ├── FrameClockSync.swift
│   │   │       ├── PlaybackPerformanceMonitor.swift
│   │   │       ├── PlaybackRefreshClock.swift
│   │   │       ├── PlaybackSeekPolicy.swift
│   │   │       ├── VideoFrameJumpDraftState.swift
│   │   │       ├── VideoPlaybackUXController.swift
│   │   │       ├── VideoPreviewPerformancePolicy.swift
│   │   │       ├── VideoSourceStatusDisplayPolicy.swift
│   │   │       ├── WaveformVisibleRegionLayout.swift
│   │   │       ├── # Voice / VAD
│   │   │       ├── VoiceInputBoundaryDraftState.swift
│   │   │       ├── VoiceInputMenuState.swift
│   │   │       ├── VoiceScriptAuthoringState.swift
│   │   │       ├── SilencePlayheadAddDraftState.swift
│   │   │       ├── SubtitleMagneticPauseLock.swift
│   │   │       ├── # Misc UX Policies
│   │   │       ├── BottomMenuPresentation.swift
│   │   │       ├── DoubleTapLocationFilter.swift
│   │   │       ├── EditorCanvasDebugOverrides.swift
│   │   │       ├── EditorMultiFingerUndoRedoGesturePolicy.swift
│   │   │       ├── EditorMultiFingerUndoRedoGestureSuppression.swift
│   │   │       ├── EditorTextInputNavigationController.swift
│   │   │       ├── KeyboardNavigationOverlayPolicy.swift
│   │   │       ├── SpeakerDecoratedTextLayout.swift
│   │   │       └── SubtitleImportRepairPromptState.swift
│   │   ├── UI/
│   │   │   ├── Common/
│   │   │   │   ├── SharedEditorBottomMenuViews.swift
│   │   │   │   ├── SharedEditorChromeViews.swift
│   │   │   │   ├── SharedEditorHomeViews.swift
│   │   │   │   ├── SharedEditorPopupViews.swift
│   │   │   │   ├── SharedEditorViews.swift
│   │   │   │   ├── SpeakerAvatarViews.swift
│   │   │   │   └── SubtitleVideoExportProgressPopupView.swift
│   │   │   ├── Beta/
│   │   │   │   ├── AdminActivationOverlay.swift
│   │   │   │   ├── ContentViewModel+ExportThirdParty.swift
│   │   │   │   └── SpeakerAssignmentViews.swift
│   │   │   └── Release/
│   │   │       ├── # ContentViewModel (main state hub + extensions)
│   │   │       ├── ContentViewModel.swift
│   │   │       ├── ContentViewModel+Ads.swift
│   │   │       ├── ContentViewModel+Autosave.swift
│   │   │       ├── ContentViewModel+Export.swift
│   │   │       ├── ContentViewModel+ExportAdGate.swift
│   │   │       ├── ContentViewModel+ExportVideo.swift
│   │   │       ├── ContentViewModel+ForcedExports.swift
│   │   │       ├── ContentViewModel+Import.swift
│   │   │       ├── ContentViewModel+ImportBatch.swift
│   │   │       ├── ContentViewModel+ImportCorrection.swift
│   │   │       ├── ContentViewModel+MediaOpen.swift
│   │   │       ├── ContentViewModel+Monetization.swift
│   │   │       ├── ContentViewModel+Playback.swift
│   │   │       ├── ContentViewModel+PlaybackTimeline.swift
│   │   │       ├── ContentViewModel+ProjectImports.swift
│   │   │       ├── ContentViewModel+SecurityScope.swift
│   │   │       ├── ContentViewModel+Settings.swift
│   │   │       ├── ContentViewModel+SilenceSegmentEdit.swift
│   │   │       ├── ContentViewModel+SubtitleDrag.swift
│   │   │       ├── ContentViewModel+SubtitleEdit.swift
│   │   │       ├── ContentViewModel+SubtitleMerge.swift
│   │   │       ├── ContentViewModel+SubtitleSegmentEdit.swift
│   │   │       ├── ContentViewModel+VoiceInput.swift
│   │   │       ├── ContentViewModel+Waveform.swift
│   │   │       ├── # Editor Canvas
│   │   │       ├── EditorCanvasView.swift
│   │   │       ├── EditorCanvasView+Actions.swift
│   │   │       ├── EditorCanvasView+Keyboard.swift
│   │   │       ├── EditorCanvasView+Popups.swift
│   │   │       ├── EditorCanvasView+VoiceInput.swift
│   │   │       ├── EditorCanvasView+Widgets.swift
│   │   │       ├── EditorCanvasActions.swift
│   │   │       ├── EditorMode.swift
│   │   │       ├── EditorMultiFingerUndoRedoGestureLayer.swift
│   │   │       ├── EditorWidgetHostView.swift
│   │   │       ├── EditorWidgetLayoutHandleView.swift
│   │   │       ├── # Subtitle Frame Track (segment drag/merge/move gestures)
│   │   │       ├── SubtitleFrameTrackView.swift
│   │   │       ├── SubtitleFrameTrackView+Layout.swift
│   │   │       ├── SubtitleFrameTrackGestureManager.swift
│   │   │       ├── SubtitleFrameTrackGestureManager+Drag.swift
│   │   │       ├── SubtitleFrameTrackGestureManager+Merge.swift
│   │   │       ├── SubtitleFrameTrackGestureManager+Move.swift
│   │   │       ├── SegmentTimelineBlock.swift
│   │   │       ├── SegmentTimelineBlockView.swift
│   │   │       ├── SegmentTimelineBlockView+Gestures.swift
│   │   │       ├── SegmentTimelineChromeStyleResolver.swift
│   │   │       ├── TimelineDiamondHandleView.swift
│   │   │       ├── TimelineContexts.swift
│   │   │       ├── # Timeline / Playhead / Viewport
│   │   │       ├── TimelineViewportCanvas.swift
│   │   │       ├── TimelineViewportGestureModifier.swift
│   │   │       ├── TimelinePlayheadView.swift
│   │   │       ├── TimelinePlayheadOverlayComponents.swift
│   │   │       ├── TimelineRulerView.swift
│   │   │       ├── TimelineSubtitleSegmentVisuals.swift
│   │   │       ├── TimelineTrackpadView.swift
│   │   │       ├── TimelineTrackpadTouchSurface.swift
│   │   │       ├── TrackpadSpecialTouchAreaView.swift
│   │   │       ├── # Waveform
│   │   │       ├── WaveformPanelView.swift
│   │   │       ├── WaveformFallbackTimelineView.swift
│   │   │       ├── DetailedWaveformView.swift
│   │   │       ├── # Subtitle Editor Panel
│   │   │       ├── SubtitleEditorPanelView.swift
│   │   │       ├── SubtitleEditorRowView.swift
│   │   │       ├── SubtitleEditorRowComponents.swift
│   │   │       ├── SubtitleGlobalCanvasView.swift
│   │   │       ├── SubtitleMultilineTextInputView.swift
│   │   │       ├── SubtitleMultilineUITextView.swift
│   │   │       ├── SubtitleSegmentRenderWindow.swift
│   │   │       ├── StyledSubtitleTextView.swift
│   │   │       ├── SubtitleTextSliceControlView.swift
│   │   │       ├── SubtitleBoundarySnapFeedback.swift
│   │   │       ├── # Popup / Touch Widget
│   │   │       ├── TouchWidgetPopupViews.swift
│   │   │       ├── VideoTimelinePopupViews.swift
│   │   │       ├── # Style Panel
│   │   │       ├── SubtitleStylePanelView.swift
│   │   │       ├── SubtitleStylePanelView+Background.swift
│   │   │       ├── SubtitleStylePanelView+Effect.swift
│   │   │       ├── SubtitleStylePanelView+Export.swift
│   │   │       ├── SubtitleStylePanelView+Speaker.swift
│   │   │       ├── SubtitleStylePanelView+Text.swift
│   │   │       ├── # Settings Panel
│   │   │       ├── SettingsRelease/EditorSettingsPopupView.swift
│   │   │       ├── SettingsRelease/EditorSettingsPopupView+Common.swift
│   │   │       ├── SettingsRelease/EditorSettingsPopupView+Release.swift
│   │   │       ├── SettingsRelease/EditorSettingsPopupView+SpeakerSettings.swift
│   │   │       ├── SettingsRelease/EditorSettingsPopupView+VADSettings.swift
│   │   │       ├── SettingsRelease/EditorSettingsPopupView+VideoExportSettings.swift
│   │   │       ├── SettingsRelease/EditorSettingsPopupView+VoiceSettings.swift
│   │   │       ├── SettingsRelease/EditorSettingsPopupComponents.swift
│   │   │       ├── # Video / Playback
│   │   │       ├── VideoTimelinePanels.swift
│   │   │       ├── VideoPlayerPanelView.swift
│   │   │       ├── LightweightVideoPlayerView.swift
│   │   │       ├── VolumeSliderTrackView.swift
│   │   │       ├── VolumeSliderWindowOverlayManager.swift
│   │   │       ├── # Keyboard / Navigation
│   │   │       ├── GlobalKeyboardShortcutView.swift
│   │   │       ├── KeyboardConfig.swift
│   │   │       ├── KeyboardRetentionResponderView.swift
│   │   │       ├── # Pad / Phone split UI
│   │   │       ├── Pad/PadBottomMenuBarView.swift
│   │   │       ├── Phone/PhoneBottomMenuBarView.swift
│   │   │       ├── # Ads / Monetization UI
│   │   │       ├── AdMobHomeBannerView.swift
│   │   │       ├── PremiumFeaturePopupView.swift
│   │   │       ├── # Help
│   │   │       ├── Components/Help/HelpScreenView.swift
│   │   │       ├── # Misc
│   │   │       ├── PlayheadVisualColor.swift
│   │   │       └── SRTExportDocument.swift
│   │   ├── language/           # Localization seed files (ko, en, ...)
│   │   ├── Assets.xcassets
│   │   ├── Info.plist
│   │   └── Taption-Bridging-Header.h
│   ├── TaptionTests/           # Unit tests (mirrors source tree: Core/ UI/ UX/)
│   │   ├── Core/               # ~50 test files (model, SRT, export, speech, waveform, monetization…)
│   │   ├── UI/                 # ~10 test files (ContentViewModel extensions, view smoke tests)
│   │   └── UX/                 # ~50 test files (boundary, drag, merge, timeline, trackpad, playback…)
│   ├── TaptionUITests/         # UI automation tests
│   └── Scripts/                # iOS-specific build/deploy/watchdog scripts
├── docs/                       # Consolidated developer documentation
│   ├── README.md               # Documentation hub and folder map
│   ├── agent_communication/    # Dex/Jammini scripts, handoffs, role cards
│   ├── architecture_decisions/ # Durable decision records
│   ├── archive_legacy/         # Archived/deprecated docs
│   ├── nle_engine/             # NLE protocols, optimize plan, checkpoints
│   ├── planning_queue/         # Active queue, roadmap, completed/waste/lessons
│   ├── product_behavior/       # UX, monetization, backup, subtitle/export policy
│   ├── project_reference/      # This file, CODEMAP, device support, terminology
│   ├── quality_validation/     # Validation policy, test cases, latest results
│   ├── real_device_testing/    # Debug/Beta connected-device validation scripts and checklist
│   ├── release_notes/          # Chronological release notes (RELEASE_v*.md)
│   ├── speech_stt/             # Whisper/STT notes and checkpoints
│   ├── validation_evidence/    # JSON proof packets and release-gate evidence
│   └── workflow_operations/    # Agent harness, handoff, automation templates
└── Scripts/                    # Repo-wide helper scripts
```

---

## 2. Layer Rules

Code inside `ios/Taption/` is split into three strictly layered groups:

| Layer | Purpose | Rule |
|-------|---------|------|
| **`Core/`** | Models, serialization, file I/O, speech, VAD, export renderers | Pure Swift — no SwiftUI, no gesture, no UIKit dependencies |
| **`UX/`** | Gesture policies, boundary snapping, viewport state, timeline flow, selection/undo state, interface settings | No drawing code; fully unit-testable in isolation |
| **`UI/`** | SwiftUI views, `ContentViewModel`, panels, popups, ad views | Visual-only; no direct file I/O or frame math |

### Sub-layer split: `Common` / `Release` / `Beta`

- **`Common`** — Shared pure owners only: models, policies, DTOs, localization/help models, parsing/formatting, layout math, and device-agnostic utilities
- **`Release`** — Public iPad editing product only: playback, waveform/VAD, subtitle editing, public monetization/help/import flows, and release-compatible media handling
- **`Beta`** — Internal/admin-only or post-release surfaces: third-party export/productization, hidden tooling, experimental integrations, and anything not exposed in the first public release
- **Cutline rule**: feature visibility must be decided through gating policy owners such as `ProductSurfaceGatingPolicy`, not ad hoc `surfaceMode == .beta` checks spread through views

---

## 3. Code Splitting Rules

- **No I/O in Views**: File access, network, parser, and database logic must not live in `UI/`.
- **Extract Testable Rules**: Snapping bounds, boundary clamping, merge proposals → `UX/` or `Core/`.
- **File Length Limits**: Files exceeding **1,500 lines** must be audited before adding new code (see `LONG_FILE_OWNERSHIP_MAP.md`).
- **Pad / Phone split**: Device-specific UI lives under `UI/Release/Pad/` and `UI/Release/Phone/`. Shared logic goes in `Common/`.
- **Do not cross layers**: `UX/` must not import SwiftUI views; `Core/` must not import UX policies.

---

## 4. Documentation Mapping

| Doc | Purpose |
|-----|---------|
| [ACTION_ITEMS.md](../planning_queue/ACTION_ITEMS.md) | Active backlog — source of truth for what to work on |
| [CODEMAP.md](CODEMAP.md) | Quick owner-file navigation |
| [LONG_FILE_OWNERSHIP_MAP.md](LONG_FILE_OWNERSHIP_MAP.md) | Files >1500 lines requiring split audit |
| [test_case.md](../quality_validation/test_case.md) | QA policy (Quick / Major / Full) |
| [test_result.md](../quality_validation/test_result.md) | Latest run snapshot |
| [term_mapping.md](term_mapping.md) | Korean UI term ↔ Swift symbol dictionary |
| [COMPATIBLE_DEVICES.md](COMPATIBLE_DEVICES.md) | Supported iPad/iPhone matrix |
| [AGENTS.md](../../AGENTS.md) | Current bootstrap and collaboration contract |
| [archived cooperation.md](../archive_legacy/agent_communication_20260708/cooperation.md) | Historical Codex × Antigravity/KPD collaboration rules |
| [lesson_n_learned.md](../planning_queue/lesson_n_learned.md) | Repeat-mistake prevention log |
| [waste_action_item.md](../planning_queue/waste_action_item.md) | Rejected experiments archive |
| [complete_action_item.md](../planning_queue/complete_action_item.md) | Completed queue archive |
