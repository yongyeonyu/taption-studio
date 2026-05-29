# Taption iPad/iPhone Test Result

This file records the latest useful QA evidence. Keep the chat report short and
store detailed logs under `Reports/Logs/`.

## Latest Result

- Date: 2026-05-29
- Scope: touching a timeline subtitle segment now reliably selects that subtitle again on real touch input.
- Result: `EditorCanvasView` now separates touch-only timeline subtitle selection from the existing playhead-sync tap path, and `SegmentTimelineBlockView` primes selection on touch-down with a zero-distance gesture while still preserving the settled tap `SpatialTapGesture` path for playhead sync. The top unchecked queue item remains the Phase 10 `Apple Developer Program` activation check.
- App version baseline: `00.00.01`

## Commands And Evidence

### Timeline Subtitle Segment Touch Selection

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/TimelineSubtitleSegmentTouchSelectionPolicyTests > Reports/Logs/test-timeline-segment-touch-selection-focused.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `18 tests in 2 suites` passed. Log: `Reports/Logs/test-timeline-segment-touch-selection-focused.log`.
- Runtime behavior: touching a timeline subtitle segment now immediately selects it even before the location-based settled tap path runs; the existing settled tap path still keeps playhead sync behavior.
- Help coverage: Timeline Help now says touching a timeline subtitle segment selects it immediately.
- UI evidence: direct simulator smoke against `tile.subtitle_segment.*` remained flaky in the accessibility tree, so rerun logs were kept as exploratory-only evidence: `Reports/Logs/ui-test-timeline-segment-touch-selection-smoke.log`, `Reports/Logs/ui-test-timeline-segment-touch-selection-smoke-rerun.log`, `Reports/Logs/ui-test-timeline-segment-touch-selection-smoke-rerun2.log`.
- Queue effect: the top unchecked queue item still stays `Apple Developer Program 유료 계정 활성화 확인`.

## Previous Result

- Date: 2026-05-29
- Scope: `Go to Frame` now dismisses only from outside taps and no longer shows a visible `Cancel` button.
- Result: `VideoFrameJumpPopupView` keeps the existing dimmed-background restore path but removes the visible `Cancel` action from the footer, so the popup now presents only `OK` while outside tap remains the sole cancel/dismiss affordance. The top unchecked queue item remains the Phase 10 `Apple Developer Program` activation check.
- App version baseline: `00.00.01`

## Commands And Evidence

### Go To Frame Outside-Dismiss Only

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests > Reports/Logs/test-go-to-frame-outside-dismiss-focused.log 2>&1
Scripts/capture_simulator_snapshot.sh
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `26 tests in 2 suites` passed. Log: `Reports/Logs/test-go-to-frame-outside-dismiss-focused.log`.
- Runtime behavior: `Go to Frame` now shows only `OK`. Tapping the dimmed background still restores the original frame and dismisses the popup, so outside tap is the only cancel path.
- Help coverage: Video Player Help now says to tap the dimmed background to restore the original frame before the popup opened.
- Snapshot: forced simulator snapshot added at `Reports/Snapshots/latest_go_to_frame_outside_dismiss_app.png`. Log: `Reports/Logs/snapshot-go-to-frame-outside-dismiss.log`.
- Queue effect: the top unchecked queue item still stays `Apple Developer Program 유료 계정 활성화 확인`.

## Previous Result

- Date: 2026-05-28
- Scope: the top-row subtitle editor scrollbar and left/right split handle now use separate columns so the order stays `subtitle editor -> scrollbar -> handle -> video player`.
- Result: `EditorPadLandscapeLayout` now reserves a dedicated `12pt` split-handle column between the subtitle editor and video player. The subtitle editor frame ends before that column, the video player starts after it, and the scrollbar overlay stays inside the editor frame instead of sharing pixels with the gray handle. The top unchecked queue item remains the Phase 10 `Apple Developer Program` activation check.
- App version baseline: `00.00.01`

## Commands And Evidence

### Top-Row Scrollbar And Split-Handle Separation

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/EditorWidgetLayoutTests > Reports/Logs/test-editor-layout-scrollbar-handle-separation-focused.log 2>&1
Scripts/capture_simulator_snapshot.sh
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `14 tests in 1 suite` passed. Log: `Reports/Logs/test-editor-layout-scrollbar-handle-separation-focused.log`.
- Runtime behavior: the left/right split handle now owns its own reserved column between the subtitle editor and video player, so the top row reads left to right as editor content, editor scrollbar, gray split handle, then video player without overlap.
- Help coverage: unchanged. This batch changes geometry ownership only.
- Snapshot: forced simulator snapshot added at `Reports/Snapshots/latest_editor_layout_scrollbar_handle_separation_app.png`. Log: `Reports/Logs/snapshot-editor-layout-scrollbar-handle-separation.log`.
- Queue effect: the top unchecked queue item still stays `Apple Developer Program 유료 계정 활성화 확인`.

## Previous Result

- Date: 2026-05-28
- Scope: subtitle style popup now keeps one stable frame across tabs and dismisses only from outside taps, without a visible `Cancel` button.
- Result: `SubtitleStylePopupView` now uses a fixed popup width/height plus a fixed-height tab-content viewport, so switching Text / Effect / Background does not resize the panel. The visible `Cancel` button was removed, and outside-tap dismiss remains the only cancel path. The top unchecked queue item remains the Phase 10 `Apple Developer Program` activation check.
- App version baseline: `00.00.01`

## Commands And Evidence

### Subtitle Style Popup Stable Frame And Outside-Tap Dismiss

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/HelpContentTests > Reports/Logs/test-trackpad-special-area-whole-box-focused.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testTrackpadSpecialAreaWholeBoxTogglesPlaybackState > Reports/Logs/ui-test-trackpad-special-area-whole-box-smoke.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `15 tests in 1 suite` passed. Log: `Reports/Logs/test-trackpad-special-area-whole-box-focused.log`.
- UI smoke: `TEST SUCCEEDED`; `1 test` passed. Log: `Reports/Logs/ui-test-trackpad-special-area-whole-box-smoke.log`.
- Runtime behavior: `TrackpadSpecialTouchAreaView` now places a full-rect overlay button across the whole boxed special area. The centered play/pause icon stays as the affordance, but the left and right blank regions inside the same box now trigger the identical playback toggle.
- Help coverage: Timeline Help now says to tap anywhere inside the boxed special touch area, not only the icon.
- Snapshot: none added. This batch changes hit-target ownership without introducing a meaningful static visual delta.
- Queue effect: the top unchecked queue item still stays `Apple Developer Program 유료 계정 활성화 확인`.

## Previous Result

- Date: 2026-05-28
- Scope: the shared timeline/global-canvas duration now follows the longer of the video or subtitle content, with blank waveform tails past media end and trailing silence rows when the video runs longer.
- Result: `ContentViewModel` now publishes one `timelineTotalFrames` seam that every timeline surface shares. If subtitles run past the video, the lower timeline and global canvas keep extending to the subtitle end while the waveform stops at the real media boundary and leaves the rest blank. If the video runs longer than the last subtitle, the subtitle editor and timeline now synthesize a trailing silence row for the media-only tail. The top unchecked queue item remains the Phase 10 `Apple Developer Program` activation check.
- App version baseline: `00.00.01`

## Commands And Evidence

### Longer-Of-Video-Or-Subtitle Timeline Duration

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/SubtitleGlobalCanvasSnapshotTests -only-testing:iPadSubtitleEditorTests/WaveformVisibleRegionLayoutTests -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/test-timeline-length-waveform-tail-focused.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testEditorAutomationIdentifiersExist > Reports/Logs/ui-test-timeline-length-waveform-tail-smoke.log 2>&1
PRELOAD_LOCAL_FIXTURE_SRT=Reports/Fixtures/subtitle_longer_than_video_65s.srt SNAPSHOT_PATH=Reports/Snapshots/latest_timeline_length_waveform_tail.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_timeline_length_waveform_tail_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-timeline-length-waveform-tail.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `188 tests in 5 suites` passed. Log: `Reports/Logs/test-timeline-length-waveform-tail-focused.log`.
- UI smoke: `TEST SUCCEEDED`; `1 test` passed. Log: `Reports/Logs/ui-test-timeline-length-waveform-tail-smoke.log`.
- Runtime behavior: `ContentViewModel.timelineTotalFrames` and `timelineDurationFrameTime` now act as the shared longer-of-video/subtitle seam. Subtitle editor rows and timeline rows use that duration, so videos longer than the subtitle set append a trailing silence segment, while subtitles longer than the video keep extending the subtitle track/global canvas without inventing extra waveform media. `WaveformVisibleRegionLayout` clips detailed waveform drawing to the real video range inside the larger timeline viewport so the subtitle-only tail stays blank.
- Help coverage: Timeline/global-canvas Help now explains the longer-of-video/subtitle duration rule, the blank waveform tail after media end, and the synthesized trailing silence row for media-only tails.
- Snapshot: `Reports/Snapshots/latest_timeline_length_waveform_tail_app.png`. Log: `Reports/Logs/snapshot-timeline-length-waveform-tail.log`.

## Previous Result

- Date: 2026-05-28
- Scope: same-folder subtitle/video pairing on iPad now uses a startup folder-access prompt plus persisted folder bookmarks instead of depending only on the selected file scope.
- Result: a fresh Home launch now asks for folder access with `Allow Folder Access`, and the approved folder bookmark is stored and reopened on later launches. That folder scope now backs same-folder same-name subtitle/video pairing on iPad, while successful import-time directory scopes are also persisted so later launches can avoid asking again. The top unchecked queue item remains the Phase 10 `Apple Developer Program` activation check.
- App version baseline: `00.00.01`

## Commands And Evidence

### Startup Folder Access Pairing

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/CompanionFolderAccessStoreTests -only-testing:iPadSubtitleEditorTests/PairedFileResolverTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/importingSingleSRTLoadsSameNamedVideoCompanion -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/importingSingleVideoLoadsSameNamedSRTCompanion -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/importingSingleSRTLoadsSameNamedUppercaseVideoCompanion -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/launchPromptsForCompanionFolderAccessWhenNoFolderPermissionExists -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/launchSkipsCompanionFolderPromptWhenFolderPermissionAlreadyExists -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/grantingCompanionFolderAccessUpdatesStatusAndPersistsBookmark -only-testing:iPadSubtitleEditorTests/AppUIStringsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/test-folder-access-pairing-focused.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testStartupFolderAccessPromptAppearsOnFreshLaunch -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testHomeExitButtonTerminatesApp > Reports/Logs/ui-test-folder-access-pairing-smoke.log 2>&1
FORCE_STARTUP_FOLDER_ACCESS_PROMPT=1 PRELOAD_LOCAL_FIXTURE_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_startup_folder_access_prompt.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_startup_folder_access_prompt_app.png Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-startup-folder-access-prompt.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `39 tests in 4 suites` passed. Log: `Reports/Logs/test-folder-access-pairing-focused.log`.
- UI smoke: `TEST SUCCEEDED`; `2 tests` passed. Log: `Reports/Logs/ui-test-folder-access-pairing-smoke.log`.
- Runtime behavior: `CompanionFolderAccessStore` now persists folder bookmarks separately from recent-project bookmarks, `ContentViewModel` can prompt for startup folder approval on a fresh Home launch, keeps active folder scopes open across relaunch, and stores any real directory scope that successfully opens during import so later same-folder pairing can reuse it. `ContentView` now presents a dedicated folder picker for this access path. `PairedFileResolver` remains the same-name matcher, but it now benefits from a durable folder scope on real devices instead of relying only on the selected-file scope.
- Help coverage: Open Files Help now explains the one-time folder approval step and that the folder scope exists only to support same-folder pairing.
- Snapshot: `Reports/Snapshots/latest_startup_folder_access_prompt_app.png`. Log: `Reports/Logs/snapshot-startup-folder-access-prompt.log`.

## Previous Result

- Date: 2026-05-28
- Scope: diamond handles now appear only on truly attached subtitle boundaries and stay hidden across silence gap rows.
- Result: separated subtitle segments no longer inherit attached-diamond chrome just because a silence gap touches them frame-to-frame; only real subtitle-to-subtitle boundaries keep the diamond. The top unchecked queue item remains the Phase 10 `Apple Developer Program` activation check.
- App version baseline: `00.00.01`

## Commands And Evidence

### Attached-Only Diamond Visibility

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests | tee Reports/Logs/test-diamond-attached-only-gap-focused.log
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_diamond_attached_only_gap_hidden.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_diamond_attached_only_gap_hidden_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh | tee Reports/Logs/snapshot-diamond-attached-only-gap-hidden.log
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `50 tests in 1 suite` passed. Log: `Reports/Logs/test-diamond-attached-only-gap-focused.log`.
- Runtime behavior: `SubtitleBoundaryAdjustment.isBoundaryAttached(...)` now requires the adjacent row to be a real subtitle row instead of a silence gap row, so `attachedBoundaryHandleKeys` no longer lights diamonds across gap rows while preserving the existing attached-subtitle render path.
- New regression coverage: `attachedBoundaryHandleKeysDoNotShowDiamondsAcrossGapRows()` and `isAttachedBoundaryReturnsFalseWhenNeighborRowIsGap()` lock the gap-row case in `SubtitleTimelineRowsTests`.
- Snapshot: `Reports/Snapshots/latest_diamond_attached_only_gap_hidden_app.png`. Log: `Reports/Logs/snapshot-diamond-attached-only-gap-hidden.log`.

## Previous Result

- Date: 2026-05-28
- Scope: subtitle editor time tags now start at the minimum safe left inset without breaking the selection chrome.
- Result: subtitle rows and silence rows now render their time tags with `rowContentLeadingPadding = 0` and a tighter `selectionSafeHorizontalInset = 2`, so the gutter sits visibly closer to the left edge while remaining stable for glyph rendering and row-selection chrome. The next top unchecked queue item is now `UX-2026-05-28-10`.
- App version baseline: `00.00.01`

## Commands And Evidence

### Subtitle Time-Tag Leading Margin

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleEditorPanelLayoutMetricsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests > Reports/Logs/test-time-tag-leading-margin-focused.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testEditorAutomationIdentifiersExist > Reports/Logs/ui-test-time-tag-leading-margin-smoke.log 2>&1
SNAPSHOT_PATH=Reports/Snapshots/latest_time_tag_leading_margin.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_time_tag_leading_margin_app.png Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-time-tag-leading-margin.log 2>&1
git diff --check
```

- Desktop reference: `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/editor/ux/timestamp_area.py` was rechecked, and the mobile gutter now matches the same left-packed scanning feel while keeping iOS-safe chrome insets.
- Focused tests: `TEST SUCCEEDED`; `22 tests in 2 suites` passed. Log: `Reports/Logs/test-time-tag-leading-margin-focused.log`.
- UI smoke: `TEST SUCCEEDED`; `1 test` passed on rerun after an initial concurrent-build `build.db` lock. Log: `Reports/Logs/ui-test-time-tag-leading-margin-smoke.log`.
- Behavior: `SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding` is now `0` and `selectionSafeHorizontalInset` is now `2`, which moves subtitle-row and silence-row time tags to the minimum safe left inset without breaking the selection stroke/fill contract.
- Snapshot: `Reports/Snapshots/latest_time_tag_leading_margin_app.png`.

## Previous Result

- Date: 2026-05-28
- Scope: selected subtitle editor rows now keep readable white content instead of turning fluorescent blue when selected.
- Result: the selected subtitle editor row now keeps its time tags and subtitle text in the normal white/readable color, while selection remains visible through the outer cyan chrome rather than row-text recoloring. The next top unchecked queue item is now `UX-2026-05-28-33`.
- App version baseline: `00.00.01`

## Commands And Evidence

### Selected Subtitle Editor Text Stays White

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleEditorRowColorPolicyTests -only-testing:iPadSubtitleEditorTests/HelpContentTests > Reports/Logs/test-selected-editor-text-white-focused.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testEditorAutomationIdentifiersExist > Reports/Logs/ui-test-selected-editor-text-white-smoke.log 2>&1
Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-selected-editor-text-white.log 2>&1
git diff --check
```

- Desktop reference: `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/editor/ux/subtitle_text_edit.py` keeps selected-row foreground readable and lets selection chrome do the visual emphasis.
- Focused tests: `TEST SUCCEEDED`; `20 tests in 2 suites` passed. Log: `Reports/Logs/test-selected-editor-text-white-focused.log`.
- UI smoke: `TEST SUCCEEDED`; `1 test` passed. Log: `Reports/Logs/ui-test-selected-editor-text-white-smoke.log`.
- Behavior: `SubtitleEditorRowColorPolicy` now separates readable content colors from selection chrome ownership. Selected subtitle editor rows keep their time tags and subtitle text white, while the outer cyan chrome continues to indicate selection.
- Snapshot: `Reports/Snapshots/latest_selected_editor_text_white_app.png`.

## Previous Result

- Date: 2026-05-28
- Scope: the iPad top split layout now removes the video player's unintended right margin.
- Result: when the top banner is present, the video player now reaches the right edge of the editor canvas instead of inheriting a symmetric trailing inset. The filename/info overlay and centered subtitle overlay stay inside the player surface, and the next top unchecked queue item is now `UX-2026-05-28-15`.
- App version baseline: `00.00.01`

## Commands And Evidence

### Video Player Right Margin

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/EditorWidgetLayoutTests > Reports/Logs/test-video-player-right-margin-focused.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testEditorAutomationIdentifiersExist > Reports/Logs/ui-test-video-player-right-margin-smoke.log 2>&1
SNAPSHOT_PATH=Reports/Snapshots/latest_video_player_right_margin.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_video_player_right_margin_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-video-player-right-margin.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `14 tests in 1 suite` passed. Log: `Reports/Logs/test-video-player-right-margin-focused.log`.
- UI smoke: `TEST SUCCEEDED`; `1 test` passed on rerun after one simulator runner crash. Log: `Reports/Logs/ui-test-video-player-right-margin-smoke.log`.
- Behavior: `EditorWidgetLayoutBuilder.makePadLandscapeLayout` now keeps the subtitle editor's leading inset for the ad/banner layout without mirroring that inset onto the player side. The top-row `videoPlayer` widget now consumes the remaining usable width through the right edge, so the player surface no longer leaves a dead trailing band.
- Snapshot: `Reports/Snapshots/latest_video_player_right_margin_app.png`. The app-focused capture shows the player panel reaching the right edge while the bottom-left time/frame badge and bottom-right filename/info overlay stay inside the player.

