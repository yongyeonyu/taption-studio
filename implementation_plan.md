# 2026-06-22 project delete and autosave recovery hardening

## User Request

- Add a delete menu to the Project list.
- Show the launch recovery prompt only when a real autosave exists.
- Run autosave every 10 seconds regardless of ad state.
- Gate autosave recovery with an ad for free users.
- Apply the changes to both normal mode and edit mode, and confirm with
  Jammini.

## Jammini Review

- Hangyeol flagged project-delete scope, existing ad-gate state isolation, and
  security-scope timing as the main risks.
- Seorin flagged normal/edit autosave parity, focused text entry preservation,
  export-ad collision, and managed-folder deletion boundaries.
- Dex adopted the managed-delete guard, background autosave write isolation,
  dedicated `.autosaveRecovery` monetization placement, and shared subtitle edit
  autosave path. The broader ad state-machine redesign is deferred because this
  patch keeps recovery on its own request/session path.

## Plan

1. Add Project-list delete affordances without changing the browser layout.
2. Allow physical deletion only for `.aissproj` files directly inside the
   managed `Documents/project` folder; remove only the sibling `.assets` folder.
3. Remove the matching recent-project entry after deletion and never touch
   Photos or external file originals.
4. Replace trailing autosave debounce with a repeating 10-second dirty-session
   autosave loop.
5. Move autosave file writes to a background task and use a generation token so
   explicit save cleanup cannot be undone by stale in-flight writes.
6. Prompt for autosave recovery only when the latest backup contains real,
   non-empty subtitles.
7. Add `.autosaveRecovery` as an isolated monetization placement and restore
   only after the ad completion/fallback callback returns.
8. Verify normal-mode timing edits and edit-mode text edits both flow through
   `refreshSubtitleUnsavedChanges()` into the same autosave scheduler.

## Validation Plan

- `git diff --check`
- focused project/autosave/monetization/string tests
- focused playback/render performance tests already present in the same
  worktree
- generic iOS build

---

# 2026-06-22 playback render clock isolation

## User Request

- Proceed with the full playback smoothness patch after the iPad log confirmed
  that CPU/frame drops remain after the sampling/logging trim.
- Keep visible UI/UX and feature behavior unchanged.
- Follow-up: fix the playhead tail/handle clipping observed on iPad playback
  after the render isolation patch.

## Evidence

- Connected iPad post-sampling log:
  `ios/Reports/Automation/20260622-203152-ipad-post-sampling-patch-latest.jsonl`
- App/project/photo video load paths are healthy.
- Frame-drop diagnostics decreased from 44 unique drops to 26 unique drops, but
  playback samples still show process CPU near `99-101%`.
- Remaining owner seam is `TimelinePlaybackRenderClock` invalidating
  `TimelineViewportCanvas` with `@Published interpolatedTime` at up to 120Hz.

## Plan

1. Keep playback observer cadence, centered playhead behavior, gestures, and
   visual UI unchanged.
2. Split timeline layout into:
   - a source-frame content layout for waveform/segment/ruler construction
   - a high-refresh motion layout for content offset and playhead position
3. Move the display-link clock into a small render layer that stores already
   constructed content, so 120Hz ticks no longer re-run the expensive content
   builder.
4. Apply the high-refresh visual content movement as a transform in that render
   layer, while keeping gesture hit-testing on the source-frame layout.
5. Keep the playhead render layer explicitly framed to the viewport and use the
   shared waveform playhead metrics for handle top/height so the tail is not
   clipped while moving.
6. Leave source-frame `videoState` publishes responsible for refreshing visible
   waveform ranges and visible subtitle block sets.
7. Validate with focused viewport/playback/playhead tests and a generic iOS
   build.

## Validation Plan

- `git diff --check`
- focused playback/viewport/playhead tests
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused playback/viewport/playhead tests passed:
  `ios/Reports/Logs/playback-render-clock-isolation-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/playback-render-clock-isolation-generic-build-20260622.log`
- Jammini render-isolation review was adopted for the clock-scope split and
  transform-based visual movement. Gesture hit-testing remains on the
  source-frame layout to avoid coordinate drift during playback interruption.
- iPad playhead tail/handle clipping follow-up was handled by explicitly
  framing the render-layer playhead to the viewport and reusing the shared
  waveform playhead metrics for handle bounds.

---

# 2026-06-22 playback selection and diagnostics trim

## User Request

- Continue the next playback smoothness patch after connected-iPad log review.
- Keep visible UI/UX and feature behavior unchanged.

## Evidence

- Connected iPad automation log:
  `ios/Reports/Automation/20260622-201539-ipad-run-check-latest.jsonl`
- Playback runs with `display_fps=120` / `observer_fps=120`, while source video
  is `59.94fps`.
- During playback, process CPU repeatedly reaches about `99-101%`.
- `timeline_playback_render_frame_drop` reported 44 unique drops, with a maximum
  `actual_ms=188.91` and `missed_frames=22`.
- Playback-start input trace briefly shows center lock false before it recovers.

## Plan

1. Preserve the current playback renderer, centered playhead, selection visuals,
   and editing behavior.
2. On normal playback start, avoid the selected-subtitle `nil -> active subtitle`
   round trip by syncing to the active subtitle after playback becomes active.
3. Avoid eager resource sampling on every playback tick by evaluating
   `PlaybackResourceSampler.sample()` only after the performance monitor confirms
   the sample interval has elapsed.
4. During normal-mode playback subtitle selection changes, skip the heavy editor
   input trace because `playback_active_subtitle_synced` already records the
   playback-specific evidence.
5. Keep both waveform and subtitle timeline display-link clocks active, but let
   only one viewport surface emit frame-drop diagnostics so duplicate diagnostic
   writes do not add load.
6. Validate with focused playback/viewport tests and a generic iOS build.

## Validation Plan

- `git diff --check`
- focused playback/viewport tests
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused playback/viewport tests passed:
  `ios/Reports/Logs/playback-selection-diagnostics-trim-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/playback-selection-diagnostics-trim-generic-build-20260622.log`
- Jammini review was adopted for lazy playback resource sampling. The larger
  SwiftUI display-link isolation rewrite is deferred because it is a broader
  rendering architecture change.

---

# 2026-06-22 playback render transaction animation trim

## User Request

- Apply the next rendering-speed patch.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep the current display-link playback interpolation and centered-playhead
   behavior unchanged.
2. During playback interpolation only, disable implicit SwiftUI animations for
   the timeline viewport render subtree so high-frequency playhead/content
   movement does not inherit unrelated view animations.
