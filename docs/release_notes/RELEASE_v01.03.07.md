# RELEASE v01.03.07

Release app version: `01.03.07`
Document version: `01.03.07-ios`
App build number: `339`

Status: `KEYBOARD_SCENE_HOTFIX` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope — dual-agent review fixes over the 338 keyboard redesign

- Enter now commits+exits on the embedded (portrait/main) timeline surface
  (second TimelineInteractionCallbacks construction was missing the wiring).
- The internal-scene keyboard hold survives scrubs/navigation/timeline play
  (edit-exit hold flag; transient release no longer tears it down), and the
  deferred blur can no longer resurrect a dismissed session (zombie session
  re-latching pencil/play/flicker).
- Hardware-keyboard connect ends the hold so Space/F2 rearm.
- Pencil at low zoom is blocked BEFORE pausing/creating a gap subtitle, and
  the button dims via the zoom gate.
- Session-ending touches (row/video-widget dismiss) exit with the scene style
  (internal keeps the keyboard).
- Timeline block double-taps retarget only an ACTIVE session (entry stays
  pencil/F2-only); dense-overlay double-tap selects otherwise.
- F2 inside the text view = save+exit (true toggle).
- Playback centering second path (visibleTarget .playback) gated by scene.