### Segment Frame-Tick Snap

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/SubtitleSegmentDragPreviewPolicyTests > Reports/Logs/test-segment-frame-tick-snap-focused.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testEditorAutomationIdentifiersExist > Reports/Logs/ui-test-segment-frame-tick-snap-smoke.log 2>&1
SNAPSHOT_PATH=Reports/Snapshots/latest_segment_frame_tick_snap.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_segment_frame_tick_snap_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-segment-frame-tick-snap.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `19 tests in 2 suites` passed. Log: `Reports/Logs/test-segment-frame-tick-snap-focused.log`.
- UI smoke: `TEST SUCCEEDED`; `1 test` passed. Log: `Reports/Logs/ui-test-segment-frame-tick-snap-smoke.log`.
- Behavior: `TimelineViewportLayout.viewportX(frame:totalFrames:)` is now the shared frame-to-screen mapping seam for the ruler, fallback ruler, subtitle segment blocks, and playhead. `TimelineRulerView` and `WaveformFallbackTimelineView` no longer rebuild x positions from an integerized visible-frame start, so fractional manual pan in zoomed states keeps ticks and moved subtitle segments on the same frame grid.
- Snapshot: `Reports/Snapshots/latest_segment_frame_tick_snap_app.png`. The app-focused capture preserves the zoomed timeline and ruler while using the same content-offset-aligned mapping source underneath.

- Scope: accidental two-finger Undo is now suppressed once touch-widget pinch zoom intent is confirmed.
- Result: the touch widget now opens a short suppression window the moment pinch mode begins, so fast two-finger zoom no longer leaks into the window-level Undo tap recognizer. Intentional two-finger Undo still works outside that pinch-confirmed session, and three-finger Redo is unchanged.
- App version baseline: `00.00.01`

## Commands And Evidence

### Touch-Widget Pinch-To-Undo Guard

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/EditorMultiFingerUndoRedoGesturePolicyTests -only-testing:iPadSubtitleEditorTests/TimelineTrackpadGesturePolicyTests -only-testing:iPadSubtitleEditorTests/HelpContentTests > Reports/Logs/test-pinch-undo-guard-focused.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testEditorAutomationIdentifiersExist > Reports/Logs/ui-test-pinch-undo-guard-smoke.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `25 tests in 3 suites` passed. Log: `Reports/Logs/test-pinch-undo-guard-focused.log`.
- UI smoke: `TEST SUCCEEDED`; `1 test` passed. Log: `Reports/Logs/ui-test-pinch-undo-guard-smoke.log`.
- Behavior: `EditorMultiFingerUndoRedoGestureSuppression` now opens a short suppression window when `TimelineTrackpadView` enters pinch mode. `EditorMultiFingerUndoRedoGestureLayer` checks that state both before the tap recognizer begins and again before firing Undo/Redo callbacks, which prevents a pinch-confirmed two-finger session from accidentally calling Undo while keeping intentional two-finger Undo and three-finger Redo available outside that window.
- Snapshot: none added. This batch changes touch-session ownership rather than a stable visible surface.

## Previous Result

- Date: 2026-05-28
- Scope: video player transport moved to the footer, and player metadata moved inside the player surface.
- Result: `<< < Play > >>` now live on the footer right instead of under the player. The time/frame badge now sits inside the player bottom-left, and the filename/info tap target now sits inside the player bottom-right while keeping truncation and Video Info access.
- App version baseline: `00.00.01`

## Commands And Evidence

### Player Footer Transport And In-Player Metadata

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/HelpContentTests > Reports/Logs/test-player-footer-layout-focused.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testEditorAutomationIdentifiersExist > Reports/Logs/ui-test-player-footer-layout-single.log 2>&1
SNAPSHOT_PATH=Reports/Snapshots/latest_player_footer_transport.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_player_footer_transport_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-player-footer-transport.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `15 tests in 1 suite` passed. Log: `Reports/Logs/test-player-footer-layout-focused.log`.
- UI smoke: `TEST SUCCEEDED`; `1 test` passed. Log: `Reports/Logs/ui-test-player-footer-layout-single.log`.
- Behavior: `VideoPlayerPanelView` now keeps the player surface clean and renders the frame-jump badge as a bottom-left in-player overlay plus the Video Info tap target as a bottom-right in-player overlay. `BottomMenuBarView` now owns the footer-right transport cluster and reuses the existing playback actions and accessibility IDs.
- Help/tests: Video Player Help now says the footer transport controls own playback while the player bottom-left badge and bottom-right info area stay inside the surface.
- Snapshot: `Reports/Snapshots/latest_player_footer_transport_app.png`. The app-focused capture shows the footer-right transport controls plus the in-player badge and filename/info overlays.

## Previous Result

- Date: 2026-05-28
- Scope: selected subtitle segment `Move` now performs live clip-style single/multi move with reflow.
- Result: after long-press selection, choosing `Move` turns the selected single subtitle or multi-subtitle range into one clip block. Dragging any selected subtitle moves the whole block with durations/internal spacing preserved, shows a fluorescent-purple insertion cursor when the moved block edge snaps to another subtitle edge, and reflows surrounding subtitles plus the subtitle editor ordering on drop.
- App version baseline: `00.00.01`

## Commands And Evidence

### Long-Press Selection Action Popup

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSelectionActionStateTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests > Reports/Logs/test-segment-selection-popup-focused.log 2>&1
FORCE_SEGMENT_SELECTION_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_segment_selection_popup.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_segment_selection_popup_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-segment-selection-popup.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `174 tests in 5 suites` passed. Log: `Reports/Logs/test-segment-selection-popup-focused.log`.
- Behavior: `SubtitleSegmentSelectionActionState` now resolves anchor, dragged range, target direction, and popup action enablement from long-press drag distance and frame position. `VideoTimelinePanels` renders the whole selected range with fluorescent-red borders during drag and while the popup is open, while `TouchWidgetPopupViews` now shows `Merge`, `Overwrite`, `Move`, and `Delete`.
- Help/tests: Timeline and Merge Help now describe fluorescent-red range selection plus the new four-action popup. `SubtitleSegmentSelectionActionStateTests`, `ContentViewModelTests`, `HelpContentTests`, and `AppUIStringsTests` pin range resolution, merge/overwrite/delete commits, help copy, and popup labels together.
- Snapshot: `Reports/Snapshots/latest_segment_selection_popup_app.png`. The app-focused capture shows the new four-action touch-widget popup over the subtitle track.

## Previous Result

- Date: 2026-05-28
- Scope: detached arrow magnet-attach now moves only the current subtitle; neighbor durations stay untouched until the drag crosses into real overwrite territory.
- Result: single-edge arrow drag is now split into three paths. Detached gap-closing shifts only the dragged subtitle while preserving its duration, attached edges still push the touching neighbor, and true overlap crossing still trims or deletes covered subtitles. Help/codemap/docs now describe the split between gap-closing snap and overwrite behavior.
- App version baseline: `00.00.01`

## Commands And Evidence

### Arrow Gap Closing Without Neighbor Auto-Trim

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests > Reports/Logs/test-arrow-gap-closing-focused.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `155 tests in 3 suites` passed. Log: `Reports/Logs/test-arrow-gap-closing-focused.log`.
- Behavior: `SubtitleBoundaryDragging` now routes detached single-edge gap closing through a current-only shift path before the older overwrite trimming logic. Current subtitle duration stays fixed while the gap closes, and the previous or next subtitle timing does not change unless the drag actually crosses that neighbor boundary.
- Help/tests: Timeline Help now says detached arrow gap closing moves only the current subtitle, while pushing an already attached arrow still moves the neighbor and deeper crossing still opens overwrite/merge proposals. `SubtitleTimelineRowsTests`, `ContentViewModelTests`, and `HelpContentTests` cover the detached-attach, attached-push, and overwrite regression paths together.
- Snapshot: not added; this batch changes drag semantics rather than a stable static surface.

## Previous Result

- Date: 2026-05-28
- Scope: pad-landscape layout resize now uses two rectangular split handles instead of the old corner circle.
- Result: the corner circle and armed pink state are gone. A vertical gray handle between the subtitle editor and video player now owns left-right split resize, and a horizontal gray handle at the bottom center of the subtitle editor now owns subtitle-versus-timeline height resize. Only the actual handle rectangles start resize, so nearby ruler/playhead/canvas drags keep their original gestures.
- App version baseline: `00.00.01`

## Commands And Evidence

### Rectangular Split Handles

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/EditorWidgetLayoutTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests > Reports/Logs/test-editor-layout-split-handles-focused.log 2>&1
SNAPSHOT_PATH=Reports/Snapshots/latest_editor_layout_split_handles.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_editor_layout_split_handles_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-editor-layout-split-handles.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `36 tests in 3 suites` passed. Log: `Reports/Logs/test-editor-layout-split-handles-focused.log`.
- Behavior: `EditorCanvasView` now overlays `EditorLayoutSplitHandleLayer` instead of the old armed corner control. `EditorWidgetLayout` exposes separate hit regions, centers, and clamp math for the vertical subtitle/video split handle and the horizontal subtitle/timeline split handle.
- Help/tests: Help, codemap, file-structure notes, and automation logging now describe the two-handle layout instead of the removed corner-arm flow. `EditorWidgetLayoutTests`, `HelpContentTests`, and `AppUIStringsTests` pin the new geometry and copy.
- Snapshot: `Reports/Snapshots/latest_editor_layout_split_handles_app.png`. The app-focused capture shows the always-visible vertical gray split handle on the editor/player seam and the horizontal gray split handle above the ruler.

## Previous Result

- Date: 2026-05-28
- Scope: touch-widget first touch now closes subtitle text editing and dismisses the keyboard before any trackpad gesture begins.
- Result: when subtitle editor text edit or timeline subtitle text edit is active, the trackpad surface consumes the first touch sequence for edit-end + keyboard dismiss only. The same touch no longer falls through into pan, pinch, or playhead movement, and normal trackpad gestures resume on the next touch.
- App version baseline: `00.00.01`

## Commands And Evidence

### Trackpad Edit Dismiss

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TimelineTrackpadGesturePolicyTests -only-testing:iPadSubtitleEditorTests/HelpContentTests > Reports/Logs/test-trackpad-edit-dismiss-focused.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testTrackpadTapDismissesSubtitleEditorTextEditing > Reports/Logs/ui-test-trackpad-edit-dismiss-single.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `22 tests in 2 suites` passed. Log: `Reports/Logs/test-trackpad-edit-dismiss-focused.log`.
- Behavior: `TimelineTrackpadView` now asks the editor focus owner whether the touch should be consumed for edit dismiss before pan/pinch/playhead gesture routing starts. `EditorCanvasView` closes both subtitle-editor and timeline inline text edit states, then sends `resignFirstResponder` so the keyboard drops immediately.
- Help/tests: Help now says that if text editing is already open, the first tap on the trackpad only closes that edit and dismisses the keyboard. `TimelineTrackpadGesturePolicyTests` covers both editor focus paths and the lingering focus-ID teardown case.
- UI proof limitation: exploratory XCUITest proof is intentionally kept as a limitation log at `Reports/Logs/ui-test-trackpad-edit-dismiss-single.log` because the custom touch-surface/keyboard layout does not expose a stable accessibility target for the trackpad area in simulator automation. This batch relies on focused logic tests plus the direct owner-path code review instead of claiming a flaky UI pass.
- Snapshot: not added; the behavior changes touch routing rather than a deterministic static surface.

## Previous Result

- Date: 2026-05-28
- Scope: magnet attach changed-marker ownership now keeps fluorescent-pink time tags only on subtitles whose actual length changed.
- Result: unsaved timing tracking and pink timing-highlight ownership are now separated. Position-only move/reflow rows still count as timing edits internally, but they no longer turn the time tag fluorescent pink; only real subtitle length changes do.
- App version baseline: `00.00.01`

## Commands And Evidence

### Magnet Attach Changed Marker Ownership

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleUnsavedChangeStateTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests > Reports/Logs/test-magnet-changed-marker-focused.log 2>&1
FORCE_UNSAVED_CHANGE_MARKERS=1 SNAPSHOT_PATH=Reports/Snapshots/latest_magnet_changed_marker.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_magnet_changed_marker_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh > Reports/Logs/snapshot-magnet-changed-marker.log 2>&1
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `117 tests in 3 suites` passed. Log: `Reports/Logs/test-magnet-changed-marker-focused.log`.
- Behavior: `SubtitleUnsavedChangeState` now distinguishes general unsaved timing edits from the narrower set of subtitles that deserve a fluorescent-pink time-tag highlight. Position-only reflow stays out of the pink marker set, while real duration changes and new rows still highlight.
- Help/tests: Help now describes pink time tags as `actual length changes`, and focused tests cover duration change, position-only reflow, attached-trim ownership, and tolerance noise.
- Snapshot: `Reports/Snapshots/latest_magnet_changed_marker_app.png`. The forced marker preview moves one row without changing its length, changes the length of the next row, and edits the text of a third row so the final image shows neutral / pink / yellow ownership side by side.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-02G` corner layout handle tap-to-arm resize and save-position removal.
- Result: `Save Current Position` and persisted split restore were removed. The compact `15pt` gray corner handle now arms into fluorescent pink on tap, only then accepts drag for layout resize, and returns to gray inactive as soon as the drag lifts so other touches do not trigger resize.
- App version baseline: `00.00.01`

## Commands And Evidence

### Corner Handle Tap-To-Arm

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/EditorWidgetLayoutTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests 2>&1 | tee Reports/Logs/test-editor-layout-armed-focused.log
FORCE_EDITOR_LAYOUT_ARMED=1 SNAPSHOT_PATH=Reports/Snapshots/latest_editor_layout_corner_menu.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_editor_layout_corner_menu_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-editor-layout-armed.log
```

- Focused tests: `TEST SUCCEEDED`; `130 tests in 4 suites` passed across `EditorWidgetLayoutTests`, `HelpContentTests`, `AppUIStringsTests`, and `ContentViewModelTests`.
- Interaction change: the handle no longer exposes menu/save behavior, runtime layout persistence was removed, and only the armed pink handle accepts the resize drag.
- Snapshot: `Reports/Snapshots/latest_editor_layout_corner_menu_app.png` shows the compact fluorescent-pink armed handle state. Log: `Reports/Logs/snapshot-editor-layout-armed.log`.
- Device: not rerun for this slice; the proof path stays focused XCTest + simulator snapshot because this is a narrow local interaction change.

## Previous Result

- Date: 2026-05-27
- Scope: Phase 10 TestFlight export blocker rerun from the current archive state.
- Result: the App Store export path is still blocked by Apple account/profile readiness rather than by application code. A rerun with `ALLOW_PROVISIONING_UPDATES=1` failed at `exportArchive No Accounts` plus `No profiles for 'com.soseolgayumossi.iPadSubtitleEditor' were found`, so the next real step is Apple Developer Program activation and Xcode account/provider setup.
- App version baseline: `00.00.01`

## Commands And Evidence

### TestFlight Export Rerun

```bash
ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh 2>&1 | tee Reports/Logs/testflight-export-rerun.log
```

- Export result: `** EXPORT FAILED **`
- Exact blocker: `exportArchive No Accounts` and `No profiles for 'com.soseolgayumossi.iPadSubtitleEditor' were found`
- Interpretation: release archive presence is not the current problem; the missing external state is Apple Developer Program/Xcode account/provider/profile readiness.
- Snapshot: not applicable.
- Device: not applicable for this export-only rerun.

- Date: 2026-05-27
- Scope: Phase 10 Support URL, Marketing URL, and publishable privacy-policy preparation.
- Result: the repo now contains host-agnostic draft content for the future Marketing URL, Support URL, and Privacy Policy page. This batch does not claim that the URLs are live yet; it prepares the page copy and path plan while keeping the action item open until the owner chooses the public host/domain and final support contact.
- App version baseline: `00.00.01`

## Commands And Evidence

### Support And Marketing Draft Checks

```bash
bash -lc 'set -e; test -f Docs/SUPPORT_MARKETING_URL_DRAFT.md; test -f Docs/PRIVACY_POLICY_DRAFT.md; rg -q "public host" Docs/SUPPORT_MARKETING_URL_DRAFT.md; rg -q "owner-support-email-or-form-url" Docs/SUPPORT_MARKETING_URL_DRAFT.md Docs/PRIVACY_POLICY_DRAFT.md; rg -q "Data Not Collected" Docs/APP_PRIVACY_DRAFT.md; printf "support_marketing_docs=ok\nprivacy_policy_draft=ok\n"' | tee Reports/Logs/support-marketing-doc-check.log
Scripts/list_test_devices.sh | tee Reports/Logs/device-list-phase10-support.log
git diff --check
```