3. Leave scrubbing, pinch/pan, selection focus, and mode-transition animations
   unchanged by scoping the transaction to `followsPlaybackCentered &&
   !isPlayheadScrubbing`.
4. Validate with focused playback/viewport tests and a generic iOS build.

## Validation Plan

- `git diff --check`
- focused playback/viewport tests
- generic iOS build

## Validation Results

- `git diff --check` passed.
- 11-inch focused playback/viewport tests passed:
  `ios/Reports/Logs/playback-render-transaction-trim-focused-tests-20260622.log`
- 13-inch focused playback/viewport tests passed:
  `ios/Reports/Logs/playback-render-transaction-trim-13inch-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/playback-render-transaction-trim-generic-build-20260622.log`

---

# 2026-06-22 playback render publish trim and frame-drop diagnostics

## User Request

- Make rendering faster and smoother for screen transitions, playback, and
  subtitle segment editing.
- Execute recommended patch 1 and 5:
  - reduce redraw scope during playback
  - add frame-drop diagnostics before deeper optimization
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep the existing `CADisplayLink` playback interpolation path so playhead and
   timeline motion can still run at the device refresh rate.
2. Stop publishing `videoState` for playback ticks where only `currentTime`
   changed while the visible frame, metadata, and active subtitle state are
   unchanged.
3. Add low-frequency timeline render hitch diagnostics from the display-link
   clock so real-device logs can distinguish UI render stalls from AVPlayer
   decoder/access-log drops.
4. Validate with focused playback policy tests, playback refresh tests, and a
   generic iOS build.

## Validation Plan

- `git diff --check`
- focused playback publish/diagnostic tests
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused playback publish/refresh tests passed:
  `ios/Reports/Logs/playback-render-publish-trim-focused-tests-20260622.log`
- 13-inch focused playback publish/refresh tests passed:
  `ios/Reports/Logs/playback-render-publish-trim-13inch-focused-tests-20260622.log`
- viewport playback-center and scrub coalescer tests passed:
  `ios/Reports/Logs/playback-render-publish-trim-viewport-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/playback-render-publish-trim-generic-build-20260622.log`
- Jammini rendering ideation review was adopted for the redraw-publish trim and
  diagnostic route. Larger `drawingGroup()` / placeholder / async mount
  approaches are deferred because they can change visible text rendering or
  mode-transition appearance.

---

# 2026-06-22 VAD waveform speech-region release evidence

## User Request

- Execute the next patch.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Treat the live `VAD waveform speech-region highlight release evidence`
   queue item as evidence packaging, not a feature change.
2. Re-run the smallest focused tests covering media speech-region extraction,
   async loader/cache behavior, waveform overlay layout, model progress/range
   publication, and VAD snap lookup.
3. Update active release docs so the implemented waveform speech-region path is
   represented by current proof instead of stale queue wording.

## Validation Plan

- focused VAD/waveform speech-region tests
- generic iOS build
- `git diff --check`

## Validation Results

- `git diff --check` passed.
- focused VAD/waveform speech-region tests passed:
  `ios/Reports/Logs/vad-waveform-release-evidence-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/vad-waveform-release-evidence-generic-build-20260622.log`

---

# 2026-06-22 volume window gesture removal cleanup

## User Request

- Execute the next patch.
- Clean the worktree with commit and push.
- Upload a new TestFlight build.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep volume slider tap/drag behavior unchanged while the window gesture
   surfaces are active.
2. Clear internal panning/dragging flags when the window-backed volume slider
   views are removed or uninstalled so stale window gestures cannot leak into
   the next interaction.
3. Do not emit extra drag-ended callbacks during removal; this is silent cleanup
   only.

## Validation Plan

- `git diff --check`
- focused keyboard-preserving touch policy tests
- generic iOS build
- release version validation
- TestFlight archive/export/upload

## Validation Results

- `git diff --check` passed.
- release version validation passed:
  `cd ios && Scripts/validate_version.sh`
- 11-inch focused keyboard-preserving touch policy tests passed:
  `ios/Reports/Logs/release-01.00.15-52-11inch-volume-keyboard-tests-20260622.log`
- 13-inch focused keyboard-preserving touch policy tests passed:
  `ios/Reports/Logs/release-01.00.15-52-13inch-volume-keyboard-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/release-01.00.15-52-generic-build-20260622.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-52.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-52/Taption.ipa`
  - upload: `ios/Reports/Logs/testflight-upload-01.00.15-52.log`
  - App Store Connect: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `d5aca64c-55a9-4bc4-960b-15a507289f4a`.

---

# 2026-06-22 volume interaction delayed end token

## User Request

- Execute the next patch.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep volume slider tap, drag, player volume, and system volume behavior
   unchanged.
2. Add a lightweight interaction-end sequence token so a stale
   `endInteractionSoon()` task cannot close a newer volume interaction.
3. Invalidate pending delayed endings when a new volume drag starts or the
   slider disappears.

## Validation Plan

- `git diff --check`
- focused keyboard-preserving touch policy tests
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused keyboard-preserving touch policy tests passed:
  `ios/Reports/Logs/volume-interaction-delayed-end-token-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/volume-interaction-delayed-end-token-generic-build-20260622.log`

---

# 2026-06-22 video keyboard touch deactivation cleanup

## User Request

- Execute the next patch.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep video tap/playback behavior unchanged while the overlay is active.
2. End any in-flight keyboard-preserving touch when the video overlay is
   deactivated, removed from the window, or removed from its superview.
3. Reuse the existing idempotent touch-end guard so duplicate teardown paths do
   not double-fire the keyboard-preserving end callback.

## Validation Plan

- `git diff --check`
- focused keyboard-preserving touch policy tests
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused keyboard-preserving touch policy tests passed:
  `ios/Reports/Logs/video-keyboard-touch-deactivation-cleanup-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/video-keyboard-touch-deactivation-cleanup-generic-build-20260622.log`

---

# 2026-06-22 trackpad UIView removal cleanup

## User Request

- Execute the next patch.
- Run simulator validation, apply any fixes, then clean the worktree with a
  commit and push.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep trackpad pan, pinch, playhead drag, two-finger slice, and touch-point
   rendering behavior unchanged during active interactions.
2. Extend the existing SwiftUI transient cleanup so an interrupted trackpad
   pinch settles the next pinch baseline on the current zoom scale.
3. Add a UIKit `willMove(toWindow: nil)` cleanup path for `TimelineTrackpadUIView`
   that clears active touches, touch-point layers, keyboard-preserving touch
   state, playhead movement mode, and pending hold timers without committing a
   pan/pinch/slice action.

