<!--
Document-Version: 00.00.00-codemap
Last-Updated: 2026-05-28
Updated-By: Codex
Purpose: Responsibility map for token-efficient navigation in the iPad/iPhone app.
-->
# CODEMAP.md

## Purpose

Use this file to decide which Swift files to inspect first. Use `FILE_STRUCTURE.md`
for the intended folder layout, and use `rg` for exact symbol lookups.

## Entry Points

- `iPadSubtitleEditor/iPadSubtitleEditorApp.swift`: app entry point.
- `iPadSubtitleEditor/ContentView.swift`: top-level SwiftUI bridge into the editor model and canvas.
- `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`: loaded file state, `.aissproj` reference-track state, playback presentation coordination, subtitle mutations, selected-segment clip move commit/logging/undo, temporary Voice placeholder-segment creation, live Voice speech-session routing, live microphone VAD capture/session state, VAD-segment subtitle insertion, undo/redo, export, per-subtitle unsaved-change markers, and diagnostics.
- `iPadSubtitleEditor/UX/Editor/WaveformVisibleRegionLayout.swift`: resolves the visible waveform sub-rect when the shared timeline extends beyond the real media duration, so subtitle-only tail regions stay blank instead of inventing waveform columns.
- `iPadSubtitleEditor/UI/Editor/EditorCanvasView.swift`: widget layout host, keyboard focus routing, the floating keyboard-navigation overlay and its drag/cursor/row-navigation actions, the Voice boundary panel vs live Voice speech panel vs live `Voice Capture` VAD panel flow, `Voice` no-video/open-video routing, the live-VAD outside-tap dismiss overlay, and the pad-landscape split-handle resize overlay.
- `iPadSubtitleEditor/UX/Editor/EditorWidgetLayout.swift`: iPad/iPhone/keyboard-focused widget frame calculation plus pad-landscape horizontal/vertical split-handle geometry and minimum-size clamp rules.
- `ACTION_ITEMS.md`: current top queue. As of 2026-05-27, `UX Priority Action Items` should be handled before Phase 8+ feature work.

## Core Areas