- Doc checks: `support_marketing_docs=ok` and `privacy_policy_draft=ok`.
- Device readiness: connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` and connected iPhone `C44AF739-127D-572D-AD83-417C7E879045` both currently report `unavailable`, so no new install or manual device QA could run in this batch.
- Snapshot: not added; this batch only prepares public-page and submission-support documents.
- Device: blocked for now by current physical-device availability state, not by a build failure.

## Previous Result

- Date: 2026-05-27
- Scope: Phase 10 App Store metadata, App Privacy, and review-note preparation.
- Result: the current submission metadata is now fixed as `Taption`, bundle ID `com.soseolgayumossi.iPadSubtitleEditor`, SKU `taption-ios-001`, category `Photo & Video`, age rating `4+`, pricing `Free`, and current App Privacy label `Data Not Collected`. The simulator build product was checked directly so the bundle display name now matches the public App Store name.
- App version baseline: `00.00.01`

## Commands And Evidence

### App Store Metadata Focused Validation

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/AppStoreProductPageCopyTests 2>&1 | tee Reports/Logs/test-app-store-metadata-focused.log
BUILD_SETTINGS=$(xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -showBuildSettings)
TARGET_BUILD_DIR=$(printf '%s\n' "$BUILD_SETTINGS" | awk -F' = ' '/TARGET_BUILD_DIR =/ {print $2; exit}')
FULL_PRODUCT_NAME=$(printf '%s\n' "$BUILD_SETTINGS" | awk -F' = ' '/FULL_PRODUCT_NAME =/ {print $2; exit}')
/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$TARGET_BUILD_DIR/$FULL_PRODUCT_NAME/Info.plist"
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$TARGET_BUILD_DIR/$FULL_PRODUCT_NAME/Info.plist"
Scripts/validate_version.sh
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `5 tests in 1 suite` passed for `AppStoreProductPageCopyTests`.
- Built-app metadata: the simulator `Info.plist` now reports `CFBundleDisplayName = Taption` and `CFBundleIdentifier = com.soseolgayumossi.iPadSubtitleEditor`.
- Docs/readback: `Docs/APP_STORE_COPY_DRAFT.md`, `Docs/APP_PRIVACY_DRAFT.md`, `Docs/TESTFLIGHT_SETUP.md`, `Docs/TESTING_DELIVERY.md`, `CODEMAP.md`, and `Docs/MOBILE_RELEASE_ROADMAP.md` now agree on the current submission metadata and privacy boundary.
- Snapshot: not added; this batch changes release metadata and documentation rather than a visible in-app layout.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `00.00.01` release-prep code review, release-note refresh, and broad unit regression pass.
- Result: the current release docs and repo router now match the actual `00.00.01` app surface, and the stale version regression in `iPadSubtitleEditorTests.swift` was fixed so the full `iPadSubtitleEditorTests` target is green again. This batch did not change the runtime feature set; it tightened release accuracy, version consistency, and restart safety for the next session.
- App version baseline: `00.00.01`

## Commands And Evidence

### Release Prep Broad Regression

```bash
Scripts/validate_version.sh
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests 2>&1 | tee Reports/Logs/test-release-full-unit.log
git diff --check
```

- Version gate: `Version OK: 00.00.01`.
- Full unit target: `TEST SUCCEEDED`; `436 tests in 68 suites` passed across the current `iPadSubtitleEditorTests` target after updating the stale `00.00.00` expectation in `iPadSubtitleEditorTests.swift`.
- Docs/readback: `README.md`, `RELEASE_v00.00.01.md`, and repo-root `docs/HANDOFF.md` / `docs/PROJECT_STATE.md` / `docs/FEATURE_REGISTRY.md` / `docs/ARCHITECTURE.md` were refreshed to match the current Voice/VAD and release-prep baseline.
- Snapshot: no new snapshot was required for this batch; the current stable release-facing visual proof remains `Reports/Snapshots/latest_voice_live_vad_panel_app.png`.
- Device: not run; connected iPad install is reserved for the final need point.
- Manual UX note: a Computer Use attach attempt could not grab the Simulator window (`cgWindowNotFound`), so the stable UI evidence for this release-prep slice remains XCTest plus forced simulator snapshots from the previous batches.

## Previous Result

- Date: 2026-05-27
- Scope: Phase 9 `standalone BSD WebRTC-family VAD backend로 live detector를 교체/정렬`.
- Result: the live `Voice Capture` path now uses a vendored standalone BSD WebRTC-family VAD subset under `Core/Speech/ThirdParty/libfvad/`, wrapped by `VoiceInputWebRTCVADBridge.h/.c` and `VoiceInputWebRTCVAD.swift`. `VoiceInputLiveVADCapture.swift` converts microphone buffers into mono `int16`, feeds the `WebRTC VAD (BSD)` stream, then still hands the recorded audio to on-device Apple Speech on stop. The existing `VoiceInputVADSegmentMapper` plus `ContentViewModel.applyVoiceInputVADTranscriptions` seam remains unchanged and continues to insert only gap-safe subtitle rows into the current editor.
- App version baseline: `00.00.01`

## Commands And Evidence

### WebRTC Live Microphone Voice Capture

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/VoiceInputLiveVADCaptureTests -only-testing:iPadSubtitleEditorTests/VoiceInputVADSegmentMapperTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests 2>&1 | tee Reports/Logs/test-voice-webrtc-vad-focused.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testVoiceLiveVADPanelAppliesMockDetectedSegments 2>&1 | tee Reports/Logs/ui-test-voice-webrtc-vad-single.log
FORCE_VOICE_LIVE_VAD_PANEL=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_voice_live_vad_panel.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_voice_live_vad_panel_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-voice-webrtc-vad-panel.log
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `126 tests in 5 suites` passed across `VoiceInputLiveVADCaptureTests`, `VoiceInputVADSegmentMapperTests`, `ContentViewModelTests`, `HelpContentTests`, and `AppUIStringsTests`.
- UI smoke: `TEST SUCCEEDED`; `1 UI test` passed for `testVoiceLiveVADPanelAppliesMockDetectedSegments`.
- Behavior: the Voice boundary panel still routes into `Voice Capture`, but the current live path now records microphone audio, converts it to mono `int16`, derives speech windows with `WebRTC VAD (BSD)`, runs on-device Apple Speech transcription on stop, and inserts only overlap-safe generated subtitle rows into the editor.
- Logging: the live detector surface keeps `voice_input_live_vad_started`, `voice_input_live_vad_stopped`, `voice_input_live_vad_applied`, `voice_input_live_vad_failed`, and `voice_input_live_vad_cancelled`; the mapper seam still records `voice_input_vad_segments_applied` or `voice_input_vad_segments_failed` with requested/mapped/inserted/rejected counts.
- Snapshot: `Reports/Snapshots/latest_voice_live_vad_panel_app.png`.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: Phase 9 `live microphone VAD detector를 Voice 흐름에 연결`.
- Result: the new `Voice Capture` panel first established the end-to-end live path and its UI/permission/logging seam. That batch recorded microphone audio, ran a first live detector, handed the stop result into on-device Apple Speech file transcription, and inserted only gap-safe generated subtitle rows through the existing `VoiceInputVADSegmentMapper` and `ContentViewModel.applyVoiceInputVADTranscriptions` seam. The current backend-replacement slice builds directly on that same surface.
- App version baseline: `00.00.01`

## Commands And Evidence

### Live Detector Initial Connection

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/VoiceInputLiveVADCaptureTests -only-testing:iPadSubtitleEditorTests/VoiceInputVADSegmentMapperTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests 2>&1 | tee Reports/Logs/test-voice-live-vad-focused.log
FORCE_VOICE_INPUT_PANEL=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_voice_input_boundary_panel.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_voice_input_boundary_panel_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-voice-input-boundary-panel.log
FORCE_VOICE_LIVE_VAD_PANEL=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_voice_live_vad_panel.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_voice_live_vad_panel_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-voice-live-vad-panel.log
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `124 tests in 5 suites` passed across `VoiceInputLiveVADCaptureTests`, `VoiceInputVADSegmentMapperTests`, `ContentViewModelTests`, `HelpContentTests`, and `AppUIStringsTests`.
- Behavior: the first connected `Voice Capture` path recorded microphone audio, detected spoken ranges during the session, ran on-device Apple Speech transcription on stop, and inserted only overlap-safe generated subtitle rows into the editor.
- Logging: the live detector surface introduced `voice_input_live_vad_started`, `voice_input_live_vad_stopped`, `voice_input_live_vad_applied`, `voice_input_live_vad_failed`, and `voice_input_live_vad_cancelled`, while the mapper seam kept `voice_input_vad_segments_applied` and `voice_input_vad_segments_failed`.
- Snapshots: `Reports/Snapshots/latest_voice_input_boundary_panel_app.png` and `Reports/Snapshots/latest_voice_live_vad_panel_app.png`.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: Phase 9 `VAD segment -> STT -> SubtitleSegment 변환`.
- Result: `Core/Speech/VoiceInputVADSegmentMapper.swift` now converts VAD time ranges plus finalized Apple Speech chunks into non-overlapping `SubtitleSegment` rows that keep the VAD timing and normalized finalized transcript text. `ContentViewModel.applyVoiceInputVADTranscriptions` then inserts only gap-safe generated rows into the current editor state, rejects rows that overlap existing subtitles, renumbers the accepted rows, and records `voice_input_vad_segments_applied` or `voice_input_vad_segments_failed` with requested/mapped/inserted/rejected counts.
- App version baseline: `00.00.01`

## Commands And Evidence

### VAD Segment To Subtitle Seam

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/VoiceInputVADSegmentMapperTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests 2>&1 | tee Reports/Logs/test-voice-vad-segments-focused.log
git diff --check
```

- Focused tests: `TEST SUCCEEDED`; `104 tests in 3 suites` passed across `VoiceInputVADSegmentMapperTests`, `ContentViewModelTests`, and `AppUIStringsTests`.
- Behavior: finalized speech chunks are mapped onto VAD timing windows, empty transcript windows are dropped, mapped rows are trimmed to stay non-overlapping with each other, and editor insertion accepts only rows that still fit into gaps between existing subtitles.
- Logging: successful or partial insertion records `voice_input_vad_segments_applied`, while no-finalized-text and all-overlap paths record `voice_input_vad_segments_failed`.
- Snapshot: not added; this batch changes the internal VAD-to-subtitle mapping seam rather than a visible runtime surface.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: Phase 9 `VAD 없는 첫 버전: 사용자가 버튼으로 임시 세그먼트 경계 생성`.
- Result: the footer `Voice` menu now opens a temporary boundary panel. Users can mark a temporary start boundary, move the playhead, and create a gap-only placeholder subtitle with `Voice input pending`. Overlap and sub-`0.1s` ranges are rejected before creation, and this first pass still does not request Speech Recognition or Microphone permission.
- App version baseline: `00.00.01`

## Commands And Evidence

### Temporary Voice Boundary Placeholder

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/VoiceInputBoundaryDraftStateTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testEditorAutomationIdentifiersExist -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testVoiceBoundaryPanelCreatesTemporarySegment 2>&1 | tee Reports/Logs/test-voice-boundary-focused.log
FORCE_VOICE_INPUT_PANEL=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_voice_input_boundary_panel.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_voice_input_boundary_panel_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-voice-input-boundary-panel.log
```

- Focused tests: `TEST SUCCEEDED`; `113 tests in 4 suites` passed across `VoiceInputBoundaryDraftStateTests`, `ContentViewModelTests`, `HelpContentTests`, and `AppUIStringsTests`.
- UI smoke: `TEST SUCCEEDED`; `2 UI tests` passed for `testEditorAutomationIdentifiersExist` and `testVoiceBoundaryPanelCreatesTemporarySegment`.
- Behavior: the `Voice` footer button opens `Voice Segment`, `Mark Start` stores the temporary boundary at the current playhead, and `Create Segment` inserts a `Voice input pending` subtitle only when the selected range stays in a gap and reaches the minimum duration.
- Logging: successful placeholder creation logs `voice_input_segment_created`, while overlap and minimum-span rejections log `voice_input_segment_creation_failed`.
- Help: `Edit Subtitles` and `Known Limits` now explain the temporary Voice placeholder workflow and state that this first pass still does not record or transcribe audio.
- Snapshot: `Reports/Snapshots/latest_voice_input_boundary_panel_app.png`.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: Phase 8 `자동자막 beta는 Free/Pro 정책을 별도 결정`.
- Result: current builds keep Apple Speech auto-caption beta hidden for both Free and Remove Ads, `Remove Ads` stays ad-removal-only, and the future beta is documented as a separate `Pro` feature rather than part of `Remove Ads`. Monetization policy, Help, App Store review notes, roadmap, and planning docs now align on the same boundary.
- App version baseline: `00.00.01`

## Commands And Evidence

### Apple Speech Auto-Caption Free And Pro Policy

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/MonetizationStateTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppStoreProductPageCopyTests 2>&1 | tee Reports/Logs/test-speech-auto-caption-policy-focused.log
```

- Focused tests: `TEST SUCCEEDED`; `30 tests in 3 suites` passed across `MonetizationStateTests`, `HelpContentTests`, and `AppStoreProductPageCopyTests`.
- Monetization policy: `SpeechAutoCaptionMonetizationPolicy` now records that the current build does not expose the beta to Free or Remove Ads, `includedInRemoveAds` stays `false`, and the future tier is `pro`.
- Help and review notes: `Free and Pro`, `Known Limits`, App Store review notes, and the Apple Speech planning docs now all state that the beta is a future separate `Pro` feature rather than a `Remove Ads` entitlement.
- Snapshot: not added; this batch changes policy/docs/tests rather than a visible runtime surface.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-02C` trackpad one-finger pan playhead follow.
- Result: when one-finger trackpad pan changes the focused subtitle, the editor selection still follows the focus row and the playhead now snaps to that subtitle start frame instead of staying parked on the previous frame. File-edge pinned focus uses the same rule.
- App version baseline: `00.00.01`

## Commands And Evidence

### Trackpad Focus Playhead Follow

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/test-trackpad-playhead-follow-focused.log
xcodebuild build -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' 2>&1 | tee Reports/Logs/build-trackpad-playhead-follow-manual.log
SIMCTL_CHILD_AISS_PRELOAD_LOCAL_FIXTURE=1 SIMCTL_CHILD_AISS_DISABLE_PLAYER_FOR_UI_TESTS=1 SIMCTL_CHILD_AISS_MAX_PRELOAD_SEGMENTS=40 SIMCTL_CHILD_AISS_PRELOAD_VIDEO_PATH=/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4 SIMCTL_CHILD_AISS_PRELOAD_SRT_PATH=/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt SIMCTL_CHILD_AISS_AUTOMATION_LOG_PATH=/Users/u_mo_c/Documents/ipad Subtitle Editor/iPadSubtitleEditor/Reports/Logs/manual-trackpad-playhead-follow-events.jsonl xcrun simctl launch --terminate-running-process booted com.soseolgayumossi.iPadSubtitleEditor 2>&1 | tee Reports/Logs/manual-trackpad-playhead-follow-launch.log
```

- Focused tests: `TEST SUCCEEDED`; `100 tests in 2 suites` passed, including the new `ContentViewModelTests` regression that trackpad viewport focus now moves the playhead to the target subtitle start frame and avoids reseeking when it is already aligned there.
- Scope boundary: the global canvas scrub path keeps its existing target-frame preview behavior; only the one-finger trackpad focus path was promoted to subtitle-start sync.
- Help: `Timeline` now explains that one-finger trackpad pan snaps the playhead to each newly focused subtitle start frame, including the file-edge walking case.
- Manual simulator inspection: the fixture-loaded app was relaunched and inspected live in Simulator. Click interactions were confirmed, but direct computer-use drag on the Simulator surface remained unreliable for this trackpad-only behavior, so the stable evidence for this batch is the focused test log plus the desktop-reference code-path match.
- Snapshot: not added; this batch changes interaction behavior rather than a stable visual surface.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-02E` editor/player/ruler corner layout handle and saved split position.
- Result: historical first-pass corner layout handle implementation. This slice was later superseded by `UX-2026-05-27-02G`, which removed the saved-position path and replaced it with tap-to-arm pink resize activation.
- App version baseline: `00.00.01`

## Commands And Evidence

### Editor Layout Corner Handle

- Historical first-pass logs remain in `Reports/Logs/test-editor-layout-corner-focused.log` and `Reports/Logs/snapshot-editor-layout-corner-menu.log`.
- `UX-2026-05-27-02G` later removed the persistence store/test path and replaced the old forced menu capture with `FORCE_EDITOR_LAYOUT_ARMED`.

- Focused tests: `TEST SUCCEEDED`; `118 tests in 5 suites` passed for the original first-pass handle + persistence slice before the later no-save follow-up replaced it.
- Default behavior: without a saved preference the editor opens on the current default split; tests pin the default fractions and the corner-handle center point to the existing baseline.
- Clamp behavior: extreme handle drags are clamped so the subtitle editor, video player, and subtitle segment area keep reasonable minimum sizes instead of collapsing.
- Persistence: historical note only. This earlier save-position path was later removed by `UX-2026-05-27-02G`.
- Help: `Timeline` now explains the gray corner handle, outside-tap cancel behavior, and that only an explicit save makes a custom split persist across launches.
- Snapshot: historical forced menu capture from the original corner-layout batch. The current behavior now uses the armed pink-handle snapshot instead.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-02D` global canvas seek playback-resume follow reconnect.
- Result: if global canvas seek moves the playhead to an earlier or later offscreen area, pressing `Play` now makes the subtitle segment viewport resume following that new playhead position immediately instead of waiting for the playhead to drift back into view from the old viewport.
- App version baseline: `00.00.01`

## Commands And Evidence

### Trackpad Zoom Overlay Hit Order

```bash
xcodebuild build -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' 2>&1 | tee Reports/Logs/build-trackpad-zoom-overlay.log
SIMCTL_CHILD_AISS_PRELOAD_LOCAL_FIXTURE=1 SIMCTL_CHILD_AISS_DISABLE_PLAYER_FOR_UI_TESTS=1 SIMCTL_CHILD_AISS_MAX_PRELOAD_SEGMENTS=40 SIMCTL_CHILD_AISS_PRELOAD_VIDEO_PATH=/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4 SIMCTL_CHILD_AISS_PRELOAD_SRT_PATH=/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt SIMCTL_CHILD_AISS_AUTOMATION_LOG_PATH=Reports/Logs/manual-trackpad-zoom-tool-events.jsonl xcrun simctl launch --terminate-running-process booted com.soseolgayumossi.iPadSubtitleEditor
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=1 SNAPSHOT_PATH=Reports/Snapshots/latest_trackpad_zoom_overlay.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_trackpad_zoom_overlay_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-trackpad-zoom-overlay.log
```

- Build/install: `BUILD SUCCEEDED`; the latest simulator build was installed and launched with fixture preload plus `AISS_AUTOMATION_LOG_PATH`.
- Manual simulator proof: clicking the top-right zoom-in widget on the running simulator changed the visible timeline scale and appended `{"event":"trackpad_zoom_tool_used","tool":"zoom_in","scale":1.5,...}` to `Reports/Logs/manual-trackpad-zoom-tool-events.jsonl`.
- Overlay behavior: the zoom widget sits above the trackpad gesture layer, while popup presentation still disables widget hit-testing.
- Automation: `button.trackpad.zoom_in`, `button.trackpad.zoom_out`, `button.trackpad.show_ten_seconds`, `button.trackpad.fit_timeline`, and `trackpad_zoom_tool_used` are documented for future runs.
- Monetization impact: unchanged.
- Snapshot: `Reports/Snapshots/latest_trackpad_zoom_overlay_app.png`.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-03B` historical two-finger hold-to-lock playhead movement mode and shared waveform moving-state feedback.
- Result: this was the earlier movement-lock implementation before `UX-2026-05-28-02` replaced it with the current one-finger `press-to-arm` behavior. The purple moving-state and paused-pinch feedback remain relevant, but the ownership rule itself has been superseded.
- App version baseline: `00.00.01`

## Commands And Evidence

### Playhead Movement Hold Lock

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/TimelineTrackpadGesturePolicyTests -only-testing:iPadSubtitleEditorTests/PlayheadVisualStateTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests 2>&1 | tee Reports/Logs/test-playhead-lock-focused.log
FORCE_PLAYHEAD_MOVEMENT_LOCK=1 COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_playhead_movement_lock.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_playhead_movement_lock_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-playhead-movement-lock.log
```