## Validation Plan

- `git diff --check`
- focused trackpad/viewport/zoom tests
- generic iOS build
- 11-inch iPad simulator tests
- 13-inch iPad simulator tests

## Validation Results

- `git diff --check` passed.
- focused trackpad/viewport/zoom tests passed:
  `ios/Reports/Logs/trackpad-uiview-removal-cleanup-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/trackpad-uiview-removal-cleanup-generic-build-20260622.log`
- 11-inch iPad simulator tests passed:
  `ios/Reports/Logs/simulator-11-inch-trackpad-uiview-removal-cleanup-20260622.log`
- 13-inch iPad simulator tests passed:
  `ios/Reports/Logs/simulator-13-inch-trackpad-uiview-removal-cleanup-20260622.log`

---

# 2026-06-22 trackpad transient cleanup on disappear

## User Request

- Execute the next performance patch.
- Run simulator validation, apply any fixes, then clean the worktree with a
  commit and push.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep trackpad pan, pinch, playhead drag, and two-finger slice behavior
   unchanged.
2. Reuse the existing interaction-disable cleanup path as a single helper.
3. Call the same cleanup when `TimelineTrackpadView` disappears so transient
   anchors, jitter filters, and movement-mode flags cannot carry into the next
   touch session.
4. Make `finishPan` explicitly own pan anchor cleanup with `defer`, even though
   the current finished path also clears it inside navigation.

## Validation Plan

- `git diff --check`
- focused trackpad policy/state tests
- generic iOS build
- 11-inch iPad simulator tests
- 13-inch iPad simulator tests

## Validation Results

- `git diff --check` passed.
- focused trackpad policy/state tests passed:
  `ios/Reports/Logs/trackpad-gesture-cleanup-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/trackpad-gesture-cleanup-generic-build-20260622.log`
- 11-inch iPad simulator tests passed:
  `ios/Reports/Logs/simulator-11-inch-trackpad-gesture-cleanup-20260622.log`
- 13-inch iPad simulator tests passed:
  `ios/Reports/Logs/simulator-13-inch-trackpad-gesture-cleanup-20260622.log`

---

# 2026-06-22 global canvas scrub cancel recovery

## User Request

- Execute the next performance patch.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep global canvas scrub frame mapping and viewport centering unchanged.
2. Add `@GestureState` tracking to the global canvas scrub gesture so cancelled
   SwiftUI drags cannot leave `isScrubGestureActive` stuck.
3. Use deferred cancel recovery so normal `.onEnded` cleanup and final scrub
   commit still win first.
4. Guard deferred cancel recovery with a session token so an old recovery task
   cannot close a rapid next drag session.

## Validation Plan

- `git diff --check`
- focused `SubtitleGlobalCanvasSnapshotTests`
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused `SubtitleGlobalCanvasSnapshotTests` passed:
  `ios/Reports/Logs/global-canvas-scrub-cancel-recovery-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/global-canvas-scrub-cancel-recovery-generic-build-20260622.log`

---

# 2026-06-22 viewport gesture cancel recovery

## User Request

- Execute the next performance patch.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep timeline pan and pinch update behavior unchanged during active gestures.
2. Add explicit cancel recovery to timeline zoom and viewport state so a
   cancelled SwiftUI gesture settles its next interaction baseline on the
   current scale/offset.
3. Wire `TimelineViewportGestureModifier` to `@GestureState` reset and
   `onDisappear` cleanup for pan/pinch active flags, with deferred cancel
   recovery so normal `.onEnded` cleanup wins first.
4. Add focused state tests for cancelled pan and cancelled pinch restart
   baselines.

## Validation Plan

- `git diff --check`
- focused `TimelineZoomStateTests`
- focused `TimelineViewportStateTests`
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused `TimelineZoomStateTests` and `TimelineViewportStateTests` passed:
  `ios/Reports/Logs/viewport-gesture-cancel-recovery-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/viewport-gesture-cancel-recovery-generic-build-20260622.log`

---

# 2026-06-22 timeline scrub session callback coalescing

## User Request

- Commit/push the previous patch, then execute the next performance patch.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Leave scrub frame calculation and per-frame playback seek callbacks unchanged.
2. Coalesce the SwiftUI scrub gesture's session-level callbacks so
   `onScrubSelectionChanged(true)` and `onUserNavigationStarted()` fire once
   per drag session instead of every `onChanged` tick.
3. Use `@GestureState` reset and `onDisappear` cleanup so a cancelled SwiftUI
   drag cannot leave the scrub session flag stuck active.
4. Keep the UIKit-backed high-priority scrub overlay unchanged because it
   already owns a `hasActiveTouch` session guard.

## Validation Plan

- `git diff --check`
- focused `TimelineScrubSeekCoalescerTests`
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused `TimelineScrubSeekCoalescerTests` passed:
  `ios/Reports/Logs/timeline-scrub-session-callback-coalescing-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/timeline-scrub-session-callback-coalescing-generic-build-20260622.log`

---

# 2026-06-22 boundary handle duplicate frame dispatch trim

## User Request

- Commit/push the previous patch, then execute the next performance patch.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep boundary/diamond drag math and commit behavior unchanged.
2. Add per-handle duplicate dispatch guards so repeated `onChanged` ticks with
   the same target frame do not re-enter the gesture manager.
3. Include drag behavior in the arrow guard so moving-mode promotion still
   dispatches even when the frame is unchanged.
4. Reset guard state on drag end and interaction reset.

## Validation Plan

- `git diff --check`
- focused `SubtitleFrameTrackGestureManagerTests`
- focused ContentViewModel boundary/drag tests
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused `SubtitleFrameTrackGestureManagerTests` passed:
  `ios/Reports/Logs/boundary-handle-duplicate-dispatch-trim-gesture-tests-20260622.log`
- focused ContentViewModel boundary/drag tests passed:
  `ios/Reports/Logs/boundary-handle-duplicate-dispatch-trim-contentviewmodel-boundary-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/boundary-handle-duplicate-dispatch-trim-generic-build-20260622.log`

---

# 2026-06-22 immediate drag preview duplicate schedule trim

## User Request

- Execute the next patch after the drag preview logging hot-path trim.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Keep boundary/diamond drag on the existing display-link preview path.
2. For whole-segment move and multi-selection move, keep the immediate preview
   publish path and remove the redundant display-link scheduling of the same
   already-published frame ranges.
