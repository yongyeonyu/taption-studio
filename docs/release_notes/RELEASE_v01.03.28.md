# RELEASE v01.03.28

Release app version: `01.03.28`
Document version: `01.03.28-ios`
App build number: `360`

Status: `EDITMODE_PLAYBACK_NAV_ROOT_FIX` / `DEX_DEVICE_VERIFY_PENDING` / `NOT_UPLOADED`

## Scope (owner packet: v360 편집모드 재생·탐색·키보드 실기기 근본 수정)

Root-cause fixes for the v359 iPad device findings (`20260718-163012` session
`F305DEC4`, owner log `TaptionLogs-20260718-164344`): edit-mode playback dropped
the live session (`normal_fallback` → `blur_dropped_to_normal` →
`restore_cancelled_no_live_editing_session`), the touch-widget interaction snapped
the playhead to the edited segment's START ("현재 위치가 아니라 앞쪽으로 날라감"),
and `<<`/`>>` moved the editing-target id while the caret stayed on the old row.
356–359 landings are preserved (no reimplementation); the 359
`SubtitleMultilineTextInputView` transfer resign gate is untouched.

### 1 — playback keeps the live subtitleEditor session (contract 1/2)

`togglePlaybackFromSubtitleEditingTimeline`'s route decision
(`EditorCanvasView+SubtitleEditorEditMode.swift`) checked only timeline-surface
terms (`editingTimelineSubtitleID` / `isTimelineSubtitleTextFocused`), both
nil/false for a `subtitleEditor`-surface session — and the suspension it runs 11
lines earlier has already moved focusState to `.keyboardRetained`, so the focused
flags cannot rescue it. A live subtitleEditor edit therefore routed to
`normal_fallback` → `togglePlayback()` cleared `selectedSubtitleID` → the blur
dropped `editorMode` to normal → STOP found no session
(`restore_cancelled_no_live_editing_session`).

Fix: the decision now mirrors the suspension guard — ANY
`editorMode.activeEditingSession != nil` preserves the editing route
(surface- and focus-state-independent) → `togglePlayback(preservingSelectionForEditing: true)`
keeps the selection, the keyboard-navigation interaction opens, the session and
keyboard survive playback, and the existing 355 stop-restore
(`PlaybackStopCaretRestorePolicy` against the committed frame) now actually runs:
selection + editing target + caret land on the segment under the real stop frame,
keyboard still up.

### 2 — same-segment re-anchor keeps the current frame (owner touch-widget bug)

`selectSubtitleAndSyncPlayback(_, preferredFrame: nil)` unconditionally sought
`segmentRange.lowerBound`. Unlike its sibling `selectSubtitle` (which
early-returns on the already-selected row), it had no same-segment guard — so the
editor re-anchor path (`selectSubtitleFromEditor` on text-focus reacquisition,
correlated with the touch-widget relayout) re-selected the CURRENTLY-edited
segment with nil and seeked mid-edit from frame 969 back to 893.

Fix: new pure `PlaybackSelectionSyncFramePolicy.targetFrame(...)`
(`ios/Taption/UX/Release/PlaybackSelectionSyncFramePolicy.swift`) — explicit
`preferredFrame` always wins (clamped, 355 contract); a re-anchor of the
already-selected segment whose playhead is INSIDE the segment keeps
`videoState.currentFrame`; everything else (new segment, or same segment with the
playhead gone elsewhere) still lands on the segment start.
`ContentViewModel+SubtitleEdit.swift` delegates to it. Unit-locked by
`PlaybackSelectionSyncFramePolicyTests` (device-geometry cases).

### 3 — `<<` / `>>` settle lands the caret on the target row (contract 3)

The boundary-jump settle (`syncEditingBoundaryJumpEditingTarget`,
`EditorCanvasView+LandscapeEditingFrames.swift`) moved only the editing-target id
with `.keyboardRetained`, cleared `subtitleEditTextFocusTargetID`, and never armed
a focus acquisition — the first responder stayed on the outgoing row (359 XCUI:
"final active input stayed on row 1").

Fix: the settle now mirrors the device-proven scrub-settle
(`synchronizeTimelineEditingTargetAfterPlayheadScrub`): if the target row does not
already hold the focused registration it arms
`prepareFastNavigationFocusAcquisition` + `scheduleDeferredSubtitleEditTextFocus`
and sets `.pendingAcquisition`, so selection, editing target, focus and caret move
together with the keyboard retained (`nle_boundary_jump_editing_sync`
`settle_armed_focus_acquisition` / `settle_kept_focused_target`). The rapid-burst
throttle + coalesced single settle are unchanged.

### 4 — XCUI measures the REAL first responder + new playback contract test

- `activeTimelineTextInputIdentifier` read the first timeline text view in TREE
  order (`firstMatch`), not the focused one — false FAIL when focus moved off row
  1 (and an equal false-PASS shape). It now prefers
  `hasKeyboardFocus == true`, falling back to tree order.
- New `testLandscapeEditModePlaybackStopRestoresCaretAndTouchWidgetNavigationKeepsEditing`:
  play keeps session+keyboard (no hide events), stop restores the caret on the
  row under the committed frame (crosses a 2s fixture row boundary → focused
  input must move), `>>` keeps editing+keyboard and moves the focused input to
  the jump target.
- Dex's staged test-only 30-line delta (repository-owned deterministic fixture in
  the edit-interaction smoke + descendants-based row query) is adopted unchanged.

## Verification
- KPD: `validate_version.sh` PASS (`01.03.28`, ×8 marketing / ×8 build);
  simulator build-for-testing compile PASS (app + unit + UI test targets);
  version checkpoint test refreshed to `01.03.28 (360)`.
- Dex (PENDING, per packet): focused suites
  (`PlaybackSelectionSyncFramePolicyTests`, `PlaybackStopCaretRestorePolicyTests`,
  `KeyboardUserInitiatedHidePolicyTests`, `SubtitleEditorTapGesturePolicyTests`,
  `EditorUIModeTests`, `EditorInputScenePolicyTests`) with parenthesized
  selectors + xcresult executed-count check; XCUI
  `testLandscapeEditModeScrollVirtualizesFocusedRowThenRowTapTransfersKeepingKeyboard`
  + `testLandscapeEditModePlaybackStopRestoresCaretAndTouchWidgetNavigationKeepsEditing`
  (simulator, Connect Hardware Keyboard OFF); generic/device build; iPad
  install/readback `com.taption.app 01.03.28 (360)`; device re-run of the
  163012 scenario. Full `TaptionTests` remains forbidden (`Import.swift:677`).