- Focused UX/Help/String tests: `TEST SUCCEEDED`; 28 tests in 4 suites passed.
- Trackpad policy: a clear pinch still wins immediately, but otherwise the two-finger gesture stays pending until the `0.2s` hold completes and then locks playhead movement instead of scrubbing immediately.
- Playhead feedback: resting/selected playhead remains fluorescent green, while armed trackpad movement and waveform scrubbing switch it to fluorescent purple until movement stops.
- Snapshot/build: `BUILD SUCCEEDED`; app-focused snapshot saved to `Reports/Snapshots/latest_playhead_movement_lock_app.png`.
- Help: the later Help copy now describes the superseding one-finger `press-to-arm` behavior and paused pinch while armed.
- Automation: `trackpad.timeline` documentation now covers the locked movement state and shared purple playhead feedback.
- Monetization impact: unchanged.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-12` subtitle editor single/double tap editing split.
- Result: focused UX/Help and simulator UI tests passed. Subtitle editor text single tap selects only without opening the keyboard; double tap enters text edit mode and shows the keyboard. Row chrome and time-tag taps remain selection-only.
- App version baseline: `00.00.01`

## Commands And Evidence

### Subtitle Editor Single/Double Tap Editing

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleEditorTapGesturePolicyTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/test-ux-12-subtitle-editor-tap-policy.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testSubtitleEditorSingleTapSelectsAndDoubleTapEdits 2>&1 | tee Reports/Logs/ui-test-ux-12-subtitle-editor-single-double-tap.log
SHOW_SOFTWARE_KEYBOARD=1 FORCE_SUBTITLE_EDITOR_INLINE_EDIT=1 COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_editor_double_tap_edit.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_editor_double_tap_edit_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-subtitle-editor-double-tap-edit.log
```

- Focused UX/Help tests: `TEST SUCCEEDED`; 20 tests in 2 suites passed.
- Focused UI test: `TEST SUCCEEDED`; `testSubtitleEditorSingleTapSelectsAndDoubleTapEdits` passed and kept the `subtitle-editor-double-tap-edit` attachment.
- Snapshot/build: `BUILD SUCCEEDED`; app-focused snapshot saved to `Reports/Snapshots/latest_subtitle_editor_double_tap_edit_app.png`.
- Help: Edit Subtitles help now says subtitle editor text single tap selects only and double tap enters text edit mode with the keyboard.
- Automation: existing `field.subtitle_segment_text.<index>` edit state remains the text-edit verification point.
- Monetization impact: unchanged.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-11` unsaved subtitle change color markers.
- Result: focused UX/UI/Help tests passed. Unsaved timing edits mark subtitle time tags fluorescent pink, unsaved text edits mark subtitle text fluorescent yellow in the editor and timeline, and successful Save updates the baseline so markers return to the default white state.
- App version baseline: `00.00.01`

## Commands And Evidence

### Unsaved Subtitle Change Color Markers

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleUnsavedChangeStateTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/test-ux-11-unsaved-change-markers-final.log
FORCE_UNSAVED_CHANGE_MARKERS=1 SNAPSHOT_PATH=Reports/Snapshots/latest_unsaved_change_markers.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_unsaved_change_markers_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-unsaved-change-markers.log
```

- Focused UX/UI/Help tests: `TEST SUCCEEDED`; 98 tests in 3 suites passed.
- Snapshot/build: `BUILD SUCCEEDED`; app-focused snapshot saved to `Reports/Snapshots/latest_unsaved_change_markers_app.png`.
- Version: `Version OK: 00.00.01`; log saved to `Reports/Logs/validate-version-00.00.01-ux-11.log`.
- Diff check: pass; final log saved to `Reports/Logs/diff-check-ux-11-final.log`.
- Help: Edit Subtitles help now explains fluorescent-pink unsaved timing markers, fluorescent-yellow unsaved text markers, and Save reset behavior.
- Automation: `AISS_FORCE_UNSAVED_CHANGE_MARKERS=1` snapshot forcing is available through `FORCE_UNSAVED_CHANGE_MARKERS=1`.
- Monetization impact: unchanged.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-10` video player info detail popup.
- Result: focused Core/UI/Help tests passed. Tapping the video player filename/info area opens `Video Info` with file, resolution, FPS, duration, total frame count, and current time/frame metadata; tapping the dimmed background dismisses it.
- App version baseline: `00.00.01`

## Commands And Evidence

### Video Player Info Detail Popup

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/VideoPresentationStateTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests 2>&1 | tee Reports/Logs/test-ux-10-video-info-popup.log
FORCE_VIDEO_INFO_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_video_info_popup.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_video_info_popup_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-video-info-popup.log
```

- Focused Core/UI/Help tests: `TEST SUCCEEDED`; 100 tests in 4 suites passed.
- Snapshot/build: `BUILD SUCCEEDED`; app-focused snapshot saved to `Reports/Snapshots/latest_video_info_popup_app.png`.
- Help: Video Player help now explains opening Video Info and backdrop dismiss.
- Automation: `button.video.info`, `popup.video.info`, `label.video.info.<row>`, and `video_info_opened` are documented.
- Monetization impact: unchanged.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-09` subtitle segment long-press merge/overwrite.
- Result: focused UX/Core/Help tests passed. Selected subtitle segments now support long-press targeting with a fluorescent red active border, previous/next target selection by horizontal drag, 50% fluorescent-yellow target dimming, and touch-widget `over write`, `merger`, `cancle` proposal actions.
- App version baseline: `00.00.01`

## Commands And Evidence

### Segment Long-Press Merge/Overwrite

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/SubtitleSegmentLongPressMergeGesturePolicyTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests 2>&1 | tee Reports/Logs/test-ux-09-long-press-merge.log
FORCE_SEGMENT_LONG_PRESS_MERGE_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_segment_long_press_merge.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_segment_long_press_merge_app.png Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-segment-long-press-merge.log
```

- Focused UX/Core/Help tests: `TEST SUCCEEDED`; 137 tests in 5 suites passed.
- Snapshot/build: `BUILD SUCCEEDED`; app-focused snapshot saved to `Reports/Snapshots/latest_segment_long_press_merge_app.png`.
- Help: Timeline and Merge help now describe selected-segment long-press targeting and the requested `over write`, `merger`, `cancle` actions.
- Automation: merge/overwrite logs include `presentation`, and long-press popup IDs are documented.
- Monetization impact: unchanged.
- Device: not run; connected iPad install is reserved for the final need point.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-08` subtitle editor scrollbar and left margin tuning.
- Result: focused UX/Help tests passed. The subtitle editor now has an always-visible 8pt vertical scrollbar overlay, time tags use only 2pt glyph-safe leading padding, and active/overlap row selection boxes keep the existing 4pt safe inset.
- App version baseline: `00.00.01`

## Commands And Evidence

### Subtitle Editor Scrollbar And Left Alignment

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleEditorPanelLayoutMetricsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/ux-08-subtitle-editor-scrollbar-tests-rerun.log
SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_editor_scrollbar.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_editor_scrollbar_app.png Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/ux-08-subtitle-editor-scrollbar-snapshot-rerun.log
```

- Focused UX/Help tests: `TEST SUCCEEDED`; 20 tests in 2 suites passed.
- Snapshot/build: `BUILD SUCCEEDED`; app-focused snapshot saved to `Reports/Snapshots/latest_subtitle_editor_scrollbar_app.png`.
- Help: Edit Subtitles help now mentions the wide always-visible scrollbar and left-edge time-tag alignment.
- Monetization impact: unchanged.
- Device: not run; connected iPad install is reserved for the final need point.

### Long-Video Preview Performance

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TimelineScrubSeekCoalescerTests -only-testing:iPadSubtitleEditorTests/VideoPlaybackUXControllerTests -only-testing:iPadSubtitleEditorTests/LightweightVideoPlayerViewTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/ux-06a-preview-performance-tests-rerun.log
Scripts/validate_version.sh 2>&1 | tee Reports/Logs/validate-version-00.00.01-ux-06a.log
git diff --check 2>&1 | tee Reports/Logs/diff-check-ux-06a.log
```

- Focused performance/player/Help tests: `TEST SUCCEEDED`; 24 tests in 4 suites passed.
- Version: `Version OK: 00.00.01`.
- Diff check: pass.
- Help: Timeline help now mentions the display-only 720p video preview hint.
- Monetization impact: unchanged.
- Snapshot: not run for this backend tuning; no visible UI layout change. Latest visual proof remains `Reports/Snapshots/latest_playhead_handle_visual_app.png`.
- Device: not run; connected iPad install is reserved for the final need point.
- Notes: No proxy media files are created. `AISS_VIDEO_PREVIEW_720P_HINT=0` disables the display-only preview hint for comparison runs.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-07` raised fluorescent-green playhead handle.
- Result: focused UX/Core/Help tests passed. The subtitle-segment playhead split circle is fluorescent green in normal and selected states, rests at the raised subtitle-track Y position, clears the diamond visual by at least 1pt, and arrow/diamond handles keep higher z-order than the playhead.
- App version baseline: `00.00.01`

## Commands And Evidence

### Raised Playhead Handle

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/PlayheadVisualStateTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/ux-07-playhead-visual-tests-rerun-2.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/PlayheadVisualStateTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests 2>&1 | tee Reports/Logs/ux-07-focused-tests.log
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_playhead_handle_visual.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_playhead_handle_visual_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-playhead-handle-visual.log
Scripts/validate_version.sh 2>&1 | tee Reports/Logs/validate-version-00.00.01-ux-07.log
git diff --check 2>&1 | tee Reports/Logs/diff-check-ux-07.log
```

- Focused playhead/Help tests: `TEST SUCCEEDED`; 18 tests in 2 suites passed.
- Focused UX/Core/Help rerun: `TEST SUCCEEDED`; 54 tests in 3 suites passed.
- Version: `Version OK: 00.00.01`.
- Diff check: pass.
- Snapshot: `Reports/Snapshots/latest_playhead_handle_visual_app.png`
- Computer-use UX check: Simulator accessibility tree exposes `Playhead split handle`, start/end diamond handles, arrow handles, global canvas, and timeline trackpad after the snapshot build.
- Help: Timeline/Split help now describes the raised fluorescent-green playhead handle and keeping split clear of diamond controls.
- Monetization impact: unchanged.
- Device: not run; simulator snapshot and focused unit proof completed.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-06` diamond merge/overwrite parity with arrow handles.
- Result: focused UX/Core/Help tests passed. Diamond boundary drags now use the same Merge/Delete Covered proposal rule as arrow drags when crossing a separated neighbor; attached-boundary push keeps no-proposal behavior; selected arrow/diamond handles are fluorescent green and merge-preview diamonds grow.
- App version baseline: `00.00.01`

## Commands And Evidence

### Diamond Merge And Handle Feedback

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/SubtitleBoundaryHandleVisualPolicyTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/ux-06-focused-tests-rerun.log
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 FORCE_DIAMOND_MERGE_PREVIEW=1 SNAPSHOT_PATH=Reports/Snapshots/latest_diamond_merge_ux.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_diamond_merge_ux_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-diamond-merge-ux.log
Scripts/validate_version.sh 2>&1 | tee Reports/Logs/validate-version-00.00.01-ux-06.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/SubtitleBoundaryHandleVisualPolicyTests 2>&1 | tee Reports/Logs/ux-06-merge-visual-policy-tests.log
```

- Focused diamond/Core/Help tests: `TEST SUCCEEDED`; 129 tests in 4 suites passed.
- Final merge/visual policy rerun after equality cleanup: `TEST SUCCEEDED`; 38 tests in 2 suites passed.
- Version: `Version OK: 00.00.01`.
- Snapshot: `Reports/Snapshots/latest_diamond_merge_ux_app.png`
- Computer-use UX check: Simulator editor accessibility tree exposes timeline controls, trackpad, and arrow/diamond handles. The forced merge-preview diamond visual is covered by the dedicated snapshot.
- Device: not run; connected iPad install is reserved for the final need point.
- Help: Timeline/Merge help now describes diamond overlap proposals, fluorescent-green selected handles, and growing diamond merge/overwrite feedback.
- Monetization impact: unchanged.
- Notes: Desktop arrow overlap policy opens Merge/Delete Covered; mobile now applies the same proposal rule to separated-neighbor diamond drags while preserving attached-boundary push behavior.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-05` touch-widget edit popup routing.
- Result: focused UX/Core/Help tests passed. Split Subtitle, silence add, and merge/delete-covered edit popups now render inside the touch widget popup layer; while a touch-widget edit popup is presented, the trackpad surface pauses pan/playhead-drag/pinch gestures and exposes popup-active accessibility state.
- App version baseline: `00.00.01`

## Commands And Evidence

### Touch Widget Edit Popup Routing

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TouchWidgetPopupRoutingTests -only-testing:iPadSubtitleEditorTests/SubtitleSplitDraftStateTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/ux-05-focused-tests-rerun.log
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_touch_widget_split_popup.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_touch_widget_split_popup_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-touch-widget-split-popup-rerun.log
Scripts/validate_version.sh 2>&1 | tee Reports/Logs/validate-version-00.00.01-ux-05.log
```

- Focused popup/Core/Help tests: `TEST SUCCEEDED`; 106 tests in 6 suites passed.
- Version: `Version OK: 00.00.01`.
- Snapshot: `Reports/Snapshots/latest_touch_widget_split_popup_app.png`
- Computer-use UX check: Simulator Style popup was closed and the editor accessibility tree/trackpad hint was verified; dedicated snapshot confirms the Split Subtitle popup is hosted inside the touch widget and no longer overlaps the bottom menu.
- Device: not run; connected iPad install is reserved for the final need point.
- Help: Split/silence popup help now describes touch-widget hosting and paused touch-widget gestures.
- Monetization impact: unchanged.
- Notes: Desktop smart split is an inline timeline edit state that blocks outside interactions; mobile uses a touch-widget popup slot and pauses trackpad gestures while the edit popup is active.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-04A` expanded long-video scrub performance tuning.
- Result: focused UX/Core/Help tests passed. Expanded long-video preview seek cadence now slows to 15/12/10fps while frame UI updates immediately, release still performs exact seek, and subtitle segment Canvas uses the default GPU-friendly drawing group path.
- App version baseline: `00.00.01`

## Previous Commands And Evidence

### Expanded Long-Video Scrub Performance

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TimelineScrubSeekCoalescerTests -only-testing:iPadSubtitleEditorTests/TimelineRenderPerformanceTuningTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/ux-04a-focused-tests.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests 2>&1 | tee Reports/Logs/ux-04a-content-view-model-tests.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TimelineScrubSeekCoalescerTests -only-testing:iPadSubtitleEditorTests/TimelineRenderPerformanceTuningTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests 2>&1 | tee Reports/Logs/ux-04a-focused-tests-rerun.log
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_long_video_scrub_performance.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_long_video_scrub_performance_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-long-video-scrub-performance.log
Scripts/validate_version.sh 2>&1 | tee Reports/Logs/validate-version-00.00.01-ux-04a.log
```

- Focused policy/Help tests: `TEST SUCCEEDED`; 20 tests in 3 suites passed.
- ContentViewModel regression tests: `TEST SUCCEEDED`; 76 tests in 1 suite passed.
- Combined focused regression rerun: `TEST SUCCEEDED`; 81 tests in 3 suites passed.
- Version: `Version OK: 00.00.01`.
- Snapshot: `Reports/Snapshots/latest_long_video_scrub_performance_app.png`
- Device: not run; connected iPad install is reserved for the final need point.
- Help: Timeline help now describes immediate frame UI, reduced preview video seeks, and exact release seek for expanded long-video scrubbing.
- Monetization impact: unchanged.
- Notes: No proxy video file is created. 720p/Metal downscale remains a separate measurement experiment rather than a default behavior.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-04` bottom menu and touch-widget spacing polish.
- Result: focused UX/Layout/Help unit tests passed. Bottom menu text sits slightly lower, selected or pressed bottom menu text uses fluorescent pink feedback, and the touch-widget tool top margin is reduced.
- App version baseline: `00.00.01`

## Previous Commands And Evidence

### Bottom Menu And Touch Widget Spacing

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/BottomMenuPresentationTests -only-testing:iPadSubtitleEditorTests/EditorWidgetLayoutTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/ux-04-focused-tests.log
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 FORCE_SUBTITLE_STYLE_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_bottom_menu_touch_widget_spacing.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_bottom_menu_touch_widget_spacing_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-bottom-menu-touch-widget-spacing.log
Scripts/validate_version.sh 2>&1 | tee Reports/Logs/validate-version-00.00.01-ux-04.log
```

- Tests: `TEST SUCCEEDED`; 28 tests in 3 suites passed on the focused run.
- Version: `Version OK: 00.00.01`.
- Snapshot: `Reports/Snapshots/latest_bottom_menu_touch_widget_spacing_app.png`
- Computer-use UX check: clicked `Style` in the simulator and confirmed the style popup opens; the app-focused snapshot shows the selected bottom menu text in fluorescent pink.
- Device: not run; connected iPad install is reserved for the final need point.
- Help: Edit Subtitles help now describes the fluorescent pink active bottom-bar menu feedback.
- Monetization impact: unchanged.
- Notes: Desktop reference uses checked footer menu feedback; mobile ports that feedback as text-color state instead of adding desktop-like button backgrounds.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-03` touch widget finger-mode separation.
- Result: focused Core/UX/Help unit tests passed. One-finger trackpad drag keeps the existing viewport pan/editor-focus behavior, two-finger drag moves the playhead by frame, and two-finger pinch remains on the slower detailed playhead-centered zoom path.
- App version baseline: `00.00.01`