3. Validate with focused drag manager tests, focused boundary ViewModel tests,
   and a generic iOS build.

## Validation Plan

- `git diff --check`
- focused `SubtitleFrameTrackGestureManagerTests`
- focused ContentViewModel boundary/drag tests
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused `SubtitleFrameTrackGestureManagerTests` passed:
  `ios/Reports/Logs/immediate-drag-preview-schedule-trim-gesture-tests-20260622.log`
- focused ContentViewModel boundary/drag tests passed:
  `ios/Reports/Logs/immediate-drag-preview-schedule-trim-contentviewmodel-boundary-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/immediate-drag-preview-schedule-trim-generic-build-20260622.log`

---

# 2026-06-22 drag preview logging hot-path trim

## User Request

- Execute the next patch after the touch responsiveness work.
- Keep visible UI/UX and feature behavior unchanged.

## Plan

1. Preserve the existing drag preview/commit math.
2. Reduce synchronous work inside subtitle drag `onChanged` ticks by moving
   diagnostic field construction behind the existing diagnostic-signature guard.
3. Apply the same hot-path trim to:
   - boundary/diamond drag preview logging
   - whole segment move preview logging
   - multi-selection move preview logging
4. Validate with diff check, focused gesture-manager tests, and a generic iOS
   build.

## Validation Plan

- `git diff --check`
- focused `SubtitleFrameTrackGestureManagerTests`
- focused `ContentViewModelTests+Boundary`
- generic iOS build

## Validation Results

- `git diff --check` passed.
- focused `SubtitleFrameTrackGestureManagerTests` passed:
  `ios/Reports/Logs/drag-preview-log-hotpath-gesture-tests-20260622.log`
- focused ContentViewModel boundary/drag tests passed:
  `ios/Reports/Logs/drag-preview-log-hotpath-contentviewmodel-boundary-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/drag-preview-log-hotpath-generic-build-20260622.log`

---

# 2026-06-22 touch scrub responsiveness patch

## User Request

- Apply the patch sequence for lighter touch response:
  1. render the touch point layer immediately
  2. soften playhead-handle drag start detection
  3. split global-canvas drag preview from commit work
  4. coalesce logging and selection sync
  5. run focused tests plus 11-inch / 13-inch simulator checks, and real-device
     proof if available

## Plan

1. Keep visible UI and feature behavior unchanged.
2. Move trackpad touch-point drawing from SwiftUI state updates to direct
   `CALayer` updates inside the UIKit touch surface.
3. Let the playhead handle start horizontal scrubbing with a smaller direct
   horizontal intent while preserving the existing vertical slice threshold.
4. During global-canvas drag, update playback preview/playhead immediately but
   defer subtitle-selection synchronization until the drag finishes.
5. Coalesce duplicate-frame scrub events and trace logs for global-canvas and
   trackpad-playhead scrub sessions.

## Validation Plan

- `git diff --check`
- focused `TimelineTrackpadGesturePolicyTests`
- focused timeline scrub / editor tests affected by the scrub callback
- 11-inch and 13-inch simulator focused test/build slices
- connected iPad install/launch if a device is available

## Validation Results

- `git diff --check` passed.
- 11-inch focused gesture tests passed:
  `ios/Reports/Logs/touch-responsiveness-gesture-tests-20260622.log`
- 11-inch deferred selection scrub test passed:
  `ios/Reports/Logs/touch-responsiveness-deferred-selection-test-20260622.log`
- 13-inch focused gesture + deferred selection tests passed:
  `ios/Reports/Logs/touch-responsiveness-13inch-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/touch-responsiveness-generic-build-20260622.log`
- connected devices were present but unavailable, so physical iPad install/finger
  response proof was not run:
  `ios/Reports/Logs/touch-responsiveness-devices-20260622.log`
- Broad `ContentViewModelTests` was also attempted once, but it failed on
  existing save-ad/project-browser cases in the current dirty worktree, so it is
  not used as proof for this scoped patch:
  `ios/Reports/Logs/touch-responsiveness-contentviewmodel-tests-20260622.log`

---

# 2026-06-22 recent projects temporary storage

## User Request

- When Clear Cache is used, clear the recent project list too.
- Store the recent project list inside the Taption editor temporary folder.

## Plan

1. Add a recent-project storage location under `TaptionTemporaryWorkspace`.
2. Move default `RecentProjectStore` persistence from `UserDefaults` to that
   temporary-workspace JSON file.
3. Keep legacy `UserDefaults` decoding as a one-time migration path, then remove
   the legacy key so Clear Cache cannot repopulate old recents.
4. Clear in-memory `recentProjects` when `clearTemporaryWorkspace()` runs.
5. Keep project files in `Documents/project`; only the recent-history list is
   temporary.
6. Keep Project browser display able to show managed project files without
   re-persisting them as recents.

## Validation Plan

- `git diff --check`
- focused `RecentProjectStoreTests`
- focused `TaptionTemporaryWorkspaceTests`
- focused `ContentViewModelTests+Import` project-browser slice if touched
- generic iOS build if compile risk appears

## Validation Results

- `git diff --check` passed.
- focused `RecentProjectStoreTests` + `TaptionTemporaryWorkspaceTests` passed:
  `ios/Reports/Logs/recent-project-temp-store-focused-tests-20260622-144020.log`
- focused project-browser ViewModel test passed:
  `ios/Reports/Logs/recent-project-temp-store-project-browser-test-20260622-144115.log`
- generic iOS build passed:
  `ios/Reports/Logs/recent-project-temp-store-generic-build-20260622-144157.log`

---

# 2026-06-22 release 01.00.15 build 51 closeout

## User Request

- Clean the worktree.
- Commit and push to GitHub `main`.
- Build up TestFlight.

## Plan

1. Keep marketing version `01.00.15`.
2. Increment TestFlight build number from `50` to `51`.
3. Validate version/docs, focused 11-inch and 13-inch simulator slices, and
   generic iOS build.
4. Archive, export, and upload build `51`.
5. Update release proof docs with App Store Connect result.
6. Commit and push `main`, then confirm clean worktree.

## Validation Results

