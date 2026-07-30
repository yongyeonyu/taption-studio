# Taption 01.06.46 (678)

- Release app version: `01.06.46`
- Document version: `01.06.46-ios`
- App build number: `678`

This candidate carries forward the build-677 normal-mode fast-drag
presentation fix and makes the Home and normal editor share one live
interface-settings state.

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
- The owner's build-678 physical fast-drag verdict remains pending.

## Evidence boundary

The simulator results prove model/store persistence, project-open ownership
and diagnostic fields. The build/install/readback records prove the delivered
binary label, and the owner's observation plus same-session log prove Home
theme propagation on the physical iPad. Fast-drag motion remains a separate
unproved physical gate.