- `iPadSubtitleEditor/Core/Models/SubtitleSegment.swift`: canonical subtitle row model, gap rows, examples.
- `iPadSubtitleEditor/Core/Models/SubtitleProject.swift`: minimal project/media/timeline data model.
- `iPadSubtitleEditor/Core/Models/SubtitleStyleSettings.swift`: subtitle style owner defaults, font catalog, background width, clamps, and color normalization.
- `iPadSubtitleEditor/Core/SRT/SRTParser.swift`: SRT parsing and desktop-compatible cleanup.
- `iPadSubtitleEditor/Core/SRT/SRTFormatter.swift`: SRT save/export formatting rules.
- `iPadSubtitleEditor/Core/SRT/SRTExport.swift`: export filename/content helpers.
- `iPadSubtitleEditor/Core/Export/AVAssetExportSessionFeasibility.swift`: Phase 7 fast-path export feasibility helper; builds `AVMutableComposition`, checks compatible `AVAssetExportSession` presets, creates subtitle overlay video compositions, and proves safe MP4 compatibility export.
- `iPadSubtitleEditor/Core/Export/AVAssetWriterFeasibility.swift`: Phase 7 max-quality export feasibility helper; reads source frames with `AVAssetReader`, applies frame-index subtitle overlay pixels, and writes a new MP4 with `AVAssetWriter`.
- `iPadSubtitleEditor/Core/Export/ExportStateModel.swift`: Phase 7 export lifecycle state model; owns ad-gate transitions, frame progress, cancellation, failure, retry-ready, completion advertising, and automation event payloads.
- `iPadSubtitleEditor/Core/Files/PairedFileResolver.swift`: same-basename SRT/video pairing.
- `iPadSubtitleEditor/Core/Files/CompanionFolderAccessStore.swift`: persists iPad folder-access bookmarks so same-folder subtitle/video pairing can survive relaunches and real-device security-scope limits.
- `iPadSubtitleEditor/Core/Project/AISSProjectReader.swift`: minimum desktop `.aissproj` JSON reader for metadata, text tracks, and project-relative asset paths.
- `iPadSubtitleEditor/Core/Project/AISSProjectFieldMapping.swift`: maps desktop `.aissproj` fields into mobile load-plan models, media assets, timeline state, resolved text tracks, and frame-first playhead values.
- `iPadSubtitleEditor/Core/Project/AISSProjectEditableTrackLoader.swift`: loads a desktop project editable `final.srt` track into parsed mobile subtitle rows and preserves STT1/STT2 reference track snapshots.
- `iPadSubtitleEditor/Core/Project/AISSProjectFinalTrackSaver.swift`: writes only the editable desktop-project `final.srt` track from mobile edits while preserving STT1/STT2 reference track files.
- `iPadSubtitleEditor/Core/Project/RecentProjectStore.swift`: persists the latest desktop `.aissproj` projects for the Home Recent Projects widget.
- `iPadSubtitleEditor/Core/Speech/AppleSpeechAutoCaptionPlan.swift`: Phase 8 Apple Speech backend ladder (`SpeechTranscriber`, `DictationTranscriber`, `SFSpeechRecognizer`), explicit network opt-in gate, and finalized speech-chunk to `SubtitleSegment` mapping.
- `iPadSubtitleEditor/Core/Speech/VoiceSegmentSpeechInput.swift`: selected-placeholder live speech-to-text session state, on-device-only transcriber boundary, permission failure types, mock transcriber for UI tests/snapshots, and transcript event routing.
- `iPadSubtitleEditor/Core/Speech/VoiceInputWebRTCVADBridge.h` / `VoiceInputWebRTCVADBridge.c`: C bridge that wraps the vendored standalone WebRTC-family BSD VAD handle lifecycle and per-frame process call for Swift.
- `iPadSubtitleEditor/Core/Speech/VoiceInputWebRTCVAD.swift`: `VoiceInputWebRTCVADStream`, mono `int16` converter, speech-decision segmenter, and supported-sample-rate policy for the current `WebRTC VAD (BSD)` live detector path.
- `iPadSubtitleEditor/Core/Speech/ThirdParty/libfvad/`: narrow vendored WebRTC-family BSD VAD subset plus preserved `AUTHORS`, `LICENSE`, and `PATENTS` notices.
- `iPadSubtitleEditor/Core/Speech/VoiceInputLiveVADCapture.swift`: live `Voice Capture` session state, permission boundary, mic recording, WebRTC VAD frame processing, temp-audio transcription handoff, mock capturer, and the assembler that groups finalized Apple Speech chunks back onto VAD segments.
- `iPadSubtitleEditor/Core/Speech/VoiceInputEnergyVADGate.swift`: earlier pure-Swift energy-gate prototype kept as a reference helper; current live capture no longer routes through it.
- `iPadSubtitleEditor/Core/Speech/VoiceInputVADSegmentMapper.swift`: Phase 9 core seam that converts VAD time ranges plus finalized STT chunks into non-overlapping `SubtitleSegment` rows before the editor inserts only gap-safe results.
- `iPadSubtitleEditor/Core/Media/AudioWaveformExtractor.swift`: real audio waveform extraction from media assets.
- `iPadSubtitleEditor/Core/Media/WaveformPeaks.swift`: waveform downsample/display normalization.
- `iPadSubtitleEditor/Core/Media/WaveformLowResolutionCache.swift`: desktop-like low-resolution waveform cache levels and timeline column model.
- `iPadSubtitleEditor/Core/Media/WaveformAsyncLoader.swift`: background waveform extraction/cache build task, cancellation, and loading state.
- `iPadSubtitleEditor/Core/Media/VideoPresentationState.swift`: frame/time/player labels, source info text, and expanded Video Info rows for container/codec/bitrate/audio/pixel format/chroma/color/HDR metadata.
- `iPadSubtitleEditor/Core/Help/HelpContent.swift`: Help topic and section content source of truth.
- `iPadSubtitleEditor/Core/AppStore/AppStoreProductPageCopy.swift`: English App Store submission metadata (`Taption`, bundle ID, SKU, category, age rating, pricing, privacy label), product-page copy, review notes, keywords, and screenshot captions with metadata limit constants.
- `iPadSubtitleEditor/Core/Privacy/PrivacyPermissionCopy.swift`: English Speech Recognition and Microphone permission-copy drafts plus review/privacy disclosure strings.
- `iPadSubtitleEditor/Core/Monetization/MonetizationState.swift`: Free/Remove Ads entitlement state, export output kinds, ad decision rules, and the planned Apple Speech auto-caption future-Pro policy.
- `iPadSubtitleEditor/Core/Monetization/AdMobAdapter.swift`: pre-SDK ad serving protocol, placeholder AdMob request/result models, and placement test-unit catalog.
- `iPadSubtitleEditor/Core/Monetization/RemoveAdsStoreKit.swift`: StoreKit 2 product loading, purchase, restore, and entitlement result mapping for Remove Ads.
- `iPadSubtitleEditor/Core/Diagnostics/AutomationLogger.swift`: JSONL automation events.
- `iPadSubtitleEditor/Core/Diagnostics/PlaybackResourceSampler.swift`: iOS Mach CPU/RSS/available-memory sampler used by playback diagnostics.
- `iPadSubtitleEditor/Core/Utilities/AppUIStrings.swift`: app-visible English strings.
- `iPadSubtitleEditor/Core/Utilities/EditorInterfaceSettingsStore.swift`: persisted footer `Settings` owner backed by `UserDefaults`; loads/saves trackpad direction inversion, White Mode, and shared text-size step values.
- `iPadSubtitleEditor/Core/Utilities/SubtitleTimeEditing.swift`: subtitle editor start/end time-tag display and parse rules, including the current desktop-style total-minutes `MM:SS.CC` formatting.
- `iPadSubtitleEditor/Core/Utilities/TimelineRenderPerformanceTuning.swift`: environment-tunable timeline render switches, including the default GPU-friendly subtitle segment drawing group path.