- `git diff --check` passed.
- `cd ios && Scripts/check_agent_harness.sh` passed.
- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.15`.
- 11-inch focused tests passed:
  `ios/Reports/Logs/release-01.00.15-51-11inch-focused-tests-20260622.log`
- 13-inch focused tests passed:
  `ios/Reports/Logs/release-01.00.15-51-13inch-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/release-01.00.15-51-generic-build-20260622.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-51.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-51/Taption.ipa`
  - upload: `ios/Reports/Logs/testflight-upload-01.00.15-51.log`
  - App Store Connect: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `05fc4e8f-cb64-45b0-a7a5-1e884a8d3edf`

---

# 2026-06-22 subtitle drag responsiveness optimization

## User Request

- Make subtitle segment length adjustment, whole-segment move, and diamond drag
  feel faster and more immediate.
- Do not change visible UI/UX or add/remove features.

## Plan

1. Keep the current preview/commit behavior intact.
2. Reduce repeated work inside drag `onChanged` paths:
   - skip duplicate display-link range scheduling when the same preview was just emitted
   - reuse same-frame whole-segment move resolution during a drag tick burst
   - reuse cached drag rows/frame ranges across segment and selection move sessions
   - reuse cached drag rows/frame ranges across boundary/diamond drag sessions
   - avoid repeated ViewModel preview publish/log when the target frame did not change
   - stop selection-move `onChanged` from mutating the ViewModel subtitle array
   - keep the video info button outside the center-playback hit area
3. Leave undo, autosave, history, and final mutation on release paths.
4. Validate with focused gesture/model tests and a generic iOS build.

## Validation Plan

- `git diff --check`
- focused `SubtitleFrameTrackGestureManagerTests` drag/move preview tests
- focused `ContentViewModelTests+Boundary` boundary/diamond tests
- `xcodebuild -destination 'generic/platform=iOS' build -quiet`

---

# 2026-06-22 last edited subtitle restore marker

## User Request

- Store the last edited subtitle segment position in the Taption project file.
- When the project is saved, the red marker should disappear in the current session.
- When the project is opened again, show that last edited position in the global
  canvas and subtitle timeline widget with a red visual marker.

## Plan

1. Extend `.aissproj` local project metadata with
   `editor_state.workspace.last_edited_segment`.
2. Store a resilient hint instead of a live selection:
   - current segment UUID string
   - cue index
   - start frame
   - end frame
   - playhead frame
   - deterministic text hash
3. On project load, resolve that hint against the freshly parsed subtitles using
   UUID first, then cue index/start/end/text hash fallbacks.
4. Keep restored marker state separate from `selectedSubtitleID` and
   `editingTimelineSubtitleID`.
5. Draw red outline markers in:
   - `SubtitleGlobalCanvasView`
   - subtitle timeline segment chrome overlay
6. Clear the marker after a successful local project save.

## Validation Plan

- `git diff --check`
- focused project save/load test for marker persistence and clear-on-save
- focused render/context compile tests for timeline/global marker plumbing

---

# 2026-06-22 release 01.00.15 performance harness closeout

## User Request

- Clean the worktree.
- Commit and push to GitHub `main`.
- Bump release version to `01.00.15`.
- Build and upload TestFlight.

## Scope

1. Bundle the current dirty worktree into release `01.00.15 (50)`:
   - managed Project browser follow-up
   - touch responsiveness optimization
   - performance-only playback/VAD optimization
   - source/test layout split
   - Taption Agent Harness docs/script wiring
2. Update release version surfaces:
   - `AppVersion.swift`
   - Xcode `MARKETING_VERSION`
   - Xcode `CURRENT_PROJECT_VERSION`
   - `TaptionTests.swift`
   - `docs/releases/RELEASE_v01.00.15.md`
   - active bootstrap/handoff/versioning docs
3. Verify locally before archive/export/upload.
4. Commit, tag, push `main`, push `v01.00.15`, and confirm clean worktree.

## Guardrails

- Do not add new UI/UX behavior in this release-closeout batch.
- Keep TestFlight upload proof separate from behavior proof.
- Preserve all existing dirty work as owner-requested release content unless a
  direct validation failure forces a narrow fix.
- Jammini review is advisory; Dex owns final release, commit, push, and upload.

## Validation Plan

- `git diff --check`
- `cd ios && Scripts/check_agent_harness.sh`
- `cd ios && Scripts/validate_version.sh`
- focused 11-inch simulator tests for version/project browser/touch surface
- focused 13-inch simulator tests for project browser/touch surface
- generic iOS build
- TestFlight archive/export/upload for `01.00.15 (50)`

## Validation Results

- `git diff --check` passed.
- `cd ios && Scripts/check_agent_harness.sh` passed.
- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.15`.
- 11-inch focused tests passed:
  `ios/Reports/Logs/release-01.00.15-11inch-focused-tests-20260622.log`
- 13-inch focused tests passed:
  `ios/Reports/Logs/release-01.00.15-13inch-focused-tests-20260622.log`
- generic iOS build passed:
  `ios/Reports/Logs/release-01.00.15-generic-build-20260622.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-50.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-50/Taption.ipa`
  - upload: `ios/Reports/Logs/testflight-upload-01.00.15-50.log`
  - App Store Connect: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `e1cd0cb8-baa5-4f8a-9c8b-bc936c536d63`

---

# 2026-06-22 Taption Agent Harness adaptation

## Goal

Apply the useful LazyCodex-style operating model to Taption as a clean-room
local workflow, not as an external install or copied agent package.

## Scope

1. Add `docs/AGENT_HARNESS.md` as the Taption source of truth for:
   - project memory
   - planning
   - execution
   - review
   - verified completion
   - local diagnostics
2. Add `ios/Scripts/check_agent_harness.sh` so workflow wiring is verifiable.
3. Link the new harness from `AGENTS.md`, `docs/README.md`,
   `docs/VALIDATION.md`, and `docs/HANDOFF.md`.
4. Keep app UI/UX, product behavior, and source code behavior unchanged.

## Guardrails

- Do not install LazyCodex or OmO in this workspace in this batch.
- Do not copy external prompts, scripts, routing rules, or templates.
- Preserve the existing dirty worktree.
- Keep validation docs-only unless script wiring requires a shell check.

## Validation Plan

- `cd ios && Scripts/check_agent_harness.sh`
- `git diff --check`

---

# 2026-06-22 smoothness architecture plan

## User Request

- Commit and push the current work before planning.
- Create a fundamental plan to make Taption feel smoother and more immediate.
- Do not change visible UI/UX, do not add or remove features, and do not change
  approved interaction behavior.
- Do not reject large changes just because they are large.
- Use all available agents and Jammini for review.
- Treat timeline/edit time as video-frame accurate only at settle/commit points;
  live rendering does not need to be capped to the video's source FPS.
- Investigate GPU, NPU, CPU cores, and internet references before ranking ideas.

## Pre-Plan Commit