## Previous Commands And Evidence

### Touch Widget Finger Modes

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TimelineTrackpadGesturePolicyTests -only-testing:iPadSubtitleEditorTests/TimelineZoomStateTests -only-testing:iPadSubtitleEditorTests/TimelineViewportStateTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests 2>&1 | tee Reports/Logs/ux-03-focused-tests.log
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_touch_widget_finger_modes.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_touch_widget_finger_modes_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-touch-widget-finger-modes.log
Scripts/validate_version.sh 2>&1 | tee Reports/Logs/validate-version-00.00.01-ux-03.log
```

- Tests: `TEST SUCCEEDED`; 122 tests in 6 suites passed on the focused run.
- Version: `Version OK: 00.00.01`.
- Snapshot: `Reports/Snapshots/latest_touch_widget_finger_modes_app.png`
- Computer-use UX check: latest simulator build exposes the updated `Timeline Trackpad` hint; true multi-touch driving is limited by the available desktop automation tool, so the pure gesture policy tests cover the two-finger mode split.
- Device: not run; connected iPad install is reserved for the final need point.
- Help: Timeline help now describes one-finger trackpad pan, two-finger playhead drag, and two-finger pinch zoom.
- Monetization impact: unchanged.
- Notes: No proxy video or monetization behavior changed.

## Previous Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-01A` red subtitle overlap highlighting limited to actual culprit rows.
- Result: focused Core/UX/Help unit tests passed, simulator build passed, and simulator snapshot confirmed only the two same-start error rows are red.
- App version baseline: `00.00.01`

## Previous Commands And Evidence

### Overlap Red Rows

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/ux-01a-focused-tests.log
LOCAL_TEST_SRT="$PWD/Reports/LocalFixtures/ux_01a_overlap_red_rows.srt" LOCAL_TEST_VIDEO= DISABLE_PLAYER_FOR_SNAPSHOT=1 SNAPSHOT_PATH=Reports/Snapshots/latest_overlap_red_rows.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_overlap_red_rows_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-overlap-red-rows.log
Scripts/validate_version.sh | tee Reports/Logs/validate-version-00.00.01.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/help-version-00.00.01-tests.log
```

- Tests: `TEST SUCCEEDED`; 122 tests in 3 suites passed on the focused run.
- Version: `Version OK: 00.00.01`; Help version test passed with 15 tests in 1 suite.
- Snapshot: `Reports/Snapshots/latest_overlap_red_rows_app.png`
- Fixture: `Reports/LocalFixtures/ux_01a_overlap_red_rows.srt`
- Device: not run; this slice was verified with focused unit tests and simulator snapshot, and connected iPad install is reserved for the final need point.
- Help: Edit Subtitles help now describes rows that cause subtitle timing overlap.
- Monetization impact: unchanged.
- Notes: Existing Swift actor-isolation and UIKit orientation warnings remain non-blocking.

## Older Result

- Date: 2026-05-27
- Scope: `UX-2026-05-27-01` touch widget pinch zoom sensitivity, detail, smoothness, and playhead-centered zoom anchoring.
- Result: focused Core/UX/Help unit tests passed, simulator build passed, and simulator snapshot captured.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Touch Widget Pinch Zoom Sensitivity

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TimelineZoomStateTests -only-testing:iPadSubtitleEditorTests/TimelineViewportStateTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_touch_widget_zoom.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_touch_widget_zoom_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Tests: `TEST SUCCEEDED`; 51 tests in 4 suites passed on the focused run.
- Snapshot: `Reports/Snapshots/latest_touch_widget_zoom_app.png`
- Device: not run; this slice was verified with focused unit tests and simulator snapshot, and connected iPad install is reserved for the final need point.
- Help: Timeline help now describes fine playhead-centered pinch zoom.
- Monetization impact: unchanged.
- Notes: Existing Swift actor-isolation and UIKit orientation warnings remain non-blocking.

## Older Result

- Date: 2026-05-27
- Scope: Video player frame-jump popup from the two-line time/frame badge, plus connected iPad install/launch of the current workspace.
- Result: focused unit tests passed, simulator snapshot captured, connected iPad build/install/launch succeeded.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Current Frame Jump Popup And iPad Install

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad (A16),OS=26.5' -only-testing:iPadSubtitleEditorTests/VideoFrameJumpDraftStateTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
FORCE_VIDEO_FRAME_JUMP_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_video_frame_jump.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_video_frame_jump_app.png SNAPSHOT_DELAY=3 ./Scripts/capture_simulator_snapshot.sh
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

- Tests: `TEST SUCCEEDED`; 91 tests in 3 suites passed on the focused run.
- Snapshot: `Reports/Snapshots/latest_video_frame_jump_app.png`
- Device: `소설가유모씨의 iPad` / iPad Pro 12.9-inch 6th generation / `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- Device logs: `Reports/Logs/device-build.log`, `Reports/Logs/device-install.log`, `Reports/Logs/device-launch.log`
- Result: `BUILD SUCCEEDED`, app installed, and app launched on the connected iPad.
- Notes: Existing Swift actor-isolation and deprecated AVFoundation warnings remain non-blocking. The repo has no commits yet on `main`, so there is no latest checkpoint commit hash.

## Older Result

- Date: 2026-05-26
- Scope: Simulator-benchmarked timeline rendering optimization on the lowest available iPad simulator profile.
- Result: waveform unit tests, render-window tests, and UI benchmark passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Current Timeline Rendering Benchmark

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=873E1D53-D58C-4159-B92B-5FF4E2231361' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testTimelineRenderingBenchmarkVariants > Reports/Logs/ui-tests-render-performance-variants-ipad-a16.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=873E1D53-D58C-4159-B92B-5FF4E2231361' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/WaveformLowResolutionCacheTests -only-testing:iPadSubtitleEditorTests/SubtitleSegmentRenderWindowTests > Reports/Logs/unit-tests-render-performance-final.log 2>&1
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=873E1D53-D58C-4159-B92B-5FF4E2231361' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentRenderWindowTests > Reports/Logs/unit-tests-render-window-final.log 2>&1
```

- Simulator: `iPad (A16)` (`873E1D53-D58C-4159-B92B-5FF4E2231361`), the lowest available iPad simulator profile on this machine.
- UI benchmark best variant: `noGroup_margin035_columnsOptimized`, average `5458.402 ms`.
- UI baseline: `baseline_group_margin060_columnsBaseline`, average `5577.473 ms`.
- Waveform column benchmark: baseline `40.072 ms`, optimized `21.635 ms` for 120 iterations at width 2048.
- Applied defaults: subtitle segment drawing group disabled, optimized waveform columns enabled, subtitle render-window margin factor `0.35`.
- Latest related logs: `Reports/Logs/ui-tests-render-performance-variants-ipad-a16.log`, `Reports/Logs/unit-tests-render-performance-final.log`, `Reports/Logs/unit-tests-render-window-final.log`
- Result: `TEST SUCCEEDED`.
- Notes: iOS Simulator runs on the Mac host rather than emulating low-end iPad CPU/GPU, so this is a same-host relative benchmark. Real-device 120Hz drag verification is still the final proof for touch smoothness.

## Previous Result

- Date: 2026-05-26
- Scope: Playhead selected visual state changes from yellow to green.
- Result: focused unit tests passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Current Playhead Selected Green

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/PlayheadVisualStateTests -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/unit-tests-playhead-selected-green.log
```

- Latest related log: `Reports/Logs/unit-tests-playhead-selected-green.log`
- Result: `TEST SUCCEEDED`; 24 tests passed.
- Notes: playhead visual state is now centralized as `normal = yellow` and `selected = green`. Timeline scrubbing selects the viewport playhead while dragging, and the playhead split handle turns green while dragged.

## Previous Result

- Date: 2026-05-26
- Scope: Desktop arrow-policy parity for previous/next subtitle Merge behavior.
- Result: focused unit tests and snapshot passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Merge Desktop Parity

```bash
xcrun simctl terminate 7D0B504B-79C5-47AA-BD20-00E0CD68E5D9 com.soseolgayumossi.iPadSubtitleEditor >/dev/null 2>&1 || true
xcrun simctl bootstatus 7D0B504B-79C5-47AA-BD20-00E0CD68E5D9 -b
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/unit-tests-merge-desktop-parity.log
```

- Latest related log: `Reports/Logs/unit-tests-merge-desktop-parity.log`
- Result: `TEST SUCCEEDED`; 108 tests passed.
- Notes: `Merge` now keeps the dragged subtitle ID/speaker/source while joining front/back text in timeline order, matching desktop arrow merge policy. Name-based simulator selection hit a duplicate-shutdown simulator Busy error, so verification used the booted iPad simulator ID.

```bash
FORCE_SUBTITLE_MERGE_POPUP=1 COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_merge_desktop_parity.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_merge_desktop_parity_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-merge-desktop-parity.log
```

- Snapshot: `Reports/Snapshots/latest_merge_desktop_parity_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture and the segment overlap proposal visible.

## Previous Result

- Date: 2026-05-26
- Scope: Playhead-circle subtitle split handle replacing subtitle-body downward slice.
- Result: focused unit tests and snapshot passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Playhead Split Handle

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleSplitDraftStateTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppStoreProductPageCopyTests 2>&1 | tee Reports/Logs/unit-tests-playhead-slice-handle.log
```

- Latest related log: `Reports/Logs/unit-tests-playhead-slice-handle.log`
- Result: `TEST SUCCEEDED`; 124 tests passed.
- Notes: subtitle body downward drag is no longer a split path. Split now starts from the playhead circle handle at the current frame, then opens the existing text-slice popup.

```bash
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_playhead_slice_handle.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_playhead_slice_handle_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh 2>&1 | tee Reports/Logs/snapshot-playhead-slice-handle.log
```

- Snapshot: `Reports/Snapshots/latest_playhead_slice_handle_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture and the updated timeline visible.

## Previous Result

- Date: 2026-05-26
- Scope: Desktop-style subtitle segment merge proposal for previous + current subtitle text order.
- Result: focused unit tests and snapshot passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Merge Previous And Current Proposal

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/unit-tests-merge-previous-current-proposal.log
```

- Latest related log: `Reports/Logs/unit-tests-merge-previous-current-proposal.log`
- Result: `TEST SUCCEEDED`; 107 tests passed.
- Notes: merge popup actions now pass the full `SubtitleSegmentMergeProposal` into `ContentViewModel`. `Merge` commits the proposal frame range and joins text in timeline order, so a current segment covering the previous segment produces `previous text + current text`.

```bash
FORCE_SUBTITLE_MERGE_POPUP=1 COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_merge_previous_current_proposal.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_merge_previous_current_proposal_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_merge_previous_current_proposal_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture and the segment overlap proposal visible.

## Previous Result

- Date: 2026-05-26
- Scope: Subtitle segment navigation/render speed via Canvas-backed 2D visible-window rendering.
- Result: focused unit tests and snapshot passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Current Subtitle Segment Fast 2D Rendering

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentRenderWindowTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/SubtitleSegmentDragPreviewPolicyTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/unit-tests-subtitle-segment-fast-2d-render.log
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-segment-fast-2d-render.log`
- Result: `TEST SUCCEEDED`; 34 tests passed.
- Notes: `SubtitleSegmentRenderWindow` keeps only the visible-window plus warm edge margin in the SwiftUI interaction tree. `VideoTimelinePanels` now draws subtitle segment chrome through an asynchronous Canvas 2D layer while preserving visible hit/edit views for segment text, gaps, arrows, and diamonds.

```bash
COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_segment_fast_2d_render.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_segment_fast_2d_render_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_subtitle_segment_fast_2d_render_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture; subtitle segment chrome is visible through the Canvas-backed track layer.

## Previous Result

- Date: 2026-05-26
- Scope: Shift+Enter two-line subtitle text editing and hidden timeline segment speaker badges.
- Result: unit tests and snapshot passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Multiline Shift+Enter And Segment Speaker Display

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleMultilineTextPolicyTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/EditorWidgetLayoutTests 2>&1 | tee Reports/Logs/unit-tests-multiline-shift-enter-speaker-hidden.log
```

- Latest related log: `Reports/Logs/unit-tests-multiline-shift-enter-speaker-hidden.log`
- Result: `TEST SUCCEEDED`; 23 tests passed.
- Notes: desktop-style Shift+Enter soft break is normalized to a newline and limited to two explicit subtitle lines. Subtitle editor rows expand when text has two lines. Timeline subtitle segment text preserves two lines, while segment speaker lane/chip display is hidden.

```bash
LOCAL_TEST_SRT="$PWD/Reports/Fixtures/multiline_shift_enter_preview.srt" COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_multiline_shift_enter_speaker_hidden.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_multiline_shift_enter_speaker_hidden_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_multiline_shift_enter_speaker_hidden_app.png`
- Result: `BUILD SUCCEEDED`, app launched with a two-line subtitle fixture; the first subtitle editor row is taller and timeline segment speaker badges are not shown.

## Older Result

- Date: 2026-05-26
- Scope: Subtitle editor text tap enters edit mode and shows the keyboard while row number/time tags keep selection-only behavior.
- Result: unit tests and snapshot passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Current Subtitle Editor Text Keyboard

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/EditorWidgetLayoutTests 2>&1 | tee Reports/Logs/unit-tests-subtitle-editor-tap-keyboard.log
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-editor-tap-keyboard.log`
- Result: `TEST SUCCEEDED`; 20 tests passed.
- Notes: subtitle editor row number/time tag taps keep selection-only behavior. Tapping subtitle text enters inline edit mode and requests software keyboard focus.

```bash
SHOW_SOFTWARE_KEYBOARD=1 FORCE_SUBTITLE_EDITOR_INLINE_EDIT=1 COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_editor_tap_keyboard.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_editor_tap_keyboard_app.png SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_subtitle_editor_tap_keyboard_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture and subtitle editor text field focused with the software keyboard visible.

## Previous Result

- Date: 2026-05-26
- Scope: Subtitle segment body drag follows finger with content-coordinate targeting and edge reveal.
- Result: unit tests and snapshot passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Current Segment Body Content-Coordinate Drag

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentDragPreviewPolicyTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/unit-tests-segment-body-content-coordinate-drag.log
```

- Latest related log: `Reports/Logs/unit-tests-segment-body-content-coordinate-drag.log`
- Result: `TEST SUCCEEDED`; 56 tests passed.
- Notes: segment body drags now calculate target frames from the fixed timeline-content coordinate space plus the initial touch offset. The moved body keeps the lightweight transform preview, neighboring frame-range preview remains display-link paced, and the viewport reveals the moving segment near the visible edge.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_segment_body_content_coordinate_drag.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_segment_body_content_coordinate_drag_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_segment_body_content_coordinate_drag_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture.

## Previous Result

- Date: 2026-05-26
- Scope: Subtitle segment body drag smoothness via local native transform preview.
- Result: unit tests and snapshot passed.
- App version baseline: `00.00.00`

## Previous Commands And Evidence

### Current Segment Body Transform Preview

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentDragPreviewPolicyTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/PlaybackRefreshClockTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/unit-tests-segment-body-transform-preview.log
```

- Latest related log: `Reports/Logs/unit-tests-segment-body-transform-preview.log`
- Result: `TEST SUCCEEDED`; 45 tests passed.
- Notes: segment body drags keep the dragged subtitle in its original parent frame range during preview, move that body with a local visual transform, and still preview pushed neighbors with frame-based ranges. This reduces whole-track SwiftUI layout churn while preserving frame-only timing.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_segment_body_transform_preview.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_segment_body_transform_preview_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_segment_body_transform_preview_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture.

## Older Result

- Date: 2026-05-26
- Scope: Selection centering for subtitle editor rows and matching subtitle segment blocks.
- Result: unit tests and snapshot passed.
- App version baseline: `00.00.00`

## Older Commands And Evidence

### Current Selection Centering

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TimelineViewportStateTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/selectingSubtitleWithPlayheadSyncMovesToSegmentStartAndKeepsSelection -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/selectingSubtitleWithPreferredFrameUsesTappedTimelineFrame 2>&1 | tee Reports/Logs/unit-tests-selection-centering.log
```

- Latest related log: `Reports/Logs/unit-tests-selection-centering.log`
- Result: `TEST SUCCEEDED`; 33 tests passed.
- Notes: `TimelineViewportState.centerOnContentX` centers the selected segment's middle content position when possible and releases playback-follow state so selection focus does not inherit a stale playback lock.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/TimelineViewportStateTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/HelpContentTests 2>&1 | tee Reports/Logs/unit-tests-selection-centering-rerun.log
```

- Latest related log: `Reports/Logs/unit-tests-selection-centering-rerun.log`
- Result: `TEST SUCCEEDED`; 33 tests passed after the selection-vs-active focus token guard was added.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests 2>&1 | tee Reports/Logs/unit-tests-selection-centering-content-model.log
```

- Latest related log: `Reports/Logs/unit-tests-selection-centering-content-model.log`
- Result: `TEST SUCCEEDED`; 66 tests passed.
- Notes: selection/playhead sync, playback-vs-selection priority, same-basename file pairing, and existing subtitle edit flows still pass after `selectedSubtitleID` is passed directly into the editor and segment panels.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_selection_centering_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_selection_centering_ipad_app.png SNAPSHOT_DELAY=2 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_selection_centering_ipad_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture.

## Older Result

- Date: 2026-05-26
- Scope: High-refresh subtitle segment drag preview for arrow, diamond, and segment-body movement.
- Result: unit tests and snapshot passed; connected iPad was detected but device install is blocked by Xcode account/provisioning credentials.
- App version baseline: `00.00.00`

## Older Commands And Evidence

### High Refresh Drag Preview

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/PlaybackRefreshClockTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests | tee Reports/Logs/unit-tests-high-refresh-drag-preview-displaylink.log
```

- Latest related log: `Reports/Logs/unit-tests-high-refresh-drag-preview-displaylink.log`
- Result: `TEST SUCCEEDED`; 109 tests passed.
- Notes: timeline arrow, diamond, and body drag now update local frame-range preview through a display-link cadence and commit real subtitle timing on release. `PlaybackRefreshClock` still normalizes device display FPS, including 120 Hz.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_high_refresh_drag_preview_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_high_refresh_drag_preview_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_high_refresh_drag_preview_ipad_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture.