## UX Areas

- `iPadSubtitleEditor/UX/Editor/FrameClockSync.swift`: frame-first time calculation and active subtitle lookup.
- `iPadSubtitleEditor/UX/Editor/TimelineRulerTickPolicy.swift`: shared lower frame-tick, upper second-mark, and adaptive second-label density policy for the main ruler and fallback ruler.
- `iPadSubtitleEditor/UX/Editor/VoiceInputBoundaryDraftState.swift`: temporary Voice start/end boundary draft, minimum-span rule, and current/start/duration display text.
- `iPadSubtitleEditor/UX/Editor/VoiceInputMenuState.swift`: current Voice route availability model for `Voice Input`, `Voice Segment`, and `Live VAD`, including no-video guidance, gap guidance, placeholder guidance, and `Ready/Next/Blocked` badge state.
- `iPadSubtitleEditor/UX/Editor/VideoFrameJumpDraftState.swift`: numeric frame-jump popup draft state, selected-current-frame replacement, one-frame stepping, clamping, and live preview/commit text for the video player time/frame badge.
- `iPadSubtitleEditor/UX/Editor/SubtitleTimelineRows.swift`: editable subtitle rows plus silence/gap rows.
- `iPadSubtitleEditor/UX/Editor/SubtitleBoundaryDragging.swift`: diamond/arrow boundary drag sessions plus selected-range clip move math, including detached arrow gap-closing that moves only the current subtitle until attachment, attached-edge push/overwrite routing once a neighbor boundary is crossed, attached-only paired-boundary diamond movement, and frame-first single/multi selection reflow helpers.
- `iPadSubtitleEditor/UX/Editor/SubtitleSegmentDragPreviewPolicy.swift`: segment-body drag preview policy for fixed timeline-content coordinates, touch-offset target frames, and lightweight visual transforms while parent frame ranges update neighbors.
- `iPadSubtitleEditor/UX/Editor/SubtitleSegmentSplitPreview.swift`: frame-based visual preview for downward subtitle slice before popup commit.
- `iPadSubtitleEditor/UX/Editor/SubtitleTextSlice.swift`: popup original-text slice point mapping and trimmed left/right text parts.
- `iPadSubtitleEditor/UX/Editor/SubtitleSplitDraftState.swift`: split popup draft state that keeps the frame cut and text-slice preview synchronized.
- `iPadSubtitleEditor/UX/Editor/SilencePlayheadAddDraftState.swift`: silence-gap playhead split draft state plus inline previous/next arrow presentation constants.
- `iPadSubtitleEditor/UX/Editor/SubtitleDragFrameSmoothing.swift`: frame-based drag jitter filter for touch/Pencil segment, arrow, and diamond movement.
- `iPadSubtitleEditor/UX/Editor/EditorMultiFingerUndoRedoGesturePolicy.swift`: two-finger Undo and three-finger Redo tap mapping plus the policy seam that checks whether a tap should still fire after touch-widget pinch intent was confirmed.
- `iPadSubtitleEditor/UX/Editor/EditorMultiFingerUndoRedoGestureSuppression.swift`: short-lived touch-widget pinch suppression window that blocks accidental window-level two-finger Undo after pinch zoom begins.
- `iPadSubtitleEditor/UX/Editor/SubtitleSegmentMergeProposal.swift`: desktop-matched merge/overwrite proposal rules for arrows and selected-segment long-press neighbor targeting, plus covered-segment preview restoration.
- `iPadSubtitleEditor/UX/Editor/SubtitleSegmentLongPressMergeGesturePolicy.swift`: horizontal drag threshold for selected-segment long-press range-selection targeting.
- `iPadSubtitleEditor/UX/Editor/SubtitleSegmentSelectionActionState.swift`: frame-first resolver for anchor segment, dragged range selection, target direction, and popup action enablement used by long-press multi-select and subsequent clip-style selection move.
- `iPadSubtitleEditor/UX/Editor/SubtitleBoundaryHandleVisualPolicy.swift`: arrow/diamond selected-state presentation plus merge-preview emphasis for proposal-capable boundary handles; this file also owns the current subtitle-arrow width/height/body ratios while diamond visibility itself remains attached-boundary-only.
- `iPadSubtitleEditor/UX/Editor/PlayheadVisualState.swift`: subtitle-track playhead color and raised handle geometry policy, including green normal/selected state, purple moving state, and diamond clearance.
- `iPadSubtitleEditor/UX/Editor/SpeakerPresentation.swift`: desktop speaker IDs, labels, palette, and tap-cycle assignment rules.
- `iPadSubtitleEditor/UX/Editor/TimelineZoomState.swift`: subtitle track zoom levels, ten-second view, fit mode, and deliberate pinch-to-fit threshold.
- `iPadSubtitleEditor/UX/Editor/TimelineViewportState.swift`: manual pan, playback follow, released playhead behavior, trackpad edge-pinned focus frames, and edge reveal for segment body drags.
- `iPadSubtitleEditor/UX/Editor/TimelineTrackpadGesturePolicy.swift`: touch-widget two-finger intent split between playhead drag and pinch zoom, including the `0.2s` hold-to-lock playhead movement mode.
- `iPadSubtitleEditor/UX/Editor/VideoPreviewPerformancePolicy.swift`: display-only 720p AVPlayerItem preview hint and comparison flag for long-video scrub performance.
- `iPadSubtitleEditor/UX/Editor/TouchWidgetPopupRouting.swift`: touch-widget edit-popup interaction state; pauses trackpad gestures while an edit popup is active.
- `iPadSubtitleEditor/UX/Editor/TimelineTrackpadDotPattern.swift`: dimmed dot-texture geometry for the main touch-widget trackpad surface, including the top-right zoom-tool exclusion band and height-based dot-count scaling.
- `iPadSubtitleEditor/UX/Editor/TimelineTrackpadSurfaceLayout.swift`: width contract for the touch-widget split between the main dotted trackpad surface, gray divider, and the boxed right special touch area reserved for quick actions such as play/pause.
- `iPadSubtitleEditor/UX/Editor/BottomMenuPresentation.swift`: bottom menu selected/pressed text color, lowered baseline presentation constants, and footer `Settings` selected-state color routing.
- `iPadSubtitleEditor/UX/Editor/EditorInterfaceSettings.swift`: shared settings model for footer `Settings`, including trackpad direction inversion, White Mode palette, shared text-scale metrics, and the SwiftUI environment key used by editor/player/timeline chrome.
- `iPadSubtitleEditor/UX/Editor/SubtitleGlobalCanvasSnapshot.swift`: frame-based global canvas minimap lanes, culprit-only overlap ownership for subtitle segments, viewport fractions, and scrub frame mapping.
- `iPadSubtitleEditor/UX/Editor/SubtitleTimelineNavigationFocus.swift`: frame-to-subtitle focus policy for global canvas and trackpad navigation, including nearest-row fallback in silence gaps and the trackpad-focused subtitle handoff used for playhead sync.
- `iPadSubtitleEditor/UX/Editor/TimelineScrubSeekCoalescer.swift`: adaptive preview seek throttling for expanded long-video waveform/global-canvas/trackpad navigation while preserving exact final seeks.
- `iPadSubtitleEditor/UX/Editor/TimelineTrackpadEditTarget.swift`: touch-widget double tap edit target resolver; prefers selected non-gap subtitle, then active subtitle, then the subtitle currently under the playhead.
- `iPadSubtitleEditor/UX/Editor/KeyboardNavigationOverlayPolicy.swift`: keyboard-safe floating overlay geometry, draggable-center clamp, env-forced snapshot mode, and adjacent editable subtitle traversal rules for text-edit navigation.
- `iPadSubtitleEditor/UX/Editor/EditorTextInputNavigationController.swift`: active `UITextView` registration, current edit-mode tracking, and left/right cursor motion dispatch for the floating keyboard-navigation overlay.
- `iPadSubtitleEditor/UX/Editor/SubtitleUnsavedChangeState.swift`: saved-baseline comparison for per-subtitle text/timing change markers; Save resets the baseline.
- `iPadSubtitleEditor/UX/Editor/SubtitleEditorRowColorPolicy.swift`: selected-row readable text/time-tag color policy and selection-chrome ownership split for subtitle editor rows.
- `iPadSubtitleEditor/UX/Editor/VideoSourceStatusDisplayPolicy.swift`: width-aware player bottom-right status policy that trims metadata first and then keeps compact/truncated filename forms visible as the video panel narrows.
- `iPadSubtitleEditor/UX/Editor/SubtitleEditorTapGesturePolicy.swift`: subtitle-editor single/double tap intent policy; text single tap selects only, text double tap enters edit mode.
- `iPadSubtitleEditor/UX/Editor/SubtitleEditorPanelLayoutMetrics.swift`: subtitle editor row height, left/right content inset, selection safe inset, and always-visible 8pt scrollbar thumb metrics.
- `iPadSubtitleEditor/UX/Editor/PlaybackRefreshClock.swift`: device refresh cadence for smooth playback updates.
- `iPadSubtitleEditor/UX/Editor/PlaybackPerformanceMonitor.swift`: low-frequency playback start/interval/stop performance log session.
- `iPadSubtitleEditor/UX/Editor/PlaybackSync/PlaybackSubtitleSync.swift`: frame-based active subtitle lookup, selected-row override policy, and video overlay text resolution.
- `iPadSubtitleEditor/UX/Editor/PlaybackSync/SubtitleListAutoHighlight.swift`: subtitle list active-row accessibility state and auto-scroll gating while editing.
- `iPadSubtitleEditor/UX/Editor/PlaybackSync/TimelinePlayerSync.swift`: shared frame-locked player time, timeline playhead, and automation accessibility value source.
- `iPadSubtitleEditor/UX/Editor/VideoPlaybackUXController.swift`: AVPlayer creation, observer lifecycle, play/pause/seek, and lightweight buffering policy.
- `iPadSubtitleEditor/UX/Editor/SubtitleEditHistory.swift`: undo/redo snapshots.