- Committed and pushed current work before planning:
  - `17812e891 Stabilize playhead rendering and VAD cache`
  - branch: `main`
  - remote: `origin/main`
- `git status --short --branch` was clean immediately after the push.

## Hard Invariants

1. No visible UI/UX changes.
2. No feature addition/removal while applying performance-only patches.
3. Playback and drag visuals may update at display cadence, including 120 Hz,
   while final edit commits remain video-frame accurate.
4. Every risky patch needs a rollback switch or a narrow owner revert path.
5. Simulator proof is not enough for the final smoothness claim; connected iPad
   playback and drag logs are required.

## Agent Meeting Summary

- Hangyeol: highest leverage is reducing state publishing and SwiftUI tree
  invalidation during playback/drag. GPU/NPU work is useful only after the
  render/state ownership path is clean.
- Seorin: proof must compare baseline versus patch using p95/p99 drag latency,
  hitch ratio, dropped frames, resource samples, VAD cold/warm timings, and
  11-inch/13-inch layout invariants.
- Yujin: perceived immediacy should come from display-linked visual preview
  first, with seek/merge/selection commit coalesced behind it.
- Jammini: resource sampler lazy evaluation is the safest immediate patch;
  render-clock isolation is the most important larger playback patch. Blanket
  `drawingGroup()` and drag-time placeholder text are deferred because they can
  alter visual behavior.

## Internet Research Anchors

- Apple ProMotion / variable refresh guidance:
  `https://developer.apple.com/videos/play/wwdc2021/10147/`
  - Use display link timing rather than source FPS or plain timers.
  - Use `targetTimestamp` and runtime display cadence to keep motion smooth
    through 60/120 Hz and thermal/low-power transitions.
- Apple UI hitch guidance:
  `https://developer.apple.com/videos/play/tech-talks/10855/`
  - Hitches happen when app commit or render-server work misses the VSYNC
    deadline; on iPad Pro 120 Hz the practical budget is about 8.33 ms.
- Apple Metal overview:
  `https://developer.apple.com/metal/`
  - Metal is a low-overhead GPU/compute API, but a full renderer rewrite should
    be deferred until state invalidation and caching are measured.
- Apple Accelerate overview:
  `https://developer.apple.com/accelerate/`
  - vDSP/vForce are better first targets for waveform/VAD numeric loops than
    hand-written Swift loops.
- Apple Core ML performance guidance:
  `https://developer.apple.com/videos/play/wwdc2022/10027/`
  and `https://developer.apple.com/videos/play/wwdc2024/10161/`
  - Neural Engine/GPU usage is valuable for Core ML models, but current WebRTC
    VAD should not be swapped casually because detection output is user-visible.

## Ranked Patch Plan

### P0. Lazy Playback Resource Sampling

Owner files:
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Taption/Core/Common/Diagnostics/PlaybackResourceSampler.swift`
- `ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift`

Problem:
- Playback sampling can touch expensive resource probes on a display-rate path.
- Mach thread/resource sampling is diagnostic work, not UI work.

Plan:
1. Change the performance monitor API so resource sampling is a lazy closure.
2. Call the closure only when the monitor actually emits a sample.
3. Keep existing automation fields unchanged when a sample is emitted.

Expected effect:
- Immediate reduction in playback CPU spikes with no UI/UX behavior change.

Rollback:
- Revert the call-site/API change only.

Validation:
- `PlaybackPerformanceMonitorTests`
- `PlaybackRefreshClockTests`
- 60-120 second connected iPad playback log before/after.

### P0. Display-Cadence Playback Render Isolation

Owner files:
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
- `ios/Taption/UI/Release/TimelinePlayheadView.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `ios/Taption/UX/Release/PlaybackRefreshClock.swift`

Problem:
- Playback visuals should feel like display motion, not source-video frame
  stepping.
- Existing display-link interpolation exists, but the render tree can still
  cause broader SwiftUI invalidation.

Plan:
1. Keep video-frame accuracy for paused/settled frame selection.
2. During playback, drive motion from display-link `targetTimestamp` and actual
   display cadence.
3. Move only transform/offset/playhead overlay state on display ticks.
4. Prevent waveform/ruler/subtitle block bodies from recomputing on every
   display tick unless their data changed.
5. Add an environment rollback switch for the old render path while validating.

Expected effect:
- Playback timeline and subtitle flow should look continuous on 120 Hz iPad.

Rollback:
- Disable the isolated render path and return to the current render layer.

Validation:
- `TimelineViewportLayoutTests`
- `PlayheadVisualStateTests`
- connected iPad playback logs:
  `timeline_playback_render_frame_drop`, `playback_performance_sample`,
  `video_playback_diagnostic`.

### P0. Drag Visual Preview First, Model Commit Later

Owner files:
- `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift`
- `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`
- `ios/Taption/UI/Release/VideoTimelinePanels.swift`
- `ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift`
- `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
- `ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift`

Problem:
- Segment length, diamond move, merge/overwrite, and selection move paths can
  still update the subtitle model during high-frequency drag.

Plan:
1. Keep the current visual design and gesture semantics.
2. Publish local visual preview at display cadence.
3. Cache snap/merge candidates inside a drag session.
4. Coalesce expensive overlap/merge decisions.
5. Prepare existing snap haptics at gesture begin and throttle repeated haptic
   fire; do not add new feedback semantics.
6. Commit the authoritative subtitle model on release or stable frame changes.

Expected effect:
- Handles and segments should feel attached to the finger while preserving
  frame-accurate final edits.

Rollback:
- Per-behavior flag to restore live model-preview updates.

Validation:
- `SubtitleFrameTrackGestureManagerTests`
- `SubtitleBoundarySnappingTests`
- connected iPad drag latency logs with p50/p95/p99.

### P1. Active Subtitle Sync Boundary Index

Owner files:
- `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift`
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`

Problem:
- Long projects can pay repeated subtitle scanning costs during playback.

Plan:
1. Build a frame-range index/cache for non-gap subtitles.
2. During playback, update active subtitle only when the playhead crosses the
   next known boundary.
3. Preserve edit-mode cursor and highlighted subtitle sync behavior.

Expected effect:
- Less model churn and fewer selection publishes during playback.

Rollback:
- Fall back to existing linear scan path.

Validation:
- playback sync unit tests
- edit-mode entry from highlighted subtitle
- connected iPad playback log for long subtitle fixtures.

### P1. Waveform/VAD Render Cache and SIMD Extraction

