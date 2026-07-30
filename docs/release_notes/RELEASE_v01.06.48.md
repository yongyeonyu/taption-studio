# Taption 01.06.48 (680)

- Release app version: `01.06.48`
- Document version: `01.06.48-ios`
- App build number: `680`

This candidate carries forward the build-679 editor fixes and makes the bottom
status log fit portrait layouts without discarding long messages.

## Portrait bottom status log

- Portrait mode shows only the newest bottom status-log entry.
- A long portrait status message wraps to additional lines instead of being
  truncated.
- Landscape mode keeps the existing three-entry, single-line presentation.

## Video-surface gesture ownership

- An otherwise-unassigned drag beginning inside the video stage is now owned
  by that stage instead of being eligible for the neighbouring subtitle-list
  scroll hierarchy.
- Video canvas adjustment keeps its existing pan and pinch ownership.
- `video_surface_drag_ownership` records the beginning and end of the isolated
  gesture so physical verification can distinguish it from legitimate
  `center_follow_command` subtitle scrolling.

## Shared build lock

- The build lock now records its owner with shell-portable output.
- zsh keeps the lock after `taption_build_lock_acquire` returns and releases it
  on normal exit and `ERR_EXIT`; bash uses the matching EXIT/signal cleanup.
- Explicit release, normal shell exit and error exit pass in both supported
  shell paths.

## Home settings propagation

- Opening an FCPXML project no longer reloads an older user-default interface
  snapshot or overwrites the active settings with values embedded in that
  project.
- Theme, control, display, speech, system, special-button placement and
  keyboard-binding settings selected on Home now remain active when the normal
  editor opens.
- Subtitle style, video-canvas state and clip-analysis values remain
  document-owned and continue to restore from the selected project.
- `editor_settings_updated` now records the originating surface and all
  interface-setting fields. `editor_settings_project_open_resolved` records
  the active theme, the project snapshot theme and whether the active settings
  were preserved.

## Fast-drag visible presentation ownership

- During a paused non-pinch interaction, the already-resident four-viewport
  Canvas is the visible waveform and receives the same render-clock
  translation and Core Animation submission as ruler, clip and subtitle lanes.
- After the interaction ends, Metal remains hidden until its drawable callback
  confirms that the exact latest generation reached the display.
- Two-finger zoom stays on retained vector presentation, preserving sharp
  subtitle text, fixed-size arrows and touch chrome.

## Evidence status

- Portrait status-log focused simulator result:
  `ios/Reports/portrait-status-log-focused-20260730T173515Z.xcresult`:
  28 passed, 0 failed, 0 skipped.
- Generic iOS Release build passed for build 680.
- The owner physically confirmed the build-679 normal-mode fast drag is
  synchronized. The video-stage vertical drag still scrolls the subtitle
  editor and remains an open product FAIL.
- The build-677 interaction-fallback focused simulator result is
  `ios/Reports/waveform-interaction-fallback-focused-20260730T155000Z.xcresult`:
  13 passed, 0 failed, 0 skipped.
- The build-677 combined subtitle-vector, all-arrow, pinch and waveform result
  is
  `ios/Reports/waveform-interaction-fallback-regression-20260730T155400Z.xcresult`:
  76 passed, 0 failed, 0 skipped.
- Final interface-settings store/model regression:
  `ios/Reports/home-settings-propagation-final-regression-20260730T162600Z.xcresult`:
  57 passed, 0 failed, 0 skipped.
- Final real-project settings propagation proof:
  `ios/Reports/home-settings-propagation-all-fields-20260730T162500Z.xcresult`:
  1 passed, 0 failed, 0 skipped.
- Version and documentation validation passed.
- Release build, connected-iPad install, launch and installed bundle readback
  passed at `01.06.46 (678)`.
- The owner changed the Home theme to `orange` and opened a representative
  project whose stored theme was `blue`. Physical appearance passed and
  `ios/Reports/home-settings-device-678-20260730T162800Z/20260731-013501-iPad14_6-678-owner-pass-latest.jsonl`
  records `accent_theme=orange`, `project_accent_theme=blue` and
  `settings_preserved=true`.
- The build-678 current-device log was collected at
  `ios/Reports/current-device-678-20260731T021100Z/20260731-021215-iPad14_6-678-current-latest.jsonl`.
  The newest session reports identical lane frames and offsets after the
  orientation-transition sample; visual fast-drag judgment remains a separate
  physical gate.
- The focused simulator class ran 66 tests: 65 passed. Its one failure,
  `unifiedClipOverlayUsesWhiteLabelsGrayBoxesAndPlayheadOnlyWaveformTint`, is a
  pre-existing source-contract mismatch against `WaveformPanelView.swift` and
  does not touch the video-panel change. The new video ownership assertions
  passed.

## Evidence boundary

The simulator result proves compilation and the source-level ownership
contract. It does not prove touch routing on a physical iPad. Build, install
and readback for 680 are separate gates, followed by owner observation of the
portrait status-log count and wrapping. The video vertical-drag remains a
separate open defect after the owner's build-679 physical FAIL.