```bash
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -configuration Debug -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -allowProvisioningUpdates build
```

- Device: `iPad Pro (12.9-inch) (6th generation)` was connected.
- Result: device install blocked. Xcode reports missing iOS App Development provisioning profile and invalid/missing account credentials.
- Logs: `Reports/Logs/device-install-high-refresh-drag-preview.log`, `Reports/Logs/device-build-high-refresh-drag-preview-allow.log`

## Older Result

- Date: 2026-05-26
- Scope: Same-basename SRT/video file pairing from single-file import.
- Result: unit tests and snapshot passed; selecting one file now keeps the selected file's security scope open through paired loading and directly probes desktop-style lowercase/uppercase companion extensions.
- App version baseline: `00.00.00`

## Older Commands And Evidence

### Current File Pairing Security Scope

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/PairedFileResolverTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/importingSingleSRTLoadsSameNamedVideoCompanion -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/importingSingleVideoLoadsSameNamedSRTCompanion -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/importingSingleSRTLoadsSameNamedUppercaseVideoCompanion | tee Reports/Logs/unit-tests-file-pairing-security-scope.log
```

- Latest related log: `Reports/Logs/unit-tests-file-pairing-security-scope.log`
- Result: `TEST SUCCEEDED`; resolver 10 tests passed.
- Notes: `PairedFileResolver` now tries case variants for each desktop-priority companion extension before falling back to directory listing. This covers `clip.srt` + `clip.MP4` and `clip.mov` + `clip.SRT` even when directory listing is unavailable.

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests | tee Reports/Logs/unit-tests-content-view-model-file-pairing.log
```

- Latest related log: `Reports/Logs/unit-tests-content-view-model-file-pairing.log`
- Result: `TEST SUCCEEDED`; ViewModel 66 tests passed.
- Notes: `ContentViewModel.handleImportResult` keeps the selected file's security-scoped resource active until the expanded SRT/video set is loaded. The import model continues to report `matching filename pair opened together` for same-basename pairs.

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/unit-tests-help-file-pairing-security-scope.log
```

- Latest related log: `Reports/Logs/unit-tests-help-file-pairing-security-scope.log`
- Result: `TEST SUCCEEDED`; Help 15 tests passed.
- Notes: Open Files Help now documents uppercase matching extensions such as `.MP4` and `.SRT` while keeping user-facing copy in English.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_file_pairing_security_scope_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_file_pairing_security_scope_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_file_pairing_security_scope_ipad_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local same-basename SRT/video fixture.

### Current Selection And Playhead Sync

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/unit-tests-selection-playhead-sync.log
```

- Latest related log: `Reports/Logs/unit-tests-selection-playhead-sync.log`
- Result: `TEST SUCCEEDED`; 80 tests passed.
- Notes: `selectSubtitleAndSyncPlayback` preserves selection while seeking. Subtitle editor row selection seeks to the selected segment start frame, and timeline segment taps can provide a preferred tapped frame clamped inside the segment. This mirrors the desktop distinction between text selection moving to segment start and timeline click preferring the clicked frame.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_selection_playhead_sync_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_selection_playhead_sync_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_selection_playhead_sync_ipad_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local subtitle/video fixture.

### Current Attached Arrow Push/Gap Contract

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/unit-tests-attached-arrow-push-gap.log
```

- Latest related log: `Reports/Logs/unit-tests-attached-arrow-push-gap.log`
- Result: `TEST SUCCEEDED`; 102 tests passed.
- Notes: `SubtitleBoundaryDragging` now switches a single attached arrow drag into paired-boundary push only when the handle is pushed into the touching neighbor. Pulling the same handle away stays a single-edge edit and leaves a frame-based silence row. Merge/delete proposals are reserved for originally detached gaps.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_attached_arrow_push_gap_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_attached_arrow_push_gap_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_attached_arrow_push_gap_ipad_app.png`
- Result: `BUILD SUCCEEDED`, app launched with local subtitle/video fixture.

### Current Downward Subtitle Slice Contract

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleSplitDraftStateTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:iPadSubtitleEditorTests/HelpContentTests/splitHelpMentionsDownwardSliceAndPopupTextSlice | tee Reports/Logs/unit-tests-subtitle-downward-slice-current-request.log
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-downward-slice-current-request.log`
- Result: `TEST SUCCEEDED`; 32 tests passed.
- Notes: iPad and iPhone use the same mobile split contract. The gesture starts in the upper subtitle segment body and moves downward; the segment preview is cut first in frame units; the popup then shows the original subtitle text and a `Text slice point` control that updates `First` and `Second` before commit.

```bash
FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_downward_slice_contract_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_downward_slice_contract_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
SIMULATOR_NAME='iPhone 17 Pro' FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_downward_slice_contract_iphone.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_downward_slice_contract_iphone_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_downward_slice_contract_ipad_app.png`
- iPhone snapshot: `Reports/Snapshots/latest_downward_slice_contract_iphone_app.png`
- Result: `BUILD SUCCEEDED`, split popup renders on both device families.

### Export Help And App Store Copy

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/AppStoreProductPageCopyTests -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/unit-tests-export-help-app-store-copy.log
```

- Latest related log: `Reports/Logs/unit-tests-export-help-app-store-copy.log`
- Result: `TEST SUCCEEDED`; 18 tests passed.
- Notes: `AppStoreProductPageCopy` keeps app name, subtitle, promotional text, keywords, and description inside the metadata budgets used for this draft. Export Help now mentions frame rendering, ad gates, cancel/retry, and that failed or cancelled exports should not advertise a finished output file.
- Snapshot: not generated because this batch changed Help text, App Store copy, and docs, not visible editor layout.

### Export State Model

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ExportStateModelTests | tee Reports/Logs/unit-tests-export-state-model.log
```

- Latest related log: `Reports/Logs/unit-tests-export-state-model.log`
- Result: `TEST SUCCEEDED`; 5 tests passed.
- Notes: Free subtitle-video export enters `ad_gate` before rendering, `Remove Ads` skips the ad gate, progress is clamped in frame units, cancellation moves to `retry_ready` without advertising an output file, retry reuses the original request, and non-retryable failures stay failed.
- Snapshot: not generated because this batch changed Core export state and docs, not visible layout.

### Export Monetization Policy

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/MonetizationStateTests -only-testing:iPadSubtitleEditorTests/AdMobAdapterTests -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/unit-tests-export-monetization-policy.log
```

- Latest related log: `Reports/Logs/unit-tests-export-monetization-policy.log`
- Result: `TEST SUCCEEDED`; 28 tests passed.
- Notes: Free SRT save maps to `short_interstitial`; Free video export and subtitle+video export map to `rewarded_30s` with `requiredWatchSeconds=30`; `Remove Ads` active maps every export gate to `none`. Help copy and placeholder ad request/unit IDs passed with the same policy.
- Snapshot: not generated because this batch changed Core monetization policy and Help text, not visible layout.

### Current Subtitle Slice Contract Recheck

```bash
set -o pipefail
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleSplitDraftStateTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests | tee Reports/Logs/unit-tests-subtitle-slice-current-contract.log
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.4.1' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests | tee Reports/Logs/unit-tests-content-help-slice-contract.log
```

- Latest related logs: `Reports/Logs/unit-tests-subtitle-slice-current-contract.log`, `Reports/Logs/unit-tests-content-help-slice-contract.log`
- Result: `TEST SUCCEEDED`; 32 focused slice/timeline tests passed, then 76 ContentViewModel/Help tests passed on `OS=26.4.1`.
- Notes: iPad/iPhone split is locked to the requested contract. The gesture starts from the upper subtitle segment body and moves downward; the segment preview is cut in frame units before commit; the popup shows the original subtitle and a text slice point; moving that point refreshes the first/second text preview without moving the split frame.

```bash
FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_current_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_current_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
SIMULATOR_NAME='iPhone 17 Pro' FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_current_iphone.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_current_iphone_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_subtitle_slice_current_ipad_app.png`
- iPhone snapshot: `Reports/Snapshots/latest_subtitle_slice_current_iphone_app.png`
- Result: `BUILD SUCCEEDED`, split popup renders on both device families.

### AVAssetWriter Feasibility

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/AVAssetWriterFeasibilityTests | tee Reports/Logs/unit-tests-avasset-writer-feasibility.log
```

- Latest related log: `Reports/Logs/unit-tests-avasset-writer-feasibility.log`
- Result: `TEST SUCCEEDED`; 3 tests passed.
- Notes: `AVAssetWriterFeasibility` keeps export cue lookup frame-based, renders a subtitle overlay into destination pixel buffers, writes 12 frames to MP4 in the proof fixture, and reports rendered/written frame counts. Audio pass-through, cancellation, progress, retry, and final cleanup remain for the later export state-model item.
- Snapshot: not generated because this batch changed Core export feasibility and documentation, not visible editor UI.

### AVAssetExportSession Feasibility

```bash
set -o pipefail
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/AVAssetExportSessionFeasibilityTests | tee Reports/Logs/unit-tests-avasset-export-session-feasibility.log
```

- Latest related log: `Reports/Logs/unit-tests-avasset-export-session-feasibility.log`
- Result: `TEST SUCCEEDED`; 4 tests passed.
- Notes: `AVAssetExportSessionFeasibility` builds an `AVMutableComposition`, validates compatible MP4 presets, constructs a CoreAnimation subtitle video composition, and proves safe compatibility export without subtitle composition. The combined CoreAnimation burn-in path is intentionally documented as simulator-unstable and awaits real iPad/iPhone or AVAssetWriter validation.
- Snapshot: not generated because this batch changed Core export feasibility and documentation, not visible editor UI.

### MOV Subtitle Burn-In Export Design

```bash
set -e
test -f Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md
rg -q "MOV Subtitle Burn-In Export Design" Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md
rg -q "transparent subtitle overlay" Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md
rg -q "AVAssetExportSession" Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md
rg -q "AVAssetWriter" Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md
rg -q "AVAssetReader" Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md
rg -q "subtitles=" Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md
rg -q "rewarded_30s" Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md
rg -q "Remove Ads" Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md
rg -q "MOV subtitle burn-in export 설계" ACTION_ITEMS.md
rg -q "MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md" CODEMAP.md Docs/MOBILE_RELEASE_ROADMAP.md
```

- Latest related log: `Reports/Logs/doc-check-mov-subtitle-burn-in-export-design.log`
- Result: `mov_subtitle_burn_in_export_design=ok`.
- Notes: implementation is intentionally deferred to the next Phase 7 items. This slice documents the desktop reference, mobile AVFoundation-first architecture, Free/Remove Ads export ad policy, planned logging events, and verification gates.
- Snapshot: not generated because this batch changed export design documentation, not visible editor UI.

### Project Backup And Recovery Policy

```bash
set -e
test -f Docs/PROJECT_BACKUP_RECOVERY_POLICY.md
rg -q "Project Backup And Recovery Policy" Docs/PROJECT_BACKUP_RECOVERY_POLICY.md
rg -q "final.srt" Docs/PROJECT_BACKUP_RECOVERY_POLICY.md
rg -q "자막백업" Docs/PROJECT_BACKUP_RECOVERY_POLICY.md
rg -q "rewrite_stt_reference_tracks=False" Docs/PROJECT_BACKUP_RECOVERY_POLICY.md
rg -q "normal SRT export" Docs/PROJECT_BACKUP_RECOVERY_POLICY.md
rg -q "STT reference track hashes must stay unchanged" Docs/PROJECT_BACKUP_RECOVERY_POLICY.md
rg -q "PROJECT_BACKUP_RECOVERY_POLICY.md" CODEMAP.md Docs/MOBILE_RELEASE_ROADMAP.md
rg -q "프로젝트 백업/복구 최소 정책 작성" ACTION_ITEMS.md
```

- Latest related log: `Reports/Logs/doc-check-project-backup-recovery-policy.log`
- Result: `project_backup_recovery_policy=ok`.
- Notes: the policy follows the desktop safety intent (`프로젝트백업`, `자막백업`, and `rewrite_stt_reference_tracks=False`) but narrows mobile v1 writes to editable `final.srt` only. Full `.aissproj` JSON rewriting, numbered mobile project backups, and automatic STT-to-final reconstruction remain out of scope until explicitly implemented.
- Snapshot: not generated because this batch changed release/project policy documentation, not visible editor UI.

### Downward Segment Slice Split Contract

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleSplitDraftStateTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/EditorWidgetLayoutTests
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests
```

- Latest related logs: `Reports/Logs/unit-tests-subtitle-slice-and-editor-focus-latest.log`, `Reports/Logs/unit-tests-content-view-model-after-slice-contract.log`
- Result: `TEST SUCCEEDED` with 51 slice/help/layout tests and 62 ViewModel tests.
- Notes: iPad/iPhone split is the shared mobile gesture: slice downward from the upper part of a subtitle segment, preview-cut that segment in frame units, then use the popup text slice point to divide the original subtitle text. The committed split inserts the second subtitle, preserves frame-based timing, renumbers rows, and keeps the original text split visible before commit.

```bash
FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_split_confirm_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_split_confirm_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
SIMULATOR_NAME='iPhone 17 Pro' FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_split_confirm_iphone.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_split_confirm_iphone_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_subtitle_slice_split_confirm_ipad_app.png`
- iPhone snapshot: `Reports/Snapshots/latest_subtitle_slice_split_confirm_iphone.png`
- Result: `BUILD SUCCEEDED`, split popup renders on both device families with the original subtitle text, text slice point, and First/Second editors.

### Playback Seek Smoothing

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/PlaybackSeekPolicyTests -only-testing:iPadSubtitleEditorTests/PlaybackRefreshClockTests -only-testing:iPadSubtitleEditorTests/VideoPlaybackUXControllerTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/waveformScrubMovesPlayheadByFrameAndPausesPlayback -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/timelineInteractionPausesPlayback
```

- Latest related log: `Reports/Logs/unit-tests-playback-seek-policy-content-view-model.log`
- Result: `TEST SUCCEEDED` with 72 tests in 4 suites.
- Notes: `PlaybackSeekPolicy` keeps exact frame steps at zero tolerance and derives scrub preview tolerance from one video/display frame. `VideoPlaybackUXController.seek` now cancels pending seeks before issuing the next seek so fast waveform/timeline dragging does not replay stale positions.
- Snapshot: not generated because this batch changed playback/seek timing policy, not visible layout.

### Recent Projects

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/RecentProjectStoreTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests
```

- Latest related log: `Reports/Logs/unit-tests-recent-projects.log`
- Result: `TEST SUCCEEDED` with 80 tests in 4 suites.
- Notes: `RecentProjectStore` mirrors the desktop recent-folder idea for mobile `.aissproj` files. `ContentViewModel` records successful project opens, exposes Home recent rows, reopens a selected recent project, removes missing entries, and logs `recent_project_recorded`, `recent_project_opened`, or `recent_project_unavailable`.
- Snapshot: `Reports/Snapshots/latest_recent_projects_ipad_app.png`

### Desktop `.aissproj` Reopen Compatibility Checklist

```bash
set -e
test -f Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md
rg -q 'hydrate_text_assets=True' Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md
rg -q 'hydrate_text_assets=False' Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md
rg -q '_hot_open_subtitle_segments_cache' Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md
rg -q 'rewrite_stt_reference_tracks=False' Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md
rg -q 'stt1.srt' Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md
rg -q 'stt2.srt' Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md
rg -q 'AISSProjectFinalTrackSaver' CODEMAP.md Docs/DESKTOP_REFERENCE_CODEMAP.md
rg -q '데스크탑 앱에서 다시 열 수 있는 호환성 체크리스트 작성' ACTION_ITEMS.md
```

- Latest related log: `Reports/Logs/doc-check-aiss-project-desktop-reopen-checklist.log`
- Result: `aiss_project_desktop_reopen_checklist=ok`.
- Notes: the checklist explicitly keeps full desktop project JSON save compatibility separate from the current mobile `final.srt` only save. If desktop eager load sees the updated final text but lazy/hot-open reuses stale `_hot_open_subtitle_segments_cache`, the result is `Warn`, not Phase 6 compatibility completion.
- Snapshot: not generated because this batch changed internal release/checklist documentation, not visible editor UI.

### Desktop `.aissproj` Final-Only Save

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/AISSProjectReaderTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests
```

- Latest related log: `Reports/Logs/unit-tests-aiss-project-final-only-save.log`
- Result: `TEST SUCCEEDED` with 83 tests in 4 suites.
- Notes: `AISSProjectFinalTrackSaver` writes only `final.srt`. `ContentViewModel` routes `.aissproj` sessions through that final-only save after the SRT export ad gate, logs `aiss_project_final_srt_saved`, and keeps STT1/STT2 snapshots/read-only reference files intact.
- Snapshot: not generated because this batch changed project save behavior and Help copy, not visible editor layout.

### Desktop `.aissproj` Reference Track Preservation

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/AISSProjectReaderTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/importingAISSProjectLoadsEditableFinalSRTTrack
```

- Latest related log: `Reports/Logs/unit-tests-aiss-project-reference-tracks.log`
- Result: `TEST SUCCEEDED` with 6 Core project-reader tests. The method-level ViewModel selector did not execute under Swift Testing filtering, so the suite-level ViewModel check below is the authoritative ViewModel evidence.
- Notes: `AISSProjectEditableTrackLoader` now keeps STT1/STT2 reference tracks separate from editable final subtitles, including raw SRT content and parsed candidate rows where the files are readable.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests
```

- Latest related log: `Reports/Logs/unit-tests-content-view-model-reference-tracks.log`
- Result: `TEST SUCCEEDED` with 59 tests in 1 suite.
- Notes: `.aissproj` import stores STT1/STT2 snapshots in `projectReferenceTracks` and keeps `final.srt` as the editable `subtitles` array.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-help-aiss-reference-tracks.log`
- Result: `TEST SUCCEEDED` with 14 tests in 1 suite.
- Notes: Help Known Limits describes staged `.aissproj` support, editable `final.srt`, and preserved STT1/STT2 reference tracks.