## UI Areas

- `iPadSubtitleEditor/UI/Editor/SubtitleEditorPanelView.swift`: top-left subtitle editor list, text editing fields, left-aligned time tags, selected-row white readable text plus outer selection chrome, unsaved text/timing marker colors, and the draggable touch-backed custom scrollbar overlay.
- `iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift`: video player panel surface, center-tap play/pause overlay animation, in-player bottom-left time/frame badge, in-player bottom-right filename/info status that keeps a truncated filename alive in narrow widths, custom Go to Frame numeric pad popup, expanded backdrop-dismiss Video Info popup, cache-backed 2D waveform panel, rectangular waveform playhead handle, Canvas-backed visible-window subtitle segment track, selected-segment fluorescent-red range selection, live single/multi selection clip move preview with fluorescent-purple insertion cursor, rectangular playhead split handle, silence-gap inline arrows, diamonds, arrows, zoom tools.
- `iPadSubtitleEditor/UI/Editor/LightweightVideoPlayerView.swift`: AVPlayerLayer-backed preview surface with async/linear GPU scaling hints.
- `iPadSubtitleEditor/UI/Editor/TimelineTrackpadView.swift`: bottom trackpad touch surface for one-finger timeline pan that promotes focused subtitle changes into playhead-start sync, touch-widget double tap edit entry, two-finger hold-to-lock playhead drag, two-finger pinch zoom, purple playhead movement feedback, dimmed dotted main-surface rendering with a plain right-aligned zoom-tool band, touch point display, and future touch-widget menu routing; this file now renders only the main trackpad surface while the boxed right special area lives in `VideoTimelinePanels.swift`.
- `iPadSubtitleEditor/UI/Editor/FloatingKeyboardNavigationOverlayView.swift`: large movable white cross-navigation overlay shown outside the keyboard during text editing; includes draggable center circle plus gray-disabled vertical arrows for timeline inline edit mode.
- `iPadSubtitleEditor/UI/Editor/EditorSettingsPopupView.swift`: footer `Settings` popup content with invert-direction toggle, White Mode toggle, text-size stepper, and outside-tap dismiss.
- `iPadSubtitleEditor/UI/Editor/TouchWidgetPopupViews.swift`: touch-widget-hosted edit popups for Split Subtitle, arrow `over write` / `merger` proposals, and selected-segment long-press `Merge` / `Overwrite` / `Move` / `Delete` actions. Silence playhead add now renders inline in the subtitle track instead of this centered popup layer.
- `iPadSubtitleEditor/UI/Editor/SubtitleGlobalCanvasView.swift`: desktop-like lower minimap/global canvas with silence/subtitle lanes, culprit-only fluorescent-red overlap rendering, viewport box, playhead, and tap/drag seek.
- `iPadSubtitleEditor/UI/Editor/SubtitleTextSliceControlView.swift`: iPad/iPhone split popup control for slicing original subtitle text.
- `iPadSubtitleEditor/UI/Editor/SubtitleMultilineTextInputView.swift`: two-line subtitle text input wrapper; handles desktop-style Shift+Enter soft breaks for editor rows and timeline segment inline editing.
- `iPadSubtitleEditor/UI/Editor/SubtitleStylePanelView.swift`: bottom-bar Style popup, font menu, text/background controls, and styled subtitle preview/overlay rendering.
- `iPadSubtitleEditor/UI/Editor/SpeakerAssignmentViews.swift`: reusable subtitle editor speaker chip/lane views; timeline segment speaker display is currently disabled in `VideoTimelinePanels.swift`.
- `iPadSubtitleEditor/UI/Editor/LightweightVideoPlayerView.swift`: AVPlayerLayer-backed lightweight player.
- `iPadSubtitleEditor/UI/Editor/TimelineViewportCanvas.swift`: shared timeline viewport, playhead, scrub mapping, and shared moving-playhead visual state propagation for waveform/track playback editing.
- `iPadSubtitleEditor/UI/Editor/SubtitleSegmentRenderWindow.swift`: subtitle segment visible-window bounds for fast Canvas-backed track rendering and offscreen view pruning.
- `iPadSubtitleEditor/UI/Editor/WaveformFallbackTimelineView.swift`: no-audio/no-waveform fallback ruler lane that keeps frame scrub and subtitle editing available.
- `iPadSubtitleEditor/UI/Editor/TimelineViewportGestureModifier.swift`: pinch zoom and horizontal pan gestures.
- `iPadSubtitleEditor/UI/Editor/EditorMultiFingerUndoRedoGestureLayer.swift`: non-blocking UIKit window gesture layer for two-finger Undo and three-finger Redo, including the pinch-confirmed suppression check before the window recognizer begins or fires.
- `iPadSubtitleEditor/UI/Editor/SharedEditorViews.swift`: shared buttons, borders, bottom menu, footer transport controls, Voice boundary panel, live Voice speech panel, keyboard edit bar, and Home Recent Projects widget.
- `iPadSubtitleEditor/UI/Editor/EditorWidgetHostView.swift`: absolute widget placement.
- `iPadSubtitleEditor/UI/Editor/EditorWidgetLayoutHandleView.swift`: always-visible rectangular split handles for subtitle/video horizontal resize and subtitle/timeline vertical resize.
- `iPadSubtitleEditor/UI/Editor/SRTExportDocument.swift`: document wrapper for file export.
- `iPadSubtitleEditor/UI/Components/Help/HelpScreenView.swift`: full-screen iPad/iPhone Help UI backed by `HelpContent`.
- `iPadSubtitleEditor/Resources/StoreKit/RemoveAds.storekit`: local StoreKit Testing configuration for the non-consumable Remove Ads product.

