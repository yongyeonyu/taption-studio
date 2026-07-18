# RELEASE v01.03.23

Release app version: `01.03.23`
Document version: `01.03.23-ios`
App build number: `355`

Status: `OWNER_KEYBOARD_PLAYBACK_STOP_RESTORE_FIX` / `A_ONLY_B_DEFERRED` / `NOT_UPLOADED`

## Scope (owner batch: dex-owner-keyboard-ui-batch-355)

Owner-approved combined batch A (keyboard/playback stop-restore contract) and
B (UI batch). This version lands the **A** correctness delta only; the **B**
visual/feature items are deferred (see the delegate packet response — they need
on-device iteration against the owner screenshots and belong on a follow-up
device-verified batch).

### A — playback-stop caret restore (device evidence: `playback-stop-diagnosis-20260718-122445`)

Root cause: on stop inside subtitle edit mode the caret restore ran twice — once
synchronously from `togglePlaybackFromSubtitleEditingTimeline()` before the
playhead committed (stale frame 643) and once from the authoritative
`EditorCanvasView.onChange(of: isPlaying)`. The stale pass restored against the
segment playback STARTED from and the row-focus change re-selected it through a
seek-to-segment-start route, so the playhead snapped back (start 643 → cross into
804 → snap to 643).

Fixes:
- fix(playback): remove the duplicate synchronous stop transition from
  `togglePlaybackFromSubtitleEditingTimeline()`. The single authoritative
  `onChange(of: isPlaying)` observer now drives the restore against the committed
  stop frame (item 3/5/10).
- feat(playback): new pure `PlaybackStopCaretRestorePolicy.restoreTargetID`
  resolves the restore target from the committed stop frame; a cross-boundary stop
  restores the segment under the ACTUAL stop frame, a gap returns nil (keyboard
  retained, no caret). `editableSubtitleAtCurrentPlayheadID()` delegates to it.
- fix(playback): programmatic stop restore preserves the exact committed stop
  frame via `ProgrammaticCaretRestoreSelection`; `selectSubtitleFromEditor` passes
  the committed frame instead of `nil`, so it never seeks to the segment start
  (item 3/10).
- fix(playback): guard `resumePlaybackSuspendedCaretIfPossible` against the
  arm-for-playback-start window (`isSuspendingCursorForPlaybackStart`) so a
  re-entrant callback cannot consume the suspension before playback begins
  (item 10).
- chore(logs): added structured logs for arm-window skip and
  programmatic-vs-user row selection with the preserved committed frame (item 11).
- fix(nav): `focusTimelineNavigation(atFrame:)` now passes the navigated/stopped
  `targetFrame` as `preferredFrame` to `selectSubtitleAndSyncPlayback`, so
  `<<` / `>>` and stop-nav keep the playhead at the requested frame instead of
  snapping to the segment start (contract item 6). Folds in the owner-in-progress
  one-line root-cause fix from the concurrent `KPD_handoff.md` note (device
  evidence `...-latest.jsonl`), landed here under the 355 version gate.

Items 1,2,4,6,7,8,9 of the owner contract were already implemented by the
348/353 keyboard contract and remain in force (verified in source); this batch is
the remaining cross-segment / stale-frame correctness delta.

### Focused regression coverage added
- `PlaybackStopCaretRestorePolicyTests`: same-segment stop, cross-segment stop
  (restores under-playhead segment, not start segment), boundary frame, gap stop
  → nil, pre-subtitle frame → nil, `ProgrammaticCaretRestoreSelection` equality.

Deferred to Dex (harness-dependent, per the concurrent `KPD_handoff.md` note):
the `ContentViewModelTests+PlaybackStopPlayhead.swift` nav test asserts on
`videoState.currentFrame` after a `seek`, which needs live-harness verification
(no real player in unit context). Dex lands/adjusts it with the device pass.

### B — deferred (not in this build)
Default player geometry, panel separators, recent-project identity, project-open
dialog + thumbnails, initial timeline zoom, player/timeline badges, subtitle row
background, multiline row/Del column. See delegate packet response for the exact
owner-file pointers and screenshot mapping.

Needs Dex compile-verify (focused selectors) + device install/runtime against the
`01.03.21 (353)` reproduction.