### Desktop `.aissproj` Editable Final Track

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/AISSProjectReaderTests -only-testing:iPadSubtitleEditorTests/PairedFileResolverTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/importingAISSProjectLoadsEditableFinalSRTTrack -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/openFileTypesIncludeMovieSrtAndAISSProject -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests
```

- Latest related log: `Reports/Logs/unit-tests-aiss-project-final-track.log`
- Result: `TEST SUCCEEDED` with 30 tests in 4 suites.
- Notes: `AISSProjectEditableTrackLoader` loads desktop project editable `final.srt`, `ContentViewModel` imports `.aissproj` through `Open File`, assigns the parsed subtitles as the current editable SRT URL, applies project timeline metadata when no local video file exists, and keeps STT reference tracks in the mapped project fields for the next Phase 6 item.
- Snapshot: not generated because this batch changed project import/load plumbing and Help copy, not visible editor layout.

### Subtitle Slice Contract Recheck

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleSplitDraftStateTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-slice-contract-current-request.log`
- Result: `TEST SUCCEEDED` with 32 tests in 4 suites.
- Notes: iPad/iPhone subtitle split stays locked to the downward segment slice contract: cut the subtitle segment first in frame units, then use the popup text slice control to divide the original subtitle text into first and second subtitles.

### ATT Decision

```bash
set -e
test -f Docs/ATT_DECISION.md
rg -q "Taption v1 should not request App Tracking Transparency permission" Docs/ATT_DECISION.md
rg -q "non-personalized/contextual ads first" Docs/ATT_DECISION.md
rg -q "ATT_DECISION.md" Docs/APP_PRIVACY_DRAFT.md Docs/MONETIZATION_AND_HELP_POLICY.md Docs/MOBILE_RELEASE_ROADMAP.md CODEMAP.md
rg -q "ATT 사용 여부 결정 문서 작성" ACTION_ITEMS.md
! rg -q "NSUserTrackingUsageDescription|ATTrackingManager|ASIdentifierManager|GADApplicationIdentifier|SKAdNetworkItems" iPadSubtitleEditor iPadSubtitleEditor.xcodeproj -g "*.swift" -g "*.plist" -g "*.pbxproj"
```

- Latest related log: `Reports/Logs/att-decision-doc-check.log`
- Result: `att_decision_doc_check=ok`, `current_binary_tracking_keys_absent=ok`.
- Notes: `Docs/ATT_DECISION.md` fixes the v1 policy as no ATT prompt and no IDFA. The first real AdMob integration must keep non-personalized/contextual ads first, use UMP only for required privacy choices, and reopen the ATT decision before any personalized ads, cross-app ad measurement, IDFA access, or tracking-capable mediation.

### Subtitle Downward Slice Split And Global Canvas Recheck

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSplitPreviewTests -only-testing:iPadSubtitleEditorTests/SubtitleSplitDraftStateTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/SubtitleGlobalCanvasSnapshotTests -only-testing:iPadSubtitleEditorTests/TimelineZoomStateTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-slice-gesture-global-canvas.log`
- Result: `TEST SUCCEEDED` with 64 tests in 8 suites.
- Notes: iPad and iPhone keep the same subtitle split contract: draw downward from the upper half of a subtitle segment, preview-cut that segment in frame units before commit, then use the popup text slice control to divide the original subtitle into `First` and `Second`. Horizontal moves, short taps, diagonal scroll-like drags, and normal timeline navigation remain outside split intent.

```bash
FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_downward_slice_split_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_downward_slice_split_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
SIMULATOR_NAME='iPhone 17 Pro' FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_downward_slice_split_iphone.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_downward_slice_split_iphone_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_downward_slice_split_ipad_app.png`
- iPhone snapshot: `Reports/Snapshots/latest_downward_slice_split_iphone_app.png`
- Result: `BUILD SUCCEEDED`, split popup renders on both device families.

### Timeline Pinch-To-Fit Sensitivity

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/TimelineZoomStateTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-timeline-fit-pinch-threshold.log`
- Result: `TEST SUCCEEDED` with 29 tests in 3 suites.
- Notes: global canvas pinch-to-fit now requires a more deliberate two-finger close gesture. Normal pinch-in around `0.24-0.28` keeps the zoomed timeline instead of snapping to fit, while a stronger close still returns to fit.

### Subtitle Split Draft Preview Synchronization

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleSplitDraftStateTests -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-split-draft-state.log`
- Result: `TEST SUCCEEDED` with 45 tests in 5 suites.
- Notes: `SubtitleSplitDraftState` now owns the split popup draft. The frame cut remains fixed, while moving the popup text slice point refreshes the pre-commit subtitle segment preview text before the split is committed.

### Subtitle Segment Drag Frame Smoothing

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleDragFrameSmoothingTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-drag-frame-smoothing.log`
- Result: `TEST SUCCEEDED` with 38 tests in 3 suites.
- Notes: segment body, arrow, and diamond drag previews now pass through a frame-based one-frame reverse jitter filter. Boundary and segment drags anchor the smoother to the original frame before the first move, and a deliberate repeated reverse still lands so frame-by-frame correction remains possible.

### App Privacy Draft

```bash
bash -lc 'set -e; test -f Docs/APP_PRIVACY_DRAFT.md; rg -q "Data Not Collected" Docs/APP_PRIVACY_DRAFT.md; rg -q "Future AdMob-Enabled Draft Delta" Docs/APP_PRIVACY_DRAFT.md; rg -q "Google Mobile Ads SDK may collect" Docs/APP_PRIVACY_DRAFT.md; rg -q "NSUserTrackingUsageDescription" Docs/APP_PRIVACY_DRAFT.md; rg -q "App Privacy 초안 문서 작성" ACTION_ITEMS.md; ! rg -q "GADApplicationIdentifier|SKAdNetworkItems|NSUserTrackingUsageDescription" iPadSubtitleEditor iPadSubtitleEditor.xcodeproj -g "*.swift" -g "*.plist" -g "*.pbxproj"; printf "app_privacy_draft_doc_check=ok\ncurrent_binary_real_admob_or_att_keys=absent\n"'
```

- Latest related log: `Reports/Logs/app-privacy-draft-doc-check.log`
- Result: `app_privacy_draft_doc_check=ok`, `current_binary_real_admob_or_att_keys=absent`.
- Notes: `Docs/APP_PRIVACY_DRAFT.md` now separates the current placeholder-ad build answer (`Data Not Collected`, no ATT) from the future AdMob/UMP-enabled disclosure delta that must recheck Location, Identifiers, Usage Data, Diagnostics, Tracking, SKAdNetwork, and privacy choices.

### Subtitle Segment Slice Split Recheck

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/continuingSRTExportAdGateCompletesPlaceholderAndOpensExporter -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/removeAdsStateHidesHomeBannerAndExportGateTogether -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-slice-and-ad-gate.log`
- Result: `TEST SUCCEEDED` with 30 split/timeline slice tests.
- Notes: iPad/iPhone split remains the shared downward subtitle-segment slice workflow: the segment preview is cut first in frame units, then the popup slices the original subtitle text into `First` and `Second`.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/ContentViewModelTests
```

- Latest related log: `Reports/Logs/unit-tests-content-view-model-after-slice-note.log`
- Result: `TEST SUCCEEDED` with 57 ContentViewModel tests.
- Notes: fixed the placeholder SRT export ad-gate log test to use a real editor model instead of preview mode, because preview mode intentionally suppresses automation logs.

### Subtitle Segment Slice Split Confirmation

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:iPadSubtitleEditorTests/HelpContentTests/splitHelpMentionsSilenceAndSliceSplit
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-slice-split-reconfirm.log`
- Result: `TEST SUCCEEDED` with 30 split/timeline slice tests.
- Notes: split remains the iPad/iPhone shared flow: drag downward from the subtitle segment, preview-cut the segment in frame units, then use the popup text slice control to divide the original subtitle text into `First` and `Second`.

```bash
FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_split_reconfirm_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_split_reconfirm_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
SIMULATOR_NAME='iPhone 17 Pro' FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_split_reconfirm_iphone.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_slice_split_reconfirm_iphone_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_subtitle_slice_split_reconfirm_ipad_app.png`
- iPhone snapshot: `Reports/Snapshots/latest_subtitle_slice_split_reconfirm_iphone.png`
- Result: `BUILD SUCCEEDED`, split popup renders on both iPad and iPhone.
- Note: latest focused confirmation kept the split gesture, text slice, preview row, and frame-based timeline rows green.

### Timeline Segment Tap Selection

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/EditorWidgetLayoutTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/keyboardFreeEditingLoopCoversTouchFirstActions
```

- Latest related log: `Reports/Logs/unit-tests-timeline-segment-tap-selection.log`
- Result: `TEST SUCCEEDED` with 18 tests.
- Notes: timeline subtitle segments now keep single-tap selection separate from double-tap text editing. Single tap selects and exits transient edit popups without opening the keyboard; double tap enters timeline inline text edit. Help and test policy now describe this mobile touch flow.

```bash
DESTINATION='platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5' TEST_FILTER='iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testHelpTopicSelectionChangesDetailContent' UI_TEST_LOG_PATH='Reports/Logs/ui-test-help-timeline-single-tap-copy-script.log' Scripts/run_ui_tests.sh
```

- UI runner log: `Reports/Logs/ui-test-help-timeline-single-tap-copy-script.log`
- Result: runner launch failed before test execution with `FBSOpenApplicationServiceErrorDomain Code=1`, `RequestDenied`, `Busy`, `Application failed preflight checks`.
- Notes: the app and UITest target compiled; this is the recurring simulator runner launch issue, not an assertion failure in the new Help copy.

### Remove Ads Entitlement Restore

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/MonetizationStateTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests
```

- Latest related log: `Reports/Logs/unit-tests-remove-ads-entitlement-restore.log`
- Result: `TEST SUCCEEDED` with 75 tests.
- Notes: app launch now checks Remove Ads current entitlement once, leaves the default editing status alone when no purchase is found, suppresses SRT export ads when the entitlement is restored, and listens for StoreKit transaction updates during the session.

### Subtitle Segment Slice Split

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/SubtitleStyleSettingsTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests
```

- Latest related log: `Reports/Logs/unit-tests-split-slice-and-style.log`
- Result: `TEST SUCCEEDED` with 98 tests.
- Notes: iPad/iPhone share the same split scenario: draw downward from the upper half of a subtitle segment, cut the segment preview first, then use the popup text slice control to divide the original subtitle into first and second subtitles.

```bash
FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_split_slice_ipad.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_split_slice_ipad_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
SIMULATOR_NAME='iPhone 17 Pro' FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_split_slice_iphone.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_split_slice_iphone_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_split_slice_ipad_app.png`
- iPhone snapshot: `Reports/Snapshots/latest_split_slice_iphone.png`
- Result: `BUILD SUCCEEDED`, split popup renders on both iPad and iPhone.

### StoreKit Testing Remove Ads

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/MonetizationStateTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests
```

- Latest related log: `Reports/Logs/unit-tests-storekit-remove-ads.log`
- Result: `TEST SUCCEEDED`
- Notes: `RemoveAds.storekit` defines one non-consumable `Remove Ads` product, the shared scheme points at that StoreKit configuration, StoreKit purchase/restore/pending/cancelled results map into `MonetizationState`, and purchased/restored states suppress SRT export ads.

### Monetization State Model

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/MonetizationStateTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/defaultModeStartsEmpty -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/requestSRTExportPreparesExportSheetAndDocument -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/removeAdsStateUpdatesPurchaseLabelAndSuppressesSRTExportAds -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests
```

- Latest related log: `Reports/Logs/unit-tests-monetization-state.log`
- Result: `TEST SUCCEEDED`
- Notes: Free state maps Home/Help to banner, SRT export to short interstitial, future video/subtitle+video export to 30-second rewarded ads. Remove Ads active suppresses all ad placements. StoreKit and AdMob SDK wiring remain future items.

### Help Screen UI Tests

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests
```

- Latest related log: `Reports/Logs/unit-tests-help-ui-expanded.log`
- Result: `TEST SUCCEEDED`
- Notes: Help copy, English UI strings, downward subtitle slice gesture guards, and popup text slicing helpers passed together.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testHelpButtonOpensHelpScreen -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testHelpTopicSelectionChangesDetailContent
```

- Latest related log: `Reports/Logs/ui-tests-help-screen-expanded.log`
- Result: `TEST SUCCEEDED`
- Notes: Help opens and closes from the editor, Timeline topic changes detail content, and Split topic exposes the downward segment slice then popup text slice workflow.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testCompactHelpScreenUsesHorizontalTopicStrip
```

- Latest related log: `Reports/Logs/ui-tests-help-screen-compact.log`
- Result: `TEST SUCCEEDED`
- Notes: iPhone compact Help launches from forced Help state, uses the horizontal topic strip, and switches to Open Files detail. Test bundles now target iPhone+iPad like the app target.

### Help Screen UI

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests
```

- Latest related log: `Reports/Logs/unit-tests-help-screen-ui.log`
- Result: `TEST SUCCEEDED`
- Notes: Help open logging, Help content coverage, and English UI string checks pass.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testHelpButtonOpensHelpScreen
```

- Latest related log: `Reports/Logs/ui-tests-help-screen.log`
- Result: `TEST SUCCEEDED`
- Notes: Help button opens `screen.help`, exposes topic list/detail panels and version label, then closes back to the editor.

```bash
FORCE_HELP_SCREEN=1 SNAPSHOT_PATH=Reports/Snapshots/latest_help_screen.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_help_screen_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh
SIMULATOR_NAME='iPhone 17' FORCE_HELP_SCREEN=1 SNAPSHOT_PATH=Reports/Snapshots/iphone_help_screen.png APP_SNAPSHOT_PATH=Reports/Snapshots/iphone_help_screen_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_help_screen_app.png`
- iPhone snapshot: `Reports/Snapshots/iphone_help_screen.png`
- Result: `BUILD SUCCEEDED`, Help screen renders on iPad and iPhone.

### Help Content Model

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-help-content-model.log`
- Result: `TEST SUCCEEDED`
- Notes: Help topics now expose `summary`, `How To Use`, `Examples`, and `Notes` sections. Coverage includes Quick Start, Open Files, Edit Subtitles, Video Player, Timeline, Split, Merge, Export, Free and Pro, Privacy, and Known Limits.

### Playback CPU/Memory Diagnostics

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/PlaybackResourceSamplerTests -only-testing:iPadSubtitleEditorTests/PlaybackPerformanceMonitorTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-playback-performance.log`
- Result: `TEST SUCCEEDED`
- Notes: playback performance samples include current frame, display FPS, process CPU, RSS/virtual memory, available memory ratio, and desktop-like pressure stage.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/VideoPlaybackUXControllerTests
```

- Latest related log: `Reports/Logs/unit-tests-playback-performance-integration.log`
- Result: `TEST SUCCEEDED`
- Notes: playback sync, timeline pause/scrub, subtitle split, file pairing, exit, and lightweight player controller tests remain green.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_playback_performance.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_playback_performance_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_playback_performance_app.png`
- Result: `BUILD SUCCEEDED`, fixture SRT/video loaded and editor renders normally after adding playback diagnostics.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/subtitleSegmentSplitUsesRequestedFrameAndText
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-slice-gesture.log`
- Result: `TEST SUCCEEDED`
- Notes: iPad/iPhone subtitle split is the shared downward slice gesture: the segment is preview-cut first, then the popup slices the original subtitle text.

### Subtitle Text Slice Popup

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-text-slice.log`
- Result: `TEST SUCCEEDED`
- Notes: text slice cursor mapping, downward segment slice gesture guards, and Help copy all passed.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/ContentViewModelTests
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-text-slice-content-model.log`
- Result: `TEST SUCCEEDED`
- Notes: subtitle split commit, renumbering, undo/redo, pairing, scrub, exit, and boundary tests remain green.

```bash
FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_text_slice.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_text_slice_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_subtitle_text_slice_app.png`
- Result: `BUILD SUCCEEDED`, split popup shows the original subtitle text slice control with the segment split preview behind it.

```bash
SIMULATOR_NAME='iPhone 17' FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/iphone_subtitle_text_slice.png APP_SNAPSHOT_PATH=Reports/Snapshots/iphone_subtitle_text_slice_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPhone snapshot: `Reports/Snapshots/iphone_subtitle_text_slice.png`
- Result: `BUILD SUCCEEDED`, compact split popup uses the same text slice control.

### Playback Frame To Active Subtitle Sync

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/PlaybackSubtitleSyncTests -only-testing:iPadSubtitleEditorTests/FrameClockSyncTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-playback-active-subtitle-sync.log`
- Result: `TEST SUCCEEDED`
- Notes: current frame now resolves the real active subtitle through `PlaybackSubtitleSync`; silence rows are skipped, playback frame wins while playing, and paused manual selection remains available.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_playback_active_subtitle_sync.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_playback_active_subtitle_sync_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_playback_active_subtitle_sync_app.png`
- Result: `BUILD SUCCEEDED`, fixture SRT/video loaded with the first frame and first subtitle highlighted across player overlay, subtitle editor, and subtitle segment track.

```bash
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-playback-active-subtitle-sync.log`
- Result: app installed on connected iPad; automatic launch was denied because the iPad was locked.

### AVPlayer UX State Separation

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/VideoPlaybackUXControllerTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/VideoPresentationStateTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-avplayer-ux-controller.log`
- Result: `TEST SUCCEEDED`
- Notes: `VideoPlaybackUXController` now owns `AVPlayer` creation, observer lifecycle, play/pause/seek state, playback-end handling, and the lightweight buffering policy. `ContentViewModel` coordinates file/subtitle state and mirrors the presentation state.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_avplayer_ux_controller.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_avplayer_ux_controller_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_avplayer_ux_controller_app.png`
- Result: `BUILD SUCCEEDED`, fixture SRT/video loaded through the separated playback controller path.

```bash
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-avplayer-ux-controller.log`
- Result: app installed on connected iPad; automatic launch was denied because the iPad was locked.

### Subtitle Segment Downward Slice Gesture Conflict Guard

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-slice-gesture-conflicts.log`
- Result: `TEST SUCCEEDED`
- Notes: subtitle segment split is locked to an upper-half downward slice. Horizontal segment drag, short touch, lower-body vertical drag, and diagonal scroll-like drag are not classified as split. The split frame uses the slice entry X and is clamped inside the subtitle frame range.