## Tests

- `iPadSubtitleEditorTests/Core/SRTParserTests.swift`: parser fixtures, Korean/multiline/timestamp tolerance.
- `iPadSubtitleEditorTests/Core/SRTFormatterTests.swift`: export formatting and gap skipping.
- `iPadSubtitleEditorTests/Core/Export/AVAssetExportSessionFeasibilityTests.swift`: tiny generated movie checks for ExportSession compatibility export and subtitle overlay video-composition construction.
- `iPadSubtitleEditorTests/Core/Export/AVAssetWriterFeasibilityTests.swift`: tiny generated movie checks for frame-based AVAssetReader/Writer subtitle overlay burn-in proof.
- `iPadSubtitleEditorTests/Core/PairedFileResolverTests.swift`: same-name video/SRT pairing.
- `iPadSubtitleEditorTests/Core/CompanionFolderAccessStoreTests.swift`: folder-access bookmark persistence, dedupe, and bookmark-backed restore for same-folder pairing.
- `iPadSubtitleEditorTests/Core/AISSProjectReaderTests.swift`: desktop `.aissproj` fixture metadata, field mapping, editable `final.srt` loading, reference-track, and relative asset path coverage.
- `iPadSubtitleEditorTests/Core/RecentProjectStoreTests.swift`: recent `.aissproj` persistence, ordering, dedupe, cap, and URL restoration fallback.
- `iPadSubtitleEditorTests/Core/VideoPresentationStateTests.swift`: desktop-like player labels.
- `iPadSubtitleEditorTests/Core/AudioWaveformExtractorTests.swift`: PCM/waveform extraction helpers.
- `iPadSubtitleEditorTests/Core/WaveformLowResolutionCacheTests.swift`: waveform cache levels, column heights, and speech range flags.
- `iPadSubtitleEditorTests/Core/WaveformAsyncLoaderTests.swift`: detached waveform loading, cancellation, and metadata descriptor updates.
- `iPadSubtitleEditorTests/Core/Help/HelpContentTests.swift`: Help topic, section, monetization, and editor-feature coverage expectations.
- `iPadSubtitleEditorTests/Core/TimelineRenderPerformanceTuningTests.swift`: default timeline render performance switch coverage.
- `iPadSubtitleEditorTests/Core/AppStore/AppStoreProductPageCopyTests.swift`: App Store copy budget checks plus export ad/privacy/review-note coverage.
- `iPadSubtitleEditorTests/Core/Privacy/PrivacyPermissionCopyTests.swift`: Speech Recognition and Microphone purpose-string specificity and privacy-boundary coverage.
- `iPadSubtitleEditorTests/Core/MonetizationStateTests.swift`: Free/Remove Ads state, StoreKit result mapping, and local `.storekit` product coverage.
- `iPadSubtitleEditorTests/Core/AdMobAdapterTests.swift`: placeholder ad adapter request/result coverage before real AdMob SDK integration.
- `iPadSubtitleEditorTests/Core/PlaybackResourceSamplerTests.swift`: CPU/memory sample shape and desktop-like pressure thresholds.
- `iPadSubtitleEditorTests/Core/Export/ExportStateModelTests.swift`: export state transition coverage for Free ad gate, Remove Ads skip, frame progress, cancellation, retry, and non-retryable failure.
- `iPadSubtitleEditorTests/Core/SubtitleStyleSettingsTests.swift`: owner-default subtitle style values, font catalog fallback, and mobile control normalization.
- `iPadSubtitleEditorTests/Core/Speech/AppleSpeechAutoCaptionPlanTests.swift`: Apple Speech backend selection, network fallback gate, finalized speech-chunk mapping coverage, and shared source-label rules used by live Voice input.
- `iPadSubtitleEditorTests/Core/Speech/VoiceInputLiveVADCaptureTests.swift`: WebRTC decision-segmenter timing, unsupported-rate fallback, silence-frame detector smoke coverage, and finalized-transcript-to-VAD-segment assembly coverage for the current live detector path.
- `iPadSubtitleEditorTests/UX/VideoPlaybackUXControllerTests.swift`: AVPlayer UX controller ownership and lightweight playback settings.
- `iPadSubtitleEditorTests/UX/PlaybackPerformanceMonitorTests.swift`: playback performance log cadence and JSONL fields.
- `iPadSubtitleEditorTests/UX/PlaybackSubtitleSyncTests.swift`: active subtitle sync, silence skip, and playback-vs-selection policy.
- `iPadSubtitleEditorTests/UX/SubtitleListAutoHighlightTests.swift`: active-row auto-scroll gating and subtitle row accessibility states.
- `iPadSubtitleEditorTests/UX/TimelinePlayerSyncTests.swift`: player time to timeline playhead frame-locking and shared badge text.
- `iPadSubtitleEditorTests/UX/SubtitleGlobalCanvasSnapshotTests.swift`: global canvas lane fractions, culprit-only overlap ownership, viewport fractions, and frame seek mapping.
- `iPadSubtitleEditorTests/UX/SubtitleTimelineNavigationFocusTests.swift`: global canvas/trackpad frame-to-subtitle focus behavior.
- `iPadSubtitleEditorTests/UX/TimelineScrubSeekCoalescerTests.swift`: adaptive preview seek cadence, coalescing, and exact final seek coverage.
- `iPadSubtitleEditorTests/UX/SubtitleUnsavedChangeStateTests.swift`: text-vs-timing unsaved marker comparison, added-row markers, speaker-only no-marker behavior, and timing tolerance.
- `iPadSubtitleEditorTests/UX/SubtitleEditorTapGesturePolicyTests.swift`: subtitle-editor single/double tap intent coverage.
- `iPadSubtitleEditorTests/UX/TimelineTrackpadGesturePolicyTests.swift`: touch-widget one-finger/two-finger gesture intent split and `0.2s` hold-to-lock playhead mode coverage.
- `iPadSubtitleEditorTests/UX/TimelineTrackpadEditTargetTests.swift`: touch-widget double tap edit-target fallback coverage for selected, active, playhead-active, and no-editable-subtitle cases.
- `iPadSubtitleEditorTests/UX/SubtitleSegmentSelectionActionStateTests.swift`: selected-segment long-press range selection resolution for threshold, direction, gap targeting, and popup action enablement.
- `iPadSubtitleEditorTests/UX/BottomMenuPresentationTests.swift`: bottom menu fluorescent pink selected/pressed feedback and lowered text baseline constants.
- `iPadSubtitleEditorTests/UX/SubtitleBoundaryHandleVisualPolicyTests.swift`: arrow/diamond fluorescent-green selected state and boundary-handle preview emphasis coverage.
- `iPadSubtitleEditorTests/UX/SubtitleSegmentLongPressMergeGesturePolicyTests.swift`: selected-segment long-press range-selection drag threshold coverage.
- `iPadSubtitleEditorTests/UX/SubtitleTextSliceTests.swift`: original-text slice cursor mapping and left/right trimming.
- `iPadSubtitleEditorTests/UX/SubtitleSplitDraftStateTests.swift`: split draft frame/text preview synchronization.
- `iPadSubtitleEditorTests/UX/SubtitleDragFrameSmoothingTests.swift`: one-frame reverse jitter suppression and deliberate reverse correction.
- `iPadSubtitleEditorTests/UX/EditorMultiFingerUndoRedoGesturePolicyTests.swift`: global two-finger Undo / three-finger Redo mapping and the pinch-confirmed accidental-undo suppression window.
- `iPadSubtitleEditorTests/UX/SubtitleSegmentDragPreviewPolicyTests.swift`: segment-body drag preview frame-range separation and visual offset math.
- `iPadSubtitleEditorTests/UI/ContentViewModelTests.swift`: subtitle edit behavior, exit, boundary drag, waveform scrub, and Help open logging.
- `iPadSubtitleEditorTests/UX/EditorWidgetLayoutTests.swift`: iPad/iPhone/keyboard layout specs plus split-handle geometry, hit-region, and clamp coverage.
- `iPadSubtitleEditorTests/UX/TimelineViewportLayoutTests.swift`: pan/follow/playhead viewport rules.
- `iPadSubtitleEditorTests/UX/TimelineRulerTickPolicyTests.swift`: ruler second/frame split policy coverage, per-frame visible tick enumeration, and label-density rules.
- `iPadSubtitleEditorTests/UX/WaveformVisibleRegionLayoutTests.swift`: waveform blank-tail geometry coverage when the timeline extends beyond the underlying media duration.
- `iPadSubtitleEditorTests/UI/SubtitleSegmentRenderWindowTests.swift`: visible-window subtitle segment render bounds and warm edge margin.
- `iPadSubtitleEditorUITests/iPadSubtitleEditorUITests.swift`: real app fixture smoke tests, including Help open/close, iPad topic switching, Split help copy, temporary Voice boundary creation, and mock Voice speech-panel transcript apply.

