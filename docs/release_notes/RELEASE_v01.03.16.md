# RELEASE v01.03.16

Release app version: `01.03.16`
Document version: `01.03.16-ios`
App build number: `348`

Status: `EDIT_MODE_KEYBOARD_PLAYBACK_CONTRACT` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope (edit-mode keyboard/playback contract — Dex-implemented, KPD-reviewed & merged)

Root cause (from v344 iPad logs): play re-entered a stale text focus → timeline
navigation → playback stopped within ~102ms; trackpad scrub called commit/exit →
retention released → soft keyboard hid. Fix preserves the editing session across
playback instead of tearing it down.

Owner contract (verified by KPD review, all points PASS):
- Soft keyboard never auto-dismisses in edit mode; only the explicit iOS hide key
  dismisses it (drag/scroll/play/tap-elsewhere retain it).
- Play suspends only the caret; the edit session + soft keyboard stay up and
  playback runs (`suspendSubtitleEditingCursorForPlayback`, was
  `commitAndExitSubtitleEditing`).
- Stop restores the caret at the END of the subtitle under the playhead; a gap
  leaves no caret while keeping the keyboard, restoring on segment entry.
- Tapping a row during playback pauses and focuses that row (caret at end).

Instrumentation: keyboard lifecycle id; text-view create/replace/dismantle;
responder become/resign; retention + global shortcut; will/did show/hide; explicit
hide; trackpad began/changed/ended/cancelled; gap suppression + document-end caret.

Merge: cherry-picked `277b42dd5` + `c71db39e9` from `dex/keyboard-playback-diagnostics`
onto 347 (code+tests only; no version/l10n conflict). Dex validation 19/19 tests
PASS + generic build PASS. Follow-up: behavioral tests for gap-no-caret and
tap-to-pause (currently source-scan only).