```bash
FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_slice_gesture_split.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_slice_gesture_split_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_slice_gesture_split_app.png`
- Result: `BUILD SUCCEEDED`, split popup captured with fixture video/SRT loaded and segment split preview visible behind the popup.

```bash
SIMULATOR_NAME='iPhone 17' FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/iphone_slice_gesture_split.png APP_SNAPSHOT_PATH=Reports/Snapshots/iphone_slice_gesture_split_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPhone snapshot: `Reports/Snapshots/iphone_slice_gesture_split.png`
- Result: `BUILD SUCCEEDED`, same split popup path captured on iPhone portrait.

```bash
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-slice-gesture-conflicts.log`
- Result: installed and launched on connected iPad.

### Speaker Separation UX Draft

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/AppUIStringsTests -only-testing:iPadSubtitleEditorTests/SpeakerPresentationTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-speaker-ux.log`
- Result: `TEST SUCCEEDED`
- Notes: desktop speaker IDs and palette are preserved as `Speaker 1`, `Speaker 2`, `Speaker 3`; tapping a speaker chip/lane cycles assignment in the ViewModel with undo support.

```bash
FORCE_SPEAKER_PREVIEW=1 SNAPSHOT_PATH=Reports/Snapshots/latest_speaker_ux.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_speaker_ux_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_speaker_ux_app.png`
- Result: `BUILD SUCCEEDED`, subtitle editor speaker chips and timeline speaker lanes are visible.

```bash
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-speaker-ux.log`
- Result: installed and launched on connected iPad.

### Subtitle Split Preview And Merge/Delete Covered Proposal

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-merge-delete-proposal.log`
- Result: `TEST SUCCEEDED`
- Notes: downward subtitle slicing now previews the frame-based segment cut before the text split popup is committed. Arrow overlap now follows the desktop merge proposal rule: when a dragged segment covers the adjacent subtitle, the app offers `Merge` or `Delete Covered`.

```bash
FORCE_SUBTITLE_MERGE_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_merge_delete_proposal.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_merge_delete_proposal_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_merge_delete_proposal_app.png`
- Result: `BUILD SUCCEEDED`, merge/delete covered popup captured with fixture video/SRT loaded.

```bash
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-merge-delete-proposal.log`
- Result: installed and launched on connected iPad.

### Subtitle Segment Body Move

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-segment-body-move.log`
- Result: `TEST SUCCEEDED`
- Notes: dragging a subtitle segment body moves the fixed-duration subtitle in frame units, snaps to nearby subtitle/gap/timeline edges, pushes neighbors instead of overlapping them, and records one undo step on release.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_segment_body_move.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_segment_body_move_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_segment_body_move_app.png`
- Result: `BUILD SUCCEEDED`, editor renders normally with fixture video/SRT loaded.

```bash
DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-segment-body-move.log`
- Result: installed and launched on connected iPad.

### Subtitle Downward Slice Split

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-split.log`
- Result: `TEST SUCCEEDED`
- Notes: a downward Apple Pencil/finger slice on a subtitle segment opens the text split popup; commit splits timing in frame units, keeps the original row as the left subtitle, inserts the right subtitle, renumbers rows, and records one undo step.

```bash
FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_split.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_subtitle_split_app.png Scripts/capture_simulator_snapshot.sh
```

- iPad snapshot: `Reports/Snapshots/latest_subtitle_split_app.png`
- Result: `BUILD SUCCEEDED`, split popup captured.

```bash
SIMULATOR_NAME='iPhone 17' FORCE_SUBTITLE_SPLIT_POPUP=1 SNAPSHOT_PATH=Reports/Snapshots/iphone_subtitle_split.png APP_SNAPSHOT_PATH=Reports/Snapshots/iphone_subtitle_split_app.png Scripts/capture_simulator_snapshot.sh
```

- iPhone snapshot: `Reports/Snapshots/iphone_subtitle_split.png`
- Result: `BUILD SUCCEEDED`, same split popup path captured on iPhone portrait.

```bash
DEVICE_ID=00008112-000964980E45401E Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-subtitle-split.log`
- Result: installed and launched on connected iPad.

### Subtitle Boundary Push And Magnetic Snap

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-boundary-snap.log`
- Result: `TEST SUCCEEDED`
- Notes: subtitle/gap/timeline boundaries are magnetic snap candidates; arrow and diamond boundary drags keep all subtitle segments non-overlapping by pushing neighbors in frame units.

```bash
SIMULATOR_NAME='iPad (A16)' SNAPSHOT_PATH=Reports/Snapshots/latest_boundary_push_snap.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_boundary_push_snap_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_boundary_push_snap_app.png`
- Result: `BUILD SUCCEEDED`, snapshot captured.

```bash
DEVICE_ID='4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-boundary-push-snap.log`
- Result: installed and launched on connected iPad.

### Build

```bash
xcodebuild build -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
```

- Latest related log: `Reports/Logs/build-subtitle-editor-keyboard.log`
- Result: `BUILD SUCCEEDED`

### Unit Tests

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-editor-keyboard.log`
- Result: `TEST SUCCEEDED`

### Boundary Handle Hover and Drag

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests
```

- Latest related log: `Reports/Logs/unit-tests-boundary-handles-focused.log`
- Result: `TEST SUCCEEDED`
- Notes: arrow handles use single-edge drag behavior; diamond handles keep paired-boundary behavior. Hover/drag colors match the desktop handle palette.

### Subtitle Row Index Display

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests
```

- Latest related log: `Reports/Logs/unit-tests-srt-index-display.log`
- Result: `TEST SUCCEEDED`
- Notes: subtitle editor display rows preserve the parsed SRT cue index for real subtitle rows even when silence rows are inserted between them.

### Video Player Bottom Bar

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/VideoPresentationStateTests
```

- Latest related log: `Reports/Logs/unit-tests-video-player-bottom-bar.log`
- Result: `TEST SUCCEEDED`
- Notes: the current/total time and current/total frame labels are displayed as one two-line playback position box; video metadata and filename use the freed footer space and stay right-aligned.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_video_bottom_bar.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_video_bottom_bar_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_video_bottom_bar_app.png`
- Result: visible two-line playback box and right-anchored video metadata.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testPlayButtonAdvancesVideoClock
```

- Latest related log: `Reports/Logs/ui-tests-video-bottom-bar.log`
- Result: `TEST RUNNER BLOCKED`
- Notes: the simulator runner failed with `SBMainWorkspace Busy`; keep this separate from app behavior because build/unit/snapshot evidence passed.

### Unified Open File Pairing

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/PairedFileResolverTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-open-file-pairing.log`
- Result: `TEST SUCCEEDED`
- Notes: `Open File` replaces separate bottom `Open Subtitle` and `Open Video` controls. Selecting only a same-named SRT or only a same-named video resolves and loads both files together.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_open_file_pairing.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_open_file_pairing_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_open_file_pairing_app.png`
- Result: visible single `Open File` bottom control with fixture SRT/video loaded together.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testEditorAutomationIdentifiersExist
```

- Latest related log: `Reports/Logs/ui-tests-open-file-pairing.log`
- Result: `TEST RUNNER BLOCKED`
- Notes: the simulator runner failed with `SBMainWorkspace Busy`; app build, unit tests, and simulator snapshot succeeded.

### Subtitle Overlap Highlight

```bash
xcodebuild build -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
```

- Latest related log: `Reports/Logs/build-overlap-highlight.log`
- Result: `BUILD SUCCEEDED`

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-overlap-highlight.log`
- Result: `TEST SUCCEEDED`
- Notes: overlapping subtitle rows are detected by real cue timing, excluding silence rows and frame-adjacent rows. Invalid rows render red across index, time tags, delete control, and subtitle text.

```bash
LOCAL_TEST_SRT="Reports/Fixtures/overlap_highlight.srt" SNAPSHOT_PATH=Reports/Snapshots/latest_overlap_highlight.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_overlap_highlight_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_overlap_highlight_app.png`
- Result: visible red overlap styling on both conflicting subtitle editor rows.

### Boundary Handle Snap and Jitter Fix

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/TimelineViewportStateTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-boundary-snap-jitter.log`
- Result: `TEST SUCCEEDED`
- Notes: timeline boundary handles now calculate drag targets in the fixed timeline-content coordinate space. Arrow handles can extend across neighboring subtitles and snap to neighbor subtitle edges; diamond handles keep paired-boundary behavior with frame-snapped candidates.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_boundary_snap_jitter.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_boundary_snap_jitter_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_boundary_snap_jitter_app.png`
- Result: editor renders normally after boundary handle coordinate and snap changes.

```bash
DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/install_connected_device.sh
```

- Result: installed and launched on connected iPad.

### Boundary Drag Render Preview Stabilization

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/TimelineViewportStateTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-boundary-render-preview.log`
- Result: `TEST SUCCEEDED`
- Notes: boundary handle drags now update a local subtitle-track preview during the gesture and commit the real subtitle model only when the gesture ends. This avoids whole-editor SwiftUI invalidation while a handle is under the finger.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_boundary_render_preview.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_boundary_render_preview_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_boundary_render_preview_app.png`
- Result: editor renders normally after local drag-preview stabilization.

```bash
DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/install_connected_device.sh
```

- Result: installed and launched on connected iPad.

### Subtitle Segment Arrow/Text Inset Alignment

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/TimelineViewportStateTests
```

- Latest related log: `Reports/Logs/unit-tests-segment-arrow-inset.log`
- Result: `TEST SUCCEEDED`
- Notes: subtitle segment top guide lines now meet the segment top edge, boundary arrows are inset to the visible segment edge, and timeline text/edit fields use a wider edge inset so the arrow tip reads as the text-box boundary.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_segment_arrow_inset.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_segment_arrow_inset_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_segment_arrow_inset_app.png`
- Result: visible subtitle segment arrows moved inward to the segment-box boundary.

```bash
DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/install_connected_device.sh
```

- Result: installed and launched on connected iPad.

### Frame-Based Subtitle Boundary Drag

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/FrameClockSyncTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/TimelineViewportStateTests
```

- Latest related log: `Reports/Logs/unit-tests-frame-based-drag.log`
- Result: `TEST SUCCEEDED`
- Notes: subtitle boundary drag preview now stores and renders integer `startFrame`/`endFrame` ranges instead of mutating subtitle second-based `start`/`end` during the gesture. Seconds are only derived when committing the edit or displaying time.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_frame_based_drag.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_frame_based_drag_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_frame_based_drag_app.png`
- Result: editor renders normally after frame-range drag preview changes.

```bash
DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/install_connected_device.sh
```

- Result: installed and launched on connected iPad.

### Timeline Segment Keyboard Snapshot

```bash
SHOW_SOFTWARE_KEYBOARD=1 FORCE_KEYBOARD_LAYOUT=1 FORCE_TIMELINE_INLINE_EDIT=1 COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_timeline_keyboard_visible_app.png`
- Result: visible iOS software keyboard with timeline-focused edit layout.

### Subtitle Editor Keyboard Snapshot

```bash
SHOW_SOFTWARE_KEYBOARD=1 FORCE_SUBTITLE_EDITOR_INLINE_EDIT=1 COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_subtitle_editor_keyboard_visible_app.png`
- Result: visible iOS software keyboard with top subtitle editor preserved.

### Boundary Handle Selection Grace

```bash
xcodebuild build -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49'
```

- Latest related log: `Reports/Logs/build-boundary-handle-grace.log`
- Result: `BUILD SUCCEEDED`
- Notes: subtitle segment diamond and arrow handles now keep their selected/hover color through small touch jitter and a short release grace period. Visible icon sizes are unchanged; the touch target and drag dead zone are slightly larger.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests
```

- Latest related log: `Reports/Logs/unit-tests-boundary-handle-grace.log`
- Result: `TEST SUCCEEDED`

```bash
SIMULATOR_NAME='iPad (A16)' SNAPSHOT_PATH=Reports/Snapshots/latest_boundary_handle_grace.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_boundary_handle_grace_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_boundary_handle_grace_app.png`
- Result: simulator snapshot captured after boundary handle interaction tuning.

```bash
DEVICE_ID='4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-boundary-handle-grace.log`
- Result: installed and launched on connected iPad.

### Subtitle Arrow Overwrite Trim UX

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=F2668D08-9FBF-4F11-9587-D341E9C6CB49' -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-arrow-overwrite.log`
- Result: `TEST SUCCEEDED`
- Notes: single-edge subtitle arrows now follow the desktop overwrite scenario. Extending an arrow trims the previous/next subtitle by frame, deletes a fully covered neighbor, preserves no-overlap rows, updates live drag state, and commits one undo step on release. Diamond paired-boundary behavior remains separate.

```bash
SIMULATOR_NAME='iPad (A16)' SNAPSHOT_PATH=Reports/Snapshots/latest_arrow_overwrite.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_arrow_overwrite_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_arrow_overwrite_app.png`
- Result: simulator snapshot captured after arrow overwrite trimming changes.

```bash
DEVICE_ID='4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' Scripts/install_connected_device.sh
```

- Latest related log: `Reports/Logs/device-install-arrow-overwrite.log`
- Result: installed and launched on connected iPad.

### Timeline Player Sync

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/TimelinePlayerSyncTests -only-testing:iPadSubtitleEditorTests/VideoPresentationStateTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/TimelineViewportStateTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-timeline-player-sync.log`
- Result: `TEST SUCCEEDED`
- Notes: player time, video badge text, waveform playhead, and subtitle segment playhead now share `TimelinePlayerSync`, which snaps AVPlayer time to one frame clock before UI state is exposed.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_timeline_player_sync.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_timeline_player_sync_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_timeline_player_sync_app.png`
- Result: simulator snapshot captured after frame-locked player/timeline sync changes.

### Waveform Low-Resolution Cache Model

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/WaveformLowResolutionCacheTests -only-testing:iPadSubtitleEditorTests/WaveformPeaksTests -only-testing:iPadSubtitleEditorTests/AudioWaveformExtractorTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-waveform-cache.log`
- Additional related log: `Reports/Logs/unit-tests-waveform-cache-content-model.log`
- Result: `TEST SUCCEEDED`
- Notes: `WaveformLowResolutionCache` now stores normalized waveform peaks in 2x decimation levels, selects detail by visible duration and pixel width, and exposes desktop-like column height/speech flags for the next rendering step.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_waveform_cache.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_waveform_cache_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_waveform_cache_app.png`
- Result: simulator snapshot captured after waveform cache model integration.

### Waveform 2D Cache Render

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/WaveformLowResolutionCacheTests -only-testing:iPadSubtitleEditorTests/TimelineViewportLayoutTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-waveform-2d-render.log`
- Result: `TEST SUCCEEDED`
- Notes: waveform panel Canvas now renders directly from `WaveformLowResolutionCache` columns instead of repeatedly downsampling source peaks in the view.

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/SubtitleSegmentSliceGestureTests -only-testing:iPadSubtitleEditorTests/SubtitleTextSliceTests -only-testing:iPadSubtitleEditorTests/SubtitleTimelineRowsTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:iPadSubtitleEditorTests/HelpContentTests/splitHelpMentionsSilenceAndSliceSplit
```

- Latest related log: `Reports/Logs/unit-tests-subtitle-slice-split.log`
- Result: `TEST SUCCEEDED`
- Notes: iPad/iPhone subtitle split remains the downward segment slice flow: cut preview first, then popup text slicing from the original subtitle.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_waveform_2d_render.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_waveform_2d_render_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_waveform_2d_render_app.png`
- Result: simulator snapshot captured after waveform 2D cache rendering.

## Known Verification Notes

- UI test runner can fail independently with Xcode/simulator launch issues such as `IDELaunchParametersSnapshot: no debugger version`.
- When UI runner fails, separate runner instability from app behavior and keep build/unit/snapshot evidence current.
- Simulator software keyboard screenshots require hardware keyboard connection to be disabled.

## Latest Morning Report

- `Reports/Morning/latest.md`

## Next QA Need

- Run a connected iPad/iPhone install check when the device is available and unlocked.
- Add/restore stable UI automation for double-tap timeline text editing once simulator runner stability is acceptable.

### Waveform Async Loader

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/WaveformAsyncLoaderTests -only-testing:iPadSubtitleEditorTests/WaveformLowResolutionCacheTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests
```

- Latest related log: `Reports/Logs/unit-tests-waveform-async.log`
- Result: `TEST SUCCEEDED`
- Notes: waveform extraction and cache building now run through a cancellable utility-priority background loader; the model only commits the newest request on the MainActor.
- Subtitle split note: iPad/iPhone split remains the downward subtitle-segment slice flow; the segment previews as cut first, then the popup slices the original subtitle text.

```bash
SNAPSHOT_PATH=Reports/Snapshots/latest_waveform_async.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_waveform_async_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_waveform_async_app.png`
- Result: simulator snapshot captured after async waveform loading changes.

### Waveform Fallback Timeline

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/WaveformAsyncLoaderTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests
```

- Latest related log: `Reports/Logs/unit-tests-waveform-fallback.log`
- Result: `TEST SUCCEEDED`
- Notes: empty waveform results now enter `fallback no waveform`; the timeline keeps frame scrub and subtitle segment editing available.

```bash
LOCAL_TEST_VIDEO="$PWD/Reports/Fixtures/no_audio_fallback_8s.mp4" LOCAL_TEST_SRT="$PWD/Reports/Fixtures/no_audio_fallback_8s.srt" SNAPSHOT_PATH=Reports/Snapshots/latest_waveform_fallback.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_waveform_fallback_app.png COPY_VIDEO_FIXTURE_FOR_SNAPSHOT=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_DELAY=4 Scripts/capture_simulator_snapshot.sh
```

- Snapshot: `Reports/Snapshots/latest_waveform_fallback_app.png`
- Result: no-audio video snapshot captured; waveform panel shows fallback ruler lane while subtitle segments remain editable.

### Recent Project Bookmark Hardening

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/RecentProjectStoreTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests
```

- Latest related log: `Reports/Logs/unit-tests-recent-project-bookmark-hardening.log`
- Result: `TEST SUCCEEDED`
- Notes: same-basename SRT/video pairing remains green, and recent `.aissproj` reopen now resolves bookmark URLs first, starts access on that restored URL, then performs file existence and project load in the same scope. Added regression proof that a stale stored path still reopens through bookmark-backed resolution.