## Scripts And Reports

- `Scripts/check_local_fixtures.sh`: validates configured local SRT/video fixtures.
- `Scripts/capture_simulator_snapshot.sh`: builds, launches, preloads fixtures, and captures simulator screenshots.
- `Scripts/run_progress_checkpoint.sh`: checkpoint runner for fixture/build/unit/snapshot/report.
- `Scripts/run_ui_tests.sh`: UI test wrapper.
- `Scripts/write_morning_report.sh`: updates `Reports/Morning/latest.md`.
- `Reports/Logs/`: build/test/snapshot logs.
- `Reports/Snapshots/`: generated screenshots.
- `Reports/Morning/latest.md`: latest short work report.
- `Reports/LocalFixtures/latest.md`: local fixture validation report.

## Desktop Reference Map

- `Docs/DESKTOP_REFERENCE_CODEMAP.md`: detailed desktop-to-mobile port map.
- `Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md`: Phase 6 desktop reopen compatibility gate for mobile `.aissproj` final-only saves, including eager/lazy desktop load checks and STT reference preservation.
- `Docs/PROJECT_BACKUP_RECOVERY_POLICY.md`: mobile v1 `.aissproj` backup/recovery boundary; direct project saves back up only editable `final.srt`, preserve project JSON and STT references, and fall back to SRT export on permission/write failures.
- `Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md`: Phase 7 mobile subtitle+video burn-in export design; uses the desktop transparent MOV overlay lesson, excludes brittle `subtitles=` burn-in, and splits future AVFoundation checks into `AVAssetExportSession` and `AVAssetReader` + `AVAssetWriter` paths.
- `Docs/APPLE_SPEECH_AUTOCAPTION_PLAN.md`: Phase 8 Apple Speech backend order, on-device gating, finalized-result mapping, and editor handoff plan.
- `Docs/VAD_LICENSE_REVIEW.md`: Phase 9 VAD candidate and license decision; prefers a standalone WebRTC-family BSD VAD with preserved `LICENSE`/`PATENTS` notices instead of pulling the full WebRTC stack into the app.
- `Docs/APP_STORE_COPY_DRAFT.md`: English App Store submission draft for the current SRT-first iPad/iPhone editor, including app name/bundle/SKU/category/age/pricing decisions, product-page copy, review notes, and screenshot shot list.
- `Docs/SPEECH_PERMISSION_COPY.md`: Phase 8 Apple Speech and microphone permission purpose-string draft, review notes, UX rules, and App Privacy delta.
- `Docs/ATT_DECISION.md`: v1 ATT policy; no ATT prompt, no IDFA, no `NSUserTrackingUsageDescription`, and non-personalized/contextual ads first.
- `Docs/APP_PRIVACY_DRAFT.md`: App Store Connect App Privacy draft for the current placeholder-ad build and future AdMob-enabled disclosure delta.
- `Docs/SUPPORT_MARKETING_URL_DRAFT.md`: host-agnostic Support URL and Marketing URL content draft, recommended public path shapes, and the unresolved owner inputs for live hosting/contact.
- `Docs/PRIVACY_POLICY_DRAFT.md`: publishable privacy-policy draft for the current on-device editor build, ready to post once the public host and support contact are chosen.
- `Docs/TAPTION_BRANDING.md` and `Docs/Branding/`: current Taption rename owner note, palette, icon-candidate comparison set, and the asset-catalog handoff note that final AppIcon selection still needs owner approval.
- Desktop timeline input: `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/editor/ux/timeline_input.py`
- Desktop subtitle segment editing: `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/editor/ux/timeline_subtitle_segment_editing.py`
- Desktop timeline rendering: `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/timeline/`
- Desktop player controls: `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/editor/video_player_*.py`
- Desktop SRT logic: `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/`

## Current Hot Files

- `VideoTimelinePanels.swift`: largest current UI owner; split before it grows much beyond the current timeline/player/panel responsibilities.
- `ContentViewModel.swift`: state owner; move pure rules into `UX/` or `Core/` when adding behavior.
- `SubtitleEditorPanelView.swift`: top editor row owner; readable row-content color and selection chrome now follow `SubtitleEditorRowColorPolicy.swift`, and parsing/export logic should stay out of this file.
- `EditorCanvasView.swift`: only layout/focus routing; avoid putting edit logic here.

## Maintenance Rule

Update this file whenever a refactor moves ownership, adds a major feature area,
or changes the first file a future agent should inspect.