Owner files:
- `ios/Taption/UI/Release/DetailedWaveformView.swift`
- `ios/Taption/Core/Release/Media/WaveformLowResolutionCache.swift`
- `ios/Taption/Core/Release/Media/AudioWaveformExtractor.swift`
- `ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift`
- `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`

Problem:
- Large files and VAD/waveform rendering can repeat numeric and visible-range
  work that should be cached or vectorized.

Plan:
1. Keep the newly added project VAD cache as the warm-load fast path.
2. Add descriptor-based caches for visible waveform columns and speech regions.
3. Move RMS/downmix/resample candidates to Accelerate/vDSP where numeric drift
   tests prove equivalence.
4. Use task priority and cancellation so import/VAD never blocks touch paths.

Expected effect:
- Faster large-file cold loads and much faster warm project opens.

Rollback:
- Keep Swift-loop extractor as a fallback behind a compile/runtime switch.

Validation:
- numeric equivalence tests for waveform/VAD extraction
- cold/warm VAD benchmark logs
- large file open-to-first-frame and open-to-waveform-visible logs.

### P2. Global Canvas and Trackpad Immediate Preview

Owner files:
- `ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift`
- `ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift`
- `ios/Taption/UI/Release/TimelineTrackpadView.swift`
- `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
- `ios/Taption/UX/Release/TimelineScrubSeekCoalescer.swift`

Problem:
- The touch point layer is already immediate, but viewport/seek/selection can
  still move behind the finger when heavier work is coupled to the drag.

Plan:
1. Keep CAShapeLayer touch point updates.
2. Move viewport box and local preview immediately.
3. Keep AVPlayer seek and selection sync coalesced behind the visual preview.
4. Exact seek/selection commit remains on release/settle.

Expected effect:
- Trackpad, global canvas, and playhead drag feel lighter without changing
  visible controls.

Rollback:
- Restore existing coalescer-only path.

Validation:
- trackpad gesture policy tests
- connected iPad touch-to-preview latency logs.

### P2/P3. GPU, Metal, and NPU Strategy

Plan:
1. Do not start with a full Metal timeline rewrite.
2. First use GPU-friendly transforms and isolated layers where they preserve
   identical output.
3. Consider narrow Metal/Canvas waveform rendering only after render invalidation
   and cache work are measured.
4. Do not replace WebRTC VAD with a Core ML/NPU VAD model until we can prove
   equal or better speech-region output. This is a product-behavior risk, not
   just a performance patch.
5. If a Core ML model is later introduced, use Xcode/Core ML performance reports
   and Instruments to confirm CPU/GPU/Neural Engine placement.

Validation:
- Instruments: Animation Hitches, Time Profiler, Core Animation, Core ML/GPU
  only if the relevant patch uses those stacks.

## Execution Order

1. P0 lazy resource sampler.
2. P0 playback render invalidation isolation.
3. P0 drag preview/model commit split for boundary and diamond paths.
4. P1 active subtitle sync boundary index.
5. P1 waveform/VAD render cache and Accelerate experiments.
6. P2 global canvas / trackpad preview consistency.
7. P2/P3 Metal/Core ML experiments only after baseline numbers prove the need.

## Evidence Gates

Before first patch:
- Capture connected iPad baseline for:
  - playback 60-120 seconds
  - drag boundary/diamond 20 attempts
  - large file open
  - VAD cold and warm project open

After each patch:
- `git diff --check`
- focused owner tests only
- 11-inch simulator focused smoke
- 13-inch simulator focused smoke
- connected iPad log proof for the touched behavior

Success criteria:
- UI/UX snapshots and interaction semantics unchanged.
- p95/p99 touch-to-preview latency improves or stays flat.
- playback hitch/drop diagnostics improve or stay flat.
- CPU/RSS/memory pressure improves or stays flat.
- VAD cache/signature prevents stale reuse.

---

# 2026-06-22 playback tail clipping and VAD project cache

## Evidence

- Latest iCloud TaptionLogs query returned no uploaded log file.
- Direct iPad app-container logs were collected:
  - `ios/Reports/Automation/20260622-213916-ipad-playhead-tail-vad-cache-latest.jsonl`
  - `ios/Reports/Automation/20260622-213916-ipad-playhead-tail-vad-cache-input.jsonl`
- The latest real playback window was 2026-06-22 21:34:42-21:34:58 KST.
- Logs still show 120 Hz observer/display cadence with playback render frame drops, but the playhead tail clipping is a visual-layer issue that the JSONL logs cannot directly prove.
- User report narrows the bug: drag is fine, playback clips the playhead tail.

## Plan

1. Keep the existing render-clock isolation patch.
2. Stop drawing the subtitle-body playhead tail inside transformed content while playback interpolation is active.
3. Draw the subtitle-body playhead tail from the fixed playhead overlay instead, keeping the same opacity and visual contract.
4. Add an optional `editor_state.workspace.waveform_speech_regions` block to local `.aissproj` saves.
5. On project load, restore stored VAD speech ranges immediately and cancel the scheduled VAD request. If the cache is missing, disabled, or old-project absent, fall back to the existing VAD loader.

## Validation Plan

- `git diff --check`
- Focused tests:
  - `LocalAISSProjectStoreTests`
  - `AISSProjectReaderTests`
  - `PlayheadVisualStateTests`
  - `TimelineViewportLayoutTests`
- Generic iOS build if focused tests pass.
- Connected iPad install/run because the reported clipping only appears on playback behavior.
- targeted diff review for the new docs/script wiring

## Validation Results

- `cd ios && Scripts/check_agent_harness.sh` passed:
  `Agent harness wiring OK`
- `git diff --check` passed.
- Jammini handoff
  `.agents/sentinel/handoffs/review_project_browser_latency_agent_harness_20260622.md`
  was reviewed. Tiered evidence gates were adopted; always-on Xcode pre-build
  hooks and fixture expansion were deferred because they change developer
  workflow beyond this request.

---

# 2026-06-22 structural refactor toward mode/layer/source separation

## Goal

Refactor the Taption code layout so the project is easier to navigate by:

1. Orientation and mode:
   - landscape
   - portrait
   - edit mode
   - normal mode
2. Source surface:
   - Release
   - Beta
   - Common
3. Layer:
   - UI
   - UX
   - Common/Core

Completion requires the longest source/test code file to be 2,000 lines or less.

## Guardrails

- Preserve existing app UI/UX and behavior while moving or splitting files.
- Prefer extension/file splits before moving app sources between folders.
- Keep Xcode target membership and package/resource behavior verified after every split.
- Do not mix this structural refactor with feature changes.
- Keep unrelated dirty changes intact.

## Current Evidence

- Current branch: `main`
- Current longest source/test file after this pass:
  - `ios/TaptionTests/UI/ContentViewModelTests+Edit.swift`: 1,957 lines
- Files over 2,000 lines:
  - none under `ios/Taption` and `ios/TaptionTests` for `*.swift`, `*.m`, `*.h`, `*.c`
- Existing source-surface/layer separation already present:
  - `ios/Taption/Core/{Release,Beta,Common}`
  - `ios/Taption/UI/{Release,Beta,Common}`
  - `ios/Taption/UX/{Release,Beta,Common}`
- Orientation/mode separation now has explicit owner folders for the low-risk slices moved in this pass:
  - `UI/Release/Pad`
  - `UI/Release/Phone`
  - `UI/Release/Landscape/EditMode`
  - `UI/Release/EditMode`
  - `UI/Release/NormalMode`
  - `UI/Release/Mode`
  - `UX/Common/Orientation/Landscape`
  - `UX/Common/Orientation/Portrait`
  - `UX/Common/Mode`
  - `UX/Common/Mode/EditMode`

## Completed In This Refactor Step

1. Split `ContentViewModelTests+Edit.swift`
   - Moved `Edit Part 3` boundary/split/playhead tests into
     `ContentViewModelTests+Boundary.swift`.
   - Result: original file reduced from 2,706 lines to 1,957 lines.
2. Split `SubtitleTimelineRowsTests.swift`
   - Moved single-edge/boundary move tests into
     `SubtitleTimelineRowsSingleEdgeTests.swift`.
   - Result: original file reduced from 2,366 lines to 1,551 lines.
3. Move low-risk app source files into mode/orientation folders
   - `UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift`
   - `UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift`
   - `UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift`
   - `UI/Release/Mode/EditorCanvasView+Mode.swift`
   - `UI/Release/Mode/EditorMode.swift`
   - `UI/Release/Mode/VideoTimelinePanels+ModePresentation.swift`
   - `UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift`
   - `UX/Common/Orientation/Landscape/EditorFrameLayout+LandscapeEditing.swift`
   - `UX/Common/Orientation/Portrait/EditorWidgetLayout+PadPortrait.swift`
   - `UX/Common/Mode/EditMode/EditorWidgetLayout+KeyboardEditing.swift`
   - `UX/Common/Mode/EditorUIMode.swift`
4. Extract normal-mode timeline navigation without behavior changes
   - Moved existing normal playback/scrub navigation functions from
     `EditorCanvasView+Actions.swift` into
     `UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift`.
   - Function names, call sites, and bodies were preserved.

## Validation So Far

- `git diff --check` passed.
- Focused split tests passed:
  - `ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame`
  - `ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenSpeechRangesChange`
  - `SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping`
  - `SubtitleTimelineRowsTests/singleEdgeMoveEndReordersAfterNextWhenTouchingItsBand`
- Focused mode/folder tests passed:
  - `EditorWidgetLayoutTests`
  - `TimelineTrackpadSurfaceLayoutTests`
  - `EditorUIModeTests`
  - moved split test smoke cases
- 11-inch simulator focused tests passed after the `NormalMode` extraction:
  - `iPad Air 11-inch (M4)`
  - log: `ios/Reports/Logs/refactor-normalmode-11inch-tests-20260622.log`
- 13-inch simulator focused tests passed after the `NormalMode` extraction:
  - `iPad Air 13-inch (M4)`
  - log: `ios/Reports/Logs/refactor-normalmode-13inch-tests-20260622.log`
- Jammini-requested owner checks:
  - `Scripts/validate_version.sh` passed (`Version OK: 01.00.14`).
  - `SubtitleTimelineRowsTests` full suite passed on `iPad Air 11-inch (M4)`.
    log: `ios/Reports/Logs/refactor-completion-11inch-timeline-rows-full-20260622.log`
  - Structural 13-inch suite passed on `iPad Air 13-inch (M4)`, including
    `SubtitleTimelineRowsTests`, split/boundary smoke, snap-cache smoke, mixed
    recent-project smoke, and save-ad smoke.
    log: `ios/Reports/Logs/refactor-completion-13inch-structural-tests-20260622.log`
  - Full `ContentViewModelTests` owner suite was attempted and failed in a
    broader mixed batch, but the failing import/recent-project and monetization
    groups passed when run directly:
    `ios/Reports/Logs/refactor-completion-import-failing-group-20260622.log`,
    `ios/Reports/Logs/refactor-completion-monetization-failing-group-20260622.log`.
    This is tracked as broader suite-state risk, not as a structural move failure.
- Generic iOS build passed:
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - log: `ios/Reports/Logs/refactor-normalmode-generic-build-20260622.log`
- Long-file audit passed:
  - no source/test code files over 2,000 lines in `ios/Taption` or `ios/TaptionTests`.

## Closeout Notes

1. Jammini structure audit arrived at
   `.agents/sentinel/handoffs/review_refactor_structure_audit_20260622.md` with
   `ACCEPT (with caution on PBXProj Membership)`. The membership caution is
   covered by filesystem-synchronized Xcode root groups, 11/13 simulator test
   execution, and generic iOS build proof.
2. Further splitting of large shared host files is intentionally deferred unless a
   future owner request gives a semantic boundary. The remaining root files are
   shared hosts rather than pure landscape/portrait/edit/normal owners.

## Deferred Candidates

- `UI/Release/EditorCanvasView.swift`
  - still a mixed canvas host; do not move until it is split into smaller mode-neutral pieces.
- `UI/Release/VideoTimelinePanels.swift`
  - still shared timeline host; keep in Release root until mode-neutral versus mode-specific parts are clearer.
- `UX/Common/EditorWidgetLayout.swift`
  - shared base layout contracts; leave at common root unless a future split is pure orientation-specific.

---

# 2026-06-22 fixed review agent role cards

## User Request

- Create stable `한결`, `서린`, and `유진` agents.
- Seed `유진` as the Taption editor workflow owner with review/support-only
  guardrails.

## Plan

1. Add repo-local role cards under `.agents/sentinel/agents/`.
2. Keep all three agents review/support-only by default; Dex remains owner for
   patching, validation, release, commit, and user closeout.
3. Link the role-card contract from `docs/AGENT_HARNESS.md`.
4. Extend the harness checker so missing role cards fail fast.
5. Add a physical handoff pointer so future sessions can find the created
   roles without relying on chat-only ACK text.

## Validation Plan

- `cd ios && Scripts/check_agent_harness.sh`
- `git diff --check`
